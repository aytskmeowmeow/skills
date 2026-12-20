# design.md — リポジトリ lint 化（heading-id-check 拡張・shellcheck 導入）

## 目的・背景

`agent-collab` スキル追加時のコードレビューで挙げられた lint 化候補 2 件を実装し、このリポジトリにおける見出し ID 参照整合とシェルスクリプト品質を機械的に担保する。

1. `hooks/heading-id-check.sh` の `skills-repo` モードがワークフロー 4 スキル（`dev-workflow` / `task-docs` / `code-review` / `commit-workflow`）しか参照スキャンしておらず、`agent-collab/` など他スキルから既存の見出し ID を参照した場合の参照切れを自動検出できていない。
2. リポジトリ内のシェルスクリプト（`hooks/*.sh`・`scripts/*.sh`・`agent-collab/scripts/peer.sh` 等）に対する `shellcheck` 静的解析ゲートが無く、引用漏れ・`pipefail` レース・オプション終端漏れ等を人手レビューに依存している。

## 要件

### 機能要件

- **FR-1（`heading-id-check.sh` の対象拡張）**: `skills-repo` モードの参照スキャン（`build_specs` の `spec`）および編集対象判定（`in_range`）に、リポジトリ直下で `SKILL.md` を持つ全スキルディレクトリ（`archive/` および各スキル配下の `workspace/`・`evals/`・`*.skill` を除く）を動的に含めること。定義スキャン（`def_spec`）は従来どおりワークフロー 4 スキルを維持し、導入先プロジェクトモード（`project`）の挙動は変えないこと。
- **FR-2（統合 lint スクリプト `scripts/lint.sh` の追加）**: ローカルおよび CI から 1 コマンドで (a) `hooks/heading-id-check.sh --check`、(b) 対象全 `.sh` の `bash -n` 構文チェック、(c) 対象全 `.sh` の `shellcheck` 静的解析（デフォルトの全レベル＝info 含む）を実行できること。
- **FR-3（既存シェルスクリプトの `shellcheck` 準拠）**: リポジトリ内の対象シェルスクリプト全件（`hooks/*.sh`・`scripts/*.sh`・`*/scripts/*.sh`、`archive/`・`*.bak*` 除外）で `shellcheck` の指摘が 0 件になるよう修正すること（実バグ・警告は修正し、リテラル表示等の意図的箇所のみ理由コメント付きで `# shellcheck disable=...` を付与する）。
- **FR-4（CI 自動実行の導入）**: `.github/workflows/lint.yml` を追加し、`main` への `push` および `pull_request` で `bash scripts/lint.sh` を自動実行すること。
- **FR-5（リポジトリ規約ドキュメントの更新）**: `CLAUDE.md` に `bash scripts/lint.sh` の実行案内と `scripts/lint.sh` の役割を追記すること。

### 非機能要件

- **NFR-1（macOS bash 3.2 互換）**: `scripts/lint.sh` および変更する `.sh` スクリプトは macOS 標準 `/bin/bash`（3.2）で動作すること。
- **NFR-2（既存フックの振る舞い保全）**: `hooks/*.sh`・`scripts/sandbox.sh` の既存動作を壊さないこと（修正対象フックの動作確認を検証に含める）。
- **NFR-3（`shellcheck` 未導入時の親切な失敗）**: `scripts/lint.sh` は `shellcheck` が PATH に無い場合、導入手順（例: `brew install shellcheck`）を stderr に出して非 0 で終了すること（黙ってスキップしない）。

## 仕様（外から見た契約）

### 1. `hooks/heading-id-check.sh`（`skills-repo` モード）

- **定義スキャン（`def_spec`）**: 変更なし（`dev-workflow`・`task-docs`・`code-review`・`commit-workflow` の `*.md`、`commit-workflow/workspace` 除外）
- **参照スキャン（`spec`）**:
  - 固定対象: `agents`・`hooks`・`scripts`・`CLAUDE.md`・（存在すれば）`AGENTS.md`
  - 動的対象: リポジトリ直下のディレクトリ `<dir>` のうち、`archive` ではなく、かつ `<dir>/SKILL.md` が存在するすべての `<dir>`
  - 除外: 各スキル配下の `workspace`・`evals`（リテラル除外 `":!<dir>/workspace"`・`":!<dir>/evals"`）および `':(exclude,glob)**/*.skill'`
- **編集対象判定（`in_range`）**:
  - `*/workspace/*`・`*/evals/*`・`*.skill` は対象外（`return 1`）
  - `CLAUDE.md`・`AGENTS.md`・`agents/*`・`hooks/*`・`scripts/*` は対象（`return 0`）
  - `<top>/*` について、`top` が `archive` ではなく `$root/$top/SKILL.md` が存在すれば対象（`return 0`）

### 2. `scripts/lint.sh` の CLI 契約

```bash
bash scripts/lint.sh [--heading-only | --shell-only | -h | --help]
```

| オプション | 説明 |
|---|---|
| （引数なし） | 見出し ID 整合チェック + シェルスクリプト構文チェック（`bash -n`）+ `shellcheck` をすべて実行 |
| `--heading-only` | `hooks/heading-id-check.sh --check` のみ実行 |
| `--shell-only` | `bash -n` と `shellcheck` のみ実行 |
| `-h`, `--help` | 使い方を表示して終了コード `0` |

- **シェルスクリプト検出対象**: リポジトリルート基準で `hooks/*.sh`、`scripts/*.sh`、および直下スキル（`archive` を除く `<dir>/SKILL.md` を持つディレクトリ）配下の `scripts/*.sh`（いずれも `*.bak*` は除外）
- **終了コード**:
  - `0`: 実行したすべてのチェックが通過
  - `1`: 1 つ以上のチェックが失敗、または `shellcheck` 未導入
  - `2`: 不明な引数・排他オプション（`--heading-only` と `--shell-only` の同時指定）

### 3. `.github/workflows/lint.yml`

- トリガー: `push`（`branches: [main]`）および `pull_request`
- ランナー: `ubuntu-latest`
- ステップ: `actions/checkout@v4` → `bash scripts/lint.sh`

## 決定事項

| ID | 決定日 | 内容 | 理由 |
|---|---|---|---|
| D1 | 2026-12-20 | `agent-collab` レビューで挙げられた lint 化候補 2 件（`heading-id-check.sh` 対象拡張 + `shellcheck` 静的解析導入）をともに実施する | ユーザーから「疎通確認と lint 化を進めて。完了後にリモートに反映」と指示されたため |
| D2 | 2026-12-20 | `shellcheck` は `scripts/lint.sh` に統合し、デフォルト全レベル（info 含む）で 0 件を合格基準とする。あわせて `.github/workflows/lint.yml` で CI 自動実行する | 厳格さを落とさずローカル・CI 双方で同一の検証ゲートを回せるようにするため |

## 未決事項

なし

## 前提

- リポジトリ規約は [CLAUDE.md](../../CLAUDE.md) と [AGENTS.md](../../AGENTS.md) に従う
- このリポジトリは ADR 運用（`docs/adr/`）を採用していないため、`[dev-step-adr]` は対象外
- `agent-collab` 実機疎通確認で見つかった `--disallowedTools` の `MultiEdit` 警告修正は、`agent-collab` の意味単位として別コミットに分ける
