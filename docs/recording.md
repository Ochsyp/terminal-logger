# Recording

This page covers how tlogger records a zsh terminal: the commands, auto mode, the files of a
session and engagements. It also covers what the recorded shell adds: the journal, the stamps,
the prompt segment and the VPN list.

- [Commands](#commands): the commands and the lines a recording prints.
- [Auto mode](#auto-mode): how a new terminal records itself, and when it does not.
- [tlogger start and stop](#tlogger-start-and-stop): recording by hand, and pausing.
- [What is recorded](#what-is-recorded): the session folder and its files.
- [Engagements](#engagements): one folder per job.
- [The command journal](#the-command-journal): `commands.tsv`.
- [Stamps](#stamps): the time and VPN list at each command.
- [The prompt segment](#the-prompt-segment): `[time] [VPN list] [state]` in the prompt.
- [The VPN list](#the-vpn-list): which interfaces it names, and how often it is read.
- [Free space and history](#free-space-and-history): the free space warning and
  `history_timestamps`.

## Commands

In a zsh terminal with the plugin loaded:

| Command | What it does |
|---|---|
| `tlogger start` | Records this terminal: runs util-linux `script` in the foreground with a new zsh inside it |
| `tlogger stop` | Pauses: ends the recording and returns to the shell that started it |
| `tlogger status` | Shows this terminal's state and session, the plugin version, the settings and the VPN list; see the list below |
| `tlogger mode` | Prints or sets the mode, as [Modes](settings.md#modes) describes |
| `tlogger engagement` | Prints the engagement; `tlogger engagement NAME` sets it and `tlogger engagement --none` clears it, as [Engagements](#engagements) describes |
| `tlogger doctor` | Checks the log folder and its volume, as [Checking the log folder](settings.md#checking-the-log-folder) describes |

`tlogger status` shows:

- the state and session: `REC <id>`, `EXT` or `NOREC`;
- the plugin version, the mode and the log folder;
- the engagement, `none` without one;
- `record_input`, `prompt` and `stamp`;
- the VPN list, `none` without VPN interfaces.

A recording prints one line before it starts. The recorded shell then confirms that it records:

```text
tlogger: recording session 20261104T101500Z-a1B2c3; everything typed and shown is saved, passwords included; tlogger stop pauses
tlogger: REC 20261104T101500Z-a1B2c3
```

With an engagement set, the first line ends with its name, as in `; engagement acme`.

The recording covers everything that runs in that shell, because `script` wraps the terminal
itself:

- commands and programs;
- `sudo` and `ssh`;
- nested shells and subshells;
- reverse shells and unstable shells.

Messages name a session by its id, which is its folder name. They show home paths as `~`.

## Auto mode

In auto mode a new interactive zsh terminal records itself while its shell reads the rc. The
tlogger block at the top of the rc runs the same checks and the same recording as `tlogger start`.
The rest of the rc then loads in the recorded shell.

```mermaid
stateDiagram-v2
  [*] --> Checks: a new terminal reads the rc
  Checks --> REC: the checks pass and the recording starts
  Checks --> REC: tlogger records the terminal already: no second recording
  Checks --> NOREC: manual mode, another skip case, a refusal or a failed start
  Checks --> EXT: another script process records the terminal
  REC --> [*]: exit or Ctrl+D, and the seal succeeds, in a recording that the rc of a new terminal, exec zsh or source ~/.zshrc started; the terminal closes
  REC --> NOREC: exit or Ctrl+D, and the seal succeeds, in a recording that a plain zsh started; back to the NOREC shell that ran zsh
  REC --> NOREC: exit or Ctrl+D in a recording that tlogger start started; the terminal stays open
  REC --> NOREC: tlogger stop pauses
  REC --> NOREC: the seal fails, or the recording ends unexpectedly
  NOREC --> REC: tlogger start resumes in a new session
  NOREC --> NOREC: tlogger start refuses or fails to start
  NOREC --> Checks: zsh, exec zsh or source ~/.zshrc
```

1. A new terminal reads the rc, and the tlogger block runs its checks.
2. When they pass, the terminal records itself: `REC`.
3. When manual mode or another skip case holds, a check refuses, or the recording fails to start,
   the shell is `NOREC`. A shell inside a tlogger recording shows `REC` instead, and one inside
   another `script` process `EXT`.
4. If the recording was started by a new terminal's rc, by `exec zsh` or by `source ~/.zshrc`,
   `exit` or Ctrl+D ends it. When the seal succeeds, the terminal closes. In a recording that a
   plain `zsh` started, it returns to the `NOREC` shell that ran `zsh` instead.
5. `exit` or Ctrl+D in a recording that `tlogger start` started ends it and returns to the `NOREC`
   shell that ran `tlogger start`: `tlogger start` never closes a terminal.
6. `tlogger stop` pauses: the shell is `NOREC`. A failed seal or an unexpected end does the same.
7. `tlogger start` resumes in a new session. Like the rc, it can refuse or fail to start; the
   shell then stays `NOREC`. A later `zsh`, `exec zsh` or `source ~/.zshrc` runs the checks again.

A shell whose terminal is recorded already, such as a `zsh` started in a recording, is a skip
case too. It does not start a second recording and shows `REC` or `EXT` instead of `NOREC`.

### Ending a recording

In a recording that the rc started, `exit` or Ctrl+D ends the recording, prints the seal line and
closes the terminal. The shell that started the recording prints only that line. It exits with the
exit status of the recorded shell. The window may close before you can read that line: `MANIFEST`
holds the sum, and `tlogger list` shows the state.

In a recording that `tlogger start` started, `exit` or Ctrl+D ends the recording and returns to the
`NOREC` shell that ran `tlogger start`. The terminal stays open.

In these cases the terminal stays open instead. The rest of the rc loads in a shell that is not
recorded, with `NOREC` in its prompt:

- the seal after `exit` or Ctrl+D fails: the shell says why and what seals the session;
- `tlogger stop` pauses;
- a check refuses the recording, or it fails to start or ends unexpectedly, as
  [Kill switches and refusals](settings.md#kill-switches-and-refusals) describes.

### After a pause

After a pause, the shell says
`tlogger: recording paused; this terminal is NOT recorded; tlogger start resumes in a new session`.

A pause or a refusal holds for that shell only. It does not stop another recording that the
terminal is part of:

- a tmux or screen pane is part of the terminal that tmux or screen runs in;
- an ssh login back to this machine is part of the recorded terminal that runs `ssh`.

> **Warning:** after a pause, in auto mode, every other terminal goes on recording, and a new one
> records itself, passwords included.

A later `zsh`, `exec zsh` or `source ~/.zshrc` in the same terminal records it again as a new
terminal does, checks included. `exit` in a recording that `exec zsh` or `source ~/.zshrc`
started closes the terminal. `exit` in a recording that a plain `zsh` started ends that `zsh` and
returns to the `NOREC` shell that ran it.

### Login shells

The recorded shell is interactive but never a login shell, since `script` starts it as `zsh -i`.
On an SSH or console login, this means:

- `.zprofile` runs only in the shell that starts the recording, which passes on what it exports;
- `.zlogin` runs only in the shell that starts the recording, and only after that recording
  pauses, is refused or fails;
- `logout` does not work in the recorded shell; `exit` does.

### When a shell does not record itself

A shell does not record itself, and says nothing about it, when:

- the mode is `manual`, from the config or from `TLOGGER_MODE`;
- it runs a command, as `zsh -c` and `zsh -i -c` do. Editors and IDEs start one to read the
  environment, which sets `ZSH_EXECUTION_STRING`;
- VS Code reads the environment through it (`VSCODE_RESOLVING_ENVIRONMENT` is set);
- asciinema records it (`ASCIINEMA_REC` or `ASCIINEMA_SESSION` is set);
- it is an SSH login (`SSH_CONNECTION` or `SSH_TTY` is set) while `record_ssh` is `no`;
- it is a tmux pane (`TMUX` is set) while `record_tmux` is `no`;
- it is not interactive, or its input or output is not a terminal;
- its terminal is recorded already, by tlogger or by another `script` process.

Recorded by tlogger already means a nested shell, or an `exec zsh` in a recorded shell. The shell
inside a recording is such a shell, so a terminal never runs two recordings at once.

A recorder may start a shell whose recording handshake fails, as under a `script` binary run by
another name. That shell does not record itself either. It shows the yellow handshake warning,
since a recording there would nest one recorder in another.

## tlogger start and stop

`tlogger start` records the terminal it runs in, in either mode. It resumes after a pause, in a
new session.

`tlogger stop` in the recorded shell ends the recording. It returns to the shell where
`tlogger start` ran, which is not recorded, with the paused notice. `exit` ends the recording as
well, and returns there too: `tlogger start` never closes a terminal.

`tlogger stop` works only in the shell that the recording started, also after `exec zsh` there. It
does not work while that shell has running or suspended jobs. In a nested shell or a subshell it
says what to do instead.

## What is recorded

Each recording gets a session folder of its own, with mode 0700:

- `<log folder>/<UTC time>-<6 random characters>`;
- `<log folder>/<engagement>/<UTC time>-<6 random characters>` while an engagement is set, as
  [Engagements](#engagements) describes.

util-linux `script` writes the logs, with its options `--log-in`, `--log-out` and
`--log-timing`. Its files have mode 0600:

| File | Content |
|---|---|
| `input.raw` | Every keystroke, passwords typed at prompts that do not show them included (`sudo`, `ssh`, `read -s`) |
| `output.raw` | Everything the terminal showed |
| `timing` | When each piece of input and output came, in the advanced format of util-linux `script`, which `scriptreplay` reads |
| `commands.tsv` | The journal of the commands typed, as [The command journal](#the-command-journal) describes |
| `recorder`, `started`, `exited`, `stop-requested` | Markers: which `script` process recorded, and how the recording began and ended |
| `transcript.txt` | Once `tlogger render` or `tlogger show` has made it: the plain-text transcript, derived from `output.raw` and `timing`, as [The transcript](viewing.md#the-transcript) describes |

> **Warning:** `input.raw` holds every password typed in the terminal in cleartext, and
> `output.raw` holds every secret shown.

These use UTC:

- the header of `output.raw`;
- the timing file and the journal;
- the stamps and the prompt segment.

The recorded shell keeps your own time zone.

## Engagements

An engagement keeps the sessions of one job apart from those of others:

```bash
tlogger engagement acme
```

The next sessions then go into `<log folder>/acme/`.

- `tlogger engagement` prints the engagement in the config, or `none`.
- `tlogger engagement --none` clears it. The next sessions then go directly into the log folder,
  as all those of 0.2.0 and older do.

Set the engagement before you open the first terminal of the job. New terminals and the next
`tlogger start` use it. A terminal that records already keeps its session where it started.

The rules:

- A name has letters, digits, `.`, `_` and `-`, at most 64 characters, and starts with a letter
  or a digit.
- `MANIFEST`, `PRUNED` and a name shaped like a session id are refused.
- Upper and lower case count as different, so `Acme` and `acme` are two engagements.
- A bad name exits 2 with that rule and changes nothing.
- `tlogger engagement` writes its `engagement=` line as `tlogger mode` writes the `mode=` line,
  which [The config file](settings.md#the-config-file) describes. `--none` leaves the line empty.
- It refuses a config with an error, apart from an invalid `engagement` line, which `--none` or a
  new name replaces.
- It creates no folder. The first recording creates the engagement folder with mode 0700.
- A folder that exists already is used as it is, after the same checks as on the log folder.
- An exported `TLOGGER_ENGAGEMENT` wins over the config in the shell that has it, and
  `tlogger engagement` notes that.

## The command journal

The journal, `commands.tsv`, holds one line per event, with its fields separated by tabs:

| Line | Fields |
|---|---|
| `S` | `S`, the start in seconds since 1970, the same time in UTC (`2026-11-11T10:00:00Z`), the shell's pid, its working folder, the VPN list or `-`, and the command as typed |
| `E` | `E`, the end in seconds since 1970, the shell's pid and the command's exit status |

```text
S	1794391200	2026-11-11T10:00:00Z	4242	/srv/work	tun0 192.0.2.10	'nmap -sV 192.0.2.20'
E	1794391260	4242	0
```

- The S line is written as a command starts, and its E line before the next prompt.
- A command that ends its shell, such as `exit`, has no E line.
- Nested shells write their own lines, with their own pid.
- A shell that is not recorded writes nothing.

The folder and the command are quoted as zsh's `(q+)` flag quotes a word, so that every line holds
one event:

- plain text as it is;
- text with spaces or special characters in single quotes;
- text with a tab, a newline or another control character in the `$'...'` form.

## Stamps

As each command starts, the recorded shell also writes a stamp into the recording, with the UTC
time and the VPN list. The `stamp` setting chooses its form:

| `stamp` | What is written |
|---|---|
| `hidden`, the default | An OSC string that the terminal does not display |
| `on` | The stamp line on the screen, dim, or plain with `NO_COLOR` set to a non-empty value |
| `off` | No stamp |

With `stamp=hidden`, the stamp is an OSC string, a control string that terminals do not display:
`ESC ] 7711 ; tlogger-stamp <UTC> <VPN list> ST`.

- `script` keeps it in `output.raw` at the place where the command started.
- `tlogger replay` drops it.
- `tlogger render` turns it into a stamp line of the transcript, `-- <UTC> <VPN list> REC`, on a
  line of its own there:

```text
-- 2026-11-11T10:00:00Z tun0 192.0.2.10 REC
```

`stamp=on` prints that line on the screen instead of the hidden string.

Whatever the setting, `commands.tsv` keeps the start of every command, and it is the record of
that start. A stamp line comes from the recorded output, which any program in the terminal could
imitate.

If your config has `stamp=off` from 0.1.0, which hid the visible line there, it still writes no
stamp now: neither the line nor the hidden string. Change it to `stamp=hidden`, or remove the
line, to keep the stamps in the recording.

### Terminals and the hidden stamp

- tmux and GNU screen show nothing of a hidden stamp, neither in the pane nor in a title or
  status line, as the tests check.
- QTerminal, Kali's default terminal, hides it too; checked by hand on 2026-11-26.
- xterm and VTE terminals, such as GNOME Terminal, are documented to ignore OSC strings they do
  not know. The hand check for them is in
  [Other test files](https://github.com/Ochsyp/terminal-logger/blob/main/docs/development.md#other-test-files).

A terminal that shows `]7711;` or `tlogger-stamp` text after each command needs `stamp=off`.

## The prompt segment

Every shell where the plugin loaded shows a segment in its prompt, which it builds again before
each prompt. It holds the UTC time, the VPN list and the state, each in brackets of its own and in
its colour:

```text
┌──(kali㉿kali)-[~] [2026-11-11 10:00:00 UTC] [tun0 192.0.2.10] [REC]
└─$
```

| Field | Shows | Colour |
|---|---|---|
| time | the UTC time | yellow |
| VPN list | the VPN list; `no vpn` while no VPN interface exists | magenta |
| state `REC` | tlogger records this terminal | green |
| state `NOREC` | nothing records it | red |
| state `EXT` | another `script` process records it | cyan |

With `NO_COLOR` set to a non-empty value, the segment has no colour.

Where it goes:

- In a prompt of more than one line, such as Kali's two-line one, a space and the segment end the
  first line.
- A one-line prompt gets the segment and a space in front.
- The plugin adds its hooks with `add-zsh-hook`, and they run after Kali's `precmd()`. Kali's
  prompt and its `precmd()` stay as they are.
- The plugin never touches `RPROMPT`, `PROMPT_CR` or `PROMPT_SP`.
- Ctrl+P, which switches Kali's prompt between one and two lines, builds a prompt without the
  segment. The segment is back from the next prompt on.
- `prompt=off` leaves the prompt alone.

### Prompt frameworks

`TLOGGER_SEGMENT` holds the plain segment for prompt frameworks that build their own prompt, such
as powerlevel10k or starship.

- It is exported and without colour: `[<UTC time> <VPN list> <state>]`.
- An example is `[2026-11-11T10:00:00Z tun0 192.0.2.10 REC]`. An empty VPN list is left out.
- Show it from a segment of the framework's own, and set `prompt=off`.

### Prompts that go wrong

The plugin takes out only the exact text it added last time. Something may save a prompt with a
segment in it and put it back later. That prompt keeps the old segment, with its old time and
state, beside the new one until the prompt is set again.

- A Python venv's `activate` and `deactivate` do this in a prompt other than Kali's colour one.
  `prompt=off` avoids it.
- The segment goes before the first line break of `PROMPT`, even when that line break lies inside
  `$(...)`, `${...}` or `%(...)`. There the segment would become part of that code. With such a
  prompt, set `prompt=off` and show `TLOGGER_SEGMENT` instead.

## The VPN list

The VPN list names each interface under `/sys/class/net` whose name matches a `vpn_ifaces`
pattern, `tun* wg* tap*` by default, in name order.

- Each name comes with its IPv4 address, or its first IPv6 address when it has none, as
  `ip -o addr show` reports it: `tun0 192.0.2.10 wg0 198.51.100.7`.
- Only names of letters, digits, `_`, `.`, `:` and `-`, at most 15 characters long, count.
- The plugin takes `ip` from `/usr/sbin/ip`, `/sbin/ip` or `/usr/bin/ip`, and never from PATH.
  Without it, the list holds the names alone.

The list is kept. `ip` runs again when the VPN interfaces change or a minute has passed:

- While `ip` shows a VPN interface without an address, it runs again 5 seconds later instead of a
  minute, and no sooner. So the address shows soon without a run at every prompt. `tun0` can be in
  that state when `openvpn` gives it its address after the prompt has come back.
- An address that changes while its interface stays, as on a reconnect that keeps the tunnel,
  shows from the next run of `ip` on. For up to a minute, the list can show the old address.

> **Note:** the evidence holds the VPN addresses. These name them:
>
> - the stamps, hidden or shown;
> - the prompt segments in `output.raw`;
> - the S lines in `commands.tsv`;
> - a screenshot of the prompt.
>
> `stamp_vpn=off` keeps the addresses out of all of them, and `tlogger status` then shows
> `vpn: off`.

## Free space and history

None of this slows the prompt noticeably: the hooks start no process for a command.

- `ip` runs only at the rate above.
- `df` runs at most every five minutes, to check the free space of the session's file system.

Below `min_free_mb` the recorded shell warns in yellow, at most every five minutes, and records
on:

```text
tlogger: warning: less than 200 MB free in ~/.local/state/tlogger/sessions; the recording goes on
```

With `history_timestamps=yes`, the plugin also turns on zsh's `extended_history`, in every shell
where it loads. The history file then keeps the start time and the duration of each command.
tlogger sets no other shell option.
