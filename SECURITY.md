# Security policy

terminal-logger runs on a penetration tester's own Kali machine and records that machine's
terminals.

<!-- standard:begin reporting -->
## Reporting a vulnerability

Report a vulnerability through GitHub's private vulnerability reporting: the **Security** tab,
then **Report a vulnerability**. Do not open a public issue.
<!-- standard:end reporting -->

## Supported versions

Only the latest release gets security fixes, as a new release. One maintainer looks after the
project, so there is no fixed response time.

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

- **Root, or your own user, on the machine that records.** Anyone who can write the log folder as
  you, or as root, can edit or delete the logs and seal them again with new sums.
  [Keep a copy of the sums](docs/sealing.md#keep-a-copy-of-the-sums) says what still shows the
  change.
- **A host that others use.** tlogger is not meant to run there.
- **The clock.** Every time in the logs, the seals and `PRUNED` comes from the local clock. There
  is no trusted timestamp.
- **An operator who does not want to be recorded.** Recording is not enforced: `tlogger stop`,
  `TLOGGER_DISABLE=1`, the `disable` file and manual mode all exist on purpose. tlogger records
  your own work as evidence; it is no tool for watching someone else.
- **Other shells and users.** Only the zsh terminals of the user who installed tlogger are
  recorded. Not recorded are bash, a graphical program, another user, and a terminal whose
  recording was paused or refused, as [Auto mode](docs/recording.md#auto-mode) describes.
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

Never attach a real session log to a report or an issue. A log holds
everything typed and shown in the recorded terminal, passwords included. Reproduce the problem
with synthetic data instead.

<!-- standard:begin automated-checks -->
## Automated checks

- **Secret scan.** The `secret-scan` workflow runs gitleaks and this repository's rule packs over
  the commits of each pull request and each push to `main`. It scans the whole history every
  Monday and when run by hand.
  - Gitleaks (MIT) is pinned by version and SHA-256, and always runs with its default rules.
  - Positive controls run first, so a scanner that finds nothing fails.
  - Findings are redacted.
  - GitHub's secret scanning and push protection are on as well.
  - GitHub turns the Monday run off after 60 days without activity in this repository; the
    maintainer's audit, below, reports it.
- **Hooks.** The hooks in `.githooks/` check every commit and push on the maintainer's machine.
  They check content, path names, messages, ref names and identities against the rule packs and
  a denylist that never leaves that machine.
- **Audit.** The maintainer regularly audits every repository of the standard on GitHub, and
  checks what reached it, pull request texts and release notes included.
- **CI and releases.** The `ci` workflow runs the tests and checks the standard's copies, the
  privacy rules over the tree, the version, the changelog and the pull request. Unless
  `.github/standard.conf` sets `RELEASE_KIND=legacy`, the `release` workflow builds, attests and
  drafts each release, and verifies it once it is published.
- **Dependencies.** Dependabot watches the ecosystems in `.github/dependabot.yml`, with security
  updates on.

If a secret is ever committed, rotate it first, then remove it from the history.
<!-- standard:end automated-checks -->
