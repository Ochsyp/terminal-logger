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

Test data is synthetic only. None of these goes into the code, the tests, a commit or a pull
request:

- a real session log, or an rc such as `.zshrc`;
- a VPN profile or a screenshot;
- a host name, an address or an account.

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
1.13.0 or newer. The standard's `.github/standard/tests/lib.bash` needs that version, and
`tests/helpers.bash` sources it first:

```bash
bats tests/
```

A machine without zsh, util-linux `script`, `python3-pyte` and more skips the tests that need
them; with `TLOGGER_CI=1` set they fail instead. CI runs the whole suite in a pinned Kali
container, where no test may skip.

[docs/development.md](docs/development.md) has the rest:

- what the test files share, and how to run the suite as CI does;
- the rules for zsh code, for the prompt hooks and for the Python helper;
- the replay filter's allow-list, which is a contract;
- how to move the pinned Kali image.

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
- `README.md`, `CHANGELOG.md`, `SECURITY.md` and `LICENSE`;
- the user's pages in `docs/`: `guide.md`, `install.md`, `recording.md`, `settings.md`,
  `viewing.md`, `sealing.md`, `retention.md` and `discard.md`;
- `terminal-logger-release.json`, the manifest the build adds: schema 1, with the name, the
  version, the tag and the commit.

`ci/release-check` stops a build unless:

- the archive holds exactly those entries;
- `bin/tlogger` is executable;
- `VERSION` and the manifest both name the version being built.

What stays out, through the `export-ignore` lines of `.gitattributes`: the tests, the CI files,
the tooling, `docs/writing.md` and `docs/development.md`. A new page in `docs/` that users need
goes into the list of documents in `ci/release-check`. `tests/release-check.bats` fails until it
is there, or until `.gitattributes` keeps the page out.

The checks run at two times:

- `tests/release-check.bats` checks the archive of HEAD in every test run.
- The `release` workflow builds the archive twice, as a dry run, on each pull request that changes
  one of these:
  - `VERSION`, `.gitattributes` or `.github/standard.conf`;
  - the `release` or `image` workflow;
  - `.github/standard/bin/release-*`, or `lib.bash` or `conf` in that folder;
  - `ci/release-*`.

  A pull request that only adds a page to `docs/` starts no dry run, so the test above is what
  checks it.

Releases are not sealed (`SEAL=no`). They rely on GitHub's immutable releases, `SHA256SUMS` and
the build attestation. v0.2.0 alone carries a seal, the tag `seal/v0.2.0`, which stays as it is.

A bad release is handled as step 5 of [Releasing](#releasing) says. Users install only a release
that the releases page does not mark as a pre-release.

A user installs a release on their own machine, never a host for others:

1. They download the two assets with `curl` from the release's download URLs, which needs no login
   and no key.
2. They check the archive with `sha256sum -c SHA256SUMS` before they unpack it. The install block
   stops at that check when it fails.
3. Those signed in to the GitHub CLI can also run `gh attestation verify` on the archive. It
   proves that this repository's `release.yml` built it from `main`. The README and the guide show
   it as an optional extra, after the steps without a login, and `tests/lint.bats` keeps it so.
4. They unpack it anywhere and run `./bin/tlogger install` in the folder. That copies the release
   files to `~/.local/share/tlogger/releases/X.Y.Z`, points `~/.local/share/tlogger/current` at it,
   and keeps the release before it.
5. Install refuses an unpacked release whose manifest names another version than its `VERSION`. It
   also refuses to replace a newer release.

After each release, the first pull request sets `VERSION` to `X.Y.(Z+1)-dev`. So a checkout of
`main` after that pull request never installs as a released version, as
[Install from a checkout](docs/install.md#install-from-a-checkout) explains. A checkout of the
release commit itself, or of `main` until then, does.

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
4. Content: the README, the pages in `docs/`, `SECURITY.md`, `CHANGELOG.md`, the release notes, the pull
   request titles and bodies, and the issues name no machine, account, path, host or real data.
   Examples use only synthetic users and the documentation address ranges.
5. Private checks: the maintainer's private list ran, and its result is in the private notes.
6. Licence: `LICENSE` is MIT, with its copyright line.
7. Not checkable, and stated as such in each run: copies of the repository outside GitHub, and
   clone traffic older than 14 days.
