#!/usr/bin/env python3
"""PreToolUse hook: ask for confirmation before changing AI config files.

CLAUDE.md・skill・hook・agent などの AI 設定は、Claude 自身の判断で
継続的に見直してよいことにしている。その代わり、変更の直前に必ず
ユーザーの確認を挟む (git push と同じ扱い。deny ではなく ask)。

対象 (Write / Edit / MultiEdit / NotebookEdit の書き込み先で判定):
  - ファイル名が CLAUDE.md / CLAUDE.local.md
  - パスに .claude/{skills,agents,commands,rules,hooks,output-styles}/ を含む
  - ファイル名が settings.json / settings.local.json で、親が .claude
  - skill のディレクトリ配下 (祖先ディレクトリのどこかに SKILL.md がある)
  - ~/.claude/hooks/ に置かれた hook の実体 (シンボリックリンクの先も含む)
  - この hook 自身

Bash はコマンド文字列に対象の表記が現れたら ask する。
書き込みかどうかをコマンド名で判定すると列挙漏れが出るため fail-closed にする。
ただし、書き込めないと確かめられる読み取り専用コマンド (cat / grep / find /
読み取り系 git など) だけで構成されたコマンドは外す。改行・コマンド置換・
サブシェル・/dev/null 以外へのリダイレクトを含む場合は外さない。
ただし `git commit` のメッセージ (`-m` / `--message`) は判定から外す。
メッセージ内でコマンド置換を使っている場合 (クオートした heredoc を除く) は外さない。
skill 配下に実在するスクリプトを単独で実行するだけのコマンド (`bash <script> args` /
`<script> args`) も外す。狙いは「ユーザーの意図しない振る舞いの変化」を止めることで、
スクリプトの中身は skill 配下へ書き込んだ時点で確認済みのため。引数に対象の表記がある、
連結・リダイレクト・コマンド置換を含む、インタプリタにオプションを渡す場合は外さない。

限界: Bash で skill 配下の SKILL.md 以外のファイル (references/*.md など) や
hook の実体を、上記の表記を含まない形で書き換える場合は検知できない。
ツール呼び出しの文字列しか見られない hook の限界で、サンドボックスの
書き込み制限など別レイヤで担保する。
"""
import json
import os
import re
import shlex
import sys

HOME = os.path.expanduser("~")
CLAUDE_HOOKS_DIR = os.path.join(HOME, ".claude", "hooks")
GEMINI_CONFIG_DIR = os.path.join(HOME, ".gemini", "config")

CONFIG_FILENAMES = {"CLAUDE.md", "CLAUDE.local.md", "GEMINI.md", "AGENTS.md"}
CLAUDE_SUBDIRS = ("skills", "agents", "commands", "rules", "hooks", "output-styles")
AGENTS_SUBDIRS = ("skills", "agents", "rules", "plugins", "hooks")
SETTINGS_FILENAMES = {"settings.json", "settings.local.json"}
AGENTS_CONFIG_FILENAMES = {"hooks.json", "skills.json", "plugins.json", "rules.json", "mcp_config.json"}

# Bash のコマンド文字列で探す表記
BASH_MARKERS = (
    "CLAUDE.md",
    "CLAUDE.local.md",
    "GEMINI.md",
    "AGENTS.md",
    "SKILL.md",
    ".claude/settings",
    ".agents/",
    ".gemini/config/",
) + tuple(f".claude/{d}" for d in CLAUDE_SUBDIRS)

REASON = (
    "AI 設定 (CLAUDE.md / AGENTS.md / GEMINI.md / skill / hook / agent など) を変更しようとしています。"
    "変更内容と理由が意図どおりか確かめてください。"
)


# `git commit -m "$(cat <<'EOF' ... EOF)"` 形式のメッセージ。
# 区切り文字をクオートした heredoc は中身が展開されないので、何も実行されない
QUOTED_HEREDOC_RE = re.compile(
    r"^\$\(cat <<-?(['\"])(\w+)\1\n.*\n\2\n?\)$",
    re.DOTALL,
)


def is_inert_message(value: str) -> bool:
    """コミットメッセージの値が、中でコマンドを実行しない形か。"""
    if QUOTED_HEREDOC_RE.match(value):
        return True
    return "$(" not in value and "`" not in value


def strip_commit_message(command: str) -> str:
    """`git commit` のメッセージ部分を判定から外す。

    コミットメッセージに CLAUDE.md などの表記が入っただけで確認が出る誤検知を防ぐ。
    メッセージ内でコマンド置換を使っている場合は外さない (すり抜けに使えるため)。
    解析できない場合は元の文字列を返す (fail-closed)。
    """
    try:
        tokens = shlex.split(command)
    except ValueError:
        return command
    if not tokens or tokens[0] != "git" or "commit" not in tokens:
        return command

    kept = []
    skip_next = False
    for i, tok in enumerate(tokens):
        if skip_next:
            skip_next = False
            continue
        if tok in ("-m", "--message") and i + 1 < len(tokens):
            if not is_inert_message(tokens[i + 1]):
                return command
            skip_next = True
            continue
        if tok.startswith("--message="):
            if not is_inert_message(tok[len("--message="):]):
                return command
            continue
        kept.append(tok)
    return " ".join(kept)


READ_ONLY_COMMANDS = {
    "cat", "head", "tail", "grep", "find", "ls", "wc",
    "diff", "stat", "du", "which", "echo", "pwd",
}
# find で書き込み・コマンド実行ができるアクション
FIND_WRITE_ACTIONS = {
    "-exec", "-execdir", "-ok", "-okdir", "-delete",
    "-fprint", "-fprint0", "-fprintf", "-fls",
}
GIT_READ_SUBCOMMANDS = {
    "status", "diff", "log", "show", "branch", "rev-parse", "ls-files",
    "ls-tree", "blame", "grep", "cat-file", "describe", "shortlog",
}
# 読み取り系 git でもファイル書き込み・外部コマンド実行につながるオプション
GIT_WRITE_OPTION_PREFIXES = ("--output", "--open-files-in-pager")
GIT_WRITE_OPTIONS = {"-O"}
SEPARATORS = {";", "&&", "||", "|", "&"}
# 書き込みにならないリダイレクト。判定前に取り除く
SAFE_REDIRECT_RE = re.compile(r"(?:\d?>>?\s*/dev/null|\d>&\d)(?=$|[\s;&|])")


def is_read_only_segment(words: list) -> bool:
    if not words:
        return False
    cmd = words[0]
    if cmd in READ_ONLY_COMMANDS:
        if cmd == "find":
            return not any(w in FIND_WRITE_ACTIONS for w in words[1:])
        return True
    if cmd != "git":
        return False
    i = 1
    while i < len(words) and words[i].startswith("-"):
        if words[i] == "-C":
            i += 2
        elif words[i] in ("--no-pager", "-P"):
            i += 1
        else:
            # -c (設定経由で任意コマンドを実行できる) などは読み取りとみなさない
            return False
    if i >= len(words) or words[i] not in GIT_READ_SUBCOMMANDS:
        return False
    for w in words[i + 1:]:
        if w in GIT_WRITE_OPTIONS or w.startswith(GIT_WRITE_OPTION_PREFIXES):
            return False
    return True


def is_read_only_command(command: str) -> bool:
    """読み取り専用コマンドだけで構成されているか。

    skill を読むだけで確認が出る誤検知を防ぐ。改行・コマンド置換・サブシェル・
    /dev/null 以外へのリダイレクトがあれば False (fail-closed)。
    """
    if "\n" in command or "$(" in command or "`" in command:
        return False
    stripped = SAFE_REDIRECT_RE.sub(" ", command)
    try:
        lexer = shlex.shlex(stripped, posix=True, punctuation_chars=True)
        lexer.whitespace_split = True
        tokens = list(lexer)
    except ValueError:
        return False

    segment = []
    for tok in tokens + [";"]:
        if tok in SEPARATORS:
            if not is_read_only_segment(segment):
                return False
            segment = []
        elif tok and set(tok) <= set("();<>&|"):
            # ( ) < > など、区切り以外の記号はリダイレクトやサブシェル
            return False
        else:
            segment.append(tok)
    return True


SCRIPT_INTERPRETERS = {"bash", "sh", "zsh", "python3", "python", "node"}


def is_skill_script_run(command: str, cwd: str) -> bool:
    """skill 配下に実在するスクリプトを単独で実行するだけのコマンドか。

    スクリプトのパスに .claude/skills などが含まれるだけで確認が出る誤検知を防ぐ。
    連結・リダイレクト・コマンド置換・インタプリタへのオプション・引数中の対象表記が
    あれば False (fail-closed)。
    """
    if "\n" in command or "$(" in command or "`" in command:
        return False
    stripped = SAFE_REDIRECT_RE.sub(" ", command)
    try:
        lexer = shlex.shlex(stripped, posix=True, punctuation_chars=True)
        lexer.whitespace_split = True
        words = list(lexer)
    except ValueError:
        return False
    if not words or any(w and set(w) <= set("();<>&|") for w in words):
        return False

    if words[0] in SCRIPT_INTERPRETERS:
        if len(words) < 2 or words[1].startswith("-"):
            return False
        script, args = words[1], words[2:]
    else:
        script, args = words[0], words[1:]

    if any(m in a for a in args for m in BASH_MARKERS):
        return False
    path = os.path.realpath(normalize(script, cwd))
    return os.path.isfile(path) and inside_skill_dir(path)


def normalize(path: str, cwd: str) -> str:
    path = os.path.expanduser(path)
    if not os.path.isabs(path):
        path = os.path.join(cwd or "/", path)
    return os.path.normpath(path)


def hook_targets() -> set:
    """~/.claude/hooks とこのスクリプトと同じ hooks/ に置かれた hook の実体パス。"""
    targets = {os.path.realpath(__file__)}
    for hooks_dir in (CLAUDE_HOOKS_DIR, os.path.dirname(os.path.realpath(__file__))):
        try:
            for name in os.listdir(hooks_dir):
                targets.add(os.path.realpath(os.path.join(hooks_dir, name)))
        except OSError:
            pass
    return targets


def inside_skill_dir(path: str) -> bool:
    """祖先ディレクトリのどこかに SKILL.md があれば skill 配下とみなす。"""
    d = os.path.dirname(path)
    while d and d != os.path.dirname(d):
        if d == HOME:
            # ホーム直下より上は skill ディレクトリにならない前提で打ち切る
            return os.path.isfile(os.path.join(d, "SKILL.md"))
        if os.path.isfile(os.path.join(d, "SKILL.md")):
            return True
        d = os.path.dirname(d)
    return False


def is_protected(path: str) -> bool:
    parts = path.split(os.sep)
    name = parts[-1]

    if name in CONFIG_FILENAMES:
        return True
    if name == "SKILL.md":
        return True
    for i, part in enumerate(parts[:-1]):
        if part == ".claude" and i + 1 < len(parts) - 1 and parts[i + 1] in CLAUDE_SUBDIRS:
            return True
        if part == ".agents" and i + 1 < len(parts) - 1 and parts[i + 1] in AGENTS_SUBDIRS:
            return True
        if part == ".gemini" and i + 1 < len(parts) and parts[i + 1] == "config":
            return True
    if name in SETTINGS_FILENAMES and len(parts) >= 2 and parts[-2] == ".claude":
        return True
    if name in AGENTS_CONFIG_FILENAMES and len(parts) >= 2 and parts[-2] in (".agents", "config"):
        return True
    real = os.path.realpath(path)
    if real in hook_targets():
        return True
    if real.startswith(os.path.realpath(GEMINI_CONFIG_DIR) + os.sep):
        return True
    if inside_skill_dir(path):
        return True
    return False


def ask(is_antigravity: bool = False) -> int:
    if is_antigravity:
        print(json.dumps({"decision": "force_ask", "reason": REASON}, ensure_ascii=False))
        return 0
    print(json.dumps({
        "hookSpecificOutput": {
            "hookEventName": "PreToolUse",
            "permissionDecision": "ask",
            "permissionDecisionReason": REASON,
        }
    }))
    return 0


def main() -> int:
    try:
        data = json.load(sys.stdin)
    except (json.JSONDecodeError, ValueError):
        return 0

    is_antigravity = "toolCall" in data or "hookEventName" in data

    def allow() -> int:
        if is_antigravity:
            print("{}")
        return 0

    cwd = data.get("cwd", "")
    if is_antigravity:
        tc = data.get("toolCall") or {}
        tool = tc.get("name", "")
        tool_input = tc.get("args") or {}
    else:
        tool = data.get("tool_name", "")
        tool_input = data.get("tool_input", {}) or {}

    if tool in (
        "Write", "Edit", "MultiEdit", "NotebookEdit",
        "write_file", "edit_file", "write_to_file",
        "replace_file_content", "multi_replace_file_content",
    ):
        if tool == "NotebookEdit":
            target = tool_input.get("notebook_path", "")
        elif is_antigravity:
            target = tool_input.get("Path") or tool_input.get("TargetFile") or ""
        else:
            target = tool_input.get("file_path", "")
        if isinstance(target, str) and target and is_protected(normalize(target, cwd)):
            return ask(is_antigravity)
        return allow()

    if tool in ("Bash", "run_command"):
        command = (
            (tool_input.get("CommandLine") or tool_input.get("command") or "")
            if is_antigravity
            else tool_input.get("command", "")
        )
        if isinstance(command, str) and command:
            if is_read_only_command(command) or is_skill_script_run(command, cwd):
                return allow()
            checked = strip_commit_message(command)
            if any(m in checked for m in BASH_MARKERS):
                return ask(is_antigravity)
        return allow()

    return allow()


if __name__ == "__main__":
    sys.exit(main())
