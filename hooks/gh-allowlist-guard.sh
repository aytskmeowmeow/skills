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

TARGET='gh-write-allow.json'

deny() {
  cat >&2 <<EOT
gh-allowlist-guard: $1

.claude/gh-write-allow.json は、GitHub への書き込み操作を許可するリストです。どの操作を許可するかは user の判断事項なので、エージェントは書き換えられません。
許可の追加・変更が必要な場合は、必要な操作とその理由を user に伝え、user 自身に編集を依頼してください。
読み取り(cat / Read など)は止めていません。
EOT
  exit 2
}

lower() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]'
}

if ! command -v jq >/dev/null 2>&1; then
  lower "$input" | grep -q "$TARGET" && deny "jq が無いため判定できません。安全側に倒して止めました。"
  exit 0
fi

tool=$(printf '%s' "$input" | jq -r '.tool_name // ""')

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
  Bash)
    cmd=$(lower "$(printf '%s' "$input" | jq -r '.tool_input.command // ""')")
    case "$cmd" in
      *"$TARGET"*) ;;
      *) exit 0 ;;
    esac
    T='[^[:space:]|;&]*gh-write-allow\.json'
    # 書き込み先が対象ファイルになるもの
    if printf '%s' "$cmd" | grep -Eq ">>?[[:space:]]*['\"]?$T|(^|[[:space:];|&(])tee[[:space:]]+[^|;&]*$T|of=$T|(^|[[:space:];|&(])(cp|install|rsync)[[:space:]][^|;&]*[[:space:]]['\"]?$T['\"]?[[:space:]]*($|[|;&])"; then
      deny "許可リストを書き換えるコマンドを止めました"
    fi
    # 対象ファイルを引数に取るだけで書き換え・移動・削除になるもの
    if printf '%s' "$cmd" | grep -Eq "(^|[[:space:];|&(])(mv|rm|truncate|ln|chmod|patch)[[:space:]][^|;&]*$T|sed[[:space:]]+[^|;&]*-i[^|;&]*$T|perl[[:space:]]+[^|;&]*-i[^|;&]*$T|git([[:space:]]+-[^[:space:]]+([[:space:]]+[^-[:space:]][^[:space:]]*)?)*[[:space:]]+(checkout|restore|mv|rm|apply)[[:space:]][^|;&]*$T"; then
      deny "許可リストを書き換えるコマンドを止めました"
    fi
    ;;
esac

exit 0
