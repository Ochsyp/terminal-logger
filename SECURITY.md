# Security policy

terminal-logger runs on a penetration tester's own Kali machine and records that machine's
terminals.

<!-- standard:begin reporting -->
## Reporting a vulnerability

Report a vulnerability through GitHub's private vulnerability reporting: the **Security** tab,
then **Report a vulnerability**. Do not open a public issue.
<!-- standard:end reporting -->

## Supported versions

Only the latest release gets security fixes, as a new release. There is no fixed response time.

## Scope

In scope:

- a way past the replay filter or the transcript's cleaning, so that a target's escape sequences
  reach your terminal;
- a way past seal, verify or `archive --verify`, so that a change to a sealed session or an
  archive goes unreported;
- a race on files, links or folder modes that lets someone else read, swap or add a log;
- `archive` copying, or `prune` removing, anything other than what its checks allow;
- a leak of log content to another user, another file or the network.

Out of scope, since tlogger does not protect against it:

- **Root, or your own user.** An attacker who is root, or your own user, on the machine that
  records can edit or delete the logs and seal them again with new sums. The sums show a change
  only against a copy kept apart from the logs.
- **A host that others use.** tlogger is not meant to run there.
- **The clock.** Every time in the logs, the seals and `PRUNED` comes from the local clock. There
  is no trusted timestamp.
- **An operator who does not want to be recorded.** Recording is not enforced: `tlogger stop`,
  `TLOGGER_DISABLE=1`, the `disable` file and manual mode all exist on purpose. tlogger records
  your own work as evidence; it is no tool for watching someone else.
- **Other shells and users.** Only the zsh terminals of the user who installed tlogger are
  recorded: not bash, not a graphical program and not another user, and not a terminal whose
  recording was paused or refused. A pause or a refusal holds for that shell alone, as
  [Auto mode](README.md#auto-mode) describes: in auto mode, every other terminal goes on
  recording and a new one records itself, and a shell inside another recorded terminal is in that
  terminal's recording, paused or not.
- **Its own environment.** tlogger trusts the environment it runs in: `PATH`, the config, and
  the variables that exist for the tests, such as `TLOGGER_PYTHON`, `TLOGGER_PROC`, `TLOGGER_NOW`,
  `TLOGGER_LOCK_WAIT` and `TLOGGER_TEST_TTIN_AFTER_WAKE`. Whoever can set them in your shell can
  change what tlogger runs and reads.
- **Forged stamps.** A stamp line in a transcript comes from the recorded output, which any
  program in the terminal could imitate; `commands.tsv` is the record of when each command
  started.
- **Target output.** What a target printed is hostile. `show` and `replay` filter it; a `cat` of
  `output.raw` to a terminal does not.

## Data that stays private

Never attach a real session log to a report, an issue, a pull request or a commit. A log holds
everything typed and shown in the recorded terminal, passwords included. Reproduce the problem
with synthetic data instead.

<!-- standard:begin automated-checks -->
## Automated checks

- **Secret scan.** The `secret-scan` workflow runs gitleaks (MIT, pinned by version and SHA-256,
  always with its default rules) and this repository's rule packs. It scans the commits of each
  pull request and each push to `main`, and the whole history every Monday and when run by hand.
  Positive controls run first, so a scanner that finds nothing fails. Findings are redacted.
  GitHub's secret scanning and push protection are on as well. GitHub turns the Monday run off
  after 60 days without activity in this repository; repo-standard's `tools/status` reports it.
- **Hooks.** The hooks in `.githooks/` check every commit and push on the maintainer's machine:
  content, path names, messages, ref names and identities, against the rule packs and a denylist
  that never leaves that machine. The maintainer also checks regularly, with repo-standard's
  `tools/status`, what reached GitHub, pull request texts and release notes included.
- **CI and releases.** The `ci` workflow checks the standard's copies, the privacy rules over the
  tree, the version, the changelog and the pull request, and runs the tests. The `release`
  workflow builds, attests and drafts each release, and verifies it once it is published.
- **Dependencies.** Dependabot watches the ecosystems in `.github/dependabot.yml`, with security
  updates on.

If a secret is ever committed, rotate it first, then remove it from the history.
<!-- standard:end automated-checks -->
