# tlogger plugin for zsh, sourced by the tlogger block at the top of the zsh rc: tlogger start
# records this terminal with util-linux script, tlogger stop pauses, tlogger status shows the
# state, auto mode records each new terminal, and its hooks journal the commands of a recorded
# shell and put a REC, NOREC or EXT segment into PROMPT. Other subcommands go to bin/tlogger.

# Only an interactive shell gets the command.
[[ -o interactive ]] || return 0

# A root shell whose HOME is not root's own, as 'sudo -s' can leave it, reads another user's rc.
# It defines nothing, so that root never runs that user's tlogger. userdirs maps a user name to
# the home in the passwd database without a fork.
if (( EUID == 0 )) && [[ ${HOME%/} != "${${userdirs[root]:-/root}%/}" ]]; then
    return 0
fi

# The release folder: the folder above the lib/ that holds this file, with the current symlink
# resolved, so that this shell keeps using the release it loaded.
typeset -g _tlogger_release=${${(%):-%x}:A:h:h}

# A session folder is <logdir>/<UTC time>-<6 random characters>, mode 0700, or, with an
# engagement in the config, <logdir>/<engagement>/<UTC time>-<6 random characters>, the
# engagement folder being mode 0700 when tlogger start creates it. script writes output.raw,
# input.raw (unless record_input=no) and timing into it, and the recorded shells append to
# commands.tsv, all mode 0600. The recorded shells add markers, mode 0600 each: recorder
# ('<script pid> <starttime> <boot_id> <tty_nr>') and started from the handshake, exited from an
# exit of the main recorded shell while its recorder and terminal last, and stop-requested from
# tlogger stop. A marker always holds a line. TLOGGER_SESSION names the folder in every recorded
# shell. TLOGGER_PROC (default /proc), TLOGGER_SYSFS (default /sys) and TLOGGER_IP exist only so
# that the tests can point the process walk, the mount guard, the interface list and ip at fakes;
# production never sets them.

# commands.tsv, the command journal, holds lines of fields separated by tabs. The preexec hook
# of a recorded shell appends 'S <epoch> <UTC> <pid> <PWD> <vpn> <typed>' as a command starts,
# and its precmd hook 'E <epoch> <pid> <status>' once it has ended. UTC is %Y-%m-%dT%H:%M:%SZ;
# PWD and typed are quoted as the (q+) flag quotes, so that a tab or a newline in them stays
# inside its line; vpn is the VPN list, or - when the list is empty or stamp_vpn=off.

# Print 'tlogger: MESSAGE' on stderr, in COLOR (red, yellow or green; plain for none) when stderr
# is a terminal and NO_COLOR is empty. The colour wraps the whole line, so the text stays one piece.
_tlogger_say() {
    emulate -L zsh
    local on= off=
    if [[ -t 2 && -z ${NO_COLOR-} ]]; then
        case $1 in
            red) on=$'\e[31m' off=$'\e[0m' ;;
            yellow) on=$'\e[33m' off=$'\e[0m' ;;
            green) on=$'\e[32m' off=$'\e[0m' ;;
        esac
    fi
    print -ru2 -- "${on}tlogger: $2$off"
}

# Set REPLY to PATH with a leading $HOME replaced by ~, the form every message uses, as
# bin/tlogger's shown does. HOME counts without its trailing slashes; a HOME of / replaces nothing.
_tlogger_shown() {
    emulate -L zsh
    setopt extendedglob
    local home=${${HOME-}%%/##}
    REPLY=$1
    if [[ -n $home && ( $1 == "$home" || $1 == "$home"/* ) ]]; then
        REPLY="~${1#"$home"}"
    fi
}

# Set the parameter named NAME to the time EPOCH, default now, in UTC, as strftime FORMAT writes
# it. NAME must not be TZ, which is local here; zsh/datetime must be loaded.
_tlogger_utc() {
    emulate -L zsh
    local -x TZ=UTC0
    strftime -s $1 $2 ${3:-$EPOCHSECONDS}
}

# Create FILE with mode 0600 and the line TEXT, without a fork. Returns 1 when FILE exists, even
# as a symlink, which is never followed, or cannot be written; a FILE it created but could not
# write is removed again, so that no empty marker is left to count. zsh/system must be loaded.
_tlogger_write_new() {
    emulate -L zsh
    local fd
    local -i rc
    if ! sysopen -w -o creat,excl,nofollow,cloexec -m 600 -u fd $1 2> /dev/null; then
        return 1
    fi
    {
        print -r -u $fd -- $2 2> /dev/null
        rc=$?
    } always {
        exec {fd}>&-
    }
    if (( rc )); then
        # Only a full disk or an I/O error gets here, so the fork of rm does not matter.
        command rm -f -- $1 2> /dev/null
        return 1
    fi
}

# Append the line TEXT to FILE, created with mode 0600 when it is missing, without a fork. A
# symlink is never followed, and the open never waits, as it would for a FIFO without a reader.
# Returns 1, and prints nothing, when FILE cannot be opened or written, so that a hook never shows
# an error, hangs or stops the shell. zsh/system must be loaded.
_tlogger_append() {
    emulate -L zsh
    local fd
    local -i rc
    if ! sysopen -a -o creat,nofollow,cloexec,nonblock -m 600 -u fd $1 2> /dev/null; then
        return 1
    fi
    {
        print -r -u $fd -- $2 2> /dev/null
        rc=$?
    } always {
        exec {fd}>&-
    }
    return $rc
}

# Set reply to the comm, ppid, tty_nr and starttime of process PID from <proc>/PID/stat, read
# without a fork. The comm lies between the first '(' and the last ')', since it may hold either;
# the numbers follow the last ')', starttime as field 22. Returns 1 when the file cannot be read
# or a field is not a number, so that no other text reaches an arithmetic context.
_tlogger_stat() {
    emulate -L zsh
    local line comm rest
    local -a f
    reply=()
    if [[ $1 != <-> ]] || ! { line=$(<${TLOGGER_PROC:-/proc}/$1/stat); } 2> /dev/null; then
        return 1
    fi
    if [[ $line != *'('*')'* ]]; then
        return 1
    fi
    comm=${line#*\(}
    comm=${comm%\)*}
    rest=${line##*\)}
    f=(${(s: :)rest})
    if [[ $f[2] != <-> || $f[5] != <-> || $f[20] != <-> ]]; then
        return 1
    fi
    reply=("$comm" $f[2] $f[5] $f[20])
}

# Set _tlogger_state to this terminal's state, walking the process tree from $$ up without a
# fork. REC: an ancestor is the recorder that $TLOGGER_SESSION/recorder names (pid, starttime,
# boot_id and tty_nr match) and its child on the chain has this shell's tty_nr. EXT: another
# ancestor named script has its child on this tty. NOREC otherwise, and for a shell without a
# controlling terminal. Sets _tlogger_main to the session folder when this shell is the
# recorder's own child, the main recorded shell, else empty. Unless REC, unsets TLOGGER_SESSION
# and TLOGGER_HS*.
_tlogger_tty_state() {
    emulate -L zsh
    local proc=${TLOGGER_PROC:-/proc} dir=${TLOGGER_SESSION-} boot= my_tty child_tty pid
    local -a reply rec
    local -i depth=0
    typeset -g _tlogger_state=NOREC _tlogger_main=
    if [[ $dir == /* && -d $dir && ! -L $dir && -O $dir && -f $dir/recorder &&
        ! -L $dir/recorder && -O $dir/recorder ]]; then
        { rec=(${(s: :)"$(<$dir/recorder)"}); } 2> /dev/null
        { boot=$(<$proc/sys/kernel/random/boot_id); } 2> /dev/null
        if [[ $#rec != 4 || $rec[1] != <-> || $rec[2] != <-> || $rec[4] != <-> || -z $boot ||
            $rec[3] != "$boot" ]]; then
            rec=()
        fi
    fi
    if _tlogger_stat $$ && [[ $reply[3] != 0 ]]; then
        my_tty=$reply[3] child_tty=$reply[3] pid=$reply[2]
        # pid holds digits only: _tlogger_stat checked every field it returns.
        while (( depth++ < 128 && pid > 0 )) && _tlogger_stat $pid; do
            if [[ $child_tty == "$my_tty" ]]; then
                if [[ $pid == "${rec[1]-}" && $reply[4] == "${rec[2]-}" &&
                    ${rec[4]-} == "$my_tty" ]]; then
                    _tlogger_state=REC
                    if (( depth == 1 )); then
                        _tlogger_main=$dir
                    fi
                    break
                fi
                if [[ $reply[1] == script ]]; then
                    _tlogger_state=EXT
                    break
                fi
            fi
            child_tty=$reply[3] pid=$reply[2]
        done
    fi
    if [[ $_tlogger_state != REC ]]; then
        unset TLOGGER_SESSION TLOGGER_HS TLOGGER_HS_TZSET TLOGGER_HS_TZ
    fi
}

# Join the recording that tlogger start began, in the shell that script starts for it, for the
# session folder DIR that TLOGGER_HS named; _tlogger_init has already restored TZ and unset
# TLOGGER_HS*. DIR must be a fresh session folder directly under logdir, or in an engagement
# folder directly under logdir: a real folder of this user's, named as an engagement may be named,
# whatever engagement the config names now, so that a change while a terminal starts cannot break
# its recording. The parent must be a script whose command line names its output.raw. Then writes
# recorder and started, exports TLOGGER_SESSION and prints the REC line; on any failure warns,
# writes no marker that says started, and returns 1. Needs _tlogger_cfg filled.
_tlogger_handshake() {
    emulate -L zsh
    setopt extendedglob
    local dir=$1
    local proc=${TLOGGER_PROC:-/proc} logdir=${_tlogger_cfg[logdir]-} why= boot= stamp eng=
    local my_tty ppid start
    local -a reply args
    # An engagement name, as _tlogger_preflight checks it: letters, digits, . _ and -, at most 64
    # characters, starting with a letter or a digit; not MANIFEST, not PRUNED and not a session
    # name.
    if [[ -n $logdir && $dir == /* && ${dir:h} != "$logdir" && ${dir:h:h} == "$logdir" &&
        ${dir:h:t} == [A-Za-z0-9][A-Za-z0-9._-](#c0,63) &&
        ${dir:h:t} != MANIFEST && ${dir:h:t} != PRUNED &&
        ${dir:h:t} != [0-9](#c8)T[0-9](#c6)Z-[A-Za-z0-9](#c6) ]]; then
        eng=${dir:h}
    fi
    if [[ -z $logdir || $dir != /* || ( ${dir:h} != "$logdir" && -z $eng ) ]]; then
        why='its folder does not lie directly under the log folder'
    elif [[ -n $eng && ( -L $eng || ! -d $eng || ! -O $eng ) ]]; then
        why="its engagement folder is a symlink, not a folder or another user's"
    elif [[ ${dir:t} != [0-9](#c8)T[0-9](#c6)Z-[A-Za-z0-9](#c6) ]]; then
        why='its folder name is not a session name'
    elif [[ -L $dir || ! -d $dir || ! -O $dir ]]; then
        why="its folder is a symlink, not a folder or another user's"
    elif [[ -L $dir/output.raw || ! -f $dir/output.raw ]]; then
        why='its folder holds no output.raw'
    elif [[ -e $dir/started || -L $dir/started ]]; then
        why='its session has started already'
    elif ! _tlogger_stat $$; then
        why="cannot read this shell's process"
    else
        my_tty=$reply[3] ppid=$reply[2]
        if ! _tlogger_stat $ppid || [[ $reply[1] != script ]]; then
            why='the parent process is not script'
        else
            start=$reply[4]
            { args=(${(0)"$(<$proc/$ppid/cmdline)"}); } 2> /dev/null
            { boot=$(<$proc/sys/kernel/random/boot_id); } 2> /dev/null
            if (( ! ${args[(Ie)$dir/output.raw]} )); then
                why="the parent script does not write this session's output.raw"
            elif [[ $boot != [0-9a-f-]## ]]; then
                why='cannot read the boot id'
            fi
        fi
    fi
    if [[ -z $why ]]; then
        _tlogger_utc stamp '%Y-%m-%dT%H:%M:%SZ'
        if ! _tlogger_write_new $dir/recorder "$ppid $start $boot $my_tty"; then
            why='cannot write its recorder file'
        elif ! _tlogger_write_new $dir/started $stamp; then
            why='cannot write its started marker'
        fi
    fi
    if [[ -n $why ]]; then
        _tlogger_say yellow "warning: the recording handshake failed: $why"
        return 1
    fi
    export TLOGGER_SESSION=$dir
    _tlogger_say plain "REC ${dir:t}"
}

# Set reply to the total and the free amount that df -P<UNIT> reports for DIR: 1024-byte blocks
# for k, inodes for i. The numbers are read left of the capacity column, so that a device name
# with spaces still parses. Returns 1 when df fails or prints no line of that form.
_tlogger_df() {
    emulate -L zsh
    local out IFS=$' \t\n'
    local -a lines w
    local -i i
    reply=()
    if ! out=$(LC_ALL=C command df -P$1 -- $2 2> /dev/null); then
        return 1
    fi
    lines=("${(@f)out}")
    w=(${=lines[2]})
    for (( i = 4; i <= $#w; i++ )); do
        if [[ $w[i] != <->% && $w[i] != - ]]; then
            continue
        fi
        if [[ $w[i-3] == <-> && $w[i-2] == <-> && ( $w[i-1] == <-> || $w[i-1] == -<-> ) ]]; then
            reply=($w[i-3] $w[i-1])
            return 0
        fi
    done
    return 1
}

# Remove the session folder DIR when it holds nothing but empty output.raw, input.raw, timing and
# commands.tsv files, as a recording that never started leaves it. Returns 0 when DIR is gone, 1
# when it stays.
_tlogger_drop_empty() {
    emulate -L zsh
    local f
    local -a entries
    entries=($1/*(DN))
    for f in $entries; do
        case ${f:t} in
            output.raw | input.raw | timing | commands.tsv)
                if [[ -L $f || ! -f $f || -s $f ]]; then
                    return 1
                fi
                ;;
            *)
                return 1
                ;;
        esac
    done
    if (( $#entries )) && ! command rm -f -- $entries 2> /dev/null; then
        return 1
    fi
    command rmdir -- $1 2> /dev/null
}

# The volume guard of logdir_mount=MOUNT for the log folder LOGDIR: MOUNT must be an absolute
# path, the row of <TLOGGER_PROC>/self/mountinfo that the kernel reaches for that path must be one
# for that mount point, decoded and compared as written, and not an automount point (autofs), and
# LOGDIR must be MOUNT or lie in it. A volume that a later mount hides is not reached. Returns 0
# when the check passes; otherwise sets REPLY to the reason and returns 1. A mountinfo that cannot
# be read counts as not mounted. LOGDIR may hold no . or .., and no symlink may lead it off the
# volume. Reads mountinfo, with $(<file) and without a fork, and touches nothing under MOUNT until
# it is found mounted, so that it never mounts an automount.
_tlogger_mount_ok() {
    emulate -L zsh
    local mount=$1 logdir=$2 content= line point type= found= up
    local -a f ids parents points types
    local -A known
    local -i i cur=0 next len roots=0 steps=0 stray=0
    if [[ $mount != /* || $mount == *[[:cntrl:]]* ]]; then
        REPLY='logdir_mount in the config is not an absolute path'
        return 1
    fi
    # The comparison below is one of text, which . and .. would lead off the volume.
    if [[ $logdir/ == */(.|..)/* ]]; then
        _tlogger_shown $logdir
        REPLY="the log folder $REPLY holds . or ..; write its real path"
        return 1
    fi
    { content=$(<${TLOGGER_PROC:-/proc}/self/mountinfo); } 2> /dev/null || content=
    # A row is 'ID PARENT MAJOR:MINOR ROOT MOUNT-POINT OPTIONS [OPTIONAL...] - TYPE SOURCE
    # SUPER-OPTIONS'. The kernel writes a space, a tab, a newline and a backslash in a path as
    # \040, \011, \012 and \134, so that no field holds a space; \134 is decoded last, so that the
    # text it gives is never decoded again.
    for line in ${(f)content}; do
        f=(${(s: :)line})
        if (( $#f < 5 )) || [[ $line != *' - '?* ]]; then
            continue
        fi
        point=$f[5]
        point=${point//$'\\040'/ }
        point=${point//$'\\011'/$'\t'}
        point=${point//$'\\012'/$'\n'}
        point=${point//$'\\134'/$'\\'}
        known[$f[1]]=1
        # The mounts at and above MOUNT are the ones on the way to it.
        if [[ $point == / || $mount == "$point" || $mount == "$point"/* ]]; then
            ids+=("$f[1]")
            parents+=("$f[2]")
            points+=("$point")
            types+=("${${line#* - }%% *}")
        fi
        if [[ $point == "$mount" ]]; then
            found=1
        fi
    done
    _tlogger_shown $mount
    if [[ -z $found ]]; then
        REPLY="the volume $REPLY of the log folder is not mounted"
        return 1
    fi
    # The walk of mount_row_of in bin/tlogger: from the root mount, whose parent is no row, down to
    # the mounts on it, each time the one whose mount point comes first on the way, the last of two
    # at one point. Without a root mount among the rows, as in a chroot, it starts with the mounts
    # whose parent is no row. With two root mounts, or with a mount whose parent is no row beside
    # the root mount, it cannot tell.
    for (( i = 1; i <= $#ids; i++ )); do
        up=$parents[i]
        if [[ $up == "$ids[i]" ]] || (( ! ${+known[$up]} )); then
            if [[ $points[i] == / ]]; then
                cur=$i
                roots+=1
            else
                stray=1
            fi
        fi
    done
    if (( roots > 1 || ( roots && stray ) )); then
        REPLY="cannot tell whether the volume $REPLY of the log folder is hidden by another mount"
        return 1
    fi
    while (( steps++ <= $#ids )); do
        next=0 len=-1
        for (( i = 1; i <= $#ids; i++ )); do
            if [[ $points[i] == / ]]; then
                continue
            fi
            # Below the mount found so far, or at the top without one.
            up=$parents[i]
            if (( cur )); then
                if [[ $up != "$ids[cur]" ]] || (( i == cur )); then
                    continue
                fi
            elif [[ $up != "$ids[i]" ]] && (( ${+known[$up]} )); then
                continue
            fi
            if (( ! next || ${#points[i]} <= len )); then
                next=$i
                len=${#points[i]}
            fi
        done
        if (( ! next )); then
            break
        fi
        cur=$next
    done
    if (( ! cur )) || [[ $points[cur] != "$mount" ]]; then
        REPLY="the volume $REPLY of the log folder is hidden by another mount"
        return 1
    fi
    type=$types[cur]
    if [[ $type == autofs ]]; then
        REPLY="the volume $REPLY of the log folder is not mounted yet (automount);"\
" open it, then run tlogger start"
        return 1
    fi
    # The root file system holds every absolute path.
    if [[ $mount != / && $logdir != "$mount" && $logdir != "$mount"/* ]]; then
        point=$REPLY
        _tlogger_shown $logdir
        REPLY="the log folder $REPLY does not lie on the volume $point that logdir_mount names"
        return 1
    fi
    # Nor may a symlink on the volume lead off it. The volume is mounted by now, and what does not
    # exist yet is taken as written.
    if [[ $mount != / && ${logdir:P} != "${mount:P}" && ${logdir:P} != "${mount:P}"/* ]]; then
        point=$REPLY
        _tlogger_shown $logdir
        REPLY="the log folder $REPLY leads off the volume $point that logdir_mount names"
        return 1
    fi
    return 0
}

# Check the folder DIR that holds session folders, the log folder or an engagement folder in it,
# as WHAT names it ('log folder' or 'engagement folder'): a real folder, not a symlink, this
# user's and writable, in which neither its group nor others may write, unless the sticky bit
# keeps each entry to its owner; they may read it. Returns 0 when it passes; otherwise sets REPLY
# to the reason and returns 1. Prints and creates nothing. Loads zstat of zsh/stat.
_tlogger_check_dir() {
    emulate -L zsh
    local dir=$1 shown
    local -a st
    _tlogger_shown $dir
    shown="the $2 $REPLY"
    if [[ -L $dir ]]; then
        REPLY="$shown is a symlink"
        return 1
    fi
    if [[ ! -d $dir ]]; then
        REPLY="$shown is not a folder"
        return 1
    fi
    if [[ ! -O $dir ]]; then
        REPLY="$shown belongs to another user"
        return 1
    fi
    if [[ ! -w $dir || ! -x $dir ]]; then
        REPLY="$shown is not writable"
        return 1
    fi
    # Another user who may write in DIR could rename a session folder and put a symlink in its
    # place; the sticky bit keeps each entry to its owner. zstat, loaded alone, reads the mode
    # without a fork and leaves the stat command as it is.
    if ! zmodload -F zsh/stat b:zstat 2> /dev/null ||
        ! zstat -L -A st +mode $dir 2> /dev/null; then
        REPLY="cannot read the mode of $shown"
        return 1
    fi
    if (( (st[1] & 8#022) && (st[1] & 8#1000) == 0 )); then
        REPLY="$shown is writable by its group or by others"
        return 1
    fi
    return 0
}

# Make the checks tlogger start runs before it records, in this order: the kill switches, this
# terminal's state, a terminal, the recorder, a config that cannot be trusted, the volume of
# logdir_mount, the engagement name, logdir (created when missing only if it is the default or
# logdir_mount is set) and who else may write in it, the engagement folder (created when missing)
# and who else may write in it, and the free space and inodes where the session goes; then create
# the session folder and its empty log files, and check that their modes keep them private. Sets
# REPLY to the new folder, or to the reason a check failed and returns 1. Needs _tlogger_cfg filled.
# Creates nothing but a missing logdir and engagement folder until the session folder, which it
# removes again when that folder or a file in it is not private. Loads zstat of zsh/stat.
_tlogger_preflight() {
    emulate -L zsh
    setopt extendedglob
    local logdir=$_tlogger_cfg[logdir] recorder=$_tlogger_cfg[recorder]
    local mount=${_tlogger_cfg[logdir_mount]-} eng=${_tlogger_cfg[engagement]-}
    local min=$_tlogger_cfg[min_free_mb] shown_dir shown_rec help stamp dir f parent
    local -a reply st
    _tlogger_shown $logdir
    shown_dir=$REPLY
    _tlogger_shown $recorder
    shown_rec=$REPLY
    if [[ -n ${TLOGGER_DISABLE-} && $TLOGGER_DISABLE != 0 ]]; then
        REPLY='TLOGGER_DISABLE is set'
        return 1
    fi
    if [[ -e $_tlogger_cfg[config_dir]/disable || -L $_tlogger_cfg[config_dir]/disable ]]; then
        _tlogger_shown $_tlogger_cfg[config_dir]/disable
        REPLY="the kill switch $REPLY exists"
        return 1
    fi
    _tlogger_tty_state
    if [[ $_tlogger_state == REC ]]; then
        REPLY="already recorded, in session ${TLOGGER_SESSION:t}"
        return 1
    fi
    if [[ $_tlogger_state == EXT ]]; then
        REPLY='already recorded, by another script process'
        return 1
    fi
    if [[ ! -t 0 || ! -t 1 ]]; then
        REPLY='this shell has no terminal to record'
        return 1
    fi
    if [[ ! -f $recorder || ! -x $recorder ]]; then
        REPLY="the recorder $shown_rec is missing or not executable"
        return 1
    fi
    help=$($recorder --help < /dev/null 2> /dev/null)
    if [[ $help != *--logging-format* ]]; then
        REPLY="the recorder $shown_rec lacks --logging-format, which util-linux 2.35 and newer have"
        return 1
    fi
    # A config that was not read, or a line that may have meant the log folder, may have turned the
    # guard off or name another folder than the one meant.
    if [[ -n ${_tlogger_cfg[error]-} ]]; then
        REPLY=$_tlogger_cfg[error]
        return 1
    fi
    # The volume guard comes before anything touches logdir, so that nothing is created on the
    # disk beneath a volume that is not mounted. It fails closed on an invalid logdir_mount.
    if [[ -n $mount ]] && ! _tlogger_mount_ok $mount $logdir; then
        return 1
    fi
    # Letters, digits, . _ and -, at most 64 characters, starting with a letter or a digit; not
    # MANIFEST, not PRUNED and not a session name. An invalid name refuses, rather than seal the
    # session into another folder than the one meant.
    if [[ -n $eng && ( $eng != [A-Za-z0-9][A-Za-z0-9._-](#c0,63) || $eng == MANIFEST ||
        $eng == PRUNED || $eng == [0-9](#c8)T[0-9](#c6)Z-[A-Za-z0-9](#c6) ) ]]; then
        REPLY='engagement in the config is not a valid name'
        return 1
    fi
    # Only the default logdir, or one on the volume just found mounted, is created: any other
    # missing logdir may lie under a volume that is not mounted. Created under umask 077, so that
    # every folder mkdir -p makes on the way is private too.
    if [[ ! -e $logdir && ! -L $logdir ]]; then
        if [[ -z $mount && $logdir != "${_tlogger_cfg[default_logdir]-}" ]]; then
            REPLY="the log folder $shown_dir does not exist; mount its volume or create the folder"
            return 1
        fi
        if ! (umask 077 && command mkdir -p -m 700 -- $logdir) 2> /dev/null; then
            REPLY="the log folder $shown_dir cannot be created"
            return 1
        fi
    fi
    if ! _tlogger_check_dir $logdir 'log folder'; then
        return 1
    fi
    # The session folder goes into the engagement folder, created when it is missing and taken as
    # it is when it exists, as when two terminals start at once.
    parent=$logdir
    if [[ -n $eng ]]; then
        parent=${logdir%/}/$eng
        _tlogger_shown $parent
        shown_dir=$REPLY
        if [[ ! -e $parent && ! -L $parent ]] &&
            ! (umask 077 && command mkdir -m 700 -- $parent) 2> /dev/null &&
            [[ ! -e $parent && ! -L $parent ]]; then
            REPLY="the engagement folder $shown_dir cannot be created"
            return 1
        fi
        if ! _tlogger_check_dir $parent 'engagement folder'; then
            return 1
        fi
    fi
    if [[ $min != <-> ]]; then
        min=200
    fi
    if ! _tlogger_df k $parent; then
        _tlogger_say yellow "warning: cannot read the free space in $shown_dir; recording anyway"
    elif (( reply[2] < min * 1024 )); then
        REPLY="less than $min MB free in $shown_dir"
        return 1
    fi
    if _tlogger_df i $parent && (( reply[1] > 0 && reply[2] < 100 )); then
        REPLY="fewer than 100 free inodes in $shown_dir"
        return 1
    fi
    _tlogger_utc stamp '%Y%m%dT%H%M%SZ'
    if ! dir=$(command mktemp -d $parent/$stamp-XXXXXX 2> /dev/null) ||
        [[ $dir != $parent/$stamp-?????? || -L $dir || ! -d $dir ]]; then
        REPLY="cannot create a session folder in $shown_dir"
        return 1
    fi
    # script opens the logs with fopen "w", which keeps the mode of a file that exists, and the
    # recorded shells append their journal to commands.tsv.
    if ! (umask 077 && : >| $dir/output.raw && : >| $dir/timing && : >| $dir/commands.tsv &&
        if [[ $_tlogger_cfg[record_input] == yes ]]; then : >| $dir/input.raw; fi) 2> /dev/null
    then
        _tlogger_drop_empty $dir
        REPLY="cannot create the log files in $shown_dir"
        return 1
    fi
    # A file system without POSIX modes, such as vfat, may give them other modes than 0700 and
    # 0600; no group or other bit may be set.
    for f in $dir $dir/*(DN); do
        if ! zstat -L -A st +mode $f 2> /dev/null || (( st[1] & 8#077 )); then
            _tlogger_drop_empty $dir
            REPLY="cannot keep the session private in $shown_dir"
            return 1
        fi
    done
    REPLY=$dir
}

# Set REPLY to the bin/tlogger of this shell's release, or, when that release is gone, as after two
# upgrades, to the one of the current release beside it. Returns 1 when neither can run; REPLY then
# names the first. Forks nothing.
_tlogger_cli() {
    emulate -L zsh
    REPLY=$_tlogger_release/bin/tlogger
    if [[ -n $_tlogger_release && ! -x $REPLY && ${_tlogger_release:h:t} == releases &&
        -x ${_tlogger_release:h:h}/current/bin/tlogger ]]; then
        REPLY=${_tlogger_release:h:h}/current/bin/tlogger
    fi
    [[ -n $_tlogger_release && -x $REPLY ]]
}

# Seal the session folder DIR, whose recording has just ended or paused, with the seal command
# that _tlogger_cli finds, which prints the session's sum, or why it could not. Says in yellow
# when the session is not fully sealed, and what tries again, and returns 1 then.
_tlogger_seal() {
    emulate -L zsh
    local REPLY
    if ! _tlogger_cli; then
        _tlogger_say yellow "session ${1:t} is not sealed: the tlogger release of this terminal is"\
" gone; install tlogger again, then run tlogger seal ${1:t}"
        return 1
    fi
    if ! $REPLY seal -- $1 < /dev/null; then
        _tlogger_say yellow "session ${1:t} is not fully sealed, for the reason above;"\
" tlogger seal ${1:t} tries again"
        return 1
    fi
}

# Record this terminal, for tlogger start (KIND start) or for autostart (KIND auto): find the zsh
# binary, run the preflight, print the banner, which ends with '; engagement NAME' when the config
# names one, and run the recorder in the foreground, with TZ=UTC0 for its timestamps and SHELL
# set to that binary; then tell how the recording ended from the markers in the session folder,
# never from the exit status or script's own messages, and seal a session that ended or paused
# with _tlogger_seal. Prints the notice of each outcome, but none for a recording that ended and
# was sealed in KIND auto, and the line of the seal. Sets REPLY to ended, unsealed (an end in KIND
# auto whose seal failed), paused, unexpected, failed or refused, and reply to the recorder's exit
# status, empty unless it ran; callers declare both local. Returns 0 when the recording ended or
# was paused, 1 when a check refused it, it failed to start, it ended unexpectedly or it is
# unsealed. Needs _tlogger_cfg filled.
_tlogger_record() {
    emulate -L zsh
    local kind=$1 dir id zsh_bin tzset=0 tzval= eng
    local -i rc
    local -a login
    reply=()
    # The binary this shell runs, so that the recorded shell is the same zsh.
    zsh_bin=${${:-${TLOGGER_PROC:-/proc}/$$/exe}:A}
    if [[ ! -f $zsh_bin || ! -x $zsh_bin ]]; then
        zsh_bin=${commands[zsh]-}
    fi
    if [[ -z $zsh_bin ]]; then
        _tlogger_say red 'NOT recording this terminal: cannot find the zsh binary'
        REPLY=refused
        return 1
    fi
    if ! _tlogger_preflight; then
        _tlogger_say red "NOT recording this terminal: $REPLY"
        REPLY=refused
        return 1
    fi
    dir=$REPLY id=${REPLY:t}
    # After the id, since the id is read up to the first ';'.
    eng=${_tlogger_cfg[engagement]:+; engagement $_tlogger_cfg[engagement]}
    # Only an exported TZ reaches the commands this shell runs, so only that one is passed on.
    if [[ ${(t)TZ} == *export* ]]; then
        tzset=1 tzval=$TZ
    fi
    if [[ $_tlogger_cfg[record_input] == yes ]]; then
        login=(--log-in $dir/input.raw)
        _tlogger_say green "recording session $id; everything typed and shown is saved,"\
" passwords included; tlogger stop pauses$eng"
    else
        _tlogger_say green "recording session $id; everything shown is saved, keystrokes are not;"\
" tlogger stop pauses$eng"
    fi
    TLOGGER_HS=$dir TLOGGER_HS_TZSET=$tzset TLOGGER_HS_TZ=$tzval TZ=UTC0 SHELL=$zsh_bin \
        $_tlogger_cfg[recorder] --quiet --flush --return --logging-format advanced \
        --log-timing $dir/timing $login --log-out $dir/output.raw
    rc=$?
    reply=($rc)
    # A marker counts only with its line in it.
    if [[ -s $dir/started ]]; then
        if [[ -s $dir/stop-requested ]]; then
            _tlogger_say plain 'recording paused; this terminal is NOT recorded; tlogger start resumes in a new session'
            _tlogger_seal $dir
            REPLY=paused
            return 0
        fi
        if [[ -s $dir/exited ]]; then
            if [[ $kind != auto ]]; then
                _tlogger_say plain 'recording ended; this terminal is NOT recorded'
            fi
            # The window of an auto terminal would close before its reason can be read.
            if ! _tlogger_seal $dir && [[ $kind == auto ]]; then
                _tlogger_say yellow 'recording ended, and its seal failed;'\
' this terminal stays open and is NOT recorded'
                REPLY=unsealed
                return 1
            fi
            REPLY=ended
            return 0
        fi
        _tlogger_say yellow "recording ended unexpectedly; session $id kept, not sealed;"\
" tlogger seal $id seals it"
        REPLY=unexpected
        return 1
    fi
    if _tlogger_drop_empty $dir; then
        _tlogger_say red 'recording failed to start'
    else
        _tlogger_say red "recording failed to start; session $id kept"
    fi
    REPLY=failed
    return 1
}

# tlogger start: read the config again and record this terminal with _tlogger_record. The
# terminal always stays open, in auto mode too: the end of the recording returns to this shell's
# prompt. Returns 0 when the recording was paused or ended, 1 when a check refused it, it failed to
# start or it ended unexpectedly.
_tlogger_start() {
    emulate -L zsh
    local REPLY
    local -a reply
    _tlogger_load_config
    _tlogger_record start
}

# tlogger stop: pause the recording. Works only in the main recorded shell, outside a subshell
# and with no running or suspended job: writes stop-requested and returns 0, and tlogger then
# exits that shell, which ends script and hands the terminal back to the shell that ran tlogger
# start. Elsewhere it says why and returns 1.
_tlogger_stop() {
    emulate -L zsh
    local stamp
    local -a live
    if (( ZSH_SUBSHELL )); then
        _tlogger_say plain 'tlogger stop does not work in a subshell; run it outside the ( ), in the main shell'
        return 1
    fi
    _tlogger_tty_state
    if [[ $_tlogger_state == NOREC ]]; then
        _tlogger_say plain 'this terminal is NOT recorded; there is nothing to stop'
        return 1
    fi
    if [[ $_tlogger_state == EXT ]]; then
        _tlogger_say plain 'this terminal is recorded by another script process, which tlogger stop does not end'
        return 1
    fi
    if [[ -z $_tlogger_main ]]; then
        _tlogger_say plain "this is a nested shell in session ${TLOGGER_SESSION:t}; type exit to leave it, then run tlogger stop in the main shell"
        return 1
    fi
    live=(${${(v)jobstates}:#done*})
    if (( $#live )); then
        _tlogger_say plain "this shell has $#live job(s); end or disown them, then run tlogger stop again"
        return 1
    fi
    _tlogger_utc stamp '%Y-%m-%dT%H:%M:%SZ'
    if ! _tlogger_write_new $_tlogger_main/stop-requested $stamp; then
        _tlogger_say red "cannot write the stop marker in session ${_tlogger_main:t}; the recording goes on"
        return 1
    fi
}

# tlogger status: print on stdout the plugin version, this terminal's state, its session, the
# config values mode, logdir (in the ~ form), engagement (none when there is none), record_input,
# prompt and stamp, and the VPN list, shown as none when it is empty and as off when
# stamp_vpn=off. Config warnings go to stderr.
_tlogger_status() {
    emulate -L zsh
    local REPLY version=unknown state session=none vpn=off
    _tlogger_load_config
    _tlogger_tty_state
    if [[ $_tlogger_cfg[stamp_vpn] == on ]]; then
        _tlogger_vpn_update
        vpn=${_tlogger_vpn:-none}
    fi
    if [[ -r $_tlogger_release/VERSION ]]; then
        IFS= read -r version < $_tlogger_release/VERSION || :
    fi
    case $_tlogger_state in
        REC) state="REC ${TLOGGER_SESSION:t}" session=${TLOGGER_SESSION:t} ;;
        EXT) state='EXT, recorded by another script process' ;;
        *) state='NOREC, this terminal is NOT recorded' ;;
    esac
    _tlogger_shown $_tlogger_cfg[logdir]
    print -r -- "tlogger plugin ${version:-unknown}"
    printf '  %-13s %s\n' state: "$state" session: "$session" mode: "$_tlogger_cfg[mode]" \
        logdir: "$REPLY" engagement: "${_tlogger_cfg[engagement]:-none}" \
        record_input: "$_tlogger_cfg[record_input]" \
        prompt: "$_tlogger_cfg[prompt]" stamp: "$_tlogger_cfg[stamp]" vpn: "$vpn"
}

# zshexit hook: in the main recorded shell, write exited into the session folder, so that the
# shell that ran tlogger start can tell an exit from a crash. Only while the recorder is still
# this shell's parent and the recorded terminal still its own: zsh runs the hook on a hangup too,
# and a hangup, such as the death of the recorder, takes the terminal away, so that stat then
# shows tty_nr 0 and the session counts as ended unexpectedly. Does nothing in any other shell.
# It calls no shell function, only builtins, and so repeats what _tlogger_stat, _tlogger_utc and
# _tlogger_write_new do: after an exit from inside nested functions, zsh runs the hook with that
# exit still pending, and the first function the hook called would make the hook return early.
_tlogger_zshexit() {
    emulate -L zsh
    local line stamp fd
    local -a rec f
    local -i rc
    if [[ -z ${_tlogger_main-} ]] || (( ZSH_SUBSHELL )); then
        return 0
    fi
    { rec=(${(s: :)"$(<$_tlogger_main/recorder)"}); } 2> /dev/null
    { line=$(<${TLOGGER_PROC:-/proc}/$$/stat); } 2> /dev/null
    # The fields after the last ')' of stat: the ppid is the second of them, tty_nr the fifth.
    f=(${(s: :)${line##*\)}})
    if [[ $line != *'('*')'* || $#rec != 4 || $f[2] != "$rec[1]" || $f[5] != "$rec[4]" ]]; then
        return 0
    fi
    local -x TZ=UTC0
    strftime -s stamp '%Y-%m-%dT%H:%M:%SZ' $EPOCHSECONDS
    if ! sysopen -w -o creat,excl,nofollow,cloexec -m 600 -u fd $_tlogger_main/exited 2> /dev/null; then
        return 0
    fi
    {
        print -r -u $fd -- $stamp 2> /dev/null
        rc=$?
    } always {
        exec {fd}>&-
    }
    # Only a full disk or an I/O error gets here; no empty marker may stay behind.
    if (( rc )); then
        command rm -f -- $_tlogger_main/exited 2> /dev/null
    fi
    return 0
}

# Set _tlogger_vpn to the VPN list: each counted interface in name order, followed by its address
# when ip shows one, as in 'tun0 192.0.2.10 wg0 198.51.100.7'; the names alone without ip or
# without addresses; empty when no interface counts. An interface counts when <sysfs>/class/net
# holds it, sysfs being TLOGGER_SYSFS (default /sys), and its name matches a vpn_ifaces pattern
# and ^[A-Za-z0-9_.:-]{1,15}$; any other name is skipped, and no name is ever run. Its address is
# its first IPv4 address without the prefix length, else its first IPv6 address, and counts only
# when it holds address characters alone. The list is a cache: ip (_tlogger_ip, never looked up in
# PATH) runs once, and only when the counted names and their ifindex files differ from
# _tlogger_vpn_key or 60 seconds have passed since _tlogger_vpn_time, never while no interface
# counts. When ip ran and showed no address for a counted interface, _tlogger_vpn_time goes 55
# seconds back, so that ip runs again 5 seconds later, and no sooner. Reads sysfs without a fork
# and prints nothing. Needs _tlogger_cfg filled.
_tlogger_vpn_update() {
    emulate -L zsh
    setopt extendedglob
    local net=${TLOGGER_SYSFS:-/sys}/class/net name pat idx key= out= line addr IFS=$' \t\n'
    local -a pats counted words
    local -A v4 v6
    local -i now=$EPOCHSECONDS
    pats=(${(s: :)_tlogger_cfg[vpn_ifaces]})
    for name in $net/*(DN:t); do
        if [[ $name != [A-Za-z0-9_.:-](#c1,15) ]]; then
            continue
        fi
        for pat in $pats; do
            if [[ $name == ${~pat} ]]; then
                idx=
                { idx=$(<$net/$name/ifindex); } 2> /dev/null
                counted+=($name)
                key+="$name/$idx "
                break
            fi
        done
    done
    if [[ $key == "${_tlogger_vpn_key-}" ]] &&
        (( now - _tlogger_vpn_time < 60 && now >= _tlogger_vpn_time )); then
        return 0
    fi
    _tlogger_vpn_key=$key _tlogger_vpn_time=$now _tlogger_vpn=
    if (( $#counted == 0 )); then
        return 0
    fi
    if [[ -n ${_tlogger_ip-} ]]; then
        out=$($_tlogger_ip -o addr show < /dev/null 2> /dev/null)
    fi
    # One line per address: '<index>: <name>    inet <address>/<length> ...', or inet6.
    for line in ${(f)out}; do
        words=(${=line})
        name=${${words[2]-}%%@*}
        addr=${${words[4]-}%%/*}
        if [[ -z $name ]] || (( ! ${counted[(Ie)$name]} )); then
            continue
        fi
        if [[ ${words[3]-} == inet && -z ${v4[$name]-} &&
            $addr == [0-9](#c1,3).[0-9](#c1,3).[0-9](#c1,3).[0-9](#c1,3) ]]; then
            v4[$name]=$addr
        elif [[ ${words[3]-} == inet6 && -z ${v6[$name]-} && $addr == *:* &&
            $addr == [0-9A-Fa-f:.](#c2,45) ]]; then
            v6[$name]=$addr
        fi
    done
    for name in $counted; do
        addr=${v4[$name]:-${v6[$name]-}}
        _tlogger_vpn+="${_tlogger_vpn:+ }$name${addr:+ $addr}"
        # A tunnel that has just come up may get its address a moment after the prompt returns;
        # without ip there is no address to wait for.
        if [[ -z $addr && -n ${_tlogger_ip-} ]]; then
            _tlogger_vpn_time=$(( now - 55 ))
        fi
    done
}

# Set REPLY to the prompt text of the segment: '[TIME] [VPN] [STATE]', each field in brackets of
# its own, the time yellow, the VPN field magenta and the state green for REC, red for NOREC and
# cyan for EXT, as zsh's %F and %f give them, so that the prompt keeps its width; without the VPN
# field when VPN is empty. Every % in a field is doubled, so that prompt expansion shows it as it
# is. NO_COLOR set and not empty leaves every colour out.
_tlogger_prompt_text() {
    emulate -L zsh
    local -a fields colours
    local state=$3 i
    fields=("${1//[%]/%%}")
    colours=(yellow)
    if [[ -n $2 ]]; then
        fields+=("${2//[%]/%%}")
        colours+=(magenta)
    fi
    fields+=("${state//[%]/%%}")
    case $state in
        REC) colours+=(green) ;;
        NOREC) colours+=(red) ;;
        *) colours+=(cyan) ;;
    esac
    REPLY=
    for i in {1..$#fields}; do
        if [[ -z ${NO_COLOR-} ]]; then
            REPLY+="${REPLY:+ }[%F{$colours[i]}$fields[i]%f]"
        else
            REPLY+="${REPLY:+ }[$fields[i]]"
        fi
    done
}

# Put the prompt text TEXT, which _tlogger_prompt_text builds, into PROMPT, as _tlogger_precmd
# does before every prompt. First remove the text added last time, which _tlogger_seg keeps, where
# PROMPT still holds it; then, unless prompt=off, insert ' TEXT' before the first newline of
# PROMPT, at the end of its first line, or 'TEXT ' in front of a PROMPT without one, and keep the
# inserted text in _tlogger_seg. Never replaces PROMPT wholesale, and leaves a read-only PROMPT and
# every other prompt parameter as they are.
_tlogger_prompt() {
    emulate -L zsh
    local text=$1
    if [[ ${(t)PROMPT} == *readonly* ]]; then
        return 0
    fi
    if [[ -n ${_tlogger_seg-} && $PROMPT == *"$_tlogger_seg"* ]]; then
        PROMPT=${PROMPT/"$_tlogger_seg"}
    fi
    _tlogger_seg=
    if [[ ${_tlogger_cfg[prompt]-} == off ]]; then
        return 0
    fi
    if [[ $PROMPT == *$'\n'* ]]; then
        text=" $text"
        PROMPT=${PROMPT%%$'\n'*}$text$'\n'${PROMPT#*$'\n'}
    else
        text="$text "
        PROMPT=$text$PROMPT
    fi
    _tlogger_seg=$text
}

# preexec hook: zsh runs it as each command line starts, with what the user typed, a short form
# and the full text as its arguments. Acts only in a REC shell (_tlogger_state REC and
# TLOGGER_SESSION set), nested ones included: appends the S line for ${1:-$3} to the journal and
# keeps the session folder in _tlogger_cmd for the E line of _tlogger_precmd. With stderr a
# terminal it then writes the stamp there: stamp=on prints '-- <UTC> <vpn> REC', dim while
# NO_COLOR is empty; stamp=hidden, the default, writes '<UTC> <vpn>' as the OSC 7711 string
# 'ESC ] 7711 ; tlogger-stamp <UTC> <vpn> ST', which terminals do not show but script records,
# and which render turns into the same line; stamp=off writes nothing. <vpn> is left out, with its
# space, when the list is empty or stamp_vpn=off. A journal it cannot write stays silent. Forks
# only for ip, at the rate _tlogger_vpn_update keeps.
_tlogger_preexec() {
    emulate -L zsh
    local utc vpn= on= off=
    local -a f
    local -i now=$EPOCHSECONDS
    if [[ ${_tlogger_state-} != REC || -z ${TLOGGER_SESSION-} ]]; then
        return 0
    fi
    if [[ ${_tlogger_cfg[stamp_vpn]-} == on ]]; then
        _tlogger_vpn_update
        vpn=$_tlogger_vpn
    fi
    _tlogger_utc utc '%Y-%m-%dT%H:%M:%SZ' $now
    f=(S $now $utc $$ ${(q+)PWD} ${vpn:--} ${(q+)${1:-$3}})
    _tlogger_append $TLOGGER_SESSION/commands.tsv ${(pj:\t:)f}
    _tlogger_cmd=$TLOGGER_SESSION
    if [[ ! -t 2 ]]; then
        return 0
    fi
    case ${_tlogger_cfg[stamp]-} in
        on)
            if [[ -z ${NO_COLOR-} ]]; then
                on=$'\e[2m' off=$'\e[0m'
            fi
            print -ru2 -- "$on-- $utc${vpn:+ $vpn} REC$off"
            ;;
        hidden)
            print -nru2 -- $'\e]7711;tlogger-stamp '"$utc${vpn:+ $vpn}"$'\e\\'
            ;;
    esac
}

# precmd hook: zsh runs it before every prompt, after a precmd function such as Kali's. It reads
# $? first. zsh hands each hook function the status of the user's command: callhookfunc
# (Src/utils.c) runs each one through doshfunc (Src/exec.c) with noreturnval set, which saves
# lastval before the function and restores it after, so the status Kali's precmd() ends with does
# not count. Then appends the E line of the command that _tlogger_preexec journaled, if any;
# works out this terminal's state again with _tlogger_tty_state; in a REC shell checks the free
# space of the session at most every 300 seconds (_tlogger_df_time) and below min_free_mb warns
# in yellow; exports the segment '[<UTC> <vpn> <state>]' as TLOGGER_SEGMENT, plain, without
# <vpn> when the list is empty or stamp_vpn=off; and puts the prompt text of the same time, VPN
# list and state into PROMPT with _tlogger_prompt_text and _tlogger_prompt: the time as
# '<YYYY-MM-DD HH:MM:SS> UTC', or as in the segment with prompt_time=iso, and the VPN field as
# 'no vpn' when the list is empty, or not at all with stamp_vpn=off. Prints nothing else, and
# forks only for df and ip, at their rates.
_tlogger_precmd() {
    local -i st=$?
    emulate -L zsh
    local REPLY utc shown vpn= field= min where
    local -a reply f
    local -i now=$EPOCHSECONDS
    if [[ -n ${_tlogger_cmd-} ]]; then
        f=(E $now $$ $st)
        _tlogger_append $_tlogger_cmd/commands.tsv ${(pj:\t:)f}
        _tlogger_cmd=
    fi
    _tlogger_tty_state
    if [[ $_tlogger_state == REC && -n ${TLOGGER_SESSION-} ]] &&
        (( now - _tlogger_df_time >= 300 || now < _tlogger_df_time )); then
        _tlogger_df_time=$now
        min=${_tlogger_cfg[min_free_mb]-}
        if [[ $min != <-> ]]; then
            min=200
        fi
        # _tlogger_df forks df, which the 300 seconds keep rare.
        if _tlogger_df k $TLOGGER_SESSION && (( reply[2] < min * 1024 )); then
            # The folder that holds the session: the log folder, or an engagement folder in it.
            where=${_tlogger_cfg[logdir]-}
            if [[ -n $where && ${TLOGGER_SESSION:h:h} == "$where" ]]; then
                where=${TLOGGER_SESSION:h}
            fi
            _tlogger_shown $where
            _tlogger_say yellow "warning: less than $min MB free in $REPLY; the recording goes on"
        fi
    fi
    if [[ ${_tlogger_cfg[stamp_vpn]-} == on ]]; then
        _tlogger_vpn_update
        vpn=$_tlogger_vpn
        field=${vpn:-no vpn}
    fi
    _tlogger_utc utc '%Y-%m-%dT%H:%M:%SZ' $now
    export TLOGGER_SEGMENT="[$utc${vpn:+ $vpn} $_tlogger_state]"
    if [[ ${_tlogger_cfg[prompt_time]-} == iso ]]; then
        shown=$utc
    else
        _tlogger_utc shown '%Y-%m-%d %H:%M:%S UTC' $now
    fi
    _tlogger_prompt_text "$shown" "$field" "$_tlogger_state"
    _tlogger_prompt "$REPLY"
}

# In a shell that script started for a recording, restore TZ and unset TLOGGER_HS* before
# anything can fail, so that no failure leaves them to this shell and its children, and keep the
# session folder that TLOGGER_HS named in _tlogger_hs, empty in every other shell, so that
# autostart never runs in a shell that a recorder started. Then load the zsh modules and
# lib/config.zsh, read the config, run the handshake there, work out this terminal's state, pick
# ip, reset the caches of the hooks and add the zshexit, precmd and preexec hooks, in that order.
# Runs once, when the plugin is sourced. Returns 0, or prints one warning and returns 1, with no
# hook added, when a module or lib/config.zsh is missing.
_tlogger_init() {
    emulate -L zsh
    local REPLY hs=${TLOGGER_HS-} ip
    local -a ips
    # TLOGGER_HS_TZSET is 1 when TZ was exported outside the recording, and 0 when it was not.
    if [[ -n $hs ]]; then
        case ${TLOGGER_HS_TZSET-} in
            1) export TZ=${TLOGGER_HS_TZ-} ;;
            0) unset TZ ;;
        esac
    fi
    unset TLOGGER_HS TLOGGER_HS_TZSET TLOGGER_HS_TZ
    typeset -g _tlogger_hs=$hs
    if ! zmodload zsh/datetime zsh/system zsh/parameter 2> /dev/null; then
        _tlogger_say plain 'warning: zsh lacks the zsh/datetime, zsh/system or zsh/parameter module; tlogger cannot record in this terminal'
        return 1
    fi
    # zsh would name a damaged file in full in its parse error; the warning names it with ~.
    if [[ ! -f $_tlogger_release/lib/config.zsh ]] ||
        ! source $_tlogger_release/lib/config.zsh 2> /dev/null ||
        (( ! ${+functions[_tlogger_load_config]} )); then
        _tlogger_shown $_tlogger_release/lib/config.zsh
        _tlogger_say plain "warning: $REPLY is missing or broken; tlogger cannot record in this terminal"
        return 1
    fi
    _tlogger_load_config
    if [[ -n $hs ]]; then
        _tlogger_handshake $hs
    fi
    _tlogger_tty_state
    # ip comes from a fixed list of absolute paths, never from PATH; TLOGGER_IP, for the tests,
    # replaces the list.
    ips=(/usr/sbin/ip /sbin/ip /usr/bin/ip)
    if [[ -n ${TLOGGER_IP-} ]]; then
        ips=($TLOGGER_IP)
    fi
    typeset -g _tlogger_ip=
    for ip in $ips; do
        if [[ $ip == /* && -f $ip && -x $ip ]]; then
            _tlogger_ip=$ip
            break
        fi
    done
    # The state of the hooks: the VPN cache, the session of the command whose E line is due, the
    # text last put into PROMPT and the time of the last free-space check, which puts the first
    # one 300 seconds after the start. When the plugin is sourced again, as by 'source ~/.zshrc',
    # _tlogger_cmd and _tlogger_seg keep their values, so that the E line of that command still
    # comes and the segment PROMPT may still hold is replaced, not doubled.
    typeset -g _tlogger_vpn= _tlogger_vpn_key= _tlogger_cmd=${_tlogger_cmd-}
    typeset -g _tlogger_seg=${_tlogger_seg-}
    typeset -gi _tlogger_vpn_time=0 _tlogger_df_time=$EPOCHSECONDS
    # add-zsh-hook leaves hooks of others as they are, and zsh runs a precmd function, such as
    # Kali's, before the functions in precmd_functions.
    autoload -Uz add-zsh-hook
    if ! add-zsh-hook zshexit _tlogger_zshexit 2> /dev/null; then
        typeset -ga zshexit_functions
        zshexit_functions=(${zshexit_functions:#_tlogger_zshexit} _tlogger_zshexit)
    fi
    if ! add-zsh-hook precmd _tlogger_precmd 2> /dev/null; then
        typeset -ga precmd_functions
        precmd_functions=(${precmd_functions:#_tlogger_precmd} _tlogger_precmd)
    fi
    if ! add-zsh-hook preexec _tlogger_preexec 2> /dev/null; then
        typeset -ga preexec_functions
        preexec_functions=(${preexec_functions:#_tlogger_preexec} _tlogger_preexec)
    fi
    return 0
}

# Set REPLY to the first reason autostart does not run in this shell, or to empty when it runs.
# The checks run in this order, which is part of the contract: the mode is not auto, a TLOGGER_MODE
# preset included; ZSH_EXECUTION_STRING is set, as zsh -c and IDE probes set it;
# VSCODE_RESOLVING_ENVIRONMENT, or ASCIINEMA_REC or ASCIINEMA_SESSION, is not empty; an SSH login
# with record_ssh=no; a tmux pane with record_tmux=no; a shell that is not interactive or lacks a
# terminal on stdin or stdout; a terminal that is REC or EXT already, or a shell that a recorder
# started (_tlogger_hs). Only the last two checks need a terminal. Prints nothing and forks
# nothing; needs _tlogger_cfg filled. The last check runs _tlogger_tty_state.
_tlogger_autostart_why() {
    emulate -L zsh
    REPLY=
    if [[ ${_tlogger_cfg[mode]-} != auto ]]; then
        REPLY='the mode is not auto'
    elif (( ${+ZSH_EXECUTION_STRING} )); then
        REPLY='ZSH_EXECUTION_STRING is set'
    elif [[ -n ${VSCODE_RESOLVING_ENVIRONMENT-} ]]; then
        REPLY='VSCODE_RESOLVING_ENVIRONMENT is set'
    elif [[ -n ${ASCIINEMA_REC-} || -n ${ASCIINEMA_SESSION-} ]]; then
        REPLY='ASCIINEMA_REC or ASCIINEMA_SESSION is set'
    elif [[ ( -n ${SSH_CONNECTION-} || -n ${SSH_TTY-} ) && ${_tlogger_cfg[record_ssh]-} == no ]]; then
        REPLY='an SSH login, and record_ssh is no'
    elif [[ -n ${TMUX-} && ${_tlogger_cfg[record_tmux]-} == no ]]; then
        REPLY='a tmux pane, and record_tmux is no'
    elif [[ ! -o interactive || ! -t 0 || ! -t 1 ]]; then
        REPLY='not an interactive shell on a terminal'
    else
        _tlogger_tty_state
        if [[ $_tlogger_state == REC ]]; then
            REPLY="already recorded, in session ${TLOGGER_SESSION:t}"
        elif [[ $_tlogger_state == EXT ]]; then
            REPLY='already recorded, by another script process'
        elif [[ -n ${_tlogger_hs-} ]]; then
            # A recorder whose handshake failed and that zsh cannot see as script, such as one
            # under another name; recording here would nest recorders without end.
            REPLY='a recorder started this shell, and its handshake failed'
        fi
    fi
}

# Autostart: record this new terminal with _tlogger_record, as tlogger start does, unless
# _tlogger_autostart_why finds a reason not to, in which case it does nothing and prints nothing. A
# recording that ended, started and exited without stop-requested, exits this shell with the
# recorder's exit status, so that the window closes, and prints only the line of the seal. After a
# pause or a failure, a failed seal among them, whose notices _tlogger_record prints, it returns 0,
# and the rest of the rc loads in an ordinary NOREC shell. The exit runs here, one function deep,
# for the reason tlogger gives for its own. Called once, by the plugin's last lines, after
# _tlogger_init succeeded.
_tlogger_autostart() {
    emulate -L zsh
    local REPLY
    local -a reply
    _tlogger_autostart_why
    if [[ -n $REPLY ]]; then
        return 0
    fi
    if _tlogger_record auto && [[ $REPLY == ended ]]; then
        builtin exit $reply[1]
    fi
    return 0
}

# tlogger: start, stop and status run in this shell and take no arguments; every other
# subcommand runs the bin/tlogger of _tlogger_cli with the same arguments and returns its status.
# The function keyword keeps an alias named tlogger from changing this definition.
function tlogger {
    # Confines option changes to this function; the shell's own options stay as they are.
    emulate -L zsh
    local REPLY
    case ${1-} in
        start | stop | status)
            if (( $# > 1 )); then
                _tlogger_say plain "$1 takes no arguments"
                return 2
            fi
            if (( ! ${+functions[_tlogger_load_config]} )) || ! zmodload -e zsh/datetime ||
                ! zmodload -e zsh/system; then
                _tlogger_say plain 'the plugin did not load completely; open a new terminal'
                return 1
            fi
            if [[ $1 == stop ]]; then
                # The exit runs here, one function deep: after an exit from deeper down, zsh runs
                # every zshexit hook with that exit pending, which cuts the hooks short.
                _tlogger_stop || return 1
                builtin exit 0
            fi
            _tlogger_$1
            return
            ;;
    esac
    if ! _tlogger_cli; then
        _tlogger_shown ${_tlogger_release:-the release folder}
        _tlogger_say plain "$REPLY/bin/tlogger is missing; run tlogger install from a checkout"
        return 1
    fi
    "$REPLY" "$@"
}

# Loading never ends the rc early: an error inside _tlogger_init or the autostart is caught here
# and reported in one warning, and the rest of the rc runs as usual. Only an autostarted recording
# that ended normally ends this shell, from inside _tlogger_autostart. history_timestamps=yes sets
# extended_history here, outside every function, so that it outlasts the plugin's emulate -L; it
# is the only option the plugin sets for the shell.
{
    if _tlogger_init; then
        if [[ ${_tlogger_cfg[history_timestamps]-} == yes ]]; then
            setopt extended_history
        fi
        _tlogger_autostart
    fi
} always {
    if (( TRY_BLOCK_ERROR )); then
        TRY_BLOCK_ERROR=0
        print -ru2 -- 'tlogger: warning: the plugin hit an error while loading; recording may not work in this terminal'
    fi
}
