# CLAUDE.md

このリポジトリは Claude Code / Antigravity 向けスキルと開発ワークフロー用コンポーネントのコレクションです。新しいスキルを追加する／既存のスキルを変更するときは、本ファイルの規約に従ってください。詳細な背景は [README.md](./README.md) を参照。

## スキル保存スタイル

新しいスキルは必ず **リポジトリ直下** に `<skill-name>/` ディレクトリを作成し、その中に全ての関連ファイルを収めます。スキル名は kebab-case（例: `neverthrow-setup`）。

スキルは以下の 3 タイプのいずれかに分類し、対応するディレクトリ構造で配置してください。

### 共通: SKILL.md と references/ の分離

すべてのスキルは `SKILL.md` を薄い entry point（通常 20〜35 行、ルーター型はルート判断に必要な最小限）に保ち、ルール本体は `references/` 配下に分離します。トリガー判定時には description しか評価されず本文は invoke 後にロードされるため、本文を SKILL.md に詰めると毎回コンテキストに乗ってコスト・読み飛ばしリスクが増えます。

- **単一本体型**（既定）: ルール本体を `references/rules.md` に置く。`SKILL.md` の構成は frontmatter（`name` は 1 件のみでディレクトリ名と一致、`description` は `TRIGGER`/`SKIP` を含む）→ `# {Skill Name}` → `## 目的` → `## 参照` → `## 実行手順`。
- **ルーター / playbook 分割型**（例: `dev-workflow`）: 複数のルートや段階を持つ大きなワークフローでは、`SKILL.md` をルーター（ルート判断の基準と索引）とし、`references/common.md`・`references/routes/`・`references/steps/` のように必要な分だけ読み込める単位に分割する。ファイルをまたぐ見出し参照には見出し ID（[dev-heading-ids]）を付け、編集後に `bash hooks/heading-id-check.sh --check` で整合を確認する。

### Type 1 — Rules only（規約のみ）

プロンプトで規約を定義するだけで、自動的に観測可能な副作用を持たないスキル。

```
<skill-name>/
├── SKILL.md
└── references/
    └── rules.md        # または common.md / routes/ / steps/
```

### Type 2 — Setup（セットアップ系）

パッケージインストール・ファイル生成・コマンド実行など、具体的に観測可能なアクションを行うスキル。実行結果そのものが検証材料になるため、`workspace/` は不要です。

```
<skill-name>/
├── SKILL.md
├── references/
│   └── rules.md
├── evals/
│   └── evals.json
└── <skill-name>.skill        # 配布用バイナリ
```

### Type 3 — Coding rules with behavioral proof（コーディング規約 + 挙動証跡）

モデルのコード生成挙動を変えるタイプのスキル。スキル適用前後の差を記録するため `workspace/` を含めます。

```
<skill-name>/
├── SKILL.md
├── references/
│   └── rules.md
├── evals/
│   └── evals.json
├── <skill-name>.skill        # 配布用バイナリ
└── workspace/
    ├── trigger-eval.json
    ├── iteration-1/
    ├── iteration-2/
    └── iteration-3/
```

カスタム grading スクリプトが必要な場合（`git log` 出力など、デフォルトの eval runner では検証できない副作用を見るケース）は `workspace/grade.py` として配置します。

## リポジトリ直下の補助ディレクトリ

スキル本体とは別に、プロジェクト横断で使うコンポーネントをリポジトリ直下に置きます。

- `agents/`: ワークフローで使うサブエージェント定義（Claude Code は `.claude/agents/`、Antigravity は `.agents/agents/` にコピーして使う）
- `hooks/`: Claude Code / Antigravity 両対応の PreToolUse / PostToolUse hook スクリプト（入力 JSON の形式から自動判別。プロジェクトの `.claude/hooks/` / `.agents/hooks/` またはグローバルに登録して使う）
- `scripts/`: 実装エージェントを Docker Sandboxes VM で隔離実行するための補助スクリプト（プロジェクトの `.claude/scripts/` にコピーして使う `sandbox.sh` / `sandbox-skills.txt`）およびリポジトリ全体の静的検証スクリプト（`lint.sh`）
- `archive/`: 廃止・後継へ統合された旧スキルのアーカイブ（履歴・eval 証跡の参照用）
- `.agents/`: このリポジトリ自体を Antigravity で開いたとき用の `skills.json` / `hooks.json`

## 必ず守ること

- `workspace/` は **必ずスキルディレクトリ配下** に置く。リポジトリ直下に `<skill-name>-workspace/` のような兄弟ディレクトリを作らない。
- 配布用バイナリ（`.skill` ファイル）の名前はスキルディレクトリ名と一致させる（例: `neverthrow-setup/neverthrow-setup.skill`）。
- 新しいスキルを追加したら [README.md](./README.md) と [README.ja.md](./README.ja.md) の "Available Skills" 表に 1 行追記する。
- スキル entry point のファイル名は `SKILL.md`（大文字固定）。ルール本体は `references/` 配下に置く。
- スキル・`agents/`・`hooks/`・`scripts/`・`.github/workflows/` を変更したら、`bash scripts/lint.sh` で見出し ID の参照整合・スキル構造（`SKILL.md` frontmatter の区切り・`name:` 一意/一致・`description:` 存在含む）と README 記載・シェル/Python フック（`ruff` の `ANN` 型アノテーション検査含む）・CI ワークフロー・隔離ガード（`acceptance-guard.sh` スモークテストと `sandbox.sh` 除外整合）の検証がすべて通ることを確認する。
