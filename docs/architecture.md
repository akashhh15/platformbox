# Application delivery architecture

**Purpose.** This document describes the current repository: how the manifests
are organised, how an image promotion reaches each environment, what runs in
the local `kind` demo, what is only validated on AWS, and where the remaining
risks are. It is a statement of code, not a wish list. Every component is
labelled **runs locally** or **validated only on AWS**. No EKS cluster was
created and no AWS spend occurred.

**How to verify the claims.** `make check` runs static validation;
`make local-up` and `make local-smoke` provide runtime evidence on `kind`.
`scripts/gitops-validate.sh` renders every overlay and prints resource counts,
`scripts/apps-contract.sh` asserts the workload contract across all four
overlays, `promtool` checks the rules, `kyverno test` checks the policies, and
`terraform test` checks the AWS modules with mock providers. `scripts/check-docs.sh`
checks relative links, `make` targets and script paths referenced by Markdown;
it is a documentation integrity gate and ran successfully in the final
`make check` for this phase. Anything needing AWS is labelled design-only and
was never executed. See [ADR-020](adr/ADR-020-offline-contract-evidence.md).

## Diagrams

### Platform layers (runs locally)

```mermaid
flowchart TD
  ROOT[Argo CD root app: gitops/bootstrap/root-app.yaml] --> PLAT[gitops/platform]
  PLAT --> CORE[ingress-nginx 4.11.3, ESO 2.15.0, Kyverno 3.10.0, policies]
  PLAT --> OBS[monitoring 65.8.1, logging 2.10.2, observability, OpenCost 2.5.35]
  PLAT --> ROLL[Argo Rollouts 2.38.0]
  PLAT --> SETS[ApplicationSets: apps, karpenter, aws-secrets, slack, chaos]
  SETS -.->|EKS-labelled cluster only| DEV[dev Application]
  SETS -.->|EKS-labelled cluster only| STG[staging Application]
  SETS -.->|EKS-labelled cluster only| PROD[prod Application - manual sync]
  DEV --> BASE[gitops/apps/base - 24 resources]
  STG --> BASE
  PROD --> BASE
  LOCAL[scripts/local-smoke.sh] --> LOC[gitops/apps/local + local-data]
  LOC --> BASE
```

The root Application uses project `default`, source
`https://github.com/akashhh15/platformbox.git`, `targetRevision: main`, path
`gitops/platform`, automated prune and self-heal, and `CreateNamespace=true`.
While a review branch exists on `origin`, `scripts/local-up.sh` patches the
root Application to follow that branch so the checkout under test is what gets
deployed (ADR-013). `local-up` installs the Argo CD chart `10.18.2` with Dex
disabled and larger repo-server timeouts, then applies AppProjects and the root
Application. Local data and apps are applied directly by `local-smoke`, not by
the cluster-gated ApplicationSets.

### Delivery path (design; only the local portion runs here)

```mermaid
sequenceDiagram
  participant GH as GitHub
  participant GHA as GitHub Actions
  participant GL as GitLab CI
  participant Git as gitops overlay
  participant Argo as Argo CD
  GH->>GHA: pull request checks (offline-validated here)
  GH->>GL: mirror main (human token, not run here)
  GL->>GL: Buildah, Trivy, Syft SBOM, Cosign keyless sign (written, not run here)
  GL->>Git: manual write-back of immutable tag [skip ci]
  Git->>Argo: ApplicationSet generates dev/staging (auto) and prod (manual)
  Argo->>Argo: Rollouts canary + Prometheus analysis
```

## Kustomize structure

| Path | Purpose |
|---|---|
| `gitops/apps/base` | 24 shared resources for all environments |
| `gitops/apps/overlays/dev` | Namespace `app-dev`, API 4 / worker 1 / frontend 1, smaller resources, fault injection on |
| `gitops/apps/overlays/staging` | Namespace `app-staging`, base replicas (4/2/2), fault injection on |
| `gitops/apps/overlays/prod` | Namespace `app-prod`, API 4 / worker 3 / frontend 3, larger resources, fault injection off, manual sync |
| `gitops/apps/local` | kind-only overlay: local images, nginx ingress class, fake secret store |
| `gitops/apps/local-data` | kind-only PostgreSQL and Redis in namespace `app-data` |

The base contains 7 NetworkPolicies plus 10 API resources (ServiceAccount,
Service, Rollout, 2 AnalysisTemplates, Ingress, ServiceMonitor, HPA, PDB,
ExternalSecret), 7 worker resources and 6 frontend resources. Each overlay adds
a Namespace; `local` also adds a SecretStore. All app workloads carry standard
`app.kubernetes.io/*` labels, startup/liveness/readiness probes, requests and
limits, a PDB, an HPA and topology spread constraints.

The API Rollout declares `setWeight` steps of 10, 25, 50 and 100 with a
30-second pause after each and four replicas in every overlay. There is no
traffic router, so Argo Rollouts approximates each weight with replica counts:
one canary pod is 25% and two are 50%. The split is best-effort, not exact
(ADR-026). Background analysis starts at step 0 with two templates: success rate
`>= 0.95` and p95 `<= 0.5s`. Both values are provisional. Two failed
measurements abort the rollout and return to the stable ReplicaSet. `FAULT_INJECTION_ENABLED`
is `true` in dev, staging and local, and `false` in prod.

## Promotion model

| Stage | Sync | Who changes the image tag | Runs locally? |
|---|---|---|---|
| dev | Argo CD automated, prune + self-heal | GitLab CI write-back (manual job) | No: ApplicationSet requires an EKS-labelled cluster |
| staging | Argo CD automated, prune + self-heal | Same write-back commit as dev | No: same cluster selector |
| prod | Manual Argo CD sync | Human copies the verified staging tag into the prod overlay | No: same cluster selector |
| local | Applied by `make local-smoke` | Locally built `platformbox-*:local` images | Yes |

Dev and staging use the same generated commit, so staging receives the same
artefact that was written to dev. **There is no dev-health gate in the
manifests**: staging does not wait for dev to become Healthy before syncing.
Prod never auto-syncs: a human must both update the overlay and click **SYNC**.
CI edits only `images.newTag` with pinned Kustomize 5.8.3 (ADR-014); `latest` is
never used. On kind there is no cluster Secret, so the ApplicationSets generate
no dev/staging/prod Applications; `local-smoke` applies the local overlays
directly (ADR-015).

## Network

The base NetworkPolicies are default-deny ingress and egress plus explicit
allows: DNS to `kube-system`, ingress-controller traffic from `ingress-nginx`,
frontend → API on 8000, API/worker → `app-data` on 5432/6379, and Prometheus
scrapes from `monitoring` on 8000/8001. `app-data` has its own default-deny plus
allows from labelled app namespaces. These policies are rendered and validated
locally; their `namespaceSelector` values are rewritten by each overlay.

Ingress resources use the `alb` class and ALB annotations (internet-facing,
`target-type: ip`, health-check path) in the base. The local overlay patches
the class to `nginx`. There are **no hosts, TLS secrets, ACM certificate ARNs or
ExternalDNS manifests** in the repository; domain and certificate are a human
input for the AWS path, not an applied feature. The AWS path additionally needs
an `ipBlock` allow for the VPC CIDR so ALB traffic reaches pods; that value is a
human task in [docs/SETUP.md](SETUP.md) and is not guessed here.

## IAM and OIDC

No static AWS credentials are committed. GitHub Actions use OIDC with role trust
scoped to repository, branch and environment; GitLab CI requests an OIDC token
and exchanges it for short-lived STS credentials in
`scripts/gitlab-aws-oidc.sh`. IRSA is the chosen pod identity mechanism (ADR-006),
with EKS Pod Identity recorded as the alternative. EKS access entries replace
`aws-auth`; IMDSv2 is required on nodes.

Two IAM facts are open, not working evidence:

- `.gitlab-ci.yml` requests `aud: sts.amazonaws.com`, but the GitLab OIDC
  provider in `infra/bootstrap/main.tf` sets `client_id_list = ["https://gitlab.com"]`
  and the ECR role trust requires `gitlab.com:aud = "https://gitlab.com"`.
  This mismatch must be verified and fixed by a human before an ECR push can
  work; no push was attempted here.
- The AWS `ClusterSecretStore` in `gitops/platform/aws-secrets-store` hardcodes
  `region: ap-south-1`. It is EKS-gated, so kind never receives it, but the
  region should become a human-supplied value for other regions.

## CI/CD

Seven GitHub Actions workflows exist: `terraform-ci` (format, Trivy config,
init/validate, TFLint, Checkov, plan, Infracost diff and cost guardrail),
`terraform-apply` (push to `main`, `dev` environment approval, then apply),
`drift-detection` (daily plan and issue on drift), `gitops-validate` (Kustomize,
kubeconform, Kyverno, promtool, `k6 inspect`, Helm lint), `security` (Gitleaks,
actionlint, dependency review, CodeQL), `mirror-to-gitlab` and `pr-title`. Actions
are pinned by commit SHA, with top-level and job-level `permissions` and
concurrency groups. They were checked with `scripts/validate-workflows.sh` and
`actionlint`; **no live GitHub run occurred in this session**.

GitLab CI defines stages `lint → test → build → scan → sign → publish →
deploy-gitops`. Buildah pushes immutable short-SHA tags to ECR; Trivy scans the
filesystem and image; Syft produces a CycloneDX SBOM; **Cosign keyless signs the
image digest and attests the SBOM**; `release.json` records the digest per
service. The manual `deploy-gitops-dev` job runs `scripts/gitops-write-back.sh`
to update the dev overlay in GitHub with `[skip ci]`; it does not touch a
cluster. Argo CD is the only deployer. The GitLab pipeline was not run here and
needs human-supplied variables and roles; see the OIDC mismatch above.

Tool pins are recorded in [docs/VERSIONS.md](VERSIONS.md) and
`scripts/tool-versions.env`: Terraform 1.17.2, Kustomize 5.8.3, Helm 4.3.2,
kind 0.33.0, kubeconform 0.8.0, Kyverno CLI 1.20.0, promtool 3.16.0, k6 2.4.0,
Trivy 0.76.2, Gitleaks 8.30.1, Cosign 3.1.4, Syft 1.57.2 and Infracost 0.10.50.
Infracost uses `INFRACOST_CLI_AUTHENTICATION_TOKEN`; values in
`infracost-usage.yml` are assumptions, not measurements. Cost guardrail warns at
10% and blocks at 25% monthly increase.

## Data

Locally, PostgreSQL `16.4-alpine` and Redis `7.4-alpine` run in `app-data` on
`emptyDir`, so `make down` loses all data. The API uses a Postgres `items` table
and a Redis cache with a 300-second expiry; the worker consumes a Redis list
`platformbox:jobs` with placeholder processing. On the AWS path, RDS for
PostgreSQL is defined in `infra/modules/rds` with 7-day backups, encryption,
final snapshot and deletion protection; prod requests Multi-AZ, dev does not.
No RDS instance was created. Secrets come from fake ExternalSecrets locally and
from AWS Secrets Manager through ESO on EKS. No secret value or role ARN is in
Git.

## Security and policy

Seven CEL `ValidatingPolicy` resources are defined: labels, no `latest`,
resources, non-root and probes (broad match, including `app-local` and
`app-data`), plus container hardening and host-access restrictions (narrow
match, `app-dev`/`app-staging`/`app-prod` only). All seven use
`validationActions: ["Deny"]`: there is **no audit-first stage**. There is no
`verifyImages` rule and no `ImageValidatingPolicy`. **Signature verification at
admission is designed and deferred (ADR-023); Kyverno does not verify
signatures today.** The 35 offline policy tests in `make test` cover pass, fail
and out-of-scope cases.

Containers run as non-root, with a read-only root filesystem, dropped ALL
capabilities, no privilege escalation and seccomp `RuntimeDefault`; hardening
is declared in the manifests and enforced by Kyverno in app namespaces.
Application namespaces enforce Pod Security Standards `restricted`; `app-data`
uses `baseline` because the pinned PostgreSQL image writes its data directory
as uid 999 (ADR-017). Dockerfiles pin base images by tag, not digest; CI images
are digest-pinned. The Grafana admin password `platformbox` in
`gitops/platform/monitoring.yaml` is a local demo-only value.

## Observability and SLOs

Prometheus, Grafana and Loki run locally. Seven dashboards exist: cluster
overview, nodes/Karpenter, Argo CD, API RED, worker queue, Kyverno and cost by
namespace. ServiceMonitors cover API, worker, Argo CD controller, Rollouts
controller and Kyverno; OpenCost and Karpenter charts create their own. The
Karpenter panels have no data on kind because no Karpenter component runs
there. Prometheus retains 30 days; Loki retains 168 hours with the compactor,
and neither has persistence locally.

There are 12 recording rules, 4 SLO burn alerts and 6 platform alerts; **every
alert has a `runbook_url` and a runbook under [docs/runbooks/](runbooks/)**.
The availability SLO is 99.5% over 30 days (0.5% error budget); fast burn needs
both 1h and 5m ratios above `14.4 × 0.005 = 0.072`, slow burn needs both 6h and
30m ratios above `6 × 0.005 = 0.03`. The latency SLO is provisional at 95%
under 500 ms with corresponding thresholds 0.72 and 0.30; `TODO(measure):`
replace with observed k6 baselines and update ADR-024. `scripts/observability-validate.sh`
extracts the rule spec, runs `promtool check rules` and `promtool test rules`
(7 tests), validates dashboard JSON and checks alert metadata and runbook links.

Alertmanager keeps the chart's null receiver on kind. Slack is generated only
for EKS clusters labelled `platformbox.io/slack-alerting: "true"` via an
ApplicationSet that reads the webhook from Secrets Manager (ADR-025). Argo CD
and Rollouts notifications post Alertmanager-format alerts to the same Service
(ADR-027). `scripts/progressive-validate.sh` checks the canary analysis queries
and notification keys offline; no live notification was delivered here.

## Disaster recovery

This section covers resilience controls and the honest boundary of the recovery
story on both paths.

| Capability | Status | Evidence or limitation |
|---|---|---|
| Rebuild cluster resources from Git | Runs locally | Root app syncs `gitops/platform`; `make up` recreates `kind`. |
| Pod/node disruption tolerance | Implemented, validated offline | One PDB per app, HPA ceilings, topology spread; runtime drain is `TODO(measure)`. |
| k6 smoke/load/spike | Written and validated, runtime results pending | `k6 inspect` only; no `k6 run` was executed. Thresholds are provisional (ADR-030). |
| Chaos experiments | Written and validated, runtime results pending | `api-pod-kill` and 300 ms network delay; opt-in via cluster label and namespace annotation. No fault injected. |
| RDS point-in-time recovery | Designed; restore drill human-run | 7-day backups in `infra/modules/rds`; separate dev identifier `platformbox-dev-restore-test`; no restore measured. |
| Velero / multi-region failover | Designed, not implemented | No bucket, IAM, region-2 infra or measured RTO/RPO. |
| Local data durability | Not provided | `emptyDir` on `kind`; `make down` deletes data. |

Spike stages are 30s to 5 VUs, 10s to 100 VUs, 30s hold and 30s ramp down. The
kind worker-stop script requires `CONFIRM=stop-kind-worker` and was never run by
the agent. There is no `AWSChaos` manifest because it would require static AWS
credentials; an EKS spot-interruption drill remains a human task (ADR-028).
`TODO(measure):` record k6 baselines, pod replacement and drain timings, and RDS
restore time before stating RTO/RPO. Full procedures are in
[docs/resilience.md](resilience.md).

## Cost controls

Infracost estimates Terraform changes on a pull request and posts one updatable
comment; `scripts/cost_guardrail.py` warns at +10% or blocks at +25% monthly
increase without inventing an absolute baseline. AWS Cost Explorer reporting is
human-run with `scripts/cost_report.py` because the API is billed per request.
OpenCost supplies a namespace allocation view, not an invoice, and runs locally
as an ungated wave-4 Application with a `release: monitoring` ServiceMonitor.
Karpenter node pools are generated per EKS-labelled cluster from cluster Secret
metadata: spot weight 100, on-demand fallback weight 10, consolidation and
disruption budgets. No Karpenter resource is generated on kind. All figures are
formulas or `TODO(measure)` in [docs/costs.md](costs.md); no live cost API was
called. See ADR-031 to ADR-035.

## Local substitutes — runs locally

- `kind` cluster `platformbox` with ingress-nginx; `make up`/`make down` require
  explicit `y/N` confirmation and never touch AWS.
- Argo CD chart `10.18.2`, AppProjects and the root Application installed by
  `make local-up`.
- In-cluster PostgreSQL and Redis on `emptyDir` in `app-data`.
- Fake ExternalSecret store, locally built `platformbox-*:local` images and
  GHCR-style image names.
- Replica-weighted canary with Prometheus analysis and an Alertmanager null
  receiver; no ALB, no Slack secret.
- Prometheus, Grafana, Loki, Kyverno, External Secrets, Argo CD, Argo Rollouts
  and OpenCost all run on kind; Chaos Mesh can also run there when a human opts
  in with the cluster and namespace labels.

`make demo` only creates a local branch or commit for the good/bad canary
walkthrough; it never pushes or deploys. See [docs/demo.md](demo.md).

## AWS-only design — validated only, never applied

- Terraform bootstrap, 8 modules and dev/prod environments; validated with
  `fmt`, `init -backend=false`, `validate`, `tflint`, `checkov`, `trivy` and
  mock-provider `terraform test`.
- EKS with KMS secrets encryption, control-plane logging, access entries,
  private nodes and IMDSv2; managed node group plus Karpenter.
- AWS Load Balancer Controller, ALB annotations, ExternalDNS and ACM only if a
  human supplies a domain; no such manifests exist today.
- IRSA, AWS Secrets Manager + ESO, RDS, ECR with immutable tags and lifecycle
  policy, AWS Budgets, Cost Explorer reporting.
- `make aws-plan` and `make aws-apply` are **stubs** that print "Not implemented
  until Phase 1 (Terraform)"; `aws-apply` prompts for `apply-aws` first. Neither
  plans nor applies anything.

## What is not proven locally

- ALB target groups, ACM certificates, ExternalDNS and real ALB traffic weights.
- AWS Secrets Manager rotation and IRSA-based ESO authentication.
- Managed RDS/ElastiCache endpoints; base egress rules target `app-data`, which
  only exists in the local smoke overlay.
- Karpenter metric data, spot consolidation and Slack webhook delivery.
- Live GitHub/GitLab pipeline runs, ECR pushes, Cosign signing and SBOM
  attestation generation, and Infracost PR comments.
- Full rollback under sustained production traffic; analysis queries are
  syntax-checked offline and the rollback path is documented in
  [docs/demo.md](demo.md).
- Load-test results, fault injection, node drain, RDS restore, Velero and
  multi-region failover (all `TODO(measure)` or human-run).
- Image signature admission; it is deferred by ADR-023.

## Open items

- Resolve the GitLab OIDC `aud` mismatch before claiming ECR push works.
- Make the `aws-secrets-store` region a human-supplied variable.
- Add a cluster-gated image signature admission policy in Audit after the
  GitLab project path, OIDC `sub` and a real signed digest are known, then
  promote it to Deny (ADR-023).
- Consider audit-before-deny for the seven Kyverno policies; all are Deny today.
- Decide whether to add a real dev-health promotion gate; staging currently
  auto-syncs with the same commit.
- Supply domain, ACM certificate and ALB VPC CIDR if the AWS path is deployed.
- Replace every `TODO(measure)` with observed data; keep the docs integrity
  check in `make check` and rerun it after each documentation edit.
- Human tasks and exact commands are in [docs/SETUP.md](SETUP.md); trust
  boundaries and residual risks are in [docs/threat-model.md](threat-model.md);
  component trade-offs are in [docs/interview-notes.md](interview-notes.md).

## References

- [ADR-000: Local-first, zero cost](adr/ADR-000-local-first-zero-cost.md)
- [ADR-004: Local substitutes](adr/ADR-004-local-substitutes.md)
- [ADR-014: Kustomize image placeholders](adr/ADR-014-kustomize-image-placeholders.md)
- [ADR-015: Cluster-gated ApplicationSets](adr/ADR-015-cluster-gated-applicationsets.md)
- [ADR-017: Baseline PSS for local data](adr/ADR-017-baseline-pss-for-local-data.md)
- [ADR-023: Deferred signature admission](adr/ADR-023-policy-scope-and-deferred-signature-admission.md)
- [ADR-024: SLO targets and burn alerts](adr/ADR-024-slo-targets-and-burn-rate-alerts.md)
- [ADR-025: Opt-in Slack routing](adr/ADR-025-opt-in-slack-alert-routing.md)
- [ADR-026: Replica-weighted canary](adr/ADR-026-replica-weighted-canary.md)
- [ADR-027: Argo notifications via Alertmanager](adr/ADR-027-argo-notifications-via-alertmanager.md)
- [ADR-028: Opt-in Chaos Mesh](adr/ADR-028-chaos-mesh-opt-in.md)
- [ADR-029: Backup boundary](adr/ADR-029-backup-boundary.md)
- [ADR-030: k6 profiles and thresholds](adr/ADR-030-k6-profiles-and-thresholds.md)
- [ADR-033: Spot-first Karpenter](adr/ADR-033-spot-first-karpenter-parameters.md)
- [ADR-034: OpenCost allocation](adr/ADR-034-opencost-allocation.md)
- [ADR-035: Project tag and Cost Explorer](adr/ADR-035-cost-tag-and-reporting.md)
