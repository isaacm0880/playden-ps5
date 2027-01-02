# Playden PS5 compatibility and background services — research tracker

Status: **research only; not implemented or console-validated**. Active priority: Linux/Docker build support; background downloads deferred while the upstream developer investigates them. Branch: `research/ps5-runtime-background-services`. The upstream/default branch is intentionally unchanged.

## Research goals

1. Understand why dynamic Windows child-process creation, nested process trees and process handles are limited by the pinned prospero-win runtime, especially for WebView2 and external launchers.
2. Establish a reproducible Linux host and PS5 app build, with optional Docker support.
3. (Deferred) Evaluate whether a persistent Playden download manager and web interface can run after closing the UI or switching to a game.
4. (Deferred) Ensure that background work **never mutates installed/game-active files** without an explicit safe install/commit phase.
5. Evaluate the PS5 13.60 kernel-dump research strictly as diagnostic context, not as proof that hypervisor control is required or sufficient.

See [Linux and Docker build support audit](linux-build-support.md) (active), [runtime and kernel findings](runtime-compatibility.md), and [background download/service proposal](background-downloads.md) (deferred).

## Confirmed from earlier local static review (not console verification)

The December 2026 Playden/firmware 13.60 research report reviewed the Playden source snapshot `ae6ab85` and pinned prospero-win `2692c7d`, **not necessarily the currently installed kit**. It reports:

- A configured concurrent, headless helper process with shared Wine-server transport exists.
- A separate launcher handoff path can return process handles referring to the caller; it is not a general parent-child contract.
- WebView2 requires dynamic nested process creation, lifecycle management, IPC and browser service roles. No WebView2 startup was reproduced on PS5.
- A raw 65,224,704-byte kernel dump contains candidate FreeBSD/Sony process, VM, IPC, scheduler, GPUVM and application lifecycle diagnostics. String matches alone do **not** establish exposed user APIs or permissions.
- Static Ghidra import used file offset zero as a workspace address; no verified runtime load base or relocations. No kernel modifications were tested.
- A PlaydenProbe Windows compatibility suite reportedly passed 11 applicable scenarios on Linux Wine 11.23, with WebView2 skipped because its browser runtime was missing; **PS5 results remain outstanding**.

These observations are evidence for investigation, not a platform-capability guarantee. Preserve exact pinned revisions and test environment in all future results.

## Read-only repository review as of 2027-01-01

- `src/web/service.h`: web access is owned by an in-app service/worker with explicit `SetEnabled` and `Shutdown`; supports logs, paired-browser files and quit requests.
- `src/web/server.h`: HTTP server owns listener and worker threads and exposes `Stop`; it does not by itself persist beyond process termination.
- `src/installs/install_service.h`: installation/download-related actions include install, uninstall, cancel, import, copy and move; safety analysis must follow their actual mutation paths.
- `docs/online-play.md`: documents the experimental Steam concurrent-client path; this does not imply unrestricted process trees.

## Acceptance gates

- First reproduce console behaviour on known firmware, title shell, installed kit revision and launch mode; capture error codes, timeouts, process identities and transitions.
- Keep standard Playden functional; enhanced privileges must be optional and detection must fail closed.
- Do not change kernel protections or attempt exploit deployment as part of this research.
- Do not publish the private kernel dump, decrypted game content, user credentials, account data or binary payloads.
- Prototype an independent service only after PS5 game-switch and process-lifetime probes establish that its survival is supported.
- Background transfers must be durable, resumable and staged, with no writes to live game installations (including metadata/deletions/renames) during active gameplay or when safe state is unknown.
- No release, merge or live-console deployment without a separate review.

## Suggested sequence

P0 (active): Linux/Docker build audit → native Linux baseline and host tests → Linux PS5 app cross-build → optional reproducible Docker/CI support. See the [phased plan](linux-build-support.md).

P1 (independent runtime research): console PlaydenProbe baseline → process lifecycle/IPC diagnosis. No inferred console support from host or cross-build results.

Deferred: background service lifetime, persistent queue, authenticated progress API, staged-download safety and explicit install coordination. Retain the proposal; revisit only after the maintainer's investigation or a request for collaboration.

P2: performance and GPU/scheduler work, **only if measured bottlenecks justify it**.

## Research sources

- Local report: `REPORT.md`, “Playden on PS5 firmware 13.60 — Windows helper compatibility”, dated 2026-12-28 (held locally, not copied into this repository).
- [Playden upstream](https://github.com/leolobato/playden-ps5)
- [Pinned prospero-win source](https://github.com/leolobato/prospero-win/tree/2692c7db5ccd39f1698cdf112faa1285abafbda8)
- [Microsoft WebView2 process model](https://learn.microsoft.com/en-us/microsoft-edge/webview2/concepts/process-model)

All proposed feature descriptions are hypotheses until source-level and console tests confirm them.
