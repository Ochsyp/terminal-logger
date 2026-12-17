# Settings, refusals and checks

This page covers how to set tlogger up: the mode, the config file and where the logs go. It also
lists what makes a recording refuse, how `tlogger doctor` checks the log folder, and the exit
status of every command.

- [Modes](#modes): auto or manual, and `tlogger mode`.
- [The config file](#the-config-file): the keys, the `TLOGGER_<KEY>` overrides and invalid values.
- [Kill switches and refusals](#kill-switches-and-refusals): what a recording checks first.
- [Where the logs go](#where-the-logs-go): secrets in cleartext, LUKS and `logdir_mount`.
- [Checking the log folder](#checking-the-log-folder): `tlogger doctor`.
- [Exit status](#exit-status): what each exit status means.

## Modes

| Mode | What it records |
|---|---|
| `auto` | Every new terminal, as its shell starts, as [Auto mode](recording.md#auto-mode) describes |
| `manual` | Only on `tlogger start` |

The `tlogger mode` command:

- `tlogger mode` prints the mode in the config, and `manual` when the config names none.
- `tlogger mode auto` and `tlogger mode manual` set it for the terminals opened afterwards.
- `tlogger mode auto` first runs the smoke test that `install` runs. When the test fails, it
  leaves the config as it is.

They change only the `mode=` line, or add one, and keep every other byte of the config. They write
it with mode 0600 through a temp file that replaces it in one rename.

## The config file

`~/.config/tlogger/config` holds `key=value` lines and `#` comments. tlogger reads it as data and
never runs it.

- No space may stand before a key, or between it and the `=`.
- Each key may appear once.
- `install` writes a `mode=` and a `logdir=` line into a new config. Change the `logdir=` line
  rather than add another.

| Key | Values | Default |
|---|---|---|
| `mode` | `auto` or `manual` | `manual` |
| `logdir` | An absolute path; the logs there hold passwords in cleartext, see [Where the logs go](#where-the-logs-go) | `~/.local/state/tlogger/sessions` |
| `logdir_mount` | The absolute path where the volume that holds the log folder is mounted; empty for no such check (see below) | empty |
| `engagement` | The name of the engagement, as [Engagements](recording.md#engagements) describes; empty for none | empty |
| `record_input` | `yes`, or `no` to write no `input.raw` | `yes` |
| `min_free_mb` | The free space in MB that a recording needs in the log folder | `200` |
| `record_ssh` | `yes`, or `no` so that an SSH login does not record itself in auto mode | `yes` |
| `record_tmux` | `yes`, or `no` so that a tmux pane does not record itself in auto mode | `yes` |
| `prompt` | `on`, or `off` for no segment in the prompt | `on` |
| `prompt_time` | `readable` for the time as `2026-11-11 10:00:00 UTC` in the prompt, or `iso` for `2026-11-11T10:00:00Z` | `readable` |
| `stamp` | `hidden`, `on` or `off` (see below) | `hidden` |
| `stamp_vpn` | `on`, or `off` to keep the VPN list out of the stamps, the segment, the journal and `tlogger status` | `on` |
| `vpn_ifaces` | The patterns of the VPN interface names, separated by spaces or commas (see below) | `tun* wg* tap*` |
| `history_timestamps` | `yes` to turn on zsh's `extended_history` | `no` |

Details of three keys:

- `logdir_mount`: with it set, a recording refuses while that volume is not mounted, or does not
  hold the log folder. [Where the logs go](#where-the-logs-go) says why.
- `stamp`: `hidden` keeps a stamp in the recording, not on the screen, as each recorded command
  starts. `on` prints it on the screen as well. `off` writes none.
- `vpn_ifaces`: each pattern is made of letters, digits, `_`, `.`, `-` and the wildcard `*`.

### Overrides from the environment

An exported `TLOGGER_<KEY>` variable, such as `TLOGGER_LOGDIR=/srv/evidence` or
`TLOGGER_PROMPT=off`, wins over the file. It applies in that shell and in every shell it starts,
but only to these:

- the recording;
- the prompt;
- `tlogger status`.

The other commands take the log folder and the engagement from the file. `list`, `seal --all`,
`verify --all`, `archive`, `prune`, `doctor` and a command given a session id always use the
config's log folder, even when `TLOGGER_LOGDIR` is set. When the two differ, they say so on stderr;
`doctor` does whenever it is set. To reach a session in the `TLOGGER_LOGDIR` folder, give its path.

### Invalid values

For a recording:

- an invalid value gets its default and one warning;
- a line that is not `key=value` is ignored with a warning;
- a second line of a key is ignored with a warning.

These faults refuse the recording instead, since a check that turned itself off, or a session in
the wrong folder, would go unnoticed:

- an invalid value of `logdir_mount` or `engagement`;
- a config that is a symlink, not a regular file, another user's or unreadable, or that lies in a
  folder you cannot search;
- a line that is not `key=value` and names `logdir`, `logdir_mount` or `engagement` in any case,
  such as `logdir_mount = /srv/work`;
- a second line of one of these three keys with another value.

The red notice names the fault. For the last three it also names the file, and the line if there
is one. When a bad line stops recordings, its warning says so.

If tlogger cannot trust the config (a symlink, not a regular file, another user's, unreadable, or
in a folder you cannot search), it ignores the file and uses the defaults. The mode is then
manual, so new terminals do not record; each shows a warning.

### Stricter commands

Other commands are stricter. These faults are an error for them:

- an invalid `mode`, `logdir`, `logdir_mount` or `engagement`;
- a line that is not `key=value`;
- a repeated key;
- a config that is a symlink, not a regular file, another user's or unreadable, or that lies in a
  folder you cannot search.

The commands:

- `install`, `mode`, `engagement`, `list`, `archive`, `archive --verify`, `prune` and `discard`;
- `seal`, `verify`, `render`, `show` and `replay` with a session id, with `--all` or with neither;
- `status` outside a plugin shell.

They exit 1 and name the error until you fix it. [Engagements](recording.md#engagements) has the one exception.

### The recorder key

The config also takes `recorder`, the path of the `script` binary. It exists for the tests; see
[the test suite](https://github.com/Ochsyp/terminal-logger/blob/main/docs/development.md#the-test-suite).

### Terminal profiles

The exported variables give a terminal profile a policy of its own. Set them in the environment
that the profile, or the launcher that opens it, gives the shell. For example, start it with
`env TLOGGER_MODE=manual qterminal`, or write that after `Exec=` in a desktop entry.

| Variable | Effect on the terminals of that profile |
|---|---|
| `TLOGGER_MODE=manual` | They record only on request |
| `TLOGGER_RECORD_SSH=no` | Acts as the `record_ssh` key does |
| `TLOGGER_RECORD_TMUX=no` | Acts as the `record_tmux` key does |
| `TLOGGER_DISABLE=1` | They do not record at all |

In a terminal where `TLOGGER_MODE` is set, `tlogger mode` notes that it wins over the config there.
To check a new terminal, run `tlogger status` in it: it shows `mode:` as `manual` and `state:` as
`NOREC, this terminal is NOT recorded`.

A terminal program that hands new windows to a copy of it that already runs may not pass the
variable on. Then use `tlogger mode manual`, as [Pause for anything private](guide.md#pause-for-anything-private) says.

## Kill switches and refusals

Two kill switches stop `tlogger start` and, in auto mode, the recording of each new terminal:

- `TLOGGER_DISABLE=1` in the environment;
- a file named `disable` in `~/.config/tlogger`.

In auto mode the new terminal then shows the red notice below as it opens.

Before it records, a recording also checks:

- that nothing records the terminal already;
- that `/usr/bin/script` is util-linux 2.35 or newer;
- that the config has none of the faults that refuse a recording in
  [Invalid values](#invalid-values);
- with `logdir_mount` set, the volume (see the list below);
- that the log folder exists (see the list below);
- that the log folder is a folder of yours, not a symlink, that you can write in;
- that its group and other users cannot write in the log folder, unless its sticky bit is set;
- with an engagement set, that its name is valid, and the same folder checks on the engagement
  folder, which is created with mode 0700 when it is missing;
- that the folder that takes the session has at least `min_free_mb` MB and 100 inodes free.

With `logdir_mount` set, the volume checks are:

- that a volume is mounted there, and that no later mount hides it;
- that it is not an automount point that waits to be opened;
- that the log folder is that mount point or lies inside it;
- that the log folder's path has no `.` or `..`, and no symlink that leads off the volume.

A missing log folder:

- is created, with mode 0700, when it is the default one and `logdir_mount` is not set;
- is created too when it lies on the volume of `logdir_mount`, just found mounted;
- is refused in every other case, for example the default folder when `logdir_mount` is set and
  its volume is not mounted.

It also refuses when the new session folder or its files do not keep their private modes. This
happens on a file system without POSIX modes, such as vfat.

When a check fails, it prints a red `tlogger: NOT recording this terminal: <reason>`. It records
nothing and leaves the shell as it was. The reasons of the checks on the config, the volume and the
engagement read:

```text
tlogger: NOT recording this terminal: ~/.config/tlogger/config is a symlink or not a regular file; no setting of it counts until that is fixed
tlogger: NOT recording this terminal: ~/.config/tlogger/config line 4 is not a key=value line; write it as logdir_mount=VALUE, with no space before the key or the =
tlogger: NOT recording this terminal: ~/.config/tlogger/config line 5 sets logdir_mount again, to another value; keep one line
tlogger: NOT recording this terminal: the volume /srv/work of the log folder is not mounted
tlogger: NOT recording this terminal: the volume /srv/work of the log folder is hidden by another mount
tlogger: NOT recording this terminal: cannot tell whether the volume /srv/work of the log folder is hidden by another mount
tlogger: NOT recording this terminal: the volume /srv/work of the log folder is not mounted yet (automount); open it, then run tlogger start
tlogger: NOT recording this terminal: the log folder ~/evidence does not lie on the volume /srv/work that logdir_mount names
tlogger: NOT recording this terminal: the log folder /srv/work/../plain holds . or ..; write its real path
tlogger: NOT recording this terminal: the log folder /srv/work/link/tlogger leads off the volume /srv/work that logdir_mount names
tlogger: NOT recording this terminal: logdir_mount in the config is not an absolute path
tlogger: NOT recording this terminal: the log folder /srv/work/tlogger does not exist; mount its volume or create the folder
tlogger: NOT recording this terminal: engagement in the config is not a valid name
tlogger: NOT recording this terminal: the engagement folder /srv/work/tlogger/acme is writable by its group or by others
```

To fix it, mount the volume or fix the config. Then run `tlogger start` or open a new terminal.

A recording gets a red or yellow notice too when it:

- fails to start;
- ends without `exit`, Ctrl+D or `tlogger stop`, for example when the `script` process was killed.

What auto mode does then, [Auto mode](recording.md#auto-mode) describes.

## Where the logs go

> **Warning:** the session folders hold secrets in cleartext: every password typed in a recorded
> terminal, and every key, token or hash it showed.
>
> - Keep the log folder on encrypted storage, such as a LUKS volume, with its private
>   permissions. Run `tlogger doctor` to check it.
> - While the volume is not mounted, its mount point is a plain folder on the disk beneath. Logs
>   written there are not encrypted.
> - Keep the volume mounted until the recordings have ended. The `logdir_mount` check runs as a
>   recording starts, not during one.

> **Warning:** the check for a missing log folder in
> [Kill switches and refusals](#kill-switches-and-refusals) stops the most common way logs land on
> the disk beneath. It does not stop:
>
> - a log folder that is the mount point itself;
> - a log folder that a recording created there before.
>
> Set `logdir_mount` to the volume's mount point, as in `logdir_mount=/srv/work` with
> `logdir=/srv/work/tlogger`. A recording, in auto mode too, then refuses while that volume is not
> mounted.
>
> tlogger compares as text. `logdir_mount` must be a mount point exactly as the kernel lists it,
> a real path. The log folder must start with `logdir_mount` as written. When its path runs through
> a symlink, write both settings with the real path, as `readlink -f` prints it.

## Checking the log folder

`tlogger doctor` checks:

- the log folder of the config, or the default one;
- the engagement folder the next session will use.

It prints one line per check:

```text
tlogger doctor: ~/.local/state/tlogger/sessions
  ok       volume       on /, no unmounted fstab entry at or above the log folder
  ok       folder       exists, yours, mode 700
  ok       permissions  ext4 keeps Unix permissions
  ok       encryption   LUKS2, under LVM
  engagement            none; new sessions go into the log folder
No warnings. Nothing was changed.
```

| Result | Meaning |
|---|---|
| `ok` | The check passed |
| `warn` | A problem, and what to do about it |
| `unknown` | Doctor cannot tell; it says what to check by hand |

Doctor exits 0 when every check says `ok`, and 1 otherwise.

| Check | What it looks at |
|---|---|
| `volume` | Whether the log folder lies on the right volume |
| `folder` | Whether the folder exists, is yours, is private and is writable |
| `permissions` | Whether the file system keeps Unix permissions |
| `encryption` | Whether the folder lies on encrypted storage |
| `config` | Only when the config has an error |

### The volume check

With `logdir_mount` set, it checks:

- that a volume is mounted there, not only an automount point;
- that the volume holds the log folder, with no `.` or `..` in its path;
- that no deeper volume lies in between, mounted or as an unmounted entry of `/etc/fstab`. A
  warning about one prints the line to change `logdir_mount` to.

Without `logdir_mount`, it checks:

- that no entry of `/etc/fstab` at or above the log folder is unmounted;
- that the log folder lies on `/`.

A warning then prints the line to add to the config, `logdir_mount=<mount point>`. Under your home
folder that line shows `~`, which you write out as the full path.

A log folder on the disk beneath an unmounted volume is named, with its number of entries.

### The folder check

It checks that the folder:

- exists, and is a real folder and not a symlink;
- is yours;
- gives its group and other users no access (`mode & 077` is 0);
- lets you write in it, on a volume that is not mounted read-only.

A missing folder that the first recording creates, such as an engagement folder, is `ok` when you
can write where it goes.

### The permissions check

It checks that the file system keeps Unix permissions. These do not, and there 0700 and 0600 mean
nothing:

- FAT, exFAT and NTFS;
- the shared folders of a virtual machine (VMware, VirtualBox, 9p, virtiofs);
- WSL's Windows drives;
- SMB.

### The encryption check

It is `ok` when one of these holds:

- every layer under the file system leads through a LUKS or other dm-crypt layer before it reaches
  a disk, as with the Kali installer's encrypted LVM;
- the file system encrypts itself, as `ecryptfs` and `gocryptfs` do.

For btrfs, the layers of every device count. The check is `unknown` when doctor cannot see them
all.

| File system | Result |
|---|---|
| `tmpfs`, NFS, SMB and `sshfs` | `warn` |
| `overlay`, `zfs` and other types | `unknown` |

Doctor cannot see some encryption. With these, "no encryption found" is a warning that you check
by hand:

- that of the host, when Kali runs in a virtual machine;
- that of a self-encrypting drive;
- fscrypt, which `lsattr -d` shows.

### The config check

Doctor names the error, and checks the default log folder.

### How doctor looks

- The mount that counts is the one the kernel reaches on the way to the folder, not one that a
  later mount hides.
- An engagement folder that lies on another mount than the log folder gets the volume, permissions
  and encryption checks too.
- An exported `TLOGGER_LOGDIR`, `TLOGGER_LOGDIR_MOUNT` or `TLOGGER_ENGAGEMENT` gets a note on
  stderr: in that terminal it wins over the config, and doctor checked the config's value.

Doctor only reads `/proc/self/mountinfo`, `/sys`, `/etc/fstab` and the folder modes. It:

- creates no folder;
- writes no file;
- runs no root tool, such as `cryptsetup` or `blkid`;
- does not touch a path behind an automount point that is not mounted yet, since that could mount
  it and ask for a passphrase.

Every look that doctor takes at the folder's path runs under `timeout`, from coreutils, which
doctor needs. A network share, a FUSE remote or a disk that stops answering gives `unknown` after
10 seconds instead of a hang. So does a slow disk that wakes up; run `tlogger doctor` again then.

Doctor can be wrong in two rare cases:

- In a chroot into a plain folder that something was mounted over later, doctor can take that
  mount for the root. So can the `logdir_mount` check of a recording, `archive`, `prune` and
  `discard`.
- When doctor's look at a part of the path fails, for another reason than the time running out, it
  takes that part for no symlink.

## Exit status

| Status | Meaning |
|---|---|
| 0 | Done, or nothing to change |
| 1 | An error or a refusal; a refusal changes nothing of what it refuses. More cases below |
| 2 | A usage error, `--mode` or `--yes` missing outside a terminal, or `prune --delete` or `discard` without `--confirm` outside a terminal |
| 3 | Not installed, nothing to remove, no log folder, or no session to view, archive or prune |
| 4 | For `verify`: nothing changed, but a finished session is not sealed, or has no recorder file |

Status 1 also means:

- for `status`: installed only in part;
- for `seal`: a session that was sealed, but without its `MANIFEST` line;
- for `verify`: the findings that [The exit status of verify](sealing.md#the-exit-status-of-verify) gives exit 1;
- for `doctor`: the findings that [Checking the log folder](#checking-the-log-folder) gives exit 1;
- for `archive --verify`: the findings that [Checking an archive](retention.md#checking-an-archive) gives exit 1;
- for `prune`: a session to keep, or a wrong folder name;
- for `discard`: a wrong id, or a session it does not find;
- for the commands that take a `SESSION`: one they cannot use.

`seal --all` goes on with the other sessions after a refusal. It exits 0 when it only leaves out
sessions still recorded or without a `recorder` file.
