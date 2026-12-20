# impl.md — リポジトリ lint 拡張（スキル構造・Python フック・CI ワークフロー）

## 実装状況

| 項目 | 状態 | 確認した事実 |
|---|---|---|
| `hooks/ask-ai-config-edit.py` の `ruff` 準拠修正（`SIM103`） | 完了 | `is_protected()` を `return inside_skill_dir(path)` へ簡潔化し、`hooks/*.py` 全 4 件で `ruff check --no-cache` 0 件を確認 |
| `scripts/lint.sh` 拡張（`--skills-only` / `--python-only` / `--workflow-only` 追加） | 完了 | 全 5 チェック統合、macOS bash 3.2 マルチバイト変数境界・`LC_ALL=C` kebab-case 判定・キャッシュ隔離対応、`shellcheck` 0 件を確認 |
| `.github/workflows/lint.yml` 更新（`ruff` / `actionlint` 導入ステップ追加） | 完了 | `pipx install ruff==0.17.8`・`actionlint` `v1.7.12` 公式バイナリ取得・`$GITHUB_PATH` 追記へ更新し、`actionlint` 0 件を確認 |
| `CLAUDE.md` 更新（`bash scripts/lint.sh` 検証対象の説明更新） | 完了 | 見出し ID・スキル構造/README・シェル/Python フック・CI ワークフロー検証の記載へ更新済み |
| 検証実施（`/bin/bash scripts/lint.sh`・異常系・新規チェック回帰テスト・`ask-ai-config-edit.py` 動作回帰） | 完了 | `/bin/bash scripts/lint.sh` 全 5 チェック通過（10 skills / 10 sh / 4 py / 1 yml）、`test-lint-ext.sh` 53/53 PASS（`References/`・`.DS_Store`・隠しディレクトリ配下・`ruff --isolated SIM103` 検知含む）、リポジトリへのキャッシュ未生成を確認 |

## 構成

| ファイル | 役割 |
|---|---|
| `hooks/ask-ai-config-edit.py` | `is_protected()` の冗長な `if ... return True / return False` を整理し `ruff` `SIM103` を解消 |
| `scripts/lint.sh` | スキル構造・README 記載チェック、Python フック検証（`py_compile` + `ruff check --no-cache`）、ワークフロー検証（`actionlint`）を追加し、`--skills-only` / `--python-only` / `--workflow-only` に対応 |
| `.github/workflows/lint.yml` | `ubuntu-latest` 上に `ruff` と `actionlint` を導入するステップを追加し、`bash scripts/lint.sh` で全 5 チェックを実行 |
| `CLAUDE.md` | 「必ず守ること」の `bash scripts/lint.sh` の説明にスキル構造/README・Python・ワークフロー検証を反映 |

## 技術的判断

1. **大文字小文字固定の実エントリ名検証（macOS ケース非区別 FS 対策）**:
   - macOS のデフォルト APFS（case-insensitive）では、`skill.md` や `References/` が存在しても `[ -f "$d/SKILL.md" ]` / `[ -d "$d/references" ]` が真になる。
   - そのため `design.md` に合わせて、`find "$d" -mindepth 1 -maxdepth 1 -type f -name 'SKILL.md'` および `find "$d" -mindepth 1 -maxdepth 1 -type d -name 'references'` で実エントリ名の大文字小文字を厳密に照合する。
   - `references/` 配下のファイル存在チェックは `find "$d/references" -mindepth 1 -name '.*' -prune -o -type f -print` とし、`.DS_Store` 等の隠しファイルだけでなく隠しディレクトリ配下のファイルでも誤通過するのを防ぐ。
   - 違反メッセージは `ai-friendly-lint-rules` に従い、4 要素（何が・なぜ・どう直すか・規約: `CLAUDE.md`「スキル保存スタイル」「必ず守ること」）を含める。
2. **キャッシュファイル非汚染・環境非依存の Python 検証**:
   - `python3 -m py_compile` は `PYTHONDONTWRITEBYTECODE=1` を無視して `.pyc` を生成するため、`mktemp -d` で一時ディレクトリを作り `PYTHONPYCACHEPREFIX="$py_tmp" python3 -m py_compile ...` で実行し、`EXIT` / `INT` / `TERM` の各 trap で確実に削除する。
   - `ruff` は `--no-cache --isolated --select E4,E7,E9,F,W,SIM` を付けて実行し、ユーザー環境のグローバル設定による結果ブレと `.ruff_cache/` 生成の双方を防ぐ。
3. **`--*-only` オプションの排他制御**:
   - 選択された `--*-only` の個数をカウンタ `only_count` で数え、`2` 以上なら終了コード `2` で拒否する。将来オプションが増えても組み合わせ爆発しない。
4. **CI（`.github/workflows/lint.yml`）でのツール導入**:
   - `ubuntu-latest` 上でバージョン固定した `pipx install ruff==0.17.8` と `actionlint` `v1.7.12` 公式 Linux amd64 バイナリ（Go コンパイラバージョンに非依存）を `$HOME/.local/bin` へ導入し、`$GITHUB_PATH` へ追記してから `bash scripts/lint.sh` を実行する。
   - 更新した `.github/workflows/lint.yml` 自体もローカルで `actionlint` に掛けて 0 件であることを確認する。
5. **macOS `/bin/bash` 3.2 互換と `shellcheck` 準拠**:
   - `scripts/lint.sh` 自身の変更も `scripts/lint.sh`（`bash -n` + `shellcheck` 全レベル）の検査対象であるため、bash 3.2 互換（`${arr[@]+"${arr[@]}"}` 等）かつ `shellcheck` 0 件を維持する。

## 検証方法

運用ルート（[dev-route-ops]）のため、実装後に以下をメインが実行して結果を本ファイルに記録する:

1. **統合 lint 実行（macOS `/bin/bash` 3.2 互換・キャッシュ非汚染含む）**:
   - `/bin/bash scripts/lint.sh` および各単独オプション（`--heading-only` / `--skills-only` / `--shell-only` / `--python-only` / `--workflow-only` / `--help`）が終了コード `0` で通過すること
   - 実行後に `git status --short` で `__pycache__/`・`.ruff_cache/` 等の未追跡ファイルが一切生成されていないこと
2. **`scripts/lint.sh` 異常系・排他オプション確認**:
   - 不明なオプション、および任意の `--*-only` 2 種同時指定（例: `--skills-only --python-only`, `--heading-only --shell-only`）で終了コード `2`
   - `PATH` から `python3` / `ruff` / `actionlint` をそれぞれ外して `--python-only` / `--workflow-only` を実行したとき、各ツールの導入案内を stderr に出して終了コード `1`
3. **スキル構造・README 記載チェックの回帰テスト（一時リポジトリ複製）**:
   - 正常なスキル（`SKILL.md` + `references/rules.md` + `README.md` / `README.ja.md` 記載）で終了コード `0`
   - 以下の各違反で終了コード `1` になること:
     - `SKILL.md` 欠落、または小文字 `skill.md`（ケース不一致）
     - `references/` 欠落、または `references/` が空
     - 兄弟 `foo-workspace/` ディレクトリ作成、または非 kebab-case ディレクトリ名（例: `Bad_Skill`）
     - スキル名と一致しない `wrong.skill` ファイルの存在
     - `README.md` または `README.ja.md` からの記載漏れ
4. **Python・ワークフローチェックの失敗検知および集約動作テスト（一時リポジトリ複製）**:
   - 構文エラーを含む `hooks/bad.py` で `--python-only` が終了コード `1`、かつリポジトリに `__pycache__/` や `.ruff_cache/` を残さないこと
   - 構文正常・`ruff` 違反（未使用 import 等）を含む `hooks/unused.py` で `--python-only` が終了コード `1`、かつ `.ruff_cache/` を残さないこと
   - `hooks/ignored.py.bak` が `*.bak*` 除外により検査対象外となること
   - 不正な `.github/workflows/bad.yml` および `.github/workflows/bad.yaml` の双方で `--workflow-only` が終了コード `1` になること
   - 引数なし `scripts/lint.sh` 実行時に前半チェック（例: スキル構造違反）が失敗しても、後続チェック（シェル・Python・ワークフロー）まで完走して結果を集約し終了コード `1` を返すこと
5. **`hooks/ask-ai-config-edit.py` 動作回帰確認**:
   - Antigravity モードおよび Claude Code モード双方の入力 JSON に対し、保護対象（`CLAUDE.md`・スキル配下ファイル）は確認（`force_ask` / `ask`）、通常ファイルは通過（`{}` / 空）になること

## 既知の制約・未解決の疑問

- `.github/workflows/lint.yml` における `ruff` / `actionlint` のオンラインインストールと実 CI 実行は、リモート `origin/main` への push 後に GitHub Actions 上で確認される。ローカルでは `actionlint` によるワークフロー静的検証と `/bin/bash scripts/lint.sh` の全チェック通過を確認する。

## レビュー指摘と対応

### レビュー第 1 回(2026-12-20、ドキュメント)

| # | 区分 | 指摘要約 | 対応と理由 | 状態 |
|---|---|---|---|---|
| 1 | 仕様乖離 | `SKILL.md` 検証方式が複数併記かつシンボリックリンク言及が `design.md` の「通常ファイル」と不整合 | `find "$d" -maxdepth 1 -type f -name 'SKILL.md'` の単一方式に統一し、シンボリックリンク言及を削除した | 対応済み |
| 2 | 記述漏れ | 検証方法 6 にリポジトリ外の `test-lint.sh` / `test-peer.sh` が所在不明のまま記載されている | 検証方法 1〜5 に自己完結した検証手順へ整理し、対象外の `test-peer.sh` 参照を削除した | 対応済み |
| 3 | 網羅漏れ | 検証方法 2 に `python3` 未導入時の終了コード `1` と導入案内確認が抜けている | 検証方法 2 に `python3` 未導入ケースを追記した | 対応済み |
| 4 | 網羅漏れ | 検証方法 4 に構文正常・`ruff` 違反ケース、`*.bak*` 除外、`.yaml` 拡張子確認が抜けている | 検証方法 4 に上記 3 観点をすべて追記した | 対応済み |
| 5 | 記述漏れ | CI の `ruff` 導入と `PATH` 設定が併記のまま未確定（PEP 668 注意含む） | `pipx install ruff` + `go install ...actionlint@latest` + `$GITHUB_PATH` 追記の単一案に確定した | 対応済み |
| 6 | 網羅漏れ | 引数なし実行時に前半失敗でも後続チェックまで完走する集約動作の検証が未記載 | 検証方法 4 に引数なし失敗集約の確認を追記した | 対応済み |
| 7 | 網羅漏れ | `hooks/ask-ai-config-edit.py` の検証に Claude Code モード入力の確認が未記載 | 検証方法 5 に Antigravity / Claude Code 両モードの確認を追記した | 対応済み |

### レビュー第 1 回(2026-12-20、コード)

| # | 区分 | 指摘要約 | 対応と理由 | 状態 |
|---|---|---|---|---|
| 1 | 1. 外部仕様遵守 / 3. バグ・エッジケース | `ruff check --no-cache` にルール固定と `--isolated` が無く、ローカルと CI で適用ルールがズレる | `ruff check --no-cache --isolated --select E4,E7,E9,F,W,SIM` で環境非依存に固定し、`design.md`・`impl.md` へも反映した | 対応済み |
| 2 | 3. バグ・エッジケース | `references/` の存在確認が `[ ! -d ]` のみで macOS 上の `References/` を見逃す | `find "$dir_path" -maxdepth 1 -type d -name 'references'` で大文字小文字を厳密照合するよう修正した | 対応済み |
| 3 | 3. バグ・エッジケース / 5. 保守性・可読性 | CI の `ruff`・`actionlint` 導入がバージョン未固定（かつ `go install` が Go バージョンに依存） | `pipx install ruff==0.17.8` と `actionlint` `v1.7.12` 公式バイナリ取得へバージョン固定した | 対応済み |
| 4 | 6. コーディング規約 | `check_skills_structure` のエラーメッセージが `ai-friendly-lint-rules` の 4 要素（理由・修正手順・規約参照）を満たしていない | 全エラーメッセージに「何が・なぜ・どう直すか・規約: `CLAUDE.md`」の 4 要素を揃えた | 対応済み |
| 5 | 3. バグ・エッジケース | `references/` 配下のファイル検索が `.DS_Store` 等の隠しファイルを拾う | `find "$dir_path/references" -type f ! -name '.*'` で隠しファイルを除外した | 対応済み |
| 6 | 3. バグ・エッジケース | `py_tmp` の後処理が `EXIT` trap のみで `SIGINT`/`SIGTERM` 時に残る恐れがある | `INT`（終了 130）/ `TERM`（終了 143）trap を追加した | 対応済み |

- lint 化の候補: `function-signature-typing` / `ruff` の `ANN` ルール（`ANN001`・`ANN201` 等）を有効化して `hooks/*.py` の型アノテーション漏れを機械検出する / 既存 `hooks/*.py` の型注釈チェックを自動化するため
- lint 化の候補: `CLAUDE.md`（スキル `SKILL.md` frontmatter 規約） / `scripts/lint.sh --skills-only` で `SKILL.md` の YAML frontmatter 存在および `name:` とディレクトリ名の一致を検証する / 新規スキルの frontmatter 記述漏れ・名前不一致を防ぐため

### レビュー第 2 回(2026-12-20、コード)

| # | 区分 | 指摘要約 | 対応と理由 | 状態 |
|---|---|---|---|---|
| 1 | 2. impl.md との整合 | `impl.md` 実装状況表の `.github/workflows/lint.yml` 行に第 1 回対応前の古い記述が残留 | 実物（`ruff==0.17.8`・`actionlint` `v1.7.12` 公式バイナリ）に合わせて更新した | 対応済み |
| 2 | 3. バグ・エッジケース | `find "$dir_path" -maxdepth 1` に `-mindepth 1` が無く、直下ディレクトリ名が `references` のとき自分自身に一致して誤診断する | `SKILL.md`・`references` 双方の検索に `-mindepth 1` を追加した | 対応済み |
| 3 | 3. バグ・エッジケース | `find "$dir_path/references" -type f ! -name '.*'` では隠しディレクトリ配下（例: `.cache/foo`）の通常ファイルで誤通過する | `-mindepth 1 -name '.*' -prune -o -type f -print` に変更して隠しディレクトリ配下も除外した | 対応済み |

- lint 化の候補: なし（第 1 回と同じ 2 件のみのため重複省略）

### レビュー第 3 回(2026-12-20、コード)

- 指摘なし
- lint 化の候補: なし
