variable "region" {
  type    = string
  default = "us-east-1"
}

variable "cluster_name" {
  type    = string
  default = "webinar-k8s-ia"
}

variable "cluster_version" {
  type    = string
  default = "1.35"
}

variable "cpu_node_count" {
  type    = number
  default = 2
}

variable "cpu_instance_type" {
  type    = string
  default = "m6i.2xlarge" # 8 vCPU / 32 GiB: caben 2 replicas de SmolLM3-3B por nodo
}

variable "sandbox_instance_type" {
  type    = string
  default = "m6i.xlarge"
}

variable "enable_sandbox_nodes" {
  type    = bool
  default = true
}

# Requiere cuota "Running On-Demand G and VT instances" (aprobada: 8 vCPU).
variable "enable_gpu" {
  type    = bool
  default = false
}

variable "gpu_instance_type" {
  type    = string
  default = "g5.xlarge" # 4 vCPU, 1 x NVIDIA A10G 24 GB
}
