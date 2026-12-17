# Discarding a session that is not sealed

`tlogger discard` removes one session that is not sealed, for good. This page covers which
sessions it takes, when it refuses, and how it removes a session.

- [Which sessions discard takes](#which-sessions-discard-takes): unsealed and unknown sessions,
  and how to name one.
- [A session without a recorder file](#a-session-without-a-recorder-file): how to look at an
  `unknown` session, and whether to discard or keep it.
- [Sessions that prune keeps](#sessions-that-prune-keeps): picking DAYS, and removing sessions by
  hand.
- [When discard refuses](#when-discard-refuses): every check that stops it.
- [How discard removes a session](#how-discard-removes-a-session): the confirm step, the lock,
  the `PRUNED` line and the removal.

## Which sessions discard takes

`archive` and `prune` take only sealed sessions. Two kinds of session are left over:

| Verdict | Example | Stays until |
|---|---|---|
| `unsealed` | a session whose window was closed | you seal it with `tlogger seal`, or remove it |
| `unknown` | a session with no readable recorder file, which [seal refuses](sealing.md#verdicts) | you remove it |

A sealed session can be archived. So when an `unsealed` session may be evidence, seal it and keep
it.

`tlogger discard` removes either kind for good:

```bash
tlogger discard 20261112T100000Z-a1B2c3
```

- SESSION is required: a session id or a path to a session folder, as for `seal` and `verify`.
- discard takes one session at a time.

### A session named by its path

You can name a session by its path instead of its id. If that path lies in the log folder, or in
a folder of it, discard runs every check below that it runs for an id.

- The folders are compared by device and inode. So a path through a symlink, a second mount or a
  bind mount of the log folder counts too.
- For that, discard by path must know where the log folder lies. It reads the config, and needs
  zsh and `HOME`, as other commands do.

## A session without a recorder file

`tlogger verify --all` and `tlogger list` show `unknown` for a session without a recorder file. It
can never be sealed, and `tlogger archive` refuses its folder while the session is in it.

It may hold a whole recording, so look at it first.

> **Warning:** View or search an engagement's logs only in a terminal that is not recorded: run
> `tlogger stop` first; the prompt then shows `NOREC`. A recorded terminal copies everything it
> shows into its own session.

This pages its transcript and changes nothing:

```bash
tlogger render --stdout <id> | less
```

`tlogger show <id>` also writes nothing into an unknown session's folder. Do not use
`tlogger render <id>` without `--stdout`: it writes `transcript.txt` into the folder. That counts as
a change, and `tlogger discard` refuses an unknown session for 10 minutes after a change, as
[When discard refuses](#when-discard-refuses) says.

Then decide by the engagement's rules:

- If they allow you to destroy it, run `tlogger discard <id>`. It is gone for good, and no archive
  holds it. The engagement folder can then be archived.
- If they say to keep it, or you are not sure, do not discard it. Keep the engagement folder as it
  is and note the session in the engagement's records. `--older-than DAYS` leaves out the
  sessions of the last DAYS days. So `tlogger archive acme --older-than DAYS` can archive the other
  sessions only if this session is the newest one. See [Archiving](retention.md#archiving).

For a second copy, copy its folder with `cp -a` to encrypted storage outside the log folder. Never
copy it to an unencrypted folder: it holds every password typed. The copy has no seal. In the log
folder or an engagement folder, it would count as one more session.

## Sessions that prune keeps

`prune` removes all the selected sessions or none. A session it keeps, such as an `unknown` or a
`changed` one, stops the whole run. prune's last line then names an `--older-than DAYS` that leaves
it out, as archive's message does for an `unknown` or a `changed` session.
[Picking DAYS](#picking-days) says what that DAYS does.

### Picking DAYS

To pick DAYS, read each start time from the session id: `20261112T100000Z` is 12 Nov 2026, 10:00
UTC. `--older-than DAYS` takes a session only if it started earlier than DAYS×24 hours before now.
Pick DAYS so that the sessions you want to leave out started within the last DAYS×24 hours, and
all the others started before that. Check the selection with the dry run of `prune`, which
removes nothing.

`--older-than DAYS` leaves a session out only with every later session. So for the oldest
session, archive and prune say that no DAYS fits. For any other, they name the smallest DAYS that
leaves it out now, with no margin.

DAYS is a whole number, so the cut-off moves back from now in steps of 24 hours. The cut-off also
moves with the clock. So a run some time later may take the session again and refuse; it then
needs DAYS+1.

When the last session to take and the first to leave out started less than 24 hours apart, maybe
no DAYS fits today. One fits within the next 24 hours.

### Removing sessions by hand

Use this when prune still keeps a session you cannot leave out, or when there is no archive. The
retention steps of [the guide](guide.md#when-the-retention-period-ends) then skip their step 3.

1. Check the archive, if there is one, with `tlogger archive --verify FILE`.
2. Remove each session folder you may destroy with `rm -rf -- <folder>`. Never remove one you
   decided to keep.
   - Run `tlogger list` first, and remove no session that shows `recording`.
   - Before you remove a sealed session, make sure that `tlogger archive --verify FILE` listed it
     as `<id>  ok`. If it did not, make a new archive first, or note in the engagement's records
     that no archive holds it.
3. Run `tlogger verify --all`. On stderr it prints, for each removed session, a line that ends
   with `append this line to <folder>/PRUNED: <line>`.
4. Copy the end of the message, from the UTC time to the end of the line. Append it to the
   `PRUNED` file that the message names, with its double spaces kept:

   ```bash
   printf '%s\n' '<line>' >> "<folder>/PRUNED" && chmod 600 "<folder>/PRUNED"
   ```

   The line looks like `2026-11-28T10:00:00Z  <id>  <sum>  -  -  by hand`. verify splits its
   fields at two spaces, so keep `<line>` in single quotes: unquoted, the shell splits it, and
   `printf` writes each field on a line of its own.

   Keep `<folder>` in double quotes too, for a folder name with a space. The message shows a
   folder in your home as `~/...`; inside the quotes write it as `$HOME/...`, since the shell does
   not expand `~` there. The append creates the file if it is missing; mode 0600 is the one
   tlogger gives it.
5. No `MANIFEST` names an `unsealed` or `unknown` session, so verify prints no line for it. Write
   that line yourself, with `-` for the sum: `<UTC time>  <id>  -  -  -  by hand`.

[Verifying after a prune](retention.md#verifying-after-a-prune) says more.

## When discard refuses

discard refuses, exits 1 and changes nothing when any of these holds.

**The session is or may be sealed:**

- its folder holds `SEAL`, `SHA256SUMS` or a temp file of either;
- the `MANIFEST` beside it has a line for it;
- for a session in the log folder or a folder of it: the `MANIFEST` of the log folder or of any
  engagement folder has a line for it;
- one of its logs has mode 400, as seal leaves them, so it may be a sealed session whose seal is
  gone.

**The session may still be recorded:**

- Its recorder still runs: it verifies `recording`, or a process writes it, recorder file or not.
  - Any process, whatever its name, that holds the session's `output.raw`, `timing` or
    `input.raw` open for writing counts.
  - A process named `script` whose command line names the session's `output.raw` counts as well.
  - A `tlogger replay` or a `less` of the session only reads, and does not count.
- It has no recorder file, and its folder or a file in it changed in the last 10 minutes. A
  terminal that writes no recorder file may still record into it.
  - A change counts by the file's change time too, which `touch` cannot set back.

**The folder holds something unexpected:**

- its folder, named by a path, has a space or a control character in its name, which a `PRUNED`
  line cannot hold;
- its folder holds anything but the files that
  [What is recorded](recording.md#what-is-recorded) lists and `transcript.txt.part`. Dot files
  count;
- a file in it is a symlink, not a regular file, another user's, or has a second hard link.

**The folders are not safe or not yours to change:**

- Its folder fails the stricter check of
  [Which folders are checked](viewing.md#which-folders-are-checked), or you may not read, write
  and search it.
  - discard never runs `chmod`. When you follow its own advice, `chmod go-w` on the folder, that
    counts as a change. So for a session without a recorder file, the next run waits 10 minutes.
- The folder that holds the session fails that check, or you may not write in it.
- For a session in the log folder or a folder of it: the volume that `logdir_mount` names is not
  mounted.

**The records beside it cannot be trusted:**

- `PRUNED` beside it is a symlink, not a regular file, another user's, or has a second hard link;
- the `MANIFEST` beside it cannot be read;
- for a session in the log folder or a folder of it: the `MANIFEST` of the log folder or of any
  engagement folder cannot be read.

## How discard removes a session

The steps, in order:

1. Check the session, as [When discard refuses](#when-discard-refuses) lists.
2. Show the session, and ask you to confirm.
3. Hold off signals, go into the folder and take the lock.
4. Check the session again.
5. Append a line to `PRUNED`.
6. Remove the files, then the empty folder.

Each step stops discard with exit 1 when it fails. Outside a terminal, a missing `--confirm ID`
stops it with exit 2 before step 1. Nothing is removed before step 6.

### Showing and confirming

discard shows the session, as `tlogger list` shows it: its start in UTC from its id, its
recorded time and its number of commands.

```text
session   20261112T100000Z-a1B2c3
folder    ~/.local/state/tlogger/sessions
state     unsealed
start     2026-11-12T10:00:00Z
length    00:01:00
commands  2
```

> **Warning:** discard cannot be undone. Removing is not wiping: the data is gone from the
> folder, but not from the disk. See
> [Removing is not destroying](retention.md#removing-is-not-destroying).

How you confirm:

| Where | How |
|---|---|
| on a terminal | it says `this cannot be undone` and asks you to type the session's id |
| any run | `--confirm ID` gives that answer without the question |
| outside a terminal | `--confirm ID` is needed, or discard exits 2 |

Any other id exits 1 with `tlogger: nothing changed`.

### The lock

Then discard holds off HUP, INT, PIPE, QUIT and TERM, goes into the session's folder and takes a
lock on it. `seal` takes the same lock for its whole run on a session. So the two never work on
one session at once:

- A seal that runs first makes discard find the session sealed. One that comes later waits until
  discard is done.
- When another command holds the lock for 10 seconds, discard exits 1 and removes nothing.
- Seal in that case refuses that session with
  `another tlogger command works on session <id>; try again`.
- A lock that cannot be taken at all, as on some network file systems, is not waited for. seal and
  discard go on without it, as they do without `flock`.

### The check again and the PRUNED line

discard checks the session again. When its folder is no longer the one it showed, as when it was
moved or replaced, it exits 1 with `its folder changed while discard checked it` and removes
nothing.

Otherwise it appends a line to `PRUNED` in the folder that holds the session:

- it creates the file with mode 0600 when there is none;
- it flushes the line to the disk;
- it prints the line.

```text
2026-11-28T10:00:00Z  20261112T100000Z-a1B2c3  -  -  -  discarded unsealed by tlogger X.Y.Z
```

The three dashes stand where prune writes:

- the sum of `SHA256SUMS`;
- the archive's file name;
- the archive's sum.

So `verify --all` never counts this line as the prune of a sealed session of that id. When the
line cannot be written or flushed, discard exits 1 and removes nothing.

### The removal

Only then does discard remove each file by its own name with `unlink`, and the empty folder with
`rmdir`. It removes the files in this order:

1. the files a session may lack;
2. `timing` and `output.raw`;
3. the `recorder` file, last.

Its last line names the session and `PRUNED`. It says that the session's data is gone from this
folder but not wiped from the disk.

### When a removal fails

When a removal fails, as on an immutable file, discard exits 1 and names the file. Then:

- **While `timing` and `output.raw` are still there:** fix the cause and run discard again. It
  works as the first run did, and writes another line to `PRUNED`.
  - For a session without a recorder file, the files the first run removed count as a change to
    its folder. So that rerun refuses until 10 minutes have passed since the newest change to the
    folder or a file in it.
- **Once either of `timing` and `output.raw` is gone:** the folder no longer counts as a session
  folder. discard says so, and you remove what is left by hand.

### What discard leaves alone

discard never touches:

- the `MANIFEST`;
- other sessions;
- the folder that holds the session, except for `PRUNED`;
- `.archive` or an archive.

`verify --all` names a discarded session no more.
