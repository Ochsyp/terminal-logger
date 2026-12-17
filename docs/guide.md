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

When the checks pass, unpack and install from the same folder. On a first install, use manual
mode. On an upgrade, leave out `--mode`: install then keeps the mode the config already has.

- `--mode manual` records only after `tlogger start`. So no terminal records before the log
  folder is set and checked.
- `--mode auto` records every new terminal as its shell starts. That suits an engagement: no
  terminal is forgotten. Switch to it with `tlogger mode auto` in
  [Check the log folder](#check-the-log-folder).
- Installed in auto mode, the first terminals record into the default folder, perhaps
  unencrypted. And once `logdir=` changes, `tlogger list`, `tlogger seal` and `tlogger archive`
  no longer see those sessions.

> **Warning:** `install` changes your zsh startup file, `.zshrc`. Add `--dry-run` to see the plan
> and the change to your `.zshrc` without writing anything.

```bash
tar -xzf terminal-logger-X.Y.Z.tar.gz &&
cd terminal-logger-X.Y.Z &&
./bin/tlogger install --mode manual
```

The README's [Install](../README.md#install) section and
[What install does](install.md#what-install-does) say more.

### Guard the volume

With the default log folder, skip this section for now. If `tlogger doctor`, in the next section,
warns on its `volume` line, leave `logdir=` as it is: only add the `logdir_mount=` line that doctor
prints, as step 3 says. When the logs live on a volume of their own, such as one at `/srv/work`:

1. Mount the volume. tlogger does not create it: create and mount a LUKS volume yourself, as
   cryptsetup(8) describes. That needs root; your distribution's documentation on disk encryption
   shows the steps. Stay in manual mode until it is done.
2. Create the log folder only while the volume is mounted: an unmounted mount point is a plain
   folder on the unencrypted disk. If the volume's top folder belongs to root, create it once:

   ```bash
   sudo install -d -o "$USER" -m 700 /srv/work/tlogger
   ```

3. In `~/.config/tlogger/config`, change the `logdir=` line that `install` wrote; do not add a
   second. Put the `logdir_mount=` line below it, with the volume's mount point, replacing any
   there. A key twice with different values, or a space before the key or the `=`, stops every
   recording. With a symlink in the path, write both as the real path that `readlink -f` prints:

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

A recording refuses a log folder of another user, or one that its group or others may write. It
creates a missing one only as [Kill switches and refusals](settings.md#kill-switches-and-refusals)
lists: the default folder without `logdir_mount=`, or one on the mounted volume where you may write.

### Check the log folder

Open a new terminal; in manual mode it does not record. Run `tlogger doctor` there. It changes
nothing. It checks whether:

- the log folder lies on encrypted storage that keeps Unix permissions;
- the folder is private;
- its volume is mounted.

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

Open a new terminal. In manual mode, run `tlogger start` first.

- It prints a green line that starts with `tlogger: recording session <id>`.
- The prompt shows `[REC]` in green.
- `tlogger status` names the state, the session, the mode, the log folder and the engagement.

No engagement is named yet, so this test terminal records into the log folder itself. Exit it
once you have named the engagement: that seals its session there.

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
over the screen.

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
record by hand with `tlogger start`.
[Kill switches and refusals](settings.md#kill-switches-and-refusals) lists the causes.

## After the engagement

### Look at a session

Always give the session id, its folder's name, which `tlogger list` shows. Without an id, a
command takes the newest session, often this terminal's own.

| Command | What it does |
|---|---|
| `tlogger render <id>` | writes `transcript.txt`, a plain-text transcript, into the session's folder |
| `tlogger show <id>` | pages that transcript, and renders it first when needed |
| `tlogger replay <id>` | plays the session back at its recorded pace |

For a session that `tlogger list` shows as `unknown`, use `tlogger render --stdout <id> | less`
instead; see [A session without a recorder file](#a-session-without-a-recorder-file).
[Render and show](viewing.md#render-and-show), with the replay keys and options, says more.

### Close the engagement

1. Run `tlogger engagement --none`, so that the next sessions go into the log folder again. Or run
   `tlogger engagement` with the next job's name, for that job's folder.
2. End every recorded terminal (the prompt shows `REC`) with `exit` or Ctrl+D, or run
   `tlogger stop` in each.

   > **Warning:** Closing the window instead leaves its session unsealed.

   In auto mode the window closes right after the seal, so you may not see the sum. In manual mode
   the terminal stays open after `exit`: copy the sum it prints to the engagement's records, away
   from the logs.

3. Open a new terminal. It records into the log folder or the next job's folder, not into acme.

### Check the seals

- A session that ended with `exit`, Ctrl+D or `tlogger stop` was sealed then, and the terminal
  printed its sum.
- One whose window was closed, or that ended unexpectedly in another way, is not sealed yet.
- `tlogger list` shows every session and its state.

1. In the new terminal, run `tlogger seal --all`. It seals the ended sessions not sealed yet.
2. Run `tlogger verify --all`. It prints a verdict for every session, between the session id and
   its folder. The new terminal records in auto mode, so its own session says `recording`.

If a line of acme says anything but `ok`, see [What to do about a
verdict](sealing.md#what-to-do-about-a-verdict). Do the same for a line of any other folder, unless
it says `ok` or `pruned`, or it is this terminal's own session and says `recording`.

Wait until every line of acme says `ok`, or you have recorded each session that cannot become `ok`
(`unknown`, `changed`, or `unsealed` for a reason with no fix). Then copy the engagement folder's
`MANIFEST` to the engagement's records, away from the logs. Only that copy can show that the logs
were changed afterwards. The log folder's `MANIFEST` holds the sessions without an engagement.
[Seal, verify and list](sealing.md#seal-verify-and-list) and
[Keep a copy of the sums](sealing.md#keep-a-copy-of-the-sums) say more.

### A session without a recorder file

`tlogger verify --all` and `tlogger list` show `unknown` for a session without a recorder file. It
can never be sealed, and `tlogger archive` refuses its folder while the session is in it.

It may hold a whole recording, so look at it first. This pages its transcript and changes nothing:

```bash
tlogger render --stdout <id> | less
```

Do not use `tlogger show <id>` for this: it writes `transcript.txt` into the folder. That counts as
a change, and `tlogger discard` refuses an unknown session for 10 minutes after a change.

Then decide by the engagement's rules:

- If they allow you to destroy it, run `tlogger discard <id>`. It is gone for good, and no archive
  holds it. The engagement folder can then be archived.
- If they say to keep it, or you are not sure, do not discard it. Keep the engagement folder as it
  is and note the session in the engagement's records. `--older-than DAYS` leaves out the
  sessions of the last DAYS days. So `tlogger archive acme --older-than DAYS` can archive the other
  sessions only if this session is the newest one.

For a second copy, copy its folder with `cp -a` to encrypted storage outside the log folder. Never
copy it to an unencrypted folder: it holds every password typed. The copy has no seal. In the log
folder or an engagement folder, it would count as one more session.

[Discarding a session](discard.md) says more.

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

[Archiving](retention.md#archiving) and [Checking an archive](retention.md#checking-an-archive)
say more.

### When the retention period ends

The contract says how long you keep the logs; tlogger removes none by itself. When the time comes:

1. Run `tlogger prune acme --archive FILE`, with the archive you made. It removes nothing yet: it
   prints one line per session, `remove`, `finish` for a prune cut short, or `keep:` with the
   reason, then what stays.
2. Read the plan. `prune` removes every selected session or none, and only if the archive holds each
   one unchanged. One session it keeps makes it refuse the whole run:
   - an `unknown` session: discard it first if the rules allow it, or leave it out;
   - a session that verifies `changed`, or stays `unsealed`: leave it out;
   - a session that holds `transcript.txt.part`, which a render that did not finish left. It is not
     part of the evidence: remove it and run the dry run again;
   - a session folder you closed to mode 0500: run `chmod 700` on it and run the dry run again;
   - a session the archive does not hold, or holds in another state: make a new archive with
     `tlogger archive acme` and run the dry run again with it.

   `--older-than` can leave out only the newest sessions. If a kept session is older than one you
   want to prune, or the folder has no archive, remove by hand only the sessions the contract lets
   you destroy. Never remove one you decided to keep.

   Then record each: append the `PRUNED` line that `tlogger verify --all` prints on stderr to the
   `PRUNED` file of the engagement folder. The append creates that file if it is missing; give it
   mode 0600, as tlogger does. For an `unsealed` or `unknown` session, which no `MANIFEST` names,
   write that line yourself with `-` for the sum.
   [Verifying after a prune](retention.md#verifying-after-a-prune) shows the line.
3. Run the same command with `--delete` added, and type `acme` when it asks. Before it removes each
   session, it writes a line into `PRUNED` in the engagement folder. It prints the same lines:
   copy them into the record of what you destroyed.
4. Destroy every other copy the contract says to destroy, or hand it over as it says.
   [Where copies exist](retention.md#where-copies-exist) lists them:
   - the archive in `.archive/`, and its copies elsewhere;
   - the transcripts you exported;
   - the copies of sessions you made by hand, such as the `cp -a` copy of a session without a
     recorder file;
   - the zsh history and the scrollback of your terminals;
   - `rc-backups/` and `quarantine/` in the state folder: `~/.local/state/tlogger`, or `tlogger`
     under `XDG_STATE_HOME` when that is set. They hold copies of your `.zshrc`, and what a move
     from an older logger took out. Search the backups for this engagement's hosts, for example
     with `grep -l <host> <state folder>/rc-backups/*`. Delete a backup file that holds passwords
     or hosts of this engagement. Keep the others: they are how you get an earlier `.zshrc` back.
   - Search `quarantine/` the same way, and delete the files that hold this engagement's hosts or
     passwords.
   - backups and snapshots.

   > **Warning:** Removing a file does not erase its data from the disk. Only destroying the
   > volume's key or the drive's contents does. Do that only to a volume that holds this engagement
   > alone, never to one that also holds other engagements' logs.
   > [Removing is not destroying](retention.md#removing-is-not-destroying) says more.

The `MANIFEST` keeps the lines of the removed sessions, so `tlogger verify --all` then says
`pruned` for each. [Pruning](retention.md#pruning) says more.

### Remove the recorder

Uninstall removes the `tlogger` command too. Uninstall only after the retention steps. If you
uninstall earlier, install tlogger again when the retention period ends, so that you can verify,
prune and discard.

1. When you are done, run `tlogger stop` in this terminal, and end the other recorded terminals.
   Once the code is gone, a terminal that still records cannot seal its session.
2. In this terminal, no longer recorded, run `tlogger uninstall`. It takes the block out of your
   `.zshrc` and removes the plugin.

Your logs and the backups of your `.zshrc` stay. [Uninstall](install.md#uninstall) says more.
