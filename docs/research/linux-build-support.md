# Linux and Docker build support — Phase 1 audit

**Status:** Phase 2A real Linux baseline reached the confirmed macOS-only guard. Phase 2B experimental Linux host preset and CMake integration added; post-change configure passed on CachyOS, and the first compile failure is addressed by a selected upstream portability patch set. A subsequent compile exposed recursive parser entry types incompatible with the Clang 23/libstdc++ 16 combination; candidate parser portability fix added. Full build and CTest pending. Docker build, PS5 package generation and console validation are not yet tested.  
**Date:** 2027-01-02.  
**Audited Playden source:** `36ef88179bab5dbbb1bcc4119c7a85baba291e32` (research branch was three documentation-only commits ahead of this base).  
**Working branch:** `research/ps5-runtime-background-services`.

## Objective and priorities

Enable contributors using Linux (initially x86-64) to build and test Playden and, separately, cross-build its PS5 title without needing a Mac. Docker should be an optional reproducible build environment, not an emulator or a PS5 deployment mechanism.

Background downloads are deferred while the upstream developer investigates them. This work is independent of the runtime's child-process limitations and does not change runtime privileges, title lifecycle, versioning, kit trust, dependency pins, package identity or release files.

## Repository instructions

[AGENTS.md](../../AGENTS.md) and [CLAUDE.md](../../CLAUDE.md) are byte-identical at the audited revision. Both are useful: they set the canonical build/test commands, pin hygiene, separate native-policy host tests, and contribution rules. They currently describe an Apple Silicon macOS desktop host and a separate Linux x86-64 runtime-kit builder. Run CTest rather than individual executables; many tests receive arguments from CMake. Report console testing separately. Upstream contributions should be narrowly scoped, based on `develop`, not `main`; only the maintainer releases kits. This audit is on the existing fork research branch, not an upstream PR.

## Three different build products

| Product | Present documented workflow | Linux support assessment |
| --- | --- | --- |
| Desktop development UI / host tests | `scripts/build-homebrew.sh`, `cmake --build --preset homebrew-host`, `ctest --preset homebrew-host --output-on-failure` on macOS | **Confirmed blocked at configure** by the explicit non-Apple guard. Linux port is plausible but unverified. This host app is for development/simulation, not running Windows games on Linux. |
| PS5 Playden application title | `scripts/build-homebrew-ps5.sh`; builds locally into `build/homebrew-ps5/dist/FAKE77031` | **Not documented as supported on Linux.** The PS5 CMake branch returns before the macOS-only host guard; many scripts already have portable branches. Test separately, and retain all existing validation. |
| Wine/Mesa/Prospero runtime kit | Linux x86-64 builder for Wine/Mesa and other cross-build pieces; native shell and packaging performed on the maintainer's Mac | **Partly Linux already.** End-to-end from a clean machine is not documented; kit H inputs (including earlier template bottle/file list) and local paths are additional blockers. Do not treat this as a normal app build prerequisite. |

Source of the current supported workflow: [docs/building.md](../building.md), [CMakePresets.json](../../CMakePresets.json), [scripts/build-kit-cross.sh](../../scripts/build-kit-cross.sh), [tools/kit-h/README.md](../../tools/kit-h/README.md).

## Confirmed findings and investigation targets

| Area / evidence | Finding | Proposed treatment |
| --- | --- | --- |
| [cmake/HomebrewUI.cmake](../../cmake/HomebrewUI.cmake), approx. lines 360–393 | PS5 branch calls `playden_add_homebrew_ps5_title()` and returns; the remaining host branch aborts with `The direct ps5-homebrew-ui host currently supports macOS only`. | After collecting baseline logs, allow an explicit Linux host branch while retaining the Apple path and rejection of unsupported hosts. Do not remove the PS5 split. |
| [CMakePresets.json](../../CMakePresets.json), [scripts/build-homebrew.sh](../../scripts/build-homebrew.sh) | Only the `homebrew-host` preset exists and is labelled macOS. Script hardcodes that preset and its build path; font baker uses `HOST_CXX` (default `clang++`). `--prepare-fonts-only` stops before configuring the host UI. | Keep existing preset working; add a separate Linux preset and make host preset/output selection consistent. Validate native font baking first. |
| [src/homebrew/host.cpp](../../src/homebrew/host.cpp), especially the SDL/GL context setup (~548–557) | Host uses SDL2 and an OpenGL 4.1 core, forward-compatible context. Apple-specific compile flags (`GL_SILENCE_DEPRECATION`, suppressed deprecation warnings) are currently unconditional in the non-PS5 branch. | Install/link Linux SDL2 and OpenGL; scope Apple-only definitions. Check GL symbol declarations, context creation, input, assets and rendering. Do not assume header availability implies a working graphics context. |
| Pinned [HUI platform_host.cpp](https://github.com/leolobato/ps5-homebrew-ui/blob/635d165ac095f3937b0553877028ee1ee99defcf/host/platform_host.cpp) and [gfx/gl.hpp](https://github.com/leolobato/ps5-homebrew-ui/blob/635d165ac095f3937b0553877028ee1ee99defcf/src/gfx/gl.hpp) | HUI explicitly calls its host services Linux/WSL; uses POSIX clock/sleep; OpenGL header selects `<OpenGL/gl3.h>` on Apple and `<GL/glcorearb.h>` elsewhere. | Encouraging evidence for reuse without a UI rewrite. Verify Linux function prototypes (e.g. whether `GL_GLEXT_PROTOTYPES` is needed), linker symbols and shader execution. Keep HUI pin and clean checkout checks. If a reusable HUI fix is necessary, propose it there separately. |
| [cmake/SteamBackend.cmake](../../cmake/SteamBackend.cmake) and [scripts/network-deps/prepare-host-deps.sh](../../scripts/network-deps/prepare-host-deps.sh) | Apple frameworks guarded by `APPLE AND NOT PLAYDEN_PLATFORM_PS5`; pinned curl/Mbed TLS source archives and patches are built locally, host archive outputs not hash-pinned. `sysctl` falls back to `getconf`. | Build from the existing pinned sources, not distro curl. Verify pthreads/TLS, header and patch hashes. Separate Linux and macOS host dependency prefixes/caches. |
| [scripts/with-env.sh](../../scripts/with-env.sh), [scripts/fetch-deps.sh](../../scripts/fetch-deps.sh) | LLVM 18 selected through Homebrew or `llvm-config-18`/explicit `LLVM_CONFIG`; archive unpacking already has a Darwin vs GNU `ar` path for the pinned Ubuntu compiler-rt .deb. Uses `shasum`, Python, curl, unzip and tar with zstd. | Test tool discovery with explicit LLVM path on Linux, standard command availability, exact input hashes, archive extraction and SDK wrapper execution. Provision compatible utilities, not unchecked substitutes. |
| [scripts/build-homebrew-ps5.sh](../../scripts/build-homebrew-ps5.sh), [cmake/HomebrewPS5.cmake](../../cmake/HomebrewPS5.cmake), [cmake/PreparePS5HostTools.cmake](../../cmake/PreparePS5HostTools.cmake) | PS5 script prepares fonts and helper/network inputs, invokes SDK CMake and runs `tests/test_native_package_identity.py`. CMake builds two native host tools using hard-coded `/usr/bin/c++` in its custom command, links zlib, and verifies generated `libc.prx` against its pinned SHA-256. | Expose/select native host C++ compiler if required, separate it from cross compiler, install zlib development headers, verify generated artifact hashes before proceeding. A compiler difference is a reproducibility issue, not permission to change the expected hash. |
| [scripts/network-deps/prepare-ps5-deps.sh](../../scripts/network-deps/prepare-ps5-deps.sh), [dependencies.lock.json](../../dependencies.lock.json) | PS5 static libraries are expected to be byte-reproducible and hash-pinned; scripts record toolchain/compiler identities and map paths. Lock also records Apple clang 17, CMake 3.30.3, Ninja 1.13.2 and SDL2 compatibility version as the known host toolchain. | Linux LLVM 18 may differ from the maintainer's binary even with the same major version. Compare compiler version, hashes and full provenance; stop on mismatch. Do not disable, repin, or weaken checks. |
| [scripts/payload-sdk/build.sh](../../scripts/payload-sdk/build.sh) | Special SDK archive rebuild defaults to Homebrew LLVM/LLD 22, with `LLVM_BINDIR` and `LLD` overrides. | This is **not** needed to consume the existing pinned SDK archives for a regular build. Treat rebuilding inputs as separate work; preserve pins. |
| [.github/workflows/ready-for-build.yml](../../.github/workflows/ready-for-build.yml) | Ubuntu runner updates issue roadmap status in the upstream repo, not a Playden compile/test job. | No Linux build success inferred from this workflow. Introduce a compile/test CI check only after local verification, without release/publish/deployment. |
| [docs/building.md](../building.md), [tools/kit-h/README.md](../../tools/kit-h/README.md) | Full clean-room kit still needs earlier kit artifacts and maintainer-local inputs; cross-build shell has already been designed for a Linux x86-64 builder. | Reuse its documented process later; inventory authorised inputs and obtain maintainer guidance rather than pull unrelated game data or reproduce kit artifacts blindly. |

Potential additional portability issues (not yet confirmed): BSD/macOS-specific socket flags, filesystem/path semantics, compiler/library API differences, shader/gl loader differences, missing transitive link libraries, case-sensitive paths, and tests that assume macOS temporary-directory conventions. A real clean Linux compile and full CTest run are required to enumerate these.

## Phased implementation and acceptance gates

The following steps are **proposed**, not executed in this audit.

### Phase 2 — native Linux baseline and host builds

1. Start from a fresh clean clone/worktree on the research branch; use a physical path (no symlink components). Initialize the exact recorded submodules, no `--remote` and no dirty submodule edits.
2. Prefer an Ubuntu 24.04 x86-64 candidate with explicit LLVM 18 toolchain; later validate CachyOS/Arch without relying on its newest compiler for PS5 cross builds. Record distro, architecture, CMake, Ninja, SDL2, OpenGL implementation, native C/C++ compiler, LLVM and linker versions. Verify package availability with the host's package manager before selecting versions.
3. Candidate dependencies: Bash, Git, CMake >= 3.24 (prefer the recorded version or compatible), Ninja, pkg-config/pkgconf, native C/C++ compiler supporting C++20, Python 3, curl, CA certificates, patch, make, binutils, Perl/shasum, unzip, tar/xz/bzip2/zstd, zlib development headers, SDL2 development files and Linux OpenGL/GL core headers/libraries. LLVM/Clang/LLD 18 and SDK tools are needed for PS5 later. Mesa software GL and Xvfb are useful optional graphics-test dependencies.
4. Capture a baseline of the unmodified tree: run `scripts/build-homebrew.sh --prepare-fonts-only`, then `scripts/network-deps/prepare-host-deps.sh`, then the host configure. Record exact first failure instead of attributing all failures to the Apple guard.
5. Add a Linux preset and narrowly scoped CMake/script fixes. Keep macOS behaviour and original preset working. Do not alter platform policies just to pass compilation. Prefer existing abstraction layers.
6. Build all host targets and run full CTest (not just `playden-homebrew`). Exercise signed-out simulation with synthetic data on the Linux desktop; test keyboard/controller, fonts, navigation and asset paths. With Mesa software GL/Xvfb, smoke-test the UI without requiring a GPU.

**Pass:** native clean configure and full compile, all applicable host tests passed or each failure/skip explicitly justified, synthetic desktop smoke test, unchanged dependency and trust pins, and macOS regression test evidence requested from a Mac. Host tests do not validate PS5 execution.

### Phase 2A — baseline collection (started 2027-01-02)

A diagnostic helper is available at [scripts/linux-host-baseline.sh](../../scripts/linux-host-baseline.sh). Run it as an ordinary user from a **dedicated clean Linux clone** with initialized pinned submodules. The script writes local logs below `build/linux-phase2-logs.*`, builds the existing native font assets and pinned host dependencies, and configures the unmodified host preset in a fresh separate CMake build directory. It stops at the first failure, records the stage and exit code, and does not upload logs, change source/pins, compile the PS5 title or deploy anything. It rebuilds its generated local host dependency prefix; do not use a shared checkout or prefix.

For the initial real baseline, the fork owner's x86-64 CachyOS desktop is a practical target (Ryzen 5 5600X, 32 GB RAM, local display). An Ubuntu clean environment remains the reference candidate to validate separately; prefer an Ubuntu container/VM on the desktop or a suitably provisioned VPS rather than burden a production service host. Do not depend on Arch's current LLVM version for Phase 3 PS5 artifacts. For Phase 2 native compilation only, a system Clang supporting C++20 is appropriate.

```bash
git clone --branch research/ps5-runtime-background-services --recurse-submodules https://github.com/isaacm0880/playden-ps5.git playden-linux-research
cd playden-linux-research
JOBS=6 bash scripts/linux-host-baseline.sh
```

Install native build prerequisites listed above first. Run from a clean physical Linux path, not a NAS mount or symlink. Report `results.tsv` and the failing stage log (review for local paths/private data before sharing). A nonzero configure status at the macOS guard is expected but not presumed; do not remove the guard until the first real result is recorded. If configure unexpectedly succeeds, the baseline still stops before compiling the application.

**Validation so far:** Bash syntax check and four mocked workflow cases passed (configure failure exit 42, font failure exit 7, clean simulated success exit 0, dirty checkout refused exit 2). These verify the diagnostic control flow only, not Playden compilation. The current assistant workspace lacked CMake/Clang, and an HTTPS Git clone attempt failed certificate-chain verification; no certificate verification was disabled. The real Linux baseline was subsequently supplied by the contributor, as recorded below.

### Phase 2A — real baseline result (contributor-supplied)

CachyOS x86-64, Clang/Clang++ 23.1.5, Python 3.13.15. The diagnostic reached the configure stage after font preparation and the pinned host dependency build. CMake detected working C/C++ compilers, found Threads, and passed `playden_mbedtls_threading_links`. It then stopped at the expected non-Apple guard in `cmake/HomebrewUI.cmake:384` with exit code 1. No GL detection or Playden compilation occurred yet. This is a real baseline configure failure, not an inferred one.

### Phase 2B — experimental native host integration

- Allow Linux explicitly in the desktop host CMake path; leave the separate PS5 path unchanged and other unsupported hosts rejected.
- Keep Apple's GL deprecation settings on Apple only; expose `GL_GLEXT_PROTOTYPES=1` to the Linux HUI target and downstream consumers using its pinned `<GL/glcorearb.h>` declarations.
- Add `homebrew-host-linux` configure/build/test presets with a separate output directory; preserve the existing macOS preset.
- Select the Linux preset automatically in `scripts/build-homebrew.sh` on Linux, preserving the fonts-only early exit used by PS5 packaging.
- Preserve dependency pins, trust, app version, runtime logic and packaging policy.

Local checks here: Bash syntax, JSON/preset structure, mocked Linux and Darwin configure/build/launch paths, mocked fonts-only early exit, and exact comparison of the existing separate PS5 CMake branch. No real compile or CTest run here; the contributor's PC is the execution host for those.

After fetching the latest branch in the dedicated checkout, reuse the host dependency prefix already built by the baseline:

```bash
git pull --ff-only
CC=clang CXX=clang++ cmake --preset homebrew-host-linux
cmake --build --preset homebrew-host-linux --target playden-homebrew --parallel 6
```

If these pass, build all targets and run the full host suite from a graphical desktop session:

```bash
cmake --build --preset homebrew-host-linux --parallel 6
ctest --preset homebrew-host-linux --output-on-failure --parallel 4
build/homebrew-host-linux/playden-homebrew --simulation --scenario signed-out
```

Record exact configure/compiler/link/test failures, without disabling tests, changing pins, using live game data, deploying to a console or claiming a successful build before evidence. The historical Phase 2A baseline is the earlier revision; its original macOS rejection should not be expected after the candidate is applied.

### Phase 2C — first real Linux compile and selected upstream fixes

The contributor's CachyOS run at `6f7825a` configured successfully with Clang 23.1.5, PkgConfig 3.0.11, SDL2 2.32.74, and system OpenGL (`libOpenGL.so`); CMake generated the Ninja build. Compilation reached target 93/480 before Ninja stopped. C++17 extension warnings appeared in CloudChoice and install service code; the first hard error was `std::uint64_t` missing in `src/runtime/publication_contract.cpp` (missing `<cstdint>`).

The proposed upstream [#1665](https://github.com/leolobato/playden-ps5/pull/1665) by sSpeaker contains this exact fix. We applied only its context-matching CMake and source portability hunks from head `cffb3c0e7092d5fe41b686d73afb10a488180824` to the existing fork branch, with attribution here. The remainder of that PR, its separate [#1664](https://github.com/leolobato/playden-ps5/pull/1664) UI bug fix, and its test-specific modifications remain unintegrated. This avoids merging unrelated develop changes.

- Include `<cstdint>` directly; select C++20 and hidden C++ symbols for Linux host builds only.
- Use a non-const chrono duration as the duration cast target; explicitly construct CloudChoice values.
- Introduce the shared stat-time header and use it in the file-move code and existing nanosecond change test. Preserve same timestamp comparison semantics.
- Do not change the SDK, runtime kit pin, package identity or version, or test assertions to hide failures.

**Local targeted validation:** With GCC 14.2 and the actual pinned prospero-win contract headers, the unmodified publication-contract translation unit failed with missing `std::uint64_t`; the corrected unit passed syntax compilation. A small synthetic test of the Linux stat-time helper passed. All selected upstream hunks matched the fork's existing file context exactly. Remaining selected changes and the full build, CTest, macOS and PS5 behaviour are unverified. No console deployment or binary publication.

Next: pull the branch, regenerate the existing Linux preset, and resume the app build. C++20/visibility changes will trigger some recompilation; keep the existing dependency prefix.

### Phase 2D — recursive parser storage on CachyOS

The contributor's log at `49f3262` shows CMake reconfiguration succeeded and the previous `std::uint64_t` error no longer appeared. The next build stopped at 89/464 tasks after errors in `binary_kv.cpp`, `vdf.cpp`, `workshop_acf.cpp` and `app_info.cpp`. Clang 23.1.5 using libstdc++ 16 rejects recursive `std::vector<std::pair<std::string, Node>>` and `VdfNode` equivalents when pair's type traits require the node to be complete.

The candidate replaces the two recursive pairs with forward-declared vector entry types defined after their node. Preserve ordered by-value children, first/second field access, structured bindings, emplace calls, duplicate-key and parser rules, caps and existing signatures. Add a text VDF regression test for duplicate order, deep-copy independence and move semantics. No dependency, console or packaging changes.

**Local validation (GCC 14.2):** existing steam VDF and binary KV tests plus the new VDF test passed in C++17 and C++20 modes; app-info syntax checks and existing Workshop ACF tests also passed in both modes (six test-suite executions and two syntax checks). The unmodified recursive representation also passes the parser tests on GCC 14.2, so the exact libstdc++ 16 compile failure cannot be independently reproduced here. The contributor must verify this candidate with the original Clang 23/libstdc++ 16 toolchain. Full CTest, macOS and PS5 execution remain untested.

### Phase 3 — Linux PS5 app cross-build (independent track)

1. Fetch pinned SDK archives using the existing script; verify hashes and test tool executability/architecture. Run `scripts/with-env.sh` with an explicit known LLVM 18 configuration and record the actual compiler/linker.
2. Build the existing font assets, native host tools and PS5 network libraries using separate native/target compilers; compare generated hashes to the lock. Investigate exact mismatches (compiler provenance, flags, paths, archive ordering), without changing checks or pins.
3. Run the existing `scripts/build-homebrew-ps5.sh` local dev-build workflow through its package-identity check. Compare package manifest, target architecture and required files against the established macOS baseline, separating expected build metadata from actual content differences.

**Pass:** reproducible local package cross-build from a fresh checkout, existing input and generated-artifact validation all pass, package identity checks pass, no unexpected diffs in source, pins or packaging policy. No console, deployment, release upload or binary commit. A cross-build is not a console runtime test.

### Phase 4 — Docker and compile-only CI

- Add an opt-in `linux/amd64` build container after the preceding workflows work natively. Candidate Ubuntu 24.04 base; record and pin the tested image digest/tool package versions. Provide distinct commands/targets for host tests and PS5 cross-build.
- Use unprivileged non-root execution (or mapped UID/GID), no privileged mode, Docker socket, console/LAN host networking, credentials, Steam accounts or private game input. Build with synthetic fixtures. Permit dependency-download networking only as needed; test from a populated cache without network where feasible.
- Separate mounted output and cache directories by target, platform, toolchain and input hashes. Avoid copying host dependency archives across architectures. Preserve Git metadata for pinned revision and build identity verification; keep source read-only where practical or build from a clean writable clone inside the workspace. Exclude build trees, user data and secrets from the context.
- Record versions, build/test logs, dependency manifests and local hash comparisons. Provide one clean rebuild and one warm-cache run. Avoid any automated release, container registry publication, binary upload or console access; CI should report only compile/test status and non-sensitive logs.
- Keep macOS host build supported and compare the two host test suites; consider a fork-only manual compile/test workflow initially.

**Pass:** a second contributor can build and test using the documented container invocation, cold and warm builds work, output ownership is correct, validation remains enforced and the existing macOS commands are unaffected. No binary publication.

### Phase 5 — optional full runtime-kit feasibility

Inventory all exact inputs from the maintainer's workflow, existing kit tools, Linux Wine/Mesa builder and native shell packaging. Define authorised, reproducible input acquisition and distinguish full clean builds from incremental builds based on earlier kits. Do not change kit trust or claim a reproducible release. This phase is deliberately independent of the Playden application build and may require maintainer collaboration.

## Baseline evidence to collect at next session

Run from the clean Linux checkout (commands shown for evidence collection; not executed):

```sh
git status --short
git rev-parse HEAD
git submodule status --recursive
uname -m
cat /etc/os-release
cmake --version
ninja --version
clang++ --version
llvm-config-18 --version
pkg-config --modversion sdl2
scripts/build-homebrew.sh --prepare-fonts-only
scripts/network-deps/prepare-host-deps.sh
cmake --preset homebrew-host
```

Log the last command even if the expected macOS guard appears; preceding prerequisites may fail earlier. After validated Linux-specific changes, use the new Linux preset for full build and CTest. Do not use a real Steam login, console tools or deployment scripts for these steps.

## Audit limitations

This document is based on repository source and pinned HUI source inspected via GitHub. No dependency archives were downloaded, no native executables compiled, no Docker image built, no PS5 package generated, and no hardware or game tested. The full source tree has not been compiled on Linux and additional blockers are expected. The runtime kit's reproducibility on a fresh machine remains unknown. The initial Linux distro and Docker design are recommendations, not validated configurations.
