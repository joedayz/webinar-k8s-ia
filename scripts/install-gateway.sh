#!/usr/bin/env bash
# Instala Envoy Gateway + Agent Router (ex Envoy AI Gateway) con versiones fijadas.
set -euo pipefail
AIGW_VERSION=${AIGW_VERSION:-v1.3.0}
EG_VERSION=${EG_VERSION:-v1.10.0}
RAW=https://raw.githubusercontent.com/theagentrouter/agent-router/${AIGW_VERSION}

kubectl apply -f ${RAW}/examples/token_ratelimit/redis.yaml

helm upgrade -i eg oci://docker.io/envoyproxy/gateway-helm \
  --version ${EG_VERSION} --namespace envoy-gateway-system --create-namespace \
  -f ${RAW}/manifests/envoy-gateway-values.yaml \
  -f ${RAW}/examples/token_ratelimit/envoy-gateway-values-addon.yaml
kubectl wait --timeout=3m -n envoy-gateway-system deployment/envoy-gateway --for=condition=Available

helm upgrade -i aieg-crd oci://docker.io/envoyproxy/ai-gateway-crds-helm \
  --version ${AIGW_VERSION} --namespace envoy-ai-gateway-system --create-namespace
helm upgrade -i aieg oci://docker.io/envoyproxy/ai-gateway-helm \
  --version ${AIGW_VERSION} --namespace envoy-ai-gateway-system --create-namespace
kubectl wait --timeout=3m -n envoy-ai-gateway-system deployment/ai-gateway-controller --for=condition=Available
echo "OK: gateway instalado (${EG_VERSION} / ${AIGW_VERSION})"
