data "aws_availability_zones" "available" {
  filter {
    name   = "zone-type"
    values = ["availability-zone"]
  }
}

locals {
  azs = slice(data.aws_availability_zones.available.names, 0, 3)
}

module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 5.21"

  name = var.cluster_name
  cidr = "10.20.0.0/16"
  azs  = local.azs

  private_subnets = ["10.20.1.0/24", "10.20.2.0/24", "10.20.3.0/24"]
  public_subnets  = ["10.20.101.0/24", "10.20.102.0/24", "10.20.103.0/24"]

  enable_nat_gateway   = true
  single_nat_gateway   = true
  enable_dns_hostnames = true

  public_subnet_tags  = { "kubernetes.io/role/elb" = 1 }
  private_subnet_tags = { "kubernetes.io/role/internal-elb" = 1 }
}

module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 20.37"

  cluster_name    = var.cluster_name
  cluster_version = var.cluster_version

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets

  cluster_endpoint_public_access = true

  # El API server debe llegar al metrics-server (EKS addon usa el puerto 10251).
  node_security_group_additional_rules = {
    ingress_cluster_10251_metrics_server = {
      description                   = "Cluster API to metrics-server"
      protocol                      = "tcp"
      from_port                     = 10251
      to_port                       = 10251
      type                          = "ingress"
      source_cluster_security_group = true
    }
  }
  enable_cluster_creator_admin_permissions = true

  cluster_addons = {
    coredns    = {}
    kube-proxy = {}
    vpc-cni = {
      configuration_values = jsonencode({ enableNetworkPolicy = "true" })
    }
    eks-pod-identity-agent = {}
    aws-ebs-csi-driver     = {}
    metrics-server         = {}
  }

  eks_managed_node_group_defaults = {
    ami_type = "AL2023_x86_64_STANDARD"
    iam_role_additional_policies = {
      ebs = "arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy"
    }
  }

  eks_managed_node_groups = merge(
    {
      cpu = {
        instance_types = [var.cpu_instance_type]
        min_size       = 1
        max_size       = 3
        desired_size   = var.cpu_node_count
        labels         = { workload = "general" }
      }
    },
    var.enable_sandbox_nodes ? {
      sandbox = {
        instance_types = [var.sandbox_instance_type]
        min_size       = 1
        max_size       = 2
        desired_size   = 1
        labels         = { sandbox = "gvisor" }
        taints = {
          sandbox = {
            key    = "sandbox.gvisor.dev/runtime"
            value  = "runsc"
            effect = "NO_SCHEDULE"
          }
        }
        # Instala gVisor (runsc) y registra el runtime en containerd (nodeadm).
        cloudinit_pre_nodeadm = [
          {
            content_type = "text/x-shellscript; charset=\"us-ascii\""
            content      = file("${path.module}/userdata/install-gvisor.sh")
          },
          {
            content_type = "application/node.eks.aws"
            content      = file("${path.module}/userdata/nodeconfig-gvisor.yaml")
          }
        ]
      }
    } : {},
    var.enable_gpu ? {
      # Nombre nuevo = node group nuevo. Actualizar uno existente obliga a EKS a lanzar
      # nodos extra a la vez, y con la cuota de 8 vCPU falla (VcpuLimitExceeded).
      gpu-a10g = {
        ami_type       = "AL2023_x86_64_NVIDIA"
        instance_types = [var.gpu_instance_type]
        min_size       = 1
        max_size       = 1
        desired_size   = 1
        # Con launch template propio, disk_size se ignora: el disco se define aquí.
        # La imagen de vLLM (~10 GB) y el modelo (~15 GB) no caben en los 20 GB por defecto.
        block_device_mappings = {
          xvda = {
            device_name = "/dev/xvda"
            ebs = {
              volume_size           = 150
              volume_type           = "gp3"
              delete_on_termination = true
            }
          }
        }
        labels = { workload = "inference-gpu" }
        taints = {
          gpu = {
            key    = "nvidia.com/gpu"
            value  = "true"
            effect = "NO_SCHEDULE"
          }
        }
      }
    } : {}
  )
}

# Rol para pods que invocan Amazon Bedrock (AI Gateway). Se asocia al
# ServiceAccount con Pod Identity en scripts/ (el nombre depende del despliegue).
data "aws_iam_policy_document" "pods_trust" {
  statement {
    actions = ["sts:AssumeRole", "sts:TagSession"]
    principals {
      type        = "Service"
      identifiers = ["pods.eks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "bedrock_invoke" {
  name               = "${var.cluster_name}-bedrock-invoke"
  assume_role_policy = data.aws_iam_policy_document.pods_trust.json
}

resource "aws_iam_role_policy" "bedrock_invoke" {
  name = "bedrock-invoke"
  role = aws_iam_role.bedrock_invoke.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["bedrock:InvokeModel", "bedrock:InvokeModelWithResponseStream", "bedrock:Converse", "bedrock:ConverseStream"]
      Resource = "*"
    }]
  })
}

# Pod Identity: el data plane del gateway asume el rol de Bedrock.
# El ServiceAccount lo crea scripts/ (nombre fijo de la guía oficial).
resource "aws_eks_pod_identity_association" "gateway_system" {
  cluster_name    = module.eks.cluster_name
  namespace       = "envoy-gateway-system"
  service_account = "ai-gateway-dataplane-aws"
  role_arn        = aws_iam_role.bedrock_invoke.arn
}

resource "aws_eks_pod_identity_association" "gateway_default" {
  cluster_name    = module.eks.cluster_name
  namespace       = "default"
  service_account = "ai-gateway-dataplane-aws"
  role_arn        = aws_iam_role.bedrock_invoke.arn
}
