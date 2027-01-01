# Runtime compatibility and PS5 kernel research

Status: **analysis / hypotheses**, no patch or PS5 run claimed. See [index](README.md).

## Evidence and scope

A static local report dated 2026-12-28 examined a firmware-13.60 raw kernel image and public Playden snapshot `ae6ab85b340be76d81fcff53b4830766bf8a0495`, with pinned prospero-win `2692c7db5ccd39f1698cdf112faa1285abafbda8`. The pinned kit in the report was described as 0.51, but the **actual console kit must be verified**. The raw dump was 65,224,704 bytes. 81,621 original strings were matched to image offsets; 677 keyword candidates and 1,095 candidate source paths were extracted. Those are diagnostic strings, not proof that user applications can invoke corresponding functions. Ghidra raw binary imported with base=0 as file-offset indexing only, not verified virtual memory placement.

## Observed Wine/Playden constraints

- A configured concurrent helper uses a separate local process, shared server communication, descriptor passing, a mailbox and readiness checks. This is a narrow existing path, not evidence of arbitrary process trees.
- A sequential launcher handoff selects eligible requests and may return caller/self-referential handles. Correct Windows `CreateProcessW` semantics require a distinct live child, independent PID/address space, wait and exit status, handle ownership and inheritance.
- WebView2 needs browser, renderer and service processes, sometimes nested, and may fail even earlier on runtime discovery, COM, filesystem/profile access or missing dependencies.
- Remote Wine-server requests and asynchronous APC/completion delivery need tests, particularly when a worker is busy or the peer exits.
- A headless helper does not establish support for Chromium's GPU process.

## Candidate kernel subsystems (presence only)

| Diagnostic / source family | Question for Playden |
| --- | --- |
| `kern_fork.c`, `kern_exec.c`, `kern_exit.c`, Sony local process functions | What creation and independent-lifetime paths are actually available to a title? |
| `uipc_shm.c`, `shm_open`, `socketpair` | Can named/anonymous shared memory, descriptor transfer and copy-on-write semantics survive cross-process launch? |
| `kern_umtx.c`, `umtx_exec_hook` | Are waits/APCs reliable across clients and peer cancellation? |
| `vm_map.c`, `vm_map_fork` | What 16 KiB host versus 4 KiB guest page compromises arise for Windows apps? |
| `kern_cpuset.c`, `sched_rt.c` | Does measured CPU affinity or scheduling affect helper responsiveness? |
| GPUVM/direct-memory diagnostics | Is interprocess GPU sharing supported by the **installed** RADV/Mesa kit? |
| `appmgr_create_app`, `APPSWAP` diagnostics | Does background process execution survive switching foreground titles? |

A hypervisor compromise may expand debugging visibility, but has **not** been shown to supply Windows handle identity, Win32 job semantics, child creation, or GameOS title permissions. Prefer supported native calls and Wine fixes where possible; never require a hypervisor exploit for ordinary functionality.

## Experiments and pass criteria

1. **P0 process identity:** Log `CreateProcessW` request, launch path, process ID, independent child response and exit code. Missing executable must fail honestly. Suspended child, explicit handoff and ordinary spawn must be distinguishable. Never represent self-handles as a real child.
2. **P0 shared-helper comparison:** Run existing configured helper, then a normal parent-spawned benign child. Check distinct IDs, named-event handshake, duplex pipe, shared counter, inheritance/exclusion, wait/termination and exit code 37. Repeat 100 cycles and inspect leaked descriptors.
3. **P0 nested process / WebView2:** Verify WebView2 runtime discovery and environment creation first. Compare against Windows reference and installed kit. Test browser/renderer/GPU utility roles, siblings, grandchild, IPC, profile and renderer recovery; report HRESULT and first unsupported step.
4. **P1 IPC:** Busy-vs-waiting worker, cancel pending work, peer termination, session reuse, copy-on-write, shutdown and resume; no stale completions or unbounded waits.
5. **P2 performance:** Only after correctness: compare p50/p95 launch and IPC latency, runnable time, descriptor counts, shared memory and frame-time measurements on identical workloads.

## Evidence still needed

PS5 PlaydenProbe TSV/logs; firmware and kit hash; launch mode; process IDs and timestamps; normal title switching and standby tests; detailed Wine error codes. Linux Wine 11.23 baseline was reportedly 11 passes, no failures, one WebView2 skip because the browser runtime was unavailable. Do not mislabel this as PS5 validation.

## Safety and privacy

This research branch contains prose only. Do not commit raw memory dumps, decrypted content, user profiles, tokens, authentication traces or privileged payloads.
