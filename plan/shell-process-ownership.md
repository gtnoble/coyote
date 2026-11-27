# Shell tool process ownership

**Date:** 2026-11-27

**Status:** Deferred. The design below is retained as a reference, not an
implementation commitment.

## Decision

Keep PCR-146's bounded shell timeout and Abort behavior. Descendant cleanup
remains best effort, and normal exit does not trigger new cleanup. For private
Wine/Xvfb instances, prefer launcher-owned cleanup and an explicit stop command
if the instances intentionally span calls.

Revisit per-call cgroups if reliably stopping all call-owned descendants
becomes a requirement, for example for unattended runs where survivors can
interfere with later jobs.

## Problem and scope

[PCR-146](problems.md) bounds shutdown and timeout output capture even if a
writer survives. It does not ensure descendants are killed. Coyote currently
signals the original process group and walks a `/proc` parent snapshot to
find other groups. A child that changes session is still discoverable if its
ancestry is intact; a reparented child can disappear from that walk. Pipe
EOF, `SIGKILL` submission, and reaping the direct child are not evidence that
all descendants are dead.

This plan covers Linux processes forked by a shell invocation, including normal
commands, bubblewrap commands and nested Coyote processes. It does not take
ownership of pre-existing services or processes started separately by external
managers in response to a command. It is a lifecycle feature, not a security
boundary against privileged or hostile same-user commands. Existing desktop
launches outside the shell tool, including `Coyote_Spawn` callers, are unchanged.

## Proposed user-visible behavior

| Situation | Owned shell invocation |
| --- | --- |
| Normal exit | Keep the direct command's exit status. If work is left behind, terminate it when the direct command exits; do not wait for a background writer to close the pipe. |
| Timeout | Keep PCR-146's monotonic deadline and partial output. Send TERM, allow the configured grace, then kill remaining members. |
| Manual Abort | Kill remaining members immediately; preserve the abort result and captured output. |
| Application shutdown | Stop admitting calls and coordinate in-flight launches. Send TERM, honor grace or second-SIGTERM escalation, and kill remaining members. Use the same registry from GUI and headless shutdown paths. |
| Cleanup cannot be verified | Return within a bounded cleanup window with an explicit incomplete-cleanup diagnostic. Preserve the command result alongside that diagnostic and retain ownership for bounded retries or shutdown handling. |

Ordinary `&`, `setsid`, `nohup`, or double-forking is not an opt-out. Services
that deliberately span calls should be started and stopped by a separate,
user-authorized owner with a named handle, logs and an explicit shutdown
policy. Initially document existing external supervisors without adding a
shell `detach` flag; do not silently move a running process to another owner.
For the Wine/Xvfb workflow, decide explicitly whether the isolated pair belongs
to one call or to a separate service lifecycle. Never clean up an unrelated
Wine prefix or display by process name.

**Rollout recommendation:** Initially offer two operator-controlled policies:
`require_owned` rejects the call before user code runs if ownership cannot be
established; `auto` uses verified ownership where available and visibly reports
best-effort process-group cleanup where unavailable. A setup failure after
command execution may have started is not safe to retry or silently downgrade.
Keep the existing fallback behavior during rollout; change the default for
normal-exit cleanup only after the compatibility audit and policy approval.
The model must not be able to downgrade an operator's policy via tool arguments.

## Backend and launch design

- Prefer a dedicated cgroup v2 for each call in a **delegated** subtree. Where
  systemd is available, test delegating a Coyote subtree to the application or
  a narrow helper first. A manager-owned transient unit is an alternative only
  if it can put the command under ownership before execution and preserve stdin,
  stdout, stderr, working directory, environment, exit status and sandboxing.
  Do not assume a writable cgroup root or use an unprivileged best-effort
  migration after the shell has already started.
- Use a trusted launch gate: reserve, create the owned leaf, start a blocked
  launcher, place it in the leaf, confirm placement, register the cleanup
  handle, then release it to exec. During shutdown, either reject admission or
  leave the handle registered for shutdown. On setup failure, kill/reap the
  blocked launcher, roll back the reservation and remove the empty leaf. Do
  not leak the gate or writable control descriptors to the command.
- The registry owns a dedicated leaf handle, not only a shell PID. Only signal
  or remove the call's own leaf, never a shared parent or sibling. Keep ownership
  across `setsid` and reparenting and retain the outer ownership of nested
  Coyote calls. Verify offered configuration cannot migrate an ordinary
  sandboxed child out of the subtree. Without separation from writable cgroup
  controls or manager APIs, claim cooperative lifetime tracking only, not
  containment against intentional escape.
- TERM is graceful and best effort: signal current owned members without
  trusting an unverified stale PID. Use `cgroup.kill` for forced cleanup of the
  owned subtree, including processes forked during escalation, and observe
  `cgroup.events` reporting `populated 0` before claiming verified cleanup.
  Reap the direct child once. Keep cleanup and output capture separately
  bounded so a stuck kernel task, unavailable backend, or external writer
  cannot make the tool or application wait forever. Define how the reaper and
  shutdown handle incomplete cleanup without blocking the frontend indefinitely.
- Keep current process-group/tree signalling for fallback. Do not claim strict
  ownership from process-tree snapshots, global subreaper adoption, or the
  mere presence of `systemd-run`. Evaluate a per-call PID namespace only if
  the first backend is unsuitable; it must be checked separately for privileges,
  bubblewrap compatibility, and teardown semantics. Abrupt Coyote death is
  a separate guarantee; require manager-backed orphan handling or qualify it
  explicitly before promising crash cleanup.

## Implementation increments

1. **Prove host support.** On a disposable delegated Linux runner, confirm
   race-free attachment, usable `cgroup.kill`/`cgroup.events`, removal, and
   access control. Test an ordinary `setsid`/reparenting workload, bubblewrap
   and nested Coyote. This session sees cgroup v2 and a responding systemd user
   manager, but the cgroup mount is read-only. The manager was not asked to
   create units; support remains unqualified. If delegation is unavailable
   on the target host, test the transient-unit alternative or keep the feature
   unavailable there; do not silently weaken a strict policy.
2. **Implement owned launches and cleanup.** Extend `LLM.Tools.Shell` and
   `Coyote_Process_Control`, keeping native Linux operations behind a small
   interface. Preserve PCR-146's bounded I/O, output/media handling and TERM
   grace. Cover rejection and rollback, early-exit/output-EOF ordering, launch
   versus shutdown, concurrent calls and handle retirement. Add an isolated
   worker for live backend checks and fault injection for unsupported hosts.
3. **Qualify and roll out.** Document settings, diagnostics and service
   ownership in tool descriptions and Help; update requirements, design,
   unit inventory and the core-agent SDF. Run the test matrix below with the
   native backend active and separately with fallback active. Audit background
   service workflows before broadening the default.

## Acceptance gates

- **Prove death, not silence.** A fixture starts a descendant that double-forks,
  enters a new session, and hands the harness a process identity and readiness
  signal before the shell exits. In separate cases the orphan holds stderr
  open or closes all streams. Trigger normal exit, timeout, Abort and shutdown.
  Assert bounded return, the correct result, `populated 0`, and that the
  original descendant has exited (use a pidfd to avoid PID-reuse ambiguity).
  Timeout/Abort/shutdown cases must hold the call active until the trigger;
  they must not pass simply because normal-exit cleanup ran first.
- **Prove isolation.** Run simultaneous calls, nested Coyote and a separately
  managed service. Killing one call leaves sibling and unrelated workloads
  untouched. A TERM-aware process can exit gracefully; a TERM-ignoring
  process and descendants spawned during grace are killed. Repeated cleanup
  leaves no live owned processes, leaked descriptors or stale empty leaves.
- **Prove failure behavior.** Inject failure before registration, during release,
  signal failure and a leaf that does not become empty. Exercise shutdown at
  launch boundaries and rapid signal escalation. Verify strict rejection occurs
  before user code runs, fallback is reported, and incomplete cleanup is
  distinguishable from success. Capability-skipped tests do not count as live
  containment evidence. The harness independently cleans up failing fixtures.
- **Preserve compatibility.** Run development builds, focused shell and
  process-control tests, the full Xvfb-backed AUnit suite from `test/`, and GTK
  interactions/runner checks. Verify the user-visible terminal state and partial
  output in GUI and Plain, and exercise a private Wine/Xvfb fixture as a separate
  acceptance check without touching existing sessions.

**Approval needed before implementation:** Approve the proposed normal-exit
ownership rule, visible degraded fallback versus strict rejection, and the
initial decision to document external service ownership rather than add a new
background-service API.
