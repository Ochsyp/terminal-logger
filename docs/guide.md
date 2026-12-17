# Guide: an engagement with terminal-logger

This guide walks through one penetration test, step by step. The [README](../README.md) and the
other docs pages are the reference for every command, setting and message; each step links there.

- [Before the engagement](#before-the-engagement): log folder, install, checks and engagement name.
- [During the engagement](#during-the-engagement): recording, pausing and the prompt.
- [After the engagement](#after-the-engagement): viewing, sealing, archiving, pruning and removing.

## Before the engagement

### Choose where the logs go

> **Warning:** A recording holds everything typed and shown, passwords at hidden prompts
> included. Keep the log folder on encrypted storage, readable by you only.

- The default log folder is `~/.local/state/tlogger/sessions`.
- The config can name another folder, such as one on a LUKS volume. Mount that volume before you
  open the first terminal of the day.

Decide this before the first terminal records.
[Where the logs go](settings.md#where-the-logs-go) says more.

### Install

Install as the user whose terminals you record, not as root.

- Take only a release that the releases page does not mark as a pre-release.
- Download it into an empty folder. That needs no login.
- Check it before you unpack it, then install from the folder.

Run this block with the version in place of `X.Y.Z`. It downloads the release and checks it, and
unpacks nothing. It stops at the first command that fails:

```bash
curl -fLO https://github.com/Ochsyp/terminal-logger/releases/download/vX.Y.Z/terminal-logger-X.Y.Z.tar.gz &&
curl -fLO https://github.com/Ochsyp/terminal-logger/releases/download/vX.Y.Z/SHA256SUMS &&
sha256sum -c SHA256SUMS &&
tar -xzOf terminal-logger-X.Y.Z.tar.gz terminal-logger-X.Y.Z/terminal-logger-release.json | grep '"commit"'
```

- `sha256sum -c` must print `terminal-logger-X.Y.Z.tar.gz: OK`; if it does not, unpack nothing.
- The last line prints the commit that the archive was built from. The releases page shows the
  first 7 characters of a commit next to the tag `vX.Y.Z`.
- Go on only if those 7 equal the first 7 of the printed commit.

If you are signed in to the GitHub CLI (`gh`), you can add one more check. Put this line, with
`&&` at its end, right after the `sha256sum -c SHA256SUMS` line of the block above. It proves where
the archive was built:

```bash
gh attestation verify terminal-logger-X.Y.Z.tar.gz --repo Ochsyp/terminal-logger
```

When the checks pass, unpack and install from the same folder, in manual mode on a first install:

- `--mode manual` records only after `tlogger start`. So no terminal records before the log
  folder is set and checked.
- `--mode auto` records every new terminal as its shell starts, so none is forgotten. Switch to
  it with `tlogger mode auto` in [Check the log folder](#check-the-log-folder).
- Installed in auto mode, the first terminals record into the default folder, perhaps
  unencrypted. And once `logdir=` changes, `tlogger list`, `tlogger seal` and `tlogger archive`
  no longer see those sessions.

> **Warning:** `install` changes your zsh startup file, `.zshrc`. Add `--dry-run` to see the plan
> and the change to your `.zshrc` without writing anything.

```bash
sha256sum -c --quiet SHA256SUMS &&
tar -xzf terminal-logger-X.Y.Z.tar.gz &&
cd terminal-logger-X.Y.Z &&
./bin/tlogger install --mode manual
```

On an upgrade, delete `--mode manual` from the last line. Without `--mode`, install keeps the mode
in the config. With `--mode manual`, it would switch auto recording off.
[What install does](install.md#what-install-does) says more.

### Guard the volume

- **Default folder:** skip the steps for now. If the `volume` line of `tlogger doctor`, in the next
  section, warns, add only the `logdir_mount=` line it prints, under the existing `logdir=` line.
  Do not change `logdir=`.
- **A volume of its own,** such as one at `/srv/work`: do steps 1-4. Do them too when doctor's
  `encryption` line says `warn` for the default folder: it is not encrypted.

1. Mount the volume. tlogger does not create it: create and mount a LUKS volume yourself, as
   cryptsetup(8) describes. That needs root; your distribution's documentation on disk encryption
   shows the steps. Stay in manual mode until it is done.
2. Create the log folder only while the volume is mounted: an unmounted mount point is a plain
   folder on the unencrypted disk. If root owns the volume's top folder, create it once; the
   `mountpoint -q` line creates nothing while the volume is not mounted:

   ```bash
   mountpoint -q /srv/work &&
   sudo install -d -o "$USER" -m 700 /srv/work/tlogger
   ```

3. For a volume of its own, change the `logdir=` line that `install` wrote in
   `~/.config/tlogger/config`; do not add a second. Put the `logdir_mount=` line below it, with the
   volume's mount point, replacing any there. A key twice with different values, or a space before
   the key or the `=`, stops every recording. With a symlink in the path, write both as the real
   path that `readlink -f` prints:

   ```text
   logdir=/srv/work/tlogger
   logdir_mount=/srv/work
   ```

   > **Warning:** Without the `logdir_mount=` line, the logs could land unencrypted on the disk
   > beneath the mount point.

   While that volume is not mounted, a recording then refuses, in red, and the terminal stays
   usable. Mount the volume, then run `tlogger start` or open a new terminal. Keep it mounted
   until the recordings have ended: the check runs only as a recording starts.
4. Run `tlogger doctor` in a new terminal. Its `volume` line says `ok` when `logdir_mount=` names
   the mounted volume. Otherwise it warns and prints the `logdir_mount=` line to use in step 3.
   Under your home folder that line shows `~`: write out the full path instead.

A recording refuses a log folder of another user, or one that its group or others may write. A
recording creates a missing log folder in only two cases: the default folder with no
`logdir_mount=` line, or a folder on the mounted `logdir_mount` volume where you may write.
[Kill switches and refusals](settings.md#kill-switches-and-refusals) lists them.

### Check the log folder

Open a new terminal; in manual mode it does not record. Run `tlogger doctor` there. It changes
nothing, and checks that the log folder is private, on encrypted storage that keeps Unix
permissions, and on a mounted volume.

Each line says `ok`, `warn` with what to do, or `unknown` with what to check by hand. When every
check is `ok`, it ends with `No warnings. Nothing was changed.` If `volume` says `warn`, put the
line it prints in the config, as step 3 of [Guard the volume](#guard-the-volume) says. See also
[Checking the log folder](settings.md#checking-the-log-folder).

If `encryption` says `warn` or `unknown` and you do not know of an encrypted volume under the
folder, set one up, as cryptsetup(8) and [Guard the volume](#guard-the-volume) say. Then run
`tlogger doctor` again. Do not switch to auto before that.

If `encryption` says `warn` or `unknown` only because doctor cannot see your encryption, check it
by hand, as [The encryption check](settings.md#the-encryption-check) says. That is so for a virtual
machine host's disk encryption, a self-encrypting drive or fscrypt. Then run `tlogger mode auto`.

Run `tlogger mode auto` once every check is `ok`. It first runs the recorder's smoke test, and
leaves the config as it is when the test fails. It applies to the terminals opened afterwards.

### Check it

Do this only once every doctor check is `ok`, or you checked the encryption by hand. Until then, do
not run `tlogger start` either: it records into the same folder.

Open a new terminal. In manual mode, run `tlogger start` first.

- It prints a green line that starts with `tlogger: recording session <id>`.
- The prompt shows `[REC]` in green.
- `tlogger status` names the state, the session, the mode, the log folder and the engagement.

No engagement is named yet, so this test terminal records into the log folder itself. Keep it
open, name the engagement in the next step, then exit it: that seals the test session there.

### Name the engagement

Before you open the first terminal of the job, run `tlogger engagement acme`, with the name of the
job in place of `acme`. Run it in any terminal, for example the test terminal before you exit it.
A terminal opened just for it records into the log folder itself; end it with `exit` afterwards.
[Engagements](recording.md#engagements) says more.

- Its sessions then go into a folder of their own in the log folder, with their own `MANIFEST`.
- A name has letters, digits, `.`, `_` and `-`, and starts with a letter or a digit.
- A terminal that records already keeps its session where it started, so open a new one.
- Run `tlogger doctor` again: it checks the engagement folder too.

## During the engagement

### Work as usual

Each new terminal is its own session: a folder named after the UTC time it started. Everything
inside it is recorded: `sudo` and `ssh`, nested shells and reverse shells, and programs that take
over the screen. The journal `commands.tsv` notes each command with its start time in UTC, its
folder and its exit status. The prompt shows the UTC time and the VPN address.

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
record by hand with `tlogger start`.
[Kill switches and refusals](settings.md#kill-switches-and-refusals) lists the causes.

## After the engagement

### Look at a session

> **Warning:** View or search an engagement's logs only in a terminal that is not recorded: run
> `tlogger stop` first; the prompt then shows `NOREC`. A recorded terminal copies everything it
> shows into its own session.

Always give the session id, its folder's name, which `tlogger list` shows. Without an id, a
command takes the newest session, often this terminal's own.

| Command | What it does |
|---|---|
| `tlogger render <id>` | writes `transcript.txt`, a plain-text transcript, into the session's folder |
| `tlogger show <id>` | pages that transcript, and renders it first when needed |
| `tlogger replay <id>` | plays the session back at its recorded pace |

In a replay, Space pauses, Up and Down change the speed, Ctrl+C stops, and Ctrl+Z suspends it
until `fg`. `--speed 2` plays it twice as fast, and `--maxdelay 1` shortens every pause to at most
a second.

For a session that `tlogger list` shows as `unknown`, `show` keeps no transcript, while `render`
writes one; see [A session without a recorder file](#a-session-without-a-recorder-file).
[Render and show](viewing.md#render-and-show) says more.

### Close the engagement

1. Run `tlogger engagement --none`, so that the next sessions go into the log folder again. Or run
   `tlogger engagement` with the next job's name, for that job's folder.
2. End every recorded terminal (the prompt shows `REC`); the seal then prints its sum. In auto mode
   use `tlogger stop`, since `exit` closes the window before you can copy the sum. In manual mode
   `exit` or Ctrl+D keeps the terminal open. Copy each sum to the engagement's records, away from
   the logs, then `exit`.

   > **Warning:** Closing the window instead leaves its session unsealed.

3. Open a new terminal. In auto mode, run `tlogger stop` in it, so that the prompt shows `NOREC`.
   Do the rest of this part, and the retention steps, in a terminal that is not recorded. A
   recorded one would copy acme's ids, sums, hosts and screens into another session.

### Check the seals

- A session ended with `exit`, Ctrl+D or `tlogger stop` is sealed; its terminal printed the sum.
- One whose window was closed, or that ended unexpectedly in another way, is not sealed yet.
- `tlogger list` shows every session and its state.

1. In the new terminal, run `tlogger seal --all`. It seals the ended sessions not sealed yet.
2. Run `tlogger verify --all`. It prints each session's verdict between its id and its folder.

For every line, in any folder, that says something other than `ok` or `pruned`, see
[What to do about a verdict](sealing.md#what-to-do-about-a-verdict).

Go on when every acme line says `ok`. If a line cannot become `ok` (`unknown`, `changed`, or
`unsealed` with no fix), note it in the engagement's records and go on. [Archive the
engagement](#archive-the-engagement) says what to do about it.

Then copy the engagement folder's `MANIFEST` to the engagement's records, away from the logs. Only
that copy can show that the logs were changed afterwards. The log folder's `MANIFEST` holds the
sessions without an engagement. [Seal, verify and list](sealing.md#seal-verify-and-list) and
[Keep a copy of the sums](sealing.md#keep-a-copy-of-the-sums) say more.

### A session without a recorder file

`unknown` in `tlogger list` or `tlogger verify --all` means a session without a recorder file: it
can never be sealed, and `tlogger archive` refuses its folder. Never use `tlogger render` on it
without `--stdout`, and look at it only in a terminal that is not recorded.
Decide by the engagement's rules whether to discard or keep it, as
[A session without a recorder file](discard.md#a-session-without-a-recorder-file) says.

### Keep the evidence

The evidence is `output.raw` with `timing` (what the terminal showed, and when). Keep `input.raw`
and `commands.tsv` unchanged with it; the seal and the archive cover all four. The transcript is
derived from the evidence, and its first line says so.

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

When a session of acme stays `unknown`, `changed` or `unsealed`, see
[What to do about a verdict](sealing.md#what-to-do-about-a-verdict). archive's message names the
`--older-than DAYS` that leaves it out, with every later session. For the oldest, none fits: keep
the engagement folder as it is, without an archive, and note it in the engagement's records.

[Picking DAYS](discard.md#picking-days) shows how to choose DAYS.

[Archiving](retention.md#archiving) and [Checking an archive](retention.md#checking-an-archive)
say more.

### When the retention period ends

The contract says how long you keep the logs; tlogger removes none by itself. When the time comes:

1. Run `tlogger prune acme --archive FILE`, with the archive you made. It removes nothing yet. It
   prints one line per session: `remove`; `finish`, for a session an earlier prune cut short; or
   `keep:` and the reason. Then it prints what stays.
2. Read the plan. prune removes either all the selected sessions or none. It removes them only if
   the archive holds each one unchanged. If even one line says `keep:`, it removes nothing. Each
   session below makes it say `keep:`. `--older-than` can leave out only the newest sessions:
   - an `unknown` session: discard it first if the rules allow it. If not, the `--older-than`
     that prune's last line names leaves it out with every later one; or use the by-hand path;
   - a session that verifies `changed`, or stays `unsealed`: leave it out;
   - a session that holds `transcript.txt.part`, which a render that did not finish left. It is not
     part of the evidence: remove it and run the dry run again;
   - a session folder of mode 0500 (you made it read-only): run `chmod 700` on it and the dry run
     again;
   - a session the archive does not hold, or holds in another state: make a new archive with
     `tlogger archive acme` and run the dry run again with it. The old archive stays in
     `.archive/`; step 4 covers it too.

   **By hand:** if prune still keeps a session you cannot leave out, or there is no archive, do
   [Removing sessions by hand](discard.md#removing-sessions-by-hand) instead of step 3, then step 4.
3. Run the same command with `--delete` added, and type `acme` when it asks. Before it removes each
   session, it writes a line into `PRUNED` in the engagement folder. It prints the same lines:
   copy them into the record of what you destroyed.
4. Destroy every other copy the contract says to destroy, or hand it over as it says.
   [Where copies exist](retention.md#where-copies-exist) lists them:
   - every archive of acme in `.archive/`, and its copies elsewhere;
   - the transcripts you exported;
   - the copies of sessions you made by hand, such as the `cp -a` copy of an `unknown` session;
   - the zsh history and the scrollback of your terminals;
   - `rc-backups/` and `quarantine/` in the state folder: `~/.local/state/tlogger`, or `tlogger`
     under `XDG_STATE_HOME` when that is set. They hold copies of your `.zshrc`, and what a move
     from an older logger took out;
   - backups and snapshots.

   To clean up `rc-backups/` and `quarantine/`:
   1. Run `tlogger stop`, so that no session copies the search.
   2. Search both for this engagement's hosts, for example with
      `grep -l <host> <state folder>/rc-backups/* <state folder>/quarantine/*`.
   3. Delete the files that hold this engagement's hosts or passwords. Keep the other rc backups:
      they are how you get an earlier `.zshrc` back.

   > **Warning:** Removing a file does not erase its data from the disk. Only destroying the
   > volume's key or the drive's contents does. Do that only to a volume that holds this engagement
   > alone, never to one that also holds other engagements' logs.
   > [Removing is not destroying](retention.md#removing-is-not-destroying) says more.

The `MANIFEST` keeps the removed sessions' lines, so `tlogger verify --all` says `pruned` for each:

```text
20261112T100000Z-a1B2c3  pruned  ~/.local/state/tlogger/sessions/acme
```
[Pruning](retention.md#pruning) says more.

### Remove the recorder

Uninstall only after the retention steps: it removes the `tlogger` command too. If you uninstall
earlier, install tlogger again when the retention period ends, to verify, prune and discard.

1. When you are done, run `tlogger stop` in this terminal, and end the other recorded terminals.
   Once the code is gone, a terminal that still records cannot seal its session.
2. In this terminal, no longer recorded, run `tlogger uninstall`. It adds one more rc backup, takes
   the block out of your `.zshrc` and removes the plugin.

Uninstall deletes nothing in the log folder or the state folder: the logs, archives, `MANIFEST`,
`PRUNED` and `rc-backups/` stay. [Uninstall](install.md#uninstall) says more.
