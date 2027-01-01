# `scripts/lint.sh` への `ruff ANN` と `SKILL.md` frontmatter 検証の追加 (`repo-lint-ann-frontmatter`)

- 状態: 承認済み(2027-01-01)

## 目的・背景

`~/skills` の `docs/repo-lint-ext/impl.md` で挙げられていた未導入の Lint 化候補 2 件を導入し、CI（`.github/workflows/lint.yml`）とローカル実行（`bash scripts/lint.sh`）で自動検証できるようにする。

1. `hooks/*.py` の引数・戻り値型アノテーション漏れを `ruff` の `ANN` ルールで機械検出する（`function-signature-typing`）。
2. `SKILL.md` の YAML frontmatter（開始/閉じ区切り `---`、`name:` の一意性とディレクトリ名一致、`description:` 存在）を `--skills-only` で機械検出する。

## 要件

### 機能要件

- **F1. `ruff` の `ANN` ルール有効化**: `scripts/lint.sh` の `--python-only`（および引数なし全体実行）で `ruff check --no-cache --isolated --select E4,E7,E9,F,W,SIM,ANN` を実行する。
- **F2. `SKILL.md` YAML frontmatter 検証**: `scripts/lint.sh` の `--skills-only`（および引数なし全体実行）で、検査対象スキルの `SKILL.md` が存在するときに以下を検査する:
  1. 1 行目（末尾 `\r` 除去後）が `---` であること
  2. 2 行目以降に閉じ区切り `---` があること
  3. frontmatter 内にトップレベルの `name:` 行がちょうど 1 つあること（欠落・複数定義はエラー）
  4. `name:` の値（前後空白および外側の一重/二重引用符を除去後）がディレクトリ名と一致すること
  5. frontmatter 内にトップレベルの `description:` 行が 1 つ以上あること
- **F3. AI 向けエラーメッセージ**: F2 の各エラーメッセージは `ai-friendly-lint-rules` の 4 要素（何がダメか / なぜダメか / どう直すか / 規約名）を満たして stderr に出力する。

### 非機能要件

- **NF1. bash 3.2 互換 & 外部依存なし**: F2 は外部 YAML パーサを使わず macOS 標準 `/bin/bash` (3.2) で動作させ、`bash -n` と `shellcheck`（全レベル）を通す。
- **NF2. 既存スキル・フックの無破壊**: 既存の 10 スキルと `hooks/*.py` 4 ファイルがそのまま通過すること（もし既存違反があれば別途報告し、無断で大規模改修しない）。
- **NF3. 説明の整合**: `scripts/lint.sh` の冒頭コメント・`usage()` と `CLAUDE.md` の `bash scripts/lint.sh` 説明を実態に合わせる。

## 仕様

### 1. `--python-only` の `ruff` 設定

- 既存 `--select E4,E7,E9,F,W,SIM` に `ANN` を追加し、`--select E4,E7,E9,F,W,SIM,ANN` とする。
- 事前確認（2027-01-01、`ruff 0.17.8`）では既存 `hooks/*.py` 4 ファイルはいずれも `ANN` 違反 0 件。

### 2. `--skills-only` の frontmatter 検証

- ヘルパー関数 `check_skill_frontmatter "<SKILL.md パス>" "<ディレクトリ名>"` を `scripts/lint.sh` に追加し、`check_skills_structure()` で `SKILL.md` が確認できた場合のみ呼び出す。
- トップレベル `name:` 行判定は `^name:[[:space:]]*(.*)$`（先頭インデントなし）とし、閉じ `---` に達した時点で解析を終了する。
- `name:` の値は前後空白を除き、先頭・末尾が同じ引用符（`'...'` または `"..."`）なら外側の 1 組だけ剥がしてからディレクトリ名と比較する。
- トップレベル `description:` 行判定は `^description:`（先頭インデントなし）とし、1 つ以上存在することを確認する。
- 失敗件数は `skill_errors` に加算し、他の構造エラーと合わせて 1 回で全件報告する。

## 決定事項

| ID | 決定日 | 内容 | 理由 |
|---|---|---|---|
| D1 | 2027-01-01 | `docs/repo-lint-ext/impl.md` の未導入候補 2 件（`ruff` の `ANN`、`SKILL.md` frontmatter 検証）を `scripts/lint.sh` へ追加する | ユーザー指示。CI（`.github/workflows/lint.yml`）は `bash scripts/lint.sh` を呼ぶだけなので自動的に CI にも反映される |
| D2 | 2027-01-01 | frontmatter 検証は外部 YAML パーサに依存せず、純 bash 3.2 互換の最小・堅牢なチェック（区切り・`name:` 一意/一致・`description:` 存在）に留める | macOS / Ubuntu CI の双方で追加ツール導入なしに動き、`CLAUDE.md` の運用制約にも合致するため |
| D3 | 2027-01-01 | 運用ルート（`[dev-route-ops]`）で進め、`spec-design.html` は小規模な lint 拡張のため省略する | 既存の `scripts/lint.sh` への限定的な検証追加であり、アプリのコード・振る舞いに触れないため |

## 未決事項

なし。

## 前提

- 正本リポジトリ `/Users/konoreiji/skills` の規約は `CLAUDE.md`・`AGENTS.md` に従う。
- 作業は `/Users/konoreiji/skills-lint-ann-frontmatter`（ブランチ `chore/lint-ann-frontmatter`、基点 `main` / `9bc48be`）内でのみ行う。
- 既存 `hooks/*.py` は `ruff 0.17.8` の `E4,E7,E9,F,W,SIM,ANN` で違反 0 件であることを確認済み。
