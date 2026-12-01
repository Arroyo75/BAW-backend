#!/bin/bash
#creates kind cluster and installs BAW infrastructure, run from Git Bash in BAW-backend
set -euo pipefail

cd "$(dirname "$0")/.."

CLUSTER=baw
GATEWAY_API_VERSION=v1.6.3
CILIUM_VERSION=1.20.5
CERT_MANAGER_VERSION=v1.21.3
METRICS_SERVER_VERSION=3.14.0
VAULT_VERSION=0.35.0
ESO_VERSION=2.15.0
ARGOCD_VERSION=10.20.2
PROMETHEUS_STACK_VERSION=94.4.0

step() { echo; echo "=== $1 ==="; }

step "kind cluster"
if kind get clusters | grep -qx "$CLUSTER"; then
  echo "cluster $CLUSTER already exists, skipping"
else
  kind create cluster --config cluster/kind-config.yaml
fi
kubectl config use-context "kind-$CLUSTER"

step "helm repos"
helm repo add cilium https://helm.cilium.io/ >/dev/null 2>&1 || true
helm repo add jetstack https://charts.jetstack.io >/dev/null 2>&1 || true
helm repo add metrics-server https://kubernetes-sigs.github.io/metrics-server/ >/dev/null 2>&1 || true
helm repo add hashicorp https://helm.releases.hashicorp.com >/dev/null 2>&1 || true
helm repo add external-secrets https://charts.external-secrets.io >/dev/null 2>&1 || true
helm repo add argo https://argoproj.github.io/argo-helm >/dev/null 2>&1 || true
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts >/dev/null 2>&1 || true
helm repo update cilium jetstack metrics-server hashicorp external-secrets argo prometheus-community

step "gateway api crds $GATEWAY_API_VERSION"
#required by cilium before install
GW_URL="https://raw.githubusercontent.com/kubernetes-sigs/gateway-api/$GATEWAY_API_VERSION/config/crd/standard"
for crd in gatewayclasses gateways httproutes referencegrants grpcroutes backendtlspolicies tlsroutes; do
  kubectl apply --server-side -f "$GW_URL/gateway.networking.k8s.io_$crd.yaml"
done

step "cilium $CILIUM_VERSION"
helm upgrade --install cilium cilium/cilium --version "$CILIUM_VERSION" \
  --namespace kube-system -f cluster/cilium-values.yaml --wait --timeout 10m
kubectl wait --for=condition=Ready nodes --all --timeout=5m

step "cert-manager $CERT_MANAGER_VERSION"
helm upgrade --install cert-manager jetstack/cert-manager --version "$CERT_MANAGER_VERSION" \
  --namespace cert-manager --create-namespace --set crds.enabled=true --wait
kubectl apply -f k8s/cert-manager/cluster-issuer.yaml

step "metrics-server $METRICS_SERVER_VERSION"
#kind kubelet uses self-signed cert
helm upgrade --install metrics-server metrics-server/metrics-server --version "$METRICS_SERVER_VERSION" \
  --namespace kube-system --set "args={--kubelet-insecure-tls}" --wait

step "vault $VAULT_VERSION (dev mode)"
helm upgrade --install vault hashicorp/vault --version "$VAULT_VERSION" \
  --namespace vault --create-namespace \
  --set server.dev.enabled=true --set injector.enabled=false --wait

step "external-secrets $ESO_VERSION"
helm upgrade --install external-secrets external-secrets/external-secrets --version "$ESO_VERSION" \
  --namespace external-secrets --create-namespace --wait

step "kube-prometheus-stack $PROMETHEUS_STACK_VERSION"
#release name must stay "monitoring", ServiceMonitor selects on it
helm upgrade --install monitoring prometheus-community/kube-prometheus-stack --version "$PROMETHEUS_STACK_VERSION" \
  --namespace monitoring --create-namespace --wait --timeout 10m

step "argo cd $ARGOCD_VERSION"
helm upgrade --install argocd argo/argo-cd --version "$ARGOCD_VERSION" \
  --namespace argocd --create-namespace --set dex.enabled=false --set notifications.enabled=false --wait

step "frontend image"
#no registry for frontend yet (stage 2)
if docker image inspect baw-frontend:latest >/dev/null 2>&1; then
  kind load docker-image baw-frontend:latest --name "$CLUSTER"
else
  echo "WARNING: baw-frontend:latest not found locally, frontend pod will not start"
fi

step "argo cd application"
kubectl apply -f k8s/argocd/baw-application.yaml

echo
echo "Done. Next: seed Vault with scripts/vault-seed.sh, then watch: kubectl get pods -n baw -w"
