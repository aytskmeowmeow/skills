#!/usr/bin/env bash
# implementer を Docker Sandboxes の VM で動かす汎用スクリプト。
#
# VM には、受け入れ要件(パスに "acceptance" を含むファイル。.claude/hooks/ の下は除かない)と
# spec-design.html(受け入れテストの確認観点を含む)を除いた作業場所だけをマウントする。作業場所は今の作業ツリーから書き出し、元のリポジトリの
# 履歴は渡さない。
#
# 差分を取るための git(スナップショット)はマウントの外の <タスク>/git に置き、ホストの git が
# VM の書き換えられる設定に従わないようにする。作業場所の中の .git は、implementer が
# VM の中で差分を見るためだけのもので、VM の中で作り、ホスト側では使わない。
# ホストが作業場所に書き込む・読む間は VM を止めておく(VM の中のプロセスと競合させない)。
#
# 環境変数によるカスタマイズ(任意):
#   SANDBOX_HOME          作業場所の親ディレクトリ(既定: ~/.cache/claude-sandbox)
#   SANDBOX_VM_PREFIX     VM 名の接頭辞(既定: dev)
#   SANDBOX_AGENT         起動するエージェント名(既定: implementer)
#   SANDBOX_SETUP_CMD     create 時に VM 内で実行する追加セットアップコマンド
#                         (未指定時、package.json の packageManager が bun@<ver> なら bun を自動導入)
#   SANDBOX_INSTALL_CMD   run 時に VM 内で実行する依存インストールコマンド
#                         (未指定時、lockfile に応じて bun/pnpm/npm/yarn を自動判定。無ければスキップ)
#   SANDBOX_DENY_HOSTS    create 後に遮断するホスト一覧(既定: github.com,*.github.com,*.githubusercontent.com。
#                         "none" で遮断しない)
#
# 使い方は usage を参照。メインが [dev-step-implement] で使う。
# source されたときは関数定義のみを読み込み、main は実行しない(lint.sh --guard-only が
# is_forbidden_path() を直接テストするため)。

usage() {
  cat >&2 <<'EOF'
使い方: sandbox.sh <サブコマンド> <タスク> [引数]

  create   <タスク>                       VM を作り、必要に応じてランタイムを入れ、GitHub への通信を止める
  recreate <タスク>                       壊れた VM だけを消して create し直す(置き場所と記録は残す)
  prepare  <タスク> [--force]             今の作業ツリーから受け入れ要件と spec-design.html を除いて作業場所に書き出す。
                                          取り込んでいない implementer の変更があれば止まる(--force で捨てる)
  run      <タスク> <プロンプトのファイル> [--continue]
                                          VM の中で implementer を動かし、報告を標準出力に出す。
                                          --continue は同じ VM の直前の会話を続ける
  collect  <タスク>                       VM での変更を、元のリポジトリの作業ツリーに取り込む
  rm       <タスク>                       VM と置き場所を消す(PR のマージ後に使う)

<タスク> は英小文字・数字・ハイフン(例: 23-user-auth)。
置き場所は ~/.cache/claude-sandbox/<タスク>/ で、作業場所は ws/、委譲プロンプトは prompt.md に書く。
EOF
  exit 2
}

die() {
  echo "sandbox: $*" >&2
  exit 1
}

vm_exists() {
  sbx --no-input inspect "$vm" >/dev/null 2>&1
}

vm_stop() {
  if vm_exists; then
    sbx --no-input stop "$vm" >/dev/null 2>&1 || true
  fi
}

# スナップショット用の git。設定はホスト側の $snap にしか無く、VM からは書き換えられない。
# フック・fsmonitor・テンプレートは使わない。作業場所の .gitattributes は $snap/info/attributes で打ち消す
snapgit() {
  git --git-dir="$snap" --work-tree="$ws" \
    -c core.hooksPath=/dev/null -c core.fsmonitor=false -c core.quotePath=false "$@"
}

is_tree_id() {
  [[ "$1" =~ ^[0-9a-f]{40}([0-9a-f]{24})?$ ]]
}

# パスが collect で取り込めないものなら 0 を返す
is_forbidden_path() {
  # ホスト(macOS)のファイルシステムは大文字小文字を区別しないので、すべて小文字にしてから比べる
  local lower name
  lower="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
  case "$lower" in *acceptance* | *spec-design.html) return 0 ;; esac
  case "/$lower" in */.claude/*) return 0 ;; esac
  name="${lower##*/}"
  case "$name" in claude.md | claude.local.md) return 0 ;; esac
  [ "$lower" = ".mcp.json" ] && return 0
  case "$lower" in
    docs/adr/*) return 0 ;;
    docs/*) case "$name" in design.md | acceptance.md | impl.md | spec-design.html) return 0 ;; esac ;;
  esac
  return 1
}

# 今の作業ツリーの状態を、元のリポジトリの index を変えずに tree オブジェクトにして出力する。
# 追跡しているファイル(add 済みの新しいファイルを含む)の変更・削除と、gitignore の対象でない
# 新しいファイルを含む。新しいファイルのうちパスのどこかの要素が "." で始まるものは、
# collect が取り込んだものを除いて含めない。
worktree_tree() {
  local tmp idx tree collected="$base_dir/collected"
  tmp="$(mktemp -d)"
  idx="$tmp/index"
  # add 済みで未コミットの新しいファイルも含めるため、本物の index の写しから始める
  if ! cp "$(git -C "$repo" rev-parse --absolute-git-dir)/index" "$idx" 2>/dev/null; then
    GIT_INDEX_FILE="$idx" git -C "$repo" read-tree HEAD || { rm -rf "$tmp"; return 1; }
  fi
  GIT_INDEX_FILE="$idx" git -C "$repo" add -u -- . || { rm -rf "$tmp"; return 1; }
  GIT_INDEX_FILE="$idx" git -C "$repo" ls-files --others --exclude-standard -z >"$tmp/others" ||
    { rm -rf "$tmp"; return 1; }
  while IFS= read -r -d '' f; do
    case "/$f" in
      */.*)
        if [ -f "$collected" ] && grep -Fxq -- "$f" "$collected"; then
          printf '%s\0' "$f"
        else
          echo "sandbox: パスに \".\" で始まる要素がある新しいファイルは書き出しません: $f" >&2
        fi
        ;;
      *) printf '%s\0' "$f" ;;
    esac
  done <"$tmp/others" >"$tmp/add"
  GIT_INDEX_FILE="$idx" git -C "$repo" update-index --add -z --stdin <"$tmp/add" || { rm -rf "$tmp"; return 1; }
  tree="$(GIT_INDEX_FILE="$idx" git -C "$repo" write-tree)" || { rm -rf "$tmp"; return 1; }
  rm -rf "$tmp"
  is_tree_id "$tree" || return 1
  printf '%s\n' "$tree"
}

# 作業場所の今の状態を index に載せ、その tree を出力する(スナップショット用の git で)
ws_tree() {
  snapgit add -A >/dev/null && snapgit write-tree
}

base_tree() {
  snapgit rev-parse "$(cat "$base_dir/base")^{tree}"
}

# 作業場所の index の状態を新しい base にする
advance_base() {
  local commit
  commit="$(snapgit -c user.name=claude-sandbox -c user.email=claude-sandbox@localhost -c commit.gpgsign=false \
    commit -q --no-verify --allow-empty -m "sandbox collected" && snapgit rev-parse HEAD)"
  printf '%s\n' "$commit" >"$base_dir/base"
}

setup_runtime_in_vm() {
  if [ -n "${SANDBOX_SETUP_CMD:-}" ]; then
    sbx --no-input exec "$vm" bash -lc "$SANDBOX_SETUP_CMD" >&2
    return 0
  fi
  # package.json の packageManager が bun@<ver> なら自動で導入する
  if [ -f "$repo/package.json" ] && command -v jq >/dev/null 2>&1; then
    local pm version
    pm="$(jq -r '.packageManager // empty' "$repo/package.json")"
    if [[ "$pm" =~ ^bun@([0-9][0-9A-Za-z.+-]*)$ ]]; then
      version="${BASH_REMATCH[1]}"
      sbx --no-input exec "$vm" curl -fsSL https://bun.sh/install -o /tmp/bun-install.sh
      sbx --no-input exec -e BUN_INSTALL=/home/agent/.local "$vm" bash /tmp/bun-install.sh "bun-v$version" >&2
      echo "sandbox: bun $(sbx --no-input exec "$vm" bun --version) を導入しました" >&2
    fi
  fi
}

install_deps_in_vm() {
  if [ -n "${SANDBOX_INSTALL_CMD:-}" ]; then
    sbx --no-input exec -w "$ws" "$vm" bash -lc "$SANDBOX_INSTALL_CMD" >&2
    return 0
  fi
  if [ -f "$ws/bun.lock" ] || [ -f "$ws/bun.lockb" ]; then
    sbx --no-input exec -w "$ws" "$vm" bun install --frozen-lockfile >&2
  elif [ -f "$ws/pnpm-lock.yaml" ]; then
    sbx --no-input exec -w "$ws" "$vm" pnpm install --frozen-lockfile >&2
  elif [ -f "$ws/package-lock.json" ]; then
    sbx --no-input exec -w "$ws" "$vm" npm ci >&2
  elif [ -f "$ws/yarn.lock" ]; then
    sbx --no-input exec -w "$ws" "$vm" yarn install --frozen-lockfile >&2
  fi
}

cmd_create() {
  vm_exists && die "VM $vm はもうあります。壊れたなら recreate、使い終わったなら rm してください"
  mkdir -p "$ws"
  rm -f "$base_dir/created"
  sbx --no-input create --name "$vm" claude "$ws" >&2
  # ここから先で失敗したら、通信を止めていない VM を残さない
  trap 'echo "sandbox: create の途中で失敗したので VM を消します" >&2; sbx --no-input rm --force "$vm" >/dev/null 2>&1 || true' ERR
  setup_runtime_in_vm
  if [ "$deny_hosts" != "none" ] && [ -n "$deny_hosts" ]; then
    sbx --no-input policy deny network "$deny_hosts" --sandbox "$vm" >&2
  fi
  trap - ERR
  date -u +%Y-%m-%dT%H:%M:%SZ >"$base_dir/created"
  echo "sandbox: VM $vm を作りました(遮断ホスト: ${deny_hosts})" >&2
}

cmd_recreate() {
  if vm_exists; then
    sbx --no-input rm --force "$vm" >&2
  fi
  cmd_create
  echo "sandbox: 置き場所は残しました。VM の中の会話は消えたので、次の run は --continue を付けずに引き継いでください" >&2
}

cmd_prepare() {
  local force=0
  if [ $# -ge 1 ]; then
    [ "$1" = "--force" ] || usage
    force=1
  fi
  mkdir -p "$ws"
  vm_stop

  # 取り込んでいない implementer の変更を黙って消さない
  if [ -f "$base_dir/base" ] && [ "$force" -eq 0 ]; then
    local now
    now="$(ws_tree)" || die "作業場所の状態を読めません。prepare --force でやり直してください"
    if [ "$now" != "$(base_tree)" ]; then
      die "作業場所に、まだ取り込んでいない implementer の変更があります。collect してください(捨てるなら --force)"
    fi
  fi

  local s
  read_rule_skills
  for s in "${rule_skills[@]+"${rule_skills[@]}"}"; do
    [ -f "$HOME/.claude/skills/$s/SKILL.md" ] ||
      die "規約スキルが見つかりません: ~/.claude/skills/${s}。implementer が規約なしで実装しないよう止めます"
  done

  local tree
  tree="$(worktree_tree)" || die "元のリポジトリの作業ツリーを読めません"

  # 途中で失敗したら、次の prepare が「取り込んでいない変更」と誤って止まらないよう、先に base を消す
  rm -f "$base_dir/base"
  # VM がマウントしているディレクトリ自体は消さず、中身だけを入れ替える
  find "$ws" -mindepth 1 -maxdepth 1 -exec rm -rf {} +
  # 受け入れ要件と spec-design.html を除いて書き出す。.claude/hooks/ は acceptance-guard.sh を含むので別に書き出す
  git -C "$repo" archive "$tree" -- . ':(exclude,icase)*acceptance*' ':(exclude,icase)*spec-design.html' | tar -x -C "$ws"
  if [ -n "$(git -C "$repo" ls-tree -d "$tree" .claude/hooks)" ]; then
    git -C "$repo" archive "$tree" -- .claude/hooks | tar -x -C "$ws"
  fi

  # 規約スキルを写す。SKILL.md と references/ だけ(評価の出力などは写さない)
  local src dst
  for s in "${rule_skills[@]+"${rule_skills[@]}"}"; do
    src="$HOME/.claude/skills/$s"
    dst="$ws/.claude/skills/$s"
    mkdir -p "$dst"
    cp -L "$src/SKILL.md" "$dst/SKILL.md"
    if [ -d "$src/references" ]; then
      cp -RL "$src/references" "$dst/references"
    fi
  done

  # スナップショット(ホスト側。マウントの外)
  rm -rf "$snap"
  git -c init.templateDir= init -q --bare "$snap"
  mkdir -p "$snap/info"
  printf '%s\n' '* -text -filter -ident' >"$snap/info/attributes"
  snapgit add -A -f
  snapgit -c user.name=claude-sandbox -c user.email=claude-sandbox@localhost -c commit.gpgsign=false \
    commit -q --no-verify -m "sandbox snapshot"
  snapgit rev-parse HEAD >"$base_dir/base.new"

  # VM の中で implementer が差分を見るための git。VM の中で作る(ホスト側では使わない)
  if vm_exists; then
    sbx --no-input exec -w "$ws" "$vm" git init -q
    sbx --no-input exec -w "$ws" "$vm" git add -A -f
    sbx --no-input exec -w "$ws" "$vm" git -c user.name=claude-sandbox -c user.email=claude-sandbox@localhost \
      commit -q --no-verify -m "sandbox snapshot"
  fi

  mv "$base_dir/base.new" "$base_dir/base"
  echo "sandbox: 作業場所を書き出しました: $ws" >&2
}

cmd_run() {
  [ $# -ge 1 ] || usage
  local prompt_file="$1"
  shift
  local cont=()
  if [ $# -ge 1 ]; then
    [ "$1" = "--continue" ] || usage
    cont=(--continue)
  fi
  [ -f "$prompt_file" ] || die "プロンプトのファイルがありません: $prompt_file"
  [ -f "$base_dir/base" ] || die "作業場所がありません。先に prepare してください"
  vm_exists || die "VM $vm がありません。先に create してください"
  [ -f "$base_dir/created" ] || die "VM $vm の create が終わっていません(通信遮断が済んでいない可能性があります)。recreate してください"
  local prompt
  prompt="$(cat "$prompt_file")"
  install_deps_in_vm
  # VM は使い捨てなので権限確認は外す。hook(acceptance ガード)はこの指定でも止める
  sbx --no-input exec -w "$ws" "$vm" claude --agent "$agent_name" --dangerously-skip-permissions \
    ${cont[@]+"${cont[@]}"} -p "$prompt"
}

cmd_collect() {
  [ -f "$base_dir/base" ] || die "作業場所がありません。先に prepare してください"
  vm_stop
  local base now
  base="$(cat "$base_dir/base")"
  now="$(ws_tree)" || die "作業場所の状態を読めません"
  if [ "$now" = "$(base_tree)" ]; then
    echo "sandbox: 取り込んでいない変更はありません" >&2
    return 0
  fi

  # 取り込めないパスとシンボリックリンク。リネームは削除と追加に分けて見る
  local meta p newmode bad=() links=()
  while IFS= read -r -d '' meta && IFS= read -r -d '' p; do
    newmode="$(printf '%s' "$meta" | cut -d' ' -f2)"
    is_forbidden_path "$p" && bad+=("$p")
    [ "$newmode" = "120000" ] && links+=("$p")
  done < <(snapgit diff-index --cached --raw --no-renames -z "$base")
  if [ ${#bad[@]} -gt 0 ]; then
    die "取り込めないパス(受け入れ要件・.claude/・CLAUDE.md・CLAUDE.local.md・.mcp.json・タスクの文書・ADR)に触れる変更があるので、何も取り込みません。run --continue で implementer に戻させてから collect し直してください: ${bad[*]}"
  fi
  if [ ${#links[@]} -gt 0 ]; then
    die "シンボリックリンクの追加・変更があるので、何も取り込みません。run --continue で implementer に戻させてから collect し直してください: ${links[*]}"
  fi

  snapgit diff-index --cached -p --binary --no-renames "$base" >"$base_dir/patch"
  if ! git -C "$repo" apply --check --binary "$base_dir/patch" 2>"$base_dir/apply-error"; then
    cat "$base_dir/apply-error" >&2
    die "元の作業ツリーに当てられないので、何も取り込みません。メインが同じ箇所を変えたか、書き出していないファイル(gitignore の対象や、\".\" で始まる未追跡ファイル)と同じパスを implementer が作った可能性があります。メインの変更を戻すか、run --continue で implementer に戻させてから collect し直してください"
  fi
  git -C "$repo" apply --binary "$base_dir/patch"

  # 取り込んだ新しいファイルを記録する(次の prepare で、"." で始まる要素を含むものも書き出すため)
  snapgit diff-index --cached --name-only --no-renames --diff-filter=A -z "$base" |
    tr '\0' '\n' >>"$base_dir/collected"
  # 取り込んだ状態を base にする(続けて run --continue → collect したときに、増えた分だけを当てる)
  advance_base
  git -C "$repo" apply --stat "$base_dir/patch"
}

cmd_rm() {
  if vm_exists; then
    sbx --no-input rm --force "$vm" >&2
  fi
  rm -rf "$base_dir"
  echo "sandbox: VM $vm と置き場所を消しました" >&2
}

main() {
  set -euo pipefail
  [ $# -ge 2 ] || usage
  local cmd="$1"
  local task="$2"
  shift 2

  [[ "$task" =~ ^[a-z0-9][a-z0-9-]{0,40}[a-z0-9]$ ]] || die "タスク名は英小文字・数字・ハイフンで 2〜42 文字にしてください: $task"

  command -v sbx >/dev/null 2>&1 || die "sbx が見つかりません。Docker Sandboxes の導入をユーザーに依頼してください"

  script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  repo="$(git -C "$script_dir" rev-parse --show-toplevel)"
  base_dir="${SANDBOX_HOME:-$HOME/.cache/claude-sandbox}/$task"
  ws="$base_dir/ws"
  snap="$base_dir/git"
  vm_prefix="${SANDBOX_VM_PREFIX:-dev}"
  vm="${vm_prefix}-${task}"
  agent_name="${SANDBOX_AGENT:-implementer}"

  # VM の中で読ませる規約スキルの一覧。スキルを増やすときは一覧のファイルだけを直す
  skills_list="$script_dir/sandbox-skills.txt"

  # VM から止める通信(リポジトリが公開の場合、clone で受け入れテストが読めるのを防ぐ)
  deny_hosts="${SANDBOX_DENY_HOSTS:-github.com,*.github.com,*.githubusercontent.com}"

  case "$cmd" in
    create) cmd_create "$@" ;;
    recreate) cmd_recreate "$@" ;;
    prepare) cmd_prepare "$@" ;;
    run) cmd_run "$@" ;;
    collect) cmd_collect "$@" ;;
    rm) cmd_rm "$@" ;;
    *) usage ;;
  esac
}

# 一覧のファイルからスキル名を読む(空行と # 以降は無視)。ファイルが無ければ空のまま
read_rule_skills() {
  rule_skills=()
  [ -f "$skills_list" ] || return 0
  local line
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%%#*}"
    line="$(printf '%s' "$line" | tr -d '[:space:]')"
    [ -z "$line" ] && continue
    [[ "$line" =~ ^[A-Za-z0-9._-]+$ ]] || die "規約スキルの一覧に、スキル名として使えない行があります: $line"
    rule_skills+=("$line")
  done <"$skills_list"
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  main "$@"
fi
