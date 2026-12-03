# Lab 2 · Servir un modelo con API OpenAI

**Objetivo:** desplegar un modelo de lenguaje en CPU, consumirlo con la API de OpenAI y ver sus métricas.

**Tiempo:** 15 minutos · **Dónde:** 🟢 Ambos

## Qué se despliega

| Pieza | Valor |
|---|---|
| Modelo | SmolLM3-3B cuantizado Q4_K_M, 1,9 GB, licencia Apache 2.0 |
| Servidor | llama.cpp `server` con API OpenAI y `/metrics` |
| Recursos | 2,5 CPU y 4 GiB de memoria |
| Modo razonamiento | Desactivado (`enable_thinking: false`) para respuestas directas |

Revisa [`manifests/02-inferencia/llama-cpp.yaml`](../manifests/02-inferencia/llama-cpp.yaml). Fíjate en:

- El **init container** descarga el modelo antes de arrancar el servidor.
- La **startupProbe** permite hasta 5 minutos de arranque antes de que actúe la liveness.
- La imagen va **fijada por digest** para que no cambie entre pruebas.

## 1. Desplegar 🟢

```bash
kubectl apply -f manifests/02-inferencia/llama-cpp.yaml
kubectl rollout status deploy/llm --timeout=12m
```

Tarda unos 3 minutos: casi todo es la descarga del modelo.

```bash
kubectl get pod -l app=llm -o wide
kubectl logs deploy/llm -c model        # la descarga
kubectl logs deploy/llm -c server | tail -5
```

## 2. Llamar al modelo 🟢

```bash
kubectl port-forward svc/llm 8080:80 &
./manifests/02-inferencia/cliente-curl.sh http://localhost:8080 smollm3-3b "Explica qué es un Pod de Kubernetes en dos frases."
```

La respuesta sigue el formato de OpenAI: `choices[0].message.content` y `usage` con los tokens consumidos.

Prueba con streaming:

```bash
curl -N localhost:8080/v1/chat/completions -H 'Content-Type: application/json' \
  -d '{"model":"smollm3-3b","stream":true,"max_tokens":30,"messages":[
        {"role":"system","content":"Responde siempre en español."},
        {"role":"user","content":"Saluda al público de un seminario en una frase."}]}'
```

> El mensaje de sistema fija el idioma. Con prompts muy cortos, SmolLM3 a veces responde en inglés.

## 3. Ver las métricas 🟢

```bash
curl -s localhost:8080/metrics | grep -E "^llamacpp:(requests_processing|requests_deferred|predicted_tokens_seconds|tokens_predicted_total)"
```

| Métrica | Qué indica |
|---|---|
| `requests_processing` | Peticiones que el modelo está generando ahora |
| `requests_deferred` | Peticiones en cola esperando un hueco |
| `predicted_tokens_seconds` | Tokens por segundo generados |

`processing + deferred` es la señal de escalado del lab 5.

## Diferencias local / EKS

| | 💻 Local | ☁️ EKS |
|---|---|---|
| Velocidad medida | ≈ 5 tokens/s | Mayor: CPU dedicada, sin VMs anidadas |
| Réplicas por nodo | 1 | 2 |

## Para llevar a producción

- Guarda los pesos en un PVC, S3 (Mountpoint) o en la imagen; no los descargues en cada arranque.
- Con GPU, cambia llama.cpp por vLLM: mismo cliente, misma API.

```bash
kill %1   # cierra el port-forward. Deja el modelo desplegado para los labs 4 y 5.
```
