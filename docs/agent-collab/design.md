# design.md — agent-collab スキル

## 目的・背景

このリポジトリ（`~/skills`）のワークフロー・スキル・フックはすでに Claude Code と Antigravity の両方で動作する。一方で、ユーザーが **Claude Code と Antigravity のどちらを呼び出した側（メイン）であっても、もう一方のエージェントと双方向に協業できる仕組み** がまだ無い。

以下の 3 つの協業形態を、既存の `dev-workflow` を変更せず独立した新規スキル `agent-collab` として提供する:

1. **CLI 相互呼び出し（CC ↔ AGY 連携）**: メインが起動した側からもう一方の CLI（`agy` / `claude`）を呼び出し、相談・セカンドオピニオン・レビュー・実装/編集を双方向に委譲できる
2. **`dev-workflow` 併用時のクロスエージェント運用**: `doc-reviewer` / `code-reviewer` / `implementer` の役割をもう一方のエージェント（異モデル・異プラットフォーム）に任せるときのプロンプト・隔離・受け入れ要件保護の手順を定義する
3. **同一タスクのセッション横断引き継ぎ**: Claude Code と Antigravity のどちらでタスクを開始しても、途中でタスク文書（`design.md` / `acceptance.md` / `impl.md`）と作業状態（`sandbox.sh` 等）をそのままもう一方へ引き継げるようにする

## 要件

### 機能要件

- **FR-1（呼び出し側の自動判別と双方向呼び出し）**: 実行中のホストが Claude Code か Antigravity かを自動判別（または `--peer` で明示指定）し、もう一方の CLI（Claude Code → `agy`、Antigravity → `claude`）を非対話モードで呼び出せること
- **FR-2（権限モードの分離と編集委譲）**: 既定は読み取り専用モード（相談・レビュー向け）とし、実装・ファイル編集を委譲するときのみ明示的に編集モード（`edit`）へ切り替えられること。VM 等の隔離環境向けフル自動モード（`yolo`）もオプトインで選べること
- **FR-3（プロンプト受け渡しと会話継続）**: 複数行・特殊文字を含むプロンプトをファイルまたは標準入力から安全に渡し、セッション継続（`--continue` / `--resume <id>`）で複数往復の議論・修正ができること
- **FR-4（再帰呼び出し防止と安全策）**: CC → AGY → CC のような無限再帰呼び出しを環境変数（`AGENT_COLLAB_DEPTH`）で機械的にブロックすること。また、秘匿値・環境変数の実値をプロンプトに含めないこと、git の破壊的操作や勝手な commit/push をさせないことを規約・プロンプト雛形で担保すること
- **FR-5（`dev-workflow` との非侵襲な併用ガイド）**: 既存の `dev-workflow`・`task-docs`・`code-review`・`agents/` は変更せず、`agent-collab` 側の規約として「`doc-reviewer` / `code-reviewer` / `implementer` をもう一方のエージェントで実行する手順」を定義すること。特にクロス実装時の受け入れ要件隔離（`acceptance.md` と受け入れテストを見せないルール、VM 未利用時の注意点）を明記すること
- **FR-6（タスク引き継ぎプロトコル）**: Claude Code ↔ Antigravity 間で同一タスクを途中引き継ぎする手順（引き継ぎ前に `impl.md` へ残すべき情報、再開時の読み込み順序、`.claude/` と `.agents/` のパス差、未コミット差分・`sandbox.sh` の扱い）を定義すること
- **FR-7（リポジトリ規約への適合）**: `CLAUDE.md` のスキル保存スタイルに従い、リポジトリ直下に `agent-collab/` を配置し、薄い `SKILL.md` + `references/` + `scripts/peer.sh` 構成にすること。また `README.md` と `README.ja.md` のスキル一覧表に 1 行追記すること

### 非機能要件

- **NFR-1（POSIX / macOS bash 3.2 互換）**: `scripts/peer.sh` は macOS 標準の `/bin/bash`（3.2）で動作すること（連想配列など bash 4+ 専用構文を使わない）
- **NFR-2（既存ワークフロー非改変）**: `dev-workflow/`・`task-docs/`・`code-review/`・`commit-workflow/`・`agents/`・`hooks/`・`scripts/` の既存ファイルは変更しない
- **NFR-3（テスト容易性）**: `scripts/peer.sh` に `--dry-run` オプションを設け、実 CLI を起動せずに組み立てたコマンド・環境変数・ガード挙動をローカルで検証できること
- **NFR-4（サンドボックス配慮）**: Antigravity の標準サンドボックスから `claude` CLI を呼ぶ際にネットワークや認証情報アクセスでブロックされる場合の対処（`BypassSandbox: true` の単独コマンド実行）や、Claude Code から `agy` CLI を呼ぶ際の注意点を明記すること

## 仕様（外から見た契約）

### 1. ディレクトリ構成

```
agent-collab/
├── SKILL.md                  # 薄い entry point（25〜35 行程度。TRIGGER / SKIP・目的・参照・実行手順）
├── references/
│   ├── rules.md              # 協業の全体規約（呼び出し側判別・モード・再帰防止・秘匿値・サンドボックス注意）
│   ├── dev-workflow-collab.md # dev-workflow 併用時のクロスレビュー / クロス実装ガイド
│   └── handoff.md            # CC ↔ AGY 間の同一タスク引き継ぎプロトコル
└── scripts/
    └── peer.sh               # CC ↔ AGY 相互呼び出し用ラッパースクリプト（実行権限あり）
```

> 既存の `README.md` と `README.ja.md` のスキル一覧表に `agent-collab` を 1 行ずつ追記する。

### 2. `SKILL.md` のトリガー契約

- **TRIGGER**:
  - 「Claude Code に相談して / レビューさせて / 実装させて」「Antigravity に相談して / レビューさせて / 実装させて」「もう一方のエージェントにセカンドオピニオンを聞いて」など、別エージェントとの協業・クロスレビュー・クロス実装を求められたとき
  - 「Claude Code から Antigravity へ引き継ぎたい」「Antigravity の途中作業を Claude Code で続けたい」など、ツール横断でのタスク引き継ぎを求められたとき
- **SKIP**:
  - 単一エージェント内での通常のサブエージェント委譲（同一ツールの `implementer` / `doc-reviewer` / `code-reviewer` 起動のみ）
  - 協業や引き継ぎを伴わない通常の質問応答・単体開発作業

### 3. `scripts/peer.sh` の CLI 契約

#### コマンド構文

```bash
bash <skill-dir>/scripts/peer.sh [options] [--prompt-file <path> | --prompt <text>]
```

標準入力が端末でない（パイプ／リダイレクト）かつ `--prompt` / `--prompt-file` が未指定の場合は標準入力からプロンプトを読む。

#### オプション

| オプション | 引数 | 既定値 | 説明 |
|---|---|---|---|
| `--peer <target>` | `auto` \| `claude` \| `agy` | `auto` | 呼び出し先エージェント。`auto` のときはホスト環境変数から自動判別し、もう一方を選ぶ（判別不能ならエラーで明示指定を促す） |
| `--mode <mode>` | `readonly` \| `edit` \| `yolo` | `readonly` | 権限モード。`readonly`: 読み取り専用（相談・レビュー）、`edit`: ワークスペース内の編集可（実装委譲）、`yolo`: 全権限自動承認（VM 等の隔離環境向け） |
| `--prompt <text>` | 文字列 | — | プロンプト文字列（短文向け） |
| `--prompt-file <path>` | ファイルパス | — | プロンプトを記載したファイル（長文・複数行・推奨）。`--cwd` 指定時も呼び出し元のカレントディレクトリ基準で読み込む |
| `--cwd <dir>` | ディレクトリパス | カレントディレクトリ | 呼び出し先 CLI を実行する作業ディレクトリ |
| `--model <model>` | 文字列 | 未指定（呼び出し先の既定） | 呼び出し先 CLI の `--model` へ透過渡し |
| `--effort <level>` | 文字列 | 未指定 | `agy` の `--effort` へ透過渡し（`claude` 指定時は警告を出して無視） |
| `--agent <name>` | 文字列 | 未指定 | 呼び出し先 CLI の `--agent` へ透過渡し |
| `--continue` | なし | オフ | 直前の会話を継続（`-c` を渡す）。`--resume` と同時指定不可（同時指定時は終了コード `2`） |
| `--resume <id>` | セッション/会話 ID | 未指定 | 指定 ID の会話を再開（`claude`: `--resume <id>`、`agy`: `--conversation <id>`）。`--continue` と同時指定不可（同時指定時は終了コード `2`） |
| `--output-format <fmt>` | `text` \| `json` | `text` | 出力形式を透過渡し |
| `--timeout <duration>` | 秒数または期間（例: `300s`） | 未指定 | `agy` の `--print-timeout` へ透過渡し（`claude` 指定時は `timeout` コマンドに依存せず、未対応の旨を stderr に案内） |
| `--hide-acceptance` | なし | オフ | クロス実装向け。プロンプト先頭に「受け入れ要件（`acceptance.md` とパスに `acceptance` を含むテスト）を閲覧・検索しないこと」の厳守指示を自動付与する |
| `--max-depth <n>` | 正の整数 | `1` | 再帰呼び出しの最大深さ。現在の `AGENT_COLLAB_DEPTH` が `<n>` 以上なら実行前にエラー終了する |
| `--dry-run` | なし | オフ | 実 CLI を起動せず、判定結果（host / peer / mode / depth）と実行コマンドを標準出力に表示して終了コード `0` で終了する（対象 CLI バイナリの存在チェックはスキップする） |
| `-h`, `--help` | なし | — | 使い方を表示して終了する |

#### ホスト自動判別ルール（`--peer auto`）

環境変数のみで決定的に判別する（親プロセス探索は行わず、判別不能なシェルからの呼び出し時は明示指定を促す）:

1. `AGENT_COLLAB_HOST` が `claude` または `agy` ならそれを優先（`claude` → 呼び出し先は `agy`、`agy` → 呼び出し先は `claude`）
2. `CLAUDECODE` / `CLAUDE_CODE_ENTRYPOINT` / `CLAUDE_PROJECT_DIR` のいずれかが非空ならホストは `claude` → 呼び出し先は `agy`
3. `ANTIGRAVITY_AGENT` / `ANTIGRAVITY_CLI` / `ANTIGRAVITY_CONVERSATION_ID` / `AGY_SESSION_ID` / `GEMINI_CLI` のいずれかが非空ならホストは `agy` → 呼び出し先は `claude`
4. 上記すべてに該当しない場合: `--peer auto` のときは推測で片方を選ばず、終了コード `2` で `--peer claude` または `--peer agy` の明示指定を求める。`--peer claude` / `--peer agy` が明示指定されているときはエラーにせず、ホスト名（`--dry-run` の `host` 出力および子プロセスの `AGENT_COLLAB_ORIGIN`）を `unknown` とする

#### 呼び出し先 CLI へのマッピング

| `--mode` | `claude` CLI へのマッピング | `agy` CLI へのマッピング |
|---|---|---|
| `readonly`（既定） | `claude --permission-mode plan --disallowedTools Edit,Write,MultiEdit,NotebookEdit -p <prompt>` | `agy --mode plan --sandbox -p <prompt>` |
| `edit` | `claude --permission-mode acceptEdits -p <prompt>` | `agy --mode accept-edits --sandbox -p <prompt>` |
| `yolo` | `claude --dangerously-skip-permissions -p <prompt>` | `agy --dangerously-skip-permissions -p <prompt>` |

> 備考:
> - `agy -p` は標準入力を無視する仕様のため、プロンプトはコマンドライン引数として渡す。
> - `claude -p` も引数渡しに統一し、`--disallowedTools` 等の可変長オプションがプロンプトを誤消費しないよう `-p <prompt>` を末尾に配置する。また、プロンプト先頭が `-` で始まる場合はオプション誤認を防ぐため先頭に半角スペースを 1 文字補う（`--hide-acceptance` 指定時は非ハイフンの制約ヘッダが先頭に付く）。
> - 呼び出し時に環境変数 `AGENT_COLLAB_DEPTH=$((current_depth + 1))` と `AGENT_COLLAB_ORIGIN=<host>` を子プロセスに渡す。親セッションからの誤判別（`--max-depth` を 2 以上に緩和した場合を含む）や `--cwd` 指定時の別リポジトリ干渉を防ぐため、ホスト判別用・セッション干渉用の環境変数（`AGENT_COLLAB_HOST`・`CLAUDECODE`・`CLAUDE_CODE_ENTRYPOINT`・`CLAUDE_PROJECT_DIR`・`ANTIGRAVITY_AGENT`・`ANTIGRAVITY_CLI`・`ANTIGRAVITY_CONVERSATION_ID`・`AGY_SESSION_ID`・`GEMINI_CLI`）をすべて unset して起動する。

#### 終了コード

- `0`: 正常終了（呼び出し先 CLI が 0 で終了、または `--help` / `--dry-run` 完了）
- `2`: 引数エラー（`--continue` と `--resume` の同時指定・不正な値・存在しない `--cwd` / `--prompt-file` 等）・プロンプト未指定・ホスト判別不能
- `3`: 再帰呼び出し上限超過（`AGENT_COLLAB_DEPTH >= max_depth`）
- `4`: 対象 CLI バイナリ（`claude` または `agy`）が PATH 上に見つからない（`--dry-run` 時はチェックしない）
- その他非 0: 呼び出し先 CLI の終了コードをそのまま返す

### 4. `dev-workflow` 併用規約（`references/dev-workflow-collab.md`）

既存の `dev-workflow` を変更せず、ユーザーが「もう一方のエージェントでレビュー / 実装して」と指示した場合に適用する規約:

- **クロスドキュメントレビュー（`doc-reviewer` 相当）**: `--mode readonly` で実行。`task-docs` の観点（[docs-roles]・[docs-secrets]・[docs-ac]・[docs-impl-review-points]）と `design.md`・レビュー対象パスをプロンプトに含める。毎回新規セッション（`--continue` なし）で起動する
- **クロスコードレビュー（`code-reviewer` 相当）**: `--mode readonly` で実行。`code-review` の観点（[review-points]・[review-secrets]・[review-exclusions]・[review-output]）と `design.md` / `acceptance.md`（あれば）/ `impl.md`・ベースコミット・変更ファイル一覧を渡す。毎回新規セッションで起動する
- **クロス実装（`implementer` 相当）**:
  - `--mode edit --hide-acceptance` で実行し、`design.md` と `impl.md` のみを渡す
  - **受け入れ要件隔離の注意点**: `peer.sh` 経由で直接作業ツリーを触らせると、VM（`sandbox.sh`）や Claude Code の `implementer` frontmatter に登録する `acceptance-guard.sh` hook のようなサブエージェント単位の機械的隔離が効かないケースがある。したがって、`dev-workflow` の通常フローで強い隔離が必要な場合は Claude Code 側なら `sandbox.sh` を優先し、`peer.sh --hide-acceptance` を使う場合は「プロンプト上の隔離 + 実行後の `git diff` 確認（`acceptance` / `docs/` / 設定ファイルへの意図しない変更がないかメインが検証）」を必須とする
  - 同一タスク内の修正ループでは `--continue` または `--resume <id>` で会話を引き継ぐ（戻し方は `dev-workflow` の [dev-step-return] と同じく `design.md` の言葉に言い換える）

### 5. タスク引き継ぎプロトコル（`references/handoff.md`）

Claude Code ↔ Antigravity 間で同一タスクを途中引き継ぎするための手順:

- **引き継ぎ元のチェックリスト**:
  1. 会話だけで決まった仕様を `design.md` の決定事項へ転記する
  2. `impl.md` に現在の到達段階・未着手項目・未コミット変更の意図・直近の検証結果・（`sandbox.sh` 利用中なら）VM 状態（`create` / `prepare` / `collect` 済みか）を記録する
  3. 秘匿値の実値が文書・未コミット差分に含まれていないか確認する（[docs-secrets]）
  4. 引き継ぎ用の短いサマリ（タスク文書ディレクトリパス・現在段階・次に取るアクション・ブランチ名）を出力する
- **引き継ぎ先のチェックリスト**:
  1. `design.md` / `acceptance.md`（メイン時・あれば）/ `impl.md` を読む
  2. `git status` と `git diff --stat` で作業ツリーの現状を確認する
  3. `.claude/` と `.agents/` のパス差を吸収する（スキル・エージェント定義は存在する側を読む。両方ある場合は作業中ツールのディレクトリを優先しつつ内容の差分に注意する）
  4. `sandbox.sh` が導入されたプロジェクトで VM 作成済みの場合: VM 内は Claude Code 実行環境なので、Antigravity がメインになっても `sandbox.sh prepare / run / collect` はホスト側コマンドとしてそのまま継続利用できる（ただしネットワーク・Docker アクセスが必要なため `BypassSandbox: true` の単独コマンドで実行する）

## 決定事項

| ID | 決定日 | 内容 | 理由 |
|---|---|---|---|
| D1 | 2026-12-20 | 協業スコープは「CLI 相互呼び出し（CC ↔ AGY）」「`dev-workflow` ロール併用」「同一タスクのセッション横断引き継ぎ」の 3 点すべてを含める | 呼び出した側（CC / AGY）にかかわらず、相談・レビュー・実装・途中引き継ぎを一貫して行えるようにするため |
| D2 | 2026-12-20 | もう一方のエージェントには相談・レビューだけでなく実装・ファイル編集も含めてフルで双方向委譲可能にする | 双方向でどの工程も任せられるようにするため |
| D3 | 2026-12-20 | 既存の `dev-workflow`（および他スキル・hooks・agents・scripts）は変更せず、独立した新規スキルのみ追加する（リポジトリ規約上必要な `README.md` / `README.ja.md` の一覧追記のみ行う） | 既存の安定したワークフロー規約への影響を避け、協業機能をオプトインで導入できるようにするため |
| D4 | 2026-12-20 | 新規スキル名は `agent-collab` とする | 協業の意図が明確で、将来の拡張もしやすいため |
| D5 | 2026-12-20 | スキル内に CLI ラッパースクリプト `scripts/peer.sh` を同梱する | CC / AGY の CLI フラグ差異吸収・再帰呼び出し防止・権限モード切替・セッション継続を機械的に保証するため |
| D6 | 2026-12-20 | 呼び出し時の既定権限モードは `readonly`（読み取り専用）とし、編集・実装委譲時のみ明示的に `edit`（または `yolo`）へ切り替える | 意図しないファイル書き換えを防ぎ、安全なデフォルトを保つため |

## 未決事項

なし

## 前提

- リポジトリ規約は [CLAUDE.md](../../CLAUDE.md) と [AGENTS.md](../../AGENTS.md) に従う
- このリポジトリは ADR 運用（`docs/adr/`）を採用していないため、`[dev-step-adr]` は対象外
- 既存の見出し ID 参照整合は `bash hooks/heading-id-check.sh --check` で確認する（ただし `heading-id-check.sh` の既定スキャン対象はワークフロー 4 スキル等のため、`agent-collab/` 内の参照切れも手動で `git grep` 確認する）
