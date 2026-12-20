#!/usr/bin/env bash
# リポジトリ全体の静的検証スクリプト。
# - 見出し ID 参照整合（hooks/heading-id-check.sh --check）
# - スキル構造・README 記載チェック
# - 対象シェルスクリプトの構文チェック（bash -n）と shellcheck 静的解析（全レベル）
# - Python フックの構文チェック（python3 -m py_compile、キャッシュ隔離）と ruff 静的解析
# - GitHub Actions ワークフローの actionlint 静的解析
#
# macOS 標準の /bin/bash (3.2) 互換（連想配列・bash 4+ 専用構文は使わない）。

set -euo pipefail

usage() {
  cat <<'EOF'
使い方: scripts/lint.sh [--heading-only | --skills-only | --shell-only | --python-only | --workflow-only | -h | --help]

  (引数なし)       5 チェック（見出し ID・スキル構造/README・シェル・Python・ワークフロー）をすべて実行
  --heading-only   hooks/heading-id-check.sh --check のみ実行
  --skills-only    スキル構造・README.md / README.ja.md 記載チェックのみ実行
  --shell-only     シェルスクリプトの bash -n と shellcheck のみ実行
  --python-only    hooks/*.py の py_compile と ruff check のみ実行
  --workflow-only  .github/workflows/*.yml / *.yaml の actionlint のみ実行
  -h, --help       このヘルプを表示

終了コード:
  0  実行したすべてのチェックが通過
  1  1 つ以上のチェックが失敗、または必須ツール未導入
  2  引数エラー（排他オプションの同時指定を含む）
EOF
}

die_usage() {
  echo "lint: $*" >&2
  exit 2
}

run_heading=1
run_skills=1
run_shell=1
run_python=1
run_workflow=1

only_target=""
only_count=0

while [ $# -gt 0 ]; do
  case "$1" in
    --heading-only)
      only_target="heading"
      only_count=$((only_count + 1))
      shift
      ;;
    --skills-only)
      only_target="skills"
      only_count=$((only_count + 1))
      shift
      ;;
    --shell-only)
      only_target="shell"
      only_count=$((only_count + 1))
      shift
      ;;
    --python-only)
      only_target="python"
      only_count=$((only_count + 1))
      shift
      ;;
    --workflow-only)
      only_target="workflow"
      only_count=$((only_count + 1))
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      die_usage "不明な引数です: ${1}（--help で使い方を確認してください）"
      ;;
  esac
done

if [ "$only_count" -gt 1 ]; then
  die_usage "--*-only オプションは同時に 1 つしか指定できません"
fi

if [ "$only_count" -eq 1 ]; then
  run_heading=0
  run_skills=0
  run_shell=0
  run_python=0
  run_workflow=0
  case "$only_target" in
    heading) run_heading=1 ;;
    skills) run_skills=1 ;;
    shell) run_shell=1 ;;
    python) run_python=1 ;;
    workflow) run_workflow=1 ;;
  esac
fi

script_dir="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(CDPATH='' cd -- "$script_dir/.." && pwd)"
bash_bin="${BASH:-bash}"

py_tmp=""
# trap から間接呼び出しされるため SC2329 を抑止
# shellcheck disable=SC2329
cleanup() {
  if [ -n "$py_tmp" ] && [ -d "$py_tmp" ]; then
    rm -rf "$py_tmp"
  fi
}
trap cleanup EXIT
trap 'cleanup; exit 130' INT
trap 'cleanup; exit 143' TERM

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

collect_python_scripts() {
  python_scripts=()
  local f
  for f in "$repo_root"/hooks/*.py; do
    [ -f "$f" ] || continue
    case "${f##*/}" in *.bak*) continue ;; esac
    python_scripts+=("$f")
  done
}

collect_workflow_files() {
  workflow_files=()
  local f
  for f in "$repo_root"/.github/workflows/*.yml "$repo_root"/.github/workflows/*.yaml; do
    [ -f "$f" ] || continue
    workflow_files+=("$f")
  done
}

check_skills_structure() {
  local skill_count=0
  local skill_errors=0
  local d dir_path name sf ref_dir ref_file entry_match readme needle
  local bt='`'
  local rule_ref='規約: CLAUDE.md「スキル保存スタイル」「必ず守ること」'

  for readme in "$repo_root/README.md" "$repo_root/README.ja.md"; do
    if [ ! -f "$readme" ]; then
      echo "skills: 必須一覧ファイル ${readme#"$repo_root"/} が見つかりません。リポジトリ直下に配置してください（${rule_ref}）" >&2
      skill_errors=$((skill_errors + 1))
    fi
  done

  for d in "$repo_root"/*/; do
    [ -d "$d" ] || continue
    dir_path="${d%/}"
    name="${dir_path##*/}"
    case "$name" in
      agents | archive | docs | hooks | scripts) continue ;;
    esac

    skill_count=$((skill_count + 1))

    case "$name" in
      *-workspace)
        echo "skills: 兄弟ディレクトリ ${name} がリポジトリ直下にあります（評価出力がスキル外へ分散します）。対象スキル配下の <skill>/workspace/ へ移動してください（${rule_ref}）" >&2
        skill_errors=$((skill_errors + 1))
        continue
        ;;
    esac

    if ! LC_ALL=C grep -Eq '^[a-z0-9][a-z0-9-]*$' <<< "$name"; then
      echo "skills: ディレクトリ名 ${name} が kebab-case ではありません（スキル自動探索の命名規則に反します）。英小文字・数字・ハイフンだけの名前へ変更してください（${rule_ref}）" >&2
      skill_errors=$((skill_errors + 1))
    fi

    entry_match="$(find "$dir_path" -mindepth 1 -maxdepth 1 -type f -name 'SKILL.md' 2>/dev/null || true)"
    if [ -z "$entry_match" ]; then
      echo "skills: ${name}/SKILL.md（大文字固定の通常ファイル）が見つかりません（ケース区別環境でスキルを認識できません）。${name}/SKILL.md を作成・リネームしてください（${rule_ref}）" >&2
      skill_errors=$((skill_errors + 1))
    fi

    ref_dir="$(find "$dir_path" -mindepth 1 -maxdepth 1 -type d -name 'references' 2>/dev/null || true)"
    if [ -z "$ref_dir" ]; then
      echo "skills: ${name}/references/（小文字固定のディレクトリ）が見つかりません（ルール本体を SKILL.md から分離する規約に反します）。${name}/references/ を作成し rules.md 等を配置してください（${rule_ref}）" >&2
      skill_errors=$((skill_errors + 1))
    else
      ref_file="$(find "$dir_path/references" -mindepth 1 -name '.*' -prune -o -type f -print 2>/dev/null | head -n 1 || true)"
      if [ -z "$ref_file" ]; then
        echo "skills: ${name}/references/ 配下に実ファイルがありません（隠しファイルを除き 1 件以上必要です）。ルール本体（例: ${name}/references/rules.md）を配置してください（${rule_ref}）" >&2
        skill_errors=$((skill_errors + 1))
      fi
    fi

    for sf in "$dir_path"/*.skill; do
      [ -e "$sf" ] || continue
      if [ "${sf##*/}" != "${name}.skill" ]; then
        echo "skills: 配布バイナリ ${name}/${sf##*/} のファイル名がディレクトリ名と一致しません（配布物とスキルの対応が崩れます）。${name}/${name}.skill へリネームしてください（${rule_ref}）" >&2
        skill_errors=$((skill_errors + 1))
      fi
    done

    needle="[${bt}${name}${bt}](./${name}/SKILL.md)"
    for readme in "$repo_root/README.md" "$repo_root/README.ja.md"; do
      [ -f "$readme" ] || continue
      if ! grep -Fq -- "$needle" "$readme"; then
        echo "skills: ${readme#"$repo_root"/} のスキル一覧表に ${name} の記載がありません（利用者がスキルを発見できません）。一覧表に ${needle} の行を追記してください（${rule_ref}）" >&2
        skill_errors=$((skill_errors + 1))
      fi
    done
  done

  if [ "$skill_count" -eq 0 ]; then
    echo "skills: 検査対象のスキルディレクトリが見つかりませんでした" >&2
    return 1
  fi

  if [ "$skill_errors" -gt 0 ]; then
    return 1
  fi

  echo "skills: 問題なし ($skill_count skills)"
  return 0
}

failed=0

if [ "$run_heading" -eq 1 ]; then
  echo "==> heading-id-check"
  if ! (CDPATH='' cd -- "$repo_root" && "$bash_bin" "$repo_root/hooks/heading-id-check.sh" --check); then
    failed=1
  fi
fi

if [ "$run_skills" -eq 1 ]; then
  echo "==> skills structure & README"
  if ! check_skills_structure; then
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

if [ "$run_python" -eq 1 ]; then
  collect_python_scripts
  if [ ${#python_scripts[@]} -eq 0 ]; then
    echo "lint: 対象の Python フックが見つかりませんでした" >&2
    failed=1
  else
    echo "==> python3 -m py_compile (${#python_scripts[@]} files)"
    if ! command -v python3 >/dev/null 2>&1; then
      echo "lint: python3 が見つかりません。導入してから再実行してください:" >&2
      echo "  macOS:  brew install python" >&2
      echo "  Ubuntu: sudo apt-get install -y python3" >&2
      failed=1
    else
      py_tmp="$(mktemp -d)"
      if PYTHONPYCACHEPREFIX="$py_tmp" python3 -m py_compile "${python_scripts[@]}"; then
        echo "py_compile: 問題なし (${#python_scripts[@]} files)"
      else
        failed=1
      fi
    fi

    echo "==> ruff check (${#python_scripts[@]} files)"
    if ! command -v ruff >/dev/null 2>&1; then
      echo "lint: ruff が見つかりません。導入してから再実行してください:" >&2
      echo "  macOS:  brew install ruff" >&2
      echo "  Ubuntu: pipx install ruff" >&2
      failed=1
    else
      if ruff check --no-cache --isolated --select E4,E7,E9,F,W,SIM "${python_scripts[@]}"; then
        echo "ruff: 問題なし (${#python_scripts[@]} files)"
      else
        failed=1
      fi
    fi
  fi
fi

if [ "$run_workflow" -eq 1 ]; then
  collect_workflow_files
  if [ ${#workflow_files[@]} -eq 0 ]; then
    echo "lint: 対象の GitHub Actions ワークフローが見つかりませんでした" >&2
    failed=1
  else
    echo "==> actionlint (${#workflow_files[@]} files)"
    if ! command -v actionlint >/dev/null 2>&1; then
      echo "lint: actionlint が見つかりません。導入してから再実行してください:" >&2
      echo "  macOS:  brew install actionlint" >&2
      echo "  Linux:  go install github.com/rhysd/actionlint/cmd/actionlint@latest" >&2
      failed=1
    else
      if actionlint "${workflow_files[@]}"; then
        echo "actionlint: 問題なし (${#workflow_files[@]} files)"
      else
        failed=1
      fi
    fi
  fi
fi

exit "$failed"
