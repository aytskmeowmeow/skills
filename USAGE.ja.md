# USAGE — 開発ワークフロー

> English version: [USAGE.md](./USAGE.md)

このリポジトリは、トークン消費と所要時間を抑えつつ品質と仕様遵守を担保する AI エージェント開発ワークフローを提供します。4 スキル・3 サブエージェント・hooks・（任意の）Docker Sandboxes 実行スクリプトが連携して動きます。

- **スキル**
  - [`dev-workflow`](./dev-workflow/SKILL.md) — ルーター + playbook 分割型の開発フロー手順（4 ルート、必要な段階だけ読み込む）
  - [`task-docs`](./task-docs/SKILL.md) — `design.md` / `impl.md` / `spec-design.html` / `acceptance.md` の規約、秘匿値の記載禁止、任意の ADR（`docs/adr/`）運用
  - [`code-review`](./code-review/SKILL.md) — 単一レビュアー向けの 6 観点チェックリスト
  - [`commit-workflow`](./commit-workflow/SKILL.md) — `git commit -F` による意味単位分割コミット規約
- **サブエージェント（[`agents/`](./agents/)）**
  - `implementer`（Sonnet）— `acceptance.md`・受け入れテスト・`spec-design.html` を見ずに実装・単体テストを行う
  - `doc-reviewer`（Opus）— メインが書いた `impl.md` / `spec-design.html` / `acceptance.md` を `design.md` と突き合わせてレビューする（reviewer != author）
  - `code-reviewer`（Opus）— 1 体で 6 観点チェックリストを全部見る
- **hooks（[`hooks/`](./hooks/)）とサンドボックス（[`scripts/`](./scripts/)）**
  - `acceptance-guard.sh` — `implementer` 専用の PreToolUse hook。受け入れ要件・受け入れテスト・`spec-design.html` の閲覧・検索を機械的に止める
  - `heading-id-check.sh` — PostToolUse / PreToolUse hook。ファイルをまたぐ見出し ID（`[dev-*]` 等）の重複・参照切れを自動検知する
  - `sandbox.sh` + `sandbox-skills.txt` — `implementer` を使い捨ての Docker Sandboxes VM 内で動かし、受け入れ要件と `spec-design.html` を除いた作業場所だけを渡す

## 旧ワークフローからの主な改善点

1. **委譲の原則を反転（原則メインが直接やる）。** 調査・文書作成・テスト作成・検証・コミットをメインが直接行うことで、委譲プロンプト作成と成果物受領の往復コスト・トークン浪費を削減しました。
2. **サブエージェントはコンテキスト隔離が必要な 3 作業だけ。**
   - `implementer`：受け入れ要件を隠すための隔離（テストを通すこと自体が目的化するのを防ぐ）
   - `doc-reviewer`：メインが書いた文書のレビュー（reviewer != author）
   - `code-reviewer`：メインによるセルフレビュー防止。旧来の「5 レンズ並列 + 指摘ごと Haiku 採点」を廃止し **1 体の 6 観点チェックリスト** に集約したことで、サブエージェント起動数と待ち時間を大幅に削減しました。
3. **playbook 分割による読み込み量削減。** `dev-workflow/SKILL.md` をルーターにし、`common.md` + 該当ルートの `routes/*.md` + 使う段階の `steps/*.md` だけを読む構成にしました。
4. **仕様の決定はユーザー、機械的に守れるものは hook と VM。** 仕様の疑問はエスカレーションして `design.md` に転記し、コミット規約・push 確認・受け入れ隔離・見出し ID 整合は hook / VM で機械的に担保します。

## 全体像

```mermaid
flowchart TD
    User["👤 ユーザー<br/>・仕様の決定 / spec-design.html 承認<br/>・手動確認(③) / push 承認"]
    Main["🎯 メイン Claude<br/>・調査 / design.md / impl.md / spec-design.html / acceptance.md / 受け入れテスト<br/>・検証 / コミット / PR<br/>・運用ルートでは直接実装"]
    Impl["🛠 implementer (Sonnet)<br/>・VM サンドボックス / acceptance-guard hook<br/>・design.md と impl.md だけを読む<br/>・コードと単体テストを書く"]
    DocRev["📑 doc-reviewer (Opus)<br/>・毎回新規起動 (reviewer != author)<br/>・impl.md / spec-design.html / acceptance.md レビュー"]
    CodeRev["✅ code-reviewer (Opus)<br/>・毎回新規起動・1 体で全観点<br/>・6 観点チェックリスト + lint 化候補"]

    User <--> Main
    Main -- "sandbox.sh / Agent" --> Impl
    Main -- "Agent" --> DocRev
    Main -- "Agent" --> CodeRev
```

## 4 つのルートの使い分け

`dev-workflow/SKILL.md` は「アプリのコード・振る舞いに触れるか」「仕様の変更を伴うか」で 4 ルートを振り分けます。

| ルート | playbook | 対象 | 特徴 |
|---|---|---|---|
| **通常のフロー** | `routes/normal.md` | アプリのコード・振る舞いに触れる新しいタスク | フル手順: `design.md` → `impl.md` → `spec-design.html`（ユーザー承認）→ `acceptance.md` → red 受け入れテスト → `implementer` → 検証 → 任意 ADR → `code-reviewer` → コミット → 動作確認 → PR |
| **軽量ルート** | `routes/light.md` | 仕様変更を伴わずアプリのコード・振る舞いに触れる小さな修正（PR レビュー対応等） | ドキュメントレビューを省略。バグ修正は先に再現。実装隔離（`implementer`）と `code-reviewer` は維持 |
| **運用ルート** | `routes/ops.md` | スキル・hook・ドキュメント・振る舞いに影響しない設定だけの新しいタスク | `acceptance.md` と受け入れテストを省略（`spec-design.html` は任意）しメインが直接実装。ドキュメントレビューと `code-reviewer` は実施 |
| **運用ルートの小さな修正** | `routes/ops-small.md` | 仕様変更を伴わずアプリのコード・振る舞いに触れない小さな修正（受け入れテストのみの修正を含む） | メインが直接修正（バグなら先に再現）→ 検証 → `code-reviewer` → コミット |

## 典型的な通常フローの流れ

0. **開始（`steps/prepare.md`）** — `docs/issues/<番号>-<slug>/`（または `docs/<slug>/`）を作り、ユーザーと `design.md` を作成。外から見た契約（API スキーマ・画面操作・CLI 入出力など）を実装前に決める。ADR 運用を採用している場合は `docs/adr/active/README.md` を確認する。
1. **方針（設計）** — メインが `impl.md`（構成・データ/状態設計・フロー・技術的判断）を書き、`doc-reviewer` レビューを受ける。
2. **仕様・設計レビュー（HTML）** — メインが `design.md`・`impl.md`・ADR 候補/影響・ガードレール（受け入れテストで確認する観点・確認区分 ①/②/③・ADR 対応・カバー限界）を統合・図解（インライン SVG）した単一スタンドアロン HTML `spec-design.html` を生成し、`doc-reviewer` レビュー後にユーザー承認を得る（承認ゲートはここだけ。`implementer` には非公開）。承認されたら `design.md` を `承認済み(YYYY-MM-DD)` に更新し、`spec-design.html` を同期して 3 ファイルをコミットする。
3. **受け入れ要件** — メインが承認済みの `design.md` と `spec-design.html` のガードレール観点から `acceptance.md` を起案（各 AC に ① 自動テスト / ② ローカル確認 / ③ ユーザー手動確認 を付与）→ `doc-reviewer` で網羅性と ① の無断格下げがないことを検証する（ユーザー承認ゲートは設けない）。
4. **受け入れテスト** — メインが ① のテストをパスに `acceptance` を含む場所へ書き、全件 red を確認して `acceptance.md` とともにコミットする。
5. **実装（`steps/implement.md`）** — `implementer` が実装と単体テストを書く（Docker Sandboxes 導入時は `sandbox.sh` で VM 隔離実行、未導入時は Agent ツール + `acceptance-guard.sh`）。委譲プロンプトや文書に環境変数・secret の実値は書かない。
6. **検証（`steps/verify.md`）** — メインが lint / 型チェック / 単体テスト / 受け入れテスト ① / ローカル確認 ② を実行。未達時はテスト失敗出力をそのまま渡さず、`design.md` の言葉に言い換えて 5 に戻す。
   - **6a. ADR（任意）** — プロジェクトで `docs/adr/` を採用している場合、仕様の決定を ADR にまとめる。
7. **レビュー（`steps/review.md`）** — `code-reviewer` 1 体が 6 観点（コーディング規約・秘匿値露出チェック含む）を確認。メインも既知の実値があれば差分を grep 確認する。実装不備による戻りの上限は 3 回。
8. **コミット（`steps/finish.md`）** — メインが `commit-workflow` に従ってコミットする（承認は取らない。規約・push 確認は hook が担保）。
9. **動作確認** — ③ の手動確認項目があればユーザーに依頼する。
10. **PR** — `docs/**/impl.md` から `lint 化の候補` を集計して報告し、ADR 採用時は番号衝突を確認、申し送り issue があれば承認後に作成、push（hook で承認）して PR を作る（本文に `design.md` / `spec-design.html` / `acceptance.md` / `impl.md` へのリンクを入れる）。

## プロジェクトへの導入手順

### 1. `.claude/` にファイルをコピーする

```bash
mkdir -p .claude/skills .claude/agents .claude/hooks .claude/scripts
cp -r ~/skills/dev-workflow ~/skills/task-docs ~/skills/code-review ~/skills/commit-workflow .claude/skills/
cp ~/skills/agents/*.md .claude/agents/
cp ~/skills/hooks/acceptance-guard.sh ~/skills/hooks/heading-id-check.sh .claude/hooks/
cp ~/skills/scripts/sandbox.sh ~/skills/scripts/sandbox-skills.txt .claude/scripts/
```

### 2. `.claude/settings.json` に `heading-id-check.sh` を登録する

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

> `acceptance-guard.sh` は `.claude/agents/implementer.md` の frontmatter に登録済みで、`implementer` 実行中だけ動作します。コミットゲート（`commit-workflow-flag.sh` / `commit-workflow-reminder.sh`）や push 確認（`ask-git-push.py` / `block-force-push.py`）・秘匿ファイル保護（`secret-file-guard.sh`）はグローバル `~/.claude/settings.json` に登録します。

### 3. プロジェクト直下の `CLAUDE.md` に入口を置く

```markdown
# CLAUDE.md

- 開発タスクは着手前に **`dev-workflow` スキル**を読んで従う
- タスク文書（`design.md` / `impl.md` / `spec-design.html` / `acceptance.md`）は **`task-docs` スキル**に従う
- コミットは **`commit-workflow` スキル**に従う
- サブエージェントは `.claude/agents/` の 3 つ（`implementer` / `doc-reviewer` / `code-reviewer`）のみを使う
```

### 4. VM で使う規約スキルを設定する（任意）

`sandbox.sh` を使う場合は、`.claude/scripts/sandbox-skills.txt` に `~/.claude/skills/` から VM に写したい規約スキル名（例: `ts-type-safety`, `neverthrow-coding-rules`）を 1 行 1 つで記載し、`.gitignore` に `.claude/worktrees/` を追加してください。

## Antigravity 向けの導入手順

`hooks/` 配下のスクリプトは標準入力 JSON の形式（`toolCall` / `hookEventName` の有無）から Claude Code か Antigravity かを自動判別するため、同じスクリプトを両方で使えます。

### グローバル設定（`~/.gemini/config/`）

- `skills.json`: `~/skills` を `entries` に登録（`exclude: ["archive", "agents", "hooks", "scripts", "docs"]`）
- `AGENTS.md`: グローバルルール（`CLAUDE.md` 相当）を配置
- `hooks.json`: `~/skills/hooks/` の各フックを Antigravity のツール名（`run_command`, `read_file`, `write_file`, `edit_file` 等）で登録
  - `commit-workflow-flag.sh` は Antigravity では `PostToolUse` の `read_file|view_file` に登録する（`commit-workflow/SKILL.md` 等の読み込みを検知してセッションフラグを立てる）

### プロジェクト設定（`.agents/`）

プロジェクト単位でワークフローを導入する場合は `.agents/` 配下に配置し、プロジェクト直下に `AGENTS.md`（または `GEMINI.md`）を置きます。

```bash
mkdir -p .agents/skills .agents/agents .agents/hooks
cp -r ~/skills/dev-workflow ~/skills/task-docs ~/skills/code-review ~/skills/commit-workflow .agents/skills/
cp ~/skills/agents/*.md .agents/agents/
cp ~/skills/hooks/heading-id-check.sh .agents/hooks/
```

`.agents/hooks.json` に `heading-id-check.sh` を登録する例:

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
