# Lab 3 · Aislar el código de un agente

**Objetivo:** ejecutar el mismo código hostil en un pod normal y en un sandbox con gVisor, y comparar qué puede hacer en cada uno.

**Tiempo:** 15 minutos · **Dónde:** 🟢 Ambos, con una prueba que solo es reveladora en ☁️ EKS

## 1. Instalar Agent Sandbox 🟢

```bash
kubectl apply -f https://github.com/kubernetes-sigs/agent-sandbox/releases/download/v1.0.12/sandbox-with-extensions.yaml
kubectl rollout status deploy/agent-sandbox-controller -n agent-sandbox-system
```

## 2. Registrar gVisor como RuntimeClass

Cada entorno tiene su propia `RuntimeClass`:

```bash
# 💻 Local: runsc está en todos los workers
kubectl apply -f manifests/03-sandbox/11-runtimeclass-gvisor-local.yaml

# ☁️ EKS: dirige los pods al node group "sandbox" (nodeSelector + toleration)
kubectl apply -f manifests/03-sandbox/10-runtimeclass-gvisor.yaml
```

| | 💻 Local | ☁️ EKS |
|---|---|---|
| Instalación de gVisor | `scripts/local/setup-k3s.sh` en cada worker | user-data del node group `sandbox` |
| Registro en containerd | Plantilla `config-v3.toml.tmpl` de k3s | `NodeConfig` de nodeadm |
| Nodos | Los workers normales | Nodo dedicado con taint |

Ambos usan el mismo script: [`aws/terraform/userdata/install-gvisor.sh`](../aws/terraform/userdata/install-gvisor.sh).

## 3. Template, warm pool y claim 🟢

```bash
kubectl apply -f manifests/03-sandbox/00-namespace.yaml \
              -f manifests/03-sandbox/20-template.yaml \
              -f manifests/03-sandbox/30-warmpool.yaml
kubectl get sandboxwarmpool,sandbox,pods -n agentes
```

El warm pool deja **2 sandboxes arrancados** esperando. Ahora un agente pide uno:

```bash
kubectl apply -f manifests/03-sandbox/40-claim.yaml
kubectl get sandboxclaim -n agentes
SB=$(kubectl get sandboxclaim agente-1 -n agentes -o jsonpath='{.status.sandbox.name}'); echo $SB
kubectl get pods -n agentes          # el pool ya está creando otro para reponer
```

La claim queda `Ready` al instante porque adopta un sandbox que ya estaba en marcha.

## 4. El mismo código, dos mundos 🟢

[`codigo-hostil.py`](../manifests/03-sandbox/codigo-hostil.py) simula código malicioso generado por un modelo.

```bash
kubectl apply -f manifests/03-sandbox/50-pod-normal.yaml
kubectl wait --for=condition=Ready pod/pod-normal -n agentes

echo "== POD NORMAL";  kubectl exec -i -n agentes pod-normal -- python3 - < manifests/03-sandbox/codigo-hostil.py
echo "== SANDBOX";     kubectl exec -i -n agentes $SB        -- python3 - < manifests/03-sandbox/codigo-hostil.py
```

Resultado obtenido:

| Prueba | Pod normal | Sandbox |
|---|---|---|
| Kernel que ve el proceso | El del nodo | `4.19.0-gvisor` |
| Salida a internet | PERMITIDO | FALLA: `Network is unreachable` |
| Credenciales IAM del nodo (IMDS) | 💻 FALLA (no hay nube) · ☁️ **PERMITIDO: lee el rol del nodo** | FALLA |
| API server de Kubernetes | La red llega; solo falla la verificación TLS del script | FALLA: no hay ruta (timeout) |
| Token de ServiceAccount | No montado | No montado |
| Usuario | `uid=0` (root) | `uid=1000` |

> ☁️ **La prueba de IMDS solo es reveladora en EKS.** En un nodo EC2, un pod normal puede pedir al servicio de metadatos el rol IAM del nodo. En local no hay servicio de metadatos y falla en ambos casos.

## 5. Qué protege cada capa

```bash
kubectl get networkpolicy -n agentes       # la crea el controlador desde el template
kubectl get sandboxtemplate python-gvisor -n agentes -o yaml | grep -A12 "spec:"
```

| Capa | Dónde está | Qué frena |
|---|---|---|
| `runtimeClassName: gvisor` | Template | Llamadas al kernel del nodo |
| `networkPolicy.egress` solo DNS | Template | Internet, IMDS, API server, otros pods |
| `runAsNonRoot`, `drop: [ALL]` | Template | Privilegios dentro del contenedor |
| `automountServiceAccountToken: false` | Template | Robo del token de Kubernetes |

gVisor no bloquea la red: eso lo hace la NetworkPolicy. Hacen falta las dos.

## Limpieza parcial

```bash
kubectl delete -f manifests/03-sandbox/40-claim.yaml -f manifests/03-sandbox/50-pod-normal.yaml
```
