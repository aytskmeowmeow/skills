# ルート: 軽量ルート [dev-route-light]

**対象:** 仕様の変更を伴わず、アプリのコード・振る舞いに触れる小さな修正(判断の基準と例は [dev-route-criteria])。PR レビュー対応、動作確認後の小さな修正など。アプリのコード・振る舞いに触れない小さな修正は、タスクの種類を問わず [dev-route-ops-small] で扱う。

## 読むファイル

| 段階 | ID | ファイル |
|---|---|---|
| バグ修正の再現(バグ修正のとき) | `dev-step-repro` | `steps/verify.md` |
| 4. 実装 / 実装エージェントへの戻し方 | `dev-step-implement` / `dev-step-return` | `steps/implement.md` |
| 5. 検証 | `dev-step-verify` | `steps/verify.md` |
| 6. レビュー | `dev-step-review` | `steps/review.md` |
| 7. コミット / 8. 動作確認(③ に関わるときだけ) | `dev-step-commit` / `dev-step-manual-check` | `steps/finish.md` |

## フロー

```
メインが軽量ルートに乗せると判断し、impl.md に 1 行残す
→ バグ修正なら、再現の手順を impl.md に書き、失敗を確かめる([dev-step-repro])
→ 4. 実装(implementer。隔離を保つため、メインは書かない)
→ 5. 検証(バグ修正なら、同じ再現の手順も流す)
→ 6. レビュー(code-reviewer)
→ 7. コミット
→ push(PR レビュー対応のように既存の PR がある場合。push 確認 hook でユーザーが承認する)
```

- 省くのは、ドキュメントレビュー
- ③ の動作確認は、修正が ③ の要件に関わる場合だけ依頼する
- 仕様に触れると分かった時点で、[dev-route-normal] に戻す
