#!/usr/bin/env bash
# Opens the UIs on localhost (also reachable from Windows thanks to WSL localhost forwarding).
#   Argo CD             http://localhost:8081   (admin / password printed by 01-cluster-up.sh)
#   Rollouts dashboard  http://localhost:3100
#   Test gateway        http://localhost:8080   (send Host: orders.test.local)
set -euo pipefail
LOG=${TMPDIR:-/tmp}/previews-port-forwards.log
pkill -f "kubectl port-forward.*(argocd-server|argo-rollouts-dashboard|test-gateway)" 2>/dev/null || true
kubectl -n argocd               port-forward svc/argocd-server           8081:80   >>"$LOG" 2>&1 &
kubectl -n argo-rollouts        port-forward svc/argo-rollouts-dashboard 3100:3100 >>"$LOG" 2>&1 &
kubectl -n envoy-gateway-system port-forward svc/test-gateway            8080:80   >>"$LOG" 2>&1 &
sleep 2
echo "Port-forwards running (log: $LOG). Stop them with: pkill -f 'kubectl port-forward'"
