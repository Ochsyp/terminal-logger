# terminal-logger

A recorder for zsh terminal sessions on Kali Linux, keystrokes included, as evidence for
penetration tests.

The [releases](https://github.com/Ochsyp/terminal-logger/releases) name the current version, and
[CHANGELOG.md](CHANGELOG.md) lists what each one changed. [docs/guide.md](docs/guide.md) walks
through an engagement from start to end, and [CONTRIBUTING.md][contributing],
which is in the repository and not in a release, describes the workflow.

## What it does

`tlogger`:

- records every new terminal with util-linux `script`: keystrokes and screen output, with timing
  (`--log-in`, `--log-out`, `--log-timing`, advanced format); in auto mode as each terminal
  opens, and in manual mode on request, as [Recording](#recording) describes;
- captures passwords typed at hidden prompts, and everything inside reverse shells, unstable
  shells and subshells, because `script` wraps the outer terminal;
- keeps a journal of the commands typed in a recorded terminal, with the start time of each in
  UTC, and stamps each command in the recording, as
  [Command journal and prompt segment](#command-journal-and-prompt-segment) describes;
- shows `REC`, `NOREC` or `EXT` in a segment of Kali's own prompt;
- replays a session with `scriptreplay`, through a filter that drops the escape sequences a
  target could abuse, and renders it as a plain-text transcript offline with `python3-pyte`,
  with no tmux anywhere, as [Viewing a session](#viewing-a-session) describes;
- seals a session as its recording ends normally, with SHA-256 sums, which expose a later
  change only while a copy of the sums is kept apart from the logs, as
  [Sealing and verifying](#sealing-and-verifying) describes;
- keeps its logs under `~/.local/state/tlogger`, with mode 0700 for directories and 0600 for
  files, 0400 once sealed, and in a folder of its own for each engagement that you name, as
  [Engagements](#engagements) describes;
- checks with `tlogger doctor` that the log folder lies on encrypted, private storage that is
  mounted, as [Checking the log folder](#checking-the-log-folder) describes;
- packs the sealed sessions of an engagement into one checked archive with `tlogger archive`, as
  [Keeping and removing logs](#keeping-and-removing-logs) describes;
- removes sessions only when you ask for it and confirm: with `tlogger prune` those that such an
  archive holds, and with `tlogger discard` one that is not sealed. It never removes a log that
  holds data by itself.

## Install

Install as the user whose terminals are to be recorded, not as root, and on your own machine, not
on a host that others use.

### Install from a release

Each [release](https://github.com/Ochsyp/terminal-logger/releases) has two assets: the archive
`terminal-logger-X.Y.Z.tar.gz` and `SHA256SUMS`. The repository is public, so no account, login or
key is needed. Install only a release that the releases page does not mark as a pre-release: that
mark is how the maintainer holds a bad one.

Download both assets into an empty folder, with the version in place of `X.Y.Z`. Check them before
you unpack anything, then install. If you are signed in to the GitHub CLI, add the extra check
below before the `tar -xzf` line:

```bash
curl -fLO https://github.com/Ochsyp/terminal-logger/releases/download/vX.Y.Z/terminal-logger-X.Y.Z.tar.gz
curl -fLO https://github.com/Ochsyp/terminal-logger/releases/download/vX.Y.Z/SHA256SUMS
sha256sum -c SHA256SUMS
tar -xzOf terminal-logger-X.Y.Z.tar.gz terminal-logger-X.Y.Z/terminal-logger-release.json | grep '"commit"'
tar -xzf terminal-logger-X.Y.Z.tar.gz
cd terminal-logger-X.Y.Z
./bin/tlogger install --mode auto
```

`sha256sum -c` must print `terminal-logger-X.Y.Z.tar.gz: OK`; if it does not, unpack nothing. The
manifest line names the commit the archive was built from. It is the commit that the tag `vX.Y.Z`
names on the releases page.

You can trust a release without a key:

- GitHub's releases here are immutable: once a release is published, neither its tag nor its
  assets can change.
- `SHA256SUMS` proves that the download is those assets.
- GitHub keeps an attestation of each archive, which proves that this repository's `release`
  workflow built it from `main` on GitHub's own runners.

The GitHub CLI checks the attestation. It needs a login for that, even for a public repository:

```bash
gh attestation verify terminal-logger-X.Y.Z.tar.gz --repo Ochsyp/terminal-logger
```

Release 0.2.0 also carries a seal, the tag `seal/v0.2.0` signed with the maintainer's offline
key; later releases have none.

`install` copies the release to `~/.local/share/tlogger/releases/X.Y.Z` and points
`~/.local/share/tlogger/current` at it, so the unpacked folder can go afterwards. It keeps the
release before it. It refuses to put an older release over a newer one, and refuses an unpacked
release whose `VERSION` and `terminal-logger-release.json` name different versions.
`tlogger version` names the installed version.

A terminal that is already open keeps the release it loaded until you close it, for its recording
and its commands, and an upgrade says so. Close those terminals, so that none goes on without what
is new. When a terminal's release is gone, as after two upgrades, the terminal seals its session
and runs its commands with the current one.

### Install from a checkout

For development, install from a checkout of this repository in the same way:

```bash
bin/tlogger install --mode auto
```

A checkout installs under the version in `VERSION`. On `main` it ends in `-dev`, except from the
merge of a release until the next pull request raises it. So a checkout rarely names a released
version. It never holds a release's manifest.

### What install does

`install` shows its plan and the change to the rc as a diff, then asks before it writes anything.
`--dry-run` shows the same and writes nothing, and `--print-only` prints only the block. Outside a
terminal, pass `--mode` and `--yes`.

`--mode auto` records every new terminal as its shell starts, and `--mode manual` records only on
request, with `tlogger start`. Without `--mode`, install keeps the mode in the config or asks.
[Modes and settings](#modes-and-settings) describes both.

Before it writes anything in auto mode, `install` runs a smoke test of the recorder. It records
the command `true` with `script` in a new private temp folder, which it removes again. It gives
up with exit 1 when `script` is missing, cannot run, lacks `--logging-format` or fails. Then
install with `--mode manual`, or fix `script`. `--dry-run` runs the smoke test too, and
`--print-only` does not.

`install` adds these 4 lines at the top of `${ZDOTDIR-$HOME}/.zshrc`, or updates an existing
block where it stands, and changes nothing else in the file:

```zsh
# >>> tlogger >>>
# Managed by tlogger; remove it with tlogger uninstall.
if [[ -r "$HOME/.local/share/tlogger/current/lib/tlogger.zsh" ]]; then source "$HOME/.local/share/tlogger/current/lib/tlogger.zsh"; elif [[ -o interactive ]]; then print -u2 "tlogger: plugin missing, this terminal is NOT recorded"; fi
# <<< tlogger <<<
```

The paths follow the XDG base directories as zsh sees them, `.zshenv` included. With the
defaults they are:

| What | Where | Modes |
|---|---|---|
| Code | `~/.local/share/tlogger/releases/<version>/`, and `current`, a symlink to the release in use; the current release and one older one are kept | 0755 folders and `bin/tlogger`, 0644 files |
| Config | `~/.config/tlogger/config`: `key=value` lines, read as data and never run | 0700 folder, 0600 file |
| State | `~/.local/state/tlogger/`: `sessions/`, the log folder, for the logs, with a folder of its own for each engagement, one `MANIFEST` and at most one `PRUNED` in the log folder and in each engagement folder, and `.archive/` for the archives; `rc-backups/` for a copy of the rc before each change, of which install keeps the five newest; `quarantine/` for what a [move from an older logger](#moving-from-an-older-logger) takes out, never pruned | 0700 folders, 0600 files; sealed logs and archives 0400 |

The rc keeps its mode, its hard links and every byte outside the block, CRLF line ends and a
missing final newline included. A missing rc is created from `/etc/skel/.zshrc`, or empty without
that file.

tlogger does not edit an rc that is a symlink, not a regular file, another user's file or not
writable: it prints the block to add by hand at the top, and exits 1. With the block in place, the
next `install` sets up the rest and leaves that file as it is.

`install` also refuses while another line of the rc runs util-linux `script`, the sign of another
session recorder:

- The word as a plain name or text does not count, as in `for script in …`, `local script` or
  `echo "the script is here"`.
- Some lines that run no recorder still count, for example one with a substitution, a redirection
  or a pipe, and the word in an array other than a `plugins` line of plain names.
- `command -v script` counts too; `(( $+commands[script] ))` alone does not.

`install` takes the write permission of group and others from the folders and files of the code.

In a new zsh terminal, `tlogger status` names the plugin version and shows whether the terminal is
recorded; [Recording](#recording) describes the commands. Outside zsh,
`~/.local/share/tlogger/current/bin/tlogger status` reports the installation instead.

### Moving from an older logger

`install` refuses while an older logger's block in the rc runs `script`. One command takes that
block out, adds the tlogger block in the same write and moves the older logger's stale backup
into a private folder. Look first with a dry run, which writes nothing:

```bash
bin/tlogger install --mode auto --dry-run \
    --remove-block '# BEGIN example-recorder' '# END example-recorder' \
    --quarantine ~/.zshrc.example-backup
```

Then run the same command without `--dry-run`. For a run with `--yes`, add the fingerprint that
the dry run printed.

| Option | What it does |
|---|---|
| `--remove-block START END` | Removes the lines from START to END. Each must equal one whole line of the rc, apart from a Windows line ending. Quote both. |
| `--block-sha256 HASH` | Goes on only if the block is byte for byte the one the dry run showed. `--yes` needs it, outside a dry run. |
| `--quarantine FILE` | Moves the file to `~/.local/state/tlogger/quarantine/`, or to `tlogger/quarantine/` under `XDG_STATE_HOME` when that is set, with mode 0600 and its timestamp. |

Everything between the two lines goes, including lines you added there. Its exact bytes are saved
first as `quarantine/removed-block.L<line>.<time>.<random>`, mode 0600.

tlogger refuses, and changes nothing, when:

- a marker is missing, repeated, reversed or altered;
- tlogger's own block overlaps the old one;
- another line still runs `script`;
- the backup's name is too long for the quarantine folder.

It exits 3 when the rc holds neither marker. With the tlogger block in the rc, it then names the
`install --quarantine FILE` command that moves the backup. Without it, it asks you to check both
marker lines, since an old block that stays would run beside tlogger. tlogger does not edit a
symlinked or read-only rc: it prints the edits to make by hand.

A real run prints the commands that put the block back. They start with
`~/.local/share/tlogger/current/bin/tlogger uninstall`, and give back the file as it was, without
any tlogger block. If you have edited the rc above the old block's place since, paste the saved
block back by hand. To undo the move of the backup, `mv` the file back and `chmod` it to the old
mode, which the summary prints. Terminals already open keep the old logger until closed.

For the move, `install` renames the backup into a private folder beside it, `.tlogger-move.` and
six letters or digits, copies it from there, flushes the copy to the disk and then removes the
renamed one. Nothing is removed at the old path, so a file that lands there meanwhile stays.

- When the move fails before the removal, or HUP, INT, PIPE or TERM stops it, the backup goes back
  to its path.
- When only the last removal fails, the copy is in the quarantine folder and the original stays in
  that folder beside its path. A message names both.
- When something else lies at that path by then, the backup stays in that folder, and a message
  names it.
- After a power loss or `kill -9`, the backup may be in that folder without a message. The next
  `install --quarantine` with the same FILE names it, and leaves it there for you to move back.
- A program that has the backup open and writes to it as it is removed loses what it writes.

### Uninstall

```bash
tlogger uninstall
```

Outside zsh, run `~/.local/share/tlogger/current/bin/tlogger uninstall`. It removes the block and
the code. The config stays unless `--purge-config` is given. The state folder, with the logs and
the rc backups, always stays. `--dry-run` shows the change to the rc and what would be removed.

Before you uninstall:

- End the recorded terminals with `exit`, Ctrl+D or `tlogger stop`. One that is still recorded
  cannot seal its session once the code is gone, though its logs stay.
- To remove sessions when the rules of the engagement allow it, run `tlogger prune`, or
  `tlogger discard` for a session that is not sealed, as
  [Keeping and removing logs](#keeping-and-removing-logs) describes.

### Exit status

| Status | Meaning |
|---|---|
| 0 | Done, or nothing to change |
| 1 | An error or a refusal; a refusal changes nothing of what it refuses. For `status`: installed only in part. For `seal`: also a session that was sealed, but without its `MANIFEST` line. `seal --all` goes on with the other sessions after a refusal, and exits 0 when it only leaves out sessions still recorded or without a `recorder` file. For `verify`: a sealed session changed, a `MANIFEST` cannot be read, or with `--all` a session is `missing`. For `doctor`: at least one check says `warn` or `unknown`. For `archive --verify`: a session changed, or the file cannot be read as an archive. For `prune`: a session to keep, a wrong folder name, or a removal that failed. For `discard`: a wrong id, or a removal that failed |
| 2 | A usage error, `--mode` or `--yes` missing outside a terminal, or `prune --delete` or `discard` without `--confirm` outside a terminal |
| 3 | Not installed, nothing to remove, no log folder, or no session to view, archive or prune |
| 4 | For `verify`: nothing changed, but a finished session is not sealed, or has no recorder file |

## Recording

In a zsh terminal with the plugin loaded:

| Command | What it does |
|---|---|
| `tlogger start` | Records this terminal: runs util-linux `script` in the foreground with a new zsh inside it |
| `tlogger stop` | Pauses: ends the recording and returns to the shell that started it |
| `tlogger status` | Shows this terminal's state and session, the plugin version, the mode, the log folder, the engagement (`none` without one), `record_input`, `prompt`, `stamp` and the VPN list (`none` without VPN interfaces, `off` with `stamp_vpn=off`) |
| `tlogger mode` | Prints the mode in the config; `tlogger mode auto` or `tlogger mode manual` sets it |
| `tlogger engagement` | Prints the engagement in the config, or `none`; `tlogger engagement NAME` sets it, and `tlogger engagement --none` clears it, as [Engagements](#engagements) describes |
| `tlogger doctor` | Checks the log folder and its volume, and changes nothing, as [Checking the log folder](#checking-the-log-folder) describes |

A recording prints one line before it starts, and the recorded shell confirms that it records:

```text
tlogger: recording session 20261104T101500Z-a1B2c3; everything typed and shown is saved, passwords included; tlogger stop pauses
tlogger: REC 20261104T101500Z-a1B2c3
```

With an engagement set, the first line ends with its name, as in `; engagement acme`.

The recording covers everything that runs in that shell: commands and programs, `sudo` and
`ssh`, nested shells and subshells, reverse shells and unstable shells, because `script` wraps the
terminal itself.

`tlogger status` names the state of the terminal it runs in: `REC <id>` while tlogger records it,
`EXT` while another `script` process records it, and `NOREC` while nothing does. Messages name a
session by its id, which is its folder name, and show home paths as `~`.

### Auto mode

In auto mode a new interactive zsh terminal records itself while its shell reads the rc: the
tlogger block at the top of the rc runs the same checks and the same recording as `tlogger start`,
and the rest of the rc then loads in the recorded shell.

- `exit` or Ctrl+D in the recorded shell ends the recording and closes the terminal. The shell
  that started the recording prints only the line of the seal, and exits with the exit status of
  the recorded shell. The window may close before you can read that line: `MANIFEST` holds the
  sum, and `tlogger list` shows the state.
- When the seal fails, the terminal stays open instead. It says why and what seals the session,
  loads the rest of the rc and is not recorded.
- `tlogger stop` pauses and keeps the terminal open. The shell that started the recording says
  `tlogger: recording paused; this terminal is NOT recorded; tlogger start resumes in a new session`,
  loads the rest of the rc and is not recorded.
- A recording that a check refuses, that fails to start or that ends unexpectedly keeps the
  terminal open as well, with the red or yellow notice that
  [Kill switches and refusals](#kill-switches-and-refusals) describes, and the rest of the rc
  loads.

A pause or a refusal holds for that shell only. It does not stop another recording that the
terminal is part of, as a tmux pane is of the terminal tmux runs in. A later `zsh`, `exec zsh` or
`source ~/.zshrc` in the same terminal records it again as a new terminal does, checks included.
`exit` in a recording that `exec zsh` or `source ~/.zshrc` started closes the terminal.

The recorded shell is interactive but never a login shell, since `script` starts it as `zsh -i`.
On an SSH or console login, this means:

- `.zprofile` runs only in the shell that starts the recording, which passes on what it exports;
- `.zlogin` runs there only when that shell goes on after a pause or a failure;
- `logout` does not work in the recorded shell; `exit` does.

A shell does not record itself, and says nothing about it, when:

- the mode is `manual`, from the config or from `TLOGGER_MODE`;
- it runs a command, as `zsh -c` and `zsh -i -c` do: editors and IDEs start one to read the
  environment, which sets `ZSH_EXECUTION_STRING`;
- VS Code reads the environment through it (`VSCODE_RESOLVING_ENVIRONMENT` is set), or asciinema
  records it (`ASCIINEMA_REC` or `ASCIINEMA_SESSION` is set);
- it is an SSH login (`SSH_CONNECTION` or `SSH_TTY` is set) while `record_ssh` is `no`, or a tmux
  pane (`TMUX` is set) while `record_tmux` is `no`;
- it is not interactive, or its input or output is not a terminal;
- its terminal is recorded already: by tlogger, as for a nested shell or an `exec zsh` in a
  recorded shell, or by another `script` process. The shell inside a recording is such a shell,
  so a terminal never runs two recordings at once.

A shell that a recorder started but whose recording handshake failed, as under a `script` binary
run by another name, does not record itself either. It shows the yellow handshake warning, since a
recording there would nest one recorder in another.

### tlogger start and stop

`tlogger start` records the terminal it runs in, in either mode. `tlogger stop` in the recorded
shell ends the recording and returns to the shell where `tlogger start` ran, which is not
recorded, with the paused notice. `exit` ends the recording as well, and returns there too:
`tlogger start` never closes a terminal. It resumes after a pause, in a new session.

`tlogger stop` works only in the shell that the recording started, also after `exec zsh` there,
and not while that shell has running or suspended jobs. In a nested shell or a subshell it says
what to do instead.

### What is recorded

Each recording gets a session folder of its own, `<log folder>/<UTC time>-<6 random characters>`,
with mode 0700, or `<log folder>/<engagement>/<UTC time>-<6 random characters>` while an
engagement is set, as [Engagements](#engagements) describes. Its files have mode 0600:

| File | Content |
|---|---|
| `input.raw` | Every keystroke, passwords typed at prompts that do not show them included (`sudo`, `ssh`, `read -s`) |
| `output.raw` | Everything the terminal showed |
| `timing` | When each piece of input and output came, in the advanced format of util-linux `script`, which `scriptreplay` reads |
| `commands.tsv` | The journal: each command typed in the recorded shell and its nested shells, with its start and end, exit status, folder and VPN list |
| `recorder`, `started`, `exited`, `stop-requested` | Markers: which `script` process recorded, and how the recording began and ended |
| `transcript.txt` | Once `tlogger render` or `tlogger show` has made it: the plain-text transcript, derived from `output.raw` and `timing`, as [Viewing a session](#viewing-a-session) describes |

The log folder is `~/.local/state/tlogger/sessions` unless the config names another one. The
header of `output.raw`, the timing file, the journal, the stamps and the prompt segment use UTC;
the recorded shell keeps your own time zone.

### Engagements

An engagement keeps the sessions of one job apart from those of others, in a folder of its own
in the log folder, with its own `MANIFEST`:

```bash
tlogger engagement acme
```

The next sessions then go into `<log folder>/acme/`. `tlogger engagement` prints the engagement,
or `none`. `tlogger engagement --none` clears it, so that the next sessions go into the log folder
itself again.

Set the engagement before you open the first terminal of the job. New terminals and the next
`tlogger start` use it; a terminal that records already keeps its session where it started.

- A name has letters, digits, `.`, `_` and `-`, at most 64 characters, and starts with a letter
  or a digit. `MANIFEST`, `PRUNED` and a name shaped like a session id are refused. Upper and
  lower case count as different, so `Acme` and `acme` are two engagements.
- A bad name exits 2 with that rule and changes nothing.
- `tlogger engagement` changes only the `engagement=` line, or adds one, and keeps every other
  byte of the config. `--none` leaves the line empty. It replaces the config in one rename, with
  mode 0600.
- It refuses a config with an error, apart from an invalid `engagement` line, which `--none` or a
  new name replaces.
- It creates no folder. The first recording creates the engagement folder with mode 0700, and
  uses one that exists already as it is, after the same checks as on the log folder.
- An exported `TLOGGER_ENGAGEMENT` wins over the config in the shell that has it, and
  `tlogger engagement` notes that.

Sessions recorded without an engagement, as all those of 0.2.0 and older, lie directly in the log
folder, with its `MANIFEST`. tlogger moves no session.

### Command journal and prompt segment

The journal, `commands.tsv`, holds one line per event, with its fields separated by tabs:

| Line | Fields |
|---|---|
| `S` | `S`, the start in seconds since 1970, the same time in UTC (`2026-11-11T10:00:00Z`), the shell's pid, its working folder, the VPN list or `-`, and the command as typed |
| `E` | `E`, the end in seconds since 1970, the shell's pid and the command's exit status |

```text
S	1794391200	2026-11-11T10:00:00Z	4242	/home/kali	tun0 192.0.2.10	'nmap -sV 192.0.2.20'
E	1794391260	4242	0
```

The S line is written as a command starts and its E line before the next prompt. A command that
ends its shell, such as `exit`, has no E line. Nested shells write their own lines, with their own
pid. A shell that is not recorded writes nothing.

The folder and the command are quoted as zsh's `(q+)` flag quotes a word, so that every line holds
one event: plain text as it is, text with spaces or special characters in single quotes, and text
with a tab, a newline or another control character in the `$'...'` form.

As each command starts, the recorded shell also writes a stamp into the recording, with the UTC
time and the VPN list. By default, `stamp=hidden`, the terminal shows nothing of it. The stamp is
then an OSC string, a control string that terminals do not display:
`ESC ] 7711 ; tlogger-stamp <UTC> <VPN list> ST`. `script` keeps it in `output.raw` at the place
where the command started. `tlogger replay` drops it, and `tlogger render` turns it into a stamp
line of the transcript:

```text
-- 2026-11-11T10:00:00Z tun0 192.0.2.10 REC
```

`stamp=on` prints that line on the screen instead of the hidden string, dim, or plain with
`NO_COLOR` set to a non-empty value. `stamp=off` writes no stamp. Either way, `commands.tsv` keeps
the start of every command. A config that sets `stamp=off` to hide the visible line of 0.1.0 keeps
it; change it to `stamp=hidden`, or remove the line, to keep the stamps in the recording.

tmux and GNU screen show nothing of a hidden stamp, neither in the pane nor in a title or status
line, as the tests check. QTerminal, Kali's default terminal, hides it too; checked by hand on
2026-11-26. xterm and VTE terminals, such as GNOME Terminal, are documented to ignore OSC strings
they do not know, and [CONTRIBUTING.md][contributing] has the hand check for them. A terminal that
shows `]7711;` or `tlogger-stamp` text after each command needs `stamp=off`.

Every shell where the plugin loaded shows a segment in its prompt, which it builds again before
each prompt: the UTC time, the VPN list and the state, each in brackets of its own and in its
colour:

```text
┌──(kali㉿kali)-[~] [2026-11-11 10:00:00 UTC] [tun0 192.0.2.10] [REC]
└─$
```

- `REC`: tlogger records this terminal, in green; `NOREC`: nothing records it, in red; `EXT`:
  another `script` process records it, in cyan. The time is yellow and the VPN list magenta.
  With `NO_COLOR` set to a non-empty value, the segment has no colour.
- The VPN field says `no vpn` while no VPN interface exists, and is left out with
  `stamp_vpn=off`. `prompt_time=iso` shows the time as `2026-11-11T10:00:00Z` instead.
- In a prompt of more than one line, such as Kali's two-line one, a space and the segment end the
  first line. A one-line prompt gets the segment and a space in front.
- The plugin adds its hooks with `add-zsh-hook`. They run after Kali's `precmd()`, take out the
  segment added last time and put in the new one. Kali's prompt and its `precmd()` stay as they
  are, and so do the shell's options, unless `history_timestamps=yes`. The plugin never touches
  `RPROMPT`, `PROMPT_CR` or `PROMPT_SP`.
- Ctrl+P, which switches Kali's prompt between one and two lines, builds a prompt without the
  segment. The segment is back from the next prompt on.
- `prompt=off` leaves the prompt alone.
- `TLOGGER_SEGMENT` holds the plain segment for prompt frameworks that build their own prompt,
  such as powerlevel10k or starship. It is exported and without colour,
  `[<UTC time> <VPN list> <state>]` in the form `[2026-11-11T10:00:00Z tun0 192.0.2.10 REC]`; an
  empty VPN list is left out. Show it from a segment of the framework's own and set `prompt=off`.
- The plugin takes out only the exact text it added last time. A prompt that something saves with
  a segment in it and puts back later keeps that old segment, with its old time and state, beside
  the new one until the prompt is set again. A Python venv's `activate` and `deactivate` do this
  in a prompt other than Kali's colour one. `prompt=off` avoids it.
- The segment goes before the first line break of `PROMPT`, even when that line break lies inside
  `$(...)`, `${...}` or `%(...)`, where the segment would become part of that code. With such a
  prompt, set `prompt=off` and show `TLOGGER_SEGMENT` instead.

The VPN list names each interface under `/sys/class/net` whose name matches a `vpn_ifaces`
pattern, `tun* wg* tap*` by default, in name order. Each name comes with its IPv4 address, or its
first IPv6 address when it has none, as `ip -o addr show` reports it:
`tun0 192.0.2.10 wg0 198.51.100.7`. Only names of letters, digits, `_`, `.`, `:` and `-`, at most
15 characters long, count. The plugin takes `ip` from `/usr/sbin/ip`, `/sbin/ip` or `/usr/bin/ip`
and never from PATH. Without it, the list holds the names alone.

The list is kept, and `ip` runs again when the VPN interfaces change or a minute has passed:

- While `ip` shows a VPN interface without an address, it runs again 5 seconds later instead of a
  minute, and no sooner, so that the address shows soon without a run at every prompt. `tun0` can
  be in that state when `openvpn` gives it its address after the prompt has come back.
- An address that changes while its interface stays, as on a reconnect that keeps the tunnel,
  shows from the next run of `ip` on. For up to a minute, the list can show the old address.

> **Note:** the evidence holds the VPN addresses: the stamps, hidden or shown, and the prompt
> segments in `output.raw` and the S lines in `commands.tsv` name them, and so does a screenshot
> of the prompt. `stamp_vpn=off` keeps the addresses out of all of them, and `tlogger status` then
> shows `vpn: off`; `stamp=off` keeps the stamps out. A stamp line in a transcript comes from the
> recorded output, which a program in the terminal could imitate; `commands.tsv` is the record of
> when each command started.

None of this slows the prompt noticeably: the hooks start no process for a command. `ip` runs only
at the rate above, and `df` at most every five minutes, to check the free space of the session's
file system. Below `min_free_mb` the recorded shell warns in yellow, at most every five minutes,
and records on:

```text
tlogger: warning: less than 200 MB free in ~/.local/state/tlogger/sessions; the recording goes on
```

With `history_timestamps=yes`, the plugin also turns on zsh's `extended_history`, in every shell
where it loads, so that the history file keeps the start time and the duration of each command.
tlogger sets no other shell option.

### Modes and settings

- `auto` records every new terminal as its shell starts, as [Auto mode](#auto-mode) describes.
- `manual` records only on `tlogger start`.

`tlogger mode` prints the mode in the config, and `manual` when the config names none.
`tlogger mode auto` and `tlogger mode manual` set it for the terminals opened afterwards. They
change only the `mode=` line, or add one, and keep every other byte of the config, which they
write with mode 0600 through a temp file that replaces it in one rename. They refuse a config that
`install` would refuse. `tlogger mode auto` first runs the smoke test that `install` runs, and
leaves the config as it is when the test fails.

`~/.config/tlogger/config` holds `key=value` lines and `#` comments; tlogger reads it as data and
never runs it. No space may stand before a key or between it and the `=`, and each key may
appear once. `install` writes a `mode=` and a `logdir=` line into a new config: change the
`logdir=` line rather than add another.

| Key | Values | Default |
|---|---|---|
| `mode` | `auto` or `manual` | `manual` |
| `logdir` | An absolute path | `~/.local/state/tlogger/sessions` |
| `logdir_mount` | The absolute path where the volume that holds the log folder is mounted; a recording then refuses while that volume is not mounted or does not hold the log folder. Empty for no such check | empty |
| `engagement` | The name of the engagement, whose folder in the log folder takes the new sessions, as [Engagements](#engagements) describes; empty for none | empty |
| `record_input` | `yes`, or `no` to write no `input.raw` | `yes` |
| `min_free_mb` | The free space in MB that a recording needs in the log folder | `200` |
| `record_ssh` | `yes`, or `no` so that an SSH login does not record itself in auto mode | `yes` |
| `record_tmux` | `yes`, or `no` so that a tmux pane does not record itself in auto mode | `yes` |
| `prompt` | `on`, or `off` for no segment in the prompt | `on` |
| `prompt_time` | `readable` for the time as `2026-11-11 10:00:00 UTC` in the prompt, or `iso` for `2026-11-11T10:00:00Z` | `readable` |
| `stamp` | `hidden` to keep a stamp in the recording, not on the screen, as each recorded command starts; `on` to print it on the screen as well; `off` for none | `hidden` |
| `stamp_vpn` | `on`, or `off` to keep the VPN list out of the stamps, the segment, the journal and `tlogger status` | `on` |
| `vpn_ifaces` | The patterns of the VPN interface names, separated by spaces or commas, each of letters, digits, `_`, `.`, `-` and the wildcard `*` | `tun* wg* tap*` |
| `history_timestamps` | `yes` to turn on zsh's `extended_history`, which keeps the start time of each command in the history file | `no` |

An exported `TLOGGER_<KEY>` variable, such as `TLOGGER_LOGDIR=/home/kali/evidence` or
`TLOGGER_PROMPT=off`, wins over the file in the shell that has it and in the shells that shell
starts, for what the plugin does there: the recording, the prompt and `tlogger status`. The other
commands take the log folder and the engagement from the file. With `TLOGGER_LOGDIR` set, `list`,
`seal --all`, `verify --all`, `archive`, `prune` and `doctor` therefore use the log folder of the
file, and say so on stderr when it is another one. A session in the other folder is found only by
its path.

For a recording, an invalid value gets its default and one warning. A line that is not `key=value`,
and a second line of a key, is ignored with a warning. These faults refuse the recording instead,
since a check that turned itself off, or a session in the wrong folder, would go unnoticed:

- an invalid value of `logdir_mount` or `engagement`;
- a config that is a symlink, not a regular file, another user's or unreadable, or that lies in a
  folder you cannot search;
- a line that is not `key=value` and names `logdir`, `logdir_mount` or `engagement` in any case,
  such as `logdir_mount = /srv/work`;
- a second line of one of these three keys with another value.

The red notice names the fault, and for the last three the file, and the line if there is one. The
warning of a line that refuses a recording says so. A config as in the second case counts as empty
for everything else, so in auto mode a new terminal then records nothing, with a warning.

Other commands are stricter. An invalid `mode`, `logdir`, `logdir_mount` or `engagement`, a line
that is not `key=value`, a repeated key and a config as in the second case are an error for:

- `install`, `mode`, `engagement`, `list`, `archive`, `archive --verify`, `prune` and `discard`;
- `seal`, `verify`, `render`, `show` and `replay` with a session id, with `--all` or with neither;
- `status` outside a plugin shell.

They exit 1 and name the error until you fix it. Only `tlogger engagement NAME` and `--none` still
replace an invalid `engagement` line.

The config also takes `recorder`, the path of the `script` binary, which exists for the tests.

The exported variables give a terminal profile a policy of its own: set them in the environment
that the profile, or the launcher that opens it, gives the shell. `TLOGGER_MODE=manual` makes the
terminals of that profile record only on request, `TLOGGER_RECORD_SSH=no` and
`TLOGGER_RECORD_TMUX=no` act as the keys do, and `TLOGGER_DISABLE=1` keeps them from recording at
all. In a terminal where `TLOGGER_MODE` is set, `tlogger mode` notes that it wins over the config
there; `tlogger engagement` does the same for `TLOGGER_ENGAGEMENT`.

### Kill switches and refusals

`TLOGGER_DISABLE=1` in the environment, or a file named `disable` in `~/.config/tlogger`, stops
`tlogger start` and, in auto mode, the recording of each new terminal, which then shows the red
notice below as it opens. Before it records, a recording also checks:

- that nothing records the terminal already, and that `/usr/bin/script` is util-linux 2.35 or
  newer;
- that the config has no fault that may have turned off a check or named another log folder, as
  [Modes and settings](#modes-and-settings) describes;
- with `logdir_mount` set, that a volume is mounted there, that no later mount hides it, that it is
  not an automount point that waits to be opened, and that the log folder is that mount point or
  lies inside it, with no `.` or `..` in its path and no symlink that leads off the volume;
- that the log folder exists. A missing log folder is created, with mode 0700, only when it is
  the default one, or when it lies on the volume of `logdir_mount`, which was just found mounted.
  Any other missing log folder is refused, and so is the default one while `logdir_mount` is set
  and not mounted;
- that the log folder is a folder of yours, not a symlink, that you can write in, and that its
  group and other users cannot write in it unless its sticky bit is set;
- with an engagement set, that its name is valid, and the same folder checks on the engagement
  folder, which is created with mode 0700 when it is missing;
- that the folder that takes the session has at least `min_free_mb` MB and 100 inodes free.

It also refuses when the new session folder or its files do not keep their private modes, as on a
file system without POSIX modes such as vfat. When a check fails, it prints a red
`tlogger: NOT recording this terminal: <reason>`, records nothing and leaves the shell as it was.
The reasons of the checks on the config, the volume and the engagement read:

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

Mount the volume, or fix the config, then run `tlogger start` or open a new terminal. A recording
that fails to start, or ends without `exit`, Ctrl+D or `tlogger stop`, for example because the
`script` process was killed, gets a red or yellow notice too. In auto mode the terminal then
stays open, the prompt shows `NOREC`, and the rest of the rc loads.

> **Warning:** the session folders hold secrets in cleartext: every password typed in a recorded
> terminal, and every key, token or hash it showed. Keep the log folder on encrypted storage, such
> as a LUKS volume, with its private permissions, and run `tlogger doctor` to check it. While the
> volume is not mounted, its mount point is a plain folder on the disk beneath, and logs written
> there are not encrypted.
>
> - The check above for a missing log folder stops the most common way logs land on the disk
>   beneath, but not a log folder that is the mount point itself, or one that a recording created
>   there before.
> - Set `logdir_mount` to the volume's mount point, as in `logdir_mount=/srv/work` with
>   `logdir=/srv/work/tlogger`. A recording, in auto mode too, then refuses while that volume is
>   not mounted.
> - tlogger compares `logdir_mount` with the log folder as written, and with the mount points
>   that the kernel lists, which are real paths. When the path to the log folder runs through a
>   symlink, write both settings with the real path, as `readlink -f` prints it.
> - The check runs as a recording starts, not during one. Keep the volume mounted until the
>   recordings have ended.

### Checking the log folder

`tlogger doctor` checks the log folder of the config, or the default one, and the engagement
folder the next session will use. It prints one line per check, and changes nothing:

```text
tlogger doctor: ~/.local/state/tlogger/sessions
  ok       volume       on /, no unmounted fstab entry at or above the log folder
  ok       folder       exists, yours, mode 700
  ok       permissions  ext4 keeps Unix permissions
  ok       encryption   LUKS2, under LVM
  engagement            none; new sessions go into the log folder
No warnings. Nothing was changed.
```

Each check says `ok` when it passed, `warn` for a problem and what to do about it, and
`unknown` when doctor cannot tell, with what to check by hand. Doctor exits 0 when every check
says `ok`, and 1 otherwise.

| Check | What it looks at |
|---|---|
| `volume` | With `logdir_mount` set: that a volume is mounted there, not only an automount point, and that it holds the log folder, with no `.` or `..` in its path. No deeper volume may lie in between, mounted or as an unmounted entry of `/etc/fstab`; a warning about one prints the line to change `logdir_mount` to. Without it: that no entry of `/etc/fstab` at or above the log folder is unmounted, and that the log folder lies on `/`; a warning prints the line to add to the config, `logdir_mount=<mount point>`. Under your home folder that line shows `~`, which you write out as the full path. A log folder that exists on the disk beneath an unmounted volume is named, with its number of entries |
| `folder` | That the folder exists, is a real folder and not a symlink, is yours, that its group and other users have no access (`mode & 077` is 0), and that you can write in it, on a volume that is not mounted read-only. A missing folder that the first recording creates, such as an engagement folder, is `ok` when you can write where it goes |
| `permissions` | That the file system keeps Unix permissions. FAT, exFAT, NTFS, the shared folders of a virtual machine (VMware, VirtualBox, 9p, virtiofs), WSL's Windows drives and SMB do not: there, 0700 and 0600 mean nothing |
| `encryption` | That every layer under the file system leads through a LUKS or other dm-crypt layer before it reaches a disk, as with the Kali installer's encrypted LVM; or that the file system encrypts itself, as `ecryptfs` and `gocryptfs` do. For btrfs, the layers of every device count, and the check is `unknown` when doctor cannot see them all. `tmpfs`, NFS, SMB and `sshfs` are warnings. `overlay`, `zfs` and other types are `unknown` |
| `config` | Only when the config has an error: doctor names it, and checks the default log folder |

The mount that counts is the one the kernel reaches on the way to the folder, not one that a later
mount hides. An engagement folder that lies on another mount than the log folder gets the volume,
permissions and encryption checks too. An exported `TLOGGER_LOGDIR`, `TLOGGER_LOGDIR_MOUNT` or
`TLOGGER_ENGAGEMENT` gets a note on stderr: in that terminal it wins over the config, and doctor
checked the config's value.

Doctor cannot see some encryption: that of the host when Kali runs in a virtual machine, that of a
self-encrypting drive, or fscrypt, which `lsattr -d` shows. With those, "no encryption found" is a
warning that you check by hand.

Doctor only reads: `/proc/self/mountinfo`, `/sys`, `/etc/fstab` and the folder modes. It creates
no folder, writes no file and runs no root tool, such as `cryptsetup` or `blkid`. It does not
touch a path behind an automount point that is not mounted yet, since that could mount it and ask
for a passphrase.

Every look that doctor takes at the folder's path runs under `timeout`, from coreutils, which
doctor needs. A network share, a FUSE remote or a disk that stops answering gives `unknown` after
10 seconds instead of a hang. So does a slow disk that wakes up; run `tlogger doctor` again then.

Doctor can be wrong in two rare cases:

- In a chroot into a plain folder that something was mounted over later, doctor can take that
  mount for the root. So can the `logdir_mount` check of a recording, `archive`, `prune` and
  `discard`.
- When doctor's look at a part of the path fails, for another reason than the time running out, it
  takes that part for no symlink.

## Viewing a session

`output.raw` with `timing` is the evidence: what the terminal showed, and when. tlogger never
writes, moves or renames them, and sealing only makes them read-only. Two commands remove them:
`tlogger prune --delete`, once a checked archive holds them, and `tlogger discard`, for a session
that is not sealed. Three commands show them:

| Command | What it does |
|---|---|
| `tlogger render [--stdout] [SESSION]` | Writes the plain-text transcript of the session to `transcript.txt` in its folder and names it, as in `tlogger: transcript ~/.local/state/tlogger/sessions/20261104T101500Z-a1B2c3/transcript.txt`; `--stdout` prints the transcript instead and writes nothing |
| `tlogger show [SESSION]` | Pages the transcript with `less`, after rendering it when `transcript.txt` is missing, older than the logs, or not what `render` writes (see below); without a terminal on stdout, prints it. In a session folder that you cannot write in, as on a disk mounted read-only, it shows what it rendered, held in memory, without keeping it |
| `tlogger replay [--speed N] [--maxdelay S] [SESSION]` | Replays the session in this terminal at its recorded pace with util-linux `scriptreplay`, through a filter; `--speed 2` replays twice as fast and `--speed 0.5` at half the pace, and `--maxdelay 1` waits at most a second between two outputs. Space pauses, Up and Down change the speed, Ctrl+C stops, and Ctrl+Z suspends it until `fg`. Keys still queued when a replay ends are discarded |

`SESSION` is one of:

- a session id, such as `20261104T101500Z-a1B2c3`, which names a folder in the log folder or an
  engagement folder in it;
- a path to a session folder anywhere, by any name, which holds a `/`, such as
  `./20261104T101500Z-a1B2c3` or `/media/evidence/case-1`;
- nothing, for the newest session in the log folder and its engagement folders.

A session folder must be a real folder of yours, not a symlink, with `output.raw` and `timing` as
regular files of yours. Without a log folder or a session in it, the commands exit 3; with a
`SESSION` they cannot use, 1.

In a recorded terminal, the newest session is often the one that is being recorded there. `render`
and `show` then write a transcript into it, `verify` prints `recording` and exits 0 without
checking anything, and `seal` refuses it. Each of them, and `replay`, then says so on stderr. Name
the session you mean by its id from `tlogger list`.

These commands, `list`, `seal` and `verify` check the log folder, each engagement folder and the
folder that holds a session named by its path as a recording does: each must be a real folder
of yours, not a symlink, and neither its group nor other users may write in it unless its sticky
bit is set. The folder that holds a session named by its path may also be root's, as the root of
a mounted disk often is. Otherwise they exit 1 and name the folder, with `chmod go-w` as the fix.
They do not need to write there, so a folder that you closed to mode 0500 after an engagement
still lists and verifies.

`archive`, `prune` and `discard` are stricter: the folder that holds the sessions and each session
folder they take must give its group and others no write at all, sticky bit or not. For an
engagement, `archive` and `prune` also check the log folder itself so.

An engagement folder is a folder directly in the log folder that is named as an engagement may be.
tlogger looks into no other subfolder. Two kinds of folder are refused rather than skipped, so
that no command overlooks their sessions:

- an engagement folder that fails the check above, a symlink to a folder included;
- a folder named `MANIFEST` or `PRUNED` that holds an entry named like a session, with a request
  to rename it to a valid engagement name.

Ids start with the time, so one id in two folders comes only from a copy by hand. tlogger then
refuses, and asks for the path:

```text
tlogger: session 20261104T101500Z-a1B2c3 is in more than one folder of ~/.local/state/tlogger/sessions; name the one you mean by its path
```

`render` and `show` need `python3` and `python3-pyte` (`sudo apt install python3-pyte`), and
`replay` needs `python3` and `scriptreplay`, which Kali installs by default. tlogger runs
`/usr/bin/python3 -I`, so that neither the environment, your user site nor the working folder
changes what runs. `archive` and `prune` need `python3`, not `python3-pyte`.

### The transcript

The transcript is derived, and its first line says so: it names the session, the tlogger version
and when it was rendered.

```text
# DERIVED transcript of session 20261104T101500Z-a1B2c3; the evidence is output.raw with timing. tlogger X.Y.Z, rendered 2026-11-04T11:00:00Z
```

`render` plays the output through `pyte`, a terminal emulator, at the size the recording had,
resizes included. It writes out each line as it leaves the screen: lines that scroll off the top,
the screen that `clear`, `tput clear` or `reset` erases, and at the end the screen as it was left.
So the transcript holds what the screen showed, not the steps that drew it:

- A progress line that rewrites itself leaves its last state. A line that the line editor redrew,
  or a paste erased before Enter, leaves what remained.
- A line that wrapped at the edge of the screen comes back as one line, unless the wrap fell on a
  space.
- When the terminal gets narrower, the part of a line past the new edge is kept, also of a line
  that is not finished. If such a line goes on after that, the line as it was comes first, and
  then what the narrower screen showed. That holds for at most 16 such changes of a line; a note
  stands for the rest. So a progress line that stops short of the edge and erases nothing also
  leaves its state before each narrowing.
- Rows below the cursor that a terminal with fewer rows drops are not kept.

A full-screen program on the alternate screen, such as `vim`, `less` or `htop`, leaves one line in
its place, and the screen before it comes back as it was:

```text
[full-screen program: 24x80, not kept here; replay shows it]
```

A hidden stamp in `output.raw`, which `stamp=hidden` writes, becomes its stamp line,
`-- <UTC> <VPN list> REC`, on a line of its own where the command started. An OSC 7711 string that
is no well-formed stamp, or longer than 512 characters, leaves no text.

`render` warns on stderr and ends the transcript with a note line, so that a transcript with
output missing does not look complete, when:

- `output.raw` ends before its timing does;
- `output.raw` holds more output than its timing covers, past the closing line that `script`
  writes, as in
  `[output.raw holds more output than its timing covers; the transcript stops here]`;
- the timing file holds malformed lines, as in `[3 malformed timing lines skipped]`.

The transcript holds no escape sequences: colours, titles and the other control sequences are
gone. Each control character left in the text, like each byte that is not UTF-8, shows as `�`
(U+FFFD). OSC, DCS, SOS, PM and APC strings leave no text, however long, as on a terminal. A
control sequence over 4096 bytes is dropped whole. Combining marks join a character until it holds
8 code points; the rest of a longer run of marks is dropped, so that such a run cannot slow the
render down.

The transcript holds nothing that was typed but not shown either: **passwords typed at hidden
prompts are not in the transcript, but they are in `input.raw`**.

`transcript.txt` has mode 0600. `render` writes a new `transcript.txt.part` and renames it over
`transcript.txt` once it is complete, so a render cut short leaves the old transcript as it was.
A `transcript.txt.part` that is already there is what a render that did not finish left: render
refuses to go on until you remove it. It also refuses a `transcript.txt` that is a symlink or not
a regular file.

`render` reads the logs a part at a time and keeps only the screen, so a long session takes time
but no more memory; Ctrl+C stops it. A stream full of escape sequences renders slowly. A target
that switches to the alternate screen and never switches back hides the rest of the session from
the transcript, though not from `replay`; the marker line shows where.

`show` runs `less` in its secure mode, with `LESSSECURE=1`, without `-R` and without `LESS`,
`LESSOPEN`, `LESSCLOSE`, `LESSSECURE_ALLOW`, `LESS_IS_MORE` and `MORE`, so that no input
preprocessor runs and those variables cannot undo that mode. It prints or pages an existing
`transcript.txt` as it is only when the file:

- is newer than the logs;
- starts with the header line that `render` writes for this session;
- is valid UTF-8 and holds no control byte but LF and HT (no NUL or other C0 byte, no DEL, no C1
  control).

Any other file, such as one that someone put into the session folder, is rendered again.

### Replay and its filter

A target can print anything, escape sequences included, and `output.raw` keeps them as they came.
Sent to a terminal as they are, some make the terminal answer as if you had typed the answer: a
request for the title, the size or the cursor position puts the reply into the input of the shell
you replay in. Others set the clipboard (OSC 52), change the title, switch on mouse or
bracketed-paste reporting, or change what the keypad sends.

`tlogger replay` therefore sends the output through a filter that passes only what draws the
screen: text, cursor movement, erasing, inserting and deleting, scroll regions, colours and
attributes, the alternate screen and the DEC line graphics. It drops the rest:

- OSC, DCS, SOS, PM and APC strings, up to their end, however long, as a terminal shows none of
  their text;
- requests and reports, and window operations;
- the mouse, focus, bracketed-paste and keypad modes, and resets;
- every C1 control;
- every `CSI J` with another parameter than 0, 1 and 2, such as `CSI 3 J`, which would erase the
  scrollback of the terminal you replay in;
- `CSI S` and `CSI T` (scroll) with more than one number: with five parameters, `CSI T` is xterm's
  highlight mouse tracking, which makes a terminal wait for a mouse report.

When the replay ends, or Ctrl+C or Ctrl+\ stops it, the filter puts back the colours, the cursor,
the scroll region and the normal screen, and turns mouse, focus and bracketed-paste reporting off.

The filter writes UTF-8 and expects a UTF-8 terminal, as Kali's terminals are: a terminal set to
an 8-bit character set such as Latin-1 can read bytes inside UTF-8 characters as C1 controls.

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

`scriptreplay` reads a copy of the timing file, in a private temp folder, without its header
lines: under a locale such as `de_DE`, `script` writes their delays with a comma, and
`scriptreplay` stops at the first one. Lines it would stop at, such as an `O`, `I` or `S` line
with more than six fraction digits, are left out too, with a warning.

> **Warning:** never replay these logs with `scriptlive`: it runs the recorded input again, every
> command of the session, in a new shell. Do not `cat` `output.raw` to a terminal either, which
> sends the target's escape sequences to it unfiltered; use `tlogger replay` or `tlogger show`.

## Sealing and verifying

A recording that ends normally, with `exit`, Ctrl+D or `tlogger stop`, is sealed at once, and the
terminal names its sum:

```text
tlogger: sealed session 20261104T101500Z-a1B2c3; SHA-256 of its SHA256SUMS: 9f86d0…
```

Sealing works in this order:

1. It writes `SHA256SUMS` in the session folder, with the SHA-256 of each log and marker.
2. It makes those files and `SHA256SUMS` read-only (0400).
3. It writes `SEAL`, 0400, with the tlogger version, the UTC time and the SHA-256 of
   `SHA256SUMS`, and flushes the files to the disk.
4. It adds the line `<SHA-256 of SHA256SUMS>  <session>/SHA256SUMS` to `MANIFEST` in the folder
   that holds the session: the engagement folder for a session of an engagement, and the log
   folder for one recorded without.

So there is one `MANIFEST` per folder. `sha256sum -c MANIFEST` there and
`sha256sum -c SHA256SUMS` in a session folder check the sums with standard tools. When the
`MANIFEST` line cannot be written, as with a read-only `MANIFEST`, the session is sealed without
it, and `tlogger seal` on it adds the line later. The session folder itself stays 0700, so that
`render` can still write `transcript.txt`, which is derived and not sealed.

| Command | What it does |
|---|---|
| `tlogger seal [SESSION \| --all]` | Seals a session whose recording has ended, by default the newest; `--all` seals every ended session of the log folder and its engagement folders, and names the ones still recorded |
| `tlogger verify [SESSION \| --all]` | Prints `<session>  <verdict>` for the session, or `<session>  <verdict>  <folder>` for every session with `--all`, where `<folder>` is the log folder or the engagement folder that holds it, and names each change on stderr: a log changed, missing or no longer 0400, a file the seal does not cover, or `SHA256SUMS` that does not match its `SEAL` or its `MANIFEST` line, or has no `MANIFEST` line. The verdicts are below |
| `tlogger list` | Lists the sessions of the log folder and its engagement folders, oldest first: state (`recording`, `ended`, `sealed`, `changed`, or `unknown` without a recorder file), start in UTC, recorded time, number of commands, whether a transcript exists, and the engagement, or `-` for a session directly in the log folder |

`seal` refuses:

- a session whose recorder still runs, or one without a `recorder` file;
- a folder that cannot be read, holds an entry that no session holds, or a log that is a symlink
  or another user's file; `transcript.txt`, which is not sealed, does not count;
- a session that was sealed before, as its `MANIFEST` line shows, whose `SEAL` is gone and whose
  logs no longer match that line. It changes no file of it. When the logs match, the session gets
  its `SEAL` again;
- beside a `MANIFEST` that cannot be read, a session that holds a `SHA256SUMS` or a log of mode
  0400, which may have been sealed before.

`seal` tells from the `recorder` file whether the recorder still runs: the process, its start time
and the boot it ran in. So a log folder that two machines share must be sealed only from the
machine that records into it: from another one, a live recorder counts as gone.

A recording that ended unexpectedly is not sealed by itself; its notice says to run
`tlogger seal`.

| Verdict | Meaning |
|---|---|
| `ok` | Sealed, and every file is as sealed |
| `changed` | Sealed, but `SEAL` is gone, a log changed, is missing or is no longer 0400, the folder or `SHA256SUMS` cannot be read, the folder holds a file the seal does not cover, or the sums disagree; stderr names what. A `MANIFEST` line beside it shows that a session without `SEAL` was sealed |
| `unsealed` | The recording has ended, but the session is not sealed yet: no `SEAL` and no `MANIFEST` line; `tlogger seal --all` seals it |
| `unknown` | The session has no readable `recorder` file, so tlogger cannot tell whether its recording ended, and `seal` refuses it. To remove such a session, use `tlogger discard`, as [Discarding a session that is not sealed](#discarding-a-session-that-is-not-sealed) describes |
| `recording` | Its recorder still runs; it does not count for the exit status |
| `pruned` | Only with `--all`: a `MANIFEST` names the session, its folder is gone, and `PRUNED` beside that `MANIFEST` records it with the same sum; `<folder>` is the folder of that `MANIFEST` |
| `moved` | Only with `--all`: a `MANIFEST` names the session, its folder is gone, and another folder of the walk holds a session folder of that id with the same sum, which gets its own line; `<folder>` is the old folder, the one of that `MANIFEST` |
| `missing` | Only with `--all`: a `MANIFEST` names the session, its folder is gone, and neither of the two above holds; `<folder>` is the folder of that `MANIFEST`. A symlink or a file in its place counts as gone, also for the two above |

Each line of `verify --all` holds three fields split by two spaces: the session id, the verdict
and the folder, written with `~` for your home folder as tlogger's messages write paths. The
folder comes last and is the only field that may hold spaces, since only the log folder's own
path may hold them. So split each line at its first two two-space gaps and keep the rest whole.
`verify SESSION`, and `verify` without an argument, print the first two fields alone.

The exit status of `verify`:

- 1 when a session is `changed` or `missing`, or when a `MANIFEST` is there but cannot be read,
  which it names on stderr;
- otherwise 4 when a session is `unsealed` or `unknown`; it names both counts apart on stderr;
- otherwise 0;
- 3 without a log folder, or without a session when you name none. `verify --all` says
  `no sessions in <log folder>` only when it finds neither a session folder nor a `MANIFEST` line
  that names a session, so a log folder that prune emptied still verifies, with exit 0.

`seal --all` and `verify --all` sort the sessions of every folder by id, so by start time. A
folder that you made by hand in the log folder counts as an engagement folder when it is named
and owned as one, as [Viewing a session](#viewing-a-session) describes: `seal --all` seals its
ended sessions too, makes their logs read-only and adds their lines to its `MANIFEST`.

The sessions of 0.2.0 and older lie directly in the log folder. `list` shows them with the
engagement `-`, and `verify` says `ok` for those that are sealed and unchanged.

tlogger never moves a session and never removes a `MANIFEST` line. If you move a sealed session by
hand, for example into another engagement folder, `verify` says `changed` for it, since no
`MANIFEST` line there names it. Move it back, or run `tlogger seal <id>`, which adds the missing
line to the `MANIFEST` of its new folder as long as `SHA256SUMS` still matches its `SEAL`.
`verify --all` says `moved` for its line in the old folder.

> **Note:** the sums show a later change only against a copy kept apart from the logs. Anyone who
> can write the log folder can also rewrite `SHA256SUMS`, `SEAL` and `MANIFEST` together. Note the
> sum that the terminal prints, or keep a copy of the engagement folder's `MANIFEST`, in the
> engagement's records.

## Keeping and removing logs

tlogger never removes a log that holds data by itself: there is no retention period, no timer
and nothing that runs as a shell starts. The plugin removes only the folder of a recording that
failed to start, while its logs are still empty. The contract of the engagement says how long
you keep the logs, and when and how you destroy them. Four commands help:

| Command | What it does |
|---|---|
| `tlogger archive ENGAGEMENT\|--none [--older-than DAYS]` | Packs the sessions of one folder, which must all be sealed and verify `ok`, into a checked `.tar.gz` in `<log folder>/.archive/`, and prints its SHA-256. It removes nothing |
| `tlogger archive --verify FILE` | Checks an archive without unpacking it, and prints `<session>  ok` or `changed` for each session in it |
| `tlogger prune ENGAGEMENT\|--none --archive FILE [--older-than DAYS] [--delete [--confirm NAME]]` | Shows which sessions of one folder it would remove, and removes nothing. With `--delete` and the folder's name, it removes them: all of them or none, and only those that FILE, a checked archive of that folder, holds with the same sums. `PRUNED` records each removal first |
| `tlogger discard SESSION [--confirm ID]` | Removes one session that is not sealed, `unsealed` or `unknown`, once it has shown it and you confirm its id, as [Discarding a session that is not sealed](#discarding-a-session-that-is-not-sealed) describes. `PRUNED` records it first |

`archive` and `prune` take one folder: `ENGAGEMENT`, an engagement folder of the log folder, or
`--none` for the sessions directly in the log folder, such as those of 0.2.0. They have no default
folder and never use the engagement in the config. `--older-than DAYS` takes only the sessions
that started more than DAYS times 24 hours ago, by the UTC time in the session id, never by file
times. Both refuse, and write nothing, while `logdir_mount` is set and its volume is not mounted
or does not hold the log folder, so that no copy lands on the disk beneath.

### Archiving

End every terminal that records into the folder first, with `exit` or Ctrl+D, or run
`tlogger stop` there. A closed window leaves its session unsealed, and a session still recorded is
`recording`; archive refuses both. So run `tlogger archive` in a terminal that does not record
into the folder.

```bash
tlogger archive acme
```

It names the number of sessions and the archive it wrote, then ends with:

```text
tlogger: SHA-256 of the archive: 5e884898…; keep it apart from the logs
tlogger: the archive lies on the same volume as the logs; copy it to encrypted storage elsewhere
```

- The archive is `<name>-<UTC time>.tar.gz`, where `<name>` is the engagement, or for `--none`
  the last part of the log folder's path. Beside it, `<archive>.sha256` holds its sum, so that
  `sha256sum -c` works in `.archive`. Both are 0400. archive creates `.archive` with mode 0700
  when it is missing, and never replaces a file.
- It holds the folder's `MANIFEST` and, for each session, the files its `SHA256SUMS` lists,
  `SHA256SUMS` and `SEAL`. `transcript.txt`, which `tlogger render` can make again, and `.part`
  files stay out. The members are regular files only, with their modes and their times. Their
  owner is 0, with no user name, so that the archive does not name your account.
- archive reads the archive back through the check of `--verify` before it keeps it, and only
  then prints its SHA-256. Keep that sum apart from the logs, as you keep the seal's.
- It refuses, and writes nothing, when a session is not `ok`, naming each one with what to do:
  `tlogger seal --all` for `unsealed`, or `--older-than` to leave a session out.
- It also refuses a file to copy that is a symlink, not a regular file, another user's or has a
  second hard link; a log folder, engagement folder or session folder that its group or others may
  write in, sticky bit or not; and an `.archive` that is a symlink, not a folder, another user's
  or not 0700.
- With no session to take, it exits 3.

An archive is a cleartext copy of every password typed in its sessions. tlogger never encrypts,
uploads or deletes an archive, and cannot follow where a copy goes. `.archive` lies on the same
volume as the logs, so an archive there guards against mistakes, not against the loss of that
volume: copy it to other encrypted storage, or hand it over encrypted.

### Checking an archive

`tlogger archive --verify FILE` reads the archive as a stream, unpacks nothing and writes
nothing. It prints `<session>  ok` or `<session>  changed` for each session, exits 0 when every
one is `ok` and 1 otherwise, and names each fault on stderr. A FILE that is missing, not gzip or
cut short exits 1. `archive --verify` applies the rules of `tlogger verify` to each session, and
also checks:

- the `.sha256` file beside FILE. Without that file, it says so and prints the archive's SHA-256
  to compare with the one that archive printed;
- the names and types of the members, and that nothing follows the end of the archive;
- that the archived `MANIFEST` is the start of the `MANIFEST` of the folder whose name the archive
  holds: the engagement folder of that name, or the log folder itself for an archive made with
  `--none`.

It compares with such a folder when the folder has a tie to the archive: its `MANIFEST` names a
session of the archive, or its `PRUNED` records one:

- With a tie, an emptied or missing `MANIFEST` fails the check.
- A `MANIFEST` that cannot be read, and a `PRUNED` that cannot be read where the `MANIFEST` names
  no session of the archive, fail it with or without a tie.
- Otherwise a folder with no tie, as on another computer, is not compared. A copy checked there is
  checked by itself, and its SHA-256 is what shows that it is yours.
- A folder whose `MANIFEST` and `PRUNED` were both removed has no tie left, so the check cannot
  tell that they are gone; the SHA-256 you kept apart still shows that the archive is yours.

`ok` means that the archive is whole and agrees with itself. Its SHA-256, compared with the sum
you kept apart, shows that it is the archive you made.

### Restoring a session

Unpack an archive as yourself, never with `sudo`, into a new private folder outside the log
folder, then verify each session:

```bash
(umask 077 && mkdir restore && tar -xzf acme-20261120T090000Z.tar.gz -C restore)
tlogger verify restore/acme/20261112T100000Z-a1B2c3
```

- As root, tar would give the files owner 0, as the archive stores them, and tlogger refuses
  another user's files.
- Without `umask 077`, the unpacked folders get the modes of your usual umask.
- Never unpack into the log folder: the archived `MANIFEST` would replace the live one.
- To put a session back, move only its session folder into its old folder, on the computer that
  made the archive. Its `MANIFEST` line is still there, so it verifies `ok` again. In another
  folder of that name, the line is missing.

### Pruning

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

A last line, `stays:`, names what stays: the folder, its `MANIFEST` and `PRUNED`, every session
not listed, and `.archive`.

Each session is `remove`, `finish` for a prune cut short (see below), or `keep:` with the first
reason that holds. prune removes a session only when:

- it is sealed and verifies `ok`, checked when the plan is made and again just before it goes;
- FILE passes the whole check of `archive --verify`, holds this same folder by name, has a
  `MANIFEST` that is the start of this folder's `MANIFEST`, and holds the session with the same
  sum as its `SEAL` and its `MANIFEST` line;
- its folder holds nothing but the files its `SHA256SUMS` lists, `SHA256SUMS`, `SEAL` and
  `transcript.txt`: a `.part` file of `render` or `seal` keeps it, and any other entry makes it
  `changed`, which keeps it too;
- its folder and files are yours, with no symlink and one hard link each, its folder gives its
  group and others no write, and you may write in it and search it. prune never runs `chmod`, so
  a session folder of mode 0500 is kept when the plan is made.

It is all or nothing: when one session is kept, prune refuses the whole run and exits 1. Narrow
the selection with `--older-than`, or make a new archive. A dry run exits 0 when `--delete` would
go ahead, which a FILE that cannot be flushed may still stop, and 3 when there is no session to
take.

Add `--delete` to remove the sessions. prune prints the plan first, and on a terminal asks you to
type the folder's name: the engagement, or for `--none` the last part of the log folder's path.
`--confirm NAME` gives that answer without the question, and outside a terminal `--delete` needs
it, or prune exits 2. Any other name exits 1, and nothing changes.

Then prune looks at FILE again, as it is about to be the only copy. It flushes FILE and the file
system it lies on to the disk, asks the system to drop what the cache holds of FILE, and compares
its SHA-256 with the one it checked. When FILE changed or is gone, or cannot be flushed, prune
removes nothing. Where the file system cannot flush, copy FILE to another disk, and prune with
that copy. Before it removes a session, it compares the device, inode, size and times of FILE, and
stops when they changed.

prune does not take every FILE:

- none in memory (`tmpfs`), unless the logs lie there too, and none on an overlay, as the root of
  a live system is, unless the logs lie on the same one: a restart may empty it. prune looks only
  at the file system that FILE lies on, not below it, as at a container file, a loop device, zram
  or a FUSE folder in memory;
- none that lies in a session it would remove.

Then prune works on one session at a time, oldest first. It holds off HUP, INT, PIPE, QUIT and
TERM while it does, so that a pager on its output that you quit early stops nothing. For each
session, prune:

1. checks the session again;
2. appends its line to `PRUNED`, flushes it to the disk and prints it;
3. removes the files that `SHA256SUMS` lists, `transcript.txt`, `SHA256SUMS` and `SEAL` last, each
   by its own name with `unlink`;
4. removes the empty folder with `rmdir`.

It never uses `rm -r` or a glob, and follows no symlink. When it is done, it names the number of
sessions it removed and the `PRUNED` file that records them.

prune never removes a `MANIFEST`, `PRUNED`, an engagement folder, even an empty one, the log
folder, `.archive` or an archive, the rc backups or the quarantine.

### The record: PRUNED

`PRUNED` lies beside the `MANIFEST` of the folder, with mode 0600, and only grows. Each line holds
the time of the removal in UTC, the session, the SHA-256 of its `SHA256SUMS`, the archive's file
name, the archive's SHA-256 and the tlogger version, split by two spaces:

```text
<UTC time>  <session>  <sum of SHA256SUMS>  <archive file name>  <archive sum>  tlogger <version>
```

prune prints the same lines, so that you can copy them into the record of what you destroyed.
`PRUNED` holds no log content, but it names the folder and the sessions, so it stays on the
encrypted volume too.

The `MANIFEST` lines of pruned sessions stay, so a copy of the `MANIFEST` that you kept apart
still matches the live one byte for byte. Plain `sha256sum -c MANIFEST` reports a pruned session
as a missing file; use `sha256sum -c --ignore-missing MANIFEST`.

### verify --all after a prune

`tlogger verify --all` also reads the `MANIFEST` of the log folder and of each engagement folder.
For each session that a `MANIFEST` names and whose folder is gone, it prints `pruned`, `moved` or
`missing`, with the folder of that `MANIFEST` last, as
[Sealing and verifying](#sealing-and-verifying) describes. After a prune of `acme`, with a session
deleted by hand from the log folder, it may print:

```text
20261104T101500Z-a1B2c3  missing  ~/.local/state/tlogger/sessions
20261112T100000Z-a1B2c3  pruned  ~/.local/state/tlogger/sessions/acme
20261121T090000Z-d4E5f6  ok  ~/.local/state/tlogger/sessions/acme
```

`missing` makes it exit 1. For each `missing` session, stderr says that its folder is gone and
that `PRUNED` does not record it, and names the line to append to `PRUNED` if you removed it on
purpose, such as:

```text
2026-11-28T10:00:00Z  20261104T101500Z-a1B2c3  <sum>  -  -  by hand
```

Append that line to record a session that you deleted by hand, and `verify --all` says `pruned`
for it.

### A prune cut short

A power loss, or a removal that fails, as on an immutable file, can stop prune inside a session.
A failed removal makes prune exit 1 and name the file, and the sessions it had not reached stay.
Since the `PRUNED` line comes before the first removal and `SEAL` goes last, that session
verifies `changed`, unless its first file could not go (see below), and `verify --all` adds:

```text
tlogger: 20261112T100000Z-a1B2c3: a prune was cut short; run the same prune again
```

Run the same prune, with the same archive, once the cause is fixed. Its plan says `finish` for
that session, and it removes the rest, but only while every file left is a 0400 file of yours
that the archive holds with the same sum, or `transcript.txt`. The finish adds no second
`PRUNED` line: the one written first stays. A session left with no file at all also counts as
`changed`, with the same line. Once the folder is gone, `verify --all` says `pruned`.

When prune stops before the first file of a session goes, as when `PRUNED` cannot be flushed to
the disk, the session stays whole and verifies `ok`, with no line about a prune: a session put
back after a prune looks the same. The next prune removes it as any other and adds a new
`PRUNED` line, so `PRUNED` may hold more than one line for it.

prune refuses an archive whose file name holds a space or a control character, as it would split
the `PRUNED` line. archive never makes such a name: `archive --none` refuses a log folder whose
name holds one, and an engagement name holds none.

### What cannot be undone

- A session that `prune --delete` removed. tlogger keeps no other copy: only the archive brings
  it back.
- A session that `discard` removed. No archive holds it, so nothing brings it back.
- `PRUNED` and `MANIFEST` lines. Both only grow, and tlogger never removes either.
- An archive, once it exists: it is a cleartext copy of every password typed in its sessions,
  and tlogger cannot follow where it goes.

### Removing is not destroying

prune and discard remove files from a file system. That is not secure erasure:

- An SSD or NVMe drive remaps writes, and old blocks stay until it reuses them.
- Copy-on-write file systems, snapshots (btrfs, LVM, VM snapshots, Timeshift) and journals keep
  older copies.
- `shred` does not help in these cases, and tlogger never claims to delete securely.
- On a LUKS volume, removed data stays as ciphertext in free space, which anyone with the key or
  the unlocked volume can read.

Real destruction means destroying the key or the drive's contents: `cryptsetup luksErase` on a
volume used only for that engagement, together with every backup of its header, or the drive's
own crypto erase or secure erase. These need root, are your own act, and tlogger never runs them.

To destroy one engagement's data alone, give the engagement a LUKS volume of its own and mount it
as the log folder, with `logdir_mount`, for the length of the engagement. Never mount it as an
engagement folder: `logdir_mount` guards only the log folder, and a recording creates a missing
engagement folder on whatever lies beneath.

Never delete evidence from a file manager either: its trash keeps the files, in a `.Trash` folder
on the same volume or in your home folder's trash.

## Discarding a session that is not sealed

`archive` and `prune` take only sealed sessions. A session that verifies `unsealed` or `unknown`
stays until you seal it or remove it. An `unsealed` one, such as one whose window was closed, can
be sealed with `tlogger seal`, and then archived: keep it that way when it may be evidence. An
`unknown` one, without a readable `recorder` file, cannot be sealed. `tlogger discard` removes
either for good:

```bash
tlogger discard 20261112T100000Z-a1B2c3
```

SESSION is required: a session id or a path to a session folder, as for `seal` and `verify`.
discard never takes the newest session by default, and takes one session at a time.

A path to a session in the log folder or in a folder of it gets every check below that a session
named by its id gets. The folders are compared by device and inode, so a path through a symlink, a
second mount or a bind mount of the log folder counts too. For that, discard by path must know
where the log folder lies: it reads the config, and needs zsh and `HOME`, as the other commands
do. It refuses with exit 1 when the config has an error.

It refuses, exits 1 and changes nothing when:

- the session is sealed: its folder holds `SEAL`, `SHA256SUMS` or a temp file of either, or the
  `MANIFEST` beside it has a line for it, or, for a session in the log folder or a folder of it,
  the `MANIFEST` of the log folder or of any engagement folder does. `archive` and `prune`
  remove sealed sessions;
- one of its logs has mode 400, as seal leaves them, so it may be a sealed session whose seal is
  gone;
- its recorder still runs: it verifies `recording`, or a process writes it, recorder file or not.
  Any process, whatever its name, that holds the session's `output.raw`, `timing` or `input.raw`
  open for writing counts. A `tlogger replay` or a `less` of the session only reads and does not
  count. A process named `script` whose command line names the session's `output.raw` counts as
  well;
- it has no recorder file, and its folder or a file in it changed in the last 10 minutes, since a
  terminal that writes no recorder file may still record into it. A change counts by the file's
  change time too, which `touch` cannot set back;
- its folder, named by a path, has a space or a control character in its name, which a `PRUNED`
  line cannot hold;
- its folder holds anything but the files of a session: `output.raw`, `timing`, `input.raw`,
  `commands.tsv`, `recorder`, `started`, `exited`, `stop-requested`, `transcript.txt` and
  `transcript.txt.part`. Dot files count;
- a file in it is a symlink, not a regular file, another user's, or has a second hard link;
- its folder is a symlink or another user's, its group or others may write in it, sticky bit or
  not, or you may not read, write and search it. discard never runs `chmod`. When you follow its
  own advice, `chmod go-w` on the folder, that counts as a change, so for a session without a
  recorder file the next run waits 10 minutes;
- the folder that holds it is a symlink, not a folder or another user's, lets its group or
  others write in it, sticky bit or not, or you may not write in it; for a session in the log
  folder or a folder of it, the volume that `logdir_mount` names is not mounted;
- `PRUNED` beside it is a symlink, not a regular file, another user's or has a second hard link,
  or the `MANIFEST` beside it cannot be read, or, for a session in the log folder or a folder of
  it, that of the log folder or of any engagement folder.

Then it shows the session, with its start in UTC from its id, its recorded time and its number
of commands, as `tlogger list` shows them:

```text
session   20261112T100000Z-a1B2c3
folder    ~/.local/state/tlogger/sessions
state     unsealed
start     2026-11-12T10:00:00Z
length    00:01:00
commands  2
```

On a terminal it asks you to type the session's id. `--confirm ID` gives that answer without the
question, and outside a terminal discard needs it, or exits 2. Any other id exits 1 with
`tlogger: nothing changed`.

Then it holds off HUP, INT, PIPE, QUIT and TERM, goes into the session's folder and takes a lock
on it. `seal` takes the same lock for its whole run on a session, so the two never work on one
session at once:

- A seal that runs first makes discard find the session sealed. One that comes later waits until
  discard is done.
- When another command holds the lock for 10 seconds, discard exits 1 and removes nothing, and
  seal refuses that session with `another tlogger command works on session <id>; try again`.
- A lock that cannot be taken at all, as on some network file systems, is not waited for: seal and
  discard go on without it, as they do without `flock`.

discard checks the session again. When its folder is no longer the one it showed, as when it was
moved or replaced, it exits 1 with `its folder changed while discard checked it` and removes
nothing. Otherwise it appends a line to `PRUNED` in the folder that holds the session, with mode
0600 when it creates the file, flushes it to the disk and prints it:

```text
2026-11-28T10:00:00Z  20261112T100000Z-a1B2c3  -  -  -  discarded unsealed by tlogger X.Y.Z
```

The three dashes stand where prune writes the sum of `SHA256SUMS`, the archive's file name and
the archive's sum, so `verify --all` never counts this line as the prune of a sealed session of
that id. When the line cannot be written or flushed, discard exits 1 and removes nothing. Only
then does it remove each file by its own name with `unlink`, and the empty folder with `rmdir`.
Its last line names the session and `PRUNED`, and says that its data is gone from this folder
but not wiped from the disk.

discard removes the files a session may lack first, then `timing` and `output.raw`, and the
`recorder` file last. When a removal fails, as on an immutable file, discard exits 1 and names
the file. While `timing` and `output.raw` are still there, run it again once that is fixed: it
works as the first run did and writes another line. For a session without a recorder file, the
files the first run removed count as a change to its folder, so the next run waits until 10
minutes have passed. Once either is gone, the folder no longer counts as a session folder,
discard says so, and you remove what is left by hand.

discard never touches the `MANIFEST`, other sessions, the folder that holds the session but for
`PRUNED`, `.archive` or an archive. `verify --all` names a discarded session no more. It cannot
be undone, and removing is not wiping: the data stays on the disk, as
[Removing is not destroying](#removing-is-not-destroying) describes.

discard exits 0 when done, 1 for a refusal, a failure or a wrong id, 2 for a usage error or a
missing `--confirm` outside a terminal, and 3 without a log folder.

## Security

The logs hold everything typed and shown in a recorded terminal, passwords included.

- Keep the log folder on encrypted storage, such as a LUKS volume, with private permissions.
  `tlogger doctor` checks both, and `logdir_mount` keeps a recording from starting while that
  volume is not mounted.
- Record only systems and engagements you are authorized to test. Keep and destroy the logs
  under the engagement's rules, as [Keeping and removing logs](#keeping-and-removing-logs)
  describes.
- Treat what a target printed as hostile: view a session with `tlogger show` or
  `tlogger replay`, which filter it, and never with `scriptlive`, which runs the recorded input
  again.

[SECURITY.md](SECURITY.md) describes how to report a vulnerability, and what counts as one.

### What tlogger does not protect against

- **Root, or your own user.** Anyone who can write the log folder as you, or as root, can edit
  or delete the logs and seal them again with new sums. The sums show a change only against a
  copy kept apart from the logs.
- **The clock.** Every time in the logs, the seals and `PRUNED` comes from the local clock. There
  is no trusted timestamp.
- **An operator who does not want to be recorded.** Recording is not enforced: `tlogger stop`,
  `TLOGGER_DISABLE=1`, the `disable` file and manual mode all exist on purpose. tlogger records
  your own work as evidence; it is no tool for watching someone else.
- **Other shells and users.** Only the zsh terminals of the user who installed tlogger are
  recorded: not bash, not a graphical program and not another user. A terminal whose recording
  was paused or refused is not recorded either, but a pause holds for that shell alone: in auto
  mode, every other terminal goes on recording, and a new one records itself, passwords included.
  A shell in a tmux or screen pane, or over ssh back to this machine, inside another recorded
  terminal is in that terminal's recording, paused or not. Manual mode, `TLOGGER_MODE=manual`,
  `TLOGGER_DISABLE=1` and the `disable` file keep new terminals from recording themselves.
- **Its own environment.** tlogger trusts the environment it runs in: `PATH`, the config, and
  the variables that exist for the tests, such as `TLOGGER_PYTHON`, `TLOGGER_PROC`, `TLOGGER_NOW`,
  `TLOGGER_LOCK_WAIT` and `TLOGGER_TEST_TTIN_AFTER_WAKE`. Whoever can set them in your shell can
  change what tlogger runs and reads.
- **Forged stamps.** A stamp line in a transcript comes from the recorded output, which any
  program in the terminal could imitate; `commands.tsv` is the record of when each command
  started.
- **Target output.** What a target printed is hostile. `show` and `replay` filter it; a `cat` of
  `output.raw` to a terminal does not.

### Authorized use

- Record only under the rules of engagement and with the client's consent.
- Never record other people's terminals, and never install tlogger on a host that others use.
- The logs hold personal data of third parties, such as names, mail and passwords seen on the
  targets, so data-protection law, such as the GDPR, may apply to how you keep and destroy them.
- tlogger comes "as is", under the MIT licence: there is no promise that its logs are accepted as
  evidence anywhere.

### Where copies exist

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

## Development

Turn on the git hooks once after cloning:

```text
git config core.hooksPath .githooks
```

They refuse commits on `main` or `master` and pushes to them. They also refuse private data in
what a commit or push brings in: denylist terms and the patterns of the rule packs in
`.githooks/rules/`. [CONTRIBUTING.md][contributing], Guard rails, describes them and the
workflow.

Run the tests from the repository root with [bats-core](https://github.com/bats-core/bats-core)
1.13.0 or newer, which the standard's test library needs:

```bash
bats tests/
```

Tests that need what a machine lacks skip there, and the tests tagged `root` skip unless run as
root. CI runs the whole suite on Kali Linux in a container, with ShellCheck 0.11.0, and fails when
any test is skipped. [CONTRIBUTING.md][contributing] tells what the tests need and how to run the
suite as CI does.

## Licence

MIT, see [LICENSE](LICENSE).

[contributing]: https://github.com/Ochsyp/terminal-logger/blob/main/CONTRIBUTING.md
