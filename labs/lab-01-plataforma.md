# Lab 1 · Kubernetes como plataforma para IA

**Objetivo:** ver qué recursos ofrece el clúster y entender por qué un pod no arranca cuando pide más de lo que hay, incluida una GPU que no existe.

**Tiempo:** 10 minutos · **Dónde:** 🟢 Ambos

## 1. Qué ofrece cada nodo 🟢

```bash
kubectl get nodes -L workload,sandbox,node.kubernetes.io/instance-type
kubectl describe node <nodo> | grep -A6 "^Allocatable"
```

`Allocatable` es lo que el scheduler puede repartir: la capacidad del nodo menos lo reservado para el sistema.

| | 💻 Local | ☁️ EKS |
|---|---|---|
| Workers | 2 × 4 vCPU / 12 GB | 2 × `m6i.2xlarge` (8 vCPU / 32 GB) |
| Nodo sandbox | Los mismos workers | 1 × `m6i.xlarge` con taint `sandbox.gvisor.dev/runtime` |

## 2. Un pod que pide demasiada memoria 🟢

```bash
kubectl apply -f manifests/01-plataforma/pod-demasiado-grande.yaml
kubectl get pod grande                        # Pending
kubectl describe pod grande | tail -3
```

Resultado esperado:

```
Warning  FailedScheduling  ...  0/3 nodes are available: 3 Insufficient memory.
```

El pod pide 200 GiB. Ningún nodo los tiene, así que queda en `Pending` y nunca arranca.

```bash
kubectl delete -f manifests/01-plataforma/pod-demasiado-grande.yaml
```

## 3. Un pod que pide una GPU 🟢

```bash
kubectl apply -f manifests/01-plataforma/pod-pide-gpu.yaml
kubectl describe pod pide-gpu | grep FailedScheduling
kubectl get nodes -o custom-columns=NODO:.metadata.name,GPU:.status.allocatable.nvidia\\.com/gpu
```

Resultado esperado:

```
0/3 nodes are available: 3 Insufficient nvidia.com/gpu.
NODO         GPU
ia-worker1   <none>
...
```

`nvidia.com/gpu` es un **recurso extendido**: solo existe si un nodo tiene GPU y el *device plugin* de NVIDIA lo anuncia. Sin eso, Kubernetes no sabe qué es una GPU.

```bash
kubectl delete -f manifests/01-plataforma/pod-pide-gpu.yaml
```

> **Por qué no hay GPU en este laboratorio:** en AWS las GPU necesitan una cuota de vCPU tipo G o P aprobada por región. La cuenta del seminario tenía todas las cuotas de aceleradores en 0 y AWS rechazó el aumento. Pide la cuota con semanas de antelación.

## 4. Un pod bien dimensionado 🟢

```bash
kubectl apply -f manifests/01-plataforma/pod-con-recursos.yaml
kubectl get pod bien-dimensionado -o jsonpath='{.status.qosClass}{"\n"}'
kubectl delete -f manifests/01-plataforma/pod-con-recursos.yaml
```

Con `limits.memory` igual a `requests.memory`, el pod no puede usar más memoria de la reservada. Si un modelo carga más de lo previsto, lo mata el OOM killer en vez de quitarle memoria a otros pods.

## Qué has aprendido

- `requests` decide dónde se programa un pod; si no cabe, queda `Pending`.
- Una GPU es un recurso extendido que anuncia un plugin, no algo que Kubernetes conozca de serie.
- Antes de la GPU está la cuota de la nube.
