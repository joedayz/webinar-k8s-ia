#!/usr/bin/env bash
# Crea el clúster local del webinar sobre las VMs Multipass ia-server, ia-worker1, ia-worker2.
# - k3s fijado a la misma versión menor que EKS (1.35)
# - sin Traefik ni servicelb (usamos Envoy Gateway)
# - gVisor (runsc) en los workers, registrado en el containerd de k3s
# Resultado: kubeconfig en ~/.kube/ia-local
set -euo pipefail

K3S_VERSION=${K3S_VERSION:-v1.35.10+k3s1}
SERVER=${SERVER:-ia-server}
WORKERS=${WORKERS:-"ia-worker1 ia-worker2"}
KCFG=${KCFG:-$HOME/.kube/ia-local}
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
GVISOR_SCRIPT="$ROOT/aws/terraform/userdata/install-gvisor.sh"

echo ">> k3s server en $SERVER ($K3S_VERSION)"
multipass exec "$SERVER" -- sh -c "curl -sfL https://get.k3s.io | INSTALL_K3S_VERSION='$K3S_VERSION' sh -s - server \
  --disable traefik --disable servicelb --write-kubeconfig-mode 644"
SERVER_IP=$(multipass info "$SERVER" --format json | python3 -c "import sys,json;print(json.load(sys.stdin)['info']['$SERVER']['ipv4'][0])")
TOKEN=$(multipass exec "$SERVER" -- sudo cat /var/lib/rancher/k3s/server/node-token)

for W in $WORKERS; do
  echo ">> gVisor en $W"
  multipass transfer "$GVISOR_SCRIPT" "$W":/tmp/install-gvisor.sh
  multipass exec "$W" -- sudo bash /tmp/install-gvisor.sh
  # Plantilla de containerd de k3s: config base + runtime runsc.
  multipass exec "$W" -- sudo sh -c 'mkdir -p /var/lib/rancher/k3s/agent/etc/containerd && cat > /var/lib/rancher/k3s/agent/etc/containerd/config-v3.toml.tmpl <<EOF
{{ template "base" . }}

[plugins."io.containerd.cri.v1.runtime".containerd.runtimes.runsc]
  runtime_type = "io.containerd.runsc.v1"
EOF'
  echo ">> k3s agent en $W"
  multipass exec "$W" -- sh -c "curl -sfL https://get.k3s.io | INSTALL_K3S_VERSION='$K3S_VERSION' \
    K3S_URL='https://$SERVER_IP:6443' K3S_TOKEN='$TOKEN' sh -s - agent --node-label workload=general --node-label sandbox=gvisor"
done

echo ">> kubeconfig en $KCFG"
mkdir -p "$(dirname "$KCFG")"
multipass exec "$SERVER" -- cat /etc/rancher/k3s/k3s.yaml | sed "s/127.0.0.1/$SERVER_IP/; s/: default$/: ia-local/" > "$KCFG"
chmod 600 "$KCFG"
KUBECONFIG="$KCFG" kubectl wait --for=condition=Ready nodes --all --timeout=180s
KUBECONFIG="$KCFG" kubectl get nodes -o wide
echo "OK. Usa: export KUBECONFIG=$KCFG"
