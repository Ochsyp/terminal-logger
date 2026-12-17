# Sealing and verifying

Sealing fixes the sums of a session's logs, so that a later change shows. This page covers how
a session is sealed, the commands that seal and check it, what each verdict means, and what to
do when a session moves.

- [How a session is sealed](#how-a-session-is-sealed): the steps, `SHA256SUMS`, `SEAL` and
  `MANIFEST`.
- [Seal, verify and list](#seal-verify-and-list): the commands, and when `seal` refuses.
- [Verdicts](#verdicts): what `verify` says, its output and its exit status.
- [What to do about a verdict](#what-to-do-about-a-verdict): the next step for each verdict.
- [Moving a session](#moving-a-session): a sealed session moved by hand.
- [Keep a copy of the sums](#keep-a-copy-of-the-sums): why the sums need a copy kept apart.

## How a session is sealed

A recording that ends normally is sealed at once. It ends normally with:

- `exit`;
- Ctrl+D;
- `tlogger stop`.

The terminal then names its sum:

```text
tlogger: sealed session 20261104T101500Z-a1B2c3; SHA-256 of its SHA256SUMS: 9f86d0…
```

Note that sum in the engagement's records, apart from the logs; see
[Keep a copy of the sums](#keep-a-copy-of-the-sums).

A recording that ended unexpectedly is not sealed by itself. Its notice says to run
`tlogger seal`.

Sealing works in this order:

1. It writes `SHA256SUMS` in the session folder, with the SHA-256 of each log and marker.
2. It makes those files and `SHA256SUMS` read-only (0400).
3. It writes `SEAL`, 0400, with the tlogger version, the UTC time and the SHA-256 of
   `SHA256SUMS`. It flushes the files to the disk.
4. It adds the line `<SHA-256 of SHA256SUMS>  <session>/SHA256SUMS` to `MANIFEST` in the folder
   that holds the session.

The folder of step 4 is:

| Session | Folder that holds its `MANIFEST` |
|---|---|
| of an engagement | the engagement folder |
| recorded without an engagement | the log folder |

So there is one `MANIFEST` per folder. Standard tools check the sums:

- `sha256sum -c MANIFEST` in the folder of the `MANIFEST`;
- `sha256sum -c SHA256SUMS` in a session folder.

When the `MANIFEST` line cannot be written, as with a read-only `MANIFEST`, the session is sealed
without it. `tlogger seal` on it adds the line later.

The session folder itself stays 0700, so that `render` can still write `transcript.txt`. That
file is not sealed.

## Seal, verify and list

| Command | What it does |
|---|---|
| `tlogger seal [SESSION \| --all]` | Seals a session whose recording has ended, by default the newest |
| `tlogger seal --all` | Seals every ended session of the log folder and its engagement folders, and names the ones still recorded |
| `tlogger verify [SESSION \| --all]` | Prints a [verdict](#verdicts) for the session, or for every session with `--all` |
| `tlogger list` | Lists the sessions of the log folder and its engagement folders, oldest first |

Each line of `tlogger list` shows:

- the session id;
- the state: `recording`, `ended`, `sealed`, `changed`, or `unknown` without a recorder file;
- the start in UTC;
- the recorded time;
- the number of commands;
- whether a transcript exists;
- the engagement, or `-` for a session directly in the log folder.

`seal --all` and `verify --all` sort the sessions of every folder by id, so by start time.

An engagement folder that you made by hand counts as any other. See
[Which folders are checked](viewing.md#which-folders-are-checked) for what an engagement folder
is. `seal --all` seals its ended sessions too.

### When seal refuses

`seal` refuses:

- a session whose recorder still runs, or one without a `recorder` file;
- a folder that cannot be read, holds an entry that no session holds, or holds a log that is a
  symlink or another user's file; `transcript.txt` does not count;
- a session that was sealed before, as its `MANIFEST` line shows, whose `SEAL` is gone and whose
  logs no longer match that line;
- beside a `MANIFEST` that cannot be read, a session that holds a `SHA256SUMS` or a log of mode
  0400, which may have been sealed before.

For the session whose `SEAL` is gone, `seal` changes no file of it. When its logs match the
`MANIFEST` line, the session gets its `SEAL` again.

[What to do about a verdict](#what-to-do-about-a-verdict) gives the fix for each refusal.

### One machine seals

`seal` tells from the `recorder` file whether the recorder still runs. The file names:

- the process;
- its start time;
- the boot it ran in.

So seal a log folder that two machines share only from the machine that records into it. From
another one, a live recorder counts as gone.

## Verdicts

| Verdict | Meaning |
|---|---|
| `ok` | Sealed, and every file is as sealed |
| `changed` | Sealed, but something no longer matches; stderr names what. The cases are below the table |
| `unsealed` | The recording has ended, but the session is not sealed yet: no `SEAL` and no `MANIFEST` line; `tlogger seal --all` seals it |
| `unknown` | The session has no readable `recorder` file, so tlogger cannot tell whether its recording ended, and `seal` refuses it |
| `recording` | Its recorder still runs; it does not count for the exit status |
| `pruned` | Its folder is gone, and the `PRUNED` file beside its `MANIFEST` records it with the same sum |
| `moved` | Its folder is gone, but another engagement folder, or the log folder itself, holds a session folder of that id with the same sum; that one gets its own line |
| `missing` | Neither of the two above holds |

A session is `changed` when it is sealed and:

- `SEAL` is gone;
- a log changed, is missing or is no longer 0400;
- the folder or `SHA256SUMS` cannot be read;
- the folder holds a file the seal does not cover;
- the sums of `SHA256SUMS`, `SEAL` and the `MANIFEST` line disagree;
- or no `MANIFEST` line names the session.

A session whose `SEAL` file is gone still counts as sealed if the `MANIFEST` beside its folder has
a line for it.

To remove an `unknown` session, use `tlogger discard`, as [Discarding a session](discard.md)
describes. Discard removes it for good, and no archive holds it, yet it may hold a whole
recording. So read its transcript first, as
[A session without a recorder file](discard.md#a-session-without-a-recorder-file) shows. Do it in a
terminal that is not recorded: run `tlogger stop` first, so that no session copies what it shows.

```bash
tlogger render --stdout <id> | less
```

The last three verdicts come only with `--all`. They are for a session that a `MANIFEST` names
but whose folder is gone. A symlink or a file in its place counts as gone.

`verify` says `ok` for the sessions of 0.2.0 and older that are sealed and unchanged.

### The output of verify

`verify SESSION`, and `verify` without an argument, print two fields: the session id and the
verdict.

Each line of `verify --all` holds three fields, split by two spaces:

1. the session id;
2. the verdict;
3. the folder, with `~` for your home folder.

The folder is the log folder or the engagement folder that holds the session. For `pruned`,
`moved` and `missing`, the folder is the one whose `MANIFEST` names the session. For `moved`, that
is the folder the session was moved out of.

The folder comes last and is the only field that may hold spaces, since only the log folder's own
path may hold them. So split each line at its first two two-space gaps and keep the rest whole.

### The exit status of verify

| Exit status | When |
|---|---|
| 1 | a session is `changed` or `missing`, or a `MANIFEST` is there but cannot be read, which it names on stderr |
| 4 | otherwise, when a session is `unsealed` or `unknown`; it names both counts apart on stderr |
| 0 | otherwise |
| 3 | without a log folder, or without a session when you name none |

`verify --all` says `no sessions in <log folder>` only when it finds neither of these:

- a session folder;
- a `MANIFEST` line that names a session.

So a log folder that prune emptied still verifies, with exit 0.

## What to do about a verdict

After `tlogger seal --all` and `tlogger verify --all`, each verdict other than `ok` and `pruned`
needs a step:

| Verdict | Next step |
|---|---|
| `recording` | A terminal still records into that folder; its prompt shows `REC`. End it with `exit`, Ctrl+D or `tlogger stop`, then run `tlogger seal --all` again |
| `unsealed` | `seal` refused it and named the reason on stderr; the first table below gives the fix |
| `changed` | `tlogger verify <id>` names on stderr what changed; the second table below gives the step |
| `missing` | The session folder is gone. Restore it from a backup into the folder that `verify --all` names, or record the loss |
| `moved` | See [Moving a session](#moving-a-session) |
| `unknown` | See [A session without a recorder file](guide.md#a-session-without-a-recorder-file) |

For a `missing` session, add a `PRUNED` line by hand only for a session you removed on purpose.
`verify --all` prints that line on stderr;
[Verifying after a prune](retention.md#verifying-after-a-prune) explains it.

For an `unsealed` session, fix the reason that `seal` named, then run `tlogger seal <id>` again:

| Reason | Fix |
|---|---|
| the folder holds an entry that no session holds | move that entry out of the session folder |
| the folder is yours but cannot be read | `chmod 700` on the session folder |
| a log is a symlink or another user's file | none: the folder is not as it was recorded. Keep it as it is, note it in the engagement's records, and see below for its removal |
| a `SHA256SUMS` or a log of mode 0400 beside a `MANIFEST` that cannot be read | make that `MANIFEST` readable again; `verify --all` names it on stderr |

`tlogger prune` keeps a session with such a log, since it is not sealed. When the contract says to
remove it, remove its folder by hand. No `MANIFEST` line names it, so `verify --all` then says
nothing of it. So record the removal yourself in the `PRUNED` file beside its folder. Use the line
form of [Verifying after a prune](retention.md#verifying-after-a-prune), with `-` for the sum.

`tlogger discard` is a last resort, and only for a session that is not evidence. It removes the
session for good; see [Discarding a session](discard.md).

For a `changed` session, act on what `tlogger verify <id>` prints on stderr:

| stderr says | Next step |
|---|---|
| `<name> is not covered by the seal` | Move that entry out of the session folder, then run `tlogger verify <id>` again |
| `<name> has mode <mode>, not 400` | Run `chmod 400` on that file, then `tlogger verify <id>` again. The file is as sealed only if `verify` then says `ok` |
| `cannot read its folder` | Run `chmod 700` on the session folder, then `tlogger verify <id>` again |
| `cannot read the MANIFEST` | Make that `MANIFEST` a readable file again, then run `tlogger verify <id>` again |
| `SEAL is missing, but the MANIFEST names this session`, or `no line in the MANIFEST names this session`, and no log changed | `tlogger seal <id>` writes it again, as long as the sums still match |
| `<name> changed`, `<name> is missing`, or a sum that does not match | The logs changed after the seal. Record it in the engagement's records, with the output of `verify` |

`tlogger archive` refuses an engagement while one of its sessions is `changed`. Then do one of
these:

- archive the other sessions with the `--older-than DAYS` that archive's message names. Every
  later session is then left out as well. When the changed session is the oldest, no DAYS fits;
- keep the engagement folder as it is, and note the changed session in the engagement's records.

## Moving a session

tlogger never moves a session and never removes a `MANIFEST` line.

If you move a sealed session by hand, for example into another engagement folder, `verify` says
`changed` for it. No `MANIFEST` line in its new folder names it. To fix it, do one of these:

- move it back;
- run `tlogger seal <id>`. It adds the missing line to the `MANIFEST` of its new folder, as long
  as `SHA256SUMS` still matches its `SEAL`.

While the session lies in its new folder, `verify --all` says `moved` for its line in the old
folder.

## Keep a copy of the sums

> **Note:** the sums show a later change only against a copy kept apart from the logs. Anyone who
> can write the log folder can also rewrite `SHA256SUMS`, `SEAL` and `MANIFEST` together.

So keep one of these in the engagement's records:

- the sum that the terminal prints when it seals a session;
- a copy of the engagement folder's `MANIFEST`.
