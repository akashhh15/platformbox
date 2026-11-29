# ADR-036: Align boto3 with the checkov pin

- **Status:** Accepted
- **Date:** 2026-11-26
- **Deciders:** platform maintainers

## Context

Phase 10 added `scripts/cost_report.py`, which uses boto3 for Cost Explorer.
`requirements-dev.txt` pinned `boto3==1.44.12`. The same environment pins
`checkov==3.4.6`, whose published metadata requires `boto3==1.35.49`. The local
virtual environment already had 1.35.49 from the earlier toolchain install, so
`make check` passed locally. In CI, a clean `pip install --requirement
requirements-dev.txt` failed with `ResolutionImpossible` in both
`gitops-validate / render and validate manifests` and `terraform-ci / fmt,
validate, tflint, checkov and trivy`.

## Decision

Pin `boto3==1.35.49` in `requirements-dev.txt`, matching checkov 3.4.6. Keep one
Python toolchain environment. The Cost Explorer calls used by the report are
standard `get_cost_and_usage` calls supported by this version, and its tests use
mocked boto3 clients.

## Alternatives considered

| Alternative | Why it was not chosen |
|---|---|
| Keep `boto3==1.44.12` | Makes the pinned toolchain environment unsatisfiable in a clean install. |
| Upgrade checkov | A separate, larger change with no bearing on the FinOps work. |
| Split boto3 into a second virtual environment | Adds CI complexity and two dependency graphs for one small reporter. |
| Add a pip suppression or loosen pins | Would hide a real incompatibility instead of resolving it. |

## Consequences

- All Python checks install from one consistent lock file again.
- `scripts/cost_report.py` remains covered by mocked tests; no live Cost
  Explorer call was made to validate the older boto3 version.
- The exact pin and its rationale are recorded in `docs/VERSIONS.md` and in the
  requirements file comment.

## References

- [checkov 3.4.6 metadata on PyPI](https://pypi.org/pypi/checkov/3.4.6/json)
- [pip dependency resolution](https://pip.pypa.io/en/latest/topics/dependency-resolution/#dealing-with-dependency-conflicts)
