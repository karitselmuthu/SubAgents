# Scaffold subagents — v2 (hold against the skill)
[![Top language](https://img.shields.io/github/languages/top/karitselmuthu/SubAgents?style=flat-square)](https://github.com/karitselmuthu/SubAgents/languages)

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
| scaffold-setup-local.md | setup-local | haiku  | Local dev env, repo init — cloud-neutral, build time |
| scaffold-setup-cloud.md | setup-cloud | haiku  | Cloud IaC + remote state — on-demand, additive only |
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
pre-design → design → plan → setup-local → impl → test → docs → ops → wrap
   ...then, on demand, later:  setup-cloud (target_cloud = aws | azure | gcp)

Notes on this order:
- `setup` is placed before `impl` (infra-first): IaC provisions for the
  components decided in design. This is a convention choice, not a hard
  dependency — setup can also run after impl.
- `test` MUST come before `ops`: the ops CI/CD pipeline needs the test suite to
  exist, and code should be verified against NFRs before operational tooling is
  built around it.
- `docs` and `test` share impl as their input and are independent of each other,
  so they may run in parallel after impl; here test is listed first because it
  feeds ops downstream and docs does not.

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

## Built-in guarantees (production drills)

| # | Concern | How it's handled | Where |
|---|---------|------------------|-------|
| 1 | Secrets in local dev | `SecretProvider` seam; `LocalSecretsProvider` reads a git-ignored `.env` of dev-only values; per-cloud implementations in cloud setup | design (decision), setup-local (local impl), setup-cloud (cloud impl), gate (enforce) |
| 2 | Terraform state | Remote backend bootstrapped **before** main IaC (S3+DynamoDB / Storage+lease / versioned GCS). Never local `.tfstate`. On failure: `plan` to reconcile, **never** auto-destroy | setup-cloud |
| 3 | Constraint loss across model tiers | design emits `NFR_CONTRACT.md` (atomic, ID'd, testable); impl emits `NFR_COVERAGE.md` mapping every ID; **gate blocks the build** on any uncovered ID | design, impl, gate |
| 4 | Cloud-native features vs portability | Two-tier abstraction: portable common core + **explicitly guarded** capability escape hatches (`supports(...)`) with declared fallbacks; asymmetry documented, never faked | impl |
| 5 | Failure recovery | Every phase is idempotent — regenerate not append, update in place, reconcile don't wipe. Per-phase commits give a second resume point | all phases |

**Note on resume (5):** `PROJECT_STATE.md` records phases completed and the next
phase to run, so resume is *possible* — but whether the orchestrator uses it to
resume vs. restarting at phase 1 depends on the orchestrator. Verify that
behavior for your runtime. Idempotency is what makes a restart safe-but-wasteful
rather than destructive.

## Source control & HITL

- `scaffold-setup-local` runs `git init` + writes `.gitignore` **before** any
  code is generated (excludes `.env`, `PROJECT_STATE.md`, reports; commits
  `.env.example`).
- Every phase stages its durable artifacts and **proposes** a commit — no agent
  runs `git commit` or `git push`.
- **Human approval checkpoints: design, impl, setup-cloud.** These stop and
  present the staged diff for review. Other phases batch into those reviews to
  avoid approval fatigue.

## Governance & compliance

Added in response to a governance/compliance review. The design principle: these
are **enforced properties woven through the phases**, not bolt-on agents that can
be skipped.

### Governance — traceability (enforced)
The chain **NFR → ADR → impl → test → ops** is now required and gate-checked:
- `scaffold-design` emits `NFR_CONTRACT.md` where every constraint carries its
  `[ADR-nn]`, plus `DECISION_REGISTRY.md` recording why each choice was made.
- `scaffold-impl` carries the ADR link into `NFR_COVERAGE.md` and names the test.
- `scaffold-test` produces `NFR_VERIFICATION.md` proving each named test exists
  and passed.
- `scaffold-ops` records `OPS_TRACEABILITY.md` for constraints enforced at the
  ops layer.
- **The gate blocks the build on any broken link** — an NFR with no ADR, an ADR
  missing from the registry, a coverage line that dropped its ADR or names no
  test, or a named test with no verification. Tested: all breaks exit 2 (block).

### Governance — approval workflow
Already present as the three HITL checkpoints (design, impl, setup-cloud). The
approving human is the commit author on the approved commit — that is the
sign-off record.

### Compliance — analysis agent
`compliance-analyst.md` maps artifacts to a named standard (GDPR / HIPAA / PCI
DSS / ISO 27001) and flags gaps as REQUIRED human actions. **It is analysis
only and explicitly does NOT certify compliance** — its report states that a
qualified human must make the compliance determination. Automated compliance
*checks* (IaC scans, dependency audits, RBAC review) belong in the gate/ops as
enforcement; continuous runtime monitoring is an ops deliverable (AWS Config /
Azure Policy / GCP SCC), not something a build-time agent can do.

> Boundary that matters: a build-time subagent owns build-time governance.
> Runtime compliance monitoring is deployed infrastructure the ops phase
> provisions — not the agent itself.
