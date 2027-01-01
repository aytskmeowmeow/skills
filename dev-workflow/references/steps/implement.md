# 段階: 5. 実装

## 5. 実装 [dev-step-implement]

`implementer` に渡す。

### VM での起動(推奨: `.claude/scripts/sandbox.sh` を導入している場合)

`implementer` を Docker Sandboxes の VM の中で `.claude/scripts/sandbox.sh` を使って動かす。**Agent ツールでは起動しない**(受け入れ要件のある作業ツリーで動いてしまう)。`<タスク>` は文書のディレクトリ名(例: `23-user-auth`):

1. タスクの最初の委譲の前に `sandbox.sh create <タスク>`(VM を作り、必要に応じてランタイムを入れ、GitHub への通信を止める)。`sbx` が無いときは、ユーザーに導入と VM の中での `/login` を依頼する
2. 委譲のたびに `sandbox.sh prepare <タスク>`(今の作業ツリーから受け入れ要件と `spec-design.html` を除いて書き出し、規約スキルを写す)
3. 委譲プロンプトを `~/.cache/claude-sandbox/<タスク>/prompt.md` に書き(リポジトリの中に書くと、次の prepare で作業場所に書き出される)、`sandbox.sh run <タスク> <そのファイル>` を Bash のバックグラウンドで動かす。標準出力が implementer の報告
4. `sandbox.sh collect <タスク>` で変更を作業ツリーに取り込む
   - run の間、メインは implementer の範囲のファイルを変えない。同じ箇所を変えると collect が衝突で止まる(何も取り込まない)。prepare は、取り込んでいない変更があれば止まる(`--force` で捨てる)
   - 次のどれかに触れる変更が 1 つでもあれば、collect は何も取り込まない: 受け入れ要件のパス、どの階層の `.claude/`・`CLAUDE.md`・`CLAUDE.local.md`、ルートの `.mcp.json`、`docs/` の下の design.md・acceptance.md・impl.md・spec-design.html、`docs/adr/` の下(ADR)、シンボリックリンク。拒まれたら、prepare せずに `run --continue` で implementer にその変更を戻させてから collect し直す
5. PR がマージされたら `sandbox.sh rm <タスク>`。VM が壊れたら `sandbox.sh recreate <タスク>`(VM だけを作り直す。VM の中の会話は消えるので、次の run は `--continue` を付けずに引き継ぐ)

### サブエージェントツールでの起動(VM 未導入の環境)

Docker Sandboxes を使わない環境では、サブエージェントとして `implementer` を起動する:

- **Claude Code**: Agent ツールで `implementer` サブエージェントを起動する。`implementer.md` の frontmatter に登録した `acceptance-guard.sh` hook が受け入れ要件と `spec-design.html` へのアクセスを止める安全網となる。
- **Antigravity**: `.agents/agents/implementer.md`（または `define_subagent` + `invoke_subagent`）で `implementer` を起動する。Antigravity ではサブエージェント個別の frontmatter hook は無いため、より強い隔離が必要な場合は VM (`sandbox.sh`) を使うか、委譲プロンプトで受け入れ要件と `spec-design.html` の非閲覧を明示する。

### 委譲プロンプトに含めるもの

- design.md / impl.md のパス(リポジトリのルートからの相対パス)と「まず読め」
- 今回の範囲(impl.md の実装状況の項目)と、範囲外の変更をしないこと
- 戻りの場合は、直すべき点(下の「実装エージェントへの戻し方」の形)
- **秘匿値・環境変数の実値を含めない([docs-secrets])。** 環境変数を読むコードや環境変数に入る値を扱うタスクでは、次を明示する: 「環境変数の実値を JSDoc・コメント・テスト・mock・stories・コミットメッセージに書かない。テストのダミーは実値に寄せない `.example` ドメインにする。実値を推測して補わない」

実装エージェントの振る舞いはエージェント定義に書いてある(単体テストは自由に書く / impl.md は書かない / git に書き込まない / 疑問は仕様の言葉で返す)。

**1 タスク(1 issue)の中では同じ implementer の会話を使い続ける**(VM なら `run` に `--continue` を付けて続きを渡す。サブエージェントなら同じサブエージェントへメッセージを送る — Claude Code は Agent ツール、Antigravity は `send_message`)。コンテキストが膨らんだら、成果と未完了を報告させ、新しい会話で引き継ぐ。

実装エージェントの報告を受けたら、VM の場合は collect してから、メインが impl.md の実装状況を更新する。

**実装エージェントがテスト・仕様の誤りを指摘してきたら:** テストの誤りならメインが直す。仕様の誤りなら design.md の未決事項に上げる。

## 実装エージェントへの戻し方 [dev-step-return]

検証([dev-step-verify])の未達もレビュー([dev-step-review])の指摘も、**メインが design.md の言葉に言い換えてから**実装エージェントに渡す。

- 渡さないもの: テストの失敗メッセージ(期待値・実際の値)、テストコード、acceptance.md の文面、`spec-design.html` のガードレール観点、レビュー指摘のうち受け入れ要件を引用した部分
- 渡すもの: 「design.md の <節> の <要件> が満たされていない。<観測された振る舞い> になっている」
