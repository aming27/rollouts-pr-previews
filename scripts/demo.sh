#!/usr/bin/env bash
# Requests to use on stage. Needs scripts/02-port-forwards.sh running.
#   scripts/demo.sh                 -> stable
#   scripts/demo.sh pr-12           -> preview of PR #12
#   scripts/demo.sh pr-12 chain     -> storefront -> orders, with the header (propagation scenario)
#   scripts/demo.sh canary          -> canary of a main-branch rollout (header route managed by Rollouts)
set -euo pipefail
GW=${GW:-http://localhost:8080}
TRACK=${1:-}
H=(); [[ -n "$TRACK" ]] && H=(-H "x-preview: $TRACK")
if [[ "${2:-}" == "chain" ]]; then
  curl -s "${H[@]}" -H "Host: storefront.test.local" "$GW/api/orders" | jq '{storefront: .handledBy.track, orders: .downstream.track, ordersGreeting: .downstream.greeting}'
else
  curl -s "${H[@]}" -H "Host: orders.test.local" "$GW/" | jq
fi
