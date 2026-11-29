# Cloud Platform in a Box

A production-style Kubernetes platform that runs locally on `kind` for **$0**.
It demonstrates GitOps, progressive delivery, policy-as-code, observability,
SLOs and a signed software supply chain. The Amazon EKS path is written and
statically validated with Terraform, but the agent never applies it: no AWS
resource was created and no money was spent.

> **Status: Phase 11 — documentation and polish.** Every component below is
> labelled **runs locally** or **validated only on AWS**. Phase 9 (k6 load,
> Chaos Mesh experiments, RDS restore drill) and the documentation integrity
> gate are **written and validated, runtime results pending**. Live GitHub and
> GitLab pipelines were not run in this repository session. See
> [PROGRESS.md](PROGRESS.md) and [docs/architecture.md](docs/architecture.md).

## What this demonstrates

| Area | Evidence in this repository | Where verified |
|---|---|---|
| Terraform and AWS design | Bootstrap, 8 modules, dev/prod environments, mock-provider `terraform test` | Validated only on AWS (design; `validate`/`test`, never applied) |
| Kubernetes platform | `kind` cluster, namespaces, 7 NetworkPolicies, PDBs, HPAs, probes, security contexts | Runs locally |
| GitOps | Argo CD app-of-apps, ApplicationSets, AppProjects, sync waves | Runs locally |
| CI/CD | 7 GitHub Actions workflows; GitLab CI build/scan/sign/publish/write-back | Offline-validated; live pipelines are a human task |
| Supply chain | Trivy, Gitleaks, Syft CycloneDX SBOM, Cosign keyless signing | Produced in GitLab CI (written/offline-validated, not run here) |
| Policy | 7 Kyverno `ValidatingPolicy` resources, all `Deny` | Runs locally |
| Observability and SRE | 7 dashboards, 12 recording rules, 10 alerts with runbooks, Loki logs | Runs locally (static validation; runtime checks pending) |
| Progressive delivery | Argo Rollouts replica-weighted canary with Prometheus analysis | Runs locally (best-effort split, no traffic router) |
| Resilience | k6 profiles, Chaos Mesh experiments, game-day template, restore drill | Written and validated, runtime results pending |
| FinOps | Cost formulas, Infracost guardrails, OpenCost allocation, Cost Explorer report | Written and validated; AWS reporting is human-run |
| Documentation | README, architecture, interview notes, ADRs, runbooks, demo | Written; docs integrity gate ran in `make check` |

## Architecture

Solid arrows are the local path that actually runs. Dashed arrows are the AWS
production path: written, statically validated, and never applied by the agent.

```mermaid
flowchart LR
  DEV[Developer] --> GH[GitHub repository]
  GH -->|PR checks: fmt, lint, validate| GHA[GitHub Actions offline gates]
  GHA -->|render + validate| UP[make up / local-up / local-smoke]
  UP --> ARGO[Argo CD on kind]
  ARGO --> PLAT[ingress-nginx, ESO, Kyverno, KPS, Loki, Rollouts, OpenCost]
  ARGO --> APPS[api / worker / frontend]
  APPS --> PG[(Postgres emptyDir)]
  APPS --> RD[(Redis emptyDir)]
  KYV[Kyverno: 7 Deny policies] -.->|admission| APPS
  ROLL[Rollouts: replica-weighted canary] -.->|analysis| APPS
  OBS[Prometheus / Grafana / Loki] -.->|metrics + logs| APPS
  GH -.->|mirror, human-run| GL[GitLab CI]
  GL -.->|Trivy + Syft SBOM + Cosign keyless sign| ECR[(ECR, human-run)]
  GL -.->|manual GitOps write-back| GH
  GH -.->|optional plan/apply, human only| TF[Terraform modules]
  TF -.-> EKS[EKS / Karpenter / RDS / IRSA / ALB - design only]
```

The default runtime is the solid line: `make up` creates a `kind` cluster named
`platformbox` (with explicit `y/N` confirmation), installs Argo CD chart
`10.18.2`, and Argo CD syncs the platform from `gitops/platform`. In-cluster
PostgreSQL and Redis live in `app-data` on `emptyDir`; `make down` deletes all of
it. The trade-off is recorded in
[ADR-000](docs/adr/ADR-000-local-first-zero-cost.md) and
[ADR-004](docs/adr/ADR-004-local-substitutes.md).

## Delivery flow (what exists today)

1. A pull request triggers GitHub Actions: Terraform formatting, Trivy config
   scan, `init`/`validate`, TFLint, Checkov, plan, Infracost diff and a cost
   guardrail; GitOps manifests are rendered and checked; security jobs run
   Gitleaks, actionlint, dependency review and CodeQL. These workflows are
   written and offline-validated; they were not run in this session.
2. On `main`, a mirror workflow copies the repository to GitLab (human-supplied
   token required). The mirror is not configured here.
3. GitLab CI is designed to lint, test, build with Buildah, scan with Trivy,
   generate a CycloneDX SBOM with Syft, and push immutable short-SHA tags to ECR
   through OIDC. In the `sign` stage, **Cosign keyless signs the image digest and
   attaches the CycloneDX SBOM as an attestation**. Signature verification at
   admission is designed and deferred (ADR-023): Kyverno does **not** verify
   signatures today. The pipeline needs human-supplied variables and roles and
   has a known OIDC audience mismatch listed under Open items.
4. A human-run, manual GitLab job writes the new image tag back to the dev
   overlay in GitHub with `[skip ci]`. Argo CD is the only deployer.
5. Argo CD syncs dev and staging automatically (prune + self-heal). Prod is
   manual sync and requires a human to copy the verified tag. There is **no
   dev-health promotion gate** in the manifests; staging auto-syncs with the
   same commit.
6. Argo Rollouts runs a 10% → 25% → 50% → 100% canary with 30-second pauses and
   background Prometheus analysis. Without a traffic router the split is a
   best-effort replica ratio (ADR-026). Two failed measurements abort.
7. Kyverno's seven policies block non-compliant pods in app namespaces. Image
   signature admission is intentionally deferred (ADR-023).
8. Prometheus, Grafana and Loki provide metrics, logs, SLO recording rules,
   burn-rate alerts and runbooks. OpenCost adds a namespace allocation view.
9. `make down` removes the local cluster. `make aws-plan` and `make aws-apply`
   are currently stubs that print "Not implemented until Phase 1 (Terraform)";
   they do not plan or apply anything.

## Local default versus AWS production path

| Capability | Runs locally (`kind`) | Validated only on AWS (not applied) |
|---|---|---|
| Kubernetes | `kind` cluster `platformbox`, ingress-nginx | Amazon EKS with managed node group |
| Ingress | nginx class; ALB annotations patched locally | AWS Load Balancer Controller, ALB |
| Registry | Images built by `make local-smoke` and loaded into `kind` | Amazon ECR via GitLab OIDC |
| Database | In-cluster PostgreSQL `16.4-alpine` on `emptyDir` | Amazon RDS for PostgreSQL |
| Cache | In-cluster Redis `7.4-alpine` on `emptyDir` | Redis design (no managed endpoint applied) |
| Node scaling | HPA on the local `kind` workers | Karpenter spot-first `NodePool` / `EC2NodeClass` |
| Secrets | Fake `ClusterSecretStore` and Kubernetes Secrets | Secrets Manager + External Secrets Operator via IRSA |
| Workload identity | Kubernetes ServiceAccount | IRSA |
| TLS / DNS | No hosts, TLS or ACM locally | Design only; no domain/ACM/ExternalDNS manifests |
| Alerts | Alertmanager null receiver | Slack via opt-in label + Secrets Manager webhook |
| Cost | $0 | Estimates and formulas only; no spend |

## Repository map

```text
.
├── AGENTS.md                  project rules and quality bar
├── README.md
├── PROGRESS.md                phase status, decisions, human tasks
├── Makefile                   every developer entry point
├── apps/                      FastAPI api and worker, static frontend
├── gitops/                    Argo CD bootstrap, projects, platform, apps
├── infra/                     Terraform bootstrap, modules, environments
├── loadtest/                  k6 profiles
├── chaos/                     Chaos Mesh experiments and game-day template
├── scripts/                   install, check and demo helpers
└── docs/                      setup, versions, ADRs, runbooks, interview notes
```

## Quickstart

The platform runs locally at zero cost. No AWS account is needed:

```bash
git clone <your-repository-url> platformbox
cd platformbox
bash scripts/install-tools.sh   # Windows + Git Bash: installs make and pinned tools
make tools-check
make check                      # lint + validate + scan + test
make up                         # explicit y/N; creates kind cluster 'platformbox'
make local-smoke                # builds 3 images, deploys local data, checks HTTP
```

`make up` and `make down` only manage the local `kind` cluster and require
confirmation; they never touch AWS. `make local-up` runs the cluster bootstrap
without the confirmation prompt. `make demo` creates a local canary demo branch
or commit and **never pushes or deploys**. Load profiles are opt-in via
`make loadtest SCENARIO=smoke|load|spike`; Chaos Mesh experiments are never
applied automatically. See [docs/SETUP.md](docs/SETUP.md),
[docs/demo.md](docs/demo.md), [docs/resilience.md](docs/resilience.md) and
[chaos/README.md](chaos/README.md).

On Linux and macOS, install GNU Make and the pinned tools first; exact commands
are in [docs/SETUP.md](docs/SETUP.md).

## Cost and teardown

- **Local default: $0 AWS spend.** `kind`, Docker Desktop and every platform
  component run locally; no cloud account or paid cloud resource is required.
- **Optional AWS path:** never applied by the agent. Formulas, assumptions,
  Infracost thresholds and human-only teardown steps are in
  [docs/costs.md](docs/costs.md) and ADR-000. The Infracost workflow only posts a
  comment when `INFRACOST_CLI_AUTHENTICATION_TOKEN` is set; usage-file values in
  `infracost-usage.yml` are assumptions, not measurements. Cost guardrail warns
  at 10% and blocks at 25% monthly increase; no absolute dollar baseline is
  invented.
- **Teardown:** `make down` deletes the local `kind` cluster and everything in
  it. Local PostgreSQL, Prometheus and Loki have no persistent volumes on
  `kind`, so their data is lost by design.

## Results

No runtime measurement is claimed. Verified repository facts:

- Tag `v0.10.0` exists at the Phase 10 merge commit
  `55ea96082cb54f0d825d20b29931c09d538bd522` (PR #19). A later documentation
  update merged as PR #31 at `2b8e279`.
- 3 applications (api, worker, frontend), 4 overlays (dev, staging, prod,
  local), 24 shared base resources.
- 7 Kyverno `ValidatingPolicy` resources, all `Deny`; 7 Grafana dashboards;
  10 alerts (4 SLO burn + 6 platform), each with a runbook; 12 recording rules.
- `scripts/check-docs.sh` ran in `make check` and reported zero broken links,
  make-target references and script paths.
- k6 profiles, Chaos Mesh experiments and the RDS restore drill are
  **written and validated, runtime results pending**.

Open measurements, all labelled `TODO(measure)` or `TODO(capture)` in the docs:

- `TODO(measure):` cold start for `make local-up` and canary promotion/rollback
  timings.
- `TODO(measure):` API p95 and error rate under the three k6 profiles.
- `TODO(measure):` pod replacement and node-drain behaviour from a game day.
- `TODO(measure):` RDS snapshot restore time from the human-run drill; RTO/RPO.
- `TODO(measure):` resource requests versus observed usage on `kind`.
- `TODO(capture):` live GitHub/GitLab pipeline runs and EKS cost by service.

## Documentation

- [docs/SETUP.md](docs/SETUP.md) — prerequisites, install, GitHub/GitLab setup,
  human tasks and troubleshooting.
- [docs/VERSIONS.md](docs/VERSIONS.md) — pinned tools, charts, images, actions
  and verification dates.
- [docs/architecture.md](docs/architecture.md) — delivery model, network, IAM,
  CI/CD, GitOps promotion, data, policy, SLOs, resilience and open items.
- [docs/interview-notes.md](docs/interview-notes.md) — component trade-offs,
  failure modes and honest interview answers.
- [docs/adr/](docs/adr/) — numbered architecture decisions, starting with ADR-000.
- [docs/threat-model.md](docs/threat-model.md) — assets, trust boundaries and
  residual risks.
- [docs/demo.md](docs/demo.md), [docs/resilience.md](docs/resilience.md),
  [docs/costs.md](docs/costs.md), [docs/log-queries.md](docs/log-queries.md),
  [docs/runbooks/](docs/runbooks/), [docs/PROMPTS.md](docs/PROMPTS.md).

## What I learned and trade-offs

This project chooses **zero cost and reproducibility** over real AWS evidence.
GitOps, policy, observability, signing and progressive delivery genuinely run on
`kind`; EKS, IRSA, ALB, Karpenter, RDS, ECR and Secrets Manager are
design-validated Terraform a human can apply later. The honest split between
"runs here" and "designed for AWS" is part of the deliverable, not a footnote.
Trade-offs and failure modes for each component are in
[docs/interview-notes.md](docs/interview-notes.md).

## License

[MIT](LICENSE)
