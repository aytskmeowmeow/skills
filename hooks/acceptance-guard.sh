#!/usr/bin/env bash
# PreToolUse hook: implementer から受け入れ要件(acceptance.md)・受け入れテスト・spec-design.html を隠す。
#
# implementer のエージェント定義の frontmatter から呼ばれ、そのサブエージェントの
# 実行中だけ動く。メインやレビュー用エージェントには効かない。
#
# 判定の規約: 受け入れ要件・受け入れテストはパスに "acceptance" を含み([docs-ac])、
# spec-design.html は受け入れテストの確認観点(ガードレール)を含む([docs-spec-html])。
#
# 止めるもの:
#   - Read / Edit / MultiEdit / Write / NotebookEdit: 対象パスに acceptance または spec-design.html を含む
#   - Grep / Glob: path / pattern / glob に acceptance または spec-design.html を含む。または検索範囲
#     (path、未指定なら cwd)の配下にこれらを含むパスがある(結果に中身が出るため)
#   - Bash:
#     - コマンドに acceptance または spec-design.html を含む
#     - git の差分・履歴の表示(show / diff / log -p 系 / stash show)で、パス指定(--)が無い、
#       または -- の後のパスの配下に受け入れテストや spec-design.html がある。これらは実装前に
#       コミットされるので、履歴からも読める
#     - 再帰的な検索・一覧(grep -r / rg / find / tree / git grep / ls -R)の範囲の配下に
#       受け入れテストや spec-design.html がある
#
# 限界: 変数展開・glob 展開・スクリプト経由の読み込みはコマンド文字列からは判定できない。
# また mentions_acceptance() はコマンド文字列や検索語としての "acceptance" / "spec-design.html"
# にも一致する(パス以外の言及も既知のトレードオフとして止める)。
# 「普通にやると読めない」水準が目標で、エージェント定義の禁止事項や VM 隔離と二重にしている。
#
# ブロックは exit 2(権限ルールで上書きされない)。stderr が理由としてエージェントに渡る。

set -f # コマンドを単語に分けるとき、glob を展開させない

input=$(cat)

is_antigravity=0
case "$input" in
  *'"toolCall"'*|*'"hookEventName"'*) is_antigravity=1 ;;
esac

allow_and_exit() {
  [ "$is_antigravity" -eq 1 ] && printf '{}\n'
  exit 0
}

if ! command -v jq >/dev/null 2>&1; then
  if [ "$is_antigravity" -eq 1 ]; then
    printf '{"decision":"deny","reason":"acceptance-guard: jq が見つからないため判定できません。ユーザーに jq の導入を依頼してください。"}\n'
    exit 0
  fi
  echo "acceptance-guard: jq が見つからないため判定できません。ユーザーに jq の導入を依頼してください。" >&2
  exit 2
fi

if [ "$is_antigravity" -eq 1 ]; then
  tool=$(printf '%s' "$input" | jq -r '.toolCall.name // ""')
else
  tool=$(printf '%s' "$input" | jq -r '.tool_name // ""')
fi
cwd=$(printf '%s' "$input" | jq -r '.cwd // ""')
[ -n "$cwd" ] || cwd=${CLAUDE_PROJECT_DIR:-$PWD}

deny() {
  local msg
  msg="acceptance-guard: $1

acceptance.md・受け入れテスト(パスに \"acceptance\" を含むもの)・spec-design.html は、実装エージェントには非公開です。
- 仕様は design.md を読んでください。仕様に疑問があれば、仕様の言葉で疑問としてメインに返してください
- 検索は src/ や apps/*/src などのソースのディレクトリに絞ってください
- git の差分・履歴は \"git diff -- src/\" のように、ソースのパスを指定してください"
  if [ "$is_antigravity" -eq 1 ]; then
    jq -n --arg r "$msg" '{decision:"deny",reason:$r}'
    exit 0
  fi
  printf '%s\n' "$msg" >&2
  exit 2
}

mentions_acceptance() {
  printf '%s' "$1" | grep -qiE 'acceptance|spec-design\.html'
}

# 相対パスを cwd 基準の絶対パスにする
resolve() {
  case "$1" in
    /*) printf '%s' "$1" ;;
    *) printf '%s/%s' "$cwd" "$1" ;;
  esac
}

# 引数のディレクトリ配下に acceptance を含むパスがあれば 0 を返す
subtree_has_acceptance() {
  local dir
  dir=$(resolve "$1")
  [ -d "$dir" ] || return 1
  local hit
  # .claude/hooks と .agents/hooks はこの hook 自身(acceptance-guard.sh)を含むため除く
  hit=$(find "$dir" \( -name node_modules -o -name .git -o -name .turbo -o -name dist -o -name build -o -name .next -o -name .cloudflare -o -path '*/.claude/hooks' -o -path '*/.agents/hooks' \) -prune \
    -o \( -ipath '*acceptance*' -o -iname '*spec-design.html' \) -print 2>/dev/null | head -n 1)
  [ -n "$hit" ]
}

strip_quotes() {
  local w=$1
  w=${w#\"}; w=${w%\"}; w=${w#\'}; w=${w%\'}
  printf '%s' "$w"
}

# 単語列の中のディレクトリを調べる。ディレクトリが 1 つも無ければ cwd を調べる
check_search_scope() {
  local found=0 w
  for w in "$@"; do
    case "$w" in -*) continue ;; esac
    w=$(strip_quotes "$w")
    if [ -d "$(resolve "$w")" ]; then
      found=1
      subtree_has_acceptance "$w" && deny "検索範囲($w)に非公開ファイル(受け入れテスト / spec-design.html)が含まれます。範囲をソースのディレクトリに絞ってください"
    fi
  done
  if [ "$found" -eq 0 ]; then
    subtree_has_acceptance "$cwd" && deny "範囲を指定しない再帰検索は、非公開ファイル(受け入れテスト / spec-design.html)を含みます。範囲をソースのディレクトリに絞ってください"
  fi
  return 0
}

# Bash の 1 セグメント(パイプ・; ・&& で区切った単位)を判定する
check_segment() {
  # shellcheck disable=SC2086
  set -- $1
  [ $# -gt 0 ] || return 0

  # 先頭の環境変数代入(FOO=bar cmd)を飛ばす
  while [ $# -gt 0 ]; do
    case "$1" in
      *=*) shift ;;
      *) break ;;
    esac
  done
  [ $# -gt 0 ] || return 0

  local cmd=$1
  shift
  case "$cmd" in
    git)
      # グローバルオプション(-C <path> / -c <k=v> / --git-dir=... / --no-pager など)を飛ばす
      while [ $# -gt 0 ]; do
        case "$1" in
          -C|-c|--git-dir|--work-tree|--namespace) shift 2 ;;
          -*) shift ;;
          *) break ;;
        esac
      done
      [ $# -gt 0 ] || return 0
      local sub=$1
      shift
      local shows_content=0
      case "$sub" in
        show|diff|whatchanged) shows_content=1 ;;
        log)
          local a
          for a in "$@"; do
            case "$a" in
              -p|-u|--patch|--patch-*|-p*|--full-diff|--stat*) shows_content=1 ;;
            esac
          done
          ;;
        stash)
          [ "${1:-}" = "show" ] && shows_content=1
          ;;
        grep)
          check_search_scope "$@"
          return 0
          ;;
      esac
      if [ "$shows_content" -eq 1 ]; then
        local seen_dd=0 paths=0 a
        for a in "$@"; do
          if [ "$seen_dd" -eq 1 ]; then
            paths=1
            a=$(strip_quotes "$a")
            mentions_acceptance "$a" && deny "非公開ファイル(受け入れテスト / spec-design.html)の差分・履歴は表示できません"
            subtree_has_acceptance "$a" && deny "指定したパス($a)の配下に非公開ファイル(受け入れテスト / spec-design.html)が含まれます。ソースのパスを指定してください"
          elif [ "$a" = "--" ]; then
            seen_dd=1
          fi
        done
        [ "$paths" -eq 1 ] || deny "git の差分・履歴(show / diff / log -p など)はパスを指定してください(例: git diff -- src/)"
      fi
      ;;
    rg|find|tree)
      check_search_scope "$@"
      ;;
    grep|egrep|fgrep)
      local a recursive=0
      for a in "$@"; do
        case "$a" in
          --recursive|--dereference-recursive) recursive=1 ;;
          --*) ;;
          -*[rR]*) recursive=1 ;;
        esac
      done
      [ "$recursive" -eq 1 ] && check_search_scope "$@"
      ;;
    ls)
      local a
      for a in "$@"; do
        case "$a" in
          --recursive) check_search_scope "$@"; return 0 ;;
          --*) ;;
          -*R*) check_search_scope "$@"; return 0 ;;
        esac
      done
      ;;
  esac
  return 0
}

case "$tool" in
  Read|Edit|MultiEdit|Write)
    path=$(printf '%s' "$input" | jq -r '.tool_input.file_path // ""')
    mentions_acceptance "$path" && deny "非公開ファイル(受け入れ要件・受け入れテスト・spec-design.html)は扱えません($path)"
    ;;
  NotebookEdit)
    path=$(printf '%s' "$input" | jq -r '.tool_input.notebook_path // ""')
    mentions_acceptance "$path" && deny "非公開ファイル(受け入れ要件・受け入れテスト・spec-design.html)は扱えません($path)"
    ;;
  read_file|edit_file|write_file|view_file|write_to_file|replace_file_content|multi_replace_file_content|view_file_outline|view_code_item)
    path=$(printf '%s' "$input" | jq -r '.toolCall.args.Path // .toolCall.args.AbsolutePath // .toolCall.args.TargetFile // ""')
    mentions_acceptance "$path" && deny "非公開ファイル(受け入れ要件・受け入れテスト・spec-design.html)は扱えません($path)"
    ;;
  Grep|Glob)
    path=$(printf '%s' "$input" | jq -r '.tool_input.path // ""')
    pattern=$(printf '%s' "$input" | jq -r '.tool_input.pattern // ""')
    glob=$(printf '%s' "$input" | jq -r '.tool_input.glob // ""')
    if mentions_acceptance "$path$pattern$glob"; then
      deny "非公開ファイル(受け入れ要件・受け入れテスト・spec-design.html)は検索できません"
    fi
    [ -n "$path" ] || path=$cwd
    [ -f "$(resolve "$path")" ] && allow_and_exit
    subtree_has_acceptance "$path" && deny "検索範囲($path)に非公開ファイル(受け入れテスト / spec-design.html)が含まれます。範囲をソースのディレクトリに絞ってください"
    ;;
  grep_search|find_by_name|list_dir)
    path=$(printf '%s' "$input" | jq -r '.toolCall.args.SearchPath // .toolCall.args.SearchDirectory // .toolCall.args.DirectoryPath // ""')
    pattern=$(printf '%s' "$input" | jq -r '.toolCall.args.Query // .toolCall.args.Pattern // ""')
    if mentions_acceptance "$path$pattern"; then
      deny "非公開ファイル(受け入れ要件・受け入れテスト・spec-design.html)は検索できません"
    fi
    [ -n "$path" ] || path=$cwd
    [ -f "$(resolve "$path")" ] && allow_and_exit
    subtree_has_acceptance "$path" && deny "検索範囲($path)に非公開ファイル(受け入れテスト / spec-design.html)が含まれます。範囲をソースのディレクトリに絞ってください"
    ;;
  Bash|run_command)
    if [ "$is_antigravity" -eq 1 ]; then
      cmd=$(printf '%s' "$input" | jq -r '.toolCall.args.CommandLine // .toolCall.args.command // ""')
    else
      cmd=$(printf '%s' "$input" | jq -r '.tool_input.command // ""')
    fi
    mentions_acceptance "$cmd" && deny "コマンドが非公開ファイル(受け入れ要件・受け入れテスト・spec-design.html)に触れています"
    # パイプ・; ・&& ・|| ・改行でセグメントに分けて、それぞれを判定する
    # (macOS の sed は置換後の \n を改行にしないので、bash の置換で分ける)
    nl=$'\n'
    segments=${cmd//&&/$nl}
    segments=${segments//||/$nl}
    segments=${segments//|/$nl}
    segments=${segments//;/$nl}
    segments=${segments//&/$nl}
    while IFS= read -r seg; do
      check_segment "$seg"
    done <<EOF
$segments
EOF
    ;;
esac

allow_and_exit
