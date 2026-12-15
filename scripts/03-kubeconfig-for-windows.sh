#!/usr/bin/env bash
# Writes a self-contained kubeconfig for OpenLens/Freelens on Windows.
set -euo pipefail
PROFILE=${PROFILE:-previews}
WIN_USER=${WIN_USER:-$(cmd.exe /c "echo %USERNAME%" 2>/dev/null | tr -d '\r')}
OUT=/mnt/c/Users/$WIN_USER/.kube/minikube-previews.yaml
mkdir -p "$(dirname "$OUT")"
kubectl config view --minify --flatten --context "$PROFILE" > "$OUT"
echo "Written: $OUT"
echo "In OpenLens/Freelens: File > Add Cluster (or Catalog > + > Add from kubeconfig) and pick that file."
