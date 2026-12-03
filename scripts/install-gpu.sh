#!/usr/bin/env bash
# Solo EKS con node group GPU: device plugin de NVIDIA + vLLM.
set -euo pipefail
cd "$(dirname "$0")/.."
helm repo add nvdp https://nvidia.github.io/k8s-device-plugin >/dev/null 2>&1 || true
helm repo update nvdp >/dev/null
helm upgrade -i nvdp nvdp/nvidia-device-plugin --version 0.20.2 -n kube-system \
  -f manifests/02-inferencia/gpu/device-plugin-values.yaml
kubectl apply -f manifests/02-inferencia/gpu/vllm.yaml
echo "Esperando a que el nodo anuncie la GPU..."
for i in $(seq 1 30); do
  G=$(kubectl get nodes -l workload=inference-gpu -o jsonpath='{.items[0].status.allocatable.nvidia\.com/gpu}' 2>/dev/null)
  [ -n "$G" ] && echo "GPU anunciada: $G" && break; sleep 10
done
echo "vLLM tarda ~10 min la primera vez (imagen 10 GB + modelo 15 GB): kubectl rollout status deploy/vllm --timeout=25m"
