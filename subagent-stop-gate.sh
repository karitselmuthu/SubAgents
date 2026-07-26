#!/usr/bin/env bash
# SubagentStop gate — enforces non-negotiables before a scaffold subagent's
# result is accepted. This is ENFORCEMENT, not a nudge: unlike skill text, a
# hook runs deterministically every time.
#
# SKETCH ONLY. Verify against the official SubagentStop hook spec for YOUR
# Claude Code version before relying on it:
#   - exact event name (SubagentStop) and stdin JSON shape
#   - which field carries the subagent's output / changed files
#   - blocking semantics: on blocking-capable events exit 2 blocks; exit 1
#     blocks NOTHING (the classic footgun); JSON decisions parse only on exit 0
#
# Register in settings.json under hooks.SubagentStop. Test by piping a sample
# JSON payload in and checking: echo $?

set -euo pipefail
INPUT="$(cat)"

fail() { echo "SubagentStop gate BLOCKED: $1" >&2; exit 2; }   # exit 2 = block

# --- 1. No secrets in produced files -------------------------------------
# Adjust the path field to match the real stdin schema for your version.
CHANGED="$(printf '%s' "$INPUT" | python3 -c '
import sys,json
try: d=json.load(sys.stdin)
except Exception: print(""); sys.exit(0)
# EDIT to the real field carrying changed/created file paths:
paths=d.get("changed_files") or d.get("output_files") or []
print("\n".join(paths) if isinstance(paths,list) else "")
' 2>/dev/null || true)"

if [ -n "${CHANGED:-}" ]; then
  while IFS= read -r f; do
    [ -f "$f" ] || continue
    # crude secret scan — replace with your org scanner (gitleaks, trufflehog)
    if grep -Eiq '(aws_secret_access_key|-----BEGIN [A-Z ]*PRIVATE KEY-----|api[_-]?key["'\'' ]*[:=])' "$f"; then
      fail "possible secret in $f"
    fi
  done <<< "$CHANGED"
fi

# --- 2. NFR contract coverage (impl phase) -------------------------------
# Every constraint ID in NFR_CONTRACT.md must appear in NFR_COVERAGE.md.
# This is what makes model tiering safe: it does not matter whether a cheaper
# model wrote impl — an unmapped constraint blocks the build regardless.
# Runs only when both files exist (i.e. after design + impl).
if [ -f NFR_CONTRACT.md ] && [ -f NFR_COVERAGE.md ]; then
  MISSING="$(python3 - <<'PY' 2>/dev/null || true
import re
def ids(path):
    out=set()
    for line in open(path):
        m=re.match(r'\s*(NFR-\d+)\b', line)
        if m: out.add(m.group(1))
    return out
contract=ids('NFR_CONTRACT.md')
covered=ids('NFR_COVERAGE.md')
missing=sorted(contract-covered)
print(",".join(missing))
PY
)"
  if [ -n "${MISSING:-}" ]; then
    fail "NFR constraints not covered in NFR_COVERAGE.md: ${MISSING}"
  fi
elif [ -f NFR_CONTRACT.md ] && [ ! -f NFR_COVERAGE.md ]; then
  fail "NFR_CONTRACT.md exists but impl produced no NFR_COVERAGE.md"
fi

# --- 3. No out-of-scope writes (example: block writes outside project) ----
# Add your own path-allowlist check here if needed.

# --- 3. (impl/test phases) tests must pass --------------------------------
# Uncomment and point at your runner if you want this enforced at the gate:
# if ! bash -lc 'pytest -q' >/dev/null 2>&1; then fail "tests failing"; fi

exit 0   # clean → allow the subagent result
