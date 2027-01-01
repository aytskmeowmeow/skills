---
name: dev-workflow
description: |
  開発フロー全体の規約。design.md → impl.md(方針・設計)→ spec-design.html(仕様・設計レビュー HTML・ユーザー承認)→ acceptance.md(受け入れ要件)→ 受け入れテスト → 実装(受け入れ要件を隠した実装エージェント)→ 検証 → ADR(任意: docs/adr/ を採用している場合)→ レビュー → コミット → 動作確認 → PR の順に進める。スキル・hook・設定・ドキュメントだけを変え、アプリのコード・振る舞いに触れないタスクは運用ルート(acceptance.md を省き、spec-design.html は任意、メインが実装する)で進める。作業は原則メインが直接行い、サブエージェントに渡すのはコンテキストの隔離が必要な作業(実装、ドキュメントレビュー、コードレビュー)だけ。仕様の疑問はユーザーにエスカレーションし、決定は design.md に転記する。

  TRIGGER: 機能追加・バグ修正・リファクタリング・PR レビュー対応など、コードやスキル・設定を変える開発タスクを受けたとき。「実装して」「進めて」「レビューまで回して」「PR 出して」等。タスクに着手する前に必ず読む。

  SKIP: 開発作業を伴わない質問応答・雑談、調査だけのタスク(結果を文書にする場合は task-docs のみ従う)。
---

# 開発フロー

## 目的

仕様はユーザーが決め、受け入れ要件をテストで固定し、実装を受け入れ要件から隔離することで、仕様どおりの実装を担保する。委譲は隔離が必要なときだけにして、速度とトークン効率を保つ。

## 参照

このファイルはルーター。ルールは `references/` に分けてあり、必要な分だけを次の順に読む。開発タスクに着手する前に必ず読むこと。

1. このファイルの「実行手順」の 2 と「ルートの判断の基準」でルートを決める
2. `references/common.md`(全ルート共通: 関連スキルとの分担・原則・周回の上限・エスカレーション・進行報告・見出しの ID と参照)
3. そのルートの playbook(「ルートごとに読むファイル」)
4. playbook の「読むファイル」に並んだ段階のファイル

`references/` の下のファイルの中のパス(`steps/verify.md`・`routes/ops.md` など)は、`references/` からの相対パス。`SKILL.md` はこのファイルを指す。

ファイルをまたぐ参照は、見出しの ID(`[dev-step-review]` など)で書いてある。ID から場所を引くには下の 2 つの表を見るか、`git grep -n -E "^#+ .*\[dev-step-review\]"` で見出しを探す(規約は [dev-heading-ids])。

### ルートごとに読むファイル

| ルート | ID | playbook |
|---|---|---|
| 通常のフロー | `dev-route-normal` | `references/routes/normal.md` |
| 軽量ルート | `dev-route-light` | `references/routes/light.md` |
| 運用ルート | `dev-route-ops` | `references/routes/ops.md` |
| 運用ルートの小さな修正 | `dev-route-ops-small` | `references/routes/ops-small.md` |

### 段階とファイルの対応

| 段階 | ID | ファイル |
|---|---|---|
| 0. 開始 / 1. 方針(設計) / 2. 仕様・設計レビュー(HTML) / 3. 受け入れ要件 / 4. 受け入れテスト | `dev-step-start` / `dev-step-plan` / `dev-step-spec-html` / `dev-step-ac-doc` / `dev-step-ac-test` | `references/steps/prepare.md` |
| 5. 実装 / 実装エージェントへの戻し方 | `dev-step-implement` / `dev-step-return` | `references/steps/implement.md` |
| 6. 検証 / 6a. ADR(任意) / バグ修正の再現 | `dev-step-verify` / `dev-step-adr` / `dev-step-repro` | `references/steps/verify.md` |
| 7. レビュー | `dev-step-review` | `references/steps/review.md` |
| 8. コミット / 9. 動作確認 / 10. PR | `dev-step-commit` / `dev-step-manual-check` / `dev-step-pr` | `references/steps/finish.md` |

## 実行手順 [dev-procedure]

1. タスクの文書([docs-layout])を確認し、フローのどの段階にいるかを判断する
2. ルートを判断する(判断の基準と例は下の「ルートの判断の基準」。迷ったらユーザーに聞く)。判断したら、`references/common.md` とそのルートの playbook を読み、段階を順に進める:
   - 既存タスクの中で出た修正(PR レビュー対応、動作確認後の修正など)は、次の順に見る:
     1. 仕様の変更を伴う(基準は下の「ルートの判断の基準」の「仕様の変更として扱うもの」) → 元のタスクのフロー(アプリのコード・振る舞いにも触れるなら [dev-route-normal])
     2. アプリのコード・振る舞いに触れる小さな修正(単体テストだけの修正を含む) → [dev-route-light]
     3. アプリのコード・振る舞いに触れない小さな修正(受け入れテストだけの修正を含む) → [dev-route-ops-small]
   - 新しく始めるタスクは:
     - スキル・hook・設定・ドキュメントだけを変え、アプリのコード・振る舞いに触れない → [dev-route-ops]
     - それ以外 → [dev-route-normal]
3. 仕様の疑問は [dev-escalation] に従い、決定を design.md に転記してから再開する

## ルートの判断の基準 [dev-route-criteria]

判断の基準は「アプリのコード・振る舞いに触れるか」で、ファイルの場所ではなく変更の内容で決める。下に並べたものは例で、ここに無いものも同じ基準で判断する(軽量ルートと「運用ルートの小さな修正」も、この基準と例で振り分ける)。

- 運用ルートで扱うもの: スキル・hook・ドキュメントの変更。設定のうち、アプリの振る舞いが変わらないことを lint / 型チェック / ビルド / テストで確かめられる変更(lint・型の設定、package.json の scripts など。共有設定パッケージや各アプリ配下の設定ファイルも内容で判断する)
- 通常のフロー(小さな修正なら軽量ルート)で扱うもの: アプリのソースコードの変更(リファクタリングを含む)、依存ライブラリの更新(メジャーに限らず、バージョンの上げ下げすべて)、ビルド・デプロイ・コード生成の設定(bundler・フレームワーク・ORM・コード生成器など)の変更、DB のマイグレーション・静的ファイル(`index.html`・`public/` 等)の変更
- テストコード: 単体テストはアプリのソースとして扱う(小さな修正なら軽量ルート)。受け入れテストだけの修正は、アプリ配下にあってもアプリのコードとして扱わない(運用ルートの小さな修正)
- 迷う例: コンパイラ・型設定のうちビルド出力にも効く設定(例: TypeScript の `jsx`・`useDefineForClassFields`・`verbatimModuleSyntax`・`experimentalDecorators` など)
- 振る舞いに影響するか迷ったら、ルートを選ぶ前に理由を添えてユーザーに聞く

### 仕様の変更として扱うもの [dev-spec-change]

既存タスクの中で出た修正が仕様の変更を伴うかは、次で判断する。

- design.md の修正のうち、要件・仕様・決定事項の中身を変えるものは仕様の変更として扱う。古くなった記述の更新、決定事項の転記漏れ、表記の修正は小さな修正として扱う
- 受け入れテストだけの修正(acceptance.md を変えないもの)は [dev-route-ops-small] で扱う。implementer は受け入れテストを読めず、受け入れテストはもともとメインが書くため。acceptance.md を変えるなら仕様の変更として扱う
