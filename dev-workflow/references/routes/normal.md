# ルート: 通常のフロー [dev-route-normal]

**対象:** 新しく始めるタスクのうち、運用ルートに当たらないもの。既存タスクの中で仕様の変更を伴い、アプリのコード・振る舞いにも触れる修正と、他のルートから戻したタスクもここで扱う(判断の基準と例は [dev-route-criteria] と [dev-procedure])。

## 読むファイル

| 段階 | ID | ファイル |
|---|---|---|
| 0. 開始 / 1. 受け入れ要件 / 2. 受け入れテスト / 3. 方針 | `dev-step-start` / `dev-step-ac-doc` / `dev-step-ac-test` / `dev-step-plan` | `steps/prepare.md` |
| 4. 実装 / 実装エージェントへの戻し方 | `dev-step-implement` / `dev-step-return` | `steps/implement.md` |
| 5. 検証 / 5a. ADR(任意) | `dev-step-verify` / `dev-step-adr` | `steps/verify.md` |
| 6. レビュー | `dev-step-review` | `steps/review.md` |
| 7. コミット / 8. 動作確認 / 9. PR | `dev-step-commit` / `dev-step-manual-check` / `dev-step-pr` | `steps/finish.md` |

## フロー

```
0. 開始 → 1. 受け入れ要件 → 2. 受け入れテスト → 3. 方針 → 4. 実装 → 5. 検証 → 5a. ADR(任意) → 6. レビュー
→ 7. コミット → 8. 動作確認 → 9. PR
```

4〜6 は、指摘や未達があれば 4 に戻る。
