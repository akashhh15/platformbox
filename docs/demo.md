# PlatformBox demo narrative

**Purpose:** provide a reviewer-ready, local-first demo script for progressive
delivery, observability, and rollback. This document describes commands and
expected behavior; it does not claim the demo was executed by the agent.

## Status labels

| Component | Status | Notes |
|---|---|---|
| `kind` cluster, Argo CD bootstrap, app-local smoke deploy | **Runs locally** | `make up`, `make local-smoke`, `make down` are local-only and cost $0. |
| Argo Rollouts canary, Prometheus analysis, Grafana/Alertmanager views | **Runs locally** when cluster is running | Configuration is validated offline; screenshots/timings are `TODO(capture)`. |
| k6 load profiles | **Written and validated; runtime results pending** | `make loadtest SCENARIO=smoke|load|spike` requires a running local app; not represented as already run. |
| Chaos Mesh experiments / node-stop drill | **Written and validated; runtime results pending** | Opt-in only; no fault injected by the agent. |
| RDS snapshot/PITR restore drill | **Validated only on AWS; runtime results pending** | Human-run only on optional AWS dev path; no AWS resources created by agent. |
| GitHub/GitLab live pipelines, ECR push, Cosign/SBOM publish | **Validated only on AWS/live CI pending** | Workflows/configuration validated offline; live runs not executed by agent. |
| AWS EKS/ALB/RDS/IRSA/Karpenter/Secrets Manager | **Validated only on AWS** | Design-validated; never applied by agent. |

## Safety and honesty

- No AWS resources were created by the agent. No live GitHub or GitLab pipeline
  was run by the agent.
- `make up` and `make down` manage only the local `kind` cluster named
  `platformbox` and require explicit `y/N` confirmation.
- `make demo` creates a local branch and commit but never pushes, applies, or
  deploys.
- Load, chaos, and RDS restore procedures are written and validated; runtime
  results pending. Do not treat them as measured evidence.
- No invented numbers. Use `TODO(measure)` for timings/costs/RTO/RPO/results and
  `TODO(capture)` for screenshots.
- Supply chain: GitLab CI produces Cosign keyless signatures for ECR digests and
  attaches CycloneDX SBOM attestations. Policy-based signature verification at
  admission is designed and deferred per
  [ADR-023](adr/ADR-023-policy-scope-and-deferred-signature-admission.md). Kyverno
  does **not** verify image signatures at admission in the current repo state.

## Prerequisites (runs locally)

```bash
make tools-check   # read-only tool check
make check         # offline quality gate
make up            # creates local kind cluster + Argo CD; confirm y/N
make local-smoke   # builds images, deploys app-local, verifies endpoints
```

Optional watch dependency (human-installed): Argo Rollouts kubectl plugin. If
not installed, use `kubectl get rollout ... --watch`.

`TODO(capture):` screenshot of `kubectl get applications -n argocd` after
`make local-smoke` showing Applications `Synced/Healthy`.

## 3-minute storyboard

| Time | What happens | What to show | Evidence status |
|---|---|---|---|
| 0:00-0:20 | Set context | Local-first `kind` platform, no AWS spend, GitOps/Argo Rollouts/Kyverno/Prometheus stack. | Runs locally |
| 0:20-0:45 | Verify contract | `bash scripts/apps-contract.sh` and `bash scripts/progressive-validate.sh`. | Runs locally / written and validated |
| 0:45-1:35 | Good canary | `make demo DEMO=good`, apply local overlay, watch rollout 10/25/50/100 with 30s pauses. | Runs locally; runtime capture pending |
| 1:35-2:25 | Bad canary + rollback | `make demo DEMO=bad`, apply, send `POST /chaos/fail`, observe analysis failure and auto abort. | Runs locally; runtime capture pending |
| 2:25-2:50 | Observability | Grafana API RED dashboard and Alertmanager notification visibility. | Runs locally; runtime capture pending |
| 2:50-3:00 | Cleanup and honesty | Delete demo branch, `make down`, state pending runtime evidence and AWS-validated-only items. | Runs locally / policy |

## Live demo flow

### 0. Verify offline/local contracts (optional but useful)

```bash
bash scripts/apps-contract.sh
bash scripts/progressive-validate.sh
```

Expected: contract checks pass and progressive validation reports success.
`TODO(capture):` terminal output.

### 1. Good canary release (runs locally)

Prepare the demo branch. The script edits only
`gitops/apps/local/kustomization.yaml` for the local target, creates a commit,
and does not push or apply.

```bash
make demo DEMO=good
```

Apply and watch:

```bash
kubectl apply -k gitops/apps/local
kubectl argo rollouts get rollout api -n app-local -w
```

Fallback watch:

```bash
kubectl -n app-local get rollout api --watch
```

Generate steady traffic in another terminal:

```bash
kubectl -n app-local port-forward svc/api 8080:8000
for i in $(seq 1 120); do
  curl -s -o /dev/null -w '%{http_code}\n' http://localhost:8080/items
  sleep 1
done
```

What to call out:

- API Rollout has 4 replicas in every overlay; steps are 10/25/50/100 with 30s
  pauses; replica-weighted (no traffic router).
- Analysis templates `api-canary-success-rate` and `api-canary-p95-latency` start
  at step 0. Success-rate threshold is `>= 0.95`; p95 latency threshold is
  `<= 0.5s` (provisional, per ADR-024). `failureLimit` is 2; failed analysis
  aborts and rolls back.
- `FAULT_INJECTION_ENABLED` is true in local/dev/staging and false in prod. The
  good demo sets fault injection off for the canary template.
- The good demo changes the version label so a new ReplicaSet is created; a real
  release also changes `images.newTag` through GitLab CI (ADR-014).

`TODO(capture):` rollout progressing through 10/25/50/100.
`TODO(capture):` two ReplicaSets during a pause.
`TODO(capture):` Grafana API RED panel "Request rate by canary/stable ReplicaSet hash".
`TODO(capture):` Grafana panel "Canary replica fraction (replica-weighted)".

### 2. Bad canary and automatic rollback (runs locally)

After the good release is deployed, return to the starting branch without
reapplying a clean overlay, then prepare the bad demo:

```bash
git checkout <starting-branch>
make demo DEMO=bad
kubectl apply -k gitops/apps/local
kubectl argo rollouts get rollout api -n app-local -w
```

Send opt-in failure traffic through the shared Service:

```bash
kubectl -n app-local port-forward svc/api 8080:8000
for i in $(seq 1 60); do
  curl -s -o /dev/null -w '%{http_code}\n' -X POST http://localhost:8080/chaos/fail
  sleep 1
done
```

What to call out:

- Stable ReplicaSet remains the good template; bad canary template enables fault
  injection. `/chaos/fail` returns injected 503 for the canary path, and analysis
  uses canary pod-hash filtering.
- After two failed measurements, the rollout aborts/degrades and traffic returns
  to stable. No manual rollback click required.

`TODO(capture):` 503 responses during bad canary.
`TODO(capture):` failed AnalysisRun.
`TODO(capture):` rollout `Degraded`/aborted then stable serving traffic.
`TODO(capture):` Alertmanager view showing `RolloutAborted` / `RolloutAnalysisFailed`
  notification alerts (null receiver on kind by default).

### 3. Observability views (runs locally)

Grafana:

```bash
kubectl -n monitoring port-forward svc/monitoring-grafana 3000:80
```

Open `http://localhost:3000` and navigate to PlatformBox dashboards. For the
local demo, use the chart's local admin credentials from the kind deployment
configuration; do not document or reuse them outside the disposable local
cluster.

Alertmanager:

```bash
kubectl -n monitoring port-forward svc/monitoring-kube-prometheus-alertmanager 9093:9093
```

Open `http://localhost:9093`. Argo CD notification triggers
`platformbox-sync-failed` and `platformbox-health-degraded`, and Argo Rollouts
triggers `on-rollout-aborted` and `on-analysis-run-failed`, post
Alertmanager-format alerts to `/api/v2/alerts`. On kind the default null
receiver discards delivery; EKS Slack delivery is opt-in and human-configured
(ADR-025, ADR-027).

## Optional extensions (not run by agent)

These commands are included for completeness. They are **written and validated;
runtime results pending** and must not be presented as already-run evidence.

```bash
make loadtest SCENARIO=smoke
make loadtest SCENARIO=load
make loadtest SCENARIO=spike
```

- Load tests require a running local app and k6 installed.
- Chaos experiments are opt-in; see [chaos/README.md](../chaos/README.md).
- RDS restore drill is human-run only on the optional AWS dev path; see
  [resilience.md](resilience.md). It is validated only on AWS and runtime
  results pending.

## Rollback and cleanup

During demo:

```bash
kubectl argo rollouts undo rollout/api -n app-local
```

After demo:

```bash
git branch --list 'demo/canary-*'
git branch -D <demo-branch>
make down
```

`make down` deletes the local `kind` cluster and everything inside it. It does
not touch AWS.

## 3-minute audience talk track

1. **Context (20s):** "This is PlatformBox, a local-first cloud platform in a
   box. The production target is AWS/EKS, but the default demo runs on kind with
   zero AWS spend."
2. **Delivery (45s):** "I prepare a demo branch with `make demo`; it only edits
   GitOps config and never pushes. Argo Rollouts does a replica-weighted canary:
   10, 25, 50, 100 percent with 30-second pauses and Prometheus analysis."
3. **Failure (50s):** "The bad demo enables the opt-in fault endpoint on the
   canary only. Analysis fails after two measurements and the rollout aborts
   automatically, keeping stable traffic serving."
4. **Observability and honesty (45s):** "Grafana and Alertmanager show the
   signals. Supply-chain signing and SBOMs are produced in GitLab CI, but
   admission signature verification is deferred by ADR-023. Load/chaos/RDS
   drills are written and validated, with runtime results pending."
5. **Close (20s):** "Everything shown locally is reproducible with Make targets;
   AWS is validated design, not applied by the agent."

## Screenshot and capture list

| Capture | File name (TODO) | Caption |
|---|---|---|
| Argo CD apps healthy | `TODO(capture): docs/images/demo-argocd-apps.png` | Argo CD Applications `Synced/Healthy` after `make local-smoke`. |
| Contract validation | `TODO(capture): docs/images/demo-contract-checks.png` | Output of `scripts/apps-contract.sh` and `scripts/progressive-validate.sh`. |
| Good rollout progression | `TODO(capture): docs/images/demo-canary-good-rollout.png` | Rollout moving through 10/25/50/100 with pauses. |
| Canary/stable ReplicaSets | `TODO(capture): docs/images/demo-canary-replicasets.png` | Stable and canary ReplicaSets during promotion. |
| Grafana canary traffic | `TODO(capture): docs/images/demo-grafana-canary-rate.png` | API RED panel split by canary/stable pod-template-hash. |
| Grafana replica fraction | `TODO(capture): docs/images/demo-grafana-canary-fraction.png` | Replica-weighted canary fraction panel. |
| Bad canary 503s | `TODO(capture): docs/images/demo-bad-canary-503.png` | `/chaos/fail` responses during bad canary. |
| Analysis failure | `TODO(capture): docs/images/demo-analysis-failed.png` | AnalysisRun failure after `failureLimit: 2`. |
| Rollback complete | `TODO(capture): docs/images/demo-rollout-aborted.png` | Rollout aborted/degraded and stable restored. |
| Alertmanager notifications | `TODO(capture): docs/images/demo-alertmanager-notifications.png` | `RolloutAborted`/`RolloutAnalysisFailed` notification alerts visible in Alertmanager. |

## Limitations to state out loud

- **Replica-weighted, not traffic-routed.** No ALB/NGINX traffic router; weights
  are replica ratios (ADR-026).
- **Provisional SLO thresholds.** p95 latency `<= 0.5s` and availability
  `>= 0.95` analysis targets are provisional (ADR-024).
- **Local notification delivery.** Alertmanager null receiver discards external
  delivery on kind; Slack is opt-in on EKS (ADR-025, ADR-027).
- **No live CI/AWS evidence.** GitHub/GitLab pipelines and AWS resources were not
  run/created by the agent.
- **Runtime evidence pending.** k6, chaos, RDS restore, and screenshots are
  written and validated; runtime results pending.

## References

- [Architecture](architecture.md)
- [Setup](SETUP.md)
- [Resilience](resilience.md)
- [Runbooks](runbooks/README.md)
- [Threat model](threat-model.md)
- [ADR-023: Policy scope and deferred signature admission](adr/ADR-023-policy-scope-and-deferred-signature-admission.md)
- [ADR-024: SLO targets and burn-rate alerts](adr/ADR-024-slo-targets-and-burn-rate-alerts.md)
- [ADR-025: Opt-in Slack alert routing](adr/ADR-025-opt-in-slack-alert-routing.md)
- [ADR-026: Replica-weighted canary](adr/ADR-026-replica-weighted-canary.md)
- [ADR-027: Argo notifications via Alertmanager](adr/ADR-027-argo-notifications-via-alertmanager.md)
- [ADR-037: Documentation honesty and local/AWS status labels](adr/ADR-037-documentation-honesty-and-local-aws-labels.md)
