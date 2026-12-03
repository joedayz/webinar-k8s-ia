# webinar-k8s-ia

Webinar sobre Kubernetes como plataforma IA: **inferencia, Agent Sandbox y AI Gateway**.

Seminario CNTG · Xunta de Galicia · 3 de diciembre de 2026.

## Qué hay aquí

| Carpeta | Contenido |
|---|---|
| [`slides/`](slides/) | Presentaciones (HTML autocontenido). Ábrelas en el navegador: → avanzar, ← retroceder, F pantalla completa |
| [`labs/`](labs/) | Laboratorios paso a paso, uno por bloque |
| [`manifests/`](manifests/) | Manifiestos de Kubernetes que usan los laboratorios |
| [`scripts/`](scripts/) | Instalación del clúster local, del gateway, de la observabilidad y verificación |
| [`aws/terraform/`](aws/terraform/) | Clúster Amazon EKS del seminario |

También puedes abrir [`index.html`](index.html), que enlaza todo.

## Cómo empezar

1. Lee [`labs/README.md`](labs/README.md) y prepara el entorno: **local** (k3s sobre Multipass, coste cero) o **Amazon EKS**.
2. Sigue los laboratorios en orden, del 1 al 5.
3. Comprueba que todo funciona con `./scripts/verificar.sh`.

Cada paso de los laboratorios indica si aplica en local, en EKS o en ambos.

## Aviso de coste

El entorno EKS cuesta unos **1,1 USD por hora** mientras está encendido (us-east-1, sin GPU). Destrúyelo al terminar con `terraform destroy` y revisa las instrucciones de limpieza de [`labs/README.md`](labs/README.md#limpieza).

## Componentes y licencias de terceros

| Componente | Origen |
|---|---|
| Modelo SmolLM3-3B | Hugging Face · Apache 2.0 |
| Agent Sandbox | kubernetes-sigs · Apache 2.0 |
| Agent Router (ex Envoy AI Gateway) | theagentrouter · Apache 2.0. Incluye su dashboard de Grafana oficial |
| gVisor, Envoy Gateway, KEDA, kube-prometheus-stack, llama.cpp | Proyectos de código abierto, sus licencias respectivas |
