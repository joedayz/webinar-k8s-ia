# Laboratorios · Kubernetes para cargas de IA

Cinco laboratorios, uno por bloque del seminario. Cada uno funciona en **local** (k3s sobre Multipass) y en **Amazon EKS**. Los pasos llevan una marca según dónde aplican:

| Marca | Significado |
|---|---|
| 🟢 **Ambos** | Igual en local y en EKS |
| 💻 **Solo local** | Específico de k3s |
| ☁️ **Solo EKS** | Necesita AWS (IAM, IMDS, Bedrock) |

## Orden

1. [Lab 1 · Kubernetes como plataforma para IA](lab-01-plataforma.md)
2. [Lab 2 · Servir un modelo con API OpenAI](lab-02-inferencia.md)
3. [Lab 3 · Aislar el código de un agente](lab-03-sandbox.md)
4. [Lab 4 · AI Gateway y control de tráfico](lab-04-ai-gateway.md)
5. [Lab 5 · Observabilidad, seguridad y escalado](lab-05-operacion.md)

Cada laboratorio usa lo instalado en el anterior. Haz la limpieza solo al terminar el lab 5.

## Versiones probadas (2 de diciembre de 2026)

| Componente | Versión |
|---|---|
| Kubernetes | k3s v1.35.10+k3s1 · EKS 1.35 |
| Agent Sandbox | v1.0.12 |
| gVisor | release-20261123.2 |
| Envoy Gateway | v1.10.0 |
| Agent Router (ex Envoy AI Gateway) | v1.3.0 |
| kube-prometheus-stack | 94.4.0 |
| KEDA | 2.21.1 |
| Modelo | SmolLM3-3B Q4_K_M (Hugging Face, Apache 2.0) |
| Servidor | llama.cpp `server` fijado por digest |

## Preparar el entorno

### 💻 Local

Requisitos: Multipass y unos 10 vCPU y 28 GB de RAM libres.

```bash
multipass launch 24.04 --name ia-server  --cpus 2 --memory 4G  --disk 20G
multipass launch 24.04 --name ia-worker1 --cpus 4 --memory 12G --disk 40G
multipass launch 24.04 --name ia-worker2 --cpus 4 --memory 12G --disk 40G
./scripts/local/setup-k3s.sh          # k3s sin Traefik ni servicelb + gVisor en los workers
export KUBECONFIG=~/.kube/ia-local
kubectl get nodes
```

### ☁️ EKS

Requisitos: AWS CLI v2, Terraform ≥ 1.6, cuenta con permisos para EKS, VPC e IAM, y acceso al modelo Amazon Nova Lite en Bedrock (us-east-1).

```bash
cd aws/terraform
terraform init
terraform apply                       # ~20 min: VPC, EKS, nodos, nodo sandbox con gVisor, roles
aws eks update-kubeconfig --region us-east-1 --name webinar-k8s-ia --kubeconfig ~/.kube/eks-webinar
export KUBECONFIG=~/.kube/eks-webinar
kubectl get nodes -L workload,sandbox
```

> **Coste:** unos 1,1 USD/hora mientras está encendido. Destrúyelo al terminar (ver [limpieza](#limpieza)).

## Limpieza

### 💻 Local

```bash
multipass delete --purge ia-server ia-worker1 ia-worker2
```

### ☁️ EKS

El gateway no crea balanceadores (Service `ClusterIP`) y el modelo no usa discos EBS, así que basta con:

```bash
cd aws/terraform && terraform destroy
```

Comprueba después que no queda nada facturando:

```bash
aws eks list-clusters --region us-east-1
aws ec2 describe-nat-gateways --region us-east-1 --filter Name=state,Values=available --query 'length(NatGateways)'
```
