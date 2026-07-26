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
#
# IMPORTANT ordering nuance: "NFR_CONTRACT.md exists but NFR_COVERAGE.md does
# not" is the NORMAL state after design and before impl. We must NOT block then.
# We only demand coverage once impl has actually run. Detect that from the
# finishing phase in the hook payload when available; otherwise be lenient
# (only check consistency of a coverage file that already exists).
PHASE="$(printf '%s' "$INPUT" | python3 -c '
import sys, json
try: d = json.load(sys.stdin)
except Exception: print(""); sys.exit(0)
# EDIT to the real field carrying the finishing subagent name in your version:
print(d.get("subagent_name") or d.get("agent") or d.get("phase") or "")
' 2>/dev/null || true)"

if [ -f NFR_CONTRACT.md ] && [ -f NFR_COVERAGE.md ]; then
  MISSING="$(python3 - <<'PY' 2>/dev/null || true
import re
def ids(path):
    out=set()
    for line in open(path):
        m=re.match(r'\s*(NFR-\d+)\b', line)
        if m: out.add(m.group(1))
    return out
print(",".join(sorted(ids('NFR_CONTRACT.md')-ids('NFR_COVERAGE.md'))))
PY
)"
  if [ -n "${MISSING:-}" ]; then
    fail "NFR constraints not covered in NFR_COVERAGE.md: ${MISSING}"
  fi
elif [ -f NFR_CONTRACT.md ] && [ ! -f NFR_COVERAGE.md ]; then
  # Only a failure if impl is the phase that just finished. If we cannot tell
  # the phase (payload field not wired yet), do NOT block — coverage may
  # legitimately not exist yet.
  case "$PHASE" in
    *impl*) fail "impl finished but produced no NFR_COVERAGE.md" ;;
    *) : ;;  # earlier phase or unknown → not a failure
  esac
fi

# --- 3. Traceability chain (governance) ----------------------------------
# Enforces NFR -> ADR -> impl -> test -> ops linkage across whatever artifacts
# exist so far. Each check runs only when its files are present, so it is inert
# on early phases and tightens as the pipeline progresses.
TRACE_RC=0
python3 - <<'PY' 2>/dev/null || TRACE_RC=$?
import re, sys, os

def lines(path):
    return open(path).read().splitlines() if os.path.exists(path) else None

problems = []

# 3a. Every NFR constraint must reference an ADR.
contract = lines('NFR_CONTRACT.md')
if contract:
    for ln in contract:
        m = re.match(r'\s*(NFR-\d+)\b', ln)
        if not m:
            continue
        if not re.search(r'\bADR-\d+\b', ln):
            problems.append(f"{m.group(1)} has no ADR reference in NFR_CONTRACT.md")

# 3b. Every ADR referenced by an NFR must exist in the decision registry.
registry = lines('DECISION_REGISTRY.md')
if contract and registry is not None:
    reg_ids = set(re.findall(r'\bADR-\d+\b', "\n".join(registry)))
    for ln in contract:
        for adr in re.findall(r'\bADR-\d+\b', ln):
            if adr not in reg_ids:
                problems.append(f"{adr} referenced in NFR_CONTRACT.md but missing from DECISION_REGISTRY.md")
elif contract and re.search(r'ADR-\d+', "\n".join(contract)) and registry is None:
    problems.append("NFR_CONTRACT.md references ADRs but DECISION_REGISTRY.md is absent")

# 3c. Coverage lines must preserve the ADR link and name a test.
coverage = lines('NFR_COVERAGE.md')
if coverage:
    for ln in coverage:
        m = re.match(r'\s*(NFR-\d+)\b', ln)
        if not m:
            continue
        if 'NOT IMPLEMENTED' in ln:
            continue
        if not re.search(r'\bADR-\d+\b', ln):
            problems.append(f"{m.group(1)} coverage line dropped its ADR link")
        if 'test:' not in ln:
            problems.append(f"{m.group(1)} coverage line names no test")

# 3d. Every named test must appear in the verification record.
verification = lines('NFR_VERIFICATION.md')
if coverage and verification is not None:
    verified = set(re.findall(r'NFR-\d+', "\n".join(verification)))
    for ln in coverage:
        m = re.match(r'\s*(NFR-\d+)\b', ln)
        if m and 'test:' in ln and 'NOT IMPLEMENTED' not in ln:
            if m.group(1) not in verified:
                problems.append(f"{m.group(1)} has a test in coverage but no line in NFR_VERIFICATION.md")

if problems:
    sys.stderr.write("TRACEABILITY_BREAK\n")
    for p in problems:
        sys.stderr.write("  - " + p + "\n")
    sys.exit(1)
sys.exit(0)
PY
if [ "$TRACE_RC" -ne 0 ]; then
  fail "traceability chain broken (see details above) — a constraint is not linked NFR->ADR->impl->test->ops"
fi

# --- 4. No out-of-scope writes (example: block writes outside project) ----
# Add your own path-allowlist check here if needed.

# --- 3. (impl/test phases) tests must pass --------------------------------
# Uncomment and point at your runner if you want this enforced at the gate:
# if ! bash -lc 'pytest -q' >/dev/null 2>&1; then fail "tests failing"; fi

exit 0   # clean → allow the subagent result
