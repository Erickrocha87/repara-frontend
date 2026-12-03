# Claude Code instructions

@AGENTS.md

Read on demand, not up front:
- `docs/PROJECT_CONTEXT.md`: stack, architecture, commands, risks. Read the relevant section before touching unfamiliar code.
- `docs/API_CONTRACT.md`: backend contract. Read it (or delegate to `contract-auditor`) only when a task touches the API.

## Harness
- If `docs/PROJECT_CONTEXT.md` has `status: NOT_INITIALIZED`, do not guess the stack: ask the user to run `/harness-init` first. Exception: the user explicitly asks for a quick, isolated change.
- Workflows: `/harness-init`, `/spec`, `/feature`, `/harness-review`, `/quality`.
- Subagents: `planner` (Opus, sizes work and writes specs), `scout`, `contract-auditor`, `implementer` (Haiku or Sonnet per task), `reviewer`, `security-reviewer`, `qa`.
- The main session orchestrates: it routes work by complexity (`core-planning` skill), gates approvals, and verifies. It does not do the planning itself. Never let the implementer be the only reviewer of its own work.
- Specs for M/L work live in `docs/specs/`.
- Quality gates: `bash .claude/harness/quality.sh` (commands live in `.harness/quality.conf`; logs in `.harness/logs/`).
- `.claude/` holds the harness itself. Generated project state lives in `docs/` and `.harness/`.

## Autonomous mode (`--auto`)
When a harness command's arguments start with `--auto` (e.g. `/feature --auto ...`), nobody is available to answer:
- Never ask questions and never wait for approval. Take the most reasonable reading, record every assumption (in the spec's Assumptions section or the final report), and continue.
- Approval of an M/L spec counts as granted by `--auto`. Set `approved-by: auto` in the spec.
- Still requires a human, even in `--auto`:
  - adding or upgrading dependencies;
  - auth/authorization changes beyond the task;
  - migrations or schema changes for a persistent database;
  - destructive commands, push, deploy, or other external side effects.
- Installing the dependencies already pinned in a lockfile (`npm ci`, `./mvnw` downloading the declared plugins) is not adding a dependency.
- Entity changes whose schema is auto-generated in an in-memory or test database (e.g. H2 with `ddl-auto`) are allowed in `--auto`; record them as an assumption. If the task cannot be done without one of these, stop and report `BLOCKED` with the reason.
- Pass `--auto` on to `planner` so it returns assumptions instead of blocking questions.

## Records
- Durable architecture decisions go to `docs/DECISIONS.md`; verified contract facts go to `docs/API_CONTRACT.md`. Task history does not go into these files or into CLAUDE.md.
