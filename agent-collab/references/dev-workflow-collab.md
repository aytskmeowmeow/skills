# dev-workflow 併用ガイド（クロスレビュー / クロス実装）

既存の `dev-workflow` / `task-docs` / `code-review` を変更せず、ユーザーが「もう一方のエージェントでレビュー / 実装して」と希望したときに、各ロールをピアエージェントへ委譲するための手順。

> 既存の `dev-workflow` の段階・周回上限（実装戻り上限 3 回）・仕様エスカレーションの原則はそのまま守る。

## 1. クロスドキュメントレビュー（`doc-reviewer` 相当）

メインが書いた `impl.md`・`spec-design.html`・`acceptance.md` を、異プラットフォーム・異モデルのピアにレビューさせる。

- **モード**: `--mode readonly`（必須）
- **セッション**: 毎回新規起動（`--continue` / `--resume` は付けない）
- **プロンプトに含めるもの**:
  1. `task-docs` の規約ファイルパス（プロジェクト内の `.claude/skills/task-docs/references/rules.md` / `.agents/skills/task-docs/references/rules.md`、または `~/skills/task-docs/references/rules.md`）と、特に見るべき節（[docs-roles]・[docs-secrets]・[docs-spec-html]・[docs-spec-html-review-points]・[docs-ac]・[docs-impl-review-points]）
  2. `design.md` とレビュー対象文書（`impl.md`・`spec-design.html`・`acceptance.md`）のパス
  3. 運用ルートで `acceptance.md` が無い場合はその旨、ADR 運用の有無（採用時は `docs/adr/active/README.md` のパス）
  4. 出力形式（区分: `仕様乖離 / 記述漏れ / 記述過剰 / 未決先取り / 履歴不整合 / 網羅漏れ / 秘匿値露出`、確度: `高 / 中 / 低`、指摘なしなら明示）
  5. 制約（ファイル編集・git 書き込み禁止、dotenv 非閲覧、再帰呼び出し禁止）

### 起動コマンド例

```bash
bash <skill-dir>/scripts/peer.sh \
  --mode readonly \
  --prompt-file /tmp/peer-doc-review.md
```

## 2. クロスコードレビュー（`code-reviewer` 相当）

実装差分を、メインとは別のエージェントに `code-review` の 6 観点でレビューさせる。

- **モード**: `--mode readonly`（必須）
- **セッション**: 毎回新規起動（`--continue` / `--resume` は付けない）
- **プロンプトに含めるもの**:
  1. `code-review` の規約ファイルパス（`code-review/references/rules.md`）と、参照すべき節（[review-points]・[review-secrets]・[review-exclusions]・[review-output]）
  2. `design.md` / `spec-design.html`（あれば）/ `acceptance.md`（あれば。運用ルートでは無い旨を明記）/ `impl.md` のパス
  3. ベースのコミット（例: `git diff <base>..HEAD` で見る対象）と変更ファイル一覧
  4. 2 回目以降: 対応を見送った指摘・未決事項に上げた指摘の一覧
  5. 制約（ファイル編集・git 書き込み禁止、dotenv 非閲覧、秘匿値の実値を渡さない・出力しない、再帰呼び出し禁止）

### 起動コマンド例

```bash
bash <skill-dir>/scripts/peer.sh \
  --mode readonly \
  --prompt-file /tmp/peer-code-review.md
```

メインは返ってきた指摘を通常どおり分類し、`impl.md` の「レビュー指摘と対応」へ記録する（`lint 化の候補` 行も記録する）。

## 3. クロス実装（`implementer` 相当）

実装と単体テストの作成をピアエージェントへ委譲する。

- **モード**: `--mode edit --hide-acceptance`（必須）
- **セッション**: 1 タスク内では同じ会話を継続する
  - 初回起動時に `--output-format json`（または記録された会話）でセッション/会話 ID を控え、修正ループでは `--resume <id>`（または同一作業ディレクトリで直前会話が確実なら `--continue`）を使う
  - コンテキストが膨らんだ場合は成果と未完了を報告させ、新規会話で引き継ぐ
- **プロンプトに含めるもの**:
  1. `design.md` と `impl.md` のパスと「まず読むこと」（**`acceptance.md`・受け入れテスト・`spec-design.html` のパスは書かない**）
  2. 今回の実装範囲（`impl.md` の実装状況の項目）と、範囲外の変更をしないこと
  3. プロジェクトのコーディング規約スキル（`ts-type-safety` / `neverthrow-coding-rules` / `function-signature-typing` 等）の読み込み指示
  4. `impl.md`・`design.md`・`spec-design.html`・`docs/adr/`・設定ファイル（`.claude/`・`.agents/`・`CLAUDE.md`・`AGENTS.md`）は編集しないこと、git 書き込みをしないこと
  5. 環境変数・secret の実値を渡さず、コード・コメント・テスト・mock にも実値を書かない旨（ダミーは `.example` / `localhost`）

### 起動コマンド例

```bash
# 初回
bash <skill-dir>/scripts/peer.sh \
  --mode edit \
  --hide-acceptance \
  --prompt-file /tmp/peer-impl-1.md

# 検証・レビュー後の修正戻り（同一会話で継続）
bash <skill-dir>/scripts/peer.sh \
  --mode edit \
  --hide-acceptance \
  --continue \
  --prompt-file /tmp/peer-impl-2.md
```

### 受け入れ要件隔離に関する重要な注意

- `peer.sh --hide-acceptance` はプロンプト先頭に受け入れ要件と `spec-design.html` の非閲覧厳守ブロックを自動付与するが、Docker Sandboxes（`sandbox.sh`）のような OS レベルのファイル除外や、Claude Code の `implementer` frontmatter に登録する `acceptance-guard.sh` hook のようなサブエージェント単位の機械的ブロックは効かない場合がある
- **強い隔離が必要な通常フローのタスク**では、Docker Sandboxes 導入プロジェクトなら `sandbox.sh`（VM 隔離）を優先する
- `peer.sh --mode edit --hide-acceptance` でクロス実装を行った場合、メインは実行完了後に**必ず**以下を確認する:
  1. `git status` と `git diff --name-only` で、パスに `acceptance` を含むファイル、`docs/` 配下（`design.md` / `spec-design.html` / `acceptance.md` / `impl.md` / `docs/adr/`）、`.claude/`・`.agents/`・`CLAUDE.md`・`AGENTS.md`・`.mcp.json` が変更されていないこと
  2. 禁止パスに変更があれば取り込まずに差し戻し、テスト・lint・型チェックをメインが実行して検証する

### 検証未達・レビュー指摘の戻し方

メインが受け入れテストの失敗出力や `acceptance.md` の文面、`spec-design.html` のガードレール観点をそのままピアへ渡してはならない。`dev-workflow` の [dev-step-return] と同じく、**必ず `design.md` の言葉に言い換えてから**プロンプトファイルに書いて渡す:

- 渡さないもの: テストの失敗メッセージ（期待値・実際の値）、受け入れテストコード、`acceptance.md` の引用、`spec-design.html` のガードレール観点
- 渡すもの: 「`design.md` の `<節>` の `<要件>` が満たされていない。`<観測された振る舞い>` になっている」

## 4. セカンドオピニオン（フロー外の任意相談）

設計の行き詰まり・原因調査・トレードオフ比較で、別モデルの視点が欲しいときは `--mode readonly` でいつでも相談できる。
ただし、**仕様の決定権は常にユーザーにある**。ピアとの議論で新しい仕様案や未決論点が出たら、勝手に決めず `design.md` の未決事項へ上げるかユーザーに確認してから進める。
