# Component Development Log — Core Agent

## 2026-12-10 — Image-bearing steering for local runs

`LLM.Steering.Message` now carries ordered user images with a 16 MiB queued
byte budget. The agent validates each item at the drain, appends accepted
image turns in FIFO order, persists image-bearing steering before provider
Start, and removes uncommitted steering on abort. This also closes the
text-steering window where an item rejected after the drain could remain in
history.

The provider adapters and JSONL schema already supported user image blocks;
replay now passes the steering kind for image records. Remote `Steer` frames
remain text-only and image-bearing frames are explicitly rejected.

Development builds pass; the full Xvfb-backed AUnit suite passes 1,226/1,226
with zero failed assertions or unexpected errors. Focused tests cover the
inbox byte budget, image-only payloads, exact PNG delivery in the next
provider request, persistence order and steering marker, and per-item
rejection on a text-only model.

## 2026-11-27 — Independent sandbox profile reads (PCR-147)

Parallel shell workers now read profiles through independent GNAT streams,
without sharing a file position or serializing shell execution. The common
profile loader distinguishes I/O errors from JSON parsing errors; syntax
errors include the profile name and line/column. The typed loader still
blocks launch on failure, and the legacy JSON loader still returns null.

The overlapping-open regression holds a default-mode stream open to force
contention deterministically and verifies that the deny rule is retained.
The shell regression confirms malformed JSON prevents launch. Both reproduced
the old behavior; development builds and full Xvfb-backed AUnit passed
1,151/1,151 with no failed assertions or unexpected errors.

## 2026-11-27 — Bound shell capture after cancellation (PCR-146)

The shell executor supervises nonblocking stdin/output and direct-child exit
in the same monotonic-deadline loop. Output EOF no longer stops supervision,
and cancellation no longer waits for a detached writer to release the pipe.
TERM grace, abort notices, partial capture, and single reaping are retained.
Process-wide shutdown releases stuck capture after the monitor's SIGKILL pass.

The original executor failed the four timing/cancellation regressions at
about five seconds each. The corrected development builds pass all seven new
regressions, including successful large/closed stdin and isolated shutdown.
Full Xvfb-backed AUnit passes 1,149/1,149 from `test/`; GTK interactions pass
9/9 and the containment self-test and strict C11 checks pass. This verifies
the failure mode with synthetic subprocesses, not a replay of the Wine launch.

## 2026-11-22 — Canvas capability notes and executable path

Provider requests describe Attach → Send for image-capable GUI root
sessions even with tools disabled. The separate import note requires
an authorized Canvas target, model tool support, and a usable executable
path. The startup path survives atomic rebuilds; an unavailable path
suppresses the import note rather than searching PATH. Canvas credentials
stay out of provider requests.

Development builds and the full Xvfb suite passed (1,130/1,130). The
replacement worker covers atomic replacement and removal, and an offline
provider fixture checks five capability combinations. Canvas CLI and GTK
interaction checks, including the runner fault-handling check, passed.

## 2026-11-21 — Session directory hierarchy durability (PCR-130)

Session creation and fork prepare the fixed hierarchy under an existing
`HOME` and sync `sessions`, `.coyote`, and `HOME` before staging. A failed
parent sync leaves no staged log or fork sidecar; retry syncs all three
parents again. Existing directory aliases remain supported. Concurrent
creation exposed collisions in the old session ID generator; both new
sessions and forks now use GLib UUIDv4 with no-replace publication.

Development builds and strict C checks passed. The publication harness
covers faults at every parent, retries, existing aliases, frozen writes,
and concurrent session and typed fork creation. A separate stress probe
published 192 distinct UUIDv4 logs. The serial Xvfb suite passed 1,121/1,121;
standalone Canvas and GTK checks passed. This is developer evidence, not
qualification against real power loss or failure above the existing storage
roots.

## 2026-11-21 — Session log publication durability (PCR-130)

New headers and forks sync the private stage, publish without replacing a
log, then sync the resolved containing directory under the session guard.
Legacy image migration uses the same helper in checked replacement mode.
A failure before rename leaves the target unchanged. A failure after rename
reports the visible UUID and uncertain durability; a visible fork retains
its Canvas and the UI does not switch away from the source session.

The offline publication harness verifies file-then-directory sync order,
no-replace collisions, typed-fork rollback before rename, and preservation
of editable pixels and the exact typed record after an uncertain fork. It
also exercises actual v1-to-v3 migration with both sync failures. Root and
test development builds, strict C checks, the serial Xvfb suite (1,121/1,121),
and standalone Canvas and GTK checks passed. This is developer evidence;
ancestor-directory durability and real power-loss behavior are not qualified.

## 2026-11-21 — Explicit Canvas reclamation (PCR-130)

`canvas reclaim` previews one UUID in the current project session directory.
Apply verifies the committed graph and required rasters before pruning stray
blobs or the interrupted-write temp file. Explicit orphan mode requires the
absence of a matching log. The session guard, existing editor lease, and
publication lock exclude cooperating mutations. No maintenance path unlinks
a session log or its transaction lock.

Development builds and strict C syntax checks passed. The serial Xvfb suite
passed 1,121/1,121. Offline fixtures covered inspection, exact removals,
repeat apply, invalid graphs/assets, locks, timestamped and ambiguous logs,
unsafe entries, project isolation, and incomplete logless sidecars. CLI and
import protocol checks passed. This is developer evidence, not filesystem
power-loss qualification or desktop acceptance.

## 2026-11-21 — Typed Canvas turns and v3 persistence (PCR-130)

Typed user image blocks preserve native PNG bytes, order, and stable revision
IDs separately from tool images. New JSONL sessions use v3; legacy sessions
migrate under the shared guard on their first image append. The image turn is
committed and synced after wire validation and before upload. Retained images
survive repeated compaction, and its summarizer receives descriptive markers.

The loopback fixtures verify exact ordered bytes on all three wire formats,
commit before upload, and provider rejection without a text-only fallback.
Store coverage verifies legacy migration rollback, corrupt-record refusal,
forking typed records, and exact retained PNGs through repeated compaction.
Root and test development builds passed; the serial Xvfb suite passed
1,120/1,120 (exit 0). CLI and import protocol checks passed. These results are
not live-provider qualification.

## 2026-11-21 — Authorized shell Canvas import (PCR-130)

The existing shell tool supplies a child-only capability and Unix socket
endpoint for the live local root Canvas. The CLI authenticates before
opening operands and sends bounded, ordered bytes, not paths. A receipt
lookup can recover a lost reply without re-uploading the batch. The model
sees only the shell-quoted command syntax, not the endpoint or capability.

Both development builds passed. The offline protocol check verified denied
admission, bounds and malformed framing, ordered bytes, duplicate rejection,
receipt lookup, and endpoint removal. Canvas CLI compatibility passed.
The serial Xvfb suite passed 1,114/1,114 (exit 0). These are developer checks,
not sandbox-profile, live-provider, or hardware qualification.

## 2026-11-21 — Canvas-aware session forks and deletion (PCR-130)

Forking a retained user image record now copies its saved revision, ancestors,
and verified rasters before publishing the destination JSONL. The fork keeps
stable IDs and does not copy unrelated drawings or unsent drafts. Explicit
session-store deletion checks identity and private entries, rejects an active
Canvas editor, and removes and syncs the log before removing the sidecar.
Automatic empty-session cleanup still preserves Canvas storage. This adds no
delete command or menu and does not reclaim interrupted-operation orphans.

The lifecycle fixture checks the exact inline record and rendered pixels,
required and unrelated missing assets, editor contention, unsafe sidecar
entries, and fork recovery after source deletion. Both development builds
passed, as did the focused session and fork tests, full serial Xvfb AUnit
(1,113/1,113, exit 0), CLI compatibility, standalone GTK interactions (9/9),
and the runner containment self-test. These are developer results; typed
Attach/Send and replay, physical Intuos, and Wayland remain unqualified.

## 2026-11-21 — Shared session write guard (PCR-130)

Canvas workspace commits and JSONL mutations now use a common per-session
filesystem guard. Source forks copy a consistent log under the guard; new
headers and text forks publish through private staging, file sync, and
no-replace rename. Empty-session cleanup rechecks the log and Canvas sidecar
under the guard, and deletion refuses to orphan Canvas data. The guard does
not serialize whole conversation lifetimes. Attachment-aware forks, joint
deletion, and JSONL directory-sync durability remain open.

Both development builds passed. The focused session store suite passed
27/27, including same-session contention, unrelated-session writes, resume
after release, and cleanup checks. Serial Xvfb AUnit passed 1,112/1,112
(exit 0), and standalone Canvas CLI compatibility passed. These are
developer results, not end-to-end qualification.

## 2026-11-21 — Canvas CLI implementation start (PCR-130/131)

Additive dispatch runs before launcher initialization. `coyote session list`
and `coyote_list_sessions` share the legacy TSV writer. `canvas add` help
and operand parsing are present; a valid invocation reports that no
Canvas service is available and does not read files or start an agent.

Root and test development builds, the isolated CLI check, and the Help
regression check passed. Serial Xvfb AUnit: 1,079/1,079, zero failures or
errors. An earlier run overlapping another worktree's suite had two
provider fixture errors and one retry-count failure; it is not counted
as a pass. No live-provider, import-service, or device qualification.

## 2026-11-21 — Canvas interfaces and additive CLI design (PCR-130/131)

SDD-CORE v1.45 and [SDD-CANVAS](../design/coyote-canvas-design.md) allocate
CLI dispatch, session-bound bounded-byte import, revision assets and ordered
user-image prompts across the agent, provider and session units. Inspection
found legacy headers in the current session writer; the v3 transition is an
implementation dependency, not an existing feature. No source changes,
runtime qualification or release. The product owner accepted the design
on 2026-11-21.

## 2026-11-10 — Supported Markdown semantics in the system prompt (PCR-129)

Added a concise Supported Markdown subsection to the runtime prompt resource:
standard block/inline constructs, GFM tables and alignment, strikethrough,
automatic web/email links, and reference-style links/images. Destination
restrictions still apply. Table cells retain plain-text content, not inline
formatting, clickable links, embedded images or typeset math; the existing
image-alt restriction is now stated there once. Raw HTML and task-list checkbox
semantics are explicitly excluded without claiming full-dialect compliance.
No renderer or presentation behavior is changed.

Extended the existing shared prompt-guidance helper for tools-enabled and
No_Tools construction, preserving link/image assertions and checking that the
new subsection and relocated table-image restriction each appear once. No new
AUnit registrations or public declarations are needed. The prompt remains a
runtime resource; no embedded-prompt regeneration or installation is needed.

Verification: root/test development builds pass with both profiles selecting
development; focused LLM.System_Prompt passes 32/32, zero failed assertions or
unexpected errors. Required GTK interactions pass 9/9 and the runner self-test
passes intentional crash/timeout containment. Offline Plain/RPC HTTP-timeout
lifecycle and zero-disable delayed-success checks pass. `git diff --check`
passes.
Logs are in `/tmp/coyote-markdown-semantics/`. Corrected an initial test command
run outside the test crate, two reflow-sensitive assertion failures, and one
new line-length warning; final changed-unit build has no diagnostics.
Developer self-review confirms scope and semantic consistency against source;
this is not independent user acceptance. No full-suite/live-provider rerun,
renderer change, installed update, commit or release was performed.

## 2026-11-07 — Apply persistent HTTP low-speed policy (PCR-126)

`LLM.Agent.Create` now applies the loaded low-speed setting before catalogue
refresh for GUI, Plain, and RPC sessions. This corrects the missing production
configuration call: the 2026-09-12 entry's claim that Create applied it was not
true of the investigated snapshot. The HTTP protected policy otherwise stayed
at zero despite a default/persisted 30-second setting. A read-only query exposes
that policy for diagnostics and tests; no active request or existing child is
reconfigured. Preferences remain defaults for new sessions, with zero disabling
protection and a 300-second load/save clamp. Retry and cancellation policies
and unlimited total stream duration are unchanged.

Five agent regressions cover default/custom/zero/clamp/reload wiring, genuine
curl code 28 timeout recovery and four-attempt exhaustion, retry-backoff
cancellation, and active-request cancellation without retry. Local delayed
Responses SSE exercises transport rather than calling Configure in the test.
The standalone offline lifecycle harness checks Plain JSON/exit, RPC failed
terminal/natural EOF/exit, and delayed success with protection disabled.
Testing also exposed and corrected an unstarted Plain control-monitor shutdown
rendezvous deadlock; see `sdfs/frontends.md`.

Root and test development builds pass with existing warnings; generated
profiles select development. Full Xvfb regression: 1068/1068, zero failed
assertions/errors, 138.877699 seconds cumulative. Offline lifecycle passes with
four stalled requests in each frontend and one delayed-success request.
Evidence and commands: `plan/evidence/http-timeout-2026-11-07/README.md`.
Initial short-delay/wrong-wire-format fixture failures were corrected; they
were not transport implementation defects. No live-provider or independent
acceptance qualification, release build, installed-binary update, or restart
of existing instances was performed. Low-speed detection is not a hard
completion deadline or semantic-progress watchdog.

## 2026-10-22 — Scope libcmark ownership and copied-string boundary (PCR-118)

Production cmark consumers now use scope-owned `Coyote_Cmark.Document` and
`Coyote_Cmark.Iterator` values, with finalization for early returns and
exception unwinding. Accessor strings are copied into Ada `String` values;
null accessors become empty strings. Raw manual allocation/free entry points
remain public for binding qualification tests only and are not access-restricted.
Production paths have migrated to scoped owners. A node and iterator borrow the
document tree, and iterators must be finalized before their document; do not
replace a parsed document while an iterator still borrows its root. Ada does not
statically enforce these constraints. PCR-117's dated cmark-owner deferral is
superseded for the current baseline.

Verification: Root `alr build --development` and test
`cd test && alr build --development --profiles=coyote=development` passed, both
with `Build_Profile=development`. The full suite passed 1014/1014, zero failed
assertions/errors, in 78.70 seconds wall (exit 0). Cmark passed 17/17 (including
three added tests), renderer passed 10/10, and the standalone native lifecycle
probe passed 27 assertions. No general Ada/native allocator-failure injection,
live-provider qualification, or end-user visual acceptance was performed.
Developer self-evaluation and read-only review are not independent user
acceptance.

## 2026-10-22 — Report detached launch status at exec boundary (PCR-119)

Detached-spawn callers receive Boolean status after setup and status-pipe
completion. An errno payload reports setup/exec errors; EOF with the
intermediate child reaped means no error was reported and normally indicates
successful exec, but unexpected grandchild death before exec is
indistinguishable. The API does not report eventual application exit status.
Linux `pipe2(O_CLOEXEC)` and C/POSIX-only post-fork operations remain; no Ada
runtime calls occur after fork. The implementation retains a Linux/glibc `execvp` assumption and is not claimed
portable or async-signal-safe.
Both final normal and ASan/UBSan logs each report 28 dynamically counted checks
passed. The intermediate unused-counter strict-build failure was corrected
before both passing runs.

## 2026-10-22 — Complete process records and harden isolated SIGTERM bridge qualification (PCR-120/121)

`Coyote_Process_Trees.Read_Process_Record` reads chunks through EOF without relying on pseudo-file `Size`. It preserves record bytes, accepts complete records through 64 KiB, and rejects oversized records rather than parsing a truncated prefix. Parsing handles spaces and parentheses in `comm`. Complete byte reading supersedes PCR-117's historical newline-truncated reader limitation; embedded LF and CR in `comm` are preserved for parsing. PID reuse remains out of scope.

The signal bridge installs its nonblocking close-on-exec pipe and SIGTERM handler only after descriptor setup. Failure closes locally held descriptors, preserves `errno`, leaves global bridge state unpublished and retryable; successful repeated installation is idempotent. There is no production reset API. Native tests use isolated subprocesses and cover rollback/retry, handler state, drain/saturation, descriptor flags/leaks, and injected setup failures. POSIX standard-signal coalescing means concurrent deliveries are not guaranteed individually counted. The isolated Ada worker and Process-Control suite cover normal grace and second-signal expedite behavior.

Exact registered cases: `Coyote process stat reader consumes complete records`,
`Coyote.Signal_Shutdown grace waits full interval`, and
`Coyote.Signal_Shutdown second signal escalates`. The native script
`test/tools/check-signal-bridge.sh` runs `test/native/signal_bridge_test.c`
in strict C11 and ASan/UBSan modes. Root `alr build --development` and test
`cd test && alr build --development --profiles=coyote=development` passed
with development profiles. Process-Control passed 7/7, isolated Ada shutdown
passed 2/2, and the recorded full suite passed 1017/1017, zero failures/errors,
79.42 seconds wall, exit 0. The native script passed 48 parent fork/wait/status
checks in each strict C11 and ASan/UBSan run across 16 isolated cases; 48 is not
a semantic assertion count. The eight distinct `fcntl` failure targets were
validated; saturation sent 100,000 signals sequentially, not a guarantee about
simultaneous standard-signal deliveries. The final rerun verifies the exact-64-KiB record
and CR-in-`comm` fixture. Installation is serialized
before agent/frontend tasks; concurrent initialization/thread-safety is not
qualified. The isolated worker calls `Complete_Shutdown` directly after signal
read/`Begin_Shutdown`, with no registered process groups, and does not assert
full-application shutdown or real group cleanup. No production reset API exists.
Real desktop shutdown remains a manual qualification.

## 2026-10-22 — Move process-tree and curl boundary policy into Ada (PCR-117)

This approved behavior-preserving refactor adds `Coyote_Process_Trees` as the
Ada owner of `/proc/<pid>/stat` parsing, process snapshots, breadth-first
descendant discovery, and process-group tree signal sequencing. C retains only
native `pid_t` adapters for `kill` and `getpgid`; the signal handler and
self-pipe bridge remain native C. Process roots at or below PID 1 are rejected
as an intentional safety behavior. Snapshot failure remains best effort: the
root process group is signalled even if descendant discovery or tree signalling
raises, preserving the caller's escalation path.

`LLM.HTTP` now configures total and connect timeouts through fixed-signature
wrappers in `thin_curl.c`; the wrappers use `CURLOPT_TIMEOUT` and
`CURLOPT_CONNECTTIMEOUT` from the installed libcurl headers rather than Ada
numeric option identifiers or variadic calls. The root application build passed
`alr build --development` with `Build_Profile=development`; the test build
passed `cd test && alr build --development --profiles=coyote=development`, also
with `Build_Profile=development`. Full AUnit passed 1005/1005, zero errors,
74.98 seconds wall, exit 0. Focused process-control passed 6/6 including live
nested-`setsid` signalling; HTTP passed 6/6 including total timeout and stalled
cancellation. `git diff --check` passed. The final run includes all parser
assertions and live-process readiness changes.

No separate connect-timeout timing test or SIGTERM-handler/OS spawn-fault
injection was run. Existing `/proc` newline-in-`comm` and PID-reuse limitations
remain unchanged. The broader controlled cmark-owner redesign is deferred.
Developer self-evaluation and read-only review are not human acceptance.

## 2026-10-22 — Markdown link/image prompt guidance (PCR-115)

The installed `share/coyote/system-prompt.md` now describes clickable Markdown
links and inline local PNG/JPEG syntax, optional titles, session-source-relative
paths, retained alt captions, local-file restrictions, resource limits, and
fallbacks. It distinguishes desktop link activation from editor line navigation
and remote-image links from embedded local images. The section is independent
of tool availability. Existing default and no-tools prompt tests now assert the
guidance, without adding suite registrations. Application and test development
builds pass; focused System_Prompt passes 32/32 and the full Xvfb suite passes
990/990 (65.98 s wall, exit 0). Help core 12/12 and GUI 1/1 plus Mallard/CLI
checks pass; `git diff --check` passes. This is developer self-evaluation with
a targeted read-only implementation review, not independent user acceptance.

## 2026-10-19 — Cross-process Codex credential coordination (PCR-111)

**Approved follow-up hardening:** Replaces PCR-110's process-local-only
refresh guard and noninterruptible in-progress refresh limitation. Linux
`LLM.Credential_Locks` provides stable `flock` locks backed by files opened
`O_CLOEXEC | O_NOFOLLOW` with mode 0600; normal operation does not unlink lock
files, and kernel ownership releases on process exit/crash. Lock acquisition
uses monotonic bounded waits (maximum 60 seconds), polls every 50 ms, and
supports cancellation. Its platform-specific implementation targets
Linux/glibc.

**Locking and persistence design:** Codex Ensure/Recover acquire the refresh
lock before the short auth-store lock, reload `auth.json` after acquiring the
refresh lock, and treat the latest stored state—including an empty logout—as
authoritative. All public Codex saves (login/logout included) share the
refresh lock; private child saves take only the auth-store lock. Store updates
merge provider entries under that lock, refuse to overwrite malformed JSON,
and write through a unique mode-0600 temporary file followed by atomic rename.
A successful refresh is persisted before the late cancellation check and
replay; cancellation propagates as `Curl_Error`. Codex token POSTs use 10-second
connect and 30-second total timeouts, with other HTTP request defaults
unchanged.

**Inventory:** Added `LLM.Credential_Locks` to the SDD source-unit inventory,
`LLM_Auth_Concurrency_Tests` to the test-fixture inventory, and
`Auth_Test_Worker` to the test-tools inventory. The concurrency fixture covers
concurrent Ensure/Recover, login/logout exclusion, store merges, crash release,
and close-on-exec behavior.

**Verification:** Explicit development builds passed:
`alr build --development` and
`cd test && alr build --development --profiles=coyote=development`.
Both generated Coyote profiles select development. Focused suites passed:
auth 37/37 (including 7 real-process concurrency cases and 16 Codex auth
cases), HTTP 6/6, Codex provider 10/10, and catalogue 8/8. The full suite
passed 969/969 twice, with zero failed assertions or unexpected errors;
final wall time was 57.44 seconds. This change adds 17 tests. Concurrent
Ensure and rejected-token recovery cases also passed independent repeats.
`git diff --check` passed. Live provider smoke testing was not performed;
all token HTTP uses mock endpoints and isolated credentials.

**Evaluation and limitations:** Self-evaluation plus read-only worker review
found no concrete production blocker. The user remains the independent
acceptance authority. The implementation targets Linux/glibc and assumes a
trusted credential directory and cooperating writers. Cancellation interrupts
refresh-lock waits and token HTTP; after a successful token response,
persistence deliberately completes under its bounded store lock before the
provider observes cancellation. Kernel crash-release is tested; recovery from
loss of a rotated token if the process dies between server rotation and local
persistence is not guaranteed.

## 2026-10-19 — Codex proactive credential refresh and guarded 401 recovery (PCR-110)

**Approved behavior:** Codex credentials are proactively refreshed before use;
the resulting access token and account ID are used in bearer/account headers.
A Codex HTTP 401 triggers cancellation checks, process-local guarded
credential reload/refresh, and at most one replay of the identical request.
Rejected response bodies are not parsed or emitted as intermediate SSE or
assistant failures. A final 401 or refresh/replay failure is terminal. Native
providers leave the optional Responses recovery hook disabled by default.
Catalogue loading serves a fresh cache without network access; live fetch first
ensures valid credentials and applies the same guarded single-replay recovery
before stale-cache fallback. A refresh response may omit `refresh_token`, in
which case the existing refresh token is retained; initial login still
requires one. The guard coordinates only within this process; no cross-process
lock is claimed.

**Design recorded:** HTTP adds status-aware `Post_With_Status` and a chunk
callback using per-request curl context. Responses supports an optional
`Recover_Auth` hook and `Set_Header` so an opted-in provider can refresh
credentials and replace request authentication headers without changing the
request payload. No source-unit inventory additions are made by this
documentation update.

**Verification:** Application `alr build --development` and tests
`cd test && alr build --development --profiles=coyote=development` passed.
Both generated Coyote build profiles select development. Focused tests passed:
Codex auth 11/11, provider 10/10, catalogue 8/8, Responses 20/20 (49/49).
The complete suite passed 952/952 with no failed assertions or unexpected
errors; 17 regression tests were added for this change. The repeated explicit
development run took 44.86 seconds wall time. Mock HTTP endpoints were used;
no live provider calls or opt-in real subagent tests were enabled.

**Review:** Self-evaluation and a separate read-only worker review found no
remaining blocker to the approved behavior. Cancellation is checked before
recovery and replay, but does not interrupt an already-blocked token refresh;
the existing transport timeout applies. The guard remains process-local.
The developer is evaluating their own work; independent user review remains
the acceptance authority.

## 2026-09-15 — Complete CSM retirement and Markdown-only core baseline (PCR-105)

The CSM parser, semantic document, response renderer/presenter/streaming owner,
response-format enums and fields, environment toggle, prompt branch, persistence
metadata writing, replay selection, and RPC response-format event have been
removed from the core operational path. Assistant output uses the legacy direct
libcmark-gfm Markdown path. Native GFM tables and Lasem-backed Presentation
MathML display blocks remain retained behavior.

New assistant JSONL records contain no `format` or `formatVersion` fields. Older
records containing those fields remain loadable because the fields are ignored;
their content is handled as Markdown during replay. The dated CSM-2 parser,
semantic, persistence, and recovery entries below remain factual history and are
superseded where they describe a current implementation.

**Verification:** Current full suite 890/890. Focused results: Markup 6/6,
System_Prompt 32/32, Session_Store 26/26, History 1/1, Agent RPC 27/27, and
GUI Updates 9/9. New libcmark regressions cover safe 16-column/256-row table
truncation, cmark exception cleanup, visible escaped fallback for raw HTML and
legacy XML-shaped source, and documented image alt-text behavior. No CSM
operational path remains in the current core baseline.

**Historical boundary:** Older CSM implementation and qualification entries
below are retained for factual chronology and are superseded by PCR-105; they
do not describe the current core baseline.

## Historical — 2026-09-13 — CSM-2 localized recovery enhancement (PCR-101 follow-on; superseded by PCR-105)

Implemented the three-stage localized CSM-2 recovery contract. Stage 1 keeps
valid committed roots typed on both sides of malformed ordinary, table, code,
math, and structural roots; each malformed root is one exact `Invalid_Source`
region, with atomic table/code/MathML/structural handling, no Markdown
reinterpretation, preserved valid prefixes, and idempotent exact `Flush`. Stage
2 extends `Live_Event` with `Root_Id`, `Root_Begin`, and `Root_End`; the GTK live
sink uses root checkpoints/marks to roll back only the affected root, allowing
later valid roots to continue. Stage 3 adds escaped, unstyled semantic
`Raw_Markup` for only the corrupted inline suffix through the root close;
valid paragraph/heading prefixes survive, crossing inline tags remain atomic,
and split deltas defer incomplete constructs. Final `Flush`/`Snapshot`/
`Response_Renderer.Replace` remains authoritative and removes stale native
widgets.

**Verification:** Production and test development builds succeeded. The
complete AUnit suite passed 955/955; CSM-2 focused qualification passed 49/49;
semantic qualification passed 5/5. Historical PCR-101 closure evidence,
including 919/919, is preserved unchanged in the records below.

## Historical — 2026-09-12 — CSM-2 whitespace-robust parser boundaries (superseded by PCR-105)

`Coyote_Renderer.Incremental` now uses quote-aware tag boundaries throughout
normal and terminal parsing, accepts XML-style whitespace before closing-tag
`>`, preserves raw source and opaque payload boundaries, and handles split
whitespace-formatted closers across provider deltas. Table structural
whitespace is checked after entity decoding, so character-entity whitespace
is treated consistently with literal whitespace. Numeric entity decoding was
also corrected for variable-length digit slices.

**Verification:** Production and test development builds succeeded. The
focused CSM-2 qualification passed 36/36 and the complete AUnit suite passed
940/940 with zero failed assertions or unexpected errors.
## Historical — 2026-09-12 — CSM-2 Live_Event protocol and opaque chunking (superseded by PCR-105)

`Coyote_Renderer.Incremental` now exposes the live-handler `Feed` overload used
by the GUI path. It emits ordered `Live_Event` records with monotonic sequence
numbers, source ranges, context IDs, completion/deferred flags, and controlled
detail attributes while retaining parser state across provider deltas. Code and
code-inline regions emit opaque literal chunks, preventing tag-like payloads
from being reinterpreted. `Flush` emits an incomplete suffix exactly once;
`Snapshot` remains the typed semantic source for final presentation.

**Historical verification:** Production and test development builds passed at
this dated phase. The CSM-2 parser/live/headless/GUI aggregate filter passed
32/32, including parser boundary/UTF-8/opaque-source coverage, standalone live
renderer 4/4, and GUI CSM-2 qualification 7/7. The complete development suite
passed 934/934 with zero failed assertions or unexpected errors. The existing
Markdown, Plain, provider, and RPC paths were not changed by this live-rendering
implementation.

## Historical — 2026-09-12 — Default-off CSM prompt isolation (superseded by PCR-105)

The static system-prompt renderer already removed the CSM-2 grammar for
Markdown responses, but the repository `AGENTS.md` was automatically appended
as project context and contained active CSM runtime policy. Removed that
runtime policy from the live agent-instruction file and added a Markdown-only
response-format guard to `share/coyote/system-prompt.md`; ordinary project
context remains injectable. Added prompt regression assertions for both
Markdown and CSM-2 rendering. **Historical verification:** Production and test
development builds succeeded at this dated phase; the focused system-prompt
tests passed 34/34, the dynamic-context injection test passed 1/1, and the
complete AUnit suite passed 934/934.

> **Current-baseline note (2026-08-30):** Entries below that mention Acme,
> Nine_P, 9P, or plumber describe superseded pre-PCR-090 architecture. They
> are retained as historical development records and are not current design
> constraints or implementation guidance.

**Components:** `LLM.Agent`, `LLM.Compaction`, `LLM.Session_Store`,
`LLM.System_Prompt`, `LLM.Skills`, `LLM.Types`, `LLM.Events`

**Source files:** `src/llm/llm-agent.ads/.adb`, `src/llm/llm-compaction.*`,
`src/llm/llm-session_store.*`, `src/llm/llm-system_prompt.*`,
`src/llm/llm-skills.*`, `src/llm/llm-types.*`, `src/llm/llm-events.ads`

---

## 2026-09-07 — Codex backend requires explicit store:false

`LLM.Providers.OpenAI_Responses` gains a `Store_Enabled` flag
(`Set_Store_Enabled`, default True meaning the request body omits the
`store` field, preserving the existing wire format for native OpenAI and
OpenRouter). When the flag is False the body carries `"store": false`.
`LLM.Providers.Codex` sets the flag False on its delegate because the
ChatGPT Codex backend rejects `store: true` and also rejects requests
that omit the field ("Store must be set to false", HTTP 400); reference
clients (pi) always send `store: false` there.

**Verification:** Full AUnit suite passes 865/865 including the new
`LLM.OpenAI_Responses sends store false when disabled` case and the
existing `LLM.Providers.Codex` body-shape tests.

## Design Rationale

### Historical — CSM-2 Phase 10 consolidated qualification (2026-09-12; superseded by PCR-105)

The Phase 10 qualification package consolidates the approved CSM-2 grammar/parity
contract into five headless AUnit tests. It checks the positive/negative grammar
matrix, legal attributes and case sensitivity, escaping/entities, opaque code and
code-inline, terminal Presentation MathML, explicit table rows/cells/alignment/
header/width, malformed/crossing/unclosed visible-source recovery, typed semantic
snapshot invariance at every byte boundary including UTF-8 splits, exact
end-of-stream `Flush`, and representative Markdown-to-semantics-to-Pango
reference output. Replay qualification now also covers missing and unknown format
metadata through the existing history fixture.

**Verification:** The consolidated headless qualification passes 5/5; the
existing CSM-2 parser suite passes 17/17, semantic tests pass 5/5, and the
history replay compatibility test passes 1/1. The GUI qualification is recorded
in `sdfs/frontends.md`. Display-backed tests are explicitly skipped only when no
GTK display is available.

### Historical — CSM-2 Phase 9 version-aware persistence/replay compatibility (2026-09-12; superseded by PCR-105)

`LLM.Types.Message_Format` adds `Format_Coyote_Stream_2`; the existing
At this historical checkpoint, `Format_Coyote_Stream` was the persisted CSM-1
representation. `LLM.Session_Store` wrote `formatVersion: 2` only for CSM-2
assistant messages,
while preserving the old `format: "coyote-stream"` field and versionless CSM-1
records. Missing or unrecognized format/version metadata loads as Markdown.

`Coyote_App.History` selects replay format per assistant message: CSM-1 for
versionless coyote-stream, CSM-2 for exact version 2, and Markdown otherwise.
CSM-1 replay is deliberately routed to visible raw source because the old parser
is unavailable; GFM table bodies are not fed to the CSM-2 parser. Live CSM
selection and post-replay restoration use CSM-2. RPC response-format events
carry the same integer version field.

**Verification:** Focused session-store, history, and RPC compatibility tests
pass; production and test development builds pass.

### Historical — CSM-2 Phase 8 shared semantic GUI presentation (2026-09-12; superseded by PCR-105)

The CSM-2 parser remains independent of Markdown and cmark at the parser layer.
Its typed `Snapshot` is now presented by `Coyote_GUI.Response_Renderer`, the
same backend used by completed Markdown. Complete root boundaries trigger
semantic reconciliation during synchronous delta processing; a single
selectable provisional source view exposes incomplete suffixes. Final text
completion flushes and snapshots authoritatively, retaining malformed source
and removing stale provisional/native widgets. Explicit CSM table rows/cells
are realized directly as native grid cells, and terminal MathML is wrapped as
a complete Presentation MathML document for Lasem while retaining original
source for fallback/copy.

**Verification:** Production and test development builds pass. Focused parser,
semantics, CSM/Markdown GUI parity, malformed reconciliation, cmark/renderer,
Conversation_Stack, selection, and zoom coverage pass.

### Historical — CSM-2 Phase 5 independent table grammar and semantic backend (2026-09-12; superseded by PCR-105)

`Coyote_Renderer.Incremental` now completes the independent CSM-2 table grammar:
`<table>` accepts only explicit non-empty `<row>` children, rows accept only
non-empty `<cell>` children, and cells accept text plus nested inline CSM content.
Header rows are optional but limited to one first row; all rows have a consistent
column count. Cell `align` accepts `none`, `left`, `center`, and `right`, with
omitted/`none` alignment represented as `Unspecified`. Table, row, and cell
structural tags cannot be empty or self-closing. Malformed or incomplete tables
remain visible source without Markdown, cmark, or renderer-table reparsing.

`Coyote_Renderer.Semantics` now stores table width independently of alignment,
row ownership/source, and cell source/value/inline order. `Snapshot` preserves
private handle validity for table rows and their parent tables.

**Verification:** Focused CSM-2 table tests cover explicit tables, all alignments,
header/body ordering, empty and uneven rows, literal pipe text, inline styles,
links and code-inline cells, illegal nesting, structural split boundaries,
incomplete flush, and malformed recovery. Production and test development
builds and the complete development suite are run for this phase.

### Historical — CSM-2 Phase 2 independent parser implementation (2026-09-12; superseded by PCR-105)

`Coyote_Renderer.Incremental` now lexes and parses the approved CSM-2 XML-like
vocabulary without Markdown, cmark, GTK, the GFM table extractor, or the
Markdown MathML extractor. It builds bounded-stack typed semantics through
`Coyote_Renderer.Semantics`, preserves raw source separately from decoded text,
URLs, and attributes, treats code/code-inline and Presentation MathML as
opaque/terminal regions, and exposes `Snapshot` while retaining the synchronous
`Feed`/`Flush`/`Event` compatibility facade. The focused CSM-2 suite covers
valid nesting, attributes, explicit tables, escaping/entities, malformed and
incomplete source, opaque terminals, delta boundaries, UTF-8 splits, limits,
and Markdown non-semantics.

**Verification:** Production and test development builds succeed; focused CSM-2
parser tests pass 11/11; the complete registered development suite passes
895/895; `git diff --check` is clean. CSM-1 GUI realization tests remain
unchanged and pass through the compatibility event facade; migration of
persisted CSM-1 records remains outside this parser phase.

### Historical — CSM-2 tolerant structural recovery (2026-09-12; superseded by PCR-105)

CSM-2 now ignores whitespace-only text between `<table>`/`<row>` structural
children, while preserving rejection of meaningful structural text. The parser
also accepts one balanced, namespace-qualified redundant `<math>` wrapper and
shares its normalization logic with the native GUI MathML renderer; original
CSM source remains retained for inspection and fallback.

**Verification:** Headless CSM-2 parser and qualification tests pass 34/34;
GUI CSM-2 qualification includes native redundant-MathML coverage.

### Historical — CSM-2 Phase 12 closure evidence (PCR-101, 2026-09-12; superseded by PCR-105)

PCR-101 is closed after controlled requirements/design review and qualification
of the independent CSM-2 grammar, renderer-neutral semantic model, synchronous
parser boundary handling, shared Markdown-reference presentation, native GUI
reconciliation, and versioned persistence/replay compatibility. The complete
AUnit suite passed 919/919 with zero failed assertions and zero unexpected
errors; production and test development builds passed. Focused evidence passed:
headless CSM-2 5/5, parser 17/17, semantics 5/5, system prompt 34/34,
session store 27/27, history 1/1, RPC 28/28, cmark 14/14, GFM tables 4/4,
Markdown MathML 3/3, shared response renderer 3/3, prompt queue 5/5,
default-off flag 1/1, native `Conversation_Stack` 24/24, and display-backed
CSM-2 GUI parity/reconciliation 3/3 on `DISPLAY=:0.0` (X11; no Wayland
display). GTK theme color-parser warnings were environmental and did not affect
assertions.

The compatibility disposition is explicit: CSM-2 assistant records retain
`format: "coyote-stream"` and add `formatVersion: 2`; at that historical checkpoint, versionless CSM-1
records remain readable and are shown as visible selectable raw source because
the CSM-1 parser is retired, never passed to the CSM-2 parser or reinterpreted
as Markdown. Missing or unknown metadata falls back to Markdown. Plain and
default-off Markdown behavior remain unchanged. Pixel identity, clipboard
retrieval, and unsupported CSM-1 rendering are not claimed. Manual demonstrations
assigned to other historical procedures remain pending as separately recorded.

## Historical — 2026-09-06 — Accepted incremental-markup design (superseded by PCR-105)

`COYOTE_INCREMENTAL_MARKUP=1` is the opt-in flag. If the flag is unset or set
to `0`, Markdown behavior is preserved. `coyote`, not the model, owns format
selection and metadata. In enabled mode, provider deltas are processed and
rendered immediately; timer batching is not used.

The historical CSM-1 implementation includes application-owned `Message_Format`
metadata, JSONL persistence with Markdown fallback for legacy records, the
`COYOTE_INCREMENTAL_MARKUP=1` selection helper, and synchronous CSM events for
text, paragraphs, line breaks, complete `<table>` blocks, complete `<math>`
documents, complete `<code>` blocks, and self-closing `<hr/>`/`<hr />` elements.
Native table and MathML components, selectable monospace code components, and
native horizontal separators are realized at their defined boundaries without
delta batching. Parser, type, persistence, flag, and GUI component tests pass.
The CSM grammar remains intentionally restricted.  The selected response
format is now also passed into `LLM.System_Prompt.Build_System_Prompt`, which
adds CSM-only generation guidance and suppresses the Markdown `$$` display-math
wrapper. Markdown and Plain sessions retain their existing prompt behavior.

## Historical — CSM-1 code-block extension verification (2026-09-07)

The additive CSM code-block slice adds split-boundary and incomplete-flush parser
coverage plus display-backed literal-character, delimiter-removal, and
prefix/code/suffix ordering coverage. The parser now also classifies empty
complete table, MathML, and code blocks as valid completion events. The complete
development suite passes 854/854 with zero failed assertions and zero unexpected
errors; the focused incremental parser suite passes 13/13 and the
display-backed conversation-stack suite passes 26/26. README, requirements,
design, test plan, frontend SDF, and manual records document the restricted
text/table/math/code scope.

## Historical — CSM-1 horizontal-rule extension verification (2026-09-07)

The additive CSM rule slice adds split-boundary and malformed-tag parser coverage
plus display-backed native separator and text-rule-text-rule-text ordering
coverage. The complete development suite had passed 856/856 with zero failed
assertions and zero unexpected errors; the focused parser suite had passed
14/14 and the display-backed conversation-stack suite had passed 27/27 before
the heading slice. Existing Markdown/default-off behavior remains unchanged.

## Historical — CSM-1 heading extension verification (2026-09-07)

The additive CSM heading slice adds split-boundary, h1/h6-level, empty-heading,
and mismatched-closing-tag parser coverage plus display-backed native heading
label and text-heading-text-heading-text ordering coverage. The complete
development suite passes 858/858 with zero failed assertions and zero unexpected
errors; the focused parser suite passes 15/15 and the display-backed
conversation-stack suite passes 28/28. Existing Markdown/default-off behavior is
unchanged.

## Historical — CSM-1 replay-format compatibility verification (2026-09-07)

Session replay now selects each persisted assistant message format before its
text is emitted, treats missing or unknown metadata as Markdown, restores the
configured live GUI mode after replay, and carries the selection through the
versioned coordinator RPC event path. The focused history replay and RPC codec
regressions pass with zero failed assertions; production and test development
builds succeed.

## Historical — CSM-1 blockquote extension verification (2026-09-07)

The additive CSM blockquote slice adds split-boundary, empty-block, incomplete
flush, and non-exact-opening parser coverage plus display-backed framed,
selectable native text and text-blockquote-text ordering coverage. The complete
development suite passes 862/862 with zero failed assertions and zero unexpected
errors; the focused parser suite passes 16/16 and the display-backed
conversation-stack suite passes 29/29. Existing Markdown/default-off behavior is
unchanged.

## 2026-09-05 — AUnit hierarchy and runtime baseline

The test runner now uses AUnit's built-in global and per-case timing after
moving the SQC `Test_Caller` instantiations to package scope. The previous
function-local instantiations left dangling dispatch metadata and caused a
null indirect call whenever timing exposed the invalid lifetime.

The formerly flat registration body is now composed as a canonical AUnit
hierarchy: the root suite contains Core, LLM, SQC, GUI, Integration, and
Process-Control domain suites; 54 fixture packages provide leaf `Suite`
functions. Process-Control remains the final root child because its tests
retain process-wide shutdown state. The optional recursion-depth subprocess
test is guarded by `COYOTE_TEST_SUBAGENT` like the other real subagent tests.

**Verification:** `cd test && alr build` succeeds. The complete development
suite executes 822/822 with zero failed assertions and zero unexpected errors
in 34.3 seconds wall time. The root runner rejects extra arguments, zero-test
filters, and failed results with nonzero exit status.

## 2026-09-05 — Sandbox profile CRUD and fail-closed runtime

**Requirement:** Extend the existing sandbox runtime with reusable local profile
administration without changing session-header compatibility or the active
session's runtime command path.

**Implementation:** `LLM.Tools.Sandbox` now exposes typed `Profile` vectors and
safe profile-name validation, deterministic listing, atomic save/create/edit/
copy operations, and compatibility-preserving rename. Optional rule arrays
load as empty; invalid non-empty profiles raise `Sandbox_Error` before runtime
bwrap construction. Stored path spelling is preserved, while execution resolves
`~` and relative path components such as `.`, `..`, `./`, and `../` as needed;
all relative paths resolve against the command CWD and missing paths are
skipped. Rename creates the new
profile, retains the old definition for historical session headers, updates
`defaultSandboxProfile` when it names the old profile, and does not rewrite
historical headers. The GUI manager performs synchronous local CRUD; runtime
Use Profile routes the typed `Set_Sandbox` operation through the selected
agent's local prompt queue or versioned RPC control channel.

**Tests:** Added sandbox CRUD/name-validation/optional-array/fail-closed tests,
settings default-rename coverage, and display-gated manager lifecycle/name
validation tests. Display-backed manager qualification remains pending under
DEM-054.

## 2026-09-05 — Local and RPC agent endpoints

**Requirement:** The coordinator shall model its root and child runtime agents
uniformly without forcing the in-process root through a loopback RPC channel.

**Design:** `Coyote_App.Agent_Registry.Agent_Record` carries an explicit
`Endpoint_Kind`: `Local_Endpoint` for the coordinator's root and
`RPC_Endpoint` for coordinator-launched subagents. `Register_Agent` validates
parentage and creates either kind; `Register_Root` and `Register_Child` remain
small compatibility wrappers. The GTK frontend routes selected prompts and
Stop/Pause/Resume controls by endpoint kind. Local operations retain the
prompt-queue/direct-session path, while RPC operations retain the versioned
`Agent_RPC.Service` path.

**Rationale:** Root and subagents share runtime identity, parentage, durable
session identity, lifecycle, and conversation presentation, but differ at the
process/control boundary. A node/endpoint distinction removes root-name
conditionals without adding a needless local socket hop.

**Verification:** Registry tests cover generic local/RPC registration, child
endpoint classification, and endpoint preservation through status changes.
Production and test development builds pass. Full-suite execution reached the
registered tests but timed out with unrelated environment/fixture failures in
recursion-limit, authentication, and SQC session/workspace tests.

## 2026-08-31 — Virtual-agent-window presentation amendment

**Requirement:** Coordinator-launched subagents shall be organized as virtual
windows in the coordinator's agents tree, with the selected live agent as the
prompt and control target, without changing the existing short-lived worker
lifecycle.

**Design direction:** The planned coordinator supplies a headless RPC frontend
to each coordinator-launched `--subagent`. The child continues to process its
initial prompt, accept steering while its agentic turn is active, emit its
final response, and exit. The coordinator retains the child's conversation
and terminal state as a virtual-agent record for the lifetime of the GUI
process. Selecting a completed record is for review only; it does not restart
or make the worker persistent. Runtime agent identity and parent identity are
separate from durable session UUID and session lineage.

**Status:** Implemented in the development build; focused registry, codec,
transport, and service tests pass. Full integration, display-backed, and
real-provider qualification remain pending under DEM-050..053.

## 2026-08-29 — Recursive OpenRouter Broadcast identity (REQ-CORE-219)

**Requirement:** Subagents and recursively spawned subagents must share the
parent's OpenRouter Broadcast session identifier while retaining distinct
coyote session files and durable lineage.

**Design:** `LLM.Agent.Session` stores a dedicated Broadcast identifier. Root
and ordinary sessions initialize it from their own coyote UUID. Subagent
sessions adopt `COYOTE_OPENROUTER_SESSION_ID` when present and fall back to
their own UUID otherwise. Both normal and compaction OpenRouter calls use the
dedicated value; `COYOTE_SESSION_ID` remains the durable per-process lineage
identity.

**Verification:** Added a recursive in-process agent regression covering root,
child, grandchild, and missing-inheritance fallback. Production and test
projects build successfully; full-suite qualification is pending.

## 2026-08-25 — Subagent recursion-depth limit

**Requirement:** REQ-CORE-025 limits nested `--subagent` processes using the
persistent `maxRecursionDepth` setting and inherited `COYOTE_RECURSION_DEPTH`
context.

**Design:** `coyote.adb` initializes an absent depth to zero, increments it
only when `--subagent` is present, rejects an incremented value above the
configured maximum before frontend/session/provider startup, and exports the
successful value for descendants. The setting defaults to 1 and invalid or
out-of-range JSON values fall back to that default. Ordinary processes,
including forks and New Window launches, preserve the inherited value because
they do not use `--subagent`.

**Rationale:** Enforcing the limit in the child process avoids mutating the
parent's process-global environment before parallel shell calls. Environment
inheritance makes the value available through shell commands without changes
to the shell tool or detached-window launcher. This is an accidental-recursion
control, not a security boundary, because a command can explicitly override
its environment.

**Verification:** Added settings and process-level regressions covering valid,
missing, negative, and non-integer settings plus early rejection with a
nonzero exit and stderr error, including malformed inherited depth. Production
and test development builds succeed; the complete suite passes 925/925 with
zero failed assertions and zero unexpected errors.

## 2026-08-08 — Dedicated subagent model preference

`LLM.Settings` now loads and atomically persists optional
`defaultSubagentProvider` and `defaultSubagentModel` fields. `LLM.Agent.Create`
accepts a subagent-mode flag; explicit model arguments remain authoritative,
then the dedicated subagent default is used, followed by the ordinary default
model and registry fallback. Existing settings and agent regressions cover the
new selection path.

## 2026-08-06 — GUI Preferences implementation and verification

**Scope:** The preferences investigation identified a required extension to
`LLM.Settings`: an optional `defaultSandboxProfile` setting alongside the
existing model and thinking defaults. The documented precedence is explicit
model argument, inherited runtime sandbox profile, then persistent sandbox
default for new sessions; resumed or switched session headers remain
authoritative.

**Implementation:** `LLM.Settings` loads and atomically persists the optional
`defaultSandboxProfile` field alongside model and thinking defaults. The GUI
agent task consumes a typed `Set_Preferences` item and reports persistence
failures without terminating the active session. New sessions reload persistent
thinking and sandbox defaults; explicit inherited sandbox state and session
headers retain their documented precedence.

**Tests:** Added settings persistence, typed prompt-queue, and agent sandbox-
default precedence regressions. Focused PCR-047 tests pass; display-backed
DEM-033 and DEM-034 remain pending.

## 2026-08-04 — PCR-044 Sandbox Profile Restoration and Synchronization
**Problem:** Sandbox profiles were persisted in session headers but ignored on
resume and session switching. Frontend-local state could also disagree with
the agent and the child-process environment.

**Design and implementation:** Added `LLM.Session_Store.Session_Sandbox_Profile`
to read the first header record. `LLM.Agent.Create` uses the persisted value
for resumed sessions, and `LLM.Agent.Switch_Session` replaces its active value,
including clearing it when the target has no profile. Both Acme and GUI agent
tasks call a local `Synchronize_Sandbox` operation after creation, new-session
creation, and session switching; it updates the local state, `App_State`, and
`COYOTE_SANDBOX_PROFILE`. Session-info events query the agent directly.

**Tests:** Added one session-store accessor test and two agent tests for resume,
switch/restore, and switch/clear. Focused tests and the complete 821-test suite passed.

### Why `On_Event` is a synchronous callback, not a queue

The agent loop in `LLM.Agent.Run_Prompt` invokes the `On_Event` callback
synchronously in the caller's task for each event. An alternative would be
to enqueue events into a thread-safe queue and have the agent loop post-process
them. The synchronous approach was chosen because:

1. In the Acme path, the agent task can write directly to the 9P window body
   without any additional synchronisation. A queue would introduce unnecessary
   latency and complexity.
2. In the GUI path, the callback (`Dispatch_Event`) immediately enqueues into
   `Coyote_GUI.Updates`, so the queue exists exactly where it is needed (the
   GTK thread boundary) rather than universally.
3. Provider adapters call `On_Event` from within the libcurl write callback,
   which runs in the calling task. A queue at this layer would decouple the
   streaming backpressure from display, potentially allowing the provider to
   outpace the UI with no flow control.

### Why conversation history is a flat `Message_Vectors.Vector`

A tree structure (to model branching from forks) was considered. The flat
vector was chosen because:
- Session forking is implemented by copying the JSONL file at fork time and
  loading it as a new session; the in-memory history of each session is
  always linear. Forking supports both full-turn cut points
  (`coyote-fork+PID/UUID/N`) and step-level cut points within a turn
  (`coyote-fork+PID/UUID/N/S`) that capture the assistant's tool-call
  message and tool results.
- A flat vector makes compaction cut-point calculation straightforward
  (`Find_Cut_Point` walks in reverse from the end).
- The providers' wire formats (OpenAI, Anthropic) expect a flat ordered array.

### Token estimation: 4 bytes per token

The `Estimate_Tokens` function in `LLM.Compaction` uses a simple 4-bytes-per-
token heuristic. The actual ratio varies: English prose is approximately
4 bytes/token; code with long identifiers is higher; minified code is lower.
4 bytes/token is conservative (over-estimates token count), which means
compaction triggers slightly earlier than necessary — a safe bias that avoids
context overflow rather than risking it. A tiktoken binding was considered but
rejected: it would add a C dependency and require per-model tokenizer files.

### Session JSONL: append-per-message, not write-at-turn-end

Each message is appended immediately after it is added to the in-memory
history. This means the JSONL file is always current to the last successfully
completed message, even if the process is killed mid-turn. A partial turn
(user message present, no assistant response yet) is benign on reload:
the agent simply shows the prior context and awaits a new prompt.

### `Compaction_Summary` as a synthetic message role

When compaction replaces a prefix of the history with a summary, the summary
is inserted as a synthetic message with role `compaction_summary`. This role
does not appear in the wire format; `LLM.Agent` maps it to a `user` message
with a structured preamble when building the request JSON. This keeps the
in-memory type system clean (only the values in `LLM.Types.Role`) while
allowing the session store and history replay to distinguish compaction
boundaries from normal user messages.

---

## Key Constraints

- `Run_Prompt` must not be called concurrently with `Compact` on the same
  `Session` value. The `Session` type is `limited private`; callers are
  responsible for sequencing.
- `Abort_Flag` is an atomic boolean that can be set from any task (e.g. the
  `Acme_Event_Task` on a Stop button press). It is checked in the libcurl
  write callback and between tool executions.
- `LLM.Session_Store` opens each file in append mode for each write and
  closes it immediately. This avoids holding a file handle open across the
  lifetime of the agent, which would prevent external tools (e.g. coyote_sqc)
  from reading the session file.

---

## 2026-08-28 — GTK Stop and blocked-provider cancellation

**Problem:** The GTK Stop callback set the agent abort flag but also queued a
Stop command that could not be consumed while the GUI agent task was inside
synchronous `Run_Prompt`. Provider cancellation was checked only from the
response-body write callback, so an idle libcurl transfer could remain blocked.
GTK dispatch also classified completion from delayed application state instead
of the authoritative `Agent_End_Event.Was_Aborted` field.

**Fix:** GTK Stop now calls the protected session abort operation directly
without queueing a Stop item. `LLM.Tools.Abort_Flag` maintains an atomic C
mirror, and `LLM.HTTP.Curl_Binding` installs a native libcurl transfer-info
callback that polls that mirror while the request is blocked. The callback is
forwarded through every provider and compaction route. `Dispatch_Event` now
uses the end-event abort field, and `Run_Prompt` no longer clears a concurrent
abort request at prompt entry.

**Verification:** Added a stalled-response HTTP regression and changed the
Acme dispatch regression to rely on `Was_Aborted` alone. Production and test
development builds succeed; the complete suite passes 928/928 tests with zero
failed assertions and zero unexpected errors.

## Unit Test Coverage Notes

- `LLM.Compaction`: covered by AUnit tests in `test/src/` —
  `Result_Threshold` boundary cases; `Find_Cut_Point` with varying histories.
- `LLM.Session_Store`: covered by AUnit tests — v1/v3 parse round-trips;
  compaction record encoding; cwd-slug encoding.
- `LLM.Skills`: covered by AUnit tests — discovery with mock file trees;
  shadowing; frontmatter missing-field handling.
- `LLM.Agent`: not directly unit-tested (requires a live provider or mock).
  Covered by demonstration tests.

---

## 2026-07-08 — Timeout and Abort Reliability (setsid + SIGKILL)

The shell tool's timeout and manual-abort paths were reworked to guarantee
sub-second abort latency even when the child process is consuming no CPU
(e.g. `sleep 3600`).  The previous design used an Ada `select`/`then abort`
ATC block to attempt to interrupt a blocking `read()` syscall, but GNAT does
not preempt C-level `read()` on Linux, so the ATC loop could not exit until
the child closed the pipe — which only happens when the child exits.

**Root cause:** `close(fd)` from another thread does not unblock `read(fd)`
on Linux (NPTL).  fd tables are per-process, not per-thread, so a sibling
thread closing the fd has no effect on the blocked caller.  Verified

with a standalone C test program (`/tmp/test_tcbr.c`).

**Fix:** three changes to `src/llm/llm-tools-shell.adb`:

1. **Shell invocation wrapped in `setsid(1)`:** the child becomes a session
   leader in its own process group.  `kill(-Handle, SIGKILL)` therefore kills
   the shell and all descendants atomically.

2. **Timer task changed from "flag-setter" to "killer":** the immediate-mode
   `SIGTERM` in the main-task post-loop path is preserved as redundant
   cleanup, but the Timer now sends `SIGKILL` from its own task immediately
   after the delay, then exits.  When the kernel reaps the child it closes
   the write-end of the output pipe, and the blocked `read()` in the main
   task returns EOF (0 bytes).

3. **Manual-abort path uses the same pattern:** an `Abort_Watcher` task
   blocks on `Abort_Flg.Wait_Requested`, then sends `SIGKILL` to the child's
   process group.

**Tests added:** two new elapsed-time tests in
`test/src/llm_tools_tests.adb`:
- `Test_Shell_Timeout_Under_Elapsed` — verifies `Ada.Real_Time.Clock`
  elapsed < 2.0 s when command finishes under timeout
- `Test_Shell_Timeout_Triggers_Elapsed` — verifies elapsed ≥ 1.5 s and
  ≤ 3.0 s when `sleep 10` is killed with a 2 s timeout

## 2026-07-06 — Run-Group Tool Execution

Tool calls now execute **sequentially by default**. The shell tool accepts an
optional integer `run_group` argument (stripped before the command executor
sees it). When every tool call in a turn carries a `run_group > 0`, calls
are grouped and executed in ascending group order, with calls within the same
group running concurrently via the existing `Worker_Task` + `Results_Store`
fork-join pattern. When any call lacks `run_group` (or has `run_group = 0`),
all calls run one at a time in the original call order.

Files changed:
- `src/llm/llm-agent.adb` — `Pending_Tool` gained `Run_Group : Natural`;
  `Extract_Run_Group` and `Strip_Run_Group` helpers added; tool accumulation
  now parses and removes `run_group` from the JSON; execution block
  dispatches between the grouped path (old parallel machinery, scoped per
  group) and the new sequential path (single worker per tool, one at a time).
- `src/llm/llm-tools-shell.adb` — `run_group` added to the shell tool JSON
  schema as an optional integer property.
- `test/src/llm_parallel_tools_tests.adb` — two new tests: sequential default
  (`Test_Tools_Run_Sequentially_By_Default`) and group ordering
  (`Test_Tools_Run_In_Group_Order`); existing concurrency test updated to
  include `run_group:1`.
- Requirements: added REQ-CORE-056.

---

## Open Questions / Future Work

- The `promptFilter` feature runs the filter via `$SHELL -c CMD` synchronously
  in the prompt-reading path. If the filter is slow, this blocks the acme
  event loop. Consider moving it to a separate task if latency becomes an issue.
- The 4-bytes-per-token heuristic should be validated against real session
  data once sufficient sessions are accumulated in coyote_sqc.

---

## PCR-040 — Enhanced System Prompt, Memory, Coordinator, Compaction Improvements (2026-07-12)

### Design Rationale

**New package LLM.Memory:** The memory system is implemented as a separate
package (`LLM.Memory`) rather than being folded into `LLM.System_Prompt`
because it has its own discovery logic (two path roots, content capping,
truncation warnings) that is independent of prompt construction. The
separation also allows future extensions — e.g. programmatic memory query
APIs — without touching the prompt layer.

**Personality definition in Build_System_Prompt:** The personality block is
a constant string embedded at the top of the prompt rather than a separate
file. This keeps the personality always present regardless of filesystem
state and avoids a hidden configuration dependency. The content was derived
from the agent study of Claude Code's communication patterns.

**Conditional tool-use instructions:** The `Has_Editing_Tools` parameter
allows the prompt to adapt to the session's tool set. When the agent has
access to file-editing tools (shell), it is told to prefer them; when it
doesn't, it is told to print code blocks as suggestions. This avoids the
model offering `aged FILE OLD NEW` commands when tools are disabled.

**Nine-section compaction prompt:** The upgrade from 6 to 9 sections came
from the Claude Code study. The key additions are: (1) "Key Technical
Concepts" — domain knowledge the continuation agent needs; (3) "Files and
Code Sections" — with full code snippets, not just filenames; (6) "All User
Messages" — verbatim quotes of every user instruction, which proved critical
for maintaining task continuity across compaction boundaries; (8) "Current
Work" — with verbatim quotes from the last assistant response.

**Analysis-block drafting:** The `<analysis>` block gives the summarisation
model space to reason before writing. It is stripped by `Strip_Analysis_Block`
before storage, keeping context window usage minimal. The stripping logic
handles both well-formed (`<analysis>...</analysis>`) and malformed blocks
(opening tag without closing tag).

**Circuit breaker:** The breaker trips after 3 consecutive failures because
that threshold is high enough to tolerate transient provider errors but low
enough to detect persistent problems (bad model, context overflow loop).
Manual compaction remains available even when tripped — the breaker only
blocks automatic compaction.

**Per-turn reminders:** The reminder block is appended to every user prompt
rather than being in the system prompt, because system-prompt instructions
are easily forgotten over long conversations. Repetition at each turn keeps
the guidance salient.

**Display-math guidance (REQ-CORE-173, 2026-08-12):** `Build_System_Prompt`
now includes a static GUI display-math section requiring Presentation MathML,
a complete `<math>` document, and standalone `$$` delimiters. It is separate
from the compaction summarization prompt because it governs user-facing
assistant output, not internal summaries.
The regression test `Test_Default_Prompt_Contains_Display_Math_Guidance`
verifies the guidance is present.

**Partial compaction design:** The existing cut-point mechanism already
supports partial compaction semantically: `Find_Cut_Point` determines where
to split, and messages from the cut forward are kept verbatim. The
`Is_Partial` flag in `Build_Compact_Prompt` adds a scoping preamble to the
summarisation prompt when the compaction covers only the earlier portion of
a long conversation.

### Files Changed
- `src/llm/llm-memory.ads`, `src/llm/llm-memory.adb` — new package
- `src/llm/llm-system_prompt.ads`, `src/llm/llm-system_prompt.adb` — extended
- `src/llm/llm-compaction.ads`, `src/llm/llm-compaction.adb` — rewritten prompts,
  circuit breaker, analysis stripping, Build_Compact_Prompt
- `src/llm/llm-agent.adb` — memory integration, reminder appending,
  circuit-breaker tracking, analysis-stripping in Compact
- `src/coyote_app.adb` — updated Compact_Settings aggregates
- `test/src/llm_compaction_tests.adb` — updated Compact_Settings aggregates
- `test/src/llm_agent_tests.adb` — updated Compact_Settings aggregate
- `plan/problems.md` — PCR-040 implementation actions recorded
- `sdfs/core-agent.md` — this log entry

## 2026-07-30 — Sandbox Shell Profiles

**Context:** The shell tool previously ran commands with full filesystem access.
There was no way to restrict what paths a shell command could read or write.

**Solution:** A new `LLM.Tools.Sandbox` package discovers sandbox profiles from
`~/.coyote/sandbox/*.json`. Each profile is a JSON object with four optional
rule arrays: `allowWrite`, `denyWrite`, `denyRead`, `allowRead`. When a profile
is active, `LLM.Tools.Shell.Execute` wraps the command with `bwrap`
(bubblewrap), placing the entire root filesystem as read-only and selectively
adding `--bind`, `--ro-bind`, or `--tmpfs` directives per the profile rules.
Paths are normalized relative to CWD, including `.` and `..` components;
missing paths are silently skipped.

**Files touched:**
- `src/llm/llm-tools-sandbox.ads/.adb` — new package: profile discovery,
  rule loading, bwrap argument construction.
- `src/llm/llm-agent.ads/.adb` — `Sandbox_Profile` field on `Session`;
  `Set_Sandbox_Profile` and `Current_Sandbox` procedures; `COYOTE_SANDBOX_PROFILE`
  inheritance in `Create`; `Worker_Task` gains `Sandbox_Profile` access
  discriminant and passes it to `Shell.Execute`.
- `src/llm/llm-tools-shell.ads/.adb` — `Execute` gains `Sandbox_Profile`
  parameter; when non-empty, starts `setsid` before the `bwrap` arguments so
  timeout and abort signals target the complete sandboxed process group.
- `src/llm/llm-events.ads` — `Session_Info_Event` gains `Sandbox_Profile` field.
- `src/llm/llm-session_store.adb` — writes `sandboxProfile` to JSONL session
  header.
- `src/coyote_app.ads/.adb` — `App_State` gains `Current_Sandbox`/`Set_Sandbox`;
  Acme path gains `Plumb_Sandbox_Task` (port `/coyote-sandbox`,
  token `coyote-sandbox+PID/PROFILE`) and `Set_Sandbox_Command`; GUI path
  dispatches `Set_Sandbox` prompt-queue items; `COYOTE_SANDBOX_PROFILE`
  propagated to child processes; `Status_Label` shows profile name.
- `src/coyote_gui/coyote_gui-prompt_queue.ads` — `Set_Sandbox` item kind with
  `Profile_Name` payload.
- `src/coyote_app-frontend-gui.adb` — `On_Sandbox_Profile_Activate` dialog
  handler; `Sandbox Profile...` menu item under Agent menu.
- `src/coyote_app-dispatch.adb` — handles `Sandbox_Profile` in
  `Session_Info_Event` dispatch.
- `test/src/dispatch_tests.adb` — updated `Session_Info_Event` construction.
- `~/.coyote/sandbox/default.json` — initial profile with `allowWrite` and
  `denyRead` rules.
- `src/llm/llm-tools-shell.adb` — corrected process-group wrapper ordering:
  `setsid` now starts `bwrap` rather than being nested inside it.

**Test coverage (2026-07-30, extended 2026-08-08):** 24 unit tests in
`test/src/sandbox_tests.ads/.adb`
cover `Profiles_Dir`, `Available_Profiles` (empty/found), `Load_Profile` (valid
JSON / missing / bad JSON), `Build_Bwrap_Args` for all four rule types
(allowWrite→`--bind`, denyWrite/allowRead→`--ro-bind`, denyRead→`--tmpfs`),
edge cases (empty/non-existent profile, missing paths skipped, multiple rule
types coexist, depth sorting), path resolution (`.`, `./`, `~/`, absolute
pass-through), and shell+sandbox integration (allowWrite succeeds,
denyRead blocks, empty profile runs unsandboxed).  3 `coyote_app_tests`
cover `App_State.Current_Sandbox`/`Set_Sandbox`; 5 `llm_agent_tests` cover
`Set_Sandbox_Profile`/`Current_Sandbox` round-trip, env-var inheritance on
`Create`, empty default, persisted-profile resume, and profile restore/clear
on session switching; 3 `llm_session_store_tests` cover header write, header
absence, and reading `sandboxProfile` from a JSONL header.

## 2026-08-16 — Inline Unicode math guidance in system prompt

**Requirement:** REQ-CORE-173 now covers both GUI display mathematics and
inline mathematics in assistant messages.

**Implementation:** Extended `Display_Math_Guidance` in
`src/llm/llm-system_prompt.adb` with an `# Inline Math` section. The prompt
requires direct Unicode math symbols in ordinary text and prohibits
LaTeX-style inline delimiters and backslash commands, while retaining the
Presentation MathML rules for standalone display blocks.

**Verification:** Extended the existing system-prompt regression to assert the
inline section and the Unicode-symbol instruction.
The registered test count is unchanged.

**Design rationale:** Display math requires structured Presentation MathML for
reliable GUI rendering; inline math is kept lightweight and readable by using
Unicode symbols directly instead of introducing a second markup syntax.

## 2026-08-22 — Model-bound thinking provenance and failed-turn rollback

**Problem:** PCR-063 showed that a runtime model switch retained encrypted
reasoning produced by the prior model. PCR-064 showed that a non-retryable
provider failure left the unpersisted user prompt in memory but absent from
JSONL.

**Design:** `Thinking_Block` now records `Origin_Provider` and `Origin_Model`.
`LLM.Agent.Compatible_History` derives a temporary provider request view,
omitting foreign or unknown model-bound thinking while preserving durable
history, ordinary assistant text, tool calls, and tool results. Switching back
to the origin model therefore restores its reasoning continuity. Pending
messages are removed from the persistence queue only after each append succeeds;
an escaping provider or persistence exception removes only the remaining
unpersisted history suffix and restores first-prompt submitted state.

**Verification:** Added agent regressions for Grok/Luna-compatible views,
switch-back restoration, durable-history non-mutation, and HTTP 404 rollback
agreement between in-memory and loaded JSONL history. Focused tests pass.

## 2026-08-25 — Test-suite runtime controls

**Problem:** The monolithic 919-test executable used production retry
backoff during mock-provider tests and refreshed provider catalogues during
every `LLM.Agent.Create`. The resulting suite took 149–210+ seconds and
occasionally exceeded its execution timeout.

**Design:** Preserve production behavior by making both optimizations
explicitly test-runner scoped. `test/src/coyote_test.adb` defaults
`COYOTE_TEST_FAST_RETRY` and `COYOTE_TEST_NO_CATALOGUE_REFRESH` to `1`,
without overwriting caller-provided values. `LLM.Agent.Send_With_Retry` uses
50/100/200 ms delays when the first flag is enabled and retains the production
2/4/8 second schedule otherwise. `LLM.Agent.Create` skips startup catalogue
refreshes only when the second flag is enabled. Direct catalogue and model
registry tests remain able to invoke refresh operations explicitly.

**Rationale:** Zero-delay retries were rejected because the serial TCP mock
server could not reliably accept all four requests. Small nonzero delays keep
the retry test's four-attempt assertion deterministic while removing nearly
all artificial wait time. Environment controls avoid adding a production API
solely for test performance.

**Verification:** `cd test && alr build` succeeds. The retry-exhaustion test
passes in 0.49 seconds with all four attempts. With
`COYOTE_TEST_FAST_RETRY=0`, the same test passes in 14.22 seconds, confirming
the production schedule remains available. The historical full-suite runs
passed 917/919 assertions in 31.84–32.26 seconds with zero unexpected errors;
the PCR-073 native-stack fixture-isolation and exchange-reset correction now
brings the historical full suite at that point to 921/921.

## 2026-08-29 — GTK subagent recursion-depth preference

**Requirement:** The GTK Preferences dialog shall expose the persistent
maximum subagent recursion depth and save it for subsequently launched
subagents without mutating the active session.

**Design:** The preference is transported as a `Natural` field in the typed
`Coyote_GUI.Prompt_Queue.Preferences_Record` and persisted by
`LLM.Settings.Save_Preferences` as `maxRecursionDepth`. The GUI uses a bounded
integer `Gtk.Spin_Button`; zero retains its documented meaning of disabling
subagent spawning. Enforcement remains in `coyote.adb` before frontend or
session startup.

**Verification:** Extended settings persistence and GTK prompt-queue tests to
cover non-default depth 3 and zero. The focused tests pass; display-backed
DEM-033 remains the qualification procedure for the complete Preferences flow.

## 2026-08-29 — Configurable skill roots

**Requirement:** Persist optional additional skill roots in `settings.json` and
make them available to the shared skill-discovery path.

**Design:** `LLM.Settings` exposes `Skill_Paths` as an ordered string vector,
loaded from the `skillPaths` JSON array and atomically persisted by
`Save_Preferences`. `LLM.Skills.Load_Skills` scans configured roots after the
built-in global/installation roots and before project-local roots. Later roots
replace earlier entries with the same skill name, preserving documented
shadowing semantics. Invalid array elements and unavailable directories are
ignored without aborting startup.

**Verification:** Added settings and skill-discovery regressions for ordered
array loading, malformed elements, serialization/clearing, configured-root
loading, and project-local shadowing. Focused tests and the full development
suite pass.


## 2026-08-30 — SIGTERM shell-process shutdown escalation

**Requirement:** A first SIGTERM must cancel active shell tools, send SIGTERM
to all shell-tool process groups including shell-launched coyote descendants,
retain only records already flushed before shutdown, and escalate to SIGKILL
after a configurable bounded grace period. A second SIGTERM escalates
immediately. Subagents have no implicit execution timeout.

**Implementation:** Added `Coyote_Process_Control` with a protected process-group
registry, launch reservations, persistence freeze gate, and deferred signal
coordination. Added the async-signal-safe C self-pipe bridge and `/proc` descendant
scan for nested `setsid` groups. Shell launches reset the inherited coyote
SIGTERM disposition before executing the user shell or sandbox wrapper. Acme and
GUI runtimes run shutdown monitor tasks; normal UI Stop/close remains separate.
The GTK Preferences dialog persists `shellTerminationGraceSeconds`, bounded to
0..30 seconds with default 2.

**Verification:** Production and test development builds succeed. The complete
AUnit suite passes 937/937 with zero failed assertions and zero unexpected
errors. Settings and typed preference queue regressions cover the new field.
Live OS-signal injection against an interactive coyote process remains a
manual qualification activity because the test environment does not provide a
stable provider/frontend fixture.

## 2026-08-30 — GTK model-picker dB price display (PCR-087)

Added `LLM.Settings.Price_Display_Mode` with SI-prefix and dB choices. The
optional `priceDisplay` setting defaults to SI and is atomically persisted by
`Save_Preferences`. `Coyote_App.Utils.Format_DB_Price` converts stored
$/MTok values to $/tok before applying `10 × log10`; zero is `free` and
negative values are blank. GTK carries the choice through the typed preference
queue and applies it to the next model-picker invocation. Formatter, settings,
and queue regressions cover the behavior.

## 2026-08-30 — Graceful shell timeout escalation

**Requirement:** A positive shell timeout sends SIGTERM first, permits the
configured `shellTerminationGraceSeconds` interval for clean termination, and
sends SIGKILL only when the process group remains active. Manual abort retains
immediate SIGKILL.

**Implementation:** `LLM.Tools.Shell` uses protected termination state and the
descendant-aware `Coyote_Process_Control.Signal_Group` operation. Timeout
supervision sends TERM, waits on an absolute grace deadline, and escalates to
KILL. Direct child reaping is centralized and occurs before registry
unregistration, including the exceptional cleanup path.

**Verification:** Added TERM-aware and TERM-ignoring timeout regressions;
focused tests and the 943-test development suite pass. The current lifecycle
still transfers synchronous stdin before starting timeout supervision, so a
future nonblocking duplex-I/O increment remains necessary to bound pathological
large-input/large-output pipe deadlocks.

## 2026-09-04 — External static system-prompt resource (REQ-CORE-174)

**Requirement:** Static normal-agent system-prompt prose shall be maintained
outside the executable and installed below the prefix share hierarchy.

**Implementation:** Added the contiguous `share/coyote/system-prompt.md`
resource containing the role, communication, math, tool, delegation,
coordinator, and editing prose. `LLM.System_Prompt` resolves the resource
from executable-derived `$BASE/share/coyote`, permits the parent checkout
fallback for the nested test executable layout, renders capability-dependent
sections and the active subagent command with fixed-string markers, and raises
`System_Prompt_Error` for missing or empty resources. Agent text, settings,
memory, context, skills, date, CWD, shell, reminders, and compaction prompts
remain dynamic or separate as designed.

**Verification:** Production and test development builds succeed. New AUnit
regressions cover marker removal, no-tools suppression, terminal-only policy,
and coordinator rendering; all 22 system-prompt tests pass.


## 2026-08-31 — Active executable in subagent prompt

**Requirement:** Subagent shell instructions shall invoke the coyote executable
image that is actively running, rather than assuming that `coyote` is available
on `PATH`.

**Implementation:** Added `Coyote_Utils.Active_Executable_Path`, which resolves
`/proc/self/exe` through `GNAT.OS_Lib.Normalize_Pathname` with link resolution
and falls back to `Ada.Command_Line.Command_Name`. Added `Shell_Quote` for
POSIX-safe prompt rendering. `LLM.System_Prompt.Build_System_Prompt` accepts an
injectable executable path and uses one quoted command in both invocation and
example text. GUI new-window and session-fork launchers use the same active path;
skill installation-prefix discovery reuses the centralized resolver.

**Verification:** Added utility and system-prompt tests for active-path
resolution, repeated command rendering, spaces, and apostrophes. Focused tests
pass in the development test build.

## 2026-09-06 — Typed tool lifecycle status and timeout persistence (PCR-096)

**Requirement:** Tool execution status must distinguish queued work, actual worker
execution, successful completion, generic failure, timeout, and cancellation.

**Implementation:** Added `Tool_Execution_Running_Event`, per-worker
`Execution_Status`, structured shell timeout/abort results, and per-tool terminal
status mapping. Tool-result JSONL records now include a backward-compatible
`status` field; legacy records continue to derive status from `isError`.

**Verification:** Shell timeout coverage passes 22/22; agent lifecycle coverage
passes 42/42; session-store coverage passes 24/24; type coverage passes 8/8.


## 2026-09-07 — OpenCode Go session header (PCR-099)

**Requirement:** OpenCode Go requests shall carry the `x-opencode-session`
header required by the gateway for routing and prompt-cache optimization.

**Implementation:** `LLM.Providers.OpenCode_Go.Create` now accepts a
`Session_Id` stored in the provider record. `Send` adds the
`x-opencode-session` header to the constructed delegate provider on all
three wire paths (Anthropic messages, OpenAI responses, OpenAI completions).
Both `LLM.Agent` dispatch sites (main send and compaction summarization)
pass the stable `Session.Session_UUID`, mirroring the OpenRouter session
plumbing.

**Verification:** Production and test development builds succeed; the full
AUnit suite passes 846/846.

## 2026-09-07 — Codex picker reports max_context_window

**Requirement:** The model picker should show the Codex model's ceiling
(`max_context_window`, e.g. 872k for gpt-5.6-*) rather than the
subscription's default served window (272k), keeping the display
consistent with other providers (OpenRouter advertises API ceilings).

**Implementation:** `Refresh_Codex` now prefers
`Item.Max_Context_Window` when populating `Context_Window`, falling back
to the served `context_window` when the backend reports no ceiling.
Runtime behavior is unchanged: the backend currently serves past 272k up
to roughly its ceiling (verified live: accepted 910k, rejected 925k with
`context_length_exceeded`), so the larger display value does not cause
over-window rejections, and compaction thresholds follow the same
registry value as before.

**Verification:** Production and test development builds succeed; the
full AUnit suite passes 869/869.

## 2026-09-07 — Exclusive fetched Codex model info

**Requirement:** Remove the remaining hardcoded Codex model attributes so
the live catalogue is the single source of model information.

**Implementation:** `LLM.Providers.Codex.Catalogue.Model_Info` now derives
reasoning capability from a non-empty `supported_reasoning_levels`, tool
support from `supports_parallel_tool_calls`, and image support from
`image` in `input_modalities`; it also parses `max_context_window`.
`Refresh_Codex` maps all of these into registry records instead of
assuming `Supports_Tools => True` and `Supports_Images => True`.
`Max_Tokens` is 0 — the backend rejects `max_output_tokens` and the
provider already omits that field, so `Max_Tokens_For` returns the
compaction-safe placeholder of 1 while the request body never carries the
field.  `Default_Codex_Model` was deleted and `Lookup` for unlisted codex
IDs now raises `Not_Found`; the previous default (272k context, tools,
images, reasoning forced on) was the last hardcoded model data.  Test
expectations updated accordingly; the fixture gained the capability
fields fetched live.

**Verification:** Production and test development builds succeed; the
full AUnit suite passes 869/869.

## 2026-09-07 — Live Codex model catalogue (REQ: no hardcoded codex models)

**Requirement:** The Codex registry refresh shall discover models from the
backend instead of a hardcoded list, so newly released Codex models appear
without a client update.

**Implementation:** New unit `LLM.Providers.Codex.Catalogue`
(`src/llm/llm-providers-codex-catalogue.ads/.adb`) loads GET
`{base}/codex/models?client_version=99.0.0` with the cached non-expired
Codex OAuth credential (no live token refresh — that stays in
`LLM.Auth.Codex.Ensure_Valid`, keeping the startup refresh synchronous).
The response `models` array is filtered to entries with `visibility` =
`"list"` and a non-empty `slug`; `slug`, `display_name`, `description`,
and `context_window` are kept.  Results are cached for 24 hours in
`~/.coyote/codex_models_cache.json` with the same stale-fallback and
empty-on-failure semantics as the OpenRouter catalogue.  `COYOTE_CODEX_BASE_URL`
overrides the backend base for tests.  `LLM.Model_Registry.Refresh_Codex`
now maps catalogue entries into registry records instead of appending the
curated list; `Default_Codex_Model` remains as the `Lookup` fallback for
unknown IDs.  Verified live: the backend returns slugs in dotted form
(`gpt-5.5`, `gpt-5.6-sol`, `gpt-5.4-mini`, `gpt-6-astra`, ...) that are
accepted by `/codex/responses`; the previous registry slugs `gpt-5.4`,
`gpt-5.3-codex-spark`, and the ChatGPT-app slug forms (`gpt-5-5`) are
rejected with 400.  Four new `LLM.Codex.Catalogue` AUnit cases cover
fresh-cache parsing, live fetch against a mock server (endpoint path,
client_version query, bearer header, hidden-model exclusion), empty
result on fetch failure without cache, and empty result without
credentials.  Registry test expectations were relaxed to be
network-independent.

**Verification:** Production and test development builds succeed; the full
AUnit suite passes 869/869.

## 2026-09-22 — Runtime model catalogue refresh

**Requirement:** The GTK model picker shall refresh provider catalogues without
blocking the GTK main loop and shall preserve the prior registry snapshot when
aggregate refresh fails.

**Implementation:** `LLM.Model_Registry.Refresh_All` now centralizes the
startup provider sequence and accepts `Force_Live`; catalogue loaders bypass
fresh caches only for explicit refresh requests. `Coyote_GUI.Prompt_Queue`
transports `Refresh_Models` from GTK to `Agent_Task`, which publishes
`Model_Registry_Refreshed` through the protected GTK update queue. The shared
picker rebuilds its model store on the GTK main task and preserves query and
selection state.

**Verification:** Production and test development builds succeed. Focused
Prompt_Queue, Updates, Model_Picker, Model_Registry, and GUI-domain tests pass;
full-suite execution reached the model-picker tests but did not terminate
within the command timeout.

## 2026-09-07 — Codex provider dispatch and catalogue refresh

**Requirement:** The `codex` provider (OpenAI Codex subscription, ChatGPT
backend) shall participate in the standard agent dispatch, compaction
summarization, and startup catalogue refresh like every other provider.

**Implementation:** `LLM.Agent.Create` calls
`LLM.Model_Registry.Refresh_Codex` alongside the other provider refreshes
(guarded by `COYOTE_TEST_NO_CATALOGUE_REFRESH`).  Both provider dispatch
chains — the compaction summarization path and the main agentic loop —
gain an `elsif ... = "codex"` branch that constructs
`LLM.Providers.Codex.Create (Session_Id => S.Session_UUID)` and forwards
through `Send_With_Retry` (compaction path) or the standard send (agent
loop), mirroring the OpenCode Go plumbing.  `LLM.Auth.Provider_Credentials`
gains an `Account_Id` component persisted as the `accountId` field of the
`auth.json` entry (written only when non-empty, so existing files are
unaffected), used by the Codex provider for the mandatory
`chatgpt-account-id` header.

**Verification:** Production and test development builds succeed; the
full AUnit suite passes 861/861 including 15 new `LLM.Codex` cases
covering headers, endpoint path, body shape (omitted
`max_output_tokens`, `prompt_cache_key`, `store` never true), encrypted
reasoning replay, credential guards, and registry visibility.
## 2026-09-07 — Ephemeral COYOTE_SUBAGENT_MODEL precedence (REQ-CORE-143)

`LLM.Agent.Effective_Model_Spec` now consults a non-empty
`COYOTE_SUBAGENT_MODEL` environment value for subagent-mode sessions after an
explicit `Model_Spec` and before the persistent
`defaultSubagentProvider`/`defaultSubagentModel` settings. Empty values fall
through to the persistent default; ordinary (non-subagent) sessions ignore
the variable entirely. `Coyote_App` gains a package-level
`Subagent_Model_Override_State` protected object holding the process-scoped
override; the agent task sets or clears both the object and the environment
variable when it consumes the typed `Set_Subagent_Model` queue item. The
`--physical-window` startup path clears the variable along with the other
coordinator inheritance values.

**Verification:** New agent-precedence test covers override-beats-persistent,
explicit-beats-override, empty-clears, and ordinary-session-ignores cases;
full suite passes 849/849.

## 2026-09-07 — Retryable curl transport errors (REQ-CORE-145)

`LLM.Agent.Is_Retryable_Error` now classifies transient libcurl
transport-level failures as retryable alongside HTTP 429/5xx statuses,
matching the `curl_easy_strerror` fragments for CURLE_HTTP2_STREAM (92,
"Stream error in the HTTP/2 framing layer"), CURLE_HTTP2 (16),
CURLE_RECV_ERROR (56), CURLE_SEND_ERROR (55), CURLE_GOT_NOTHING (52),
and CURLE_PARTIAL_FILE (18).  These failures occur sporadically
mid-stream on healthy endpoints (observed against chatgpt.com,
ollama.com, and opencode.ai) and previously aborted the turn as
non-retryable.  The new `Is_Transport_Error_Message` helper performs the
substring matching; CURLE_WRITE_ERROR (23) remains non-retryable because
coyote raises it deliberately through the write callback when the user
aborts.

**Requirement:** Transient transport-level curl failures shall be
retried by `Send_With_Retry` with the standard backoff rather than
failing the turn.

**Implementation:** `LLM.Agent.Is_Retryable_Error` (agent loop retry
classification) consults the new body-private
`Is_Transport_Error_Message` predicate in addition to the existing HTTP
status-code parsing.  No changes to `LLM.HTTP` or provider code.

**Verification:** New `LLM.Agent` test drops the connection without a
response on the first request (CURLE_RECV_ERROR path) and asserts the
Auto_Retry_Start event fires and the second attempt streams normally;
full suite passes 870/870.

## 2026-09-16 — Per-tool completion events for GUI tool cards

**Problem:** Tool cards remained `Running` until every tool in an agent batch
finished because `LLM.Agent` emitted all `Tool_Execution_End_Event` values only
after the batch result barrier released.

**Implementation:** `Results_Store` now records completion indices and exposes
a protected `Take_Next` entry. Worker tasks publish results there, while the
agent task consumes them and emits each terminal tool event immediately. The
agent still persists tool-result messages in original call order, preserves
run-group barriers, and centralizes cancellation-note/result-text finalization.
The frontend and conversation stack required no changes.

**Verification:** Production and test development builds succeed. Parallel,
abort, sequential, and group-order focused tests pass; the parallel regression
uses a slow first tool and fast second tool and verifies completion events are
fast-first while persisted results remain call-ordered. The complete suite was
run with the updated test filter after focused verification.

## 2026-09-12 — GUI-configurable libcurl low-speed timeout and retry

The GUI Preferences dialog now exposes `httpLowSpeedTimeSeconds`, persisted in
`~/.coyote/settings.json` with a default of 30 seconds, a 0–300 second bound,
and zero disabling the low-speed protection. `LLM.Agent.Create` applies the
setting before catalogue refresh; `LLM.HTTP` configures a one-byte-per-second
low-speed limit and the selected low-speed duration on each request. Curl
failures now preserve their numeric result code in `Curl_Error` messages, and
curl code 28 (`CURLE_OPERATION_TIMEDOUT`) plus compatible timeout strings are
classified as retryable while user cancellation remains non-retryable.

Verification: production and test development builds succeed. Settings
load/clamp/save coverage passes 17/17; HTTP low-speed timeout and numeric-code
coverage passes 5/5; typed Preferences queue coverage passes 5/5; mnemonic
coverage passes 5/5; existing agent retry coverage passes 44/44. The
provider-level timeout-retry mock was not retained because its full SSE fixture
completes instead of producing a low-speed timeout; the deterministic HTTP
regression covers the curl code path and existing agent transport regression
covers the retry loop.

## 2026-09-07 — Codex catalogue tool-support parsing fix (PCR-100)

**Requirement:** Codex models discovered by the live catalogue shall
retain tool capability parsed from `supports_parallel_tool_calls`, and
catalogue refresh degradation shall never be silent.

**Implementation:** The live catalogue encodes
`supports_parallel_tool_calls` as a JSON boolean, but `Parse_Model` read
it through `Get_Natural_Field`, whose `JSON_Int_Type` kind guard silently
returned the default 0 — leaving `Supports_Tools = False` for every codex
model, so `Build_Tools_Json` emitted `"[]"` and codex requests carried no
`tools` field. The catalogue body gains `Get_Boolean_Field` (accepts only
`JSON_Boolean_Type`, returns the caller default otherwise) and
`Supports_Tools` now parses through it. Refresh failures are logged:
`Load_Catalogue` reports the fetch-failure-without-cache degradation on
standard error, and `Model_Registry.Refresh_Codex` logs unexpected
catalogue exceptions instead of swallowing them.

**Verification:** The fresh-cache catalogue test asserts
`Supports_Tools = True` for the fixture record carrying
`supports_parallel_tool_calls: true`, and the live-fetch test asserts the
default stays False when the field is absent; full suite passes 870/870.

## 2026-09-09 — Percentage-based step-wise auto-compaction (REQ-CORE-060, REQ-CORE-116..119, REQ-CORE-230)

Auto-compaction now uses `Threshold_Percent` (valid range 1..100, default
80) rather than a fixed reserve-token margin. `Should_Compact` computes
`floor(Context_Window * Threshold_Percent / 100)`. The agent evaluates the
estimated persisted history after every complete assistant/tool step and
compacts before the next provider request; final responses do not trigger an
unnecessary post-turn compaction, and individual tools in one batch are never
split by compaction. Persistent `autoCompaction` and
`compactionThresholdPercent` settings are loaded and saved atomically.

Verification: production and test development builds succeed; the complete
AUnit suite passes 875/875. Agent regressions cover multi-step threshold
compaction and session reload persistence; settings and queue tests cover
loading, saving, malformed/out-of-range defaults, and typed GUI transport.

## 2026-09-08 — Targeted tool cancellation and result-channel messages (REQ-CORE-055a..055d)

`LLM.Agent` now maintains a protected per-session registry of active tool-call
IDs, individual abort flags, completion state, and optional cancellation
messages. `Request_Abort` remains whole-turn Stop and fans out to every tool;
`Request_Tool_Abort` cancels only the requested queued or running invocation.
Queued cancellation synthesizes a terminal cancelled result without a Running
event. Running shell cancellation preserves partial output, emits the normal
cancelled end event, and appends the supplied message to the model-facing and
persisted `Tool_Result` text. The existing call ID and `status: "cancelled"`
contract remain unchanged.

The typed frontend control and versioned RPC codec now support `abortTool` with
required `toolId` and optional `message` fields. Global Stop remains distinct.
Focused RPC tests cover round-trip and invalid payloads; existing global and
parallel abort regressions remain active.

## 2026-09-16 — Canonical context-window indicator synchronization

The persistent status context values and GUI progress bar now consume one
canonical prompt-context occupancy state.  `LLM.Types.Usage.Context_Tokens`
records provider-normalized prompt tokens: Anthropic combines input with its
cache-read and cache-write components, while OpenAI uses the reported
prompt/input total without adding cached-token detail fields again.  Generated
output and reasoning tokens are excluded from occupancy; raw usage fields remain
available for billing and session statistics.

`LLM.Events.Context_Update_Event` is emitted after provider-message history
updates, tool-result batches, and successful compaction.  The dispatcher stores
its snapshot in `App_State.Context_Tokens`, updates the GUI fill indicator, and
formats the status context segment from that same field.  Session history replay
and session reset also update the shared state and indicator.  Persisted
assistant usage includes `contextTokens`, with older sessions falling back to
content estimation.

Verification: development build succeeds; focused compaction, OpenAI
Completions, OpenAI Responses, and Anthropic provider tests pass.  Added tests
cover prompt-only context calculation, provider cache handling, protected state
independence, context event ordering, and persisted context-token round trips.


## 2026-09-26 — Secure temporary-file location and cleanup

Added `Coyote_Temp_Files`, which creates unique files atomically under `/tmp`
with POSIX `mkstemp` and provides best-effort deletion. Shell image diagnostics
now use this allocator and delete the capture file from the execution cleanup
path; GUI and SQC image rendering use the same allocator, close descriptors on
writer failures, and remove the image file after loading (including exceptions).
A focused AUnit regression checks that new files are under `/tmp` and are
removed. Existing `GNAT-TEMP-*` artifacts are not modified by this change.

Verification: production and test development builds succeed; the focused
`Coyote_Temp_Files` test passes 1/1 and shell tool suite passes 22/22. The
existing 224 `test/GNAT-TEMP-*.TMP` artifacts remain unchanged.

## 2026-10-19 — Retry Responses service overloads (PCR-109)

Responses failures inside HTTP-200 streams previously emitted `Error_Stop`
without raising, so the exception-based retry loop treated the provider call as
successful. Added the shared `LLM.Providers.Transient_Provider_Error` contract
and an explicit Responses allowlist: `server_is_overloaded` code or
`service_unavailable_error` type. Streaming failed/error events and non-streaming
failed responses extract concise message/code/type diagnostics without echoed
instructions or tools. The provider raises only after HTTP callbacks return,
preserving the service exception identity rather than a curl write error.

The agent retains its three cancellable retries with 2/4/8-second backoff.
Attempt builders and pending tools are cleared before retry/backoff; failed
response state is also discarded when cancellation intersects failure handling.
Ordinary streaming cancellation retains its existing partial-output behavior.
Permanent failures are not retried and cannot execute pending tools. A permanent
failure after a transient attempt now ends retry reporting with `Success=False`
and the concise terminal error, rather than falsely reporting successful retry.

Verification: explicit development application and test builds pass, with the
application dependency also in development. The full Xvfb-backed AUnit suite
passes 935/935 in 42.31 s wall; Agent passes 54/54 and Responses passes 15/15.
Fourteen added registered cases cover overload recovery/exhaustion, permanent
errors, malformed/null error fields, non-streaming parity, cancellation at
message end and backoff, failed text/tool isolation, retry completion reporting,
and diagnostic redaction. `git diff --check` passes. This is developer
self-evaluation; independent acceptance remains with the user. Live providers
and guarded real subagent subprocess tests were not enabled.


## 2026-10-22 — Native math capability guidance in the system prompt

Expanded PCR-123's delimiter-only guidance in `share/coyote/system-prompt.md`
to describe the implemented common-math profile: fractions, indexed roots,
operators/limits, font styles, accents, delimiters and AMS-style arrays. The
instructions distinguish literal code from rendered formulas, explain currency
escaping and command-based Greek/symbol input, keep multilingual prose outside
math, prohibit all macro definitions/package/file loading, state bounded input
and array sizes, and direct unsupported expressions to readable source/prose.
No full-TeX or full KaTeX/MathJax compatibility is claimed.

Strengthened the existing math-guidance regression in
`test/src/llm_system_prompt_tests.adb`; no registrations were added. Development
test build passes and the focused `LLM.System_Prompt` family passes 32/32,
zero failures/unexpected errors (`/tmp/coyote-math-prompt-build.log`,
`/tmp/coyote-math-prompt-tests.log`). `git diff --check` passes. The prompt is
loaded from the resource at runtime; no embedded-prompt regeneration is needed.
This is developer verification, not live-provider behavioural qualification.

## 2026-11-28 — Dynamic tool cancellation tracking (PCR-154)

The protected cancellation registry now maps tool IDs to non-owning flag
references and cancellation notes. The batch owns one stable flag per call
and registers every call before publishing execution-start events. Completion
removes an entry and returns its note in one protected operation. On dispatch
failure, the agent signals outstanding workers, waits for the group's local
tasks to finish, and clears remaining entries before the batch flags expire.
This does not add a parallelism limit or alter `run_group` scheduling.

Both development builds succeeded. The new mocked-provider regression cancels
call 65, checks all persisted results and the note, injects a grouped dispatch
failure, and verifies that the tool ID can be reused. All five focused batch
tests and the full Xvfb-backed AUnit suite passed (1,155/1,155, zero assertion
failures or unexpected errors). GTK interactions passed 9/9; the runner's
injected failure containment self-test passed. This is developer verification,
not live-provider qualification or independent acceptance.

## 2026-11-28 — Model input-modes catalogue plumbing (PCR-153)

`LLM.Model_Registry.Model_Info` gains `Input_Modes`, a canonical
comma-separated input-mode list (`text`, `image`, `audio`, `video`, `file`
order; PDF folds into `file`; unknown tokens preserved after the known
classes). `LLM.Types.Canonical_Input_Modes` performs the normalisation.
Provider catalogues now retain what their APIs report: OpenRouter and Codex
keep raw `input_modalities` lists joined with commas, Copilot derives `text`
or `text,image` from `capabilities.supports.vision`, Ollama derives modes
from the documented `/api/show` capability vocabulary (`vision` means image
input, `audio` means audio input) and caches an `input_modes` enrichment
field, and OpenCode Go passes the OpenRouter cross-reference match through.
Curated fallbacks derive `text, image` or `text` from the existing
`Supports_Images` flags; no per-model modality data is hardcoded. The column
is informational only and never gates or alters requests.

Both development builds pass. Focused groups: LLM.Types 9/9,
LLM.OpenRouter.Catalogue 3/3, LLM.Codex.Catalogue 8/8, LLM.Catalogue 3/3,
LLM.Model_Registry 18/18. Full Xvfb-backed AUnit 1,156/1,156 (209.18 s
wall). GTK interactions 9/9; runner containment and the HTTP-timeout
lifecycle check pass. Evidence under
`plan/evidence/model-input-modes-2026-11-28/`. This is developer
verification, not live-provider qualification or independent acceptance.

## 2026-11-28 — Provider credential state and API-key entry (PCR-155)

Requirements REQ-CORE-272 (provider credential state in the GUI) and
REQ-CORE-273 (API key entry, removal, storage, and precedence) were added to
SRS-CORE, and REQ-CORE-073 was amended to the four-tier resolution order with
the stored `auth.json` key first. The Providers window lists all seven
implemented providers; catalogue refresh after key changes travels the
existing `Prompt_Queue.Refresh_Models` path on the agent task, and provider
availability continues to gate on `Available_Models` credential filtering.
Pure display helpers (`Mask_Api_Key`, `Stored_Api_Key_Label`,
`Key_Action_Label`) live in `Coyote_App.Utils` alongside the model-picker row
helpers and are covered headlessly (5/5).

Verification: both development builds pass (profile `development`); full
Xvfb AUnit 1167/1167, zero failed assertions and unexpected errors,
198.644444 s cumulative; focused families providers 3/3, LLM.Auth 39/39,
LLM.Settings 18/18, Coyote.App.Utils 5/5; GTK interactions 9/9; runner
containment and HTTP-timeout lifecycle PASS. Evidence under
`plan/evidence/providers-api-keys-2026-11-28/`. Developer verification only —
no live-provider qualification, interactive acceptance, or release.

## 2026-11-29 — Context-percentage overflow on image-heavy histories (PCR-159)

A resumed JANES Fighters Anthology session aborted every prompt with
`coyote_app-utils.adb:564 overflow check failed`. `Context_Percentage`
multiplied a `Natural` token count by 100, overflowing above
`Natural'Last / 100`; the count itself was inflated because
`LLM.Compaction.Estimate_Tokens` charged tool-result images by base64 length
instead of by geometry. After a 1,570-call `shell` batch stopped on `length`,
784 screenshots remained in history and the tail estimate reached 26,818,732
tokens against a provider-reported 303,694.

Both sites were corrected: the percentage is computed in
`Long_Long_Integer` and saturates at `Natural'Last`, and images are charged by
geometry, with tool-result headers parsed from a 64-byte base64 prefix (PNG,
GIF, JPEG) and a 3x3 tile fallback. The formula arrived in PCR-130 with no
recorded derivation; it is OpenAI's published GPT-4o/GPT-4.1 image schedule,
not a coyote measurement, and provider step deltas in the affected session do
not confirm it. Shared tile accounting also replaced the previous `4 *`
character multiplier on user images. `Estimate_Context_Tokens` now scans past
unmeasured assistant replies instead of discarding an older usable anchor. The
same history estimates 924,900 tokens (88 % of its window).

Verification: both development builds pass; focused `LLM.Compaction` 9/9 and
the new `Context_Percentage` case pass; full Xvfb AUnit 1,171/1,171
(220.8 s wall); GTK interactions 9/9; runner self-test PASS. Evidence under
`plan/evidence/context-overflow-2026-11-29/`. The installed
`/home/gtnoble/.alire/bin/coyote` was not reinstalled. The oversized tool
batch and the `length` stop are separate open issues; this is developer
verification, not qualification or acceptance.

## 2026-11-29 — Abort closes stream blocks before the terminal event (PCR-160)

Investigating "Stop during thinking does not stop immediately" (PCR-160)
found that the provider `Send`/`Send_Request` exception handlers emitted
`Agent_End_Event` while stream blocks were still open, and the abort gate in
`LLM.Agent`'s `Provider_Event_Handler` raised before `Thinking_End`,
`Text_End`, or `Tool_Call_End` could be delivered. An aborted run therefore
never closed its thinking block; the partial content was only materialized by
`Finish_Open_Block` at the aborted-persistence point.

`Close_Blocks` is now extracted from `Finalize_Message` in
`LLM.Providers.Anthropic_Messages`, `LLM.Providers.OpenAI_Completions`, and
`LLM.Providers.OpenAI_Responses` (the Responses variant keeps the
`Saw_Function_Call` stop adjustment in `Finalize_Message`). Each provider
unwind calls `Close_Blocks` before `Emit_Agent_End`, so blocks close exactly
once and in presentation order. The agent abort gate now exempts
`Agent_End_Event` and the end-of-block updates so the closures reach the
event handler before the raise terminates the HTTP stream.

New AUnit case `LLM.Agent abort during provider thinking closes the block`
(`test/src/llm_agent_tests.adb`, with the `Thinking_SSE_Payload` mock helper)
aborts from the first thinking delta of a two-delta reasoning stream and
asserts `Thinking_End`, `Was_Aborted=True`, no early `Message_End`, and the
existing prompt-plus-partial-reply persistence. Verification: full Xvfb suite
1175/1175, zero failures/errors, 200.578313 s cumulative; abort regression
groups (`LLM.Agent cancels` 5/5, `LLM.Agent rolls back` 4/4) pass. Evidence:
`plan/evidence/stop-thinking-2026-11-29/`. Abort remains cooperative at the
HTTP layer; see PCR-160 limits. Not an acceptance.

## 2026-11-29 — Session-load fast path (PCR-161)

Session loading repeatedly scanned the whole session store and re-parsed the
JSONL up to four times per load. `Session_Lister.Find_Session_File` now
memoises positive lookups in a protected map with one-stat revalidation;
`LLM.Session_Store.Create_Session` and `Session_Lister.Fork_Session` register
their published files (`Register_Session_File`), and `Flush_Cache` covers
external mutations. The per-directory scan is guarded so one unreadable or
oversized project directory no longer aborts the search of the rest.

`LLM.Agent.History` exposes the already-parsed conversation;
`Coyote_App.History.Render_Session_History` takes an optional `Messages`
vector and uses it for `Estimate_Context_Tokens` instead of re-reading the
log, and hoists `Session_Work_Dir` / `Session_Created_At` out of the render
loop. Tool-result lookup is a hashed map keyed by tool-call id.

Verification: full Xvfb suite 1176/1176 (199.14 s wall); new cache case in
`test/src/session_lister_tests.adb`; focused `Find_Session_File` 4/4,
`Coyote_App.History` 2/2, `LLM.Session_Store` 29/29. See PCR-161 limits;
not an acceptance.

## 2026-12-02 — Ollama provider migrated to the OpenAI Responses API (PCR-164)

The ollama provider now speaks the non-stateful OpenAI Responses wire
(`POST /v1/responses`, Ollama v0.13.3+) through
`LLM.Providers.OpenAI_Responses.Provider` instead of the Chat Completions
compatibility wire. Both `LLM.Agent` call sites (agentic loop and the
compaction summarizer) construct the Responses provider, and the registry
`Wire_Format` for ollama models is `"openai-responses"` so tools take the
Responses flat function shape and image tool results no longer need the
REQ-CORE-203 stub split.

Endpoint resolution is unified in `LLM.Agent.Resolve_Ollama_Endpoint` and
`LLM.Providers.Ollama.Api_Root`: `COYOTE_OLLAMA_BASE_URL` (new), then the
models.json `baseUrl` override (now honoured for requests as well as the
catalogue), then `https://ollama.com/v1/`. A configured root
(`http://localhost:11434`) and a `/v1` base normalize to the same API root,
from which `/v1/responses` and the native `/api/tags`, `/api/show` catalogue
endpoints derive. `Is_Ollama_Configured` sees the same override.

`LLM.Providers.OpenAI_Responses` gains `Set_Allow_OpenAI_Extras`; the Ollama
configuration disables it and inline cache hints so requests carry only
Ollama's documented subset (no `store`, `include`, or
`prompt_cache_breakpoint`). The provider now omits the `Authorization`
header entirely when no API key resolves (REQ-CORE-152 keyless local
servers). SRS REQ-CORE-150/151/152/153/154/155/156/201/204 and design
D-003/§4.1/§5.6/§5.6a updated.

Verification: development builds pass; new loopback mock-server cases
`LLM.Agent uses the Ollama Responses wire` and `LLM.Agent compacts through
the Ollama Responses wire` pass 1/1 each; full Xvfb suite 1183/1183 twice
(218.02 s and 217.55 s wall) with zero failures/errors;
`check-gtk-interactions.py` 9/9, `check-gtk-interaction-runner.py`
containment PASS, `check-http-timeout-lifecycle.py` PASS. Evidence:
`plan/evidence/ollama-responses-2026-12-02/`. Requires a server exposing
`/v1/responses` (no Completions fallback); live Ollama behaviour is not
qualified and this is not an acceptance.

## 2026-12-04 — Earlier, correctly grouped subagent delegation (PCR-165)

`share/coyote/system-prompt.md` uses a single conditional coordinator block.
It defaults to early, bounded parallel delegation for substantial independent
work. It specifies worker scope, edit ownership and evidence, the exact shell
`stdin` and `run_group` pattern, and result handling and synthesis.

`LLM.Agent.Create` enables the block only when tools are enabled and the
current process depth is below `maxRecursionDepth`. The CLI and agent share
`Coyote_Utils.Current_Recursion_Depth`; CLI diagnostics are preserved and
invalid depth disables the guidance for embedded sessions. Neither scheduler
behavior nor the recursion default changed.

Full development suite: 1191/1191. Evidence, including the limited matched
prompt pilot and the increased latency/token use on its two delegated tasks,
is in `plan/evidence/subagent-delegation-2026-12-04/`.

## 2026-12-05 — Shared text steering for active agent runs

`LLM.Steering` gives the GUI main agent and headless RPC workers the same
bounded FIFO for run-scoped input. Only the agent task changes history. It
adds steering after outstanding model and tool work, before the next model
request. A protected final check either reserves queued input or closes the
run immediately. Stop and errors reject input not yet sent. Subagents still
write one final JSON result and exit. Optional `steering: true` session
metadata keeps replay and Fork within the original turn.

Development builds and the full Xvfb suite passed (1,198/1,198, zero failures
or errors). Focused AUnit checks cover tool-batch ordering, pause/Resume,
Stop, and Fork boundaries. `test/tools/check-subagent-steering.py` passed
against the development binary with a loopback-only model stub. This is
developer verification, not live-provider qualification.

## 2026-12-05 — Shell timeout feedback survives truncation (PCR-166)

The shell prefixes nonempty timed-out results with the timeout notice. The
agent's existing prefix-based result cap retains it alongside partial output;
the full result still spills to a file. No-output timeouts, manual abort, and
structured termination statuses are unchanged.

The regression test failed before the fix and passed afterward. Both
development builds, the full Xvfb suite (1,200/1,200), GTK interaction and
containment checks, and the offline HTTP lifecycle check passed.

## 2026-12-05 — Sandbox device grants (PCR-167)

`LLM.Tools.Sandbox` adds an empty-by-default `Allow_Devices` vector and
`allowDevices` JSON array. Syntax is checked on load and save. At launch the
native helper in `src/coyote_sandbox_devices.c` verifies canonical host
character nodes without opening a driver. Recognized filesystem rules cannot
replace `/` or `/dev` when device grants are present. A distinct `--dev-bind`
adds each requested node to the existing private `/dev`. Host permissions
apply; no default profiles or default execution boundaries changed. See
`plan/evidence/sandbox-devices-2026-12-05/` for verification and the outstanding
host KVM check.

## 2026-12-06 — Recoverable shell output (PCR-168)

`LLM.Tools.Shell` drains separate stdout and stderr pipes and builds a bounded
text preview. `LLM.Tool_Capture` streams raw bytes to private session-owned
stages without a storage quota, publishes them before the tool-result record,
and reports per-stream status and observed bytes. Tool metadata in JSONL
uses relative names; provider requests render absolute paths ahead of the
preview. The current session JSONL path in the model prompt supports on-demand
recovery after compaction. Forks copy retained references; deletion removes
the sidecar. `--no-session` leaves no durable archive. Sandbox policy and the
compaction format are unchanged.

Developer recovery fixture: `python3 test/tools/check-tool-archive-recovery.py`.
It exercises exact UTF-8 paths, real compaction and restart, and an isolated
archive write fault. See PCR-168 for the remaining verification evidence.

## 2026-12-06 — Subagent thinking resolution and combined runtime overrides

`LLM.Agent.Effective_Subagent_Thinking` resolves a subagent's initial level
from a valid non-empty `COYOTE_SUBAGENT_THINKING_LEVEL`, then a valid
`defaultSubagentThinkingLevel`, then the caller-supplied coordinator thinking
level (from `COYOTE_THINKING_LEVEL` or `defaultThinkingLevel`), then `Off`.
An explicit `off` is a valid winning value, not an inherit request.

Runtime selection uses combined queue items. `Set_Model` carries the
coordinator's current-session `Model_Spec` and `Level`. `Set_Subagent_Model`
carries independent `Override_Spec` and `Override_Thinking` values for future
subagent launches; an empty value clears only its own override. The agent task
publishes `COYOTE_SUBAGENT_MODEL` and `COYOTE_SUBAGENT_THINKING_LEVEL`, and
`Coyote_App.Publish_Subagent_Settings` reports both effective values through
`Set_Subagent_Settings_Readout`. New physical windows clear
`COYOTE_THINKING_LEVEL`, `COYOTE_SUBAGENT_MODEL`, and
`COYOTE_SUBAGENT_THINKING_LEVEL`.

Five focused agent tests passed, covering level parsing, precedence,
session creation, header metadata, and the outgoing provider request.
`python3 test/tools/check-subagent-thinking.py` passed four actual child
process cases against a loopback provider, checking request and header
agreement. No live-provider qualification is claimed.

## 2026-12-13 — Reported prefix-cache counts (PCR-169)

The three provider adapters record whether they received a valid cache-read
count. Assistant session usage persists `cacheReadKnown`; legacy records
can recover positive counts but cannot prove that a zero was reported.
Cache-heavy Anthropic-wire responses use normalized prompt tokens to bill
uncached input, avoiding negative turn costs before `Message_End` delivery.
Provider, session-store, and loopback agent regressions passed in the full
Xvfb suite. No live-provider qualification was performed.

## 2026-12-13 — Shared saved usage decoder (PCR-170)

Session resume and transcript replay share validation of the existing
assistant usage fields. A malformed or missing cache count cannot be
interpreted as a reported zero; legacy positive counts are accepted only
when the presence marker is absent. The final Turn summary uses normalized
input from the same assistant message, with no estimate or earlier-step
fallback. The JSONL writer format is unchanged. The final full Xvfb suite
passed (1,254/1,254), including persistence and replay regressions.
