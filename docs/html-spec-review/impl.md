# 実装方針と現在地 (`html-spec-review`)

ルート: 運用ルート（`[dev-route-ops]`）。正本リポジトリ `/Users/konoreiji/skills` の worktree 上で、`design.md`・`impl.md`・`spec-design.html`（ドッグフーディング）を作成し、スキル・フック・エージェント・スクリプト・ドキュメント計 28 ファイルを更新する。

## 実装状況

| 項目 | 状態 | 確認した事実 |
|---|---|---|
| `naniyaru` 仮 worktree/ブランチ削除 | 完了 | `../naniyaru-html-spec-review` と `chore/html-spec-review` を削除済み |
| `~/skills` worktree 作成 | 完了 | `/Users/konoreiji/skills-html-spec-review`（ブランチ `chore/html-spec-review`、基点 `main` / `46e46bd`） |
| タスク文書（`design.md` / `impl.md` / `spec-design.html`） | 完了 | `D9`（ガードレール 6 節化・非公開化・7 セクション化）まで反映済み |
| `doc-reviewer` レビュー & 初回コミット | 完了 | コミット `f3dca32`（`design.md` / `impl.md` / `spec-design.html`） |
| `dev-workflow` スキル更新（11 ファイル） | 完了 | `D9` 分まで反映済み（コミット `3f11798` + 追加修正） |
| `task-docs` スキル更新（2 ファイル） | 完了 | `D9` 分まで反映済み（コミット `3f11798` + 追加修正） |
| `code-review` / `commit-workflow` 更新（3 ファイル） | 完了 | `D9` 分まで反映済み（コミット `70f34b8` + 追加修正） |
| `agents/`・`scripts/sandbox.sh`・`hooks/acceptance-guard.sh` 更新（5 ファイル） | 完了 | 接尾辞一致 `*spec-design.html` 統一・非閲覧/拒否理由文整理まで反映済み |
| `agent-collab`・`README*`・`USAGE*` 更新（7 ファイル） | 完了 | `peer.sh` `--hide-acceptance` を含む全 7 ファイル更新済み |
| 検証・`code-reviewer` レビュー | 完了 | `lint.sh` 全 5 チェック、`acceptance-guard.sh` スモークテスト、`peer.sh --dry-run`、第 1 回/第 2 回 `code-reviewer` 指摘全件対応済み |
| 追加コミット & 最終報告 | 進行中 | 意味単位ごとに分割コミット実施予定 |

## 構成

### 新規作成（タスク文書・ドッグフーディング 3 ファイル）

| ファイル | 役割 |
|---|---|
| `docs/html-spec-review/design.md` | 本タスクの仕様・要件・決定事項（正）。冒頭状態 `承認済み(2026-12-29)`（D1〜D4・D8 合意済み） |
| `docs/html-spec-review/impl.md` | 本タスクの設計・実装状況・検証/レビュー記録（正） |
| `docs/html-spec-review/spec-design.html` | ユーザー確認・承認用 HTML（本タスク自身の統合ビュー兼フォーマット見本） |

### 変更対象（計 28 ファイル）

| 区分 | ファイル | 主な変更内容 |
|---|---|---|
| `dev-workflow` (11) | `dev-workflow/SKILL.md` | description のフロー順・運用ルート説明更新。「段階とファイルの対応」表を 0〜10＋`dev-step-spec-html` に更新 |
| | `dev-workflow/references/common.md` | `[dev-progress]` のユーザー判断箇所を「エスカレーションと、仕様・設計レビュー(HTML)の承認・動作確認だけ」に更新。L16 の author 記述に `spec-design.html` を追記。L59 の `[dev-heading-ids]` の例（`5a で`・`4 で直した`）は実段階の概念例のため `6a で`・`5 で直した` に揃える |
| | `dev-workflow/references/routes/normal.md` | 「読むファイル」表・フロー図を 0〜10＋`dev-step-spec-html` に更新（戻り範囲を 5〜7 → 5 に更新） |
| | `dev-workflow/references/routes/ops.md` | 「読むファイル」表・`[dev-route-ops-flow]` のフロー図と箇条書きを更新（HTML 任意・迷ったら作る、省略段階 3・4・9） |
| | `dev-workflow/references/routes/light.md` | 表とフロー図の段階番号を 5〜9 に整合 |
| | `dev-workflow/references/routes/ops-small.md` | 表とフロー図の段階番号を 6〜8 に整合 |
| | `dev-workflow/references/steps/prepare.md` | 先頭 H1 タイトルの番号更新。`0. 開始` 再開時に `spec-design.html`(あれば)追加。段階を `0` → `1. 方針(設計) [dev-step-plan]` → `2. 仕様・設計レビュー(HTML) [dev-step-spec-html]` → `3. 受け入れ要件 [dev-step-ac-doc]` → `4. 受け入れテスト [dev-step-ac-test]` に再編 |
| | `dev-workflow/references/steps/implement.md` | 先頭 H1 と見出し `5. 実装 [dev-step-implement]`。`sandbox.sh collect` 拒否対象の記述に `spec-design.html` 追加 |
| | `dev-workflow/references/steps/verify.md` | 先頭 H1 と見出し `6. 検証 [dev-step-verify]`、`6a. ADR(任意) [dev-step-adr]` |
| | `dev-workflow/references/steps/review.md` | 先頭 H1 と見出し `7. レビュー [dev-step-review]`。`渡すもの` に `spec-design.html`(あれば)を追加。仕様・設計指摘で `design.md` / `impl.md` を更新した場合の `spec-design.html` 同期を追記 |
| | `dev-workflow/references/steps/finish.md` | 先頭 H1 と見出し `8. コミット` / `9. 動作確認` / `10. PR`。PR 本文リンクに `spec-design.html`(あれば)を追加 |
| `task-docs` (2) | `task-docs/SKILL.md` | description・実行手順に `spec-design.html` 追加 |
| | `task-docs/references/rules.md` | `[docs-layout]`・`[docs-roles]`・`design.md` 状態・`[docs-secrets]`・`[docs-ac]`・`[docs-review-triggers]`・編集/再開節更新。`[docs-spec-html]` と `[docs-spec-html-review-points]` を新設 |
| `code-review` (2) | `code-review/SKILL.md` | SKIP 欄のタスク文書列挙および「実行手順」2 に `spec-design.html`(あれば)を追加 |
| | `code-review/references/rules.md` | 位置づけの author 記述（L6）と `[review-inputs]` に `spec-design.html`(あれば)を追記。`[review-points]` 観点 2（`impl.md との整合`）に差分に `spec-design.html` がある場合の乖離・`acceptance.md` 混入・秘匿値露出確認を追記（観点 1 見出しは既存維持） |
| `commit-workflow` (1) | `commit-workflow/references/rules.md` | 「コミットのタイミングと承認」を `[dev-step-spec-html]` 基準に更新 |
| `agents/` (3) | `agents/doc-reviewer.md` | description・`最初に読むもの`・`観点` に `spec-design.html` と `[docs-spec-html-review-points]` を追記 |
| | `agents/code-reviewer.md` | `最初に読むもの` 2 に `spec-design.html`(あれば)を追記 |
| | `agents/implementer.md` | `やらないこと` に `design.md`・`spec-design.html` も書き換えない旨を明記 |
| `scripts/` (1) | `scripts/sandbox.sh` | `is_forbidden_path()` と `cmd_prepare()` の `git archive` 除外（およびコメント）に `spec-design.html` を追加 |
| `hooks/` (1) | `hooks/acceptance-guard.sh` | `mentions_acceptance()`・`subtree_has_acceptance()`・コメント・`deny()` に `spec-design.html` を追加（`design.md` / `impl.md` の読取は許可のまま） |
| `agent-collab` (3) | `agent-collab/references/dev-workflow-collab.md` | 1（クロスドキュメントレビュー）の対象文書・見るべき節（`[docs-spec-html]`・`[docs-spec-html-review-points]`）に `spec-design.html` を追加、2（クロスコードレビュー）に `spec-design.html`(あれば)を追加、3（クロス実装）のプロンプト 1（非閲覧）・戻し方・改変禁止リスト（L65）・実行完了後確認（L88）に `spec-design.html` を追加 |
| | `agent-collab/scripts/peer.sh` | `--hide-acceptance` の制約ヘッダーとヘルプ文に `spec-design.html` を追加 |
| | `agent-collab/references/handoff.md` | 引き継ぎ元・再開時の文書列挙（L38 等）に `spec-design.html` を追加し、到達段階例（L18: `0. 開始` / `1. 方針(設計)` / `2. 仕様・設計レビュー(HTML)` / `5. 実装` / `6. 検証` / `7. レビュー`、L30: `段階 6 検証待ち`）を新番号へ更新 |
| `README` / `USAGE` (4) | `README.md` | Available Skills 表の `dev-workflow`・`task-docs` 説明に `spec-design.html`（ガードレール・非公開）を反映 |
| | `README.ja.md` | スキル一覧表の `dev-workflow`・`task-docs` 説明に `spec-design.html`（ガードレール・非公開）を反映 |
| | `USAGE.md` | Skills/Subagents・Architecture 図・Four Routes 表・Normal-Flow Session（0〜10 + 6a）・`CLAUDE.md` 例・隔離記述を更新 |
| | `USAGE.ja.md` | スキル/サブエージェント・全体像図・4 ルート表・通常フローの流れ（0〜10 + 6a）・`CLAUDE.md` 例・隔離記述を更新 |

※ 合計: 11 + 2 + 2 + 1 + 3 + 1 + 1 + 3 + 4 = **28 ファイル**（タスク文書 3 ファイルを除く）。

## 技術的判断

1. **既存見出し ID の維持と新規 3 ID の最小追加**
   - 既存 ID（`dev-step-start`, `dev-step-plan`, `dev-step-ac-doc`, `dev-step-ac-test`, `dev-step-implement`, `dev-step-verify`, `dev-step-adr`, `dev-step-review`, `dev-step-commit`, `dev-step-manual-check`, `dev-step-pr`, `docs-ac` 等）はすべて維持する。
   - 理由: `CLAUDE.md`・`AGENTS.md`・`agents/*`・`hooks/*`・導入先プロジェクトからの参照を壊さないため。`[dev-step-plan]` は「方針(設計)」のまま段階番号のみ 3 → 1 へ移る。
   - 新規 ID は `[dev-step-spec-html]`・`[docs-spec-html]`・`[docs-spec-html-review-points]` の 3 つだけとし、`acceptance` の語を含めない（`acceptance-guard.sh` 対策）。

2. **コミット段階の再整理**
   - 従来は `[dev-step-ac-test]` で `design.md`・`acceptance.md`・受け入れテスト、`[dev-step-plan]` で `impl.md` をコミットしていた。
   - 新フローでは `[dev-step-spec-html]` の承認時に `design.md`・`impl.md`・`spec-design.html` をまとめてコミットし、`[dev-step-ac-test]` で `acceptance.md`・受け入れテスト（およびその後の同期差分があれば含めて）をコミットする。
   - 運用ルートで `spec-design.html` を作らない場合は、1 のレビュー反映後に `design.md` と `impl.md` をコミットする。

3. **正本リポジトリ（`~/skills`）での一元更新と `naniyaru` 非干渉**
   - `naniyaru` の `.claude/skills/{dev-workflow,task-docs,code-review,commit-workflow}` は未追跡で `~/skills` と完全一致しているため、正本リポジトリ `~/skills` の worktree で一括更新する（`agents/`・`scripts/sandbox.sh`・`agent-collab`・`README*`・`USAGE*` も整合できる）。
   - `naniyaru` へのコピー反映は他 AI 作業中のため本タスクのスコープ外とし、完了後にコピーコマンドをユーザーへ案内する。

4. **旧段階番号の整合方針**
   - `prepare.md` 等の見出し番号が変わるため、`dev-workflow`・`task-docs`・`code-review`・`commit-workflow`・`agents/`・`agent-collab`・`USAGE*` 内で旧番号（`1. 受け入れ`〜`9. PR`・`5a.`・`3. 方針`・`(1)`/`(2)`/`(8)` 等）を参照する箇所を漏れなく新番号（`0`〜`10`、`6a`）へ揃える。

## 検証方法

1. **リポジトリ静的検証**: `bash scripts/lint.sh`（見出し ID 整合・スキル構造/README・`bash -n`/`shellcheck`・`py_compile`/`ruff`・`actionlint`）。未導入ツールがある場合は個別オプション（`--heading-only` / `--skills-only` / `--shell-only` 等）の結果を記録する。
2. **参照置き換え漏れチェック**: `[dev-heading-ids]` の正規表現で `git grep -n -E "(dev-workflow|task-docs|code-review|commit-workflow|rules\.md|SKILL\.md|steps/|routes/)[^。]*の「"` を実行し、ファイルの地図・スキル名だけの参照を除きヒット 0 件を確認する。
3. **旧段階番号・旧承認フロー記述の残留チェック**:
   `git grep -n -E "受け入れ要件の承認|承認待ち|承認済み|5a\.|3\. 方針|1\. 受け入れ|2\. 受け入れ|4\. 実装|5\. 検証|6\. レビュー|7\. コミット|8\. 動作確認|9\. PR|受け入れ要件\(1\)|受け入れテスト\(2\)|動作確認\(8\)|段階 5|4〜6" -- dev-workflow task-docs code-review commit-workflow agents agent-collab USAGE.md USAGE.ja.md`
   で確認する（`承認待ち|承認済み` は新フローでも `design.md` / `spec-design.html` の状態表記として正規使用するため、目視で `acceptance.md` 文脈でないことを確認する）。
4. **`spec-design.html` の静的チェック**: 外部 CDN 参照（`http://` / `https://` の script / link / `@import`）が 0 件であること、`acceptance.md` の Given/When/Then 詳細・テストコード実装・秘匿値実値が混入していないことを確認する。
5. **`hooks/acceptance-guard.sh` スモークテスト**: Claude Code 形式・Antigravity 形式の両方で `spec-design.html` の `Read` / `read_file` / `Grep` / `Bash` が deny され、`design.md` / `impl.md` / `git diff -- src/` が allow されることを確認する。
6. **`agent-collab/scripts/peer.sh --dry-run`**: `--hide-acceptance` 付きでエラーなく動くことを確認する。
7. **単体・受け入れテスト**: 本リポジトリはスキル・hook・スクリプト集でアプリのテスト基盤を持たないため、上記 1〜6 で代替する。
8. **ADR 確認**: `~/skills` は `docs/adr/` 運用を採用しておらず、開発フロー規約の変更のみのため新規 ADR は不要。

## レビュー指摘と対応

### 事前レビュー（仮 worktree `naniyaru-html-spec-review` 時の `doc-reviewer`、2026-12-29）

正本 `~/skills` worktree へ移設する前の仮タスク文書に対して受領した指摘 12 件を、今回の移設版へ反映済み:

| # | 区分 | 反映内容 | 状態 |
|---|---|---|---|
| 1 | 履歴不整合 | `impl.md` 実装状況の `dev-workflow` ファイル数を `7` → `11` に修正 | 対応済み |
| 2 | 履歴不整合 | `impl.md` 構成見出しのスキルファイル総数を正確に修正（正本移設後は計 26 ファイル） | 対応済み |
| 3 | 仕様乖離 | 正本 `~/skills` に `scripts/sandbox.sh` 本体が存在するため、`sandbox.sh` 本体と `implement.md` 双方を更新対象として明記 | 対応済み |
| 4 | 仕様乖離 | `spec-design.html` 3 章の ADR ID 範囲表記を削除（`~/skills` は `docs/adr/` 非採用のため対象外と明記） | 対応済み |
| 5 | 網羅漏れ | `spec-design.html` に `D1`〜`D8` 全表・F3/F7・承認状態書式と同期/PR・関連コンポーネント変更・HTML 規約・新規 3 文書表・技術的判断・検証方法を追加 | 対応済み |
| 6 | 記述漏れ | `code-review/SKILL.md` の変更内容に「SKIP 欄」と「実行手順 2」の両方を明記 | 対応済み |
| 7 | 網羅漏れ | `spec-design.html` 6 章の出典マッピングを F/NF・D・図表・設計節の粒度に細分化 | 対応済み |
| 8 | 仕様乖離 | `design.md` 冒頭に `D1`〜`D4`・`D8` 合意済みによる `承認済み(2026-12-29)` の根拠注記を追加し、3 文書間の整合を明示 | 対応済み |
| 9 | 仕様乖離 | 図 1 の変更前見出しを「確認文書が分散（承認は 1 のみ）」に修正、変更後 2 ノードを `doc-rev →` / `★ユーザー承認` の流れが明確な表記へ修正 | 対応済み |
| 10 | 記述漏れ | 図 2 の `正` → `implementer` を下向き矢印（`読取`）に統一し、改変不可パス表記を正確化 | 対応済み |
| 11 | 記述漏れ | `prepare.md` の `0. 開始` 再開時確認への `spec-design.html`(あれば)追加を明記。`agents/` 全体を対象として統一 | 対応済み |
| 12 | 記述漏れ | 図 1 の `[dev-loop-limit]` 出典と 4 の `commit` 補足、`#summary` の見出し番号 `1.`、検証方法 3 の旧番号 grep パターン強化を反映 | 対応済み |

### レビュー第 1 回(2026-12-29、ドキュメント: 正本 `~/skills` worktree 初版)

`doc-reviewer` による指摘 15 件をすべて反映済み:

| # | 区分 | 反映内容 | 状態 |
|---|---|---|---|
| 1 | 記述漏れ | `impl.md` の `review.md` 行に `渡すもの` への `spec-design.html`(あれば)追加を明記 | 対応済み |
| 2 | 記述漏れ | `impl.md` の `dev-workflow-collab.md` 行に 1 の対象文書/節（`[docs-spec-html]`・`[docs-spec-html-review-points]`）と 3 の L65/L88 双方への追加を明記 | 対応済み |
| 3 | 仕様乖離 | `design.md` NF2 の「の双方で」を「のすべてで」に修正 | 対応済み |
| 4 | 仕様乖離 | `impl.md` の `code-review/references/rules.md` 行で追記先を観点 2 に確定し、L6・L22 の扱いを明記 | 対応済み |
| 5 | 履歴不整合 | 図 1 の変更後 2 ノードを `doc-rev → ★ユーザー承認`（`修正は正から再生成` を副記せず明確化）へ統一し、事前レビュー #9 記録と整合 | 対応済み |
| 6 | 網羅漏れ | `spec-design.html` 5.4 の検証方法を 1〜6 全件に拡充し、6 章出典マッピングと一致 | 対応済み |
| 7 | 網羅漏れ | `spec-design.html` 4.3 `commit-workflow` に「軽量ルートと運用ルートの小さな修正はコミットの段階」を追記 | 対応済み |
| 8 | 記述漏れ | `spec-design.html` 4.2 に運用ルート（`[dev-route-ops]`）の段階順テキスト図を追加 | 対応済み |
| 9 | 記述漏れ | `spec-design.html` 1 章の承認状態根拠に `D5`〜`D7` の確定根拠を追記、6 章 1 行目に `冒頭注記` を追加 | 対応済み |
| 10 | 仕様乖離 | `design.md` 仕様 4 および `spec-design.html` 4.4 の必須セクション 2 に「確定済みの決定事項 `D<番号>` の一覧」を明記 | 対応済み |
| 11 | 記述漏れ | `impl.md` の `handoff.md`（L18/L30/L38）・`steps/*.md`（先頭 H1）・`common.md`（L16/L59）の更新内容を明記 | 対応済み |
| 12 | 記述漏れ | 図 2 の `implementer` 禁止表記を 2 行に折り返し、`正` → `隔離領域` の矢印始点を `design.md` 寄り（`y=78`）に移動 | 対応済み |
| 13 | 網羅漏れ | 図 2 の矢印ラベルを「メインが統合生成・同期」に変更、4.2 表の F7 行にレビュー観点を追記 | 対応済み |
| 14 | 仕様乖離 | `spec-design.html` バッジを `承認済み(2026-12-29)`（スペースなし）に統一、`D1`〜`D4`・`D8` を `<code>` 装飾、図 1 の 4 ノードを `acceptance.md` / `+ テスト commit` に修正 | 対応済み |
| 15 | 記述漏れ | `impl.md` 検証方法 3 の grep に `段階 5|4〜6` を追加し、`承認待ち|承認済み` の目視確認前提を明記 | 対応済み |

### レビュー第 1 回(2027-01-01、コード: `code-reviewer`)

仕様への疑問 1 件・指摘 8 件をすべて反映済み:

- **仕様への疑問:** `spec-design.html` の承認状態表示（`承認待ち` → `承認済み(YYYY-MM-DD)`）だけの同期に `doc-reviewer` 再レビューが必要か
  - **対応:** `[docs-review-triggers]` の既存原則（方針を動かさない表記修正は不要）に揃え、状態表示のみの同期は「不要」と `task-docs/references/rules.md` に明記（ユーザーへ最終報告でも共有）

| # | 観点 | 該当箇所 | 対応 | 状態 |
|---|---|---|---|---|
| 1 | 2. impl.md との整合 | `docs/html-spec-review/impl.md` 実装状況 | 実態（全 26 ファイル編集済み・検証通過・レビュー対応済み）へ更新 | 対応済み |
| 2 | 4. デグレ影響 | `dev-workflow/references/common.md:64` | `「4 に戻す」` を `「5 に戻す」` に更新 | 対応済み |
| 3 | 1. 外部仕様遵守 / 2 | `design.md`・`spec-design.html`・`rules.md` | 必須セクション 5 に「検証方法」を含める形で 3 ファイルを統一 | 対応済み |
| 4 | 3. バグ・エッジケース / 1 | `task-docs/references/rules.md` `[docs-review-triggers]` | `design.md` 変更直後の行に `spec-design.html` を追加し `[docs-spec-html-review-points]` を明記 | 対応済み |
| 5 | 2. impl.md との整合 | `docs/html-spec-review/spec-design.html` 5.3 表 | `common.md` / `prepare.md` / `review.md` / `code-review/references/rules.md` / `dev-workflow-collab.md` の記述粒度を `impl.md` に合わせて補記 | 対応済み |
| 6 | 5. 保守性・可読性（図解） | `docs/html-spec-review/spec-design.html` 図 1 | `4. 受け入れ` ノード 3 行目を `AC+テスト提出`（`9.2px`）に調整して枠内に余裕を持たせた | 対応済み |
| 7 | 5. 保守性・可読性（図解） | `docs/html-spec-review/spec-design.html` 図 2 | `implementer` 箱の 2 行目に `読取:`、3 行目に `改変不可:` を付与して判別しやすく整理 | 対応済み |
| 8 | 1. 外部仕様遵守 | `dev-workflow/references/steps/prepare.md` | `0. 開始` に「冒頭に `- 状態: 承認待ち` を置く(書式は task-docs)」を追記 | 対応済み |

- lint 化の候補: なし

### レビュー第 2 回(2027-01-01、コード: `code-reviewer` — ガードレール・隔離強化差分)

仕様への疑問 1 件・指摘 14 件をすべて反映済み:

- **仕様への疑問:** `hooks/acceptance-guard.sh` と `scripts/sandbox.sh` の `spec-design.html` マッチ規則の統一先
  - **対応:** 安全側の **場所不問・接尾辞一致（`*spec-design.html`）** に 4 箇所とも統一（`v2-spec-design.html` や `docs/` 外の同名ファイルも一貫して除外・ブロック・collect 拒否）

| # | 観点 | 該当箇所 | 対応 | 状態 |
|---|---|---|---|---|
| 1 | 3. バグ・エッジケース | `acceptance-guard.sh` / `sandbox.sh` | 4 箇所とも場所不問の接尾辞一致 `*spec-design.html` に統一 | 対応済み |
| 2 | 2. impl.md との整合 | `spec-design.html` 2 節 callout | `D1`〜`D8` → `D1`〜`D9` に更新 | 対応済み |
| 3 | 2. impl.md との整合 | `spec-design.html` 4.5 NF2 | `acceptance-guard.sh`・`sandbox.sh`・`peer.sh` 等で閲覧・検索・改変禁止へ更新 | 対応済み |
| 4 | 2. impl.md との整合 | `spec-design.html` 5.3 表 | `implementer.md`（非閲覧・非改変）と `README*`/`USAGE*` の記述粒度を `impl.md` に同期 | 対応済み |
| 5 | 2. impl.md との整合 | `spec-design.html` 7 節 4.3 行 | 出典列に `F8`・`NF2`・`D9` を追加 | 対応済み |
| 6 | 2. impl.md との整合 | `spec-design.html` 6 節 `sandbox.sh`・`peer.sh` 行 | 手段に「コード確認」を明記し、観測観点・限界を実検証と整合 | 対応済み |
| 7 | 2. impl.md との整合 | `impl.md` 実装状況表 | `D9`・28 ファイル・スモークテスト・第 2 回レビュー実績へ更新 | 対応済み |
| 8 | 1. 外部仕様遵守 | `design.md` 仕様 6・未決事項 | `hooks/acceptance-guard.sh`・`cmd_prepare()`・`peer.sh`・`implementer.md` 非閲覧および `D9` を反映 | 対応済み |
| 9 | 1. 外部仕様遵守 | `task-docs/references/rules.md` L47・L105 | `acceptance.md` 編集者列にガードレール観点、隔離括弧書きに `peer.sh` と `agents/implementer.md` を追記 | 対応済み |
| 10 | 1. 外部仕様遵守 | `dev-workflow/references/steps/implement.md` L24 | Antigravity 起動手順に `spec-design.html` の非閲覧明示を追加 | 対応済み |
| 11 | 1. 外部仕様遵守 | `agent-collab/references/dev-workflow-collab.md` L83・L93 | `peer.sh` 説明と戻し方本文に `spec-design.html` を追記 | 対応済み |
| 12 | 5. 保守性・可読性 | `hooks/acceptance-guard.sh` `deny()` 呼び出し | 理由文を `非公開ファイル(受け入れ要件・受け入れテスト・spec-design.html)` に統一 | 対応済み |
| 13 | 3. バグ・エッジケース | `hooks/acceptance-guard.sh` 限界コメント | パス以外の文字列一致 `spec-design.html` も止める既知トレードオフを明記 | 対応済み |
| 14 | 5. 保守性・可読性 | `spec-design.html` 図 2 | 上側破線（`implementer → spec-design.html`）付近にも `読取禁止` ラベルを追加 | 対応済み |

- lint 化の候補: なし（参考: `sandbox.sh` の `cmd_prepare()` 除外・`is_forbidden_path()` と `acceptance-guard.sh` のスモークテストは将来 `scripts/lint.sh` へ組み込む余地あり）
