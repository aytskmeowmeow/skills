# Agent Collaboration — 全体規約

Claude Code と Antigravity のどちらがメインであっても、もう一方のエージェント（以下「ピアエージェント」）と安全かつ一貫して協業するための基本規約。

## 1. 基本原則

- **主導権は呼び出された側（メイン）が持つ**: ユーザーが話しかけた側のエージェントが最終責任を持ち、ピアの意見・レビュー・実装結果を検証して統合する
- **既定は読み取り専用（`--mode readonly`）**: 相談・設計議論・セカンドオピニオン・レビューはファイル変更を許可しないモードで行う。コード編集や実装を委譲するときのみ明示的に `--mode edit` を使う
- **無限再帰の防止**: ピアからさらに元のエージェントを呼び戻すループ（CC → AGY → CC → ...）を禁止する。`scripts/peer.sh` が環境変数 `AGENT_COLLAB_DEPTH` で機械的にブロックする（既定上限 `1`）
- **秘匿値・環境変数の実値を渡さない**: ピアへのプロンプトや一時ファイルに API キー・トークン・パスワード・環境変数の実値を含めない（[docs-secrets]）
- **勝手な git 書き込み・破壊的操作を禁止する**: ピアに `git commit` / `git push` / `git reset --hard` / `git checkout --` / `gh` 書き込みを実行させない。プロンプトにも「git への書き込みは禁止」と明記する

## 2. `scripts/peer.sh` の使い方

ピアの呼び出しは原則としてスキル同梱の `scripts/peer.sh` を通して行う。ホスト自動判別・CLI フラグ変換・再帰防止・環境変数クリーンアップを一括で担保できる。

### 基本構文

```bash
bash <agent-collab のディレクトリ>/scripts/peer.sh [options] --prompt-file <一時ファイルの絶対パス>
```

- スキルディレクトリの代表例:
  - リポジトリ直接登録時: `~/skills/agent-collab/scripts/peer.sh`
  - プロジェクト配置時: `.claude/skills/agent-collab/scripts/peer.sh` または `.agents/skills/agent-collab/scripts/peer.sh`
- 長文・複数行のプロンプトは **リポジトリ外の一時ファイル**（例: `/tmp/peer-prompt.md` やセッションの scratchpad）に書いて `--prompt-file` で渡す（リポジトリ内に書くと未追跡ファイルとして混入する）
- 短文は `--prompt "..."` または標準入力パイプでも渡せる

### 主要オプション

| オプション | 既定値 | 用途 |
|---|---|---|
| `--peer <auto\|claude\|agy>` | `auto` | 呼び出し先。`auto` は環境変数からホストを判別し、もう一方を選ぶ（判別不能時は終了コード `2`） |
| `--mode <readonly\|edit\|yolo>` | `readonly` | 権限モード（下の表を参照） |
| `--prompt-file <path>` | — | プロンプトファイル（`--cwd` 指定時も呼び出し元のカレントディレクトリ基準で読む） |
| `--prompt <text>` | — | インラインプロンプト（`--prompt-file` と同時指定不可） |
| `--cwd <dir>` | カレント | ピア CLI を実行する作業ディレクトリ |
| `--model <model>` | ピア既定 | モデル指定を透過渡し |
| `--effort <level>` | 未指定 | `agy` の推論レベル（`none\|low\|medium\|high\|xhigh\|max`）。`claude` 指定時は警告を出して無視 |
| `--agent <name>` | 未指定 | ピア側のサブエージェント定義名を指定 |
| `--continue` | オフ | 直前の会話を継続（`-c`）。`--resume` と同時指定不可 |
| `--resume <id>` | 未指定 | 指定セッション/会話 ID を再開（`claude`: `--resume`、`agy`: `--conversation`）。`--continue` と同時指定不可 |
| `--output-format <text\|json>` | `text` | 出力形式（会話 ID を取得して再利用したいときは `json` を使う） |
| `--timeout <duration>` | 未指定 | `agy` の `--print-timeout`（例: `300s`）。`claude` 指定時は stderr に案内を出して無視 |
| `--hide-acceptance` | オフ | クロス実装向け。プロンプト先頭に受け入れ要件非閲覧の厳守指示を自動付与する |
| `--max-depth <n>` | `1` | 再帰呼び出しの最大深さ。`AGENT_COLLAB_DEPTH >= n` なら終了コード `3` で停止 |
| `--dry-run` | オフ | 実 CLI を起動せず判定結果と実行コマンドを表示（バイナリ存在チェックはスキップ） |

### 権限モードの選定基準

| モード | `claude` CLI マッピング | `agy` CLI マッピング | 使う場面 |
|---|---|---|---|
| `readonly`（既定） | `claude --permission-mode plan --disallowedTools Edit,Write,MultiEdit,NotebookEdit -p <prompt>` | `agy --mode plan --sandbox -p <prompt>` | 設計相談・セカンドオピニオン・ドキュメントレビュー・コードレビュー・調査 |
| `edit` | `claude --permission-mode acceptEdits -p <prompt>` | `agy --mode accept-edits --sandbox -p <prompt>` | 実装・バグ修正・リファクタリング・テスト作成の委譲 |
| `yolo` | `claude --dangerously-skip-permissions -p <prompt>` | `agy --dangerously-skip-permissions -p <prompt>` | Docker Sandboxes VM 等の使い捨て隔離環境で完全自動実行するときのみ |

> `edit` モードでピアに編集させた後は、メインが必ず `git status` と `git diff` を確認し、範囲外の変更（設定ファイル・ドキュメント・受け入れテスト等）や秘匿値の混入がないことを確かめる。

### 終了コードの意味と対処

| コード | 意味 | 対処 |
|---|---|---|
| `0` | 正常終了 | 出力を確認して結果を取り込む |
| `2` | 引数エラー・プロンプト未指定・ホスト判別不能 | オプションを見直す。手動シェル等で判別不能なら `--peer claude` または `--peer agy` を明示する |
| `3` | 再帰呼び出し上限超過 | ピアの中からさらにピアを呼ぼうとしている。親側へ回答を返す |
| `4` | 対象 CLI（`claude` / `agy`）が PATH に見つからない | ユーザーに対象 CLI の導入・PATH 設定を確認してもらう |
| その他非 0 | 対象 CLI 自身のエラー | stderr（認証切れ・ネットワーク制限・モデル名誤り等）を確認する |

## 3. ホスト別の実行・サンドボックス注意点

### Antigravity がメインで Claude Code（`claude`）を呼ぶとき

- **サンドボックス制限に注意**: Antigravity の標準サンドボックス（`BypassSandbox: false`）は外部ネットワークおよび `~/.claude/` 等のホームディレクトリ認証情報へのアクセスを遮断する。そのため `claude` CLI の実行がネットワークや権限エラーで失敗する場合は、`peer.sh` 呼び出しの**単独コマンドのみ**を `BypassSandbox: true` で再実行する（準備ファイル作成や `git diff` 確認など他のステップとは `;` / `&&` で繋がない）
- **コマンド形状の注意**: ユーザーが「毎回許可」しやすいよう、`peer.sh` はコマンド置換（`$(...)`）やパイプを混ぜず `bash <path>/peer.sh --peer claude --mode ... --prompt-file <abs-path>` の単純な単独コマンドで実行する
- **PATH の注意**: `claude` が `~/.local/bin` や nvm / Homebrew 配下にあり非対話シェルで見つからない場合は、終了コード `4` が返るためユーザーに PATH 設定を確認する

### Claude Code がメインで Antigravity（`agy`）を呼ぶとき

- **認証・ネットワーク制限**: Claude Code のサンドボックスやネットワーク制限が有効な環境では、`agy` の API 通信やローカル CLI サーバー接続がブロックされることがある。失敗した場合はユーザーに許可を求めてサンドボックス外で単独実行する
- **タイムアウト設定**: `agy` の応答が長引きそうなレビューや実装委譲では `--timeout 300s`（またはタスク規模に応じた値）を指定し、バックグラウンド実行で待つ
- **モデル / 推論レベルの指定**: 深い設計相談・レビューには `--effort high`、軽量な確認には `--effort low` / `medium` を明示指定できる

## 4. プロンプト作成のチェックリスト

ピアへ渡すプロンプトには必ず次を含める:

1. **役割と目的**: 相談・レビュー・実装のどれか、何を返してほしいか（出力形式）
2. **前提と参照パス**: 読むべきファイル（リポジトリルートからの相対パス、または絶対パス）
3. **制約**:
   - `readonly` 時: 「ファイルを編集しないこと。git / gh に書き込まないこと」
   - `edit` 時: 「指定範囲外を変更しないこと。git commit / push / 破壊的操作をしないこと」
   - 共通: 「環境変数・secret の実値を書かないこと。dotenv 系ファイルを開かないこと」「さらに別エージェント（`claude` / `agy` / `peer.sh`）を呼び出さないこと」
4. **出力の簡潔さ**: 結論・根拠（ファイルパスや行・節名）・残る疑問を日本語で返すよう指定する
