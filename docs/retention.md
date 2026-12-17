# Keeping and removing logs

This page covers how you keep and remove the logs of an engagement. You pack them into an
archive, check and restore it, prune the archived sessions, and learn what removal leaves behind.

- [The four commands](#the-four-commands): archive, prune and discard at a glance.
- [Archiving](#archiving) and [Checking an archive](#checking-an-archive).
- [Restoring a session](#restoring-a-session) and [Pruning](#pruning), with [The record: PRUNED](#the-record-pruned),
  [Verifying after a prune](#verifying-after-a-prune) and [A prune cut short](#a-prune-cut-short).
- [What cannot be undone](#what-cannot-be-undone), [Removing is not destroying](#removing-is-not-destroying)
  and [Where copies exist](#where-copies-exist).

## The four commands

tlogger never removes a log that holds data by itself. There is no retention period, no timer
and nothing that runs as a shell starts.

The plugin removes only the folder of a recording that failed to start, while its logs are still
empty. The contract of the engagement says how long you keep the logs, and when and how you
destroy them. Four commands help:

| Command | What it does |
|---|---|
| `tlogger archive ENGAGEMENT\|--none [--older-than DAYS]` | Packs the sessions of one folder into a checked `.tar.gz` in `<log folder>/.archive/`. It removes nothing. See [Archiving](#archiving) |
| `tlogger archive --verify FILE` | Checks an archive without unpacking it. See [Checking an archive](#checking-an-archive) |
| `tlogger prune ENGAGEMENT\|--none --archive FILE [--older-than DAYS] [--delete [--confirm NAME]]` | Removes the sessions of one folder that FILE holds with the same sums. See [Pruning](#pruning) |
| `tlogger discard SESSION [--confirm ID]` | Removes one session that is not sealed. See [discard](discard.md) |

- **prune:** FILE must be a checked archive of that folder. prune removes all the sessions or
  none, once you confirm the folder's name. Without `--delete`, it only shows them.
- **discard:** it removes one session that is `unsealed` or `unknown`. It shows the session
  first, and removes it once you confirm its id.

`archive` and `prune` take one folder: `ENGAGEMENT`, an engagement folder of the log folder, or
`--none` for the sessions directly in the log folder. They have no default folder, and never use
the engagement in the config. Both need `python3`, not `python3-pyte` (see
[What they need](viewing.md#what-they-need)).

`--older-than DAYS` takes only the sessions that started more than DAYS times 24 hours ago. It
goes by the UTC time in the session id, never by file times.

Both refuse, and write nothing, while `logdir_mount` is set and its volume is not mounted or does
not hold the log folder. So no copy lands on the disk beneath.

## Archiving

End every terminal that records into the folder first, with `exit` or Ctrl+D, or run
`tlogger stop` there. archive refuses a session that a terminal still records into (`recording`).
It also refuses one that a closed window left `unsealed`; `tlogger seal --all` seals it. So run
`tlogger archive` in a terminal that does not record into the folder.

```bash
tlogger archive acme
```

It names the number of sessions and the archive it wrote, then ends with:

```text
tlogger: SHA-256 of the archive: 5e884898…; keep it apart from the logs
tlogger: the archive lies on the same volume as the logs; copy it to encrypted storage elsewhere
```

> **Warning:** An archive is a cleartext copy of every password typed in its sessions. tlogger
> never encrypts, uploads or deletes an archive, and cannot follow where a copy goes. `.archive`
> lies on the same volume as the logs. So an archive there guards against mistakes, not against
> the loss of that volume: copy it to other encrypted storage, or hand it over encrypted.

### The archive file

- The archive is `<name>-<UTC time>.tar.gz`. `<name>` is the engagement, or for `--none` the
  last part of the log folder's path.
- Beside it, `<archive>.sha256` holds its sum, so that `sha256sum -c` works in `.archive`.
- Both are 0400. archive never replaces a file.
- archive creates `.archive` with mode 0700 when it is missing.

### What it holds

- The folder's `MANIFEST`.
- For each session: the files its `SHA256SUMS` lists, `SHA256SUMS` and `SEAL`.
- Not `transcript.txt`, which `tlogger render` can make again, and no `.part` files.
- The members are regular files only, with their modes and their times.
- Their owner is 0, with no user name, so that the archive does not name your account.

archive reads the archive back through the check of `--verify` before it keeps it. Only then
does it print its SHA-256. Keep that sum apart from the logs, as you keep the seal's.

### When archive refuses

archive refuses, and writes nothing, when a session is not `ok`, and says what to do. For
`unsealed`: `tlogger seal --all`. For `unknown` and `changed`: the `--older-than DAYS` that leaves
it out with every later session, or, for the oldest, that none fits. No session: exit 3.

It also refuses:

- a file to copy that is a symlink, not a regular file, another user's, or has a second hard link;
- a folder that fails the stricter check in
  [Which folders are checked](viewing.md#which-folders-are-checked);
- an `.archive` that is a symlink, not a folder, another user's, or not 0700.

## Checking an archive

`tlogger archive --verify FILE` reads the archive as a stream, and unpacks and writes nothing.

- It prints `<session>  ok` or `<session>  changed` for each session.
- It exits 0 when every one is `ok`, and 1 otherwise. It names each fault on stderr.
- A FILE that is missing, not gzip or cut short exits 1.

`archive --verify` applies the rules of `tlogger verify` to each session, and also checks:

- the `.sha256` file beside FILE. Without that file, it says so and prints the archive's SHA-256
  to compare with the one that archive printed;
- the names and types of the members, and that nothing follows the end of the archive;
- that the archived `MANIFEST` is the start of the `MANIFEST` of the folder whose name the archive
  holds. That folder is the engagement folder of that name, or the log folder itself for an
  archive made with `--none`.

The check compares the archived `MANIFEST` with the live one only when the live `MANIFEST` or
`PRUNED` names a session of the archive. Such a folder is called linked.

- In a linked folder, an emptied or missing `MANIFEST` fails the check.
- A `MANIFEST` that cannot be read fails it, linked or not.
- A `PRUNED` that cannot be read, where the `MANIFEST` names no session in the archive, fails it,
  linked or not.
- Otherwise a folder that is not linked, as on another computer, is not compared. A copy checked
  there is checked by itself.
- A folder whose `MANIFEST` and `PRUNED` were both removed is no longer linked. So the check
  cannot tell that they are gone.

`ok` means that the archive is whole and agrees with itself. Its SHA-256, compared with the sum
you kept apart, shows that it is the archive you made.

## Restoring a session

Unpack an archive as yourself, never with `sudo`, into a new private folder outside the log folder.
Never unpack it into the log folder, where the archived `MANIFEST` would replace the live one.
Then verify each session:

```bash
(umask 077 && mkdir restore && tar -xzf acme-20261120T090000Z.tar.gz -C restore) &&
  tlogger verify restore/acme/20261112T100000Z-a1B2c3
```

- As root, tar would give the files owner 0, as stored, and tlogger refuses another user's files.
- Without `umask 077`, the unpacked folders get the modes of your usual umask.
- To put a session back, move only its session folder into its old folder, on the computer that
  made the archive. Its `MANIFEST` line is still there, so it verifies `ok` again. In another
  folder of that name, the line is missing.

## Pruning

```mermaid
flowchart TD
  S{"--delete outside a terminal, without --confirm?"}
  S -->|yes| X0[Exit 2, nothing changes]
  S -->|no| T{Any session to take?}
  T -->|no| X6[Exit 3, nothing changes]
  T -->|yes| U{FILE passes its check?}
  U -->|no| X7[Exit 1, nothing changes]
  U -->|yes| A[Plan: one line per session]
  A --> B{Every session remove or finish?}
  B -->|no| X1[Refuse the whole run, exit 1]
  B -->|yes| C{"--delete given?"}
  C -->|no| X2[Dry run ends, exit 0]
  C -->|yes| D{Folder name confirmed?}
  D -->|wrong name| X3[Exit 1, nothing changes]
  D -->|yes| E{FILE same and flushed to the disk?}
  E -->|changed, gone or cannot flush| X4[Exit 1, remove nothing]
  E -->|yes| F[Next session, oldest first: check it again]
  F -->|session changed, or FILE changed| X5[Exit 1, this and later sessions stay]
  F -->|unchanged| G[Append its PRUNED line and flush it]
  G -->|cannot flush| X9[Exit 1, this and later sessions stay whole]
  G --> H{Unlink its files, SEAL last: each one goes?}
  H -->|an unlink fails| X8[Exit 1: a prune cut short]
  H -->|yes| I[rmdir its folder]
  I -->|more sessions| F
  I -->|no more sessions| Z[Done]
  click X8 "#a-prune-cut-short" "A prune cut short"
  click X9 "#a-prune-cut-short" "A prune cut short"
```

1. When no session is selected, prune exits 3 before it checks FILE, and nothing changes.
   Otherwise it checks FILE and every selected session, and prints its plan.
2. When one session is kept, it refuses the whole run and exits 1.
3. Without `--delete`, the dry run ends there. It exits 0.
4. With `--delete`, you confirm the folder's name. A wrong name exits 1, and nothing changes.
   Outside a terminal, `--delete` needs `--confirm NAME`, or prune exits 2 before step 1.
5. prune checks FILE again and flushes it. When FILE changed or is gone, or cannot be flushed,
   prune removes nothing.
6. For each session, oldest first, prune checks the session and FILE again. When either changed,
   it exits 1, and this and later sessions stay. Otherwise it appends and flushes the `PRUNED`
   line, unlinks the files with `SEAL` last, and removes the folder with `rmdir`. When the line
   cannot be flushed, prune exits 1, and this session and the later ones stay whole. When a file
   cannot be removed, prune exits 1: [a prune cut short](#a-prune-cut-short).

### The dry run

`tlogger prune` with `--archive` and no `--delete` is a dry run. It prints its plan, one line per
session that it takes, then what stays, and changes nothing:

```bash
tlogger prune acme --archive ~/.local/state/tlogger/sessions/.archive/acme-20261120T090000Z.tar.gz
```

```text
20261112T100000Z-a1B2c3  remove
20261113T090000Z-d4E5f6  remove
20261114T080000Z-g7H8i9  keep: it holds transcript.txt.part, which the seal does not cover
```

The third session is kept: a `transcript.txt.part` is what a render that did not finish left.
Remove it and run the dry run again; `render` also refuses until you remove it (see
[render](viewing.md#render)).

A last line, `stays:`, names what stays: the folder, its `MANIFEST` and `PRUNED`, every session
not listed, and `.archive`.

Each session is `remove`, `finish` for a prune cut short (see
[A prune cut short](#a-prune-cut-short)), or `keep:` with the first reason that holds.

### When prune removes a session

prune removes a session only when all of these hold:

- It is sealed and verifies `ok`.
- FILE passes the whole check of `archive --verify`, and holds this same folder by name.
- FILE has a `MANIFEST` that is the start of this folder's `MANIFEST`.
- FILE holds the session with the same sum as its `SEAL` and its `MANIFEST` line.
- Its folder holds nothing but the files its `SHA256SUMS` lists, `SHA256SUMS`, `SEAL` and
  `transcript.txt`. A `.part` file of `render` or `seal` keeps it. Any other entry makes it
  `changed`, which keeps it too.
- Its folder and files are yours, with no symlink and one hard link each.
- Its folder passes the stricter check in
  [Which folders are checked](viewing.md#which-folders-are-checked).
- You may write in its folder and search it. prune never runs `chmod`, so a session folder of
  mode 0500 is kept when the plan is made.

It is all or nothing: when one session is kept, prune refuses the whole run and exits 1. Its last
line names the `--older-than DAYS` that leaves out the kept sessions, or says none fits. Or make a
new archive. Remove a kept `transcript.txt.part` and run the dry run again.

A dry run exits:

- 0 when `--delete` would go ahead. The real run may still stop if FILE cannot be flushed.
- 1 when a session is kept or FILE fails its check.
- 3 when there is no session to take.

### Which FILE prune takes

prune does not take every FILE. It refuses:

- one in memory (`tmpfs`), unless the logs lie there too;
- one on an overlay, as the root of a live system is, unless the logs lie on the same one;
- one that lies in a session it would remove.

A restart may empty memory or an overlay. prune looks only at the file system that FILE lies on,
not below it. So it does not see a container file, a loop device, zram or a FUSE folder in memory.

prune also refuses an archive whose file name holds a space or a control character, as it would
split the `PRUNED` line. archive never makes such a name: `archive --none` refuses a log folder
whose name holds one, and an engagement name holds none.

### Deleting

Add `--delete` to remove the sessions. prune prints the plan first. On a terminal, it asks you to
type the folder's name: the engagement, or for `--none` the last part of the log folder's path.

> **Warning:** Only the archive brings removed sessions back. Removing is not wiping: the data is
> gone from the folder, but not from the disk. See [What cannot be undone](#what-cannot-be-undone)
> and [Removing is not destroying](#removing-is-not-destroying).

- `--confirm NAME` gives that answer without the question.
- Outside a terminal, `--delete` needs `--confirm`, or prune exits 2.
- Any other name exits 1, and nothing changes.

Then prune looks at FILE again, as it is about to be the only copy:

1. It flushes FILE and the file system it lies on to the disk.
2. It asks the system to drop what the cache holds of FILE.
3. It compares the SHA-256 of FILE with the one it checked.

When FILE changed or is gone, or cannot be flushed, prune removes nothing. Where the file system
cannot flush, copy FILE to another disk, and prune with that copy. Before it removes a session,
prune compares the device, inode, size and times of FILE, and stops when they changed.

prune works on one session at a time, oldest first. While it does, it holds off HUP, INT, PIPE,
QUIT and TERM. So a pager on its output that you quit early stops nothing. For each session,
prune:

1. checks the session again;
2. appends its line to `PRUNED`, flushes it to the disk and prints it;
3. removes the files that `SHA256SUMS` lists, `transcript.txt`, `SHA256SUMS` and `SEAL` last, each
   by its own name with `unlink`;
4. removes the empty folder with `rmdir`.

It never uses `rm -r` or a glob, and follows no symlink. When it is done, it names the number of
sessions it removed and the `PRUNED` file that records them.

prune never removes:

- a `MANIFEST` or `PRUNED`;
- an engagement folder, even an empty one, or the log folder;
- `.archive` or an archive;
- the rc backups or the quarantine.

## The record: PRUNED

`PRUNED` lies beside the `MANIFEST` of the folder, with mode 0600, and only grows. Each line holds
these fields, split by two spaces:

- the time of the removal in UTC;
- the session;
- the SHA-256 of its `SHA256SUMS`;
- the archive's file name;
- the archive's SHA-256;
- the tlogger version.

```text
<UTC time>  <session>  <sum of SHA256SUMS>  <archive file name>  <archive sum>  tlogger <version>
```

prune prints the same lines, so that you can copy them into the record of what you destroyed.
`PRUNED` holds no log content. But it names the folder and the sessions, so it stays on the
encrypted volume too.

prune leaves `MANIFEST` alone. So a copy of it that you kept apart still matches the live one byte
for byte. Plain `sha256sum -c MANIFEST` reports a pruned session as a missing file; use
`sha256sum -c --ignore-missing MANIFEST`.

## Verifying after a prune

`tlogger verify --all` also reads the `MANIFEST` of the log folder and of each engagement folder.
It uses them for the verdicts `pruned`, `moved` and `missing` of
[Verdicts](sealing.md#verdicts). After a prune of `acme`, with a session deleted by hand from the
log folder, it may print:

```text
20261104T101500Z-a1B2c3  missing  ~/.local/state/tlogger/sessions
20261112T100000Z-a1B2c3  pruned  ~/.local/state/tlogger/sessions/acme
20261121T090000Z-d4E5f6  ok  ~/.local/state/tlogger/sessions/acme
```

For each `missing` session, stderr says that its folder is gone and that `PRUNED` does not record
it. It names the line to append to `PRUNED` if you removed it on purpose, such as:

```text
2026-11-28T10:00:00Z  20261104T101500Z-a1B2c3  <sum>  -  -  by hand
```

With that line appended, `verify --all` says `pruned` for it.

## A prune cut short

A power loss, or a removal that fails, as on an immutable file, can stop prune inside a session.
A failed removal makes prune exit 1 and name the file. The sessions it had not reached stay.

The `PRUNED` line comes before the first removal, and `SEAL` goes last. So that session verifies
`changed`, unless its first file could not go (see below), and `verify --all` adds:

```text
tlogger: 20261112T100000Z-a1B2c3: a prune was cut short; run the same prune again
```

Run the same prune, with the same archive, once the cause is fixed. Its plan says `finish` for
that session, and it removes the rest. It does so only while every file left is either:

- a 0400 file of yours that the archive holds with the same sum;
- or `transcript.txt`.

The finish adds no second `PRUNED` line: the one written first stays. A session left with no file
at all also counts as `changed`, with the same line. Once the folder is gone, `verify --all` says
`pruned`.

prune may stop before the first file of a session goes, as when `PRUNED` cannot be flushed to the
disk. Then the session stays whole and verifies `ok`, with no line about a prune. A session put
back after a prune looks the same. The next prune removes it as any other and adds a new `PRUNED`
line, so `PRUNED` may hold more than one line for it.

## What cannot be undone

- A session that `prune --delete` removed: only its archive brings it back, as
  [Restoring a session](#restoring-a-session) describes.
- A session that `discard` removed. No archive holds it, so nothing brings it back.
- `PRUNED` and `MANIFEST` lines. Both only grow, and tlogger never removes either.
- An archive, once it exists, as [Archiving](#archiving) warns.

## Removing is not destroying

prune and discard remove files from a file system. That is not secure erasure:

- An SSD or NVMe drive remaps writes, and old blocks stay until it reuses them.
- Copy-on-write file systems, snapshots (btrfs, LVM, VM snapshots, Timeshift) and journals keep
  older copies.
- `shred` does not help in these cases.
- On a LUKS volume, removed data stays as ciphertext in free space, which anyone with the key or
  the unlocked volume can read.

Real destruction means destroying the key or the drive's contents:

- `cryptsetup luksErase` on a volume used only for that engagement, together with every backup of
  its header;
- or the drive's own crypto erase or secure erase.

These need root, are your own act, and tlogger never runs them.

To destroy one engagement's data alone, give the engagement a LUKS volume of its own. Mount it as
the log folder, with `logdir_mount`, for the length of the engagement.

> **Warning:** Never mount it as an engagement folder. `logdir_mount` guards only the log folder,
> and a recording creates a missing engagement folder on whatever lies beneath.

Never delete evidence from a file manager either. Its trash keeps the files, in a `.Trash` folder
on the same volume or in your home folder's trash.

## Where copies exist

What a session holds can live on outside its session folder. Destroying it means every copy:

- the logs in the session folders, and each `transcript.txt` that `render` or `show` made;
- the copies of your rc in `rc-backups/`, and what a move from an older logger put into
  `quarantine/`;
- every archive, in `.archive/` and wherever you copied it;
- the copy of `timing` that `tlogger replay` makes in a private temp folder, and removes again
  when the replay ends;
- the zsh history file, which holds the commands typed in recorded terminals, with any password
  given on a command line;
- the scrollback of your terminals;
- backups and snapshots of the disk or of the virtual machine.
