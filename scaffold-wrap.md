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
