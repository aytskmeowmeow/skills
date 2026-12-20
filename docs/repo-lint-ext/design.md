# design.md — リポジトリ lint 拡張（スキル構造・Python フック・CI ワークフロー）

## 目的・背景

`docs/repo-lint/` のコードレビューで挙げられた追加の lint 化候補 2 件を `scripts/lint.sh` と `.github/workflows/lint.yml` へ組み込み、このリポジトリの規約違反・静的エラーをさらに広く機械検出できるようにする。

1. 非 `archive` スキルの構造（`SKILL.md` / `references/` / `.skill` 命名）および `README.md` / `README.ja.md` 一覧表への記載漏れが手動確認のままになっている。
2. `scripts/lint.sh` の静的解析対象がシェルスクリプトのみであり、同じく `hooks/` 配下にある Python フック（`hooks/*.py`）や GitHub Actions ワークフロー（`.github/workflows/*.yml`）に静的解析ゲートが無い。

## 要件

### 機能要件

- **FR-1（スキル構造・README 記載チェック）**: リポジトリ直下の非隠しディレクトリから既知の補助ディレクトリ（`agents`・`archive`・`docs`・`hooks`・`scripts`）を除いた全ディレクトリをスキルディレクトリとみなし、以下を検証すること:
  - ディレクトリ名が kebab-case（`^[a-z0-9][a-z0-9-]*$`）であり、兄弟 `-workspace` ディレクトリ（`*-workspace`）でないこと
  - 直下に大文字固定の `SKILL.md` が存在すること（macOS の大文字小文字非区別ファイルシステムでも実エントリ名の一致を検証する）
  - 直下に小文字固定の `references/` ディレクトリが存在し、配下に隠しファイル以外の通常ファイルが 1 つ以上あること
  - 直下に `*.skill` ファイルが存在する場合、そのファイル名が `<skill>.skill` と一致すること
  - `README.md` および `README.ja.md` のそれぞれに `` [`<skill>`](./<skill>/SKILL.md) `` の記載があること
- **FR-2（Python フックの静的検証）**: `hooks/*.py`（`*.bak*` 除外）に対して、リポジトリをキャッシュファイルで汚さずに以下を実行すること:
  - `python3 -m py_compile`（`PYTHONPYCACHEPREFIX` に一時ディレクトリを指定して `__pycache__/` の生成をリポジトリ外へ隔離）
  - `ruff check --no-cache --isolated --select E4,E7,E9,F,W,SIM`（ユーザー環境のグローバル設定を遮断しローカル・CI で同一ルールを適用、リポジトリ内に `.ruff_cache/` を作らない）
- **FR-3（既存 Python フックの `ruff` 準拠）**: `hooks/ask-ai-config-edit.py` の `SIM103` 指摘を修正し、`hooks/*.py` 全 4 件で `ruff check` 指摘 0 件にすること。
- **FR-4（GitHub Actions ワークフロー検証）**: `.github/workflows/*.yml` および `*.yaml` に対して `actionlint` を実行すること。
- **FR-5（CI ワークフローと規約ドキュメントの更新）**:
  - `.github/workflows/lint.yml` で `ruff` と `actionlint` を導入したうえで `bash scripts/lint.sh` を実行すること
  - `CLAUDE.md` の「必ず守ること」の `bash scripts/lint.sh` 説明を拡張内容に合わせて更新すること

### 非機能要件

- **NFR-1（macOS bash 3.2 互換）**: `scripts/lint.sh` は macOS 標準 `/bin/bash`（3.2）で動作すること。
- **NFR-2（ツール未導入時の明示的失敗）**: `python3` / `ruff` / `actionlint` が PATH に無い場合、黙ってスキップせず導入案内を stderr に出力して終了コード `1` で失敗すること。
- **NFR-3（キャッシュ非汚染）**: `scripts/lint.sh` 実行後にリポジトリ内に `__pycache__/` や `.ruff_cache/` などの未追跡ファイルを残さないこと。
- **NFR-4（既存フックの振る舞い保全）**: `hooks/ask-ai-config-edit.py` の修正で保護対象判定の振る舞いを変えないこと。

## 仕様（外から見た契約）

### 1. `scripts/lint.sh` の CLI 契約

```bash
bash scripts/lint.sh [--heading-only | --skills-only | --shell-only | --python-only | --workflow-only | -h | --help]
```

| オプション | 説明 |
|---|---|
| （引数なし） | 5 チェックすべて（見出し ID・スキル構造/README・シェル・Python・ワークフロー）を順に実行し、失敗時も最後まで結果を集約する |
| `--heading-only` | `hooks/heading-id-check.sh --check` のみ実行 |
| `--skills-only` | スキル構造・README 記載チェックのみ実行 |
| `--shell-only` | シェルスクリプト構文チェック（`bash -n`）と `shellcheck` のみ実行 |
| `--python-only` | `hooks/*.py` の `py_compile` と `ruff check --no-cache` のみ実行 |
| `--workflow-only` | `.github/workflows/*.yml` / `*.yaml` の `actionlint` のみ実行 |
| `-h`, `--help` | 使い方を表示して終了コード `0` |

- **排他制約**: `--*-only` オプションは同時に 2 つ以上指定できない（指定時は終了コード `2`）。
- **終了コード**:
  - `0`: 実行したすべてのチェックが通過
  - `1`: 1 つ以上のチェックが失敗、または必須ツール（`shellcheck` / `python3` / `ruff` / `actionlint`）が未導入
  - `2`: 不明な引数・排他オプションの同時指定

### 2. スキル構造・README 記載チェックの判定ルール

- 既知の非スキル直下ディレクトリ: `agents`・`archive`・`docs`・`hooks`・`scripts`（隠しディレクトリ `.*` はグロブ対象外）
- 上記以外の直下ディレクトリ `<dir>` ごとに次を検証する（1 つでも違反があれば該当内容を stderr へ出力し失敗カウントする）:
  1. `<dir>` が `*-workspace` に一致しないこと
  2. `<dir>` が `^[a-z0-9][a-z0-9-]*$` に一致すること
  3. `<dir>` 直下に実エントリ名 `SKILL.md` の通常ファイルが存在すること
  4. `<dir>` 直下に実エントリ名 `references` のディレクトリが存在し、配下に隠しファイル以外の通常ファイルが 1 つ以上あること
  5. `<dir>/*.skill` が存在する場合、すべて `<dir>.skill` と一致すること
  6. `README.md` と `README.ja.md` のそれぞれに固定文字列 `` [`<dir>`](./<dir>/SKILL.md) `` が含まれること

### 3. `.github/workflows/lint.yml`

- `ubuntu-latest` 上でバージョン固定した `ruff`（`pipx install ruff==0.17.8`）と `actionlint`（`v1.7.12` 公式バイナリ）を `$HOME/.local/bin` へ導入し、`$GITHUB_PATH` を通したうえで `bash scripts/lint.sh` を実行する。

## 決定事項

| ID | 決定日 | 内容 | 理由 |
|---|---|---|---|
| D1 | 2026-12-20 | 前回レビューで挙げられた lint 化候補 2 件（スキル構造・README 記載チェック、および `hooks/*.py` / `.github/workflows/*.yml` 静的検証）を `scripts/lint.sh` と CI に組み込む | ユーザーから「lint 化進めてから push して」と指示されたため |
| D2 | 2026-12-20 | Python 検証には `py_compile`（`PYTHONPYCACHEPREFIX` でリポジトリ外隔離）+ `ruff check --no-cache`、ワークフロー検証には `actionlint` を必須ツールとして採用する | リポジトリをキャッシュで汚さず、ローカル・CI 双方で実効性の高い静的解析を行うため |

## 未決事項

なし

## 前提

- リポジトリ規約は [CLAUDE.md](../../CLAUDE.md) と [AGENTS.md](../../AGENTS.md) に従う
- このリポジトリは ADR 運用（`docs/adr/`）を採用していないため、`[dev-step-adr]` は対象外
- 既存の `scripts/lint.sh` の `--heading-only` / `--shell-only` 契約は後方互換を維持する
