# impl.md — リポジトリ lint 化（heading-id-check 拡張・shellcheck 導入）

## 実装状況

| 項目 | 状態 | 確認した事実 |
|---|---|---|
| `hooks/heading-id-check.sh` の `skills-repo` 対象拡張 + `shellcheck` 準拠修正 | 完了 | `build_specs` / `in_range` を直下の全非 `archive` スキルへ拡張し、SC1087 / SC2016 / SC1003 を解消 |
| 既存 `.sh` スクリプトの `shellcheck` 準拠修正（`gh-allowlist-guard.sh` / `commit-workflow-reminder.sh` / `secret-file-guard.sh` / `sandbox.sh` / `agent-collab/scripts/peer.sh`） | 完了 | 全対象 10 ファイル（新規 `scripts/lint.sh` 含む）で `shellcheck` 指摘 0 件を確認 |
| `scripts/lint.sh` 作成（実行権限付与・macOS bash 3.2 互換） | 完了 | `/bin/bash -n`・`test -x`・`/bin/bash scripts/lint.sh` すべて通過 |
| `.github/workflows/lint.yml` 作成 | 完了 | `push` (`main`) / `pull_request` で `bash scripts/lint.sh` を実行する定義を作成、YAML 構文検証済み |
| `CLAUDE.md` 更新（`scripts/lint.sh` 案内追記） | 完了 | `scripts/` 説明と「必ず守ること」へ `bash scripts/lint.sh` を追記済み |
| 検証実施（`/bin/bash scripts/lint.sh`・異常系・`heading-id-check.sh` 拡張回帰・修正フック動作・`peer.sh` テスト） | 完了 | `/bin/bash scripts/lint.sh`（10 files）通過、`test-lint.sh` 41/41 PASS（親 `.bak` パス耐性含む）、`test-peer.sh` 79/79 PASS、`peer.sh` ライブ疎通（`--peer auto` / `--peer agy`）で警告ゼロの `OK` 確認 |

## 構成

| ファイル | 役割 |
|---|---|
| `hooks/heading-id-check.sh` | `skills-repo` モードの `build_specs` / `in_range` をリポジトリ直下の全スキル（`SKILL.md` を持つ非 `archive` ディレクトリ）へ拡張。あわせて SC1087 / SC2016 / SC1003 を解消 |
| `hooks/gh-allowlist-guard.sh` | SC1087 準拠修正（変数展開のブレース明示） |
| `hooks/commit-workflow-reminder.sh` | SC2016 準拠対応（意図的リテラルへの理由付き directive 付与） |
| `hooks/secret-file-guard.sh` | SC2088 準拠対応（ユーザー向け表示文字列への理由付き directive 付与） |
| `scripts/sandbox.sh` | `pipefail` 下の SC2337 修正（パイプ内 `grep -q` のレース解消） |
| `agent-collab/scripts/peer.sh` | SC2054 / SC1007 準拠修正 |
| `scripts/lint.sh` | 統合 lint スクリプト（`heading-id-check.sh --check` + `bash -n` + `shellcheck`、`--heading-only` / `--shell-only` / `--help` 対応） |
| `.github/workflows/lint.yml` | `push` (`main`) / `pull_request` で `bash scripts/lint.sh` を実行する GitHub Actions ワークフロー |
| `CLAUDE.md` | 「必ず守ること」および `scripts/` 説明に `scripts/lint.sh` を追記 |

## 技術的判断

1. **`heading-id-check.sh` のスキルディレクトリ動的検出**:
   - `set -f`（noglob）が有効なスクリプトのため、スキル列挙時のみ一時的に `set +f` / `set -f` で `for d in "$root"/*/` を走査する（既存の `project` モード `docs/*/` 走査と同じパターン）。
   - `archive` 以外かつ `${d}SKILL.md` が存在するディレクトリを `spec` に追加し、各スキルごとのリテラル除外 `":!$name/workspace"`・`":!$name/evals"` と `':(exclude,glob)**/*.skill'` を設定する（git pathspec でワイルドカード除外だとサブディレクトリ配下が漏れるのを防ぐため）。`def_spec`（ワークフロー 4 スキル）と `project` モードは変更しない。
   - `in_range()` は `top=${rel%%/*}` を取り、`*/workspace/*`・`*/evals/*`・`*.skill` を先に除外したうえで、`top` が `archive` 以外かつ `[ -f "$root/$top/SKILL.md" ]` なら対象とする。
2. **`scripts/lint.sh` のルート解決・対象列挙・実行方針**:
   - リポジトリルートは `BASH_SOURCE[0]` の親ディレクトリ（`scripts/` の 1 つ上）を基準に解決する（`git` の外部設定に依存せず、どの作業ディレクトリから呼んでも安定して動作させるため）。
   - シェルスクリプト検出対象は `hooks/*.sh`・`scripts/*.sh`・直下非 `archive` スキル（`SKILL.md` を持つディレクトリ）配下の `scripts/*.sh` とし、`*.bak*` は除外する。
   - 構文チェックおよび `heading-id-check.sh` 実行は `"${BASH:-bash}"` を使用し、呼び出し元のシェル（`bash scripts/lint.sh` 時は PATH 上の `bash`、`/bin/bash scripts/lint.sh` 時は macOS 標準 `/bin/bash` 3.2）をそのまま子プロセスへ引き継ぐ。
   - `shellcheck` は `-S` 等で絞らずデフォルト全レベル（info 含む）で 0 件を合格基準とする。未導入時は `brew install shellcheck`（macOS）/ `apt-get install shellcheck`（Linux）を stderr に案内して終了コード `1` で終了する。
   - 引数なし実行時は 3 つのチェック（`heading-id-check`・`bash -n`・`shellcheck`）を失敗時も途中で打ち切らず最後まで実行して結果を集約し、1 つでも失敗があれば終了コード `1` を返す。
3. **`hooks/heading-id-check.sh` の `git` 実行環境**:
   - `scripts/lint.sh` は `hooks/heading-id-check.sh --check` をそのまま呼び出す。リポジトリ外の `.gitconfig.local` 制約があるサンドボックス下での検証時のみ `GIT_CONFIG_GLOBAL=/dev/null` を環境変数で渡して実行する（スクリプト本体に環境依存の回避は埋め込まない）。
4. **`shellcheck` 指摘の修正方針**:
   - 事前調査で対象全 9 ファイル（`hooks/*.sh` 7 件・`scripts/sandbox.sh`・`agent-collab/scripts/peer.sh`）を解析した結果、指摘が出たのは「構成」に挙げた 6 ファイルのみであり、残り 3 ファイル（`acceptance-guard.sh` / `commit-workflow-flag.sh` / `sbx-source-guard.sh`）は既に指摘 0 件であることを確認済み。
   - 実バグ・安全性に関わる指摘（SC1087 / SC2337 / SC2054 / SC1007）はコードを直接修正する。
   - 文字列リテラルとして意図的に記号を含む info / warning（SC2016 / SC1003 / SC2088）は、なぜ無効化するかの日本語コメントを直前に添えて `# shellcheck disable=SCxxxx` を最小スコープ（該当 1 行または該当ブロック直前）に付ける。

## 検証方法

運用ルート（[dev-route-ops]）のため、実装後に以下をメインが実行して結果を本ファイルに記録する:

1. **統合 lint 実行（macOS `/bin/bash` 3.2 互換含む）**:
   - `/bin/bash scripts/lint.sh`（および `--heading-only` / `--shell-only` / `--help`）が終了コード `0` で通過すること
   - 変更・追加する全 `.sh` ファイルに対して `/bin/bash -n` が終了コード `0`、および `test -x scripts/lint.sh` が真であること
2. **`scripts/lint.sh` 異常系確認**:
   - 不明なオプション・`--heading-only --shell-only` 同時指定で終了コード `2`
   - `PATH` から `shellcheck` を外して `--shell-only` を実行したとき、導入案内を stderr に出して終了コード `1`
   - チェック失敗時（例: 壊れた見出し ID や一時的な構文・shellcheck 違反を置いた状態）に終了コード `1` を返すこと（確認後すぐ復元）
3. **`heading-id-check.sh` 拡張および非退行テスト**:
   - `agent-collab/references/` 配下のファイルに存在しない見出し ID（例: `[dev-nonexistent-id]`）を一時的に書いた状態で `bash hooks/heading-id-check.sh --check` が非 `0` で失敗し、`PostToolUse` hook（Antigravity / Claude Code 両 JSON 形式）でも検知されること（テスト後に即復元）
   - `archive/`・`*/workspace/`・`*/evals/`・`*.skill` 配下のパスは `in_range` 対象外として通過すること
   - 定義スキャン（`def_spec`）がワークフロー 4 スキルのままであること（他スキルに仮の見出し ID 定義を置いても定義として拾われず参照エラーになること、または `def_spec` の内容確認）
   - 導入先プロジェクトモード（`project`）の一時 git リポジトリを作り、`--check` が正常に動作し非退行であること
4. **修正対象フック・スクリプトの動作回帰確認**:
   - `agent-collab/scripts/peer.sh`: セッションの scratchpad に配置した回帰テストスクリプト（`/bin/bash <scratch>/test-peer.sh`）で全件 PASS、および `peer.sh` 修正後の実機疎通で警告ゼロの `OK` が返ること
   - `hooks/gh-allowlist-guard.sh` に `cp foo gh-write-allow.json` 入力を渡して deny されること
   - `hooks/secret-file-guard.sh` に保護対象ディレクトリ相当の JSON 入力を渡して deny されること
   - `hooks/commit-workflow-reminder.sh` に `git commit` 入力を渡して正常動作すること
   - `scripts/sandbox.sh` の `/bin/bash -n` および引数なし usage（終了コード `2`）が正常であること
5. **CI ワークフロー確認**:
   - `.github/workflows/lint.yml` の YAML 構文チェック（Python の `yaml` もしくは簡易検証）と実行コマンド整合確認

## 既知の制約・未解決の疑問

- `.github/workflows/lint.yml` の実際の GitHub Actions 実行はリモート `origin/main` への push 後に GitHub 上で確認される。ローカルでは YAML 構文と実行コマンド（`bash scripts/lint.sh`）を検証する。

## レビュー指摘と対応

### レビュー第 1 回(2026-12-20、ドキュメント)

| # | 区分 | 指摘要約 | 対応と理由 | 状態 |
|---|---|---|---|---|
| 1 | 記述漏れ | 検証方法 1 で macOS `/bin/bash`（3.2）互換の確認と `lint.sh` 内部のシェル方針が未明記 | 検証方法 1 に `/bin/bash scripts/lint.sh`・`/bin/bash -n` 確認を明記し、技術的判断 2 に内部シェル方針を追記した | 対応済み |
| 2 | 記述漏れ | `test-peer.sh` の所在・実行方法が未記載 | 検証方法 4 に scratchpad 配置の実行コマンドと実機疎通確認を明記した | 対応済み |
| 3 | 記述過剰 | 「構成」表に 1 行レベルの修正コード断片まで書き込まれている | 各ファイルの変更概要レベルに簡潔化し、詳細方針を技術的判断 4 に集約した | 対応済み |
| 4 | 網羅漏れ | `*/evals/`・`*.skill` 除外、`def_spec` / `project` モード非退行、チェック失敗時の終了コード `1` が検証方法から抜け | 検証方法 2・3 に上記観点をすべて追記した | 対応済み |
| 5 | 記述漏れ | `heading-id-check` 失敗時に後続チェックを続行するか打ち切るかが不明確 | 技術的判断 2 に 3 チェックすべて実行して結果集約後に終了コード `1` を返す方針を明記した | 対応済み |
| 6 | 記述漏れ | `shellcheck` 全レベル基準と `scripts/lint.sh` のリポジトリルート解決方法が技術的判断 2 に未記載 | 技術的判断 2 に `BASH_SOURCE[0]` 基準のルート解決とデフォルト全レベル基準を追記した | 対応済み |
| 7 | 記述漏れ | 対象全 `.sh` ファイルのうち指摘 0 件の既存ファイルの内訳が不明 | 技術的判断 4 に事前調査結果（全 9 ファイル中 6 件修正・3 件は既に 0 件）を追記した | 対応済み |

### レビュー第 1 回(2026-12-20、コード)

| # | 区分 | 指摘要約 | 対応と理由 | 状態 |
|---|---|---|---|---|
| 1 | 3. バグ・エッジケース | `scripts/lint.sh` の `*.bak*` 除外がフルパス照合のため親パスに `.bak` を含むと全 `.sh` が除外される | `${f##*/}` でベース名のみを `*.bak*` 照合するよう修正した | 対応済み |
| 2 | 3. バグ・エッジケース | `scripts/lint.sh` 内部が `bash` を直接呼ぶため `/bin/bash scripts/lint.sh` 実行時に bash 3.2 互換検証が引き継がれない | `"${BASH:-bash}"` で呼び出し元シェルを子プロセスへ引き継ぐよう修正し、`impl.md` 技術的判断 2 も更新した | 対応済み |
| 3 | 3. バグ・エッジケース | `dirname "${BASH_SOURCE[0]}"` に `--` が無くハイフン始まりパスで誤認する | `dirname -- "${BASH_SOURCE[0]}"` に修正した | 対応済み |

- lint 化の候補: `CLAUDE.md`（スキル保存スタイル / 必ず守ること） / 非 `archive` スキルの `SKILL.md`・`references/` 存在確認と `README.md` / `README.ja.md` 一覧表への追記漏れを `scripts/lint.sh` で機械検証する / 新規スキル追加時の構造違反・追記漏れを防ぐため
- lint 化の候補: `CLAUDE.md`（`hooks/`・CI ワークフロー品質） / `scripts/lint.sh` の検査対象を `hooks/*.py`（`py_compile` / `ruff`）および `.github/workflows/*.yml`（`actionlint` 等）へ拡張する / Python フックとワークフロー YAML にも静的解析ゲートを設けるため

### レビュー第 2 回(2026-12-20、コード)

- 指摘なし
- lint 化の候補: なし
