#!/usr/bin/env bash
# Demo final (solo EKS con GPU): la misma pregunta a tres modelos a través del AI Gateway.
# Uso: ./scripts/demo-gpu.sh "tu pregunta"
set -uo pipefail
export KUBECONFIG=${KUBECONFIG:-$HOME/.kube/eks-webinar}
PORT=${PORT:-18200}
Q=${1:-"Explica qué es un Pod de Kubernetes en dos frases."}

kubectl port-forward -n envoy-gateway-system svc/ai-gateway-envoy "$PORT:80" >/dev/null 2>&1 &
PF=$!; trap 'kill $PF 2>/dev/null' EXIT
for i in $(seq 1 20); do curl -s -o /dev/null "localhost:$PORT" && break; sleep 0.5; done

echo
echo "❓ $Q"
for M in "qwen2.5-7b|🟢 GPU · vLLM · Qwen2.5-7B" "us.amazon.nova-lite-v1:0|🟡 Bedrock · Nova Lite" "smollm3-3b|🔵 CPU · llama.cpp · SmolLM3-3B"; do
  MODEL=${M%%|*}; NAME=${M##*|}
  BODY=$(python3 -c 'import json,sys; print(json.dumps({"model":sys.argv[1],"max_tokens":120,"messages":[{"role":"system","content":"Responde siempre en español, de forma breve."},{"role":"user","content":sys.argv[2]}]}))' "$MODEL" "$Q")
  echo; echo "──── $NAME"
  curl -s -m 180 -o /tmp/demo-gpu.json -w "%{http_code} %{time_total}" "localhost:$PORT/v1/chat/completions" \
    -H 'Content-Type: application/json' -d "$BODY" > /tmp/demo-gpu.meta
  read -r CODE T < /tmp/demo-gpu.meta
  python3 - "$CODE" "$T" <<'EOF'
import json,sys
code,t=sys.argv[1],float(sys.argv[2])
try:
    d=json.load(open('/tmp/demo-gpu.json'))
    print(d['choices'][0]['message']['content'].strip())
    u=d.get('usage',{}); n=u.get('completion_tokens',0)
    print(f"\n⏱  {t:.1f} s · {n} tokens · {n/t:.0f} tokens/s")
except Exception:
    print(f"HTTP {code}: {open('/tmp/demo-gpu.json').read()[:200]}")
EOF
done
echo
