# AGENTS.md

@[CLAUDE.md](./CLAUDE.md)

## Antigravity 向けの補足

- このリポジトリのスキルとフックは **Claude Code と Antigravity の両方**で使えるように設計しています。
- Antigravity でこのリポジトリを開くと、`.agents/skills.json` と `.agents/hooks.json` が自動で読み込まれます。
- `hooks/` 配下のスクリプトは標準入力 JSON の形式（`toolCall` / `hookEventName` の有無）から Antigravity か Claude Code かを自動判別します。
  - Antigravity モードでは、ブロック (`deny`)・確認 (`force_ask` / `ask`)・通過 (`{}`) いずれも `exit 0` で camelCase の JSON を標準出力に返します（`exit 2` は Antigravity では fail-open になるため使いません）。
  - Claude Code モードでは従来どおり `exit 2` + `stderr` / `hookSpecificOutput` JSON を返します。
