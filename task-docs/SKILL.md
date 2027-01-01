---
name: task-docs
description: |
  タスクの開発コンテキストを design.md(仕様・要件)/ impl.md(実装方針・設計と現在地)/ spec-design.html(ユーザー確認・承認用の仕様・設計・ガードレール統合 HTML)/ acceptance.md(受け入れ要件)で管理し、必要に応じてタスクで決まった仕様を ADR(`docs/adr/`)に残す規約。各文書の書式・編集者・読める人、秘匿値の扱い、ドキュメントレビューを走らせる契機、決定事項の転記手順、ADR(任意)の書き方・無効にするときの手順を定める。フローの手順そのものは dev-workflow が持つ。

  TRIGGER: タスク開始時の文書作成・確認、仕様・要件の議論や決定が発生したとき、「design.md に書いた」「spec-design.html 確認して」「acceptance.md 確認して」「impl.md 更新して」など文書を起点とした指示、セッション再開時。design.md / impl.md / spec-design.html / acceptance.md / ADR が会話に出たら必ずこのスキルに従う。ADR を書く・無効にするとき。

  SKIP: 開発タスクと無関係な操作(一般的な質問応答、リポジトリ運用コマンドの実行のみ)。
---

# タスク文書(design.md / impl.md / spec-design.html / acceptance.md)と ADR

## 目的

仕様・設計・受け入れ要件を文書ごとに分けて常に最新化し、セッション再開とサブエージェントへの受け渡しをファイルだけで完結させる。ユーザー確認・承認用の統合ビューとして `spec-design.html` を用意し、1 箇所で仕様・設計・ADR 影響・ガードレール(受け入れテストの確認観点)を把握できるようにする。ADR 運用を採用するプロジェクトでは、タスクで決まった仕様を ADR に残し、タスクの文書を読まなくてもプロジェクトの今の仕様が分かるようにする。

## 参照

- ルール本体は `references/rules.md`。文書を書く・読む前に必ず読むこと。

## 実行手順

1. `references/rules.md` を読む
2. 該当タスクの文書を読む(無ければ [docs-layout] に従って作る)
3. rules.md の書式・編集者・読める人・秘匿値の扱い([docs-secrets])に従って書く。`spec-design.html` は [docs-spec-html] に従って生成・同期し、acceptance.md の Given/When/Then 詳細・テストコード実装・秘匿値実値は含めない。`spec-design.html` と acceptance.md は実装エージェントに渡さない
4. 書いた内容が [docs-review-triggers] に当たれば、doc-reviewer にレビューさせる
5. 仕様の空白に気づいたら、決めずに design.md の未決事項に書く
6. プロジェクトで ADR 運用を採用している場合は、タスクの最後([dev-step-adr])に [docs-adr] に従って ADR を書く・無効にする
