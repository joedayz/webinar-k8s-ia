# Lab 4 · AI Gateway y control de tráfico

**Objetivo:** poner un único punto de entrada delante de los modelos, enrutar por el campo `model` y limitar el consumo por tokens.

**Tiempo:** 20 minutos · **Dónde:** 🟢 Ambos, más Bedrock en ☁️ EKS

Requisito: el modelo del lab 2 sigue desplegado.

## 1. Instalar Envoy Gateway y Agent Router 🟢

```bash
./scripts/install-gateway.sh
```

El script instala, con versiones fijadas:

1. Redis, necesario para compartir el contador de tokens.
2. Envoy Gateway v1.10.0 con los valores que pide el AI Gateway.
3. Los CRDs y el controlador de Agent Router v1.3.0, antes llamado Envoy AI Gateway. Los CRDs mantienen el grupo `aigateway.envoyproxy.io`.

## 2. Gateway y ruta al modelo propio 🟢

```bash
kubectl apply -f manifests/04-gateway/00-gateway.yaml \
              -f manifests/04-gateway/10-backends.yaml \
              -f manifests/04-gateway/20-route.yaml
kubectl get gateway ai-gateway
kubectl get aigatewayroute,aiservicebackend
```

Espera `PROGRAMMED True` y `Accepted`.

```bash
kubectl port-forward -n envoy-gateway-system svc/ai-gateway-envoy 8081:80 &
curl -s localhost:8081/v1/chat/completions -H 'Content-Type: application/json' \
  -d '{"model":"smollm3-3b","messages":[{"role":"user","content":"Di hola en una frase"}],"max_tokens":40}'
```

El cliente no sabe dónde está el modelo: solo indica `"model"` y el gateway elige el backend.

> **Timeout de la ruta.** `20-route.yaml` fija `timeouts.request: 300s`. Con el timeout por defecto, las peticiones que esperan en la cola del modelo reciben `504`. Lo descubrimos en la prueba de carga del lab 5.

## 3. Bedrock sin claves ☁️ Solo EKS

```bash
kubectl apply -f manifests/04-gateway/eks/
curl -s localhost:8081/v1/chat/completions -H 'Content-Type: application/json' \
  -d '{"model":"us.amazon.nova-lite-v1:0","messages":[{"role":"user","content":"Di hola en una frase"}],"max_tokens":40}'
```

Mismo cliente y mismo formato, otro proveedor. Fíjate en lo que **no** hay:

- Ningún Secret con claves de AWS.
- Ninguna credencial en la aplicación.

El pod de Envoy usa el ServiceAccount `ai-gateway-dataplane-aws`. Terraform lo asocia con **EKS Pod Identity** a un rol que solo permite invocar modelos de Bedrock. El gateway traduce de la API de OpenAI a la API Converse de Bedrock.

> 💻 **En local no se aplica `eks/`.** Sin Pod Identity no hay credenciales, y la alternativa sería una clave estática en un Secret, justo lo que este patrón evita.

## 4. Presupuesto de tokens por tenant 🟢

```bash
kubectl apply -f manifests/04-gateway/30-ratelimit.yaml
sleep 20
for i in $(seq 1 6); do
  curl -s -o /dev/null -w "petición $i -> HTTP %{http_code}\n" localhost:8081/v1/chat/completions \
    -H 'Content-Type: application/json' -H 'x-tenant-id: equipo-a' \
    -d '{"model":"smollm3-3b","messages":[{"role":"user","content":"Cuenta algo de Kubernetes en dos frases"}],"max_tokens":80}'
done
curl -s -o /dev/null -w "otro tenant -> HTTP %{http_code}\n" localhost:8081/v1/chat/completions \
  -H 'Content-Type: application/json' -H 'x-tenant-id: equipo-b' \
  -d '{"model":"smollm3-3b","messages":[{"role":"user","content":"hola"}],"max_tokens":10}'
```

Resultado obtenido en local:

```
petición 1 -> HTTP 200      (137 tokens)
petición 2 -> HTTP 200      (153 tokens)
petición 3 -> HTTP 200      (152 tokens)
petición 4 -> HTTP 429
...
otro tenant -> HTTP 200
```

El presupuesto es de 400 tokens por hora y por valor de `x-tenant-id`. El gateway lee `usage.total_tokens` de cada **respuesta** y lo descuenta del presupuesto; la petición que lo agota todavía pasa, y las siguientes reciben `429`.

## Diferencias local / EKS

| | 💻 Local | ☁️ EKS |
|---|---|---|
| Modelo propio | Sí | Sí |
| Bedrock | No | Sí, con Pod Identity |
| Acceso al gateway | `port-forward` | `port-forward` (sin balanceador público, porque el lab no tiene autenticación) |

En producción, el gateway se expone con un NLB, TLS y autenticación de clientes (`SecurityPolicy` de Envoy Gateway).
