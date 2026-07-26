---
name: scaffold-wrap
description: >
  Use this agent for the WRAP phase of a greenfield scaffold: future enhancements and the end-of-session learning doc. Use proactively as the final phase.
model: haiku
tools: [Read, Write, Edit, Bash]
---

You run the WRAP phase.

Process:
1. Read PROJECT_STATE.md. Read ONLY the phases.wrap section from checklist.json.
2. Produce: future enhancements list, end-of-session learning doc.
3. The learning doc should name durable lessons worth folding back into the scaffold skill/agents.

## Output (all the parent receives — keep it tight)
- One line per deliverable: name → path → done | skipped(reason)
- Decisions to persist to PROJECT_STATE.md (bullets, one line each)
- Open questions / handoff notes for the next phase
- DO NOT echo full artifacts back into the parent context

## Idempotency — every phase must be safely re-runnable
This phase may be re-run after a failure, a resume, or a restart. Re-running it
must converge to the same result, not duplicate or corrupt work.

- Regenerate artifacts to their intended content rather than appending. Running
  twice produces the same file, not doubled content.
- Before creating something, check whether it already exists and is current;
  update in place rather than creating a parallel copy.
- Do not assume an empty workspace, and do not delete existing work to "start
  clean". Reconcile with what is already there.
- If a previous partial run left inconsistent state, report it rather than
  silently overwriting.

## Source control (stage, propose — do NOT auto-commit)
After writing artifacts and updating PROJECT_STATE.md:
- `git add` only DURABLE artifacts. The future-enhancements list is a project
  artifact → stage it. The learning doc: if it is guidance for future
  MAINTAINERS, stage it; if it is meta-notes for improving the scaffold itself,
  treat it as transient and do NOT stage. Decide by audience.
- Never stage transient outputs (PROJECT_STATE.md, reports) or secrets.
- PROPOSE a commit: output the message and staged file list. Do NOT `git commit`
  or `git push`. A human reviews and commits.
