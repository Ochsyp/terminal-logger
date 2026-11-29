#!/usr/bin/env bats
# Runs tlogger show and replay in a real pseudo-terminal, as a person does, on made-up sessions:
# the pager and its secure mode, the replay keys, Ctrl+C and the terminal they leave behind.
# Gaps are whole seconds with seconds of margin, and every wait has a hard deadline.

bats_require_minimum_version 1.5.0

load helpers

# Run before each test by bats.
# Gives the test its own HOME with an empty log folder, the e2e fixture rc and the tools below.
setup() {
    isolate_home
    isolate_tlogger
    need zsh
    need zpty
    need scriptreplay
    need modes
    # bin/tlogger runs /usr/bin/python3, so that is the python3 that must have pyte here.
    # shellcheck disable=SC2034 # need reads it.
    PYTHON3=/usr/bin/python3
    need pyte
    export ID=20261112T100000Z-a1B2c3 TLOGGER FILTER_RESTORE
    LOGS="$HOME/.local/state/tlogger/sessions"
    # shellcheck disable=SC2034 # drive reads it.
    SCREEN="$BATS_TEST_TMPDIR/screen"
    # shellcheck disable=SC2034 # The helpers of this file's drivers.
    DRIVE_PRELUDE="$REPO_ROOT/tests/helpers/view-tty.zsh"
    mkdir -p "$LOGS" "$HOME/bin"
    cp "$REPO_ROOT/tests/fixtures/e2e-zshrc" "$HOME/.zshrc"
    make_tools
}

# Write two tools to ~/bin. jj records that it ran; the tests name it wherever a pager that is not
# secure would run a command, and as pager keys its name only scrolls. tty-replay runs tlogger
# replay and saves, inside the job, the terminal settings and O_NONBLOCK as replay left them: zsh
# clears that flag before it reads its next line. Its trap is not an ignore, because bash cannot
# trap a signal that was ignored when it started. no-tstp-replay starts a replay with SIGTSTP
# ignored, and no-ttou-replay one with SIGTTOU ignored. The Ctrl+Z tests start bash directly,
# since a wrapper would stop at once on Ctrl+Z.
# slow-flush-python stands in for python3 and holds the key flush at the end of a replay open
# for 3 seconds, so that a second Ctrl+C lands inside cleanup.
make_tools() {
    cat > "$HOME/bin/jj" << 'EOF'
#!/bin/sh
: > "$HOME/tool-ran"
EOF
    cat > "$HOME/bin/tty-replay" << 'EOF'
#!/bin/sh
trap : INT
bash "$TLOGGER" replay "$@"
code=$?
stty -g > "$HOME/tty-after"
/usr/bin/python3 -I -c 'import fcntl, os; print(fcntl.fcntl(0, fcntl.F_GETFL) & os.O_NONBLOCK)' \
    > "$HOME/nonblock-after"
exit "$code"
EOF
    cat > "$HOME/bin/no-tstp-replay" << 'EOF'
#!/bin/sh
trap '' TSTP
exec bash "$TLOGGER" replay "$@"
EOF
    cat > "$HOME/bin/no-ttou-replay" << 'EOF'
#!/bin/sh
trap '' TTOU
exec bash "$TLOGGER" replay "$@"
EOF
    cat > "$HOME/bin/slow-flush-python" << 'EOF'
#!/bin/sh
case "$*" in
*tcflush*) : > "$HOME/flush-started"; sleep 3 ;;
esac
exec /usr/bin/python3 "$@"
EOF
    chmod 755 "$HOME/bin/jj" "$HOME/bin/tty-replay" "$HOME/bin/no-tstp-replay" \
        "$HOME/bin/no-ttou-replay" "$HOME/bin/slow-flush-python"
}

# Create the session ID with 200 numbered lines, more than one screen of the pager holds.
page_session() {
    local text='' line i
    session_new "$LOGS/$ID"
    for (( i = 1; i <= 200; i++ )); do
        printf -v line 'page-line-%03d\\r\\n' "$i"
        text+=$line
    done
    session_out "$text"
    session_end
}

# Create the session ID from pairs of DELAY and TEXT: each TEXT is one line of output that comes
# DELAY seconds after the one before.
timed_session() {
    local chunk="$BATS_TEST_TMPDIR/session-chunk"
    session_new "$LOGS/$ID"
    while (( $# )); do
        printf '%s\r\n' "$2" > "$chunk"
        cat "$chunk" >> "$SDIR/output.raw"
        printf 'O %s %s\n' "$1" "$(( $(wc -c < "$chunk") ))" >> "$SDIR/timing"
        shift 2
    done
    session_end
}

# Set and export NOLESS, a folder of links to everything on PATH except less.
path_without_less() {
    local dir
    local -a dirs
    export NOLESS="$BATS_TEST_TMPDIR/noless"
    mkdir -p "$NOLESS"
    IFS=: read -r -a dirs <<< "$PATH"
    for dir in "${dirs[@]}"; do
        if [[ -d $dir ]]; then
            # ln keeps the first of two tools with one name and complains about the second.
            find "$dir/" -maxdepth 1 ! -type d ! -name less -exec ln -s -t "$NOLESS" {} + \
                2> /dev/null || true
        fi
    done
}

@test "show opens the pager on the first page, and q returns to a working shell with status 0" {
    need command less
    page_session
    drive << 'EOF'
term_shell
show_begin
pty_expect '# DERIVED transcript'
pty_expect page-line-001
pty_expect page-line-015
pty_absent page-line-100 1
show_quit
shell_works
pty_close
EOF
}

@test "show pages a session in a folder that cannot be written in, also after Ctrl+C in the pager" {
    need command less
    if (( EUID == 0 )); then
        skip "it needs a user other than root"
    fi
    page_session
    chmod 500 "$SDIR"
    # The stand-in fails as render starts, after some output.
    # shellcheck disable=SC2016 # sh expands these, not bash.
    printf '%s\n' '#!/bin/sh' 'case " $* " in' '*" probe "*) echo ok ;;' \
        '*) echo half-a-transcript; echo "tlogger: render failed: x" >&2; exit 5 ;;' 'esac' \
        > "$HOME/bin/failing-python"
    chmod 755 "$HOME/bin/failing-python"
    drive << 'EOF'
term_shell
show_begin
pty_expect '# DERIVED transcript'
pty_expect page-line-001
pty_type $'\x03'
pty_type G
pty_expect page-line-200
pty_type q
pty_end $SHOW_FRAME
# bash notes the Ctrl+C once less has ended, as it does for a transcript that is kept.
(( PTY_STATUS == 130 )) || pty_fail "show returned $PTY_STATUS after Ctrl+C and q"
show_begin
pty_expect page-line-001
show_quit
pty_run "TLOGGER_PYTHON=$HOME/bin/failing-python bash \"\$TLOGGER\" show $ID"
(( PTY_STATUS == 5 )) || pty_fail "show returned $PTY_STATUS for a render that failed"
pty_out_has 'tlogger: render failed: x' || pty_fail 'the message is missing'
pty_out_has half-a-transcript && pty_fail 'a part of a transcript was shown'
shell_works
pty_close
EOF
    chmod 700 "$SDIR"
    [ ! -e "$SDIR/transcript.txt" ]
}

@test "the pager's shell, pipe, editor and log-file keys run nothing" {
    need command less
    page_session
    # The first three would run jj in a pager that is not secure. less never saves a regular file,
    # so the log-file key -O is checked by the message that only secure mode prints.
    drive << 'EOF'
term_shell "SHELL=$HOME/bin/jj" "VISUAL=$HOME/bin/jj" "EDITOR=$HOME/bin/jj"
pty_run 'cd ~'
show_begin
pty_expect page-line-015
for keys in $'!jj\n' $'|.jj\n' $'v\n' $'-Ojj\n'; do
    pty_type $keys
    pty_expect 'not available'
done
show_quit
shell_works
[[ ! -e $HOME/tool-ran ]] || pty_fail 'a pager key ran a command'
pty_close
EOF
}

@test "LESSSECURE_ALLOW cannot turn the pager's shell key back on" {
    need command less
    page_session
    drive << 'EOF'
term_shell "SHELL=$HOME/bin/jj" 'LESSSECURE_ALLOW=shell'
show_begin
pty_expect page-line-015
pty_type $'!jj\n'
pty_expect 'not available'
show_quit
[[ ! -e $HOME/tool-ran ]] || pty_fail 'the shell key ran a command'
pty_close
EOF
}

@test "LESS_IS_MORE with MORE cannot pass options to the pager" {
    need command less
    page_session
    # LESS_IS_MORE makes less read its options from MORE, and +G would open it on the last page.
    drive << 'EOF'
term_shell 'LESS_IS_MORE=1' 'MORE=+G'
show_begin
pty_expect page-line-001
pty_absent page-line-200 1
show_quit
pty_close
EOF
}

@test "a hostile LESS, LESSOPEN or LESSCLOSE has no effect on show" {
    need command less
    page_session
    # LESS=+G would open the pager on the last page, and the other two would run jj.
    drive << 'EOF'
term_shell 'LESS=+G' "LESSOPEN=|$HOME/bin/jj %s" "LESSCLOSE=$HOME/bin/jj %s %s"
show_begin
pty_expect page-line-001
pty_absent page-line-200 1
show_quit
shell_works
[[ ! -e $HOME/tool-ran ]] || pty_fail 'LESSOPEN or LESSCLOSE ran a command'
pty_close
EOF
}

@test "without less, show prints the whole transcript to the terminal" {
    need symlinks
    page_session
    path_without_less
    drive << 'EOF'
term_shell "PATH=$HOME/bin:$NOLESS"
pty_run 'command -v less'
(( PTY_STATUS != 0 )) || pty_fail "less is still on PATH: $PTY_OUT"
pty_run "bash \"\$TLOGGER\" show $ID"
(( PTY_STATUS == 0 )) || pty_fail "show returned $PTY_STATUS"
[[ $PTY_OUT == '# DERIVED transcript'* ]] || pty_fail "the output starts ${(V)PTY_OUT[1,80]}"
pty_out_has page-line-001 || pty_fail 'the first line is missing'
pty_out_has page-line-200 || pty_fail 'the last line is missing'
[[ $PTY_OUT != *$'\e'* ]] || pty_fail 'a plain print holds an escape sequence'
shell_works
pty_close
EOF
}

@test "replay shows its keys, plays the session and leaves the terminal as it was" {
    local f
    local -A sums=()
    timed_session 0.100000 replay-one 1.000000 replay-two
    for f in output.raw input.raw timing commands.tsv; do
        sums[$f]=$(sha_of "$SDIR/$f")
    done
    drive << 'EOF'
term_shell
pty_stty
saved=$REPLY
pty_run "tty-replay $ID"
(( PTY_STATUS == 0 )) || pty_fail "replay returned $PTY_STATUS"
pty_out_has "tlogger: replaying session $ID: Space pauses, Up and Down change the speed, Ctrl+C stops" ||
    pty_fail "no key help in ${(V)PTY_OUT}"
[[ $PTY_OUT == *replay-one*replay-two*"$FILTER_RESTORE"* ]] ||
    pty_fail "not the session, then the restore sequence: ${(V)PTY_OUT}"
tty_is $saved
shell_works
pty_close
EOF
    for f in output.raw input.raw timing commands.tsv; do
        [ "$(sha_of "$SDIR/$f")" = "${sums[$f]}" ]
    done
    refute_temp_left
}

@test "Space pauses a replay and a second Space continues it" {
    timed_session 0.100000 pause-one 5.000000 pause-two 1.000000 pause-three
    # Paused for longer than the 5-second gap, so the second line can only come after the key.
    drive << 'EOF'
term_shell
pty_begin "tty-replay $ID"
n=$REPLY
pty_expect pause-one
pty_type ' '
pty_absent pause-two 7
pty_type ' '
pty_expect pause-two
pty_expect pause-three
pty_end $n
(( PTY_STATUS == 0 )) || pty_fail "replay returned $PTY_STATUS"
pty_close
EOF
}

@test "the Up key makes a replay faster" {
    timed_session 0.100000 up-one 6.000000 up-two 30.000000 up-three
    # scriptreplay takes one key per 100 ms and applies the pace to the next gap. 24 presses make
    # it about 9.8 times as fast, so the 30-second gap ends well inside the 20-second deadline.
    drive << 'EOF'
term_shell
pty_begin "tty-replay $ID"
n=$REPLY
pty_expect up-one
keys=
repeat 24 keys+=$'\e[A'
pty_type $keys
pty_expect up-two
pty_expect up-three 20
pty_end $n
(( PTY_STATUS == 0 )) || pty_fail "replay returned $PTY_STATUS"
pty_close
EOF
}

@test "the Down key makes a replay slower" {
    timed_session 0.100000 down-one 5.000000 down-two 3.000000 down-three
    # 12 presses make it about 0.28 times as fast, so the 3-second gap lasts 10 seconds.
    drive << 'EOF'
term_shell
pty_begin "tty-replay $ID"
n=$REPLY
pty_expect down-one
keys=
repeat 12 keys+=$'\e[B'
pty_type $keys
pty_expect down-two
pty_absent down-three 5
pty_expect down-three
pty_end $n
(( PTY_STATUS == 0 )) || pty_fail "replay returned $PTY_STATUS"
pty_close
EOF
}

@test "Ctrl+C stops a replay with status 130, restores the terminal and the shell still works" {
    timed_session 0.100000 ctrl-one 30.000000 ctrl-two
    drive << 'EOF'
term_shell
pty_stty
saved=$REPLY
pty_begin "tty-replay $ID"
n=$REPLY
pty_expect ctrl-one
pty_type $'\x03'
pty_end $n
(( PTY_STATUS == 130 )) || pty_fail "replay returned $PTY_STATUS"
[[ $PTY_OUT == *ctrl-one*"$FILTER_RESTORE"* ]] || pty_fail "no restore in ${(V)PTY_OUT}"
[[ $PTY_OUT != *ctrl-two* ]] || pty_fail 'the replay went on after Ctrl+C'
tty_is $saved
shell_works
pty_close
EOF
    refute_temp_left
}

@test "a second Ctrl+C while a replay cleans up does not cut the cleanup short" {
    timed_session 0.100000 twice-one 30.000000 twice-two
    drive << 'EOF'
term_shell "TLOGGER_PYTHON=$HOME/bin/slow-flush-python"
pty_stty
saved=$REPLY
pty_begin "tty-replay $ID"
n=$REPLY
pty_expect twice-one
pty_type $'\x03'
pty_wait_file $HOME/flush-started
pty_type $'\x03'
pty_end $n
(( PTY_STATUS == 130 )) || pty_fail "replay returned $PTY_STATUS"
tty_is $saved
shell_works
pty_close
EOF
    refute_temp_left
}

@test "keys typed during a replay do not reach the shell afterwards" {
    timed_session 0.100000 spill-one 3.000000 spill-two
    drive << 'EOF'
term_shell
pty_begin "tty-replay $ID"
n=$REPLY
pty_expect spill-one
pty_type $'jj\n'
pty_end $n
(( PTY_STATUS == 0 )) || pty_fail "replay returned $PTY_STATUS"
shell_works
[[ ! -e $HOME/tool-ran ]] || pty_fail 'a key typed during the replay ran in the shell'
pty_close
EOF
}

@test "keys still queued when a replay ends do not reach the shell" {
    timed_session 0.100000 late-one 3.000000 late-two
    # scriptreplay reads the terminal only when its key buffer is empty and takes one key per
    # 100 ms. The 60 keys last past the end of the replay, so the line typed after them stays
    # queued.
    drive << 'EOF'
term_shell
pty_begin "tty-replay $ID"
n=$REPLY
pty_expect late-one
keys=
repeat 60 keys+=x
pty_type $keys
pty_pause 50
pty_type $'jj\n'
pty_end $n
(( PTY_STATUS == 0 )) || pty_fail "replay returned $PTY_STATUS"
shell_works
[[ ! -e $HOME/tool-ran ]] || pty_fail 'a key queued at the end of the replay ran in the shell'
pty_close
EOF
}

@test "hostile sequences in a session do not reach the live terminal" {
    session_new "$LOGS/$ID"
    # A title, a clipboard write, three requests for an answer, mouse reporting, DCS, APC and PM.
    session_out 'safe-one\r\n\e]0;evil-title\a\e]52;c;ZXZpbA==\a\e[6n\e[c\e[21t\e[?1000h\eP1\x24qm\e\\\e_evil-apc\e\\\e^evil-pm\e\\\e[31mred-text\e[0m\r\nsafe-two\r\n'
    session_end
    drive << 'EOF'
term_shell
pty_run "tty-replay $ID"
(( PTY_STATUS == 0 )) || pty_fail "replay returned $PTY_STATUS"
[[ $PTY_OUT == *safe-one*$'\e[31mred-text'*safe-two* ]] ||
    pty_fail "the harmless output is missing: ${(V)PTY_OUT}"
for bad in $'\e]' $'\e[6n' $'\e[c' $'\e[21t' $'\e[?1000h' $'\eP' $'\e_' $'\e^' \
    evil-title ZXZpbA evil-apc evil-pm; do
    [[ $PTY_OUT != *"$bad"* ]] || pty_fail "the terminal got ${(V)bad}"
done
shell_works
pty_close
EOF
}

@test "replay leaves the shell's terminal file blocking" {
    timed_session 0.100000 block-one
    # scriptreplay sets O_NONBLOCK on its stdin and keeps it there when its stdout is a pipe.
    drive << 'EOF'
term_shell
pty_run "tty-replay $ID"
(( PTY_STATUS == 0 )) || pty_fail "replay returned $PTY_STATUS"
[[ $(<$HOME/nonblock-after) == 0 ]] ||
    pty_fail "O_NONBLOCK is set on the shell's terminal: $(<$HOME/nonblock-after)"
pty_close
EOF
}

# Create the session ID for the Ctrl+Z tests: a first line, then a 5-second gap that leaves time
# to suspend it, and two more lines.
suspend_session() {
    timed_session 0.100000 sus-one 5.000000 sus-two 1.000000 sus-three
}

@test "Ctrl+Z restores the terminal before the shell's prompt and gives back the shell's settings" {
    suspend_session
    drive << 'EOF'
term_shell
pty_stty
saved=$REPLY
start_replay
pty_expect sus-one
press_ctrl_z
pty_stty
[[ $REPLY == "$saved" ]] || pty_fail "the settings at the prompt are $REPLY, not $saved"
pty_close
EOF
}

@test "the shell runs commands while a replay is suspended, and the replay waits" {
    suspend_session
    drive << 'EOF'
term_shell
start_replay
pty_expect sus-one
press_ctrl_z
pty_run 'print -r -- during-$((6*7))'
pty_out_is during-42 || pty_fail "the shell printed ${(V)PTY_OUT}"
pty_absent sus-two 7
pty_close
EOF
}

@test "fg finishes a suspended replay with all its output and restores the terminal again" {
    local f
    local -A sums=()
    suspend_session
    for f in output.raw input.raw timing commands.tsv; do
        sums[$f]=$(sha_of "$SDIR/$f")
    done
    drive << 'EOF'
term_shell
pty_stty
saved=$REPLY
start_replay
pty_expect sus-one
press_ctrl_z
type_fg
pty_expect sus-two
pty_expect sus-three
pty_expect "$FILTER_RESTORE"
pty_expect '<fg:0>'
pty_stty
[[ $REPLY == "$saved" ]] || pty_fail "the settings after the replay are $REPLY, not $saved"
shell_works
pty_close
EOF
    for f in output.raw input.raw timing commands.tsv; do
        [ "$(sha_of "$SDIR/$f")" = "${sums[$f]}" ]
    done
    refute_temp_left
}

@test "the replay keys still work after fg" {
    suspend_session
    # Space reaches scriptreplay at once only if fg has put the replay's terminal mode back.
    drive << 'EOF'
term_shell
start_replay
pty_expect sus-one
press_ctrl_z
type_fg
pty_pause 50
pty_type ' '
pty_absent sus-two 7
pty_type ' '
pty_expect sus-two
pty_expect sus-three
pty_expect '<fg:0>'
pty_close
EOF
}

@test "a replay can be suspended twice" {
    suspend_session
    drive << 'EOF'
term_shell
start_replay
pty_expect sus-one
press_ctrl_z
type_fg
pty_pause 50
press_ctrl_z
type_fg
pty_expect sus-two
pty_expect sus-three
pty_expect '<fg:0>'
shell_works
pty_close
EOF
}

@test "Ctrl+C after fg stops the replay with status 130 and restores the terminal" {
    timed_session 0.100000 sus-one 30.000000 sus-two
    drive << 'EOF'
term_shell
pty_stty
saved=$REPLY
start_replay
pty_expect sus-one
press_ctrl_z
type_fg
pty_pause 50
pty_type $'\x03'
pty_expect "$FILTER_RESTORE"
pty_expect '<fg:130>'
[[ $PTY_LOG != *sus-two* ]] || pty_fail 'the replay went on after Ctrl+C'
pty_stty
[[ $REPLY == "$saved" ]] || pty_fail "the settings after Ctrl+C are $REPLY, not $saved"
shell_works
pty_close
EOF
    refute_temp_left
}

@test "bg leaves the terminal to the shell, and the replay waits until fg" {
    suspend_session
    drive << 'EOF'
term_shell
pty_stty
saved=$REPLY
start_replay
pty_expect sus-one
press_ctrl_z
pty_send bg
pty_absent sus-two 7
pty_run jobs
pty_out_has suspended || pty_fail "the job is not suspended: ${(V)PTY_OUT}"
pty_stty
[[ $REPLY == "$saved" ]] || pty_fail "the settings after bg are $REPLY, not $saved"
shell_works
type_fg
pty_expect sus-two
pty_expect sus-three
pty_expect '<fg:0>'
pty_close
EOF
}

@test "one fg resumes a replay that bg woke and SIGTTIN stopped before it could stop itself" {
    suspend_session
    # A scriptreplay that prints the session's lines and never reads the terminal, so that no
    # background read stops the job by chance; TLOGGER_TEST_TTIN_AFTER_WAKE makes the filter
    # stop the job with SIGTTIN, as such a read would, at the point where it acts after bg woke
    # it. A filter that decided there to stop again stops the job after fg too.
    cat > "$HOME/bin/plain-replay" << 'STAND_IN'
#!/bin/sh
printf 'sus-one\r\n'
sleep 5
printf 'sus-two\r\n'
sleep 1
printf 'sus-three\r\n'
STAND_IN
    chmod 755 "$HOME/bin/plain-replay"
    drive << 'EOF'
term_shell "TLOGGER_SCRIPTREPLAY=$HOME/bin/plain-replay" TLOGGER_TEST_TTIN_AFTER_WAKE=1
start_replay
pty_expect sus-one
press_ctrl_z
pty_send bg
pty_expect 'suspended (tty input)'
type_fg
pty_expect sus-two
pty_expect sus-three
pty_expect '<fg:0>'
shell_works
pty_close
EOF
}

@test "a replay with no job-control shell above it ignores Ctrl+Z and never hangs" {
    suspend_session
    # exec replaces the shell, so that no process in this session could resume a stopped group.
    drive << 'EOF'
term_shell
pty_send "exec bash \"\$TLOGGER\" replay $ID"
pty_expect sus-one
pty_type $'\x1a'
pty_expect sus-two
pty_expect sus-three
pty_expect "$FILTER_RESTORE"
pty_wait_gone $PTY_PID
pty_close
EOF
}

@test "a replay started with SIGTSTP ignored keeps ignoring Ctrl+Z" {
    suspend_session
    drive << 'EOF'
term_shell
pty_begin "no-tstp-replay $ID"
n=$REPLY
pty_expect sus-one
pty_type $'\x1a'
pty_expect sus-two
pty_expect sus-three
pty_end $n
(( PTY_STATUS == 0 )) || pty_fail "replay returned $PTY_STATUS"
shell_works
pty_close
EOF
}

@test "a replay started with SIGTTOU ignored ignores Ctrl+Z, so that it can never hang" {
    suspend_session
    # With SIGTTOU ignored in the whole job, bg could not stop it again, so the filter takes no
    # Ctrl+Z at all, as with SIGTSTP ignored.
    drive << 'EOF'
term_shell
pty_begin "no-ttou-replay $ID"
n=$REPLY
pty_expect sus-one
pty_type $'\x1a'
pty_expect sus-two
pty_expect sus-three
pty_end $n
(( PTY_STATUS == 0 )) || pty_fail "replay returned $PTY_STATUS"
shell_works
pty_close
EOF
}

@test "after bg the kernel stops the replay at once, and one fg resumes it" {
    suspend_session
    # The scriptreplay of the race test, which never reads the terminal: only the filter's own
    # stop can make the job suspended after bg, and its message says tty output.
    cat > "$HOME/bin/plain-replay" << 'STAND_IN'
#!/bin/sh
printf 'sus-one\r\n'
sleep 5
printf 'sus-two\r\n'
sleep 1
printf 'sus-three\r\n'
STAND_IN
    chmod 755 "$HOME/bin/plain-replay"
    drive << 'EOF'
term_shell "TLOGGER_SCRIPTREPLAY=$HOME/bin/plain-replay"
start_replay
pty_expect sus-one
press_ctrl_z
pty_send bg
pty_expect 'suspended (tty output)'
pty_absent sus-two 7
type_fg
pty_expect sus-two
pty_expect sus-three
pty_expect '<fg:0>'
shell_works
pty_close
EOF
}

@test "Ctrl+Z in a session on the alternate screen goes back to the normal screen" {
    timed_session 0.100000 $'\e[?1049halt-one' 5.000000 alt-two
    # The restore sequence that press_ctrl_z waits for starts by leaving the alternate screen.
    drive << 'EOF'
term_shell
start_replay
pty_expect $'\e[?1049halt-one'
press_ctrl_z
shell_works
pty_close
EOF
}

@test "Ctrl+Z and fg work through the plugin's tlogger function, as a person runs it" {
    need script
    need proc
    need symlinks
    # install creates the state folders itself, with their private modes.
    rmdir "$LOGS" "$HOME/.local/state/tlogger" "$HOME/.local/state" "$HOME/.local"
    run_tlogger install --mode manual --yes
    [ "$status" -eq 0 ]
    suspend_session
    # zsh suspends a command inside a function through other code than a plain command.
    drive << 'EOF'
term_shell
pty_stty
saved=$REPLY
pty_send "tlogger replay $ID"
pty_expect sus-one
press_ctrl_z
pty_stty
[[ $REPLY == "$saved" ]] || pty_fail "the settings at the prompt are $REPLY, not $saved"
pty_absent sus-two 7
type_fg
pty_expect sus-two
pty_expect sus-three
pty_expect "$FILTER_RESTORE"
pty_expect '<fg:0>'
pty_stty
[[ $REPLY == "$saved" ]] || pty_fail "the settings after the replay are $REPLY, not $saved"
shell_works
pty_close
EOF
    refute_temp_left
}

@test "bg through the plugin's tlogger function leaves the replay waiting, and one fg resumes it" {
    need script
    need proc
    need symlinks
    # install creates the state folders itself, with their private modes.
    rmdir "$LOGS" "$HOME/.local/state/tlogger" "$HOME/.local/state" "$HOME/.local"
    run_tlogger install --mode manual --yes
    [ "$status" -eq 0 ]
    suspend_session
    # zsh suspends a command inside a function through other code than a plain command, and
    # resumes it with bg as a job of its own.
    drive << 'EOF'
term_shell
pty_stty
saved=$REPLY
pty_send "tlogger replay $ID"
pty_expect sus-one
press_ctrl_z
pty_send bg
pty_absent sus-two 7
pty_stty
[[ $REPLY == "$saved" ]] || pty_fail "the settings after bg are $REPLY, not $saved"
shell_works
type_fg
pty_expect sus-two
pty_expect sus-three
pty_expect "$FILTER_RESTORE"
pty_expect '<fg:0>'
pty_stty
[[ $REPLY == "$saved" ]] || pty_fail "the settings after the replay are $REPLY, not $saved"
shell_works
pty_close
EOF
    refute_temp_left
}

# Run the driver that suspends a replay with Ctrl+Z, then sends it the signal SIG with kill %1,
# and fails unless zsh reports the job ended with WORD and none is left, nothing reached the
# terminal before or after that, and the shell's settings and the shell are as before. bash
# traps TERM and HUP and exits 143 or 129, so zsh reports 'exit 143' or 'exit 129'; a bash
# stopped again by its cleanup's stty in the background leaves the job suspended instead.
kill_suspended() {
    suspend_session
    export SIG=$1 WORD=$2
    drive << 'EOF'
term_shell
pty_stty
saved=$REPLY
start_replay
pty_expect sus-one
press_ctrl_z
pty_send "kill -$SIG %1"
pty_expect "$WORD"
# The filter ends before bash, so whatever it wrote comes before zsh's job line.
[[ $PTY_BEFORE != *"$FILTER_RESTORE"* ]] || pty_fail "the filter wrote on the shell's terminal"
[[ $PTY_BEFORE != *suspended* ]] || pty_fail "the job was suspended again: ${(V)PTY_BEFORE}"
pty_absent "$FILTER_RESTORE" 2
pty_run jobs
[[ -z ${PTY_OUT//[[:space:]]/} ]] || pty_fail "a job is left: ${(V)PTY_OUT}"
pty_stty
[[ $REPLY == "$saved" ]] || pty_fail "the settings after kill are $REPLY, not $saved"
shell_works
pty_close
EOF
    refute_temp_left
}

@test "kill on a suspended replay ends it at once, and writes nothing on the shell's terminal" {
    kill_suspended TERM 'exit 143'
}

@test "kill -HUP on a suspended replay ends it at once, and writes nothing on the terminal" {
    kill_suspended HUP 'exit 129'
}
