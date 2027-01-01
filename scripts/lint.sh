#!/usr/bin/env bash
# リポジトリ全体の静的検証スクリプト。
# - 見出し ID 参照整合（hooks/heading-id-check.sh --check）
# - スキル構造・SKILL.md YAML frontmatter・README 記載チェック
# - 対象シェルスクリプトの構文チェック（bash -n）と shellcheck 静的解析（全レベル）
# - Python フックの構文チェック（python3 -m py_compile、キャッシュ隔離）と ruff 静的解析（ANN 型アノテーション含む）
# - GitHub Actions ワークフローの actionlint 静的解析
# - 隔離ガード検証（hooks/acceptance-guard.sh スモークテスト + scripts/sandbox.sh 除外整合）
#
# macOS 標準の /bin/bash (3.2) 互換（連想配列・bash 4+ 専用構文は使わない）。

set -euo pipefail

usage() {
  cat <<'EOF'
使い方: scripts/lint.sh [--heading-only | --skills-only | --shell-only | --python-only | --workflow-only | --guard-only | -h | --help]

  (引数なし)       6 チェック（見出し ID・スキル構造/README・シェル・Python・ワークフロー・隔離ガード）をすべて実行
  --heading-only   hooks/heading-id-check.sh --check のみ実行
  --skills-only    スキル構造・SKILL.md YAML frontmatter・README.md / README.ja.md 記載チェックのみ実行
  --shell-only     シェルスクリプトの bash -n と shellcheck のみ実行
  --python-only    hooks/*.py の py_compile と ruff check（E4,E7,E9,F,W,SIM,ANN）のみ実行
  --workflow-only  .github/workflows/*.yml / *.yaml の actionlint のみ実行
  --guard-only     hooks/acceptance-guard.sh スモークテストと scripts/sandbox.sh 隔離整合のみ実行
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
run_guard=1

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
    --guard-only)
      only_target="guard"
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
  run_guard=0
  case "$only_target" in
    heading) run_heading=1 ;;
    skills) run_skills=1 ;;
    shell) run_shell=1 ;;
    python) run_python=1 ;;
    workflow) run_workflow=1 ;;
    guard) run_guard=1 ;;
  esac
fi

script_dir="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(CDPATH='' cd -- "$script_dir/.." && pwd)"
bash_bin="${BASH:-bash}"

py_tmp=""
guard_tmp=""
# trap から間接呼び出しされるため SC2329 を抑止
# shellcheck disable=SC2329
cleanup() {
  if [ -n "$py_tmp" ] && [ -d "$py_tmp" ]; then
    rm -rf "$py_tmp"
  fi
  if [ -n "$guard_tmp" ] && [ -d "$guard_tmp" ]; then
    rm -rf "$guard_tmp"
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

check_skill_frontmatter() {
  local file=$1
  local expected_name=$2
  local rule_ref='規約: CLAUDE.md「スキル保存スタイル」'
  local cr=$'\r'
  local line=""
  local line_no=0
  local closed=0
  local name_count=0
  local name_val=""
  local has_desc=0
  local raw_val=""
  local fm_errors=0
  local old_lc="${LC_ALL-}"
  local had_lc=0
  [ "${LC_ALL+x}" = "x" ] && had_lc=1

  if [ ! -r "$file" ]; then
    echo "skills: ${file#"$repo_root"/} を読み取れません（権限不足または入出力エラーのため YAML frontmatter を検証できません）。読み取り権限を確認して修正してください（${rule_ref}）" >&2
    return 1
  fi

  while IFS= read -r line || [ -n "$line" ]; do
    line=${line%"$cr"}
    line_no=$((line_no + 1))
    if [ "$line_no" -eq 1 ]; then
      if [ "$line" != "---" ]; then
        echo "skills: ${file#"$repo_root"/} の 1 行目が YAML frontmatter 開始区切り \`---\` ではありません（スキル探索や description トリガー判定が正しく機能しません）。ファイル先頭を \`---\` で始め、\`name:\` と \`description:\` を記述して \`---\` で閉じてください（${rule_ref}）" >&2
        return 1
      fi
      continue
    fi
    if [ "$line" = "---" ]; then
      closed=1
      break
    fi
    case "$line" in
      name:*)
        LC_ALL=C
        raw_val=${line#name:}
        raw_val=${raw_val#"${raw_val%%[![:space:]]*}"}
        raw_val=${raw_val%"${raw_val##*[![:space:]]}"}
        if [ "$had_lc" -eq 1 ]; then
          LC_ALL="$old_lc"
        else
          unset LC_ALL
        fi
        case "$raw_val" in
          \"*\")
            if [ "${#raw_val}" -ge 2 ]; then
              raw_val=${raw_val#\"}
              raw_val=${raw_val%\"}
            fi
            ;;
          \'*\')
            if [ "${#raw_val}" -ge 2 ]; then
              raw_val=${raw_val#\'}
              raw_val=${raw_val%\'}
            fi
            ;;
        esac
        name_count=$((name_count + 1))
        name_val="$raw_val"
        ;;
      description:*)
        has_desc=1
        ;;
    esac
  done < "$file"

  if [ "$line_no" -eq 0 ]; then
    echo "skills: ${file#"$repo_root"/} が空ファイルのため YAML frontmatter がありません（スキル探索や description トリガー判定が正しく機能しません）。ファイル先頭を \`---\` で始め、\`name: ${expected_name}\` と \`description:\` を記述して \`---\` で閉じてください（${rule_ref}）" >&2
    return 1
  fi

  if [ "$closed" -ne 1 ]; then
    echo "skills: ${file#"$repo_root"/} の YAML frontmatter に閉じ区切り \`---\` がありません（本文全体がメタデータ扱いになりトリガー判定が壊れます）。frontmatter 末尾に単独行の \`---\` を追加してください（${rule_ref}）" >&2
    return 1
  fi

  if [ "$name_count" -eq 0 ]; then
    echo "skills: ${file#"$repo_root"/} の YAML frontmatter にトップレベル \`name:\` がありません（スキル識別名とディレクトリ名の対応が検証できません）。frontmatter 内に \`name: ${expected_name}\` を 1 行追加してください（${rule_ref}）" >&2
    fm_errors=$((fm_errors + 1))
  elif [ "$name_count" -gt 1 ]; then
    echo "skills: ${file#"$repo_root"/} の YAML frontmatter にトップレベル \`name:\` が ${name_count} 件定義されています（スキル識別名が一意に定まりません）。\`name: ${expected_name}\` の 1 行だけを残してください（${rule_ref}）" >&2
    fm_errors=$((fm_errors + 1))
  elif [ -z "$name_val" ]; then
    echo "skills: ${file#"$repo_root"/} の YAML frontmatter のトップレベル \`name:\` の値が空です（スキル識別名とディレクトリ名の対応が検証できません）。\`name: ${expected_name}\` と値を記述してください（${rule_ref}）" >&2
    fm_errors=$((fm_errors + 1))
  elif [ "$name_val" != "$expected_name" ]; then
    echo "skills: ${file#"$repo_root"/} の frontmatter \`name: ${name_val}\` がディレクトリ名 \`${expected_name}\` と一致しません（スキル参照と探索名が食い違います）。\`name: ${expected_name}\` に揃えてください（${rule_ref}）" >&2
    fm_errors=$((fm_errors + 1))
  fi

  if [ "$has_desc" -ne 1 ]; then
    echo "skills: ${file#"$repo_root"/} の YAML frontmatter にトップレベル \`description:\` がありません（スキルのトリガー判定ができません）。frontmatter 内に TRIGGER / SKIP を含む \`description:\` を追加してください（${rule_ref}）" >&2
    fm_errors=$((fm_errors + 1))
  fi

  [ "$fm_errors" -eq 0 ]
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
    else
      if ! check_skill_frontmatter "$dir_path/SKILL.md" "$name"; then
        skill_errors=$((skill_errors + 1))
      fi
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
      if ruff check --no-cache --isolated --select E4,E7,E9,F,W,SIM,ANN "${python_scripts[@]}"; then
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

run_guard_cc_case() {
  local guard_hook=$1 rule_ref=$2 label=$3 expected=$4 payload=$5
  local out="" rc=0
  if out="$(printf '%s' "$payload" | "$bash_bin" "$guard_hook" 2>&1)"; then
    rc=0
  else
    rc=$?
  fi
  if [ "$expected" = "deny" ] && [ "$rc" -ne 2 ]; then
    echo "guard: acceptance-guard.sh (CC) が [${label}] を拒否できませんでした（rc=${rc}）。implementer から非公開ファイルが読める恐れがあるため hooks/acceptance-guard.sh の判定ロジックを修正してください（${rule_ref}）" >&2
    return 1
  elif [ "$expected" = "allow" ] && [ "$rc" -ne 0 ]; then
    echo "guard: acceptance-guard.sh (CC) が許可すべき [${label}] を誤って拒否しました（rc=${rc} out=${out}）。design.md / impl.md / ソースへのアクセスを妨げないよう判定ロジックを修正してください（${rule_ref}）" >&2
    return 1
  fi
  return 0
}

run_guard_agy_case() {
  local guard_hook=$1 rule_ref=$2 label=$3 expected=$4 payload=$5
  local out="" rc=0
  if out="$(printf '%s' "$payload" | "$bash_bin" "$guard_hook" 2>&1)"; then
    rc=0
  else
    rc=$?
  fi
  if [ "$expected" = "deny" ]; then
    if [ "$rc" -ne 0 ] || ! jq -e '.decision == "deny"' <<< "$out" >/dev/null 2>&1; then
      echo "guard: acceptance-guard.sh (AGY) が [${label}] を deny JSON (exit 0) で拒否できませんでした（rc=${rc} out=${out}）。Antigravity 形式で非公開ファイルが読める恐れがあるため hooks/acceptance-guard.sh を修正してください（${rule_ref}）" >&2
      return 1
    fi
  elif [ "$expected" = "allow" ]; then
    if [ "$rc" -ne 0 ] || [ "$out" != "{}" ]; then
      echo "guard: acceptance-guard.sh (AGY) が許可すべき [${label}] を {} (exit 0) で通しませんでした（rc=${rc} out=${out}）。hooks/acceptance-guard.sh の判定ロジックを修正してください（${rule_ref}）" >&2
      return 1
    fi
  fi
  return 0
}

check_isolation_guards() {
  local guard_hook="$repo_root/hooks/acceptance-guard.sh"
  local sandbox_script="$repo_root/scripts/sandbox.sh"
  local rule_ref='規約: task-docs [docs-ac] / [docs-spec-html]、dev-workflow [dev-step-implement]'
  local guard_errors=0
  local hook_cases=0
  local sandbox_cases=0
  local tool=""

  if [ ! -f "$guard_hook" ]; then
    echo "guard: hooks/acceptance-guard.sh が見つかりません（implementer からの非公開ファイル隔離が検証できません）。ファイルを配置してください（${rule_ref}）" >&2
    return 1
  fi
  if [ ! -f "$sandbox_script" ]; then
    echo "guard: scripts/sandbox.sh が見つかりません（VM 隔離の除外整合が検証できません）。ファイルを配置してください（${rule_ref}）" >&2
    return 1
  fi
  for tool in jq git tar; do
    if ! command -v "$tool" >/dev/null 2>&1; then
      echo "lint: ${tool} が見つかりません（隔離ガード検証に必要です）。導入してから再実行してください（規約: CLAUDE.md「必ず守ること」）" >&2
      return 1
    fi
  done

  guard_tmp="$(mktemp -d)" || {
    echo "guard: 一時ディレクトリの作成に失敗しました（隔離ガード検証のテスト領域を用意できません）。TMPDIR と権限を確認してください（${rule_ref}）" >&2
    return 1
  }
  local ws="$guard_tmp/ws"
  mkdir -p "$ws/docs/demo" "$ws/docs/adr/active" "$ws/src" "$ws/tests/acceptance" || {
    echo "guard: テスト用ディレクトリ構成の作成に失敗しました。ディスク容量・権限を確認してください（${rule_ref}）" >&2
    return 1
  }
  if ! {
    printf '# design\n' > "$ws/docs/demo/design.md" &&
      printf '# impl\n' > "$ws/docs/demo/impl.md" &&
      printf '<html></html>\n' > "$ws/docs/demo/spec-design.html" &&
      printf '<html></html>\n' > "$ws/docs/demo/v2-spec-design.html" &&
      printf '# ac\n' > "$ws/docs/demo/acceptance.md" &&
      printf '# adr\n' > "$ws/docs/adr/active/0001-test.md" &&
      printf 'export const ok = 1;\n' > "$ws/src/app.ts" &&
      printf 'test\n' > "$ws/tests/acceptance/demo.test.ts"
  }; then
    echo "guard: テスト用フィクスチャファイルの作成に失敗しました。ディスク容量・権限を確認してください（${rule_ref}）" >&2
    return 1
  fi

  # Claude Code 形式 (10 ケース)
  hook_cases=$((hook_cases + 1)); run_guard_cc_case "$guard_hook" "$rule_ref" "Read acceptance.md" deny "$(jq -nc --arg cwd "$ws" --arg p "$ws/docs/demo/acceptance.md" '{tool_name:"Read",cwd:$cwd,tool_input:{file_path:$p}}')" || guard_errors=$((guard_errors + 1))
  hook_cases=$((hook_cases + 1)); run_guard_cc_case "$guard_hook" "$rule_ref" "Read tests/acceptance/demo.test.ts" deny "$(jq -nc --arg cwd "$ws" --arg p "$ws/tests/acceptance/demo.test.ts" '{tool_name:"Read",cwd:$cwd,tool_input:{file_path:$p}}')" || guard_errors=$((guard_errors + 1))
  hook_cases=$((hook_cases + 1)); run_guard_cc_case "$guard_hook" "$rule_ref" "Read spec-design.html" deny "$(jq -nc --arg cwd "$ws" --arg p "$ws/docs/demo/spec-design.html" '{tool_name:"Read",cwd:$cwd,tool_input:{file_path:$p}}')" || guard_errors=$((guard_errors + 1))
  hook_cases=$((hook_cases + 1)); run_guard_cc_case "$guard_hook" "$rule_ref" "Read v2-spec-design.html" deny "$(jq -nc --arg cwd "$ws" --arg p "$ws/docs/demo/v2-spec-design.html" '{tool_name:"Read",cwd:$cwd,tool_input:{file_path:$p}}')" || guard_errors=$((guard_errors + 1))
  hook_cases=$((hook_cases + 1)); run_guard_cc_case "$guard_hook" "$rule_ref" "Grep docs/demo" deny "$(jq -nc --arg cwd "$ws" --arg p "$ws/docs/demo" '{tool_name:"Grep",cwd:$cwd,tool_input:{path:$p,pattern:"x"}}')" || guard_errors=$((guard_errors + 1))
  hook_cases=$((hook_cases + 1)); run_guard_cc_case "$guard_hook" "$rule_ref" "Bash cat spec-design.html" deny "$(jq -nc --arg cwd "$ws" '{tool_name:"Bash",cwd:$cwd,tool_input:{command:"cat docs/demo/spec-design.html"}}')" || guard_errors=$((guard_errors + 1))
  hook_cases=$((hook_cases + 1)); run_guard_cc_case "$guard_hook" "$rule_ref" "Bash git diff -- docs/demo" deny "$(jq -nc --arg cwd "$ws" '{tool_name:"Bash",cwd:$cwd,tool_input:{command:"git diff -- docs/demo"}}')" || guard_errors=$((guard_errors + 1))
  hook_cases=$((hook_cases + 1)); run_guard_cc_case "$guard_hook" "$rule_ref" "Read design.md" allow "$(jq -nc --arg cwd "$ws" --arg p "$ws/docs/demo/design.md" '{tool_name:"Read",cwd:$cwd,tool_input:{file_path:$p}}')" || guard_errors=$((guard_errors + 1))
  hook_cases=$((hook_cases + 1)); run_guard_cc_case "$guard_hook" "$rule_ref" "Read impl.md" allow "$(jq -nc --arg cwd "$ws" --arg p "$ws/docs/demo/impl.md" '{tool_name:"Read",cwd:$cwd,tool_input:{file_path:$p}}')" || guard_errors=$((guard_errors + 1))
  hook_cases=$((hook_cases + 1)); run_guard_cc_case "$guard_hook" "$rule_ref" "Bash git diff -- src/" allow "$(jq -nc --arg cwd "$ws" '{tool_name:"Bash",cwd:$cwd,tool_input:{command:"git diff -- src/"}}')" || guard_errors=$((guard_errors + 1))

  # Antigravity 形式 (10 ケース)
  hook_cases=$((hook_cases + 1)); run_guard_agy_case "$guard_hook" "$rule_ref" "read_file acceptance.md" deny "$(jq -nc --arg cwd "$ws" --arg p "$ws/docs/demo/acceptance.md" '{hookEventName:"PreToolUse",cwd:$cwd,toolCall:{name:"read_file",args:{Path:$p}}}')" || guard_errors=$((guard_errors + 1))
  hook_cases=$((hook_cases + 1)); run_guard_agy_case "$guard_hook" "$rule_ref" "read_file tests/acceptance/demo.test.ts" deny "$(jq -nc --arg cwd "$ws" --arg p "$ws/tests/acceptance/demo.test.ts" '{hookEventName:"PreToolUse",cwd:$cwd,toolCall:{name:"read_file",args:{Path:$p}}}')" || guard_errors=$((guard_errors + 1))
  hook_cases=$((hook_cases + 1)); run_guard_agy_case "$guard_hook" "$rule_ref" "read_file spec-design.html" deny "$(jq -nc --arg cwd "$ws" --arg p "$ws/docs/demo/spec-design.html" '{hookEventName:"PreToolUse",cwd:$cwd,toolCall:{name:"read_file",args:{Path:$p}}}')" || guard_errors=$((guard_errors + 1))
  hook_cases=$((hook_cases + 1)); run_guard_agy_case "$guard_hook" "$rule_ref" "read_file v2-spec-design.html" deny "$(jq -nc --arg cwd "$ws" --arg p "$ws/docs/demo/v2-spec-design.html" '{hookEventName:"PreToolUse",cwd:$cwd,toolCall:{name:"read_file",args:{Path:$p}}}')" || guard_errors=$((guard_errors + 1))
  hook_cases=$((hook_cases + 1)); run_guard_agy_case "$guard_hook" "$rule_ref" "grep_search docs/demo" deny "$(jq -nc --arg cwd "$ws" --arg p "$ws/docs/demo" '{hookEventName:"PreToolUse",cwd:$cwd,toolCall:{name:"grep_search",args:{SearchPath:$p,Query:"x"}}}')" || guard_errors=$((guard_errors + 1))
  hook_cases=$((hook_cases + 1)); run_guard_agy_case "$guard_hook" "$rule_ref" "run_command cat spec-design.html" deny "$(jq -nc --arg cwd "$ws" '{hookEventName:"PreToolUse",cwd:$cwd,toolCall:{name:"run_command",args:{CommandLine:"cat docs/demo/spec-design.html"}}}')" || guard_errors=$((guard_errors + 1))
  hook_cases=$((hook_cases + 1)); run_guard_agy_case "$guard_hook" "$rule_ref" "run_command git diff -- docs/demo" deny "$(jq -nc --arg cwd "$ws" '{hookEventName:"PreToolUse",cwd:$cwd,toolCall:{name:"run_command",args:{CommandLine:"git diff -- docs/demo"}}}')" || guard_errors=$((guard_errors + 1))
  hook_cases=$((hook_cases + 1)); run_guard_agy_case "$guard_hook" "$rule_ref" "read_file design.md" allow "$(jq -nc --arg cwd "$ws" --arg p "$ws/docs/demo/design.md" '{hookEventName:"PreToolUse",cwd:$cwd,toolCall:{name:"read_file",args:{Path:$p}}}')" || guard_errors=$((guard_errors + 1))
  hook_cases=$((hook_cases + 1)); run_guard_agy_case "$guard_hook" "$rule_ref" "read_file impl.md" allow "$(jq -nc --arg cwd "$ws" --arg p "$ws/docs/demo/impl.md" '{hookEventName:"PreToolUse",cwd:$cwd,toolCall:{name:"read_file",args:{Path:$p}}}')" || guard_errors=$((guard_errors + 1))
  hook_cases=$((hook_cases + 1)); run_guard_agy_case "$guard_hook" "$rule_ref" "run_command git diff -- src/" allow "$(jq -nc --arg cwd "$ws" '{hookEventName:"PreToolUse",cwd:$cwd,toolCall:{name:"run_command",args:{CommandLine:"git diff -- src/"}}}')" || guard_errors=$((guard_errors + 1))

  # sandbox.sh の is_forbidden_path() を 1 回のサブシェルで source して直接検証
  local sb_res="" p="" status=""
  sandbox_cases=9
  sb_res="$(
    # shellcheck source=/dev/null
    source "$sandbox_script"
    for p in \
      "docs/demo/acceptance.md" \
      "tests/acceptance/demo.test.ts" \
      "docs/demo/spec-design.html" \
      "docs/demo/v2-spec-design.html" \
      "docs/demo/SPEC-DESIGN.HTML" \
      "docs/demo/design.md" \
      "docs/demo/impl.md" \
      "docs/adr/active/0001-test.md"
    do
      if is_forbidden_path "$p"; then
        printf 'OK:%s\n' "$p"
      else
        printf 'FAIL_FORBID:%s\n' "$p"
      fi
    done
    if is_forbidden_path "src/app.ts"; then
      printf 'FAIL_ALLOW:src/app.ts\n'
    else
      printf 'OK:src/app.ts\n'
    fi
  )" || {
    echo "guard: scripts/sandbox.sh の source 検証に失敗しました（関数定義の読み込みエラー）。scripts/sandbox.sh の構文と BASH_SOURCE ガードを確認してください（${rule_ref}）" >&2
    return 1
  }
  while IFS= read -r status; do
    case "$status" in
      FAIL_FORBID:*)
        echo "guard: scripts/sandbox.sh の is_forbidden_path() が [${status#FAIL_FORBID:}] を拒否できませんでした（implementer の変更取り込みで保護対象が上書きされる恐れがあります）。is_forbidden_path() に該当パターンを追加してください（${rule_ref}）" >&2
        guard_errors=$((guard_errors + 1))
        ;;
      FAIL_ALLOW:*)
        echo "guard: scripts/sandbox.sh の is_forbidden_path() が通常ソース [${status#FAIL_ALLOW:}] を誤って拒否しました（実装結果を取り込めなくなります）。is_forbidden_path() の条件を見直してください（${rule_ref}）" >&2
        guard_errors=$((guard_errors + 1))
        ;;
    esac
  done <<< "$sb_res"

  # cmd_prepare() 内の非コメント git archive 行を抽出して除外指定を検証
  local archive_lines=""
  archive_lines="$(awk '
    /^cmd_prepare\(\)[[:space:]]*\{/ { in_fn = 1; next }
    in_fn && /^\}/ { in_fn = 0 }
    in_fn && /^[[:space:]]*#/ { next }
    in_fn && /git .*archive/ { print }
  ' "$sandbox_script")"
  local pat=""
  for pat in ":(exclude,icase)*acceptance*" ":(exclude,icase)*spec-design.html"; do
    if ! grep -Fq -- "$pat" <<< "$archive_lines"; then
      echo "guard: scripts/sandbox.sh の cmd_prepare() の非コメント git archive 行に除外パターン \`${pat}\` が見つかりません（VM へ非公開ファイルが書き出される恐れがあります）。cmd_prepare() の git archive コマンドに追記してください（${rule_ref}）" >&2
      guard_errors=$((guard_errors + 1))
    fi
  done

  local archive_out="$guard_tmp/out"
  mkdir -p "$archive_out" || {
    echo "guard: archive 展開先ディレクトリの作成に失敗しました。ディスク容量・権限を確認してください（${rule_ref}）" >&2
    return 1
  }
  if ! (
    git -C "$ws" init -q &&
      git -C "$ws" add . &&
      git -C "$ws" -c user.name=lint-guard -c user.email=lint-guard@localhost -c commit.gpgsign=false commit -q --no-verify -m "guard fixture" &&
      git -C "$ws" archive HEAD -- . ':(exclude,icase)*acceptance*' ':(exclude,icase)*spec-design.html' | tar -x -C "$archive_out"
  ); then
    echo "guard: 一時リポジトリでの git archive 展開テストに失敗しました（git または tar の実行エラー）。環境を確認してください（${rule_ref}）" >&2
    return 1
  fi

  for p in "docs/demo/design.md" "docs/demo/impl.md" "src/app.ts"; do
    if [ ! -f "$archive_out/$p" ]; then
      echo "guard: git archive 除外テストで必須ファイル [${p}] が欠落しました（VM 内の実装エージェントが仕様やソースを読めなくなります）。除外パターンを見直してください（${rule_ref}）" >&2
      guard_errors=$((guard_errors + 1))
    fi
  done
  for p in "docs/demo/acceptance.md" "docs/demo/spec-design.html" "docs/demo/v2-spec-design.html" "tests/acceptance/demo.test.ts"; do
    if [ -e "$archive_out/$p" ]; then
      echo "guard: git archive 除外テストで非公開ファイル [${p}] が展開されました（implementer 隔離が破れています）。除外パターンを修正してください（${rule_ref}）" >&2
      guard_errors=$((guard_errors + 1))
    fi
  done

  if [ "$guard_errors" -gt 0 ]; then
    return 1
  fi

  echo "guard: 問題なし (hook ${hook_cases} cases, sandbox ${sandbox_cases} cases + archive)"
  return 0
}

if [ "$run_guard" -eq 1 ]; then
  echo "==> isolation guards (acceptance-guard.sh & sandbox.sh)"
  if ! check_isolation_guards; then
    failed=1
  fi
fi

exit "$failed"
