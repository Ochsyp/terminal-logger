# Viewing a session

How to look at a recorded session: as a plain-text transcript, in a pager, or replayed at its
recorded pace. It also says how to name a session, which folders the commands check, and what a
transcript and a replay leave out.

- [Render and show](#render-and-show): the three commands, and what they need.
- [Naming a session](#naming-a-session): the forms of `SESSION`.
- [Which folders are checked](#which-folders-are-checked): the folder checks, and engagement
  folders.
- [The transcript](#the-transcript): what `render` keeps and what it drops.
- [Replay and its filter](#replay-and-its-filter): what `replay` lets through to your terminal.

## Render and show

> **Warning:** view an engagement's logs only in a terminal that is not recorded: run
> `tlogger stop` first; the prompt then shows `NOREC`. A recorded terminal copies everything it
> shows, the logs' passwords included, into its own session.

`output.raw` with `timing` is the evidence: what the terminal showed, and when. tlogger never
writes, moves or renames them, and sealing only makes them read-only. Three commands show them:

| Command | What it does |
|---|---|
| `tlogger render [--stdout] [SESSION]` | Writes the plain-text transcript of the session to `transcript.txt` in its folder, and names it |
| `tlogger show [SESSION]` | Pages the transcript with `less`, after rendering it when needed |
| `tlogger replay [--speed N] [--maxdelay S] [SESSION]` | Replays the session in this terminal at its recorded pace with util-linux `scriptreplay`, through a filter |

`SESSION` is described in [Naming a session](#naming-a-session).

### render

`render` names the transcript it wrote:

```text
tlogger: transcript ~/.local/state/tlogger/sessions/20261104T101500Z-a1B2c3/transcript.txt
```

With `--stdout` it prints the transcript instead and writes nothing.

How it writes the file:

- `transcript.txt` has mode 0600.
- `render` writes a new `transcript.txt.part` and renames it over `transcript.txt` once it is
  complete. So a render cut short leaves the old transcript as it was.
- A `transcript.txt.part` that is already there is what a render that did not finish left.
  `render` refuses to go on until you remove it.
- It also refuses a `transcript.txt` that is a symlink or not a regular file.

`render` reads the logs a part at a time and keeps only the screen. So a long session takes time
but no more memory; Ctrl+C stops it. A stream full of escape sequences renders slowly.

### show

`show` pages the transcript with `less`. Without a terminal on stdout, it prints it instead.

In a session folder that you cannot write in, as on a disk mounted read-only, `show` shows what it
rendered, held in memory, without keeping it. It does the same for an `unknown` session, one
without a recorder file: a file written there would be new in the evidence, and `tlogger discard`
would see a change. [A session without a recorder file](discard.md#a-session-without-a-recorder-file)
says more.

`show` runs `less` in its secure mode, with `LESSSECURE=1` and without `-R`. It runs it without
`LESS`, `LESSOPEN`, `LESSCLOSE`, `LESSSECURE_ALLOW`, `LESS_IS_MORE` and `MORE`. So no input
preprocessor runs, and those variables cannot undo that mode.

`show` prints or pages an existing `transcript.txt` as it is only when the file:

- is newer than the logs;
- starts with the header line that `render` writes for this session;
- is valid UTF-8 and holds no control byte but LF and HT (no NUL or other C0 byte, no DEL, no C1
  control).

Any other file, such as one that someone put into the session folder, is rendered again.

### replay

`replay` plays the session at its recorded pace. Two options change the pace:

| Option | Effect |
|---|---|
| `--speed 2` | replays twice as fast |
| `--speed 0.5` | replays at half the pace |
| `--maxdelay 1` | waits at most a second between two outputs |

While it runs, these keys work:

| Key | Effect |
|---|---|
| Space | pauses |
| Up and Down | change the speed |
| Ctrl+C | stops |
| Ctrl+Z | suspends it until `fg` |

Keys still queued when a replay ends are discarded. What the filter does, and the limits of
Ctrl+Z, are in [Replay and its filter](#replay-and-its-filter).

> **Warning:** replay only with `tlogger replay`. Never use `scriptlive`, which runs every recorded
> command again in a new shell. Do not `cat` `output.raw` to a terminal either: it sends the
> target's escape sequences to the terminal unfiltered. See the
> [full warning](#the-timing-copy) at the end of this page.

### What they need

| Command | Needs |
|---|---|
| `render`, `show` | `python3` and `python3-pyte` (`sudo apt install python3-pyte`) |
| `replay` | `python3` and `scriptreplay`, which Kali installs by default |
| `archive`, `prune` | `python3`, not `python3-pyte` |

tlogger runs `/usr/bin/python3 -I`, so that none of these changes what runs:

- the environment;
- your user site;
- the working folder.

## Naming a session

`SESSION` is one of:

- a session id, such as `20261104T101500Z-a1B2c3`, which names a folder in the log folder or an
  engagement folder in it;
- a path to a session folder anywhere, by any name, which holds a `/`, such as
  `./20261104T101500Z-a1B2c3` or `/media/evidence/case-1`;
- nothing, for the newest session in the log folder and its engagement folders.

A session folder must be a real folder of yours, not a symlink. Its `output.raw` and `timing` must
be regular files of yours.

| When | Exit status |
|---|---|
| there is no log folder, or no session in it | 3 |
| the commands cannot use the `SESSION` you named | 1 |

### The session being recorded

In a recorded terminal, the newest session is often the one that is being recorded there. Then:

- `render` and `show` write a transcript into it;
- `verify` prints `recording` and exits 0 without checking anything;
- `seal` refuses it.

Each of them, and `replay`, then says so on stderr. Name the session you mean by its id from
`tlogger list`.

### One id in two folders

Ids start with the time, so one id in two folders comes only from a copy by hand. tlogger then
refuses, and asks for the path:

```text
tlogger: session 20261104T101500Z-a1B2c3 is in more than one folder of ~/.local/state/tlogger/sessions; name the one you mean by its path
```

## Which folders are checked

`render`, `show`, `replay`, `list`, `seal` and `verify` check these folders:

- the log folder;
- each engagement folder;
- the folder that holds a session named by its path.

Each must be a real folder of yours, not a symlink. Neither its group nor other users may write in
it, unless its sticky bit is set. The folder that holds a session named by its path may also be
root's, as the root of a mounted disk often is.

A folder that fails makes them exit 1 and name it, with `chmod go-w` as the fix. They do not need
to write there. So a folder that you closed to mode 0500 after an engagement still lists and
verifies.

### Stricter: archive, prune and discard

`archive`, `prune` and `discard` are stricter. On top of that check:

- the folder that holds the sessions must be yours, also for a session named by its path;
- that folder, and each session folder they take, must give its group and others no write at all,
  sticky bit or not;
- for an engagement, `archive` and `prune` also check the log folder itself so.

### Engagement folders

An engagement folder is a folder directly in the log folder that is named as an
[engagement](recording.md#engagements) may be. tlogger looks into no other subfolder.

Two kinds of folder are refused rather than skipped, so that no command overlooks their sessions:

- an engagement folder that fails the check above, a symlink to a folder included;
- a folder named `MANIFEST` or `PRUNED` that holds an entry named like a session. tlogger asks you
  to rename it to a valid engagement name.

## The transcript

The transcript is derived, and its first line says so. It names the session, the tlogger version
and when it was rendered:

```text
# DERIVED transcript of session 20261104T101500Z-a1B2c3; the evidence is output.raw with timing. tlogger X.Y.Z, rendered 2026-11-04T11:00:00Z
```

### What the screen showed

`render` plays the output through `pyte`, a terminal emulator, at the size the recording had,
resizes included. It writes out each line as it leaves the screen:

- lines that scroll off the top;
- the screen that `clear`, `tput clear` or `reset` erases;
- at the end, the screen as it was left.

So the transcript holds what the screen showed, not the steps that drew it:

- A progress line that rewrites itself leaves its last state. A line that the line editor redrew,
  or a paste erased before Enter, leaves what remained.
- A line that wrapped at the edge of the screen comes back as one line, unless the wrap fell on a
  space.
- When the terminal gets narrower, the part of a line past the new edge is kept, also of a line
  that is not finished. If such a line goes on after that, the line as it was comes first, and
  then what the narrower screen showed.
- That holds for at most 16 such changes of a line; a note stands for the rest. So a progress line
  that stops short of the edge and erases nothing also leaves its state before each narrowing.
- Rows below the cursor that a terminal with fewer rows drops are not kept.

A full-screen program on the alternate screen, such as `vim`, `less` or `htop`, leaves one line in
its place. The screen before it comes back as it was:

```text
[full-screen program: 24x80, not kept here; replay shows it]
```

A target that switches to the alternate screen and never switches back hides the rest of the
session from the transcript, though not from `replay`. The marker line shows where.

A hidden stamp becomes its stamp line, as [Stamps](recording.md#stamps) shows. An OSC 7711 string
that is no well-formed stamp, or longer than 512 characters, leaves no text.

### Output missing

`render` warns on stderr and ends the transcript with a note line when:

- `output.raw` ends before its timing does;
- `output.raw` holds more output than its timing covers, past the closing line that `script`
  writes, as in
  `[output.raw holds more output than its timing covers; the transcript stops here]`;
- the timing file holds malformed lines, as in `[3 malformed timing lines skipped]`.

So a transcript with output missing does not look complete.

### What the transcript drops

The transcript holds no escape sequences:

- Colours, titles and the other control sequences are gone.
- Each control character left in the text, like each byte that is not UTF-8, shows as `�`
  (U+FFFD).
- OSC, DCS, SOS, PM and APC strings leave no text, however long, as on a terminal.
- A control sequence over 4096 bytes is dropped whole.
- Combining marks join a character until it holds 8 code points. The rest of a longer run of marks
  is dropped, so that such a run cannot slow the render down.

> **Warning:** the transcript holds nothing that was typed but not shown either. **Passwords typed
> at hidden prompts are not in the transcript, but they are in `input.raw`**. See
> [Where the logs go](settings.md#where-the-logs-go).

## Replay and its filter

A target can print anything, escape sequences included, and `output.raw` keeps them as they came.
Sent to a terminal as they are, some make the terminal answer as if you had typed the answer. A
request for the title, the size or the cursor position puts the reply into the input of the shell
you replay in. Others:

- set the clipboard (OSC 52);
- change the title;
- switch on mouse or bracketed-paste reporting;
- change what the keypad sends.

### What the filter passes and drops

`tlogger replay` therefore sends the output through a filter. It passes only what draws the
screen:

- text;
- cursor movement, erasing, inserting and deleting;
- scroll regions;
- colours and attributes;
- the alternate screen;
- the DEC line graphics.

It drops the rest:

- OSC, DCS, SOS, PM and APC strings, up to their end, however long, as a terminal shows none of
  their text;
- requests and reports, and window operations;
- the mouse, focus, bracketed-paste and keypad modes, and resets;
- every C1 control;
- every `CSI J` with another parameter than 0, 1 and 2, such as `CSI 3 J`, which would erase the
  scrollback of the terminal you replay in;
- `CSI S` and `CSI T` (scroll) with more than one number: with five parameters, `CSI T` is xterm's
  highlight mouse tracking, which makes a terminal wait for a mouse report.

When the replay ends, or Ctrl+C or Ctrl+\ stops it, the filter:

- puts back the colours, the cursor, the scroll region and the normal screen;
- turns mouse, focus and bracketed-paste reporting off.

The filter writes UTF-8 and expects a UTF-8 terminal, as Kali's terminals are. A terminal set to
an 8-bit character set such as Latin-1 can read bytes inside UTF-8 characters as C1 controls.

### Suspending a replay

Ctrl+Z suspends a replay. The filter first puts back the screen and the terminal settings, so your
prompt comes back clean, and `fg` carries on from the same place. These limits apply:

- After `bg` the replay stays suspended until `fg`, because it needs the terminal.
- A full-screen program in the replay can look wrong after `fg` until it next redraws.
- With no job-control shell above the replay, as after `exec`, Ctrl+Z does nothing, since nothing
  could resume it. Nor does it in a replay started with SIGTSTP ignored or blocked, or with
  SIGTTOU ignored or blocked, since `bg` could then not stop the whole replay again.
- A stop sent from outside with `kill -STOP` cannot be caught, so it leaves the terminal as the
  replay had it.
- The clean prompt needs a replay started from your shell with its output on the terminal. A
  script around it stops first, and a replay piped into another program gets no restore sequence.

### The timing copy

`scriptreplay` reads a copy of the timing file, in a private temp folder, without its header lines.
Under a locale such as `de_DE`, `script` writes their delays with a comma, and `scriptreplay` stops
at the first one.

Lines it would stop at are left out too, with a warning. An example is an `O`, `I` or `S` line with
more than six fraction digits.

> **Warning:** never replay these logs with `scriptlive`: it runs the recorded input again, every
> command of the session, in a new shell. Do not `cat` `output.raw` to a terminal either, which
> sends the target's escape sequences to it unfiltered; use `tlogger replay` or `tlogger show`.
