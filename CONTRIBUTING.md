# Contributing

terminal-logger records zsh terminals as evidence of a penetration test. One maintainer looks after
the project.

<!-- standard:begin workflow -->
## Workflow

Every change reaches `main` through a pull request that the maintainer reviews and merges. This
holds for the maintainer too.

1. Branch from an up-to-date `main`: `phase/<n>-<slug>` for a phase of the plan, or `fix/`,
   `feat/`, `docs/` or `chore/` plus a short slug.
2. Write commit messages and the pull request title as Conventional Commits (`feat:`, `fix:`,
   `docs:`, `chore:`, `ci:`, `test:`, `refactor:`).
3. Add a line under `## [Unreleased]` in `CHANGELOG.md`. Three kinds of pull request add none
   there:

   | Pull request | Where its change is listed |
   |---|---|
   | a release, `chore/release-X.Y.Z` | it moves the lines into the new version |
   | the fix of a draft release, `fix/release-X.Y.Z-<slug>` | its line goes into that version's section |
   | a Dependabot update | the next release pull request sums it up |

4. Run the checks in Checks below, and fix what they find.
5. Push the branch and open a pull request against `main`. Before every `gh pr create` and
   `gh pr edit`, run `.github/standard/bin/pr-text` on the title and the body. It refuses
   denylist terms and rule pack hits, and never prints them.
6. Start the next phase only after the pull request is merged.

One pull request holds one change.

The maintainer works on this repository only on a machine with the maintainer's git
configuration, never in a hosted environment such as a codespace or a cloud workspace. Guard rails
below says what that configuration does, and what any other clone of this repository needs, such
as one made from a local path.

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

The hooks in `.githooks/` guard every commit and push. They refuse:

- **`pre-commit`**, and `pre-merge-commit` for a merge:
  - a commit while `main` or `master` is checked out;
  - a changed copy of the standard, or a staged file above `MAX_BLOB_KB`;
  - staged content, path names, author or committer that hold a denylist term or a rule pack hit.
- **`commit-msg`:** such a term or hit in the message.
- **`pre-push`:**
  - a push to `main` or `master`;
  - every tag push except a `v*` tag under `RELEASE_KIND=legacy`;
  - a branch or tag name with a term or hit;
  - a term or hit in what the pushed commits bring in, which covers rebase, cherry-pick and `am`
    too;
  - a line that the branch adds to `CHANGELOG.md` in a form CI would refuse. A branch without its
    line still goes through, and CI asks for it;
  - under `DOC_CHECK=fail`, a `doc-check` finding that the pushed branch brings;
  - what this repository's own `ci/pre-push` refuses, where there is one.

Two sources say what is private:

- **The denylists** hold names that must never be committed. They never leave the maintainer's
  machine.
- **The rule packs** in `.githooks/rules/` hold patterns: private addresses, local host names,
  MAC addresses, home paths and e-mail addresses. Disk and VM identifiers count where the config
  turns on their packs.

A refusal names the file, the line and the kind of finding, never the value.

The maintainer's git configuration turns the hooks on and loads the denylists for every clone of
this repository's GitHub URL. In any other clone of this repository, such as one made from a
local path, the hooks are off. Turn them on once, right after cloning:

```sh
git config core.hooksPath .githooks
```

Without the maintainer's configuration they may find no denylist; then they say so and run only
the rule packs. Never use `--no-verify`.
<!-- standard:end guard-rails -->

<!-- standard:begin standard -->
## The repository standard

Some files here are copies from repo-standard, the standard that these repositories share:

- the files that `.github/standard/MANIFEST` lists;
- each block between `standard:begin` and `standard:end` markers, such as this one.

Never edit them here. A change to them takes this way:

```mermaid
flowchart LR
  A["Change merged<br>in repo-standard"] --> B["Release vX.Y.Z<br>published"]
  B --> C["Sync: a pull request<br>from chore/standard-X.Y.Z"]
  C --> D["CI checks the copies<br>against the MANIFEST"]
  D --> E["Maintainer reviews<br>and merges"]
```

1. The change is merged in repo-standard, which publishes it in a release `vX.Y.Z`.
2. The maintainer makes a branch `chore/standard-X.Y.Z` from an up-to-date `main`. A sync writes
   that release's copies and blocks into it, for one pull request.
3. CI fails when a copy or block differs from the MANIFEST, or changes on a branch other than
   `chore/standard-*`.
4. The maintainer reviews and merges the pull request.

Some changes need a branch of their own kind:

| A pull request that | comes from |
|---|---|
| switches `VISIBILITY` or `SEAL`, or moves off `RELEASE_KIND=legacy` | a `chore/standard-*` branch, since it changes blocks or copies |
| loosens a check by rule 10 in `.github/standard/README.md`, such as a switch to `RELEASE_KIND=legacy` | a `chore/privacy-*` branch, in a pull request of its own |

When a private repository goes public, it does so in this order:

1. A pull request sets `VISIBILITY=public`, and a sync writes the public block texts into it.
2. The maintainer switches the repository to public on GitHub, and turns on the security settings
   and the ruleset that those texts promise.
3. A new commit on that branch reruns its checks. A rerun from the Actions page keeps the old
   private flag.
4. That pull request merges before anything else. Until it does, `main` says private while GitHub
   says public, and both CI on `main` and the maintainer's audit fail.
<!-- standard:end standard -->

## Privacy

Test data is synthetic only: no real session log, rc such as `.zshrc`, VPN profile, screenshot,
host name, address or account goes into the code, the tests, a commit or a pull request.
Examples use the user `kali@kali`, the home `/home/kali` and addresses from the documentation
ranges `192.0.2.0/24`, `198.51.100.0/24` and `203.0.113.0/24`, such as `tun0` `192.0.2.10` and
`wg0` `198.51.100.7`.

## Outside contributions

Contributions from outside are welcome, through a fork and a pull request:

1. Open an issue first, with the bug form, so that the change fits the plan before you write it.
   Report a vulnerability privately instead, as `SECURITY.md` says.
2. Fork the repository, and follow steps 1 to 4 of [Workflow](#workflow) on a non-`phase/` branch.
3. Use synthetic data only, as [Privacy](#privacy) says.
4. Your contribution comes under the MIT licence in `LICENSE`, as the rest of the project.

The maintainer merges the pull request or says why not.

## Checks

Run the suite from the repository root, with [bats-core](https://github.com/bats-core/bats-core)
1.13.0 or newer, which the standard's `.github/standard/tests/lib.bash` needs;
`tests/helpers.bash` sources it first:

```bash
bats tests/
```

- The comment at the top of each `.bats` file says what it tests and how, and for some of them the
  texts that they pin. The points below are what the files share and what is easy to get wrong.
- The ShellCheck test uses `shellcheck` from PATH, which should be 0.12.0 as in CI, and is
  skipped when it is not installed.
- A test that needs one of the following calls `need` from `tests/helpers.bash` for it. It skips on
  a machine without it, such as Git for Windows, and fails there when `TLOGGER_CI=1` is set:
  - a real zsh, and its `zsh/zpty` module;
  - util-linux `script` or `scriptreplay` 2.35 or newer;
  - a `python3` that runs, or a POSIX `python3` that kill can signal or that imports `pyte`;
  - the Linux `/proc`, symlinks, POSIX file modes or hard links;
  - mawk, gawk, flock, mkfifo, less, tmux or screen;
  - long output lines, `/dev/full` or `/etc/skel/.zshrc`.
- `need python3` runs the first `python3` on PATH, so the stub that the Windows Store puts there,
  which only exits 9009, does not count.
- Where zsh is missing, `tests/stub-bin/zsh` answers the questions `bin/tlogger` asks zsh. The stub
  refuses to run under `TLOGGER_CI=1`.
- On Git for Windows, `MSYS=winsymlinks:sys bats tests/` lets the symlink tests run.
- These variables exist for the tests only:
  - `TLOGGER_PROC` (default `/proc`), `TLOGGER_SYSFS` (default `/sys`), `TLOGGER_FSTAB` (default
    `/etc/fstab`) and `TLOGGER_IP` (default: the system's `ip`) name what tlogger reads or runs in
    their place.
  - `TLOGGER_RECORDER`, and the config key `recorder`, name the `script` binary.
  - `TLOGGER_PYTHON` and `TLOGGER_SCRIPTREPLAY`, exported and not empty, name the `python3` and the
    `scriptreplay` in place of those in `/usr/bin`.
  - `TLOGGER_SKEL` names the file that `bin/tlogger` seeds a missing rc from, in place of
    `/etc/skel/.zshrc`.
  - `TLOGGER_NOW` is the time in seconds that the 10-minute rule of discard takes for now.
  - `TLOGGER_LOCK_WAIT` is how many seconds discard and seal wait for the lock of a session folder,
    in place of 10.
- `tests/helpers/fakeproc.zsh` writes made-up `stat` and `cmdline` files and a boot id into the
  folder that `TLOGGER_PROC` names. `fake_sysfs` in `tests/helpers.bash` builds a fake
  `/sys/class/net` for `TLOGGER_SYSFS`.
- `tests/stub-bin/tlogger-test-ip` stands in for `ip -o addr show` through `TLOGGER_IP`, with
  addresses that the plugin must refuse among its lines. It counts its runs in the file that
  `TLOGGER_TEST_IP_LOG` names.
- CI has no iproute2, and its container may have tunnel devices of its own, so each test of
  `tests/journal.bats` and `tests/e2e-prompt.bats` names a fake sysfs.
- `tests/stub-bin/tlogger-test-recorder` stands in for `script`: it takes the options tlogger gives
  `script`, creates the empty logs and exits 0. With `TLOGGER_TEST_RECORDER_STATUS` set to 1-255, it
  exits with that status and writes nothing.
- Wherever `install` or `tlogger mode` must pass the smoke test, `installer.bats` and `mode.bats`
  name that stub, so that those tests run without `script`. One `mode.bats` test runs the real
  `script`, and `tests/e2e-auto.bats` installs with it.
- `tests/helpers/tartool.py`, run as `python3 -I`, lists the members of the archives that tlogger
  writes and builds archives that tlogger did not write, whole or tampered. The same tampered
  sessions go to `verify` and to `archive --verify`, which must give the same verdicts.
- The e2e files record or view for real, without tmux. They install tlogger from the work tree into
  the test's HOME, but for most tests of `tests/e2e-view-tty.bats`, which view made-up sessions.
  They drive an interactive zsh in a pseudo-terminal through zsh's own `zsh/zpty` module, with the
  functions in `tests/helpers/pty.zsh`:
  - The driver types lines, waits for output at most 20 seconds a time and runs under `timeout`. It
    frames each command with marker commands that give its output and exit status.
  - Every e2e file runs its drivers through `drive` in `tests/helpers.bash`, and a lint test keeps
    it that way. A file sets `DRIVE_PRELUDE` to a zsh file of its own driver helpers, as
    `tests/e2e-view-tty.bats` does with `tests/helpers/view-tty.zsh`.
  - A wait that gives up, or that sees the shell in the terminal end first, fails the test with the
    end of the terminal output, control characters shown as `^X`. The whole output is the file
    `screen` in the test's temp folder, which `bats --no-tempdir-cleanup` keeps.
  - The rc, but for that of `tests/e2e-auto.bats`, is `tests/fixtures/e2e-zshrc`, which turns the
    line editor off, or the rc built from `/etc/skel/.zshrc`.
  - `tests/e2e-prompt.bats` matches only whole notices, the segment and the line end after it, with
    or without their colour codes, so that the redraws of the line editor do not matter.
  - `tests/e2e-view-tty.bats` needs `less`, which only the test container installs; the tool itself
    does not require it.
- `tests/e2e-auto.bats` runs on `tests/fixtures/e2e-auto-zshrc`, which sets `E2E_RC_DONE` after the
  tlogger block, so that a test can tell which shell loaded the rest of the rc.
- In auto mode `script` passes on what was typed before it started, so a line typed into a new
  terminal runs in the recorded shell. `pty_auto_shell` therefore types nothing until the banner and
  the REC line have come. It finds the shell that zpty started, the parent of `script`, through
  `/proc`.
- `pty_wait_gone` waits until a closed terminal's shell has ended, and `pty_close` ends a terminal
  so that the next one can start.
- `tests/journal.bats` runs zsh without a terminal. Most of its tests run `zsh -c`, and so
  call `_tlogger_preexec` and `_tlogger_precmd` themselves; [zsh pitfalls](#zsh-pitfalls)
  says which hooks each way of starting zsh runs. The test of `$?` after a `precmd()` that
  ends with another status runs `zsh -f +o promptsp -i -s` on a file of commands instead.
  The helper `run_hooks` runs zsh under `timeout`, so that a hook that hangs, as on a FIFO
  in place of the journal, fails its test instead of holding up the suite.
- `tests/stamp-terminals.bats` runs tmux and GNU screen. QTerminal, xterm and VTE terminals need a
  display, so check them by hand before a change to the stamp's form: in each,
  `printf 'A\033]7711;tlogger-stamp 2026-11-26T13:20:52Z tun0 192.0.2.10\033\\B\n'` must show `AB`
  and leave the title as it was.
- In `tests/view.bats`, every transcript must hold no control character.
- git stores `bin/tlogger`, the stubs in `tests/stub-bin` and every `.bats` file as executable
  files, and the files that are sourced or read as plain ones. A lint test checks the modes in
  the index, and the standard checks those of the hooks and of `ci/`. Where `core.filemode` is
  false, as on Git for Windows, stage a new executable file with `git add --chmod=+x`, and
  check the modes with `git ls-files -s`.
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

- CI's `test` stage runs `ci/test`, and so can any Linux machine with docker: `bash ci/test`. It
  tests HEAD, so commit first. It starts the pinned `kalilinux/kali-rolling` container, where
  `ci/kali-suite` installs zsh, util-linux, mawk, gawk, `less`, `python3`, `python3-pyte`, bats,
  ShellCheck 0.12.0, and tmux and GNU screen for `tests/stamp-terminals.bats` alone. The suite,
  the zsh-based tests included, runs there in the two runs above, the first as a non-root user.
  The stage fails when any test fails or is skipped, and when the two runs together do not run
  every test that `bats --count tests/` counts.

### zsh pitfalls

A machine without zsh skips every zsh test, so CI is often the first place new zsh code runs.
Check new code against these rules and the zsh documentation before it gets there:

- In double quotes, zsh joins an array before `(q)` quotes it and before `(o)` sorts it. Write
  `"${(j: :)${(@q)a}}"`, with `(@)`, or leave the array unquoted.
- An `exit` inside nested functions waits until they return, and zsh then runs the `zshexit` hooks
  with that exit still pending. The first shell function that such a hook calls makes the hook
  return early. `_tlogger_zshexit` therefore calls builtins only, and the plugin runs `exit` at most
  one function deep, where the hooks run in full.
- `zselect -t N` returns 1 when its time runs out, so a function that ends with it must return 0
  itself.
- `zsh -c` stops autostart, as [Auto mode](README.md#auto-mode) says, so a test that needs
  autostart to pass that check runs its code from a script file.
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

- No fork per command. Hooks use builtins and `$(<file)` only; `sysopen`, `print -u` and closing the
  file descriptor append to the journal. Only `ip` and `df` fork, at the rates that
  [Command journal and prompt segment](README.md#command-journal-and-prompt-segment) gives.
- `$?` first. `_tlogger_precmd` reads `$?` in its first statement, since any statement before it
  would put its own status there. zsh hands each hook function the status of the user's command:
  `callhookfunc` (`Src/utils.c`) runs it through `doshfunc` (`Src/exec.c`) with `noreturnval` set,
  which restores `lastval` after each function, Kali's `precmd()` included.
- Silence. A missing session folder, a read-only file or a failed write prints nothing and stops
  nothing. A hook never changes `$?`, the options or the traps of the user. The journal is opened
  nonblocking, so that a FIFO in its place cannot hold up a prompt.
- The prompt. A hook never replaces `PROMPT` wholesale, and doubles every `%` of the segment it
  inserts. It keeps the promises of
  [Command journal and prompt segment](README.md#command-journal-and-prompt-segment).

### Python rules

`libexec/tlogger_view.py` renders, filters, cleans the timing for `scriptreplay`, and writes and
checks the archives of `archive` and `prune`. The render tests of `tests/view.bats` need a POSIX
`python3` with `pyte` and skip without it, as on Git for Windows, so CI is often the first place a
change to it runs:

- `bin/tlogger` runs it only as `"$PYTHON" -I "$SRC_ROOT/libexec/tlogger_view.py"`, where
  `PYTHON` is `/usr/bin/python3`. `-I` keeps the `PYTHON*` variables, the user site, the script's
  folder and the working folder out of `sys.path` and the interpreter, so nothing of the user's
  or of the session folder's can run in it. A lint test checks every call.
- It imports the standard library and `pyte` only, and `pyte` only to render or when
  `probe --pyte` asks for it, so that `filter`, `replay-timing` and `probe` work without it. A lint
  test checks the imports and compiles the file. It relies only on the `pyte` 0.8 `Screen` methods
  that it checks for, as Debian and Kali package `python3-pyte`.
- It is a plain file, mode 100644 in git, and no test writes bytecode beside it: run it as a
  script, which writes none, and import it only with `-B`. `-I` ignores
  `PYTHONDONTWRITEBYTECODE` and `PYTHONPYCACHEPREFIX`.
- Expected errors print one `tlogger: ` line and no traceback; a usage error prints the usage after
  it. The exit status is 2 for a usage error, 1 for the rest, and 128 plus the number for SIGHUP,
  SIGINT, SIGQUIT and SIGTERM. A SIGHUP that is ignored, as under `nohup`, stays ignored.
- `Stop`, which a signal raises, derives from `BaseException`, so that no `except Exception` takes
  it for an error. Only the first signal raises it and sets the exit status; later ones return, so
  that none cuts the cleanup short.
- The timing parser takes at most six fraction digits in I, O and S lines, as `script` writes and
  `scriptreplay` reads them.
- The closing line of `script`, which `render` does not count as output past the timing
  ([The transcript](README.md#the-transcript)), is a newline, one line and a newline, at most 1024
  bytes, in any language.
- `tlogger show` reuses `transcript.txt` only as [The transcript](README.md#the-transcript)
  describes, since the file sits in a folder that a crafted session may fill.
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
  intermediate byte. `J` passes only with the parameters 0, 1 and 2, since ED 3 erases the
  scrollback of the terminal that replays. `S` and `T` pass only with one number or none, since
  `CSI T` with five parameters is xterm's highlight mouse tracking;
- CSI `h` and `l` for the mode 4 and the private modes 7, 12, 25, 47, 1047, 1048 and 1049, with
  every other mode taken out of the list;
- `ESC 7`, `ESC 8`, `ESC D`, `ESC E`, `ESC M`, and `ESC (` or `ESC )` with `B` or `0`.

It drops everything else: OSC, DCS, SOS, PM and APC strings, every other CSI, requests and window
operations among them, every other escape sequence, the other C0 controls, DEL and every C1
control, raw or in UTF-8. A string is dropped whole up to its end, however long, as a terminal
shows none of it; text past 4096 bytes must not come out as plain text. A sequence that reaches
4096 bytes stops keeping its bytes, is read on to its final byte and is dropped whole.

At the end of its input and on SIGHUP, SIGINT, SIGQUIT or SIGTERM the filter writes one fixed
restore sequence, which `FILTER_RESTORE` in `tests/helpers.bash` holds byte for byte. On a signal
it first drops what it had not finished writing, so that a write the signal cut short is never
sent again from its start. The restore sequence begins with ESC, which ends a sequence that the
cut left open.

With `--suspend`, which `bin/tlogger` passes on a terminal, the filter also writes the restore
sequence on Ctrl+Z, after any write in progress, before it stops the process group. After `fg` or
`bg` it puts the replay's terminal mode back with `tcsetattr`. The kernel stops a background group
in that same call, with SIGTTOU, so a `bg` never lets the replay run on, and no check of the
foreground can go stale before a stop. Never stop the group again with a check followed by SIGSTOP.

The kernel's stop needs SIGTTOU at its default and unblocked in the whole job. With SIGTTOU ignored
or blocked when it starts, the filter takes no Ctrl+Z at all, as with SIGTSTP ignored. When the call
fails while the filter does not own the terminal, as when its shell has gone, it ends without
writing the rest of the replay or the restore sequence.

`TLOGGER_TEST_TTIN_AFTER_WAKE`, for tests only, makes the filter send SIGTTIN before that call, as a
background read of the terminal would. With a check followed by SIGSTOP there, one `fg` would not
resume the replay. `tests/e2e-view-tty.bats` uses it with a scriptreplay that never reads.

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

GitHub Actions builds each release, and only the maintainer publishes it, in the browser.

```mermaid
flowchart TD
  A["Pull request chore/release-X.Y.Z<br>with release-prepare's changes"] --> B["Maintainer reviews<br>and squash-merges it"]
  B --> C["release workflow: checks, build,<br>draft release vX.Y.Z"]
  C --> D{"Is the draft right?"}
  D -->|no| E["Fix pull request<br>fix/release-X.Y.Z-slug, rerun"]
  E --> C
  D -->|yes| F["Maintainer publishes it;<br>GitHub creates the tag"]
  F --> G["verify job checks<br>the published release"]
```

1. On a branch `chore/release-X.Y.Z` from an up-to-date `main`, run
   `.github/standard/bin/release-prepare X.Y.Z`. It writes `VERSION`, the `VERSION_COPY` files
   and the `CHANGELOG.md` section with its links. It prints the pull request's body, which names
   the dependency updates since the last release. Commit, push and open the pull request with
   that body. CI checks the version, the date and the links.

   For a zip, tar or stack release, the dry run of the `release` workflow builds it twice and
   compares the builds. It runs on every pull request that touches the release files:
   `VERSION`, `.gitattributes`, the config, the `release` and `image` workflows,
   `.github/standard/bin/release-*`, the `lib.bash` and `conf` they use, or `ci/release-*`.
2. The maintainer reviews and squash-merges it. The push to `main` that changes `VERSION` runs
   the `release` workflow on that commit:
   - the checks of `ci`;
   - the build;
   - an attestation, in a public repository;
   - a draft release `vX.Y.Z` of that commit.
3. The maintainer checks the draft: notes, assets, target commit, image digest. For a zip, tar or
   stack release, `gh release download` puts the draft's assets into a folder `DIR`. Then
   `.github/standard/bin/release-build --compare DIR`, run at the target commit, compares them
   with a local build, file by file. Then the maintainer clicks **Publish release**, and GitHub
   creates the tag and the immutable release. The `verify` job then checks the published release,
   and the maintainer looks for it to pass.
4. To fix a draft, merge a pull request from `fix/release-X.Y.Z-<slug>`; its `CHANGELOG.md` line
   goes into `## [X.Y.Z]`. Then run the `release` workflow on `main` (Actions, release, Run
   workflow). Merge nothing else until the draft is published: CI says so on every pull request
   while a release waits.
5. Never delete a published release. Tick **Set as a pre-release** on a bad one instead, so that
   clients and updaters ignore it, and ship X.Y.Z+1. For a container image, the tick also moves
   `latest` back.

No one creates a release tag by hand, and no script or automation publishes a release, or edits
or deletes a published one.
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
of HEAD in every test run. Tests, CI files, tooling and the writing rules `docs/writing.md` stay out
through the `export-ignore` lines of `.gitattributes`.

Releases are not sealed (`SEAL=no`): they rely on GitHub's immutable releases, `SHA256SUMS` and the
build attestation. v0.2.0 alone carries a seal, the tag `seal/v0.2.0`, which stays as it is. A bad
release is handled as step 5 of [Releasing](#releasing) says; users install only a release that
the releases page does not mark as a pre-release.

A user installs a release on their own machine, never a host for others:

1. They download the two assets with `curl` from the release's download URLs, which needs no login
   and no key.
2. They check the archive with `sha256sum -c SHA256SUMS` before they unpack it. Those signed in to
   the GitHub CLI can also run `gh attestation verify` on the archive, which proves that this
   repository's `release.yml` built it from `main`. The docs show it as that optional extra, after
   the steps without a login, and `tests/lint.bats` keeps it so.
3. They unpack it anywhere and run `./bin/tlogger install` in the folder. That copies the release
   files to `~/.local/share/tlogger/releases/X.Y.Z`, points `~/.local/share/tlogger/current` at it,
   and keeps the release before it. It refuses an unpacked release whose manifest names another
   version than its `VERSION`, and it refuses to replace a newer release.

After each release, the first pull request sets `VERSION` to `X.Y.(Z+1)-dev`, so that a checkout
of `main` after that pull request never installs as a released version, as
[Install from a checkout](README.md#install-from-a-checkout) explains. A checkout of the release
commit itself, or of `main` until then, does.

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
