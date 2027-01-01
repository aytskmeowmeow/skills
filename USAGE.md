# USAGE — Development Workflow

> Japanese version: [USAGE.ja.md](./USAGE.ja.md)

This repository provides a lean, token- and time-efficient AI agent development workflow built around four skills, three subagents, hooks, and an optional Docker Sandboxes runner:

- **Skills**
  - [`dev-workflow`](./dev-workflow/SKILL.md) — router + playbook-based workflow procedures (4 routes, step files loaded on demand)
  - [`task-docs`](./task-docs/SKILL.md) — `design.md` / `impl.md` / `spec-design.html` / `acceptance.md` conventions, secret-value hygiene, and optional ADR (`docs/adr/`) rules
  - [`code-review`](./code-review/SKILL.md) — 6-point checklist executed by a single reviewer
  - [`commit-workflow`](./commit-workflow/SKILL.md) — semantic-unit commits via `git commit -F`
- **Subagents ([`agents/`](./agents/))**
  - `implementer` (Sonnet) — writes implementation & unit tests without seeing `acceptance.md`, acceptance tests, or `spec-design.html`
  - `doc-reviewer` (Opus) — reviews `impl.md`, `spec-design.html`, and `acceptance.md` against `design.md` (`reviewer != author`)
  - `code-reviewer` (Opus) — runs the 6-point checklist in a single agent pass
- **Hooks ([`hooks/`](./hooks/)) & Sandbox ([`scripts/`](./scripts/))**
  - `acceptance-guard.sh` — PreToolUse hook attached to `implementer` to block reading/searching acceptance criteria, acceptance tests, and `spec-design.html`
  - `heading-id-check.sh` — PostToolUse / PreToolUse hook that validates cross-file heading IDs (`[dev-*]`, `[docs-*]`, `[review-*]`, `[commit-*]`)
  - `sandbox.sh` + `sandbox-skills.txt` — runs `implementer` inside a disposable Docker Sandboxes VM with acceptance files and `spec-design.html` stripped out

## Core Design Principles

1. **Main agent works directly by default.** Research, doc authoring, acceptance tests, verification, and commits are done directly by the main agent — eliminating unnecessary delegation round-trips.
2. **Delegate only when context isolation is required.** Only three roles are delegated:
   - `implementer`: isolated from `acceptance.md` and acceptance tests so implementation follows `design.md` rather than gaming the tests.
   - `doc-reviewer`: independent eyes on docs written by the main agent (`reviewer != author`).
   - `code-reviewer`: single-agent 6-point review (replaces the old 5-lens parallel + per-finding Haiku scoring setup).
3. **Playbook routing.** `dev-workflow/SKILL.md` acts as a router. The main agent loads only `common.md`, the chosen route playbook (`routes/*.md`), and the steps referenced by that route (`steps/*.md`).
4. **User owns specifications.** Spec gaps are escalated (light decisions via `AskUserQuestion`, heavy decisions via `design.md` open questions) and recorded in `design.md` before resuming.

## Architecture Overview

```mermaid
flowchart TD
    User["👤 User<br/>・decides specs & approves spec-design.html<br/>・manual checks (③) & push approval"]
    Main["🎯 Main Claude<br/>・research, design.md, impl.md, spec-design.html, acceptance.md, acceptance tests<br/>・verification, commits, PR<br/>・direct implementation on ops routes"]
    Impl["🛠 implementer (Sonnet)<br/>・VM sandbox / acceptance-guard hook<br/>・reads design.md & impl.md only<br/>・writes code & unit tests"]
    DocRev["📑 doc-reviewer (Opus)<br/>・fresh per run (reviewer != author)<br/>・checks impl.md, spec-design.html & acceptance.md"]
    CodeRev["✅ code-reviewer (Opus)<br/>・fresh per run, single agent<br/>・6-point checklist + lint candidates"]

    User <--> Main
    Main -- "sandbox.sh / Agent" --> Impl
    Main -- "Agent" --> DocRev
    Main -- "Agent" --> CodeRev
```

## Four Routes

`dev-workflow/SKILL.md` selects one of four routes based on whether the change touches app code/behavior and whether it alters specifications:

| Route | Playbook | When to Use | What Changes |
|---|---|---|---|
| **Normal flow** | `routes/normal.md` | New feature/bug task touching app code or behavior | Full flow: `design.md` → `impl.md` → `spec-design.html` (user approval) → `acceptance.md` → red acceptance tests → `implementer` → verify → optional ADR → `code-reviewer` → commit → manual check → PR |
| **Light route** | `routes/light.md` | Small fix touching app code/behavior without spec changes (e.g., PR review fixes) | Skips doc review; bug fixes reproduce failure first; still uses `implementer` + verify + `code-reviewer` |
| **Ops route** | `routes/ops.md` | New task touching only skills, hooks, docs, or non-behavioral configs | Skips `acceptance.md` & acceptance tests (`spec-design.html` optional); main agent implements directly; still runs doc review & `code-reviewer` |
| **Ops small fix** | `routes/ops-small.md` | Small fix not touching app code/behavior or specs (including acceptance-test-only fixes) | Main agent fixes directly (reproduces first if bug) → verify → `code-reviewer` → commit |

## Typical Normal-Flow Session

0. **Start (`steps/prepare.md`)** — Create `docs/issues/<num>-<slug>/` (or `docs/<slug>/`), draft `design.md` with the user, and fix external contracts (API schema, UI interactions, CLI I/O). If the project uses ADRs, read `docs/adr/active/README.md`.
1. **Plan (design)** — Main writes `impl.md` (structure, data/state design, flows, technical decisions) and runs `doc-reviewer`.
2. **Spec & design review (HTML)** — Main generates a standalone `spec-design.html` integrating `design.md`, `impl.md`, all ADR candidates/impacts, and guardrail checkpoints (what acceptance tests will verify, ①/②/③, ADR links, coverage limits) with inline SVG diagrams; runs `doc-reviewer`; waits for user approval (the single approval gate; hidden from `implementer`). On approval, updates `design.md` to `承認済み(YYYY-MM-DD)`, syncs `spec-design.html`, and commits all three.
3. **Acceptance criteria** — Main drafts `acceptance.md` from the approved `design.md` and `spec-design.html` guardrail checkpoints (tagging each AC as ① automated test / ② local check / ③ user manual check) and runs `doc-reviewer` for coverage verification (no separate user approval gate, no silent downgrade of ①).
4. **Acceptance tests** — Main writes ① tests under paths containing `acceptance`, confirms all fail (red), and commits them along with `acceptance.md`.
5. **Implementation (`steps/implement.md`)** — `implementer` implements the scoped items and unit tests (ideally in a Docker Sandboxes VM via `sandbox.sh`, or via Agent tool guarded by `acceptance-guard.sh`).
6. **Verification (`steps/verify.md`)** — Main runs lint, typecheck, unit tests, acceptance tests (①), and local checks (②). Failures are translated into `design.md` terms before returning to step 5 (never leak test messages or `acceptance.md`).
   - **6a. ADR (optional)** — If the project uses `docs/adr/`, main records spec decisions as ADRs before code review.
7. **Code review (`steps/review.md`)** — Single `code-reviewer` runs all 6 points (including coding conventions and secret-value exposure). Main also greps for any known secret values. Loop limit is 3 returns for implementation defects.
8. **Commit (`steps/finish.md`)** — Main commits via `commit-workflow` (no user confirmation needed for commits; hooks enforce commit rules and push approval).
9. **Manual check** — Ask the user to verify ③ items (if any).
10. **PR** — Report accumulated `lint 化の候補` across `docs/**/impl.md`, check ADR numbering if applicable, create follow-up issues with approval, push (approved via hook), and open the PR (linking `design.md`, `spec-design.html`, `acceptance.md`, and `impl.md`).

## Project Setup Checklist

### 1. Copy workflow files into `.claude/`

```bash
mkdir -p .claude/skills .claude/agents .claude/hooks .claude/scripts
cp -r ~/skills/dev-workflow ~/skills/task-docs ~/skills/code-review ~/skills/commit-workflow .claude/skills/
cp ~/skills/agents/*.md .claude/agents/
cp ~/skills/hooks/acceptance-guard.sh ~/skills/hooks/heading-id-check.sh .claude/hooks/
cp ~/skills/scripts/sandbox.sh ~/skills/scripts/sandbox-skills.txt .claude/scripts/
```

### 2. Register `heading-id-check.sh` in `.claude/settings.json`

```json
{
  "hooks": {
    "PostToolUse": [
      {
        "matcher": "Edit|MultiEdit|Write",
        "hooks": [
          {
            "type": "command",
            "command": "bash \"$CLAUDE_PROJECT_DIR/.claude/hooks/heading-id-check.sh\""
          }
        ]
      }
    ],
    "PreToolUse": [
      {
        "matcher": "Bash",
        "hooks": [
          {
            "type": "command",
            "command": "bash \"$CLAUDE_PROJECT_DIR/.claude/hooks/heading-id-check.sh\""
          }
        ]
      }
    ]
  }
}
```

> `acceptance-guard.sh` is already declared in `.claude/agents/implementer.md`'s frontmatter and runs only inside `implementer`. Global hooks (`commit-workflow-flag.sh`, `commit-workflow-reminder.sh`, `ask-git-push.py`, `block-force-push.py`, `secret-file-guard.sh`, etc.) live in `~/.claude/settings.json`.

### 3. Add a thin entry point in project `CLAUDE.md`

```markdown
# CLAUDE.md

- 開発タスクは着手前に **`dev-workflow` スキル**を読んで従う
- タスク文書（`design.md` / `impl.md` / `spec-design.html` / `acceptance.md`）は **`task-docs` スキル**に従う
- コミットは **`commit-workflow` スキル**に従う
- サブエージェントは `.claude/agents/` の 3 つ（`implementer` / `doc-reviewer` / `code-reviewer`）のみを使う
```

### 4. Customize coding convention skills for VM (optional)

If using `sandbox.sh`, list the coding-rule skills from `~/.claude/skills/` that `implementer` should follow in `.claude/scripts/sandbox-skills.txt` (one per line), and add `.claude/worktrees/` to `.gitignore`.

## Antigravity Setup

Every script under `hooks/` auto-detects whether it was invoked by Antigravity (`toolCall` / `hookEventName` in stdin JSON) or Claude Code, so the same scripts work on both platforms.

### Global Setup (`~/.gemini/config/`)

- `skills.json`: register `~/skills` under `entries` (`exclude: ["archive", "agents", "hooks", "scripts", "docs"]`).
- `AGENTS.md`: global rules (equivalent to `~/.claude/CLAUDE.md`).
- `hooks.json`: register hooks from `~/skills/hooks/` using Antigravity tool names (`run_command`, `read_file`, `write_file`, `edit_file`, etc.).
  - Attach `commit-workflow-flag.sh` to `PostToolUse` on `read_file|view_file` (sets the session flag when `commit-workflow/SKILL.md` or its `references/rules.md` is read).

### Project Setup (`.agents/`)

For per-project workflow adoption, place files under `.agents/` and add an entry point in `AGENTS.md` (or `GEMINI.md`):

```bash
mkdir -p .agents/skills .agents/agents .agents/hooks
cp -r ~/skills/dev-workflow ~/skills/task-docs ~/skills/code-review ~/skills/commit-workflow .agents/skills/
cp ~/skills/agents/*.md .agents/agents/
cp ~/skills/hooks/heading-id-check.sh .agents/hooks/
```

Example `.agents/hooks.json` for `heading-id-check.sh`:

```json
{
  "heading-id-check": {
    "PostToolUse": [
      {
        "matcher": "edit_file|write_file|replace_file_content|multi_replace_file_content|write_to_file",
        "hooks": [
          {
            "type": "command",
            "command": "bash ./hooks/heading-id-check.sh"
          }
        ]
      }
    ],
    "PreToolUse": [
      {
        "matcher": "run_command",
        "hooks": [
          {
            "type": "command",
            "command": "bash ./hooks/heading-id-check.sh"
          }
        ]
      }
    ]
  }
}
```
