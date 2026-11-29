# tlogger config parser for zsh, sourced by lib/tlogger.zsh and by the tests. It defines only
# _tlogger_load_config, which reads ${XDG_CONFIG_HOME:-$HOME/.config}/tlogger/config as data and
# never runs or expands a value. bin/tlogger's read_config follows the same line rules.

# Fill the global associative array _tlogger_cfg with the value of each key: mode, logdir,
# engagement, logdir_mount, record_input, min_free_mb, recorder, record_ssh, record_tmux, prompt,
# prompt_time, stamp, stamp_vpn, vpn_ifaces and history_timestamps. Three more entries are
# config_dir, the folder that holds the config and the disable file; default_logdir, the logdir that
# applies without a logdir line; and error. Always returns 0, and runs no command.
#
# Lines are key=value, blank or '#' comments. Whitespace around a value is trimmed, a repeated key
# keeps its first value and an unknown key is ignored. An exported TLOGGER_<KEY in upper case> that
# is not empty wins over the file. A file that is a symlink, not a regular file, another user's or
# unreadable is not read. recorder= and TLOGGER_RECORDER exist for the tests.
#
# An invalid value gets one warning on stderr, and its key the default. A line that is not
# key=value, or that repeats a key, gets one warning too, which says when it keeps recordings from
# starting. engagement and logdir_mount are empty by default, and an empty value means the same: no
# engagement and no mount check. An invalid value of either is kept as it is, without a warning, so
# that _tlogger_preflight refuses to record rather than drop the guard. logdir and logdir_mount drop
# their trailing slashes, but / stays. vpn_ifaces is kept as its patterns joined by single spaces.
#
# error is what _tlogger_preflight refuses a recording with, the first of these faults: a file that
# was not read, or that may lie in a folder that cannot be searched; a line that is not key=value
# and names logdir, logdir_mount or engagement in any case; a second line of one of them with
# another value. It is empty otherwise, also for an invalid logdir, which gets its default.
_tlogger_load_config() {
    emulate -L zsh
    setopt extendedglob
    local home=${${HOME-}%%/##} base cfg_dir state_dir file shown_file content line key value why
    local shown_default name err= dir
    # ASCII letters of either case, whatever the locale: (#i) may take a Turkish I for another one.
    local ld='[Ll][Oo][Gg][Dd][Ii][Rr]' mt='[Mm][Oo][Uu][Nn][Tt]'
    local en='[Ee][Nn][Gg][Aa][Gg][Ee][Mm][Ee][Nn][Tt]'
    local -i n
    local -a lines keys pats bad
    local -A def raw origin presets

    # XDG base folders: unset, empty or relative values fall back to the defaults under HOME.
    base=${XDG_CONFIG_HOME-}
    if [[ $base != /* ]]; then
        base=$home/.config
    fi
    while [[ $base == ?*/ ]]; do
        base=${base%/}
    done
    cfg_dir=$base/tlogger
    base=${XDG_STATE_HOME-}
    if [[ $base != /* ]]; then
        base=$home/.local/state
    fi
    while [[ $base == ?*/ ]]; do
        base=${base%/}
    done
    state_dir=$base/tlogger
    # The keys in the order of their checks, and so of their warnings.
    keys=(mode logdir engagement logdir_mount record_input min_free_mb recorder record_ssh
        record_tmux prompt prompt_time stamp stamp_vpn vpn_ifaces history_timestamps)
    def=(mode manual logdir "$state_dir/sessions" engagement '' logdir_mount ''
        record_input yes min_free_mb 200 recorder /usr/bin/script record_ssh yes record_tmux yes
        prompt on prompt_time readable stamp hidden stamp_vpn on vpn_ifaces 'tun* wg* tap*'
        history_timestamps no)
    # The exported name of each key. Listed, since a locale may map i to another capital than I.
    presets=(mode TLOGGER_MODE logdir TLOGGER_LOGDIR engagement TLOGGER_ENGAGEMENT
        logdir_mount TLOGGER_LOGDIR_MOUNT record_input TLOGGER_RECORD_INPUT
        min_free_mb TLOGGER_MIN_FREE_MB recorder TLOGGER_RECORDER record_ssh TLOGGER_RECORD_SSH
        record_tmux TLOGGER_RECORD_TMUX prompt TLOGGER_PROMPT prompt_time TLOGGER_PROMPT_TIME
        stamp TLOGGER_STAMP stamp_vpn TLOGGER_STAMP_VPN vpn_ifaces TLOGGER_VPN_IFACES
        history_timestamps TLOGGER_HISTORY_TIMESTAMPS)

    file=$cfg_dir/config
    shown_file=$file
    if [[ -n $home && $file == "$home"/* ]]; then
        shown_file="~${file#"$home"}"
    fi
    # content stays empty unless the file passes these checks and is read; $(<file) reads it
    # without a fork.
    content=
    if [[ -L $file || ( -e $file && ! -f $file ) ]]; then
        err='is a symlink or not a regular file'
        print -ru2 -- "tlogger: warning: $shown_file is a symlink or not a regular file; using the defaults"
    elif [[ -e $file && ! -O $file ]]; then
        err='belongs to another user'
        print -ru2 -- "tlogger: warning: $shown_file belongs to another user; using the defaults"
    elif [[ -e $file ]] && ! { content=$(<$file); } 2> /dev/null; then
        content=
        err='is not readable'
        print -ru2 -- "tlogger: warning: $shown_file is not readable; using the defaults"
    elif [[ ! -e $file ]]; then
        # A missing config is fine. But a folder on the way that cannot be searched, or a symlink to
        # nothing, may hide one.
        dir=$cfg_dir
        while [[ ! -e $dir && ! -L $dir && $dir == ?*/* ]]; do
            dir=${dir:h}
        done
        if [[ ( -d $dir && ! -x $dir ) || ( -L $dir && ! -e $dir ) ]]; then
            err='lies in a folder that you cannot search'
            print -ru2 -- "tlogger: warning: $shown_file $err; using the defaults"
        fi
    fi
    if [[ -n $err ]]; then
        err="$shown_file $err; no setting of it counts until that is fixed"
    fi
    lines=("${(@f)content}")
    for (( n = 1; n <= $#lines; n++ )); do
        line=$lines[n]
        if [[ $line == [[:space:]]#('#'*|) ]]; then
            continue
        fi
        if [[ $line != [a-z][a-z0-9_]#=* ]]; then
            # logdir_mount comes first, since logdir is part of its name.
            key=
            if [[ $line == *${~ld}[^A-Za-z0-9/=]#${~mt}* ]]; then
                key=logdir_mount
            elif [[ $line == *${~ld}* ]]; then
                key=logdir
            elif [[ $line == *${~en}* ]]; then
                key=engagement
            fi
            why=ignored
            if [[ -n $key ]]; then
                why='no recording starts until it is fixed'
            fi
            print -ru2 -- "tlogger: warning: $shown_file line $n is not a key=value line; $why"
            if [[ -n $key && -z $err ]]; then
                err="$shown_file line $n is not a key=value line; write it as $key=VALUE,"
                err+=' with no space before the key or the ='
            fi
            continue
        fi
        key=${line%%=*}
        if (( ! ${+def[$key]} )); then
            continue
        fi
        if (( ${+raw[$key]} )); then
            why=ignored
            value=${${${line#*=}##[[:space:]]#}%%[[:space:]]#}
            # Trailing slashes make no difference to a folder, so they go before the comparison.
            if [[ $key == (logdir|logdir_mount) ]]; then
                while [[ $value == ?*/ ]]; do
                    value=${value%/}
                done
                while [[ $raw[$key] == ?*/ ]]; do
                    raw[$key]=${raw[$key]%/}
                done
            fi
            if [[ $key == (logdir|logdir_mount|engagement) && $value != "$raw[$key]" ]]; then
                why='no recording starts until it is fixed'
                if [[ -z $err ]]; then
                    err="$shown_file line $n sets $key again, to another value; keep one line"
                fi
            fi
            print -ru2 -- "tlogger: warning: $shown_file line $n repeats the key $key; $why"
            continue
        fi
        value=${line#*=}
        raw[$key]=${${value##[[:space:]]#}%%[[:space:]]#}
        origin[$key]="$shown_file line $n"
    done

    # Only an exported variable counts, so that this shell and the shells it starts agree.
    for key in $keys; do
        name=$presets[$key]
        if [[ ${(tP)name} == *export* && -n ${(P)name} ]]; then
            value=${(P)name}
            raw[$key]=${${value##[[:space:]]#}%%[[:space:]]#}
            origin[$key]=$name
        fi
    done

    typeset -gA _tlogger_cfg
    _tlogger_cfg=(config_dir "$cfg_dir" default_logdir "$def[logdir]" error "$err")
    for key in $keys; do
        if (( ! ${+raw[$key]} )); then
            _tlogger_cfg[$key]=$def[$key]
            continue
        fi
        value=$raw[$key]
        why=
        case $key in
            mode)
                if [[ $value != (auto|manual) ]]; then
                    why='must be auto or manual'
                fi
                ;;
            record_input | record_ssh | record_tmux | history_timestamps)
                if [[ $value != (yes|no) ]]; then
                    why='must be yes or no'
                fi
                ;;
            prompt | stamp_vpn)
                if [[ $value != (on|off) ]]; then
                    why='must be on or off'
                fi
                ;;
            prompt_time)
                if [[ $value != (iso|readable) ]]; then
                    why='must be iso or readable'
                fi
                ;;
            stamp)
                if [[ $value != (on|off|hidden) ]]; then
                    why='must be on, off or hidden'
                fi
                ;;
            vpn_ifaces)
                # Spaces, tabs and commas separate the patterns. A pattern holds only letters,
                # digits, _ . - and the wildcard *, so that the plugin can match interface names
                # with it as it is, and nothing in it can run.
                pats=(${(s:,:)${value//[[:space:]]/,}})
                bad=(${pats:#[A-Za-z0-9_.*-]##})
                if (( $#pats == 0 || $#bad )); then
                    why='must list interface name patterns made of letters, digits, _ . - and *'
                else
                    value=${(j: :)pats}
                fi
                ;;
            min_free_mb)
                # Checked as digits before the arithmetic, which would run code in a value.
                if [[ $value == [0-9](#c1,12) ]]; then
                    value=$(( 10#$value ))
                else
                    why='must be a whole number of MB'
                fi
                ;;
            logdir)
                while [[ $value == ?*/ ]]; do
                    value=${value%/}
                done
                if [[ $value != /* || $value == *[[:cntrl:]]* ]]; then
                    why='must be an absolute path'
                fi
                ;;
            recorder)
                if [[ $value != /* || $value == *[[:cntrl:]]* ]]; then
                    why='must be an absolute path'
                fi
                ;;
            logdir_mount)
                # Checked by _tlogger_preflight, which refuses an invalid value: the default, no
                # mount check, would turn the guard off.
                while [[ $value == ?*/ ]]; do
                    value=${value%/}
                done
                ;;
        esac
        if [[ -n $why ]]; then
            value=$def[$key]
            shown_default=$value
            if [[ -n $home && $value == "$home"/* ]]; then
                shown_default="~${value#"$home"}"
            fi
            print -ru2 -- "tlogger: warning: ${origin[$key]}: $key $why; using $shown_default"
        fi
        _tlogger_cfg[$key]=$value
    done
    return 0
}
