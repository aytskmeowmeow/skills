# impl.md — agent-collab スキル

## 実装状況

| 項目 | 状態 | 確認した事実 |
|---|---|---|
| `agent-collab/SKILL.md` 作成（薄い entry point・TRIGGER/SKIP・実行手順） | 完了 | 35 行の薄い entry point として作成済み |
| `agent-collab/references/rules.md` 作成（全体規約・ホスト判別・権限モード・再帰防止・秘匿値・勝手な commit/push 禁止・サンドボックス注意） | 完了 | `design.md` FR-1〜FR-4 / NFR-4 の規約を記載済み |
| `agent-collab/references/dev-workflow-collab.md` 作成（`dev-workflow` 非侵襲併用・クロスレビュー / クロス実装ガイド） | 完了 | クロス `doc-reviewer` / `code-reviewer` / `implementer` 手順と受け入れ要件隔離注意を記載済み |
| `agent-collab/references/handoff.md` 作成（CC ↔ AGY 間の同一タスク引き継ぎプロトコル） | 完了 | 引き継ぎ元/先チェックリスト・`.claude/` vs `.agents/` 吸収・`sandbox.sh` 継続手順を記載済み |
| `agent-collab/scripts/peer.sh` 作成（bash 3.2 互換 CLI ラッパー + 実行権限付与） | 完了 | `/bin/bash -n` 通過・`test -x` 通過・UTF-8 可読なシングルクォート出力対応 |
| `README.md` / `README.ja.md` のスキル一覧表へ 1 行ずつ追記 | 完了 | 英語版・日本語版ともに 1 行追記済み（既存ワークフロー・hooks・agents・scripts は非改変） |
| 検証実施（構文チェック・`--dry-run` / スタブ網羅テスト・見出し ID 整合チェック） | 完了 | `test-peer.sh` 79/79 PASS（全 9 環境変数 unset・8 進数先頭ゼロ拒否・空文字オプション拒否・`CDPATH`/ハイフンおよび `-` 単文字ファイル名・相対 `PATH` + `--cwd` 時の終了コード `4` 含む）、`heading-id-check.sh --check` 問題なし、参照見出し ID 9 種すべて実在確認、`git status` で変更対象限定を確認 |

## 構成

| ファイル | 役割 |
|---|---|
| `agent-collab/SKILL.md` | 薄い entry point（25〜35 行）。frontmatter（`name` / `description` に TRIGGER / SKIP）・目的・参照先一覧・実行手順 |
| `agent-collab/references/rules.md` | 協業の基本規約。呼び出し側判別、`scripts/peer.sh` の使い方とモード選定基準、再帰呼び出し防止（`AGENT_COLLAB_DEPTH`）、秘匿値露出禁止・git 破壊操作および勝手な commit/push 禁止、Antigravity / Claude Code それぞれのサンドボックス・権限承認の注意点 |
| `agent-collab/references/dev-workflow-collab.md` | 既存 `dev-workflow` を変更せずに併用するガイド。クロス `doc-reviewer` / クロス `code-reviewer` / クロス `implementer` の起動コマンド・プロンプト構成・受け入れ要件隔離の注意点・修正ループでの会話継続手順 |
| `agent-collab/references/handoff.md` | Claude Code ↔ Antigravity 間で同一タスクを引き継ぐプロトコル。引き継ぎ元・引き継ぎ先のチェックリスト、`.claude/` と `.agents/` のパス差吸収、`sandbox.sh` の継続利用手順 |
| `agent-collab/scripts/peer.sh` | Claude Code (`claude`) / Antigravity (`agy`) 相互呼び出し用 bash 3.2 互換ラッパー。ホスト自動判別、再帰深さガード、モード別フラグ変換、`--hide-acceptance` ヘッダ付与、セッション継続、`--dry-run` を実装 |
| `README.md` | "Available Skills" 表に `agent-collab` を 1 行追記 |
| `README.ja.md` | 「スキル一覧」表に `agent-collab` を 1 行追記 |

## 技術的判断

1. **ホスト自動判別（`--peer auto`）の優先順位**:
   - 環境変数のみで決定的に判別する（親プロセス探索はシェル階層やテスト環境で挙動が不安定になるため行わない）。
   - ① `AGENT_COLLAB_HOST`（`claude` | `agy`）が設定されていれば最優先
   - ② `CLAUDECODE` / `CLAUDE_CODE_ENTRYPOINT` / `CLAUDE_PROJECT_DIR` のいずれかが非空なら `host=claude` → `peer=agy`
   - ③ `ANTIGRAVITY_AGENT` / `ANTIGRAVITY_CLI` / `ANTIGRAVITY_CONVERSATION_ID` / `AGY_SESSION_ID` / `GEMINI_CLI` のいずれかが非空なら `host=agy` → `peer=claude`
   - ④ 上記すべて未設定なら、`--peer auto` のときは推測せず終了コード `2` で `--peer` 明示指定を求める。`--peer claude` / `--peer agy` 明示指定時はエラーにせず `host=unknown` とする
   - 理由: Antigravity 実環境では `ANTIGRAVITY_AGENT` / `ANTIGRAVITY_CONVERSATION_ID` が設定され、Claude Code では `CLAUDECODE` 等が設定されるため、環境変数だけで高速かつテスト可能に判別できる。
2. **プロンプト受け渡しとオプション配置順**:
   - `agy -p` は標準入力を無視する仕様のため、`claude` / `agy` いずれもファイルまたは標準入力から読み取った文字列を `-p "$prompt"` として引数渡しに統一する。
   - `--prompt-file` の読み込みは `--cwd` 切り替え前（呼び出し元のカレントディレクトリ基準）で行う。
   - `--hide-acceptance` 指定時はプロンプト先頭に受け入れ要件非閲覧の厳守ブロックを連結する。先頭が `-` で始まるプロンプトはオプション誤認を避けるため先頭に半角スペースを 1 文字補う。
   - オプション配列では `--disallowedTools "Edit,Write,MultiEdit,NotebookEdit"` 等を `-p "$prompt"` より前に配置し、可変長引数パーサーがプロンプトを誤消費しないようにする（`design.md` のマッピング表と一致）。
3. **子プロセス環境変数のクリーンアップ**:
   - 子プロセス実行時は `AGENT_COLLAB_DEPTH=$((current_depth + 1))` と `AGENT_COLLAB_ORIGIN="$host"`（判別不能かつ `--peer` 明示時は `unknown`）を設定する。
   - 親ホスト由来の環境変数によるネスト誤判別（`--max-depth` を 2 以上に緩和した場合を含む）や `--cwd` 指定時の別リポジトリ干渉を防ぐため、`claude` / `agy` いずれの呼び出し時も `AGENT_COLLAB_HOST`・`CLAUDECODE`・`CLAUDE_CODE_ENTRYPOINT`・`CLAUDE_PROJECT_DIR`・`ANTIGRAVITY_AGENT`・`ANTIGRAVITY_CLI`・`ANTIGRAVITY_CONVERSATION_ID`・`AGY_SESSION_ID`・`GEMINI_CLI` をすべて unset して起動する。
4. **macOS bash 3.2 互換と安全設計**:
   - `set -euo pipefail` を使いつつ、bash 3.2 で空配列展開が unbound variable にならないよう `${arr[@]+"${arr[@]}"}` 構文を使用する。連想配列は使わない。
   - `--continue` と `--resume` の同時指定、`--max-depth` の非正整数、存在しない `--cwd` / `--prompt-file` は実行前に終了コード `2` で拒否する。
   - `--dry-run` 時は対象 CLI バイナリが未導入の環境でもコマンド組み立てを検証できるよう、バイナリ存在チェック（終了コード `4`）をスキップして終了コード `0` で終了する。
   - `--cwd` 指定時はサブシェル `( cd "$cwd" && ... )` でディレクトリを切り替える（`peer.sh` 内の後続処理や相対パス参照に影響させないため）。
5. **見出し ID 参照の整合**:
   - `agent-collab/` は新規独立スキルであり、既存 `dev-workflow`・`task-docs`・`code-review` の見出し ID（`[docs-roles]`・`[docs-secrets]`・`[docs-ac]`・`[docs-impl-review-points]`・`[review-points]`・`[review-secrets]`・`[review-exclusions]`・`[review-output]`・`[dev-step-return]` 等）を参照するのみで新規定義はしない。実在する ID だけを使い、`git grep` で存在確認を行う。

## 検証方法

運用ルート（[dev-route-ops]）のため、実装後に以下をメインが実行して結果を本ファイルに記録する:

1. **シェルスクリプト構文・実行権限チェック**: `bash -n agent-collab/scripts/peer.sh` が終了コード `0` であり、`test -x agent-collab/scripts/peer.sh` が真であること
2. **`peer.sh` 動作検証（`--dry-run`・スタブ実行・エラー系）**:
   - ヘルプ表示: `-h` / `--help` が終了コード `0` で使い方を表示すること
   - ホスト自動判別: `AGENT_COLLAB_HOST=claude` → `peer=agy`、`AGENT_COLLAB_HOST=agy` → `peer=claude`、`CLAUDECODE=1` → `peer=agy`、`ANTIGRAVITY_AGENT=1` → `peer=claude`、`GEMINI_CLI=1` → `peer=claude`、環境変数なし（`env -i PATH="$PATH"`）→ `--peer auto` は終了コード `2`、`--peer claude` 明示時は `host=unknown` で終了コード `0`
   - モード変換: `--mode` 省略時に `readonly` になること、および `readonly` / `edit` / `yolo` それぞれで `claude` / `agy` のコマンド列と配置順が `design.md` のマッピング表と一致すること
   - プロンプト入力経路: `--prompt` / `--prompt-file`（`--cwd` 同時指定時に呼び出し元基準の相対パスで読めること含む）/ stdin パイプ、先頭 `-` プロンプトの安全処理、`--hide-acceptance` の自動ヘッダ付与
   - セッション継続・オプション透過: `--continue`、`--resume <id>`、`--model`、`--agent`、`--output-format`、`--cwd`、および `agy` 時の `--effort` / `--timeout` 透過
   - 子プロセス環境変数の実検証: 一時ディレクトリに `claude` / `agy` スタブスクリプトを配置して `PATH` 先頭に通し、子プロセスへ `AGENT_COLLAB_DEPTH`（次深さ）と `AGENT_COLLAB_ORIGIN` が渡ること、および `claude` / `agy` いずれの呼び出しでも親由来の判別・セッション干渉用環境変数 9 種（`AGENT_COLLAB_HOST` / `CLAUDECODE` / `CLAUDE_CODE_ENTRYPOINT` / `CLAUDE_PROJECT_DIR` / `ANTIGRAVITY_*` / `AGY_SESSION_ID` / `GEMINI_CLI`）が unset されることを確認すること
   - `claude` 非対応オプションの扱い: `--peer claude` で `--effort` / `--timeout` を指定したとき、stderr に案内を出してコマンドにはフラグを付与せず正常終了すること
   - 異常系ガード:
     - `AGENT_COLLAB_DEPTH=1`（既定 `--max-depth 1`）で終了コード `3`
     - `AGENT_COLLAB_DEPTH=1 --max-depth 2` で通過し次深さが `2` になること
     - `--continue` と `--resume` 同時指定で終了コード `2`
     - 存在しない `--cwd` / `--prompt-file` で終了コード `2`
     - 存在しないバイナリ（`PATH` から除外して非 `--dry-run` 実行）で終了コード `4`（同条件で `--dry-run` なら終了コード `0`）
     - 無効な `--mode` / `--peer` / `--output-format` / `--max-depth 0` / プロンプト未指定で終了コード `2`
3. **見出し ID 整合チェック**:
   - `bash hooks/heading-id-check.sh --check` が終了コード `0` であること
   - `agent-collab/` 内で参照している `[dev-*]` / `[docs-*]` / `[review-*]` / `[commit-*]` ID がすべて実在する定義と一致することを `git grep` で確認すること
4. **既存ファイル非改変の確認**:
   - `git status` / `git diff --stat` で変更対象が `docs/agent-collab/`・`agent-collab/`・`README.md`・`README.ja.md` のみであること
5. **ユーザー環境での実呼び出し確認（コミット後に任意確認を案内）**:
   - 実機での `claude -p` / `agy -p` のライブ往復は認証・ネットワークを伴うため、コミット後に動作確認コマンドをユーザーへ案内する

## 既知の制約・未解決の疑問

- `peer.sh` 経由でクロス実装（`--mode edit --hide-acceptance`）を行う場合、Docker Sandboxes（`sandbox.sh`）のような OS レベルのファイル除外は行われない（プロンプト制約 + 実行後のメインによる `git diff` 確認で補完する）。強い隔離が必要な場合は `sandbox.sh` を併用する。
- `--effort` / `--timeout` は `agy` 専用とし、`claude` 指定時は `timeout` コマンド等の外部ツールに依存せず stderr に警告・案内を出して無視する仕様とする。

## レビュー指摘と対応

### レビュー第 1 回(2026-12-20、ドキュメント)

| # | 区分 | 指摘要約 | 対応と理由 | 状態 |
|---|---|---|---|---|
| 1 | 仕様乖離 | ホスト自動判別の `GEMINI_` 系環境変数と親プロセス探索対象が `design.md` と `impl.md` で不一致 | 環境変数のみで決定的に判別する方式に統一（`GEMINI_CLI` を含め、親プロセス探索を廃止）し、`design.md` と `impl.md` を一致させた | 対応済み |
| 2 | 記述漏れ | 親プロセス探索があると `env -i` 検証で終了コード `2` にならない | #1 で親プロセス探索を廃止したため、`env -i` で決定的に終了コード `2` を検証できるよう解消 | 対応済み |
| 3 | 仕様乖離 | `readonly` 時の `claude` フラグ配置順が `design.md` の表と `impl.md` 技術的判断 2 で不一致 | `design.md` のマッピング表を `-p <prompt>` 末尾配置に統一し、`impl.md` と一致させた | 対応済み |
| 4 | 仕様乖離 | `AGENT_COLLAB_HOST` / `CLAUDE_CODE_ENTRYPOINT` の unset が `design.md` に未記載 | `design.md` 仕様 3 備考に両環境変数の unset を明記した | 対応済み |
| 5 | 記述漏れ | `--dry-run` 時にバイナリ存在チェックをスキップする前提が `design.md` / `impl.md` に未明記 | `design.md`（オプション表・終了コード）と `impl.md`（技術的判断 4・検証方法 2）に明記した | 対応済み |
| 6 | 仕様乖離 | `--continue` と `--resume` の排他が `design.md` に未記載 | `design.md` オプション表・終了コードに同時指定不可（終了コード `2`）を追記した | 対応済み |
| 7 | 網羅漏れ | 検証方法 2 に `--effort` / `--timeout` の `claude` 指定時、不正 `--cwd` / `--prompt-file`、`-h` / `--help` が不足 | 検証方法 2 に上記 3 項目をすべて明記した | 対応済み |
| 8 | 記述漏れ | `impl.md` 構成表の `rules.md` 役割に「勝手な commit/push 禁止」が抜け | 構成表の `rules.md` 行に「勝手な commit/push 禁止」を追記した | 対応済み |
| 9 | 記述漏れ | `impl.md` 実装状況がチェックボックスのみで「状態（未着手/進行中/完了）と確認した事実」の欄がない | 項目・状態・確認した事実の表形式へ変更した | 対応済み |

### レビュー第 2 回(2026-12-20、ドキュメント)

| # | 区分 | 指摘要約 | 対応と理由 | 状態 |
|---|---|---|---|---|
| 1 | 網羅漏れ | 子プロセス環境変数（`AGENT_COLLAB_ORIGIN`・`AGENT_COLLAB_HOST` unset・`CLAUDECODE`/`CLAUDE_CODE_ENTRYPOINT` unset）の検証が検証方法 2 から抜け | 一時ディレクトリのスタブスクリプトを使った実環境変数検証を検証方法 2 に追加した | 対応済み |
| 2 | 記述漏れ | `--peer` 明示指定かつ環境変数未設定時の `$host`（`AGENT_COLLAB_ORIGIN` / `--dry-run` 出力）が未定義 | `host=unknown`（エラーにしない）と定め、`design.md` 仕様 3 と `impl.md` 技術的判断 1・3 および検証方法 2 に追記した | 対応済み |
| 3 | 網羅漏れ | `test -x` 実行権限チェック・`--mode` 省略時 `readonly`・無効 `--output-format` で終了コード `2` が検証方法から抜け | 検証方法 1・2 に 3 点すべて追記した | 対応済み |
| 4 | 記述漏れ | サブシェル `cd` の保護対象表記が不正確、`--prompt-file` の読み込み基準（`cd` 前後）が未明記 | `peer.sh` 自身の後続処理保護へ表現を修正し、`--prompt-file` は `cd "$cwd"` 前に呼び出し元基準で読む旨を `design.md` と `impl.md` に明記した | 対応済み |
| 5 | 記述過剰 | `既知の制約` に `design.md` に無い CLI フラグ事情の断定表現がある | `design.md` の範囲に合わせた記述へ修正した | 対応済み |

### レビュー第 1 回(2026-12-20、コード)

| # | 区分 | 指摘要約 | 対応と理由 | 状態 |
|---|---|---|---|---|
| 1 | 3. バグ・エッジケース / 1. 外部仕様遵守 | `peer=agy` 時に `CLAUDECODE` 等が unset されず、`peer=claude` 時に `CLAUDE_PROJECT_DIR` や `ANTIGRAVITY_*` が残留する | `claude` / `agy` いずれの呼び出しでも親由来の判別・セッション干渉用環境変数 9 種すべてを unset するよう `peer.sh` を修正し、`design.md`・`impl.md` にも反映した | 対応済み |
| 2 | 3. バグ・エッジケース | `AGENT_COLLAB_DEPTH` に `08` や `010` の先頭ゼロが入ると bash 算術展開が 8 進数評価してクラッシュ／減算する | バリデーションを `^(0\|[1-9][0-9]*)$` へ厳格化し先頭ゼロを終了コード `2` で拒否するよう修正した | 対応済み |
| 3 | 3. バグ・エッジケース | `--prompt-file ""` / `--resume ""` / `--cwd ""` 等で空文字列がすり抜けて排他・未指定チェックが破れる | パース時に `require_nonempty_arg` で空文字列を終了コード `2` で拒否するよう修正した | 対応済み |
| 4 | 3. バグ・エッジケース | `cd "$cwd"` に `CDPATH=` / `--` が無く、`cat "$prompt_file"` にも `--` が無いためハイフン始まりパスや `CDPATH` で誤動作する | `cat -- "$prompt_file"` と `CDPATH= cd -- "$cwd"` に修正した | 対応済み |
| 5 | 2. impl.md との整合 | `impl.md` 実装状況表に `SKILL.md` を「34 行」と記載したが実物は 35 行 | `impl.md` の記載を「35 行」に修正した | 対応済み |
| 6 | 5. 保守性・可読性 | `dev-workflow-collab.md` / `design.md` の「Claude Code 専用 `acceptance-guard.sh`」表記が `acceptance-guard.sh` 本体の両対応仕様と誤読される | 「Claude Code の `implementer` frontmatter に登録する `acceptance-guard.sh` hook のようなサブエージェント単位の機械的ブロック」へ表現を改めた | 対応済み |

- lint 化の候補: `CLAUDE.md`（見出し ID 整合） / `hooks/heading-id-check.sh` の `skills-repo` モード参照スキャン対象にリポジトリ直下の他スキル（`agent-collab/` 等、`archive/` 除外）も含める / 新規スキルからの既存見出し ID 参照切れを手動 `git grep` ではなく自動検出できるようにするため
- lint 化の候補: シェルスクリプト保守規約 / `shellcheck` による静的解析導入 / `hooks/*.sh`・`scripts/*.sh`・`agent-collab/scripts/peer.sh` での引用漏れ・未定義変数・オプション終端漏れを機械的に防ぐため

### レビュー第 2 回(2026-12-20、コード)

| # | 区分 | 指摘要約 | 対応と理由 | 状態 |
|---|---|---|---|---|
| 1 | 3. バグ・エッジケース | `cat -- "$prompt_file"` はファイル名が `-` 単文字のとき標準入力と誤認する | `cat < "$prompt_file"` の入力リダイレクトへ修正した | 対応済み |
| 2 | 3. バグ・エッジケース | `--cwd` 前に `command -v` を実行しているため相対 `PATH` 指定時に `cd` 後で終了コード `127` になる | `run_peer` 関数に切り出し、`CDPATH= cd -- "$cwd"` の後に `command -v` を行うよう修正した | 対応済み |

- lint 化の候補: なし（第 1 回と同じ 2 件のみのため重複省略）

### レビュー第 3 回(2026-12-20、コード)

- 指摘なし
- lint 化の候補: なし
