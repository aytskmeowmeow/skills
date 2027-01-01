# 実装方針と現在地 (`repo-lint-ann-frontmatter`)

ルート: 運用ルート（`[dev-route-ops]`、`spec-design.html` 省略）。`scripts/lint.sh` に `ruff ANN` と `SKILL.md` YAML frontmatter 検証を追加し、`CLAUDE.md` の説明を整合させる。

## 実装状況

| 項目 | 状態 | 確認した事実 |
|---|---|---|
| `~/skills` `main` 最新化・worktree 作成 | 完了 | `9bc48be`（PR #2 マージ済み）から `/Users/konoreiji/skills-lint-ann-frontmatter`（ブランチ `chore/lint-ann-frontmatter`）を作成 |
| タスク文書（`design.md` / `impl.md`） | 進行中 | 初版作成中 |
| `doc-reviewer` レビュー & 初回コミット | 未着手 | タスク文書作成後に実施 |
| `scripts/lint.sh`・`CLAUDE.md` 実装 | 未着手 | タスク文書コミット後に実施 |
| 検証（`lint.sh` + 異常系スモークテスト） | 未着手 | 実装完了後に実施 |
| `code-reviewer` レビュー & コミット | 未着手 | 検証完了後に実施 |

## 構成

| ファイル | 主な変更内容 |
|---|---|
| `scripts/lint.sh` | (1) `ruff check --select` に `ANN` を追加し冒頭コメント・`usage()` 更新。(2) `check_skill_frontmatter()` を追加して `check_skills_structure()` から呼び出し、冒頭コメント・`usage()` 更新 |
| `CLAUDE.md` | 「必ず守ること」の `bash scripts/lint.sh` 説明に `SKILL.md` frontmatter 検証・Python 型アノテーション検査（`ANN`）を追記 |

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
- YAML frontmatter 検証は純 bash 3.2 互換の軽量チェック（区切り・トップレベル `name:` / `description:` のみ）であり、完全な YAML 構文解析（マルチライン値の型検査や `description:` の空文字判定など）は行わない。

## 検証方法

1. `/bin/bash /Users/konoreiji/skills-lint-ann-frontmatter/scripts/lint.sh` で全 5 チェック通過（exit 0）、および `/bin/bash /Users/konoreiji/skills-lint-ann-frontmatter/scripts/lint.sh --help` で更新後のヘルプ文を確認。
2. **異常系スモークテスト**（一時ディレクトリ作成・終了時削除、すべて `/bin/bash` で起動）:
   - `ruff` `ANN`: ダミーリポジトリ構成の `hooks/sample.py` に型注釈欠落関数（`def f(x): return x`）を置き、`/bin/bash <tmp>/scripts/lint.sh --python-only` 経由で `ANN001`・`ANN201` が出て非 0 終了することを確認。
   - `check_skill_frontmatter`: ダミーリポジトリ構成で `/bin/bash <tmp>/scripts/lint.sh --skills-only` を実行し、以下の正常 3 ケース＋異常 8 ケースすべて期待通り（異常時は 4 要素エラーメッセージが stderr に出る）であることを確認:
     - 正常: 通常（`name: demo-skill` + `description: |`）/ 引用符付き `name: "demo-skill"` / CRLF（`\r\n`）改行
     - 異常: 先頭 `---` なし / 閉じ `---` なし / `name:` 欠落 / `name:` 重複 / `name:` 不一致 / 片側のみ引用符 `name: "demo-skill` / `description:` 欠落 / 閉じ `---` 以降にのみ `name:`・`description:` がある（＋インデント付き行を無視できること）

## レビュー指摘と対応

### レビュー第 1 回(2027-01-01、ドキュメント: `doc-reviewer`)

| # | 区分 | 該当箇所 | 対応 | 状態 |
|---|---|---|---|---|
| 1 | 記述漏れ | 検証方法 1・2 | 実行コマンドを `/bin/bash` 明示に変更 | 対応済み |
| 2 | 記述漏れ | 技術的判断 1 | 区切り不備時は早期 return、閉じ `---` あり時は `name:` / `description:` 全違反を報告して `skill_errors` に 1 加算する方針を明記 | 対応済み |
| 3 | 網羅漏れ | 検証方法 2 | `--python-only` 経由テスト、CRLF・閉じ `---` 以降・インデント行・片側引用符・4 要素 stderr 確認・`--help` 確認を追記 | 対応済み |
| 4 | 記述漏れ | 全体 | 「既知の制約・未解決の疑問」節を追加（実 CI 確認は push 後、軽量 YAML チェック範囲を明記） | 対応済み |
