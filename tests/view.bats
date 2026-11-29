#!/usr/bin/env bats
# Tests for libexec/tlogger_view.py, run as bin/tlogger runs it, python3 -I on the file: render on
# synthetic session logs that each test builds with printf, the timing parser, replay-timing,
# probe and the usage errors. Render tests need a POSIX python3 with pyte; filter.bats tests the
# replay filter.

bats_require_minimum_version 1.5.0

load helpers

# Python code for python3 -I -c CODE FILE ARGS...: run FILE as the main module with ARGS while
# pyte cannot be imported, as on a machine without python3-pyte.
BLOCK_PYTE='import runpy, sys
sys.modules["pyte"] = None
sys.argv = sys.argv[1:]
runpy.run_path(sys.argv[0], run_name="__main__")'

# Python code for python3 -I -B -c CODE LIBEXEC: load tlogger_view.py from LIBEXEC and pyte, as
# render does before it reads a log, then print VmPeak, the most virtual memory the process has
# had, in KiB. -B keeps the import from writing bytecode beside the file.
PEAK_AFTER_LOAD='import sys
sys.path.insert(0, sys.argv[1])
import tlogger_view
tlogger_view.load_screen_class()
with open("/proc/self/status") as status:
    for line in status:
        if line.startswith("VmPeak:"):
            print(line.split()[1])'

# Python code for python3 -I -B -c CODE LIBEXEC COUNT: load what render loads, then keep COUNT
# short lines as a list of strings, as a renderer that kept the whole history would.
KEEP_LINES='import sys
sys.path.insert(0, sys.argv[1])
import tlogger_view
tlogger_view.load_screen_class()
lines = ["%06d" % i for i in range(int(sys.argv[2]))]'

# Run before each test by bats.
# Gives the test its own home, the version that bin/tlogger passes render, and the paths of a
# session folder, of a transcript that render prints and of what render prints on stderr.
setup() {
    isolate_home
    need python3
    IFS= read -r VERSION_TEXT < "$REPO_ROOT/VERSION"
    ID=20261112T100000Z-a1B2c3
    SESSION="$BATS_TEST_TMPDIR/sessions/$ID"
    TRANSCRIPT="$BATS_TEST_TMPDIR/transcript.out"
    ERRORS="$BATS_TEST_TMPDIR/errors.out"
}

# Run python3 -I with ARGS through bats `run --separate-stderr`, stdin from /dev/null. Removes the
# CR that Python on Windows writes before each LF of its messages, so that the same checks hold
# there; on Linux there is none.
run_python() {
    run --separate-stderr "$PYTHON3" -I "$@" < /dev/null
    stderr=${stderr//$'\r'/}
}

# Render the session in SDIR with --stdout into TRANSCRIPT, its stderr into ERRORS. Fails, showing
# the errors, unless render exits 0 and the transcript starts with the header for SDIR and holds
# no control character.
render_stdout() {
    local status=0
    "$PYTHON3" -I "$VIEW" render --version "$VERSION_TEXT" --stdout -- "$SDIR" \
        < /dev/null > "$TRANSCRIPT" 2> "$ERRORS" || status=$?
    if (( status != 0 )); then
        printf 'render exited with status %s:\n' "$status" >&2
        cat "$ERRORS" >&2
        return 1
    fi
    assert_transcript_header "$TRANSCRIPT" "${SDIR##*/}" "$VERSION_TEXT"
    refute_controls "$TRANSCRIPT"
}

# Fail, with a diff, unless TRANSCRIPT holds the lines LINE..., and nothing else, after its header.
assert_lines() {
    diff -u <(if (( $# )); then printf '%s\n' "$@"; fi) <(tail -n +2 "$TRANSCRIPT")
}

# Fail unless the last run_python was a usage error: exit status 2, nothing on stdout, MESSAGE as
# the first line of stderr, then the usage, and no traceback.
assert_usage_error() {
    local first=${stderr%%$'\n'*}
    if [[ $status -ne 2 || -n $output || $first != "$1" ||
        $stderr != *$'\nusage: tlogger_view.py probe [--pyte]\n'* || $stderr == *Traceback* ]]; then
        printf 'expected the usage error %s, got status %s and:\n%s\n%s\n' "$1" "$status" \
            "$output" "$stderr" >&2
        return 1
    fi
}

# Add COUNT lines of 8 bytes to output.raw of SDIR, %06d of 0 to COUNT-1 and CR LF, in O entries
# of 540 lines each; COUNT must be a multiple of 540.
add_short_lines() {
    awk -v count="$1" -v out="$SDIR/output.raw" -v timing="$SDIR/timing" 'BEGIN {
        for (i = 0; i < count; i++) {
            printf "%06d\r\n", i >> out
            if (i % 540 == 539)
                print "O 0.001000 4320" >> timing
        }
    }'
}

# Wait at most 10 seconds for PATH to exist; fail when it does not.
wait_for() {
    local i
    for (( i = 0; i < 200; i++ )); do
        if [[ -e $1 ]]; then
            return 0
        fi
        sleep 0.05
    done
    printf '%s did not appear within 10 seconds\n' "$1" >&2
    return 1
}

@test "a progress line that CR rewrites leaves its last state" {
    need pyte
    session_new "$SESSION"
    session_out 'fetch  10%\r'
    session_out 'fetch  55%\rfetch 100%\r\n'
    session_out 'done\r\n'
    session_end
    render_stdout
    assert_lines 'fetch 100%' 'done'
    [ ! -s "$ERRORS" ]
}

@test "an autosuggestion drawn after the cursor and erased with EL leaves only what was typed" {
    need pyte
    session_new "$SESSION"
    # zsh-autosuggestions shows the rest of a suggestion in grey after the cursor and moves back
    # over it; when the line is accepted, EL erases what is left of it.
    session_out '$ i\e[90md -a\e[39m\e[4D'
    session_out 'd\e[K\r\n'
    session_out 'uid=1000(kali) gid=1000(kali) groups=1000(kali)\r\n'
    session_end
    render_stdout
    assert_lines '$ id' 'uid=1000(kali) gid=1000(kali) groups=1000(kali)'
}

@test "a paste that the line kill erases before Enter leaves no trace" {
    need pyte
    session_new "$SESSION"
    session_out '$ '
    session_out '\e[7msecret-paste\e[27m'
    # The terminal's line kill erases each of the 12 characters with BS, space and BS.
    session_out "$(printf '\\b \\b%.0s' {1..12})"
    session_out '\r\n$ ls\r\nnotes.txt\r\n'
    session_end
    render_stdout
    assert_lines '$' '$ ls' notes.txt
}

@test "ESC ( B leaves no text, and ESC ( 0 draws DEC line graphics" {
    need pyte
    session_new "$SESSION"
    # tput sgr0 sends ESC ( B before SGR 0.
    session_out '\e(B\e[mplain\e(B\e[m\r\n'
    session_out '\e(0lqqk\e(B ok\r\n'
    session_end
    render_stdout
    assert_lines plain '┌──┐ ok'
}

@test "OSC 0, 2, 7 and 8, ended by BEL or by ST, leave no text" {
    need pyte
    session_new "$SESSION"
    # shellcheck disable=SC1003 # \\ is the backslash of ST for printf %b.
    session_out '\e]0;kali@kali: ~\a\e]2;kali@kali: ~\e\\'
    session_out '\e]7;file://kali/home/kali\a$ ls\r\n'
    session_out 'see \e]8;;https://192.0.2.10/report\alink\e]8;;\e\\ here\r\n'
    session_end
    render_stdout
    assert_lines '$ ls' 'see link here'
}

@test "a hidden stamp becomes its stamp line, on a line of its own, where the command started" {
    need pyte
    session_new "$SESSION"
    # shellcheck disable=SC1003 # \\ is the backslash of ST for printf %b.
    session_out '$ ls\r\n\e]7711;tlogger-stamp 2026-11-26T13:20:52Z tun0 192.0.2.10\e\\file\r\n'
    # shellcheck disable=SC1003
    session_out '$ true\r\n\e]7711;tlogger-stamp 2026-11-26T13:20:53Z\e\\$ x'
    # A BEL ends the OSC string as ST does.
    session_out '\e]7711;tlogger-stamp 2026-11-26T13:20:54Z\ay\r\n'
    session_end
    render_stdout
    # A stamp met in the middle of a line starts a line of its own, and the text goes on below it.
    assert_lines '$ ls' '-- 2026-11-26T13:20:52Z tun0 192.0.2.10 REC' 'file' '$ true' \
        '-- 2026-11-26T13:20:53Z REC' '$ x' '-- 2026-11-26T13:20:54Z REC' 'y'
}

@test "an OSC string that is no well-formed stamp, too long or cut short, leaves no text" {
    need pyte
    local long
    long=$(printf 'tun0 %.0s' {1..120})
    session_new "$SESSION"
    # shellcheck disable=SC1003,SC2016 # \\ is the backslash of ST for printf %b; $(id) is text.
    session_out 'a\e]7711;tlogger-stamp yesterday\e\\b\e]7711;tlogger-stamp 2026-11-26T13:20:52Z $(id)\e\\c\r\n'
    # Another OSC number, or no stamp in OSC 7711, is no stamp; CAN cuts a stamp short.
    # shellcheck disable=SC1003
    session_out 'd\e]7712;tlogger-stamp 2026-11-26T13:20:52Z\e\\e\e]7711;other\e\\f'
    session_out '\e]7711;tlogger-stamp 2026-11-26T13:20:52Z\x18g\r\n'
    # shellcheck disable=SC1003
    session_out "h\\e]7711;tlogger-stamp 2026-11-26T13:20:52Z $long\\e\\\\i\\r\\n"
    # An ESC that starts another sequence inside the stamp ends it unfinished.
    # shellcheck disable=SC1003
    session_out 'j\e]7711;tlogger-stamp 2026-11-26T13:20:52Z\e]0;t\a\e\\k\r\n'
    session_end
    render_stdout
    assert_lines 'abc' 'defg' 'hi' 'jk'
}

@test "a full-screen program leaves one marker, and the main screen comes back as it was" {
    need pyte
    local marker='[full-screen program: 24x80, not kept here; replay shows it]'
    session_new "$SESSION"
    session_out 'before\r\n$ vim notes\r\n'
    session_out '\e[?1049h\e[22;0;0t\e[H\e[2Jfull-screen text\r\n~\r\n~'
    # A resize on the alternate screen; the marker names the size at its start.
    session_winch 30 100
    session_out '\e[?1049l\e[23;0;0t$ after\r\n'
    session_end
    render_stdout
    assert_lines before '$ vim notes' "$marker" '$ after'
    # Mode 47 between ESC 7 and ESC 8, as older terminfo entries enter and leave it.
    session_new "$BATS_TEST_TMPDIR/sessions/20261112T110000Z-d4E5f6"
    session_out 'top\r\n\e7\e[?47hALT SCREEN\e[2J\e[?47l\e8bottom\r\n'
    session_end
    render_stdout
    assert_lines top "$marker" bottom
}

@test "clear, tput clear and a terminal reset keep what was on the screen before them" {
    need pyte
    session_new "$SESSION"
    session_out 'one\r\ntwo\r\n$ clear\r\n'
    # clear sends ED 2 and, for the scrollback, ED 3; under TERM=vt100, tput clear sends ED 0 in
    # the top left corner; reset sends RIS.
    session_out '\e[H\e[2J\e[3J$ tput clear\r\n'
    session_out '\e[H\e[J$ reset\r\n'
    session_out '\ec$ after\r\n'
    session_end
    render_stdout
    assert_lines one two '$ clear' '$ tput clear' '$ reset' '$ after'
}

@test "a resize mid-stream keeps every line, on a narrower screen and on one with fewer rows" {
    need pyte
    local a60 b50 i
    printf -v a60 'a%.0s' {1..60}
    printf -v b50 'b%.0s' {1..50}
    session_new "$SESSION"
    session_out "$a60"'\r\n$ '
    session_winch 10 40
    session_out '\r$ '"$b50"'\r\n'
    session_end
    render_stdout
    assert_lines "$a60" "\$ $b50"
    session_new "$BATS_TEST_TMPDIR/sessions/20261112T110000Z-d4E5f6"
    for i in {01..20}; do
        session_out "L$i"'\r\n'
    done
    session_winch 10 80
    session_out 'next\r\n'
    session_end
    render_stdout
    assert_lines L{01..20} next
}

@test "a line longer than the screen comes out whole, and PROMPT_SP padding joins no lines" {
    need pyte
    local x200 pad z70000 line
    local -a lengths=()
    printf -v x200 'x%.0s' {1..200}
    printf -v pad ' %.0s' {1..79}
    session_new "$SESSION"
    session_out "$x200"'\r\n'
    # Output that ends without a newline, then the % mark, padding and CRs of zsh's PROMPT_SP.
    session_out 'partial'
    session_out '%'"$pad"'\r \r$ next\r\n'
    session_end
    render_stdout
    assert_lines "$x200" 'partial%' '$ next'
    # A line that never ends goes out in pieces of at most 65600 characters.
    printf -v z70000 'z%.0s' {1..70000}
    session_new "$BATS_TEST_TMPDIR/sessions/20261112T110000Z-d4E5f6"
    session_out "$z70000"'\r\nnext\r\n'
    session_end
    render_stdout
    while IFS= read -r line; do
        lengths+=("${#line}")
        [[ $line == next || -z ${line//z} ]]
    done < <(tail -n +2 "$TRANSCRIPT")
    [ "${lengths[*]}" = '65600 4400 4' ]
}

@test "UTF-8 that an O entry boundary splits comes out whole, and invalid bytes become U+FFFD" {
    need pyte
    session_new "$SESSION"
    session_out 'caf\xc3'
    session_out '\xa9 \xe2\x94'
    session_out '\x80\xe2\x94\x80 \xe6\xbc\xa2\xe5\xad\x97 wide\r\n'
    session_out 'bad \xff\xfe bytes\r\n'
    session_end
    render_stdout
    assert_lines 'café ── 漢字 wide' $'bad \xef\xbf\xbd\xef\xbf\xbd bytes'
}

@test "a long run of combining marks keeps 8 characters in its cell and renders fast" {
    need pyte
    local marks start
    # 100000 times U+0301, the combining acute accent, after an a.
    printf -v marks '\xcc\x81%.0s' {1..100000}
    session_new "$SESSION"
    session_out "a$marks"'\r\n'
    session_out 'e\xcc\x81\xcc\x82 next\r\n'
    session_end
    start=$SECONDS
    render_stdout
    (( SECONDS - start < 30 ))
    # NFC makes the a and the first mark one character, á; 7 marks stay after it.
    assert_lines $'\xc3\xa1\xcc\x81\xcc\x81\xcc\x81\xcc\x81\xcc\x81\xcc\x81\xcc\x81' \
        $'\xc3\xa9\xcc\x82 next'
    [ ! -s "$ERRORS" ]
}

@test "combining marks sent with the cursor below the scroll region keep the cap of 8 characters" {
    need pyte
    local marks start pad
    # Region rows 1 to 10, an x in the last column of row 23, then 30000 times: a b in the last
    # column of row 24, the last line, and a U+0301. At the pending wrap the cursor stays on that
    # line, below the region, so the mark joins the x above, not the b.
    printf -v marks '\e[24;80Hb\xcc\x81%.0s' {1..30000}
    printf -v pad ' %.0s' {1..79}
    session_new "$SESSION"
    session_out '\e[1;10r\e[23;80Hx'"$marks"
    session_end
    start=$SECONDS
    render_stdout
    (( SECONDS - start < 30 ))
    assert_lines "${pad}x"$'\xcc\x81\xcc\x81\xcc\x81\xcc\x81\xcc\x81\xcc\x81\xcc\x81' "${pad}b"
    [ ! -s "$ERRORS" ]
}

# Render the session that ARGS make, each one as session_out takes it, but WINCH:ROWS:COLUMNS for a
# resize, in a session folder of its own.
render_outs() {
    local arg
    N=$(( ${N:-0} + 1 ))
    session_new "$BATS_TEST_TMPDIR/sessions/20261112T100000Z-$(printf 'case%02d' "$N")"
    for arg in "$@"; do
        case $arg in
            WINCH:*)
                arg=${arg#*:}
                session_winch "${arg%:*}" "${arg#*:}"
                ;;
            *) session_out "$arg" ;;
        esac
    done
    session_end
    render_stdout
}

@test "a line feed, a wrap and CUD below the scroll region, and CUU above it, stay outside it" {
    need pyte
    local pad x15 a90
    printf -v pad ' %.0s' {1..70}
    printf -v x15 'x%.0s' {1..15}
    printf -v a90 'a%.0s' {1..90}
    # Row 5 is in the region, and nothing below may overwrite it.
    render_outs 'one\r\ntwo\r\n\e[1;10r\e[10;1Hten\e[20;1Hstatus A\r\nline B\r\n'
    assert_lines one two '' '' '' '' '' '' '' ten '' '' '' '' '' '' '' '' '' 'status A' 'line B'
    render_outs '\e[1;10r\e[10;1Hten\e[20;71H'"$x15"'\r\nafter'
    assert_lines ten '' '' '' '' '' '' '' '' '' "$pad$x15" after
    render_outs '\e[1;10r\e[10;1Hten\e[20;1Ha\e[Bb\e[50Bc\e[Ed'
    assert_lines ten '' '' '' '' '' '' '' '' '' a ' b' '' '' 'd c'
    # CUU and CPL above a region that starts at row 5.
    render_outs '\e[5;10r\e[5;1Hfive\e[3;1Hthree\e[2;1H\e[Aup\e[4;1H\e[2Fx'
    assert_lines up x three '' five
    # On the last line, below the region, neither scrolls: the row is overwritten, as on the screen.
    render_outs 'top\e[1;10r\e[24;1Hone\r\ntwo'
    [ "$(tail -n 1 "$TRANSCRIPT")" = two ]
    [ "$(sed -n 2p "$TRANSCRIPT")" = top ]
    render_outs 'top\e[1;10r\e[24;1H'"$a90"
    [ "$(tail -n 1 "$TRANSCRIPT")" = "${a90:0:80}" ]
}

@test "a narrower terminal keeps the end of the cursor's line and of the rows below it" {
    need pyte
    local a70 a39 b60 c60 a200 pad
    printf -v a70 'a%.0s' {1..70}
    a39=${a70:0:39}
    printf -v b60 'b%.0s' {1..60}
    printf -v c60 'c%.0s' {1..60}
    printf -v a200 'a%.0s' {1..200}
    printf -v pad ' %.0s' {1..60}
    render_outs "x\\r\\n$a70" WINCH:24:40 '\r\nnext\r\n'
    assert_lines x "$a70" next
    # In two steps, and wider again.
    render_outs "x\\r\\n$a70" WINCH:24:60 WINCH:24:40 '\r\nnext'
    assert_lines x "$a70" next
    render_outs "x\\r\\n$a70" WINCH:24:40 WINCH:24:80 '\r\nnext'
    assert_lines x "$a70" next
    # A wrapped line that is not finished, and a row below the cursor.
    render_outs "x\\r\\n$a200" WINCH:24:40 '\r\nnext'
    assert_lines x "$a200" next
    render_outs "top\\r\\n$b60\\r\\e[A" WINCH:24:40 '\e[2B\rnext\r\n'
    assert_lines top "$b60" next
    # Text past the new edge only.
    render_outs "x\\r\\n${pad}far" WINCH:24:40 '\r\nnext'
    assert_lines x "${pad}far" next
    # With fewer rows as well, and cleared or on the alternate screen meanwhile.
    render_outs "x\\r\\ny\\r\\n$a70" WINCH:2:40 '\r\nnext'
    assert_lines x y "$a70" next
    render_outs "x\\r\\n$a70" WINCH:24:40 '\e[H\e[2J$ '
    assert_lines x "$a70" '$'
    render_outs "x\\r\\n$a70" '\e[?1049h\e[Hhidden' WINCH:24:40 '\e[?1049l\r\nnext'
    assert_lines x "$a70" '[full-screen program: 24x80, not kept here; replay shows it]' next
    # A line that goes on: as it was, and then what the screen shows.
    render_outs "x\\r\\n$a70" WINCH:24:40 'more\r\nnext'
    assert_lines x "$a70" "${a39}more" next
    # It scrolls off.
    render_outs "$a70" WINCH:24:40 '\r\n'{01..30}
    [ "$(sed -n 2p "$TRANSCRIPT")" = "$a70" ]
}

@test "a line that a program draws again or erases after a resize leaves what it drew last" {
    need pyte
    local c60 a70 pad el
    printf -v c60 'c%.0s' {1..60}
    printf -v a70 'a%.0s' {1..70}
    printf -v pad ' %.0s' {1..40}
    # As zsh draws its prompt and the typed line again.
    render_outs 'x\r\n$ '"$c60" WINCH:24:40 '\r\e[J$ ls\r\nout'
    assert_lines x '$ ls' out
    # A prompt with text at the right edge, in two steps: one line.
    render_outs 'x\r\n$ ls'"$pad"'                    RIGHT' WINCH:24:60 "\\r\\e[J\$ ls${pad}RIGHT" \
        WINCH:24:50 '\r\e[J$ ls               RIGHT\r\nout'
    assert_lines x '$ ls               RIGHT' out
    # A progress line that CR rewrites, and a line erased whole, or from the cursor on.
    render_outs "x\\r\\n$a70" WINCH:24:40 '\rready\e[K\r\nout'
    assert_lines x ready out
    render_outs "x\\r\\n$a70" WINCH:24:40 '\e[2K\rready\r\nout'
    assert_lines x ready out
    render_outs "x\\r\\n$a70" WINCH:24:40 '\e[10G\e[K\r\nout'
    assert_lines x aaaaaaaaa out
    # Where nothing is left of the line, no blank lines go out for it, with EL and with ED.
    for el in '\e[K' '\e[J'; do
        render_outs 'x\e[20;60HRIGHT' WINCH:24:40 '\e[30G'"$el"'\e[2;1H'
        assert_lines x
        render_outs 'x\r\n'"$pad"'far' WINCH:24:40 '\e[10G'"$el"
        assert_lines x
    done
}

@test "a wrapped line keeps its own width through resizes, with no spaces added or lost" {
    need pyte
    local a80 z pad
    printf -v a80 'a%.0s' {1..80}
    printf -v pad ' %.0s' {1..20}
    # Wider, while it stays and while it scrolls off.
    render_outs "${a80}klm"'\r\nnext' WINCH:24:100 '\r\nlast'
    assert_lines "${a80}klm" next last
    render_outs "${a80}klm"'\r\n' WINCH:24:100 '\r\n'{01..30}
    [ "$(sed -n 2p "$TRANSCRIPT")" = "${a80}klm" ]
    # Narrower, where the row ended in spaces as it wrapped.
    z=${a80:0:60}$pad
    render_outs "${z}def"'\r\nnext' WINCH:24:70 '\r\nlast'
    assert_lines "${z}def" next last
}

@test "resizes write no line twice, and lose none that changed again" {
    need pyte
    local a70 i text
    printf -v a70 'a%.0s' {1..70}
    # Narrower, wider, more text behind the old edge, and narrower again.
    render_outs "$a70"'\r\nz' WINCH:24:60 WINCH:24:80 '\e[1;61HMORE' WINCH:24:60 '\e[2;1Hend'
    assert_lines "$a70" "${a70:0:60}MORE" end
    # Twice narrower, with the cursor on a line that went out.
    render_outs "$a70"'\r\nz' WINCH:24:60 '\e[A' WINCH:24:40
    assert_lines "$a70" z
    render_outs "$a70"'\r\nline2\r\nz' WINCH:24:60 '\e[H' WINCH:24:40
    assert_lines "$a70" line2 z
    # A line that went out, whose first row changes, is not joined with the next line.
    render_outs "$a70$a70"'\r\nccc\r\nz' WINCH:4:60 '\e[1;1HX\e[4;1H\r\n1\r\n2\r\n3\r\n4'
    [ "$(grep -c '^ccc$' "$TRANSCRIPT")" = 1 ]
    # The kept start of a line and its wrapped end are one line.
    render_outs "x"'\r\n'"$a70$a70" WINCH:24:40 'XY\r\nx'
    assert_lines x "$a70$a70" "${a70:0:39}XY" x
    # A combining mark joins the row above, and does not make the other rows go out again.
    render_outs '\r\n'"$a70" WINCH:24:40 '\r\xcc\x81'
    [ "$(grep -c "^$a70\$" "$TRANSCRIPT")" = 1 ]
    # Many changes of one line end in a note.
    text=
    for i in {1..20}; do
        text+="WINCH:24:80 \\r\\e[70GE$i WINCH:24:40 "
    done
    # shellcheck disable=SC2086 # Each word is an argument.
    render_outs "$a70" $text '\r\nnext'
    grep -qxF '[more text of this line, cut by a narrower terminal, not kept here; replay shows it]' \
        "$TRANSCRIPT"
    [ "$(tail -n 1 "$TRANSCRIPT")" = next ]
}

@test "a resize leaves a cursor past the last column there, and keeps the character it was on" {
    need pyte
    local a80 a40
    printf -v a80 'a%.0s' {1..80}
    a40=${a80:0:40}
    render_outs "${a80}" WINCH:20:80 'klm'
    assert_lines "${a80}klm"
    # Narrower, to the length of the line: the line as it was, and what the screen showed then.
    render_outs "x"'\r\n'"$a40" WINCH:24:40 'klm'
    assert_lines x "$a40" "${a40:0:39}klm"
    # A cursor far right on a blank row makes no line.
    render_outs 'x\r\n\e[2;60H' WINCH:24:40
    assert_lines x
}

@test "a row drawn again in part after a resize keeps what the narrower terminal cut" {
    need pyte
    local c60 b60
    printf -v c60 'c%.0s' {1..60}
    printf -v b60 'b%.0s' {1..60}
    # A spinner in the first column, and a row below the cursor.
    render_outs 'x\r\n| '"$c60" WINCH:24:40 '\r/'
    assert_lines x "| $c60" "/ ${c60:0:38}"
    render_outs 'x\r\n'"$b60"'\e[A' WINCH:24:40 '\e[2;1HX'
    assert_lines x "$b60" "X${b60:0:39}"
    # A spinner and a counter at the edge leave the middle as it was, with an EL or without.
    render_outs 'x\r\n| '"$c60 TAIL" WINCH:24:40 '\r/' '\e[37G 50%' '\r\nnext'
    assert_lines x "| $c60 TAIL" "/ ${c60:0:34} 50%" next
    render_outs 'x\r\n| '"$c60 TAIL" WINCH:24:40 '\r/' '\e[36G\e[K 50%' '\r\nnext'
    assert_lines x "| $c60 TAIL" "/ ${c60:0:33} 50%" next
    # An EL where the resize put the cursor erases nothing of the line.
    render_outs 'x\r\n'"$c60$c60" '\r\n'"$b60" WINCH:24:40 '\e[m\e[K tail\r\nnext'
    assert_lines x "$c60$c60" "$b60" "${b60:0:39} tail" next
}

@test "a wrapped line whose end a shorter terminal drops is joined with nothing drawn there later" {
    need pyte
    local a80
    printf -v a80 'a%.0s' {1..80}
    render_outs "x"'\r\n'"${a80}bbb"'\e[A' WINCH:2:80 WINCH:24:80 '\e[3;1Hnext'
    assert_lines x "$a80" next
}

@test "rows that RI, SD and IL move, or that lie outside the region, keep what a resize cut" {
    need pyte
    local a70 b70
    printf -v a70 'a%.0s' {1..70}
    printf -v b70 'b%.0s' {1..70}
    render_outs "$a70" WINCH:24:40 '\e[H\eM'
    assert_lines "$a70"
    render_outs 'hdr\r\n'"$a70" WINCH:24:40 '\e[T'
    assert_lines hdr "$a70"
    render_outs 'hdr\r\n'"$a70" WINCH:24:40 '\e[H\e[L'
    assert_lines hdr "$a70"
    # IL above the region, and below it, does nothing to the rows there.
    render_outs '\e[5;1H'"$a70" WINCH:24:40 '\e[1;3r\e[5;10H\e[L\e[r\e[5;10H\r\nend'
    assert_lines "$a70" end
    render_outs "$a70"'\r\n2\r\n3\r\n4\r\n'"$b70"'\r\nend' WINCH:24:40 '\e[1;3r\e[2;1H\e[L\e[r'
    [ "$(grep -c "^$b70\$" "$TRANSCRIPT")" = 1 ]
    [ "$(grep -c '^bbb' "$TRANSCRIPT")" = 1 ]
    [ "$(grep -c '^4$' "$TRANSCRIPT")" = 1 ]
    render_outs '\e[1;3r\e[4;1H'"$a70$a70"'\e[4;1H\e[L\e[r'
    assert_lines "$a70$a70"
}

@test "CUU, CUD and a line feed behind a full row leave the next text on the row they reach" {
    need pyte
    local a80 b80 pad
    printf -v a80 'a%.0s' {1..80}
    printf -v b80 'b%.0s' {1..80}
    printf -v pad ' %.0s' {1..79}
    render_outs "$a80"'\r\n'"$b80"'\e[AZ'
    assert_lines "${a80:0:79}Z" "$b80"
    render_outs "$a80"'\e[BZ'
    assert_lines "$a80" "${pad}Z"
    render_outs "$a80"'\nZ'
    assert_lines "$a80" "${pad}Z"
}

@test "scrolls of a part of the screen keep each line once, and join no other lines" {
    need pyte
    local a100 a80 a20 i
    printf -v a100 'a%.0s' {1..100}
    a80=${a100:0:80} a20=${a100:0:20}
    # A region that starts below the top: its rows go out as they leave it.
    render_outs 'r1\r\nr2\r\nr3\r\nr4\r\nr5\r\nr6\e[3;5r\e[5;1H\r\nx1\r\nx2\e[r'
    assert_lines r3 r4 r1 r2 r5 x1 x2 r6
    render_outs '\e[1;3r' L{1..6}'\r\n' '\e[r'
    assert_lines L1 L2 L3 L4 L5 L6
    # SU and SD, on the whole screen and in a region; what SD pushes off the bottom goes.
    render_outs 'r1\r\nr2\r\nr3\r\nr4\e[2S\e[4;1Hnew'
    assert_lines r1 r2 r3 r4 '' new
    render_outs 'r1\r\nr2\r\nr3\r\nr4\e[2;3r\e[S\e[r'
    assert_lines r2 r1 r3 '' r4
    render_outs 'r1\r\nr2\e[T\e[1;1Hnew'
    assert_lines new r1 r2
    # RI at the top of the screen and of a region; IND and NEL.
    render_outs 'r1\r\nr2\e[H\eMnew'
    assert_lines new r1 r2
    render_outs 'r1\r\nr2\r\nr3\e[2;3r\e[2;1H\eMnew\e[r'
    assert_lines r1 new r2
    render_outs 'ab\eDc\eEd'
    assert_lines ab '  c' d
    # A wrapped line stays one line when the whole screen scrolls.
    render_outs "$a100"'\r\nend\e[S'
    assert_lines "$a100" end
    # But no line is joined with another that came to stand below its first part.
    render_outs 'r1\r\n'"$a100"'\r\nr4\e[2;4r\e[4;1H\r\n\e[r'
    assert_lines "$a80" r1 "$a20" r4
    render_outs "$a100"'\r\nr3\r\nr4\e[2;4r\e[4;1H\r\nz\e[r'
    assert_lines "$a20" "$a80" r3 r4 z
    render_outs 'r1\r\n'"$a100"'\e[1;2r\e[S\e[r'
    assert_lines r1 "$a80" '' "$a20"
}

@test "IL and DL move lines, join none over a wrapped one, and DL leaves no row behind" {
    need pyte
    local a100 a80 a20
    printf -v a100 'a%.0s' {1..100}
    a80=${a100:0:80} a20=${a100:0:20}
    render_outs 'r1\r\nr2\r\nr3\e[2;1H\e[Lnew'
    assert_lines r1 new r2 r3
    render_outs 'r1\r\nr2\r\nr3\e[2;1H\e[M'
    assert_lines r1 r3
    render_outs "$a100"'\r\nend\e[2;1H\e[Lmid'
    assert_lines "$a80" mid "$a20" end
    render_outs "$a100"'\r\nend\e[2;1H\e[M'
    assert_lines "$a80" end
    # The last row, and more rows than there are.
    render_outs 'r1\r\nr2\e[M'
    assert_lines r1
    render_outs 'r1\r\nr2\r\nr3\e[2;1H\e[5M'
    assert_lines r1
}

@test "autowrap off, insert, newline and origin mode, and the saved cursor draw as on the screen" {
    need pyte
    local a85 a79
    printf -v a85 'a%.0s' {1..85}
    a79=${a85:0:79}
    render_outs '\e[?7l'"$a85"'Z\e[?7h\r\nnext'
    assert_lines "${a79}Z" next
    render_outs 'world\r\e[4hhello \e[4l'
    assert_lines 'hello world'
    render_outs '\e[20hone\ntwo\e[20l'
    assert_lines one two
    render_outs 'r1\r\nr2\r\nr3\e[2;3r\e[?6h\e[1;1Hx\e[?6l\e[r'
    assert_lines r1 x2 r3
    render_outs 'ab\e[?1048h\r\ncd\e[?1048lX'
    assert_lines abX cd
    render_outs 'ab\e7\r\ncd\e8X'
    assert_lines abX cd
}

@test "an alternate screen that is never left is shown by a marker at the end" {
    need pyte
    render_outs 'before\r\n\e[?1049h\e[Hhidden\r\nrest'
    assert_lines before '[full-screen program: 24x80, not kept here; replay shows it]' ''
}

@test "a character that ICH pushes off the last column is gone, and DCH does not bring it back" {
    need pyte
    local a79
    printf -v a79 'a%.0s' {1..79}
    session_new "$SESSION"
    session_out "${a79}Z"'\r\e[@\e[P\r\n'
    session_end
    render_stdout
    assert_lines "$a79"
}

@test "malformed timing lines get one warning each, are skipped and leave a note at the end" {
    need pyte
    mkdir -p "$SESSION"
    printf 'Script started on 2026-11-12 10:00:00+00:00 [<not executed on terminal>]\nok\r\nfine\r\n' \
        > "$SESSION/output.raw"
    # Line 2 has the comma that script writes for H lines under a locale such as de_DE.
    printf '%s\n' 'H 0.000000 COLUMNS 80' 'H 0,000000 LINES 24' 'O 0.010000 4' garbage 'O 1.0' \
        'X 0.100000 3' 'S 0.100000 SIGWINCH ROWS=a COLS=3' 'H 0.000000 COLUMNS eighty' '' \
        'O 0.010000 6' 'S 0.200000 SIGTERM ' 'O 0.010000 0' > "$SESSION/timing"
    printf 'O 0.0' >> "$SESSION/timing"
    SDIR=$SESSION
    render_stdout
    assert_lines ok fine '[7 malformed timing lines skipped]'
    # tr: Python on Windows writes a CR before each LF of its messages.
    diff -u <(printf 'tlogger: warning: timing line %s is malformed; skipped\n' 4 5 6 7 8 9 13) \
        <(tr -d '\r' < "$ERRORS")
}

@test "an output.raw that ends before its timing does gives a warning and a note at the end" {
    need pyte
    mkdir -p "$SESSION"
    printf 'Script started on 2026-11-12 10:00:00+00:00 [<not executed on terminal>]\nhello\r\n' \
        > "$SESSION/output.raw"
    printf '%s\n' 'O 0.010000 7' 'O 0.010000 100' 'garbage' > "$SESSION/timing"
    SDIR=$SESSION
    render_stdout
    # The timing file is read no further, so its last line gets no warning.
    assert_lines hello '[output.raw ends before its timing does; the transcript stops here]'
    [ "$(tr -d '\r' < "$ERRORS")" = "tlogger: warning: output.raw of session $ID ends before its timing does; the transcript stops there" ]
}

@test "an output.raw that holds more than its timing covers gives a warning and a note at the end" {
    need pyte
    session_new "$SESSION"
    session_out 'hello\r\n'
    # Output that no O entry covers, before script's trailer.
    printf 'more\r\n' >> "$SESSION/output.raw"
    session_end
    render_stdout
    assert_lines hello '[output.raw holds more output than its timing covers; the transcript stops here]'
    [ "$(tr -d '\r' < "$ERRORS")" = "tlogger: warning: output.raw of session $ID holds more output than its timing covers; the transcript stops there" ]
    # Output that no O entry covers and no trailer after it.
    session_new "$SESSION"
    session_out 'hello\r\n'
    printf 'more' >> "$SESSION/output.raw"
    render_stdout
    assert_lines hello '[output.raw holds more output than its timing covers; the transcript stops here]'
    # script's trailer alone, in the language of any locale, is no output.
    session_new "$SESSION"
    session_out 'hello\r\n'
    printf '\nSkript beendet am 2026-11-12 10:01:00+00:00 [COMMAND_EXIT_CODE="0"]\n' >> "$SESSION/output.raw"
    render_stdout
    assert_lines hello
    [ ! -s "$ERRORS" ]
}

@test "ESC [ c and the other requests and reports add no text" {
    need pyte
    session_new "$SESSION"
    # shellcheck disable=SC2016 # $q is part of DECRQSS, not an expansion.
    session_out '$ x\e[c\e[>c\e[0c\e[6n\e[5n\e[21t\e[14t\e[18t\eZ\eP$qm\e\\\e[?1$p\e[>0q\r\n'
    session_out 'after\r\n'
    session_end
    render_stdout
    assert_lines '$ x' after
}

@test "a control sequence with thousands of private markers adds no text and erases nothing" {
    need pyte
    local marks
    printf -v marks '?%.0s' {1..3000}
    session_new "$SESSION"
    session_out 'before\r\n\e['"$marks"'J\e[??2J\e[?1?Kafter\r\n'
    # CSI ? 2 J, a selective erase, clears the screen as ED 2 does, which keeps history.
    session_out '\e[?2J\e[Hlast\r\n'
    session_end
    render_stdout
    assert_lines before after last
    [ ! -s "$ERRORS" ]
}

@test "a control string longer than 4096 bytes hides its whole payload, lines that fake a root shell included" {
    need pyte
    local pad plant
    printf -v pad 'A%.0s' {1..5000}
    plant="${pad}"'root@target:~# id\r\nuid=0(root) gid=0(root)\r\n'
    session_new "$SESSION"
    session_out '$ cat banner.txt\r\n'
    # shellcheck disable=SC1003 # \\ is the backslash of ST for printf %b.
    session_out '\e]0;'"$plant"'\a$ ls\r\n'
    session_out '\eP'"$plant"'\e\\$ pwd\r\n'
    session_out '\e_'"$plant"'\xc2\x9c$ id\r\n'
    session_end
    render_stdout
    assert_lines '$ cat banner.txt' '$ ls' '$ pwd' '$ id'
    [ ! -s "$ERRORS" ]
}

@test "CHT and CBT move the cursor between tab stops, and CHT stops at the last column" {
    need pyte
    local want
    session_new "$SESSION"
    session_out 'a\e[2Ib\e[Zc\e[3Zd\e[99Ie\r\n'
    session_end
    render_stdout
    printf -v want 'd%15sc%62se' '' ''
    assert_lines "$want"
}

@test "a session without output gives the header line alone" {
    need pyte
    session_new "$SESSION"
    session_end
    render_stdout
    [ "$(wc -l < "$TRANSCRIPT")" -eq 1 ]
    [ ! -s "$ERRORS" ]
}

@test "a hostile screen size is clamped to 1000 columns, and a size of 0 keeps the size" {
    need pyte
    local q1000 q1001
    printf -v q1000 'q%.0s' {1..1000}
    printf -v q1001 'q%.0s' {1..1001}
    # The H lines ask for 999999999 x 999999999; the screen gets 500 x 1000.
    session_new "$SESSION" 999999999 999999999
    session_out "$q1001"'\rZ\r\n'
    session_winch 0 0
    session_out "$q1001"'\rY\r\n'
    session_end
    render_stdout
    assert_lines "${q1000}Z" "${q1000}Y"
}

@test "render writes transcript.txt with mode 0600 through transcript.txt.part and a rename" {
    need pyte
    need modes
    local inode
    session_new "$SESSION"
    session_out 'hello\r\n'
    session_end
    printf 'an older transcript\n' > "$SESSION/transcript.txt"
    chmod 644 "$SESSION/transcript.txt"
    inode=$(stat -c %i "$SESSION/transcript.txt")
    run_python "$VIEW" render --version "$VERSION_TEXT" -- "$SESSION"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    [ -z "$stderr" ]
    [ "$(stat -c %a "$SESSION/transcript.txt")" = 600 ]
    [ "$(stat -c %i "$SESSION/transcript.txt")" != "$inode" ]
    [ ! -e "$SESSION/transcript.txt.part" ]
    assert_transcript_header "$SESSION/transcript.txt" "$ID" "$VERSION_TEXT"
    [ "$(tail -n +2 "$SESSION/transcript.txt")" = hello ]
}

@test "render refuses a transcript.txt.part that exists, a symlink included, and leaves it as it is" {
    need pyte
    need symlinks
    local refusal="tlogger: session $ID: transcript.txt.part exists, left by a render that did not finish; remove it and render again"
    session_new "$SESSION"
    session_out 'hello\r\n'
    session_end
    printf 'partial\n' > "$SESSION/transcript.txt.part"
    run_python "$VIEW" render --version "$VERSION_TEXT" -- "$SESSION"
    [ "$status" -eq 1 ]
    [ "$stderr" = "$refusal" ]
    [ "$(cat "$SESSION/transcript.txt.part")" = partial ]
    [ ! -e "$SESSION/transcript.txt" ]
    rm "$SESSION/transcript.txt.part"
    ln -s "$BATS_TEST_TMPDIR/elsewhere" "$SESSION/transcript.txt.part"
    run_python "$VIEW" render --version "$VERSION_TEXT" -- "$SESSION"
    [ "$status" -eq 1 ]
    [ "$stderr" = "$refusal" ]
    [ -L "$SESSION/transcript.txt.part" ]
    [ ! -e "$BATS_TEST_TMPDIR/elsewhere" ]
    [ ! -e "$SESSION/transcript.txt" ]
}

@test "render refuses a transcript.txt that is a symlink or not a regular file, but --stdout works" {
    need pyte
    need symlinks
    session_new "$SESSION"
    session_out 'hello\r\n'
    session_end
    printf 'keep\n' > "$BATS_TEST_TMPDIR/target"
    ln -s "$BATS_TEST_TMPDIR/target" "$SESSION/transcript.txt"
    run_python "$VIEW" render --version "$VERSION_TEXT" -- "$SESSION"
    [ "$status" -eq 1 ]
    [ "$stderr" = "tlogger: session $ID: transcript.txt is a symlink, which tlogger does not write through; remove it" ]
    [ "$(cat "$BATS_TEST_TMPDIR/target")" = keep ]
    [ ! -e "$SESSION/transcript.txt.part" ]
    SDIR=$SESSION
    render_stdout
    assert_lines hello
    rm "$SESSION/transcript.txt"
    mkdir "$SESSION/transcript.txt"
    run_python "$VIEW" render --version "$VERSION_TEXT" -- "$SESSION"
    [ "$status" -eq 1 ]
    [ "$stderr" = "tlogger: session $ID: transcript.txt is not a regular file; remove it" ]
    [ ! -e "$SESSION/transcript.txt.part" ]
}

@test "render changes no evidence file, never reads input.raw, and keeps hidden keystrokes out" {
    need pyte
    need modes
    local f
    local -A sums=() times=()
    session_new "$SESSION"
    session_out '$ sudo -k id\r\n[sudo] password for kali: '
    # Typed at a prompt that shows nothing: only input.raw has it.
    session_in 'hidden-secret-4711\r'
    session_out '\r\nuid=0(root) gid=0(root) groups=0(root)\r\n'
    session_end
    for f in output.raw timing input.raw commands.tsv; do
        sums[$f]=$(sha_of "$SESSION/$f")
        times[$f]=$(stat -c %Y "$SESSION/$f")
    done
    chmod 000 "$SESSION/input.raw"
    run_python "$VIEW" render --version "$VERSION_TEXT" -- "$SESSION"
    [ "$status" -eq 0 ]
    SDIR=$SESSION
    render_stdout
    chmod 600 "$SESSION/input.raw"
    assert_lines '$ sudo -k id' '[sudo] password for kali:' 'uid=0(root) gid=0(root) groups=0(root)'
    # The file holds what --stdout printed; only the time in the header may differ.
    [ "$(tail -n +2 "$TRANSCRIPT")" = "$(tail -n +2 "$SESSION/transcript.txt")" ]
    for f in output.raw timing input.raw commands.tsv; do
        [ "$(sha_of "$SESSION/$f")" = "${sums[$f]}" ]
        [ "$(stat -c %Y "$SESSION/$f")" = "${times[$f]}" ]
    done
    [ "$(find "$SESSION" -mindepth 1 -printf '%f\n' | LC_ALL=C sort | paste -s -d ' ' -)" = \
        'commands.tsv input.raw output.raw timing transcript.txt' ]
    run ! grep -qF hidden-secret-4711 "$SESSION/transcript.txt"
    grep -qF hidden-secret-4711 "$SESSION/input.raw"
}

@test "render refuses a symlinked session folder or log, a FIFO as a log and a missing log" {
    need pyte
    need symlinks
    need command mkfifo
    session_new "$SESSION"
    session_out 'hello\r\n'
    session_end
    ln -s "$SESSION" "$BATS_TEST_TMPDIR/sessions/link"
    run_python "$VIEW" render --version "$VERSION_TEXT" --stdout -- "$BATS_TEST_TMPDIR/sessions/link"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [[ $stderr == 'tlogger: session link: cannot open its folder: '* ]]
    [[ $stderr != *$'\n'* ]]
    # With a trailing slash, the kernel would follow the symlink despite O_NOFOLLOW.
    run_python "$VIEW" render --version "$VERSION_TEXT" --stdout -- "$BATS_TEST_TMPDIR/sessions/link//"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [[ $stderr == 'tlogger: session link: cannot open its folder: '* ]]
    mv "$SESSION/output.raw" "$BATS_TEST_TMPDIR/output.raw"
    ln -s "$BATS_TEST_TMPDIR/output.raw" "$SESSION/output.raw"
    run_python "$VIEW" render --version "$VERSION_TEXT" --stdout -- "$SESSION"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [ "$stderr" = "tlogger: session $ID: cannot open output.raw: Too many levels of symbolic links" ]
    rm "$SESSION/output.raw"
    mkfifo "$SESSION/output.raw"
    run_python "$VIEW" render --version "$VERSION_TEXT" --stdout -- "$SESSION"
    [ "$status" -eq 1 ]
    [ "$stderr" = "tlogger: session $ID: output.raw is not a regular file of yours" ]
    rm "$SESSION/output.raw"
    run_python "$VIEW" render --version "$VERSION_TEXT" -- "$SESSION"
    [ "$status" -eq 1 ]
    [ "$stderr" = "tlogger: session $ID: cannot open output.raw: No such file or directory" ]
    [ ! -e "$SESSION/transcript.txt" ]
    [ ! -e "$SESSION/transcript.txt.part" ]
}

@test "render keeps its memory bounded: more than 4 MiB of short lines under ulimit -v" {
    need pyte
    need proc
    local base bound
    session_new "$SESSION"
    # 540000 lines of 8 bytes: 4320000 bytes, more than 4 MiB.
    add_short_lines 540000
    session_end
    base=$("$PYTHON3" -I -B -c "$PEAK_AFTER_LOAD" "$REPO_ROOT/libexec")
    [[ $base =~ ^[0-9]+$ ]]
    # 16 MiB above what python3 takes once tlogger_view.py and pyte are loaded.
    bound=$(( base + 16384 ))
    # The bound holds a thousand of the lines kept as strings, but not all of them: a renderer
    # that kept the whole history would run out of memory under it.
    # shellcheck disable=SC2016 # The inner bash expands them.
    run --separate-stderr bash -c 'ulimit -v "$1" && exec "$2" -I -B -c "$3" "$4" "$5"' _ \
        "$bound" "$PYTHON3" "$KEEP_LINES" "$REPO_ROOT/libexec" 1000
    [ "$status" -eq 0 ]
    [ -z "$stderr" ]
    # shellcheck disable=SC2016 # The inner bash expands them.
    run --separate-stderr bash -c 'ulimit -v "$1" && exec "$2" -I -B -c "$3" "$4" "$5"' _ \
        "$bound" "$PYTHON3" "$KEEP_LINES" "$REPO_ROOT/libexec" 540000
    [ "$status" -ne 0 ]
    [[ $stderr == *MemoryError* ]]
    # shellcheck disable=SC2016 # The inner bash expands them.
    run --separate-stderr bash -c 'ulimit -v "$1" && exec "$2" -I "$3" render --version "$4" -- "$5"' \
        _ "$bound" "$PYTHON3" "$VIEW" "$VERSION_TEXT" "$SESSION"
    [ "$status" -eq 0 ]
    [ -z "$stderr" ]
    tail -n +2 "$SESSION/transcript.txt" |
        cmp - <(awk 'BEGIN { for (i = 0; i < 540000; i++) printf "%06d\n", i }')
    refute_controls "$SESSION/transcript.txt"
}

@test "SIGTERM, SIGINT, SIGQUIT and SIGHUP stop render, which removes its .part and exits 128+n" {
    need pyte
    local sig pid status want
    session_new "$SESSION"
    add_short_lines 540000
    session_end
    for sig in TERM INT QUIT HUP; do
        "$PYTHON3" -I "$VIEW" render --version "$VERSION_TEXT" -- "$SESSION" \
            < /dev/null > /dev/null 2> "$ERRORS" 3>&- &
        pid=$!
        wait_for "$SESSION/transcript.txt.part" || { cat "$ERRORS" >&2; false; }
        # By now render is well inside the log, which takes it seconds.
        sleep 0.2
        kill -s "$sig" "$pid"
        status=0
        wait "$pid" || status=$?
        case $sig in
            INT) want=130 ;;
            QUIT) want=131 ;;
            HUP) want=129 ;;
            *) want=143 ;;
        esac
        [ "$status" -eq "$want" ]
        [ ! -s "$ERRORS" ]
        [ ! -e "$SESSION/transcript.txt.part" ]
        [ ! -e "$SESSION/transcript.txt" ]
    done
}

@test "a signal as a failed render cleans up does not leave its .part" {
    need pyte
    local code
    session_new "$SESSION"
    session_out 'text\r\n'
    session_end
    code='import signal, sys
sys.path.insert(0, sys.argv[1])
import tlogger_view as v
ignore = v._ignore_signals
def fail(*args):
    raise OSError(28, "No space left on device")
def late():
    signal.raise_signal(signal.SIGTERM)
    ignore()
v._transcribe, v._ignore_signals = fail, late
sys.exit(v.main(["render", "--version", sys.argv[2], "--", sys.argv[3]]))'
    run --separate-stderr "$PYTHON3" -I -B -c "$code" "$(dirname "$VIEW")" "$VERSION_TEXT" "$SESSION"
    [ "$status" -eq 1 ]
    [ "$stderr" = 'tlogger: render failed: No space left on device' ]
    [ ! -e "$SESSION/transcript.txt.part" ]
}

@test "a SIGHUP that was ignored when render started, as under nohup, stays ignored" {
    need pyte
    local pid status=0
    session_new "$SESSION"
    add_short_lines 54000
    session_end
    (
        trap '' HUP
        exec "$PYTHON3" -I "$VIEW" render --version "$VERSION_TEXT" -- "$SESSION"
    ) < /dev/null > /dev/null 2> "$ERRORS" 3>&- &
    pid=$!
    wait_for "$SESSION/transcript.txt.part" || { cat "$ERRORS" >&2; false; }
    kill -s HUP "$pid"
    wait "$pid" || status=$?
    [ "$status" -eq 0 ]
    [ ! -s "$ERRORS" ]
    [ "$(tail -n 1 "$SESSION/transcript.txt")" = 053999 ]
}

@test "a disk that fills up while render writes keeps the old transcript and leaves no .part" {
    need pyte
    session_new "$SESSION"
    add_short_lines 54000
    session_end
    printf 'old\n' > "$SESSION/transcript.txt"
    # A file of at most 4 KiB; Python ignores SIGXFSZ, so the write fails.
    # shellcheck disable=SC2016 # The inner bash expands them.
    run --separate-stderr bash -c 'ulimit -f 4 && exec "$1" -I "$2" render --version "$3" -- "$4"' _ \
        "$PYTHON3" "$VIEW" "$VERSION_TEXT" "$SESSION"
    [ "$status" -eq 1 ]
    [ "$stderr" = 'tlogger: render failed: File too large' ]
    [ "$(cat "$SESSION/transcript.txt")" = old ]
    [ ! -e "$SESSION/transcript.txt.part" ]
}

@test "probe answers ok, and with --pyte no-pyte when pyte does not import" {
    run_python "$VIEW" probe
    [ "$status" -eq 0 ]
    [ "$output" = ok ]
    [ -z "$stderr" ]
    run_python "$VIEW" probe --pyte
    [ "$status" -eq 0 ]
    [[ $output == ok || $output == no-pyte ]]
    run_python -c "$BLOCK_PYTE" "$VIEW" probe --pyte
    [ "$status" -eq 0 ]
    [ "$output" = no-pyte ]
    [ -z "$stderr" ]
    run_python -c "$BLOCK_PYTE" "$VIEW" render --version "$VERSION_TEXT" -- "$SESSION"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [ "$stderr" = 'tlogger: rendering needs python3-pyte (apt install python3-pyte)' ]
}

@test "usage errors exit 2 with a message and the usage, and no traceback" {
    run_python "$VIEW"
    assert_usage_error 'tlogger: no command given'
    run_python "$VIEW" nope
    assert_usage_error 'tlogger: unknown command: nope'
    run_python "$VIEW" filter extra
    assert_usage_error 'tlogger: filter takes no arguments'
    run_python "$VIEW" replay-timing extra
    assert_usage_error 'tlogger: replay-timing takes no arguments'
    run_python "$VIEW" probe --other
    assert_usage_error 'tlogger: probe takes --pyte at most'
    run_python "$VIEW" probe --pyte --pyte
    assert_usage_error 'tlogger: probe takes --pyte at most'
    run_python "$VIEW" render "$SESSION"
    assert_usage_error 'tlogger: render needs --version and a version such as 0.1.0'
    run_python "$VIEW" render --version
    assert_usage_error 'tlogger: --version needs a value'
    run_python "$VIEW" render --version 0.1 "$SESSION"
    assert_usage_error 'tlogger: render needs --version and a version such as 0.1.0'
    run_python "$VIEW" render --version 0.1.0
    assert_usage_error 'tlogger: render takes one session folder'
    run_python "$VIEW" render --version 0.1.0 "$SESSION" "$SESSION"
    assert_usage_error 'tlogger: render takes one session folder'
    run_python "$VIEW" render --version 0.1.0 --bogus "$SESSION"
    assert_usage_error 'tlogger: unknown option for render: --bogus'
    # After --, a name that starts with - is a folder: an error of its own, not a usage error.
    run_python "$VIEW" render --version 0.1.0 -- --stdout
    [ "$status" -eq 1 ]
    [[ $stderr != *Traceback* ]]
}

@test "replay-timing keeps the I, O and S lines as they are and drops the H lines and malformed ones" {
    local long
    printf -v long 'A%.0s' {1..5000}
    # Line 2 has the comma that script writes for H lines under a locale such as de_DE, which
    # scriptreplay cannot read; line 7 is longer than 4096 bytes; the last one has no newline.
    printf '%s\n' 'H 0.000000 START_TIME 2026-11-12 10:00:00+00:00' 'H 0,000000 COLUMNS 80' \
        'O 0.010000 5' 'I 1.500000 3' garbage 'S 0.250000 SIGWINCH ROWS=30 COLS=100' "$long" \
        'S 0.000001 SIGTERM ' 'O 12.000001 7' 'H 0.000000 DURATION 13.510002' \
        > "$BATS_TEST_TMPDIR/timing"
    printf 'O 0.1' >> "$BATS_TEST_TMPDIR/timing"
    run --separate-stderr "$PYTHON3" -I "$VIEW" replay-timing < "$BATS_TEST_TMPDIR/timing"
    stderr=${stderr//$'\r'/}
    [ "$status" -eq 0 ]
    [ "$output" = "$(printf '%s\n' 'O 0.010000 5' 'I 1.500000 3' \
        'S 0.250000 SIGWINCH ROWS=30 COLS=100' 'S 0.000001 SIGTERM ' 'O 12.000001 7')" ]
    [ "$stderr" = "$(printf 'tlogger: warning: timing line %s is malformed; skipped\n' 5 7 11)" ]
}

@test "replay-timing drops O, I and S lines with more than 6 fraction digits, which scriptreplay rejects" {
    printf '%s\n' 'O 0.1234567 5' 'I 0.12345678 3' 'S 0.123456789 SIGTERM ' 'O 0.123456 7' \
        'I 0.1 1' 'S 0.000001 SIGWINCH ROWS=30 COLS=100' 'O 1.0000000 2' > "$BATS_TEST_TMPDIR/timing"
    run --separate-stderr "$PYTHON3" -I "$VIEW" replay-timing < "$BATS_TEST_TMPDIR/timing"
    stderr=${stderr//$'\r'/}
    [ "$status" -eq 0 ]
    [ "$output" = "$(printf '%s\n' 'O 0.123456 7' 'I 0.1 1' 'S 0.000001 SIGWINCH ROWS=30 COLS=100')" ]
    [ "$stderr" = "$(printf 'tlogger: warning: timing line %s is malformed; skipped\n' 1 2 3 7)" ]
}

@test "more than 100 malformed timing lines get 100 warnings and one line for the rest" {
    local i
    {
        printf 'H 0.000000 COLUMNS 80\n'
        for (( i = 1; i <= 150; i++ )); do
            printf 'bad line %s\n' "$i"
        done
        printf 'O 0.010000 2\n'
    } > "$BATS_TEST_TMPDIR/timing"
    run --separate-stderr "$PYTHON3" -I "$VIEW" replay-timing < "$BATS_TEST_TMPDIR/timing"
    stderr=${stderr//$'\r'/}
    [ "$status" -eq 0 ]
    [ "$output" = 'O 0.010000 2' ]
    [ "$stderr" = "$(printf 'tlogger: warning: timing line %s is malformed; skipped\n' {2..101}
        printf 'tlogger: warning: 50 more malformed timing lines skipped\n')" ]
}
