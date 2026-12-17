# Development notes

This page is for people who change the repository. It covers the test suite, the rules that new
zsh and Python code must keep, the contract of the replay filter, and how to move the pinned Kali
image. [CONTRIBUTING](../CONTRIBUTING.md) covers the rest of the workflow.

- [The test suite](#the-test-suite): what the tests need, their variables, stubs and helpers, and
  how to run them as CI does.
- [zsh pitfalls](#zsh-pitfalls): zsh behaviour that is easy to get wrong.
- [Hook rules](#hook-rules): what the `precmd` and `preexec` hooks must keep.
- [Python rules](#python-rules): what `libexec/tlogger_view.py` must keep.
- [The replay filter](#the-replay-filter): what the filter passes and drops.
- [Moving the Kali image](#moving-the-kali-image): how to move the pin of the CI container.

## The test suite

The comment at the top of each `.bats` file says what it tests and how. For some files it also
names the texts that they pin. The sections below cover what the files share and what is easy to
get wrong.

### Requirements and skips

The ShellCheck test uses `shellcheck` from PATH, which should be 0.12.0 as in CI. It is skipped
when `shellcheck` is not installed.

A test that needs one of the following calls `need` from `tests/helpers.bash` for it:

- a real zsh, and its `zsh/zpty` module;
- util-linux `script` or `scriptreplay` 2.35 or newer;
- a `python3` that runs, or a POSIX `python3` that kill can signal or that imports `pyte`;
- the Linux `/proc`, symlinks, POSIX file modes or hard links;
- mawk, gawk, flock, mkfifo, less, tmux or screen;
- long output lines, `/dev/full` or `/etc/skel/.zshrc`.

On a machine without it, such as Git for Windows, the test skips. With `TLOGGER_CI=1` set, it fails
there instead.

Some details of the skips:

- `need python3` runs the first `python3` on PATH. So the stub that the Windows Store puts there,
  which only exits 9009, does not count.
- Where zsh is missing, `tests/stub-bin/zsh` answers the questions `bin/tlogger` asks zsh. The stub
  refuses to run under `TLOGGER_CI=1`.
- On Git for Windows, `MSYS=winsymlinks:sys bats tests/` lets the symlink tests run.
- Tests tagged `root` (`# bats test_tags=root`) run only as root and skip otherwise.
- The other tests expect a non-root user. tlogger refuses root with a HOME that is not root's, so
  a run as root fails them by design.

### Variables for the tests

These variables exist for the tests only:

| Variable | What it names |
|---|---|
| `TLOGGER_PROC` (default `/proc`) | what tlogger reads in place of `/proc` |
| `TLOGGER_SYSFS` (default `/sys`) | what tlogger reads in place of `/sys` |
| `TLOGGER_FSTAB` (default `/etc/fstab`) | what tlogger reads in place of `/etc/fstab` |
| `TLOGGER_IP` (default: the system's `ip`) | what tlogger runs in place of `ip` |
| `TLOGGER_RECORDER`, and the config key `recorder` | the `script` binary |
| `TLOGGER_PYTHON`, exported and not empty | the `python3` in place of the one in `/usr/bin` |
| `TLOGGER_SCRIPTREPLAY`, exported and not empty | the `scriptreplay` in place of the one in `/usr/bin` |
| `TLOGGER_SKEL` | the file that `bin/tlogger` seeds a missing rc from, in place of `/etc/skel/.zshrc` |
| `TLOGGER_NOW` | the time in seconds that the 10-minute rule of discard takes for now |
| `TLOGGER_LOCK_WAIT` | how many seconds discard and seal wait for the lock of a session folder, in place of 10 |
| `TLOGGER_TEST_IP_LOG` | the file in which `tests/stub-bin/tlogger-test-ip` counts its runs |
| `TLOGGER_TEST_RECORDER_STATUS` | the status, 1-255, that `tests/stub-bin/tlogger-test-recorder` exits with |
| `TLOGGER_TEST_TTIN_AFTER_WAKE` | a SIGTTIN the replay filter sends; see [The replay filter](#the-replay-filter) |

### Stubs and helpers

- `tests/helpers/fakeproc.zsh` writes made-up `stat` and `cmdline` files and a boot id into the
  folder that `TLOGGER_PROC` names.
- `fake_sysfs` in `tests/helpers.bash` builds a fake `/sys/class/net` for `TLOGGER_SYSFS`.
- `tests/stub-bin/tlogger-test-ip` stands in for `ip -o addr show` through `TLOGGER_IP`. Among its
  lines are addresses that the plugin must refuse. It counts its runs in the file that
  `TLOGGER_TEST_IP_LOG` names.
- CI has no iproute2, and its container may have tunnel devices of its own. So each test of
  `tests/journal.bats` and `tests/e2e-prompt.bats` names a fake sysfs.
- `tests/stub-bin/tlogger-test-recorder` stands in for `script`. It takes the options tlogger gives
  `script`, creates the empty logs and exits 0. With `TLOGGER_TEST_RECORDER_STATUS` set to 1-255,
  it exits with that status and writes nothing.
- Wherever `install` or `tlogger mode` must pass the smoke test, `installer.bats` and `mode.bats`
  name that stub. So those tests run without `script`. One `mode.bats` test runs the real `script`,
  and `tests/e2e-auto.bats` installs with it.
- `tests/helpers/tartool.py`, run as `python3 -I`, lists the members of the archives that tlogger
  writes. It also builds archives that tlogger did not write, whole or tampered.
- The same tampered sessions go to `verify` and to `archive --verify`, which must give the same
  verdicts.

### The e2e files

The e2e files record or view for real, without tmux. They install tlogger from the work tree into
the test's HOME. The exception is most tests of `tests/e2e-view-tty.bats`, which view made-up
sessions.

They drive an interactive zsh in a pseudo-terminal through zsh's own `zsh/zpty` module, with the
functions in `tests/helpers/pty.zsh`:

- The driver types lines, waits for output at most 20 seconds a time and runs under `timeout`.
- It frames each command with marker commands that give its output and exit status.
- Every e2e file runs its drivers through `drive` in `tests/helpers.bash`, and a lint test keeps it
  that way.
- A file sets `DRIVE_PRELUDE` to a zsh file of its own driver helpers. `tests/e2e-view-tty.bats`
  does so with `tests/helpers/view-tty.zsh`.
- A wait can give up, or see the shell in the terminal end first. Either fails the test with the
  end of the terminal output, control characters shown as `^X`.
- The whole output is the file `screen` in the test's temp folder, which
  `bats --no-tempdir-cleanup` keeps.
- The rc is `tests/fixtures/e2e-zshrc`, which turns the line editor off, or the rc built from
  `/etc/skel/.zshrc`. `tests/e2e-auto.bats` is the exception; see below.

Notes on single files and helpers:

- `tests/e2e-prompt.bats` matches only whole notices, the segment and the line end after it. It
  matches them with or without their colour codes, so the redraws of the line editor do not matter.
- `tests/e2e-view-tty.bats` needs `less`, which only the test container installs. The tool itself
  does not require it.
- `tests/e2e-auto.bats` runs on `tests/fixtures/e2e-auto-zshrc`. That rc sets `E2E_RC_DONE` after
  the tlogger block, so a test can tell which shell loaded the rest of the rc.
- In auto mode `script` passes on what was typed before it started. So a line typed into a new
  terminal runs in the recorded shell.
- `pty_auto_shell` therefore types nothing until the banner and the REC line have come. It finds
  the shell that zpty started, the parent of `script`, through `/proc`.
- `pty_wait_gone` waits until a closed terminal's shell has ended.
- `pty_close` ends a terminal so that the next one can start.

### Other test files

- `tests/journal.bats` runs zsh without a terminal. Most of its tests run `zsh -c`, and so call
  `_tlogger_preexec` and `_tlogger_precmd` themselves.
- [zsh pitfalls](#zsh-pitfalls) says which hooks each way of starting zsh runs.
- One test checks `$?` after a `precmd()` that ends with another status. It runs
  `zsh -f +o promptsp -i -s` on a file of commands instead.
- The helper `run_hooks` runs zsh under `timeout`. So a hook that hangs, as on a FIFO in place of
  the journal, fails its test instead of holding up the suite.
- `tests/stamp-terminals.bats` runs tmux and GNU screen. QTerminal, xterm and VTE terminals need a
  display, so check them by hand before a change to the stamp's form.
- In each of those terminals,
  `printf 'A\033]7711;tlogger-stamp 2026-11-26T13:20:52Z tun0 192.0.2.10\033\\B\n'` must show `AB`
  and leave the title as it was.
- In `tests/view.bats`, every transcript must hold no control character.

### File modes in git

git stores `bin/tlogger`, the stubs in `tests/stub-bin` and every `.bats` file as executable
files. The files that are sourced or read are stored as plain ones.

- A lint test checks the modes in the index.
- The standard checks the modes of the hooks and of `ci/`.
- Where `core.filemode` is false, as on Git for Windows, stage a new executable file with
  `git add --chmod=+x`. Check the modes with `git ls-files -s`.

### Running it as CI does

You need Linux with these installed:

- zsh, util-linux, mawk, gawk, `less`;
- `python3`, `python3-pyte`;
- tmux and GNU screen.

Run the untagged tests as yourself, then the root tests as root. Run the second command even when
the first fails, as CI runs both. Run the first command as a non-root user: a run as root fails
the untagged tests by design.

```bash
TLOGGER_CI=1 bats --filter-tags '!root' tests/;
sudo env TLOGGER_CI=1 bats --filter-tags root tests/
```

CI's `test` stage runs `ci/test`. So can any x86_64 Linux machine with docker: `bash ci/test`;
the ShellCheck it installs is built for x86_64 only. It tests HEAD, so commit first.

`ci/test` starts the pinned `kalilinux/kali-rolling` container. There `ci/kali-suite` installs:

- zsh, util-linux, mawk, gawk, `less`, `python3`, `python3-pyte`;
- bats and ShellCheck 0.12.0;
- tmux and GNU screen, for `tests/stamp-terminals.bats` alone.

The suite, the zsh-based tests included, runs there in the two runs above, the first as a non-root
user. The stage fails when:

- any test fails or is skipped;
- the two runs together do not run every test that `bats --count tests/` counts.

## zsh pitfalls

A machine without zsh skips every zsh test, so CI is often the first place new zsh code runs.
Check new code against these rules and the zsh documentation before it gets there:

- In double quotes, zsh joins an array before `(q)` quotes it and before `(o)` sorts it. Write
  `"${(j: :)${(@q)a}}"`, with `(@)`, or leave the array unquoted.
- An `exit` inside nested functions waits until they return. zsh then runs the `zshexit` hooks
  with that exit still pending.
  - The first shell function that such a hook calls makes the hook return early.
  - `_tlogger_zshexit` therefore calls builtins only.
  - The plugin runs `exit` at most one function deep, where the hooks run in full.
- `zselect -t N` returns 1 when its time runs out. So a function that ends with it must return 0
  itself.
- `zsh -c` stops autostart, as [Auto mode](recording.md#auto-mode) says. So a test that needs
  autostart to pass that check runs its code from a script file.
- With job control on, a foreground job that a signal kills can leave the terminal raw: no echo,
  and no CR before LF. A test driver does not depend on either afterwards.
- `$(<file)` reads a file without a fork; every other command substitution forks.
- Which hooks run depends on how zsh starts:

| How zsh starts | `preexec` | `precmd` |
|---|---|---|
| `zsh -c` | no | no |
| `zsh -i FILE` | for each command of the file | never |
| `zsh -i -s`, commands on stdin | yes | yes |

`zsh -i -s` prints its prompts on stderr. Without a terminal, as in CI, it also writes its
`PROMPT_SP` mark there before each prompt: a `%` (`#` for root), spaces and CRs. Start it with
`+o promptsp`.

## Hook rules

The `precmd` and `preexec` hooks run on every prompt and every command, so they follow these
rules:

- **No fork per command.** Hooks use builtins and `$(<file)` only. `sysopen`, `print -u` and
  closing the file descriptor append to the journal. Only `ip` and `df` fork. `ip` runs at the
  rate of [The VPN list](recording.md#the-vpn-list), and `df` at most every five minutes, as
  [Free space and history](recording.md#free-space-and-history) says.
- **`$?` first.** `_tlogger_precmd` reads `$?` in its first statement, since any statement before
  it would put its own status there.
- **Why the hook sees the user's status.** zsh hands each hook function the status of the user's
  command. `callhookfunc` (`Src/utils.c`) runs it through `doshfunc` (`Src/exec.c`) with
  `noreturnval` set. That restores `lastval` after each function, Kali's `precmd()` included.
- **Silence.** A missing session folder, a read-only file or a failed write prints nothing and
  stops nothing.
- **Nothing of the user's changes.** A hook never changes `$?`, the options or the traps of the
  user.
- **No blocking.** The journal is opened nonblocking, so that a FIFO in its place cannot hold up a
  prompt.
- **The prompt.** A hook never replaces `PROMPT` wholesale, and doubles every `%` of the segment it
  inserts. It keeps the promises of [The prompt segment](recording.md#the-prompt-segment).

## Python rules

`libexec/tlogger_view.py` does these jobs:

- it renders and filters;
- it cleans the timing for `scriptreplay`;
- it writes and checks the archives of `archive` and `prune`.

The render tests of `tests/view.bats` need a POSIX `python3` with `pyte` and skip without it, as on
Git for Windows. So CI is often the first place a change to it runs. Keep these rules:

- `bin/tlogger` runs it only as `"$PYTHON" -I "$SRC_ROOT/libexec/tlogger_view.py"`, where `PYTHON`
  is `/usr/bin/python3`. A lint test checks every call.
- `-I` keeps out of `sys.path` and the interpreter: the `PYTHON*` variables, the user site, the
  script's folder and the working folder. So nothing of the user's or of the session folder's can
  run in it.
- It imports the standard library and `pyte` only. It imports `pyte` only to render or when
  `probe --pyte` asks for it, so that `filter`, `replay-timing` and `probe` work without it.
- A lint test checks the imports and compiles the file.
- It relies only on the `pyte` 0.8 `Screen` methods that it checks for, as Debian and Kali package
  `python3-pyte`.
- It is a plain file, mode 100644 in git, and no test writes bytecode beside it. Run it as a
  script, which writes none, and import it only with `-B`. `-I` ignores `PYTHONDONTWRITEBYTECODE`
  and `PYTHONPYCACHEPREFIX`.
- Expected errors print one `tlogger: ` line and no traceback. A usage error prints the usage after
  it.
- `Stop`, which a signal raises, derives from `BaseException`, so that no `except Exception` takes
  it for an error.
- Only the first signal raises `Stop` and sets the exit status. Later ones return, so that none
  cuts the cleanup short.
- The timing parser takes at most six fraction digits in I, O and S lines, as `script` writes and
  `scriptreplay` reads them.
- `render` does not count the closing line of `script` as output past the timing
  ([The transcript](viewing.md#the-transcript)). That line is a newline, one line and a newline, at
  most 1024 bytes, in any language.
- `tlogger show` reuses `transcript.txt` only as [The transcript](viewing.md#the-transcript)
  describes, since the file sits in a folder that a crafted session may fill.
- `render` opens the session folder with `O_DIRECTORY | O_NOFOLLOW` and every file through its
  descriptor. So it runs on Linux only.
- `filter`, `replay-timing` and `probe` also run on Git for Windows. Python there writes a CR before
  each LF of what goes through `sys.stderr`, so the tests remove CRs from its messages.

Its exit status:

| Status | When |
|---|---|
| 2 | a usage error |
| 1 | any other error |
| 128 plus the number | SIGHUP, SIGINT, SIGQUIT and SIGTERM |

A SIGHUP that is ignored, as under `nohup`, stays ignored.

## The replay filter

The allow-list of the replay filter is a contract. `tests/filter.bats` checks it, and a change to
it needs a test there and a line in the changelog.

### What it passes

- Text, valid UTF-8 above ASCII included, and the controls BS, HT, LF and CR.
- CSI with an allowed final and plain parameters:
  - the final is `@`, `A` to `H`, `J`, `K`, `L`, `M`, `P`, `S`, `T`, `X`, `d`, `f`, `m`, `r`, `s`,
    `u` or `` ` ``;
  - the parameters hold digits, `;` and `:` only, with no private marker and no intermediate byte;
  - `J` passes only with the parameters 0, 1 and 2, since ED 3 erases the scrollback of the
    terminal that replays;
  - `S` and `T` pass only with one number or none, since `CSI T` with five parameters is xterm's
    highlight mouse tracking.
- CSI `h` and `l` for the mode 4 and the private modes 7, 12, 25, 47, 1047, 1048 and 1049. Every
  other mode is taken out of the list.
- `ESC 7`, `ESC 8`, `ESC D`, `ESC E`, `ESC M`, and `ESC (` or `ESC )` with `B` or `0`.

### What it drops

It drops everything else:

- OSC, DCS, SOS, PM and APC strings;
- every other CSI, requests and window operations among them;
- every other escape sequence;
- the other C0 controls, DEL and every C1 control, raw or in UTF-8.

A string is dropped whole up to its end, however long, as a terminal shows none of it. Text past
4096 bytes must not come out as plain text.

A sequence that reaches 4096 bytes stops keeping its bytes. It is read on to its final byte and is
dropped whole.

### The restore sequence

At the end of its input, and on SIGHUP, SIGINT, SIGQUIT or SIGTERM, the filter writes one fixed
restore sequence. `FILTER_RESTORE` in `tests/helpers.bash` holds it byte for byte.

- On a signal, the filter first drops what it had not finished writing. So a write that the signal
  cut short is never sent again from its start.
- The restore sequence begins with ESC, which ends a sequence that the cut left open.

### Ctrl+Z and --suspend

`bin/tlogger` passes `--suspend` on a terminal. With it, the filter also writes the restore
sequence on Ctrl+Z, after any write in progress, before it stops the process group.

After `fg` or `bg` it puts the replay's terminal mode back with `tcsetattr`. The kernel stops a
background group in that same call, with SIGTTOU. So a `bg` never lets the replay run on, and no
check of the foreground can go stale before a stop. Never stop the group again with a check
followed by SIGSTOP.

The kernel's stop needs SIGTTOU at its default and unblocked in the whole job:

- With SIGTTOU ignored or blocked when the filter starts, it takes no Ctrl+Z at all. The same holds
  with SIGTSTP ignored or blocked: an ignored one stays ignored, and a blocked one never arrives.
- When the call fails while the filter does not own the terminal, as when its shell has gone, it
  ends. It writes neither the rest of the replay nor the restore sequence.

`TLOGGER_TEST_TTIN_AFTER_WAKE`, for tests only, makes the filter send SIGTTIN before that call, as
a background read of the terminal would. With a check followed by SIGSTOP there, one `fg` would
not resume the replay. `tests/e2e-view-tty.bats` uses it with a scriptreplay that never reads.

## Moving the Kali image

Dependabot does not update the container image that `ci/test` starts. So `ci/test` pins
`kalilinux/kali-rolling` by digest, and a pull request of its own moves the pin.

The current digest of the `latest` tag, the index that covers every platform, is the `digest`
field of the Docker Hub tags API:

```bash
curl -fsS https://hub.docker.com/v2/repositories/kalilinux/kali-rolling/tags/latest | jq -r .digest
```

Put the digest after the `@` in `image=` in `ci/test`. In the pull request, say when Docker Hub
last updated the tag: its `last_updated` field.
