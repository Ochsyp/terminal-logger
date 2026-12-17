# Guide: an engagement with terminal-logger

This guide walks through one penetration test from start to end, step by step. The
[README](../README.md) and the other docs pages are the reference for every command, setting and
message; each step links to its page.

- [Before the engagement](#before-the-engagement): the log folder, the install, the checks and the
  engagement name.
- [During the engagement](#during-the-engagement): recording, pausing and the prompt.
- [After the engagement](#after-the-engagement): viewing, sealing, archiving, pruning and removing.

## Before the engagement

### Choose where the logs go

> **Warning:** A recording holds everything typed and shown, passwords at hidden prompts
> included. Keep the log folder on encrypted storage, readable by you only.

- The default log folder is `~/.local/state/tlogger/sessions`.
- The config can name another folder, such as one on a LUKS volume. Mount that volume before you
  open the first terminal of the day.

Decide this before you install: it sets the mode you install with.
[Where the logs go](settings.md#where-the-logs-go) says more.

### Install

Install as the user whose terminals you record, not as root.

- Take only a release that the releases page does not mark as a pre-release.
- Download it into an empty folder. That needs no login.
- Check it before you unpack it, then install from the folder.

> **Warning:** `install` changes your zsh startup file, `.zshrc`. Add `--dry-run` to see the plan
> and the change to your `.zshrc` without writing anything.

Run this block with the version in place of `X.Y.Z`. It downloads the release and checks it, and
unpacks nothing. It stops at the first command that fails:

```bash
curl -fLO https://github.com/Ochsyp/terminal-logger/releases/download/vX.Y.Z/terminal-logger-X.Y.Z.tar.gz &&
curl -fLO https://github.com/Ochsyp/terminal-logger/releases/download/vX.Y.Z/SHA256SUMS &&
sha256sum -c SHA256SUMS &&
tar -xzOf terminal-logger-X.Y.Z.tar.gz terminal-logger-X.Y.Z/terminal-logger-release.json | grep '"commit"'
```

- `sha256sum -c` must print `terminal-logger-X.Y.Z.tar.gz: OK`; if it does not, unpack nothing.
- The last line prints the commit that the archive was built from. Compare it with the commit that
  the releases page shows next to the tag `vX.Y.Z`.
- Go on only if the two match.

Signed in to the GitHub CLI, you can add one more check. Put this line, with `&&` at its end, right
after the `sha256sum -c SHA256SUMS` line of the block above. It proves where the archive was built:

```bash
gh attestation verify terminal-logger-X.Y.Z.tar.gz --repo Ochsyp/terminal-logger
```

When the checks pass, unpack and install from the same folder:

```bash
tar -xzf terminal-logger-X.Y.Z.tar.gz &&
cd terminal-logger-X.Y.Z &&
./bin/tlogger install --mode manual
```

- `--mode manual` records only after `tlogger start`. So no terminal records before the log
  folder is set and checked.
- `--mode auto` records every new terminal as its shell starts. That suits an engagement: no
  terminal is forgotten.

With the default log folder on an encrypted system disk, such as Kali's encrypted LVM,
`--mode auto` at install is fine. Then skip [Guard the volume](#guard-the-volume).

When the logs go to a volume of their own, install with `--mode manual`. Otherwise the first
terminals record into the default folder, perhaps unencrypted. And once `logdir=` changes,
`tlogger list`, `tlogger seal` and `tlogger archive` no longer see those sessions.

If you are not sure the system disk is encrypted, install with `--mode manual`. After the install,
`tlogger doctor` tells you whether the log folder lies on encrypted storage, and `tlogger mode auto`
switches later.

The README's [Install](../README.md#install) section and
[What install does](install.md#what-install-does) say more.

### Guard the volume

When the logs live on a volume of their own, name it in `~/.config/tlogger/config`. For a LUKS
volume mounted at `/srv/work`:

1. Change the `logdir=` line that `install` wrote.
2. Add the `logdir_mount=` line below it, with the volume's mount point.

Write each key once, with no space before the `=`. A second line with another value, or a space
before the `=`, keeps every terminal from recording:

```text
logdir=/srv/work/tlogger
logdir_mount=/srv/work
```

While that volume is not mounted, a recording then refuses, in red, and the terminal stays usable.
Mount the volume, then run `tlogger start` or open a new terminal.

The log folder must exist and be yours before a terminal records:

- Without `logdir_mount=`, a recording refuses a log folder that does not exist.
- With it, a recording creates the folder on the mounted volume, but only where you may write.
- A recording refuses a log folder that belongs to another user, or that its group or others may
  write.

On a volume whose top folder belongs to root, create the log folder once, with the volume mounted:

```bash
sudo install -d -o "$USER" -m 700 /srv/work/tlogger
```

> **Warning:** Without the `logdir_mount=` line, the logs could land unencrypted on the disk
> beneath the mount point.

`tlogger doctor` prints the line to add when it finds such a volume.

- Under your home folder that line shows `~`: write out the full path instead.
- If the path runs through a symlink, write the real path.

### Check the log folder

Run `tlogger doctor`. It changes nothing. It checks whether:

- the log folder lies on encrypted storage that keeps Unix permissions;
- the folder is private;
- its volume is mounted.

Each line says `ok`, `warn` with what to do, or `unknown` with what to check by hand. When every
check is `ok`, it ends with `No warnings. Nothing was changed.`
[Checking the log folder](settings.md#checking-the-log-folder) says more.

If you installed with `--mode manual`, run `tlogger mode auto` once every check is `ok`. It first
runs the recorder's smoke test, and leaves the config as it is when the test fails. It applies to
the terminals opened afterwards.

### Check it

Open a new terminal. In manual mode, run `tlogger start` first.

- It prints a green line that starts with `tlogger: recording session <id>`.
- The prompt shows `[REC]` in green.
- `tlogger status` names the state, the session, the mode, the log folder and the engagement.

### Name the engagement

Before you open the first terminal of the job, run `tlogger engagement acme`, with the name of the
job in place of `acme`.

- Its sessions then go into a folder of their own in the log folder, with their own `MANIFEST`.
- A name has letters, digits, `.`, `_` and `-`, and starts with a letter or a digit.
- A terminal that records already keeps its session where it started, so open a new one.
- Run `tlogger doctor` again: it checks the engagement folder too.

[Engagements](recording.md#engagements) says more.

## During the engagement

### Work as usual

Each new terminal is its own session: a folder named after the UTC time it started. Everything
inside it is recorded:

- `sudo` and `ssh`;
- nested shells and reverse shells;
- programs that take over the screen.

The journal `commands.tsv` notes each command with its start time in UTC, its folder and its exit
status. The prompt shows the UTC time and the VPN address.

Each command's start time also goes into the recording itself, without showing on the screen. It
appears as a stamp line in the transcript. [What is recorded](recording.md#what-is-recorded) and
[Stamps](recording.md#stamps) say more.

### Pause for anything private

- `tlogger stop` ends the recording, and the prompt shows `NOREC`.
- `tlogger start` records again, in a new session.
- Nothing typed in the paused shell reaches its session.

> **Warning:** The pause holds for that shell alone.
>
> - In auto mode, `zsh`, `exec zsh` or `source ~/.zshrc` in the same terminal starts a new
>   recording, and so does every new terminal.
> - A tmux or screen pane, or an ssh back to this machine, inside another recorded terminal is
>   recorded there as well. Pause in that terminal too, or work outside it.

For longer private work, open a terminal that does not record, outside any recorded one:

- Use a terminal profile, or a launcher, that sets `TLOGGER_MODE=manual` in its environment, as
  [Terminal profiles](settings.md#terminal-profiles) describes.
- Or run `tlogger mode manual`, open the private terminal, and at once run `tlogger mode auto`
  again. While the mode is manual, no new terminal records.

[tlogger start and stop](recording.md#tlogger-start-and-stop) says more.

### Watch the prompt

| Prompt | Colour | Means |
|---|---|---|
| `REC` | green | this terminal is recorded |
| `NOREC` | red | this terminal is not recorded |
| `EXT` | cyan | another recorder records it |

When a recording cannot start, the terminal says why in red and stays usable. Fix the cause, or
record by hand with `tlogger start`. [Kill switches and refusals](settings.md#kill-switches-and-refusals)
lists the causes.

## After the engagement

### Look at a session

The session id is the folder name in the log folder, or in the engagement folder. Without an id,
the command uses the newest session. In a recorded terminal, that is usually this terminal's own
session, so take the id from `tlogger list`.

| Command | What it does |
|---|---|
| `tlogger render <id>` | writes `transcript.txt`, a plain-text transcript, into the session's folder |
| `tlogger show <id>` | pages that transcript, and renders it first when needed |
| `tlogger replay <id>` | plays the session back at its recorded pace |

During a replay:

- Space pauses, Up and Down change the speed;
- Ctrl+C stops it, and Ctrl+Z suspends it until `fg`;
- `--speed 2` plays it twice as fast;
- `--maxdelay 1` shortens every pause to at most a second.

[Render and show](viewing.md#render-and-show) and
[Replay and its filter](viewing.md#replay-and-its-filter) say more.

### Close the engagement

Do these in this order:

1. Run `tlogger engagement --none`, so that the next sessions go into the log folder again. Or run
   `tlogger engagement` with the next job's name, for that job's folder.
2. End every terminal that records into acme with `exit` or Ctrl+D, or run `tlogger stop` in each.

   > **Warning:** Closing the window instead leaves its session unsealed.

3. Open a new terminal. It records into the log folder, or into the next job's folder, not into
   acme.

### Check the seals

- A session that ended with `exit`, Ctrl+D or `tlogger stop` was sealed then, and the terminal
  printed its sum.
- One whose window was closed, or that ended unexpectedly in another way, is not sealed yet.
- `tlogger list` shows every session and its state.

In the new terminal:

1. Run `tlogger seal --all`. It seals the ended sessions that are not sealed yet.
2. Run `tlogger verify --all`. It checks every sealed session, and prints its verdict between the
   session id and its folder.
   - Every line of the acme folder must say `ok`.
   - The new terminal records in auto mode, so its own session says `recording`. That is
     expected.
   - Lines of other folders may say `pruned`; they are fine.

When a line of the acme folder says something else:

- `unsealed`: `tlogger seal --all` refused it. Read why, as
  [When seal refuses](sealing.md#when-seal-refuses) lists.
- `changed`: `tlogger verify <id>` names what no longer matches. Do not archive until it is
  resolved.
- `moved`: see [Moving a session](sealing.md#moving-a-session).
- `missing`: see [Verifying after a prune](retention.md#verifying-after-a-prune).
- `unknown`: see [A session without a recorder file](#a-session-without-a-recorder-file).

After `tlogger seal --all`, copy the engagement folder's `MANIFEST` to the engagement's records,
away from the logs. Only that copy can show that the logs were changed afterwards.

In auto mode the window closes right after the seal, so you may not see the sum. Copy the
`MANIFEST` instead.

Sessions recorded without an engagement have their lines in the `MANIFEST` of the log folder.
[Seal, verify and list](sealing.md#seal-verify-and-list) and
[Keep a copy of the sums](sealing.md#keep-a-copy-of-the-sums) say more.

### A session without a recorder file

`tlogger verify --all` and `tlogger list` show `unknown` for a session without a recorder file.

- `tlogger seal` cannot seal it.
- `tlogger archive` refuses the folder while it holds that session.

It may hold a whole recording, so look at it first. This prints its transcript into a pager, and
writes nothing into the session:

```bash
tlogger render --stdout <id> | less
```

`tlogger show <id>` would write `transcript.txt` into its folder, and `tlogger discard` refuses an
unknown session that changed in the last 10 minutes. `tlogger discard <id>` removes it for good,
and no archive holds it. So decide by the rules of the engagement.

To archive the rest without removing it, use `--older-than DAYS`. It takes only the sessions that
started more than DAYS days ago. So it leaves out the unknown session only when that session is
newer than the ones you archive. Otherwise decide by the engagement's rules whether to discard it.
[Discarding a session](discard.md) says more.

### Keep the evidence

The evidence is `output.raw` with `timing`: what the terminal showed, and when. The seal covers
`input.raw` and `commands.tsv` too. The transcript is derived from the evidence, and its first line
says so.

- Do not edit the logs; once sealed, they are read-only.
- Do not move a session into another folder. `verify` then says `changed` for it, since no
  `MANIFEST` line there names it. To fix it, move it back. Or run `tlogger seal <id>`: if the seal
  still matches, it adds the missing line to the `MANIFEST` of the new folder. See
  [Moving a session](sealing.md#moving-a-session).

> **Warning:** Never put a log into a repository, a ticket or an unencrypted report: it holds
> every password typed.

### Archive the engagement

Pack the engagement into one archive, from the new terminal:

```bash
tlogger archive acme
```

- It writes a `.tar.gz` and its `.sha256` file into `.archive` in the log folder.
- It checks the archive, and prints its SHA-256. Keep that sum with the engagement's records,
  apart from the logs.
- It refuses while a session of acme is still recorded, or is not sealed or not `ok`, and says
  what to do.
- `tlogger archive --verify FILE` checks the archive again at any time, without unpacking it.

> **Warning:** The archive holds every password typed, in cleartext, and lies on the same volume
> as the logs. Copy it to the engagement's encrypted storage, or hand it over encrypted, as the
> contract says.

[Archiving](retention.md#archiving) and [Checking an archive](retention.md#checking-an-archive)
say more.

### When the retention period ends

The contract says how long you keep the logs. tlogger removes none by itself. When the time
comes:

1. Run `tlogger prune acme --archive FILE`, with the archive you made. It removes nothing yet: it
   prints one line per session, `remove` or `keep:` with the reason, and what stays.
2. Read the plan. `prune` removes every selected session or none. It removes them only if the
   archive holds each one unchanged. If it keeps one, narrow the selection with `--older-than`, or
   make a new archive.

   `prune` never removes an unknown session; it keeps it. Only `tlogger discard` removes one.

   A session that holds `transcript.txt.part` is kept too. That file is what a render that did
   not finish left, and it is not part of the evidence. Remove it and run the dry run again.
3. Run the same command with `--delete` added, and type `acme` when it asks. Before it removes each
   session, it writes a line into `PRUNED` in the engagement folder. It prints the same lines:
   copy them into the record of what you destroyed.
4. Deal with the other copies, as [Where copies exist](retention.md#where-copies-exist) lists:
   - the archive in `.archive/`, and its copies elsewhere;
   - the transcripts you exported;
   - the zsh history and the scrollback of your terminals;
   - `rc-backups/` and `quarantine/`. They hold copies of your `.zshrc`, and what a move from an
     older logger took out. Check them for passwords or hosts of this engagement. Keep the rest:
     they are how you get an earlier `.zshrc` back.
   - backups and snapshots.

   > **Warning:** Removing a file does not erase its data from the disk. Only destroying the
   > volume's key or the drive's contents does, as
   > [Removing is not destroying](retention.md#removing-is-not-destroying) describes. Do that only
   > to a volume that holds this engagement alone. Never do it to a volume that also holds other
   > engagements' logs.

The `MANIFEST` keeps the lines of the removed sessions. `tlogger verify --all` then prints `pruned`
for each of them, with the engagement folder last:

```text
20261112T100000Z-a1B2c3  pruned  ~/.local/state/tlogger/sessions/acme
```

[Pruning](retention.md#pruning) and [Where copies exist](retention.md#where-copies-exist) say more.

### Remove the recorder

When you are done:

1. Run `tlogger stop` in this terminal, and end the other recorded terminals. A terminal still
   recorded cannot seal its session once the code is gone.
2. In the shell that is not recorded, run `tlogger uninstall`. It takes the block out of your
   `.zshrc` and removes the plugin.

Your logs and the backups of your `.zshrc` stay. [Uninstall](install.md#uninstall) says more.
