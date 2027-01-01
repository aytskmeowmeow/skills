# Skills

A collection of Claude Code / Antigravity skills and workflow components for development.

> Japanese version: [README.ja.md](./README.ja.md)

Four of these skills — `dev-workflow`, `task-docs`, `code-review`, `commit-workflow` — interlock with agent definitions (`agents/`), hooks (`hooks/`), and sandbox scripts (`scripts/`) to form a single development workflow. See [USAGE.md](./USAGE.md) for the architecture, routes, and setup guide.

## Available Skills

| Skill | Description |
|-------|-------------|
| [`dev-workflow`](./dev-workflow/SKILL.md) | Router & playbook-based development workflow — main agent works directly by default and delegates only context-isolated tasks (`implementer`, `doc-reviewer`, `code-reviewer`). Supports 4 routes (normal / light / ops / ops-small), single-place HTML spec & design approval (`spec-design.html`), acceptance-test-first isolation, bug-fix reproduction, and optional ADR management |
| [`task-docs`](./task-docs/SKILL.md) | Manages task context across `design.md` (specs/decisions), `impl.md` (plan/status/review log), `spec-design.html` (standalone user-approval view with diagrams & guardrail checkpoints, hidden from implementer), and `acceptance.md` (acceptance criteria, hidden from implementer), plus secret-value hygiene and optional ADR (`docs/adr/`) conventions |
| [`code-review`](./code-review/SKILL.md) | Single-reviewer 6-point checklist for working diffs — (1) external spec adherence, (2) impl.md consistency, (3) bugs & edge cases, (4) regression impact, (5) maintainability / secret exposure, (6) coding conventions not caught by lint |
| [`commit-workflow`](./commit-workflow/SKILL.md) | Enforces a git commit workflow — splits changes by semantic unit, writes messages via a temp file (`git commit -F`) in English summary + blank line + Japanese detail format, and defines footer & commit-timing rules |
| [`ts-type-safety`](./ts-type-safety/SKILL.md) | Enforces TypeScript coding conventions — bans `as` casts, `any`, and `@ts-ignore`, and provides safe alternatives |
| [`function-signature-typing`](./function-signature-typing/SKILL.md) | Enforces explicit type annotations on function signatures (arguments and return values) across statically-typed languages — turns inferred types into contracts that capture design intent |
| [`neverthrow-setup`](./neverthrow-setup/SKILL.md) | Sets up `neverthrow` in a TypeScript project: package install, `AppError` union type, `AppResult` alias, `fromXxx` helpers, and ESLint config |
| [`neverthrow-coding-rules`](./neverthrow-coding-rules/SKILL.md) | Enforces `neverthrow` coding conventions — bans raw `throw`, `try/catch` for logic errors, and unwrapped `Result` values |
| [`ai-friendly-lint-rules`](./ai-friendly-lint-rules/SKILL.md) | Design conventions for AI-friendly custom lint rules (tool-agnostic: ESLint / oxlint / Biome / Ruff / Clippy / RuboCop / PMD / custom AST scripts) — unifies the 4-element error message format, 3-tier escape hatches, A–E classification, and autofix rules |
| [`agent-collab`](./agent-collab/SKILL.md) | Bidirectional collaboration between Claude Code and Antigravity regardless of which agent was invoked — bundles `scripts/peer.sh` for CLI interop (auto host detection, read-only/edit/yolo modes, recursion guard, session continuation), non-invasive `dev-workflow` cross-review/implementation guides, and cross-tool task handoff protocols |

> Legacy workflow skills (`subagent-orchestration`, `design-impl-docs`, `implement-review-loop`, `code-review-agent`) have been moved to [`archive/`](./archive/).

## Companion Components

| Directory | Contents | Target in a Project |
|-----------|----------|---------------------|
| [`agents/`](./agents/) | Subagent definitions: `implementer.md`, `doc-reviewer.md`, `code-reviewer.md` | `.claude/agents/` or `.agents/agents/` |
| [`hooks/`](./hooks/) | Workflow & safety hooks (Claude Code & Antigravity dual-protocol: `acceptance-guard.sh`, `heading-id-check.sh`, `commit-workflow-*.sh`, `secret-file-guard.sh`, `gh-write-guard.py`, `ask-git-push.py`, `block-force-push.py`, etc.) | `.claude/hooks/` / `.agents/hooks/` (or global config) |
| [`scripts/`](./scripts/) | Docker Sandboxes VM isolation runner for `implementer` (`sandbox.sh`, `sandbox-skills.txt`) | `.claude/scripts/` |

## Skill Directory Structure

Each skill directory bundles everything related to that skill. Every skill keeps `SKILL.md` as a thin entry point (or lightweight router) and stores the rule body under `references/`.

- **Single-body style (default):** `SKILL.md` + `references/rules.md`
- **Router / playbook style (e.g., `dev-workflow`):** `SKILL.md` (router + route criteria) + `references/common.md` + `references/routes/` + `references/steps/`, so the agent only loads the playbook and steps needed for the current route.

### Type 1 — Rules only

```
ts-type-safety/
├── SKILL.md                  # thin entry point (frontmatter + 目的 / 参照 / 実行手順)
└── references/
    └── rules.md              # rule body
```

### Type 2 — Setup

```
neverthrow-setup/
├── SKILL.md                  # thin entry point
├── references/
│   └── rules.md              # setup procedure body
├── evals/                    # eval configs
│   └── evals.json
└── neverthrow-setup.skill    # distributable binary
```

### Type 3 — Coding rules with behavioral proof

```
neverthrow-coding-rules/
├── SKILL.md                          # thin entry point
├── references/
│   └── rules.md                      # rule body
├── evals/                            # eval configs
│   └── evals.json
├── neverthrow-coding-rules.skill     # distributable binary
└── workspace/                        # eval iteration results
    ├── trigger-eval.json
    ├── iteration-1/
    ├── iteration-2/
    └── iteration-3/
```

## Copying to a Project

### 1. Clone this repository

```bash
git clone git@github.com:ayatsuki-meowmeow/skills.git ~/skills
```

### 2. Copy a single skill

```bash
# From inside your project root
mkdir -p .claude/skills
cp -r ~/skills/ts-type-safety .claude/skills/
```

### 3. Copy the full development workflow bundle

```bash
# From inside your project root
mkdir -p .claude/skills .claude/agents .claude/hooks .claude/scripts

# Workflow skills
cp -r ~/skills/dev-workflow ~/skills/task-docs ~/skills/code-review ~/skills/commit-workflow .claude/skills/

# Subagents
cp ~/skills/agents/*.md .claude/agents/

# Project hooks
cp ~/skills/hooks/acceptance-guard.sh ~/skills/hooks/heading-id-check.sh .claude/hooks/

# Optional: Docker Sandboxes VM runner for implementer
cp ~/skills/scripts/sandbox.sh ~/skills/scripts/sandbox-skills.txt .claude/scripts/
```

See [USAGE.md](./USAGE.md) for configuring `.claude/settings.json` / `CLAUDE.md` and Antigravity (`~/.gemini/config/` / `.agents/`).

### 4. Global setup for Antigravity

In Antigravity, register `~/skills` directly via `~/.gemini/config/skills.json` (no symlinks required):

```json
{
  "entries": [
    {
      "path": "~/skills",
      "exclude": ["archive", "agents", "hooks", "scripts", "docs"]
    }
  ]
}
```

See [USAGE.md](./USAGE.md) for Antigravity `hooks.json` and per-project `.agents/` setup.
