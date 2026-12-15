# One namespace, N pull requests: header-routed previews with Argo Rollouts

Reference repo for the talk. Each pull request labelled `preview` deploys **only the changed API** next to
the stable version, in the **same namespace** of a shared test cluster. Only requests that carry
`x-preview: pr-<number>` reach it. Everyone else keeps testing against stable.

```
                      ┌──────────────── namespace: orders ────────────────┐
 curl ─▶ Envoy        │  HTTPRoute orders          ─▶ orders-stable (v1)   │
 Gateway ──────────── │  HTTPRoute orders-pr-12    ─▶ orders-pr-12  (PR)   │  match x-preview: pr-12
 (test-gateway)       │  HTTPRoute orders-pr-15    ─▶ orders-pr-15  (PR)   │  match x-preview: pr-15
                      └────────────────────────────────────────────────────┘
       storefront (another namespace) ──▶ calls orders through the gateway; must propagate x-preview
```

| Piece | Role |
|---|---|
| `src/Orders.Api` | .NET 10 minimal API. The same image runs as `orders` and `storefront`. |
| `deploy/chart` | One Helm chart, two modes: **stable** (canary with the Gateway API plugin: header route → analysis → weight) and **preview** (`preview.enabled=true`). |
| `deploy/argocd/apps/orders-previews.yaml` | ApplicationSet with the PullRequest generator: one Application per PR, deleted with the PR. |
| `AnalysisTemplate` / `AnalysisRun` | They gate the preview: the HTTPRoute (sync-wave 2) is only created if the health analysis (wave 1) passes. |
| `.github/workflows/build.yml` | Builds `ghcr.io/<owner>/rollouts-pr-previews/orders:sha-<sha>` for PRs and main. On main it also bumps the test values (GitOps). |

## Run it locally (minikube on WSL2/Linux)

Prerequisites: docker, minikube, kubectl, helm, gh (logged in), jq.

```bash
scripts/00-install-docker.sh        # only if you have no Docker (uses sudo)
scripts/01-cluster-up.sh            # minikube + Envoy Gateway + Argo Rollouts (+ plugin) + Argo CD + root app
scripts/02-port-forwards.sh         # Argo CD :8081, Rollouts dashboard :3100, gateway :8080
scripts/03-kubeconfig-for-windows.sh  # optional: kubeconfig for OpenLens/Freelens on Windows
```

The GHCR package must be **public** so that minikube can pull it without credentials
(GitHub → Packages → `rollouts-pr-previews/orders` → Package settings → Change visibility).

## Demo flow

```bash
scripts/demo.sh                      # stable
git switch -c feat/greeting && sed -i 's/orders v1/orders v2 (PR)/' src/Orders.Api/Program.cs
git commit -am "feat: new greeting" && git push -u origin HEAD
gh pr create --fill --label preview  # ApplicationSet creates orders-pr-<n> (~30 s after the image exists)
scripts/demo.sh pr-<n>               # your preview
scripts/demo.sh                      # everyone else is still on stable
gh pr close <n>                      # preview is torn down
```

### Breaking it on purpose

1. **Header propagation across namespaces**: `scripts/demo.sh pr-<n> chain` shows storefront → orders(pr-n).
   Set `PROPAGATE_PREVIEW_HEADER: "false"` in `deploy/envs/test/storefront.yaml` and the same call
   silently lands on stable orders. Tracing baggage or a mesh fixes it only if *every* hop forwards the header.
2. **Async consumers stealing preview messages**: *(to do)* stable and preview consume from the same queue.
3. **Schema changes**: *(to do)* a preview that migrates the shared database breaks stable for everyone.
4. **A broken PR**: a PR whose `/health` reports `degraded` fails the AnalysisRun, so no HTTPRoute is created and nobody is affected.

## When this beats full ephemeral environments, and when it doesn't

| Header-routed previews win when… | Full ephemeral environments win when… |
|---|---|
| A PR changes one or two stateless HTTP services | A PR changes many services, or the contracts between them |
| Calls are synchronous and you control header propagation | Most traffic is async (queues, events, cron jobs) |
| The data schema is backward compatible | The PR includes destructive migrations |
| Cost and spin-up time matter (one pod vs. a whole stack) | You need full isolation (load tests, chaos, security) |
