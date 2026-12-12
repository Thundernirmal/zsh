#!/usr/bin/env python3
"""Test the actual exported Ctrl-T preview with a controlled backend PATH."""
import os
import re
from pathlib import Path
import shlex
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def main():
    with tempfile.TemporaryDirectory(prefix="zsh-preview-test-") as work:
        work = Path(work)
        tools = work / "bin"
        tools.mkdir()
        for name in ("sed", "ls"):
            (tools / name).symlink_to(shutil.which(name))
        zsh = shutil.which("zsh")
        env = dict(os.environ, HOME=str(work), XDG_CACHE_HOME=str(work / "cache"),
                   XDG_DATA_HOME=str(work / "data"), TERM="xterm-256color")
        for name in list(env):
            if name.startswith("FZF_"):
                del env[name]
        fixtures = [b"", b"one", b"x\n" * 199, b"x\n" * 200,
                    b"x\n" * 201, b"x\n" * 199 + b"last", b"a\0\x1b\r\n" * 201]
        for no_color in ("", "1"):
            env["NO_COLOR"] = no_color
            preview = subprocess.check_output([zsh, "-dfc", r'''
source "$1/25-theme.zsh"
source "$1/40-fzf.zsh"
_fzf_require_ready || exit 1
local arg
for arg in ${(z)FZF_CTRL_T_OPTS}; do
  arg=${(Q)arg}
  [[ $arg == --preview=* ]] && print -r -- "${arg#--preview=}"
done
exit 0
''', "test", str(ROOT)], env=env, text=True).strip()
            assert preview and '200Q' in preview

            def execute(path, timeout=5):
                return subprocess.run([zsh, "-dfc", preview.replace("{}", shlex.quote(str(path)))],
                                      env=dict(env, PATH=str(tools)), capture_output=True, timeout=timeout)

            target = work / "- quoted ' file"
            for data in fixtures:
                target.write_bytes(data)
                expected = subprocess.run(["sed", "-n", "1,200p", "--", str(target)], env=dict(env, PATH=str(tools)), capture_output=True)
                actual = execute(target)
                assert (actual.stdout, actual.stderr, actual.returncode) == (expected.stdout, expected.stderr, expected.returncode)
            target.unlink()
            expected = subprocess.run(["sed", "-n", "1,200p", "--", str(target)], env=dict(env, PATH=str(tools)), capture_output=True)
            actual = execute(target)
            assert (actual.stdout, actual.stderr, actual.returncode) == (expected.stdout, expected.stderr, expected.returncode)
            target.write_bytes(b"unreadable\n")
            target.chmod(0)
            expected = subprocess.run(["sed", "-n", "1,200p", "--", str(target)], env=dict(env, PATH=str(tools)), capture_output=True)
            actual = execute(target)
            assert (actual.stdout, actual.stderr, actual.returncode) == (expected.stdout, expected.stderr, expected.returncode)
            target.chmod(0o600)
            # Keep the producer open: a full-file scan would hang awaiting EOF.
            fifo = work / "stream"
            os.mkfifo(fifo)
            fd = os.open(fifo, os.O_RDWR | os.O_NONBLOCK)
            try:
                os.write(fd, b"x\n" * 200)
                actual = execute(fifo, timeout=3)
                assert actual.returncode == 0 and actual.stdout == b"x\n" * 200
            finally:
                os.close(fd)
                fifo.unlink()
            assert execute(work).returncode == 0
            bat = tools / "bat"
            bat.write_text('#!/bin/sh\nprintf "%s\\n" "$@"\n')
            bat.chmod(0o700)
            actual = execute(target)
            assert b"--line-range=:200" in actual.stdout
            assert (b"--color=never" if no_color else b"--color=always") in actual.stdout
            bat.rename(tools / "batcat")
            actual = execute(target)
            assert b"--line-range=:200" in actual.stdout, "batcat should back the preview"
            (tools / "batcat").unlink()
    print("ok: exported file previews preserve bytes/errors/backends and stop at line 200 without EOF")
    check_history_and_zoxide_previews()


ANSI = re.compile(rb"\x1b\[[0-9;]*m")


def exported_previews(zsh, env):
    """Return the Ctrl-R and zi preview commands exactly as the config exports them."""
    output = subprocess.check_output([zsh, "-dfc", r'''
source "$1/25-theme.zsh"
source "$1/40-fzf.zsh"
_fzf_require_ready || exit 1
source "$1/30-zoxide.zsh"
_zsh_zoxide_refresh_fzf_opts || exit 1
local arg
for arg in ${(z)FZF_CTRL_R_OPTS}; do
  arg=${(Q)arg}
  [[ $arg == --preview=* ]] && print -rn -- "${arg#--preview=}" && print -n '\0'
done
for arg in ${(z)_ZO_FZF_OPTS}; do
  arg=${(Q)arg}
  [[ $arg == --preview=* ]] && print -rn -- "${arg#--preview=}" && print -n '\0'
done
exit 0
''', "test", str(ROOT)], env=env)
    previews = [part.decode() for part in output.split(b"\0") if part]
    assert len(previews) == 2, previews
    return previews


def check_history_and_zoxide_previews():
    with tempfile.TemporaryDirectory(prefix="zsh-preview-test-") as work:
        work = Path(work)
        tools = work / "bin"
        tools.mkdir()
        # Offer the tree listers too, so a preview that prefers them is caught.
        for name in ("ls", "lsd", "tree"):
            if shutil.which(name):
                (tools / name).symlink_to(shutil.which(name))
        zsh = shutil.which("zsh")
        env = dict(os.environ, HOME=str(work), XDG_CACHE_HOME=str(work / "cache"),
                   XDG_DATA_HOME=str(work / "data"), TERM="xterm-256color")
        for name in list(env):
            if name.startswith("FZF_") or name == "_ZO_FZF_OPTS":
                del env[name]

        target = work / "- zi ' dir"
        (target / "sub").mkdir(parents=True)
        (target / "sub" / "nested.txt").write_text("x\n")
        (target / "visible.txt").write_text("x\n")
        (target / ".hidden").write_text("x\n")
        for index in range(40):
            (target / f"entry-{index:02d}").write_text("x\n")

        # fzf runs previews through $SHELL; cover both a POSIX sh and zsh.
        shells = [[zsh, "-dfc"], [shutil.which("sh"), "-c"]]
        history = ["-n hello", "-e foo", "--", "echo 'q' \"d\" $HOME `x` \\n", "a\nb"]
        for no_color in ("", "1"):
            env["NO_COLOR"] = no_color
            ctrl_r, zi = exported_previews(zsh, env)
            run_env = dict(env, PATH=str(tools), COLUMNS="80")
            for shell in shells:
                for entry in history:
                    actual = subprocess.run(shell + [ctrl_r.replace("{}", shlex.quote(entry))],
                                            env=run_env, capture_output=True, timeout=5)
                    assert (actual.stdout, actual.returncode) == (entry.encode() + b"\n", 0), \
                        f"Ctrl-R preview must print {entry!r} verbatim on one entry, got {actual.stdout!r}"

                # zi previews the target's own entries on one screen: no dotfiles,
                # no descent into children, and columns rather than one per line.
                actual = subprocess.run(shell + [zi.replace("{2..}", shlex.quote(str(target)))],
                                        env=run_env, capture_output=True, timeout=5)
                plain = ANSI.sub(b"", actual.stdout)
                assert actual.returncode == 0 and actual.stderr == b"", actual
                assert b"sub/" in plain and b"visible.txt" in plain and b"entry-39" in plain, plain
                assert b".hidden" not in plain and b"nested.txt" not in plain, plain
                assert plain.count(b"\n") < 20, f"zi preview should fit one screen: {plain!r}"
                assert (b"\x1b[" in actual.stdout) == (not no_color), actual.stdout

                # ZSH-086: fzf leaves COLUMNS at the terminal width; the listing
                # must follow the preview pane width instead.
                narrow_env = dict(run_env, COLUMNS="113", FZF_PREVIEW_COLUMNS="40")
                actual = subprocess.run(shell + [zi.replace("{2..}", shlex.quote(str(target)))],
                                        env=narrow_env, capture_output=True, timeout=5)
                plain = ANSI.sub(b"", actual.stdout)
                assert actual.returncode == 0 and b"entry-39" in plain, actual
                widest = max(len(line) for line in plain.decode().splitlines())
                assert widest <= 40, f"zi preview must fit FZF_PREVIEW_COLUMNS=40, widest line is {widest}: {plain!r}"
    print("ok: Ctrl-R preview prints entries verbatim; zi preview lists the directory on one screen without dotfiles")
    print("ok: zi preview fits the preview pane width rather than the terminal width")


if __name__ == "__main__":
    main()
