#!/usr/bin/env python3
"""Exercise the shared fzf picker arguments through a real PTY.

The repository's shell fixtures validate generated arguments.  This test adds
the terminal boundary: the real fzf binary must render the context, preview,
and multi-selection controls, accept a multi-selection, and abort cleanly.
Only stdlib modules are used so the test can run in a small CI job.
"""

from __future__ import annotations

import errno
import fcntl
import os
from pathlib import Path
import pty
import re
import select
import shutil
import signal
import struct
import subprocess
import sys
import termios
import tempfile
import textwrap
import time
from dataclasses import dataclass


REPO_ROOT = Path(__file__).resolve().parents[1]
ANSI_SGR = re.compile(rb"\x1b\[[0-9;]*m")
ANSI_CSI = re.compile(rb"\x1b\[[0-?]*[ -/]*[@-~]")
ANSI_OSC = re.compile(rb"\x1b\][^\x07]*(?:\x07|\x1b\\)")
ANSI_SGR_PARAMS = re.compile(rb"\x1b\[([0-9;]*)m")


@dataclass(frozen=True)
class Case:
    name: str
    width: int
    glyphs: str
    no_color: bool
    action: str
    layout: str = "compact"
    rows: int = 3
    height: int = 24
    preview: bool = True
    exported: bool = False
    expected_frame: int | None = None


CASES = (
    Case("narrow-unicode", 50, "unicode", False, "select"),
    Case("wide-ascii", 100, "ascii", False, "select"),
    Case("narrow-ascii-no-color", 50, "ascii", True, "cancel"),
    Case("wide-unicode-no-color", 100, "unicode", True, "select"),
)


CHILD_SCRIPT = textwrap.dedent(
    r'''
    emulate -L zsh
    setopt NO_UNSET

    repo_dir=$1
    typeset -g COLUMNS=${ZSH_PTY_WIDTH:-80}
    typeset -g LINES=${ZSH_PTY_HEIGHT:-24}
    typeset -g ZSH_UI_THEME=terminal
    typeset -g ZSH_FZF_THEME=terminal
    typeset -g ZSH_FZF_LAYOUT=${ZSH_PTY_LAYOUT:-compact}
    typeset -g ZSH_UI_GLYPHS=${ZSH_PTY_GLYPHS:-unicode}
    if [[ ${ZSH_PTY_NO_COLOR:-0} == 1 ]]; then
      typeset -g NO_COLOR=1
    else
      unset NO_COLOR
    fi

    source "$repo_dir/25-theme.zsh" || exit 10
    source "$repo_dir/40-fzf.zsh" || exit 11
    _fzf_require_ready || exit 17
    _zsh_theme_resolve_settings || exit 12
    _zsh_theme_fzf_chrome_args || exit 13
    local -a picker_args
    picker_args=( "${reply[@]}" )
    # Exported-default probes rely on FZF_DEFAULT_OPTS, as widgets/completions do.
    [[ ${ZSH_PTY_EXPORTED:-0} != 1 ]] || picker_args=()

    _fzf_picker_context_args 'PTY Rows' 'Type to filter rows' 'Enter choose  Tab mark  Selected 0  Esc close' || exit 14
    picker_args+=( "${reply[@]}" )
    if [[ ${ZSH_PTY_PREVIEW:-1} == 1 ]]; then
      _fzf_picker_preview_args Preview || exit 15
      picker_args+=( "${reply[@]}" --preview 'printf "PREVIEW_%s_COLUMNS" "$FZF_PREVIEW_COLUMNS"' )
    fi
    _fzf_picker_multi_args choose || exit 16
    picker_args+=( "${reply[@]}" --delimiter=$'\t' --with-nth=1,2 --accept-nth=2 --no-sort )

    local arg has_context=0 has_preview=0 has_multi=0 has_no_color=0
    local preview_position=unknown pointer=unknown
    for arg in "${picker_args[@]}"; do
      case $arg in
        '--border-label=PTY Rows') has_context=1 ;;
        '--preview-label=Preview') has_preview=1 ;;
        '--multi') has_multi=1 ;;
        '--no-color') has_no_color=1 ;;
        '--preview-window=right,'*) preview_position=right ;;
        '--preview-window=down,'*) preview_position=down ;;
        '--pointer='*) pointer=${arg#--pointer=} ;;
      esac
    done
    print -r -- "CONFIG_CONTEXT=$has_context CONFIG_PREVIEW=$has_preview CONFIG_MULTI=$has_multi CONFIG_NO_COLOR=$has_no_color"
    print -r -- "CONFIG_WIDTH=$COLUMNS CONFIG_GLYPHS=$_ZSH_UI_GLYPH_TIER CONFIG_PREVIEW_POSITION=$preview_position CONFIG_POINTER=$pointer"

    local selected rc
    selected=$(
      print -r -- $'ROW_ONLY_alpha\talpha-value'
      (( ${ZSH_PTY_ROWS:-3} < 2 )) || print -r -- $'ROW_ONLY_雪\t雪-value'
      (( ${ZSH_PTY_ROWS:-3} < 3 )) || print -r -- $'ROW_ONLY_beta\tbeta-value'
    )
    selected=$(print -r -- "$selected" | "$FZF_BIN" "${picker_args[@]}" )
    rc=$?
    print -r -- "RESULT_RC=$rc"
    if [[ -n $selected ]]; then
      local -a selected_rows
      selected_rows=( "${(f)selected}" )
      print -r -- "RESULT_ROWS=${#selected_rows[@]}"
      print -r -- "RESULT_DATA=${(j:|:)selected_rows}"
    else
      print -r -- 'RESULT_ROWS=0'
      print -r -- 'RESULT_DATA='
    fi
    exit 0
    ''',
)


def set_window(fd: int, width: int, height: int = 24) -> None:
    """Tell the PTY and fzf the terminal size used by the scenario."""

    size = struct.pack("HHHH", height, width, 0, 0)
    fcntl.ioctl(fd, termios.TIOCSWINSZ, size)


def read_available(master: int, output: bytearray) -> bool:
    """Drain currently available PTY bytes; return false after PTY closure."""

    try:
        chunk = os.read(master, 8192)
    except OSError as error:
        if error.errno == errno.EIO:
            return False
        raise
    if not chunk:
        return False
    output.extend(chunk)
    # fzf asks the terminal for its cursor position while entering raw mode.
    # A PTY is enough for input/output, but this small response keeps the
    # interaction deterministic without depending on a terminal emulator.
    for _ in range(chunk.count(b"\x1b[6n")):
        os.write(master, b"\x1b[1;1R")
    for _ in range(chunk.count(b"\x1b[?2004$p")):
        os.write(master, b"\x1b[?2004;1$y")
    return True


def read_until(
    master: int,
    process: subprocess.Popen[bytes],
    output: bytearray,
    marker: bytes,
    timeout: float,
) -> None:
    """Wait for a marker while enforcing a bound around interactive steps."""

    deadline = time.monotonic() + timeout
    while marker not in strip_terminal_controls(output):
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            raise AssertionError(
                f"timed out waiting for {marker!r}; output was:\n{decode(output)}"
            )
        ready, _, _ = select.select([master], [], [], min(remaining, 0.25))
        if ready and not read_available(master, output):
            break
        if process.poll() is not None and not ready:
            break

    if marker not in strip_terminal_controls(output):
        raise AssertionError(
            f"process exited before {marker!r}; output was:\n{decode(output)}"
        )


def drain_until_exit(
    master: int,
    process: subprocess.Popen[bytes],
    output: bytearray,
    timeout: float,
) -> None:
    """Drain final screen updates and require the child to exit promptly."""

    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        ready, _, _ = select.select([master], [], [], 0.1)
        if ready:
            if not read_available(master, output):
                break
        elif process.poll() is not None:
            break
    # Linux can report PTY closure just before the child becomes waitable.
    # Reap it within the original deadline instead of treating that race as a
    # hang after all final output has already arrived.
    remaining = max(0.0, deadline - time.monotonic())
    if process.poll() is None and remaining > 0:
        try:
            process.wait(timeout=remaining)
        except subprocess.TimeoutExpired:
            pass
    if process.poll() is None:
        raise AssertionError(f"PTY child did not exit; output was:\n{decode(output)}")


def decode(value: bytes | bytearray) -> str:
    return bytes(value).decode("utf-8", errors="replace")


def strip_terminal_controls(value: bytes | bytearray) -> bytes:
    """Remove terminal drawing controls while preserving rendered text."""

    plain = ANSI_OSC.sub(b"", bytes(value))
    plain = ANSI_CSI.sub(b"", plain)
    return plain.replace(b"\x1b", b"")


def colored_sgr_sequences(value: bytes | bytearray) -> list[bytes]:
    """Return SGRs carrying a foreground/background color selection."""

    colored: list[bytes] = []
    for sequence in ANSI_SGR_PARAMS.finditer(bytes(value)):
        parameters = [int(part or 0) for part in sequence.group(1).split(b";")]
        if any(
            parameter in {38, 39, 40, 41, 42, 43, 44, 45, 46, 47, 48, 49, 58, 59}
            or 30 <= parameter <= 37
            or 90 <= parameter <= 97
            or 100 <= parameter <= 107
            for parameter in parameters
        ):
            colored.append(sequence.group(0))
    return colored


def result_value(output: str, key: str) -> str:
    prefix = f"{key}="
    for line in output.splitlines():
        if line.startswith(prefix):
            return line[len(prefix) :]
    raise AssertionError(f"missing {prefix!r} in output:\n{output}")


def kill_process_group(process: subprocess.Popen[bytes]) -> None:
    if process.poll() is not None:
        return
    try:
        os.killpg(process.pid, signal.SIGKILL)
    except ProcessLookupError:
        pass
    try:
        process.wait(timeout=1)
    except subprocess.TimeoutExpired:
        process.kill()
        process.wait(timeout=1)


def isolated_finder_environment() -> dict[str, str]:
    """Remove host finder configuration before adding each case's explicit inputs."""
    return {
        name: value for name, value in os.environ.items()
        if not name.startswith(("FZF_", "ZSH_FZF_"))
    }


def run_case(zsh_bin: str, fzf_bin: str, case: Case) -> None:
    with tempfile.TemporaryDirectory(prefix="zsh-picker-pty-") as home:
        _run_case(zsh_bin, fzf_bin, case, Path(home))


def _run_case(zsh_bin: str, fzf_bin: str, case: Case, home: Path) -> None:
    environment = isolated_finder_environment()
    environment.update(
        {
            "HOME": str(home),
            "XDG_CACHE_HOME": str(home / ".cache"),
            "FZF_BIN": fzf_bin,
            "PATH": str(Path(fzf_bin).parent) + os.pathsep + os.environ.get("PATH", ""),
            "ZSH_PTY_WIDTH": str(case.width),
            "ZSH_PTY_HEIGHT": str(case.height),
            "ZSH_PTY_PREVIEW": "1" if case.preview else "0",
            "ZSH_PTY_EXPORTED": "1" if case.exported else "0",
            "ZSH_PTY_LAYOUT": case.layout,
            "ZSH_PTY_ROWS": str(case.rows),
            "ZSH_PTY_GLYPHS": case.glyphs,
            "ZSH_PTY_NO_COLOR": "1" if case.no_color else "0",
            "TERM": "xterm-256color",
            "LANG": "C.UTF-8",
            "LC_ALL": "C.UTF-8",
        }
    )
    if case.no_color:
        environment["NO_COLOR"] = "1"
    else:
        environment.pop("NO_COLOR", None)

    master, slave = pty.openpty()
    set_window(master, case.width, case.height)
    process = subprocess.Popen(
        [zsh_bin, "-f", "-c", CHILD_SCRIPT, "zsh", str(REPO_ROOT)],
        stdin=slave,
        stdout=slave,
        stderr=slave,
        env=environment,
        close_fds=True,
        start_new_session=True,
    )
    os.close(slave)
    output = bytearray()
    try:
        read_until(master, process, output, b"CONFIG_CONTEXT=1", 5.0)
        read_until(master, process, output, b"Search", 5.0)
        # Row-only sentinels never appear in configuration output or previews.
        read_until(master, process, output, b"ROW_ONLY_alpha", 3.0)
        if case.rows >= 2:
            read_until(master, process, output, "ROW_ONLY_雪".encode(), 3.0)
        if case.preview:
            read_until(master, process, output, b"_COLUMNS", 3.0)
            dimensions = re.search(rb"PREVIEW_(\d+)_COLUMNS", strip_terminal_controls(output))
            if dimensions is None:
                raise AssertionError("preview dimensions were not rendered")
            preview_columns = int(dimensions[1])
            if (preview_columns < case.width * 0.65) != (case.width >= 100):
                raise AssertionError(f"actual preview orientation is wrong: {decode(output)}")
        if case.expected_frame is not None:
            # Measure the initial outer box, before internal dividers are painted.
            outline = re.search("╭─+╮(.*?)╰─+╯", decode(strip_terminal_controls(output)), re.S)
            if outline is None:
                raise AssertionError("initial outer frame was not rendered")
            frame_height = outline[1].count("│") // 2 + 2
            if frame_height != case.expected_frame:
                raise AssertionError(f"{case.name}: frame {frame_height}, expected {case.expected_frame}")

        if case.action in {"select", "single"}:
            if case.preview:
                os.write(master, b"\x10\x10")  # shared Ctrl-P preview toggle off/on
                read_until(master, process, output, b"PREVIEW", 3.0)
            os.write(master, b"\t\t\r" if case.action == "select" else b"\r")
        else:
            os.write(master, b"\x1b")  # fzf's cancellation key

        drain_until_exit(master, process, output, 5.0)
        status = process.returncode
        if status != 0:
            raise AssertionError(f"zsh PTY child exited {status}:\n{decode(output)}")
    finally:
        kill_process_group(process)
        os.close(master)

    rendered = decode(strip_terminal_controls(output))
    if result_value(rendered, "CONFIG_CONTEXT") != f"1 CONFIG_PREVIEW={int(case.preview)} CONFIG_MULTI=1 CONFIG_NO_COLOR=" + (
        "1" if case.no_color else "0"
    ):
        raise AssertionError(f"shared picker arguments were not all present:\n{rendered}")

    expected_position = ("right" if case.width >= 100 else "down") if case.preview else "unknown"
    width_line = result_value(rendered, "CONFIG_WIDTH")
    if f"CONFIG_WIDTH={case.width}" not in rendered:
        raise AssertionError(f"terminal width was not propagated for {case.name}:\n{rendered}")
    if f"CONFIG_GLYPHS={case.glyphs}" not in width_line:
        raise AssertionError(f"glyph tier was not resolved for {case.name}:\n{rendered}")
    if f"CONFIG_PREVIEW_POSITION={expected_position}" not in width_line:
        raise AssertionError(f"preview position was wrong for {case.name}:\n{rendered}")

    if case.no_color:
        if "CONFIG_NO_COLOR=1" not in rendered:
            raise AssertionError(f"NO_COLOR did not reach fzf args for {case.name}:\n{rendered}")
        unexpected_sgr = colored_sgr_sequences(output)
        if unexpected_sgr:
            raise AssertionError(f"NO_COLOR still emitted colored SGR for {case.name}: {unexpected_sgr!r}")
    elif "CONFIG_NO_COLOR=0" not in rendered:
        raise AssertionError(f"color mode unexpectedly changed for {case.name}:\n{rendered}")

    if case.action in {"select", "single"}:
        if result_value(rendered, "RESULT_RC") != "0":
            raise AssertionError(f"selection did not complete: {rendered}")
        if result_value(rendered, "RESULT_ROWS") != ("2" if case.action == "select" else "1"):
            raise AssertionError(f"multi-selection did not return two rows: {rendered}")
        data = result_value(rendered, "RESULT_DATA")
        if "alpha-value" not in data or (case.action == "select" and "雪-value" not in data):
            raise AssertionError(f"stable selected fields were not returned: {rendered}")
    else:
        if result_value(rendered, "RESULT_RC") == "0":
            raise AssertionError(f"cancellation returned success: {rendered}")
        if result_value(rendered, "RESULT_ROWS") != "0":
            raise AssertionError(f"cancellation returned selected rows: {rendered}")



BRANCH_SCRIPT = textwrap.dedent(
    r'''
    emulate -L zsh
    setopt NO_UNSET
    typeset -g COLUMNS=$ZSH_PTY_WIDTH LINES=32
    typeset -g ZSH_UI_THEME=terminal ZSH_FZF_THEME=terminal
    typeset -g ZSH_FZF_LAYOUT=$ZSH_PTY_LAYOUT ZSH_UI_GLYPHS=ascii
    source "$1/25-theme.zsh" || exit 10
    source "$1/40-fzf.zsh" || exit 11
    source "$1/55-ui-helpers.zsh" || exit 12
    source "$1/60-functions.zsh" || exit 13
    cd -- "$2" || exit 14
    print -r -- PTY_READY
    fbr
    print -r -- "RESULT_CWD=$PWD"
    print -r -- "RESULT_HEAD=$(command git symbolic-ref --short -q HEAD || print detached)"
    print -r -- QUEUED_COMMAND_OK
    '''
)


def run_branch_case(
    zsh_bin: str, fzf_bin: str, width: int, layout: str, rows: int, action: str
) -> None:
    """Drive actual fbr against disposable Git/worktree state, before filtering."""

    with tempfile.TemporaryDirectory(prefix="zsh-fbr-pty-") as temporary:
        root = Path(temporary)
        fixture, worktree = root / "repo", root / "worktree"
        home = root / "home"
        home.mkdir()

        def git(*args: str) -> None:
            subprocess.run(
                ["git", *args], check=True, stdout=subprocess.PIPE,
                stderr=subprocess.PIPE, timeout=5,
                env={**os.environ, "GIT_CONFIG_GLOBAL": os.devnull,
                     "GIT_CONFIG_NOSYSTEM": "1"},
            )

        git("init", "-b", "main", str(fixture))
        git("-C", str(fixture), "-c", "user.name=QA", "-c",
            "user.email=qa@example.invalid", "commit", "--allow-empty", "-m", "PTY commit")
        if rows == 1:
            git("-C", str(fixture), "checkout", "--detach")
            target = "main"
        else:
            target = "qa-topic"
            git("-C", str(fixture), "branch", target)
        if action == "normal":
            # Accepting main must change HEAD; an ignored selection cannot pass.
            git("-C", str(fixture), "checkout", "--detach")
        git("-C", str(fixture), "worktree", "add", str(worktree), target)

        environment = isolated_finder_environment()
        environment.update({
            "HOME": str(home), "XDG_CACHE_HOME": str(home / ".cache"),
            "PATH": str(Path(fzf_bin).parent) + os.pathsep + environment.get("PATH", ""),
            "ZSH_PTY_WIDTH": str(width), "ZSH_PTY_LAYOUT": layout,
            "TERM": "xterm-256color", "LANG": "C.UTF-8", "LC_ALL": "C.UTF-8",
            "GIT_CONFIG_GLOBAL": os.devnull, "GIT_CONFIG_NOSYSTEM": "1",
        })
        if rows == 1:
            environment["NO_COLOR"] = "1"
        else:
            environment.pop("NO_COLOR", None)
        master, slave = pty.openpty()
        set_window(master, width, 32)
        process = subprocess.Popen(
            [zsh_bin, "-f", "-c", BRANCH_SCRIPT, "zsh", str(REPO_ROOT), str(fixture)],
            stdin=slave, stdout=slave, stderr=slave, env=environment,
            close_fds=True, start_new_session=True,
        )
        os.close(slave)
        output = bytearray()
        try:
            read_until(master, process, output, b"PTY_READY", 5.0)
            # Git's decorated log contains branch names, but never the worktree badge.
            read_until(master, process, output, b"[WT]", 5.0)
            initial = strip_terminal_controls(output)
            if rows == 2 and b"main    " not in initial:
                read_until(master, process, output, b"main    ", 3.0)
            if width == 110:
                # Exercise the live fallback, where adaptive height lost list space.
                for resized_width in (50, 110):
                    set_window(master, resized_width, 32)
                    os.killpg(process.pid, signal.SIGWINCH)
                    redraw = bytearray()
                    read_until(master, process, redraw, b"[WT]", 3.0)
                    if rows == 2:
                        read_until(master, process, redraw, b"main    ", 3.0)
                    output.extend(redraw)
            # Require redraw after each toggle while filtering a known canonical ref.
            query = "main" if action == "normal" else target
            os.write(master, query.encode())
            if rows == 2:
                # A query redraw can precede asynchronous filtering. Wait for
                # the single matching row before toggling previews or accepting.
                filtered = bytearray()
                read_until(master, process, filtered, b"1/2", 3.0)
                output.extend(filtered)
            for _ in range(2):
                os.write(master, b"\x10")
                redraw = bytearray()
                read_until(master, process, redraw, b"[WT]" if action != "normal" else b"main    ", 3.0)
                output.extend(redraw)
            if action == "cancel":
                os.write(master, b"\x1b")
            else:
                os.write(master, b"\r")
            drain_until_exit(master, process, output, 5.0)
            if process.returncode != 0:
                raise AssertionError(f"fbr shell failed: {decode(output)}")
        finally:
            kill_process_group(process)
            os.close(master)
        rendered = decode(strip_terminal_controls(output))
        if re.search(r"PTY commit +(?:qa-topic|main) PTY commit", rendered):
            raise AssertionError("fbr exposed its search field after toggling the preview")
        expected_cwd = fixture if action in {"normal", "cancel"} else worktree
        expected_head = ("detached" if rows == 1 else "main") if action == "cancel" else (
            "main" if action == "normal" else target
        )
        if result_value(rendered, "RESULT_CWD") != str(expected_cwd):
            raise AssertionError(f"fbr changed to the wrong directory: {rendered}")
        if result_value(rendered, "RESULT_HEAD") != expected_head:
            raise AssertionError(f"fbr changed the wrong branch: {rendered}")
        if "QUEUED_COMMAND_OK" not in rendered:
            raise AssertionError(f"fbr lost following shell state: {rendered}")
        if rows == 1 and colored_sgr_sequences(output):
            raise AssertionError("NO_COLOR branch picker emitted colors")


def check_host_finder_isolation(zsh_bin: str, fzf_bin: str) -> None:
    with tempfile.TemporaryDirectory(prefix="zsh-host-fzf-") as temporary:
        options = Path(temporary) / "host-options"
        options.write_text("--expect=ctrl-x\n--header=HOST_CONFIGURATION\n")
        hostile = {
            "FZF_DEFAULT_OPTS_FILE": str(options),
            "FZF_DEFAULT_OPTS": "--expect=ctrl-x",
            "FZF_DEFAULT_COMMAND": "exit 99",
            "ZSH_FZF_EXTRA_OPTS": "--expect=ctrl-x",
        }
        saved = {name: os.environ.get(name) for name in hostile}
        try:
            os.environ.update(hostile)
            run_case(zsh_bin, fzf_bin, Case("host-options-shared", 100, "ascii", False, "select"))
            run_branch_case(zsh_bin, fzf_bin, 100, "roomy", 2, "worktree")
        finally:
            for name, value in saved.items():
                if value is None:
                    os.environ.pop(name, None)
                else:
                    os.environ[name] = value
    print("ok: hostile finder options leave shared and branch outcomes unchanged")


PICK_SCRIPT = textwrap.dedent(
    r"""
    emulate -L zsh
    setopt NO_UNSET
    typeset -g COLUMNS=100 LINES=32
    typeset -g ZSH_UI_THEME=terminal ZSH_FZF_THEME=terminal
    typeset -g ZSH_FZF_LAYOUT=compact ZSH_UI_GLYPHS=ascii
    source "$1/25-theme.zsh" || exit 10
    source "$1/40-fzf.zsh" || exit 11
    source "$1/55-ui-helpers.zsh" || exit 12
    source "$1/60-functions.zsh" || exit 13
    cd -- "$2" || exit 14
    print -r -- PTY_READY
    eval "$3"
    print -r -- "RESULT_RC=$?"
    print -r -- PICK_DONE
    """
)


def run_pick_scenario(
    zsh_bin: str,
    fzf_bin: str,
    fixture: Path,
    command: str,
    marker: bytes | None,
    keys: bytes | None,
    extra_env: dict[str, str] | None = None,
    after_ready: bytes = b"PICK_DONE",
    count_marker: bytes = b"1/1",
) -> str:
    """Run a shell command in a real PTY, optionally answering its picker."""

    with tempfile.TemporaryDirectory(prefix="zsh-pick-pty-") as temporary:
        home = Path(temporary)
        environment = isolated_finder_environment()
        environment.update({
            "HOME": str(home), "XDG_CACHE_HOME": str(home / ".cache"),
            "PATH": str(Path(fzf_bin).parent) + os.pathsep + environment.get("PATH", ""),
            "TERM": "xterm-256color", "LANG": "C.UTF-8", "LC_ALL": "C.UTF-8",
            "GIT_CONFIG_GLOBAL": os.devnull, "GIT_CONFIG_NOSYSTEM": "1",
        })
        environment.pop("NO_COLOR", None)
        environment.pop("VISUAL", None)
        environment.pop("EDITOR", None)
        environment.update(extra_env or {})
        master, slave = pty.openpty()
        set_window(master, 100, 32)
        process = subprocess.Popen(
            [zsh_bin, "-f", "-c", PICK_SCRIPT, "zsh", str(REPO_ROOT), str(fixture), command],
            stdin=slave, stdout=slave, stderr=slave, env=environment,
            close_fds=True, start_new_session=True,
        )
        os.close(slave)
        output = bytearray()
        try:
            read_until(master, process, output, b"PTY_READY", 5.0)
            if marker is not None:
                read_until(master, process, output, marker, 5.0)
                # Enter on a row the matcher has not counted yet is ignored, so
                # wait for the match counter as well as the row text.
                read_until(master, process, output, count_marker, 5.0)
            if keys is not None:
                # Let fzf finish drawing (and answer its terminal queries)
                # before the key, so it cannot arrive mid-redraw.
                settle = time.monotonic() + 0.4
                while time.monotonic() < settle:
                    ready, _, _ = select.select([master], [], [], 0.1)
                    if ready:
                        read_available(master, output)
                os.write(master, keys)
            read_until(master, process, output, after_ready, 8.0)
            drain_until_exit(master, process, output, 5.0)
        finally:
            kill_process_group(process)
            os.close(master)
        return decode(strip_terminal_controls(output)) if marker is not None or keys is not None else decode(output)


def pick_fixture(root: Path) -> tuple[Path, Path, Path]:
    """A search tree plus a fake editor that records its argument vector."""

    fixture = root / "tree"
    fixture.mkdir()
    (fixture / "note one.txt").write_text("alpha\nbeta\n")
    (fixture / "other.md").write_text("nothing here\n")
    (fixture / "we:ird.txt").write_text("a\nb\nTODO colon name\nd\n")
    (fixture / "-lead.txt").write_text("x\nTODO dash name\n")
    log = root / "editor.log"
    editor = root / "fake-editor"
    editor.write_text(
        "#!/bin/sh\n"
        'for a in "$@"; do printf "ARG<%s>\\n" "$a" >> "$FAKE_EDITOR_LOG"; done\n'
    )
    editor.chmod(0o755)
    return fixture, editor, log


def editor_args(log: Path) -> list[str]:
    if not log.exists():
        return []
    return [line[4:-1] for line in log.read_text().splitlines()]


def run_picker_contract_checks(zsh_bin: str, fzf_bin: str) -> None:
    with tempfile.TemporaryDirectory(prefix="zsh-contract-") as tmp:
        fixture = Path(tmp)
        options = {"FZF_DEFAULT_OPTS": "--print-query --expect=ctrl-x --print0 --read0"}
        rendered = run_pick_scenario(
            zsh_bin, fzf_bin, fixture,
            'source "$1/65-help.zsh"; zhelp --all -- --NETWORK && read -z queued && print -r -- "QUEUE=$queued"',
            b"zdoctor", b"\r", options, count_marker=b"Usage:",
        )
        if result_value(rendered, "QUEUE") != "zdoctor":
            raise AssertionError(f"zhelp queued the wrong example: {rendered}")
        rendered = run_pick_scenario(
            zsh_bin, fzf_bin, fixture,
            'mkdir -p "$HOME/.config/zsh" "$HOME/appsecond"; '
            'print -rl -- "app $HOME" "appsecond $HOME/appsecond" > "$HOME/.config/zsh/workspaces.conf"; '
            'zwork --pick app second && print -r -- "DEST=${PWD:t}"',
            b"appsecond", b"\r", options, count_marker=b"1/2",
        )
        if result_value(rendered, "DEST") != "appsecond":
            raise AssertionError(f"zwork selected the query instead of the row: {rendered}")
        print("ok: usage and workspace searches ignore inherited output flags")

        # Use a failing stand-in with no output. No signal can be selected.
        picker = fixture / "fzf"
        picker.write_text("#!/bin/sh\ncat >/dev/null\nexit 2\n")
        picker.chmod(0o755)
        for scope in ("", "--all"):
            rendered = run_pick_scenario(
                zsh_bin, fzf_bin, fixture,
                f'_fzf_require_ready() {{ return 0; }}; PATH="$PWD:$PATH" fkill {scope}', None, None,
            )
            if result_value(rendered, "RESULT_RC") != "2":
                raise AssertionError(f"fkill hid a picker error: {rendered}")
        print("ok: fkill reports picker errors in both scopes")


def run_pick_checks(zsh_bin: str, fzf_bin: str) -> None:
    with tempfile.TemporaryDirectory(prefix="zsh-pick-fixture-") as temporary:
        root = Path(temporary)
        fixture, editor, log = pick_fixture(root)
        env = {"FAKE_EDITOR_LOG": str(log), "EDITOR": str(editor)}

        # ff --pick opens the chosen name; spaces survive as one argument.
        rendered = run_pick_scenario(zsh_bin, fzf_bin, fixture, "ff --pick note .", b"note one", b"\r", env)
        if result_value(rendered, "RESULT_RC") != "0":
            raise AssertionError(f"ff --pick failed: {rendered}")
        if editor_args(log) != ["./note one.txt"]:
            raise AssertionError(f"ff --pick opened the wrong file: {editor_args(log)}")
        print("ok: ff --pick opens the chosen file with spaces intact")

        # Esc opens nothing and succeeds.
        log.unlink(missing_ok=True)
        rendered = run_pick_scenario(zsh_bin, fzf_bin, fixture, "ff --pick note .", b"note one", b"\x1b", env)
        if result_value(rendered, "RESULT_RC") != "0" or editor_args(log):
            raise AssertionError(f"ff --pick Esc opened something: {rendered} {editor_args(log)}")
        print("ok: ff --pick Esc returns 0 and opens nothing")

        # Without an editor the path is printed.
        rendered = run_pick_scenario(zsh_bin, fzf_bin, fixture, "ff --pick note .", b"note one", b"\r")
        if "./note one.txt\n" not in rendered.replace("\r", ""):
            raise AssertionError(f"ff --pick without an editor did not print the path: {rendered}")
        print("ok: ff --pick prints the path when no editor is configured")

        # ft --pick opens at the matching line; a colon in the name is safe.
        log.unlink(missing_ok=True)
        env_args = {**env, "EDITOR": f"{editor} --wait"}
        rendered = run_pick_scenario(zsh_bin, fzf_bin, fixture, "VISUAL= ft --pick 'TODO colon' .", b"we:ird", b"\r", env_args)
        if result_value(rendered, "RESULT_RC") != "0":
            raise AssertionError(f"ft --pick failed: {rendered}")
        # The fake editor is not on the +line allow-list, so no +3 is passed.
        if editor_args(log) != ["--wait", "./we:ird.txt"]:
            raise AssertionError(f"ft --pick opened the wrong target: {editor_args(log)}")
        print("ok: ft --pick opens a file whose name contains a colon, with editor arguments split")

        # A recognised editor receives +<line> before the file.
        log.unlink(missing_ok=True)
        vim = root / "vim"
        vim.write_text(editor.read_text())
        vim.chmod(0o755)
        rendered = run_pick_scenario(zsh_bin, fzf_bin, fixture, "ft --pick 'TODO colon' .", b"we:ird", b"\r",
                                     {**env, "EDITOR": str(vim)})
        if editor_args(log) != ["+3", "./we:ird.txt"]:
            raise AssertionError(f"ft --pick did not pass +line: {editor_args(log)}")
        print("ok: ft --pick passes +<line> to an editor that accepts it")

        # A leading-dash name (from a dash-named search root) is made safe for the editor.
        log.unlink(missing_ok=True)
        dash_root = fixture / "-dir"
        dash_root.mkdir()
        (dash_root / "hit.txt").write_text("one\nTODO dash\n")
        rendered = run_pick_scenario(zsh_bin, fzf_bin, fixture, "ft --pick -- 'TODO dash' -dir", b"-dir/hit.txt", b"\r",
                                     {**env, "EDITOR": str(vim)})
        if editor_args(log) != ["+2", "./-dir/hit.txt"]:
            raise AssertionError(f"leading-dash file was not made safe: {editor_args(log)}")
        print("ok: ft --pick protects a leading-dash file name from the editor")

        # Esc for ft, and no editor prints path:line.
        log.unlink(missing_ok=True)
        rendered = run_pick_scenario(zsh_bin, fzf_bin, fixture, "ft --pick 'TODO colon' .", b"we:ird", b"\x1b", env)
        if result_value(rendered, "RESULT_RC") != "0" or editor_args(log):
            raise AssertionError(f"ft --pick Esc opened something: {rendered}")
        rendered = run_pick_scenario(zsh_bin, fzf_bin, fixture, "ft --pick 'TODO colon' .", b"we:ird", b"\r")
        if "./we:ird.txt:3\n" not in rendered.replace("\r", ""):
            raise AssertionError(f"ft --pick without an editor did not print path:line: {rendered}")
        print("ok: ft --pick Esc opens nothing, and with no editor prints path:line")

        # The grep fallback (no rg on PATH) yields the same rows and targets.
        log.unlink(missing_ok=True)
        grep_only = root / "grep-bin"
        grep_only.mkdir()
        for tool in ("grep", "sed", "id", "tr"):
            found = shutil.which(tool)
            if found:
                (grep_only / tool).symlink_to(found)
        (grep_only / "fzf").symlink_to(fzf_bin)
        rendered = run_pick_scenario(zsh_bin, fzf_bin, fixture, "ft --pick 'TODO colon' .", b"we:ird", b"\r",
                                     {**env, "EDITOR": str(vim), "PATH": str(grep_only)})
        if editor_args(log) != ["+3", "./we:ird.txt"]:
            raise AssertionError(f"ft --pick with grep failed: {editor_args(log)}\n{rendered}")
        print("ok: ft --pick parses grep output the same way as rg output")

        # Search by a later column, excluding the longer word on line two.
        (fixture / "columns.tsv").write_text("item\tred\nitems\tblue\nitem\tkey\tblue\n")
        for extra in ({}, {"PATH": str(grep_only)}):
            log.unlink(missing_ok=True)
            rendered = run_pick_scenario(
                zsh_bin, fzf_bin, fixture, "ft -w --pick item .", b"columns.tsv", b"\r",
                {**env, **extra, "EDITOR": str(vim), "FZF_DEFAULT_OPTS": "--query=blue"},
                count_marker=b"1/2",
            )
            if editor_args(log) != ["+3", "./columns.tsv"]:
                raise AssertionError(f"ft --pick lost a tabbed match: {editor_args(log)}\n{rendered}")
        print("ok: ft --pick filters whole words and keeps text after tabs searchable")

        # The find fallback (no fd or fdfind on PATH) drives ff --pick end to end.
        log.unlink(missing_ok=True)
        find_only = root / "find-bin"
        find_only.mkdir()
        for tool in ("find", "sed", "id"):
            found = shutil.which(tool)
            if found:
                (find_only / tool).symlink_to(found)
        (find_only / "fzf").symlink_to(fzf_bin)
        if shutil.which("fd") or shutil.which("fdfind"):
            assert not (find_only / "fd").exists() and not (find_only / "fdfind").exists()
        rendered = run_pick_scenario(zsh_bin, fzf_bin, fixture, "ff --pick note .", b"note one", b"\r",
                                     {**env, "PATH": str(find_only)})
        if result_value(rendered, "RESULT_RC") != "0" or editor_args(log) != ["./note one.txt"]:
            raise AssertionError(f"ff --pick with find failed: {editor_args(log)}\n{rendered}")
        log.unlink(missing_ok=True)
        rendered = run_pick_scenario(zsh_bin, fzf_bin, fixture, "ff --pick note .", b"note one", b"\x1b",
                                     {**env, "PATH": str(find_only)})
        if result_value(rendered, "RESULT_RC") != "0" or editor_args(log):
            raise AssertionError(f"ff --pick with find opened something on Esc: {rendered}")
        print("ok: ff --pick selects and cancels through the find fallback")

        # An empty result never opens fzf: message on stderr, status 1, nothing opened.
        log.unlink(missing_ok=True)
        for command, name, path_env in (
            ("ff --pick zzzznomatch .", "ff", {}),
            ("ft --pick zzzznomatch .", "ft", {}),
            ("ft --pick zzzznomatch .", "ft", {"PATH": str(grep_only)}),
            ("ff --pick zzzznomatch .", "ff", {"PATH": str(find_only)}),
        ):
            rendered = run_pick_scenario(zsh_bin, fzf_bin, fixture, command, None, None, {**env, **path_env})
            plain = rendered.replace("\r", "")
            if result_value(plain, "RESULT_RC") != "1":
                raise AssertionError(f"{command} no-match status: {rendered!r}")
            if f"{name}: no matches for 'zzzznomatch'" not in plain:
                raise AssertionError(f"{command} did not explain the empty result: {rendered!r}")
            if "Search" in plain or "\x1b[?1000h" in rendered or editor_args(log):
                raise AssertionError(f"{command} opened the picker or an editor on an empty result: {rendered!r}")
        print("ok: --pick with no matches prints a message, returns 1, and never opens fzf")

        # A backend that fails without output keeps its own status.
        failing = root / "failing-bin"
        failing.mkdir()
        (failing / "fd").write_text("#!/bin/sh\nexit 3\n")
        (failing / "fd").chmod(0o755)
        (failing / "fzf").symlink_to(fzf_bin)
        rendered = run_pick_scenario(zsh_bin, fzf_bin, fixture, "ff --pick note .", None, None,
                                     {**env, "PATH": str(failing)})
        if result_value(rendered.replace("\r", ""), "RESULT_RC") != "3" or "Search" in rendered:
            raise AssertionError(f"ff --pick hid a backend failure: {rendered!r}")
        print("ok: ff --pick returns a failing backend's own status without opening fzf")

        # ff keeps its failure status even after partial output.
        (failing / "fd").write_text("#!/bin/sh\nprintf './note one.txt\\0'\nexit 3\n")
        failed_env = {**env, "EDITOR": str(vim), "PATH": str(failing)}
        rendered = run_pick_scenario(zsh_bin, fzf_bin, fixture, "ff --pick note .", None, None, failed_env)
        if result_value(rendered, "RESULT_RC") != "3" or "Search" in rendered or editor_args(log):
            raise AssertionError(f"ff --pick hid a partial failure: {rendered!r}")

        # A dangling symlink reliably causes a partial search even as root.
        (fixture / "broken-link").symlink_to("missing-target")
        for extra, key, expected in (({}, b"\r", ["+1", "./note one.txt"]),
                                     ({"PATH": str(grep_only)}, b"\x1b", [])):
            log.unlink(missing_ok=True)
            rendered = run_pick_scenario(
                zsh_bin, fzf_bin, fixture, "ft --pick --follow alpha .", b"note one", key,
                {**env, "EDITOR": str(vim), **extra},
            )
            if "broken-link" not in rendered or "ft: warning: search incomplete" not in rendered:
                raise AssertionError(f"ft --pick hid a partial search error: {rendered}")
            if result_value(rendered, "RESULT_RC") != "0" or editor_args(log) != expected:
                raise AssertionError(f"ft --pick mishandled partial results: {rendered}")
        (fixture / "broken-link").unlink()
        (failing / "sed").symlink_to(shutil.which("sed"))
        for output, status in (("", 2), ("./note one.txt\\0001:alpha\\n", 130)):
            (failing / "rg").write_text(f"#!/bin/sh\nprintf '{output}'\nexit {status}\n")
            (failing / "rg").chmod(0o755)
            rendered = run_pick_scenario(zsh_bin, fzf_bin, fixture, "ft --pick alpha .", None, None, failed_env)
            if result_value(rendered, "RESULT_RC") != str(status) or "Search" in rendered or editor_args(log):
                raise AssertionError(f"ft --pick hid an empty failure or interruption: {rendered!r}")
        print("ok: ft --pick warns on partial results and stops on cancellation or failure without matches")

        # Never turn a fragment of a path into a preview or editor target.
        (fixture / "broken\nname").write_text("ambiguous\n")
        (fixture / "bad\t9:field").write_text("tabname\n")
        (fixture / "prefix: binary file matches (found data)\nother.md").write_text("disguised\n")
        for command in ("ff --pick broken .", "ft --pick ambiguous .", "ft --pick tabname .",
                        "ft --pick disguised ."):
            rendered = run_pick_scenario(zsh_bin, fzf_bin, fixture, command, None, None, env)
            if result_value(rendered, "RESULT_RC") != "1" or "invalid search result" not in rendered:
                raise AssertionError(f"{command} accepted an ambiguous filename: {rendered!r}")
        print("ok: --pick rejects ambiguous filenames before opening fzf")

        # Exercise both rg notices even on CI hosts with only grep installed.
        # Notice-like text inside a numbered record is still a valid match.
        notice = r'binary file matches (found "\0" byte around offset 0)'
        warning = r'WARNING: stopped searching binary file after match (found "\0" byte around offset 100013)'
        (failing / "rg").write_text(
            "#!/bin/sh\n"
            f"printf '%s\\n' './blob.dat: {warning}'\n"
            f"printf './we:ird.txt\\0003:%s\\n' 'text: {notice}'\n"
            f"printf '%s\\n' './direct.dat: {notice}'\n"
        )
        rendered = run_pick_scenario(
            zsh_bin, fzf_bin, fixture, "ft --pick matches .", b"we:ird", b"\r",
            failed_env,
        )
        if editor_args(log) != ["+3", "./we:ird.txt"] or "invalid search result" in rendered:
            raise AssertionError(f"ft --pick lost a valid match among binary notices: {rendered}")
        log.unlink(missing_ok=True)
        (failing / "rg").write_text(f"#!/bin/sh\nprintf '%s\\n' './direct.dat: {notice}'\n")
        rendered = run_pick_scenario(zsh_bin, fzf_bin, fixture, "ft --pick matches direct.dat",
                                     None, None, failed_env)
        if result_value(rendered, "RESULT_RC") != "1" or "no matches for 'matches'" not in rendered or editor_args(log):
            raise AssertionError(f"ft --pick treated a binary notice as a match: {rendered}")
        print("ok: ft --pick ignores binary notices but preserves matching text and line numbers")


def run_fbr_query_checks(zsh_bin: str, fzf_bin: str) -> None:
    """fbr starts with the given words as its query; Enter takes the filtered row."""

    for seed, expected_head, expected_dir in (("qa-topic", "qa-topic", "worktree"), ("main", "main", "repo")):
        with tempfile.TemporaryDirectory(prefix="zsh-fbr-seed-") as temporary:
            root = Path(temporary)
            repo, worktree = root / "repo", root / "worktree"

            def git(*args: str) -> None:
                subprocess.run(
                    ["git", *args], check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=5,
                    env={**os.environ, "GIT_CONFIG_GLOBAL": os.devnull, "GIT_CONFIG_NOSYSTEM": "1"},
                )

            git("init", "-b", "main", str(repo))
            git("-C", str(repo), "-c", "user.name=QA", "-c", "user.email=qa@example.invalid",
                "commit", "--allow-empty", "-m", "seed commit")
            git("-C", str(repo), "branch", "qa-topic")
            git("-C", str(repo), "checkout", "--detach")
            git("-C", str(repo), "worktree", "add", str(worktree), "qa-topic")
            command = (
                f"fbr {seed}; "
                'print -r -- "RESULT_CWD=$PWD"; '
                'print -r -- "RESULT_HEAD=$(command git symbolic-ref --short -q HEAD || print detached)"'
            )
            # Wait for the seeded query to be drawn, then accept the only row.
            rendered = run_pick_scenario(zsh_bin, fzf_bin, repo, command, f"> {seed}".encode(), b"\r",
                                         count_marker=b"1/2")
            if result_value(rendered, "RESULT_HEAD") != expected_head:
                raise AssertionError(f"fbr {seed} picked the wrong branch: {rendered}")
            wanted = worktree if expected_dir == "worktree" else repo
            if result_value(rendered, "RESULT_CWD") != str(wanted):
                raise AssertionError(f"fbr {seed} ended in the wrong directory: {rendered}")
    print("ok: fbr <query> seeds the picker query and Enter takes the filtered row")


def run_ff_status_checks(zsh_bin: str, fzf_bin: str) -> None:
    """ff reports no match with status 1 and keeps fd's colour on a terminal."""

    with tempfile.TemporaryDirectory(prefix="zsh-ff-status-") as temporary:
        root = Path(temporary)
        fixture, _, _ = pick_fixture(root)
        rendered = run_pick_scenario(zsh_bin, fzf_bin, fixture, "ff zzzznomatch .", None, None)
        if result_value(rendered.replace("\r", ""), "RESULT_RC") != "1":
            raise AssertionError(f"ff reported a no-match with the wrong status: {rendered}")
        rendered = run_pick_scenario(zsh_bin, fzf_bin, fixture, "ff note .", None, None)
        if result_value(rendered.replace("\r", ""), "RESULT_RC") != "0":
            raise AssertionError(f"ff with a match did not succeed: {rendered}")
        if shutil.which("fd"):
            if "\x1b[" not in rendered:
                raise AssertionError(f"ff lost fd's colour on a terminal: {rendered!r}")
        no_color = run_pick_scenario(zsh_bin, fzf_bin, fixture, "ff note .", None, None, {"NO_COLOR": "1"})
        if "\x1b[" in no_color.split("PTY_READY", 1)[1]:
            raise AssertionError(f"ff emitted colour under NO_COLOR: {no_color!r}")
    print("ok: ff returns 1 on no match and keeps colour on a terminal")


def fzf_version(fzf_bin: str) -> str:
    completed = subprocess.run(
        [fzf_bin, "--version"],
        check=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        timeout=5,
    )
    return completed.stdout.strip().split()[0]


def main() -> int:
    fzf_bin = os.environ.get("FZF_BIN") or shutil.which("fzf")
    if not fzf_bin:
        print("fatal: fzf is required; set FZF_BIN or put fzf on PATH", file=sys.stderr)
        return 2
    zsh_bin = shutil.which("zsh")
    if not zsh_bin:
        print("fatal: zsh is required; put zsh on PATH", file=sys.stderr)
        return 2

    actual_version = fzf_version(fzf_bin)
    expected_version = os.environ.get("FZF_EXPECTED_VERSION")
    if expected_version and actual_version != expected_version:
        print(
            f"fatal: expected fzf {expected_version}, found {actual_version}",
            file=sys.stderr,
        )
        return 1
    print(f"fzf {actual_version}: PTY picker checks")

    for case in CASES:
        print(f"case {case.name}: width={case.width} glyphs={case.glyphs} no_color={case.no_color}")
        run_case(zsh_bin, fzf_bin, case)
        print(f"ok: {case.name}")
    for layout in ("compact", "minimal", "roomy"):
        for width in (50, 80, 99, 100, 101, 110, 120):
            for rows in (1, 2):
                name = f"fbr-{layout}-{width}-{rows}"
                action = "cancel" if width == 80 else "worktree"
                run_branch_case(zsh_bin, fzf_bin, width, layout, rows, action)
                print(f"ok: {name} initial rows, preview redraw, {action}")
        run_branch_case(zsh_bin, fzf_bin, 110, layout, 2, "normal")
        print(f"ok: fbr-{layout}-normal canonical branch selection")
        # Shared preview arguments also cover short non-Git lists.
        for width in (50, 99, 100, 101, 110):
            for rows in (1, 2):
                case = Case(f"short-{layout}-{width}-{rows}", width, "ascii", rows == 1,
                            "single" if rows == 1 else "select", layout, rows)
                run_case(zsh_bin, fzf_bin, case)
                print(f"ok: {case.name}")
    expected_frames = {
        "compact": {12: 12, 16: 14, 24: 14},
        "minimal": {12: 12, 16: 14, 24: 14},
        "roomy": {12: 12, 16: 16, 24: 19},
    }
    for layout in ("compact", "minimal", "roomy"):
        for height in (12, 16, 24):
            for rows in (1, 2):
                case = Case(f"height-{layout}-{height}-{rows}", 80, "ascii", False,
                            "single" if rows == 1 else "select", layout, rows,
                            height=height, expected_frame=expected_frames[layout][height])
                run_case(zsh_bin, fzf_bin, case)
                print(f"ok: {case.name} visible rows and measured frame")
            case = Case(f"exported-{layout}-{height}", 80, "ascii", False, "select",
                        layout, 2, height=height, preview=False, exported=True,
                        expected_frame=expected_frames[layout][height])
            run_case(zsh_bin, fzf_bin, case)
            print(f"ok: {case.name} no-preview exported defaults and measured frame")
    check_host_finder_isolation(zsh_bin, fzf_bin)
    run_fbr_query_checks(zsh_bin, fzf_bin)
    run_picker_contract_checks(zsh_bin, fzf_bin)
    run_pick_checks(zsh_bin, fzf_bin)
    run_ff_status_checks(zsh_bin, fzf_bin)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
