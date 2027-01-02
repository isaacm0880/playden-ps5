#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Phase 2 diagnostic: run the original host build prerequisites and configure on Linux,
# capture each stage, and stop at the first failure. Use a dedicated clean clone.
set -euo pipefail

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
cd "$root"
if [[ $(uname -s) != Linux ]]; then
    echo "This baseline is intended for a Linux host." >&2
    exit 2
fi
if [[ $(id -u) == 0 ]]; then
    echo "Run this script as your normal user in a dedicated checkout, not as root." >&2
    exit 2
fi

mkdir -p build
logs=$(mktemp -d "$root/build/linux-phase2-logs.XXXXXX")
printf 'Baseline logs: %s\n' "$logs"
printf 'stage\tstatus\n' > "$logs/results.tsv"

record() {
    local stage=$1 rc
    shift
    echo "=== $stage ==="
    if "$@" 2>&1 | tee "$logs/$stage.log"; then
        printf '%s\t0\n' "$stage" >> "$logs/results.tsv"
    else
        rc=$?
        printf '%s\t%s\n' "$stage" "$rc" >> "$logs/results.tsv"
        printf 'Stopped at %s (exit %s). See %s/results.tsv and %s/%s.log\n' \
            "$stage" "$rc" "$logs" "$logs" "$stage" >&2
        exit "$rc"
    fi
}

# Keep the native host compiler consistent across font baking, native
# dependency compilation and CMake; no PS5 compiler is used in Phase 2.
export CC=${CC:-clang}
export CXX=${CXX:-clang++}
export HOST_CXX=${HOST_CXX:-$CXX}
export JOBS=${JOBS:-6}
if [[ ! $JOBS =~ ^[1-9][0-9]*$ ]]; then
    echo "JOBS must be a positive integer." >&2
    exit 2
fi

preflight() {
    # Do not collect environment variables wholesale, remotes, tokens or account data.
    uname -sm
    cat /etc/os-release
    printf 'CC=%s\nCXX=%s\nHOST_CXX=%s\nJOBS=%s\n' "$CC" "$CXX" "$HOST_CXX" "$JOBS"
    git rev-parse HEAD || return $?
    git status --short || return $?
    local changes submodules tool
    changes=$(git status --porcelain --untracked-files=all) || return $?
    if [[ -n $changes ]]; then
        echo 'Use a clean dedicated clone. Existing changes will not be overwritten.' >&2
        return 2
    fi
    submodules=$(git submodule status --recursive) || return $?
    printf '%s\n' "$submodules"
    if grep -qE '^[-+U]' <<< "$submodules"; then
        echo 'Initialize the pinned submodules first: git submodule update --init --recursive' >&2
        return 2
    fi
    for tool in git cmake ctest ninja "$CC" "$CXX" "$HOST_CXX" pkg-config python3 curl shasum patch tar; do
        if ! command -v "$tool"; then
            echo "Missing tool: $tool" >&2
            return 2
        fi
    done
    cmake --version || return $?
    ninja --version || return $?
    "$CC" --version || return $?
    "$CXX" --version || return $?
    python3 --version || return $?
    pkg-config --modversion sdl2
}

record preflight preflight
record fonts bash scripts/build-homebrew.sh --prepare-fonts-only
# Existing script rebuilds only its generated host dependency prefix and
# verifies pinned download/patch hashes. Never run it against a shared prefix.
record host-dependencies bash scripts/network-deps/prepare-host-deps.sh
# The original preset still contains the macOS-only host restriction.
# A fresh separate CMake tree records the real first failure without changing it.
record configure cmake --fresh --preset homebrew-host -B "$root/build/linux-phase2-baseline"
echo "Configure succeeded; no compile or console test was attempted."
echo "Results: $logs/results.tsv"
