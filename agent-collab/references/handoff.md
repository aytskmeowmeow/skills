# タスク引き継ぎプロトコル（Claude Code ↔ Antigravity）

ユーザーが Claude Code と Antigravity のどちらでタスクを開始しても、途中で作業状態を失わずにもう一方へ引き継ぐための手順。

## 原則

- **引き継ぎの正は会話ログではなくファイル**: タスク文書（`design.md` / `impl.md` / `spec-design.html` / `acceptance.md`）と git の作業状態だけで再開できる状態を保つ
- **ツール固有ディレクトリ（`.claude/` と `.agents/`）の差を意識して吸収する**: プロジェクトによって片方だけ配置されている場合も、両方配置されている場合もある

## 1. 引き継ぎ元（作業を中断して渡す側）のチェックリスト

ユーザーから「もう一方に引き継ぎたい」「ここで一旦切り替える」と言われたら、次をすべて済ませてから引き継ぎサマリを出力する:

1. **会話上の決定を `design.md` に転記する**:
   - チャットで合意した仕様や未決事項への回答を `design.md` の決定事項（`D<番号>`）へ転記し、未決事項から消す
   - まだ決まっていない論点があれば `U<番号>` として残す
2. **`impl.md` を最新化する**:
   - 現在の到達段階（例: `0. 開始` / `1. 方針(設計)` / `2. 仕様・設計レビュー(HTML)` / `5. 実装` / `6. 検証` / `7. レビュー`）
   - 「実装状況」の各項目の状態（`完了` / `進行中` / `未着手`）と確認した事実
   - 直近の検証結果（lint / 型チェック / テストの成否）と、残っているレビュー指摘
   - 未コミット変更がある場合、その意図と触っているファイル一覧
   - `sandbox.sh`（Docker Sandboxes VM）を使っている場合は、VM 名（`<タスク>`）と状態（`create` / `prepare` / `run` / `collect` のどこまで完了しているか）
3. **秘匿値チェック（[docs-secrets]）**:
   - 文書および未コミット差分に環境変数・secret の実値が紛れ込んでいないか確認する
4. **引き継ぎサマリをチャットへ出力する**:
   次の 5 項目を短くまとめてユーザーに提示する（ユーザーはこれをもう一方のツールへそのまま貼れる）:
   - ブランチ名と最新コミット
   - タスク文書のディレクトリパス（例: `docs/issues/23-user-auth/` や `docs/<slug>/`）
   - 適用中のルートと現在段階（例: 通常フロー / 運用ルート、段階 6 検証待ち）
   - 未コミット変更・VM の状態（あれば）
   - 引き継ぎ先が最初にやるべき 1 アクション

## 2. 引き継ぎ先（作業を再開する側）のチェックリスト

もう一方のエージェントからタスクを引き継いだら、実装や編集に入る前に必ず次を行う:

1. **タスク文書をすべて読む**:
   - `design.md`・`impl.md`・`spec-design.html`（あれば）・`acceptance.md`（メインとして引き継ぐ場合、あれば）を読む
   - ADR 運用を採用しているプロジェクトなら `docs/adr/active/README.md` と関連 ADR も確認する
2. **git の現状を確認する**:
   - `git status`・`git branch --show-current`・`git diff --stat` を実行し、`impl.md` の記述と食い違いが無いか確かめる
   - 文書と作業ツリーが食い違っていたら、推測で進めずユーザーに確認する
3. **スキル・エージェント定義のパス差を吸収する**:
   - プロジェクト内で以下の順に対応するファイルを探す:
     - Claude Code で再開時: `.claude/skills/`・`.claude/agents/` → 無ければ `.agents/skills/`・`.agents/agents/` → グローバル `~/.claude/skills/`・`~/skills/`
     - Antigravity で再開時: `.agents/skills/`・`.agents/agents/` → 無ければ `.claude/skills/`・`.claude/agents/` → グローバル `~/skills/`
   - `CLAUDE.md` と `AGENTS.md`（または `GEMINI.md`）の両方がある場合は、内容に差分が無いかざっと確認し、プロジェクト固有の規約を取りこぼさないようにする
4. **フック・コミット規約を確認する**:
   - コミット前は必ず `commit-workflow` の `SKILL.md` と `references/rules.md` を読んでから実行する（Antigravity でも `commit-workflow-flag.sh` が `read_file` でスキル読み込みを検知する）
   - ワークフロー系スキル・`agents/`・`hooks/`・`scripts/` を触るプロジェクトでは `heading-id-check.sh --check` を通す

## 3. `sandbox.sh`（Docker Sandboxes VM）利用中タスクの引き継ぎ

`scripts/sandbox.sh` はホスト側から `sbx` CLI を呼んで Docker Sandboxes VM 内の `implementer` を操作する仕組みであり、**メインが Claude Code でも Antigravity でも同じ VM と作業場所（`~/.cache/claude-sandbox/<タスク>/`）をそのまま継続利用できる**。

- **Claude Code → Antigravity への引き継ぎ**:
  - 既に `sandbox.sh create <タスク>` 済みなら作り直す必要はない。そのまま `prepare` / `run` / `collect` を継続できる
  - Antigravity の標準サンドボックスからは Docker / `sbx`・`~/.cache/claude-sandbox/` にアクセスできないため、`sandbox.sh` の実行は**単独コマンドとして `BypassSandbox: true`** で実行する
  - 委譲プロンプトは `~/.cache/claude-sandbox/<タスク>/prompt.md` に書く（リポジトリ内に書かない）
- **Antigravity → Claude Code への引き継ぎ**:
  - そのまま `.claude/scripts/sandbox.sh` で `prepare` / `run --continue` / `collect` を継続できる
- **共通の注意**:
  - 引き継ぎ時に未 `collect` の変更が VM 側に残っている場合は、先に `sandbox.sh collect <タスク>` で取り込んでから次の作業へ進む（`prepare` は未取り込み変更があると停止する）
