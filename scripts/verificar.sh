#!/usr/bin/env bash
# Comprueba que las demos 1-5 funcionan en el clúster actual (KUBECONFIG).
# Uso: ./scripts/verificar.sh            -> detecta local o EKS
#      ENTORNO=eks ./scripts/verificar.sh
# No crea balanceadores ni recursos de pago. Deja el clúster como estaba salvo pods de prueba efímeros.
set -uo pipefail
cd "$(dirname "$0")/.."

ENTORNO=${ENTORNO:-$(kubectl get nodes -o jsonpath='{.items[0].spec.providerID}' 2>/dev/null | grep -q '^aws://' && echo eks || echo local)}
PF_GW=18081
OK=0; KO=0
ok()  { echo "  ✅ $*"; OK=$((OK+1)); }
ko()  { echo "  ❌ $*"; KO=$((KO+1)); }
paso(){ echo; echo "== $*"; }
chat(){ # chat <modelo> [tenant] -> imprime código HTTP
  local h=(); [ -n "${2:-}" ] && h=(-H "x-tenant-id: $2")
  curl -s -m 120 -o /tmp/verif.json -w "%{http_code}" "localhost:$PF_GW/v1/chat/completions" \
    -H "Content-Type: application/json" ${h[@]+"${h[@]}"} \
    -d "{\"model\":\"$1\",\"messages\":[{\"role\":\"user\",\"content\":\"Di hola\"}],\"max_tokens\":10}"
}
trap 'kill $PF 2>/dev/null' EXIT

echo "Entorno: $ENTORNO · contexto: $(kubectl config current-context)"

paso "1. Plataforma"
[ "$(kubectl get nodes --no-headers | grep -c ' Ready')" -ge 3 ] && ok "3+ nodos Ready" || ko "faltan nodos Ready"
kubectl get --raw /apis/metrics.k8s.io/v1beta1/nodes >/dev/null 2>&1 && ok "metrics-server responde" || ko "metrics-server no responde"

paso "2. Inferencia"
kubectl rollout status deploy/llm --timeout=10s >/dev/null 2>&1 && ok "deploy/llm disponible" || ko "deploy/llm no disponible (kubectl apply -f manifests/02-inferencia/)"

paso "3. Sandbox"
kubectl get runtimeclass gvisor >/dev/null 2>&1 && ok "RuntimeClass gvisor" || ko "falta RuntimeClass gvisor"
kubectl rollout status deploy/agent-sandbox-controller -n agent-sandbox-system --timeout=10s >/dev/null 2>&1 && ok "controlador de Agent Sandbox" || ko "controlador de Agent Sandbox no disponible"
READY=$(kubectl get sandbox -n agentes -o jsonpath='{range .items[*]}{.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}' 2>/dev/null | grep -c True)
[ "$READY" -ge 1 ] && ok "$READY sandbox(es) Ready en el warm pool" || ko "ningún sandbox Ready"
SB=$(kubectl get pods -n agentes -o name 2>/dev/null | grep python-pool | head -1)
if [ -n "$SB" ]; then
  K=$(kubectl exec -n agentes "$SB" -- uname -r 2>/dev/null)
  [[ "$K" == *gvisor* ]] && ok "el sandbox corre en gVisor ($K)" || ko "el sandbox NO corre en gVisor ($K)"
  kubectl exec -n agentes "$SB" -- python3 -c "import urllib.request as u; u.urlopen('http://example.com', timeout=4)" >/dev/null 2>&1 \
    && ko "el sandbox SALE a internet" || ok "el sandbox no sale a internet"
fi

paso "4. AI Gateway"
[ "$(kubectl get gateway ai-gateway -o jsonpath='{.status.conditions[?(@.type=="Programmed")].status}' 2>/dev/null)" = True ] && ok "Gateway Programmed" || ko "Gateway no Programmed"
kubectl port-forward -n envoy-gateway-system svc/ai-gateway-envoy $PF_GW:80 >/dev/null 2>&1 & PF=$!; sleep 4
C=$(chat smollm3-3b); [ "$C" = 200 ] && ok "ruta smollm3-3b -> 200" || ko "ruta smollm3-3b -> $C"
if [ "$ENTORNO" = eks ]; then
  C=$(chat us.amazon.nova-lite-v1:0); [ "$C" = 200 ] && ok "ruta Bedrock (Pod Identity) -> 200" || ko "ruta Bedrock -> $C (kubectl apply -f manifests/04-gateway/eks/)"
fi
if kubectl get backendtrafficpolicy presupuesto-tokens >/dev/null 2>&1; then
  T="verif-$(date +%s)"; L=""
  for i in 1 2 3 4 5 6 7 8; do L="$L $(chat smollm3-3b "$T")"; done
  [[ "$L" == *429* ]] && ok "presupuesto de tokens corta con 429 ($L )" || ko "no aparece 429 ($L )"
else ko "falta BackendTrafficPolicy presupuesto-tokens"; fi

paso "5. Operación"
kubectl get scaledobject llm -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null | grep -q True && ok "ScaledObject llm Ready" || ko "ScaledObject llm no Ready"
kubectl get networkpolicy llm-solo-gateway >/dev/null 2>&1 && ok "NetworkPolicy llm-solo-gateway" || ko "falta NetworkPolicy llm-solo-gateway"
R=$(kubectl run verif-np --rm -i --restart=Never --image=curlimages/curl:8.11.1 -q -- curl -s -m 5 -o /dev/null -w "%{http_code}" http://llm.default.svc/health 2>/dev/null)
[ "$R" = 200 ] && ko "un pod cualquiera llega al modelo (NetworkPolicy no aplicada)" || ok "un pod cualquiera no llega al modelo"
for d in dashboard-ai-gateway dashboard-modelo; do kubectl get cm $d -n monitoring >/dev/null 2>&1 && ok "dashboard $d" || ko "falta dashboard $d"; done

echo; echo "Resultado: $OK OK · $KO fallos"
[ "$KO" -eq 0 ]
