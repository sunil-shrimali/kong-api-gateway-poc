#!/usr/bin/env bash
# Deploy POC with two FastAPI services and Kong on Minikube
set -euo pipefail

# Switch Docker daemon to Minikube's internal one so images are automatically available to the cluster
# NOTE: Run this in your terminal, not inside a script if you prefer a persistent environment.
eval $(minikube docker-env)

echo "\n➡️  Building service images"
docker build -t service1:local ./service1

docker build -t service2:local ./service2

echo "\n➡️  Applying Kubernetes manifests for services"
kubectl apply -f k8s/namespace.yaml
kubectl apply -f k8s/service1.yaml
kubectl apply -f k8s/service2.yaml

# Install Kong via Helm (installs CRDs and ingress controller)
# If you don't have helm installed, see https://helm.sh/docs/intro/install/

echo "\n➡️  Installing Kong Ingress Controller via Helm"
helm repo add kong https://charts.konghq.com
helm repo update
helm upgrade --install kong kong/kong \
  --create-namespace --namespace kong \
  --set ingressController.installCRDs=false \
  --set ingressController.ingressClass=kong \
  --set proxy.type=NodePort \
  --set admin.type=NodePort \
  --set env.log_level=debug \                     # proxy container
  --set ingressController.logLevel=debug    

# Wait until Kong gateway & controller pods are Ready (chart version agnostic)

echo "\n⏳ Waiting for Kong pods to become Ready"
# Wait up to 3 minutes for every pod created by the Helm release to be Ready
kubectl wait --for=condition=Ready pod \
  -l app.kubernetes.io/instance=kong \
  -n kong --timeout=180s

echo "\n➡️  Applying Kong configuration (plugins, consumer, ingress)"
# Apply plugins and consumer definitions first
kubectl apply -f k8s/kong-plugins.yaml
kubectl apply -f k8s/kong-consumer.yaml
# Finally, create ingress rules
kubectl apply -f k8s/ingress.yaml

echo "\n✅ POC deployed!"

# Print the proxy URL
NODE_PORT=$(kubectl get -n kong svc kong-kong-proxy -o jsonpath='{.spec.ports[?(@.port==80)].nodePort}')
NODE_IP=$(minikube ip)

echo "\nYou can reach the gateway at: http://${NODE_IP}:${NODE_PORT}"

echo "\nGenerate a JWT for the demo-user (HS256):"
cat <<EOM
Header: {\"alg\":\"HS256\",\"typ\":\"JWT\"}
Payload: {\"iss\":\"demo-key\",\"exp\":$(($(date +%s)+3600))}
Secret: supersecret
EOM
