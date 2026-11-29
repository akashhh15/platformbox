#!/usr/bin/env bash
# Check documentation integrity: relative links, referenced make targets and scripts.
# This is a read-only quality gate; it never edits files or contacts a network.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

if command -v python >/dev/null 2>&1; then
  PYTHON_BIN="${PYTHON:-python}"
elif command -v python3 >/dev/null 2>&1; then
  PYTHON_BIN="${PYTHON:-python3}"
else
  echo "ERROR: Python is required to run scripts/check-docs.sh." >&2
  exit 1
fi

"$PYTHON_BIN" - <<'PY'
from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path.cwd()
EXCLUDED_DIRS = {
    ".git",
    ".terraform",
    ".venv",
    "tools",
    "node_modules",
    "__pycache__",
}

markdown_files = sorted(
    path
    for path in ROOT.rglob("*.md")
    if not any(part in EXCLUDED_DIRS for part in path.relative_to(ROOT).parts)
)
makefile = (ROOT / "Makefile").read_text(encoding="utf-8")
make_targets = set(re.findall(r"^([A-Za-z0-9_-]+):", makefile, flags=re.MULTILINE))

LINK_RE = re.compile(r"\[[^\]]*\]\(([^)]+)\)")
INLINE_CODE_RE = re.compile(r"`([^`\n]+)`")
MAKE_COMMAND_RE = re.compile(r"^\s*(?:\$\s*)?make\s+([A-Za-z0-9_-]+)\b")
SCRIPT_RE = re.compile(
    r"\b((?:scripts|chaos/experiments|loadtest)/[A-Za-z0-9_./-]+\.(?:sh|py|js))"
)
EXTERNAL_PREFIXES = ("http://", "https://", "mailto:", "#", "data:")

errors: list[str] = []
link_count = 0
make_count = 0
script_count = 0

for md in markdown_files:
    text = md.read_text(encoding="utf-8")
    rel_md = md.relative_to(ROOT)

    for raw_target in LINK_RE.findall(text):
        target = raw_target.strip().split()[0].strip("<>")
        if not target or target.startswith(EXTERNAL_PREFIXES):
            continue
        if "$" in target or "{" in target or "<" in target:
            continue
        link_count += 1
        path = (md.parent / target.split("#", 1)[0]).resolve()
        if not path.exists():
            errors.append(f"{rel_md}: broken relative link '{raw_target}'")

    in_fence = False
    fence_marker = ""
    for line_number, line in enumerate(text.splitlines(), start=1):
        stripped = line.strip()
        if stripped.startswith("```") or stripped.startswith("~~~"):
            marker = stripped[:3]
            if not in_fence:
                in_fence = True
                fence_marker = marker
            elif marker == fence_marker:
                in_fence = False
                fence_marker = ""
            continue

        commands = []
        if in_fence:
            match = MAKE_COMMAND_RE.match(line)
            if match:
                commands.append(match.group(1))
        else:
            for code in INLINE_CODE_RE.findall(line):
                match = MAKE_COMMAND_RE.match(code)
                if match:
                    commands.append(match.group(1))

        for target in commands:
            make_count += 1
            if target not in make_targets:
                errors.append(
                    f"{rel_md}:{line_number}: make target '{target}' is not defined "
                    "in Makefile"
                )

    for target in SCRIPT_RE.findall(text):
        script_count += 1
        if not (ROOT / target).is_file():
            errors.append(f"{rel_md}: referenced script '{target}' does not exist")

print(
    f"Checked {len(markdown_files)} markdown files: "
    f"{link_count} relative links, {make_count} make-target references, "
    f"{script_count} script references."
)
if errors:
    for error in errors:
        print(f"ERROR: {error}", file=sys.stderr)
    print(f"Documentation check failed with {len(errors)} error(s).", file=sys.stderr)
    raise SystemExit(1)

print("Documentation check passed.")
PY
