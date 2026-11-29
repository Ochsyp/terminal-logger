#!/usr/bin/env bats
# Tests for libexec/rcblock.awk under every awk on PATH, mawk, gawk and awk: the truth table of
# marker states, CRLF lines, a missing final newline, and which lines count as running util-linux
# script. Every rc here is synthetic.

load helpers

RCBLOCK="$REPO_ROOT/libexec/rcblock.awk"
START='# >>> tlogger >>>'
END='# <<< tlogger <<<'

# Run before each test by bats.
# Gives the test its own home and fills AWKS with each of mawk, gawk and awk found on PATH.
setup() {
    local awk
    isolate_home
    AWKS=()
    for awk in mawk gawk awk; do
        if command -v "$awk" > /dev/null 2>&1; then
            AWKS+=("$awk")
        fi
    done
}

# Write TEXT, which printf %s copies byte for byte, as the rc, and scan it with rcblock.awk under
# every awk in AWKS through bats `run`, in the C locale as bin/tlogger runs it. Fails unless every
# awk prints the same lines and exits with the same status; leaves status and output set.
scan() {
    local awk first_awk='' first_output='' first_status=''
    printf '%s' "$1" > "$BATS_TEST_TMPDIR/rc"
    if (( ${#AWKS[@]} == 0 )); then
        printf 'no awk on PATH\n' >&2
        return 1
    fi
    for awk in "${AWKS[@]}"; do
        run env LC_ALL=C "$awk" -f "$RCBLOCK" < "$BATS_TEST_TMPDIR/rc"
        if [[ -z $first_awk ]]; then
            first_awk=$awk first_output=$output first_status=$status
        elif [[ $output != "$first_output" || $status != "$first_status" ]]; then
            printf '%s printed (exit %s):\n%s\n%s printed (exit %s):\n%s\n' \
                "$first_awk" "$first_status" "$first_output" "$awk" "$status" "$output" >&2
            return 1
        fi
    done
}

@test "mawk and gawk are both on PATH, so that the scan runs under each" {
    need command mawk
    need command gawk
}

@test "an rc without markers scans as none" {
    scan $'alias ll=\'ls -l\'\nexport EDITOR=vi\n'
    [ "$status" -eq 0 ]
    [ "$output" = none ]
}

@test "an empty rc scans as none" {
    scan ''
    [ "$status" -eq 0 ]
    [ "$output" = none ]
}

@test "one well-formed block at the top reports lines 1 to 4" {
    scan "$START"$'\n# managed\nsource plugin\n'"$END"$'\nalias ll=\'ls -l\'\n'
    [ "$status" -eq 0 ]
    [ "$output" = "block 1 4" ]
}

@test "a block below other lines reports its own line numbers" {
    scan $'alias ll=\'ls -l\'\n\n'"$START"$'\nsource plugin\n'"$END"$'\nexport EDITOR=vi\n'
    [ "$status" -eq 0 ]
    [ "$output" = "block 3 5" ]
}

@test "a start marker without an end marker is unpaired" {
    scan "$START"$'\nsource plugin\nalias ll=\'ls -l\'\n'
    [ "$status" -eq 1 ]
    [ "$output" = "error unpaired 1" ]
}

@test "an end marker without a start marker is unpaired" {
    scan $'alias ll=\'ls -l\'\nsource plugin\n'"$END"$'\n'
    [ "$status" -eq 1 ]
    [ "$output" = "error unpaired 3" ]
}

@test "an end marker before the start marker is reversed" {
    scan "$END"$'\nsource plugin\n'"$START"$'\n'
    [ "$status" -eq 1 ]
    [ "$output" = "error reversed 1" ]
}

@test "a second start marker is a duplicate" {
    scan "$START"$'\n'"$START"$'\nsource plugin\n'"$END"$'\n'
    [ "$status" -eq 1 ]
    [ "$output" = "error duplicate 2" ]
}

@test "a second block reports both of its markers as duplicates" {
    scan "$START"$'\nsource plugin\n'"$END"$'\nalias ll=\'ls -l\'\n'"$START"$'\nsource plugin\n'"$END"$'\n'
    [ "$status" -eq 1 ]
    [ "$output" = $'error duplicate 5\nerror duplicate 7' ]
}

@test "a marker with trailing spaces is altered" {
    scan "$START"$'  \nsource plugin\n'"$END"$'\n'
    [ "$status" -eq 1 ]
    [ "$output" = $'error altered 1\nerror unpaired 3' ]
}

@test "a marker with trailing text is altered" {
    scan "$START"$'\nsource plugin\n'"$END"$' # end of tlogger\n'
    [ "$status" -eq 1 ]
    [ "$output" = $'error unpaired 1\nerror altered 3' ]
}

@test "a marker with leading space is altered" {
    scan ' '"$START"$'\nsource plugin\n'"$END"$'\n'
    [ "$status" -eq 1 ]
    [ "$output" = $'error altered 1\nerror unpaired 3' ]
}

@test "a block with CRLF lines matches once each CR is removed" {
    scan "$START"$'\r\nsource plugin\r\n'"$END"$'\r\nalias ll=\'ls -l\'\r\n'
    [ "$status" -eq 0 ]
    [ "$output" = "block 1 3" ]
}

@test "a block whose end marker is the last line, without a final newline, is found" {
    scan $'alias ll=\'ls -l\'\n'"$START"$'\nsource plugin\n'"$END"
    [ "$status" -eq 0 ]
    [ "$output" = "block 2 4" ]
}

@test "an rc whose last line has no newline and holds no marker scans as none" {
    scan $'alias ll=\'ls -l\'\nexport EDITOR=vi'
    [ "$status" -eq 0 ]
    [ "$output" = none ]
}

@test "every way of running script outside the block is reported as foreign" {
    # The lines are rc text for awk to read; no shell expands them.
    # shellcheck disable=SC2016
    local -a lines=(
        'script'
        'script -q /tmp/session.log'
        '/usr/bin/script --flush out.raw'
        'exec script -q'
        'true; script -q'
        'true | script -q'
        'true && script -q'
        'true & script -q'
        '( script -q )'
        '{ script -q; }'
        'log=`script -q`'
        'log=$(script -q)'
        $'\tscript -q'
        $'if true; then\tscript -q; fi'
        'true;script -q'
        'true|script -q'
        'true&&script -q'
        'true&script -q'
        '(script -q)'
        '{script -q;}'
        'exec /usr/bin/script -q'
        'x=$(/usr/bin/script -q)'
        'true; script -q # a comment after it'
        'exec /bin/script -q /tmp/x.log'
        'x=$(/bin/script -q)'
        'local log=$(script -q)'
        'echo "started $(script -q)"'
        'echo "started `script -q`"'
        'echo started && script -q'
        'echo started; exec script -q'
        'print -r x | script -q'
        '[[ -t 0 ]] && script -q'
        '[[ -t 0 ]] script -q'
        'for f (a b) script -q $f'
        'for f in a b; do script -q $f; done'
        'for f in a b; { script -q $f }'
        'foo() script -q'
        'function foo { script -q; }'
        'plugins=(git zsh) script -q'
        'case $x in a) script -q ;; esac'
        'if [[ -t 0 ]]; then exec script -q; fi'
        'while true; do noglob script -q; done'
        'FOO=bar script -q'
        'sudo -u kali script -q'
        'nohup env FOO=bar nice -n 5 script -q'
        'command script -q'
        'echo hi >&2; script -q'
        'command -v script >/dev/null && script -q'
        'eval "true; script -q"'
        'bash -c "true;script -q"'
        "echo it\\'s; script -q"
        'echo "a \" b"; script -q'
        "echo \$'it\\'s'; script -q"
        "echo \$'\"'; script -q"
        'cmd=(script -qf "$log"); exec "${cmd[@]}"'
        'typeset -a cmd=(script -q -f $log)'
        'cmd=(script out.raw) && exec $cmd'
        "readonly cmd='exec script -q x'; eval \$cmd"
        'local cmd="exec script -q -f $log"'
        "cmd='exec script -q x'; eval \$cmd"
        'MSG="my test session" script -qf x.log'
        "PS1='rec [ %~ ] ' script -q"
        'LOGDIR="$HOME/Pen test local" exec script -qf x'
        'TITLE="work for client" script -q x'
        'TITLE="work for script in hand" script -q x'
        'LOG=~/Pen\ test script -q'
        "PS1='it\"s test' script"
        'source <(echo "exec script -q x")'
        'echo "exec script -q x" | zsh'
        "echo text' ; script -q"
        "echo bye' EXIT; if true; then exec script -q x; fi"
        "echo \"\${x:-\"don't\"}\"; script -q"
        'echo "a"; echo "b" && script -q'
        'local script; script -q'
        'for script in a b; do script -q $script; done'
        'which script && script -q'
        'type script >/dev/null || true; exec script -q'
        'plugins=(git script zsh); script -q'
        'echo started `script -q`'
        'printf "%s" "$(script -q)"'
        'exec $(command -v script || echo /usr/bin/script) -qf ~/log'
        'exec "$(which script || echo /usr/bin/script)" -qf ~/log'
        'S=$(command -v script || true); [[ -n $S ]] && exec $S -qf ~/log'
        'eval "$(echo exec script -qf log ;)"'
        'command -v script >/dev/null && exec $_ -qf ~/log'
        'for script in /usr/local/bin/script /usr/bin/script ; do exec $script -q x; done'
        'typeset script ; script=$commands[script]; exec $script -q x'
        'cmd=( exec script log ); $cmd'
        'cmd=(exec script log); "${cmd[@]}"'
        'cmd=(command script ); $cmd -qf ~/log'
        'tmux new -c . script'
        'env -C . script'
        'tmux new -s print script -q log'
        'print -z exec script -qf log'
        '(echo script -q >/tmp/a); . /tmp/a'
        'source <(echo exec script -qf log;)'
        'eval "echo a; script -q"'
        "printf -v cmd 'exec script -qf %s' x"
        'print -v cmd "exec script -qf x"'
        'cmd=(stdbuf script log); $cmd'
        'plugins=(exec script log); $plugins'
        'plugins=( noglob command script log ); "${plugins[@]}"'
        "print -u2 -v cmd 'exec script -q x'"
        "print -C2 -z exec script -q x"
        "print -f '%s' -v cmd 'exec script -q x'"
        'printf "-v" cmd "exec script -q x"'
        'if command -v script >/dev/null; then'
        'which script >/dev/null || return'
        "echo 'a \\'; script -q"
    )
    local expected=none i
    for i in "${!lines[@]}"; do
        expected+=$'\n'"foreign $(( i + 1 ))"
    done
    scan "$(printf '%s\n' "${lines[@]}")"$'\n'
    [ "$status" -eq 0 ]
    [ "$output" = "$expected" ]
}

@test "words that only contain script, or a different path to it, are not foreign" {
    # The lines are rc text for awk to read; no shell expands them.
    # shellcheck disable=SC2016
    local -a lines=(
        'myscript -q'
        'javascript'
        "zstyle ':completion:*' auto-description 'specify: %d'"
        'script.sh -q'
        'scripts -q'
        '/usr/local/bin/script -q'
        'SCRIPT=1'
        'script=1'
        'echo $script'
        'script;'
        'x=$(script)'
        'script() {'
        '/opt/bin/script -q'
        '/usr/sbin/script -q'
        # script as a name or a word, not as a command.
        'for script in ~/.zsh/*.zsh; do source $script; done'
        '    for script in a b'
        'foreach script (a b)'
        'select script in a b; do break; done'
        'local script'
        'local -a script files'
        'typeset -g script'
        'declare script x'
        'export script'
        'readonly script x'
        'integer script x'
        'unset script'
        'function script {'
        'echo "the script is here"'
        'echo the script is here'
        "print -r -- 'the script is here'"
        'printf "%s\n" "run; script first"'
        'if true; then echo "the script is here"; fi'
        'true && { echo "the script is here"; }'
        'echo "the $name script is here" "and there" again'
        'source ${DIR}script x'
        '[[ -f ${DIR}script ]] && source ${DIR}script'
        'cp ${n}script /tmp'
        '${ROOT}/bin/script x'
        'echo hi >script'
        'echo hi >script 2>&1'
        'echo hi >/usr/bin/script'
        'source script'
        '. script'
        '[[ $1 == script ]] && true'
        'if [ "$1" = script ]; then true; fi'
        'plugins=(git script zsh)'
        'plugins=(sudo script git)'
        'print "copy -p script now"'
        'print -u2 "the script failed -v"'
        'print -r -- "the script -p is done"'
        "printf 'usage: foo -v script args'"
        'if true; then print "run script -v for details"; fi'
        'echo "please print the script -v now"'
        'if (( $+commands[script] )); then true; fi'
    )
    scan "$(printf '%s\n' "${lines[@]}")"$'\n'
    [ "$status" -eq 0 ]
    [ "$output" = none ]
}

@test "a long list of words is scanned at once by every awk" {
    local awk line words='git docker kubectl typescript terraform autosuggestions highlighting'
    words+=' completions history substring search colored pages'
    for line in "plugins=($words)" "plugins=($words" "plugins=($words zsh-x)" \
        "plugins=($words script -q" "echo $words script" "echo $words script |" \
        "local $words script" "local $words script -" \
        "echo \"$words script" "printf '%s' \"$words\" '$words' script ("; do
        printf '%s\n' "$line" > "$BATS_TEST_TMPDIR/rc"
        for awk in "${AWKS[@]}"; do
            run env LC_ALL=C timeout 20 "$awk" -f "$RCBLOCK" < "$BATS_TEST_TMPDIR/rc"
            [ "$status" -eq 0 ]
        done
    done
}

@test "script in a comment is not foreign" {
    scan $'# script -q\n    # script -q\nalias ll=\'ls -l\' # script -q\n'
    [ "$status" -eq 0 ]
    [ "$output" = none ]
}

@test "script in a comment that follows ;, | or & without a space is not foreign" {
    scan $'true;# script -q\ntrue;#script\ntrue &# script -q\ntrue |# script -q\n'
    [ "$status" -eq 0 ]
    [ "$output" = none ]
}

@test "a script line inside the block is not foreign" {
    scan "$START"$'\nscript -q\n'"$END"$'\n'
    [ "$status" -eq 0 ]
    [ "$output" = "block 1 3" ]
}

@test "a foreign line below the block comes after the block line" {
    scan "$START"$'\nsource plugin\n'"$END"$'\nalias ll=\'ls -l\'\nscript -q /tmp/session.log\n'
    [ "$status" -eq 0 ]
    [ "$output" = $'block 1 3\nforeign 5' ]
}

@test "a script line with a CRLF end is foreign" {
    scan $'script -q\r\nscript\r\n'
    [ "$status" -eq 0 ]
    [ "$output" = $'none\nforeign 1\nforeign 2' ]
}
