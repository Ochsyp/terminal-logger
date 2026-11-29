# Contributing

terminal-logger records zsh terminals as evidence of a penetration test. One maintainer runs it.

<!-- standard:begin workflow -->
## Workflow

Every change reaches `main` through a pull request that the maintainer reviews and merges. This
holds for the maintainer too.

1. Branch from an up-to-date `main`: `phase/<n>-<slug>` for a phase of the plan, or `fix/`,
   `feat/`, `docs/` or `chore/` plus a short slug.
2. Write commit messages and the pull request title as Conventional Commits (`feat:`, `fix:`,
   `docs:`, `chore:`, `ci:`, `test:`, `refactor:`).
3. Add a line under `## [Unreleased]` in `CHANGELOG.md`. Three kinds of pull request add none
   there: a release pull request (`chore/release-X.Y.Z`), which moves the lines into the new
   version; the fix of a draft release (`fix/release-X.Y.Z-<slug>`), whose line goes into that
   version's section; and a Dependabot pull request, whose updates the next release pull request
   sums up.
4. Run the checks in Checks below, and fix what they find.
5. Push the branch and open a pull request against `main`. Before every `gh pr create` and
   `gh pr edit`, run `.github/standard/bin/pr-text` on the title and the body: it refuses
   denylist terms and rule pack hits, and never prints them.
6. Start the next phase only after the pull request is merged.

One pull request holds one phase or one change.

Repository work happens only on a machine with the maintainer's git configuration, never in a
hosted environment such as a codespace or a cloud workspace. That configuration turns the hooks
on and loads the denylists for every clone of this repository's GitHub URL. A clone made from a
local path gets no hooks, so run `git config core.hooksPath .githooks` in it right after cloning.

An outside contributor's pull request is reviewed in the browser and through CI. Hooks run from
the checked-out tree with the maintainer's credentials, even during a fetch, so:
- never check out a fork's pull request branch in a clone with the hooks on;
- clone a fork only with `git clone <fork URL>` or `gh repo clone <fork> <folder> --no-upstream`,
  into a scratch folder, and never add a remote for this repository there.
<!-- standard:end workflow -->

<!-- standard:begin guard-rails -->
## Guard rails

GitHub's ruleset on `main` blocks direct pushes, force pushes and its deletion, and the merge
of a pull request whose `all-passed` or `scan` check failed.

The hooks in `.githooks/` guard every commit and push:
- `pre-commit` refuses a commit while `main` or `master` is checked out. It also refuses a changed
  copy of the standard, a staged file above `MAX_BLOB_KB`, and staged content, path names, author
  or committer that hold a denylist term or a rule pack hit. `pre-merge-commit` does the same for
  a merge.
- `commit-msg` refuses such a term or hit in the message.
- `pre-push` refuses a push to `main` or `master`, and a branch or tag name with a term or hit. It
  refuses every tag push except a `v*` tag under `RELEASE_KIND=legacy`; otherwise release tags
  come from publishing a release. It also refuses a term or hit in what the pushed commits bring
  in, which covers rebase, cherry-pick and `am` too.

The denylists hold names that must never be committed and never leave the maintainer's machine.
The rule packs in `.githooks/rules/` hold the patterns: private addresses, local host names, MAC
addresses, home paths and e-mail addresses, and disk and VM identifiers where the config enables
them. A refusal names the file, the line and the kind of finding, never the value.

The maintainer's git configuration turns the hooks on for every clone of this repository's GitHub
URL. Anywhere else, such as a clone made from a local path, turn them on once after cloning:
`git config core.hooksPath .githooks`. Never use `--no-verify`.
<!-- standard:end guard-rails -->

<!-- standard:begin standard -->
## The repository standard

Files listed in `.github/standard/MANIFEST` are copies of the repository standard. Never edit
them here: change repo-standard, release it, and sync with a `chore/standard-X.Y.Z` pull request.
CI fails when a copy differs or changes on another branch. An exemption, an accepted finding or a
dropped check comes in a `chore/privacy-*` pull request of its own.

When a private repository goes public, it does so in this order. A pull request sets
`VISIBILITY=public`, and `tools/sync` writes the public block texts into it. The maintainer
switches the repository to public on GitHub and turns on the security settings and the ruleset
those texts promise. A new commit on that branch reruns its checks; a rerun from the Actions page
keeps the old private flag. Then that pull request merges before anything else: until it does,
`main` says private while GitHub says public, and CI on `main` and `tools/status` fail.
<!-- standard:end standard -->

## Privacy

Test data is synthetic only. Never commit a real session log, `.zshrc`, VPN profile or
screenshot. Examples use the user `kali@kali`, the home `/home/kali` and addresses from the
documentation ranges `192.0.2.0/24`, `198.51.100.0/24` and `203.0.113.0/24`, such as `tun0`
`192.0.2.10` and `wg0` `198.51.100.7`.

## Outside contributions

Contributions from outside are welcome, through a fork and a pull request:

1. Open an issue first, with the bug form, so that the change fits the plan before you write it.
   Report a vulnerability privately instead, as `SECURITY.md` says.
2. Fork the repository, and branch from an up-to-date `main` with a name as Workflow gives them:
   `fix/`, `feat/`, `docs/` or `chore/` plus a short slug.
3. Write commit messages and the pull request title as Conventional Commits.
4. Add a line under `## [Unreleased]` in `CHANGELOG.md`.
5. Run the checks below; on a Linux machine with docker, `bash ci/test` runs them as CI does.
6. Use synthetic data only, as Privacy says: never a real log, rc, host name, address or account,
   not in the code, the tests, the commits or the pull request.
7. Your contribution comes under the MIT licence in `LICENSE`, as the rest of the project.

The maintainer reviews the pull request in the browser and through CI, as Workflow describes,
and merges it or says why not.

## Checks

Run the suite from the repository root, with bats 1.13.0 or newer, which the standard's
`.github/standard/tests/lib.bash` needs; `tests/helpers.bash` sources it first:

```bash
bats tests/
```

- The ShellCheck test uses `shellcheck` from PATH, which should be 0.11.0 as in CI, and is
  skipped when it is not installed.
- Tests that need a real zsh, zsh's `zsh/zpty` module, util-linux `script` or `scriptreplay` 2.35 or
  newer, a `python3` that runs, a POSIX `python3` that kill can signal or that imports `pyte`, the
  Linux `/proc`, symlinks, POSIX file modes, hard links, mawk, gawk, flock, mkfifo, less, tmux,
  screen, long output lines, `/dev/full` or `/etc/skel/.zshrc` call `need` from
  `tests/helpers.bash`. They skip on a machine without them, such as Git for Windows, and fail when
  `TLOGGER_CI=1` is set. `need python3` runs the first `python3` on PATH, so the stub that the
  Windows Store puts there, which only exits 9009, does not count. Where zsh is missing,
  `tests/stub-bin/zsh` answers the questions `bin/tlogger` asks zsh; the stub refuses to run under
  `TLOGGER_CI=1`. On Git for Windows, `MSYS=winsymlinks:sys bats tests/` lets the symlink tests run.
- `tests/config.bats` runs `lib/config.zsh` in `zsh -f`, checks every key, `prompt`,
  `prompt_time`, `stamp`, `stamp_vpn`, `vpn_ifaces` and `history_timestamps` included, and
  checks that it reads the same mode and logdir as the `read_config` of `bin/tlogger`.
  `tests/guard.bats` checks how the plugin sees its terminal over a fake process tree:
  `tests/helpers/fakeproc.zsh` writes made-up `stat` and `cmdline` files and a boot id into the
  folder that `TLOGGER_PROC` names. `TLOGGER_PROC`,
  default `/proc`, exists for the tests only, as do the config key `recorder` and
  `TLOGGER_RECORDER`, which name the `script` binary.
- `tests/autostart.bats` checks the autostart guard, `_tlogger_autostart_why`, in a real zsh
  without a terminal: each reason it gives, in the order of its contract, the presets and config
  keys it reads, and that it prints nothing. It runs the guard from a script file with
  `zsh -f -i FILE`, since `zsh -c` sets `ZSH_EXECUTION_STRING`, which is itself a reason.
- `tests/mode.bats` checks `tlogger mode` and the smoke test of the recorder in `tlogger mode` and
  `install`. `tests/stub-bin/tlogger-test-recorder` stands in for `script` there: it takes the
  options tlogger gives `script`, creates the empty logs and exits 0, or, with
  `TLOGGER_TEST_RECORDER_STATUS` set to 1-255, exits with that status and writes nothing.
  Wherever `install` or `tlogger mode` must pass the smoke test, `installer.bats` and `mode.bats`
  name the stub, in `TLOGGER_RECORDER` or in the config key `recorder`, so that those tests run
  without `script`. One `mode.bats` test runs the real `script`, and `tests/e2e-auto.bats`
  installs with it.
- `tests/e2e-manual.bats` records for real, without tmux. It installs tlogger from the work tree
  into the test's HOME and drives an interactive zsh in a pseudo-terminal through zsh's own
  `zsh/zpty` module, with the functions in `tests/helpers/pty.zsh`. The driver types lines, waits
  for output at most 20 seconds a time and runs under `timeout`, and it frames each command with
  marker commands that give its output and exit status. Every e2e file runs its drivers through
  `drive` in `tests/helpers.bash`; a file sets `DRIVE_PRELUDE` to a zsh file of its own driver
  helpers, as `tests/e2e-view-tty.bats` does with `tests/helpers/view-tty.zsh`, and a lint test
  keeps it that way. A wait that gives up, or that sees the
  shell in the terminal end first, fails the test with the end of the terminal output, control
  characters shown as `^X`; the whole transcript is the file `screen` in the test's temp folder,
  which `bats --no-tempdir-cleanup` keeps. The rc is `tests/fixtures/e2e-zshrc`, which turns the
  line editor off, and in one test the rc built from `/etc/skel/.zshrc`. These tests need Linux,
  zsh with the `zsh/zpty` and `zsh/zselect` modules, util-linux `script`, symlinks, POSIX modes
  and a non-root user.
- `tests/journal.bats` checks the command journal, the UTC stamps, the VPN list and the prompt
  segment in a real zsh without a terminal. `zsh -c` runs no hook by itself, so most tests call
  `_tlogger_preexec` and `_tlogger_precmd` themselves; the test of `$?` after a `precmd()` that
  ends with another status runs `zsh -f +o promptsp -i -s` on a file of commands instead, where
  zsh runs the hooks before each prompt. The fake `/proc` of `fakeproc.zsh` sets the state, and a
  test that forces REC by hand, with `_tlogger_state` and `TLOGGER_SESSION`, says so.
  `fake_sysfs` in `tests/helpers.bash` builds a fake `/sys/class/net` for `TLOGGER_SYSFS`, and
  `tests/stub-bin/tlogger-test-ip` stands in for `ip -o addr show` through `TLOGGER_IP`, with
  addresses the plugin must refuse among its lines; it counts its runs in the file that
  `TLOGGER_TEST_IP_LOG` names. `TLOGGER_SYSFS` (default `/sys`) and `TLOGGER_IP` exist for the
  tests only. One test calls the `configure_prompt` of `/etc/skel/.zshrc` in both of its Ctrl+P
  states. Its helper `run_hooks` runs zsh under `timeout`, so that a hook that hangs, as on a
  FIFO in place of the journal, fails its test instead of holding up the suite.
- `tests/e2e-prompt.bats` drives recorded and unrecorded terminals as `tests/e2e-manual.bats`
  does and checks the S and E lines in `commands.tsv`, the hidden stamp in `output.raw`, the
  green banner, the journal of a nested zsh, the REC, NOREC and EXT segments, `prompt=off`,
  `stamp=on` and `stamp=off`, `NO_COLOR`, and the segment after Ctrl+P twice under the rc built
  from `/etc/skel/.zshrc`, with the line editor on. It matches only whole notices, the segment and
  the line end after it, with or without their colour codes, so that the redraws of the line
  editor do not matter. CI has no iproute2, and its container may have tunnel devices of its own,
  so each test names a fake sysfs.
- `tests/stamp-terminals.bats` runs tmux and GNU screen on a script that prints a hidden stamp
  between two letters, and checks that neither shows any of it, on the screen, in a title or in
  tmux's status line. QTerminal, xterm and VTE terminals need a display, so check them by hand
  before a change to the stamp's form: in each, `printf 'A\033]7711;tlogger-stamp
  2026-11-26T13:20:52Z tun0 192.0.2.10\033\\B\n'` must show `AB` and leave the title as it was.
- `tests/e2e-auto.bats` does the same for auto mode, on `tests/fixtures/e2e-auto-zshrc`, which
  sets `E2E_RC_DONE` after the tlogger block, so that a test can tell which shell loaded the rest
  of the rc. In auto mode `script` passes on what was typed before it started, so a line typed
  into a new terminal runs in the recorded shell; `pty_auto_shell` therefore types nothing until
  the banner and the REC line have come, and finds the shell that zpty started, the parent of
  `script`, through `/proc`. `pty_wait_gone` waits until a closed terminal's shell has ended, and
  `pty_close` ends a terminal so that the next one can start.
- `tests/seal.bats` checks `seal`, `verify` and `list` on synthetic sessions over the fake
  `/proc` that `TLOGGER_PROC` names, so that a session counts as still recorded only when a test
  says so. It also checks the lines of `verify --all`, `<id>  <verdict>  <folder>`, against the
  two fields of `verify SESSION`, with a log folder whose path holds a space, and the walk of
  `verify --all` over each `MANIFEST`: `pruned`, `moved` and `missing`, with sessions removed by
  hand and `PRUNED` lines written in prune's form, so that it does not depend on prune; the
  refusal of a folder named `MANIFEST` or `PRUNED` that holds sessions; and the lock of a session
  folder that seal shares with discard, held from the test, with `TLOGGER_LOCK_WAIT`, for the
  tests only, in place of its wait of 10 seconds.
  `tests/folder-modes.bats` checks the folder check of the session commands.
- `tests/doctor.bats` runs `tlogger doctor` over three trees that the tests fake: the
  `self/mountinfo` of `TLOGGER_PROC`, the block devices under `TLOGGER_SYSFS`, and
  `TLOGGER_FSTAB`, the file doctor reads instead of `/etc/fstab`, which exists for the tests
  only. `tests/engagement.bats` checks `tlogger engagement` and the engagement row of
  `tlogger status`.
- `tests/retention.bats` checks `archive`, `archive --verify` and `prune` on synthetic sessions,
  with a fake mountinfo for `logdir_mount`. `tests/helpers/tartool.py`, run as `python3 -I`,
  lists the members of the archives that tlogger writes and builds archives that tlogger did not
  write, whole or tampered. The same tampered sessions go to `verify` and to `archive --verify`,
  which must give the same verdicts. For prune, stand-ins first on PATH log every `rm` and
  `unlink` that `bin/tlogger` runs, fail every `rm`, and fail `unlink` on one named file, as on
  an immutable one, so that a prune cut short can be tested without root; one test answers
  prune's question in a pseudo-terminal.
- `tests/discard.bats` checks `discard`: its refusals, its question, the line in `PRUNED` before the
  first removal and a removal cut short. Stand-ins first on PATH log every `rm`, `unlink`, `rmdir`
  and `sync` that `bin/tlogger` runs, fail every `rm`, fail `unlink` on one named file, and fail
  `sync` when a test says so. `TLOGGER_NOW`, for tests only, gives the time in seconds that its
  10-minute rule takes for now.
- `tests/view.bats` runs `libexec/tlogger_view.py` as `bin/tlogger` does, `python3 -I` on the
  file, on synthetic sessions that each test builds with the `session_` functions of
  `tests/helpers.bash` and `printf '%b'`: progress lines, an autosuggestion redraw, an erased
  paste, `ESC ( B`, OSC 0, 2, 7 and 8, the alternate screen, `clear` and `reset`, resizes, long
  lines, UTF-8 split across O entries, a long run of combining marks, malformed timing lines and
  an `output.raw` shorter than its timing, requests such as `ESC [ c`, a sequence with thousands
  of private markers, CHT and CBT, the size clamp, the header, `transcript.txt` with its mode,
  `.part` and rename, the refusals, the evidence left byte for byte, more than 4 MiB of short
  lines under a `ulimit -v` bound that a thousand lines kept as strings fit in and all of them do
  not, and SIGINT, SIGQUIT and SIGTERM. Every transcript must hold no control character. It also
  checks `probe`, `replay-timing` and the usage errors; a test runs the file with pyte blocked
  from importing. Render tests need a POSIX `python3` with `pyte`, so they skip on Git for
  Windows.
- `tests/filter.bats` checks the replay filter as a pipe without a terminal: each class of the
  allow-list below, passed or dropped, the size cap, sequences split across reads, and the
  restore sequence, byte for byte, at the end of the input and on SIGINT, SIGQUIT and SIGTERM.
- `tests/view-commands.bats` checks `tlogger render`, `show` and `replay` in `bin/tlogger`: which
  session a `SESSION` names, the refusals, the usage errors and the messages for a missing
  `python3`, `pyte`, `scriptreplay` or `libexec/tlogger_view.py`. `TLOGGER_PYTHON` and
  `TLOGGER_SCRIPTREPLAY`, exported and not empty, name the `python3` and the `scriptreplay` that
  `bin/tlogger` runs in place of `/usr/bin/python3` and `/usr/bin/scriptreplay`; they exist for
  the tests only. The tests name stand-ins there: a `scriptreplay` that records its arguments
  and prints a fixed replay, and `python3` stand-ins that fail as the Windows Store stub does or
  lack `pyte`. One test replays through the real `scriptreplay`, and one checks that a second
  SIGTERM cannot cut cleanup short.
- `tests/e2e-render.bats` records a session as `tests/e2e-manual.bats` does, with `clear` and an
  OSC title, a cursor position request and mouse reporting in it, then renders, shows and
  replays it with `/usr/bin/python3` and the real `scriptreplay`, and checks that neither the
  transcript nor the replay keeps those sequences.
- `tests/e2e-view-tty.bats` runs `show` and `replay` in a real pseudo-terminal on made-up
  sessions: the pager and its secure mode, the replay keys, Ctrl+C, Ctrl+Z with `fg` and `bg`, and
  the terminal settings they leave. It needs `less`, which only the test container installs; the
  tool itself does not require it.
- git stores `bin/tlogger`, the stubs in `tests/stub-bin` and every `.bats` file as executable
  files, and the sourced files as plain ones, `libexec/tlogger_view.py` among them; a lint test
  checks the modes in the index, and the standard checks those of the hooks and of `ci/`. Where
  `core.filemode` is false, as on Git for Windows,
  stage a new executable file with `git add --chmod=+x`, and check the modes with
  `git ls-files -s`.
- Tests tagged `root` (`# bats test_tags=root`) run only as root and skip otherwise. The other
  tests expect a non-root user: tlogger refuses root with a HOME that is not root's, so a run as
  root fails them by design.
- To run the suite as CI does, on Linux with zsh, util-linux, mawk, gawk, `less`, `python3`,
  `python3-pyte`, tmux and GNU screen installed, run the untagged tests as yourself, then the root
  tests as root:

  ```bash
  TLOGGER_CI=1 bats --filter-tags '!root' tests/
  sudo env TLOGGER_CI=1 bats --filter-tags root tests/
  ```

- `TLOGGER_SKEL` names the file that `bin/tlogger` seeds a missing rc from, in place of
  `/etc/skel/.zshrc`. It exists for the tests only.
- CI's `test` stage runs `ci/test`, and so can any Linux machine with docker: `bash ci/test`. It
  starts the pinned `kalilinux/kali-rolling` container, where `ci/kali-suite` installs zsh,
  util-linux, `less`, `python3`, `python3-pyte`, tmux, GNU screen, bats and ShellCheck 0.11.0.
  tmux and screen are there for `tests/stamp-terminals.bats` alone. There the suite, the
  zsh-based tests included, runs as a non-root user with `--filter-tags '!root'`, and the tests
  tagged root run afterwards as root. It fails when any test fails or is skipped, and when the two
  runs together do not run every test that `bats --count tests/` counts.

### zsh pitfalls

A machine without zsh skips every zsh test, so CI is often the first place new zsh code runs.
Check new code against these rules and the zsh documentation before it gets there:

- In double quotes, zsh joins an array before `(q)` quotes it and before `(o)` sorts it. Write
  `"${(j: :)${(@q)a}}"`, with `(@)`, or leave the array unquoted.
- An `exit` inside nested functions waits until they return, and zsh then runs the `zshexit`
  hooks with that exit still pending, where the first shell function a hook calls makes the hook
  return early. `_tlogger_zshexit` therefore calls builtins only, and the plugin runs `exit` at
  most one function deep, where the hooks run in full.
- `zselect -t N` returns 1 when its time runs out; a function that ends with it returns 0
  itself.
- `zsh -c` sets `ZSH_EXECUTION_STRING`, which stops autostart, so a test that needs autostart to
  pass that check runs its code from a script file.
- With job control on, a foreground job that a signal kills can leave the terminal raw: no echo,
  and no CR before LF. A test driver does not depend on either afterwards.
- `$(<file)` reads a file without a fork; every other command substitution forks.
- `zsh -c` runs no `precmd` or `preexec` hook. `zsh -i FILE` runs `preexec` for each command of
  the file but never `precmd`; `zsh -i -s` with commands on stdin runs both, and prints its
  prompts on stderr. Without a terminal, as in CI, it also writes its `PROMPT_SP` mark there
  before each prompt: a `%` (`#` for root), spaces and CRs. Start it with `+o promptsp`.

### Hook rules

The `precmd` and `preexec` hooks run on every prompt and every command, so they follow these
rules:

- No fork per command. Builtins and `$(<file)` only; `sysopen`, `print -u` and closing the file
  descriptor append to the journal. Only `ip` and `df` fork, at a rate that bounds them: `ip` when
  the VPN interfaces change or a minute has passed, or 5 seconds after it showed a VPN interface
  without an address; `df` at most every five minutes.
- `$?` first. `_tlogger_precmd` reads `$?` in its first statement: zsh hands each hook function
  the status of the user's command, since `callhookfunc` (`Src/utils.c`) runs it through
  `doshfunc` (`Src/exec.c`) with `noreturnval` set, which restores `lastval` after each function,
  Kali's `precmd()` included. Any statement before it would put its own status there.
- Silence. A missing session folder, a read-only file or a failed write prints nothing and stops
  nothing; a hook never changes `$?`, the options or the traps of the user. The journal is opened
  nonblocking, so that a FIFO in its place cannot hold up a prompt.
- The prompt. A hook never replaces `PROMPT` wholesale: it takes out the exact text it added
  last time and inserts the new one, with every `%` doubled. It never touches `RPROMPT`,
  `PROMPT_CR` or `PROMPT_SP`, and Kali's `precmd()` stays as it is.

### Python rules

`libexec/tlogger_view.py` renders, filters, cleans the timing for `scriptreplay`, and writes and
checks the archives of `archive` and `prune`. A machine
without `pyte` skips the render tests, so CI is often the first place a change to it runs:

- `bin/tlogger` runs it only as `"$PYTHON" -I "$SRC_ROOT/libexec/tlogger_view.py"`, where
  `PYTHON` is `/usr/bin/python3`. `-I` keeps the `PYTHON*` variables, the user site, the script's
  folder and the working folder out of `sys.path` and the interpreter, so nothing of the user's
  or of the session folder's can run in it. A lint test checks every call.
- It imports the standard library and `pyte` only, and `pyte` only to render or when
  `probe --pyte` asks for it, so that `filter`, `replay-timing` and `probe` work without it; a
  lint test checks the imports and compiles the file. It relies only on the `pyte` 0.8 `Screen`
  methods that it checks for, as Debian and Kali package `python3-pyte`.
- It is a plain file, mode 100644 in git, and no test writes bytecode beside it: run it as a
  script, which writes none, and import it only with `-B`. `-I` ignores
  `PYTHONDONTWRITEBYTECODE` and `PYTHONPYCACHEPREFIX`.
- Expected errors print one `tlogger: ` line and no traceback: exit 2 for a usage error, 1 for
  the rest, and 128 plus the number for SIGHUP, SIGINT, SIGQUIT and SIGTERM. A SIGHUP that is
  ignored, as under `nohup`, stays ignored. `Stop`, which a signal raises, derives from
  `BaseException`, so that no `except Exception` takes it for an error. Only the first signal
  raises it and sets the exit status; later ones return, so that none cuts the cleanup short.
- The timing parser takes at most six fraction digits in I, O and S lines, as `script` writes and
  `scriptreplay` reads them. `render` warns and ends the transcript with a note line when
  `output.raw` holds more than its timing covers: script's closing line (a newline, one line, a
  newline, at most 1024 bytes, in any language) is no output.
- `tlogger show` reuses `transcript.txt` only with render's header for the session and no
  control byte but LF and HT, since the file sits in a folder that a crafted session may fill.
- `render` opens the session folder with `O_DIRECTORY | O_NOFOLLOW` and every file through its
  descriptor, so it runs on Linux only; `filter`, `replay-timing` and `probe` also run on Git for
  Windows. Python there writes a CR before each LF of what goes through `sys.stderr`, so the tests
  remove CRs from its messages.

### The replay filter

The allow-list of the replay filter is a contract: `tests/filter.bats` checks it, and a change
to it needs a test there and a line in the changelog. The filter passes:

- text, valid UTF-8 above ASCII included, and the controls BS, HT, LF and CR;
- CSI with the final `@`, `A` to `H`, `J`, `K`, `L`, `M`, `P`, `S`, `T`, `X`, `d`, `f`, `m`, `r`,
  `s`, `u` or `` ` ``, parameters of digits, `;` and `:` only, no private marker and no
  intermediate byte; but `J` only with the parameters 0, 1 and 2, since ED 3 erases the scrollback
  of the terminal that replays, and `S` and `T` only with one number or none: `CSI T` with five
  parameters is xterm's highlight mouse tracking;
- CSI `h` and `l` for the mode 4 and the private modes 7, 12, 25, 47, 1047, 1048 and 1049, with
  every other mode taken out of the list;
- `ESC 7`, `ESC 8`, `ESC D`, `ESC E`, `ESC M`, and `ESC (` or `ESC )` with `B` or `0`.

It drops everything else: OSC, DCS, SOS, PM and APC strings up to their end, every other CSI,
requests and window operations among them, every other escape sequence, the other C0 controls,
DEL and every C1 control, raw or in UTF-8. A string is dropped whole up to its end, however
long, as a terminal shows none of it; text past 4096 bytes must not come out as plain text. A
sequence that reaches 4096 bytes stops keeping its bytes, is read on to its final byte and is
dropped whole. At the end of its input and on SIGHUP, SIGINT, SIGQUIT or SIGTERM it writes one
fixed restore sequence, which `FILTER_RESTORE` in `tests/helpers.bash` holds byte for byte. On a
signal it first drops what it had not finished writing, so that a write the signal cut short is
never sent again from its start; the restore sequence begins with ESC, which ends a sequence that
the cut left open. With `--suspend`, which `bin/tlogger` passes on a terminal, it also writes the
restore sequence on Ctrl+Z, after any write in progress, before it stops the process group.
After `fg` or `bg` it puts the replay's terminal mode back with `tcsetattr`: the kernel stops a
background group in that same call, with SIGTTOU, so a `bg` never lets the replay run on, and no
check of the foreground can go stale before a stop. Never stop the group again with a check
followed by SIGSTOP. That needs SIGTTOU at its default and unblocked in the whole job, so with
SIGTTOU ignored or blocked when it starts, the filter takes no Ctrl+Z at all, as with SIGTSTP
ignored. When the call fails while the filter does not own the terminal, as when its shell has
gone, it ends without writing the rest of the replay or the restore sequence.
`TLOGGER_TEST_TTIN_AFTER_WAKE`, for tests only, sends SIGTTIN at that point, where a background
read of the terminal once made `fg` wake a stale SIGSTOP; `tests/e2e-view-tty.bats` uses it with
a scriptreplay that never reads.

### Moving the Kali image

Dependabot does not update the container image that `ci/test` starts, so `ci/test` pins
`kalilinux/kali-rolling` by digest and a pull request of its own moves the pin. The current
digest of the `latest` tag, the index that covers every platform, is the `digest` field of the
Docker Hub tags API:

```bash
curl -fsS https://hub.docker.com/v2/repositories/kalilinux/kali-rolling/tags/latest | jq -r .digest
```

Put the digest after the `@` in `image=` in `ci/test`, and say in the pull request when Docker Hub
last updated the tag, its `last_updated` field.

<!-- standard:begin releasing -->
## Releasing

GitHub Actions builds each release, and the maintainer publishes it in the browser.

1. `.github/standard/bin/release-prepare` writes the release pull request `chore/release-X.Y.Z`:
   `VERSION`, the `VERSION_COPY` files, and the `CHANGELOG.md` section with its links. Its body
   names the dependency updates since the last release. CI checks the version, the date and the
   links. For a zip, tar or stack release, the `release` workflow builds it twice and compares
   the builds.
2. The maintainer reviews and squash-merges it. The push to `main` that changes `VERSION` runs
   the `release` workflow: the checks of `ci` on that commit, the build, an attestation in the
   public repositories, and a draft release `vX.Y.Z` of that commit.
3. The maintainer checks the draft (notes, assets, target commit, image digest) and clicks
   **Publish release**. GitHub creates the tag and the immutable release. The `verify` job then
   checks the published release, and the maintainer looks for it to pass.
4. To fix a draft, merge a pull request from `fix/release-X.Y.Z-<slug>`; its `CHANGELOG.md` line
   goes into `## [X.Y.Z]`. Then run the `release` workflow on `main` (Actions, release, Run
   workflow). Merge nothing else until the draft is published: CI says so on every pull request
   while a release waits.
5. Never delete a published release. Tick **Set as a pre-release** on a bad one instead, so that
   clients and updaters ignore it, and ship X.Y.Z+1. For a container image, the tick also moves
   `latest` back.

Only the maintainer publishes a release. No one creates a release tag by hand, and no script or
automation publishes a release, or edits or deletes a published one.
<!-- standard:end releasing -->

## Release contract

A release of terminal-logger is a GitHub release `vX.Y.Z` with two assets:

- `terminal-logger-X.Y.Z.tar.gz`, the standard's generic archive of the release commit;
- `SHA256SUMS`, the SHA-256 of the archive.

The archive holds one folder, `terminal-logger-X.Y.Z/`, with exactly these entries:

- `bin/tlogger`, executable, and `lib/` and `libexec/`, the files that `tlogger install` copies;
- `VERSION`, which holds `X.Y.Z`;
- `docs/guide.md`, `README.md`, `CHANGELOG.md`, `SECURITY.md` and `LICENSE`;
- `terminal-logger-release.json`, the manifest the build adds: schema 1, with the name, the
  version, the tag and the commit.

`ci/release-check` stops a build unless the archive holds exactly that, `bin/tlogger` is
executable, and `VERSION` and the manifest both name the version being built. The `release`
workflow builds the archive twice as a dry run on each pull request that touches `VERSION`, the
config, `.gitattributes` or the release files, and `tests/release-check.bats` checks the archive
of HEAD in every test run. Tests, CI files and tooling stay out through the `export-ignore` lines
of `.gitattributes`.

Releases are not sealed (`SEAL=no`): they rely on GitHub's immutable releases, `SHA256SUMS` and the
build attestation. v0.2.0 alone carries a seal, the tag `seal/v0.2.0`, which stays as it is. A bad
release is ticked **Set as a pre-release**, as the Releasing section says, and X.Y.Z+1 follows;
users install only a release that the releases page does not mark as a pre-release.

A user installs a release on their own machine, never a host for others. They download the two
assets with `curl` from the release's download URLs, which needs no login and no key, and check
the archive with `sha256sum -c SHA256SUMS` before they unpack it; the archive's manifest names its
commit. Those signed in to the GitHub CLI can also run `gh attestation verify` on the archive,
which proves that this repository's `release.yml` built it from `main`; the docs show it as that
optional extra, after the steps without a login, and `tests/lint.bats` keeps it so. Then they
unpack it anywhere and run `./bin/tlogger install` in the folder. That copies the release files to
`~/.local/share/tlogger/releases/X.Y.Z`, points `~/.local/share/tlogger/current` at it, and
keeps the release before it. It refuses an unpacked release whose manifest names another version
than its `VERSION`, and it refuses to replace a newer release.

After each release, the first pull request sets `VERSION` to `X.Y.(Z+1)-dev`. An install from a
checkout is named after `VERSION`, so a checkout of `main` after that pull request never passes for
a released version. A checkout of the release commit itself, or of `main` until then, does.

## Release audit

The maintainer runs this list before each release, and records the dated result of each run in
private notes, never in this repository. An item that fails holds the release until it is fixed
or recorded with its reason.

1. Automated checks, recorded as passed:
   - CI is green on `main`;
   - a run of `secret-scan` over the whole history, started by hand, passed, with its positive
     controls;
   - the hooks are on in the maintainer's clone.
2. The settings that `SECURITY.md` and the Guard rails promise, on GitHub:
   - private vulnerability reporting;
   - secret scanning and push protection;
   - the ruleset on `main`, with the checks `all-passed` and `scan`;
   - Dependabot security updates;
   - immutable releases;
   - the owner as the only collaborator;
   - no deploy keys, webhooks, Actions secrets or self-hosted runners.
3. Alerts: code scanning, Dependabot and secret scanning show none open, or each one is dismissed
   with its reason.
4. Content: the README, the guide, `SECURITY.md`, `CHANGELOG.md`, the release notes, the pull
   request titles and bodies, and the issues name no machine, account, path, host or real data.
   Examples use only synthetic users and the documentation address ranges.
5. Private checks: the maintainer's private list ran, and its result is in the private notes.
6. Licence: `LICENSE` is MIT, with its copyright line.
7. Not checkable, and stated as such in each run: copies of the repository outside GitHub, and
   clone traffic older than 14 days.
