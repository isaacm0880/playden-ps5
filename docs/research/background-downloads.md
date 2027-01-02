# Persistent downloads and web interface — feasibility and safety proposal

Status: **deferred; proposal retained, not implemented**. The fork owner reports that the upstream developer plans to investigate background downloads soon. Avoid duplicating that work on this research branch unless the maintainer requests collaboration; prioritise [Linux and Docker build support](linux-build-support.md) for now. The remainder records the earlier proposal for reference.

The critical unknown is whether GameOS allows a standalone Playden-owned network process to remain running after the foreground app closes or while a separate game title is active. Hypervisor bypass does **not** prove persistence. First test with a benign network heartbeat, no game-content writes.

## Desired behaviour

- Continue queued, resumable downloads while the Playden UI is closed or another game runs, *only if the platform safely permits background execution*.
- Keep an authenticated and paired web UI available, showing per-job progress, status, total/transferred bytes, speed, ETA and queue state; allow pause/resume/cancel subject to access controls.
- Keep web connectivity distinct from console foreground UI lifecycle, including loss/recovery of IP/network, service restarts and title transitions.
- Preserve user choice: configurable background mode and bandwidth/cpu/disk limits; pause automatically on resource pressure and never jeopardise gameplay.
- Completed downloads become **staged**, not automatically installed or injected into a running game.

## Current code anchors (reviewed headers; implementation requires deeper audit)

- `src/web/service.h`: the current web `Service` has `SetEnabled`, `Shutdown`, pairing, a file catalog, quit request and state snapshots. A thread owned by this same process cannot survive the host process closing.
- `src/web/server.h`: an HTTP listener with worker threads and explicit `Start`/`Stop` methods; no evidence of separate process persistence.
- `src/installs/install_service.h`: requests may install, uninstall, copy or move games. Audit *all* mutation paths before moving components out of process.
- `docs/online-play.md`: describes a concurrent helper for a game title; it does not establish that arbitrary background services persist on GameOS.

## Candidate architecture (conditional on lifetime feasibility)

```text
Playden UI (transient) ------ authenticated local IPC ------ Background service (independent)
      |                                                        |-- Download queue/journal
      |                                                        |-- Transfer-only workers
      |                                                        |-- Paired/authenticated web API
      |                                                        |-- Staging area, integrity checks
      |                                                        +-- Safe-state observer (fail closed)
      +---------------- install coordinator -------------------+
                                   |
                             Installed games
                      (no background mutation)
```

A standalone service must have **an independently supported lifecycle**. A detached thread within Playden is not sufficient. If persistent execution is unsupported, provide a fully functional **foreground-only fallback** and resumable queue on next launch. Do not silently keep an invisible privileged process or bypass title isolation.

## Required safety invariants

1. **Transfer vs installation separation:** downloads only write to a dedicated staging directory, never the installed game tree, Wine bottles, manifests, registrations, shared patches or game-specific active files. No overwrites/deletes/renames of live game content.
2. **Unknown state means unsafe:** if game-in-use state cannot be established reliably (especially when Playden UI is closed), **do not commit, install, update, uninstall, move, rename or delete** game assets. Staging and checksum verification may continue in safe temporary paths.
3. **Install only via coordinated commit:** reopening Playden is necessary but not sufficient. Explicitly confirm affected game/title is not running, no active file handles/in-flight work remain, and ownership is obtained with an exclusive install lease. Revalidate immediately before each commit.
4. **Atomicity/recovery:** write journaled job state; use checked temporary names, fsync where supported, validate hashes/signatures, and commit only by a filesystem-safe transaction/rename when possible. For cross-volume moves, plan copy/verify/switch/cleanup and rollback. Never leave partial game installs visible.
5. **Independent identities:** enforce one authoritative queue and single writer per game. UI/web requests are commands, not direct filesystem writes. Use generation tokens and expiration for stale clients.
6. **Web security:** protect progress/private metadata and all controls behind existing pairing/auth, restrict paths and user-supplied names, rate-limit requests, enforce CSRF/origin protections as appropriate; avoid exposing cookies/Steam/GOG credentials.
7. **Resource boundaries:** cap bandwidth, CPU, descriptors and disk I/O; reserve free space for a running game and storage operations; have finite timeouts and graceful pause/retry.
8. **No privileged shortcuts:** do not assume hypervisor access can safely defeat GameOS application protections or guarantee a service survives title switching.

## Suggested state machine

`queued → downloading → verifying → staged → awaiting-safe-install → installing → installed`

Also handle `paused`, `retryable-error`, `cancelled`, `blocked-unsafe`, and `recovery-required`. Only `installing` may mutate installed files, under the exclusive install coordinator. Download progress and install progress should be separate API fields.

## Read-only progress API proposal (illustrative, not existing endpoints)

- `GET /api/downloads` — authenticated queue snapshot including job IDs and states.
- `GET /api/downloads/{id}` — bytes total/done, speed, ETA, retry reason, staged/commit state.
- `POST /api/downloads/{id}/pause|resume|cancel` — authenticated, validated queue commands.
- `GET /api/service/status` — service version, uptime, foreground title/safety **unknown** flag, last heartbeat.

Do not implement routes until the current web API, pairing policy and conflict semantics have been audited. Avoid leaking private filesystem paths.

## Validation plan

1. **Feasibility probe:** start a harmless external process and HTTP heartbeat; close Playden, start a game, switch titles and suspend/resume. Confirm observed process lifetime and network access; record firmware, loader and platform APIs. No exploit escalation.
2. **Host-only queue model:** unit tests with fake download streams; kill/restart service, disk-full, duplicate requests, stale locks, simultaneous UI/web actions and rollback.
3. **Never-modify-active-game tests:** mark game running/unknown and assert no writes, metadata updates, rename, cleanup or uninstall in its tree, including when UI is absent.
4. **Staging integrity:** resume partial ranges, verify final hashes, quota and low-disk policy, deterministic corruption cleanup.
5. **Safe installation:** game stopped, explicit ownership/lease, recheck on commit, crash injection and recovery, cross-volume and restart tests.
6. **Web progress:** paired access only, read-only default, bounded polling, correct bytes/speed/ETA and errors; unpaired clients denied.
7. **Gameplay contention:** online session latency, storage I/O and CPU load with adjustable throttling. Stop or pause background work when interference exceeds limits.

## Open decisions

Whether persistence is actually allowed by GameOS; supported standalone payload versus title-owned service; effect of rest mode, automatic logout and app swap; game activity detection; installation registration ownership; supported filesystem durability; multi-user console accounts; background update policy; how the web service handles shutdown and account revocation.

**No feature implementation, deployment or game-file mutation is authorised by this proposal.**
