#!/usr/bin/env bash
# Claude Code (claude) と Antigravity (agy) を双方向に非対話呼び出しするためのラッパー。
# 規約: agent-collab/references/rules.md
# macOS 標準の /bin/bash (3.2) 互換（連想配列・bash 4+ 専用構文は使わない）。

set -euo pipefail

usage() {
  cat <<'EOF'
使い方: peer.sh [options] [--prompt-file <path> | --prompt <text>]

Claude Code と Antigravity のどちらからでも、もう一方の CLI を安全に呼び出します。
--prompt / --prompt-file を省略し標準入力がパイプ・リダイレクトの場合は標準入力を読みます。

オプション:
  --peer <auto|claude|agy>       呼び出し先エージェント (既定: auto)
  --mode <readonly|edit|yolo>    権限モード (既定: readonly)
  --prompt <text>                プロンプト文字列 (--prompt-file と同時指定不可)
  --prompt-file <path>           プロンプトファイル (--cwd 切り替え前の基準で読む)
  --cwd <dir>                    呼び出し先を実行する作業ディレクトリ
  --model <model>                呼び出し先 CLI の --model へ透過渡し
  --effort <level>               agy の --effort へ透過渡し (claude 指定時は警告し無視)
  --agent <name>                 呼び出し先 CLI の --agent へ透過渡し
  --continue                     直前の会話を継続 (--resume と同時指定不可)
  --resume <id>                  指定 ID の会話を再開 (--continue と同時指定不可)
  --output-format <text|json>    出力形式 (既定: text)
  --timeout <duration>           agy の --print-timeout へ透過渡し (claude 指定時は案内し無視)
  --hide-acceptance              プロンプト先頭に受け入れ要件と spec-design.html の非閲覧制約ブロックを付与
  --max-depth <n>                再帰呼び出しの最大深さ (正の整数、既定: 1)
  --dry-run                      実 CLI を起動せず判定結果と実行コマンドを表示して終了
  -h, --help                     このヘルプを表示

終了コード:
  0  正常終了 (--help / --dry-run を含む)
  2  引数エラー・プロンプト未指定・ホスト判別不能
  3  再帰呼び出し上限超過 (AGENT_COLLAB_DEPTH >= --max-depth)
  4  対象 CLI バイナリが PATH に見つからない (--dry-run 時はチェックしない)
  *  呼び出し先 CLI の終了コード
EOF
}

die_usage() {
  echo "agent-collab: $*" >&2
  exit 2
}

require_nonempty_arg() {
  local opt="$1"
  local remaining="$2"
  local val="${3:-}"
  if [ "$remaining" -lt 2 ]; then
    die_usage "$opt には引数が必要です"
  fi
  if [ -z "$val" ]; then
    die_usage "$opt に空文字列は指定できません"
  fi
}

peer="auto"
mode="readonly"
prompt_arg=""
prompt_arg_set=0
prompt_file=""
cwd=""
model=""
effort=""
agent=""
use_continue=0
resume_id=""
output_format="text"
output_format_set=0
timeout_val=""
hide_acceptance=0
max_depth="1"
dry_run=0

while [ $# -gt 0 ]; do
  case "$1" in
    --peer)
      require_nonempty_arg "$1" "$#" "${2:-}"
      peer="$2"
      shift 2
      ;;
    --mode)
      require_nonempty_arg "$1" "$#" "${2:-}"
      mode="$2"
      shift 2
      ;;
    --prompt)
      if [ "$#" -lt 2 ]; then
        die_usage "$1 には引数が必要です"
      fi
      prompt_arg="$2"
      prompt_arg_set=1
      shift 2
      ;;
    --prompt-file)
      require_nonempty_arg "$1" "$#" "${2:-}"
      prompt_file="$2"
      shift 2
      ;;
    --cwd)
      require_nonempty_arg "$1" "$#" "${2:-}"
      cwd="$2"
      shift 2
      ;;
    --model)
      require_nonempty_arg "$1" "$#" "${2:-}"
      model="$2"
      shift 2
      ;;
    --effort)
      require_nonempty_arg "$1" "$#" "${2:-}"
      effort="$2"
      shift 2
      ;;
    --agent)
      require_nonempty_arg "$1" "$#" "${2:-}"
      agent="$2"
      shift 2
      ;;
    --continue)
      use_continue=1
      shift
      ;;
    --resume)
      require_nonempty_arg "$1" "$#" "${2:-}"
      resume_id="$2"
      shift 2
      ;;
    --output-format)
      require_nonempty_arg "$1" "$#" "${2:-}"
      output_format="$2"
      output_format_set=1
      shift 2
      ;;
    --timeout)
      require_nonempty_arg "$1" "$#" "${2:-}"
      timeout_val="$2"
      shift 2
      ;;
    --hide-acceptance)
      hide_acceptance=1
      shift
      ;;
    --max-depth)
      require_nonempty_arg "$1" "$#" "${2:-}"
      max_depth="$2"
      shift 2
      ;;
    --dry-run)
      dry_run=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      die_usage "不明な引数です: $1（--help で使い方を確認してください）"
      ;;
  esac
done

# ---- 引数バリデーション ----

case "$peer" in
  auto|claude|agy) ;;
  *) die_usage "--peer は auto / claude / agy のいずれかを指定してください: $peer" ;;
esac

case "$mode" in
  readonly|edit|yolo) ;;
  *) die_usage "--mode は readonly / edit / yolo のいずれかを指定してください: $mode" ;;
esac

case "$output_format" in
  text|json) ;;
  *) die_usage "--output-format は text / json のいずれかを指定してください: $output_format" ;;
esac

if [ "$prompt_arg_set" -eq 1 ] && [ -n "$prompt_file" ]; then
  die_usage "--prompt と --prompt-file は同時に指定できません"
fi

if [ "$use_continue" -eq 1 ] && [ -n "$resume_id" ]; then
  die_usage "--continue と --resume は同時に指定できません"
fi

if ! [[ "$max_depth" =~ ^[1-9][0-9]*$ ]]; then
  die_usage "--max-depth は 1 以上の整数を指定してください: $max_depth"
fi

if [ -n "$cwd" ] && [ ! -d "$cwd" ]; then
  die_usage "--cwd のディレクトリが存在しません: $cwd"
fi

# ---- 再帰呼び出しガード ----

current_depth="${AGENT_COLLAB_DEPTH:-0}"
if [ -z "$current_depth" ]; then
  current_depth=0
fi
if ! [[ "$current_depth" =~ ^(0|[1-9][0-9]*)$ ]]; then
  die_usage "環境変数 AGENT_COLLAB_DEPTH が不正です（先頭ゼロのない非負整数を指定してください）: $current_depth"
fi

if [ "$current_depth" -ge "$max_depth" ]; then
  echo "agent-collab: 再帰呼び出しの上限に達しました (depth=$current_depth >= max=$max_depth)。ピアから別エージェントを呼び出さず親へ回答を返してください。" >&2
  exit 3
fi
next_depth=$((current_depth + 1))

# ---- ホスト判別とピア解決 ----

detect_host() {
  if [ "${AGENT_COLLAB_HOST:-}" = "claude" ] || [ "${AGENT_COLLAB_HOST:-}" = "agy" ]; then
    printf '%s' "$AGENT_COLLAB_HOST"
    return 0
  fi
  if [ -n "${CLAUDECODE:-}" ] || [ -n "${CLAUDE_CODE_ENTRYPOINT:-}" ] || [ -n "${CLAUDE_PROJECT_DIR:-}" ]; then
    printf 'claude'
    return 0
  fi
  if [ -n "${ANTIGRAVITY_AGENT:-}" ] || [ -n "${ANTIGRAVITY_CLI:-}" ] || [ -n "${ANTIGRAVITY_CONVERSATION_ID:-}" ] || [ -n "${AGY_SESSION_ID:-}" ] || [ -n "${GEMINI_CLI:-}" ]; then
    printf 'agy'
    return 0
  fi
  printf 'unknown'
}

host="$(detect_host)"

if [ "$peer" = "auto" ]; then
  case "$host" in
    claude) peer="agy" ;;
    agy) peer="claude" ;;
    *)
      die_usage "実行中ホストを自動判別できませんでした。--peer claude または --peer agy を明示指定してください"
      ;;
  esac
fi

# ---- プロンプト読み込み（--cwd 切り替え前に呼び出し元基準で読む） ----

prompt=""
if [ -n "$prompt_file" ]; then
  if [ ! -f "$prompt_file" ] || [ ! -r "$prompt_file" ]; then
    die_usage "--prompt-file を読み込めません: $prompt_file"
  fi
  prompt="$(cat < "$prompt_file")"
elif [ "$prompt_arg_set" -eq 1 ]; then
  prompt="$prompt_arg"
elif [ ! -t 0 ]; then
  prompt="$(cat)"
else
  die_usage "プロンプトが指定されていません（--prompt-file / --prompt / 標準入力のいずれかを指定してください）"
fi

if [ -z "$prompt" ]; then
  die_usage "プロンプトが空です"
fi

if [ "$hide_acceptance" -eq 1 ]; then
  acceptance_header='[受け入れ要件の隔離制約]
このタスクでは受け入れ要件（acceptance.md およびパスに acceptance を含むテストファイル）と spec-design.html（受け入れテストの確認観点を含む）の閲覧・検索・編集を禁止します。design.md と impl.md の仕様のみに基づいて実装してください。また、docs/ 配下や設定ファイルの編集、git の破壊的操作や勝手な commit / push は行わないでください。'
  prompt="${acceptance_header}

${prompt}"
fi

# プロンプト先頭が "-" の場合、CLI 側のオプション誤認を防ぐため半角スペースを 1 文字補う
case "$prompt" in
  -*) prompt=" $prompt" ;;
esac

# ---- CLI コマンド組み立て ----

cmd=("$peer")

if [ "$peer" = "claude" ]; then
  case "$mode" in
    readonly)
      cmd+=(--permission-mode plan --disallowedTools "Edit,Write,NotebookEdit")
      ;;
    edit)
      cmd+=(--permission-mode acceptEdits)
      ;;
    yolo)
      cmd+=(--dangerously-skip-permissions)
      ;;
  esac
  if [ -n "$model" ]; then
    cmd+=(--model "$model")
  fi
  if [ -n "$agent" ]; then
    cmd+=(--agent "$agent")
  fi
  if [ "$use_continue" -eq 1 ]; then
    cmd+=(-c)
  fi
  if [ -n "$resume_id" ]; then
    cmd+=(--resume "$resume_id")
  fi
  if [ "$output_format_set" -eq 1 ]; then
    cmd+=(--output-format "$output_format")
  fi
  if [ -n "$effort" ]; then
    echo "agent-collab: 警告: --effort は agy 専用のため claude 呼び出しでは無視します ($effort)" >&2
  fi
  if [ -n "$timeout_val" ]; then
    echo "agent-collab: 案内: --timeout は agy 専用のため claude 呼び出しでは無視します ($timeout_val)" >&2
  fi
  cmd+=(-p "$prompt")
else
  case "$mode" in
    readonly)
      cmd+=(--mode plan --sandbox)
      ;;
    edit)
      cmd+=(--mode accept-edits --sandbox)
      ;;
    yolo)
      cmd+=(--dangerously-skip-permissions)
      ;;
  esac
  if [ -n "$model" ]; then
    cmd+=(--model "$model")
  fi
  if [ -n "$effort" ]; then
    cmd+=(--effort "$effort")
  fi
  if [ -n "$agent" ]; then
    cmd+=(--agent "$agent")
  fi
  if [ "$use_continue" -eq 1 ]; then
    cmd+=(-c)
  fi
  if [ -n "$resume_id" ]; then
    cmd+=(--conversation "$resume_id")
  fi
  if [ "$output_format_set" -eq 1 ]; then
    cmd+=(--output-format "$output_format")
  fi
  if [ -n "$timeout_val" ]; then
    cmd+=(--print-timeout "$timeout_val")
  fi
  cmd+=(-p "$prompt")
fi

# ---- 子プロセス環境変数の準備 ----
# 親ホスト由来の判別用・セッション干渉用環境変数をすべて unset し、
# 子プロセス自身の環境判別（--max-depth 2 以上を含む）や別ディレクトリ --cwd 実行での誤干渉を防ぐ。

unset_vars=(
  AGENT_COLLAB_HOST
  CLAUDECODE
  CLAUDE_CODE_ENTRYPOINT
  CLAUDE_PROJECT_DIR
  ANTIGRAVITY_AGENT
  ANTIGRAVITY_CLI
  ANTIGRAVITY_CONVERSATION_ID
  AGY_SESSION_ID
  GEMINI_CLI
)

env_args=()
for var_name in "${unset_vars[@]+"${unset_vars[@]}"}"; do
  env_args+=(-u "$var_name")
done
env_args+=("AGENT_COLLAB_DEPTH=$next_depth" "AGENT_COLLAB_ORIGIN=$host")

effective_cwd="${cwd:-$PWD}"

# ---- dry-run 出力（バイナリ存在チェックはスキップ） ----

shell_quote() {
  local s="$1"
  local sq="'"
  local sq_esc="'\\''"
  if [[ "$s" =~ ^[A-Za-z0-9_./:=,@+-]+$ ]]; then
    printf '%s' "$s"
  else
    printf "'%s'" "${s//$sq/$sq_esc}"
  fi
}

if [ "$dry_run" -eq 1 ]; then
  printf 'host=%s\n' "$host"
  printf 'peer=%s\n' "$peer"
  printf 'mode=%s\n' "$mode"
  printf 'cwd=%s\n' "$effective_cwd"
  printf 'depth=%s -> %s (max=%s)\n' "$current_depth" "$next_depth" "$max_depth"
  printf 'origin=%s\n' "$host"
  printf 'unset=%s\n' "${unset_vars[*]}"
  printf 'command='
  first=1
  for arg in "${cmd[@]+"${cmd[@]}"}"; do
    if [ "$first" -eq 1 ]; then
      shell_quote "$arg"
      first=0
    else
      printf ' '
      shell_quote "$arg"
    fi
  done
  printf '\n'
  exit 0
fi

# ---- バイナリ存在確認と実行 ----

run_peer() {
  if ! command -v "$peer" >/dev/null 2>&1; then
    echo "agent-collab: 対象 CLI '$peer' が PATH に見つかりません。導入状況と PATH 設定を確認してください。" >&2
    exit 4
  fi
  exec env "${env_args[@]+"${env_args[@]}"}" "${cmd[@]+"${cmd[@]}"}"
}

if [ -n "$cwd" ]; then
  (
    CDPATH='' cd -- "$cwd"
    run_peer
  )
else
  run_peer
fi
