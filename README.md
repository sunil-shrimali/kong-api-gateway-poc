# FastAPI + Kong Gateway POC on Minikube

This project shows a **minimal, fully-local** micro-services stack:

* **`service1`** and **`service2`** – two independent [FastAPI](https://fastapi.tiangolo.com/) applications
* **Kong Ingress Controller** acting as API-Gateway inside the cluster  
  * Secured by **JWT authentication** + **ACL** plugins (tokens can be issued by **Keycloak**)  
* **Keycloak** (`k8s/keycloak.yaml`) – optional local identity provider
* **Minikube** runs the cluster and exposes Kong via a NodePort
* **No Docker Hub** – application images are built directly into the Minikube Docker daemon

---

## Prerequisites

| Tool | Notes |
|------|-------|
| **Minikube** | v1.30+ recommended (any driver) |
| **kubectl** | should point to the Minikube context |
| **Docker CLI** | used to build images into Minikube’s internal registry |
| **Helm** | installs Kong charts |
| Linux/macOS/WSL2 | commands below assume a POSIX shell |

> **Tip** – On Windows PowerShell wrap commands in back-ticks or adapt as needed.

---

## 1  Start Minikube

```bash
minikube start
```

> You can add flags like `--memory 4096 --cpus 4` depending on your machine.

---

## 2  Point Docker to Minikube’s daemon

This makes any `docker build` instantly available inside the cluster – no external registry required.

```bash
eval $(minikube docker-env)
```

To undo later run `eval $(minikube docker-env --unset)`.

---

## 3  Deploy everything (builds + manifests)

From the project root run:

```bash
chmod +x scripts/deploy.sh
./scripts/deploy.sh
```

What the script does:

1. Builds `service1:local` and `service2:local` images.  
2. Creates namespace **`apps`** and deploys both services (Deployment + Service).  
3. Installs **Kong Ingress Controller** via Helm (namespace `kong`).  
4. Configures two Kong plugins: JWT + ACL.  
5. Creates a **consumer** (`demo-user`) belonging to ACL group `trusted` with HS256 credentials.  
6. Applies an **Ingress** that routes:  
   * `/service1` → _service1_  
   * `/service2` → _service2_  
7. (Optional) Deploys **Keycloak** by applying `k8s/keycloak.yaml`.

The full installation usually completes in ~2–3 minutes.

---

## 4  Get the Gateway URL

At the end of the script you’ll see something like:

```
You can reach the gateway at: http://192.168.49.2:32737
```

*`192.168.49.2`* is the Minikube VM IP, *`32737`* the NodePort chosen for Kong.

You can also fetch it manually:

```bash
export NODE_IP=$(minikube ip)
export NODE_PORT=$(kubectl get -n kong svc kong-proxy \
  -o jsonpath='{.spec.ports[?(@.port==80)].nodePort}')

export GATEWAY_URL="http://${NODE_IP}:${NODE_PORT}"
```

---

## 5  Generate a JWT for `demo-user`

The consumer was provisioned with:

* **key** `demo-key`
* **secret** `supersecret`
* algorithm **HS256**

Python example (requires `python-jose`):

```python
from jose import jwt
import time, requests, os

payload = {
    "iss": "demo-key",            # matches `key`
    "exp": int(time.time()) + 3600  # 1-hour expiry
}

token = jwt.encode(payload, "supersecret", algorithm="HS256")
print(token)
```

Save the output into `$TOKEN`:

```bash
export TOKEN="<PASTE_JWT_HERE>"
```

---

## 6  Call the services through Kong

```bash
curl -H "Authorization: Bearer $TOKEN" \
     "$GATEWAY_URL/service1"
# {"message":"Hello from service 1"}

curl -H "Authorization: Bearer $TOKEN" \
     "$GATEWAY_URL/service2"
# {"message":"Hello from service 2"}
```

If the token is missing or invalid Kong replies with `401 Unauthorized`. If the consumer is not in ACL group `trusted` a `403 Forbidden` is returned.

---

## 7  Cleanup (optional)

```bash
helm uninstall kong -n kong
kubectl delete namespace apps kong
```

Or tear down the whole cluster:

```bash
minikube delete
```

---

## Project Structure (reference)

```text
kong-v1/
├── service1/                # FastAPI app 1
│   ├── Dockerfile
│   ├── main.py
│   └── requirements.txt
├── service2/                # FastAPI app 2
│   └── ...
├── k8s/                     # All Kubernetes manifests
│   ├── namespace.yaml
│   ├── service1.yaml
│   ├── service2.yaml
│   ├── kong-plugins.yaml
│   ├── kong-consumer.yaml
│   ├── keycloak.yaml
│   └── ingress.yaml
├── scripts/
│   └── deploy.sh            # one-shot installer
└── README.md (this file)
```

Enjoy exploring Kong Gateway with FastAPI! 🎉
