# 仕様・設計レビュー HTML フローの導入 (`html-spec-review`)

- 状態: 承認済み(2026-12-29)

> 注記: `D1`〜`D4`（フロー・正の維持・配置・対象ルート）および `D8`（正本リポジトリ `~/skills` の worktree で改修し、`naniyaru` へのコピー反映は他 AI 完了後に別実施）を 2026-12-29 のチャットでユーザーと合意済みのため、`承認済み(2026-12-29)` とする。HTML・文書の `doc-reviewer` レビューを実施したうえで実装に進む。

## 目的・背景

現状の開発フローでは、承認前にユーザーが `design.md` と `acceptance.md` の 2 つの Markdown 文書を読む構成になっている。しかし、ユーザーが実装前に本当に握りたいのは「仕様と設計」であり、以下の課題がある。

- 確認すべき文書が複数に分かれており、1 箇所で全体像を把握しづらい
- Markdown の文章だけでは、処理フロー・状態遷移・責務境界などを直感的に理解しにくい
- `acceptance.md` は本来「仕様をテストで固定するための内部契約」であり、ユーザーのレビュー負荷を下げつつ実装エージェントからの隔離は維持したい

本タスクでは、`design.md`（仕様）と `impl.md`（設計）を統合し、図解を含めた単一の HTML ファイル（`spec-design.html`）でユーザーが 1 箇所で仕様・設計を確認・承認するフローへ改修する。変更はワークフローの正本リポジトリ（`/Users/konoreiji/skills`）の worktree 上で行う。

## 要件

### 機能要件

- **F1. 承認ゲートの一本化**: 通常ルートでは `design.md` と `impl.md` を先に作成し、統合ビューである `spec-design.html` でユーザーが仕様・設計をまとめて確認・承認する。承認後に `acceptance.md` と受け入れテストを作成し、`doc-reviewer` で網羅性を検証する（`acceptance.md` のユーザー承認ゲートは廃止）。
- **F2. Markdown を正（Single Source of Truth）として維持**: `design.md` と `impl.md` を AI・実装エージェント・git 運用の正のまま維持し、`spec-design.html` はユーザー確認・承認用の統合ビューとしてメインが生成・同期する。
- **F3. 配置と git 管理**: `spec-design.html` はタスク文書ディレクトリ（`docs/<slug>/spec-design.html` または `docs/issues/<番号>-<slug>/spec-design.html`）に配置し、コミットする。
- **F4. 対象ルート**: 通常ルート（`[dev-route-normal]`）は必須、運用ルート（`[dev-route-ops]`）は任意（仕様・設計や図解が要るタスクで作成し、迷ったら作る）。
- **F5. ADR 候補・既存 ADR 影響の完全網羅**: ADR 運用を採用しているプロジェクトでは、新規 ADR・置き換え/廃止する既存 ADR・影響や制約を追記する既存 ADR を、`spec-design.html` の専用セクションで 1 件も漏らさず網羅する（該当なし・非採用の場合は理由付きで明示）。
- **F6. ADR にならない仕様・設計の網羅**: 外から見た契約（UI/操作・CLI/API 入出力・設定）、状態遷移、エッジケース、非機能要件、タスク内決定事項、アーキテクチャ構成、データ/状態設計、処理フロー、技術的判断、既知の制約・影響範囲も 1 ファイル内で完結させる。
- **F7. ドキュメントレビューによる品質保証**: ユーザーに提示する前に、`doc-reviewer` が `spec-design.html` と `design.md` / `impl.md` の整合・網羅性・図解・隔離・秘匿値をレビューする。`acceptance.md` 作成後も `doc-reviewer` が網羅性を検証する。

- **F8. ガードレール（受け入れテストの確認観点）の記載と隔離**: `spec-design.html` に必須セクション「ガードレール（受け入れテストの確認観点）」を設け、通常ルートでは対象要件・外から見た契約・ADR 候補・重要エッジケースに対する確認観点、確認区分（①/②/③）、ADR 対応、① にできない理由・カバー限界を記載する（運用ルートは受け入れテストなしと代替検証手段を明記）。`design.md` / `impl.md` には受け入れテストの観点を書かず、`spec-design.html` 自体も `implementer` 非公開とする（`acceptance-guard.sh`・`sandbox.sh`・`peer.sh`・`agents/implementer.md` で隔離）。段階 3 で `acceptance.md` を起案する際は `design.md` と `spec-design.html` のガードレール観点の両方を網羅し、確認区分 ① を無断で ②/③ に格下げしないことを `doc-reviewer` が検証する。

### 非機能要件

- **NF1. スタンドアロン HTML**: 外部 CDN（外部 JS / CSS / フォント）に一切依存せず、ローカルブラウザでそのままオフライン表示できる単一ファイルとする。
- **NF2. 隔離と秘匿値保護の維持**: `spec-design.html` に `acceptance.md` の Given/When/Then 詳細・受け入れテストのコード・具体的なアサーション実装、および環境変数・secret の実値（`[docs-secrets]`）を含めない。さらに `spec-design.html` は受け入れテストの確認観点を含むため、`hooks/acceptance-guard.sh`・`scripts/sandbox.sh`（`is_forbidden_path()` と `cmd_prepare()` の除外）・`agent-collab/scripts/peer.sh`（`--hide-acceptance`）・`dev-workflow/references/steps/implement.md`・`agents/implementer.md`・`agent-collab/references/dev-workflow-collab.md` のすべてで `implementer` からの閲覧・検索・改変を禁止する。
- **NF3. 見出し ID 互換性の維持**: 既存の見出し ID（`[dev-heading-ids]`）は 1 つも削除・改名せず、`CLAUDE.md`・`AGENTS.md`・`agents/*`・`hooks/*`・導入先プロジェクトからの参照を壊さない。
- **NF4. 正本リポジトリの worktree 作業と `naniyaru` 非干渉**: 他の AI が `naniyaru` で作業中のため、`/Users/konoreiji/skills` の専用 worktree（`/Users/konoreiji/skills-html-spec-review`）内でのみ作業し、`naniyaru` へのコピー反映は行わない。

## 仕様

### 1. 通常ルート（`[dev-route-normal]`）の段階順

```
0. 開始(design.md)
→ 1. 方針(設計: impl.md。doc-reviewer のレビューあり)
→ 2. 仕様・設計レビュー(HTML: spec-design.html。doc-reviewer のレビュー → ユーザー承認)
→ 3. 受け入れ要件(acceptance.md。doc-reviewer の網羅検証。ユーザー承認ゲートなし)
→ 4. 受け入れテスト(red 確認 → コミット)
→ 5. 実装(implementer)
→ 6. 検証
→ 6a. ADR(任意)
→ 7. レビュー(code-reviewer)
→ 8. コミット
→ 9. 動作確認
→ 10. PR
```

5〜7 は指摘や未達があれば 5 に戻る（上限 3 回: `[dev-loop-limit]`）。

### 2. 運用ルート（`[dev-route-ops]`）の段階順

```
0. 開始(design.md)
→ 1. 方針(設計: impl.md。doc-reviewer のレビューあり)
→ (任意) 2. 仕様・設計レビュー(HTML: spec-design.html。doc-reviewer のレビュー → ユーザー承認)
→ design.md・impl.md(・spec-design.html)をコミット
→ メインが直接実装する
→ 検証
→ 6a. ADR(任意)
→ 7. レビュー(code-reviewer)
→ 8. コミット
→ 10. PR
```

省くのは受け入れ要件(3)・受け入れテスト(4)・動作確認(9)。`spec-design.html` を作らない場合は、1 のレビュー反映後に `design.md` と `impl.md` をコミットする。

### 3. 承認ゲートと同期ルール

- `design.md` の冒頭に承認状態を置く: `- 状態: 承認待ち` / `- 状態: 承認済み(YYYY-MM-DD)`。
- 2 の `spec-design.html` をユーザーに見せる前に、`doc-reviewer` にレビューさせて指摘を解消する。
- ユーザーから修正フィードバックがあった場合は、正である `design.md` / `impl.md` を先に更新し、`spec-design.html` を再生成・再レビューして再提示する。
- **ユーザーが承認するまで次（通常ルートは 3、運用ルートは実装）に進まない。**
- 承認を受けたら `design.md` 冒頭を `- 状態: 承認済み(YYYY-MM-DD)` に更新し、`spec-design.html` の状態表示も同期したうえで、`design.md`・`impl.md`・`spec-design.html` をコミットする。
- `acceptance.md` の冒頭の承認待ち/承認済み状態およびユーザー承認ゲートは廃止する。
- 7（レビュー）の仕様・設計指摘やユーザーによる `design.md` 直接編集で `design.md` / `impl.md` が更新された場合も、`spec-design.html` を同期・再レビューする。
- 0（開始）およびセッション再開時は、`spec-design.html`(あれば)も読んでから入る。
- PR 本文には `design.md` / `spec-design.html`(あれば)/ `acceptance.md`(あれば)/ `impl.md` へのリンクを入れる。

### 4. `spec-design.html` の構成と表現規約

必須セクション（該当なしでも見出しを残し理由を明記）:

1. **サマリー・承認状態**: タスク概要、対象ルート、承認状態（`承認待ち` / `承認済み(YYYY-MM-DD)`）、関連する active ADR の前提・申し送り issue
2. **未決事項・決定事項**: 未決事項があれば最上部に配置し、疑問・選択肢・トレードオフ・推奨を比較表で示す。あわせて確定済みの決定事項 `D<番号>`（決定日・内容・理由）の一覧を含める
3. **ADR 候補・既存 ADR への影響**: 新規 ADR・置き換え/廃止・影響・制約の追記を `D<番号>`・決定・理由・却下案・影響付きで 1 件も漏らさず網羅する。該当なし・ADR 非採用の場合は理由を明記する
4. **仕様詳細（ADR にならない仕様も含む）**: 外から見た契約（UI/操作・CLI/API 入出力・設定）、状態遷移、エラー・境界条件、非機能要件、タスク内決定事項
5. **設計（アーキテクチャ・内部設計）**: 構成・変更対象ファイルと責務、データモデル/DB スキーマ、主要処理フロー/シーケンス、技術的判断（選択肢と採用理由）、既知の制約・影響範囲、検証方法
6. **ガードレール（受け入れテストの確認観点）**:
   - **通常ルート**: どの仕様・外から見た契約・ADR 候補・重要エッジケースを、確認区分 ①/②/③ のどれで何を外から観測して守るか、① にできない場合の理由・カバー限界を一覧化する
   - **運用ルート**: 受け入れテストを省く旨と、代わりにどの検証手段（lint・フックテスト・静的チェック等）で何を保証するかを明記する
7. **出典マッピング**: HTML の各項目・図表が `design.md` / `impl.md` のどの節・`D<番号>` に対応するかの対応表

除外するもの:

- `acceptance.md` の Given/When/Then 詳細や、受け入れテストのコード・具体的なアサーション実装（確認観点・区分 ①/②/③・ADR 対応・カバー限界の記載は必須）
- コードの逐語書き写し
- 環境変数・secret の実値

HTML 表現・図解規約:

- 外部 CDN（外部 JS / CSS / フォント）を使わない単一スタンドアロン HTML とする
- インライン SVG 等でフロー図・シーケンス図・状態遷移図・構成図/ER 図・ワイヤーフレームなどを積極的に用いる
- 目次ナビゲーション、ADR / 仕様 / 設計 / 未決のバッジ・カード色分け、詳細補足の `<details>` 折りたたみを用いる

### 5. 見出し ID 規約の追加と互換性

- 既存の見出し ID はすべて維持する（削除・改名しない）。
- 新規追加する ID は以下の 3 つのみ（`acceptance` の語を含めない）:
  - `[dev-step-spec-html]`（`dev-workflow/references/steps/prepare.md`）
  - `[docs-spec-html]`（`task-docs/references/rules.md`）
  - `[docs-spec-html-review-points]`（`task-docs/references/rules.md`）

### 6. 関連コンポーネントとの整合

- **`code-review`**: `SKILL.md` の SKIP 欄・実行手順 2 と `references/rules.md` の `[review-inputs]` に `spec-design.html`(あれば)を加え、`[review-points]` で差分に含まれる `spec-design.html` が `design.md` / `impl.md` と重大に乖離していないか・`acceptance.md` の混入・秘匿値露出がないかを確認する。
- **`commit-workflow`**: 「コミットのタイミングと承認」を更新し、通常ルートは `[dev-step-spec-html]`・`[dev-step-ac-test]`・`[dev-step-commit]`、運用ルートは `[dev-step-plan]`（HTML を作る場合は `[dev-step-spec-html]`）・`[dev-step-commit]`、軽量ルートと運用ルートの小さな修正はコミットの段階とする。
- **`agents/`**:
  - `doc-reviewer.md`: `spec-design.html` のレビューと `[docs-spec-html-review-points]` を追記。
  - `code-reviewer.md`: 読むものに `spec-design.html`(あれば)を追記。
  - `implementer.md`: `design.md`・`spec-design.html` も書き換えない旨、および `spec-design.html` は非閲覧である旨を明記。
- **`hooks/acceptance-guard.sh`**: `mentions_acceptance()`・`subtree_has_acceptance()`（場所不問の接尾辞一致 `*spec-design.html`）・コメント・`deny()` 理由文を `spec-design.html` 対応へ更新。
- **`scripts/sandbox.sh`**: `is_forbidden_path()`（接尾辞一致 `*spec-design.html`）と `cmd_prepare()` の `git archive` 除外（`':(exclude,icase)*spec-design.html'`）に `spec-design.html` を追加し、`dev-workflow/references/steps/implement.md` の記述も揃える。
- **`agent-collab/`・`README*`・`USAGE*`**: `agent-collab/scripts/peer.sh` の `--hide-acceptance` 制約ヘッダー・ヘルプ文への `spec-design.html` 追加、クロスレビュー・クロス実装・引き継ぎの文書列挙・段階番号・非閲覧/禁止パスと、リポジトリ説明・mermaid 図・手順を新フローへ更新する。

## 決定事項

| ID | 決定日 | 内容 | 理由 |
|---|---|---|---|
| D1 | 2026-12-29 | 承認フローを `spec-design.html`（仕様＋設計）の 1 箇所に一本化し、`acceptance.md` のユーザー承認ゲートを廃止する。承認後にメインが `acceptance.md` と受け入れテストを作成し、`doc-reviewer` が網羅性を検証する | ユーザーが握りたい仕様と設計に集中でき、確認箇所が 1 箇所になる。受け入れテストによる仕様固定と implementer 隔離はそのまま維持できる |
| D2 | 2026-12-29 | `design.md` / `impl.md` を AI・実装エージェント・git 運用の正のまま維持し、`spec-design.html` をユーザー確認・承認用の統合ビューとして生成・同期する | サブエージェント・grep・diff・見出し ID 規約との互換性を保ちつつ、ユーザー向けの視覚的レビュー体験を導入できる |
| D3 | 2026-12-29 | `spec-design.html` はタスク文書ディレクトリ（`docs/<slug>/` または `docs/issues/<番号>-<slug>/`）に配置してコミットする | PR レビュー時や後からの振り返りでも図解付き仕様・設計を参照できる |
| D4 | 2026-12-29 | 通常ルート（`[dev-route-normal]`）では `spec-design.html` を必須とし、運用ルート（`[dev-route-ops]`）では任意（仕様・設計や図解が要るタスクで作成。迷ったら作る）とする | 軽微な文書・設定修正に過剰なコストを掛けず、仕様・設計を握るべきタスクでは確実に HTML 化する |
| D5 | 2026-12-29 | `spec-design.html` は外部 CDN に依存しない単一スタンドアロン HTML とし、インライン SVG 等で図解し、ADR 候補・既存 ADR 影響と ADR 外の仕様・設計をすべて網羅する | ローカルで即座にオフライン閲覧でき、ADR 漏れ・仕様漏れ・設計漏れを防げる |
| D6 | 2026-12-29 | 既存の見出し ID を維持し、`[dev-step-spec-html]`・`[docs-spec-html]`・`[docs-spec-html-review-points]` の 3 つだけを追加する | 既存ファイルや導入先プロジェクトからの参照を壊さず、安全に拡張できる |
| D7 | 2026-12-29 | 本タスクは運用ルート（`[dev-route-ops]`）で進め、新規 ADR は作成しない | 開発フロー規約と補助コンポーネントの変更のみでアプリ仕様ではなく、`~/skills` 自体も `docs/adr/` 運用を採用していないため |
| D8 | 2026-12-29 | 正本リポジトリ `/Users/konoreiji/skills` の専用 worktree（`/Users/konoreiji/skills-html-spec-review`）で 4 スキル＋`agents/`＋`scripts/sandbox.sh`＋`agent-collab`＋`README`/`USAGE` を更新する。`naniyaru` へのコピー反映は他 AI 作業中のため今は行わず、先に作成した `naniyaru-html-spec-review` worktree は削除する | `naniyaru` の `.claude/skills/{dev-workflow,task-docs,code-review,commit-workflow}` は未追跡コピーであり、`~/skills` と完全一致しているため正本側で一元管理する |
| D9 | 2027-01-01 | `spec-design.html` に必須セクション「6. ガードレール（受け入れテストの確認観点）」を追加（従来の出典マッピングは 7 に繰り下げ、計 7 セクション）。`acceptance.md` の Given/When/Then 詳細やテストコードは書かず、確認観点・確認区分 ①/②/③・ADR 対応・カバー限界（運用ルートは代替検証手段）を載せる。これに伴い `spec-design.html` 自体も `implementer` 非公開とし、`hooks/acceptance-guard.sh`・`scripts/sandbox.sh`・`agent-collab/scripts/peer.sh` 等で隔離する | ユーザーが承認前にガードレールが機能するかを確認でき、かつ `design.md` / `impl.md` に受け入れテスト観点を混ぜず `implementer` からの隔離も維持できるため |

## 未決事項

なし（D1〜D4・D8・D9 はチャットで合意/指示済み、D5〜D7 はユーザー要件および既存規約から確定）。

## 前提

- 正本リポジトリ `/Users/konoreiji/skills` の構成規約は `CLAUDE.md`・`AGENTS.md` に従う。
- 見出し ID の整合性は `hooks/heading-id-check.sh` と `[dev-heading-ids]` で検査される。
- 変更後は `bash scripts/lint.sh` で見出し ID・スキル構造/README・シェル・Python・ワークフローの静的検証を行う。
- 作業は `/Users/konoreiji/skills-html-spec-review`（ブランチ `chore/html-spec-review`、基点 `main` / `46e46bd`）内でのみ行う。
