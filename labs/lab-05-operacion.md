# Lab 5 · Observabilidad, seguridad y escalado

**Objetivo:** medir el modelo y el gateway, escalar por cola en lugar de CPU y cerrar el acceso al modelo con una NetworkPolicy.

**Tiempo:** 20 minutos · **Dónde:** 🟢 Ambos

Requisito: labs 2 y 4 desplegados.

## 1. Instalar Prometheus, Grafana y KEDA 🟢

```bash
./scripts/install-observability.sh      # ~4 min
kubectl apply -f manifests/05-operacion/10-podmonitors.yaml \
              -f manifests/05-operacion/15-dashboards.yaml
```

Comprueba que Prometheus recoge las dos fuentes:

```bash
kubectl port-forward -n monitoring svc/kps-kube-prometheus-stack-prometheus 9090:9090 &
curl -s localhost:9090/api/v1/targets | python3 -c "
import sys,json
for t in json.load(sys.stdin)['data']['activeTargets']:
    if 'llm' in t['scrapePool'] or 'ai-gateway' in t['scrapePool']: print(t['scrapePool'], t['health'])"
```

Resultado esperado: `podMonitor/default/llm/0 up` y `podMonitor/envoy-gateway-system/ai-gateway/0 up`.

## 2. Abrir Grafana 🟢

```bash
kubectl port-forward -n monitoring svc/kps-grafana 3000:80 &
```

Abre http://localhost:3000 (usuario `admin`, contraseña `webinar-k8s-ia`, solo para el laboratorio). Hay dos dashboards:

| Dashboard | Fuente | Qué enseña |
|---|---|---|
| **Modelo propio (llama.cpp)** | `llamacpp:*` | Cola, réplicas, tokens/s |
| **Envoy AI Gateway - GenAI Overview** | `gen_ai_*` (oficial del gateway) | Tokens por tipo, latencia, TTFT, errores, modelo pedido frente a servido |

Los paneles de **TTFT** solo se llenan con peticiones en streaming (`"stream": true`).

## 3. Escalar por cola con KEDA 🟢

```bash
kubectl apply -f manifests/05-operacion/20-keda-scaledobject.yaml
kubectl get scaledobject,hpa
```

La señal es `processing + deferred` del lab 2. El umbral es 2 por réplica, con un máximo de 3 réplicas y una ventana de estabilización de 180 s al bajar.

¿Por qué no CPU? Un modelo saturado puede tener la CPU estable y la cola creciendo. La cola dice cuánta gente está esperando.

## 4. Generar carga y mirar 🟢

```bash
kubectl apply -f manifests/05-operacion/40-carga.yaml      # Fortio: 6 clientes, 5 minutos, streaming
kubectl get hpa keda-hpa-llm -w
```

En otra terminal:

```bash
watch kubectl get pods -l app=llm -o wide
```

Resultado obtenido en local:

```
t=30s   métrica=1.3  deseadas=3   Running(ia-worker2)  Init(ia-worker1)  Pending
t=210s  métrica=2    deseadas=3   Running(ia-worker2)  Running(ia-worker1)  Pending
...
Code 200 : 40 (100.0 %)
```

- La segunda réplica tarda unos **3 minutos** en estar lista: descarga el modelo. Por eso en producción los pesos no se descargan en cada arranque.
- La tercera queda **`Pending`**: no hay nodo con CPU libre.

| | 💻 Local | ☁️ EKS |
|---|---|---|
| Réplicas por nodo | 1 | 2 |
| Tercera réplica | `Pending` (2 workers) | Cabe en los 2 nodos |
| Réplica sin sitio | `Pending` | `Pending` en este lab; con Karpenter o Cluster Autoscaler se crearía un nodo |

Al acabar la carga, KEDA vuelve a 1 réplica tras la ventana de estabilización.

## 5. Solo el gateway habla con el modelo 🟢

Usa el `port-forward` del gateway del lab 4 (puerto 8081).

```bash
kubectl apply -f manifests/05-operacion/30-networkpolicy-llm.yaml

# desde un pod cualquiera: debe fallar por timeout
kubectl run np-test --rm -i --restart=Never --image=curlimages/curl:8.11.1 -- \
  curl -s -m 5 -o /dev/null -w "%{http_code}\n" http://llm.default.svc/health

# a través del gateway: debe funcionar
curl -s -o /dev/null -w "HTTP %{http_code}\n" localhost:8081/v1/chat/completions \
  -H 'Content-Type: application/json' -d '{"model":"smollm3-3b","messages":[{"role":"user","content":"hola"}],"max_tokens":10}'
```

La política admite tráfico al puerto 8080 solo desde `envoy-gateway-system` (el gateway) y `monitoring` (Prometheus). Sin esto, cualquier pod del clúster se saltaría el gateway y sus límites.

| | 💻 Local | ☁️ EKS |
|---|---|---|
| Quién aplica la política | Controlador de NetworkPolicy integrado en k3s | VPC CNI con `enableNetworkPolicy` (lo activa Terraform) |

## Problemas reales encontrados al preparar este lab

| Síntoma | Causa | Solución |
|---|---|---|
| Réplicas nuevas en `Pending` con CPU aparentemente libre | El nodo tenía 1010m reservados y el modelo pedía 3 CPU: faltaban 10m | Petición de 2,5 CPU |
| `504` del gateway bajo carga | El timeout por defecto de la ruta corta las peticiones que esperan en cola | `timeouts.request: 300s` en la ruta |
| La carga se cortaba en segundos | Fortio aborta si fallan las primeras peticiones | `-allow-initial-errors` |
| `429` durante la carga | La carga usaba un tenant con presupuesto de 400 tokens | La carga no envía `x-tenant-id` |
| ☁️ `metrics.k8s.io` no disponible en EKS | El security group no dejaba al API server llegar al puerto 10251 de metrics-server | Regla de entrada en Terraform |
