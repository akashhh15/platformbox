# Architecture Decision Records

An ADR records a decision that is expensive to reverse or that a reviewer is
likely to question. Each ADR states the context, the decision, the alternatives
considered and the consequences. ADRs are immutable once accepted; supersede
one with a new ADR instead of rewriting history.

## Status labels used in Phase 11 docs

- **Runs locally**: exercised on the local `kind` platform or by offline local
  validation in this repository.
- **Validated only on AWS**: Terraform/manifests/configuration are written and
  validated, but no AWS resource was created or applied by the agent.
- **Written and validated; runtime results pending**: artifacts and checks
  exist, but live runtime evidence (load, chaos, restore drill, screenshots,
  live pipelines) has not been captured.

## ADR index

### Foundation and repository

| ADR | Title | Status | Evidence |
|---|---|---|---|
| [ADR-000](ADR-000-local-first-zero-cost.md) | Local-first, zero-cost execution mode | Accepted | Runs locally / policy |
| [ADR-001](ADR-001-monorepo-github-gitlab-mirror.md) | Monorepo on GitHub, mirrored to GitLab | Accepted | Validated only on AWS/live CI pending |
| [ADR-002](ADR-002-oidc-over-static-credentials.md) | OIDC federation over static credentials | Accepted | Validated only on AWS/live CI pending |
| [ADR-003](ADR-003-gitops-write-back.md) | GitOps write-back from GitLab CI to GitHub | Accepted | Validated only on AWS/live CI pending |
| [ADR-004](ADR-004-local-substitutes.md) | Local substitutes for AWS-specific components | Accepted | Runs locally |

### Infrastructure and Terraform

| ADR | Title | Status | Evidence |
|---|---|---|---|
| [ADR-005](ADR-005-wrap-community-modules.md) | Wrapping well-maintained community Terraform modules | Accepted | Validated only on AWS |
| [ADR-006](ADR-006-irsa-over-pod-identity.md) | IRSA over EKS Pod Identity | Accepted | Validated only on AWS |
| [ADR-007](ADR-007-single-nat-dev.md) | Single NAT gateway in dev | Accepted | Validated only on AWS |
| [ADR-008](ADR-008-s3-native-locking.md) | S3 native state locking | Accepted | Validated only on AWS |

### GitOps and platform delivery

| ADR | Title | Status | Evidence |
|---|---|---|---|
| [ADR-009](ADR-009-cel-based-kyverno-policies.md) | CEL-based Kyverno policies | Accepted | Runs locally |
| [ADR-010](ADR-010-local-platform-bootstrap.md) | Local platform bootstrap through Argo CD | Accepted | Runs locally |
| [ADR-011](ADR-011-argocd-server-side-apply.md) | Server-side apply without client-side migration for Argo CD Applications | Accepted | Runs locally |
| [ADR-012](ADR-012-disable-kyverno-migration-hooks-locally.md) | Disable Kyverno upgrade hooks in the local demo | Accepted | Runs locally |
| [ADR-013](ADR-013-git-path-child-apps-follow-root-revision.md) | Git-path child Applications follow the root revision | Accepted | Runs locally |
| [ADR-014](ADR-014-kustomize-image-placeholders.md) | Machine-editable image tags through Kustomize `images` | Accepted | Runs locally / validated in CI config |
| [ADR-015](ADR-015-cluster-gated-applicationsets.md) | Cluster-gated ApplicationSets with a separate local overlay | Accepted | Runs locally / validated only on AWS |
| [ADR-016](ADR-016-local-fake-secret-store.md) | Local fake External Secrets store | Accepted | Runs locally |
| [ADR-017](ADR-017-baseline-pss-for-local-data.md) | Baseline Pod Security Standard for local data services | Accepted | Runs locally |
| [ADR-018](ADR-018-canary-without-steps.md) | Canary strategy without steps for Phase 4 | Accepted | Superseded in effect by ADR-026 for Phase 8 canary |
| [ADR-019](ADR-019-gate-aws-secret-store-by-cluster.md) | Gate the AWS secret store by target cluster | Accepted | Runs locally / validated only on AWS |
| [ADR-020](ADR-020-offline-contract-evidence.md) | Offline contract evidence for the AWS path | Accepted | Runs locally |

### CI, policy, and supply chain

| ADR | Title | Status | Evidence |
|---|---|---|---|
| [ADR-021](ADR-021-buildah-over-kaniko.md) | Buildah over Kaniko and Docker daemon builds in GitLab CI | Accepted | Validated only on AWS/live CI pending |
| [ADR-022](ADR-022-ci-trust-boundaries-and-offline-validation.md) | CI trust boundaries, digest-based signing and offline workflow validation | Accepted | Validated only on AWS/live CI pending; Infracost secret name corrected by ADR-037/ADR-031 |
| [ADR-023](ADR-023-policy-scope-and-deferred-signature-admission.md) | Application-only hardening scope and deferred signature admission | Accepted | Runs locally; signature admission deferred |

### Observability, progressive delivery, and resilience

| ADR | Title | Status | Evidence |
|---|---|---|---|
| [ADR-024](ADR-024-slo-targets-and-burn-rate-alerts.md) | Provisional API SLOs with multi-window burn-rate alerts | Accepted | Runs locally / provisional targets |
| [ADR-025](ADR-025-opt-in-slack-alert-routing.md) | Opt-in Slack alert routing with a null fallback | Accepted | Runs locally / validated only on AWS |
| [ADR-026](ADR-026-replica-weighted-canary.md) | Replica-weighted canary for Phase 8 | Accepted | Runs locally; runtime demo capture pending |
| [ADR-027](ADR-027-argo-notifications-via-alertmanager.md) | Argo notifications via Alertmanager | Accepted | Runs locally / validated only on AWS |
| [ADR-028](ADR-028-chaos-mesh-opt-in.md) | Opt-in Chaos Mesh with a kind node-stop substitute | Accepted | Written and validated; runtime results pending |
| [ADR-029](ADR-029-backup-boundary.md) | Backup boundary for Phase 9 | Accepted | Written and validated; runtime results pending |
| [ADR-030](ADR-030-k6-profiles-and-thresholds.md) | k6 profiles and provisional thresholds | Accepted | Written and validated; runtime results pending |

### Cost and documentation

| ADR | Title | Status | Evidence |
|---|---|---|---|
| [ADR-031](ADR-031-infracost-ci-comment-workflow.md) | Infracost CI comment-file workflow | Accepted | Validated only on AWS/live CI pending |
| [ADR-032](ADR-032-cost-increase-thresholds.md) | Cost-increase thresholds | Accepted | Validated only on AWS/live CI pending |
| [ADR-033](ADR-033-spot-first-karpenter-parameters.md) | Spot-first Karpenter with cluster-supplied parameters | Accepted | Validated only on AWS |
| [ADR-034](ADR-034-opencost-allocation.md) | OpenCost for namespace allocation | Accepted | Runs locally / validated only on AWS |
| [ADR-035](ADR-035-cost-tag-and-reporting.md) | Canonical Project tag and Cost Explorer reporting | Accepted | Validated only on AWS |
| [ADR-036](ADR-036-boto3-checkov-pin.md) | Align boto3 with the checkov pin | Accepted | Runs locally |
| [ADR-037](ADR-037-documentation-honesty-and-local-aws-labels.md) | Documentation honesty and local/AWS status labels | Accepted | Documentation policy |

## Notes

- ADR-022 is immutable. Its Infracost secret-name detail is historically stale;
  the implemented secret is `INFRACOST_CLI_AUTHENTICATION_TOKEN` per ADR-031 and
  ADR-037.
- ADR-023 means signature admission is deferred. GitLab CI signing/SBOM
  production is separate from Kubernetes admission enforcement.

Use [template.md](template.md) for a new ADR.
