# Contributing to Cloud Platform in a Box

Thank you for contributing. This repository is a production-style portfolio
platform with a strict quality bar: changes must be reviewable, reproducible,
and honest about what was validated.

## Ground rules

- **Local-first, zero cost.** The default path runs on a local `kind` cluster.
  Do not create, modify, or delete AWS resources. AWS Terraform is validated
  with `terraform fmt`, `terraform init -backend=false`, `terraform validate`,
  `terraform test`, `tflint`, `checkov`, and `trivy`; it is never applied by the
  agent.
- **No secrets.** Never commit keys, tokens, passwords, webhook URLs, or real
  account identifiers. Use placeholders and document them in `docs/SETUP.md`.
- **Verify, do not guess.** Pin tool, chart, image, provider, module, and
  GitHub Action versions. Record version decisions in `docs/VERSIONS.md` and
  non-obvious design decisions in `docs/adr/`.
- **Small, reviewable changes.** One logical change per commit. Do not mix
  refactors, feature work, and unrelated cleanup.

## Branches and commits

- Branch naming: `phase/<n>-<slug>` for planned project phases, or a clear
  Conventional Commit-style branch such as `feat/...`, `fix/...`, or `docs/...`.
- Use Conventional Commits: `feat:`, `fix:`, `docs:`, `ci:`, `chore:`,
  `refactor:`, `test:`.
- Do not push directly to `main`. Do not merge, tag, or release without human
  approval.

## Local workflow

```bash
make tools-check
make fmt
make lint
make check            # includes check-docs
```

`make check` is the definition of done for a phase. If you cannot run a check,
report the exact command and why it could not run. Do not claim verification you
did not perform.

For local platform work:

```bash
make up
make local-smoke
make down
```

`make up` and `make down` manage only the local `kind` cluster and require
explicit confirmation. They do not touch AWS.

## Pull request checklist

Before opening or updating a PR:

- [ ] Scope is limited to the requested change.
- [ ] `make fmt`, `make lint`, and relevant validation/tests pass locally, or
      failures are explained with evidence.
- [ ] Docs, ADRs, and `PROGRESS.md` are updated when behaviour or decisions
      changed.
- [ ] New configuration values are documented; no placeholders are hidden.
- [ ] No secrets, generated credentials, or environment-specific private data
      are included.
- [ ] Evidence labels are honest: **runs locally** or **validated only on AWS**;
      unexecuted runtime work is marked **written and validated; runtime results
      pending** or `TODO(measure)` / `TODO(capture)`.

## Documentation and ADRs

- Keep docs aligned with code and manifests.
- Every non-obvious decision needs an ADR in `docs/adr/`.
- Do not invent costs, timings, SLO results, load results, or recovery numbers.
- For security reporting, see [SECURITY.md](SECURITY.md) and
  [.github/SECURITY.md](.github/SECURITY.md).
