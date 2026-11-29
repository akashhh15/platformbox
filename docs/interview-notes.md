# Interview notes

**Purpose.** Explain each component honestly: where it runs, why the trade-off
was made, how it fails, and what is deliberately unfinished. Use this with
[architecture.md](architecture.md) and the [ADR index](adr/README.md). Every
claim here is either visible in the repository or explicitly marked
`TODO(measure)` / `TODO(capture)`. No runtime metric is invented.

**The one-sentence framing.** This is a local-first platform: GitOps, policy,
observability, signing and progressive delivery **run locally** on `kind` at
$0; the EKS/AWS path is **validated only on AWS** with Terraform `validate` and
mock-provider `test`, and was never applied. No live GitHub/GitLab pipeline ran
in this session, no AWS resource was created, and no money was spent.

## Component-by-component trade-offs and failure modes

### Local cluster and Makefile — runs locally

`make up` creates a `kind` cluster named `platformbox` after an explicit `y/N`
prompt; `make down` deletes it with the same prompt. Both only manage the local
cluster and never touch AWS. `make local-up` skips the prompt, installs Argo CD
chart `10.18.2`, applies AppProjects and the root Application.

- **Trade-off:** a disposable cluster gives fast, zero-cost iteration and a clean
  reproducibility story. The cost is weaker fidelity: no ALB, IRSA, Karpenter or
  RDS.
- **Failure modes:** Docker Desktop must be running; slow registries are handled
  by preloading images on the host; a full host disk can stall etcd (documented
  in [docs/SETUP.md](SETUP.md)).
- **Do not claim:** that `make aws-plan` or `make aws-apply` works. Both are
  stubs that print "Not implemented until Phase 1 (Terraform)"; `aws-apply`
  prompts for `apply-aws` first.

### Argo CD app-of-apps — runs locally

The root Application points at `gitops/platform` with automated prune and
self-heal. `scripts/local-up.sh` patches it to the current branch when that
branch exists on `origin` (ADR-013).

- **Trade-off:** one git root means the whole platform is reviewable as code and
  self-heals from drift. The cost is that a missing path on the followed branch
  renders as a healthy but empty Application.
- **Failure modes:** large Helm CRDs exceed the kubectl annotation limit, so all
  Applications use `ServerSideApply=true` and `ClientSideApplyMigration=false`
  (ADR-011); Kyverno migration hooks are disabled locally for slow networks
  (ADR-012).

### ApplicationSets and promotion — validated design; not active locally

`apps-continuous` generates dev and staging Applications; `apps-prod` generates
prod without an `automated` block; `karpenter-nodepools`, `aws-secrets-store`,
`alertmanager-slack` and `chaos-mesh` are gated by cluster Secrets. The local
kind cluster has no such Secret, so these generate nothing; `make local-smoke`
applies `gitops/apps/local` and `local-data` directly.

- **Trade-off:** cluster-label gating keeps invalid AWS providers off kind and
  keeps prod safe by default. The cost is that the most interesting promotion
  behaviour cannot be exercised locally.
- **Failure modes:** no cluster Secret means no dev/staging/prod app on kind;
  an unlabelled or mislabelled EKS Secret silently generates nothing; prod
  needs a human to update the overlay **and** click SYNC.
- **Important honesty point:** staging has **no dev-health gate**. It auto-syncs
  from the same commit as dev. Do not present a promotion gate that does not
  exist.

### Kustomize overlays and image write-back — runs locally (rendering)

The base has 24 resources; dev, staging, prod and local overlays add namespace,
replica, resource and fault-injection patches. CI edits only `images.newTag`
with pinned Kustomize 5.8.3 (ADR-014); `latest` is never used.

- **Trade-off:** a single base with thin overlays prevents drift between
  environments while allowing per-environment sizing. The cost is a patch chain
  whose JSON paths must be kept in sync with the base.
- **Failure modes:** a renamed field silently breaks a JSON6902 patch;
  `scripts/apps-contract.sh` exists to catch exactly that across all four
  overlays.

### Argo Rollouts canary — runs locally, best-effort

A 10 → 25 → 50 → 100 canary with 30-second pauses and background analysis from
step 0; four API replicas make one and two canary pods map to 25% and 50%.

- **Trade-off:** no ALB traffic router means no extra cloud cost or AWS
  dependency locally, and replica ratios still demonstrate progressive
  delivery. The cost is that the traffic split is approximate and cannot be
  guaranteed (ADR-026).
- **Failure modes:** success-rate `>= 0.95` and p95 `<= 0.5s` are provisional;
  two failed measurements abort and return to the stable ReplicaSet. The full
  rollback path is documented in [docs/demo.md](demo.md), but no sustained
  traffic was generated here, so rollback timing is `TODO(measure)`.

### Kyverno policy — runs locally

Seven CEL `ValidatingPolicy` resources with `validationActions: ["Deny"]`.
Five broad policies also match `app-local` and `app-data`; hardening and
host-access policies match only `app-dev`, `app-staging` and `app-prod`.

- **Trade-off:** CEL policies are compact and testable offline, with 35
  `kyverno test` assertions in `make test`. The cost is that all policies are
  Deny from day one: there was no audit-first phase (a deviation worth stating
  openly).
- **Failure modes:** a policy that matches too broadly can block platform
  or data pods, hence the narrow match on the two hardening rules. A test suite
  that only asserts success would miss lost denials, so failing cases are
  asserted explicitly.
- **Do not claim signature verification.** There is no `verifyImages` rule and
  no `ImageValidatingPolicy`. Admission verification is designed and deferred
  until a real signed digest and OIDC subject are known (ADR-023).

### GitHub Actions — written and offline-validated; not run here

Seven workflows cover Terraform CI, environment-gated apply, drift detection,
GitOps validation, security, GitLab mirroring and PR titles. Actions are pinned
by commit SHA with least-privilege `permissions` and concurrency groups.

- **Trade-off:** strong supply-chain hygiene and fast feedback, with no reliance
  on mutable tags. The cost is maintenance of SHA pins.
- **Failure modes:** optional integrations must degrade gracefully when tokens
  are absent; dependency review is best-effort when the dependency graph is
  unavailable. `terraform-apply` is gated on a `dev` environment approval and
  must never be approved casually.
- **Honesty point:** `scripts/validate-workflows.sh` and `actionlint` passed
  offline; no live PR check or apply job ran in this repository session.

### GitLab CI and supply chain — written and offline-validated; not run here

Stages are `lint → test → build → scan → sign → publish → deploy-gitops`.
Buildah pushes immutable short-SHA tags to ECR, Trivy scans filesystem and
image, Syft emits a CycloneDX SBOM, and **Cosign keyless signs the image digest
and attaches the SBOM as a CycloneDX attestation**. `release.json` records the
digest per service. The manual write-back job updates the dev overlay in GitHub
with `[skip ci]`; Argo CD remains the only deployer.

- **Trade-off:** keyless signing avoids long-lived keys, and signing the digest
  rather than a mutable tag is the correct primitive. The cost is dependence on
  OIDC trust configuration that is not yet proven here.
- **Failure modes:** `.gitlab-ci.yml` requests `aud: sts.amazonaws.com` while
  the bootstrap provider and ECR role trust require `https://gitlab.com`;
  a human must verify and fix this before an ECR push can succeed. The write-back
  is manual and `[skip ci]` must be preserved to avoid a loop.
- **Honesty point:** signatures and SBOMs are *produced by the designed GitLab
  pipeline*, not observed here; admission verification is deferred (ADR-023).

### Observability and SLOs — runs locally with provisional targets

Prometheus, Grafana and Loki run on kind; seven dashboards, 12 recording rules,
4 SLO burn alerts and 6 platform alerts exist, each alert with a runbook.
ServiceMonitors cover API, worker, Argo CD, Rollouts and Kyverno.

- **Trade-off:** multi-window burn alerts page on sustained regressions rather
  than short spikes, following the Google SRE Workbook. The cost is that the
  99.5% availability and 95%-under-500-ms targets are starting values, not
  measured baselines (ADR-024).
- **Failure modes:** Karpenter panels have no data on kind; Prometheus and Loki
  are ephemeral and lose data on `make down`; the Grafana admin password
  `platformbox` is a local demo value, not a secret. `TODO(measure):` capture
  seven days of usage and resize requests/limits.
- **Verification:** `promtool check rules`, `promtool test rules` (7 tests),
  dashboard JSON and alert/runbook checks run offline through
  `scripts/observability-validate.sh`.

### Notifications — runs locally with a null receiver

Argo CD and Rollouts notifications post Alertmanager-format alerts to the same
Service in `monitoring` (ADR-027). Slack is generated only for EKS clusters
labelled `platformbox.io/slack-alerting: "true"` with a webhook from Secrets
Manager (ADR-025).

- **Trade-off:** one delivery path for both systems, and no webhook secret on
  kind. The cost is that local alerts are not delivered anywhere.
- **Failure modes:** an unlabelled cluster silently keeps the null receiver;
  an incorrect label or missing secret makes alerts disappear on EKS.

### Data and secrets — runs locally with substitutes

PostgreSQL and Redis run in `app-data` on `emptyDir`; ExternalSecrets use a fake
store locally. The API uses a Postgres `items` table and a Redis cache (300s);
the worker consumes a Redis list with placeholder processing.

- **Trade-off:** zero-cost, reproducible local data. The cost is no durability
  and no RDS/ElastiCache fidelity. `app-data` uses baseline PSS because the
  pinned Postgres image writes as uid 999 (ADR-017).
- **Failure modes:** `make down` or a drained pod destroys local data; the
  worker `/ready` endpoint depends on Redis only; `database_url` exists in the
  worker config but is unused.
- **AWS path:** RDS backups and prod Multi-AZ are configured in Terraform, but
  no instance was created and no restore was measured. `TODO(measure):` RTO/RPO.

### Network and ingress — runs locally; AWS path is design-only

Default-deny plus explicit allows for DNS, ingress controller, frontend → API,
API/worker → data and Prometheus scrape. Ingresses use the ALB class in the
base and are patched to nginx locally.

- **Trade-off:** least-privilege east-west traffic with a simple local
  substitute for the ALB. The cost is AWS-specific gaps.
- **Failure modes:** base egress targets the `app-data` namespace, which only
  exists in the local smoke overlay; ALB traffic on EKS needs a human-supplied
  VPC CIDR `ipBlock`. There are **no hosts, TLS, ACM or ExternalDNS manifests**
  today; do not describe TLS as implemented.

### Karpenter, ALB, IRSA, ECR, RDS, Secrets Manager — validated only on AWS

These exist as Terraform and gated GitOps manifests but were never applied.
Karpenter uses spot weight 100 with a bounded on-demand fallback weight 10,
consolidation and disruption budgets (ADR-033); account-specific values come
from cluster Secret metadata, not committed files.

- **Trade-off:** realistic production design without spending money during
  development. The cost is that scheduling, ALB routing and IRSA behaviour are
  unproven.
- **Failure modes:** missing cluster labels/annotations generate no
  Application; a wrong node-role ARN prevents nodes from joining; `aws-secrets-store`
  hardcodes `ap-south-1`. No EKS resource was created.

### Load, chaos and recovery — written and validated, runtime results pending

k6 2.4.0 smoke/load/spike profiles, Chaos Mesh 2.8.8 experiments (pod kill and
300 ms latency) and a game-day template are committed. Chaos is opt-in via a
cluster label and namespace annotation; the kind worker-stop script requires
`CONFIRM=stop-kind-worker`. No `AWSChaos` manifest exists because it would need
static credentials.

- **Trade-off:** the safety rails make accidental fault injection unlikely.
  The cost is that no result exists yet: `k6 inspect` only, no `k6 run`, no
  injected fault, no measured drain or RDS restore.
- **Honesty point:** label all of these "written and validated, runtime results
  pending"; never quote a p95, error rate or RTO from them.

### FinOps — written and validated; AWS reporting is human-run

Infracost estimates diffs on PRs, with warn at +10% and block at +25% monthly
increase; usage-file values are assumptions. OpenCost supplies a namespace
allocation view locally. Cost Explorer reporting is human-run because the API
is billed per request.

- **Trade-off:** guardrails and allocation without a billing dependency. The
  cost is that no absolute dollar baseline or real monthly spend is known.
- **Failure modes:** a missing usage file is silently skipped by Infracost, so
  CI checks its path; the Infracost token is optional and the job reports
  `configured=false` without it. `TODO(measure):` real spend and requests/limits.

### Documentation integrity — written, final run pending

`scripts/check-docs.sh` checks relative links, `make` targets in code spans and
fences, and script paths across Markdown. It is a read-only gate.

- **Trade-off:** catches documentation rot cheaply. The cost is that it cannot
  judge truth, only consistency. Its final run in this phase is **pending**;
  do not claim it passed before the command is executed.

## Expected interview questions and honest answers

**Q: Why not just build this on real EKS?**
A: The brief required zero cost and reproducibility. A local `kind` cluster runs
GitOps, policy, observability and canaries for real, while EKS, IRSA, ALB,
Karpenter and RDS are design-validated Terraform a human can apply later. The
honest split is in ADR-000 and ADR-004. I have not deployed to AWS.

**Q: Did you spend any money or create cloud resources?**
A: No. No `terraform apply`, no mutating `aws` call and no live pipeline. Only
`validate`, `test` with mock providers and local `kind` operations.

**Q: Walk me through a deployment.**
A: GitLab CI builds with Buildah, scans with Trivy, generates a CycloneDX SBOM
and signs the digest with Cosign keyless. A human-run job writes the immutable
tag into the dev overlay with `[skip ci]`. Argo CD syncs dev and staging
automatically; prod is manual. The local demo uses locally built images applied
by `make local-smoke`.

**Q: Is staging promoted only after dev is healthy?**
A: No. Both auto-sync from the same commit. There is no dev-health gate in the
manifests; I would add one if asked, but I did not claim one exists.

**Q: Does Kyverno verify image signatures?**
A: No. The GitLab pipeline signs the digest and attaches the SBOM, but
admission verification is deferred until the GitLab OIDC subject and a real
signed digest are known (ADR-023). All seven current policies are `Deny` rules
for labels, tags, resources, non-root, probes, hardening and host access.

**Q: How exact is your canary?**
A: It is replica-weighted. With four replicas and no traffic router, one and
two canary pods approximate 25% and 50%. Analysis checks success rate and p95
and aborts after two failures, but no sustained traffic was generated here.

**Q: What are your SLOs and are they real?**
A: Availability is 99.5% over 30 days with multi-window burn alerts. Latency is
provisional at 95% under 500 ms. Both are starting targets; there is no measured
baseline, so they are `TODO(measure)`.

**Q: How do you handle secrets?**
A: No secret values in Git. Locally, ExternalSecrets use a fake store; on EKS
the design uses Secrets Manager through IRSA. The Grafana `platformbox` admin
password is a local demo value. IRSA and rotation are not proven locally.

**Q: What happens when a node or pod dies?**
A: PDBs and topology spread limit voluntary disruption, and ReplicaSets replace
a killed pod. Locally, `emptyDir` data is lost and no drain was executed, so
timings are `TODO(measure)`. Karpenter replacement is AWS-only and unproven.

**Q: What is your disaster recovery story?**
A: Git rebuilds cluster resources and RDS has automated backups with prod
Multi-AZ requested in Terraform. There is no Velero, no multi-region failover
and no measured RTO/RPO; the restore drill is a human task (ADR-029).

**Q: Did your CI pipelines actually run?**
A: No. Workflows were validated offline with `scripts/validate-workflows.sh`,
`actionlint`, `helm lint`, Kustomize, kubeconform, Kyverno and `promtool`. Live
GitHub/GitLab runs need human-supplied tokens and OIDC roles; the GitLab OIDC
audience mismatch is an open item.

**Q: How do you control cost?**
A: Infracost PR estimates with 10% warn / 25% block thresholds, AWS Budgets,
spot-first Karpenter, OpenCost allocation and one-command teardown. No absolute
dollar baseline or real spend has been measured; usage values are assumptions.

**Q: What would you fix next with more time?**
A: Resolve the GitLab OIDC audience mismatch, add image signature admission in
Audit before Deny, add an explicit dev-health promotion gate, introduce
TLS/ACM/ExternalDNS manifests, and replace every `TODO(measure)` with observed
data from k6, chaos drills and a human-run RDS restore.

## What I would not claim in an interview

- That AWS/EKS resources were created, or that money was spent.
- That GitHub or GitLab pipelines ran in this repository session.
- That Kyverno verifies image signatures or that SBOMs were generated here.
- That the canary splits traffic exactly, or that a dev-health gate exists.
- That load tests, chaos experiments or RDS restore drills produced results.
- Any p95, error rate, RTO, RPO, cost or timing figure that is not measured.

See [docs/SETUP.md](SETUP.md) for human tasks, [docs/costs.md](costs.md) for
cost assumptions, and [docs/PROMPTS.md](PROMPTS.md) for the phased build record.
