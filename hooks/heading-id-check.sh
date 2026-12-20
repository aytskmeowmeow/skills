#!/usr/bin/env bash
# 見出しの ID の参照が壊れていないかを調べる hook(規約は dev-workflow の [dev-heading-ids])。
#
# 調べること:
#   - 定義の一意: スキル定義 Markdown の、# で始まり行末が [(dev|docs|review|commit)-…] の
#     行の ID が 2 回出ないこと
#   - 参照先の実在: 範囲のファイルの [(dev|docs|review|commit)-…] と、範囲の表の行の
#     `(dev|docs|review|commit)-…`(ファイルの地図の ID 列)が、すべて定義にあること
#
# 対応するリポジトリ構成(自動判定):
#   1. 導入先プロジェクト(.claude/skills/dev-workflow/SKILL.md がある):
#      - 定義: .claude/**/*.md
#      - 範囲: .claude・CLAUDE.md・docs(docs/issues/ と、docs/ の直下で design.md を持つ
#        ディレクトリを除く)
#   2. スキル配布リポジトリ(リポジトリ直下に dev-workflow/SKILL.md がある):
#      - 定義: dev-workflow/**/*.md・task-docs/**/*.md・code-review/**/*.md・commit-workflow/**/*.md
#      - 範囲: リポジトリ直下の全スキル(archive・*/workspace・*/evals・*.skill を除く)・agents・hooks・scripts・CLAUDE.md・AGENTS.md
#
# 呼ばれ方(.claude/settings.json):
#   - PostToolUse(Edit / MultiEdit / Write): 範囲のファイルの編集の後、作業ツリー(未追跡を含む)を
#     調べる。壊れていたら exit 2 で Claude に知らせる(編集は残る)
#   - PreToolUse(Bash): git commit の前に、コミットされる内容(ステージ。-a のときは追跡中の
#     作業ツリー)を調べる。壊れていたら exit 2 で止める。git commit の前に他のコマンドを
#     つないだら、調べずに止める(hook はコマンドの前に 1 回だけ動くので、前のコマンドの後の
#     内容を調べられない)。後ろにもう 1 つ git commit があっても止める。区切りは、引用符・
#     HEREDOC の本文・コメントの外だけを見る
#   - 手で流す: bash .claude/hooks/heading-id-check.sh --check
#     今のディレクトリのリポジトリの作業ツリー(未追跡を含む)を調べる。問題なしなら exit 0
#
# 限界: コミットとして拾うのは、単位の先頭が git(環境変数の代入は飛ばす)のものだけ
# (env git・command git・/usr/bin/git・(git …)・~ を含む -C のパスは拾わない)。
# $( … ) の中の区切りも区切りとして扱う。空白を含む引用符つきの -C のパスは調べずに通す。
# 次の形は HEREDOC の始まりと取り違え、後ろの行を読み飛ばす: 引用符の外の算術式の <<
# (echo $((1<<2)))、ダブルクォートの中で $( … ) が閉じた後の <<、$( と $(( が混ざったもの。
# 行末の \(行の継続)は解さず、そこで単位を区切る。
# コードフェンスの中の見出しも定義として数える。
#
# macOS の /bin/bash(3.2)で動くように、連想配列は使わない。

set -f # コマンドを単語に分けるとき、glob を展開させない

nl=$'\n'
report=""
problems=0

# ---- リポジトリ構成の判定 ----

# 返り値(echo): "project" / "skills-repo" / ""
repo_layout() {
  local root=$1
  if [ -f "$root/.claude/skills/dev-workflow/SKILL.md" ] || [ -f "$root/.agents/skills/dev-workflow/SKILL.md" ]; then
    printf 'project'
  elif [ -f "$root/dev-workflow/SKILL.md" ]; then
    printf 'skills-repo'
  fi
}

has_rules() {
  [ -n "$(repo_layout "$1")" ]
}

# ---- 調べる本体 ----

# 定義・参照の pathspec を def_spec / spec に入れる。引数: リポジトリのルート
build_specs() {
  local root=$1 layout d name
  layout=$(repo_layout "$root")
  if [ "$layout" = "skills-repo" ]; then
    def_spec=(':(glob)dev-workflow/**/*.md' ':(glob)task-docs/**/*.md' ':(glob)code-review/**/*.md' ':(glob)commit-workflow/**/*.md' ':!commit-workflow/workspace')
    spec=(agents hooks scripts CLAUDE.md)
    [ -f "$root/AGENTS.md" ] && spec+=(AGENTS.md)
    set +f
    for d in "$root"/*/; do
      [ -f "${d}SKILL.md" ] || continue
      name=${d%/}
      name=${name##*/}
      [ "$name" = "archive" ] && continue
      spec+=("$name" ":!$name/workspace" ":!$name/evals")
    done
    set -f
    spec+=(':(exclude,glob)**/*.skill')
  else
    def_spec=()
    [ -d "$root/.claude" ] && def_spec+=(':(glob).claude/**/*.md')
    [ -d "$root/.agents" ] && def_spec+=(':(glob).agents/**/*.md')
    spec=()
    [ -d "$root/.claude" ] && spec+=(.claude)
    [ -d "$root/.agents" ] && spec+=(.agents)
    [ -f "$root/CLAUDE.md" ] && spec+=(CLAUDE.md)
    [ -f "$root/AGENTS.md" ] && spec+=(AGENTS.md)
    [ -f "$root/GEMINI.md" ] && spec+=(GEMINI.md)
    if [ -d "$root/docs" ]; then
      spec+=(docs ':!docs/issues')
      set +f
      for d in "$root"/docs/*/; do
        [ -f "${d}design.md" ] || continue
        name=${d%/}
        name=${name##*/}
        spec+=(":!docs/$name")
      done
      set -f
    fi
  fi
}

add_problem() {
  report+="- $1$nl"
  problems=$((problems + 1))
}

# 引数: リポジトリのルート、調べる対象(untracked: 作業ツリーと未追跡 / tracked: 追跡中の作業ツリー /
# cached: ステージ)。壊れていれば report に書いて 1 を返す
run_check() {
  local root=$1 mode=$2
  local opts=()
  case "$mode" in
    untracked) opts=(--untracked) ;;
    cached) opts=(--cached) ;;
  esac
  build_specs "$root"

  local defs refs maps l path rest lineno content id name
  # 出力を path:line:… の形に固定する(ユーザーの設定の grep.column・color.grep で形が変わらないように)
  local g=(git -C "$root" -c grep.column=false -c color.grep=never -c grep.fullName=false grep -I)
  defs=$("${g[@]}" -n "${opts[@]}" -E '^#+ .*\[(dev|docs|review|commit)-[a-z0-9-]+\]$' -- "${def_spec[@]}" 2>/dev/null)
  refs=$("${g[@]}" -n -o "${opts[@]}" -E '\[(dev|docs|review|commit)-[a-z0-9-]+\]' -- "${spec[@]}" 2>/dev/null)
  # バッククォートは Markdown のコードスパン照合用リテラル
  # shellcheck disable=SC2016
  maps=$("${g[@]}" -n "${opts[@]}" -E '^\|.*`(dev|docs|review|commit)-[a-z0-9-]+`' -- "${spec[@]}" 2>/dev/null)

  # 定義を集め、重複を探す
  local seen=$nl dups=$nl locs=""
  while IFS= read -r l; do
    [ -n "$l" ] || continue
    path=${l%%:*}
    rest=${l#*:}
    lineno=${rest%%:*}
    content=${rest#*:}
    id=${content##*\[}
    id="[$id"
    locs+="$id $path:$lineno$nl"
    case "$seen" in
      *"$nl$id$nl"*)
        case "$dups" in *"$nl$id$nl"*) ;; *) dups+="$id$nl" ;; esac
        ;;
      *) seen+="$id$nl" ;;
    esac
  done <<EOF
$defs
EOF

  local where loc
  while IFS= read -r id; do
    [ -n "$id" ] || continue
    where=""
    while IFS= read -r loc; do
      case "$loc" in "$id "*) where+="${where:+, }${loc#* }" ;; esac
    done <<EOF
$locs
EOF
    add_problem "$id が複数の見出しで定義されています: $where"
  done <<EOF
$dups
EOF

  # 参照([(dev|docs|review|commit)-…])
  while IFS= read -r l; do
    [ -n "$l" ] || continue
    path=${l%%:*}
    rest=${l#*:}
    lineno=${rest%%:*}
    id=${rest#*:}
    case "$seen" in
      *"$nl$id$nl"*) ;;
      *) add_problem "$path:$lineno: $id を参照していますが、この ID の見出しがありません" ;;
    esac
  done <<EOF
$refs
EOF

  # ファイルの地図の表の ID(`(dev|docs|review|commit)-…`)
  # バッククォートは Markdown のコードスパン照合用リテラル
  # shellcheck disable=SC2016
  local re='`((dev|docs|review|commit)-[a-z0-9-]+)`'
  while IFS= read -r l; do
    [ -n "$l" ] || continue
    path=${l%%:*}
    rest=${l#*:}
    lineno=${rest%%:*}
    content=${rest#*:}
    while [[ $content =~ $re ]]; do
      name=${BASH_REMATCH[1]}
      content=${content#*"${BASH_REMATCH[0]}"}
      case "$name" in dev-workflow | commit-workflow) continue ;; esac
      case "$seen" in
        *"${nl}[$name]${nl}"*) ;;
        *) add_problem "$path:$lineno: 表の \`$name\` に当たる [$name] の見出しがありません" ;;
      esac
    done
  done <<EOF
$maps
EOF

  [ "$problems" -eq 0 ]
}

print_report() {
  local intro=$1
  cat <<EOF
heading-id-check: 見出しの ID の参照が壊れています($problems 件)。$intro
${report}
なぜ: 参照の先の見出しが無い(または 2 つある)と、読む側が従う手順を一意に読めません。
直し方:
- 見出しの無い参照: ID の打ち間違いなら参照を直す。見出しを消した・ID を変えたなら、参照を新しい ID に直すか、見出しに ID を戻す。定義は git grep -n -E "^#+ .*\\[(dev|docs|review|commit)-[a-z0-9-]+\\]\$" で一覧できます
- 複数の定義: 片方の見出しの ID を別の名前に変え、その見出しを指す参照を直す
規約: dev-workflow の [dev-heading-ids](dev-workflow/references/common.md)
EOF
}

# ---- 手で流す ----

if [ "${1:-}" = "--check" ]; then
  root=$(git rev-parse --show-toplevel 2>/dev/null)
  if [ -z "$root" ]; then
    echo "heading-id-check: git のリポジトリの外なので、調べませんでした。リポジトリの中で実行してください。" >&2
    exit 1
  fi
  if ! has_rules "$root"; then
    echo "heading-id-check: $root には dev-workflow のスキルが無いので、調べませんでした。" >&2
    exit 1
  fi
  if run_check "$root" untracked; then
    echo "heading-id-check: 問題なし($root の作業ツリー。未追跡のファイルを含む)"
    exit 0
  fi
  print_report "(作業ツリー。未追跡のファイルを含む)" >&2
  exit 1
fi

# ---- hook として ----

input=$(cat)

is_antigravity=0
case "$input" in
  *'"toolCall"'*|*'"hookEventName"'*) is_antigravity=1 ;;
esac

allow_and_exit() {
  [ "$is_antigravity" -eq 1 ] && printf '{}\n'
  exit 0
}

deny_pre_tool() {
  local msg=$1
  if [ "$is_antigravity" -eq 1 ]; then
    jq -n --arg r "$msg" '{decision:"deny",reason:$r}'
    exit 0
  fi
  printf '%s\n' "$msg" >&2
  exit 2
}

if ! command -v jq >/dev/null 2>&1; then
  if [ "$is_antigravity" -eq 1 ]; then
    printf '{}\n'
  else
    printf '%s\n' '{"systemMessage": "heading-id-check: jq が見つからないため、見出しの ID の参照を調べられませんでした(編集もコマンドも止めていません)。jq を入れてください。"}'
  fi
  exit 0
fi

if [ "$is_antigravity" -eq 1 ]; then
  event=$(printf '%s' "$input" | jq -r '.hookEventName // ""')
  tool=$(printf '%s' "$input" | jq -r '.toolCall.name // ""')
else
  event=$(printf '%s' "$input" | jq -r '.hook_event_name // ""')
  tool=$(printf '%s' "$input" | jq -r '.tool_name // ""')
fi
cwd=$(printf '%s' "$input" | jq -r '.cwd // ""')
[ -n "$cwd" ] || cwd=${CLAUDE_PROJECT_DIR:-$PWD}

# 範囲のファイルなら 0。引数: リポジトリのルート、ルートからの相対パス
in_range() {
  local root=$1 rel=$2 layout d
  layout=$(repo_layout "$root")
  if [ "$layout" = "skills-repo" ]; then
    case "$rel" in
      */workspace/* | */evals/* | *.skill) return 1 ;;
      CLAUDE.md | AGENTS.md | agents/* | hooks/* | scripts/*) return 0 ;;
      */*)
        d=${rel%%/*}
        [ "$d" != "archive" ] && [ -f "$root/$d/SKILL.md" ] && return 0
        ;;
    esac
    return 1
  fi
  case "$rel" in
    CLAUDE.md | AGENTS.md | GEMINI.md | .claude/* | .agents/*) return 0 ;;
    docs/issues/*) return 1 ;;
    docs/*/*)
      d=${rel#docs/}
      d=${d%%/*}
      [ -f "$root/docs/$d/design.md" ] && return 1
      return 0
      ;;
    docs/*) return 0 ;;
  esac
  return 1
}

if [ "$event" = "PostToolUse" ]; then
  if [ "$is_antigravity" -eq 1 ]; then
    file=$(printf '%s' "$input" | jq -r '.toolCall.args.Path // .toolCall.args.TargetFile // ""')
  else
    file=$(printf '%s' "$input" | jq -r '.tool_input.file_path // ""')
  fi
  [ -n "$file" ] || allow_and_exit
  case "$file" in /*) ;; *) file="$cwd/$file" ;; esac
  root=$(git -C "${file%/*}" rev-parse --show-toplevel 2>/dev/null) || allow_and_exit
  [ -n "$root" ] || allow_and_exit
  has_rules "$root" || allow_and_exit
  rel=${file#"$root"/}
  [ "$rel" != "$file" ] || allow_and_exit
  in_range "$root" "$rel" || allow_and_exit
  run_check "$root" untracked && allow_and_exit
  msg=$(print_report "編集は反映されています。複数のファイルにまたがる変更(ID を変えて参照を順に直すなど)の途中なら、そのまま残りを直してください。")
  if [ "$is_antigravity" -eq 1 ]; then
    jq -n --arg r "$msg" '{overwriteResult:$r}'
    exit 0
  fi
  printf '%s\n' "$msg" >&2
  exit 2
fi

[ "$event" = "PreToolUse" ] || allow_and_exit
case "$tool" in
  Bash | run_command) ;;
  *) allow_and_exit ;;
esac
if [ "$is_antigravity" -eq 1 ]; then
  cmd=$(printf '%s' "$input" | jq -r '.toolCall.args.CommandLine // .toolCall.args.command // ""')
else
  cmd=$(printf '%s' "$input" | jq -r '.tool_input.command // ""')
fi

# 区切った単位が git commit なら 0 を返し、commit_dir(-C の行き先)と commit_args(commit の後の語)を入れる
is_commit_unit() {
  # shellcheck disable=SC2086
  set -- $1
  while [ $# -gt 0 ]; do
    case "$1" in
      *=*) shift ;;
      *) break ;;
    esac
  done
  [ "${1:-}" = "git" ] || return 1
  shift
  commit_dir=$cwd
  while [ $# -gt 0 ]; do
    case "$1" in
      -C)
        case "${2:-}" in
          /*) commit_dir=$2 ;;
          *) commit_dir="$commit_dir/${2:-}" ;;
        esac
        shift 2
        ;;
      -c | --git-dir | --work-tree | --namespace) shift 2 ;;
      -*) shift ;;
      *) break ;;
    esac
  done
  [ "${1:-}" = "commit" ] || return 1
  shift
  commit_args=("$@")
  return 0
}

# ---- コマンドを単位に分ける ----
# 引用符と HEREDOC の本文の外にある区切り(; && || | & 改行)で分け、units(配列)に入れる。
# リダイレクトの &(>& と &>)は区切らない。引用符の中は、空白を含まなければ中身(引用符は外す)、
# 含めば Q に置き換える(引用符の中の区切りや -a を拾わないため)。HEREDOC の本文の行は読み飛ばす。

flush_unit() {
  case "$cur" in *[![:space:]]*) units+=("$cur") ;; esac
  cur=""
}

close_quote() {
  case "$region" in
    *[[:space:]]*) cur+=Q ;;
    *) cur+=$region ;;
  esac
  q=""
  region=""
}

# 引数: << の直後からの文字列。HEREDOC の終わりの語を pending に入れる
find_delim() {
  local r=$1 w=""
  r=${r#-}
  while [ "${r# }" != "$r" ]; do r=${r# }; done
  r=${r#\\}
  r=${r#[\'\"]}
  while [ -n "$r" ]; do
    case "${r:0:1}" in
      [[:space:]] | \' | \" | ';' | '&' | '|' | '<' | '>' | '(' | ')') break ;;
      *) w+=${r:0:1}; r=${r:1} ;;
    esac
  done
  [ -n "$w" ] && pending=$w
}

split_units() {
  local line ch nx pv i n t delim="" body=0
  units=()
  cur=""
  q=""
  region=""
  pending=""
  while IFS= read -r line || [ -n "$line" ]; do
    if [ "$body" -eq 1 ]; then
      t=$line
      while [ "${t#	}" != "$t" ]; do t=${t#	}; done # <<- の行頭のタブ
      [ "$t" = "$delim" ] && body=0
      continue
    fi
    n=${#line}
    i=0
    pv=""
    while [ "$i" -lt "$n" ]; do
      ch=${line:$i:1}
      nx=${line:$((i + 1)):1}
      if [ "$q" = "'" ]; then
        if [ "$ch" = "'" ]; then close_quote; else region+=$ch; fi
      elif [ "$q" = '"' ]; then
        # バックスラッシュ 1 文字のリテラル比較
        # shellcheck disable=SC1003
        if [ "$ch" = '\' ]; then
          region+=$ch$nx
          i=$((i + 1))
        elif [ "$ch" = '"' ]; then
          close_quote
        elif [ "$ch$nx" = "<<" ]; then
          # "$(cat <<'EOF'" のように、ダブルクォートの中のコマンド置換でも HEREDOC は始まる。
          # $( の無い "a <<b" や $((1<<2)) は HEREDOC ではない。<<< は here-string
          if [ "${line:$((i + 2)):1}" = "<" ]; then
            region+="<<<"
            i=$((i + 2))
          else
            # 文字列内の "$(" / "$((" リテラルを判定する
            # shellcheck disable=SC2016
            case "$region" in
              *'$('*) case "$region" in *'$(('*) ;; *) find_delim "${line:$((i + 2))}" ;; esac ;;
            esac
            region+="<<"
            i=$((i + 1))
          fi
        else
          region+=$ch
        fi
      else
        # バックスラッシュ 1 文字のリテラル分岐を含むため SC1003 を抑止
        # shellcheck disable=SC1003
        case "$ch" in
          "'" | '"')
            q=$ch
            region=""
            ;;
          '\')
            cur+=$ch$nx
            i=$((i + 1))
            ;;
          ';') flush_unit ;;
          '|')
            flush_unit
            [ "$nx" = "|" ] && i=$((i + 1))
            ;;
          '&')
            if [ "$pv" = ">" ] || [ "$nx" = ">" ]; then
              cur+=$ch
            else
              flush_unit
              [ "$nx" = "&" ] && i=$((i + 1))
            fi
            ;;
          '<')
            if [ "$nx" = "<" ]; then
              if [ "${line:$((i + 2)):1}" = "<" ]; then
                cur+="<<<" # here-string
                i=$((i + 2))
              else
                find_delim "${line:$((i + 2))}"
                cur+="<<"
                i=$((i + 1))
              fi
            else
              cur+=$ch
            fi
            ;;
          '#')
            # 語の始まりの # からはコメント(行末まで読み飛ばす)
            case "$pv" in
              "" | [[:space:]] | ';' | '&' | '|' | '(') break ;;
              *) cur+=$ch ;;
            esac
            ;;
          *) cur+=$ch ;;
        esac
      fi
      pv=$ch
      i=$((i + 1))
    done
    if [ -n "$q" ]; then region+=$nl; else flush_unit; fi
    if [ -n "$pending" ]; then
      delim=$pending
      pending=""
      body=1
    fi
  done <<EOF
$cmd
EOF
  if [ -n "$q" ]; then close_quote; fi
  flush_unit
}

# commit の語が無ければ分けない(長い 1 行の文字単位の処理は bash 3.2 で遅い)
case "$cmd" in *commit*) ;; *) allow_and_exit ;; esac

split_units

k=-1
commits=0
idx=0
while [ "$idx" -lt "${#units[@]}" ]; do
  if is_commit_unit "${units[$idx]}"; then
    commits=$((commits + 1))
    if [ "$k" -lt 0 ]; then
      k=$idx
      dir=$commit_dir
      args=("${commit_args[@]}")
    fi
  fi
  idx=$((idx + 1))
done
[ "$k" -ge 0 ] || allow_and_exit

# コミットより前の単位に cd があると、行き先のリポジトリが分からない
cd_before=0
idx=0
while [ "$idx" -lt "$k" ]; do
  # shellcheck disable=SC2086
  set -- ${units[$idx]}
  case "${1:-}" in cd | pushd) cd_before=1 ;; esac
  idx=$((idx + 1))
done

# 行き先が分かるときは、dev-workflow のスキルを持たないリポジトリなら止めない
if [ "$cd_before" -eq 0 ]; then
  root=$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null) || allow_and_exit
  [ -n "$root" ] || allow_and_exit
  has_rules "$root" || allow_and_exit
fi

# コミットより前に他のコマンドがあれば止める。後ろのコマンドはコミットの後に動くので問わない。
# ただし後ろにもう 1 つ git commit があれば、その内容は調べられないので止める
if [ "$k" -gt 0 ] || [ "$commits" -gt 1 ]; then
  deny_pre_tool "heading-id-check: git commit の前に他のコマンドがつながっている(または git commit が 2 つある)ので、コミットを止めました。
なぜ: この hook はコマンドの実行の前に 1 回だけ動くので、前のコマンド(git add・cd など)がステージや作業ツリーを変えた後の内容を、見出しの ID の参照が壊れていないか調べられません。
直し方: 前のコマンドは先に別のコマンド呼び出しで実行し、git commit は単独で実行してください(メッセージは一時ファイル + git commit -F で渡す)。
規約: dev-workflow の [dev-heading-ids](dev-workflow/references/common.md)"
fi

# -a / --all を探す。値を取るオプションの直後の 1 語は飛ばす
mode=cached
skip=0
for w in "${args[@]}"; do
  if [ "$skip" -eq 1 ]; then
    skip=0
    continue
  fi
  case "$w" in
    --all) mode=tracked ;;
    --message | --file | --reuse-message | --reedit-message | --fixup | --squash | --author | --date | --cleanup | --template | --trailer) skip=1 ;;
    --*) ;;
    -?*)
      cluster=${w#-}
      i=0
      while [ "$i" -lt "${#cluster}" ]; do
        ch=${cluster:$i:1}
        case "$ch" in
          a) mode=tracked ;;
          m | F | C | c | t)
            [ "$((i + 1))" -lt "${#cluster}" ] || skip=1
            break
            ;;
        esac
        i=$((i + 1))
      done
      ;;
  esac
done

run_check "$root" "$mode" && allow_and_exit
if [ "$mode" = "tracked" ]; then
  what="-a のため、追跡中のファイルの作業ツリーを調べました"
else
  what="ステージした内容を調べました"
fi
deny_pre_tool "$(print_report "コミットを止めました($what)。直してステージしてから、もう一度コミットしてください。")"
