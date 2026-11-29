# Security Policy

## Reporting a vulnerability

Please report suspected vulnerabilities privately. Do **not** open a public
issue, pull request, or discussion with exploit details.

Preferred path:

1. Use GitHub private vulnerability reporting for this repository if it is
   enabled.
2. If private reporting is unavailable, contact the repository owner through a
   private channel and request a secure reporting path.

`TODO(human):` publish a dedicated security contact email or security advisory
URL in this file after the repository ownership/contact method is finalized.

For the repository's existing GitHub security metadata, see
[.github/SECURITY.md](.github/SECURITY.md). This root policy is the Phase 11
summary; `.github/SECURITY.md` remains the GitHub-facing policy file.

## Scope and support

This is a portfolio project, not a supported commercial product. There is no
production SLA, no bug bounty, and no guaranteed response time. Reports are
handled on a best-effort basis.

## Security posture

| Area | Current status | Evidence / note |
|---|---|---|
| Execution mode | Local-first, zero AWS spend by default | `kind` is the default runtime; AWS Terraform is validated but never applied by the agent. |
| Secrets in Git | Not permitted | Gitleaks runs in pre-commit and CI checks; runtime secrets use External Secrets patterns or local fake secrets. |
| Cloud credentials | OIDC, no static AWS keys | GitHub Actions and GitLab CI are designed for OIDC federation; live role setup is a human task. |
| Workload baseline | Container hardening and Kyverno policies | Non-root, read-only root filesystem, dropped capabilities, seccomp, resource limits, probes, and CEL admission policies. |
| Supply chain | Signing/SBOM produced in CI; admission verification deferred | GitLab CI signs ECR digests with Cosign keyless and attaches CycloneDX SBOM attestations. Policy-based signature verification at admission is designed and deferred per [ADR-023](docs/adr/ADR-023-policy-scope-and-deferred-signature-admission.md). Never claim Kyverno verifies signatures at admission today. |
| Live pipelines / AWS | Not executed by agent | Live GitHub/GitLab pipeline runs and any AWS resource creation are human-run tasks. |

## Known open items

- GitLab OIDC audience/subject alignment and end-to-end live pipeline verification
  are human tasks; the exact live `sub` must be confirmed before signature
  admission policy scoping.
- A hardcoded region appears in the AWS secrets store design path; treat AWS
  overlays as validated-only until reviewed and parameterized for the target
  deployment.
- Image signature admission is deferred. Signed digests and SBOM attestations are
  produced in GitLab CI, but cluster admission does not verify them yet.
- AWS plan/apply workflows and Terraform environments are stubs or
  design-validated paths unless a human explicitly configures credentials,
  reviewers, and paid resources.

## Out of scope

- Vulnerabilities requiring a compromised developer workstation, Docker Desktop,
  or stolen local credentials.
- Denial of service against a disposable local `kind` cluster.
- Issues that only occur after a human applies the optional AWS path without
  following `docs/SETUP.md`.
- Scanner output with no demonstrated impact.
