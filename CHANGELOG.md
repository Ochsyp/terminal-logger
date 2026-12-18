# Changelog

All notable changes to this project are listed here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).
Each version is the GitHub release `vX.Y.Z`.

## [Unreleased]

### Changed

- The documents are easier to read. The README holds what a user needs, and the details are in
  `docs/`, in pages that ship in the release. Install blocks stop at their first failure.
- The install steps check a release's commit before anything from it runs. They install in manual
  mode and switch to auto only after `tlogger doctor` has checked the log folder.
- Repository standard 2.2.1: the copies and blocks of that release. Since 1.5.0 its Dependabot
  block asks for no cooldown; this repository's one entry had none.
- Repository standard 2.2.2: the copies and blocks of that release. The README has a short
  layout, one line per folder.
- The scripts and tests pass ShellCheck 0.12.0 as well as 0.11.0. Nothing changes for a user.
- README, CONTRIBUTING and SECURITY repeat each other less. CONTRIBUTING points to the README and
  `docs/` for how a user installs and trusts a release. What tlogger does not protect against is
  now in SECURITY.md.
- The guide links to the README for the commands that download, check and install a release, and
  the user pages say most things in one place. The README says which commands need
  `timeout`, and CONTRIBUTING has a Test data section, as the pull request template expects.
- The documents say less twice: about 60 repeated passages now link to the one place that holds
  them. docs/settings.md says what tlogger does with a config it cannot trust.
- `VERSION` is `1.0.2-dev` after the release of 1.0.1, so an install from a checkout of `main`
  names a development version again.

### Fixed

- archive and prune name the `--older-than DAYS` that leaves out an `unknown` or `changed`
  session, and every later one. For the oldest session they say that none fits, instead of
  advising "a narrower --older-than".
- `tlogger show` writes no transcript into an `unknown` session's folder. It pages the transcript
  from memory, so discard does not see a change there.
- `ci/test`, run outside CI, writes its TAP files into a new private folder, not into a fixed
  `kali-suite` folder in a shared temp folder. docs/development.md says it needs x86_64.

## [1.0.1] - 2026-11-30

Fixes from a check of the whole of 1.0.0: `seal` and `verify`, `archive` and `prune`, `doctor`, the
transcript, `install`, and statements in the documents that were wrong.

**To know when upgrading:** 1.0.1 refuses in some cases where 1.0.0 went ahead.

- A recording refuses a faulty config, as the first entry below says. The red notice names the file,
  and the line if there is one. A correct config records as before.
- A recording, `archive`, `prune` and `discard` refuse a volume of `logdir_mount` that a later mount
  hides. With `logdir_mount` set, a log folder with `.` or `..` in its path, or one that a symlink
  leads off the volume, is refused too.
- `prune --delete` refuses an archive in memory while the logs are not there, one that changed or is
  gone since it was checked, one that cannot be flushed to its disk, and one in a session it would
  remove.
- `install` refuses when it cannot take the write permission of group and others from the folders
  of the code.
- `verify` and `list` call a session without `SEAL` `changed` while its `MANIFEST` line is there,
  and `seal` refuses it unless its logs still match that line. `verify` exits 1 for a `MANIFEST`
  that cannot be read, and `seal` then refuses a session that may have been sealed.
- A terminal that is open during the upgrade keeps 1.0.0 until you close it.

### Changed

- A recording refuses a faulty config, where it only warned. These are faulty:
  - a config that is a symlink, not a regular file, another user's or unreadable, or in a folder
    that you cannot search;
  - a line that is not `key=value` and names `logdir`, `logdir_mount` or `engagement` in any case,
    such as `logdir_mount = /srv/work`;
  - a second line of one of these three keys with another value.

  The red notice names the file, and the line if there is one. Write the line as `key=value`, with
  no space before the key or the `=`, and keep one line per key. Make the config a regular file of
  yours in a folder that you can search. A correct config records as before.
- With `logdir_mount` set, a log folder with `.` or `..` in its path, or one that a symlink leads
  off the volume, is refused.
- In auto mode, a terminal whose recording ended but could not be sealed stays open and is not
  recorded, so that the reason can be read. It used to close.
- README, the other documents and the comments are written plainer, and what was wrong in them is
  corrected. No code or message changes with that. CONTRIBUTING.md leaves what each test file does
  to the comment at its top.
- Repeated or unused code in `bin/tlogger`, `rcblock.awk` and `tlogger_view.py` is gone, with no
  change in what they do.

### Fixed

**Recording and the log folder**

- A recording, `archive`, `prune` and `discard` refuse a volume of `logdir_mount` that a later mount
  hides. They used to look only for its row in the list of mounts.
- The warning about a config line that makes a recording refuse says so. It used to call the line
  ignored.
- A command that reads the config's log folder says so when `TLOGGER_LOGDIR` names another.
- Under a Turkish locale, the `TLOGGER_` presets count.
- A job that `.zshenv` leaves running no longer holds up nearly every `tlogger` command.
- A home folder reached through a symlink is shown as `~` in the messages outside the plugin.

**Transcript, show and replay**

- The transcript keeps text that it lost:
  - text printed below or above a scroll region. The cursor jumped into the region, and later text
    overwrote other lines;
  - the end of an unfinished line when the terminal gets narrower. So a progress line may leave its
    state before each time the terminal gets narrower.
- A wrapped line of the transcript keeps its own width through resizes, so that no spaces come into
  it.
- In the transcript, text that follows a cursor movement up or down, or a line feed, behind a full
  row lands where the terminal has it.
- The transcript no longer joins two lines of which one had moved, as after insert line, delete
  line or a scroll of part of the screen.
- `tlogger show` shows a session in a folder that you cannot write in, as on a disk mounted
  read-only.
- A command that takes the newest session says so when it is still being recorded.
- `tlogger replay` passes `CSI J` only with the parameters 0, 1 and 2. A target can no longer clear
  the scrollback with a 3 among other parameters, as QTerminal would take it.
- A signal as a replay ends no longer leaves the terminal as the replay had it.

**Seal, verify and list**

- A sealed session whose `SEAL` is gone is `changed` for `verify` and `list` while its `MANIFEST`
  line is there, and no longer `unsealed` or `ended`. `seal` refuses such a session before it
  changes any file of it, unless its logs still match that line; then it gets its `SEAL` again.
- Beside a `MANIFEST` that cannot be read, `seal` refuses a session that may have been sealed. It
  never takes a `MANIFEST` that awk cannot read for one without a line.
- `seal` refuses a session that gets a file while it works.
- `seal` flushes the logs and `SEAL` to the disk before `SEAL` gets its name, so that a power cut
  leaves no empty `SEAL`.
- `seal` and `verify` no longer take a file name with a line end or a space for names of a session.
  They refuse or name a folder that cannot be listed, and print file names without their control
  characters. A path whose last part holds a control character names no session.
- `verify --all` names a session whose folder became a symlink or a file, as `missing` or `moved`.
  It also names a `MANIFEST` that cannot be read, which makes `verify` exit 1. It no longer stops at
  a `SHA256SUMS` or `SEAL` that cannot be read, and exits 1 when its sort fails.
- `list` no longer says `sealed` when nothing could be read.

**Archive and prune**

- `tlogger prune --delete` looks at the archive again before anything goes. It flushes the archive
  to its disk and compares its sum, and it stops before a session when the archive changed or is
  gone. It used to trust the check it made before the question.
- `prune --delete` refuses an archive in memory, as on `tmpfs` or the overlay of a live system,
  while the logs are not there. It also refuses an archive that lies in a session it would remove.
- `tlogger archive` takes any number of sessions, where about 2,700 were too many for one command.
- `archive` stopped by HUP, INT, QUIT or TERM leaves no archive without its `.sha256` file. For a
  session still recorded, it says to end the terminals with `exit` or Ctrl+D.
- `archive --verify` refuses a sparse member at once. Archives and log folders may have names that
  are not UTF-8.

**Doctor**

- `tlogger doctor` no longer says ok where it does not know. It reads the last entry of an fstab
  without a final newline, and follows every device of a btrfs file system. It takes the mount that
  the kernel reaches, not one that a later mount hides, and calls an NVMe drive with native
  multipath a disk.
- It warns of a log folder that cannot be written in, that lies on a read-only volume, that the
  first recording cannot create, or whose path holds `.` or `..` while `logdir_mount` is set.
- It says when the volume of `logdir_mount` is hidden, and no longer that the first recording
  creates a folder on it.

**Install, upgrade and release**

- `tlogger install` no longer takes `script` as a variable name or a word, as in
  `for script in …`, for another recorder, and finds one run as `/bin/script`.
- `install` takes the write permission of group and others from the folders of the code. A signal
  while it replaces a release leaves no folder behind.
- `tlogger install --quarantine` removes only the file that it copied. It renames the file into a
  private folder beside it first, so that a file that lands at the old path meanwhile stays. It
  used to delete what lay there. A failure before the removal, or a signal, puts the file back, and
  a message names the place when that cannot be done.
- A second HUP, INT or TERM that comes as the first one ends a command no longer skips its cleanup.
- A terminal whose release is gone, as after two upgrades, seals its session with the current one.
- `install` says that open terminals keep the release before, and its `open:` line is true for
  terminals more than one release back. `uninstall` says that a terminal still recorded cannot seal
  after it.
- `ci/release-check` refuses an archive with any file or folder that the release contract does not
  list, also in `bin/`, `lib/` and `libexec/`, and a listed file that is no regular file.

**README, the guide and the help, corrected**

- The quarantine folder of `install --quarantine` follows `XDG_STATE_HOME`.
- A pause holds for one shell. A terminal opened meanwhile in auto mode records itself, passwords
  included. A tmux pane inside a recorded terminal is recorded there even when the pane is paused.
- `tlogger discard` removes a session that is not sealed. An `unsealed` one can be sealed with
  `tlogger seal`, and an `unknown` one cannot. The notes of 1.0.0 called both a session that cannot
  be sealed.
- A recording also creates a missing log folder on the mounted volume of `logdir_mount`, which the
  notes of 1.0.0 left out.
- Closing a window leaves its session unsealed.
- `TLOGGER_LOGDIR` counts for recording, not for the session commands.
- In a recorded terminal, the newest session is often the one being recorded.
- The rest is smaller: what `exit` prints in auto mode, the hidden stamp, `tlogger stop` in a
  subshell, the rules of the config and which commands refuse a faulty one, the example of `prune`,
  the checks of `archive --verify` and `discard`, and the links to `CONTRIBUTING.md`.

## [1.0.0] - 2026-11-29

The first stable release: engagements and `tlogger doctor`, archiving and removing sessions with a
record, and a `verify --all` that names the folder of every line.

**To know when upgrading:** each line of `tlogger verify --all` now ends in the folder,
`<id>  <verdict>  <folder>`. A script of your own that reads those lines must read three fields,
and not two. `tlogger verify SESSION` still prints two. A sealed session whose folder was removed
by hand now shows as `missing`, and makes `verify --all` exit 1.

From 1.0.0 on, a change that breaks the commands and their options, the config, the exit codes, the
files and modes of a session, the lines of `MANIFEST` and `PRUNED`, the output of `verify`, or the
contents of the release archive needs 2.0.0.

### Added

**Where the logs lie and how they are kept**

- `tlogger doctor` checks that the logs are on encrypted, private storage and that its volume is
  mounted. It only reads, and exits 1 on any warning or unknown.
- `tlogger engagement NAME` keeps each engagement's sessions in their own folder of the log folder,
  with their own `MANIFEST`, and `tlogger engagement --none` clears it. The new config keys are
  `engagement` and `logdir_mount`, the mount point of the volume that holds the logs. `list` has an
  engagement column, and `seal --all`, `verify --all`, session ids and the newest session cover the
  engagement folders too. Sessions recorded before stay where they are and keep verifying `ok`.

**Archiving and removing sessions**

- `tlogger archive ENGAGEMENT|--none` packs the sealed sessions of one folder that verify `ok` into
  a checked `.tar.gz` in the log folder's `.archive`, with a `.sha256` file beside it. `tlogger
  archive --verify FILE` checks one without unpacking it.
- `tlogger prune` removes only sessions that such an archive of that folder holds. It shows its
  plan, removes nothing without `--delete` and the folder's name, removes all the selected sessions
  or none, and writes a line into the folder's `PRUNED` before it removes a session.
- `tlogger discard SESSION` removes one session that cannot be sealed, unsealed or without a
  recorder file, after showing it and asking for its id, or with `--confirm ID`. It records the
  session in `PRUNED` first, and never touches a sealed session or one still being recorded.
  `seal` and `discard` lock the session folder, so they never work on one session at once.
- `verify --all` also reads each `MANIFEST`. A session whose folder is gone shows as `pruned`,
  `moved` or `missing`, and `verify` counts unsealed sessions apart from those without a recorder
  file, which `seal` cannot seal.
- Documentation: what tlogger does not protect against, authorized use, where copies of the logs
  exist, keeping and removing logs, the supported versions and scope in `SECURITY.md`, a section
  for outside contributors, the release audit, and a bug form for synthetic data only.

### Changed

- `tlogger verify --all` ends each line in the folder, as above. It names the log folder or the
  engagement folder that holds the session, or whose `MANIFEST` names a gone one, shown with `~`
  for the home folder. Only the log folder's path may hold spaces, so a reader splits each line at
  the first two two-space gaps.
- `list`, `seal`, `verify`, `render`, `show` and `replay` refuse a log folder or engagement folder
  that is a symlink, another user's, or writable by its group or by others without the sticky bit,
  as a recording does; so does the folder that holds a session named by its path, which may also be
  root's. They do not need write permission, so a folder closed to mode 0500 still lists and
  verifies.
- A recording no longer creates a missing log folder other than the default. It refuses to record
  while the volume that `logdir_mount` names is not mounted, or while the engagement in the config
  is not a valid name; the terminal stays usable.
- A folder in the log folder named `MANIFEST` or `PRUNED` that holds sessions is refused, with a
  request to rename it: both names are reserved, and neither is a valid engagement name.
- Releases are not sealed from this one on. They rely on GitHub's immutable releases, `SHA256SUMS`
  and the build attestation, so installing one needs no key and no login; see the README. v0.2.0
  keeps its seal, the tag `seal/v0.2.0`.

### Fixed

- A replay suspended with Ctrl+Z and sent to the background with `bg` could stop again right after
  `fg`, so that a second `fg` was needed. It now goes on after one `fg`. A replay started with
  SIGTTOU ignored or blocked now ignores Ctrl+Z, as one with SIGTSTP ignored does.
- `kill %1`, or `kill -HUP %1`, on a replay suspended with Ctrl+Z left the job stopped until `fg`.
  It now ends the replay at once, without touching the terminal, which the shell owns.

## [0.2.0] - 2026-11-26

Sealed sessions, the older logger's prompt, and the first sealed release.

### Added

- Sealed sessions. A recording that ends with `exit`, Ctrl+D or `tlogger stop` is sealed at once:
  `SHA256SUMS` lists the SHA-256 of each log, the logs become read-only, `SEAL` names the version,
  the time and the sum of `SHA256SUMS`, and `MANIFEST` in the log folder gets the session's line.
  The terminal prints the sum; keep it, or a copy of `MANIFEST`, apart from the logs.
- `tlogger seal [SESSION | --all]` seals by hand, for example a recording that ended
  unexpectedly; it never seals a session that is still recorded. After the upgrade,
  `tlogger seal --all` seals the sessions recorded with 0.1.0.
- `tlogger verify [SESSION | --all]` says for each session ok, changed, unsealed or recording,
  and names each change. `tlogger list` shows every session with its state, start, duration,
  number of commands and transcript.
- `stamp=hidden`, the new default: each command's start time goes into the recording without
  showing on the screen, and `tlogger render` turns it into the stamp line of the transcript.
  QTerminal, tmux and GNU screen show nothing of it.
- `prompt_time=iso|readable` chooses how the prompt shows the time.

### Changed

- The prompt shows what the older logger's prompt showed: the UTC time as
  `2026-11-26 13:20:52 UTC` in yellow, the VPN list in magenta, or `no vpn`, and the state, `REC`
  green, `NOREC` red and `EXT` cyan, each in brackets of its own. `NO_COLOR` turns the colours
  off. The notice that a recording has started is green.
- No stamp line shows after each command any more. A config that names `stamp` keeps its value:
  a `stamp=off` line, as 0.1.0 needed to hide the line, keeps every stamp out of the recording;
  change it to `stamp=hidden`, or remove it.
- A recording that ends unexpectedly says that it is not sealed, and how to seal it.
- Releases are sealed from this one on: after publishing, the maintainer signs each release with
  an offline SSH key, as the tag `seal/vX.Y.Z`. The README's install steps check the seal before
  anything is unpacked, and download and check a release without a GitHub login.

## [0.1.0] - 2026-11-26

The first release: a recorder for zsh terminals on Kali Linux, keystrokes included, as evidence
for penetration tests.

### Added

- `tlogger start` records a zsh terminal with util-linux `script`: keystrokes, passwords at
  hidden prompts included, screen output and timing, in a session folder of its own (0700, files
  0600) with UTC timestamps. `tlogger stop` pauses, and `tlogger start` resumes in a new session.
- Auto mode: with `mode=auto`, every new interactive zsh terminal records itself as its shell
  starts. `zsh -c` commands, VS Code's environment probe, shells without a terminal and terminals
  that are recorded already do not. `record_ssh` and `record_tmux` decide for SSH logins and tmux
  panes, and `tlogger mode auto|manual` switches the mode.
- Refusals that leave the shell working, with a red notice: the kill switches `TLOGGER_DISABLE=1`
  and the `disable` file, a missing or old `script`, a log folder that is unusable or that other
  users may write in, and too little free space.
- A command journal, `commands.tsv`, with each command's start time in UTC, folder, VPN addresses
  and exit status; a dim stamp before each command; and a `[<UTC> <VPN list> <state>]` segment in
  the prompt, with the state `REC`, `NOREC` or `EXT`. Kali's own prompt stays as it is.
- A config under `~/.config/tlogger`, read as data, with `TLOGGER_<KEY>` variables that win over
  it: `record_input`, `min_free_mb`, `prompt`, `stamp`, `stamp_vpn`, `vpn_ifaces`,
  `history_timestamps` and the mode keys.
- `tlogger render`, `show` and `replay`: a plain-text transcript derived from the logs, paged with
  `less` in secure mode, and a replay with `--speed` and `--maxdelay` through a filter that keeps
  only what draws the screen. None of them writes the evidence files.
- `tlogger install`, `uninstall`, `status`, `version` and `help`. `install` shows its plan and the
  change to the rc as a diff and asks first; `--dry-run` writes nothing. In auto mode it first
  records a test command, to prove that `script` works. `uninstall` keeps the logs.
- Installs from a release go to `~/.local/share/tlogger/releases/X.Y.Z`, with `current` pointing
  at it, and keep the release before it. `install` refuses an older release over a newer one, and
  an unpacked release whose manifest names another version.
- Moving from an older logger: `install --remove-block START END` takes its block out of the rc
  in the same checked write, keeps its bytes in a private quarantine, and prints how to undo it.
  `--block-sha256` holds a real run to the block the dry run showed.
- `docs/guide.md`, an engagement from start to end.
- Each release is a tar archive with `SHA256SUMS` and a GitHub build attestation.

[Unreleased]: https://github.com/Ochsyp/terminal-logger/compare/v1.0.1...HEAD
[1.0.1]: https://github.com/Ochsyp/terminal-logger/compare/v1.0.0...v1.0.1
[1.0.0]: https://github.com/Ochsyp/terminal-logger/compare/v0.2.0...v1.0.0
[0.2.0]: https://github.com/Ochsyp/terminal-logger/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/Ochsyp/terminal-logger/releases/tag/v0.1.0
