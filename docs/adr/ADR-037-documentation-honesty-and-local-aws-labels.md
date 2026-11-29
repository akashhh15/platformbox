# ADR-037: Documentation honesty and local/AWS status labels

- **Status:** Accepted
- **Date:** 2026-11-29
- **Deciders:** project owner and implementation agent

## Context

Phase 11 polishes the repository for external review. Earlier phases produced a
local-first `kind` platform, validated AWS Terraform, GitOps manifests, CI
configuration, observability, progressive delivery, resilience experiments and
FinOps guardrails. Not every artifact has the same evidence level: some run
locally, some are validated offline, some are written but not runtime-verified,
and no AWS resource was created by the agent.

Without an explicit documentation contract, a reviewer could mistake
design-validated AWS manifests for deployed infrastructure, read provisional SLO
or cost values as measurements, or interpret CI signing artifacts as enforced
admission controls. ADR-022 and ADR-023 record related decisions, but they do
not define the repository-wide documentation labels required for the final
portfolio presentation.

## Decision

1. **Label every component by evidence.** Documentation must state whether a
   component **runs locally** on `kind` or is **validated only on AWS**. AWS
   Terraform, EKS, ALB, ECR, RDS, IRSA, Karpenter and Secrets Manager are
   design-validated unless a human explicitly applies them and captures evidence.
2. **Separate written/validated from runtime-verified.** Items that are
   implemented as code or manifests but not executed in a live environment must
   be described as **written and validated; runtime results pending**. This
   applies to Phase 9 load tests, chaos experiments, RDS restore drills, and any
   Phase 11 doc checker or demo capture not actually run.
3. **No invented numbers.** Timings, costs, reliability figures, RTO/RPO, load
   results and chaos observations must come from real measurements. Missing
   measurements use `TODO(measure): <what to measure and how>`. Missing captures
   use `TODO(capture): <what to capture>`.
4. **Signing and admission are distinct controls.** GitLab CI produces Cosign
   keyless signatures and CycloneDX SBOM attestations for pushed ECR digests.
   Policy-based signature verification at Kubernetes admission is designed and
   deferred per [ADR-023](ADR-023-policy-scope-and-deferred-signature-admission.md);
   documentation must not claim Kyverno verifies signatures at admission.
5. **CI variable name correction.** ADR-022 section "Optional integrations never
   block an unrelated PR" names `INFRACOST_API_KEY`. That detail is superseded by
   the implemented workflow and [ADR-031](ADR-031-infracost-ci-comment-workflow.md):
   the actual GitHub secret is `INFRACOST_CLI_AUTHENTICATION_TOKEN`. ADR-022
   remains immutable; this ADR records the correction.
6. **Agent execution boundary.** Documentation must state that the agent did not
   run live GitHub/GitLab pipelines, did not create AWS resources, and did not
   run mutating infrastructure commands.

## Alternatives considered

| Alternative | Why it was not chosen |
|---|---|
| Leave evidence labels implicit in each document | Reviewers would have to infer status from scattered notes; easy to overclaim. |
| Mark everything as "demo only" | Hides the real local runtime evidence and the useful offline validation already present. |
| Update ADR-022 in place | ADRs are immutable once accepted; rewriting would erase history. |
| Add runtime measurements during documentation | The agent cannot safely or credibly generate live AWS/load/chaos measurements; fabricated numbers would violate AGENTS.md. |

## Consequences

- Readers can distinguish local runtime evidence, offline validation, and
  human-run AWS or live-test steps.
- Docs require a small maintenance pass when a human captures real measurements:
  replace `TODO(measure)` and `TODO(capture)` markers and update the relevant
  status text.
- The Infracost secret name is unambiguous in Phase 11 docs, while ADR-022 keeps
  its original historical text.
- Security and demo docs must be careful not to present signing as admission
  enforcement until the deferred policy is implemented and verified.

## References

- [ADR-000: Local-first, zero-cost execution mode](ADR-000-local-first-zero-cost.md)
- [ADR-004: Local substitutes for AWS-specific components](ADR-004-local-substitutes.md)
- [ADR-022: CI trust boundaries, digest-based signing and offline workflow validation](ADR-022-ci-trust-boundaries-and-offline-validation.md)
- [ADR-023: Application-only hardening scope and deferred signature admission](ADR-023-policy-scope-and-deferred-signature-admission.md)
- [ADR-031: Infracost CI comment-file workflow](ADR-031-infracost-ci-comment-workflow.md)
- `AGENTS.md` sections 5, 7 and 12
- `docs/SETUP.md`
- `docs/costs.md`
- `docs/resilience.md`
