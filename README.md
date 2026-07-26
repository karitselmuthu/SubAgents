# Scaffold subagents — v2 (hold against the skill)

Nine per-phase subagents for the project-scaffold workflow, one per phase of
`checklist.json`. Each runs in its own context window and returns only a
summary — the structural fix for the high-context cost that the skill only
mitigates by manual `/clear`.

## ⚠️ Verify the format before building

The subagent spec has moved repeatedly (April 24 2026, v2.1.198, June 2026
Dynamic Workflows). Before relying on these files, confirm against the official
`/agents` docs for YOUR version:
- frontmatter fields (`name`, `description`, `model`, `tools`, `disallowedTools`)
- where agent files live (`.claude/agents/` project, `~/.claude/agents/` personal)
- that `model` accepts `opus|sonnet|haiku|<full-id>|inherit`
- the `SubagentStop` hook stdin schema (for the gate)

Generate a known-good baseline with `/agents` and diff these against it.

## Files

| Agent                   | Phase       | Model  | Why this model |
|-------------------------|-------------|--------|----------------|
| scaffold-pre-design.md  | pre-design  | opus   | NFRs constrain everything downstream — high stakes |
| scaffold-design.md      | design      | opus   | Architecture + threat model — most consequential reasoning |
| scaffold-plan.md        | plan        | sonnet | Sequencing/structuring, not novel reasoning |
| scaffold-impl.md        | impl        | sonnet | High-volume codegen |
| scaffold-docs.md        | docs        | haiku  | Formulaic prose from existing artifacts |
| scaffold-test.md        | test        | sonnet | Test/eval design needs care, not opus |
| scaffold-ops.md         | ops         | sonnet | IaC/observability/cost — structured |
| scaffold-setup.md       | setup       | haiku  | Mechanical local/cloud setup |
| scaffold-wrap.md        | wrap        | haiku  | Future notes + learning doc |

Per-phase model routing is the main cost lever a skill can't pull: opus only
where reasoning is high-stakes, haiku for formulaic work. `CLAUDE_CODE_SUBAGENT_MODEL`
can force one model for all subagents (org cost ceiling / compliance) and
overrides these per-file choices.

## State handoff

`PROJECT_STATE.md` is the contract between agents. A subagent gets ONLY its
system prompt + environment — nothing from the parent session — so everything
phase N+1 needs from phase N must be in PROJECT_STATE.md or on disk at a
referenced path. Keep it small: decisions and paths, never full artifacts.

## Orchestration

Run one phase per spawn, in dependency order:
pre-design → design → plan → impl → {docs, test} → ops → setup → wrap
(docs and test can run in parallel after impl.)

The parent stays lean because it only holds each subagent's summary. No manual
`/clear` needed — isolation is automatic.

## SubagentStop gate

`subagent-stop-gate.sh` enforces non-negotiables (no secrets, no out-of-scope
writes, optionally tests-pass) BEFORE a result is accepted. This is the
enterprise governance piece: a skill can request these; a hook guarantees them.
Sketch only — wire to your real scanner and verify the hook schema first.

## When to prefer this over the skill

- Phases are independent enough that a summary handoff suffices (impl vs ops: yes;
  design vs ADR where the ADR needs full design reasoning: maybe keep together).
- Per-phase model routing meaningfully cuts cost at your volume.
- You need enforced governance (SubagentStop) and org model ceilings.
- You want parallelism.

Otherwise the single-context skill is simpler and fine. Decide per phase
boundary, not wholesale — coupled phases that each need full prior context will
pay to rebuild it on every spawn and can cost MORE than the skill.
