# コードレビュー観点 — ルール本体

## 位置づけ

- [dev-step-review]・[dev-route-light]・[dev-route-ops]・[dev-route-ops-small] で、`code-reviewer`(サブエージェント 1 体)がこのチェックリストを使う
- レビュアーはコードの author ではない(実装は implementer、運用ルートとその小さな修正ではメイン)。メインも acceptance.md・impl.md・spec-design.html(あれば)の author なので、レビューは別エージェントが行う
- レビュアーは acceptance.md を読んでよい。受け入れ要件の抜けに気づくため。指摘は、メインが言い換えてから実装エージェントに渡す
- 対象は working diff(コミット範囲を含む)。GitHub PR のレビューは公式 code-review プラグインを使う

## 読むもの [review-inputs]

1. design.md(仕様・決定事項)
2. spec-design.html(あれば。ユーザー確認・承認用の仕様・設計統合ビュー)
3. acceptance.md(あれば。受け入れ要件)
4. impl.md(構成・技術的判断・実装状況)
5. 差分(`git diff <ベース>`)と、変更されたファイルの周辺
6. プロジェクトで ADR 運用を採用している場合: `docs/adr/active/README.md`(有効な ADR の索引)と、差分に関係する ADR

## 6 つの観点 [review-points]

すべての観点を順に見る。どれかを飛ばさない。

### 1. 外部仕様遵守(design.md / acceptance.md)

外から観測できる振る舞いが仕様どおりか。

- design.md の要件・acceptance.md の AC のうち、実装されていない / 過剰に実装されたもの
- API の入出力・エラー時のレスポンスが design.md(API スキーマ等)と違う
- UI の状態遷移・表示条件が design.md と違う
- design.md に書かれていない領域の判断が必要なもの → 指摘ではなく「仕様への疑問」に出す
- acceptance.md の無いタスク(運用ルートのタスク)では、design.md の要件・決定事項を完了条件として照合する
- ADR 運用を採用している場合(`docs/adr/active/` がある場合):
  - active の ADR に反する変更。ただし今のタスクの design.md がその ADR を覆す決定をしていれば、design.md に従う(その場合は、古い ADR が archive に移され、置き換えなら新しい ADR が足されているかを見る)
  - 差分に ADR があれば、その決定・理由が design.md の決定事項と一致しているか(足りない・足しすぎ・取り違え)、[docs-adr] の書き方に沿っているか(design.md を読まなくても分かるか、出典の D に無い事実・識別子を決定・理由に書いていないか、テスト欄の書き方、索引との一致)。[dev-step-adr] で受け入れテストに ID を足していれば、受け入れテストのコミットからの差分が ID の追加と、[dev-step-implement] で直したテストの誤りの修正だけか

### 2. impl.md との整合

- impl.md の構成・モジュール分割と実物のずれ
- impl.md の技術的判断と実装の食い違い
- impl.md の実装状況と実物の食い違い
- 差分に `spec-design.html` がある場合、`design.md` / `impl.md` との重大な乖離、ガードレール観点と `acceptance.md` / 受け入れテストの食い違い、`acceptance.md` の Given/When/Then 詳細やテストコード実装の混入、秘匿値の実値露出がないか

### 3. バグ・エッジケース(差分内)

- null / undefined / 空配列 / 0 / 境界値・オフバイワン
- 例外・エラー時の分岐漏れ
- 並行性・順序依存(差分から判断できる範囲)
- ガード節・早期 return の抜け

### 4. デグレ影響(差分の外)

- 変更したシグネチャ・エクスポート・ファイル配置の呼び出し元への影響
- 削除・改名したものが他所から参照されていないか
- 過去のコミット・PR で意図された制約に反していないか(必要なら `git log` / `git blame` を見る。引用するときは SHA を付ける)

### 5. 保守性・可読性・秘匿値露出(差分内)

- 意味を捉えづらい命名
- 差分内で 3 回以上の類似コード
- 過剰なネスト、早期 return で潰せる分岐
- 低レベルの操作と高レベルの意図が同じ関数に同居している
- 環境変数・secret で持つ値の実値らしきものが、JSDoc・コメント・テスト・mock・stories に書かれている(実在しそうなドメインの URL・キー・トークン)。環境変数を読むモジュールとそのテストは特に疑う。テストのダミーが `.example` / `localhost` 以外のホストなら指摘する([review-secrets])

### 6. コーディング規約(差分内)

コーディング規約スキル(ts-type-safety / neverthrow-coding-rules / function-signature-typing など、差分の言語・領域に当たるもの)のうち、lint で検出されないルールへの違反。

- 該当するスキルの規約を、Skill ツール（Antigravity では `read_file` で対象スキルの `SKILL.md`）で読み込んでから差分を見る(規約スキルは `.claude/skills/` / `.agents/skills/` / `~/.claude/skills/` / `~/skills/` にある)。SKILL.md がルール本体として `references/rules.md` を案内していたら、それも Read / `read_file` で絶対パスを指定して読む
- プロジェクトの lint 設定(例: `eslint.config.*`, `.eslintrc.*`, `biome.json`, `ruff.toml` 等)で検出されるルールを確かめ、それは除く
- 指摘には違反したスキル名とルールを書く
- lint で検出されるものは「指摘しないもの」に当たる。lint 化できそうなルールに気づいたら、指摘とは別に、出力形式の「lint 化の候補」に挙げる

## 秘匿値の露出チェック [review-secrets]

環境変数・secret の実値がコード・テスト・コミットメッセージ・PR 本文に出ていないかを、2 段で確認する。基準は [docs-secrets]。

1. **code-reviewer による形での検出(観点 5):** レビュアーは実値を知らないまま、実在しそうなドメインの URL・キー・トークンや、`.example` / `localhost` 以外のテスト用ホストを指摘する。確度が低くても必ず残す(push すると履歴に残り取り消せないため)
2. **メインによる既知の実値での grep:** セッション中に実値を知った場合(ユーザーの発言・仕様書など)、メインがその値(ドメイン部分だけでもよい)で差分・コミットメッセージ・PR 本文の下書きを grep する
   - 例: `git diff <base>...HEAD | grep -n -F '<値>'` / `git log <base>..HEAD --format=%B | grep -n -F '<値>'`
   - 値はサブエージェントに渡さない
   - 当たったら、レビュー結果・impl.md には値を書かず「環境変数 `X` の実値が `file:line` に出ている」と **名前で** 記録する
   - 実値を知らない場合はこの段を飛ばしてよい(観点 5 の形による検出だけになる)

## 指摘しないもの [review-exclusions]

- linter / formatter / typechecker が検出するもの(型エラー、import 忘れ、整形、未使用変数)
- 差分の外にある既存の問題
- 実務で指摘しない好みの nitpick
- 意図的に抑止されているもの(`eslint-disable` / 理由付きの TODO など)

**強さで絞らない。** 上の除外に当たらないものは、確度が低くても挙げる。確度は各指摘に書き、取捨はメインが行う。

## 出力形式 [review-output]

```
## 仕様への疑問
- <design.md から答えが出ない点。選択肢があれば添える>(無ければ「なし」)

## 指摘
| # | 観点 | ファイル:行 | 内容と失敗するシナリオ | 修正案 | 分類 | 確度 |
|---|---|---|---|---|---|---|

分類: 仕様・設計 / 実装判断
確度: 高 / 中 / 低

## lint 化の候補
- <観点 6 で見つけた規約のうち、lint ルールにできそうなもの。スキル名・ルール・根拠>(無ければ「なし」)
```

指摘が無ければ「指摘なし」と明示する。「概ね良好」のような曖昧な返しはしない。

## 禁止事項

- コード・文書を編集しない。git・gh に書き込まない
- 裸の `cd` を使わない(絶対パスか `git -C <path>`)
- dotenv 系ファイル(`.env` / `.env.*` / `.envrc` / `.dev.vars*`)を開かない
- `python -c` / `node -e` / `bash -c` などのインライン実行をしない
