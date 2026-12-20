---
name: agent-collab
description: |
  Claude Code と Antigravity のどちらを呼び出した側（メイン）であっても、もう一方のエージェントと双方向に協業するためのスキル。CLI 相互呼び出し（相談・セカンドオピニオン・レビュー・実装/編集）、既存 dev-workflow と非侵襲に併用するクロスレビュー・クロス実装、同一タスクのセッション横断引き継ぎを定義する。

  TRIGGER:
  - 「Claude Code に相談して / レビューさせて / 実装させて」「Antigravity に相談して / レビューさせて / 実装させて」「もう一方のエージェントにセカンドオピニオンを聞いて」など、別エージェントとの協業・クロスレビュー・クロス実装を求められたとき
  - 「Claude Code から Antigravity へ引き継ぎたい」「Antigravity の途中作業を Claude Code で続けたい」など、ツール横断でのタスク引き継ぎを求められたとき

  SKIP:
  - 単一エージェント内での通常のサブエージェント委譲（同一ツールの implementer / doc-reviewer / code-reviewer 起動のみ）
  - 協業や引き継ぎを伴わない通常の質問応答・単体開発作業
---

# Agent Collaboration (Claude Code ↔ Antigravity)

## 目的

ユーザーが Claude Code と Antigravity のどちらをメインとして呼び出したかにかかわらず、もう一方のエージェントへ相談・レビュー・実装を安全に委譲し、同一タスクをツール横断で引き継げるようにする。

## 参照

用途に応じて `references/` の該当ファイルを読む。

- `references/rules.md` — 協業の基本規約・`scripts/peer.sh` の使い方・権限モード・再帰防止・秘匿値/git安全策・サンドボックス注意点（最初に必ず読む）
- `references/dev-workflow-collab.md` — `dev-workflow` 併用時のクロスレビュー（`doc-reviewer` / `code-reviewer` 相当）とクロス実装（`implementer` 相当）の手順
- `references/handoff.md` — Claude Code ↔ Antigravity 間の同一タスク引き継ぎプロトコル
- `scripts/peer.sh` — CC ↔ AGY 相互呼び出しラッパー（ホスト自動判別・権限モード切替・再帰ガード・会話継続）

## 実行手順

1. `references/rules.md` を読み、今回の協業形態（相談・レビュー / 実装委譲 / `dev-workflow` 併用 / タスク引き継ぎ）を確認する。
2. 必要に応じて `references/dev-workflow-collab.md` または `references/handoff.md` を読む。
3. もう一方のエージェントを呼ぶときは、プロンプトをリポジトリ外の一時ファイルに書き出し、`scripts/peer.sh` 経由で実行する（既定は `--mode readonly`、編集・実装を任せるときのみ `--mode edit`）。
4. 応答をそのまま鵜呑みにせず、編集を伴う場合は `git status` / `git diff` とテスト・検証で結果を確認してからユーザーへ報告する。
