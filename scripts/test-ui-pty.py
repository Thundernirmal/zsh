#!/usr/bin/env python3
"""Characterize rich UI output and live terminal checks through a real PTY."""
import errno
import gzip
import hashlib
import os
from pathlib import Path
import pty
import select
import shutil
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]


def run(script, tty=True):
    env = dict(os.environ, TERM="xterm-256color", COLORTERM="truecolor",
               LC_ALL="C.UTF-8", NO_COLOR="", ZSH_UI_THEME="terminal")
    with tempfile.TemporaryDirectory(prefix="zsh-ui-test-") as work:
        env.update(HOME=work, XDG_CACHE_HOME=work, XDG_DATA_HOME=work)
        args = ["zsh", "-dfc", 'source "$1/55-ui-helpers.zsh"\n' + script, "test", str(ROOT)]
        if not tty:
            return subprocess.check_output(args, env=env, timeout=30)
        master, slave = pty.openpty()
        with tempfile.TemporaryFile() as errors:
            child = subprocess.Popen(args, stdin=subprocess.DEVNULL, stdout=slave, stderr=errors, env=env)
            os.close(slave)
            output = bytearray()
            deadline = time.monotonic() + 30
            try:
                while True:
                    if time.monotonic() > deadline:
                        raise TimeoutError("UI PTY test timed out")
                    if not select.select([master], [], [], .1)[0]:
                        continue
                    try:
                        chunk = os.read(master, 65536)
                    except OSError as error:
                        if error.errno == errno.EIO:
                            break
                        raise
                    if not chunk:
                        break
                    output.extend(chunk)
                child.wait(timeout=5)
                errors.seek(0)
                assert child.returncode == 0, (child.returncode, errors.read().decode(errors="replace"), bytes(output))
            finally:
                if child.poll() is None:
                    child.kill()
                    child.wait()
                os.close(master)
            return bytes(output).replace(b"\r\n", b"\n")


# Frozen pre-C01 predicate: compare presentation and scratch state, not timings.
REFERENCE = r'''
_ui_is_rich_terminal() {
  emulate -L zsh
  local width REPLY
  [[ -t 1 && -n ${TERM:-} && $TERM != dumb && -z ${NO_COLOR:-} ]] || return 1
  _ui_locale_is_utf8 || return 1
  _ui_term_width_reply
  width=$REPLY
  (( width >= 60 ))
}
'''
MATRIX = r'''
for ZSH_UI_THEME in terminal nord; do
  _zsh_theme_resolve_settings || exit 10
  for _ZSH_UI_COLOR_DEPTH in ansi 256 truecolor; do
    for COLUMNS in 59 60 120; do
      for mode in rich no-color dumb ascii-locale; do
        NO_COLOR= TERM=xterm-256color LC_ALL=C.UTF-8
        case $mode in no-color) NO_COLOR=1;; dumb) TERM=dumb;; ascii-locale) LC_ALL=C;; esac
        REPLY=sentinel; reply=(one two)
        _ui_panel_kv Key Value
        _ui_section_break
        _ui_status_icon upgraded
        print -r -- "scratch=$REPLY:${(j:,:)reply}"
      done
    done
  done
done
'''


# Direct TTY truncation selects the Unicode marker while captured calls see a
# pipe and select ASCII; both are frozen from the pre-fast-path helpers.
TRUNCATION = r'''
source "$1/lib/functions-common.zsh"
COLUMNS=100
for _ZSH_UI_GLYPH_TIER in unicode ascii; do
  for text in abcdefghijklmnop 'ab雪cdefgh雪ijklmn' $'éxyzabcdefghij' 'tab\there\nnext line'; do
    for w in 1 2 4 10; do
      REPLY=sentinel
      _ui_truncate_reply $w "$text"; print -r -- "direct-trunc $w ${(q)text} [$REPLY]"
      print -r -- "captured-trunc $w ${(q)text} [$(_ui_truncate $w "$text")]"
      _ui_pad_reply left $w "$text"; print -r -- "direct-pad $w ${(q)text} [$REPLY]"
      REPLY=sentinel
      _ui_safe_truncate_reply $w "$text"; print -r -- "direct-safe $w ${(q)text} [$REPLY]"
      print -r -- "captured-safe $w ${(q)text} [$(_ui_safe_truncate_reply $w "$text"; print -r -- "$REPLY")]"
    done
  done
done
'''
TRUNCATION_SHA256 = "d0f6cdfcf7e21b84f623e007005469b129e296324009d53c8d19e64eceff2ded"


OUTPUT_MODES = r'''
source "$1/lib/functions-common.zsh"
source "$1/lib/functions-system.zsh"
show() { _zdoctor_output_mode; print -r -- "$REPLY"; }
COLUMNS=120
show
NO_COLOR=1 show
TERM=dumb show
LC_ALL=C show
COLUMNS=40
show
'''


SCAN_ICONS = r'''
source "$1/lib/functions-common.zsh"
source "$1/lib/functions-files.zsh"
COLUMNS=100
_ZSH_UI_GLYPH_TIER=nerd
mkdir -p "$HOME/tree/dir"
print -r -- data > "$HOME/tree/file"
print -r -- dusage-start
dusage "$HOME/tree" 5
print -r -- bigfiles-start
bigfiles "$HOME/tree" 5
'''


# Every table cuts long cells with the ASCII marker in every glyph tier, as
# GUIDE.md documents. These cells formerly truncated inside command
# substitution, so '...' is the established output; keep the tables uniform.
TABLE_MARKERS = r"""
source "$1/25-theme.zsh"
source "$1/60-functions.zsh"
_zsh_functions_load || exit 30
for domain in files system nix upkg; do _zsh_functions_load_domain $domain || exit 31; done
_zsh_theme_resolve_settings || exit 32
COLUMNS=100
long=averyveryverylongnamethatcannotfitinanytablecolumnwithoutbeingcut0123456789
mkdir -p "$HOME/tree" "$HOME/bin" "$HOME/$long"
print -r -- data > "$HOME/tree/$long"
print -rl -- '#!/bin/sh' \
  'echo "Netid State Recv-Q Send-Q Local Address:Port Peer Address:Port Process"' \
  "echo 'tcp LISTEN 0 128 ${long}.example:8080 0.0.0.0:* users:((\"${long}\",pid=4242,fd=3))'" > "$HOME/bin/ss"
chmod +x "$HOME/bin/ss"
path=("$HOME/bin" "$HOME/$long" $path)
_zsh_run_owned_query() { "$@"; }
_npkg_nix() { print -r -- '{"elements":{"'$long'":{"active":true,"attrPath":"legacyPackages.x86_64-linux.'$long'","originalUrl":"flake:nixpkgs","storePaths":["/nix/store/00000000000000000000000000000000-x-1.0"]}}}'; }
_npkg_eval_installable_record() { return 99; }
for _ZSH_UI_GLYPH_TIER in unicode ascii; do
  print -r -- "@@ $_ZSH_UI_GLYPH_TIER dusage"; dusage "$HOME/tree" 5
  print -r -- "@@ $_ZSH_UI_GLYPH_TIER bigfiles"; bigfiles "$HOME/tree" 5
  print -r -- "@@ $_ZSH_UI_GLYPH_TIER ports"; ports
  print -r -- "@@ $_ZSH_UI_GLYPH_TIER path"; path
  if command -v jq >/dev/null 2>&1; then
    print -r -- "@@ $_ZSH_UI_GLYPH_TIER npkg-outdated"; npkg outdated
  fi
  print -r -- "@@ $_ZSH_UI_GLYPH_TIER upkg-search"
  _UPKG_THEME_MODE=rich _upkg_format_search_rows "brew"$'\t'"$long"$'\t'"1.0"$'\t'"$long"
done
print -r -- "@@ end"
"""


def check_table_markers():
    output = run(TABLE_MARKERS).decode()
    sections = {}
    for chunk in output.split("@@ ")[1:]:
        title, _, body = chunk.partition("\n")
        sections[title.strip()] = body
    tables = ["dusage", "bigfiles", "ports", "path", "upkg-search"]
    if shutil.which("jq"):
        tables.append("npkg-outdated")
    for tier in ("unicode", "ascii"):
        for table in tables:
            body = sections[f"{tier} {table}"]
            assert "0123456789" in body, (tier, table, body)
            assert "..." in body and "…" not in body, (tier, table, body)
    print("ok: rich tables cut long cells with '...' in the unicode and ascii glyph tiers")


def check_read_only_extract():
    with tempfile.TemporaryDirectory() as work:
        archive = Path(work) / "readonly.GZ"
        archive.write_bytes(gzip.compress(b"payload"))
        archive.chmod(0o444)
        master, slave = pty.openpty()
        try:
            # Decline any unexpected rm prompt so a regression fails immediately.
            os.write(master, b"n\n")
            result = subprocess.run(
                ["zsh", "-dfc", 'source "$1/lib/functions-files.zsh" && extract "$2"',
                 "test", str(ROOT), str(archive)],
                stdin=slave, capture_output=True, timeout=5, check=True,
            )
        finally:
            os.close(slave)
            os.close(master)
        assert not result.stderr, result.stderr
        assert not archive.exists()
        assert archive.with_suffix("").read_bytes() == b"payload"
    print("ok: extract removes read-only mixed-case input without prompting on a TTY")


def main():
    check_read_only_extract()
    # A captured icon sees a pipe and falls back to ASCII, so check a real terminal.
    icons = run(SCAN_ICONS).decode()
    usage, _, big = icons.partition("bigfiles-start")
    assert "\U000f024b " in usage and "\U000f0214 " in usage, usage
    assert "\U000f0214 " in big, big
    assert run(OUTPUT_MODES).decode().split() == " ".join([
        "rich",
        "plain (NO_COLOR is set)",
        "plain (TERM is unset or dumb)",
        "plain (the locale is not UTF-8)",
        "plain (the terminal is narrower than 60 columns)",
    ]).split()
    assert b"plain (stdout is not a terminal)" in run(OUTPUT_MODES, False)
    for tty in (True, False):
        assert run(MATRIX, tty) == run(REFERENCE + MATRIX, tty)
    run(r'''
REPLY=sentinel; reply=(one two)
mkdir "$HOME/bin"
print -rl -- '#!/bin/sh' 'echo tput >> "$HOME/calls"; echo 80' > "$HOME/bin/tput"
chmod +x "$HOME/bin/tput"
path=("$HOME/bin" $path)
for COLUMNS in 60 120 59 60; do
  _ui_is_rich_terminal; rc=$?
  (( COLUMNS < 60 ? rc == 1 : rc == 0 )) || exit 11
done
[[ ! -e $HOME/calls && $REPLY == sentinel && ${(j:,:)reply} == one,two ]] || exit 12
unset COLUMNS
_ui_is_rich_terminal || exit 13
[[ -s $HOME/calls ]] || exit 14
# Hide the special integer type to exercise the defensive invalid-value path.
() { local -h COLUMNS=invalid; _ui_is_rich_terminal || exit 15; }
[[ $(<"$HOME/calls") == $'tput\ntput' && $REPLY == sentinel ]] || exit 16
functions[_ui_term_height]='print -r -- 12'
[[ $(_ui_visible_count 20 20 3) == 9 ]] || exit 17
''')
    # Exercise real missing-width fallback with failing tput, without host terminfo.
    run(r'''
unset COLUMNS
mkdir "$HOME/bin"
print -r -- '#!/bin/sh' 'exit 1' > "$HOME/bin/tput"
chmod +x "$HOME/bin/tput"
path=("$HOME/bin")
_ui_term_width_reply; [[ $REPLY == 80 ]] || exit 18
_ui_is_rich_terminal || exit 19
''')
    output = run(TRUNCATION)
    assert b"direct-trunc 10 abcdefghijklmnop [abcd\xe2\x80\xa6lmnop]" in output, output
    assert b"captured-trunc 10 abcdefghijklmnop [abc...mnop]" in output, output
    assert b"direct-safe 4 abcdefghijklmnop [a\xe2\x80\xa6op]" in output, output
    assert hashlib.sha256(output).hexdigest() == TRUNCATION_SHA256, output.decode(errors="replace")
    # F1 & F2: verify rich-PTY SGR + glyph parity for _ui_panel_prefix_reply /
    # _ui_color_reply and Unicode vs ASCII truncation markers in a live PTY.
    rich_parity = run(r'''
source "$1/25-theme.zsh"
source "$1/lib/functions-common.zsh"
COLUMNS=100
_zsh_theme_resolve_settings || exit 20
for _ZSH_UI_GLYPH_TIER in unicode ascii; do
  print -nr -- "PREFIX_DIRECT:${_ZSH_UI_GLYPH_TIER}:"
  _ui_panel_prefix
  print ''
  _ui_panel_prefix_reply
  print -r -- "PREFIX_REPLY:${_ZSH_UI_GLYPH_TIER}:${REPLY}"
  print -nr -- "COLOR_DIRECT:${_ZSH_UI_GLYPH_TIER}:"
  _ui_color accent
  _ui_reset
  print ''
  _ui_color_reply accent; c=$REPLY
  _ui_reset_reply; r=$REPLY
  print -r -- "COLOR_REPLY:${_ZSH_UI_GLYPH_TIER}:${c}${r}"
  _ui_safe_truncate_reply 10 abcdefghijklmnopqrstu
  print -r -- "SAFE_TRUNC:${_ZSH_UI_GLYPH_TIER}:${REPLY}"
done
''')
    for tier, expected_glyph, expected_trunc in (
        (b"unicode", "│ ".encode(), "abcd…qrstu".encode()),
        (b"ascii", b"| ", b"abc...rstu"),
    ):
        p_direct = [l.split(b":", 2)[2] for l in rich_parity.splitlines() if l.startswith(b"PREFIX_DIRECT:" + tier + b":")][0]
        p_reply = [l.split(b":", 2)[2] for l in rich_parity.splitlines() if l.startswith(b"PREFIX_REPLY:" + tier + b":")][0]
        assert p_direct == p_reply and expected_glyph in p_reply and b"\x1b[" in p_reply, (tier, p_direct, p_reply)
        c_direct = [l.split(b":", 2)[2] for l in rich_parity.splitlines() if l.startswith(b"COLOR_DIRECT:" + tier + b":")][0]
        c_reply = [l.split(b":", 2)[2] for l in rich_parity.splitlines() if l.startswith(b"COLOR_REPLY:" + tier + b":")][0]
        assert c_direct == c_reply and b"\x1b[" in c_reply, (tier, c_direct, c_reply)
        s_trunc = [l.split(b":", 2)[2] for l in rich_parity.splitlines() if l.startswith(b"SAFE_TRUNC:" + tier + b":")][0]
        assert s_trunc == expected_trunc, (tier, s_trunc, expected_trunc)
    print("ok: UI PTY parity, live width, fallback, scratch state, and public height override")
    check_table_markers()


if __name__ == "__main__":
    main()
