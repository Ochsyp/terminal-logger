#!/usr/bin/env bats
# Tests of ci/test, which runs the suite in the pinned Kali container. A stand-in docker first on
# PATH records its arguments and writes two TAP files into the folder mounted at /tap, so that no
# container runs. On CI the TAP files go to RUNNER_TEMP/kali-suite. Elsewhere they go to a new
# folder that mktemp makes, never to a fixed name in a shared temp folder, which another user
# could make first.

bats_require_minimum_version 1.5.0

load helpers

# Run before each test by bats.
# Gives the test its own HOME and TMPDIR, and puts the stand-in docker first on PATH.
setup() {
    isolate_home
    unset RUNNER_TEMP
    mkdir -p "$HOME/bin"
    # shellcheck disable=SC2016 # The stand-in expands these, not this file.
    printf '%s\n' '#!/bin/bash' \
        'printf "%s\n" "$@" > "$HOME/docker-args"' \
        'for arg in "$@"; do' \
        '    if [[ $arg == *:/tap ]]; then' \
        '        printf "1..1\nok 1 x\n" > "${arg%:/tap}/user.tap"' \
        '        printf "1..1\nok 1 y\n" > "${arg%:/tap}/root.tap"' \
        '    fi' \
        'done' > "$HOME/bin/docker"
    chmod +x "$HOME/bin/docker"
    export PATH="$HOME/bin:$PATH"
}

# Print the folder that the last ci/test run mounted at /tap.
tap_folder() {
    local arg
    while IFS= read -r arg; do
        if [[ $arg == *:/tap ]]; then
            printf '%s\n' "${arg%:/tap}"
        fi
    done < "$HOME/docker-args"
}

@test "ci/test off CI puts the TAP files in a new private folder, not a fixed name in TMPDIR" {
    local dir
    # Made first by someone else: ci/test must not write there.
    mkdir -m 777 "$TMPDIR/kali-suite"
    cd "$REPO_ROOT"
    run bash ci/test
    [ "$status" -eq 0 ]
    dir=$(tap_folder)
    [ -n "$dir" ]
    [ "$dir" != "$TMPDIR/kali-suite" ]
    [[ $dir == "$TMPDIR"/* ]]
    [ "$(stat -c '%a %U' "$dir")" = "700 $(id -un)" ]
    [ -f "$dir/user.tap" ] && [ -f "$dir/root.tap" ]
    [ -z "$(ls -A "$TMPDIR/kali-suite")" ]
}

@test "ci/test on CI puts the TAP files in RUNNER_TEMP/kali-suite" {
    export RUNNER_TEMP="$BATS_TEST_TMPDIR/runner"
    mkdir -p "$RUNNER_TEMP"
    cd "$REPO_ROOT"
    run bash ci/test
    [ "$status" -eq 0 ]
    [ "$(tap_folder)" = "$RUNNER_TEMP/kali-suite" ]
    [ -f "$RUNNER_TEMP/kali-suite/user.tap" ]
}
