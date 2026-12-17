# Installing and removing tlogger

This page covers where an installed release lives and what `install` does to your zsh startup
file (the rc, `.zshrc`). It also lists the files and folders tlogger uses, and covers moving from
an older logger and uninstalling.

- [Where a release goes](#where-a-release-goes)
- [Install from a checkout](#install-from-a-checkout)
- [What install does](#what-install-does)
- [The files and folders](#the-files-and-folders)
- [When install does not edit the rc](#when-install-does-not-edit-the-rc)
- [Moving from an older logger](#moving-from-an-older-logger)
- [Uninstall](#uninstall)


## Where a release goes

`install` copies the release to `~/.local/share/tlogger/releases/X.Y.Z`. It points
`~/.local/share/tlogger/current` at it, so the unpacked folder can go afterwards.

- It keeps the release before it.
- It refuses to put an older release over a newer one.
- It refuses an unpacked release whose `VERSION` and `terminal-logger-release.json` name
  different versions.

`tlogger version` names the installed version.

After an upgrade, a terminal that was open keeps using the old release for its recording and its
commands until it ends; the upgrade tells you this. End those terminals with `exit`, Ctrl+D or
`tlogger stop`, not by closing the window, so that each session is sealed; then open new ones.

When a terminal's release is gone, as after two upgrades, the terminal seals its session and runs
its commands with the current one.


## Install from a checkout

For development, install from a checkout of this repository in the same way. This changes your
`.zshrc`, as [What install does](#what-install-does) shows; it asks first.

```bash
bin/tlogger install --mode manual
```

A checkout installs under the version in `VERSION`:

- On `main` it ends in `-dev`. Right after a release is merged, it names that release, until the
  next pull request raises it. So a checkout rarely names a released version.
- A checkout never holds a release's manifest.


## What install does

`install` shows its plan and the change to the rc as a diff, then asks before it writes anything.

| Option | What it does |
|---|---|
| `--dry-run` | Shows the same plan and diff, and writes nothing. |
| `--print-only` | Prints only the block. |
| `--mode auto` | Records every new terminal as its shell starts. |
| `--mode manual` | Records only on request, with `tlogger start`. |
| `--yes` | Does not ask for confirmation. Outside a terminal, pass `--mode` and `--yes`. |

Without `--mode`, install keeps the mode in the config or asks.
[Modes](settings.md#modes) describes both modes.

### The smoke test

Before it writes anything in auto mode, `install` runs a smoke test of the recorder. It records
the command `true` with `script` in a new private temp folder, which it removes again.

It gives up with exit 1 when `script`:

- is missing;
- cannot run;
- lacks `--logging-format`;
- fails.

Then install with `--mode manual`, or fix `script`. `--dry-run` runs the smoke test too, and
`--print-only` does not.

### The rc block

> **Warning:** `install` changes your zsh startup file. It adds the 4 lines below at the top of
> `${ZDOTDIR-$HOME}/.zshrc`, or updates an existing block where it stands. Check the diff before
> you answer yes.

The rc keeps:

- its mode;
- its hard links;
- every byte outside the block, CRLF line ends and a missing final newline included.

A missing rc is created from `/etc/skel/.zshrc`, or empty without that file.

```zsh
# >>> tlogger >>>
# Managed by tlogger; remove it with tlogger uninstall.
if [[ -r "$HOME/.local/share/tlogger/current/lib/tlogger.zsh" ]]; then source "$HOME/.local/share/tlogger/current/lib/tlogger.zsh"; elif [[ -o interactive ]]; then print -u2 "tlogger: plugin missing, this terminal is NOT recorded"; fi
# <<< tlogger <<<
```

`install` keeps a copy of the rc before each change, in `rc-backups/` (see
[The files and folders](#the-files-and-folders)).

### Check it works

In a new zsh terminal, `tlogger status` names the plugin version and shows whether the terminal is
recorded. [Recording](recording.md) describes the commands.

Outside zsh, `~/.local/share/tlogger/current/bin/tlogger status` reports the installation instead.


## The files and folders

The paths follow the XDG base directories as zsh sees them, `.zshenv` included. With the
defaults they are:

| What | Where | Modes |
|---|---|---|
| Code | `~/.local/share/tlogger/releases/<version>/`, and `current`, a symlink to the release in use | 0755 folders and `bin/tlogger`, 0644 files |
| Config | `~/.config/tlogger/config`, as [The config file](settings.md#the-config-file) describes | 0700 folder, 0600 file |
| State | `~/.local/state/tlogger/`, with the folders below | 0700 folders, 0600 files; sealed logs and archives 0400 |

The state folder holds:

- `rc-backups/`, for a copy of the rc before each change. Install keeps the five newest.
- `quarantine/`, for what a [move from an older logger](#moving-from-an-older-logger) takes out.
  It is never pruned.
- `sessions/`, the default log folder.

The log folder holds the logs. By default it is `sessions/` in the state folder, and all of the
following move with `logdir`:

- A folder for each engagement.
- One `MANIFEST` and at most one `PRUNED`, in the log folder and in each engagement folder.
- `.archive/`, for the archives.

> **Warning:** The logs and archives hold everything typed and shown in a recorded terminal,
> passwords included, in cleartext. [Where the logs go](settings.md#where-the-logs-go) says how to
> keep them safe.

`install` takes the write permission of group and others from the folders and files of the code.


## When install does not edit the rc

tlogger does not edit an rc that is:

- a symlink;
- not a regular file;
- another user's file;
- not writable.

Then it prints the block to add by hand at the top, and exits 1. With the block in place, the next
`install` sets up the rest and leaves that file as it is.

### Another script line

`install` also refuses while another line of the rc runs util-linux `script`, the sign of another
session recorder:

- The word as a plain name or text does not count, as in `for script in …`, `local script` or
  `echo "the script is here"`.
- Some lines that run no recorder still count. Examples are a line with a substitution, a
  redirection or a pipe, and the word in an array other than a `plugins` line of plain names.
- `command -v script` counts too; `(( $+commands[script] ))` alone does not.

When that line is an older logger's block, see the next section.


## Moving from an older logger

`install` refuses while an older logger's block in the rc runs `script`. One command:

- takes that block out;
- adds the tlogger block in the same write;
- moves the older logger's stale backup into a private folder.

> **Warning:** This changes your `.zshrc`. Everything between the two marker lines goes,
> including lines you added there.

1. Look first with a dry run, which writes nothing:

   ```bash
   bin/tlogger install --mode manual --dry-run \
       --remove-block '# BEGIN example-recorder' '# END example-recorder' \
       --quarantine ~/.zshrc.example-backup
   ```

2. Then run the same command without `--dry-run`. For a run with `--yes`, add the fingerprint that
   the dry run printed, with `--block-sha256`.

3. Then check the log folder and switch to auto mode, as [Use it](../README.md#use-it) says.

| Option | What it does |
|---|---|
| `--remove-block START END` | Removes the lines from START to END. Each must equal one whole line of the rc, apart from a Windows line ending. Quote both. |
| `--block-sha256 HASH` | Goes on only if the block is byte for byte the one the dry run showed. `--yes` needs it, outside a dry run. |
| `--quarantine FILE` | Moves the file to `~/.local/state/tlogger/quarantine/`, or to `tlogger/quarantine/` under `XDG_STATE_HOME` when that is set, with mode 0600 and its timestamp. |

The removed block's exact bytes are saved first as
`quarantine/removed-block.L<line>.<time>.<random>`, mode 0600.

### When the move refuses

tlogger refuses, and changes nothing, when:

- a marker is missing, repeated, reversed or altered;
- tlogger's own block overlaps the old one;
- another line still runs `script`;
- the backup's name is too long for the quarantine folder.

It exits 3 when the rc holds neither marker:

- With the tlogger block in the rc, it then names the `install --quarantine FILE` command that
  moves the backup.
- Without it, it asks you to check both marker lines, since an old block that stays would run
  beside tlogger.

For an rc that [install does not edit](#when-install-does-not-edit-the-rc), it prints the edits to
make by hand.

### Undoing the move

A real run prints the commands that put the block back. They start with
`~/.local/share/tlogger/current/bin/tlogger uninstall`, and give back the file as it was, without
any tlogger block.

- If you have edited the rc above the old block's place since, paste the saved block back by hand.
- To undo the move of the backup, `mv` the file back and `chmod` it to the old mode, which the
  summary prints.
- Terminals already open keep the old logger until closed.

### How the backup moves

For the move, `install`:

1. renames the backup into a private folder beside it, `.tlogger-move.` and six letters or digits;
2. copies it from there;
3. flushes the copy to the disk;
4. removes the renamed one.

Nothing is removed at the old path, so a file that lands there meanwhile stays.

- When the move fails before the removal, or HUP, INT, PIPE or TERM stops it, the backup goes back
  to its path.
- When only the last removal fails, the copy is in the quarantine folder and the original stays in
  that folder beside its path. A message names both.
- When something else lies at that path by then, the backup stays in that folder, and a message
  names it.
- After a power loss or `kill -9`, the backup may be in that folder without a message. The next
  `install --quarantine` with the same FILE names it, and leaves it there for you to move back.
- A program that has the backup open and writes to it as it is removed loses what it writes.


## Uninstall

Before you uninstall:

- End the recorded terminals with `exit`, Ctrl+D or `tlogger stop`. One that is still recorded
  cannot seal its session once the code is gone, though its logs stay.
- To remove sessions when the rules of the engagement allow it, run `tlogger prune`, or
  `tlogger discard` for a session that is not sealed. [Pruning](retention.md#pruning) and
  [Discard](discard.md) describe both.

Then run:

```bash
tlogger uninstall
```

Outside zsh, run `~/.local/share/tlogger/current/bin/tlogger uninstall`.

| What | After uninstall |
|---|---|
| The rc block | Removed. |
| The code | Removed. |
| The config | Stays, unless `--purge-config` is given. |
| The state folder, with the logs and the rc backups | Always stays. |

`--dry-run` shows the change to the rc and what would be removed.

> **Warning:** The logs stay after uninstall, with any passwords in them in cleartext.
> [Removing is not destroying](retention.md#removing-is-not-destroying) says what removal leaves
> on the disk.
