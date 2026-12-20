#!/usr/bin/env bash
# PreToolUse hook: プロジェクトの gh 書き込み許可リスト(.claude/gh-write-allow.json)を
# エージェントが書き換えるのを止める。
#
# ── 存在理由 (2026-11-13) ────────────────────────────────────────────
# gh-write-guard.py は、プロジェクトの .claude/gh-write-allow.json に列挙された
# 書き込み操作を許可する。このファイルをエージェント自身が書き換えられると、
# 自分に GitHub への書き込み権限を与えられてしまう(許可するかは user の判断事項)。
# 読み取りは許し、書き込み・移動・削除だけを止める。許可リストの変更は user 自身が行う。
#
# 止めるもの:
#   - Write / Edit / MultiEdit / NotebookEdit: 対象パスが gh-write-allow.json
#   - Bash: コマンドに gh-write-allow.json を含み、かつ次のいずれかに当たるもの
#     (対象ファイルへのリダイレクト `>` / `>>`、tee、sed -i、perl -i、mv、rm、truncate、ln、
#      chmod、patch、dd of=、git checkout / restore / mv / rm / apply、対象ファイルを
#      コピー・同期先にした cp / install / rsync)
#   比較は大文字小文字を区別しない(macOS の APFS は既定で区別しないため)
#
# ── 2026-11-13 の修正 ──────────────────────────────────────────────
# 初版は `>` があれば何でも止めていたため、`cat <file> 2>/dev/null` のような読み取りも
# 止まっていた。リダイレクトは「書き込み先が対象ファイル」の場合だけ止める。
#
# 限界: 変数やスクリプト経由でファイル名を組み立てる経路は判定できない。
# gh-write-guard.py 本体(ALLOWED_WRITES)の改変もこの hook の対象外。
#
# ブロックは exit 2(権限ルールで上書きされない)。

input=$(cat)

is_antigravity=0
case "$input" in
  *'"toolCall"'*|*'"hookEventName"'*) is_antigravity=1 ;;
esac

allow_and_exit() {
  [ "$is_antigravity" -eq 1 ] && printf '{}\n'
  exit 0
}

TARGET='gh-write-allow.json'

deny() {
  local msg
  msg="gh-allowlist-guard: $1

.claude/gh-write-allow.json (.agents/gh-write-allow.json) は、GitHub への書き込み操作を許可するリストです。どの操作を許可するかは user の判断事項なので、エージェントは書き換えられません。
許可の追加・変更が必要な場合は、必要な操作とその理由を user に伝え、user 自身に編集を依頼してください。
読み取り(cat / Read / read_file など)は止めていません。"
  if [ "$is_antigravity" -eq 1 ]; then
    if command -v jq >/dev/null 2>&1; then
      jq -n --arg r "$msg" '{decision:"deny",reason:$r}'
    else
      printf '{"decision":"deny","reason":"gh-allowlist-guard: 許可リストへの書き込みを止めました。"}\n'
    fi
    exit 0
  fi
  printf '%s\n' "$msg" >&2
  exit 2
}

lower() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]'
}

if ! command -v jq >/dev/null 2>&1; then
  lower "$input" | grep -q "$TARGET" && deny "jq が無いため判定できません。安全側に倒して止めました。"
  allow_and_exit
fi

if [ "$is_antigravity" -eq 1 ]; then
  tool=$(printf '%s' "$input" | jq -r '.toolCall.name // ""')
else
  tool=$(printf '%s' "$input" | jq -r '.tool_name // ""')
fi

case "$tool" in
  Write|Edit|MultiEdit)
    path=$(lower "$(printf '%s' "$input" | jq -r '.tool_input.file_path // ""')")
    case "$path" in
      *"$TARGET") deny "許可リストへの書き込みを止めました($path)" ;;
    esac
    ;;
  NotebookEdit)
    path=$(lower "$(printf '%s' "$input" | jq -r '.tool_input.notebook_path // ""')")
    case "$path" in
      *"$TARGET") deny "許可リストへの書き込みを止めました($path)" ;;
    esac
    ;;
  write_file|edit_file|write_to_file|replace_file_content|multi_replace_file_content)
    path=$(lower "$(printf '%s' "$input" | jq -r '.toolCall.args.Path // .toolCall.args.TargetFile // ""')")
    case "$path" in
      *"$TARGET") deny "許可リストへの書き込みを止めました($path)" ;;
    esac
    ;;
  Bash|run_command)
    if [ "$is_antigravity" -eq 1 ]; then
      cmd=$(lower "$(printf '%s' "$input" | jq -r '.toolCall.args.CommandLine // .toolCall.args.command // ""')")
    else
      cmd=$(lower "$(printf '%s' "$input" | jq -r '.tool_input.command // ""')")
    fi
    case "$cmd" in
      *"$TARGET"*) ;;
      *) allow_and_exit ;;
    esac
    T='[^[:space:]|;&]*gh-write-allow\.json'
    # 書き込み先が対象ファイルになるもの
    if printf '%s' "$cmd" | grep -Eq ">>?[[:space:]]*['\"]?${T}|(^|[[:space:];|&(])tee[[:space:]]+[^|;&]*${T}|of=${T}|(^|[[:space:];|&(])(cp|install|rsync)[[:space:]][^|;&]*[[:space:]]['\"]?${T}['\"]?[[:space:]]*($|[|;&])"; then
      deny "許可リストを書き換えるコマンドを止めました"
    fi
    # 対象ファイルを引数に取るだけで書き換え・移動・削除になるもの
    if printf '%s' "$cmd" | grep -Eq "(^|[[:space:];|&(])(mv|rm|truncate|ln|chmod|patch)[[:space:]][^|;&]*$T|sed[[:space:]]+[^|;&]*-i[^|;&]*$T|perl[[:space:]]+[^|;&]*-i[^|;&]*$T|git([[:space:]]+-[^[:space:]]+([[:space:]]+[^-[:space:]][^[:space:]]*)?)*[[:space:]]+(checkout|restore|mv|rm|apply)[[:space:]][^|;&]*$T"; then
      deny "許可リストを書き換えるコマンドを止めました"
    fi
    ;;
esac

allow_and_exit
