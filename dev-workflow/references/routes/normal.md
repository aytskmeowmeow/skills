# ルート: 通常のフロー [dev-route-normal]

**対象:** 新しく始めるタスクのうち、運用ルートに当たらないもの。既存タスクの中で仕様の変更を伴い、アプリのコード・振る舞いにも触れる修正と、他のルートから戻したタスクもここで扱う(判断の基準と例は [dev-route-criteria] と [dev-procedure])。

## 読むファイル

| 段階 | ID | ファイル |
|---|---|---|
| 0. 開始 / 1. 方針(設計) / 2. 仕様・設計レビュー(HTML) / 3. 受け入れ要件 / 4. 受け入れテスト | `dev-step-start` / `dev-step-plan` / `dev-step-spec-html` / `dev-step-ac-doc` / `dev-step-ac-test` | `steps/prepare.md` |
| 5. 実装 / 実装エージェントへの戻し方 | `dev-step-implement` / `dev-step-return` | `steps/implement.md` |
| 6. 検証 / 6a. ADR(任意) | `dev-step-verify` / `dev-step-adr` | `steps/verify.md` |
| 7. レビュー | `dev-step-review` | `steps/review.md` |
| 8. コミット / 9. 動作確認 / 10. PR | `dev-step-commit` / `dev-step-manual-check` / `dev-step-pr` | `steps/finish.md` |

## フロー

```
0. 開始 → 1. 方針(設計) → 2. 仕様・設計レビュー(HTML) → 3. 受け入れ要件 → 4. 受け入れテスト
→ 5. 実装 → 6. 検証 → 6a. ADR(任意) → 7. レビュー → 8. コミット → 9. 動作確認 → 10. PR
```

5〜7 は、指摘や未達があれば 5 に戻る。
