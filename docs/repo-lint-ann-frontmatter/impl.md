# 実装方針と現在地 (`repo-lint-ann-frontmatter`)

ルート: 運用ルート（`[dev-route-ops]`、`spec-design.html` 省略）。`scripts/lint.sh` に `ruff ANN` と `SKILL.md` YAML frontmatter 検証を追加し、`CLAUDE.md` の説明を整合させる。

## 実装状況

| 項目 | 状態 | 確認した事実 |
|---|---|---|
| `~/skills` `main` 最新化・worktree 作成 | 完了 | `9bc48be`（PR #2 マージ済み）から `/Users/konoreiji/skills-lint-ann-frontmatter`（ブランチ `chore/lint-ann-frontmatter`）を作成 |
| タスク文書（`design.md` / `impl.md`） | 完了 | 初版 `doc-reviewer` レビュー反映済み（コミット `09d0017`）、`F4`/`D4` および第 2 回レビュー記録まで反映 |
| `doc-reviewer` レビュー & 初回コミット | 完了 | コミット `09d0017` |
| `scripts/sandbox.sh`（`main()` + `BASH_SOURCE` ガード化） | 完了 | `deny_hosts` も `main()` 内へ移動し `source` 時の副作用ゼロ化 |
| `scripts/lint.sh`・`CLAUDE.md` 実装 | 完了 | `ruff ANN`・`check_skill_frontmatter()`・第 6 チェック `check_isolation_guards()`（`--guard-only`）を実装 |
| 検証（`lint.sh` 6 チェック + 異常系スモークテスト） | 完了 | 全 6 チェック exit 0、`test-lint-ann-frontmatter.sh` 15/15 PASS、`sandbox.sh` 引数なし exit 2 |
| `code-reviewer` レビュー & コミット | 進行中 | 第 1 回・第 2 回指摘すべて対応済み、意味単位コミット実施予定 |

## 構成

| ファイル | 主な変更内容 |
|---|---|
| `scripts/sandbox.sh` | 実行本体を `main()` にまとめ、`if [ "${BASH_SOURCE[0]}" = "$0" ]; then main "$@"; fi` でガード（`source` 時に `is_forbidden_path()` を直接テスト可能にする。直接実行時の振る舞いは不変） |
| `scripts/lint.sh` | (1) `ruff check --select` に `ANN` を追加。(2) `check_skill_frontmatter()` を追加して `check_skills_structure()` から呼び出し（読み取り不可/空ファイル/空 `name:` 診断分離・`LC_ALL=C` 空白除去）。(3) 第 6 チェック `check_isolation_guards()`（`--guard-only`）を追加し、冒頭コメント・`usage()`・`cleanup()` を更新 |
| `CLAUDE.md` | 「スキル保存スタイル」に `name:` 一意/ディレクトリ名一致・`description:` 存在を補足し、「必ず守ること」の `bash scripts/lint.sh` 説明に 6 チェック（frontmatter・`ruff ANN`・隔離ガード検証）を反映 |

## 技術的判断

1. **純 bash 3.2 での frontmatter 解析**
   - `IFS= read -r line || [ -n "$line" ]` で読み、末尾 `\r` は `${line%$'\r'}` で除去する。
   - `name:` の前後空白除去は bash パラメータ展開で行い、外側の一重/二重引用符が対になっているときだけ 1 組外す（片側のみの引用符は剥がさない）。
   - 開始/閉じ `---` の区切り不備は後続を解析できないため早期 `return 1` とする。閉じ `---` がある場合は、`name:` の欠落・重複・不一致と `description:` の欠落をすべてチェックして 4 要素（何が / なぜ / どう直すか / 規約名）のメッセージを stderr に出力し、エラーがあれば `return 1`（`skill_errors` へ 1 スキルにつき 1 加算）で他の構造エラーと合わせて 1 回で報告する。
2. **CI ワークフロー（`.github/workflows/lint.yml`）は変更不要**
   - すでに `bash scripts/lint.sh` をそのまま呼ぶ構成であり、ツール追加も不要なため自動的に新ルールが有効になる。
3. **`description:` の空値チェック方針**
   - 今回は `design.md` F2 のとおり「トップレベル `description:` 行が 1 つ以上あること」の検証に留める（複数行ブロックスカラー `description: |` が全スキルで標準のため、単一行値の有無に誤反応させない）。

## 既知の制約・未解決の疑問

- 実 CI（`.github/workflows/lint.yml`）上での実行確認は push 後になる（ローカルでは `/bin/bash scripts/lint.sh` で同等コマンドを確認する）。
- YAML frontmatter 検証は純 bash 3.2 互換の軽量チェック（区切り・トップレベル `name:` / `description:` のみ）であり、完全な YAML 構文解析（コロン直後空白の有無・インラインコメント `# ...` 除去・マルチライン値の型検査・`description:` の空文字判定など）は行わない。
- `--guard-only` の `git archive` テストは `scripts/sandbox.sh` の `cmd_prepare()` 除外パターンと同じ引数を用いるが、実 Docker Sandbox VM（`sbx`）の起動自体はテストしない。
- `code-reviewer` 指摘 #2〜#4（読み取り不可ガード・空ファイル/空 `name:` メッセージ分離・`LC_ALL=C`）および `CLAUDE.md` の補足は反映済み。

## 検証方法

1. `/bin/bash /Users/konoreiji/skills-lint-ann-frontmatter/scripts/lint.sh` で全 6 チェック通過（exit 0）、`/bin/bash .../scripts/lint.sh --guard-only` および `--help` 出力を確認。
2. `/bin/bash /Users/konoreiji/skills-lint-ann-frontmatter/scripts/sandbox.sh`（引数なし）で従来どおり usage が出て exit 2 になることを確認。
3. **異常系スモークテスト**（一時ディレクトリ作成・終了時削除、すべて `/bin/bash` で起動）:
   - `ruff` `ANN`: ダミーリポジトリ構成の `hooks/sample.py` に型注釈欠落関数（`def f(x): return x`）を置き、`/bin/bash <tmp>/scripts/lint.sh --python-only` 経由で `ANN001`・`ANN201` が出て非 0 終了することを確認。
   - `check_skill_frontmatter`: ダミーリポジトリ構成で `/bin/bash <tmp>/scripts/lint.sh --skills-only` を実行し、正常 3 ケース＋異常 9 ケース（空ファイル / 先頭 `---` なし / 閉じ `---` なし / `name:` 欠落 / `name:` 重複 / `name:` 不一致 / 片側のみ引用符 / `description:` 欠落 / 閉じ `---` 以降とインデント付き行）＋空 `name:` ケース（計 14 ケース以上）が期待通りかつ 4 要素 stderr を出すことを確認。
   - `--guard-only` ネガティブテスト: 一時コピーした `hooks/acceptance-guard.sh` から `spec-design\.html` 判定を外した状態で `--guard-only` が FAIL（exit 1）することを確認。

## レビュー指摘と対応

### レビュー第 1 回(2027-01-01、ドキュメント: `doc-reviewer`)

| # | 区分 | 該当箇所 | 対応 | 状態 |
|---|---|---|---|---|
| 1 | 記述漏れ | 検証方法 1・2 | 実行コマンドを `/bin/bash` 明示に変更 | 対応済み |
| 2 | 記述漏れ | 技術的判断 1 | 区切り不備時は早期 return、閉じ `---` あり時は `name:` / `description:` 全違反を報告して `skill_errors` に 1 加算する方針を明記 | 対応済み |
| 3 | 網羅漏れ | 検証方法 2 | `--python-only` 経由テスト、CRLF・閉じ `---` 以降・インデント行・片側引用符・4 要素 stderr 確認・`--help` 確認を追記 | 対応済み |
| 4 | 記述漏れ | 全体 | 「既知の制約・未解決の疑問」節を追加（実 CI 確認は push 後、軽量 YAML チェック範囲を明記） | 対応済み |

### レビュー第 1 回(2027-01-01、コード: `code-reviewer` — `ruff ANN` + frontmatter 分)

| # | 区分 | 該当箇所 | 対応 | 状態 |
|---|---|---|---|---|
| 1 | 2. impl.md との整合 | `impl.md` 実装状況・検証方法 | 実態（完了状況・15 ケース構成）へ更新 | 対応済み |
| 2 | 3 / 5 / 6 | `scripts/lint.sh` `check_skill_frontmatter()` | `[ ! -r "$file" ]` ガード追加、0 バイト空ファイル専用メッセージへ分離 | 対応済み |
| 3 | 3. バグ・エッジケース | `scripts/lint.sh` `raw_val` トリム | `LC_ALL=C` を付けてトリムし直後に復元 | 対応済み |
| 4 | 6. コーディング規約 | `scripts/lint.sh` `name:` 判定 | `elif [ -z "$name_val" ];` を追加し「値が空」を明示 | 対応済み |

- lint 化の候補: `CLAUDE.md`「スキル保存スタイル」 / `description:` 空値チェック・`TRIGGER` / `SKIP` 記載チェック（将来 `description: ""` 等が実際に起きた場合の拡張候補）

### レビュー第 2 回(2027-01-01、コード: `code-reviewer` — 全 6 チェック差分)

| # | 観点 | 該当箇所 | 対応 | 状態 |
|---|---|---|---|---|
| 1 | 3. バグ・エッジケース | `scripts/lint.sh` `check_isolation_guards()` | `mktemp -d`・`mkdir -p`・`printf`・`git init/add/commit/archive` に明示エラーハンドリング追加、実効しない `set +e`/`set -e` を `if out=...; then rc=0; else rc=$?; fi` に置換 | 対応済み |
| 2 | 1 / 3 | `scripts/lint.sh` `cmd_prepare()` 確認 | `awk` で `cmd_prepare()` 内の非コメント `git ... archive` 行を抽出して除外パターンを検査 | 対応済み |
| 3 | 2. impl.md との整合 | `impl.md` 実装状況表 | 実態（完了・レビュー対応済み）に更新 | 対応済み |
| 4 | 3. バグ・エッジケース | `scripts/lint.sh` AGY deny 判定 | `jq -e '.decision == "deny"' <<< "$out" >/dev/null 2>&1` に変更 | 対応済み |
| 5 | 5. 保守性・可読性 | `scripts/lint.sh` helper 関数 | `run_guard_cc_case` / `run_guard_agy_case` をトップレベル関数へ移動し明示引数化 | 対応済み |
| 6 | 5. 保守性・可読性 | `scripts/lint.sh` `is_forbidden_path()` | 9 ケースを 1 回のサブシェル `source` に統合 | 対応済み |
| 7 | 4 / 5 | `scripts/sandbox.sh` `deny_hosts` | `main()` 内へ移動し `source` 時の副作用をゼロ化 | 対応済み |
| 8 | 3. バグ・エッジケース | `scripts/lint.sh` ツール存在確認 | `jq` と合わせて `git` / `tar` の存在確認を追加 | 対応済み |

- lint 化の候補: `shellcheck` optional check `SC2310`（`--enable=check-set-e-suppressed`） / `if ! func; then` 配下の `set -e` 無効化パターンを機械検出（既存スクリプト影響確認のうえ導入検討）
