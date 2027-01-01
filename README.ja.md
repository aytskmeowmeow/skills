# Skills

開発向け Claude Code / Antigravity スキルおよびワークフロー用コンポーネント集です。

> English version: [README.md](./README.md)

このうち `dev-workflow` / `task-docs` / `code-review` / `commit-workflow` の 4 スキルは、サブエージェント定義（`agents/`）・hooks（`hooks/`）・サンドボックス実行スクリプト（`scripts/`）と連携し、1 つの開発ワークフローとして機能します。全体像・ルートの使い分け・導入手順は [USAGE.ja.md](./USAGE.ja.md) を参照してください。

## スキル一覧

| スキル | 説明 |
|--------|------|
| [`dev-workflow`](./dev-workflow/SKILL.md) | ルーター + playbook 分割型の開発フロー規約 — 原則メインが直接作業し、コンテキスト隔離が必要な 3 作業（実装・ドキュメントレビュー・コードレビュー）のみ委譲する。4 ルート（通常 / 軽量 / 運用 / 運用小修正）、HTML（`spec-design.html`）での仕様・設計一括承認、受け入れ要件の隔離、バグ修正の再現、任意の ADR 運用に対応 |
| [`task-docs`](./task-docs/SKILL.md) | `design.md`（仕様・決定）・`impl.md`（方針・設計・現在地・レビュー記録）・`spec-design.html`（図解・ガードレール観点付きユーザー承認用統合 HTML、実装者には非公開）・`acceptance.md`（受け入れ要件、実装者には非公開）の文書規約。秘匿値の記載禁止、ドキュメントレビューの契機、任意の ADR（`docs/adr/`）運用を定める |
| [`code-review`](./code-review/SKILL.md) | 単一レビュアー向けの 6 観点チェックリスト — (1) 外部仕様遵守 / (2) impl.md との整合 / (3) バグ・エッジケース / (4) デグレ影響 / (5) 保守性・可読性・秘匿値露出 / (6) lint 未検出のコーディング規約 |
| [`commit-workflow`](./commit-workflow/SKILL.md) | Git コミット作成のワークフローを強制する — 意味単位での分割、一時ファイル（`git commit -F`）を使った「英語サマリ → 空行 → 日本語詳細」形式、フッターおよびコミットタイミングの規約 |
| [`ts-type-safety`](./ts-type-safety/SKILL.md) | TypeScript のコーディング規約を強制する — `as` キャスト・`any`・`@ts-ignore` を禁止し、安全な代替手段を提供する |
| [`function-signature-typing`](./function-signature-typing/SKILL.md) | 静的型付け言語のコーディング規約を強制する — 関数シグネチャ（引数・戻り値）の型アノテーション明示を必須化し、設計意図を契約として表現する |
| [`neverthrow-setup`](./neverthrow-setup/SKILL.md) | TypeScript プロジェクトへの `neverthrow` 導入を一括サポート: パッケージインストール・`AppError` 判別共用体・`AppResult` 型エイリアス・`fromXxx` ヘルパー・ESLint 設定 |
| [`neverthrow-coding-rules`](./neverthrow-coding-rules/SKILL.md) | `neverthrow` のコーディング規約を強制する — 生の `throw`・ロジックエラーへの `try/catch`・アンラップされた `Result` 値を禁止する |
| [`ai-friendly-lint-rules`](./ai-friendly-lint-rules/SKILL.md) | カスタム lint ルール（ESLint / oxlint / Biome / Ruff / Clippy 等、ツール非依存）を AI 向けに設計する規約 — エラーメッセージの 4 要素、例外パスの 3 段階、分類 A〜E に基づく「lint 化 vs skill に残す」判断、autofix の付け方を統一する |
| [`agent-collab`](./agent-collab/SKILL.md) | Claude Code と Antigravity のどちらを呼び出した側であっても双方向に協業するためのスキル — `scripts/peer.sh` による CLI 相互呼び出し（ホスト自動判別・読み取り専用/編集/yolo モード・再帰防止・会話継続）、`dev-workflow` 非侵襲併用のクロスレビュー／クロス実装ガイド、同一タスクのセッション横断引き継ぎプロトコルを提供する |

> 旧ワークフロー系スキル（`subagent-orchestration` / `design-impl-docs` / `implement-review-loop` / `code-review-agent`）は [`archive/`](./archive/) に移動しました。

## 補助コンポーネント

| ディレクトリ | 内容 | プロジェクト側の配置先 |
|---|---|---|
| [`agents/`](./agents/) | サブエージェント定義 3 種（`implementer.md`, `doc-reviewer.md`, `code-reviewer.md`） | `.claude/agents/` または `.agents/agents/` |
| [`hooks/`](./hooks/) | ワークフロー・安全網用 hook（Claude Code / Antigravity 両対応: `acceptance-guard.sh`, `heading-id-check.sh`, `commit-workflow-*.sh`, `secret-file-guard.sh`, `gh-write-guard.py`, `ask-git-push.py`, `block-force-push.py` 等） | `.claude/hooks/` / `.agents/hooks/`（またはグローバル登録） |
| [`scripts/`](./scripts/) | `implementer` を Docker Sandboxes の VM で隔離実行するスクリプト（`sandbox.sh`, `sandbox-skills.txt`） | `.claude/scripts/` |

## スキルディレクトリの構成

各スキルディレクトリには、そのスキルに関連するファイルをすべてまとめます。どのスキルも `SKILL.md` を薄い entry point（または軽量なルーター）に保ち、ルール本体は `references/` 配下に分離します。

- **単一本体型（既定）:** `SKILL.md` + `references/rules.md`
- **ルーター / playbook 分割型（例: `dev-workflow`）:** `SKILL.md`（ルーター + ルート判断基準）+ `references/common.md` + `references/routes/` + `references/steps/`。現在のルートに必要な手順だけを読むことでコンテキスト消費を抑えます。

### タイプ 1 — ルールのみ

```
ts-type-safety/
├── SKILL.md                  # 薄い entry point（frontmatter + 目的 / 参照 / 実行手順）
└── references/
    └── rules.md              # ルール本体
```

### タイプ 2 — セットアップ系

```
neverthrow-setup/
├── SKILL.md                  # 薄い entry point
├── references/
│   └── rules.md              # セットアップ手順本体
├── evals/                    # eval 設定
│   └── evals.json
└── neverthrow-setup.skill    # 配布用バイナリ
```

### タイプ 3 — モデルの挙動変化を証明するコーディングルール系

```
neverthrow-coding-rules/
├── SKILL.md                          # 薄い entry point
├── references/
│   └── rules.md                      # ルール本体
├── evals/                            # eval 設定
│   └── evals.json
├── neverthrow-coding-rules.skill     # 配布用バイナリ
└── workspace/                        # eval イテレーション結果
    ├── trigger-eval.json
    ├── iteration-1/
    ├── iteration-2/
    └── iteration-3/
```

## プロジェクトへのコピー方法

### 1. このリポジトリをクローンする

```bash
git clone git@github.com:ayatsuki-meowmeow/skills.git ~/skills
```

### 2. スキルを 1 つコピーする

```bash
# プロジェクトルートで実行
mkdir -p .claude/skills
cp -r ~/skills/ts-type-safety .claude/skills/
```

### 3. 開発ワークフロー一式を導入する

```bash
# プロジェクトルートで実行
mkdir -p .claude/skills .claude/agents .claude/hooks .claude/scripts

# ワークフロー系スキル 4 種
cp -r ~/skills/dev-workflow ~/skills/task-docs ~/skills/code-review ~/skills/commit-workflow .claude/skills/

# サブエージェント定義
cp ~/skills/agents/*.md .claude/agents/

# プロジェクト用 hooks
cp ~/skills/hooks/acceptance-guard.sh ~/skills/hooks/heading-id-check.sh .claude/hooks/

# 任意: Docker Sandboxes で implementer を VM 隔離実行する場合
cp ~/skills/scripts/sandbox.sh ~/skills/scripts/sandbox-skills.txt .claude/scripts/
```

`.claude/settings.json` や `CLAUDE.md` の設定例、および Antigravity 向けの導入手順（`~/.gemini/config/skills.json` / `hooks.json`、プロジェクト側の `.agents/`）は [USAGE.ja.md](./USAGE.ja.md) を参照してください。

### 4. Antigravity でグローバルに使う

Antigravity ではスキルをコピー・シンボリックリンクせず、`~/.gemini/config/skills.json` から `~/skills` を直接登録できます。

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

フックの登録（`~/.gemini/config/hooks.json`）やプロジェクト単位の `.agents/` 設定は [USAGE.ja.md](./USAGE.ja.md) を参照してください。
