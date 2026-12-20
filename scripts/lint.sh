#!/usr/bin/env bash
# リポジトリ全体の静的検証スクリプト。
# - 見出し ID 参照整合（hooks/heading-id-check.sh --check）
# - 対象シェルスクリプトの構文チェック（bash -n）
# - 対象シェルスクリプトの shellcheck 静的解析（デフォルト全レベル）
#
# macOS 標準の /bin/bash (3.2) 互換（連想配列・bash 4+ 専用構文は使わない）。

set -euo pipefail

usage() {
  cat <<'EOF'
使い方: scripts/lint.sh [--heading-only | --shell-only | -h | --help]

  (引数なし)      見出し ID チェック + シェルスクリプト構文チェック + shellcheck をすべて実行
  --heading-only  hooks/heading-id-check.sh --check のみ実行
  --shell-only    bash -n と shellcheck のみ実行
  -h, --help      このヘルプを表示

終了コード:
  0  実行したすべてのチェックが通過
  1  1 つ以上のチェックが失敗、または shellcheck 未導入
  2  引数エラー
EOF
}

die_usage() {
  echo "lint: $*" >&2
  exit 2
}

run_heading=1
run_shell=1
heading_only=0
shell_only=0

while [ $# -gt 0 ]; do
  case "$1" in
    --heading-only)
      heading_only=1
      shift
      ;;
    --shell-only)
      shell_only=1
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

if [ "$heading_only" -eq 1 ] && [ "$shell_only" -eq 1 ]; then
  die_usage "--heading-only と --shell-only は同時に指定できません"
fi

if [ "$heading_only" -eq 1 ]; then
  run_shell=0
elif [ "$shell_only" -eq 1 ]; then
  run_heading=0
fi

script_dir="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(CDPATH='' cd -- "$script_dir/.." && pwd)"
bash_bin="${BASH:-bash}"

collect_shell_scripts() {
  shell_scripts=()
  local f d name
  for f in "$repo_root"/hooks/*.sh "$repo_root"/scripts/*.sh; do
    [ -f "$f" ] || continue
    case "${f##*/}" in *.bak*) continue ;; esac
    shell_scripts+=("$f")
  done
  for d in "$repo_root"/*/; do
    [ -f "${d}SKILL.md" ] || continue
    name=${d%/}
    name=${name##*/}
    [ "$name" = "archive" ] && continue
    for f in "${d}"scripts/*.sh; do
      [ -f "$f" ] || continue
      case "${f##*/}" in *.bak*) continue ;; esac
      shell_scripts+=("$f")
    done
  done
}

failed=0

if [ "$run_heading" -eq 1 ]; then
  echo "==> heading-id-check"
  if ! (CDPATH='' cd -- "$repo_root" && "$bash_bin" "$repo_root/hooks/heading-id-check.sh" --check); then
    failed=1
  fi
fi

if [ "$run_shell" -eq 1 ]; then
  collect_shell_scripts
  if [ ${#shell_scripts[@]} -eq 0 ]; then
    echo "lint: 対象のシェルスクリプトが見つかりませんでした" >&2
    failed=1
  else
    echo "==> bash -n (${#shell_scripts[@]} files)"
    syntax_ok=1
    for f in "${shell_scripts[@]}"; do
      if ! "$bash_bin" -n "$f"; then
        syntax_ok=0
        failed=1
      fi
    done
    if [ "$syntax_ok" -eq 1 ]; then
      echo "bash -n: 問題なし (${#shell_scripts[@]} files)"
    fi

    echo "==> shellcheck (${#shell_scripts[@]} files)"
    if ! command -v shellcheck >/dev/null 2>&1; then
      echo "lint: shellcheck が見つかりません。導入してから再実行してください:" >&2
      echo "  macOS:  brew install shellcheck" >&2
      echo "  Ubuntu: sudo apt-get install -y shellcheck" >&2
      failed=1
    else
      if shellcheck "${shell_scripts[@]}"; then
        echo "shellcheck: 問題なし (${#shell_scripts[@]} files)"
      else
        failed=1
      fi
    fi
  fi
fi

exit "$failed"
