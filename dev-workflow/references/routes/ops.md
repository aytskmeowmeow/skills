# ルート: 運用ルート [dev-route-ops]

**対象:** 新しく始めるタスクのうち、スキル・hook・設定・ドキュメントの変更で、アプリのコード・振る舞いに触れないもの(既存タスクの中で出た小さな修正は、[dev-route-light] か [dev-route-ops-small] で扱う)。既存の運用ルートのタスクの中で仕様の変更を伴い、アプリのコード・振る舞いに触れない修正もここで扱う。判断の基準と例は [dev-route-criteria] と [dev-procedure]。

## 読むファイル

| 段階 | ID | ファイル |
|---|---|---|
| 0. 開始 / 1. 方針(設計) / 2. 仕様・設計レビュー(HTML・任意) | `dev-step-start` / `dev-step-plan` / `dev-step-spec-html` | `steps/prepare.md` |
| 検証(6. 検証の 1 を使う場合) | `dev-step-verify` | `steps/verify.md` |
| 6a. ADR(任意) | `dev-step-adr` | `steps/verify.md` |
| 7. レビュー | `dev-step-review` | `steps/review.md` |
| 8. コミット / 10. PR | `dev-step-commit` / `dev-step-pr` | `steps/finish.md` |

## フロー [dev-route-ops-flow]

```
0. 開始(design.md。issue にしないタスクは docs/<slug>/)
→ 1. 方針(設計: impl.md。doc-reviewer のレビューあり)
→ (任意) 2. 仕様・設計レビュー(HTML: spec-design.html。仕様・設計や図解が要るタスク。迷ったら作る。doc-reviewer のレビュー → ユーザー承認)
→ design.md・impl.md(・spec-design.html)をコミットする
→ メインが直接実装する
→ 検証(hook ならテストケースを流す、など対象に合わせて。方法を impl.md に残す)
→ 6a. ADR(任意: プロジェクトで ADR 運用を採用している場合)
→ 7. レビュー(code-reviewer)
→ 8. コミット → 10. PR
```

- 省くのは、受け入れ要件(3)・受け入れテスト(4)・動作確認(9)。隠す受け入れ要件が無いので、実装は委譲しない
- `spec-design.html` を作らない場合は、1 のレビュー反映後に `design.md` と `impl.md` をコミットする
- ユーザーの環境でしか確かめられない確認(グローバル設定の変更など)が要るときは、impl.md の検証方法に「ユーザーに確認を依頼」と書き、コミット後に依頼する
- 完了条件は design.md の要件・決定事項。code-reviewer にも acceptance.md が無いことを伝え、design.md と照合させる
- 検証: リポジトリの設定・ツール設定(型設定・lint 設定・package.json の scripts など)かテストコードに触れる場合は、[dev-step-verify] の 1(プロジェクトの lint / 型チェック)とビルドも実行する。テスト基盤があるリポジトリでは、触れた範囲によらず単体テストと受け入れテストも毎回実行する
- メインが author になるので、コードレビューは必ず code-reviewer に渡す(セルフレビューで代えない)
- 検証の未達・レビューの指摘で戻るときは、メインが直接直す。[dev-step-return] の言い換えは要らない。[dev-progress] の「lint / テスト / ② の結果」は、impl.md に残した検証方法の結果に置き換える(レビュー指摘の件数はそのまま報告する)
- アプリのコード・振る舞いに触れる([dev-route-criteria] で「通常のフロー」に当たる)と分かった時点で、[dev-route-normal](小さな修正なら [dev-route-light])に戻す
