# 段階: 0. 開始 〜 4. 受け入れテスト

## 0. 開始 [dev-step-start]

- [docs-layout] に従って文書のディレクトリを作る
- design.md をユーザーと作る。**外から見た契約(API スキーマ、画面の操作、CLI の入出力など)をここで決め、冒頭に `- 状態: 承認待ち` を置く(書式は task-docs)**
- 既存タスクの再開なら、design.md / spec-design.html(あれば)/ acceptance.md(あれば)/ impl.md を読んでから入る
- プロジェクトで ADR 運用(`docs/adr/active/README.md`)を採用している場合は、索引から関連する ADR を読んで今の仕様を確かめる。前のタスクからの申し送りがある場合は、開いている issue(`gh issue list`)から関係するものを確かめる。design.md の前提には、関連する決定を ADR の ID で、申し送りを issue の番号で書く([docs-adr]・[docs-handoff])

## 1. 方針(設計) [dev-step-plan]

- メインが impl.md を書く(構成・データ/状態設計・処理フロー・技術的判断・実装状況)
- doc-reviewer にレビューさせる(毎回新しく起動する。観点: design.md ↔ impl.md)。レビューの指摘を反映する
- 運用ルートで spec-design.html を作らない場合は、ここで design.md と impl.md をコミットする

## 2. 仕様・設計レビュー(HTML) [dev-step-spec-html]

通常ルートでは必須、運用ルートでは任意(仕様・設計や図解が要るタスクで作成する。迷ったら作る)。

- メインが design.md と impl.md(および関連する active の ADR)を統合し、ユーザー確認用の `spec-design.html` を作る(構成・図解・網羅基準は [docs-spec-html])
- **絶対に ADR となる決定(新規・置き換え・廃止・影響追記)と ADR にならない仕様・設計に加え、受け入れテストで確認する観点(ガードレール: 対象・確認区分 ①/②/③・ADR との対応・カバー限界。運用ルートは代替検証手段)もすべて載せる。** `acceptance.md` の Given/When/Then 詳細・テストコード実装・秘匿値実値は入れない。`spec-design.html` は受け入れテストの観点を含むため実装エージェントには非公開とする
- ユーザーに見せる前に doc-reviewer にレビューさせる(毎回新しく起動する。観点: [docs-spec-html-review-points])。指摘を反映する
- ユーザーに `spec-design.html` を提示して確認・承認をもらう。修正のフィードバックがあれば、正である design.md / impl.md を先に更新し、`spec-design.html` を再生成・再レビューして再提示する
- **ユーザーが承認するまで次(通常ルートは 3、運用ルートは実装)に進まない**
- 承認を受けたら、design.md の冒頭を `- 状態: 承認済み(YYYY-MM-DD)` に更新し、`spec-design.html` の状態表示も同期したうえで、design.md・impl.md・spec-design.html をコミットする

## 3. 受け入れ要件 [dev-step-ac-doc]

- メインが承認済みの design.md と spec-design.html のガードレール観点から acceptance.md を起案する(書式は task-docs)
- 各要件に確認方法 ①自動テスト ②Claude がローカル環境で確認 ③ユーザーの手動確認 を付ける
- doc-reviewer にレビューさせる(毎回新しく起動する。観点: design.md の要件と spec-design.html で承認されたガードレール観点を漏れなく網羅しているか、確認区分 ① が無断で ②/③ に格下げされていないか、観測可能か、振り分けが妥当か)
- ユーザー承認ゲートは設けない(仕様・設計・ガードレールは 2 の HTML で承認済み)。doc-reviewer の指摘を解消したら 4 に進む

## 4. 受け入れテスト [dev-step-ac-test]

- メインが ① の要件をテストにする。対象は外から観測できる振る舞いだけ(API の入出力、画面の操作、CLI の出力など)。内部構造に依存させない
- 置き場所はパスに `acceptance` を含める(VM の作業場所からの除外と、acceptance ガードの判定に使う)
- 全件が red になることを確認し、**実装の前にコミットする**(テストを変えずに通したことを、後から差分で確かめられるようにする)。このコミットに acceptance.md(および 2 の後に更新があれば design.md / impl.md / spec-design.html)も含める。実装を通すために受け入れテストを変えない。例外は、テストの誤りの修正([dev-step-implement] の「実装エージェントがテスト・仕様の誤りを指摘してきたら」)と、ADR 採用時の [dev-step-adr] での ADR の ID の追加
