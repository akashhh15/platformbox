# Alert runbooks

Each Prometheus alert in
[`gitops/platform/observability/prometheus-rules.yaml`](../../gitops/platform/observability/prometheus-rules.yaml)
has a `runbook_url` annotation pointing to one file in this directory. Start
with the alert name and severity, then follow the diagnosis steps.

## Evidence and scope

- **Runs locally:** alert rules, dashboards, runbooks, and Alertmanager routing
  shape are validated offline. Runtime verification on `kind` is a human task.
- **Validated only on AWS:** Karpenter and Slack webhook delivery require an
  EKS/labeled cluster and human-supplied secrets.
- Commands in runbooks are written for local `kind` first; where AWS behavior
  differs, the runbook calls it out. Local smoke/demo namespaces are `app-local`
  and `app-data`; some AWS/GitOps examples use `app-dev`.

## PrometheusRule alerts (runbook_url contract)

| Alert | Severity | Runbook | Covers |
|---|---|---|---|
| `PlatformBoxApiAvailabilityFastBurn` | critical | [API availability fast burn](api-availability-fast-burn.md) | Fast 5xx burn over 1h/5m against 99.5% availability SLO. |
| `PlatformBoxApiAvailabilitySlowBurn` | warning | [API availability slow burn](api-availability-slow-burn.md) | Slow 5xx burn over 6h/30m against 99.5% availability SLO. |
| `PlatformBoxApiLatencyFastBurn` | critical | [API latency fast burn](api-latency-fast-burn.md) | Fast latency burn against provisional 500 ms / 95% SLO. |
| `PlatformBoxApiLatencySlowBurn` | warning | [API latency slow burn](api-latency-slow-burn.md) | Slow latency burn against provisional 500 ms / 95% SLO. |
| `PlatformBoxPodCrashLooping` | warning | [Pod crash looping](pod-crashlooping.md) | Container restart loops outside system namespaces. |
| `PlatformBoxNodeNotReady` | critical | [Node not ready](node-not-ready.md) | Node Ready condition false for 5m. |
| `PlatformBoxKarpenterProvisioningFailure` | warning | [Karpenter provisioning failure](karpenter-provisioning-failure.md) | Karpenter CloudProvider errors; AWS-only metric, absent on kind. |
| `PlatformBoxArgoCDAppUnhealthy` | warning | [Argo CD app unhealthy](argocd-app-unhealthy.md) | Argo CD app OutOfSync/Degraded/Missing/Unknown. |
| `PlatformBoxPersistentVolumeFillingUp` | warning | [Persistent volume filling](persistent-volume-filling.md) | PVC below 10% free for 10m. |
| `PlatformBoxRolloutAborted` | warning | [Rollout aborted](rollout-aborted.md) | Rollout aborted/degraded/error or reconcile errors. |

## Notification alert names

Argo CD and Argo Rollouts notifications post Alertmanager-format alerts through
the in-cluster Alertmanager webhook. These names are notification payload names,
not PrometheusRule `alertname` values:

| Notification alert name | Source | Runbook |
|---|---|---|
| `ArgoCDSyncFailed` | Argo CD notification trigger `platformbox-sync-failed` | [Argo CD app unhealthy](argocd-app-unhealthy.md) |
| `ArgoCDHealthDegraded` | Argo CD notification trigger `platformbox-health-degraded` | [Argo CD app unhealthy](argocd-app-unhealthy.md) |
| `RolloutAborted` | Argo Rollouts notification trigger `on-rollout-aborted` | [Rollout aborted](rollout-aborted.md) |
| `RolloutAnalysisFailed` | Argo Rollouts notification trigger `on-analysis-run-failed` | [Rollout aborted](rollout-aborted.md) |

On `kind`, Alertmanager uses the chart's null receiver by default; notifications
are delivered to Alertmanager but not forwarded to Slack unless the EKS opt-in
labels and secret are configured (ADR-025, ADR-027).

## Notes

- `PlatformBoxKarpenterProvisioningFailure` has no data on kind because
  Karpenter is an AWS-only component ([ADR-004](../adr/ADR-004-local-substitutes.md)).
- No certificate-expiry alert exists because cert-manager is not deployed; add
  one when TLS/cert-manager is introduced.
- Runbook URLs in Prometheus rules point at `main` on GitHub; keep file names
  stable.
