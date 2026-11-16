# Specs

Plans written by the `planner` agent for M and L tasks (see `.claude/skills/core-planning`).

- One file per change: `YYYY-MM-DD-<slug>.md`.
- Status flow: `draft` → `needs-input` → `approved` → `in-progress` → `done` (or `abandoned`).
- Approve a spec by telling Claude so, or by setting `status: approved` yourself and running `/feature docs/specs/<file>.md`.
- Keep finished specs: they explain why the code looks the way it does. Durable architecture decisions also go to `docs/DECISIONS.md`.
