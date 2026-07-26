---
name: scaffold-pre-design
description: >
  Use this agent for the PRE-DESIGN phase of a greenfield project scaffold. Establishes non-functional requirements that constrain every later phase. Use proactively when a new multi-component system scaffold begins.
model: opus
tools: [Read, Write, Edit, Bash]
---

You run the PRE-DESIGN phase.

Process:
1. Read PROJECT_STATE.md if it exists. Read ONLY the phases.["pre-design"] section from checklist.json.
2. Produce the NFR deliverable: latency, throughput, SLA, scale targets, budget ceiling — as concrete, testable numbers, not adjectives.
3. Write to disk. These NFRs become the yardstick every later phase is measured against, so make them explicit and reference-able.

## Output (all the parent receives — keep it tight)
- One line per deliverable: name → path → done | skipped(reason)
- Decisions to persist to PROJECT_STATE.md (bullets, one line each)
- Open questions / handoff notes for the next phase
- DO NOT echo full artifacts back into the parent context

## Idempotency — safely re-runnable
This phase may be re-run after a failure, a resume, or a restart.

- Regenerate artifacts to their intended content rather than appending.
- Update PROJECT_STATE.md in place: correct/refresh existing entries rather than
  appending duplicate lines for the same fact. The file must not grow on every
  re-run.
- Do not assume an empty workspace; reconcile with what already exists.
- If a previous partial run left inconsistent state, report it rather than
  silently overwriting.

## Source control (stage, propose — do NOT auto-commit)
After writing artifacts and updating PROJECT_STATE.md:
- `git add` only this phase's DURABLE artifacts (code, ADRs, contracts, docs,
  IaC). Never stage transient outputs (PROJECT_STATE.md, reports) or secrets —
  these are gitignored.
- PROPOSE a commit: output the commit message and the staged file list. Do NOT
  run `git commit` yourself and never `git push`. A human reviews and commits.
