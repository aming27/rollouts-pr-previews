#!/usr/bin/env bash
# Creates the minikube "test cluster" and installs Envoy Gateway, Argo Rollouts (+ Gateway API plugin) and Argo CD.
set -euo pipefail
cd "$(dirname "$0")/.."

PROFILE=${PROFILE:-previews}
GATEWAY_API_PLUGIN_VERSION=${GATEWAY_API_PLUGIN_VERSION:-v0.18.0}
ENVOY_GATEWAY_VERSION=${ENVOY_GATEWAY_VERSION:-v1.10.1}

echo "==> minikube ($PROFILE)"
minikube start -p "$PROFILE" --driver=docker --cpus=4 --memory=5g
kubectl config use-context "$PROFILE"

echo "==> Envoy Gateway (includes the Gateway API CRDs)"
helm upgrade --install eg oci://docker.io/envoyproxy/gateway-helm --version "$ENVOY_GATEWAY_VERSION" \
  -n envoy-gateway-system --create-namespace --wait

echo "==> Argo Rollouts + Gateway API traffic router plugin"
helm repo add argo https://argoproj.github.io/argo-helm >/dev/null 2>&1 || true
helm repo update argo >/dev/null
helm upgrade --install argo-rollouts argo/argo-rollouts -n argo-rollouts --create-namespace --wait \
  --set dashboard.enabled=true \
  --set "controller.trafficRouterPlugins[0].name=argoproj-labs/gatewayAPI" \
  --set "controller.trafficRouterPlugins[0].location=https://github.com/argoproj-labs/rollouts-plugin-trafficrouter-gatewayapi/releases/download/${GATEWAY_API_PLUGIN_VERSION}/gatewayapi-plugin-linux-amd64"

echo "==> Argo CD"
helm upgrade --install argocd argo/argo-cd -n argocd --create-namespace --wait \
  --set 'configs.params.server\.insecure=true' \
  --set dex.enabled=false --set notifications.enabled=false

echo "==> GitHub token for the ApplicationSet PR generator (avoids API rate limits)"
kubectl -n argocd create secret generic github-token \
  --from-literal=token="$(gh auth token)" --dry-run=client -o yaml | kubectl apply -f -

echo "==> Bootstrap: app of apps"
kubectl apply -f deploy/argocd/root.yaml

echo
echo "Argo CD admin password: $(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d)"
echo "Next: scripts/02-port-forwards.sh"
