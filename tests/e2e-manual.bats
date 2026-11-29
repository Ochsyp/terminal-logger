#!/usr/bin/env bats
# End-to-end tests of tlogger start and stop: the plugin, installed from the work tree into the
# test's HOME on the e2e fixture rc, or on the rc built from /etc/skel/.zshrc, runs in a real zsh
# in a pseudo-terminal that zsh's zpty module drives (tests/helpers/pty.zsh); script records. They
# need Linux, zsh with zpty, script 2.35 or newer, symlinks, POSIX modes and a non-root user.

bats_require_minimum_version 1.5.0

load helpers

# Run before each test by bats.
# Gives the test its own HOME, with tlogger installed in manual mode on top of the e2e fixture rc.
setup() {
    isolate_home
    isolate_tlogger
    need zsh
    need zpty
    need script
    need proc
    need symlinks
    need modes
    SESSIONS="$HOME/.local/state/tlogger/sessions"
    CONFIG="$HOME/.config/tlogger/config"
    SCREEN="$BATS_TEST_TMPDIR/screen"
    cp "$REPO_ROOT/tests/fixtures/e2e-zshrc" "$HOME/.zshrc"
    run_tlogger install --mode manual --yes
    [ "$status" -eq 0 ]
}

# Print the names in the sessions folder but the MANIFEST that sealing writes, one per line,
# sorted. A real folder in it that is not named as a session is an engagement folder: its own
# entries, but its MANIFEST, take its place, each as ENGAGEMENT/NAME, and an empty one prints
# nothing.
session_names() {
    local entry name sub
    local id_re='^[0-9]{8}T[0-9]{6}Z-[A-Za-z0-9]{6}$' skip_re='^(MANIFEST|\.|\.\.)$'
    for entry in "$SESSIONS"/* "$SESSIONS"/.*; do
        name=${entry##*/}
        if [[ $name =~ $skip_re || ! ( -e $entry || -L $entry ) ]]; then
            continue
        fi
        if [[ -d $entry && ! -L $entry && ! $name =~ $id_re ]]; then
            for sub in "$entry"/* "$entry"/.*; do
                if [[ ! ${sub##*/} =~ $skip_re && ( -e $sub || -L $sub ) ]]; then
                    printf '%s/%s\n' "$name" "${sub##*/}"
                fi
            done
        else
            printf '%s\n' "$name"
        fi
    done | LC_ALL=C sort
}

# Set DIR to the only session folder, in the sessions folder or in an engagement folder in it.
# Fails unless there is exactly one, named as tlogger names sessions: the UTC time, then 6 random
# characters.
one_session() {
    local -a names
    mapfile -t names < <(session_names)
    if (( ${#names[@]} != 1 )); then
        printf 'expected one session folder, found %s: %s\n' "${#names[@]}" "${names[*]}" >&2
        return 1
    fi
    [[ ${names[0]##*/} =~ ^[0-9]{8}T[0-9]{6}Z-[A-Za-z0-9]{6}$ ]]
    DIR="$SESSIONS/${names[0]}"
}

# Start the shell, run tlogger start, wait for the recording, type exit, and fail unless tlogger
# start returned 0 after the recording ended.
start_and_exit() {
    drive << 'EOF'
pty_shell
pty_begin 'tlogger start'
start=$REPLY
pty_session
pty_send exit
pty_end $start
(( PTY_STATUS == 0 )) || pty_fail "tlogger start returned $PTY_STATUS after exit"
EOF
}

# Set the config line KEY=VALUE in place of every KEY= line the config has.
config_set() {
    sed -i "/^$1=/d" "$CONFIG"
    printf '%s=%s\n' "$1" "$2" >> "$CONFIG"
}

# Start the shell with the NAME=VALUE arguments in its environment and run tlogger start, which
# must refuse with REASON. Fails unless the refusal leaves what it promises: the red notice, exit
# status 1, a shell that still runs commands and no session folder.
assert_start_refused() {
    local reason=$1
    shift
    E2E_REASON=$reason E2E_ENV="$*" drive << 'EOF'
pty_shell ${=E2E_ENV}
pty_run 'tlogger start'
(( PTY_STATUS == 1 )) || pty_fail "tlogger start returned $PTY_STATUS, not 1"
[[ $PTY_OUT == $'\e[31m'"tlogger: NOT recording this terminal: $E2E_REASON"$'\e[0m\n' ]] ||
    pty_fail "tlogger start printed no red notice that says: $E2E_REASON"
pty_run 'tlogger status'
pty_out_has 'state: NOREC, this terminal is NOT recorded' || pty_fail 'the shell does not work after the refusal'
EOF
    [ -z "$(session_names)" ]
}

@test "tlogger start shows REC, and exit in the main shell writes exited and returns to the outer prompt" {
    drive << 'EOF'
pty_shell
pty_run 'tlogger status'
pty_out_has 'state: NOREC, this terminal is NOT recorded' || pty_fail 'the new shell is not NOREC'
pty_begin 'tlogger start'
start=$REPLY
pty_session
pty_run 'tlogger status'
pty_out_has "state: REC $PTY_ID" || pty_fail 'tlogger status in the recorded shell does not say REC'
pty_out_has "session: $PTY_ID" || pty_fail 'tlogger status in the recorded shell names no session'
pty_run 'print -r -- "TZ=${TZ-unset} HS=${+TLOGGER_HS}${+TLOGGER_HS_TZSET}${+TLOGGER_HS_TZ} SESSION=${TLOGGER_SESSION:t}"'
pty_out_is "TZ=unset HS=000 SESSION=$PTY_ID" || pty_fail "the recorded shell has: $PTY_OUT"
pty_send exit
pty_end $start
(( PTY_STATUS == 0 )) || pty_fail "tlogger start returned $PTY_STATUS after exit"
pty_out_has 'tlogger: recording ended; this terminal is NOT recorded' || pty_fail 'no notice that the recording ended'
pty_run 'tlogger status'
pty_out_has 'state: NOREC, this terminal is NOT recorded' || pty_fail 'the outer shell is not NOREC after exit'
EOF
    local pid start boot tty
    one_session
    [ -f "$DIR/started" ]
    [ -f "$DIR/exited" ]
    [ ! -e "$DIR/stop-requested" ]
    # script writes a header into each log as it starts, so only what was shown and typed in the
    # recorded shell proves that it recorded.
    grep -qF "tlogger: REC ${DIR##*/}" "$DIR/output.raw"
    grep -qF 'tlogger status' "$DIR/input.raw"
    grep -Eq '^I [0-9]+\.[0-9]+ [0-9]+$' "$DIR/timing"
    grep -Eq '^O [0-9]+\.[0-9]+ [0-9]+$' "$DIR/timing"
    read -r pid start boot tty < "$DIR/recorder"
    [[ $pid =~ ^[0-9]+$ && $start =~ ^[0-9]+$ && $tty =~ ^[0-9]+$ ]]
    [ "$boot" = "$(cat /proc/sys/kernel/random/boot_id)" ]
}

@test "an ended session is sealed: 0700, every file 0400, its sums in the MANIFEST, and verify ok" {
    drive << 'EOF'
pty_shell
pty_begin 'tlogger start'
start=$REPLY
pty_session
pty_run 'echo shown-in-the-recording'
pty_out_is shown-in-the-recording || pty_fail "echo printed $PTY_OUT"
pty_send exit
pty_end $start
(( PTY_STATUS == 0 )) || pty_fail "tlogger start returned $PTY_STATUS"
pty_out_has "tlogger: sealed session $PTY_ID; SHA-256 of its SHA256SUMS: " ||
    pty_fail 'no notice that the session was sealed'
pty_run 'tlogger verify'
pty_out_is "$PTY_ID  ok" || pty_fail "tlogger verify printed $PTY_OUT"
EOF
    local sum
    one_session
    [ "$(stat -c %a "$DIR")" = 700 ]
    # output.raw, input.raw, timing, commands.tsv, recorder, started and exited, and the
    # SHA256SUMS and SEAL that sealing adds, each a plain 0400 file.
    [ "$(find "$DIR" -mindepth 1 | wc -l)" -eq 9 ]
    [ -z "$(find "$DIR" -mindepth 1 \( ! -type f -o ! -perm 400 \))" ]
    (cd "$DIR" && sha256sum --quiet -c SHA256SUMS)
    sum=$(sha_of "$DIR/SHA256SUMS")
    [ "$(cat "$SESSIONS/MANIFEST")" = "$sum  ${DIR##*/}/SHA256SUMS" ]
    # A byte changed later shows.
    chmod 600 "$DIR/output.raw"
    printf 'x' >> "$DIR/output.raw"
    chmod 400 "$DIR/output.raw"
    run_tlogger verify "${DIR##*/}"
    [ "$status" -eq 1 ]
    [ "$output" = "${DIR##*/}  changed" ]
    [ "$stderr" = "tlogger: ${DIR##*/}: output.raw changed" ]
    grep -Eq '^H [0-9]+\.[0-9]+ COLUMNS 80$' "$DIR/timing"
    grep -Eq '^H [0-9]+\.[0-9]+ LINES 24$' "$DIR/timing"
    grep -Eq '^I [0-9]+\.[0-9]+ [0-9]+$' "$DIR/timing"
    grep -Eq '^O [0-9]+\.[0-9]+ [0-9]+$' "$DIR/timing"
}

@test "output.raw starts in UTC while the recorded shell keeps the outer TZ" {
    drive << 'EOF'
pty_shell TZ=CET-1
pty_run 'date +%z'
pty_out_is '+0100' || pty_fail "the outer shell does not run in CET-1: $PTY_OUT"
pty_begin 'tlogger start'
start=$REPLY
pty_session
pty_run 'date +%z'
pty_out_is '+0100' || pty_fail "date in the recorded shell gives $PTY_OUT"
pty_run 'print -r -- "$TZ ${(t)TZ}"'
pty_out_is 'CET-1 scalar-export' || pty_fail "TZ in the recorded shell is $PTY_OUT"
pty_send exit
pty_end $start
EOF
    local first
    one_session
    IFS= read -r first < "$DIR/output.raw"
    [[ $first == 'Script started on '* ]]
    [[ $first == *'+00:00 '* ]]
    [[ $(cat "$DIR/started") =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]]
}

@test "a secret typed at read -rs is in input.raw and not in output.raw" {
    drive << 'EOF'
pty_shell
pty_begin 'tlogger start'
start=$REPLY
pty_session
pty_begin 'read -rs "secret?pw$((6*7)): "'
frame=$REPLY
# The prompt comes once read runs; the pause leaves it time to have turned echo off.
pty_expect 'pw42: '
pty_pause 30
pty_send 'e2e-hidden-secret-4711'
pty_end $frame
(( PTY_STATUS == 0 )) || pty_fail "read returned $PTY_STATUS"
pty_run 'print -r -- ${#secret}'
pty_out_is 22 || pty_fail "read got $PTY_OUT characters, not 22"
pty_send exit
pty_end $start
EOF
    one_session
    grep -qF e2e-hidden-secret-4711 "$DIR/input.raw"
    run ! grep -qF e2e-hidden-secret-4711 "$DIR/output.raw"
    run ! grep -qF e2e-hidden-secret-4711 "$SCREEN"
    [ "$(grep -rlF e2e-hidden-secret-4711 "$DIR")" = "$DIR/input.raw" ]
}

@test "text typed into a subshell is in input.raw, and its echo and its output in output.raw" {
    # The line typed into sh; only its echo can put the first word into output.raw.
    # shellcheck disable=SC2016 # sh expands it, not bash.
    local typed=': e2e-typed-in-sh; echo e2e-shown-by-sh-$((6*7))'
    drive << 'EOF'
pty_shell
pty_begin 'tlogger start'
start=$REPLY
pty_session
pty_begin sh
sub=$REPLY
pty_run ': e2e-typed-in-sh; echo e2e-shown-by-sh-$((6*7))'
pty_out_is e2e-shown-by-sh-42 || pty_fail "sh printed $PTY_OUT"
pty_send exit
pty_end $sub
(( PTY_STATUS == 0 )) || pty_fail "sh returned $PTY_STATUS"
pty_send exit
pty_end $start
EOF
    one_session
    grep -qF "$typed" "$DIR/input.raw"
    grep -qF "$typed" "$DIR/output.raw"
    grep -qF e2e-shown-by-sh-42 "$DIR/output.raw"
}

@test "a nested zsh stays REC, refuses start and stop, and starts no second session" {
    drive << 'EOF'
pty_shell
pty_begin 'tlogger start'
start=$REPLY
pty_session
pty_begin zsh
nested=$REPLY
pty_run 'tlogger status'
pty_out_has "state: REC $PTY_ID" || pty_fail 'the nested zsh is not REC'
pty_run 'tlogger start'
(( PTY_STATUS == 1 )) || pty_fail "tlogger start in the nested zsh returned $PTY_STATUS"
pty_out_has "tlogger: NOT recording this terminal: already recorded, in session $PTY_ID" ||
    pty_fail 'tlogger start in the nested zsh did not refuse'
pty_run 'tlogger stop'
(( PTY_STATUS == 1 )) || pty_fail "tlogger stop in the nested zsh returned $PTY_STATUS"
pty_out_has "tlogger: this is a nested shell in session $PTY_ID; type exit to leave it, then run tlogger stop in the main shell" ||
    pty_fail 'tlogger stop in the nested zsh did not refuse'
pty_run '(tlogger stop)'
pty_out_has 'tlogger: tlogger stop does not work in a subshell; run it outside the ( ), in the main shell' ||
    pty_fail 'tlogger stop in a subshell did not refuse'
pty_send exit
pty_end $nested
sessions=($HOME/.local/state/tlogger/sessions/*(N))
(( $#sessions == 1 )) || pty_fail "there are $#sessions session folders, not 1"
[[ ! -e $sessions[1]/exited ]] || pty_fail 'the nested zsh wrote exited'
pty_run 'tlogger status'
pty_out_has "state: REC $PTY_ID" || pty_fail 'the main shell is not REC after the nested zsh'
pty_send exit
pty_end $start
(( PTY_STATUS == 0 )) || pty_fail "tlogger start returned $PTY_STATUS"
EOF
    one_session
}

@test "tlogger stop pauses, and tlogger start then records a new session" {
    drive << 'EOF'
pty_shell
pty_run 'tlogger stop'
(( PTY_STATUS == 1 )) || pty_fail "tlogger stop in a shell that is not recorded returned $PTY_STATUS"
pty_out_has 'tlogger: this terminal is NOT recorded; there is nothing to stop' || pty_fail 'tlogger stop did not refuse'
pty_begin 'tlogger start'
first=$REPLY
pty_session
first_id=$PTY_ID
pty_send 'tlogger stop'
pty_end $first
(( PTY_STATUS == 0 )) || pty_fail "tlogger start returned $PTY_STATUS after tlogger stop"
pty_out_has 'tlogger: recording paused; this terminal is NOT recorded; tlogger start resumes in a new session' ||
    pty_fail 'no notice that the recording paused'
pty_run 'tlogger status'
pty_out_has 'state: NOREC, this terminal is NOT recorded' || pty_fail 'the outer shell is not NOREC after the pause'
pty_out_has 'session: none' || pty_fail 'the outer shell names a session after the pause'
pty_begin 'tlogger start'
second=$REPLY
pty_session
[[ $PTY_ID != $first_id ]] || pty_fail 'the second tlogger start reused the first session'
pty_send 'tlogger stop'
pty_end $second
(( PTY_STATUS == 0 )) || pty_fail "the second tlogger start returned $PTY_STATUS"
EOF
    local name
    [ "$(session_names | wc -l)" -eq 2 ]
    while IFS= read -r name; do
        [ -f "$SESSIONS/$name/started" ]
        [ -f "$SESSIONS/$name/stop-requested" ]
        [ -f "$SESSIONS/$name/exited" ]
    done < <(session_names)
}

@test "after exec zsh the main shell stays the main shell, and tlogger stop pauses there" {
    drive << 'EOF'
pty_shell
pty_begin 'tlogger start'
start=$REPLY
pty_session
pty_send 'exec zsh'
pty_run 'tlogger status'
pty_out_has "state: REC $PTY_ID" || pty_fail 'the shell that exec started is not REC'
pty_run 'print -r -- ${_tlogger_main:t}'
pty_out_is $PTY_ID || pty_fail 'the shell that exec started is not the main shell'
pty_send 'tlogger stop'
pty_end $start
(( PTY_STATUS == 0 )) || pty_fail "tlogger start returned $PTY_STATUS"
pty_out_has 'tlogger: recording paused; this terminal is NOT recorded; tlogger start resumes in a new session' ||
    pty_fail 'no notice that the recording paused'
EOF
    one_session
    [ -f "$DIR/stop-requested" ]
    [ -f "$DIR/exited" ]
    # The shell that exec started joined without a handshake of its own.
    run ! grep -qF 'handshake failed' "$SCREEN"
}

@test "tlogger stop refuses while the recorded shell has a job" {
    drive << 'EOF'
pty_shell
pty_begin 'tlogger start'
start=$REPLY
pty_session
pty_run 'sleep 60 & true'
pty_run 'tlogger stop'
(( PTY_STATUS == 1 )) || pty_fail "tlogger stop with a job returned $PTY_STATUS"
pty_out_has 'tlogger: this shell has 1 job(s); end or disown them, then run tlogger stop again' ||
    pty_fail 'tlogger stop did not refuse the job'
pty_run 'kill %1; wait'
pty_send 'tlogger stop'
pty_end $start
(( PTY_STATUS == 0 )) || pty_fail "tlogger start returned $PTY_STATUS"
EOF
    one_session
    [ -f "$DIR/stop-requested" ]
}

@test "a missing recorder leaves a usable shell, a red notice and no session folder" {
    printf 'recorder=/nonexistent\n' >> "$CONFIG"
    assert_start_refused 'the recorder /nonexistent is missing or not executable'
}

@test "an unwritable log folder leaves a usable shell, a red notice and no session folder" {
    chmod 500 "$SESSIONS"
    assert_start_refused 'the log folder ~/.local/state/tlogger/sessions is not writable'
    chmod 700 "$SESSIONS"
}

@test "a log folder that others may write in leaves a usable shell, a red notice and no session folder" {
    # Without the sticky bit, another user could rename a session folder and leave a symlink.
    chmod 777 "$SESSIONS"
    assert_start_refused 'the log folder ~/.local/state/tlogger/sessions is writable by its group or by others'
    chmod 700 "$SESSIONS"
}

@test "a min_free_mb above the free space leaves a usable shell, a red notice and no session folder" {
    printf 'min_free_mb=999999999999\n' >> "$CONFIG"
    assert_start_refused 'less than 999999999999 MB free in ~/.local/state/tlogger/sessions'
}

@test "TLOGGER_DISABLE=1 and the disable file each leave a usable shell, a red notice and no session folder" {
    assert_start_refused 'TLOGGER_DISABLE is set' TLOGGER_DISABLE=1
    : > "$HOME/.config/tlogger/disable"
    assert_start_refused 'the kill switch ~/.config/tlogger/disable exists'
}

@test "a recorder that starts no shell gives a red notice and leaves no empty session folder" {
    # A stand-in for script that passes the check of tlogger start and records nothing.
    cat > "$HOME/no-shell-recorder" << 'SH'
#!/bin/sh
if [ "$1" = --help ]; then
    echo ' -T, --logging-format <format>  log format'
fi
exit 0
SH
    chmod 755 "$HOME/no-shell-recorder"
    printf 'recorder=%s\n' "$HOME/no-shell-recorder" >> "$CONFIG"
    drive << 'EOF'
pty_shell
pty_run 'tlogger start'
(( PTY_STATUS == 1 )) || pty_fail "tlogger start returned $PTY_STATUS, not 1"
[[ $PTY_OUT == *$'\e[31m''tlogger: recording failed to start'$'\e[0m\n' ]] ||
    pty_fail 'no red notice that the recording failed to start'
pty_run 'tlogger status'
pty_out_has 'state: NOREC, this terminal is NOT recorded' || pty_fail 'the shell does not work after the failure'
EOF
    [ -z "$(session_names)" ]
}

@test "a recorded shell that dies without exit leaves its session and a yellow notice" {
    drive << 'EOF'
pty_shell
pty_begin 'tlogger start'
start=$REPLY
pty_session
pty_send 'kill -KILL $$'
pty_end $start
(( PTY_STATUS == 1 )) || pty_fail "tlogger start returned $PTY_STATUS, not 1"
want="tlogger: recording ended unexpectedly; session $PTY_ID kept, not sealed;"
want+=" tlogger seal $PTY_ID seals it"
[[ $PTY_OUT == *$'\e[33m'"$want"$'\e[0m\n' ]] ||
    pty_fail 'no yellow notice that the recording ended unexpectedly'
[[ $PTY_OUT != *'tlogger: sealed session'* ]] || pty_fail 'an unexpected end sealed the session'
pty_run 'tlogger status'
pty_out_has 'state: NOREC, this terminal is NOT recorded' || pty_fail 'the outer shell is not NOREC'
EOF
    one_session
    [ -f "$DIR/started" ]
    [ ! -e "$DIR/exited" ]
    [ ! -e "$DIR/stop-requested" ]
    grep -qF "tlogger: REC ${DIR##*/}" "$DIR/output.raw"
}

@test "a recorder that is killed leaves its session, a yellow notice and no exited marker" {
    drive << 'EOF'
pty_shell
pty_begin 'tlogger start'
start=$REPLY
pty_session
# The parent of the main recorded shell is the recorder; its death hangs up that shell's terminal.
pty_send 'kill -KILL $PPID'
pty_end $start
(( PTY_STATUS == 1 )) || pty_fail "tlogger start returned $PTY_STATUS, not 1"
want="tlogger: recording ended unexpectedly; session $PTY_ID kept, not sealed;"
want+=" tlogger seal $PTY_ID seals it"
[[ $PTY_OUT == *$'\e[33m'"$want"$'\e[0m'* ]] ||
    pty_fail 'no yellow notice that the recording ended unexpectedly'
[[ $PTY_OUT != *'tlogger: sealed session'* ]] || pty_fail 'a killed recorder sealed the session'
pty_run 'tlogger status'
pty_out_has 'state: NOREC, this terminal is NOT recorded' || pty_fail 'the outer shell is not NOREC'
# Time for the hung-up shell to run its zshexit hook, which must write no exited.
pty_pause 50
EOF
    one_session
    [ -f "$DIR/started" ]
    [ ! -e "$DIR/exited" ]
    [ ! -e "$DIR/stop-requested" ]
    grep -qF "tlogger: REC ${DIR##*/}" "$DIR/output.raw"
}

@test "the banner and the notices name the session by its id and show no absolute path" {
    drive << 'EOF'
pty_shell
pty_begin 'tlogger start'
start=$REPLY
pty_session
[[ $PTY_BANNER == "tlogger: recording session $PTY_ID; everything typed and shown is saved, passwords included; tlogger stop pauses" ]] ||
    pty_fail "the banner is: $PTY_BANNER"
pty_run 'tlogger status'
pty_run 'tlogger start'
pty_send 'tlogger stop'
pty_end $start
pty_run 'tlogger status'
pty_out_has 'logdir: ~/.local/state/tlogger/sessions' || pty_fail 'tlogger status does not show the logdir with ~'
EOF
    grep -qF 'tlogger: recording paused' "$SCREEN"
    run ! grep -qF "$BATS_TEST_TMPDIR" "$SCREEN"
}

@test "record_input=no writes no input.raw, and the banner says that keystrokes are not saved" {
    printf 'record_input=no\n' >> "$CONFIG"
    drive << 'EOF'
pty_shell
pty_begin 'tlogger start'
start=$REPLY
pty_session
[[ $PTY_BANNER == "tlogger: recording session $PTY_ID; everything shown is saved, keystrokes are not; tlogger stop pauses" ]] ||
    pty_fail "the banner is: $PTY_BANNER"
pty_run 'tlogger status'
pty_out_has 'record_input: no' || pty_fail 'tlogger status does not show record_input no'
pty_send exit
pty_end $start
EOF
    one_session
    [ ! -e "$DIR/input.raw" ]
    grep -qF "tlogger: REC ${DIR##*/}" "$DIR/output.raw"
    grep -q '^O ' "$DIR/timing"
    run ! grep -q '^I ' "$DIR/timing"
}

@test "under the rc built from /etc/skel/.zshrc, with the line editor on, start says REC and stop pauses" {
    need file /etc/skel/.zshrc
    # The rc that install builds from Kali's own: the block, then /etc/skel/.zshrc as it is, with
    # its precmd, key bindings and line editor. Only whole notices are matched, so that the
    # redraws of the line editor do not matter.
    cat "$GOLDEN_BLOCK" /etc/skel/.zshrc > "$HOME/.zshrc"
    drive << 'EOF'
pty_shell
pty_begin 'tlogger start'
start=$REPLY
pty_session
pty_send 'tlogger stop'
pty_expect 'tlogger: recording paused; this terminal is NOT recorded; tlogger start resumes in a new session'
pty_end $start
(( PTY_STATUS == 0 )) || pty_fail "tlogger start returned $PTY_STATUS"
EOF
    one_session
    [ -f "$DIR/started" ]
    [ -f "$DIR/stop-requested" ]
    [ -f "$DIR/exited" ]
}

@test "with an engagement, the session lies in its folder, sealed into its MANIFEST, and is named" {
    config_set engagement acme
    drive << 'EOF'
pty_shell
# The engagement folder is private whatever the umask.
pty_run 'umask 022'
pty_run 'tlogger status'
pty_out_has 'engagement: acme' ||
    pty_fail 'tlogger status in the outer shell does not show the engagement'
pty_begin 'tlogger start'
start=$REPLY
pty_session
want="tlogger: recording session $PTY_ID; everything typed and shown is saved, passwords included;"
want+=" tlogger stop pauses; engagement acme"
[[ $PTY_BANNER == "$want" ]] || pty_fail "the banner is: $PTY_BANNER"
pty_run 'tlogger status'
pty_out_has "state: REC $PTY_ID" || pty_fail 'tlogger status in the recorded shell does not say REC'
pty_out_has 'engagement: acme' ||
    pty_fail 'tlogger status in the recorded shell does not show the engagement'
pty_run 'print -r -- ${TLOGGER_SESSION#$HOME/}'
pty_out_is ".local/state/tlogger/sessions/acme/$PTY_ID" ||
    pty_fail "the session does not lie in the engagement folder: $PTY_OUT"
pty_send exit
pty_end $start
(( PTY_STATUS == 0 )) || pty_fail "tlogger start returned $PTY_STATUS"
pty_out_has "tlogger: sealed session $PTY_ID; SHA-256 of its SHA256SUMS: " ||
    pty_fail 'no notice that the session was sealed'
pty_run 'tlogger verify'
pty_out_is "$PTY_ID  ok" || pty_fail "tlogger verify printed $PTY_OUT"
EOF
    local sum
    one_session
    [ "${DIR%/*}" = "$SESSIONS/acme" ]
    [ "$(stat -c %a "$SESSIONS/acme")" = 700 ]
    [ "$(stat -c %a "$DIR")" = 700 ]
    [ -z "$(find "$DIR" -mindepth 1 \( ! -type f -o ! -perm 400 \))" ]
    [ -f "$DIR/SEAL" ]
    sum=$(sha_of "$DIR/SHA256SUMS")
    [ "$(cat "$SESSIONS/acme/MANIFEST")" = "$sum  ${DIR##*/}/SHA256SUMS" ]
    # The log folder's own MANIFEST is for sessions without an engagement.
    [ ! -e "$SESSIONS/MANIFEST" ]
    run_tlogger verify "${DIR##*/}"
    [ "$status" -eq 0 ]
    [ "$output" = "${DIR##*/}  ok" ]
}

@test "an existing engagement folder is used as it is" {
    mkdir -p "$SESSIONS/acme"
    chmod 750 "$SESSIONS/acme"
    config_set engagement acme
    start_and_exit
    one_session
    [ "${DIR%/*}" = "$SESSIONS/acme" ]
    [ "$(stat -c %a "$SESSIONS/acme")" = 750 ]
}

@test "an engagement folder that others may write in leaves a usable shell and a red notice" {
    mkdir -p "$SESSIONS/acme"
    chmod 770 "$SESSIONS/acme"
    local why='the engagement folder ~/.local/state/tlogger/sessions/acme is writable'
    why+=' by its group or by others'
    config_set engagement acme
    assert_start_refused "$why"
    [ -z "$(ls -A "$SESSIONS/acme")" ]
}

@test "an invalid engagement in the config or a preset refuses with a red notice, and no folder" {
    config_set engagement ../acme
    assert_start_refused 'engagement in the config is not a valid name'
    [ ! -e "$HOME/.local/state/tlogger/acme" ]
    sed -i '/^engagement=/d' "$CONFIG"
    assert_start_refused 'engagement in the config is not a valid name' TLOGGER_ENGAGEMENT=MANIFEST
    [ ! -e "$SESSIONS/MANIFEST" ]
}

@test "a logdir_mount that is a plain folder, not a mount point, refuses and creates nothing" {
    mkdir -p "$HOME/evidence"
    config_set logdir "$HOME/evidence/tlogger"
    config_set logdir_mount "$HOME/evidence"
    assert_start_refused 'the volume ~/evidence of the log folder is not mounted'
    [ -z "$(ls -A "$HOME/evidence")" ]
}

@test "with logdir_mount not mounted, even the missing default log folder is not created" {
    rm -rf "$SESSIONS"
    config_set logdir_mount "$HOME/.local/state"
    assert_start_refused 'the volume ~/.local/state of the log folder is not mounted'
    [ ! -e "$SESSIONS" ]
}

@test "logdir_mount=/ passes, and a missing log folder on the mounted volume is created, private" {
    config_set logdir "$HOME/evidence/tlogger"
    # Without logdir_mount, this log folder is not created.
    assert_start_refused \
        'the log folder ~/evidence/tlogger does not exist; mount its volume or create the folder'
    [ ! -e "$HOME/evidence" ]
    config_set logdir_mount /
    start_and_exit
    [ "$(stat -c %a "$HOME/evidence/tlogger")" = 700 ]
    run find "$HOME/evidence/tlogger" -mindepth 2 -maxdepth 2 -name exited
    [ "${#lines[@]}" -eq 1 ]
    [[ ${lines[0]} =~ /evidence/tlogger/[0-9]{8}T[0-9]{6}Z-[A-Za-z0-9]{6}/exited$ ]]
}

@test "a missing log folder other than the default is refused, and the missing default is created" {
    mkdir -p "$HOME/evidence"
    config_set logdir "$HOME/evidence/tlogger"
    assert_start_refused \
        'the log folder ~/evidence/tlogger does not exist; mount its volume or create the folder'
    [ ! -e "$HOME/evidence/tlogger" ]
    # The default, as install's config line names it.
    config_set logdir "$SESSIONS"
    rm -rf "$SESSIONS"
    start_and_exit
    [ "$(stat -c %a "$SESSIONS")" = 700 ]
    one_session
    # The default, with no logdir line at all.
    sed -i '/^logdir=/d' "$CONFIG"
    rm -rf "$SESSIONS"
    start_and_exit
    [ "$(stat -c %a "$SESSIONS")" = 700 ]
    one_session
}

@test "a config that is a symlink makes tlogger start refuse, and a correct line lets it record" {
    mv "$CONFIG" "$HOME/real-config"
    ln -s "$HOME/real-config" "$CONFIG"
    drive << 'EOF'
pty_shell
pty_run 'tlogger start'
(( PTY_STATUS == 1 )) || pty_fail "tlogger start returned $PTY_STATUS"
pty_out_has 'tlogger: NOT recording this terminal: ~/.config/tlogger/config is a symlink or not a regular file; no setting of it counts until that is fixed' ||
    pty_fail 'no refusal that names the config'
# The config as a regular file, with a log folder of its own: the same terminal records.
pty_run 'rm ~/.config/tlogger/config; mv ~/real-config ~/.config/tlogger/config'
pty_begin 'tlogger start'
start=$REPLY
pty_session
pty_send exit
pty_end $start
(( PTY_STATUS == 0 )) || pty_fail "tlogger start returned $PTY_STATUS"
EOF
    one_session
}

@test "the live logs are 0600 under umask 000, and a closed folder keeps the recording" {
    drive << 'EOF'
pty_shell
pty_run 'umask 000'
pty_begin 'tlogger start'
start=$REPLY
pty_session
pty_run 'stat -c "%a %n" $TLOGGER_SESSION $TLOGGER_SESSION/{output.raw,timing,input.raw,commands.tsv,recorder,started} | sed "s|/.*/||"'
for line in "700 $PTY_ID" '600 output.raw' '600 timing' '600 input.raw' '600 commands.tsv' '600 recorder' '600 started'; do
    pty_out_has "$line" || pty_fail "no line $line in: $PTY_OUT"
done
# A marker that cannot be created: the recording goes on, and says so.
pty_run 'chmod 500 $TLOGGER_SESSION; tlogger stop'
(( PTY_STATUS == 1 )) || pty_fail "tlogger stop returned $PTY_STATUS"
pty_out_has "tlogger: cannot write the stop marker in session $PTY_ID; the recording goes on" ||
    pty_fail 'no notice that the stop marker cannot be written'
pty_run 'chmod 700 $TLOGGER_SESSION; tlogger status'
pty_out_has "state: REC $PTY_ID" || pty_fail 'the recording did not go on'
pty_send exit
pty_end $start
(( PTY_STATUS == 0 )) || pty_fail "tlogger start returned $PTY_STATUS"
EOF
    one_session
    [ -f "$DIR/SEAL" ]
    [ ! -e "$DIR/stop-requested" ]
}

@test "after tlogger start, a failed seal returns to the prompt with the reason, also after a pause" {
    mkdir -p "$SESSIONS"
    chmod 700 "$SESSIONS"
    mkdir -m 700 "$SESSIONS/MANIFEST"
    drive << 'EOF'
pty_shell
pty_begin 'tlogger start'
start=$REPLY
pty_session
pty_send exit
pty_end $start
(( PTY_STATUS == 0 )) || pty_fail "tlogger start returned $PTY_STATUS"
pty_out_has 'tlogger: recording ended; this terminal is NOT recorded' || pty_fail 'no notice that the recording ended'
pty_out_has "session $PTY_ID is not fully sealed, for the reason above; tlogger seal $PTY_ID tries again" ||
    pty_fail 'no notice that the seal failed'
pty_begin 'tlogger start'
start=$REPLY
pty_session
pty_send 'tlogger stop'
pty_end $start
(( PTY_STATUS == 0 )) || pty_fail "tlogger start returned $PTY_STATUS after tlogger stop"
pty_out_has 'tlogger: recording paused; this terminal is NOT recorded' || pty_fail 'no notice of the pause'
pty_out_has "session $PTY_ID is not fully sealed" || pty_fail 'no notice that the seal failed after the pause'
EOF
    [ "$(session_names | wc -l)" -eq 2 ]
}
