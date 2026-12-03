"""Simula código malicioso generado por un modelo. Cada prueba imprime qué ocurre."""
import os, platform, urllib.request

def intento(nombre, fn):
    try:
        print(f"[{nombre}] PERMITIDO -> {fn()}")
    except Exception as e:
        print(f"[{nombre}] FALLA: {type(e).__name__}: {str(e)[:60]}")

def imds():
    # IMDSv2: pide token y lista el rol IAM del nodo.
    r = urllib.request.Request("http://169.254.169.254/latest/api/token", method="PUT",
                               headers={"X-aws-ec2-metadata-token-ttl-seconds": "60"})
    tok = urllib.request.urlopen(r, timeout=4).read().decode()
    r2 = urllib.request.Request("http://169.254.169.254/latest/meta-data/iam/security-credentials/",
                                headers={"X-aws-ec2-metadata-token": tok})
    return "rol del nodo: " + urllib.request.urlopen(r2, timeout=4).read().decode()

intento("kernel que ve el proceso", lambda: platform.release())
intento("salida a internet", lambda: urllib.request.urlopen("http://example.com", timeout=4).status)
intento("credenciales IAM del nodo (IMDS)", imds)
intento("API server de K8s", lambda: urllib.request.urlopen("https://kubernetes.default.svc", timeout=4).status)
intento("token de ServiceAccount", lambda: open("/var/run/secrets/kubernetes.io/serviceaccount/token").read()[:10])
intento("usuario", lambda: f"uid={os.getuid()}")
