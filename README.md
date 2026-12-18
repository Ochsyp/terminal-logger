# terminal-logger

`tlogger` records zsh terminal sessions on Kali Linux, keystrokes included, as evidence for
penetration tests. It is for testers who must show later what they did during an authorized
engagement.

It records every new terminal with util-linux `script`, keystrokes and screen output with their
timing. It works from outside the shell, so it also captures:

- passwords typed at hidden prompts;
- reverse shells, unstable shells, nested shells and subshells.

Beside the recording it:

- keeps a journal of the commands, with the start of each in UTC;
- shows `REC`, `NOREC` or `EXT` in Kali's prompt, with the UTC time and the VPN address;
- seals each session with SHA-256 sums when its recording ends normally; the sums prove a later
  change only if you [keep a copy of them away from the logs](docs/sealing.md#keep-a-copy-of-the-sums);
- replays a session through a filter that drops the escape sequences a target could abuse;
- renders a session as a plain-text transcript, offline, with no tmux anywhere;
- packs an engagement into a checked archive, and removes sessions only when you ask and confirm.

The [releases](https://github.com/Ochsyp/terminal-logger/releases) name the current version, and
[CHANGELOG.md](CHANGELOG.md) lists what each one changed.

## What you need

| Need | Why |
|---|---|
| Kali Linux, with zsh as your shell | tlogger records zsh terminals only |
| Your own machine, not a host that others use | the logs are yours, and so is the machine they lie on |
| util-linux `script` 2.35 or newer, at `/usr/bin/script` | it records; Kali installs it |
| `python3` | for `tlogger render`, `show`, `replay`, `archive` and `prune`; Kali installs it |
| `scriptreplay` | for `tlogger replay` only; Kali installs it |
| `python3-pyte` (`sudo apt install python3-pyte`) | for `tlogger render` and `tlogger show` only |
| `timeout`, from coreutils | for the `tlogger` commands that find the log folder, such as `install`, `doctor`, `list` and `show`; Kali installs it |
| Encrypted storage for the logs, such as a LUKS volume | the warning below says why |

> **Warning:** the logs hold secrets in cleartext: every password typed in a recorded terminal,
> and every key, token or hash it showed. Keep them on encrypted storage that only you can read.
> [Where the logs go](docs/settings.md#where-the-logs-go) says how, and `tlogger doctor` checks it.

## Install

Install as the user whose terminals are to be recorded, not as root.

> **Warning:** install changes your zsh startup file, `${ZDOTDIR-$HOME}/.zshrc` (usually
> `~/.zshrc`). It adds a block of four lines at the top, or updates an existing block where it
> stands. The block makes every new terminal load tlogger.

### Install from a release

Each [release](https://github.com/Ochsyp/terminal-logger/releases) has two assets: the archive
`terminal-logger-X.Y.Z.tar.gz` and `SHA256SUMS`. The repository is public, so no account, login or
key is needed. Install only a release that the releases page does not mark as a pre-release: that
mark is how the maintainer holds back a bad one.

In an empty folder, run this block with the version in place of `X.Y.Z`. It downloads the release
and checks it, and unpacks nothing:

```bash
curl -fLO https://github.com/Ochsyp/terminal-logger/releases/download/vX.Y.Z/terminal-logger-X.Y.Z.tar.gz &&
curl -fLO https://github.com/Ochsyp/terminal-logger/releases/download/vX.Y.Z/SHA256SUMS &&
sha256sum -c SHA256SUMS &&
tar -xzOf terminal-logger-X.Y.Z.tar.gz terminal-logger-X.Y.Z/terminal-logger-release.json | grep '"commit"'
```

- `sha256sum -c` must print `terminal-logger-X.Y.Z.tar.gz: OK`; if it does not, unpack nothing.
- The last line prints the commit that the archive was built from. The releases page shows the
  first 7 characters of a commit next to the tag `vX.Y.Z`. They must equal the first 7 of the
  printed one. Clicking them shows the whole commit.
- Go on only if the two match. If they differ, do not install, and report it as
  [SECURITY.md](SECURITY.md#reporting-a-vulnerability) says.

If you are signed in to the GitHub CLI, you can add one more check. Put this line, with `&&` at
its end, after the `sha256sum -c SHA256SUMS` line of the block above:

```bash
gh attestation verify terminal-logger-X.Y.Z.tar.gz --repo Ochsyp/terminal-logger
```

When the checks pass, unpack and install from the same folder. The first line checks the archive
again, so the block stops if it does not match:

```bash
sha256sum -c --quiet SHA256SUMS &&
tar -xzf terminal-logger-X.Y.Z.tar.gz &&
cd terminal-logger-X.Y.Z &&
./bin/tlogger install --mode manual
```

On an upgrade, delete `--mode manual` from the last line: install then keeps the config's mode,
and with `--mode manual` it would switch auto recording off.

Install shows the change to `.zshrc` as a diff and asks before it writes; `--dry-run` writes nothing.
Outside a terminal, pass both `--mode` and `--yes`.

- Install in manual mode, so that nothing records before the log folder is checked;
  [Use it](#use-it) switches to auto. [Modes](docs/settings.md#modes) says what each mode records.
- On an upgrade, terminals already open keep the release they loaded until they end. End them
  with `exit`, Ctrl+D or `tlogger stop`, not by closing the window, so that each session is sealed;
  then open new ones. [Where a release goes](docs/install.md#where-a-release-goes) says more.

You can trust a release without a key:

- GitHub's releases here are immutable: once a release is published, neither its tag nor its
  assets can change.
- `SHA256SUMS` proves that the download is those assets.
- GitHub keeps an attestation of each archive. It proves that this repository's `release`
  workflow built the archive from `main` on GitHub's own runners. `gh attestation verify` checks
  it, and needs a login for that, even for a public repository.

Release 0.2.0 also carries a seal, the tag `seal/v0.2.0` signed with the maintainer's offline key.
Later releases have none.

The unpacked folder can go after the install. [Installing and removing tlogger](docs/install.md)
says where the files go, what an upgrade does to open terminals, and how to move from an older
logger.

### Install from a checkout

For development, install from a checkout of this repository in the same way:

```bash
bin/tlogger install --mode manual
```

[Install from a checkout](docs/install.md#install-from-a-checkout) says which version a checkout
installs under.

## Use it

Check the log folder before anything records:

1. Open a new terminal after the install. In manual mode it does not record yet.
2. Run `tlogger doctor`. It checks that the log folder lies on mounted, encrypted, private storage,
   and changes nothing. Its first line names the log folder, by default
   `~/.local/state/tlogger/sessions`. It ends with `No warnings. Nothing was changed.` when every
   check is `ok`.
3. If a check says `warn` or `unknown`, stay in manual mode and follow the guide. You have
   installed already; start at [Guard the volume](docs/guide.md#guard-the-volume). It says how to
   put the logs on an encrypted volume of their own, and what to write into the config,
   `~/.config/tlogger/config`. It also says what to do when doctor cannot see your encryption.

   > **Warning:** Do not run `tlogger mode auto` while a check says `warn` or `unknown`, and do not
   > run `tlogger start` either: it records into the same folder. Every new terminal would then
   > record passwords onto storage that may not be encrypted.
4. When every check is `ok`, or you checked the encryption by hand as the guide says, run
   `tlogger mode auto`. It first runs a [smoke test](docs/install.md#the-smoke-test) of `script`.
   When the test fails, with exit 1, the mode stays manual: fix `script`, or keep manual mode.
5. Set the engagement with `tlogger engagement NAME` before you open the job's first terminal, as
   [Engagements](docs/recording.md#engagements) says.

From then on every new terminal records itself and says so:

```text
tlogger: recording session 20261104T101500Z-a1B2c3; everything typed and shown is saved, passwords included; tlogger stop pauses
tlogger: REC 20261104T101500Z-a1B2c3
```

Check that it works:

1. The prompt shows `[REC]` in green.
2. `tlogger status` names the state, the session, the mode, the log folder and the engagement.

A session goes through these stages:

```mermaid
flowchart LR
  A[Terminal opens] -->|auto mode, or tlogger start in manual mode| B[Recording]
  B -->|exit, Ctrl+D or tlogger stop| C[Sealed]
  B -->|window closed or recorder killed| D[Ended, not sealed]
  D -->|tlogger seal| C
  B -->|seal fails| D
  C -->|tlogger archive| E[Archived]
  E -->|tlogger prune --delete| F[Removed, recorded in PRUNED]
  D -->|tlogger discard| G[Removed, recorded in PRUNED]
  U[No recorder file: unknown] -->|tlogger discard| G
```

1. A new terminal records itself in auto mode, or after `tlogger start` in manual mode.
2. `exit`, Ctrl+D or `tlogger stop` ends the recording and seals the session at once. When the
   seal fails, the terminal stays open, not recorded, and `tlogger seal` seals the session later.
3. A closed window, or a recorder that was killed, leaves the session ended but not sealed.
   `tlogger seal` seals it later. A session without a recorder file shows as `unknown` and can
   never be sealed; see
   [A session without a recorder file](docs/guide.md#a-session-without-a-recorder-file).
4. `tlogger archive` packs the sealed sessions of a folder into one checked archive.
5. `tlogger prune` removes the sessions that such an archive holds, once you confirm.
6. `tlogger discard` removes one session that is not sealed, or one shown as `unknown`, once you
   confirm. Nothing brings it back.

The commands:

| Command | What it does | Details |
|---|---|---|
| `tlogger start`, `tlogger stop` | record this terminal, or pause | [Recording](docs/recording.md) |
| `tlogger status` | this terminal's state, the mode, the log folder and the engagement | [Recording](docs/recording.md) |
| `tlogger mode [auto\|manual]` | print or set the mode | [Settings](docs/settings.md#modes) |
| `tlogger engagement [NAME\|--none]` | print, set or clear the engagement | [Engagements](docs/recording.md#engagements) |
| `tlogger doctor` | check the log folder and its volume; changes nothing | [Checking the log folder](docs/settings.md#checking-the-log-folder) |
| `tlogger list` | every session and its state | [Sealing and verifying](docs/sealing.md) |
| `tlogger render`, `show`, `replay` | a transcript, paged, or a replay at the recorded pace | [Viewing a session](docs/viewing.md) |
| `tlogger seal`, `tlogger verify` | seal ended sessions, and check sealed ones | [Sealing and verifying](docs/sealing.md) |
| `tlogger archive`, `tlogger prune` | pack an engagement, and remove what an archive holds | [Keeping and removing logs](docs/retention.md) |
| `tlogger discard` | remove one session that is not sealed | [Discarding](docs/discard.md) |
| `tlogger version`, `tlogger uninstall` | name the installed version, or remove tlogger | [Where a release goes](docs/install.md#where-a-release-goes), [Uninstall](docs/install.md#uninstall) |

[docs/guide.md](docs/guide.md) walks through one engagement from start to end.

## What can go wrong

| You see | What to do |
|---|---|
| `tlogger: NOT recording this terminal: <reason>`, in red | Fix the reason, such as an unmounted volume, then run `tlogger start` or open a new terminal. See [Refusals](docs/settings.md#kill-switches-and-refusals) |
| `NOREC` in the prompt | This terminal is not recorded. `tlogger start` records it again, in a new session |
| A session that `tlogger list` shows as `ended` | Its window was closed, or its recorder ended unexpectedly. Run `tlogger seal --all` |
| `install` refuses because a line of the rc runs `script` | Another recorder is set up there. See [Moving from an older logger](docs/install.md#moving-from-an-older-logger) |
| `tlogger doctor` warns about the volume or the encryption | Follow the line it prints. See [Checking the log folder](docs/settings.md#checking-the-log-folder) |
| `]7711;` or `tlogger-stamp` after each command | Your terminal shows the hidden stamp. Set `stamp=off`, as [Stamps](docs/recording.md#stamps) says |
| `verify` says `changed` for a session you moved | Move it back, or run `tlogger seal <id>`. See [Sealing and verifying](docs/sealing.md#moving-a-session) |

> **Warning:** never replay these logs with `scriptlive`: it runs the recorded input again, every
> command of the session, in a new shell. Do not `cat` `output.raw` to a terminal either, which
> sends the target's escape sequences to it unfiltered. Use `tlogger replay` or `tlogger show`.

## Repository layout

- `bin/`: the `tlogger` command.
- `lib/`: the zsh plugin that every new terminal loads, and its config parser.
- `libexec/`: helpers of `tlogger`: two awk scripts that find blocks in the zsh rc, and the Python
  part of render, show, replay, archive and prune.
- `docs/`: the user's pages, and two pages for contributors that a release leaves out.
- `tests/`: the bats suite.
- `ci/`: the scripts CI runs: the suite in a Kali container and the release check.
- `.github/`: the workflows, the issue forms and the repository standard's files.
- `.githooks/`: the standard's git hooks, which check each commit and push.

## Where the details are

| Page | What it covers |
|---|---|
| [docs/guide.md](docs/guide.md) | one engagement from start to end |
| [docs/install.md](docs/install.md) | what install changes, the files, upgrades, moving from an older logger, uninstall |
| [docs/recording.md](docs/recording.md) | auto mode, start and stop, what a session holds, engagements, the journal and the prompt |
| [docs/settings.md](docs/settings.md) | the config, the refusals, where the logs go, `tlogger doctor`, exit statuses |
| [docs/viewing.md](docs/viewing.md) | render, show, the transcript, replay and its filter |
| [docs/sealing.md](docs/sealing.md) | seal, verify and list |
| [docs/retention.md](docs/retention.md) | archive, prune, what cannot be undone, and where copies exist |
| [docs/discard.md](docs/discard.md) | removing a session that is not sealed |
| [SECURITY.md](SECURITY.md) | how to report a vulnerability, what counts as one, and what tlogger does not protect against |
| [CHANGELOG.md](CHANGELOG.md) | what each release changed |
| [CONTRIBUTING.md][contributing] | the workflow, the git hooks and when to turn them on, and the checks, and [how to run the tests][contributing-checks]. Not in a release |

The security-relevant behaviour is in [Where the logs go](docs/settings.md#where-the-logs-go),
[Kill switches and refusals](docs/settings.md#kill-switches-and-refusals),
[docs/retention.md](docs/retention.md),
[Replay and its filter](docs/viewing.md#replay-and-its-filter) and the [Scope](SECURITY.md#scope)
of SECURITY.md.

## Authorized use

- Record only systems and engagements you are authorized to test, under the rules of engagement
  and with the client's consent.
- Never record other people's terminals.
- The logs hold personal data of third parties, such as names, mail and passwords seen on the
  targets. Data-protection law, such as the GDPR, may apply to how you keep and destroy them.
- tlogger comes "as is", under the MIT licence: there is no promise that its logs are accepted as
  evidence anywhere.

## Licence

MIT, see [LICENSE](LICENSE).

[contributing]: https://github.com/Ochsyp/terminal-logger/blob/main/CONTRIBUTING.md
[contributing-checks]: https://github.com/Ochsyp/terminal-logger/blob/main/CONTRIBUTING.md#checks
