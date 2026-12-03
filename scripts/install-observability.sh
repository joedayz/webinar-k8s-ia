#!/usr/bin/env bash
# Prometheus + Grafana (kube-prometheus-stack) y KEDA.
set -euo pipefail
KPS_VERSION=${KPS_VERSION:-94.4.0}
KEDA_VERSION=${KEDA_VERSION:-2.21.1}
cd "$(dirname "$0")/.."
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts >/dev/null
helm repo add kedacore https://kedacore.github.io/charts >/dev/null
helm repo update >/dev/null
helm upgrade -i kps prometheus-community/kube-prometheus-stack --version "$KPS_VERSION" -n monitoring --create-namespace \
  -f manifests/05-operacion/kps-values.yaml --wait --timeout 8m
helm upgrade -i keda kedacore/keda --version "$KEDA_VERSION" -n keda --create-namespace --wait --timeout 5m
echo "OK: observabilidad y KEDA instalados"
