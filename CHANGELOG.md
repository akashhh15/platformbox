# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project follows phase-oriented tags where they exist. Release dates are
`TODO(capture):` until confirmed from release metadata.

## [Unreleased]

### Added

- Phase 11 documentation polish: final demo narrative, ADR index refresh,
  runbook index refresh, root contributing/security/changelog files, and
  documentation-honesty ADR.
- Documentation status labels: **runs locally** vs **validated only on AWS**,
  and **written and validated; runtime results pending** for unexecuted runtime
  evidence.
- `TODO(measure)` / `TODO(capture)` registry guidance for screenshots, timings,
  costs, RTO/RPO, load results, and chaos observations.
- `scripts/check-docs.sh`, wired into `make check`, to validate relative links,
  documented `make` commands and referenced script paths.

### Changed

- Corrected the Infracost secret name in current docs to
  `INFRACOST_CLI_AUTHENTICATION_TOKEN`; ADR-022 remains immutable and ADR-037
  records the correction.
- Clarified supply-chain language: GitLab CI produces Cosign keyless signatures
  and CycloneDX SBOM attestations; policy-based admission verification is
  deferred per ADR-023.

### Pending

- Runtime evidence capture for k6 load tests, chaos experiments, RDS restore
  drill, and demo screenshots. These are written and validated; runtime results
  pending.

## [v0.10.0] - TODO(capture): confirm release date

- **Tag:** `v0.10.0`
- **Commit:** `55ea96082cb54f0d825d20b29931c09d538bd522`
- **Status:** released/tag verified; live cost APIs and AWS resources were not
  used by the agent.

### Added

- FinOps documentation and guardrails: cost formulas, Infracost PR comment
  workflow, 10% warn / 25% block thresholds, spot-first Karpenter parameters,
  OpenCost namespace allocation dashboard, Cost Explorer reporting script, and
  pause/teardown guidance.
- ADRs 031-036 covering Infracost workflow, cost thresholds, Karpenter spot
  parameters, OpenCost allocation, cost tagging/reporting, and boto3/checkov
  dependency alignment.

## [v0.9.0] - TODO(capture): confirm release date

- **Tag:** `v0.9.0`
- **Status:** released/tag verified; no fault injection, load test, or AWS
  restore drill executed by the agent.

### Added

- Resilience extension: k6 smoke/load/spike profiles, opt-in Chaos Mesh
  ApplicationSet and experiments, kind worker-stop substitute, game day
  template, PDB/drain guidance, and RDS backup/restore documentation.
- ADRs 028-030 covering Chaos Mesh opt-in, backup boundary, and k6 profiles.

## [v0.8.0] - TODO(capture): confirm release date

- **Tag:** `v0.8.0`
- **Status:** released/tag verified; runtime rollout demo evidence pending
  human capture.

### Added

- Progressive delivery: replica-weighted API canary, Prometheus analysis
  templates, automatic abort/rollback, good/bad demo scripts, and canary
  dashboard panels.
- ADRs 026-027 covering replica-weighted canary and Argo notifications through
  Alertmanager.

## [v0.7.0] - TODO(capture): confirm release date

- **Tag:** `v0.7.0`
- **Status:** released/tag verified; runtime dashboard/alert verification is a
  human task on a running cluster.

### Added

- Observability and SLOs: dashboards, Prometheus rules, multi-window burn-rate
  alerts, runbooks, structured log fields, worker metrics, and opt-in Slack
  routing.
- ADRs 024-025 covering provisional SLOs and opt-in Slack routing.

## [v0.6.0] - TODO(capture): confirm release date

- **Tag:** `v0.6.0`
- **Status:** released/tag verified; signature admission remains deferred.

### Added

- DevSecOps and policy hardening: container hardening and host-access CEL
  policies, 35 offline Kyverno policy tests, threat model, and policy scope
  decision.
- ADR-023 documenting application-only hardening scope and deferred signature
  admission.

## [Unreleased - earlier phases, untagged]

### Added

- Phase 0 foundation: repository skeleton, Makefile, quality gates, docs, and
  ADRs 000-004.
- Phase 1 Terraform foundation: bootstrap, modules, dev/prod environments,
  mock-provider tests, and ADRs 005-008.
- Phase 2 application and containers: FastAPI API/worker, static frontend,
  Dockerfiles, compose, and tests.
- Phase 3 GitOps and platform layer: kind bootstrap, Argo CD app-of-apps,
  ingress, Kyverno, monitoring, logging, Argo Rollouts, and ADRs 009-013.
- Phase 4 application delivery: Kustomize base/overlays, ApplicationSets, local
  data/secrets substitutes, and ADRs 014-020.
- Phase 5 CI/CD: GitHub Actions, GitLab CI, Buildah/Trivy/Syft/Cosign/ECR OIDC,
  digest write-back, offline workflow validation, and ADRs 021-022.

### Notes

- Phases before `v0.6.0` are documented in `PROGRESS.md` but do not have verified
  git tags in the current repository state. Do not invent tag names or dates.
