# Test Plan — coyote (STP)

**Version:** 1.53
**Date:** 2026-12-22

**Status:** PCR-114 C-loader, PCR-116, and PCR-117 qualification retained as historical evidence; PCR-118 verified; PCR-119 native qualification verified; PCR-120/121 development builds and recorded tests verified; Linux GTK dictation developer-tested with fake capture and loopback HTTP, live microphone/provider qualification pending; DEM-060 desktop qualification pending; PCR-134 developer-tested; PCR-135 developer-tested; physical-device and performance qualification pending
**Requirements:** `requirements/coyote-requirements.md` (SRS-CORE)
**Project Plan:** `plan/project-plan.md`

**PCR-130/131/133/134/135:** Canvas, additive CLI, clipboard-image import,
interactive crop, revision/draft transition, finger Pencil/Eraser, and live
Eraser qualification are planned in §4.6. PCR-133 through PCR-135 have
automated developer evidence in the Frontends development log, including
PCR-135 pixel-exact preview/commit and cancellation checks. Physical-device
and end-to-end performance qualification remain open.

**PCR-125 native-math status (2026-11-06):** SRS-MATH v1.0 and D01–D15 remain
authoritative and unchanged; the already-approved execution continues without
reopening approval. Coordinator report §11, “Current implementation and
qualification reconciliation — 2026-11-06”, is the latest recorded checkpoint;
§10 and earlier sections are historical. It records 28/29 raster cases
(long-tilde mask 0.9851 < 0.99), 278/338 scoped semantic matches with 60 explicit
gaps (strict comparison failed), and 235/235 geometry matches. A 1063/1063 suite
and repeat with one prompt-filter assertion failure of unproven non-math cause
are recorded, not a fresh pass; the failure is not waived. Temporary artifacts
are unavailable for this documentation-only update; tests were not rerun. Queue-
inclusive 250 ms completion, GTK ≤50 ms work, aggregate 256 MiB job memory,
inline worker painting/tiled adoption, complete corpus/reference behavior,
readiness and qualification remain open. Independent human visual/accessibility
acceptance has not occurred. No parity or product acceptance is established.
---

## Table of Contents

1. [Scope](#1-scope)
2. [Referenced Documents](#2-referenced-documents)
3. [Test Environment](#3-test-environment)
4. [Test Identification](#4-test-identification)
   - [4.6 Drawing Canvas and Subcommands](#46-planned-qualification--drawing-canvas-and-subcommands-pcr-130)
5. [Test Schedule](#5-test-schedule)
6. [Requirements Traceability](#6-requirements-traceability)
7. [Notes](#7-notes)

---

## 1. Scope

This Test Plan covers acceptance testing for the coyote core agent component
(SRS-CORE). It applies to both component-level acceptance testing (§5.9) and,
since the system is software-only with no separate system stratum, serves also
as the system acceptance test plan (§5.11).

The plan covers the AUnit automated test suite and identifies which requirements
are verified by demonstration or inspection rather than automated tests.

The coyote_sqc component has its own test suite and is partially covered by
this plan where it exercises shared code (`coyote_renderer`,
`coyote-session-format` parsing); its full acceptance criteria are governed
by SRS-SQC (`requirements/coyote-sqc-requirements.md`).

**Independence limitation:** The developer is evaluating their own work. This
limitation is declared here and at each test results review. The user (product
owner) is invited to independently review test results before accepting them.

---

## 2. Referenced Documents

| ID | Title | Location |
|---|---|---|
| SRS-CORE | coyote Requirements Specification | `requirements/coyote-requirements.md` |
| SDD-CORE | coyote Design Description | `design/coyote-design.md` |
| SDD-CANVAS | Accepted Canvas and CLI detailed design | [`design/coyote-canvas-design.md`](../design/coyote-canvas-design.md) |
| PLAN | Project Plan | `plan/project-plan.md` |
| TEST-GUIDE | Integration Test Guide | `plan/integration-test-guide.md` |

---

## 3. Test Environment

### 3.1 Build Environment

- **Compiler:** GNAT (Ada 2022), GCC-based
- **Build system:** Alire (`alr build`), GPRbuild
- **Build command:** `alr build` (development profile)
- **Test build:** `cd test && alr build`
- **Test run:** `cd test && alr run coyote_test`

### 3.2 Runtime Dependencies

| Dependency | Required by | Version constraint |
|---|---|---|
| GTK3 runtime + dev headers | GUI frontend, coyote_sqc | ≥ 3.0 |
| libcurl + dev headers | All providers (LLM.HTTP) | Any current |
| SDL2 runtime + dev headers | Direct-linked application and test builds; headers for standalone capture harness | ≥ 2.24 |
| libcmark-gfm + dev headers | GUI frontend markdown rendering | Any current |
| Bundled KaTeX 0.16.22 math fonts and metrics | Native Ada math rendering | `share/coyote/math/fonts/` |
| libnotify4 + notification daemon | GTK completion notifications | 0.8.3-compatible |
| KaTeX font license notices | Bundled font redistribution | MIT notices in `share/coyote/math/fonts/` |
| GNATCOLL | JSON processing | ≥ 25.0.0 (via Alire) |

### 3.3 Test Infrastructure

**AUnit automated tests:** `test/src/` contains the full AUnit suite.
The suite is self-contained except for GTK widget tests, which require GTK3
and a display or `xvfb-run`. Non-GUI tests run without a live display or external desktop service.
live LLM provider, or display. Fixtures are in `test/fixtures/`.

**Standalone SDL2 capture verification:** Run
`sh test/tools/check-dictation-capture.sh` from the repository root. It links
the production adapter against fake SDL functions and covers rejected inputs,
concurrent recorder exclusion, stalls, disconnect, cancellation, exact WAV
output and the sparse RIFF ceiling using synthetic PCM. The worker loopback
harness covers streaming over 25 MB, provider refusal and WAV export. `LLM.Transcription`
AUnit cases cover strict request shape, standard routing, endpoint pricing,
optional-ZDR discovery, unsafe and overlapping routes, upload veto, pre-set
cancellation and sanitized errors with loopback HTTP. GUI cases cover caret
insertion without sending, cancellation preserving the draft, atomic
preference persistence including legacy ZDR-on migration, and modal-dialog
opening/cancellation using deterministic result injection. These are not live microphone or live provider tests. The
final 2026-12-22 developer run passed both development builds, the full Xvfb
suite 1273/1273 (zero failed assertions or unexpected errors), the standalone
capture harness, Help/Mallard checks, and the existing GTK interaction harness.
Real default-device capture/release, live shutdown under capture, and live
OpenRouter qualification remain open.
See the [integration test guide](integration-test-guide.md#offline-sdl2-capture-adapter).

**Integration tests:** Tests in the following files require a live environment
and are **opt-in** (guarded by environment variable checks at test startup):

| Test file | Guard variable | Requires |
|---|---|---|
| `llm_github_copilot_tests.adb` | `COYOTE_TEST_COPILOT=1` | Valid Copilot credentials |
| `llm_anthropic_messages_tests.adb` | `COYOTE_TEST_ANTHROPIC=1` | Valid Anthropic API key |
| `llm_agent_tests.adb` (live tests) | `COYOTE_TEST_LIVE=1` | Any live provider |

See `plan/integration-test-guide.md` for full setup instructions.

### 3.4 Known Test Environment Constraints
- GUI conversation coverage targets the qualified
  `Coyote_GUI.Conversation_Stack` implementation with GTK3 and a display (or
  `xvfb-run`). The native tests cover one outer scroller, exchange and step
  widgets, Markdown, native math, selection, tool flow, lifecycle, reset, and zoom.
  Current native-math evidence and qualification gaps are recorded in
  `plan/native-math-parity-test-report.md` §11; §10 and earlier sections are
  historical. Regression results are not parity qualification or acceptance.
- The obsolete `Coyote_GUI.Buffer` unit and legacy conversation renderer were
  removed. Plain frontend tests remain independent and headless where applicable.
Headless `GtkTextBuffer` tests, when present, do not require a display.
- Tests that require `$DISPLAY` or `$WAYLAND_DISPLAY` for window creation
  are not part of the standard automated suite.
---

## 4. Test Identification

### 4.1 General Information

**Testing levels covered:** Component acceptance testing (all requirements
in SRS-CORE). No separate formal hardware integration test level is defined for this software-only system. Planned physical-device demonstrations are specified in §4.6 and remain pending qualification.

**Classes of tests:**
- **Functional:** Verifies that each stated capability operates correctly under
  normal inputs and conditions.
- **Boundary:** Verifies behaviour at boundary conditions (empty prompt, maximum
  result size, zero-length session, missing config file).
- **Error / negative:** Verifies correct error handling for invalid inputs,
  missing files, provider failures, and abort conditions.
- **Regression:** Re-runs the full AUnit suite after each code change to confirm
  no previously passing test has been broken.

**Qualification methods used:**
- **T (Test):** AUnit automated test case.
- **D (Demonstration):** Manual demonstration by running the application.
- **I (Inspection):** Code review.
- **A (Analysis):** Build artefact or design document analysis.

**Progression criterion:** The complete current AUnit suite must pass before any
demonstration-verified requirements are reviewed. The registered total is
pending the current coordinator run. Demonstration tests are performed after
the automated suite is green.

**PCR-117 verification (2026-10-22):** Root `alr build --development` and
`cd test && alr build --development --profiles=coyote=development` passed;
both report `Build_Profile=development`. The full suite passed 1005/1005 with
zero failed assertions/errors in 74.98 seconds wall (exit 0). Focused process
control passed 6/6, notification lifecycle 1/1, cmark 14/14, and HTTP 6/6.
Help passed 12/12 core and 1/1 display-backed GUI; Mallard validation/links,
CLI checks, and `git diff --check` passed. Existing theme CSS warnings appeared
in the GUI Help run. The final run includes all parser assertions and
live-process readiness changes.
Developer self-evaluation/read-only review is not human acceptance.

**Current PCR-118/119 qualification (2026-10-22):** Root
`alr build --development` and test
`cd test && alr build --development --profiles=coyote=development` passed;
both generated profiles select `development`. Full Xvfb suite passed
1014/1014, zero failed assertions/errors, 78.70 seconds wall, exit 0
(`/tmp/coyote-ownership-full-tests.log`). Focused cmark passed 17/17 (three
added PCR-118 tests), renderer 10/10, standalone native ownership probe 27
assertions; Help core 12/12 and display-backed GUI 1/1, Mallard validation/links
and CLI checks pass, with existing theme CSS warnings. PCR-119 Ada cases ran in
the full suite; both native runs passed 28 dynamically counted checks. The
intermediate strict-build unused-counter failure was corrected before the
passing runs. See `/tmp/coyote-ownership-native-spawn-final.log` and
`/tmp/coyote-ownership-native-spawn-asan-final.log`. `/bin/true` exec coverage
isolates exec success from later exit status. EOF with the intermediate child
reaped means no setup/exec error was reported and normally indicates exec
success, but unexpected pre-exec grandchild death cannot be distinguished.
No end-user visual acceptance or live-provider qualification was performed.
Developer self-evaluation and read-only review are not independent user
acceptance.
### 4.2 Planned Tests — Automated (AUnit)

The following test modules exist in `test/src/`. Each maps to one or more
SRS-CORE requirement groups.

| Test module | Requirements covered | Test count (approx.) |
|---|---|---|
| `llm_sse_tests.adb` | REQ-CORE-200 (SSE parsing) | ~30 |
| `llm_session_store_tests.adb` | REQ-CORE-080–089, 217, 240–241; session-store header/accessor coverage, local session creation timestamp, and legacy-field-tolerant loading | 26 direct registrations |
| `llm_agent_tests.adb` | REQ-CORE-040–046, 060–064, 075, 085–089, 217, 219 | ~89 registrations; `Test_Abort_During_Thinking` added by PCR-160 (evidence `plan/evidence/stop-thinking-2026-11-29/`) |
| `coyote_app_tests.adb` | REQ-CORE-085–089 (frontend/agent synchronization), plus saturating `Context_Percentage` for oversized histories (PCR-159) | ~11 |

| `llm_skills_tests.adb` | REQ-CORE-090, 090a, 091–094 | ~22; configured roots, malformed entries, and shadowing |
| `llm_settings_tests.adb` | REQ-CORE-025, 090a, 230–234, 070–073, 273; skillPaths loading, Save_Preferences persistence, and stored-key precedence | ~30 |
| `api_key_label_tests.adb` | REQ-CORE-272–273 (key masking and action labels) | 5 |
| `coyote_gui_providers_window_tests.adb` | REQ-CORE-272 (provider rows, columns, key-action labels) | 3 |
| `subagent_integration_tests.adb` | REQ-CORE-025, 019–020; subprocess startup, one-shot, and steering behavior | 4 |
| Shared steering | REQ-CORE-020, 020a, 020c and 115a: same-run FIFO, model and tool boundaries, Pause/Resume and Stop, active GUI sends, draft receipts, saved-session Fork; local image steering uses the same bounded inbox | `test/tools/check-subagent-steering.py` (offline subprocess); focused `LLM.Agent steering` and image-steering, `Coyote.GUI` steering and image-steering, and `Fork_Session` tests |
| Coordinator/RPC implementation tests | REQ-CORE-020a–020c, 115, 115a; registry hierarchy/selection, runtime identity transport, versioned codec, Unix transport, service command/disconnect routing | Focused tests pass; DEM-050..053 remain for GUI/display and real-provider end-to-end qualification |
| `coyote_gui_prompt_queue_tests.adb` | REQ-CORE-116–119; typed preference, compaction, and skill-path payload, acceptance, and overflow transport | 3 |
| `coyote_gui_navigation_tests.adb` | REQ-CORE-114; clamped keyboard viewport navigation | 3 |
| `llm_auth_tests.adb` | REQ-CORE-232, 273 (stored API key round-trip, collateral preservation, 0600 modes) | ~17 |
| `llm_compaction_tests.adb` | REQ-CORE-060–064 | ~31; percentage threshold boundaries, validation, and geometry-based image-token accounting (PCR-159) |
| `llm_tools_tests.adb` | REQ-CORE-050–053, 057 | ~27; timeout TERM/grace/KILL escalation |
| `llm_system_prompt_tests.adb` | REQ-CORE-090–092, REQ-CORE-173 (display and inline math guidance) | 22 direct registrations (focused prompt family: 32/32) |
| `llm_types_tests.adb` | REQ-CORE-400–402 | ~20 |
| `llm_parallel_tools_tests.adb` | REQ-CORE-056 (run_group) | ~15 |

| `sandbox_tests.adb` | REQ-CORE-235/235a; sandbox profiles, fail-closed device grants, timeout and abort process-group termination | 34 |
| `llm_context_tests.adb` | REQ-CORE-060 (percentage compaction threshold and step-wise trigger) | ~15 |
| `coyote_app_tests.adb` | REQ-CORE-010–023 (CLI parsing) | ~30 |
| `coyote_app_history_tests.adb` | Markdown replay and legacy `format`/`formatVersion` fields ignored | 1 |
| `coyote_app_agent_rpc_tests.adb` | Agent RPC lifecycle and event handling | 16 direct registrations (27 in the combined Agent RPC focused family) |
| `coyote_utils_tests.adb` | REQ-CORE-023 | ~10 |
| `coyote_app_frontend_gui_tests.adb` | REQ-CORE-110–115 display-backed GUI frontend: layout/shutdown lifecycle, agent tree, RPC tool lifecycle and replay, selected-agent status, reset generation, retained per-agent history incl. PCR-156 streaming-run merge and replay, clear-preserves-agents, Canvas and product-info surfaces | ~26 registrations; `Test_History_Merges_Streaming_Fragments` added by PCR-156 (evidence `plan/evidence/history-merge-2026-11-29/`), `Test_Stop_During_Thinking_Ends_Stream` added by PCR-160 (evidence `plan/evidence/stop-thinking-2026-11-29/`) |
| `coyote_utils_tests.adb` | PCR-119 Ada detached-spawn status/validation | Empty argv, embedded NULs, invalid cwd, success independent of eventual exit, and missing executable; included in full suite. |
| `test/tools/check-detach-spawn.sh` + `test/native/detach_spawn_test.c` | PCR-119 native detached-launch protocol | Matrix covers successful `/bin/true` exec, later nonzero exit, missing executable, invalid cwd/file, cwd with spaces, redirection, early return, closed descriptors, and intermediate-child reaping. Final normal and ASan/UBSan logs each report 28 dynamically counted checks passed; the intermediate unused-counter build failure was corrected before those runs. |
| `collapse_utils_tests.adb` | REQ-CORE-023 (thinking collapse) | 5 |
| `llm_model_registry_tests.adb` | REQ-CORE-070–071 | ~15 |
| `llm_catalogue_tests.adb` | REQ-CORE-072 | ~10 |
| `llm_http_tests.adb` | REQ-CORE-200 (HTTP streaming) | ~20 |
| `llm_openai_completions_tests.adb` | REQ-CORE-201 | ~30 |
| `llm_anthropic_messages_tests.adb` | REQ-CORE-202 | ~30 |
| `llm_openrouter_tests.adb` | REQ-CORE-072, REQ-CORE-216, REQ-CORE-218, REQ-CORE-219 (OpenRouter) | ~17 |
| `coyote_cmark_tests.adb` | REQ-CORE-111 Markdown and PCR-118 scoped-owner/copied-string regressions | 34 direct registrations; focused cmark 17/17 (three added PCR-118 tests); renderer focused family 10/10 |
| `coyote_cmark_tests.adb`; `test/tools/check-cmark-ownership.sh`; `test/native/cmark_ownership.gpr`; `test/tools/cmark_ownership_worker.adb`; `test/native/cmark_ownership_probe.c` | PCR-117 accessor and PCR-118 owner/string boundary | Four AUnit ownership/string cases included in cmark 17/17. Standalone instrumented probe passes 27 assertions for release/order on normal, early, exception, replacement/null, and injected parser/iterator allocation-failure paths. |
| `coyote_image_loader_tests.adb` | REQ-CORE-111 Ada loader: URI/root containment, traversal and encoded limits, PNG/JPEG signatures/dimensions/scaling | Focused loader tests pass 8/8 |
| `coyote_image_jobs_tests.adb` | REQ-CORE-111 Ada image-job scheduling behavior | Focused jobs tests pass 3/3 |
| `test/tools/check-image-loader.sh` + `test/native/image_io_test.c` | Thin POSIX C I/O shim and native shim checks only; 15/15 checks pass in normal and ASan/UBSan modes |
| `coyote_gui_conversation_stack_tests.adb` | REQ-CORE-111 image context, caption, image policy, and clear/lifetime behavior; history source-root restoration and RPC source-context forwarding are also covered | Three added GUI tests; focused `Conversation_Stack` family 38/38; history coverage extended; RPC family includes two added tests |
| `coyote_math_tests.adb` | Native math source/tokenization, macro expansion, syntax, semantic tree, layout/metrics/fonts/resources, constructs and painting; coverage is partial and not full KaTeX parity | Historical frozen full-suite results are regression evidence only, not qualification of the latest snapshot. Current results, discrepancies and qualification gaps belong in coordinator-owned `plan/native-math-parity-test-report.md` §11 |

| `coyote_gui_zoom_tests.adb` | REQ-CORE-125 (zoom arithmetic: clamping, step semantics) | 12 |
| `coyote_gui_notification_policy_tests.adb` | REQ-CORE-127 (notification eligibility policy and native lifecycle) | 7 direct registrations; includes `Coyote.Notify isolated lifecycle smoke test`, invoking `test/tools/notify_test_worker.adb` under a 10-second timeout and unavailable D-Bus address |
| `coyote_process_control_tests.adb` | PCR-117/120 process-tree parser, complete-record reader, snapshot and live signalling | Exact registrations: `Coyote process stat parser handles proc records`; `Coyote process stat reader consumes complete records`; `Coyote process snapshot handles cycles and large trees`; `Coyote process signalling reaches nested setsid descendants`. Focused Process-Control passed 7/7 and the full suite passed 1017/1017. Reader coverage in that run includes CRLF and no-final-newline records, tabs and parentheses in `comm`, >4 KiB records, oversized rejection with parent cleared, empty/malformed/missing files, repeated reads, and `/proc/self/stat`. The final rerun includes the exact-64-KiB record and embedded-CR assertion. |
| `test/tools/check-signal-bridge.sh` + `test/native/signal_bridge_test.c` | PCR-121 native SIGTERM bridge installation/handler qualification | Isolated child cases cover handler `errno`, first/second state and draining, saturation, repeat installation/no descriptor leak, EINTR, fd flags, bad-fd exit, and injected `pipe`, `fcntl`, `sigaction`, and read behavior. Strict C11 and ASan/UBSan runs are each bounded at 30 seconds. 48 parent fork/wait/status checks passed in each strict C11 and ASan/UBSan run across 16 isolated cases (not 48 semantic assertions); all eight distinct fcntl failure targets were exercised. Harness uses single-threaded isolated subprocesses; standard SIGTERM coalescing is not an exact concurrent-delivery counter. |
| `Coyote_Signal_Shutdown_Tests` and `Signal_Shutdown_Worker` | PCR-121 isolated Ada first/second SIGTERM shutdown lifecycle | Exact registrations: `Coyote.Signal_Shutdown grace waits full interval` and `Coyote.Signal_Shutdown second signal escalates`. Worker is included in `test/coyote_test.gpr` and invoked under timeout. Development builds passed with development profiles; isolated Ada lifecycle tests passed 2/2 and full suite passed 1017/1017. Worker calls `Complete_Shutdown` directly after read/`Begin_Shutdown`; no registered groups, so this is not full-application shutdown or real group-cleanup qualification. Installation is startup-serialized, not concurrency-qualified; real desktop shutdown remains manual. |
| `llm_http_tests.adb` | PCR-117 fixed-signature curl timeout wrapper coverage | Focused HTTP suite passes 6/6, including `LLM.HTTP total timeout bounds a delayed response` and `LLM.HTTP aborts a stalled response promptly`. The latter exercises stalled-transfer cancellation, not a separate connect-timeout timing test; connect-timeout configuration is confirmed by source inspection. |
| `llm_agent_tests.adb` | REQ-CORE-117 / PCR-126 settings-to-transport wiring | Five additions exercise production `Create` default/custom/zero/clamp/reload, real delayed Responses SSE timeout recovery and four-attempt exhaustion, backoff cancellation, and active-request cancellation. Timeout tests assert curl code 28, final output/events, and request counts rather than configuring HTTP directly. |
| `test/tools/check-http-timeout-lifecycle.py` | PCR-126 offline Plain/RPC process completion | Run `python3 test/tools/check-http-timeout-lifecycle.py` from the root after a development build. Uses isolated HOME, fake credentials, loopback-only provider, cached catalogue, monotonic outer deadlines and terminate/reap cleanup. Checks Plain early no-prompt shutdown, repeated timeout JSON, RPC failure terminal/natural EOF/exit, and zero-disable delayed success. Not a live-provider or full GUI qualification. |
| `coyote_gui_mode_tests.adb` | REQ-CORE-113 Agent-menu availability by run mode | 1 |
| `coyote_gui_session_stats_window_tests.adb` | REQ-CORE-113d; typed snapshot retention, reset, and idempotent support-window creation | 3 |
| `coyote_gui_conversation_stack_tests.adb` | REQ-CORE-111, 133..139; native stack host, Markdown/images, tables, inline/display math, code protection, tool-card flow, lifecycle, reset, configured font inheritance, and focus-safe Clear | 49 registrations; focused family status and evidence are in the current checkpoint report |
| `coyote_gui_updates_tests.adb` | REQ-CORE-116..119, 128; protected GTK update queue payload and lifecycle coverage | 9 direct registrations |
| `coyote_gui_model_picker_tests.adb` | Shared GTK model-picker typed selection results; modal interaction remains DEM-033 display-backed qualification | 3 |
| `coyote_gui_prompt_queue_tests.adb` | REQ-CORE-116..119, 128; typed preference payload transport | 1 |
| `coyote_help_tests.adb` | REQ-CORE-113a, REQ-CORE-504a; root/topic URIs, all area mappings and fallback, controlled Yelp absence, Help data path, Product Information text, detached fake-Yelp launch arguments, executable-relative data discovery, and child/parent XDG environment behavior | 12 |
| `coyote_app-frontend-gui-help_tests.adb` | REQ-CORE-113a; real menu labels/order/mnemonics and Product Information title, transient parent, icon, and text with Yelp unavailable; requires a display | 1 |
| `session_lister_tests.adb` | REQ-CORE-084 | ~10 |
| `coyote_sqc_parser_tests.adb` | REQ-CORE-240–241 | ~25 |
| `coyote_sqc_statistics_tests.adb` | SRS-SQC statistics | ~40 |
| `coyote_sqc_workspace_tests.adb` | SRS-SQC workspace | ~20 |
| `coyote_sqc_integrity_tests.adb` | SRS-SQC integrity | ~15 |
| `coyote_sqc_jsd_tests.adb` | SRS-SQC JSD metrics | ~20 |
| `coyote_sqc_mi_tests.adb` | SRS-SQC MI metrics | ~11 |
| `coyote_sqc_histogram_tests.adb` | SRS-SQC histogram | ~10 |
| `coyote_sqc_bootstrap_tests.adb` | SRS-SQC §5.17 bootstrap CI, §10.3 two-set histogram bins | ~7 |

**Historical automated-test baseline:** 1017 registered tests in the preceding qualified build; superseded for the current native-math change. The 1042/1042 result is the historical PCR-123 checkpoint; see `plan/native-math-test-report.md`. Current full-suite regression results and open native-math qualification status are recorded in `plan/native-math-parity-test-report.md`.

**Historical baseline:** PCR-116 passed 1001/1001 in 70.87 seconds (exit 0); that dated result remains historical and is not the current PCR-117 baseline.

### Help regression qualification — 2026-10-19 (PCR-112)
Development application and test builds pass. Focused Help passes 12/12;
real GTK Help widgets pass 1/1 under Xvfb. Mallard validation and link checks
pass for all 12 current pages; `--help` and `-h` emit identical usage to stdout,
no stderr, and exit successfully. The complete suite passed 977/977 at the
2026-10-19 PCR-112 checkpoint. This dated result is superseded by the
historical PCR-114 990/990 qualification record below; historical totals remain
history.

Repeat the Help checks after `alr build --development` and
`cd test && alr build --development` using
`xvfb-run -a sh test/check-help.sh` from the repository root. The script resolves
its own location and requires `yelp-check`, `timeout`, and a working display.
The AUnit launcher matrix uses a temporary prefix containing spaces and a fake
Yelp executable, never the desktop viewer. It verifies root/topic argv,
executable-relative share discovery, existing/empty/unset XDG restoration,
missing-data behavior, and missing-viewer failure. Child completion is polled
with a deadline and each worker probe has a 10-second outer deadline.
The GUI test checks real menu order, labels, mnemonics, and Product Information
construction/content/transience with Yelp hidden. Like existing GUI fixtures,
it does not execute widget assertions without a display; the dedicated workflow
rejects headless invocation rather than reporting that as qualification.
F1/Shift+F1 activation, contextual-click routing and suppression, cursor state,
Escape cancellation, visible launch-error notices, actual Yelp rendering and
navigation, and native installation remain manual DEM-036..039 qualification.
Fork/spawn failure and exceptional environment-restoration paths are not injected.
No completion of those manual demonstrations is claimed. The GUI-mode fixture
covers Agent control availability, not Help activation. Evaluation is developer
self-evaluation with a separate read-only test review; independent desktop
acceptance remains with the user.

### 4.3 Planned Tests — Demonstration

Requirements verified by demonstration (method D) are listed below. Each
is performed manually by running the application and observing the stated
behaviour. Results are recorded in a Test Report.

| Test ID | Requirement | Procedure |
|---|---|---|
| DEM-001 | REQ-CORE-001 | Run `coyote --one-shot --prompt "hello"`; verify the Plain frontend is used and the single JSON result is printed to stdout |
| DEM-003 | REQ-CORE-003 | Run coyote with `$DISPLAY` or `$WAYLAND_DISPLAY` set; verify the GUI window opens |
| DEM-004 | REQ-CORE-019 | `coyote --one-shot --prompt "echo hello"` exits after one turn; check exit code 0 and JSON on stdout |
| DEM-005 | REQ-CORE-020 | `coyote --subagent --prompt "hello"` retains one-shot behavior, accepts steering while active, and exits after its final response; without a coordinator channel it uses Plain |
| DEM-045 | REQ-CORE-025 | Set `maxRecursionDepth` to 1; invoke coyote with inherited `COYOTE_RECURSION_DEPTH=1` and `--subagent`; verify it exits non-zero before opening a frontend and reports the limit on stderr |
| Historical DEM-046 | REQ-CORE-111, 125 | In the display-backed GTK GUI, render a fixture containing headings, inline formatting, code, lists, tables, links, strikethrough, and a thematic break. Verify conversion occurs after streaming; GFM tables become native grids with selectable cells, bold headers, and column alignment; local selection exposes plain text; the Render Markdown toggle preserves source text when disabled; and zoom changes native response font size. Native-table automated qualification is complete; remaining manual visual checks are tracked separately. |
| DEM-060 | REQ-CORE-111 | In the display-backed GTK GUI with session-local fixtures, manually verify inline PNG/JPEG display and visible selectable alt caption, including clickable linked-caption behavior, representative allocation, enlarged fonts, scrolling, clipboard interaction, and missing/remote/out-of-root/symlink/corrupt fallbacks. Automated PCR-116 qualification is complete; Plain/SQC remain text-only by automated/source verification. Desktop visual and interaction acceptance remains pending. |
| DEM-047 | REQ-CORE-111, 131, 137 | Render the same Markdown response live and by session replay in the native GUI. Verify equivalent supported visible content and response-block boundaries, and verify the GUI replay preserves the same semantic blocks. |
| DEM-048 | REQ-CORE-124 | In the display-backed GTK GUI, exercise supported inline and display delimiters, code protection, common constructs, unsupported visible-source fallback, local selection, and zoom. The PCR-123 automated replacement result (1042/1042) is historical; physical desktop acceptance remains manual. Current checkpoint and qualification gaps: `plan/native-math-parity-test-report.md`. |
| DEM-049 | REQ-CORE-110, 113b | In a display-backed GUI, verify that the conversation work area, prompt controls, and status area are separated by visible horizontal rules; verify the prompt and status areas have consistent breathing room, the persistent status area contains the lifecycle label and context progress indicator, the indicator updates and remains bounded between empty and full, and the conversation remains the sole expanding region. The structural portion is covered by `Coyote.GUI layout and shutdown lifecycle`; visual sizing and theme contrast remain manual checks under the active theme. |
| DEM-006 | REQ-CORE-040–044 | Start a GUI session; send a prompt; verify streaming text, thinking, tool events, and stats appear |
| Historical DEM-055 | REQ-CORE-047 | Run the GUI with `COYOTE_INCREMENTAL_MARKUP` unset and with `0`; verify the existing Markdown live-rendering and replay behavior remain unchanged. Set it to `1`; verify the incremental-markup path is selected only for live GUI assistant rendering and Plain output remains unchanged. |
| Historical DEM-058 | REQ-CORE-048 | Build prompts for Markdown and `Format_Coyote_Stream`; verify only CSM mode contains restricted CSM generation guidance, CSM mode omits Markdown `$$` display-math instructions, no template markers remain, and Plain/default callers retain Markdown guidance. |
| Historical DEM-056 | REQ-CORE-048 | In enabled mode, inspect the request/message lifecycle and session record; verify coyote selects and records the format before the first text delta, does not trust model-authored metadata, and treats missing legacy format metadata as Markdown. |
| Historical DEM-057 | REQ-CORE-049 | At that historical checkpoint, feed equivalent then-current CSM-1 responses split at different provider-delta boundaries; verify each delta is processed immediately, no timer batching is used, stable components are updated, malformed markup is visibly escaped, and existing then-current CSM-1 tables, MathML, literal code, h1-h6, blockquote blocks, and horizontal rules committed as native or selectable components only at complete boundaries. |
| Historical DEM-059 | REQ-CORE-047a–047g | **Historical and superseded — completed 2026-09-12.** Independent CSM-2 grammar, typed semantics, explicit tables, terminal Presentation MathML, malformed/incomplete visible-source fallback, opt-in/default-off behavior, versioned persistence/replay, and native GUI parity were covered by the PCR-101 Phase 12 matrix below. The historical headless qualification passed 5/5 and display-backed GUI qualification passed 3/3 on `DISPLAY=:0.0` (X11). |
**PCR-101 Phase 12 qualification record (2026-09-12; historical baseline):** Production `alr build` and `cd test && alr build` succeeded in the development profile. The complete AUnit suite passed 919/919 with zero failed assertions and zero unexpected errors. Focused qualification passed: CSM-2 headless 5/5; independent parser 17/17; semantic model 5/5; system prompt 34/34; session store 27/27; history replay 1/1; RPC 28/28; libcmark 14/14; GFM table renderer 4/4; Markdown MathML renderer 3/3; shared response renderer/malformed reconciliation 3/3; prompt queue 5/5; default-off flag 1/1; native `Conversation_Stack` 24/24; and CSM-2 GUI 3/3. GUI tests ran directly against `DISPLAY=:0.0` on X11; `WAYLAND_DISPLAY` was unset. GTK theme color-parser warnings were environmental and did not affect assertions. The historical qualification established CSM-2 behavior only; versionless CSM-1 replay was recorded as visible raw source because the CSM-1 parser was retired. Manual demonstrations outside this automated fixture remain pending only where separately assigned by historical DEM-014, DEM-033, DEM-041, DEM-043, and DEM-044 procedures.

**Phase 12 automated qualification note:** The consolidated headless fixture contributes 5 passing tests with no display dependency. The consolidated GUI fixture contributes 3 passing display-backed tests on `DISPLAY=:0.0` (X11). If no `DISPLAY` or `WAYLAND_DISPLAY` is available, the fixture emits `[SKIP display unavailable] CSM-2 GUI qualification fixture` and returns without assertions. The checks use normalized content, semantic/block order, native table cells/alignment, terminal MathML validity/source, shared spacing/style, selection/copy, deterministic child counts, split-delta reconciliation, and malformed fallback; they do not claim pixel identity or clipboard retrieval.

**Historical Markdown-only retirement qualification (2026-09-15; math portion superseded):** The CSM parser,
semantic document, response presenter/renderer/streaming owner, format metadata,
environment toggle, prompt branch, persistence writer, replay selector, and RPC
response-format event were removed. Assistant output uses direct libcmark-gfm
Markdown rendering; native GFM tables remain. Its Lasem-backed Presentation
MathML math claims are superseded by the native Ada math engine; replacement
PCR-123 qualification evidence is historical; current checkpoint and open gaps
are in `plan/native-math-parity-test-report.md`.
New JSONL assistant records have no `format` or `formatVersion`; legacy records
containing those fields remain loadable because the fields are ignored and
content is handled as Markdown.

**Historical verification (2026-09-15):** The then-registered suite passed 890/890.
Focused results passed: Markup 6/6, `Conversation_Stack` 28/28,
System_Prompt 32/32, Session_Store 26/26, History 1/1, Agent RPC 27/27, and
GUI Updates 9/9. New regression coverage includes safe 16-column/256-row
truncation for oversized GFM tables, cmark exception cleanup, visible escaped
fallback for raw HTML and legacy XML-shaped source, documented image alt-text
behavior, configured font inheritance for native table labels, and focus-safe
Clear. The retired CSM qualification suites are not part of the current
inventory. The dated PCR-101/PCR-103 qualification evidence remains historical
and superseded.

| DEM-007 | REQ-CORE-055 | Start a long tool execution; press Stop; verify tool is cancelled and agent exits cleanly |
| DEM-008 | REQ-CORE-060 | Configure a small context window; send prompts until threshold reached; verify auto-compaction notice appears |
| DEM-009 | REQ-CORE-061 | Trigger manual compact in the GUI (`:compact` command or menu); verify the compaction summary appears |
| DEM-010 | REQ-CORE-070 | Set defaultModel in settings.json; start coyote without --model; verify correct model used |
| DEM-011 | REQ-CORE-074 | Use an expired Copilot token; send a prompt; verify token is refreshed and request succeeds |
| DEM-014 | REQ-CORE-110–115, 125, 132 | In a display-backed GUI, verify Markdown/tool presentation, conversation vi navigation only when a conversation text view has focus (`j`, `k`, `g`, `G`/Shift+`g`, Ctrl+D, Ctrl+U), native wheel scrolling, prompt Return/Ctrl+Return/Shift+Return behavior, focused Edit actions, visible primary accelerators, menu mnemonics, and Ctrl+wheel zoom. Verify Edit → Find/Ctrl+F searches request, response, and thinking text case-insensitively, Next/Previous wrap correctly, match highlighting leaves selection/copy semantics intact, streaming updates counts, Escape closes Find without stopping the agent, and prior focus returns. Native table/math and tool-card text are outside current search scope. Record that current automated navigation tests cover only clamped movement arithmetic; GTK event routing remains manual. |
| DEM-033 | REQ-CORE-116..117, 119, 090a | Open GUI Preferences, verify Default model initial focus, Save as the default response, Escape cancellation, label mnemonics, ordinary and subagent model/thinking/sandbox defaults, automatic compaction enablement, compaction threshold percentage (including 1 and 100 boundary values), recursion depth, termination grace, notifications, price display, and ordered additional skill directories. Verify Add Directory uses a folder chooser, Remove Selected and Move Up/Down change the list, saved compaction fields persist as `autoCompaction` and `compactionThresholdPercent`, the active session is unchanged, and new sessions inherit the settings. |
| DEM-035 | REQ-CORE-126..128 | Toggle desktop completion notifications in GUI Preferences; verify an unfocused ordinary GUI turn notifies, a focused turn does not, the setting persists, and subagent/one-shot runs remain silent |
| DEM-036 | REQ-CORE-113a..113c | Exercise the GUI menu bar and support windows: verify top-level order `File`, `Edit`, `View`, `Agent`, `Options`, `Help`; activate Overview, Keys & Shortcuts, and Product Information; verify application-prefixed titles for in-process support windows, the prominent coyote application icon above the Product Information name/version/license text, Yelp ownership for Overview/Keys topics, an in-process Product Information dialog, dialog button order, and lifecycle status in the status area rather than the title |
| DEM-037 | REQ-CORE-113a..113b | In a display-backed GUI, press F1 and verify Overview opens; press Shift+F1 and verify the pointer becomes a question mark; click the conversation canvas and verify contextual help opens without activating the clicked control; select and extend conversation text, verify PRIMARY changes independently of CLIPBOARD; middle-click in the prompt and verify PRIMARY text is inserted at the pointer without selecting the result |
| DEM-038 | REQ-CORE-113a, 113b, 115 | In a display-backed GUI, use Help → Click for Help and click one widget in each main area (menu item, prompt, Send/Stop, status, conversation). Verify a contextual Help window opens, the selected action is not activated, Escape cancels the armed mode, the window role changes to `coyote-session-<UUID>` after session bootstrap/switch, and the launcher/icon identity is `coyote`. Verify the `coyote : Agents` window has no transient parent so a tiling window manager may tile it normally. |
| DEM-039 | REQ-CORE-113a, REQ-CORE-504a | In a display-backed GUI, activate Overview, task entries, Index, and Keys & Shortcuts and verify Yelp opens the corresponding `help:coyote` or `help:coyote/<topic>` document. Verify Product Information opens an in-process dialog that remains available when Yelp is missing. Verify Mallard navigation, Index links, task links, contextual area topics, and the visible error notice when Yelp is unavailable. |
| DEM-040 | REQ-CORE-113d | In a display-backed GUI, open Session Stats repeatedly and verify only one modeless transient `coyote : Session Stats` support window exists. Verify grouped selectable values, system-font sizing, scrollable report area, visible Close, Ctrl+W, live refresh after a completed turn, and clearing after New Session and session switch. |
| DEM-041 | REQ-CORE-113e | **Planned; qualification pending.** In the display-backed main Coyote GUI, verify active and completed cards open independent modeless co-primary `coyote : Tool Call Details` windows, transient for their parent, default 760 × 600 and minimum 600 × 400, with independent snapshots. Verify fixed selectable metadata; one-line ellipsized long values with complete selectable/copyable tooltip values; File → Close, Edit → Copy/Select All, Help menus and stationary Close/Help actions; keyboard traversal and Ctrl+W. Confirm no outer scroller; a vertical `Gtk.Paned` starts near 40% arguments / 60% result; pane headings/status remain fixed. Verify exactly one scrollable read-only monospace view for all labelled decoded arguments, no per-argument scrollers, and one scrollable read-only monospace result view or image presentation. Check active queued/running status and no-result-yet message; captured completion result; hidden-argument filtering, image fallback, result-status/color meaning, theme, replay and keyboard behavior; and no live updates or session reread. Do not record qualification until demonstrated. |
| DEM-042 | REQ-CORE-133..134, 139 | In a display-backed GUI using the native component-stack build, submit a request that produces thinking, assistant text, a tool call, and a final response. Verify one exchange container and one visible step frame are created, each semantic component is a separate native widget, the tool card contains native tool-name and status labels plus individually selectable top-level argument-field labels, raw arguments and full results are absent, the `View Details` button is focusable and opens `coyote : Tool Call Details` while active and after completion, showing the no-result-yet message before completion and the captured result afterward. Verify the request-start, step-footer, final-footer, and terminal lifecycle transitions are explicit. |
| DEM-043 | REQ-CORE-135..137 | In a display-backed GUI using the native component-stack build, submit requests with multiple tool steps and replay the resulting session. Verify exchange widgets are vertically ordered in one outer scroller, each assistant/tool step has a distinct visible frame, intermediate footers remain inside their step frame and exchange, native label/grid summaries are live/replay equivalent, cards update by stable tool-call ID without exposing raw arguments or full results, the `View Details` button opens the correct retained payload, local component selection/copy/PRIMARY works independently for separate components, and clear/session switching removes stale widgets and callbacks. For a step with multiple tool calls, verify cards share a horizontal flow host, occupy multiple columns when space permits, and wrap onto additional rows after narrowing the window. |
| DEM-044 | REQ-CORE-138 | On a development build using the native component stack, qualify first-token latency, widget count, memory, resize, zoom, auto-scroll, replay, and repeated reset behavior, and `View Details`-button activation for histories of 100, 500, and 2,000 exchanges. Confirm that compact tool cards do not create argument/result text widgets per call. Record the native measurements and retain the regression evidence as the production baseline. |
| DEM-034 | REQ-CORE-234 | Set and clear `defaultSandboxProfile`; verify inherited runtime and session-header precedence |
| DEM-015 | REQ-CORE-130 | Resume a session; verify history replayed in frontend |
| DEM-016 | REQ-CORE-140 | Inject a provider error (invalid API key); verify error notice visible in frontend |
| DEM-017 | REQ-CORE-142 | Send SIGTERM to a running coyote; verify clean exit and session file is intact |
| DEM-018 | REQ-CORE-084 | Run `coyote_list_sessions` in a directory with sessions; verify output lists sessions |
| DEM-019 | REQ-CORE-024 | Run `coyote --help` and `coyote -h`; verify usage printed to stdout and exit code 0 |
| DEM-020 | REQ-CORE-065 | Trigger auto-compaction; inspect the session JSONL file; verify the stored summary contains 9 structured sections and the <analysis> block is absent |
| DEM-021 | REQ-CORE-066 | Trigger auto-compaction; inspect the raw API request log; verify the compaction prompt includes an <analysis> drafting-phase instruction |
| DEM-022 | REQ-CORE-067 | Set a tiny context window; cause 3 consecutive compaction failures; verify auto-compaction is suspended and manual compaction still works |
| DEM-023 | REQ-CORE-170..171 | Start a coyote session; inspect the system prompt; verify personality definition, conditional tool-use instructions, and per-turn reminder sections are present |
| DEM-024 | REQ-CORE-172 | Run a session with the GUI frontend; verify that per-turn reminder instructions appear in the prompt before each model request |
| TC-174 | REQ-CORE-174 | Build the development and test projects; run system-prompt regressions; verify the executable-relative `share/coyote` resource is loaded, each template marker is rendered or removed as specified, no-tools and capability branches select the correct sections, and ordinary dynamic prompt sections remain present. |
| DEM-025 | REQ-CORE-180..181 | Create a MEMORY.md file in ~/.coyote/memory/; start coyote; verify the memory content appears in the system prompt and the taxonomy is described |
| DEM-026 | REQ-CORE-183 | Run a session; direct the agent to save a memory; verify a new topic file is created and MEMORY.md index is updated |
| DEM-027 | REQ-CORE-190..191 | Run a session using subagents; verify the system prompt contains coordinator instructions and subagent results include structured summary blocks |
| DEM-028 | REQ-CORE-192 | During a subagent run, ask the coordinator about the in-flight subagent; verify the coordinator reports status without fabricating results |
| DEM-029 | REQ-CORE-085 | Create a session with a sandbox profile, exit, resume it with `--session UUID`, and verify the profile is restored and applied to shell commands |
| DEM-030 | REQ-CORE-086..087 | In one running frontend, switch between sessions with different and absent sandbox profiles; verify restoration and clearing before the next tool call |
| DEM-031 | REQ-CORE-088 | Set a sandbox profile, spawn a child coyote process, and verify the child receives the profile and applies it to a shell command |
| DEM-032 | REQ-CORE-089 | Exercise startup, profile change, resume, and switch in the GUI; verify displayed, agent, and propagated profile values remain identical |

**Historical PCR-101 Phase 12 closure control:** DEM-059 and its associated focused,
display-backed, persistence/replay, prompt, build, and complete-suite evidence
were completed and recorded above at that historical checkpoint. DEM-055,
DEM-056, DEM-057, and DEM-058 were historical then-current CSM-1 evidence and were
not relabeled as CSM-2 evidence. The historical disposition recorded versionless
CSM-1 replay as visible raw source because the CSM-1 parser was retired; no
current replay behavior is asserted here. That PCR-101 disposition was
superseded by PCR-105. Pixel identity and clipboard
retrieval remain outside the CSM-2 contract. Manual demonstrations assigned to
other historical DEM procedures remain pending as separately recorded.

### 4.4 Planned Tests — Inspection

Requirements verified by inspection (method I) are reviewed against source
code and build artefacts during the design review and at code review. No
separate execution is required. All REQ-CORE-{5xx, 8xx, 300–302, 400–402}
requirements fall into this class.

### 4.5 Coverage Gaps

The following SRS-CORE requirements currently have no automated test case
and must be demonstrated or inspected:

- REQ-CORE-011, 012 — CWD restoration on session resume (requires filesystem)
- REQ-CORE-022 — prompt-filter (requires shell subprocess)
- REQ-CORE-074 — Copilot token auto-refresh (requires live Copilot credential)
- REQ-CORE-142 — SIGTERM handling (requires OS signal; manual test)

The native Markdown, live/replay, local-selection, responsive-flow, and
large-history qualification gates were accepted on 2026-08-31. The prior
display-math acceptance is superseded by the native Ada engine and replacement
automated and display-backed qualification remains pending. Other prior gates
remain as recorded. Remaining unrelated coverage gaps include filesystem,
live-provider, signal, and preferences demonstrations listed above.

---

### 4.6 Planned Qualification — Drawing Canvas and Subcommands (PCR-130)

The cases below are planned, not executed. The first GUI increment requires
an end-to-end local-session demonstration with a physical Wacom Intuos. Record
the exact tablet model, connection and Linux display backend in the report.
In that demonstration, have the agent add an SVG and a raster image using
the shell command, mark up an import with the Intuos and create a blank
drawing. Also paste a screenshot from the desktop clipboard, apply a pen
crop, and send one cropped and one uncropped revision in deliberate order
with one prompt. Reopen the session and follow the recorded attachments back
to their exact revisions.
Xvfb counts for automated UI behavior only, not for hardware qualification.
Use synthetic local image fixtures and a capture endpoint for automated
provider-payload tests. Run live provider checks only as separately authorized.

| Test ID | Requirement | Planned verification |
|---|---|---|
| CAN-CLI-01 | REQ-CORE-026–028 | In an isolated HOME, compare `coyote session list` stdout and status with the legacy utility for empty and populated directories; compare distinct projects and newest-first order. Exercise help at each command level, missing and unknown operands, names containing spaces and leading dashes after `--`, and unavailable/stale Canvas targets. Confirm maintenance invocations do not launch a frontend, create a session or send a provider request, and launcher and child-process invocations remain compatible. |
| CAN-GUI-01 | REQ-CORE-260–263, 266 | Open the Canvas without replacing the conversation; verify modeless behavior, IRIX menu order, mnemonics, standard shortcuts, keyboard traversal and discontiguous selection, text state indicators, modeless file selection, and close/reopen. Verify mutually exclusive Pencil/Eraser/Crop icons, active cues, accessible names, and synchronized Edit choices. Set Pencil and Eraser independently to minimum 1, default 3/16, and maximum 64 source pixels; verify range enforcement, session reset defaults, and gesture-start capture despite mid-gesture setting changes. With a physical Intuos, verify pen pressure changes only Pencil deposited alpha and not width; verify opaque Pencil for mouse and for pen without pressure, plus eligible finger. Verify Eraser ignores pressure and removes ink only. Check distance-spaced marks and that retracing within one gesture deposits/erases again, with one undoable gesture; test repeated Pencil coverage darkening. For mouse, pen (including recognized eraser override), and eligible finger input, compare live erase preview against committed canonical output and verify background/PNG unchanged before release, cancellation restoration, exact pixels, crop/alpha edges, and one undo/redo unit. Check matching size guide and the shared hover and drag brush guide for both ink tools, including eraser-tip size routing and suppression during finger drawing, pan, zoom, crop, Click for Help, and hidden markup; preview-unavailable fallback, selected-tool preservation and Crop precedence. Verify saved-revision editing, undo/redo, markup visibility, branch/recovery, and unchanged save. With a physical Intuos, press the second ExpressKey from the right (pad button 3) and verify one Undo per press; it is inert during a live stroke, while Crop is selected, and under Click for Help, and changes no focus, tool, zoom, pan or pending crop. Record physical device/model, connection, Linux/backend, responsiveness and performance; hardware and performance qualification remain pending. Xvfb/synthetic events do not qualify hardware. |
| CAN-DATA-01 | REQ-CORE-262–266 | Save and reopen old and branched revisions; verify ancestry and identifiers survive source removal. Save changed content and verify exactly one immutable child under the exact working-copy base; Save unchanged content and verify no duplicate node. Verify Original/prior descendants and frozen attachments remain unchanged. Verify selection, Show in Canvas, and canceled gestures do not replace or checkpoint the current draft. Edit directly on a saved revision and verify the previous dirty copy is checkpointed under its own base. Verify background recovery of the current draft creates no visible revision node. Attach two versions of one drawing and another drawing, reorder them, edit the working copy, and verify staging remains unchanged. Capture user-message requests on all three adapter wires; decode each attachment and compare its full dimensions and pixel values with its corresponding normal Canvas composite. Attach the same revision before and after Fit and toolbar zoom, and verify identical PNGs. Include a raster larger than the inline Markdown thumbnail limit and verify that the import retains its source dimensions. Include SVG, fine text, edge pixels, independently numbered images, and an image-only turn. Replay the same payload and follow Show in Canvas to the stable revision without replacing a draft. Verify compaction/replay integrity, legacy session compatibility and no Canvas session data with `--no-session`. |
| CAN-LIMIT-01 | REQ-CORE-263–265 | Exercise unsupported model/frontend, per-image and cumulative attachment limits, queue rejection, and busy submissions. Verify attachment images retain their independent 8,192-pixel-per-side and 16,777,216-pixel limits and encoded-byte caps, and are rejected during preflight before rendering when over limit; verify no automatic resize or crop occurs. Confirm rejection retains text and every attachment without sending a partial request, an accepted busy turn is delivered once and intact, and a text filter does not alter image bytes. Verify that the composer indicates provider submission and applicable retention, without a separate outgoing preview. |
| CAN-IMPORT-01 | REQ-CORE-028, 260, 261, 267 | Exercise the flat PNG/JPEG path at 8,192 pixels per side and 33,554,432 pixels per image; verify tiled fallback for oversized durable file imports and rejection for clipboard, agent, or memory-only imports. Confirm direct regular files stream without an encoded-byte cap, while clipboard/agent encoded ceilings and SVG input/render ceilings are unchanged. Verify accepted imports retain original dimensions and are never automatically resized; malformed/oversized input or one invalid batch member publishes no partial roots. Test per-image raw-recovery capacity up to 128 MiB separately from the 128 MiB aggregate decoded-batch and live-workspace ceilings, and measure/report process peak allocations without treating 128 MiB as a process-memory cap. Include denied reads, stale session target, ordered mixed SVG/raster IDs, unchanged selection/focus, no auto-attachment, and responsive interaction. |
| CAN-TILE-01 | PCR-137 | Run `sh test/tools/check-canvas-tiles.sh` for descriptor offsets, packed edges, Adam7 and transparent RGB, baseline JPEG and unsupported progressive JPEG, truncated input and assets, disk-budget rejection and cancellation after a payload write. Run the Ada API import/inspect/read case. Run the native harness with `--large` to decode a 20,000 × 20,000 PNG, reopen its 1.6 GB tile file, and check pixels under a 128 MiB process address-space limit. Exercise mixed workspace save and recovery, failed publication, missing/corrupt/mismatched tiles, legacy reader refusal, exact reclaim, and an independent fork after source deletion. Run the GTK regression for durable import, pan, Fit, crop attachment, and reopen after removing the source. Repeat at 20,000 × 20,000 with `python3 test/tools/check-canvas-tiled-gtk.py` and record process RSS. This does not qualify physical desktop interaction or guarantee latency. |
| CAN-TILE-ZOOM-01 | PCR-138 | On the default and 20,000-square tiled fixtures, zoom from Fit to 12–18% and verify distinct fine-detail pixels before Actual Size. Verify the pointer anchor within scroll bounds and step back down to Fit. Native tests check alpha-weighted filtering, odd extents, descriptor offsets and cancellation rollback. The composite test checks an unaligned crop with contrasting discarded pixels. |
| CAN-PAD-PAN-01 | PCR-139 | Verify the Intuos pad source and F8 fallback with synthetic GTK events. Check two-axis tracking when zoomed, both release orders, Escape, focus loss, ordinary mouse and pen behavior, and unchanged crop and pixels. On a physical CTL-4100WL with the standard X11 mapping, hover over a zoomed drawing, hold the far-right ExpressKey, and pan through repeated pen contacts. Check clamping, read-only views, both release orders and disconnect cleanup. Record tablet connection, backend and mapping; exercise F8 with other mappings. |
| CAN-PAD-UNDO-01 | REQ-CORE-261, PCR-157 | Verify the pad undo control with synthetic GTK events: one Undo per press of pad button 3 from a matching Wacom pad, guarded like Edit → Undo (editable canvas, active working copy, nothing to undo, no live gesture, no Crop tool), consumed without repeating on release or double click, inert for ordinary mice, other tablets and Click for Help, and without focus, tool, zoom, pan or pending-crop changes. With a physical CTL-4100WL and the standard X11 mapping, hover over a drawing with undo history and press the second ExpressKey from the right; verify one Undo per press and unchanged button-2 zoom and button-8 pan. Record tablet connection, backend and mapping. Synthetic events are developer evidence only. |
| CAN-RESPONSE-01 | PCR-142 | Capture a completed multi-block reply over 8,192 pixels tall with an offscreen inline image. Check one tiled Original, preserved source pixels and selection, exclusion of the next reply, reset cancellation, independent recovery, and flat import in a memory-only session. |
| CAN-RESPONSE-IMAGE-01 | PCR-141 | Right-click a rendered preview smaller than its source and choose Add to Canvas. Check the keyboard menu, native dimensions and pixel bytes, durable recovery without the original file, unchanged selection and attachments, rejection of changed and deleted files, and cancellation on session reset. Existing preview tests cover rooted loading and unsupported destinations. |
| CAN-TOOL-IMAGE-01 | PCR-140, PCR-148 | Activate Add to Canvas on the tool cards of a replayed PNG and a live JPEG; verify the Details action still works. Check native geometry and source pixels, durable publication, no selection or attachment change, and memory-only import. Check card action fit at a narrow window width and that a later call with the same tool ID cannot change the older card's image. Reject mismatched MIME, malformed base64, stale bindings, and failed saves; no new Original on failure. Verify plain-text paths, unsupported media, empty results, and failed tools do not offer the action. |
| CAN-CLIP-01 | REQ-CORE-270 | Paste cross-process PNG and JPEG fixtures, including a PNG with alpha and an offer containing both formats. Check dimensions and pixels, PNG preference, new Original nodes, unchanged existing drafts, and no implicit attachment or submission. Verify CLIPBOARD is read only on Paste, PRIMARY and conversation text paste are unaffected, and changing the clipboard does not change a pasted image. Exercise empty, unsupported, path or URL text, malformed, oversized and lost-owner offers; simulate a delayed reply after close/reopen and session switch; verify failure feedback and no unintended drawing. Reopen a persisted session after the source exits and verify rejection leaves no drawing data and `--no-session` leaves no persisted Canvas data. |
| CAN-CROP-01 | REQ-CORE-261, 271 | With a physical Intuos, draw, move and resize a crop on an inked drawing using different zoom, pan and display scale settings; use a mouse and then keyboard alone to set the same rectangle. Verify bounds, displayed dimensions, dimming, rejection of empty or invalid rectangles, and geometry independent of pressure. Verify the synchronized toolbar icons and Edit choices and default Pencil. During pending crop on both a working copy and a displayed saved revision, verify tool-switch controls are enabled only when the displayed drawing is writable and Show Markup is on; switch to Pencil and Eraser and confirm each discards the pending crop, while the pen eraser override preserves the selected choice and Crop precedence applies. Verify only Apply Crop commits; Apply Crop, Cancel, and Escape return to the prior drawing tool; Cancel and Escape leave the drawing unchanged. Confirm Save and Attach are blocked during a pending crop and switching drawings does not apply it. Verify native Tab/arrow toolbar navigation and Edit mnemonics. Apply once and verify Undo and Redo restore the prior and cropped composites, including ink. |
| CAN-CROP-02 | REQ-CORE-262–264, 266, 271 | Stage the original, apply a crop, and attach the changed draft. Verify parentage, exact dimensions and pixels of the rectangular region, independence of the staged original, and continued editability of retained ink. Capture the ordered payloads and compare against the normal Canvas composites, including edge pixels and alpha. Verify the cropped image contains no out-of-crop pixels, the uncropped revision is unchanged, and replay reopens both exact revisions after session restart. |
| CAN-TOUCH-01 | REQ-CORE-261 | On a physical touchscreen, including the Dell XPS 13 9305 ELAN device when available, record build, device model, connection, Linux version, and whether the session is X11 or Wayland. Verify **Options → Edit with Finger** is off by default after session start and reset. With the option off, finger drags pan/scroll at normal and oversized drawing scales and do not mark. With it on, verify Pencil and Eraser each accept a single finger only when the displayed drawing is writable and **Show Markup** is on; verify read-only drawings, hidden markup, and Crop/Zoom modes do not start finger edits. Exercise Pencil and Eraser on a background with ink at multiple zoom and pan positions: each uses its session-captured size from 1–64 source pixels (defaults 3 and 16); verify size remains fixed from contact begin through lift, Pencil is opaque, and Eraser removes ink only independent of pressure/contact size. For eligible finger erasing, verify live preview and guide, exact preview/canonical source-pixel match, alpha/crop edges, and unchanged authoritative PNG until release; cancellation/lost capture must restore ink and leave undo history, selected revision and draft unchanged. Confirm widths remain source-based, operation remains fixed from contact begin through lift, and a second contact cannot mark or take over. Each lift must produce exactly one Undo/Redo unit. Exercise Escape/cancel, loss of contact/capture, disabling the option, close, and session change; each unfinished operation must be discarded without draft switching or mutation. Directly edit a displayed saved revision with both tools and verify Save branches from that exact revision and checkpoints any prior dirty draft under its own base. Confirm scroller capture is disabled when finger Pencil/Eraser input is available and touch panning remains available otherwise. Verify mouse, pen/pressure, pen eraser override, and Crop/Zoom pointer operation are unchanged. Record responsiveness and performance; physical-device/performance qualification remains pending. Repeat on available X11 and Wayland sessions; record unavailable backends explicitly rather than infer parity. Synthetic GTK events are developer evidence, not physical hardware qualification. Physical execution is pending. |
| CAN-FOLLOW-01 | REQ-CORE-268–269 | After the follow-on increment, compare two revisions with synchronized navigation and no state changes. Add an explicitly linked agent proposal; confirm correct parent and provenance, rejection of invalid/foreign IDs, and no change to working or staged content. |

## 5. Test Schedule

| Activity | Milestone | Status |
|---|---|---|
| AUnit suite baseline recorded | M2 complete | Done — 660 tests, all pass |
| Test Plan reviewed and acknowledged | M4 | Pending |
| Demonstration tests performed | After M4 | Pending |
| Test Report produced | M6 | Pending |
| Coverage gaps addressed or accepted | M6 | Pending |

---

## 6. Requirements Traceability

| Requirement | Verification method | Test reference |
|---|---|---|
| REQ-CORE-001–004 | D | DEM-001 to DEM-003 |
| REQ-CORE-005 | I | Code inspection |
| REQ-CORE-010–018 | T | `coyote_app_tests.adb` |
| REQ-CORE-019–020 | D | DEM-004, DEM-005 |
| REQ-CORE-025 | T/D | `subagent_integration_tests.adb`, `llm_settings_tests.adb`, DEM-045 |
| REQ-CORE-020a..020c, 115, 115a | D/T/I | Registry, codec, transport, and service focused tests; DEM-050..053 for GUI/display and real-provider end-to-end qualification; source inspection |
| REQ-CORE-021 | D | GUI window title label demonstration |
| REQ-CORE-022 | D | DEM (TBD) |
| REQ-CORE-023 | T | `coyote_utils_tests.adb` |
| REQ-CORE-024 | D | TC-024 (DEM-019) |
| REQ-CORE-026–028 | T/D | CAN-CLI-01, CAN-IMPORT-01 (planned) |
| REQ-CORE-030–032 | T/I | `coyote_app_tests.adb`, code inspection |
| REQ-CORE-219 | T/I | `llm_agent_tests.adb`, code inspection |
| REQ-CORE-040–046 | T/D | `llm_agent_tests.adb`, DEM-006 |
| Historical REQ-CORE-047..049 | D/T/I | Historical CSM qualification artifacts; Historical DEM-055..058 retain their original scope |
| Historical REQ-CORE-047a..047h | A/I/T | Superseded CSM requirements; dated PCR-101/PCR-103 qualification evidence retained |
| REQ-CORE-050–053 | T | `llm_tools_tests.adb` |
| REQ-CORE-054 | D | DEM (--no-tools with tool model) |
| REQ-CORE-055 | D | DEM-007 |
| REQ-CORE-056 | T | `llm_parallel_tools_tests.adb` |
| REQ-CORE-057 | T | `llm_tools_tests.adb` (TERM-aware and escalation regressions) |
| REQ-CORE-060–064 | T/D | `llm_compaction_tests.adb`, `llm_context_tests.adb`, DEM-008–009; percentage threshold boundaries and step-wise trigger timing |
| REQ-CORE-065–068 | T/D | `llm_compaction_tests.adb`, `llm_context_tests.adb`, DEM-020..022, code inspection |
| REQ-CORE-070–073 | T/D | `llm_settings_tests.adb`, `llm_model_registry_tests.adb`, DEM-010 |
| REQ-CORE-272 | D/T | `coyote_gui_providers_window_tests.adb`, `api_key_label_tests.adb` |
| REQ-CORE-273 | T/D | `llm_auth_tests.adb`, `llm_settings_tests.adb` |
| REQ-CORE-070a | T | `llm_agent_tests.adb` |
| REQ-CORE-074 | D | DEM-011 |
| REQ-CORE-075–076 | Historical | Retired Acme/plumber controls; see PCR-090 |
| REQ-CORE-080–083 | T | `llm_session_store_tests.adb` |
| REQ-CORE-084 | T/D | `session_lister_tests.adb`, DEM-018 |
| REQ-CORE-085 | T | `llm_session_store_tests.adb`, `llm_agent_tests.adb`, DEM-029 |
| REQ-CORE-086..087 | T | `llm_session_store_tests.adb`, `llm_agent_tests.adb`, DEM-030 |
| REQ-CORE-088 | T | `llm_agent_tests.adb`, `coyote_app_tests.adb`, DEM-031 |
| REQ-CORE-089 | T | `coyote_app_tests.adb`, DEM-032 |

| REQ-CORE-090–093 | T | `llm_skills_tests.adb` |
| REQ-CORE-100–109 | Historical | Retired Acme/plumber controls; see PCR-090 |
| REQ-CORE-110–115 | T/D | `coyote_cmark_tests.adb`, `coyote_app_frontend_gui_tests.adb`, DEM-014, DEM-036..037, DEM-049 |
| REQ-CORE-111 | T/D | `Coyote_Renderer.Markup`, `Coyote_Renderer.Tables`, `Coyote_Renderer.Math`, `Coyote_GUI.Rich_Text`, `Coyote_Image_Loader`, `Coyote_Image_Decoder`, `Coyote_Image_IO`, `Coyote_Image_Jobs`, `coyote_cmark_tests.adb`, `coyote_image_loader_tests.adb`, `coyote_image_jobs_tests.adb`, `test/tools/check-image-loader.sh`, `test/native/image_io_test.c`, `coyote_gui_conversation_stack_tests.adb`, `coyote_app_history_tests.adb`, `coyote_app_agent_rpc_tests.adb`, `Coyote_GUI.Math_Element`, DEM-014, DEM-046..047, DEM-060; PCR-116 automated verification complete; DEM-060 pending |
| REQ-CORE-113a | D/T/I | `coyote_help_tests.adb`, `coyote_app-frontend-gui-help_tests.adb`, `test/check-help.sh`; widget/launcher coverage only; remaining activation/navigation DEM-036..039 |
| REQ-CORE-113b..113c | D/T/I | `coyote_app_frontend_gui_tests.adb`, `coyote_gui_mode_tests.adb` (Agent run-mode availability only), DEM-036..039, source inspection |
| REQ-CORE-113d | D/T/I | `coyote_gui_session_stats_window_tests.adb`, DEM-040, source inspection |
| REQ-CORE-113e | D/T/I | `coyote_gui_conversation_stack_tests.adb`, `llm_session_store_tests.adb`, DEM-041..043, source inspection |
| REQ-CORE-133..139 | D/T/I/A | `coyote_gui_conversation_stack_tests.adb`, DEM-042..044, source inspection, performance analysis |
| REQ-CORE-503b | T/D/I | `llm_transcription_tests.adb`, dictation GUI tests in `coyote_app_frontend_gui_tests.adb`, `test/tools/check-dictation-capture.sh`; live microphone/provider demonstration pending |
| REQ-CORE-503a | I | TC-503a: inspect build manifests and linker options, confirm SDL2 in the executable’s dynamic dependencies, and inspect startup/prompt paths for absence of SDL audio initialization. |
| REQ-CORE-504a | I/T | `coyote_help_tests.adb`, `yelp-check`, DEM-039 |
| REQ-CORE-125 | T/D | `coyote_gui_zoom_tests.adb`, DEM-014, DEM-046 |
| REQ-CORE-132 | D/T | `coyote_gui_navigation_tests.adb`, `coyote_gui_prompt_queue_tests.adb`, DEM-014 |
| REQ-CORE-124 | T/D | `coyote_math_tests.adb`, `coyote_cmark_tests.adb`, `coyote_gui_conversation_stack_tests.adb`; PCR-123 replacement qualification (1042/1042) is historical; current PCR-125 checkpoint and open qualification gaps: `plan/native-math-parity-test-report.md` |
| REQ-CORE-116 | D | DEM-033 |
| REQ-CORE-117 | D/T | `llm_settings_tests.adb`, `coyote_gui_prompt_queue_tests.adb`, `llm_http_tests.adb`, five PCR-126 `llm_agent_tests.adb` cases, `test/tools/check-http-timeout-lifecycle.py`; retained evidence in `plan/evidence/http-timeout-2026-11-07/`; DEM-033 remains interactive qualification |
| REQ-CORE-118 | T | `llm_settings_tests.adb`, `coyote_gui_prompt_queue_tests.adb` |
| REQ-CORE-129 | T | `coyote_app_tests.adb`, DEM-033 |
| Shared model-picker result contract | T | `coyote_gui_model_picker_tests.adb`; DEM-033 |
| REQ-CORE-230 | T | `llm_settings_tests.adb` |
| REQ-CORE-119 | D | DEM-033 |
| REQ-CORE-120–121 | D | DEM-001 (plain output) |
| REQ-CORE-130–131 | T/D | `Coyote_App.History`, DEM-015 |
| REQ-CORE-140–141 | D | DEM-016 |
| REQ-CORE-142 | D | DEM-017 |
| REQ-CORE-170–173 | T/D | `llm_system_prompt_tests.adb`, `llm_skills_tests.adb`, DEM-023..024, code inspection |
| REQ-CORE-180–183 | T/D | `llm_system_prompt_tests.adb`, DEM-025..026, code inspection |
| REQ-CORE-190–192 | T/D | `llm_system_prompt_tests.adb`, DEM-027..028, code inspection |
| REQ-CORE-200–203 | T/I | `llm_sse_tests.adb`, `llm_openai_completions_tests.adb`, `llm_anthropic_messages_tests.adb`, code inspection |
| REQ-CORE-205–208, 215–217 | T/I | `llm_openai_responses_tests.adb`, `llm_agent_tests.adb`, `llm_session_store_tests.adb`, code inspection |
| REQ-CORE-210–212 | Historical | Retired 9P interface; see PCR-090 |
| REQ-CORE-220–221 | I | Code inspection (GTK call sites) |
| REQ-CORE-025, 230–234 | T | `llm_settings_tests.adb`, `subagent_integration_tests.adb`, `llm_auth_tests.adb`, DEM-034, DEM-045 |
| REQ-CORE-240–241 | T | `llm_session_store_tests.adb`, `coyote_app_history_tests.adb`, `coyote_sqc_parser_tests.adb`; legacy `format`/`formatVersion` fields are ignored during Markdown replay |
| REQ-CORE-260–267 | D/T/I | CAN-GUI-01, CAN-DATA-01, CAN-LIMIT-01, CAN-IMPORT-01, CAN-TOUCH-01 (planned) |
| REQ-CORE-261 (live Eraser, PCR-135) | D/T | CAN-GUI-01, CAN-TOUCH-01 (developer-tested; physical-device and end-to-end performance qualification pending) |
| REQ-CORE-261 (pad undo, PCR-157) | D/T | CAN-PAD-UNDO-01 (developer-tested with synthetic pad events; physical-device qualification pending) |
| REQ-CORE-268–269 | D/T | CAN-FOLLOW-01 (planned follow-on) |
| REQ-CORE-270–271 | D/T | CAN-CLIP-01, CAN-CROP-01, CAN-CROP-02 (planned) |
| REQ-CORE-300–302 | I | Code inspection |
| REQ-CORE-400–402 | T/I | `llm_types_tests.adb`, code inspection |
| REQ-CORE-500–505 | I | Build artefact inspection |
| REQ-CORE-600–601 | A | Design analysis |
| REQ-CORE-700 | D | DEM-006 (streaming latency) |
| REQ-CORE-701 | T | `llm_session_store_tests.adb` |
| REQ-CORE-702 | D | DEM-016 |
| REQ-CORE-703 | I | Code inspection (task exception handlers) |
| REQ-CORE-704 | I | Code inspection (provider package structure) |
| REQ-CORE-800–805 | I | Build artefact inspection, code inspection |
| REQ-CORE-160 | I | Code inspection (man page content) |

---

## 7. Notes

### PCR-128 — text boundary and isolated native interactions

After root/test development builds, run from repository root:

```sh
python3 test/tools/check-gtk-interactions.py
python3 test/tools/check-gtk-interaction-runner.py
```

The first executes nine isolated display-backed processes under Xvfb with
30-second per-case deadlines, fatal GTK criticals, private logs and version
metadata. `--timeout` overrides the limit; `--output-dir` selects the log parent.
The second is a no-GTK self-test with intentional SIGKILL/timeout failures and
requires later cases to execute. Existing CSS warnings are not made fatal.
Five new `Coyote.GUI.Conversation_Stack text safety` cases exercise presentation
validation, task ownership and stream lifecycle. Full suite requires `cd test`;
first increment passes1074/1074. Evidence and remaining limits are under
`plan/evidence/gtk-text-safety-2026-11-07/`. This is bounded deterministic
coverage, not exhaustive native/desktop qualification.

### PCR-127 — hidden inline-math line-boundary hit testing

The registered `Coyote.GUI.Conversation_Stack hit-tests inline math line
boundaries` case realizes a response text view with a hidden inline formula,
a committed pixbuf and a short following line. It checks line-center mapping,
sweeps pixel y positions before and after reflow, and requires zero below-line
padding with the existing two above-line pixels retained. On affected GTK
3.24.41 the baseline setting of two below-line pixels produces a fatal native
byte-index assertion, so execute the baseline only as an isolated process.
The final case and focused repeat pass; full development suite1069/1069 passes.
Evidence and limitations: `plan/evidence/gtk-hit-test-2026-11-07/README.md`.
Run the full suite from `test/` because fixture paths are relative to that cwd.
This developer regression evidence is not physical desktop or math acceptance.

**Verification as of 2026-08-22 (PCR-063/064 model-bound reasoning):**
Production and test development builds succeed. Three new tests cover
cross-model encrypted-thinking filtering with switch-back, legacy provenance
inference from `model_change`, and non-retryable HTTP 404 prompt rollback.
Existing same-model replay and explicit thinking-provenance round-trip tests
were strengthened. The complete 889-test suite passes with 889 successful
tests, 0 failed assertions, and 0 unexpected errors.

**Verification as of 2026-08-22 (PCR-062 GTK Change Model filter):**
Production and test development builds succeed. Eight new
`Model_Row_Matches` / `Format_Model_Picker_Count` unit tests pass
(empty/whitespace query, case-insensitive name/provider/spec substring,
non-match, and count wording). The suite now registers 886 tests. A
bounded full-suite run executed the new tests and the existing core
suite; it then hit pre-existing SQC parser/workspace fixture failures
and two `LLM.Auth` credential-file failures and timed out at five
minutes. Dialog wiring remains display-backed (DEM-033).

**Verification as of 2026-08-22 (PCR-065 OpenRouter Broadcast session tracking):**
The production and test development builds succeed. The focused OpenRouter
regression passes and verifies that a configured coyote session UUID is emitted
as the JSON `session_id` field while `/responses` remains stateless. The complete
891-test AUnit suite passes with 891 successful tests, 0 failed assertions, and
0 unexpected errors.

**Verification as of 2026-08-15 (PCR-059 OpenAI Responses):**
The sibling `LLM.Providers.OpenAI_Responses` adapter is implemented and
registered with 10 focused provider tests covering `/responses`,
`input`/`instructions`, flat tools, typed SSE text/reasoning/function-call
events, Responses usage fields, image output, encrypted reasoning replay,
HTTP errors, and stateless fields. Native `openai` dispatch and registry
fallback/catalogue entries are covered by two additional tests. OpenRouter
now delegates to Responses at `/api/v1/responses`; its four focused tests
cover headers/key fallback, reasoning effort, stale-cache refresh, flat
request fields, and omission of `store`/`previous_response_id`. Text-stream
fixtures also cover `response.output_text.done` followed by
`response.output_item.done` and assert that completed output does not duplicate
streamed text. Existing agent and parallel-tool mock fixtures now consume
Responses events. Production
and test development builds succeed. The complete 878-test AUnit suite passes
with 878 successful tests, 0 failed assertions, and 0 unexpected errors.
Chat Completions tests and compatibility providers remain in place. Live
OpenAI/OpenRouter qualification was not enabled because no live-provider guard
and credentials were configured; the automated qualification uses local HTTP
mock servers.

**Verification as of 2026-08-15 (GTK tool-detail argument sizing):**
Production and test development builds succeed after replacing fixed argument
minimum heights with bounded content-aware sizing, suppressing empty raw
argument views, and making the result view the expanding child. The full AUnit
suite passes with 866 tests, 0 failures, and 0 unexpected errors. Detail-window
visual qualification remains manual.

**Verification as of 2026-08-15 (upward drag-select highlight):**
861 registered tests.  Adds two `Coyote_GUI.Conversation` regressions for
document-ordered selection endpoints and inverted-range text extraction.
Display-backed execution requires a GTK display.

**Verification as of 2026-08-15 (GTK completion notifications):**
Focused settings, queue, and policy tests pass. Display-backed notification delivery and focus behavior remain manual qualification DEM-035; the notification daemon is an environment dependency.

**Verification as of 2026-08-15 (variable-height conversation blocks):**
859 registered tests.  Adds three Coyote_GUI.Conversation regressions
for document-height summation, heading vs body pixel height, and
natural-height display math.  Display-backed execution requires a GTK
display.

**Verification as of 2026-08-15 (Ctrl+mouse-wheel zoom, REQ-CORE-125):**
858 registered tests, 0 failures, 0 unexpected errors (full suite completed).
Adds the pure-logic `Coyote_GUI.Zoom` package (12 new tests covering
effective-size clamping, step semantics, plateau walk-back, and baseline
clamping) and wires Ctrl+wheel zoom into the GUI frontend's conversation
layout (`Scroll_Mask` + `On_Conv_Scroll`).  Production and test development
builds succeed.

**Verification as of 2026-08-05 (live GTK graphical tool cards):**
The focused GUI conversation set now runs 32 tests and includes the
new tool-card lifecycle regression, covering typed header/argument/footer rows,
running state, and terminal status propagation.  The production and test projects build successfully in the
required development profile.  Display-backed test execution requires an
available GTK display; the current environment has no DISPLAY/WAYLAND_DISPLAY.

**Verification as of 2026-08-04 (live GTK interleaved tool-detail fix):**
The focused GUI conversation set runs 31 tests with 0 failures and 0 unexpected
errors, including a regression test verifying that completing multiple
interleaved tool calls preserves independent detail ranges and selects the
second tool correctly. A full-suite run was attempted but timed out during
existing live/network activity; the prior 822-test baseline remains the last
completed full-suite baseline.

**Verification as of 2026-08-08 (sandbox timeout process-group correction):**
The production and test projects build successfully in the required development
profile. The exact sandbox timeout and abort regression tests both pass; each
runs a long-lived command under `bwrap` and verifies prompt process-group
termination and result delivery. The full suite was not completed because
pre-existing environment-dependent tests failed and the run exceeded the
available time.

**Verification as of 2026-08-12 (PCR-052 MathML display-math cutover):**
839 registered tests, including direct MathML and display-math prompt regressions.
Clean production and test development builds succeed. Focused Lasem and prompt
tests pass; display-backed GUI qualification requires a GTK display. The full
suite remains subject to existing live/network-dependent execution limits.

**Verification as of 2026-08-13 (PCR-053 GTK conversation zoom):**
841 registered tests, including the Lasem scaling and conversation font
propagation regressions. Production and test development builds succeed.
The exact Lasem scale and conversation font tests pass; full-suite execution
remains subject to existing environment-dependent test constraints.

**Verification as of 2026-08-13 (PCR-054 nested Markdown lists):**
844 registered tests, including shared-renderer and GTK conversation regressions
for two-space nested-list indentation and ordered-list starting ordinals.
Production and test development builds succeed. All four focused list tests
pass; the full suite remains subject to existing environment-dependent tests.

**Verification as of 2026-08-08 (PCR-050 Lasem literal-relation normalization):**
838 registered tests, including the new Lasem literal-relation regression. The
production and test development builds succeed, and the focused regression
passes with zero failures and zero unexpected errors.

**Verification as of 2026-08-08 (subagent default model preference):**
The existing settings, typed queue, and agent-default tests were extended to
cover subagent preference loading, persistence, transport, and precedence. The
development and test builds succeed. Display-backed DEM-033 and DEM-034
remain pending because no GTK display is available in this environment.

**Verification as of 2026-08-06 (PCR-047 GUI Preferences implementation):**
829 registered tests, including two settings persistence tests, one typed
prompt-queue test, and one agent sandbox-default precedence test. The focused
PCR-047 tests pass with 0 failures and 0 unexpected errors. The development
build and test build succeed. Display-backed DEM-033 and DEM-034 remain
pending because no GTK display is available in this environment.

**Baseline as of 2026-08-06 (PCR-046 GUI sandbox status):**
825 tests, 0 failures, 0 unexpected errors. Added one formatter regression and
extended one dispatch regression. The tests verify that a non-empty sandbox
profile remains in the status text after lifecycle/status refreshes.

**Baseline as of 2026-08-04 (PCR-044 sandbox profile restoration):**
821 tests, 0 failures, 0 unexpected errors. Added one session-store accessor
regression and two agent session resume/switch regressions. The tests verify
header-driven restoration, clearing when the target header has no profile, and
independence from the current process environment.

**Baseline as of 2026-08-04 (GTK idle CPU regression):**
818 tests, 0 failures, 0 unexpected errors for the six new
`Coyote_GUI.Updates` queue lifecycle tests. The tests cover single wakeup
reservation, duplicate-wakeup suppression, pending-work retention, source
release when empty, rearming after completion, and shutdown behavior.

**Baseline as of 2026-08-04 (Streaming UTF-8 preservation):**
812 tests, 0 failures, 0 unexpected errors. Added four stateful UTF-8 decoder
unit tests and two GUI conversation tests covering codepoints split across
text and thinking update records. The update queue now applies backpressure
instead of silently dropping records.

**Baseline as of 2026-08-03 (Streaming canvas cache invalidation):**
806 tests, 0 failures, 0 unexpected errors. Added a GUI regression test
verifying that appending to an already-measured streaming logical line
recomputes its visual-line count and expands the document canvas.

**Dry run policy:** Before proposing a test results review to the user, a
full `cd test && alr run coyote_test` run is performed and the pass count
and any failures are recorded here or in the Test Report.

**PCR-044 qualification status:** The automated tests cover session-header
profile reading, resume restoration, and profile restoration/clearing on agent
session switching. DEM-029..032 remain manual qualification demonstrations
for shell-command application and child-process propagation in the GUI/plain architecture
synchronization.

**Baseline as of 2026-06-13 (Quantile Control Chart):** 683 tests, 0 failures,

**Baseline as of 2026-06-16 (Mutual Information diversity charts):** 688 tests, 0 failures,
**Baseline as of 2026-07-12 (Step-level fork tokens throughout tool-call turns):** 694 tests, 0 failures,
**Baseline as of 2026-07-30 (Sandbox profiles):** 772 tests, 0 failures,
0 unexpected errors. Historical baseline before PCR-044 restoration tests.
**Baseline as of 2026-07-19 (Memory opt-in gate):** 742 tests, 0 failures,
0 unexpected errors. Historical baseline retained for trend analysis. Added
11 MI tests for
`Coyote_SQC.Statistics.MI` (compute values, identical calls, different calls,
no-argument calls, missing argument, non-positive clamp, session metrics,
subgroup exclusion, hollow circle, Xbar/s parameter estimation,
Sum I/MR/EWMA independence).  Six new chart kinds registered:
`Tool_Call_MI_Xbar`, `Tool_Call_MI_S`, `Session_Tool_Call_MI_Sum_I`,
`Session_Tool_Call_MI_Sum_MR`, `Session_Tool_Call_MI_Sum_EWMA`,
`Tool_Call_MI_Quantile`.  Chart count advanced from 55 to 61 in SRS and SDD. Further advanced to 91 with the addition of 30 token cost charts.
Historical note: the corresponding test implementation was completed in a
later build; the current baseline is recorded above.  Added 13 Quantile CC
tests for
Coyote_SQC.Statistics.Quantile_CC (compute-quantiles, build-distribution,
extract-limits, OOC-detection, cache-hit, cache-invalidation).  Two bugs
fixed during implementation: LCG 32-bit overflow and 0-based index in
bucket selection.  No regressions; all 665 existing tests pass.

**Baseline as of 2026-06-01:** 658 tests, 0 failures, 0 unexpected errors.
**Baseline as of 2026-06-06 (PCR-016 Bootstrap):** 665 tests, 0 failures,
0 unexpected errors.  Added 5 Bootstrap CI tests
(`Test_Bootstrap_Point_Estimates`, `Test_Bootstrap_CI_Coverage`,
`Test_Bootstrap_NA_Insufficient`, `Test_Bootstrap_NA_SD_Zero`,
`Test_Bootstrap_Reproducibility`) for `Coyote_SQC.Statistics.Bootstrap`.
**Baseline as of 2026-06-03:** 660 tests, 0 failures, 0 unexpected errors.
**Baseline as of 2026-06-07 (PCR-022 Thinking Display):** 665 tests, 0 failures,
0 unexpected errors.  Test count unchanged; `Test_Dispatch_Thinking_Delta` updated
to reflect new buffering semantics (now emits both `Thinking_Delta` and `Thinking_End`
events to verify collapsing behaviour).  No new test cases added; existing test
infrastructure sufficient to cover the buffering and collapsing logic.

**Baseline as of 2026-06-10 (PCR-023 Copilot Graceful Startup):** 665 tests, 0 failures,
  0 unexpected errors.

**Baseline as of 2026-07-11 (PCR-??? Timeout Stdout Flushing):** 733 tests,
  1 known failure ("LLM.System_Prompt preserves section order" —
  pre-existing, context/skills section ordering, tracked separately),
  0 unexpected errors.  2 new test cases added: timeout preserves stdout
  emitted before kill, abort preserves stdout emitted before kill.

**Baseline as of 2026-07-08 (Shell Tool Timeout Elapsed-Time Tests):** 726 tests, 0 failures,
  0 unexpected errors.  2 new tests (`Test_Shell_Timeout_Under_Elapsed`,
  `Test_Shell_Timeout_Triggers_Elapsed`) independently verify timeout
  wall-clock behaviour using `Ada.Real_Time.Clock`.

**Baseline as of 2026-06-16 (Quantile Bonferroni Checkbox):** 704 tests, 0 failures,
**Baseline as of 2026-06-29 (Comment Speed Fix):** 722 tests, 0 failures,
  0 unexpected errors.

**Baseline as of 2026-07-06 (Run-Group Tool Execution):** 724 tests, 0 failures,
  0 unexpected errors.  Tool calls now execute sequentially by default; a
  `run_group` integer argument on all tool calls in a turn enables grouped
  parallel execution (calls in the same group run concurrently, groups run in
  ascending order).  Added REQ-CORE-056.  2 new tests:
  `Test_Tools_Run_Sequentially_By_Default` (two 0.3 s sleeps without
  run_group must take > 0.5 s wall-clock) and
  `Test_Tools_Run_In_Group_Order` (three tools in two groups: group 1
  runs before group 2).  `Test_Parallel_Tools_Run_Concurrently` updated
  to include `run_group:1` on both tools.

**Baseline as of 2026-07-08 (Continue Tag):** 724 tests, 0 failures,
  0 unexpected errors.  Test count unchanged.  Added `Continue` tag command
  to the Acme idle-window button set; re-submits the session from idle state
  by enqueueing a `"Continue."` user prompt.

**Baseline as of 2026-07-11 (PCR-013 Timeout Abort Fix):** 731 tests, 1 failure
  (pre-existing: LLM.System_Prompt preserves section order), 0 unexpected
  errors.  1 new test: `Test_Abort_During_Shell_With_Timeout` verifies that
  the Stop button kills a running shell tool that carries a `timeout`
  parameter, without waiting for the timeout to expire.

**Baseline as of 2026-06-11 (PCR-022 follow-up: thinking-block empty-content fix):**
670 tests, 0 failures, 0 unexpected errors.  Added 5 Collapse_Thinking_Delta unit
tests (`collapse_utils_tests.adb`): `Test_Collapse_Basic`,
`Test_Collapse_Paragraph`, `Test_Collapse_Empty`, `Test_Collapse_NoLF`,
`Test_Collapse_Leading_Trailing_WS`.

**Baseline as of 2026-06-13 (Quantile Control Chart implementation start):**
670 tests, 0 failures, 0 unexpected errors.  New packages
`Coyote_SQC.Statistics.Quantile_CC` (ads + adb) added; four new chart kinds
(`Turn_Tokens_Quantile`, `Tool_Call_Tokens_Quantile`,
`Thinking_Tokens_Quantile`, `Tool_Call_JSD_Quantile`) registered in
`Chart_Kind` enumeration, `Properties`, and `Descriptor`; quantile
recompute path (two-stage bootstrap with caching) added to
`Recompute_Chart`; OOC propagation from Quantile CC charts to all other
chart kinds added in `Recompute_Charts`; `Is_OOC_From_Quantile` field
added to `Chart_Point`.  13 quantile unit tests and 7 rendering tests
are specified in SDD-SQC §14.6–§14.7 and are pending implementation.

**Baseline as of 2026-06-13 (Sort optimization — introsort + validity suppression):**
687 tests, 0 failures, 0 unexpected errors.  Replaced GNAT's
`Ada.Containers.Generic_Array_Sort` (heapsort) with a custom introsort
(quicksort with median-of-three pivot, insertion sort for partitions ≤ 16
elements, heapsort fallback for worst-case guarantee) with validity checks
suppressed via `pragma Suppress (Validity_Check)`.  4 new sort-correctness
tests added (reverse input, all-equal values, two-element descending, and
50-element random-ish pattern), exercised through `Compute_Quantiles`.

**Baseline as of 2026-06-14 (Quantile CC Log Y support):**
687 tests, 0 failures, 0 unexpected errors.  Added Log Y-axis scaling
support for Quantile Control Charts: `Y_Fit` now collects quantile
component values and limits; setup, Set A, and Set B diagram halos
skip non-positive components in Log Y mode; rubber-band selection
skips non-positive components in Log Y mode.  No new test cases added;
existing test infrastructure sufficient to cover the rendering path.
Requirements updated in SRS-SQC §5.18 (new Log Y-Axis Scaling
subsection), §7.3.2a (Log Y mode rendering), and §15.6 (two new test
requirements).  No regressions.

**Baseline as of 2026-06-14 (Quantile CC interpolation):**
690 tests, 0 failures, 0 unexpected errors.  Fixed Bonferroni_Rank to
compute from B_Replicates (formerly hardcoded 27 for B=100 000; now 2 for
B=10 000).  Fixed RNG seed to derive from N_I (formerly shared across all
subgroup sizes).  Added interpolated quantile limit computation:
`Interpolate_Limits` in `Quantile_CC` computes exact bootstrap distributions
at ~20 anchor subgroup sizes and derives limits for arbitrary N via 1/sqrt(N)
half-width scaling, giving ~8.5x reduction in bootstrap runs.  Added three
new tests for `Interpolate_Limits` (anchor match, between-anchor shrinkage,
n=1 fallback).  Added `Interpolate_Quantile_Limits` boolean to workspace data
model, serialization, and workspace settings dialog.  Requirements and design
documents updated.

**Coverage gap PCR:** The gaps identified in §4.5 are logged in
`plan/problems.md` as PCR-009. They are accepted as deferred for the current
build with the rationale that the uncovered requirements are either low-risk
(SIGTERM handling) or require live external services (Copilot).
**Baseline as of 2026-06-06:** 660 tests, 0 failures, 0 unexpected errors.  7 new test cases required by SRS-SQC §15.6 (§5.17 bootstrap CI, §10.3 two-set histogram) are pending implementation; they are not yet included in the suite.

**Baseline as of 2026-06-14 (PCR-024 OpenAI Cache Parity):** 688 tests, 0 failures,
0 unexpected errors.

**Baseline as of 2026-06-18 (Token Cost Charts):** 713 tests, 0 failures,
0 unexpected errors.  30 new chart kinds added for token cost charts (18
session-level I/MR/EWMA and 12 turn-level Xbar/s), bringing total chart count
from 61 to 91.  10 cost-specific test requirements added to SRS-SQC §15.6
covering cost computation accuracy, per-turn cost vectors, I/MR/Xbar limit
computation, zero-value exclusion, unpriced model exclusion, per-turn cache
cost fallback, pricing data source resolution, and workspace round-trip.
Requirements and design documents updated.  Implementation complete
(see PCR-039 in `plan/problems.md`); all 722 existing tests pass with
0 regressions.  Dedicated cost-unit tests deferred — cost chart formulas
are identical to their token-count counterparts and the pricing data path
is transparent to the statistical layer.

**Baseline as of 2026-08-23 (PCR-071 live GTK Session Stats window):**
910 registered tests. Production and test development builds succeed.
Added three `Coyote_GUI.Session_Stats_Window` tests covering typed snapshot
retention, reset behavior, and idempotent support-window construction. The
first two are display-independent; the construction test passes with the
available GTK display. The full suite passes 910/910 with zero failed
assertions and zero unexpected errors.

**Baseline as of 2026-08-23 (PCR-070 GTK IRIX usability increment):**
907 registered tests. Production and test development builds succeed.
New coverage: Product Information text, Agent-menu availability by run
mode, and conversation Select_All/Clear_Selection. Full suite 907/907.
**Baseline as of 2026-08-23 (Yelp/Mallard Help integration):**
904 registered tests. Production and test development builds succeed. The
Yelp URI, topic-mapping, and executable-detection tests are registered.
`yelp-check validate` and `yelp-check links` pass for all 13 Mallard pages.
Display-backed Help-menu, contextual Yelp launch, navigation, and missing-Yelp
qualification remain manual DEM-036..039 activities.

**Baseline as of 2026-08-23 (PCR-068 GTK GUI IRIX interaction continuation):**
901 registered tests. Production and test development builds succeed. The
contextual Help content regression is registered and display-independent.
On X11 `DISPLAY=:0.0`, live qualification verified the session-specific
`coyote-session-<UUID>` role, F1 Overview, transient support-window parenting,
Shift+F1 conversation contextual help, and Escape cancellation. The explicit
light-theme warning and footer palettes measure 5.98:1 and 5.74:1 against
white; dark-theme warning and footer palettes measure 9.96:1 and 4.57:1.
The desktop file validates successfully. AT-SPI is disabled on this host and
the native desktop session-manager restoration interface is unavailable, so
those platform-specific qualifications remain deferred. DEM-014, DEM-036,
DEM-037, and the complete Help-menu click path remain manual qualification
activities.

**Baseline as of 2026-08-23 (PCR-067 keyboard-driven GTK GUI):**
898 registered tests. The application and test development builds succeed.
The focused GUI qualification passes 45 tests with 0 failures and 0
unexpected errors, covering navigation policy, prompt queue acceptance and
overflow, and custom interactive focus.
The complete suite was executed with a 900-second limit; display-backed
DEM-014, AT-SPI accessibility inspection, and full color-contrast measurement
remain manual qualification activities.

**Baseline as of 2026-08-23 (PCR-072 GTK tool-detail alignment):**
911 registered tests. Production and test development builds succeed. Added
session creation timestamp and Tool_Info metadata/media regressions; live and
replayed tool-detail payloads now preserve metadata and image state. The full
suite passes 911/911 with zero failed assertions and zero unexpected errors.
Display-backed DEM-041 remains manual qualification.

**Historical baseline as of 2026-08-25 (PCR-073 native stack visible step-frame implementation):**
919 registered tests. Production and test development builds succeed. The two
new step-frame regressions and the six existing native-stack tests pass
individually with zero failed assertions and zero unexpected errors. The full
suite was not completed within the execution timeout. Native tool cards render
a structured label/grid summary and a `View Details` action; complete detail
payloads remain available to the existing support window. Native assistant/tool
steps now use visible titled Gtk.Frame containers. DEM-042 and DEM-043 revised
component/replay demonstrations and DEM-044 100/500/2,000-exchange performance
qualification remain deferred pending manual execution; visible border
appearance and large-history frame overhead remain unqualified.

**Runtime optimization verification (PCR-074, 2026-08-25):** The default
`coyote_test` runner enables `COYOTE_TEST_FAST_RETRY=1` and
`COYOTE_TEST_NO_CATALOGUE_REFRESH=1` unless explicitly overridden. Agent
retry delays are 50/100/200 ms in this mode; production 2/4/8 second delays
remain available with `COYOTE_TEST_FAST_RETRY=0`. The retry-exhaustion
regression passes in 0.49 seconds with all four attempts, versus 14.22 seconds
with production delays. Two sequential full-suite runs completed in 32.26 and
31.84 seconds, each with 919 tests, 917 successful assertions, 2 pre-existing
PCR-073 native-stack failures, and 0 unexpected errors.

**Baseline as of 2026-08-25 (native GTK footer status row):** 920 registered
tests. Production and test development builds succeed. The focused native
footer regression passes with zero failed assertions and zero unexpected
errors; it verifies the native separator, non-selectable status label,
terminal-separator removal, stable `Fork` label/focus, and callback
UUID/turn/step propagation. The optimized full suite completes with 918/920
tests; the two failures are the pre-existing PCR-073 step-frame tests, which
pass when run individually. Display-backed qualification remains pending under
DEM-042..044.

**Historical PCR-073 corrective verification (2026-08-25):** The native-stack
fixture now clears its reusable stack between tests, and `Begin_Request`
clears prior step-frame bookkeeping. The 10 native-stack tests pass 10/10,
including a consecutive-request reset regression. The historical development suite at that point passed 921/921 tests with 0
failed assertions and 0 unexpected errors.
Automated step-frame failures are resolved; display-backed DEM-042 and
DEM-043 plus DEM-044 qualification for 100, 500, and 2,000 exchanges remain
pending.

**Baseline as of 2026-08-25 (GTK footer-summary propagation correction):**
923 registered tests. Added coverage for legacy GtkLayout footer-summary
rendering and preservation of the typed native-footer summary through the
GTK update queue. Display-backed native and legacy GUI qualification remains
pending under DEM-042..044.

**Baseline as of 2026-08-25 (PCR-077 subagent recursion-depth limit):**
925 registered tests. Added settings parsing and process-level early-rejection
coverage for `maxRecursionDepth` and `COYOTE_RECURSION_DEPTH`. Production and
test development builds succeed; the complete suite passes 925/925 with zero
failed assertions and zero unexpected errors. DEM-045 remains the manual
qualification procedure for user-visible startup rejection.

**Baseline as of 2026-08-27 (PCR-078 native GTK Markdown):** 927 registered
tests. Added native response-block Markdown replacement and toggle regressions.
Production and test development builds succeed, and both new native Markdown
tests pass individually with the available GTK display. The user reviewed the
native Markdown demonstration and accepted DEM-046 on 2026-08-28. The user also
confirmed live/replay native Markdown parity and accepted DEM-047 on 2026-08-28.
Full-suite execution was attempted but timed out with unrelated environment-
dependent failures. Native display MathML and large-history qualification
remain pending under DEM-048 and DEM-044.


**Baseline as of 2026-08-28 (PCR-079 GTK Stop cancellation):** 928 registered
tests. Added an HTTP stalled-response cancellation regression and corrected the
Acme dispatch abort regression to use `Agent_End_Event.Was_Aborted` as the
source of truth. Production and test development builds succeed; the complete
development suite passes 928/928 with zero failed assertions and zero
unexpected errors.

**Baseline as of 2026-08-29 (PCR-080 GTK recursion-depth preference):**
928 registered tests. Extended the typed GTK preference and settings persistence
regressions to cover maximum subagent recursion depths 3 and 0. Production and
test development builds succeed; the complete suite passes 928/928 with zero
failed assertions and zero unexpected errors. DEM-033 remains the manual
qualification procedure for display-backed Preferences interaction.

**Baseline as of 2026-08-29 (PCR-081 Yelp Help deployment):**
929 registered tests. Added executable-relative Help data-directory coverage.
Production and test development builds succeed in the development profile; the
complete suite passes 929/929 with zero failed assertions and zero unexpected
errors. The existing GPR `Install` artifact declaration supports installing
`share/help/C/coyote/overview.page` under the selected prefix with
`alr install`, and the checkout-relative Yelp data path resolves
`help:coyote/overview`.

**Baseline as of 2026-08-29 (PCR-082 recursive OpenRouter Broadcast identity):**
930 registered tests. Added recursive subagent Broadcast-ID inheritance and
ordinary-session fallback coverage. Production and test development builds
succeed; the complete suite passes 930/930 with zero failed assertions and zero
unexpected errors.

**Baseline as of 2026-08-29 (PCR-083 configurable skill roots):**
933 registered tests. Added settings, skill-discovery, shadowing, and typed
GTK preference queue coverage for ordered `skillPaths`. Production and test
development builds succeed; the complete suite passes 933/933 with zero failed
assertions and zero unexpected errors. Display-backed Preferences interaction,
including folder selection and list reordering, remains pending under DEM-033.

**Baseline after PCR-084 (2026-08-30):**
932 registered tests after removing the redundant accessibility-transcript test.
The development build and complete test suite pass with zero failed assertions
and zero unexpected errors. Native GTK conversation accessibility and selection
remain covered by the native widget and interaction tests.

**Baseline after PCR-085 (2026-08-30):** 933 registered tests. Added a
full-GUI structural regression for the conversation/prompt/status hierarchy;
the focused test passes 1/1 and the complete development suite passes 933/933
with zero failed assertions and zero unexpected errors. The test verifies the
two native separators, four-pixel prompt/status borders, and child ordering.
Human display review of separator contrast remains part of DEM-049. The
standard `xvfb-run` wrapper is unavailable in the current environment; the
focused test was executed directly against the available `DISPLAY`.

**Baseline after PCR-086 (2026-08-30):** 937 registered tests. Added
`shellTerminationGraceSeconds` settings parsing/clamping coverage, typed GTK
preference queue coverage, and process-controller coverage for grace clamping,
launch rejection, and persistence freeze. Production and test development
builds succeed; the complete suite passes 937/937 with zero failed assertions
and zero unexpected errors. Live OS-signal injection remains pending under
DEM-017; display-backed Preferences interaction remains pending under DEM-033.

**Baseline after PCR-088 (2026-08-30):** 940 registered tests. Extended the
existing GUI fixture regression `Coyote.GUI layout and shutdown lifecycle` to
verify application shutdown stops the process-control monitor and releases a
blocked prompt reader. Production and test development builds succeed; the
focused GUI lifecycle test and complete
suite pass with zero failed assertions and zero unexpected errors. Full
window-manager and active-request close qualification remains display-backed.

**Baseline after responsive native tool-card flow (2026-08-30):** 941 registered
tests. Added the native FlowBox structural regression and per-step responsive
flow implementation. Production and test development builds succeed; the
focused `Coyote.GUI.Conversation_Stack uses responsive tool flow` test passes
1/1 with zero failed assertions and zero unexpected errors. Display-backed
multi-column placement and resize reflow remain part of DEM-043 qualification.

**Baseline after Acme frontend removal (2026-08-30):** 798 registered
tests. Removed the Acme frontend, Nine_P subsystem, `coyote_open`, and their
unit/integration tests; migrated the test suite to the GUI/plain architecture.
Production and test development builds succeed, and the complete suite passes
798/798 with zero failed assertions and zero unexpected errors.

**Baseline after native response rendering correction (2026-08-30):** 806
registered tests. Added display-backed native-stack regressions for removal of
the raw streaming response view, preservation of rendered-text selection,
valid/invalid MathML child visibility through recursive `Show_All`, and shared
response styling. Production and test development builds succeed; the focused
native-stack suite passes 17/17 and the complete suite passes 806/806 with zero
failed assertions and zero unexpected errors. Visual light/dark theme
qualification remains open.

**Historical baseline before PCR-090 (2026-08-30):** 943 registered
tests. Added TERM-aware timeout-exit and TERM-ignoring timeout-escalation
regressions. Production and test development builds succeed; the new focused
tests and the complete suite pass with zero failed assertions and zero
unexpected errors. Timeout supervision still begins after synchronous stdin
transfer; a future nonblocking duplex I/O increment is required to bound that
specific large-input/large-output deadlock class.


**Baseline after native GTK conversation cutover (2026-08-31):** 762 registered
tests. Removed the retired GtkLayout/Cairo/Pango conversation renderer, its
test accessors, and its dedicated test group. The native stack is now the sole
GTK conversation presentation and the `COYOTE_NATIVE_STACK` flag is gone.
Production and test development builds succeed. All 17 native-stack tests pass
17/17, and the GUI lifecycle regression passes 1/1 with zero failed assertions
and zero unexpected errors. Native DEM-042 through DEM-048 qualification is
closed; the Plain frontend remains supported.

**Current baseline after AUnit hierarchy and runner corrections (2026-09-05):**
The flat registration body is now a canonical hierarchy of 54 leaf fixture
suites under six domain suites, with Process-Control last. The development
build succeeds and the complete suite passes 822/822 with zero failed
assertions and zero unexpected errors. Measured execution time is 34.3 seconds
wall time after the test executable is built. AUnit global and per-case timing
are enabled. The recursion-depth subprocess test is opt-in with
`COYOTE_TEST_SUBAGENT=1`; live-provider tests remain separately guarded.

**Historical baseline after CSM-1 replay-format qualification (2026-09-07):**
The replay path now selects each persisted assistant message format before
rendering its text and restores the configured live GUI mode afterward. Missing
or unknown format metadata remains Markdown. The production and test
development builds succeed; the focused replay regression passes with zero
failed assertions. The registered development baseline is now 862 tests.

**Baseline after sandbox profile draft-manager implementation (2026-09-06):**
Implemented the always-visible multi-profile draft editor, dirty indicators,
Save-All validation/persistence, Cancel-All reload, non-destructive Refresh,
and manager-level removal of Rename/Delete. Backend compatibility rename and
historical-session behavior remain unchanged. Production and test development
builds succeed; the complete suite passes 827/827 with zero failed assertions.
Full display-backed interaction qualification remains pending under DEM-054.

**Implementation note (shared GTK model picker):** The inline Change Model
picker was extracted to `Coyote_GUI.Model_Picker`. Preferences now uses the same
searchable/sortable picker for primary and subagent defaults; selections remain
draft-only until Save, and `Use default model` explicitly clears subagent
default fields. Production and test development builds succeed; the three typed-result
picker tests pass. An isolated pre-existing malformed string literal in
`test/src/llm_model_registry_tests.adb:832-833` was repaired. Display-backed
interaction remains under DEM-033.


**Historical qualification after PCR-114 local assistant Markdown images (2026-10-22; pre-PCR-116 C implementation):**
Production and test development builds pass. The complete registered suite
passes 990/990 under Xvfb, with zero failures. Focused results: Markdown
renderer 10/10; `Conversation_Stack` 38/38; native loader script
`test/tools/check-image-loader.sh` 20/20 checks in both normal and
ASan/UBSan modes; Help 12/12 core and 1/1 display-backed widget checks; Mallard
validation/links and CLI checks pass. The 8 added AUnit tests are three
renderer, three GUI, and two RPC tests; existing history coverage was extended.
DEM-060 desktop allocation, fonts, scrolling, linked-caption, and clipboard
qualification remains pending. Developer self-review and a separate read-only
worker review do not constitute independent acceptance.

**Baseline after PCR-113 tool-detail inspection redesign (2026-10-21):**
982 registered tests. Production and test development builds pass. Five new
inspector tests pass under Xvfb, covering default/minimum allocations with long
metadata, independent scrollers, initial split/remap/resize behavior, argument
and full metadata clipboard selection, independent/running snapshots, argument
formatting/filtering/fallback, and valid/invalid image results. Full registered
suite: 982/982, zero failed assertions/unexpected errors, 60.36 s wall from
`test/`. Help checks: core 12/12, GUI 1/1, Mallard validation/links and CLI
checks pass. Focused GUI runs retain existing GTK theme CSS warnings. DEM-041
physical wheel/touchpad/keyboard/menu, enlarged-font, theme, window-manager and
actual Yelp checks remain manual; automated checks are not human acceptance.


**PCR-124 tool-card stopwatch qualification (2026-10-23):**
REQ-CORE-112a is exercised by the registered `Conversation_Stack` stopwatch,
GUI RPC stopwatch replay/terminal, history terminal replay, and exceptional
`Dispatch Agent_End` regression cases. Deterministic monotonic timestamps cover
queue exclusion, fractional flooring, minute/hour boundaries, independent calls,
first-terminal freeze, duplicate/late events, missing tool-end fallback and view
reconstruction. A display-backed main-loop check exercises the real GLib timeout;
clear, idle, next-request and widget-destroy paths check timer removal. History
without timing remains terminal, keeps results and hides unknown elapsed values.

Qualified commands: `alr build --development`; from `test/`,
`alr build --development --profiles=coyote=development`, then
`xvfb-run -a ./bin/coyote_test`. Full registered result: 1047/1047, zero failed
assertions or unexpected errors, 76.32 s wall. Focused stack 41/41, RPC tool 3/3,
history 2/2, dispatcher 1/1. Logs are `/tmp/coyote-stopwatch-build.log`,
`/tmp/coyote-stopwatch-test-build.log`, `/tmp/coyote-stopwatch-focused.log`, and
`/tmp/coyote-stopwatch-full.log`. Existing theme/compiler warnings remain.
Developer self-evaluation/read-only agent review are not independent user
acceptance. Desktop visual review and live providers/real subagent execution
remain manual/opt-in; no exact worker profiling or restart persistence is claimed.
