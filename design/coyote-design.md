# coyote Design Description (SDD-CORE)

**Component:** coyote (core agent executable and shared libraries)
**Version:** 1.74
**Date:** 2026-12-22

**Status:** PCR-114 former-C evidence retained; PCR-116 and PCR-117 qualification results historical; PCR-118 ownership verified; PCR-119 native qualification verified; PCR-120/121 development builds and recorded tests verified; DEM-060 desktop qualification pending; PCR-133 direct Canvas editing and PCR-134 finger editing developer-tested; PCR-135 live Eraser developer-tested; Linux GTK dictation implemented and developer-tested with fake capture, loopback HTTP, optional ZDR and provider/price picker, live microphone/provider qualification pending; physical-device and performance qualification pending.
**Requirements:** `requirements/coyote-requirements.md` (SRS-CORE)
**Project Plan:** `plan/project-plan.md`

**Canvas revision and draft amendment (PCR-133, 2026-11-22):** SRS and SDD-CANVAS now specify exact-revision display without working-copy replacement, editing a writable displayed revision directly through Pencil/Eraser/Crop, automatic child-revision checkpoint before replacing a dirty working copy, and immutable changed-only Save. Automated developer evidence is recorded in the Frontends development log; formal qualification remains pending.

**Finger editing amendment (PCR-134, 2026-11-22):** The session-local,
default-off **Options → Edit with Finger** control enables one-contact
Pencil and Eraser gestures only on a writable displayed drawing with Show
Markup on. Each gesture captures the selected tool and its session-local size
at contact begin; finger Pencil deposits opaque marks and finger Eraser removes
ink only. Lift commits one undoable edit; cancellation follows shared gesture
cancellation. Scroller capture is disabled while finger editing is available.
Mouse/pen and Crop/Zoom behavior remain unchanged; no raw-device or input-model
changes were needed. Automated evidence is recorded in the Frontends
development log; physical qualification remains pending.

**Live Eraser amendment (PCR-135, 2026-11-22):** Specify immediate transient
ink-only preview for mouse, pen (including recognized eraser override), and
eligible finger input. The cached ARGB32 ink layer, separate surface, shared
canonical stroke segments, and dirty-rectangle recomposition keep the
canonical surface and authoritative PNG unchanged until one release commit;
cancellation restores ink without an edit or revision switch. CAN-GUI-01 and
CAN-TOUCH-01 add pixel-exact commit/cancel, crop/alpha, and performance checks.
Automated evidence is in the Frontends development log. Physical-device
and end-to-end performance qualification remain open.

**Shared thinking-picker amendment (2026-12-06):** The shared model picker is
the sole GUI thinking-level selector. `Agent → Models...` carries the current
session's model and thinking through `Set_Model`; `Agent → Subagent Model...`
carries independent runtime-only model and thinking overrides through
`Set_Subagent_Model`. The two Preferences picker buttons remain drafts until
Save and persist `defaultThinkingLevel` and `defaultSubagentThinkingLevel`.
The footer keeps the selected agent's own `Thinking` and adds the
coordinator-global `Subagent thinking` beside `Subagent model`, each with an
independent `(Override)` marker. Documentation only; no test, build,
qualification, or acceptance claim is made here.

**Canvas and subcommands (PCR-130/131):** The product owner accepted the
Canvas design in §5.51 and [SDD-CANVAS](coyote-canvas-design.md) on 2026-11-21.
Development builds include additive CLI dispatch, legacy session listing
parity and the modeless Canvas with native-size GUI file batches, PNG/JPEG
clipboard import, GTK autosave and reopen, shared writer exclusion, and
Canvas-aware forks and deletion, scoped shell import, and typed native-size
attachment submission and replay (§5.51). Desktop and live-provider
qualification remain pending.

**Status footer amendment (2026-12-05):** The status bar is now an organized,
persistent GTK footer in three groups. Section 5.34 records the single-line Status field,
tool counts, the `Context used` meter and its unavailable state, read-only
copyable fields with empty-state values, per-agent caching independent of
transcript replay, and the always-present effective `Subagent model` readout
with `(Override)` marking. Sections 5.3, 5.4, 5.32, and 5.38 record the
supporting typed status publication, optional primitives, helpers, and update
payloads. This is a developer implementation record; no test, build,
qualification, parity, or acceptance claim is made.

**Status footer layout amendment (2026-12-06):** The three footer groups use
`Coyote_GUI.Footer_Group` to measure natural caption and value widths at the
current font and theme. An outer flow places groups side by side when they
fit and wraps them in reading order when they do not. Each group wraps whole
fields as needed. A field is ellipsized only when too wide for a line by itself.
Text values are borderless single-line labels whose full text remains
selectable and copyable and is available in a tooltip, and the `Context used`
meter is sized to its readout so the text stays inside. No fixed pixel width,
character count, or field-count cap governs the layout. Section 5.34 and §4.1
record the behavior and unit. This is a developer documentation record; no
test, build, qualification, parity, or acceptance claim is made.

**Typed turn-summary amendment (2026-12-12):** Live and replayed turn and
step summaries use the presentation-neutral
`Coyote_Turn_Summaries.Snapshot` carried optionally by
`Append_Turn_Footer`. The GUI renders an available snapshot as wrapped
labeled fields and shares `Coyote_GUI.Footer_Fields` caption/value and
context-meter cells with the status bar. A native `Gtk.Progress_Bar` is used
when both a used-token count and a positive context limit are known;
otherwise a known context count is shown as text, and unknown counts are
omitted. The replayed typed summary reports only values recorded in the
session and does not substitute the current model limit. Session files and
their JSONL shape are unchanged. RPC footers gain only an optional `metrics`
object; the legacy `text`, `summary`, and `kind` fields, and legacy producers
that omit `metrics`, remain valid. This is an implementation record; no
verification, qualification, parity, or acceptance claim is made.

**Cache reuse status meter amendment (2026-12-13):** The selected-agent status
group now carries a `Cache reuse rate` meter next to `Context used`.
`Status_Snapshot` optionally carries the latest qualifying completed call's
cache-read count and normalized prompt input; the RPC status encoding emits
`cacheRead` and `lastCallInput` together only when the count is explicitly
known. The meter reports cached prefix reads against that call's normalized
prompt total, excludes cache writes as reuse, and shows `Unavailable` for
unknown counts, zero prompt totals, new sessions, and legacy records without a
recoverable normalized total. Sections 5.2, 5.31, 5.32, 5.34, and 5.38 and
§4.1 unit inventory record the behavior. This is a developer documentation
record; no verification, qualification, parity, or acceptance claim is made.

**Cache reuse Turn-summary amendment (2026-12-13):** In addition to the
selected-agent status meter, the GTK final `Turn summary` carries a
`Cache reuse rate` meter beside `Context used`; Step summaries do not.
`Coyote_Turn_Summaries.Snapshot` may carry the final model call's cached-read
count and normalized recorded input total; the optional RPC footer `metrics`
object encodes them as `cacheRead` and `cacheInputTokens` as a valid pair. The
meter shows the frozen fraction of cached prefix reads over that recorded
input, needs no model context-window limit, shows a measured zero read, and
omits the field when the pair is absent or invalid or the recorded input is
zero. New and legacy replay render the meter when their recorded values are
valid. Plain output is unchanged. The summary uses the existing session
usage fields `cacheRead`, `cacheReadKnown`, and `contextTokens`; it adds no
JSONL fields. Sections 5.2, 5.31, 5.32, 5.34, and 5.38 and the §4.1 unit
inventory record the behavior.
This is a developer documentation record; no verification, qualification,
parity, or acceptance claim is made.

**Cache reuse Step-summary amendment (2026-12-13):** The GTK `Step summary`
now carries the same `Cache reuse rate` meter as the final `Turn summary`.
A Step summary reports the same-call snapshot for the model call that
initiated its tool batch: the assistant call whose tool-use stop produced the
tools summarized by that step. It uses the existing optional footer
`metrics` fields `cacheRead` and `cacheInputTokens`, shows a measured zero,
and omits the meter when either value is absent or invalid or the recorded
input total is zero. Step-footer timing, Plain output, and the JSONL
schema are unchanged. The earlier Cache reuse status and Turn-summary
amendments remain historical records and are superseded only where they state
that Step summaries do not show the meter. Sections 5.2, 5.31, 5.32, 5.34,
and 5.38 and the §4.1 unit inventory record the behavior. This is a developer
documentation record; no verification, qualification, parity, or acceptance
claim is made.

**Native-math port (PCR-125):** SRS-MATH v1.0 and D01–D15 remain authoritative; this design does not change their scope. The coordinator-owned report §11, “Current implementation and qualification reconciliation — 2026-11-06”, is the current checkpoint; §10 and earlier sections are historical. Runtime Pango shaping and Unicode fallback are available, but system font-family resolution remains unpinned. Current evidence is recorded, not freshly reverified: 2,930 coverage rows comprise 2,929 partial, one approved deviation, zero qualified and zero missing; this source crosswalk does not show all behaviors complete. Recorded image comparison is 28/29 with `utilde-long` 0.9851 against the unchanged 0.99 threshold. Inline formulas still render through the GTK-main-task path; do not infer off-thread inline painting. Cooperative polling does not preempt native C calls or guarantee queue-inclusive 250 ms completion; the 50 ms representative warm p95 and separate 50 ms GTK work-slice targets remain open. The shared 64 MiB `Math_Raster_Budget` accounts for retained leases, not whole-job 256 MiB or process-wide memory. Full width/origin/options equivalence, complete-corpus readiness and human visual/accessibility acceptance remain open. No acceptance is implied.

---

## 1. Scope

**Current architecture amendment (2026-08-30):** The supported architecture
contains GTK3 and Plain execution paths. The former Acme frontend, Nine_P
9P stack, plumber tasks, and `coyote_open` utility were removed. Historical
sections that describe those components remain as design history and are not
part of the current build.

**Accepted virtual-agent-window amendment (2026-08-31):** The GUI organizes
coordinator-launched short-lived subagents as virtual windows in an agents tree
rather than mapping one top-level GUI window per subagent. The main agent is the
tree root; selecting an agent displays its independent conversation state in
the shared conversation view and directs prompts and agent controls to that live
agent. This is an organization and presentation change, not a persistent-agent
change: `--subagent` retains its initial-prompt, active-steering, final-response,
and process-exit lifecycle. The development implementation is present; focused
registry/RPC qualification passes, while display-backed and real-provider
end-to-end qualification remain open.


**Component identifier:** coyote

This document describes the software design of the coyote core agent: the
design decisions that govern the component as a whole, the structural
decomposition into software units (Ada packages and tasks), the interfaces
among them, the concept of execution, and the detailed design of each major
unit. It covers the `coyote` executable, `coyote_list_sessions`, and the shared
library packages in `src/llm/`, `src/coyote_gui/`, and the shared renderer.
The former Acme/Nine_P design sections are retained only as historical record.

The `coyote_sqc` application and `coyote_renderer` shared library are covered
by separate design documents (`design/coyote-sqc-design.md`). Historical
Acme/Nine_P sections below are retained for traceability only.

---

## 2. Referenced Documents

| ID | Title | Location |
|---|---|---|
| SRS-CORE | coyote Requirements Specification | `requirements/coyote-requirements.md` |
| PLAN | Project Plan | `plan/project-plan.md` |
| AGENTS | Agent Working Instructions | `AGENTS.md` |
| SRS-SQC | coyote_sqc Requirements Specification | `requirements/coyote-sqc-requirements.md` |
| SDD-CANVAS | Planned Canvas, user-image, and CLI detailed design | [`design/coyote-canvas-design.md`](coyote-canvas-design.md) |
| STP | Core Test Plan; planned Canvas qualification §4.6 | [`plan/test-plan.md`](../plan/test-plan.md) |

---

## 3. Component-Wide Design Decisions

### 3.1 Behavioral Design

coyote is an event-driven streaming agent. The central behavioral model is:

1. The user supplies a prompt.
2. The agent loop (`LLM.Agent.Run_Prompt`) sends the prompt plus conversation
   history to the active LLM provider.
3. The provider response arrives as a server-sent event stream. The HTTP
   layer (`LLM.HTTP`) feeds raw bytes to the SSE parser (`LLM.SSE`), which
   produces structured events.
4. The provider adapter (e.g. `LLM.Providers.Anthropic_Messages`) maps SSE
   events to `LLM.Events.Agent_Event'Class` values and invokes the `On_Event`
   callback.
5. The callback is `Dispatch_Event` in `Coyote_App.Dispatch`, which maps
   each event type to the appropriate `Frontend'Class` primitive calls.
6. If the model requests a tool call, the agent loop executes the tool and
   sends a new request with the tool result appended to the history. Each
   active invocation has an independent cancellation flag registered by
   `LLM.Agent`; global Stop fans out to all flags, while targeted Abort sets
   only the selected invocation's flag.
7. A targeted cancellation emits and persists one ordered `Tool_Result` with
   the original call ID and `Result_Cancelled` status. An optional user message
   is appended to that result text and is not a separate semantic user record.
8. The loop continues until the model produces a final response with no
   further tool calls, or until the user aborts the whole turn.

This model has two key properties:
- **Streaming is the primary path.** Display of text does not wait for the
  full response; tokens appear as they arrive.
- **The frontend is a pure sink.** No LLM-specific logic appears in any
  frontend implementation. `LLM.Agent` emits typed events; `Dispatch_Event`
  translates them to frontend primitives; each frontend renders them.
- **Direct Markdown response path.** Assistant response text uses direct
  libcmark-gfm rendering. Native GFM tables remain native GTK tables.
  `Coyote_Renderer.Math` extracts inline `$...$`/`\(...\)` and display
  `$$...$$`/`\[...\]` math while protecting code spans and blocks, then routes
  supported input through the native Ada syntax/layout/metrics/painter/resources.
  Unsupported input and legacy MathML-shaped source remain visible as text.
  Streaming text may remain plain until completion; Plain output remains
  line-oriented. GUI display formulas use native worker rasterization; inline
  formulas still follow the GTK-main-task rendering path. Native Pango text
  shaping and Unicode fallback are runtime paths, but system font-family
  resolution is unpinned and this does not imply full text/math-mode parity.
  Supported common constructs include symbols, fractions, scripts, square/indexed
  roots, text/roman content, arrays, font styles, delimiters, limits and accents.
  Measured wide-hat/check/tilde and under-tilde paths fit and clip to the
  complete body width including its trailing italic correction; unmeasured
  layouts retain their normalized metric width. Scoped evidence and remaining
  accent/qualification gaps are recorded in the math report §11.6–11.7.
  Ordinary above accents derive skew from singleton syntax nuclei, not painted
  glyph counts; measured body margins participate in width/centering once.
  Below/full accent placement and normalized unmeasured widths are preserved.
  Full TeX compatibility is not promised. Bundled KaTeX 0.16.22 fonts carry MIT
  notices under `share/coyote/math/fonts/`.
- **Session compatibility.** New assistant JSONL records contain no `format` or
  `formatVersion` fields. Older records containing those fields remain loadable;
  the fields are ignored and their content is handled as Markdown during replay.

### Historical — 3.1a CSM-2 implementation design (PCR-101 Phase 12; superseded 2026-09-15)

The following section is retained as factual historical evidence only; it is
not part of the current design baseline. Its references to native MathML are
superseded by the native Ada math engine documented in §3.1.4a and §4.1.

CSM-2 is an independent XML-like semantic language, not Markdown. The
implemented bounded parser and renderer-neutral semantic model accept only the
specified inline and block vocabulary in REQ-CORE-047a–047g. Markdown syntax,
GFM pipe-table rules, and Markdown display-math delimiters have no CSM-2
meaning. CSM-2 remains selected only by `COYOTE_INCREMENTAL_MARKUP=1`; Plain
and default-off Markdown behavior remain unchanged.

The parser validates case-sensitive tags and specified attributes, accepts
XML-style whitespace in tag syntax—including whitespace before closing `>`—and
preserves raw source separately from decoded text and URLs. It handles UTF-8
split boundaries and uses explicit `<table><row><cell>` structure. Whitespace-only
text between table/row structural tags, including character-entity whitespace,
is ignored while retaining meaningful structural text as malformed. It retains
malformed and incomplete source visibly, performs exact end-of-stream `Flush`,
and does not route CSM-2 through cmark, the GFM table extractor, or the
Markdown MathML extractor. `<code>` and `<code-inline>` are opaque literal
regions. `<math>` is a terminal boundary containing one complete Presentation
MathML document in the standard namespace; one redundant namespace-qualified
nested `<math>` wrapper is accepted around that document when surrounded only
by whitespace. Its payload receives no CSM semantics.

**Localized parser recovery:** Stage 1 commits valid roots independently. A
malformed ordinary, table, code, math, or structural root is retained as one
exact `Invalid_Source` region; tables, code, terminal MathML, and structural
containers are atomic and are not partially typed. Valid committed roots before
and after the malformed root remain typed, with no Markdown reinterpretation.
Stage 3 inline recovery preserves a valid paragraph/heading prefix and makes
only the corrupted suffix through the root close semantic `Raw_Markup`; the
shared renderer escapes it and applies no style. Malformed inline attributes,
unknown inline tags, and invalid entities use this rule. Crossing inline tags
remain root-atomic. Incomplete constructs split across provider deltas remain
parser state, and `Flush` emits the exact remaining suffix once; repeated
`Flush` is idempotent.

`Coyote_Renderer.Semantics` is the renderer-neutral typed document model for
ordered blocks/inlines, list attributes, table ownership/width/rows/cells,
source/value order, terminal code/math data, and escaped/un-styled `Raw_Markup`.
The shared `Coyote_GUI.Response_Renderer` presents both completed Markdown
semantics and CSM-2 snapshots. Native table grids and native MathML remain
deliberate native exceptions; selectable text, shared spacing/style policy,
source order, selection/copy, and authoritative stale-widget/malformed
reconciliation are qualified against the Markdown reference. Pixel identity and
clipboard retrieval are outside the contract.

**Semantic mutation and presentation architecture:** `Coyote_Renderer.Incremental`
emits typed semantic mutations synchronously in source order. Each mutation
has a monotonic sequence, inclusive source range, stable `Root_Id`, semantic
kind, provisional/completion flags, and exact source/value payload where
applicable. Provider-delta boundaries do not change the canonical document or
mutation meaning; split-journal qualification establishes that invariance.

`Coyote_Renderer.Semantics` owns the renderer-neutral document and its
root-stable block/inline/table handles. Handles include document identity and
generation, so copied documents retag all nested references and reject
cross-document use. Source/provenance remains separate from decoded values;
malformed roots become atomic `Invalid_Source`, and inline recovery uses escaped,
unstyled `Raw_Markup`.

`Coyote_GUI.Streaming_Response` owns one parser, semantic document, persistent
`Semantic_Response_Presenter`, response subtree, and lifetime node
for each CSM-2 response. All GTK operations run on the GTK main task. The
presenter reconciles snapshots into persistent root-identified text/native
components, marks dirty roots, commits roots only at semantic completion, and
preserves focus, selection, scroll position, font, and math scale while updating.
Native tables and completed math components are promoted only when their roots commit;
malformed or incomplete source remains visible and stale widgets are removed by
local reconciliation.

`Conversation_Stack` feeds every provider delta to `Streaming_Response` without
timer batching. Normal finish calls parser `Flush`, reconciles the final
snapshot, and closes the response owner; it does not call
`Response_Renderer.Replace`. Reset/discard first clears presenter-owned widgets,
then detaches the response section while its GTK parent is alive. This ordering
ensures callback-safe math ownership and clean response reuse. The legacy
`Event`/`Event_Handler` parser facade is retained as deprecated test-only
compatibility for bounded qualification; `Live_Event` and the deleted
`Live_Response_Renderer` protocol are not part of the production architecture.
Versioned persistence writes `format: "coyote-stream"` plus `formatVersion: 2`
for CSM-2 assistant messages. At that historical checkpoint, versionless CSM-1
records remained readable and were displayed as selectable raw source because
the CSM-1 parser was
retired; they are not migrated, passed to the CSM-2 parser, or reinterpreted as
Markdown. Missing or unknown format metadata falls back to Markdown. Replay
selects format per assistant message and restores the configured live CSM-2
mode after mixed-format history; RPC response-format events carry the same
version.

**Qualification:** Production and test development builds succeeded. The
complete registered suite passed 990/990 twice with zero failed assertions or
unexpected errors. Focused qualification passed: semantic mutation tests 6/6; Semantics model tests 6/6; generated Stage 6 parser tests 5/5; persistent
semantic presenter 4/4; streaming response owner 18/18; CSM-2 GUI 16/16;
`Conversation_Stack` 25/25; shared `Response_Renderer` 3/3; and Zoom 12/12.
The display-backed tests ran on X11 with only existing GTK theme color-parser
warnings. The qualification establishes provider-delta invariance, persistent
root identity, local dirty-root reconciliation, malformed-source conservation,
focus/selection/scroll/font/zoom preservation, owner cleanup, and
parser scaling under the existing requirements. It does not claim pixel
identity, clipboard retrieval, or unsupported CSM-1 rendering.

### 3.2 Error and Exception Handling

Errors are classified into three handling tiers:

1. **Recoverable provider errors** (transient HTTP failures, rate limits) —
   the agent loop retries up to three times with exponential backoff. Each
   retry emits an `Auto_Retry_Start_Event` visible to the user.

2. **Non-recoverable turn errors** (malformed JSON, authentication failure,
   context overflow) — the agent loop terminates the current turn, records
   the error in the `App_State` protected object, and emits an error notice
   to the frontend via `Dispatch_Event`.

3. **Task boundary exceptions** — any unhandled exception in `Agent_Task`
   is caught at the task body boundary, logged to stderr, appended as an
   error notice to the frontend, and triggers a graceful shutdown sequence.

### 3.3 Concurrency Model

The current application has two execution paths with different structures.

**Historical Acme path** — removed from the current baseline:

| Task | Owns |
|---|---|
| `Agent_Task` | `LLM.Agent.Session`; the agentic loop |
| `Acme_Event_Task` | 9P event-file reader; tag command dispatch |
| `Plumb_Model_Task` | `/coyote-model` plumb port reader |
| `Plumb_Thinking_Task` | `/coyote-thinking` plumb port reader |
| `Plumb_Fork_Task` | `/coyote-fork` plumb port reader |
| `Plumb_Sandbox_Task` | `/coyote-sandbox` plumb port reader |

**Current GUI path** — two tasks:

| Task | Owns |
|---|---|
| Main Ada task | GTK event loop (`Gtk.Main.Main`) |
| `Agent_Task` | `LLM.Agent.Session`; the agentic loop |

**Shared-state rule:** All inter-task mutable state is held in the
`App_State` protected object. GUI widgets are accessed only by the GTK main
task; the agent task communicates through protected queues.

**GTK thread safety:** All GTK operations execute on the main Ada task. The
`Agent_Task` communicates with the GTK main loop through two thread-safe
protected queues: `Coyote_GUI.Updates` (agent → GTK, bounded at 8192 items)
and `Coyote_GUI.Prompt_Queue` (GTK → agent, bounded at 64 items). A GLib
idle callback drains `Updates` on the GTK thread.

### 3.4 External Interface Design Decisions

**HTTP and SSE:** The HTTP client is a native libcurl binding
(`LLM.HTTP.Curl_Binding`). Streaming is driven by the libcurl write callback
in the calling task; the SSE parser is called synchronously from that callback.
No additional thread is created for HTTP I/O. The active session's protected
`Abort_Flag` maintains an atomic C mirror. Requests install a native
`CURLOPT_XFERINFOFUNCTION` callback that polls that mirror while libcurl is
blocked, returning nonzero to terminate the transfer promptly.

**GTK3:** All GTK3 calls use Ada bindings from the GtkAda library. `Gtk.Main.Init`
and `Gtk.Main.Main` are called from the main Ada task. Before constructing
windows, `Coyote_App.Frontend.GUI.Create` registers the executable-relative
`$BASE/share/icons` directory with the default GTK icon theme. This makes the
tracked `coyote` SVG available to both the main window and in-process dialogs
without requiring an externally configured `XDG_DATA_DIRS`.

**SDL2 capture adapter and GTK dictation:** The application and test projects
link SDL2 directly; Alire resolves the `libsdl2` system dependency (2.24 or
later). Linking does not initialize audio. The GTK composer offers `Dictate`,
`Stop & Transcribe`, and `Cancel Dictation`; `Options > Dictation Model...`
loads public speech models on the worker and opens a searchable model table
with model ID, upstream providers, eligibility, and pricing. No model is
enabled by default. The persisted model and ZDR policy live separately from
agent preferences in `~/.coyote/dictation-model`; a legacy one-line file means
ZDR required, and the default policy is strict ZDR. `Start` explicitly
initializes SDL's PulseAudio backend (also usable through `pipewire-pulse`),
requires monitor filtering, and opens the system default by name only if
exactly one enumerated input matches. Native PipeWire without that service
is not implemented, and this check does not establish a physical device ID.

A single worker owns `Start`, `Status`, `Finish`, and `Cancel` and must clean
up abandoned recordings. Ada imports SDL's device lifecycle operations and
serializes ownership. The C shim holds `SDL_AudioSpec` and preallocated PCM
storage; the SDL callback copies frames into that buffer without calling Ada,
GTK, or the network. It rejects invalid frames and clips that hit the 60-second
or 1,920,000-byte limit. `Status` polls device state and callback progress;
no GTK or SDL event-loop integration is needed by the adapter. `Finish`
disarms capture, takes a final status under SDL's device lock, releases the
lock, and closes the device before copying accepted 16 kHz mono signed
16-bit little-endian PCM into an in-memory WAV. `Cancel` closes and discards
without returning audio. Opening and closing are potentially blocking; the
adapter does not provide a hard native-call timeout.

`Coyote_Dictation_Jobs` owns the single worker, polls capture, and performs a
fresh public speech-catalog lookup before one HTTPS POST. In the default strict
ZDR mode it also joins public ZDR route metadata and sends `provider.zdr: true`,
`data_collection: deny`, and a guarded `provider.only` list; ambiguous provider
prefixes are rejected. With the explicit standard-routing opt-out, no provider
restrictions are sent and OpenRouter applies standard routing; account and
guardrail policy still apply. Endpoint pricing is fetched for models missing
it in the ZDR response, without caching, and explicit model unit metadata
formats prices with an unknown-unit fallback. A synchronized authorization gate
commits the upload only if the job is still active. Results are polled by the
GTK task and inserted with `Insert_At_Cursor`; sending, steering, agent
selection, session changes, cancellation and shutdown clear or invalidate the
job so a late result cannot reach a different draft. No automatic retries or
model fallback occur. Automated tests use fake capture, deterministic GUI
result injection, and loopback HTTP; live sound-backend and OpenRouter
qualification remains open.

**Markdown rendering:** The default GUI path renders completed assistant text
blocks using libcmark-gfm (via the `Coyote_Cmark` Ada binding and the
`coyote_cmark_c.c` C shim). Enum constants are resolved once at package
elaboration time via the C shim's getter functions. Raw streamed tokens are
inserted as plain text and replaced with Pango markup when the block completes
(`End_Text_Block`).

**Markdown response rendering:** Completed assistant blocks use the direct
libcmark-gfm path. Native GFM tables remain native GTK tables, and standalone
inline/display common math uses the native Ada math engine. Streaming text may
remain plain until block completion; Plain output remains line-oriented.

### 3.5 Output Media and Formats

- **GUI frontend:** GTK3 native widget hierarchy hosted by
  `Coyote_GUI.Conversation_Stack`. Each exchange contains native text views,
  step frames, tool cards, footers, fork controls, notices, and localized
  native Ada math. Plain UTF-8 text is rendered directly while
  streaming and completed blocks use the shared GFM path. Selection is local
  to semantic components, and one outer scroller hosts the conversation.

- **Plain frontend:** Plain UTF-8 to stdout. No ANSI escape codes.

Follow-mode and click protection: the outer conversation scroller owns
follow-mode state (`Conversation_Stack.Set_Following`, `Set_Searching`) and
refuses to snap to the bottom while a search is navigating or while an
action-button press is in progress (PCR-162). Every transcript action button
(Fork, Canvas and abort actions) reports its press/release through
`Protect_Action_Button`, so streaming or replay motion cannot destroy the
GTK click gesture mid-press; a watchdog timer releases a lost press.
Each fork strip owns its own Fork button (no shared widget reference).
The GUI frontend mirrors the auto-scroll preference through
`Set_Auto_Scroll` and `Note_Viewport_Gesture`; wheel/keyboard gestures adopt
the reached position (away from the bottom detaches auto-scroll, back to the
bottom re-attaches), and un-commanded motion can only detach.

Tool-card elapsed time starts on the first `Running` transition, not on card
creation. A separate label displays whole seconds as `MM:SS`, expanding to
`H:MM:SS`; queued cards show `Elapsed: -`. The first terminal timestamp freezes
the counter. One per-stack GLib timeout refreshes running labels on the GTK
main task, without creating tasks or per-card sources. It is removed when no
running intervals remain, on clear/request reset, and widget destruction.

GUI updates capture a monotonic `Occurred_At` before queueing. Retained updates
keep these timestamps when virtual-agent selection rebuilds the conversation;
a final refresh catches running cards up to the current clock. Child terminal
frames synthesize retained request completion to close missing tool ends, and
exceptional agent-end diagnostics complete requests as failed. Disk-history
cards begin terminal and accept their first result without inventing elapsed
time. Timing is frontend-observed (RPC receipt for children), not persisted or
claimed as exact worker/process execution profiling.

### 3.6 Reuse of Shared Data and Services

- **Session persistence:** The GUI and Plain paths share `LLM.Session_Store`
  for JSONL read and write.
- **Skill discovery:** Both paths share `LLM.Skills.Load_Skills` and
  `Format_Skills_For_Prompt`.
- **Settings:** Both paths share `LLM.Settings.Load` and `LLM.Auth.Load`.
- **Model registry:** Both paths share `LLM.Model_Registry`.
- **Dispatch:** Both paths share `Coyote_App.Dispatch.Dispatch_Event`. The GUI
  path also calls `Coyote_App.Frontend.GUI.Set_Stats_Summary` on
  `Session_Stats_Event` for the menu-item display; this is a GUI-specific
  extension beyond the abstract interface.

The Plain path is synchronous and does not initialize GTK or use the GUI
queues. It owns its agent session, replays requested history, dispatches native
events, and reads additional prompts from standard input.


---

### 3.7 Memory and Processing Allocation

**Queue bounds:**
- `Coyote_GUI.Updates` — bounded at 8 192 items. Each item is a
  `Coyote_GUI.Update` record (kind discriminant + one Unbounded_String payload).
  The bound was chosen to allow several full streaming turns to be buffered
  without back-pressure while keeping per-session RSS impact below ~1 MB.
- `Coyote_GUI.Prompt_Queue` — bounded at 64 items. Commands are short strings;
  a small bound is sufficient because prompt entry is rate-limited by human
  interaction speed.

**Task stacks:** All tasks use the default GNAT runtime stack size (8 MiB on
Linux x86-64). No task has been observed to approach this limit; no explicit
`Storage_Size` clause is needed.

**libcurl handle per request:** `LLM.HTTP.Post_Stream` creates and destroys
one `CURL` handle per HTTP request. No handle pool is maintained. This avoids
connection-reuse state across retries while keeping the implementation simple.

**Session JSONL file:** Held open for append throughout the session lifetime.
One file descriptor per running `coyote` process. File size is bounded only
by conversation length; no rotation or size cap is applied.

**In-memory history:** `LLM.Types.Message_Vectors.Vector` grows unboundedly
until compaction. Compaction (`LLM.Compaction.Find_Cut_Point`) is triggered
when the estimated token count reaches the configured percentage of the active
model's context window. The default `Threshold_Percent` is 80, with valid
values from 1 through 100. The trigger is evaluated after each completed
model/tool step has been persisted and before another provider request; it does
not wait for the complete user turn.

## 4. Architectural Design

### 4.1 Software Unit Inventory

| Unit | Type | Source files |
|---|---|---|
| `Coyote` | Entry point | `src/coyote.adb` |
| `Coyote_App` | App state + entry procedures | `src/coyote_app.ads/.adb` |
| `Coyote_App.Headless` | Shared Plain/RPC session runner, prompt/result tracking, and monitor shutdown | `src/coyote_app-headless.ads/.adb` |
| `Coyote_App.Worker_Stdout` | Shared two-record subagent result writer | `src/coyote_app-worker_stdout.ads/.adb` |
| `Coyote_App.Dispatch` | Event→frontend dispatch | `src/coyote_app-dispatch.ads/.adb` |
| `Coyote_App.History` | Session replay | `src/coyote_app-history.ads/.adb` |
| `Coyote_Turn_Summaries` | Presentation-neutral completed turn/step metrics snapshot with known/unknown counts; no session or transport dependency | `src/coyote_turn_summaries.ads` |
| `Coyote_App.Utils` | Formatting utilities + UC_* glyphs | `src/coyote_app-utils.ads/.adb` |
| `Coyote_App.Frontend` | Abstract frontend interface | `src/coyote_app-frontend.ads` |
| `Coyote_App.Frontend.GUI` | GTK3 frontend implementation, agents tree, and selected virtual-window presentation | `src/coyote_app-frontend-gui.ads/.adb` |
| `Coyote_App.Frontend.Plain` | Plain-text frontend implementation | `src/coyote_app-frontend-plain.ads/.adb` |
| `Coyote_App.Frontend.RPC` | Headless coordinator RPC frontend with single-reader prompt/control mailboxes for short-lived subagents | `src/coyote_app-frontend-rpc.ads/.adb` |
| `Coyote_App.Agent_Registry` | Live agent-node hierarchy, endpoint classification, and selected-agent routing state | `src/coyote_app-agent_registry.ads/.adb` |
| `Coyote_App.Agent_RPC` | Local bidirectional RPC codec, listener, event routing, and control transport | `src/coyote_app-agent_rpc.ads/.adb` |
| `Coyote_GUI` | GUI root (Update_Kind, Update record) | `src/coyote_gui/coyote_gui.ads` |
| `Coyote_GUI.Updates` | Protected agent→GTK queue | `src/coyote_gui/coyote_gui-updates.ads/.adb` |
| `Coyote_GUI.Prompt_Queue` | Protected GTK→agent queue | `src/coyote_gui/coyote_gui-prompt_queue.ads/.adb` |
| `Coyote_GUI.Conversation_Stack` | Native GTK exchange and step-frame host, update routing, Markdown response lifecycle, local-image request context, tool cards, and reset handling | `src/coyote_gui/coyote_gui-conversation_stack.ads/.adb` |
| `Coyote_GUI.Footer_Group` | Internal GTK height-for-width helper; packs natural-width groups or whole fields in reading order and wraps when the next cell does not fit | `src/coyote_gui/coyote_gui-footer_group.ads/.adb` |
| `Coyote_GUI.Footer_Fields` | Shared GTK caption/value and context-meter cells for the status footer and transcript summaries, the status `Cache reuse rate` meter, and the final-Turn- and Step-summary cache-reuse meters; a context meter appears when used tokens and a positive limit are known, status cache reuse is measured for a known cached count and positive normalized prompt total, and the final Turn and Step summaries measure their frozen recorded same-call pairs | `src/coyote_gui/coyote_gui-footer_fields.ads/.adb` |
| `Coyote_GUI.Response_Table` | Private adaptive GTK realization of native GFM response tables; local horizontal overflow and complete-grid Canvas capture | `src/coyote_gui/coyote_gui-response_table.ads/.adb` |
| `Coyote_GUI.Text_Safety` | Conversation layout, NUL-safe UTF-8 streaming, fresh-iterator appends and boundary task ownership | `src/coyote_gui/coyote_gui-text_safety.ads/.adb` |
| `Coyote_GUI.Transcript_Text_View` | Private GTK text view that follows the viewport width and updates its height after rewrapping | `src/coyote_gui/coyote_gui-transcript_text_view.ads/.adb` |
| `Coyote_GUI.Rich_Text` | Markdown text/image realization with selectable alt-text companion for inline image anchors | `src/coyote_gui/coyote_gui-rich_text.ads/.adb` |
| `Coyote_Image_Loader` | Synchronous local-image URI parsing, root containment, secure traversal, input limits, signature validation, and PNG/JPEG dimension/scaling policy | `src/coyote_image_loader.ads/.adb` |
| `Coyote_Image_Decoder` | Typed private image handles; binds Gdk opaque worker decode results to GTK-main-task adoption | `src/coyote_image_decoder.ads/.adb` |
| `Coyote_Image_IO` | Typed POSIX image-file operations over a minimal C interoperability shim | `src/coyote_image_io.ads/.adb`, `src/coyote_image_io_c.c` |
| `Coyote_Image_Jobs` | Fixed 32-slot job table and two Ada workers; GLib main-loop pump, lazy submit, and termination | `src/coyote_image_jobs.ads/.adb` |
| `Coyote_GUI.Exchange_View` | Deferred; exchange realization is owned by `Conversation_Stack` in this build | Not separate in qualification build |
| `Coyote_GUI.Text_Element` | Deferred; native text-element realization is owned by `Conversation_Stack` in this build | Not separate in qualification build |
| `Coyote_GUI.Tool_Card` | Deferred; native tool-card realization is owned by `Conversation_Stack` in this build | Not separate in qualification build |
| `Coyote_GUI.Math_Element` | Native GTK math element with selectable source fallback | `src/coyote_gui/coyote_gui-math_element.ads/.adb` |
| `Coyote_GUI.Math_Accessibility` | Accessible semantic-tree description for native math elements | `src/coyote_gui/coyote_gui-math_accessibility.ads/.adb` |
| `Coyote_Math.Source` | Source normalization and UTF-8-aware source locations | `src/coyote_math/math_source.ads/.adb` |
| `Coyote_Math.Tokens` | Math token model and lexer | `src/coyote_math/math_tokens.ads/.adb` |
| `Coyote_Math.Macros` | Macro definitions and scoped macro context | `src/coyote_math/math_macros.ads/.adb` |
| `Coyote_Math.Builtin_Macros` | Built-in macro registry | `src/coyote_math/math_builtin_macros.ads/.adb` |
| `Coyote_Math.Expander` | Macro expansion with limits and diagnostics | `src/coyote_math/math_expander.ads/.adb` |
| `Coyote_Math.Syntax` | Parser and syntax tree | `src/coyote_math/math_syntax.ads/.adb` |
| `Coyote_Math.Semantics` | Native semantic tree construction | `src/coyote_math/math_semantics.ads/.adb` |
| `Coyote_Math.Model` | Box/layout model | `src/coyote_math/math_model.ads` |
| `Coyote_Math.Metrics` | Font metrics and layout measurements | `src/coyote_math/math_metrics.ads/.adb` |
| `Coyote_Math.Font_Data` | Bundled font face/resource data | `src/coyote_math/math_font_data.ads/.adb` |
| `Coyote_Math.Symbols` | Native symbol metadata | `src/coyote_math/math_symbols.ads/.adb` |
| `Coyote_Math.Layout` | Math box layout and construct placement | `src/coyote_math/math_layout.ads/.adb` |
| `Coyote_Math.Paths` | Native vector path primitives | `src/coyote_math/math_paths.ads/.adb` |
| `Coyote_Math.Radical_Paths` | Pinned native radical path templates | `src/coyote_math/math_radical_paths.ads/.adb` |
| `Coyote_Math.Stretchy` | Extensible delimiters and stretchy constructs | `src/coyote_math/math_stretchy.ads/.adb` |
| `Coyote_Math.Painter` | Cairo drawing of native math layouts | `src/coyote_math/math_painter.ads/.adb` |
| Core layout node variants | Rule, sized, raised, enclosed, and stretchy construct nodes | `src/coyote_math/math_model.ads` |
| `Coyote_Math.Engine` | Native parsing, expansion, semantics, layout and rendering orchestration | `src/coyote_math/math_engine.ads/.adb` |
| `Coyote_Math.Raster` | Offscreen raster rendering support | `src/coyote_math/math_raster.ads/.adb` |
| `Coyote_Math.Raster_Budget` | Shared retained-raster ledger and bounded raster-retention leases | `src/coyote_math/math_raster_budget.ads/.adb` |
| `Coyote_Math.Text_Shaping` | Native Pango text shaping through worker-local font-map/context state | `src/coyote_math/math_text_shaping.ads/.adb` |
| `Coyote_Math.Work_Control` | Cooperative deadline/cancellation checks at math processing boundaries | `src/coyote_math/math_work_control.ads/.adb` |
| `Coyote_Math.Jobs` | Asynchronous math job execution and completion lifecycle | `src/coyote_math/coyote_math_jobs.ads/.adb` |
| Native math resource lookup | Bundled KaTeX asset discovery | `src/coyote_math/math_resources.ads/.adb` |
| GUI crash diagnostic launcher | Private GDB transcript with all-thread full backtraces; preserves caller cwd and forwards CLI options; no runtime dependency | `tools/capture-gtk-crash.sh` |
| KaTeX data generators | Development generators for metrics, macros, symbols, stretchy constructs, and source-mapped callable inventory | `tools/generate_metrics.py`, `tools/generate_katex_data.py`, `tools/generate_math_macros.py`, `tools/generate_math_symbols.py`, `tools/generate_math_stretchy.py`, `tools/generate_math_functions.py` |
| KaTeX resource/coverage generators | Inventory and coverage mapping for pinned upstream assets | `tools/inventory_katex.cjs`, `tools/map_math_coverage.py` |
| Native math development tooling | Inventory, reference/browser export, differential comparison, source-mapped callable audit, operator probes, fuzz, resource/accessibility checks, and pilot fixtures; partial readiness only, no parity claim | `test/tools/check-math-*.sh`, `test/tools/check-math-*.cjs`, `test/tools/check-math-callables.cjs`, `test/tools/check-math-operators.sh`, `test/tools/export-math-*.cjs`, `test/tools/compare-math-layout.cjs`, `test/tools/math_semantic_compare.cjs`, `test/fixtures/math-compatibility/`, including `callable-probes.json` |
| Native math standalone probes and projects | Ada probes and isolated GPR projects for token, macro, engine, geometry, paths, constructs, semantics, raster, jobs, accessibility, operators and shaping lifecycle | `test/tools/math_*_probe.adb`, `test/native/math_*.gpr`, including `test/native/math_operators.gpr` and `test/native/math_shaping_lifecycle.gpr` |
| Native math shaping-lifecycle check | Focused shaping worker lifecycle probe and its runner | `test/tools/math_shaping_lifecycle_probe.adb`, `test/tools/check-math-shaping-lifecycle.sh` |
| Native math AUnit tests | Registered engine/parser/layout cases; historical frozen full-suite results are regression evidence only, not parity or acceptance; current disposition and open gaps belong in coordinator-owned §11 of `plan/native-math-parity-test-report.md` | `test/src/coyote_math_tests.adb` |
| `Coyote_GUI.Footer_Element` | Deferred; typed footer realization is owned by `Conversation_Stack` in this build | Not separate in qualification build |
| `Coyote_GUI.Tool_Detail_Window` | Modeless co-primary transient tool-call snapshot window with fixed selectable metadata, menus, and a two-pane scrollable arguments/result work area | `src/coyote_gui/coyote_gui-tool_detail_window.ads/.adb` |
| `Coyote_GUI.Session_Stats_Window` | Reusable live session-statistics support window | `src/coyote_gui/coyote_gui-session_stats_window.ads/.adb` |
| `Coyote_GUI.Sandbox_Profile_Window` | Reusable modeless GTK sandbox profile manager with multi-profile drafts, Save-All/Cancel-All, and profile-rule editing | `src/coyote_gui/coyote_gui-sandbox_profile_window.ads/.adb` |
| `Coyote_GUI.Model_Picker` | Reusable modal searchable and sortable model selector returning a typed selection | `src/coyote_gui/coyote_gui-model_picker.ads/.adb` |
| `Coyote_GUI.Providers_Window` | Reusable modeless provider credential manager with Login, Enter/Set Key, Refresh, and Logout actions | `src/coyote_gui/coyote_gui-providers_window.ads/.adb`, test accessors in `src/coyote_gui/coyote_gui-providers_window-testing.ads/.adb`
| `Coyote_GUI.Zoom` | Zoom-level ↔ font-size arithmetic (pure logic) | `src/coyote_gui/coyote_gui-zoom.ads/.adb` |
| `Coyote_GUI.Navigation` | Clamped keyboard viewport navigation policy | `src/coyote_gui/coyote_gui-navigation.ads/.adb` |
| `Coyote_GUI.Mnemonics` | Context-local GTK mnemonic extraction and duplicate-key validation | `src/coyote_gui/coyote_gui-mnemonics.ads/.adb` |
| `Coyote_Utils` | CLI arg resolution, file reading, session prefix stripping, active executable resolution, and POSIX shell quoting | `src/coyote_utils.ads/.adb` |
| `Coyote_Temp_Files` | Secure `/tmp` temporary-file creation and best-effort deletion | `src/coyote_temp_files.ads/.adb` |
| `LLM` | Root package | `src/llm/llm.ads` |
| `LLM.Types` | Message, content block, and usage types | `src/llm/llm-types.ads/.adb` |
| `LLM.Events` | Agent event hierarchy | `src/llm/llm-events.ads` |
| `LLM.SSE` | Server-sent event parser | `src/llm/llm-sse.ads/.adb` |
| `LLM.Settings` | Configuration file loading | `src/llm/llm-settings.ads/.adb` |
| `LLM.Auth` | Auth token loading and saving | `src/llm/llm-auth.ads/.adb` |
| `LLM.Credential_Locks` | Stable Linux cross-process credential locking with cancellable bounded acquisition | `src/llm/llm-credential_locks.ads/.adb` |
| `LLM.Auth.GitHub_Copilot` | Copilot token refresh | `src/llm/llm-auth-github_copilot.ads/.adb` |
| `LLM.Auth.Codex` | OpenAI Codex OAuth credentials, PKCE, JWT account extraction | `src/llm/llm-auth-codex.ads/.adb` |
| `LLM.Auth.Codex.Login` | Browser OAuth login flow with local callback listener | `src/llm/llm-auth-codex-login.ads/.adb` |
| `LLM.Model_Registry` | In-memory model catalogue | `src/llm/llm-model_registry.ads/.adb` |
| `LLM.Providers` | Abstract provider interface | `src/llm/llm-providers.ads` |
| `LLM.HTTP` | libcurl-backed streaming HTTP client; status-aware chunk callback and per-request curl context | `src/llm/llm-http.ads/.adb` |
| `LLM.HTTP.Curl_Binding` | Thin libcurl binding | `src/llm/llm-http-curl_binding.ads/.adb` |
| `LLM.Providers.OpenAI_Completions` | OpenAI Chat Completions wire | `src/llm/llm-providers-openai_completions.ads/.adb` |
| `LLM.Providers.OpenAI_Responses` | OpenAI Responses wire | `src/llm/llm-providers-openai_responses.ads/.adb` |
| `LLM.Providers.Anthropic_Messages` | Anthropic Messages wire | `src/llm/llm-providers-anthropic_messages.ads/.adb` |
| `LLM.Providers.OpenRouter` | OpenRouter adapter | `src/llm/llm-providers-openrouter.ads/.adb` |
| `LLM.Providers.GitHub_Copilot` | Copilot routing provider | `src/llm/llm-providers-github_copilot.ads/.adb` |
| `LLM.Providers.OpenCode_Go` | OpenCode Go routing provider | `src/llm/llm-providers-opencode_go.ads/.adb` |
| `LLM.Providers.Codex` | OpenAI Codex subscription provider (ChatGPT backend) | `src/llm/llm-providers-codex.ads/.adb` |
| `LLM.Providers.Codex.Catalogue` | Live Codex model catalogue with 24-hour disk cache | `src/llm/llm-providers-codex-catalogue.ads/.adb` |
| `LLM.Providers.Ollama` | Ollama base-URL normalization shared by requests and catalogue | `src/llm/llm-providers-ollama.ads/.adb` |
| `LLM.Providers.Ollama.Catalogue` | Live Ollama model catalogue (`/api/tags`, `/api/show`) with 24-hour disk cache | `src/llm/llm-providers-ollama-catalogue.ads/.adb` |
| `LLM.Tools` | Abort_Flag, Pause_Flag, Tool_Descriptor | `src/llm/llm-tools.ads/.adb` |
| `LLM.Tools.Shell` | Built-in shell tool and tracked process-group execution | `src/llm/llm-tools-shell.ads/.adb`; native pipe polling and I/O in `src/coyote_shell_io.c` |
| `LLM.Tools.Sandbox` | Sandbox profiles and bwrap arguments | `src/llm/llm-tools-sandbox.ads/.adb`; native device checks in `src/coyote_sandbox_devices.c` |
| `Coyote_Process_Control` | SIGTERM bridge, shell process-group registry, persistence freeze, and escalation | `src/coyote_process_control.ads/.adb`, `src/coyote_signal_bridge.c/.h` |
| `Coyote_Process_Trees` | Complete chunked `/proc` stat-record reads (64 KiB maximum), parsing, snapshots, breadth-first descendant traversal, and process-group tree signalling | `src/coyote_process_trees.ads/.adb`; native `pid_t` kill/getpgid adapters in `src/coyote_signal_bridge.c/.h` |
| `LLM.Tool_Capture` | Private raw stream archives, metadata, and fork/delete lifecycle | `src/llm/llm-tool_capture.ads/.adb`; native file operations in `src/coyote_tool_archive.c` |
| `LLM.Tools.Temp_File` | Preview threshold and legacy spill helper | `src/llm/llm-tools-temp_file.ads/.adb` |
| `LLM.Skills` | Skill discovery and system prompt formatting | `src/llm/llm-skills.ads/.adb` |
| `LLM.System_Prompt` | System prompt construction and resource rendering | `src/llm/llm-system_prompt.ads/.adb`, `share/coyote/system-prompt.md` |
| `LLM.Compaction` | Context compaction helpers | `src/llm/llm-compaction.ads/.adb` |
| `LLM.Memory` | Memory taxonomy and MEMORY.md discovery | `src/llm/llm-memory.ads/.adb` |
| `LLM.Session_Store` | JSONL session persistence and legacy-field-tolerant loading | `src/llm/llm-session_store.ads/.adb` |
| `LLM.Agent` | Native agentic loop | `src/llm/llm-agent.ads/.adb` |
| `LLM.Steering` | Protected FIFO for text and local image input scoped to an active run | `src/llm/llm-steering.ads/.adb` |
| `Coyote_App.Frontend` | Abstract frontend streaming contract | `src/coyote_app-frontend.ads` |
| `Coyote_App.History` | Persisted session replay with Markdown content handling | `src/coyote_app-history.ads/.adb` |
| `Coyote_Cmark` | Ada binding with scope-owned documents/iterators and copied string accessors | `src/coyote_cmark.ads/.adb` |
| `Coyote_Spawn` | Detached double-fork launch and synchronous exec-status boundary | `src/coyote_spawn.ads/.adb`, `src/coyote_detach_spawn.h`, `src/coyote_detach_spawn.c` |
| `Math_Syntax` | Bounded native Ada math parser and syntax tree | `src/coyote_math/math_syntax.ads/.adb` |
| `Math_Layout` | Common-math layout into glyph, rule, and placement commands | `src/coyote_math/math_layout.ads/.adb` |
| `Math_Metrics` | Bundled math-font metrics and glyph lookup | `src/coyote_math/math_metrics.ads/.adb` |
| `Math_Painter` | Native Cairo glyph/rule painting | `src/coyote_math/math_painter.ads/.adb` |
| `Coyote_Math_Resources` | Executable-relative bundled math-font resources | `src/coyote_math/coyote_math_resources.ads/.adb` |
| `Coyote_Renderer` | Shared GTK text/replay rendering root | `src/coyote_renderer/coyote_renderer.ads` |
| `Coyote_Renderer.Markup` | Direct GFM Markdown-to-Pango converter | `src/coyote_renderer/coyote_renderer-markup.ads/.adb` |
| `Coyote_Renderer.Math` | Markdown math extraction with inline/display delimiters and code protection | `src/coyote_renderer/coyote_renderer-math.ads/.adb` |
| `Coyote_Renderer.Tables` | GTK-independent GFM table extraction and metadata model | `src/coyote_renderer/coyote_renderer-tables.ads/.adb` |
| `Coyote_Renderer.Session_View` | Read-only session replay renderer | `src/coyote_renderer/coyote_renderer-session_view.ads/.adb` |
| `Coyote_Notify` | Ada binding to libnotify desktop notifications; private Ada imports own notification lifecycle and resource policy | `src/coyote_notify.ads/.adb` |
| `Coyote_Dictation_Capture` | Worker-owned SDL2 input lifecycle and bounded in-memory WAV; C owns SDL capture structs and the audio callback | `src/coyote_dictation_capture.ads/.adb`, `src/coyote_dictation_capture_c.c` |
| Native dictation capture harness | Fake SDL device, clock, callback and teardown checks; no microphone or network | `test/native/dictation_capture_test.adb`, `test/native/dictation_capture_fake_sdl.c`, `test/tools/check-dictation-capture.sh` |
| Dictation worker harness | Runs the real worker with fake SDL and loopback HTTP, checking strict routing and exact WAV uploads at chunk boundaries and near the capture limit | `test/tools/dictation_worker_test.adb`, `test/tools/check-dictation-worker.py` |
| `LLM.Transcription` | Public OpenRouter speech catalog, optional ZDR-route eligibility, provider display names and explicit-unit pricing; one-shot WAV transcription with fixed-size Base64 scratch buffers and a pre-reserved heap result | `src/llm/llm-transcription.ads/.adb` |
| `Coyote_Dictation_Jobs` | Single background capture/transcription worker, synchronized upload authorization and cancellation | `src/coyote_dictation_jobs.ads/.adb` |
| `Coyote_GUI.Dictation_Settings` | Opt-in searchable speech-model/provider/price table, default-on ZDR policy, and atomic per-user preference persistence | `src/coyote_gui/coyote_gui-dictation_settings.ads/.adb` |
| `Coyote_GUI.Notification_Policy` | Completion-notification eligibility and update-routing policy | `src/coyote_gui/coyote_gui-notification_policy.ads/.adb` |
| `Coyote_GUI.Markdown_Links` | Link-tagged GTK text ranges and validated xdg-open activation | `src/coyote_gui/coyote_gui-markdown_links.ads/.adb` |
| `Session_Lister` | Session listing for coyote_list_sessions | `src/session_lister.ads/.adb` |
| `Test_Suites` | Root AUnit suite composer | `test/src/test_suites.ads/.adb` |
| `Test_Core_Suite` | Core test-domain suite composer | `test/src/test_core_suite.ads/.adb` |
| `Test_LLM_Suite` | LLM/provider test-domain suite composer | `test/src/test_llm_suite.ads/.adb` |
| `Test_SQC_Suite` | SQC test-domain suite composer | `test/src/test_sqc_suite.ads/.adb` |
| `Test_GUI_Suite` | GUI test-domain suite composer | `test/src/test_gui_suite.ads/.adb` |
| `Coyote_GUI_Tool_Detail_Window_Tests` | Display-backed split-pane tool inspector, snapshot, arguments, menu, and fallback regressions | `test/src/coyote_gui_tool_detail_window_tests.ads/.adb` |
| `Test_Integration_Suite` | Optional subprocess integration suite composer | `test/src/test_integration_suite.ads/.adb` |
| `Test_Process_Control_Suite` | Final process-control test-domain suite | `test/src/test_process_control_suite.ads/.adb` |
| `Coyote_Process_Control_Tests` | Process-tree parser, complete-record reader, snapshot and nested-group signalling tests | `test/src/coyote_process_control_tests.ads/.adb` |
| `Coyote_Signal_Shutdown_Tests` | Isolated Ada SIGTERM grace and second-signal escalation tests | `test/src/coyote_signal_shutdown_tests.ads/.adb` |
| `Signal_Shutdown_Worker` | Subprocess worker for isolated first/second SIGTERM shutdown lifecycle tests | `test/tools/signal_shutdown_worker.adb` |
| Native signal-bridge harness | Isolated signal bridge handler, rollback/retry, and descriptor checks; strict and sanitizer script | `test/native/signal_bridge_test.c`, `test/tools/check-signal-bridge.sh` |
| `LLM_Auth_Concurrency_Tests` | Cross-process auth locking and credential-store concurrency tests | `test/src/llm_auth_concurrency_tests.ads/.adb` |
| `Auth_Test_Worker` | Subprocess helper for credential-lock and auth concurrency tests | `test/tools/auth_test_worker.adb` |
| GTK interaction harness | Isolated conversation interaction worker, bounded runner and offline process-containment self-test | `test/tools/gtk_interaction_worker.adb`, `test/tools/check-gtk-interactions.py`, `test/tools/check-gtk-interaction-runner.py` |
| Subagent thinking regression | Real child requests against a loopback provider and matching session headers | `test/tools/check-subagent-thinking.py` |
| `Help_Test_Worker` | Isolated real Help launcher and parent-environment assertions | `test/tools/help_test_worker.adb` |
| `Coyote_App.Frontend.GUI.Help_Tests` | Display-backed Help menu and viewer-independent Product Information widget checks | `test/src/coyote_app-frontend-gui-help_tests.ads/.adb` |
| Help qualification scripts | Bounded fake-Yelp launch matrix and repeatable AUnit/Mallard/CLI workflow | `test/tools/check-help-launch.sh`, `test/check-help.sh` |
| `*_Tests.Suite` | Leaf AUnit fixture suite functions (current retained fixtures) | `test/src/*_tests.ads/.adb` |

**Canvas allocation (PCR-130/131).** The accepted target remains
[SDD-CANVAS §2](coyote-canvas-design.md#2-units-and-execution).

| Unit | Initial implementation or planned allocation |
|---|---|
| `Coyote_CLI` (`src/coyote_cli.ads/.adb`) | Dispatches subcommands before launcher initialization. `session list` uses `Session_Lister.Print_TSV`; `canvas add` uploads an authorized, ordered byte batch; `canvas reclaim` inspects or removes unreferenced storage for one UUID. Neither starts a frontend. |
| `Coyote_Canvas` (`src/coyote_canvas.ads`) | Namespace for widget-independent Canvas primitives. |
| `Coyote_Canvas.Document` (`src/coyote_canvas-document.ads/.adb`) | Half-open crop rectangles, pointer/numeric geometry and mapping to source extents. |
| `Coyote_Canvas.Revisions` (`src/coyote_canvas-revisions.ads/.adb`) | Bounded in-memory revision tree, blank Originals, crop extents and per-draft edit history. |
| `Coyote_Canvas.Images` (`src/coyote_canvas-images.ads/.adb`) | Checked native RGBA row copy. |
| `Coyote_Canvas.Composite` (`src/coyote_canvas-composite.ads/.adb`, `src/coyote_canvas_composite_c.c`) | Widget-independent cropped RGBA composition, premultiplied display conversion, and bounded PNG encoding. |
| `Coyote_Canvas.Ink` (`src/coyote_canvas-ink.ads/.adb`) | Shared stroke geometry for stored and transient ink. |
| `Coyote_Canvas_Composite_Tests` (`test/src/coyote_canvas_composite_tests.ads/.adb`) | Pixel/PNG, crop/history, partial-alpha, invalid-input, and output-limit tests. |
| `Coyote_Canvas.Rasters` (`src/coyote_canvas-rasters.ads/.adb`) | Bounded native-size PNG/JPEG preflight and decode through `Coyote_Image_Decoder`; no Markdown thumbnail policy. |
| `Coyote_Canvas.SVG` (`src/coyote_canvas-svg.ads/.adb`, `src/coyote_canvas_svg_c.c`) | Bounded static UTF-8 SVG preflight with libxml2 and one-time RGBA rasterization with librsvg/Cairo. |
| `Coyote_GUI.Canvas_Import_Jobs` (`src/coyote_gui/coyote_gui-canvas_import_jobs.ads/.adb`) | Bounded regular-file batches, clipboard decode, and validated PNG/JPEG tool-result import on one worker; all-or-nothing GTK-main-task completion. |
| `Coyote_GUI.Canvas_Recovery_Jobs` (`src/coyote_gui/coyote_gui-canvas_recovery_jobs.ads/.adb`) | One background recovery job per Canvas; binds each job to the resolved session, transfers validated loads and an exclusive Canvas lease, and saves owned snapshots without accessing GTK. |
| `Coyote_Canvas.Import_Service` (`src/coyote_canvas-import_service.ads/.adb`, `src/coyote_canvas_import_c.c`) | Private same-user Unix socket, per-binding capability, bounded file intake, and receipt lookup by request ID. |
| `Coyote_Canvas.Revisions.Recovery` (`src/coyote_canvas-revisions-recovery.ads/.adb`) | Versioned metadata codec; extract a fork subset with stable IDs, ancestry, and independent stroke storage. |
| `Coyote_Canvas.Store` (`src/coyote_canvas-store.ads/.adb`, `src/coyote_canvas_store_c.c`) | Bounded private transport, exclusive GTK editor lease, fork sidecar reservation, checked nonrecursive removal, and reclamation inventory. |
| `Coyote_Session_Transactions` (`src/coyote_session_transactions.ads/.adb`, `src/coyote_canvas_store_c.c`) | Shared filesystem guard for Canvas commits and JSONL mutations; private staging, no-replace publication for new logs, checked replacement for migration, and explicit directory-sync outcomes. |
| `Coyote_Canvas.Store.Workspaces` (`src/coyote_canvas-store-workspaces.ads/.adb`) | Publish and recover mixed flat RGBA and tiled Originals; verify and copy selected assets for fork and protect the exact live filenames during reclaim. |
| `Coyote_Canvas.Tiles` (`src/coyote_canvas-tiles.ads/.adb`, `src/coyote_canvas_tiles.h`, `src/coyote_canvas_tiles.c`, `src/coyote_canvas_tile_decode.c`) | Bounded scanline PNG/JPEG decoding to a versioned disk tile file; checked descriptor reads of packed native RGBA tiles. Used by durable GTK file imports and workspace recovery. |
| `Coyote_Canvas.Tile_Render` (`src/coyote_canvas-tile_render.ads/.adb`) | Read and compose a bounded source-coordinate region of an immutable tiled Original. |
| `Coyote_GUI.Canvas_Tile_Views` (`src/coyote_gui/coyote_gui-canvas_tile_views.ads/.adb`) | Build reusable temporary tile levels and render bounded, scale-selected viewport regions on a worker without GTK access. |
| `Coyote_Canvas_Recovery_Tests` (`test/src/coyote_canvas_recovery_tests.ads/.adb`) | Exact raster and revision round trips, invalid-input rollback, and private sidecar behavior. |
| Native Canvas tile-I/O tests (`test/native/canvas_tiles_test.c`, `test/tools/check-canvas-tiles.sh`) | Codec, edge tile, resource and rollback checks; `--large` exercises a 20,000 × 20,000 PNG under a 128 MiB address-space cap. |
| `Coyote_GUI.Canvas` (`src/coyote_gui/coyote_gui-canvas.ads/.adb`) | Modeless workspace, tree, cached cropped composite display, transient Cairo ink, GDK input, crop, local raster imports, and request invalidation; composition, attachment freezing, and display-cache misses run on GTK. |
| `LLM.User_Images` (`src/llm/llm-user_images.ads/.adb`) | Native PNG block validation, ordered references, wire budgets, and v3 JSON encoding/decoding. |
| `Coyote_App.Frontend` (`src/coyote_app-frontend.ads/.adb`) | Shared frontend contract; non-GTK presentation describes typed attachments without uploading or displaying extra images. |
| Canvas reclamation regression | `test/tools/check-canvas-reclaim.py` exercises CLI inspection and apply in disposable session directories; `test/src/coyote_canvas_recovery_tests.adb` checks guarded restore. |
| Executable path regression worker | `test/src/executable_path_worker.adb` checks that the startup executable path remains usable after atomic replacement and becomes unavailable after removal. |
| Session publication fault harness | `test/tools/session_publication_worker.adb`, `test/native/session_publication_fsync.c`, `test/tools/check-session-publication.py` exercise new headers, typed forks, and migration with controlled ancestor-, file-, and directory-sync failures and concurrent first use. |
| Canvas Help topics | `share/help/C/coyote/canvas*.page` and `keyboard-shortcuts.page`: installed Mallard guide, editing and revision tasks, and Canvas shortcuts. |
| Canvas workspace regression | `test/src/coyote_canvas_revisions_tests.ads/.adb`, `test/src/coyote_canvas_raster_tests.ads/.adb`, `test/src/coyote_canvas_svg_tests.ads/.adb`, and the display-backed Canvas cases in `test/src/coyote_app_frontend_gui_tests.adb`. |
| `Coyote_Canvas_Tests`, CLI integration harness | `test/src/coyote_canvas_tests.ads/.adb`, `test/tools/check-canvas-cli.py`; focused geometry, pixel and CLI regression. |

### 4.2 Static Relationships

The dependency hierarchy flows from the application entry points down through
three layers:

```
[Entry points]
  Coyote (coyote.adb)
  Coyote_List_Sessions (tools/coyote_list_sessions.adb)
        │
        ▼
[Application orchestration]
  Coyote_App ─────► Coyote_App.Frontend (abstract)
  Coyote_App.Dispatch ──► Coyote_App.Frontend'Class
  Coyote_App.History  ──► LLM.Session_Store, Coyote_App.Frontend'Class
  Coyote_App.Utils
        │
        ├─► Coyote_App.Frontend.GUI ──► Coyote_GUI.Conversation_Stack,
        │                                  Coyote_GUI.Tool_Detail_Window,
        │                                  Coyote_GUI.Session_Stats_Window,
        │                                  Coyote_GUI.Math_Element,
        │                                  Coyote_GUI.Updates,
        │                                  Coyote_GUI.Prompt_Queue
        └─► Coyote_App.Frontend.Plain
        │
        ▼
[Agent layer]
  LLM.Agent ──► LLM.Providers'Class, LLM.Tools, LLM.Compaction,
                LLM.Session_Store, LLM.Model_Registry, LLM.Skills,
                LLM.Memory, LLM.System_Prompt, LLM.Types, LLM.Events
        │
        ▼
[Provider layer]
  LLM.Providers.OpenAI_Completions ──► LLM.HTTP, LLM.SSE, LLM.Types
  LLM.Providers.OpenAI_Responses   ──► LLM.HTTP, LLM.SSE, LLM.Types
  LLM.Providers.Anthropic_Messages ──► LLM.HTTP, LLM.SSE, LLM.Types
  LLM.Providers.OpenRouter         ──► LLM.Providers.OpenAI_Responses
  LLM.Providers.GitHub_Copilot     ──► LLM.Providers.OpenAI_Completions,
                                        LLM.Providers.Anthropic_Messages,
                                        LLM.Auth.GitHub_Copilot
  LLM.Providers.OpenCode_Go        ──► LLM.Providers.OpenAI_Completions,
                                        LLM.Providers.Anthropic_Messages
  LLM.Providers.Codex              ──► LLM.Providers.OpenAI_Responses,
                                        LLM.Auth.Codex
        │
        ▼
[Infrastructure layer]
  LLM.HTTP ──► LLM.HTTP.Curl_Binding (libcurl C binding)
  LLM.SSE  (pure parser, no external dependencies)
  Coyote_Cmark ──► libcmark-gfm and coyote_cmark_c.c (constants, GFM parsing, and table metadata only; Ada normalizes null string results and preserves borrowed pointers)
  Coyote_Renderer.Tables ──► Coyote_Cmark
  Coyote_Renderer.Math ──► Coyote_Cmark
  Coyote_GUI.Math_Element ──► Math_Syntax, Layout, Metrics, Painter,
                               Math_Resources
  Coyote_GUI.Conversation_Stack ──► Coyote_Renderer.Markup,
                                      Coyote_Renderer.Tables,
                                      Coyote_Renderer.Math,
                                      Coyote_GUI.Math_Element,
                                      Coyote_GUI.Updates,
                                      Coyote_GUI.Prompt_Queue
  LLM.Transcription ──► LLM.HTTP, LLM.Settings, GNATCOLL.JSON
  Coyote_Dictation_Jobs ──► Coyote_Dictation_Capture, LLM.Transcription
  Coyote_App.Frontend.GUI ──► Coyote_Dictation_Jobs,
                                Coyote_GUI.Dictation_Settings
  Coyote_Dictation_Capture ──► SDL2 (direct Ada imports; native callback/PCM shim)
  Coyote_Notify ──► libnotify (private Ada imports; lifecycle/resource policy in Ada)
  Coyote_Process_Control ──► Coyote_Process_Trees (Ada process snapshot/parser/BFS/signalling; native pid_t kill/getpgid adapters)
  LLM.HTTP ──► LLM.HTTP.Curl_Binding ──► fixed-signature timeout wrappers in thin_curl.c
```

### 4.3 Historical Acme Path Concept of Execution (retired)

```
[startup]
  Coyote.main
    → parse CLI args
    → detect frontend (Acme)
    → Coyote_App.Run(Opts)

[Coyote_App.Run]
  → create App_State (protected)
  → create Acme_Win frontend
  → spawn Agent_Task
  → spawn Acme_Event_Task   (reads /winid/event via 9P)
  → spawn Plumb_Model_Task    (reads /coyote-model plumb port)
  → spawn Plumb_Thinking_Task (reads /coyote-thinking plumb port)
  → spawn Plumb_Fork_Task     (reads /coyote-fork plumb port)
  → spawn Plumb_Sandbox_Task  (reads /coyote-sandbox plumb port)
  → main task blocks on App_State.Wait_Shutdown

[Agent_Task loop]
  → LLM.Agent.Create(S, ...)   ; load settings, populate model registry
  → loop:
      prompt ← Frontend.Read_Prompt    ; blocks on Acme_Event_Task signal
      LLM.Agent.Run_Prompt(S, prompt, On_Event => Dispatch_Event'Access)
        → build system prompt (skills, settings)
        → build request JSON
        → LLM.HTTP.Post_Stream → SSE → provider events
        → On_Event called for each event (synchronous)
        → if tool_use: execute tool, append result, repeat LLM call
        → persist each turn to JSONL
      if App_State.Was_Aborted: exit loop

[Acme_Event_Task]
  → reads event file in /winid/event
  → "Send" button-2 → writes prompt to App_State, signals Agent_Task
  → "Continue" button-2 → enqueues "Continue." prompt, resumes agentic loop
  → "Stop" button-2 → sets Abort_Flag in LLM.Tools
  → other commands → handled inline or forwarded to Agent_Task via App_State
```

### 4.4 Dynamic Relationships — GUI Path Concept of Execution

```
[startup]
  Coyote.main
    → parse CLI args
    → detect frontend (GUI)
    → Coyote_App.Run_GUI(Opts)

[Coyote_App.Run_GUI]
  → Gtk.Main.Init
  → Frontend.GUI.Create (registers `$BASE/share/icons`, then builds
    GtkApplicationWindow)
  → spawn Agent_Task
  → Gtk.Main.Main (blocks main task on GTK event loop)

[Agent_Task loop]
  → LLM.Agent.Create(S, ...)
  → loop:
      prompt ← Frontend.Read_Prompt
           → blocks on Coyote_GUI.Prompt_Queue.Dequeue
      if prompt starts with ':' → Execute_GUI_Command
      else LLM.Agent.Run_Prompt(S, prompt, On_Event => Dispatch_Event'Access)
           → On_Event → Dispatch_Event
                → Coyote_GUI.Updates.Enqueue(update)
           → GTK idle callback drains Updates queue
                → Coyote_App.Frontend.GUI routes updates to
                  Coyote_GUI.Conversation_Stack
                → the native stack performs all GTK operations on the GTK main
                  task

[GTK callbacks]
  → Send button / Return or keypad Enter → Coyote_GUI.Prompt_Queue.Enqueue(prompt_text)
       (Ctrl+Return is an explicit Send accelerator; Shift+Return and
        Alt+Return remain newline-capable text editing)
  → Stop menu → LLM.Tools.Abort_Flag.Set
  → Compact / Pause / Resume menu → Coyote_GUI.Prompt_Queue.Enqueue(":compact" etc.)
  → Options → Preferences... → GTK dialog edits persistent defaults and
      completion-notification preference
      → Coyote_GUI.Prompt_Queue.Enqueue(Set_Preferences payload)
      → Agent_Task persists settings and updates the current GUI on success

[completion]
  → Agent_End_Event (non-aborted interactive GUI run)
  → Session_Stats_Event
  → final turn footer update
  → Completion_Notification update
  → GTK main task checks Gtk.Window.Is_Active
  → Coyote_Notify calls libnotify only when the window is inactive
```

**Coordinator endpoint rotation and reset ordering:** `Service.Rotate` prepares
an endpoint unique to the replacement session. For each connected old worker it
requests best-effort `Shutdown` with nonblocking writes; it does not wait for
a non-reading peer or force-kill worker processes. It
then closes the old listener and connections, advances the service generation,
and starts accepting on the new endpoint. The rotation callback enqueues a
`Reset_Agents` marker before polling newly accepted connections. The GTK event
drain applies that marker by clearing prior rows, nested records, and retained
agent histories and selecting the root in Ready. Frames already queued from an
old generation are fenced and discarded; children inheriting the old endpoint
cannot connect to the fresh session.

If binding the replacement endpoint fails after the new durable session has
been loaded, the GUI calls `Detach`: it requests best-effort shutdown from
connected workers, closes the old listener and connections, and commits the
agent reset with a warning that RPC is disabled. The service task remains alive
so a later `Rotate` can recover by binding a fresh endpoint. Neither `Rotate`
nor `Detach` performs a process-wide kill. Session files remain untouched by
agent reset.

**Implemented virtual-agent-window flow:**

```
[coordinator GUI]
  → create the agents tree and local RPC listener
  → register the main agent as the root virtual window
  → launch a coordinator-launched --subagent with runtime agent identity
  → receive the child's structured events through bidirectional RPC
  → update that agent's retained conversation state and tree-row status
  → when the user selects a live node, route prompts and agent controls to it
  → retain completed, aborted, failed, or disconnected nodes for review only
    while their originating session remains the active coordinator session

[successful GUI New Session, session Switch, or in-place Fork replacement]
  → rotate the coordinator RPC endpoint and enqueue Reset_Agents before
    polling connections on the new listener
  → apply the unfiltered GTK conversation reset marker
  → discard prior worker rows, nested records, and all in-memory agent histories
  → reselect the root agent in Ready state
  → bootstrap/replay the root session into the cleared conversation view
  → retain the already-saved JSONL files unchanged

[headless subagent]
  → use the RPC frontend when coordinator channel context is supplied
  → process the initial prompt and active steering messages
  → publish streaming conversation and lifecycle events
  → emit its final response and exit after the existing one-shot lifecycle
```

Text Send to an active main agent or subagent uses the same protected
`LLM.Steering` inbox. The GTK root submits locally; an RPC worker accepts the
`Steer` command and reports `steerResult` events with the command request ID
and `queued`, `applied`, or `rejected` status. The agent task adds queued text
as user input after any in-flight model request and its tool batch, after
Resume when paused, and before building the next model request. A normal
final answer atomically drains the inbox or closes intake: a pending steer
continues the same run, otherwise a one-shot worker exits immediately. Drafts
are associated with their target and receipt; a rejected draft is retained in
the composer or recoverable from the target conversation. Steering in a saved
user message carries optional `steering: true` metadata for replay and Fork.

The agents tree is a presentation-level virtual window manager. It
retains independent process and session state for each subagent without
merging conversations or keeping subagent processes alive after completion.
The selected node is the driver's-seat target: prompts and applicable agent
controls are routed to that live process. A completed or exited node remains
selectable for inspection but cannot receive a new prompt.

### 4.5 Design Decisions Affecting Multiple Units

**Decision D-001: Frontend abstraction at event granularity, not text granularity.**
The `Frontend'Class` interface operates at the level of structured events
(Begin_Tool, End_Tool, Begin_Thinking, etc.) rather than raw character
streams. This allows the GUI to maintain typed widget state while the Plain
frontend formats the same event stream as line-oriented UTF-8 text. *Rationale:
A text-only interface would force the GUI to re-parse event semantics from
rendered text, which is fragile and lossy.*

**Decision D-002: On_Event callback invoked synchronously in the agent task.**
`Run_Prompt` calls `On_Event` in the same task that called `Run_Prompt`. The
callback must not block. The GUI agent task uses the protected Updates queue to
cross to the GTK main task; the Plain runner consumes events synchronously.
*Rationale: A single callback path avoids duplicated event translation while
keeping GTK operations on the GTK main task.*
**Decision D-003: Routing providers delegate to wire-format providers.**
GitHub Copilot and OpenCode Go each support multiple wire formats (OpenAI
Chat Completions and Anthropic). These are implemented as *routing
providers* that inspect the model ID, construct the appropriate delegate
(`OpenAI_Completions.Provider` or `Anthropic_Messages.Provider`), and
forward the request. OpenRouter delegates to `OpenAI_Responses.Provider`.
Native OpenAI and Ollama use `OpenAI_Responses.Provider` directly
(Ollama requires server v0.13.3+ `/v1/responses`; the wire is the
non-stateful subset with the `store`/`include` extras disabled).
Completions remains the compatibility wire for Copilot and OpenCode Go.
*Rationale: Avoids duplicating SSE parsing and JSON construction; adds a
new wire format by adding one package, not by modifying all routing
providers. Completions is not replaced in place because existing backends
still speak `/chat/completions`.*

**Decision D-004: Session JSONL appended per message, not written at turn end.**
Each message (user, assistant, tool result) is appended to the JSONL file
immediately after it is added to the in-memory history, not batched at turn
end. *Rationale: Minimises data loss if the process is killed mid-turn; the
session file always contains the most recently completed state.*

**Decision D-005: Compaction implemented as a one-shot summarisation request.**
The in-memory history is replaced atomically: a single LLM call returns a
structured summary, then `Run_Prompt` splices it into the history in one
operation. *Rationale: A streaming compaction would require synchronising
partial history states; a one-shot call keeps the history-replacement logic
simple and auditable.*

---

## 5. Detailed Design

### 5.1 `Coyote` (entry point)

**Subcommand dispatch:** `Coyote_CLI` dispatches `session list`, `canvas add`, and `canvas reclaim`
before launcher/frontend initialization. `canvas add` authenticates before
opening operands; ordinary launcher startup clears inherited Canvas authority.
Existing invocations use the path below. Grammar and authority are in
[SDD-CANVAS §3](coyote-canvas-design.md#3-cli-and-local-import-protocol).

**Physical-window launch:** The GUI `Fork` action and `File → New Window`
launches use the active executable with explicit `--frontend gui` and the
internal `--physical-window` marker. Fork adds `--session <UUID>` and a
window label, while New Window starts a fresh session. Both launches pass the
current working directory to the detached-spawn wrapper and omit
`--subagent`, so they create independent interactive GTK processes rather
than coordinator virtual agents. The entry point clears inherited RPC,
agent-runtime, session-lineage, no-session, recursion-depth, coordinator
thinking, and subagent runtime override variables for physical windows before
frontend and session initialization. In particular it clears
`COYOTE_THINKING_LEVEL`, `COYOTE_SUBAGENT_MODEL`, and
`COYOTE_SUBAGENT_THINKING_LEVEL`.

**Purpose:** CLI argument parsing and GUI/Plain frontend selection.

**Inputs:** `Ada.Command_Line.Argument_Count` / `Argument`; environment
variables `$DISPLAY`, `$WAYLAND_DISPLAY`, `COYOTE_FRONTEND`,
`COYOTE_NO_SESSION`, `COYOTE_SESSION_ID`, `COYOTE_PARENT_SESSION`,
`COYOTE_OPENROUTER_SESSION_ID`, `COYOTE_THINKING_LEVEL`,
`COYOTE_RECURSION_DEPTH`.

**Outputs:** `Coyote_App.Options` record passed to `Coyote_App.Plain.Run` or
`Coyote_App.Run_GUI`. Ordinary explicitly separate GUI windows may propagate
`COYOTE_FRONTEND=gui`; coordinator-launched `--subagent` processes use the
headless RPC frontend instead.

**Control flow:**
1. Parse arguments sequentially. Each recognised flag sets the corresponding
   field in `Opts`. Unknown arguments trigger `Put_Line (Standard_Error, ...)`.
2. Before frontend, session, or provider startup, load `maxRecursionDepth`
   (default 1) and parse the inherited `COYOTE_RECURSION_DEPTH` (default 0).
   Increment only for `--subagent`; reject an incremented value above the
   maximum, or malformed inherited text, through `Bad_Arg_Error`. Export the
   resulting depth for descendants. Ordinary coyote processes preserve the
   inherited value; forks and New Window processes do not add a level because
   they do not use `--subagent`.
2a. If `$COYOTE_THINKING_LEVEL` is set, `Coyote_App.Run` inherits the
    parent's thinking level, overriding the `defaultThinkingLevel` from
    `settings.json`.
2. If `$COYOTE_NO_SESSION` is set, force `Opts.No_Session := True`.
3. If `--session UUID` was given and the session's working directory exists,
   call `Ada.Directories.Set_Directory`.
4. Evaluate the frontend selection rules: explicit `--frontend gui|plain`
   wins; otherwise select Plain for non-subagent one-shot runs, GUI when a
   display or `COYOTE_FRONTEND=gui` is present, and Plain otherwise.
5. Propagate GUI context only to ordinary child processes that are intended to have their own physical GUI window. Pass the coordinator RPC channel and runtime agent identities to coordinator-launched subagents.
6. Dispatch to `Coyote_App.Plain.Run` for Plain or `Coyote_App.Run_GUI` for GUI.

**Error handling:** `Coyote_Utils.Bad_Arg_Error` is caught at the outermost
level; error message goes to stderr; exit status is set to Failure.

---

### 5.2 `Coyote_App` (App_State and Run_GUI)

**Purpose:** Application lifecycle management; inter-task shared state.

**`App_State` protected type:**
All fields are protected by Ada's monitor semantics. Key fields:
- `Session_Id`, `Current_Model`, `Current_Thinking` — identity and model state
- `Is_Streaming`, `Is_Compacting`, `Was_Aborted` — agent loop phase flags
- `Is_Paused`, `Is_Pause_Armed` — pause/resume handshake
- `Turn_Count`, `Turn_Cost_Dmil`, `Session_Cost_Dmil` — statistics accumulators
- `Context_Window` — set by Model_Select_Event; used for compaction threshold
- `Context_Tokens` — canonical prompt-context occupancy, excluding generated
  output; refreshed after provider messages, tool batches, compaction, and
  session replay.  The status text and GUI fill indicator consume this same
  state.

**`Run_GUI` procedure:** Calls `Gtk.Main.Init`, creates the GUI frontend,
spawns `Agent_Task`, then calls `Gtk.Main.Main`. GUI creation registers the
executable-relative icon search path before assigning the `coyote` themed icon
to any window or dialog.

---

### 5.3 `Coyote_App.Dispatch`

**Purpose:** Maps each `LLM.Events.Agent_Event'Class` value to the appropriate
`Frontend'Class` primitive calls. Shared by the GUI and Plain execution paths.

**Interface:** Single public procedure `Dispatch_Event` taking an
`Agent_Event'Class` value and an `Instance'Class` access.

**Dispatch table (abridged):**

| Event type | Frontend calls |
|---|---|
| `Agent_Start_Event` | `Set_Mode (Running)` |
| `Agent_End_Event` | `Set_Mode (Idle)`; `Append_Notice` if aborted |
| `Message_Update_Event` / `Text_Delta` | `Append_Text` |
| `Message_Update_Event` / `Text_End` | `End_Text_Block` |
| `Message_Update_Event` / `Thinking_Delta` | `Append_Thinking` |
| `Tool_Execution_Start_Event` | `Begin_Tool`; creates a queued card with a captured detail snapshot |
| `Tool_Execution_Running_Event` | `Set_Tool_Status (Running)` when the worker actually starts; queued cards remain queued until this event |
| `Tool_Execution_End_Event` | `End_Tool`; completes the captured detail payload with success, error, timeout, or cancellation; on the last successful tool in a `toolUse` batch: `Append_Turn_Footer` and `Append_Fork_Action`; on a cancelled batch: `End_Step` without footer/action |
| `Message_End_Event` | record stats in App_State |
| `Session_Stats_Event` | `Append_Turn_Footer` (full-turn display) then `Append_Fork_Action` (full-turn); GUI: typed `Set_Stats_Summary` snapshot |
| `Model_Select_Event` | `Append_Notice (Info, ...)` |
| `Auto_Retry_Start_Event` | `Append_Notice (Warning, ...)` |
| `Auto_Compaction_Start/End_Event` | `Append_Notice (Info/Warning, ...)` |
| `Agent_Paused_Event` | `Set_Mode (Paused)` |
| `Agent_Resumed_Event` | `Set_Mode (Running)` |

**Status publication:** `Coyote_App.Dispatch.Publish_Status` builds one
`Coyote_GUI.Status_Snapshot` from `App_State` (current model, thinking level,
sandbox profile, working directory, session identifier, tools completed and
tools running, and the latest qualifying call's known cache-read count and
normalized prompt input) and calls `Set_Status_Snapshot` with the lifecycle
word instead of the former string-only `Set_Status`. The dispatch site also
passes the same text through `Format_Status` as `Plain_Text`; the base
frontend's `Set_Status_Snapshot` default ignores the typed payload and
dispatches that line to the concrete `Set_Status`, so Plain output is
unchanged. GUI status therefore reaches the frontend as typed per-agent
state, while context occupancy continues to arrive separately as
`Set_Context_Progress` from `Context_Update_Event`. `Set_Status` remains the
primitive for notices that carry no snapshot.

**Tool-batch boundaries:** After the last tool result in a `toolUse` batch, the
GUI step is finalized. Successful batches receive `Append_Turn_Footer` and
`Append_Fork_Action`; cancelled batches receive `End_Step` only, preserving a
separate frame for subsequent assistant output without implying a normal
checkpoint. The step counter is maintained in `App_State` alongside
`Turn_Count`.

**Turn-footer data:** `Append_Turn_Footer` carries an optional
`Coyote_Turn_Summaries.Snapshot` alongside the legacy display text and
summary. Live dispatch marks a context, output, or cost count measured only
when the corresponding `App_State` value is positive, because `App_State`
cannot distinguish an observed zero from its default; a zero therefore
remains unknown for those counters. The cache pair instead carries its own
known flag, so a measured zero is preserved. Step footers report session cost
as unknown because it is refreshed only at the final footer. Final and Step
summaries may also carry the same-call cached prefix-read count and
normalized recorded input total. The final turn uses its final model call; a
Step uses the model call that initiated its tool batch. The RPC footer
`metrics` object encodes the pair as `cacheRead` and `cacheInputTokens` for
both kinds. They travel as a valid pair, so a measured zero read is
representable and an absent or invalid pair is omitted. The RPC frontend adds
an optional `metrics` object when typed data is available: known counts
(`contextTokens`, `contextWindow`, `outputTokens`, `turnCostDmil`, and
`sessionCostDmil`), including measured zeros, are emitted; unknown counts are
omitted; `modelText` and `stopReasonText` are included. No `metrics` object
is emitted for unavailable data, so legacy `text`/`summary`/`kind` payloads
and consumers are unchanged. These optional fields add no record kind or
required session field and do not change the JSONL schema. Step-footer
timing and Plain output are also unchanged.

---

### 5.3.5 Thinking-text buffering and collapsing

**Problem:** SSE streaming from LLM providers delivers thinking tokens as short
chunks (1–5 words) with leading/trailing newlines and internal line breaks.
Naive per-chunk rendering produces illegible fragmented output:
```
│ The
│  user
│  wants me
```
instead of flowing prose:
```
│ The user wants me to…
```

**Solution (PCR-022 resolution, 2026-06-07; revised PCR-039, 2026-06-27):**
The GUI and Plain frontends buffer thinking deltas between `Begin_Thinking`
and `End_Thinking`, collapse the accumulated text, and emit flowing prose on
flush. This avoids fragmented token-by-token display.

**Collapsing algorithm:**
- Spaces are treated as content, not whitespace — they carry word-boundary
  information from providers like Anthropic that delimit tokens with
  leading spaces (e.g. `" the"`, `" edits"`)
- Single `\n` or `\r` → collapsed to space (restores word boundaries across
  OpenAI-style deltas that terminate each token with trailing `\n`)
- `\n\n` (paragraph breaks) → preserved as blank line
- Leading and trailing LF, CR, HT trimmed; spaces preserved
- Implemented in `Coyote_App.Utils.Collapse_Thinking_Delta` (pure function)

**Frontend implementation:**
- `Begin_Thinking`: Set `Prefix_Emitted` flag to false, mark thinking active
- `Append_Thinking`: Collapse delta via `Collapse_Thinking_Delta`, emit with
  box-drawing prefix on first call; subsequent deltas are concatenated
  directly (no inter-delta separator — spacing is handled by the collapse
  function itself)
- `End_Thinking`: Append final blank line, clear thinking state
- No `Last_Ended_With_LF` tracking — the collapse function produces
  self-contained output with all spacing resolved internally

**Architectural rationale:** Display layer owns rendering semantics. Providers
remain wire-format-neutral and emit raw SSE deltas. Collapsing occurs
per-delta in each frontend's `Append_Thinking`, producing immediate
streaming output without buffering.  The collapse function normalises both
OpenAI-style (trailing-`\n`) and Anthropic-style (leading-space) deltas
into concatenable prose fragments.

**Test coverage:** 8 `Collapse_Thinking_Delta` unit tests in
`test/src/collapse_utils_tests.adb` cover all edge cases: single-LF→space,
paragraph preservation, empty input, no-LF verbatim, space preservation,
OpenAI trailing-LF stripping, OpenAI mid-stream LFs→spaces, and LF/HT-only
whitespace.  `Test_Dispatch_Thinking_Delta` in
`test/src/coyote_app_tests.adb` and the frontend tests verify thinking-delta dispatch.

### 5.4 `Coyote_App.Frontend` (abstract interface)

**Purpose:** Defines the contract between `Dispatch_Event` and all concrete
frontend implementations.

**Primitives:** `Set_Status`, `Set_Mode`, `Append_Text`, `End_Text_Block`,
`Begin_Thinking`, `Append_Thinking`, `End_Thinking`, `Begin_Tool`, `End_Tool`,
`Append_Turn_Footer`, `Append_Notice`, `Show_Detail`, `Read_Prompt`,
`Shutdown`.

**Status and optional primitives:** `Set_Status_Snapshot` has a concrete
non-abstract default that ignores the typed payload and redispatches its
`Plain_Text` argument to `Set_Status`, so non-GUI frontends need no change.
`Set_Context_Progress` is GUI-only and defaults to a null operation. The
`Publish_Subagent_Model` readout is declared by the GUI frontend rather than
this abstract interface, because it publishes coordinator-wide settings
rather than an agent event.

**Design constraint:** All primitives are called from a single task
(Agent_Task). Implementations need not be internally re-entrant with respect
to these primitives, though they may have their own internal concurrency (e.g.
the GUI frontend uses the Updates queue to cross to the GTK thread).

---

### 5.5 `LLM.Agent`

**Purpose:** Owns the conversation `Session` record and drives the complete
agentic loop for one prompt.

**`Session` record fields (private):**
- `History: LLM.Types.Message_Vectors.Vector` — in-memory conversation
- `Session_Id: Unbounded_String`
- `Model_Info: LLM.Model_Registry.Model_Info`
- `Settings: LLM.Settings.Config`
- `Compact_Settings: LLM.Compaction.Compact_Settings`
- `Sandbox_Profile: Unbounded_String` — active sandbox profile name
- `Tools: LLM.Tools.Descriptor_Array` (empty when `No_Tools`)
- `Abort_Flg: aliased LLM.Tools.Abort_Flag`

**`Create` procedure:**
1. Load settings from `~/.coyote/settings.json` and `~/.coyote/models.json`.
2. Refresh each configured provider's model catalogue or curated defaults
   (Copilot, OpenRouter, Anthropic, OpenCode Go, native OpenAI, Ollama,
   Codex).
3. Select the model: `--model` arg → settings → first registry entry.
4. Create or resume session via `LLM.Session_Store`.
5. Load conversation history if resuming.
6. Build the system prompt (static preamble + skills + agent arg).
7. For a resumed session, replace the inherited value with the
   `sandboxProfile` value from the session header; an absent field clears the
   profile.
8. Emit `Session_Info_Event` and `Model_Select_Event`.

**`Switch_Session` procedure:**
1. Validate the target session UUID.
2. Read the target header's `sandboxProfile` through
   `LLM.Session_Store.Session_Sandbox_Profile`.
3. Replace the active profile, allowing an absent field to clear it.
4. Load the target history and recalculate context tokens.
5. Clear abort state, release pause state, and stop streaming.

**`Session_Sandbox_Profile` function:** Reads the first JSONL header record,
returns its non-empty `sandboxProfile` string, and returns an empty string for
missing files, malformed headers, or absent fields.

**`Run_Prompt` loop:**
```
append user message to History
loop:
  derive request history, omitting foreign/unknown model-bound thinking
  build request JSON (compatible history + tools + system prompt)
  call provider.Send(request, On_Event callback)
  -- provider invokes On_Event synchronously for each streamed event
  if was_aborted: exit
  append assistant message to History
  if no tool calls in response: exit
  --  Register all tool calls with batch-sized cancellation flags.
  --  Phase 1: emit Tool_Execution_Start_Event for every tool in call order.
  --  Phase 2: execute tools.  Before each worker starts, emit
  --    Tool_Execution_Running_Event for that tool.  If all tools carry a
  --    run_group > 0 then group by run_group value, sort groups ascending,
  --    and execute each group's tools concurrently; otherwise execute every
  --    tool sequentially in call order.  Tools in later groups remain queued.
  --  Phase 3: emit Tool_Execution_End_Event for every tool in call order;
  --    append each tool result to History.
  --  The run_group field is stripped from arguments JSON before the tool
  --  executor sees it.
  persist the pending user/assistant/tool-result batch
  --  Estimate persisted history and compare it with
  --  floor(Context_Window * Threshold_Percent / 100).
  --  If the threshold is reached and another provider request is needed,
  --  compact before continuing. Never compact between tools in one batch.
  evaluate step-wise auto-compaction before the next model request
end loop
emit Session_Stats_Event
```

Context occupancy is refreshed as a separate `Context_Update_Event` after
history mutations at provider-message, tool-batch, and compaction boundaries.
The event carries the active context window and a canonical prompt-side token
count.  Output and reasoning tokens are excluded.  Anthropic usage combines
uncached input with its cache-read and cache-write fields; OpenAI usage uses
its reported prompt/input total without adding cached-token detail fields.
When provider usage is unavailable, the conservative history estimate is used.
For legacy session records without `contextTokens`, the same fallback derives
prompt occupancy from the stored usage fields or message content.

Pending messages are consumed from the persistence queue only after each JSONL
append succeeds. If a provider or persistence exception escapes, the remaining
unpersisted suffix is removed from in-memory history. Already-persisted tool
calls/results remain intact, preserving external side-effect history.

**`Compact` procedure:**
1. Compute cut-point using `LLM.Compaction.Find_Cut_Point`.
2. Serialise history up to cut-point as text.
3. Call provider once with `Summarization_System_Prompt`.
4. Replace `History[0..cut]` with one synthetic compaction-summary message.
5. Append compaction record to JSONL.
6. Emit `Auto_Compaction_End_Event`.

---

### 5.6 `LLM.Providers.OpenAI_Completions`

**Purpose:** OpenAI Chat Completions wire format implementation. Base class
used by GitHub Copilot and OpenCode Go compatibility paths.

**`Send` procedure flow:**
1. Build `messages` JSON array from `History` (role mapping: user/assistant/tool).
2. Build `tools` JSON array from tool descriptors (function schema per OAI spec).
3. Set provider-specific headers (Authorization, Content-Type, model ID).
4. POST via `LLM.HTTP.Post_Stream`.
5. For each SSE `data:` line: parse JSON delta; dispatch to `On_Event`:
   - `content_delta` → `Message_Update_Event (Text_Delta)`
   - `tool_call delta` → `Message_Update_Event (Tool_Call_Delta)`
   - `[DONE]` → `Message_End_Event`
6. Special case for image tool results: split into text stub + follow-up
   user message with `image_url` (OAI does not accept vision in role=tool).

**`Wire_Format` field:** `"openai-completions"` — used by `LLM.Agent` to
determine the nested Completions `tools` JSON schema shape. Distinct from
`"openai-responses"` (see §5.6a).

**Cache breakpoints:** `Build_Request_Body` places `cache_control` markers
on (1) the system message, (2) the last message with `role:"user"` or
`role:"tool"`, and (3) the last tool definition.  The user/tool message
breakpoint advances each turn to encompass the entire conversation prefix,
yielding near-zero cache miss rates for legacy Completions providers that
honour the `cache_control` field (for example GitHub Copilot). Responses
providers use `prompt_cache_breakpoint` instead.

**`Customize_Request` (non-overriding):** Maps `Thinking_Level` to the
OpenAI Chat Completions `reasoning_effort` request field (`"low"`,
`"medium"`, `"high"`).  When `Thinking` is `Off` this is a no-op.  This
base implementation applies to all providers routing through the OpenAI
Chat Completions wire format — GitHub Copilot (OpenAI-wire path) and
OpenCode Go (OpenAI-wire path).  The nested `reasoning.effort` object is
reserved for the separate OpenAI Responses provider.  Descendants may
override to add provider-specific logic.
---

### 5.6a `LLM.Providers.OpenAI_Responses`

**Purpose:** OpenAI Responses wire format implementation. Sibling of
`OpenAI_Completions`, not a replacement. Used by native OpenAI, by
OpenRouter, and by Ollama.

**Ollama subset:** The Ollama branch (`LLM.Agent.Configure_Ollama`)
disables `Set_Allow_OpenAI_Extras` and `Set_Inline_Cache_Hints`, so
requests omit `store`, `include`, and `prompt_cache_breakpoint` fields
that are outside Ollama's documented request schema. The endpoint comes
from `COYOTE_OLLAMA_BASE_URL`, then the models.json `baseUrl` override,
then `https://ollama.com/v1/`; requests go to `POST {base}/responses`.
The Authorization header is omitted entirely when no API key resolves.

**Authentication recovery interface:** `Send_Request` has an optional
`Recover_Auth` hook, disabled by default. An opted-in provider may replace
request headers through `Set_Header`. The request uses
`LLM.HTTP.Post_With_Status` with a request-local chunk callback, so HTTP status
is known before bytes are sent to the SSE parser. On 401 the hook runs only
after a cancellation check; after it succeeds, cancellation is checked again
before one replay with the same body, URL, and non-authentication headers.
Without the hook, providers retain the ordinary response/error path.

**`Send` procedure flow:**
1. Build `input` JSON array from `History`. Role mapping:
   - user / compaction-summary → `{type:"message", role:"user", content:[{type:"input_text", text}]}`
   - assistant text → `{type:"message", role:"assistant", content:[{type:"output_text", text}]}`
   - assistant tool calls → `{type:"function_call", id?, call_id, name, arguments}`
   - assistant thinking → `{type:"reasoning", id, summary, encrypted_content?}`
   - tool results → `{type:"function_call_output", call_id, output}`
     (`output` is a string, or an array of `input_text` / `input_image` parts
     when the result carries an image).
2. Set `instructions` from `System_Prompt` (not a system-role message).
3. Build `tools` as a flat array of `{type:"function", name, description,
   parameters}` objects. `LLM.Agent.Build_Tools_Json` emits this shape when
   `Wire_Format` is `"openai-responses"`.
4. Set `max_output_tokens`, `stream: true`, and `reasoning.effort` from
   `Thinking_Level` (`Off` → omit or `none`; `Minimal` → `minimal`; `Low` →
   `low`; `Medium` → `medium`; `High` → `high`; `X_High` → `xhigh`).
5. Do not send `store: true` or `previous_response_id`. Conversation state
   remains client-owned JSONL. OpenRouter rejects both fields with HTTP 400.
6. POST `{Base_Url}/responses` via `LLM.HTTP.Post`.
7. For each SSE event, dispatch on JSON `type` (the SSE `event:` name
   matches). Map to frontend events:
   - `response.output_text.delta` / `.done` → `Text_Start` / `Text_Delta` / `Text_End`
     Completed message items are suppressed by output-item ID when the same
     item already emitted streamed text; this is independent of frontend block
     state.
   - `response.reasoning_text.delta` / `.done` and
     `response.reasoning_summary_text.delta` / `.done` → `Thinking_*`
   - `response.output_item.added` with `item.type=function_call` → `Tool_Call_Start`
   - `response.function_call_arguments.delta` / `.done` → `Tool_Call_Delta` / `Tool_Call_End`
   - `response.completed` → `Message_End` + usage
   - `response.incomplete` → `Message_End` (`Length` or `Error_Stop` from
     `incomplete_details.reason`)
   - `response.failed` / `error` → `Error_Stop` with concise error
     message, code, and type; do not echo the response/request envelope.
     A `server_is_overloaded` code or `service_unavailable_error` type
     records a transient failure, also for non-streaming failed responses.
     After HTTP callbacks return, raise the shared
     `LLM.Providers.Transient_Provider_Error`; raising inside the curl
     callback would obscure the service failure as a write error.
     The agent classifies this exception by identity and applies the existing
     three retries with 2/4/8-second cancellable backoff. Attempt state and
     pending tools are discarded before retry/backoff and when cancellation
     intersects a failed response; ordinary streaming abort still preserves
     partial output. Terminal error responses never authorize pending tools.

   There is no `[DONE]` sentinel. Unused event types (web search, MCP, code
   interpreter, image gen, shell, apply_patch) are ignored.
8. Infer `Stop_Reason`: any `function_call` in `output` → `Tool_Use`;
   `incomplete` + `max_output_tokens` → `Length`; `failed` /
   `content_filter` → `Error_Stop`; otherwise `Stop`.
9. Parse usage from `response.completed.response.usage`: `input_tokens`,
   `output_tokens`, `input_tokens_details.cached_tokens` → `Cache_Read`,
   `input_tokens_details.cache_write_tokens` → `Cache_Write`,
   `output_tokens_details.reasoning_tokens` → `Thinking`.

**Prompt cache breakpoints:** On content parts that support it, emit
`prompt_cache_breakpoint: {mode:"explicit"}` on the last user or
tool-result input item, and on the last tool definition if the provider
documents that extension. Completions-style `cache_control` markers shall
not be sent on this wire.

**Image tool results:** Native `input_image` inside `function_call_output`.
No Completions stub-plus-follow-up-user-message split.

**`Wire_Format` field:** `"openai-responses"`.

**Reasoning replay:** `Thinking_Block` carries `Origin_Provider`,
`Origin_Model`, and a `Signature` encoded object containing `id` and
`encrypted_content`. `LLM.Agent.Compatible_History` derives a non-mutating
request view that retains only thinking blocks owned by the active provider and
model; ordinary text, tool calls, and tool results remain portable. Switching
back therefore restores the originating model's encrypted reasoning. The
Responses adapter emits only recognized encoded signatures and requests
`reasoning.encrypted_content`.

**`Customize_Request`:** Same extension point as Completions so
descendants (OpenRouter) can add provider-specific fields without
forking the parser.

---

### 5.7 `LLM.Providers.Anthropic_Messages`

**Purpose:** Anthropic Messages wire format implementation.

**`Send` procedure flow:**
1. Build `messages` JSON array (role: user/assistant; content blocks for
   text, thinking, tool_use, tool_result, image).
2. Build `tools` JSON array (Anthropic function schema).
3. Set Anthropic headers (`x-api-key`, `anthropic-version`,
   `anthropic-beta: interleaved-thinking-2025-05-14` when thinking enabled).
4. POST via `LLM.HTTP.Post_Stream`.
5. For each SSE event type:
   - `content_block_start` with `type=thinking` → `Thinking_Start`
   - `content_block_delta` with `thinking_delta` → `Thinking_Delta`
   - `content_block_start` with `type=text` → `Text_Start`
   - `content_block_delta` with `text_delta` → `Text_Delta`
   - `content_block_stop` → `Text_End` or `Thinking_End`
   - `message_delta` with `stop_reason` → `Message_End_Event`

---

### 5.8 `LLM.Providers.GitHub_Copilot`

**Purpose:** Routing provider; selects wire format based on model ID.

**`Send` procedure:**
1. Load Copilot credentials from `~/.coyote/auth.json` and call
   `Ensure_Valid` to refresh the access token only when a request
   is actually made — no token refresh occurs at startup.
2. Inspect model ID: if it matches a known Claude model pattern → use
   `Anthropic_Messages.Provider`; otherwise → use `OpenAI_Completions.Provider`.
3. Load the model catalogue (`Load_Catalogue`) and construct the
   appropriate delegate with Copilot's base URL and token.
4. Forward the call.  If the completions API returns HTTP 401 despite
   a token that appeared valid, force a token refresh via the GitHub
   token-exchange endpoint and retry exactly once.

---

### 5.9 `LLM.HTTP` and `LLM.HTTP.Curl_Binding`

**Purpose:** HTTPS client with streaming SSE support via libcurl.

**HTTP request procedures:** `Post`, `Get`, and `Post_With_Status` create a
per-request curl context rather than using shared global callback state.
`Post_With_Status` queries the live curl handle's response code before each
chunk callback, allowing callers to distinguish SSE data from rejected or
error bodies before parsing or dispatch. Callback/getinfo exceptions are
captured at the C boundary and re-raised as `Curl_Error` after the transfer.
An abort flag is polled by the transfer callback when supplied.

**Low-speed policy (PCR-126):** Session creation applies the persistent
setting before catalogue requests; see the settings description below. Each
request snapshots the protected process-wide policy. Curl code 28 follows the
existing agent retry policy (initial attempt plus three retries, with 2/4/8-second
backoffs); cancellation remains non-retryable. Streaming requests impose no
total duration deadline. Low-speed detection neither measures useful model
progress nor preempts a synchronous application callback.

**Fixed-signature timeout wrappers (PCR-117):** `LLM.HTTP.Curl_Binding` imports
`curl_set_timeout` and `curl_set_connect_timeout` from
`thin_curl.c`. The C wrappers call `curl_easy_setopt` with `CURLOPT_TIMEOUT`
and `CURLOPT_CONNECTTIMEOUT` from installed libcurl headers, avoiding variadic
calls and Ada numeric option identifiers. `LLM.HTTP` invokes each wrapper when
its corresponding positive timeout is configured. Total timeout is tested with
a delayed response; connect-timeout has no separate timing-specific AUnit test.

---

### 5.10 `LLM.Tools.Shell`

**Purpose:** Executes the shell command provided by the model.

**`Execute` procedure:**
1. Parse `Args_Json`: extract `command`, `stdin` (optional), `media_type`
   (optional).
2. If `Sandbox_Profile` is non-empty, call
   `LLM.Tools.Sandbox.Build_Bwrap_Args` and prepend `bwrap` with base
   isolation (`--ro-bind / / --dev /dev --proc /proc`) and per-rule
   binds/ro-binds/tmpfs and explicit device binds before `--`.
3. Reserve a launch in `Coyote_Process_Control`, then spawn a reset-wrapper
   command under `setsid(1)`. The wrapper restores the normal SIGTERM
   disposition before executing either `bwrap` or `$SHELL -lc command`.
4. Register the returned process-group leader before releasing the reservation;
   a shutdown racing `Start` signals the newly registered group immediately.
5. Poll the parent-side pipes and transfer stdin and stdout/stderr in
   nonblocking chunks. The child-facing descriptors remain blocking.
6. If `media_type` non-empty: base64-encode the raw bytes; set `Media_Type`.
7. Set `Is_Error` on failure, timeout, or cancellation; unregister the group
   on every cleanup path.

The shell keeps a bounded combined text preview using `Result_Threshold` for
the current model. It keeps the timeout notice before the preview and cleans
invalid UTF-8 only in text. The split pipes preserve the order within each
stream, not the original cross-stream order.

For a persisted session, raw bytes are streamed to private stages under the
sibling `<session-id>.tool-results/<call-uuid>/` directory. Nonempty streams
are published as `stdout.txt` and `stderr.txt` before the tool-result record
is appended. `toolCapture` records relative artifact names, encoding (`raw`),
observed byte counts, stream statuses, and `previewTruncated`. Provider
adapters render this metadata before the preview with absolute paths. Write
failure leaves a bounded preview and an unavailable stream; forced pipe close
can leave a partial artifact. There is no archive quota or compression. A
slow filesystem can still delay writes; no hard I/O deadline is promised.

The system prompt gives the current session JSONL path when tools and
persistence are enabled. The JSONL, including earlier records retained after
compaction, is the recovery index. Forks copy only referenced streams before
publishing their new log; deleting the log removes its private sidecar.
Interrupted publication can leave unreferenced stages; deletion removes
recognized stages under the session guard. No sandbox read policy is changed.

The I/O loop checks a positive monotonic `timeout` and the abort flag between
bounded polls and chunks. It observes child exit without reaping and treats
it independently of output EOF. Timeout sends SIGTERM through
`Coyote_Process_Control.Signal_Group` and allows the configured grace before
SIGKILL. Manual abort outside process-wide shutdown sends SIGKILL immediately.
After forced termination, the executor returns captured output and a notice
without waiting for EOF from detached writers. Without timeout or cancellation,
normal completion still waits for both child exit and output EOF. The direct
child is reaped exactly once before the process group is unregistered.

**Process-wide shutdown:** `Coyote_Process_Control` receives SIGTERM through
an async-signal-safe self-pipe. Its deferred monitor freezes persistence,
rejects new shell launches, requests the agent abort, sends SIGTERM to all
registered groups and nested shell-launched coyote groups, waits the configured
0–30 second grace period, and sends SIGKILL to remaining groups. A second
SIGTERM skips the grace period. Only JSONL records whose writes completed before
persistence freeze are retained.

**PCR-117 verification snapshot:** Root `alr build --development` and test
`cd test && alr build --development --profiles=coyote=development` passed, both
with `Build_Profile=development`. The full Xvfb suite passed 1005/1005 with zero
errors in 74.98 seconds wall (exit 0). Focused process control passed 6/6,
including live nested-`setsid` signalling; isolated notification lifecycle
passed 1/1 under unavailable D-Bus; cmark passed 14/14; HTTP passed 6/6,
including total timeout and stalled cancellation. Help passed 12/12 core and
1/1 display-backed GUI; Mallard validation/link and CLI checks and
`git diff --check` passed. Existing theme CSS warnings appeared during the GUI
Help check. The full log is `/tmp/coyote-ffi-full-tests-final.log`. The final run includes all parser assertions
and live-process readiness changes. Successful daemon delivery,
separate connect-timeout timing, SIGTERM-handler and OS-spawn-fault injection,
the broader controlled cmark-owner redesign, and physical GUI qualification
remain unverified or deferred. Developer self-evaluation/read-only review is
not human acceptance.
---
### 5.10a `LLM.Tools.Sandbox`

**Purpose:** Discovers sandbox profiles from `~/.coyote/sandbox/*.json`,
loads their rule sets, and constructs `bwrap` argument lists.

**Profile format:** Each profile is a JSON object with five optional arrays:
`allowWrite`, `denyWrite`, `denyRead`, `allowRead`, and `allowDevices`.
Filesystem paths support `~` and `~/...` expansion and CWD-relative paths
including `.` and `..`. Device paths are literal absolute `/dev/...` paths.

**`Available_Profiles`:** Scans `~/.coyote/sandbox/` for `*.json` files;
returns the stems as profile names.  Returns an empty vector when the
directory is absent or no profiles exist.

**`Load_Profile(Name)`:** Reads and parses `~/.coyote/sandbox/<Name>.json`.
Returns `JSON_Null` when the profile is not found or parse fails.

**`Build_Bwrap_Args(Profile_Name, Cwd)`:** Expands `~` against the relevant
home directory and resolves all relative paths in the loaded profile against
`Cwd`, including `.` and `..` components. It skips paths that do not exist on
disk; sorts
entries by path depth (slash count, shallowest first); produces `bwrap`
arguments: `--bind <path> <path>` for `allowWrite`, `--ro-bind <path> <path>`
for `denyWrite` and `allowRead`, `--tmpfs <path>` for `denyRead`.

**Device grants:** Load and save validate syntax without assuming hardware is
present. At launch, require an existing canonical character node and reject
symlinks (including parent aliases), directories, block devices, and device
paths under group/other-writable or differently owned directories below
`/dev`. Reject ordinary rules targeting `/`, `/dev`, or a descendant when
there are grants, so they cannot replace the private `/dev`. Emit a
deduplicated `--dev-bind <path> <path>` per node after the filesystem rules.
No `-try` fallback is used. The native check never opens the driver;
Bubblewrap and the OS enforce binding and access respectively. Validation
assumes a trusted, stable host device hierarchy between check and mount.
Every command using the profile gains access to the listed drivers.

**Typed profile management:** `Profile` owns a string vector for each rule
array. Profile names are validated as safe file stems before any path is formed. `Load_Profile_Typed`
parses a regular JSON profile and raises `Sandbox_Error` for invalid names,
missing files, malformed objects, wrong field types, or non-string array
members. `Save_Profile`/`Edit_Profile` replace profiles through an atomic
write; `Create_Profile` and `Copy_Profile` reject target collisions; and
`Rename_Profile` copies the validated definition to the new name without
removing the old file, preserving historical session-header references.
`LLM.Settings.Rename_Default_Sandbox` updates `defaultSandboxProfile` only when
it names the old profile and preserves unrelated settings fields. Session
JSONL headers are not rewritten.

**Profile serialization:** The five rule arrays are always written. Missing
arrays in an existing profile default to empty vectors for compatibility.
`Available_Profiles` filters regular `*.json` files to valid names and returns a
deterministically sorted vector.

**Integration:** Called by `LLM.Tools.Shell.Execute` when `Sandbox_Profile` is
non-empty. A non-empty invalid, missing, malformed, or unreadable profile
raises `Sandbox_Error` before bwrap arguments are generated, failing closed.
Path spelling is retained in stored profiles; at execution time `~` is
expanded against the relevant home directory, relative paths are normalized
against the relevant CWD, absolute paths are normalized without changing their
root, and missing paths are skipped. `setsid` is the outer process started
by the executor; it executes `bwrap` for sandboxed commands, which then executes
the shell. Consequently the process handle returned by `Start` remains the
process-group leader used by `kill(-pid, SIGKILL)` for the complete tree.

---

### 5.11 `LLM.Session_Store`

**Canvas user images:** New sessions use v3. Under the session writer guard,
the first image append to a v1 log validates and stages a v3 replacement with
the image turn included. Existing editable revision assets remain separate.
See [JSONL session format](../docs/session-format.md) for the block schema.

**Purpose:** JSONL session file creation, append, and reload.

**File layout:** `~/.coyote/sessions/<cwd-slug>/<uuid>.jsonl`

**`cwd-slug` encoding:** The current working directory path is URL-encoded,
replacing `/` with `%2F` and other non-ASCII-safe characters with `%XX` hex
escapes. The encoded string becomes the directory name.

**v3 envelope format:** Each record is written as
`{"type":"message","message":{...}}\n` where the inner `message` object uses
role, content blocks, usage, stop_reason, etc. per the session-format skill.

**Compaction record format:** `{"type":"compaction","summary":"...","firstKeptIndex":N,"tokensBefore":N}\n`

**Model-change record format:** `{"type":"model_change","provider":"...","modelId":"..."}\n`

**Thinking provenance:** Thinking content blocks persist `originProvider` and
`originModel`; assistant-level `provider` and `model` fields mirror the first
thinking block for compatibility. On load, explicit block fields take
precedence, followed by assistant fields, then the latest preceding
`model_change` record for legacy sessions. Missing provenance remains unknown.

---

### 5.12 `LLM.Compaction`

**Purpose:** Context compaction helpers: token estimation, cut-point
computation, summarisation-prompt construction, and auto-compaction
circuit-breaker control.

**`Estimate_Tokens(text)`:** Returns `text'Length / 4` (conservative
approximation; 4 bytes per token for code and prose). Image content is
charged separately by geometry instead: 85 + 170 per 512-pixel tile, the
published GPT-4o / GPT-4.1 image schedule. User images use their recorded
width and height; tool-result images have their PNG, GIF, or JPEG header read
from a 64-byte base64 prefix, with a fixed 3x3 tile charge for containers
whose geometry cannot be decoded. The constants are an approximation for
other providers (newer OpenAI families document 70 + 140; Claude, Gemini and
Ollama differ again). Charging a screenshot's base64 payload instead charged
33,820 tokens for a 1024x768 result and once drove the textual context
percentage past `Natural'Last / 100` (PCR-159).

`Estimate_Context_Tokens` prefers provider-reported usage: it scans back for
the newest assistant message carrying a prompt-side count, adds estimates for
messages after it, and only sums the whole history when no message has usage.
That scan continues past unmeasured replies rather than stopping at the newest
assistant message, so an aborted or locally created reply does not discard a
usable anchor.

**`Context_Percentage(context, window)`:** Truncated percentage for status
and footer text. The product is evaluated in 64-bit arithmetic because a
reloaded history may estimate far above the window; the result saturates at
`Natural'Last`.

**`Find_Cut_Point(History, Keep_Recent_Tokens)`:**
Walks the history in reverse; accumulates estimated tokens until the
`Keep_Recent_Tokens` budget is exhausted; returns the index of the oldest
message to retain.

**`Build_Compact_Prompt(History, Partial_Compact)`:** Constructs a nine-section
structured summarisation prompt. If `Partial_Compact` is true, the prompt
scopes to the earlier portion of history only (messages before the cut
point), producing a summary that will serve as a continuation preamble for
the retained verbatim tail. The prompt includes an `<analysis>` drafting
phase instruction; the analysis block is stripped from the summary before
it is stored or injected into context (REQ-CORE-065, REQ-CORE-066,
REQ-CORE-068).

**`Compact_Circuit_Breaker`:**
- `Consecutive_Failures : Natural := 0` — incremented on each failed
  compaction; reset to 0 on success.
- `Tripped : Boolean := False` — when `Consecutive_Failures` reaches 3,
  auto-compaction is suspended for the remaining session. Manual
  compaction is still available (REQ-CORE-067).

**`Compact_Settings`:**
- `Enabled`: whether auto-compaction is active.
- `Threshold_Percent`: percentage of the active context window at which
  auto-compaction is triggered; valid values are 1 through 100, default 80.
- `Keep_Recent_Tokens`: minimum recent history to retain verbatim (default
  20 000).

The threshold in tokens is computed as
`floor(Context_Window × Threshold_Percent / 100)`. The check is made after
completed model/tool steps are persisted and before the next provider request.

---

### 5.13 `LLM.Memory`

**Purpose:** Discovers and loads MEMORY.md index files, formats a four-type
memory taxonomy into the system prompt, and provides guidance for memory
save/retrieval behaviour (REQ-CORE-180..183).

**Opt-in gate:** Memory is disabled by default.  Set
`COYOTE_ENABLE_MEMORY=1` to enable it.  When disabled, no memory index
or taxonomy is injected into the system prompt.

**Discovery paths:** `~/.coyote/memory/MEMORY.md` and
`{CWD}/.coyote/MEMORY.md`. Each file is capped at 200 lines / 25 000 bytes;
excess is truncated with a warning.

**Memory taxonomy:** Four types documented in the system prompt —
`user` (who the user is, role, preferences), `feedback` (corrections and
confirmations with a required "Why:" line), `project` (ongoing work, goals,
bugs — not derivable from code), `reference` (pointers to external systems).
Each type carries `when_to_save` and `how_to_use` guidance.

**`Format_Memory_Taxonomy_For_Prompt`:** Returns the taxonomy description
block for inclusion in the system prompt, with instructions to search
existing memories before writing and to maintain the MEMORY.md index.

---

### 5.14 `LLM.Skills`

**Purpose:** Discovers SKILL.md files from the built-in and configured roots
and formats them for inclusion in the system prompt.

**Discovery order:** `~/.coyote/skills/`, `~/.agents/skills/`,
`$BASE/share/agents/skills/`, configured `skillPaths` roots in saved array
order, `{CWD}/.coyote/skills/`, and `{CWD}/.agents/skills/`. Within each root,
all `*/SKILL.md` paths are enumerated. Later roots replace earlier entries
with the same `name`, so project-local skills retain the highest precedence.

**YAML frontmatter parsing:** Only `name` and `description` fields are
extracted. Skills missing either are silently skipped.

**`Format_Skills_For_Prompt`:** Returns an XML-style `<available_skills>`
block containing `<skill>` entries for each discovered skill, or `""` if none.

---

### 5.15 `Coyote_GUI.Conversation_Stack`

**Purpose:** Sole GTK conversation presentation. The package owns one outer
vertical scroller and realizes each request/response exchange as native GTK
components. It is the only supported GTK conversation renderer; the retired
custom `Gtk.Layout`/Cairo/Pango renderer and `COYOTE_NATIVE_STACK` selection
flag are not part of the product.

**Hierarchy:** Each exchange contains a request element and one or more visible
step frames. Step frames contain thinking, response, tool-flow, footer, and
fork-action elements. Notices are placed at the appropriate exchange or step
level. Tool cards use one compact two-column grid for Tool, Status, Elapsed,
and visible arguments. All field names are bold and all values start in the
same column; a small gap separates the metadata from the arguments. Status
text wraps, and the elapsed row is hidden when no duration is known for a
terminal call. Cards retain complete `Tool_Info` payloads for the modeless
co-primary `coyote : Tool Call Details` window and update by stable `Tool_Id`.
Each activation opens an independent transient snapshot associated with its
parent conversation window. The window uses fixed selectable metadata with
one-line ellipsized values and complete
selectable/copyable values and full-value tooltips; File → Close,
Edit → Copy/Select All, and Help menus; and stationary Close and Help actions. Its work area has no outer
scroller: a vertical `Gtk.Paned` separates an arguments pane (initially about
40%) from a result pane (about 60%). Fixed headings and status remain outside
content scrolling. The arguments pane contains one scrollable read-only
monospace view for all labelled decoded arguments; the result pane contains one
scrollable read-only monospace view or image presentation. There are no
per-argument scrollers. Hidden-argument filtering, image fallback, status
semantics, and render-time snapshot behavior are preserved; the window never
rereads session history. Five display-backed inspector regressions pass under
Xvfb; physical desktop/theme/font qualification remains DEM-041. Full metadata
selection briefly removes ellipsization while setting the range, then restores
it synchronously, avoiding GTK selection clamping to the shortened layout.
The single outer scroller avoids nested scrolling regions for ordinary
conversation content.

**Adaptive GFM response tables (PCR-150, approved 2026-11-28):** The shared
`Coyote_GUI.Conversation_Stack` response path uses private
`Coyote_GUI.Response_Table` widgets. Columns request their natural unwrapped
text width, with a minimum of 8 em or the widest indivisible grapheme,
whichever is greater, capped at natural width. Available surplus is shared
equally among columns but never allocated beyond their natural widths. Cells
wrap at word boundaries, then character/grapheme boundaries where needed.
Below the combined minimum, the table has a local horizontal scrollbar and no
vertical scrollbar; it does not widen the transcript. Canvas capture includes
the full grid, including columns outside the visible scroller viewport.
Developer verification is recorded under PCR-150 in `plan/problems.md`.

**Conversation text boundary (PCR-128):** `Coyote_GUI.Text_Safety` centralizes
conversation configuration and plain buffer mutations. First Configure binds
an Ada task identity, which the caller must ensure is GTK; subsequent boundary
mutations from other tasks fail before GTK. Other GTK calls are not guarded.
Request text and search queries replace invalid UTF-8/NUL with U+FFFD. Separate
response/thinking decoders retain incomplete suffixes until the next chunk,
flush replacement on closure, and reset on clear. Persisted source is unchanged.
Marks still delimit streamed replacement; appends acquire fresh iterators.
Rich markup, labels and tool-detail windows are not migrated in this increment.
Source-only recovery and document-model separation remain later work.

**GTK hidden-source hit testing (PCR-127):** Conversation text views keep two
pixels above each logical line and zero below. GTK 3.24.41's below-layout
hit-test branch passes a raw line byte count to its visible-byte converter;
with hidden inline-math source it can walk into a shorter following line and
abort. Removing below-line padding avoids the reproduced branch without changing
hidden-source, pixbuf, copying/search or reflow semantics. This is a scoped
application workaround, not a modification or general repair of GTK. Baseline
crash, native spacing matrix and final regression evidence are retained under
`plan/evidence/gtk-hit-test-2026-11-07/` (1069/1069 full development suite).

**Assistant local images (PCR-114 behavior; original C implementation verification is historical):**
Completed assistant Markdown responses in the GTK conversation resolve local
relative image destinations (including percent-escaped components) and valid
local `file:` URIs only when the active source directory is non-empty. That
source root comes from the persisted session header's `workDir` through
`LLM.Session_Store.Session_Work_Dir`. Live dispatch and coordinator RPC carry
the context; history replay sets it from the replayed session header. Ordinary
Clear clears conversation widgets but preserves the source root. Session replay
sets the root from the target session, including clearing it when the header
has no work directory; accepted New Session, Switch, and in-place Fork
replacement use the distinct `Reset_Agents` path. Plain and SQC remain
text-only, and native table cells retain alt text rather than image widgets.

`Coyote_GUI.Rich_Text` owns completed-response realization. Each image's alt
caption remains visible, selectable, searchable, and explicitly retained beside
the inline GTK child-anchor image; linked captions remain clickable. Resolution
is confined beneath the canonical session root and rejects symlinks in all path
components. Remote destinations, absent source context, missing files, paths
outside the root, unsupported destinations, and decode errors retain visible
alt-text fallback. No network fetch or asset persistence is performed. The
loader supports PNG and JPEG only; GIF, WebP, and SVG are rejected.

`Coyote_Image_Loader` is synchronous Ada code that owns URI parsing, active
source-root containment, secure traversal, input limits, PNG/JPEG signature and
dimension validation, and thumbnail scaling policy. `Coyote_Image_IO` exposes
typed POSIX operations through Ada; `src/coyote_image_io_c.c` is only an
interoperability shim for platform macros/stat, EINTR handling, signal hookup,
and GError access. It contains no loader policy or scheduler.

`Coyote_Image_Decoder` provides typed private image handles around Gdk's opaque
decode representation: workers produce opaque decode results and the GTK main
task adopts them. `Coyote_Image_Jobs` owns a fixed 32-slot protected job table
and two Ada workers. Workers never access widgets; a 10 ms GLib main-loop pump
performs lazy submission, collects results, and terminates jobs on the main
task. `Coyote_GUI.Rich_Text` consumes typed interfaces and has no raw C callback.
At most 16 images are inserted per response; decoded thumbnails fit within
640×600 without upscaling. There is no full-size viewer or resize reflow. The
adjacent visible caption is intentional, preserving text interaction.
**Content and interaction:** Streaming Markdown text is held in native text
views and completed blocks are replaced with direct libcmark-gfm output.
Native GFM tables and standalone display-math blocks are realized through the
retained Tables, MathML, and Math_Element units. Selection and PRIMARY
publication are local to one text component. With prompt focus, Edit
commands target the prompt; otherwise conversation commands resolve the focused
conversation text view, then a retained conversation selection. Native Details
and Fork buttons are focusable and operate on the GTK main task. Live updates
and session replay use the same lifecycle operations and hierarchy. SQC session
replay retains the shared Pango/text fallback. `Coyote_GUI.Markdown_Links`
handles tagged-link activation for the shared response text view: release events
from either `Text_Window_Text` or `Text_Window_Widget` are mapped against that
view's text subwindow; border events are ignored. Streaming response rerenders
retain the signal handler, and tag traversal preserves its list head so the
allocated tags can be freed. A shared destination hit test drives activation,
pointer-motion hand cursors, and plain-text destination tooltips. Leave events
restore the text cursor; a view-owned post-draw callback rechecks the physical
pointer after scrolling or rerendering. Ancestor scroll adjustments queue the
redraw through view-bound slot connections, which disconnect when the view is
finalized; there is no polling timer or raw view pointer in callback data.
The last hover target is managed as view-owned data, and target changes requery
GTK tooltips to dismiss stale destinations. Registration is idempotent.
Cursor objects use the view display and release their creation reference after
assignment. Unsafe destinations receive no hover affordance. Native table-cell
links remain outside this text-view path.


**Historical CSM-2 presentation qualification (PCR-101 Phase 12):** The
explicit CSM-2 inline and block vocabulary was qualified against completed
native GUI Markdown for equivalent visible content, semantic styles, document
order, spacing policy, selection/copy behavior, and fallback behavior.
Native tables and native Presentation MathML remained the reference's native
exceptions. The historical automated qualification passed 3/3 on
`DISPLAY=:0.0`; the historical PCR-104 Stage 9 GUI qualification passed 16/16. Pixel identity
and clipboard retrieval were not claimed, and the historical qualification did
not provide unsupported CSM-1 rendering.

**Lifecycle and reset:** `Begin_Request` starts an exchange, intermediate
footers close visible step frames, and `Complete_Request` closes the exchange.
Ordinary conversation Clear removes the active conversation's exchange widgets,
retained tool payloads, and callback state without changing agent-tree state or
session statistics. On successful New Session, session Switch, or in-place
Fork replacement, the GUI performs an unfiltered conversation reset before
root-session bootstrap or history replay; replayed root content is therefore
not filtered by the previously selected worker. The agent reset also discards
all prior worker rows, nested records, and in-memory conversation histories and
reselects the root in Ready. Session reset changes no saved JSONL file. All GTK
mutation occurs on the GTK main task after updates cross `Coyote_GUI.Updates`.

**Conversation search:** Edit → Find (Ctrl+F) opens an inline search row above
the prompt. The search entry receives focus; Escape or Close removes the query
highlight and restores prior focus. Case-insensitive Next/Previous navigation
wraps across retained request, assistant-response, and thinking text buffers.
A dedicated GTK text tag provides visible match highlighting without changing
selection or clipboard semantics. Search index refreshes during streaming and
when a response is finalized or rerendered. Native table/math widgets and tool
cards are not included in this text-buffer search scope.

**PCR-117 qualification snapshot (historical; retained):** The full registered
suite passed 1005/1005 under Xvfb, zero errors, 74.98 seconds wall (exit 0).
Focused process control passed 6/6, notification lifecycle 1/1, cmark 14/14,
and HTTP 6/6. Help passed 12/12 core and 1/1 display-backed GUI; Mallard/CLI
checks passed with existing GTK theme warnings. Its broader cmark ownership
deferral is superseded by PCR-118; the dated evidence is not rewritten.

**Current qualification — PCR-118/119 (2026-10-22):** Root
`alr build --development` and test
`cd test && alr build --development --profiles=coyote=development` passed;
both generated profiles select `development`. Full Xvfb suite passed
1014/1014, zero failed assertions/errors, 78.70 seconds wall, exit 0
(`/tmp/coyote-ownership-full-tests.log`). Focused cmark passed 17/17 (three
added), renderer 10/10, and standalone native ownership probe passed 27
assertions. Help passed 12/12 core and 1/1 display-backed GUI; Mallard
validation/links and CLI checks passed with existing theme CSS warnings.
PCR-119 Ada tests ran in the full suite. Both final native runs passed 28
dynamically counted checks; the intermediate strict-build unused-counter
failure was corrected before the passing runs. See `/tmp/coyote-ownership-native-spawn-final.log`
and `/tmp/coyote-ownership-native-spawn-asan-final.log`. No end-user visual
acceptance or live-provider qualification was performed; developer self-evaluation
and read-only review are not independent user acceptance.
### 5.16 `Coyote_Cmark` and `coyote_cmark_c.c`

**Purpose:** Ada binding to libcmark-gfm. The C shim provides enum constant
resolution, GFM parser construction, and table metadata access.

**C shim pattern:** libcmark-gfm exposes node-type and event-type constants
as C `enum` values whose numeric values may differ across library versions.
`coyote_cmark_c.c` exports getters for those constants; Ada resolves them at
package elaboration time and stores their values for comparisons. The C shim
also constructs the parser with the GFM extensions and exposes scalar table
metadata, keeping extension-owned alignment arrays inside C.

**Resource and string ownership (PCR-118; supersedes the PCR-117 deferral):**
Production callers use limited `Document` and `Iterator` owners with
finalization on scope exit, early return, and exception unwinding. Borrowed
nodes/iterators are valid only while their owning document lives; finalize
iterators before documents and never replace a parsed document while an
iterator borrows its root. Ada does not statically enforce this relationship.
Renderer-facing string accessors return copied Ada `String` values, with null
normalized to empty. Legacy borrowed C-string accessors remain for binding
tests only. Raw low-level allocation/free interfacesremain public for binding tests and are not access-restricted; production
renderer paths use scoped owners. The C shim retains enum constants, GFM
parser construction, and scalar table metadata.

**GFM extensions enabled:** `table`, `strikethrough`, `autolink`. The GFM
parser attaches all three before parsing. `Coyote_Renderer.Tables` obtains
column counts, alignment bytes, header-row state, and copied cell text through
scalar C shims; the extension-owned alignment array never crosses into Ada.
The shared Pango serializer remains the text fallback for SQC replay.

---

### 5.16a `Coyote_Spawn` and `coyote_detach_spawn.c`

**Purpose:** Launch detached applications and synchronously report setup/exec
status without waiting for application completion.

**Status contract (PCR-119):** An errno payload on the close-on-exec status pipe
reports setup/exec errors. EOF with the intermediate child reaped means no
error was reported and normally indicates successful `execvp`, but unexpected
grandchild death before exec is indistinguishable. The API does not report the
launched application's eventual exit status. Ada argv conversion is
exception-safe and rejects embedded NULs.

**Native boundary:** Linux `pipe2(O_CLOEXEC)` and C/POSIX-only post-fork
operations remain; no Ada runtime calls occur after fork. Post-fork `execvp`
retains a Linux/glibc assumption and is not claimed portable or
async-signal-safe.

### 5.17 `LLM.Types`

**Purpose:** Defines the core data types shared across the agent, providers,
session store, and tools.

**Key types:**
- `Role_Type` — enumeration: `User`, `Assistant`, `Tool_Result`.
- `Content_Block` — discriminated record covering: `Text` (plain string),
  `Thinking` (reasoning block with signature), `Tool_Call` (id, name, arguments
  JSON string), `Tool_Result` (tool_call_id, content string, is_error flag,
  terminal status, media_type), `Image` (base64 data + media_type). Terminal
  status is success, error, timed_out, or cancelled; legacy JSONL records
  without the status field derive it from `isError`.
- `Content_Block_Vectors.Vector` — ordered sequence of content blocks in one message.
- `Message` — record: role, content blocks, optional stop_reason, optional usage
  (input_tokens, output_tokens, cache_read_tokens, cache_creation_tokens).
- `Message_Vectors.Vector` — the conversation history type held by `LLM.Agent`.

**No logic:** `LLM.Types` contains only type definitions and default-initialisation
expressions. No subprograms are declared.

---

### 5.18 `LLM.Events`

**Purpose:** Defines the `Agent_Event'Class` tagged-type hierarchy emitted
by provider adapters and consumed by `Dispatch_Event`.

**Event types:**

| Type | Payload | Meaning |
|---|---|---|
| `Agent_Start_Event` | — | Agent turn beginning |
| `Agent_End_Event` | `Was_Aborted : Boolean` | Agent turn ending |
| `Message_Update_Event` | `Kind : Update_Kind`; `Text : String`; `Tool_Id : String` | Streaming token or tool delta |
| `Message_End_Event` | usage fields | Provider message completed |
| `Context_Update_Event` | prompt-context tokens, context window | Refreshed canonical context snapshot; drives status and fill indicator; transported as `contextUpdate` for RPC frontends |
| `Tool_Execution_Start_Event` | tool name, call_id, args JSON | Tool call enters queued state |
| `Tool_Execution_Running_Event` | call_id | Worker starts; card enters running state |
| `Tool_Execution_End_Event` | call_id, result text, is_error, timed-out flag, cancellation flag | Tool call reaches a terminal state |
| `Session_Stats_Event` | turn count, cost, model info | Post-turn statistics |
| `Session_Info_Event` | session_id, thinking_level, sandbox_profile | Session identity at startup |
| `Model_Select_Event` | provider, model_id, context window | Model selected or changed |
| `Auto_Retry_Start_Event` | attempt number, reason | Transient error retry |
| `Auto_Compaction_Start_Event` | token count | Compaction beginning |
| `Auto_Compaction_End_Event` | tokens saved | Compaction complete |
| `Agent_Paused_Event` | — | Agent pause entered |
| `Agent_Resumed_Event` | — | Agent resumed from pause |

**Design constraint:** All event types are concrete; dispatching uses Ada
classwide (`Agent_Event'Class`). Events are value types (not heap-allocated in
normal use); the `On_Event` callback receives an `Agent_Event'Class` parameter.

---

### 5.19 `LLM.SSE`

**Purpose:** Pure stateless server-sent event parser. Parses raw SSE bytes
into discrete `data:` and `event:` lines.

**Interface:** Single procedure `Feed (Bytes : String; On_Line : access procedure
(Line : String))`. Buffers partial lines across calls using a package-level
internal buffer (one instance per `LLM.HTTP` call context). Calls `On_Line`
for each complete SSE `data:` line, stripping the `data:` prefix.

**No external dependencies.** Pure Ada string processing.

---

### 5.20 `LLM.Settings`

**Purpose:** Loads and exposes user configuration from
`~/.coyote/settings.json` and `~/.coyote/models.json`, and persists changes
made by the GUI Preferences dialog. Plain execution does not persist settings through a frontend command.

**Settings fields:**
- `Default_Provider`, `Default_Model` — model defaults from
  `defaultProvider` and `defaultModel`.
- `Default_Thinking` — the configured thinking level from
  `defaultThinkingLevel`.
- `Default_Subagent_Thinking` — the configured subagent thinking level from
  `defaultSubagentThinkingLevel`; empty means inherit the coordinator level.
- `Default_Sandbox` — optional sandbox profile from
  `defaultSandboxProfile`; empty means no default sandbox.
- `Append_System_Prompt` — additional system-prompt text from
  `appendSystemPrompt`.
- `Prompt_Filter` — interactive prompt filter command from `promptFilter`.
- `Completion_Notifications` — boolean `completionNotifications`; absent or
  malformed values default to True.
- `Price_Display` — `priceDisplay`, either `"si"` or `"db"`; absent, malformed,
  or other values default to SI-prefixed prices.
- `Max_Recursion_Depth` — nonnegative `maxRecursionDepth`; absent, negative,
  non-integer, or out-of-range values default to 1.
- `Shell_Termination_Grace_Seconds` — `shellTerminationGraceSeconds`, an
  integer second count clamped to 0 through 30, default 2.
- `Low_Speed_Time_Seconds` — `httpLowSpeedTimeSeconds`, an integer from 0
  through 300 seconds, default 30; zero disables libcurl's low-speed timeout.
  New HTTP requests use a fixed low-speed limit of one byte per second.
  `LLM.Agent.Create` applies the loaded setting through `LLM.HTTP.Configure`
  before catalogue refresh for GUI, Plain, and RPC sessions. Preferences remain
  defaults for newly created sessions, not live updates to existing children.
  The policy is process-scoped and protected; each request snapshots its value.
  `Configured_Low_Speed_Time_Seconds` exposes that policy read-only for
  diagnostics and wiring tests. Low transfer speed is not a semantic-progress
  timer or hard deadline, and streaming total duration remains unlimited.
- `Skill_Paths` — ordered additional absolute skill roots from the optional
  `skillPaths` JSON array; malformed or non-string entries are ignored.
- Raw provider model entries and API-key configuration are read from
  `models.json`.

**`Load_Settings` procedure:** Reads `settings.json`. Missing fields produce
empty/default values. A malformed or absent file does not prevent startup.

**`Save_Preferences` operation:** Updates the model, thinking, sandbox,
optional subagent-model and subagent-thinking, automatic compaction enablement,
compaction threshold percentage, maximum recursion depth,
completion-notification, `priceDisplay`, and `skillPaths` preference fields
while preserving unrelated JSON fields. The subagent model and thinking fields
are independent: clearing the subagent model leaves
`defaultSubagentThinkingLevel` intact, and choosing inherit clears only the
subagent thinking field. An explicit `off` is persisted as `"off"` rather than
as an empty string. The
file is written through an atomic same-directory replacement. The compaction
fields are persisted as `autoCompaction` and `compactionThresholdPercent`;
missing or malformed values load as enabled and 80 percent respectively.
`priceDisplay` is `"si"` or `"db"`; missing or invalid values load as SI. In
`"db"` mode, positive stored $/MTok values are converted to $/tok and shown as
`10 × log10 (p / 1,000,000)` dB. Zero is shown as `free`; negative values are
blank. Empty string values clear the corresponding string preference; an empty
skill-path vector removes `skillPaths`. Recursion depth is persisted as a
nonnegative integer, with zero disabling subagent spawning. Write failures are
reported to the caller so the active session can continue.

**Default precedence:** For a newly created session, an explicit model
argument overrides all persistent defaults. For `--subagent`, an explicit
model argument still wins; next the ephemeral coordinator override
(`COYOTE_SUBAGENT_MODEL`, set by `Agent → Subagent Model...`, process-scoped
and never persisted), then the configured subagent model, then the ordinary
default model; ordinary sessions ignore the subagent-only preference and the
override. An absent or incomplete
subagent preference falls back to the ordinary default-model rules. For
subagent thinking, a valid non-empty `COYOTE_SUBAGENT_THINKING_LEVEL`
overrides `defaultSubagentThinkingLevel`, which overrides the coordinator's
inherited `COYOTE_THINKING_LEVEL` (itself falling back to
`defaultThinkingLevel`), and `Off` is the final fallback. An explicit `off` is
a valid level and wins over later fallbacks rather than meaning inherit. An
inherited runtime sandbox profile
(`COYOTE_SANDBOX_PROFILE`) overrides `defaultSandboxProfile`. When resuming or
switching sessions, the session header's sandbox profile is authoritative;
an absent profile clears the active value. Persistent preference changes do
not modify the active session. The Sandbox Profiles manager's compatibility
rename creates the new profile, retains the old profile definition for
historical session headers, and updates the persistent
`defaultSandboxProfile` only when it names the old profile; session JSONL
headers are never rewritten.

**`Resolve_Api_Key (Provider : String) → String`:** Checks in order:
(1) the stored `apiKey` credential in `~/.coyote/auth.json` (entered through
the Providers window), (2) literal `apiKey` in models.json entry,
(3) `${ENV_VAR}` interpolation, (4) `Standard_Env_Name` environment variable
lookup. The OpenRouter and OpenCode Go adapters defer to this single
resolution path so the precedence order governs every request.

---

### 5.21 `LLM.Auth`

**Purpose:** Reads and updates provider credentials in `~/.coyote/auth.json`.

**`Provider_Credentials`:** Contains credential type, access/refresh tokens,
expiry in epoch milliseconds, and the optional ChatGPT account identifier.
`Load_Credentials` reads a lowercase provider entry from a complete snapshot;
missing or malformed JSON yields empty credentials.

**`Save_Credentials`:** Acquires the stable `auth-store.lock` before loading
and merging the latest JSON. Codex saves first acquire `codex-refresh.lock`,
so login/logout cannot be overwritten by an older in-flight refresh. Child
Codex refresh code already holding that lock uses private
`Save_Credentials_Unlocked`, which still takes the store lock. Writes refuse
malformed existing JSON and use unique owner-only temporary files followed
by atomic rename. Persistence after successful token rotation deliberately
ignores cancellation until the new credential is saved.

**`Load_Api_Key` / `Save_Api_Key`:** Reads and updates the provider's
`apiKey` field independently of the OAuth token fields. `Save_Api_Key`
takes the same locks (including `codex-refresh.lock` for Codex), removes
only the `apiKey` field when given an empty key, preserves unrelated
provider entries and the provider's other credential fields (a token save
likewise preserves an existing `apiKey`), and writes owner-only atomic
files like every other credential save.

---

### 5.22 `LLM.Auth.GitHub_Copilot`

**Purpose:** Manages GitHub Copilot OAuth token lifecycle.

**`Ensure_Valid_Token (Store : in out Auth_Store; Token : out String)`:**
1. Read current token and expiry from `Store`.
2. If token is absent or within 60 seconds of expiry: call Copilot's
   `/copilot_internal/v2/token` endpoint with the device-flow access token
   from `Store`.
3. Parse `token` and `expires_at` from the JSON response.
4. Update `Store` and call `LLM.Auth.Save`.
5. Return the valid token.

**Error handling:** HTTP failure or JSON parse error raises
`Auth_Error`; caught in `LLM.Providers.GitHub_Copilot.Send` and converted to
a non-recoverable turn error.

---

### 5.22a `LLM.Auth.Codex`

**Purpose:** Manages OpenAI Codex subscription OAuth credentials (ChatGPT
Plus/Pro).  Complements `LLM.Auth.GitHub_Copilot`; shares the same
`Provider_Credentials` record with the `Account_Id` field populated.

**OAuth constants:** client_id `app_EMoamEEZ73f0CkXaXp7hrann`, issuer
`https://auth.openai.com`, scope `openid profile email offline_access`,
JWT claim path `https://api.openai.com/auth`, callback redirect
`http://localhost:1455/auth/callback` (port 1455, bind host
`127.0.0.1`).  The token endpoint honours `COYOTE_CODEX_TOKEN_URL` for
tests.  The OAuth User-Agent is `coyote/0.1.0-dev`.

**`Make_Pkce`:** Generates a 43-character verifier from the unreserved
charset and its S256 challenge (base64url SHA-256, no padding) using the
`sha2` Alire crate.

**`Build_Authorize_Url`:** Constructs the authorize URL with
`response_type=code`, the client id, encoded redirect URI and scope, the
S256 challenge, a caller-supplied state, `id_token_add_organizations=true`,
`codex_cli_simplified_flow=true`, and `originator=coyote`.

**`Account_Id_From_Jwt`:** Decodes the unpadded base64url JWT payload and
returns the `chatgpt_account_id` string from the namespaced
`https://api.openai.com/auth` claim.  Returns "" for malformed tokens or
absent claims — callers hard-fail login and dispatch when the account id
cannot be extracted.

**`Exchange_Code`:** POSTs `grant_type=authorization_code` with code,
redirect URI, client id, and verifier to the token endpoint.  Requires
`access_token`, `refresh_token`, and a positive `expires_in`; raises
`Auth_Error` otherwise.  The account id is extracted from the new access
token.  The caller owns persistence.

**`Refresh_Token`:** POSTs `grant_type=refresh_token` with the stored
refresh token and client id. On success, updates access token, expiry,
and (when rotated) the refresh token; if the response omits
`refresh_token`, retains the previous refresh token. Re-extracts the account
id from the new access token, retaining the previous value when the fresh
token omits the claim. Persists the result under the `"codex"` key of
`~/.coyote/auth.json`. Initial `Exchange_Code` login continues to require
`access_token`, `refresh_token`, and positive `expires_in`.

**`Token_Expired` / `Ensure_Valid` and recovery:** The token is expired when
`Expires_Ms` is within five minutes of the current epoch-millisecond time.
`Ensure_Valid` and rejected-token recovery acquire the stable
`LLM.Credential_Locks` Codex refresh lock, then the short-lived auth-store lock
when needed; this is the required lock order. After acquiring the refresh
lock, both operations reload `auth.json` and treat the stored Codex credential
as authoritative, including a missing or empty value after logout. Refreshes
are therefore coordinated across tasks and processes, and a concurrent waiter
uses credentials written by the lock holder instead of refreshing needlessly.
The refresh lock is released on process exit or crash by the kernel.

**Credential lock facility:** `LLM.Credential_Locks` uses stable lock files
with Linux `flock`, opened with `O_CLOEXEC | O_NOFOLLOW` and mode 0600. Lock
files are not unlinked during normal operation, avoiding inode-splitting races.
Acquisition polls every 50 ms against a monotonic deadline no more than 60
seconds away and accepts cancellation; cancellation propagates as
`LLM.HTTP.Curl_Error` from optional Codex Ensure/recovery cancellation inputs.
The facility is platform-specific to Linux/glibc. If refresh succeeds, its
credential update is persisted before a late cancellation check and any
request replay.

**Credential persistence and public saves:** The auth store uses an exclusive
short-lived store lock to read/merge/write. Updates preserve other providers;
malformed existing JSON causes a refusal to overwrite. A unique mode-0600
same-directory temporary file is atomically renamed over `auth.json`. All
public Codex saves, including login and logout, acquire the refresh lock before
the store lock. Private child persistence takes only the store lock, avoiding
lock-order inversion.

**Token HTTP timeout:** Codex token POSTs use a 10-second connection timeout
and a 30-second total timeout. Defaults for all other HTTP requests remain
unchanged.

---

### 5.22b `LLM.Auth.Codex.Login`

**Purpose:** Browser OAuth login flow for the OpenAI Codex subscription.

**`Browser_Login`:** Generates PKCE material and a random 16-byte hex
state, opens an INET listener on `127.0.0.1:1455`, invokes the caller's
`Open_Authorize_Url` callback with the authorize URL, then polls with a
selector in a 1-second loop until one of: the browser redirect delivers
`code` and matching `state`; the caller supplies a code through
`Provide_Manual_Code`; `Cancel` is called; or the 300-second deadline
passes.  The callback response is a minimal HTML "login complete" page.
On success the code is exchanged via `LLM.Auth.Codex.Exchange_Code`, the
account-id claim is validated, and the credential is persisted under the
`"codex"` key.  Progress phases (Listening, Waiting_For_Browser,
Callback_Received, Exchanging_Token, Done) are reported through the
optional `On_Progress` callback.  Errors raise `Login_Error`.

---

### 5.23 `LLM.Model_Registry`

**Purpose:** In-memory catalogue of known models, initialized at session start and
refreshable at runtime through the serialized agent-task command path.

**`Model_Info` record:** provider, model_id, display_name, context_window,
wire_format (`"openai-completions"` or `"anthropic-messages"`), supports_thinking.

**`Available_Models → Model_Info_Array`:** Returns all registered models from
all providers for which an API key is present.

**`Refresh_GitHub_Copilot`:** Uses the access token already stored in
`~/.coyote/auth.json` when it is present and non-expired (checked via
`LLM.Auth.GitHub_Copilot.Token_Expired`).  No live token refresh is
performed at startup — token refresh is deferred to the provider's `Send`.
The catalogue load (`Load_Catalogue`) is wrapped in an exception handler;
any failure (network error, expired subscription, 401 Unauthorized, JSON
parse error) is silently swallowed, leaving the Copilot portion of the
registry empty.  When the cached token has expired or credentials are
absent, the procedure returns early without touching the registry.

**`Lookup` for `"github-copilot"`:** Returns a `Default_GitHub_Copilot_Model`
with conservative limits and a model-ID-based wire-format heuristic: model
IDs containing `"claude"` → `"anthropic-messages"`, all others →
`"openai-completions"`.  `Not_Found` is no longer raised for unknown
Copilot model IDs, so the agent can start and operate even when the Copilot
catalogue has not been loaded.

**`Refresh_Codex`:** Populates the registry from the live Codex
subscription catalogue served by `LLM.Providers.Codex.Catalogue` (GET
`https://chatgpt.com/backend-api/codex/models?client_version=99.0.0`)
when `~/.coyote/auth.json` contains a `"codex"` credential entry.  Hidden
entries (`visibility` other than `"list"`) and entries without a `slug`
are excluded.  All model attributes are fetched: `context_window` and
`max_context_window` from the backend (the registry reports
`max_context_window` as `Context_Window` when present, matching how
other providers advertise the model's ceiling), reasoning capability from
a non-empty `supported_reasoning_levels`, tool support from
`supports_parallel_tool_calls`, and image support from `image` in
`input_modalities`.  `Max_Tokens` is 0 — the Codex backend rejects
`max_output_tokens` and the provider already omits that field — and cost
is zero (subscription billing).  The catalogue is cached for 24 hours in
`~/.coyote/codex_models_cache.json`; a stale cache is used only after the
live fetch and its guarded one-time HTTP 401 recovery fail, and an empty
registry results when no cache exists. A fresh cache is returned without a
network request. Live fetches first call `LLM.Auth.Codex.Ensure_Valid`; this
supersedes the previous no-refresh-during-catalogue policy. Without
credentials the Codex portion of the registry stays empty.

**`Lookup` for `"codex"`:** Unknown Codex model IDs raise `Not_Found`
rather than returning a fabricated default.  The live catalogue is the
single source of Codex model information; listing a model that the
subscription cannot use is an error instead of a silent fallback.

---

### 5.24 `LLM.Providers`

**Purpose:** Defines the abstract `Provider` tagged type and the `Send`
interface.

**`Send` primitive:**
```
procedure Send
  (P        : in out Provider;
   History  : LLM.Types.Message_Vectors.Vector;
   Tools    : LLM.Tools.Descriptor_Array;
   Settings : LLM.Settings.Config;
   On_Event : not null access procedure (E : LLM.Events.Agent_Event'Class));
```

All concrete providers override this primitive. No other primitives are
defined in the abstract package.

---

### 5.25 `LLM.Providers.OpenRouter`

**Purpose:** OpenRouter adapter. Delegates to
`OpenAI_Responses.Provider` (not Completions). OpenRouter's Responses endpoint is a drop-in for
OpenAI Responses and is **stateless**: `store: true` and
`previous_response_id` are rejected with HTTP 400.

**`Create` function:** Sets base URL to `https://openrouter.ai/api/v1`
(overridable via `COYOTE_OPENROUTER_BASE_URL`) and sets the
`HTTP-Referer` and `X-Title` headers required by OpenRouter.

**`Send`:** Resolves the API key (`OPENROUTER_API_KEY` / models.json),
refreshes the catalogue, then forwards to
`OpenAI_Responses.Send_Request`.

**`Customize_Request`:** Delegates first to the Responses provider's
reasoning-effort customization, then adds `session_id` when the provider was
constructed with a non-empty coyote session UUID. The field groups Broadcast
observability traces and does not change the stateless Responses request
semantics. The agent supplies its stable OpenRouter Broadcast identifier to
both normal agent turns and compaction requests. Root and ordinary sessions
default that identifier to their active coyote session UUID; subagents inherit
`COYOTE_OPENROUTER_SESSION_ID` unchanged, recursively. That variable is kept
separate from `COYOTE_SESSION_ID` and `COYOTE_PARENT_SESSION`.

**Catalogue package `OpenRouter.Catalogue`:** Fetches
`https://openrouter.ai/api/v1/models`, caches to
`~/.coyote/openrouter_models_cache.json`. Each entry is parsed into a
`Catalogue_Entry` record (id, display_name, context_length, pricing).
`Catalogue_Entry` record (id, display_name, context_length, pricing).

---

### 5.26 `LLM.Providers.OpenCode_Go`

**Purpose:** Routing provider for OpenCode Go. Selects wire format based on
model ID, in the same pattern as GitHub Copilot.

**`Create` function:** Accepts a `Session_Id` (default empty) stored in the
provider record. `LLM.Agent` passes the stable `Session.Session_UUID`.

**`Send` procedure:**
1. Inspect model ID via `Catalogue.Wire_Format_For`: Anthropic-messages
   models → `Anthropic_Messages.Provider`; Responses-wire models →
   `OpenAI_Responses.Provider`; all others → `OpenAI_Completions.Provider`.
2. Construct the delegate with OpenCode Go's base URL (read from settings or
   default `https://opencode.ai/zen/go`, appending `/v1` for the
   OpenAI-compatible endpoints).
3. Add the `x-opencode-session` header required by the OpenCode Go gateway
   (PCR-099) to the delegate when a session ID is set.
4. Forward the call.

**Authentication:** Bearer token resolved from `OPENCODE_API_KEY` or the
`providers.opencode-go.apiKey` setting.

**Catalogue package `OpenCode_Go.Catalogue`:**
1. Fetches the model-ID list from `https://opencode.ai/zen/go/v1/models`,
   caches to `~/.coyote/opencode_go_models_cache.json`.
2. Cross-references each model ID against the OpenRouter model catalogue
   (using either the live API response or the on-disk cache at
   `~/.coyote/openrouter_models_cache.json`).  Matching is by normalised
   model-ID base name (provider prefix stripped).
3. Populates per-model `Model_Info` records from the matching OpenRouter
   entry: `context_window` ← `context_length`,
   `max_tokens` ← `top_provider.max_completion_tokens`,
   `Reasoning` ← presence of `"reasoning"` in `supported_parameters`,
   pricing sub-fields from the `pricing` object.
4. When a model is not found on OpenRouter, conservative defaults are used
   (context window 128,000, max tokens 16,384, no reasoning).  The
   `Wire_Format_For` function is still consulted for wire-format routing
   (hardcoded per the Go docs endpoint table).

---
### 5.27 `LLM.Providers.Codex`

**Purpose:** OpenAI Codex subscription provider (ChatGPT Plus/Pro plan).
Routes requests to the ChatGPT backend Codex Responses endpoint using
OAuth subscription credentials; not an API-key provider.

**`Create` function:** Accepts a `Session_Id` (default empty) stored in the
provider record.  `LLM.Agent` passes the stable `Session.Session_UUID`.

**`Send` procedure:**
1. Load Codex credentials from `~/.coyote/auth.json` (key `"codex"`) and
   call `LLM.Auth.Codex.Ensure_Valid` to refresh an expired or near-expiry
   access token before dispatch when a Codex request is made. Catalogue
   loading may also refresh credentials when a live fetch is needed. The
   resulting access token and account ID populate the bearer and
   `chatgpt-account-id` headers
   sent on the request.
2. Reject the request when no credential exists ("log in via
   Options > Providers") or when the access token does not carry the
   `chatgpt_account_id` claim.
3. Delegate to `LLM.Providers.OpenAI_Responses.Send_Request` with base
   URL `https://chatgpt.com/backend-api/codex` (overridable via
   `COYOTE_CODEX_BASE_URL`) so requests land on `/codex/responses`.
4. Add subscription-specific headers on the delegate:
   `chatgpt-account-id` (from the JWT), `originator: coyote`,
   `User-Agent: coyote/0.1.0-dev`, `OpenAI-Beta: responses=experimental`,
   `accept: text/event-stream`, and — when a session ID is set —
   `session-id` and `x-client-request-id`.
5. Disable the shared Responses provider's inline cache-breakpoint hints
   (the Codex backend owns cache affinity through `prompt_cache_key`) and
   set `prompt_cache_key` to the session ID clamped to 64 characters.
6. Authentication failures (`LLM.Auth.Codex.Auth_Error`) are converted to
   `Constraint_Error` so retry policy does not retry authentication
   failures.

**Body shape differences from the native OpenAI Responses endpoint:**
`max_output_tokens` is omitted (`Set_Omit_Max_Tokens`); the system prompt
rides in `instructions`; `include: ["reasoning.encrypted_content"]`
enables stateless reasoning replay; `store: false` is sent explicitly
(`Set_Store_Enabled (Delegate, False)`) because the Codex backend rejects
requests that omit the field (HTTP 400 "Store must be set to false").
The shared Responses provider still omits `store` by default so the
native OpenAI wire format is unchanged.

**401 recovery:** The Codex delegate explicitly enables the optional
`Recover_Auth` hook. Native provider delegates leave it disabled by default.
On HTTP 401, the Responses path checks cancellation, reloads credentials under
the cross-process refresh lock, reuses a different valid stored access token
or forces refresh regardless of local expiry, updates bearer and account
headers, checks cancellation again, then
replays the identical request once. A second 401 or refresh/replay failure is
terminal. The rejected response body is withheld from SSE parsing and event
dispatch, preventing an intermediate failed assistant message. Lock acquisition
is cancellable and bounded by a monotonic deadline of at most 60 seconds; a
successful refresh is persisted before the late cancellation check and replay.

---
### 5.27b `LLM.Providers.Codex.Catalogue`

**Purpose:** Loads the live Codex subscription model catalogue and caches
it on disk, mirroring the OpenRouter and Ollama catalogue units.

**Load flow:**
1. Serve `~/.coyote/codex_models_cache.json` without a network request when
   the cache is younger than 24 hours. Otherwise load credentials and call
   `LLM.Auth.Codex.Ensure_Valid` before a live catalogue fetch.
2. GET `{base}/codex/models?client_version=99.0.0` with the current bearer
   token, `chatgpt-account-id`, and coyote originator headers. On HTTP 401,
   reload credentials and perform guarded refresh as needed, update both
   authentication headers, and replay the identical GET once. Only after a
   failed final fetch apply stale-cache fallback, or return an empty catalogue
   when no cache exists. This supersedes the previous no-refresh-during-load
   policy.
   The future `client_version` selects the fullest version-gated
   listing.  `COYOTE_CODEX_BASE_URL` overrides the base for tests.
3. Filter to entries with `visibility` = `"list"` and a non-empty
   `slug`; parse `display_name`, `description`, `context_window`,
   `max_context_window`, reasoning capability
   (`supported_reasoning_levels` non-empty), tool support
   (`supports_parallel_tool_calls`), and image support
   (`image` in `input_modalities`).
4. Cache the raw `models` array with a `fetched_at` timestamp; on fetch
   failure fall back to stale cache, or an empty catalogue when no cache
   exists.  Both degradation paths are reported on standard error
   (PCR-100): a failed fetch with cache logs the stale fallback, a failed
   fetch without cache logs that codex models will be unavailable, and
   `Refresh_Codex` logs unexpected catalogue exceptions instead of
   swallowing them.

   Boolean catalogue fields (for example `supports_parallel_tool_calls`)
   are parsed through a dedicated boolean helper that accepts only
   `JSON_Boolean_Type` values; integer fields must not be reinterpreted
   as booleans (PCR-100).

**No hardcoded model data:** the package carries no model-specific
knowledge; every attribute comes from the backend response.

---
### 5.28 `LLM.Tools`

**Purpose:** Defines tool-control flags and the tool descriptor type.

**`Abort_Flag` protected type:** Single boolean with `Set`, `Clear`, and
`Is_Set` operations. One instance lives in `LLM.Agent.Session`; a pointer
to it is passed into the shell tool executor. The libcurl write callback also
holds this pointer and checks it on each chunk.

**`Pause_Flag` protected type:** Similar to `Abort_Flag`; additionally
provides a `Wait_If_Set` entry that blocks until the flag is cleared (used
by `Agent_Task` to implement the pause/resume handshake).

**`Tool_Descriptor` record:** name, description, parameters JSON schema string.
Tools are described in JSON Schema; `LLM.Agent` serialises them into the
request's `tools` array using the wire format appropriate for the active
provider.

**`Descriptor_Array`:** Unconstrained array of `Tool_Descriptor`. The built-in
shell tool is assembled into a single-element array by `LLM.Agent.Create`
unless `No_Tools` is true.

---

### 5.29 `LLM.Tools.Temp_File`

**Purpose:** Manages tool-result size capping and spill to temporary files.

**`Result_Threshold` constant:** 200 000 bytes. Tool results larger than this
are truncated before being sent to the provider.

**`Truncated (Result : String; Path : out String) → String`:** Writes the
full result to a temp file under `/tmp/coyote_tool_<uuid>`, returns a
truncated string with a notice appended indicating the path where the full
result was written.

**`Cleanup`:** Deletes all temp files created by the current process. Called
at session end.

---

### 5.30 `LLM.System_Prompt`

**Purpose:** Constructs the complete system prompt string from its parts.
Static prose is loaded as one contiguous Markdown resource from
`share/coyote/system-prompt.md`, while capability-dependent sections and
runtime values are rendered by Ada. The resource is found below the
executable-derived `$BASE/share` tree; a nested test executable may use the
parent checkout prefix. Missing or empty resources raise
`LLM.System_Prompt.System_Prompt_Error` rather than silently producing an
incomplete prompt. This covers personality definition, conditional tool-use
instructions, bounded common-math delimiter and visible-source guidance, memory taxonomy,
coordinator guidance, and subagent delegation (REQ-CORE-170..174,
REQ-CORE-180..183, REQ-CORE-190..192). Response-format prose also advertises
Markdown links and session-contained PNG/JPEG image syntax, retained captions,
path/format/resource limits, and text-only fallbacks (REQ-CORE-111). It remains
outside conditional tool sections, including in no-tools prompts. Link guidance
explains desktop activation without claiming editor-specific line navigation.

**`Build (Cwd, No_Tools, Has_Editing_Tools, Agent, Context_Sections,
Skills_Section, Memory_Block, Executable_Path, Coordinator_Mode) → String`:**
Concatenates:

1. **Static resource** — role description, communication style, bounded
   common-math delimiter and visible-source guidance, tool guidance, delegation, coordinator, and
   editing-discipline loaded from `share/coyote/system-prompt.md`.
2. **Capability rendering** — tool descriptor, tool policy variant, coordinator
   variant, and shell-quoted subagent command are rendered into the resource.
3. **Dynamic session sections** — agent text, settings, memory, project
   context, skills, current date, working directory, and shell are appended by
   Ada in their existing order. Assistant responses use the Markdown contract;
   ordinary project instructions remain available.
4. **Personality definition** — terse, direct, pragmatic; no cheerleading or
   conversational interjections; guidance on final answers and intermediary
   updates (REQ-CORE-170).
5. **Math-formatting guidance** — use inline `$...$`/`\(...\)` and display
   `$$...$$`/`\[...\]`; describe the bounded common-math subset, protect code,
   and preserve unsupported input visibly without claiming full TeX support
   (REQ-CORE-173).
4. **Conditional tool-use instructions** — keyed to `Available_Tools`: when
   editing tools exist, prefer them over printing code blocks; when terminal
   tools exist, prefer them over printing commands; when neither exists, print
   code blocks as suggestions (REQ-CORE-171).
5. **Memory taxonomy** — `Memory_Block` from `LLM.Memory`; four-type taxonomy
   with save/retrieval guidance (REQ-CORE-180..183).
6. **Skills_Block** — formatted `<available_skills>` XML from
   `LLM.Skills.Format_Skills_For_Prompt`.
7. **Coordinator guidance** — one conditional template block contains all
   built-in launch instructions. At session creation, `LLM.Agent` enables
   it only with tools enabled and the current process depth below
   `maxRecursionDepth`. `Coyote_Utils.Current_Recursion_Depth` applies the
   same decimal validation as CLI startup: absent means zero; invalid depth
   suppresses guidance in embedded sessions. The block covers early
   delegation of one or two bounded independent tasks for substantial work;
   scoped assignments with read-only defaults and non-overlapping writes;
   the §5.5 `Run_Prompt` grouping rule; user-controlled worker model
   selection (the coordinator must not pass `--model` or set an override;
   manual CLI precedence is unchanged); synthesis and verification of
   results; the two-line worker stdout protocol (session header followed by
   `output` or `error`, no guaranteed usage metadata); and the prohibition on
   fabricating results (REQ-CORE-190..192).
8. **Subagent command** — the active executable image path is shell-quoted and
   reused in the delegation invocation and example; the path may be injected
   for deterministic testing.
9. **Agent_Text** — content of `--agent` argument.

**`Build_Reminder_Instructions (Available_Tools) → String`:** Returns per-turn
reminder text appended to each user prompt: persist until task is completely
resolved; report progress after 3–5 tool calls with varied one-sentence
updates; avoid repeating verbatim plans; preface each tool batch with a
preamble (REQ-CORE-172).

---

### 5.31 `Coyote_App.History`

**Purpose:** Replays a saved session into the frontend for display.

**`Replay (Store : LLM.Session_Store.Session_File;
            Frontend : Coyote_App.Frontend.Instance'Class)`:**
Reads each record from the JSONL file and calls the appropriate `Frontend`
primitive to render it — text blocks, tool calls, turn footers, model-change
notices — in the order they appear in the file. Skips compaction records
(they have no displayable content).

Used at startup when `--session UUID` is supplied: the user sees the prior
conversation rendered before the first new prompt.

**Typed replayed summaries:** Each replayed footer also carries a
`Coyote_Turn_Summaries.Snapshot`. Context and output counts are marked known
only when the session record supplied every field used by replay, so a
recorded zero stays known while an absent field stays unknown. The typed GUI
summary leaves context-window, turn-cost, and session-cost counts unknown
instead of borrowing current live state; it therefore renders a context
count only when the session recorded one and never substitutes the current
model limit. Cache-read and normalized-input counts are recovered from each
assistant call's recorded usage when valid, so new and legacy replays render
the cache meter under the same rule. A Step summary uses the recorded usage
of the assistant call that initiated its tool batch, while the final Turn
summary uses the last assistant call of the turn subject to the completed
stop qualification; absent or invalid values leave the meter omitted. The
legacy display and summary strings are still produced for frontends that consume
formatted text. Replay and resume share the saved usage decoder. A valid
recorded cache read is known when `cacheReadKnown` is true, or when the
read count is positive and the marker is absent. A malformed marker or
count does not establish a cache-read measurement.

---

### 5.32 `Coyote_App.Utils`

**Purpose:** Formatting helpers and Unicode glyph constants for all frontends.

**`UC_*` constants:** Named constants for multi-byte UTF-8 glyphs used in
the text UI (bullet `•`, gear `⚙`, check `✓`, cross `✗`, hourglass `⏳`,
ellipsis `…`, box-drawing characters, etc.). Defined as `String` values using
`Character'Val` for each byte, because Ada `Character` is Latin-1 and code
points > 255 cannot appear as character literals.

**Formatting helpers:**
- `Format_Cost (Dmil : Natural) → String` — formats deci-millicent cost values
  as `$0.0000` strings.
- `Format_Duration (Seconds : Duration) → String` — humanises durations.
- `Truncate_Middle (S : String; Max_Len : Natural) → String` — truncates long
  strings with a middle ellipsis.
- `Format_Turn_Summary (Context_Tokens, Output_Tokens, Ctx_Window, Model_Text,
  Turn_Cost_Dmil, Session_Cost_Dmil, Stop_Reason_Text) → String` — builds the
  bracketed summary for one provider message (e.g. `[ctx 24k/400k (6%) | ^537 out | stop]`).
  Its context value is provider-normalized for that message; it is distinct from
  the current-history occupancy shown in the status bar.
  The `Stop_Reason_Text` parameter (added v1.7) displays the provider stop reason
  (`stop`, `length`, `toolUse`, `aborted`, `error`, `unknown`) when non-empty.
- `Format_Turn_Footer_Display (Context_Tokens, Output_Tokens, Ctx_Window,
  Model_Text, Turn_Cost_Dmil, Session_Cost_Dmil, Stop_Reason_Text,
  Is_Step) → String` — builds turn-footer display text: the summary
  line (if any) followed by a separator.  `Is_Step = False` (default)
  uses a double-line separator; `Is_Step = True` uses a single-line
  separator.  Fork tokens are no longer embedded; each frontend
  receives structured fork data via `Append_Fork_Action` instead.
- `Model_Row_Matches (Provider, Name, Spec, Query) → Boolean` — case-insensitive
  substring match used by the GTK Change Model filter. An empty or
  whitespace-only query matches every row.
- `Format_Model_Picker_Count (Visible, Filtered) → String` — status text for
  the Change Model filter label (`N models` unfiltered, `N matches` filtered).
- `Format_SI_Count (N : Natural) → String` — abbreviates a token count for the
  status and summary `Context used` meters and the status and final-Turn- and
  Step-summary `Cache reuse rate` meters (`950`, `24.3k`, `400k`).
- `Context_Percentage (Context_Tokens, Context_Window : Natural) → Natural` —
  truncated percentage used by the context and cache-reuse meters, returning 0
  when either operand is 0. The status cache-reuse caller supplies the
  qualifying call's normalized prompt total, and the final-Turn- and
  Step-summary callers supply their recorded input totals, as the second
  operand; no model context limit is consulted.
  The multiplication runs in 64-bit arithmetic so a large history estimate
  cannot overflow; a value beyond `Natural'Last` saturates there. The function
  itself does not cap at 100, so the meter text can report more than 100% for
  an over-window estimate while the progress-bar `Fraction` remains clamped
  to [0, 1].

---

### 5.33 Retired `Coyote_App.Frontend.Acme_Win` (historical)

**Purpose:** Acme frontend implementation. Renders agent events as structured
Unicode-glyph-prefixed text in the acme window body.

**State:** Holds a `Nine_P.Client.Fs` connection (opened from `Agent_Task`).
Tracks `Current_Tool_Name` for the `End_Tool` label.

**Key rendering choices:**
- `Append_Text` — writes tokens directly to `/winid/data` via 9P append.
  Sets addr to `$` before each write so text lands at the end.
- `Begin_Tool` — writes a tool-header line with the gear glyph, tool name,
  and a plumb token (`coyote-session+UUID/tool/TOKEN`) for button-3 navigation.
- `End_Tool` — appends check (✓) or cross (✗) and elapsed time.
- `Append_Notice` — prefixes line with `[!]` (error), `[~]` (warning), or `[i]` (info).
- `Append_Fork_Action` — formats and writes the `coyote-fork+PID/UUID/N[/S]`
  plumb token as plain text in the window body.  A button-3 click on the
  token triggers a fork via the plumber.
- `Read_Prompt` — blocks on `App_State.Wait_Prompt` (entry called by
  `Acme_Event_Task` when the user sends a "Send" event).
- `Shutdown` — writes a footer line; calls `App_State.Signal_Shutdown`.

---

### 5.34 `Coyote_App.Frontend.GUI`

**Purpose:** GTK3 frontend implementation. Drives the conversation view via
the `Coyote_GUI.Updates` queue.

**State:** Holds an access to the `GtkApplicationWindow`, the native
`Coyote_GUI.Conversation_Stack`, and a reference to the `Prompt_Queue`. A
menu-bar action map provides Compact, Pause, Resume, New Session, and model
selection commands. The native vertical `Gtk.Box` stack is constructed at
startup and is the sole GTK conversation presentation (see §5.15).

**Key rendering choices:**
- The main window uses one vertical `Gtk.Box` with the expanding conversation
  scroller first, followed by a horizontal `Gtk.Separator`, a padded prompt
  control area, a second horizontal `Gtk.Separator`, and a padded persistent
  status area. Bold captions distinguish field names from their values
  without changing theme colors or adding borders. A small caption-to-value
  gap keeps each pair together. The three groups share an outer
  `Coyote_GUI.Footer_Group`, with larger gaps between groups than between
  fields and extra space between wrapped rows. The outer flow wraps
  whole groups when they do not fit side by side. An individual group too
  wide for a line takes the available width and wraps its whole fields.
  Both levels use natural widths for the current font and theme and leave
  trailing space rather than stretching cells. A field is ellipsized only
  when its natural width exceeds a line by itself; the full value remains
  selectable and copyable and is exposed as a tooltip.
  Every text field value is a single-line, borderless, read-only,
  selectable and copyable label with a mnemonic caption; the field set is
  fixed, and an unavailable value is never removed. No fixed pixel width,
  character count, or field-count cap governs the group layout.
  - **Status and context** carries the selected agent's latest lifecycle
    message in a single-line `Status` field and a `Tools` count field
    (`N completed, M running`). The `Context used` meter overlays a label on
    the native `Gtk.Progress_Bar` so no separate text row is needed. The
    meter chooses its width from the readout at the current theme and font,
    so the token and percentage text remains inside the bar without a fixed
    meter width. It shows `used of limit tokens (P%)` using SI counts, fills
    from `min(tokens, limit) / limit`, and shows `Unavailable` with an empty
    fraction when the context limit is unknown. The status bar and transcript
    summaries share `Coyote_GUI.Footer_Fields` for cell construction and meter
    sizing.
    The `Cache reuse rate` meter sits next to `Context used` and uses the same
    overlay and natural-width policy. It reports the selected agent's latest
    completed call with a normal, length, or tool-use stop: provider-reported
    cached prefix reads over that call's provider-normalized prompt token
    total. Cache writes are not counted as reuse. It shows SI-abbreviated
    cached and input token counts with the percentage, fills from
    `min(cached, prompt) / prompt`, and exposes the exact counts in its
    tooltip. It shows `Unavailable` with an empty fraction when the call has
    no explicit cache-read count or a zero normalized total; an explicit zero
    read with a positive total is a measurable zero. A legacy record without
    the known marker recovers a positive read only when a normalized total is
    also present. Resume seeds both values from the latest qualifying
    assistant message, while new and reset sessions show `Unavailable`.
  - **Model and settings** carries the selected agent's `Current model` and
    `Thinking`, the coordinator-global `Subagent model` and `Subagent
    thinking`, and `Sandbox`. The subagent fields describe a new launch and
    do not change when another agent is selected; each shows ` (Override)`
    independently while its corresponding runtime override is active.
  - **Session** carries `Working directory` and the full `Session`.
  - **Turn and step summaries** appear after a completed exchange or step as
    a wrapped `Coyote_GUI.Footer_Group` of labeled fields, using the same
    `Coyote_GUI.Footer_Fields` cells as the status bar. With a typed
    snapshot, only populated values are shown among `Context used`, `Output`,
    `Turn cost`, `Session cost`, `Model`, `Stop reason`, and
    `Cache reuse rate`.
    `Context used` is a native `Gtk.Progress_Bar` only when both a
    used-token count and a positive context limit are known; with a known
    count and no limit it is text only, and with no count the field is
    absent. A `Cache reuse rate` meter appears beside it when the snapshot
    has a known cached-read count and a positive normalized recorded input
    total. The final Turn summary measures its final model call; a Step
    summary measures the assistant call that initiated its tool batch. Each
    shows the frozen cached-read share of that call's input, with SI counts
    and the truncated percentage, needs no model context limit, and renders
    a measured zero. An absent or invalid pair, or a zero input total, omits
    the field. The Step tooltip names the model call for this step; the final
    tooltip names the final model call of this turn. A replayed summary uses
    session-recorded counters, never substitutes the current limit, and
    renders the cache meter when the recorded pair is valid. When typed data
    is unavailable, the previous formatted summary label remains the
    fallback. Step-footer timing and Plain output are unchanged.

  Context and status updates are typed `Coyote_GUI.Update` values applied only
  by the GTK main-task drain; the conversation footer remains independent.
  `Set_Status_Snapshot` replaces the typed model/thinking/sandbox/cwd/session/
  tool and cache-reuse snapshot for one runtime agent, and
  `Set_Context_Progress` remains a separate update. The latest status message,
  tool counts, context occupancy, and cache-reuse data are cached per runtime
  agent and are not built from retained conversation history, so replay and
  clear cannot overwrite them with historical status text; session resume
  still emits one fresh context update for the restored session and publishes
  the restored cache-reuse snapshot, while a new or reset session clears it.
  The selected agent's cache is re-rendered when the agent tree selection
  changes. This makes the work area, control area, and status area explicit
  without changing the conversation's expansion policy. The arrangement
  follows the IRIX guidance for a work area above a control area and a status
  area along the bottom.
  **Help targeting:** The status container and every footer field carry the
  `coyote-help-status` widget name and a button-press handler, so Click for
  Help resolves to the Status Area topic from anywhere in the footer. The
  existing Help menu entries, including Overview, are unchanged.
- The agents panel is a modeless `coyote : Agents` independent top-level
  companion window associated with the main coyote window, but not transient
  for it. It contains a narrow, resizable tree view whose root row
  is the main agent; recursively launched subagents appear beneath the agent
  that launched them. Each row identifies the agent label and lifecycle state.
  The window is visible by default and can be hidden or reopened through
  `View → Agents Window`; closing it hides only the support window. Selecting a
  row switches the shared conversation view to that agent's retained
  conversation state, restores its latest cached status in the status bar, and
  makes the selected live agent the target of typed prompts and applicable
  agent controls. Status updates from unselected agents are cached without
  replacing the visible status; lifecycle state is shown until that agent
  reports status. Completed, aborted, failed, and
  disconnected rows remain selectable for review only while their originating
  session remains active, but cannot receive new prompts after their process
  has ended. A successful New Session, session Switch, or in-place Fork
  replacement resets the entire tree and its retained in-memory histories and
  selects the root in Ready; ordinary conversation Clear does not reset the
  tree. A GUI Fork opened as an independent physical window uses its own
  session and does not clear or alter the original window's tree or histories.
- The agents panel is a virtual window manager for organization only. It does
  not merge agent conversations, make subagents persistent, or map a separate
  desktop window for each coordinator-launched subagent. The child process
  retains the existing initial-prompt, steering-while-active, final-response,
  and exit lifecycle. When a subagent row is inserted, the GTK frontend expands
  that row's ancestor chain so the newly added virtual window is immediately
  visible without expanding unrelated branches.
- All `Append_Text`, `Begin_Tool`, `End_Tool`, etc. calls enqueue a
  `Coyote_GUI.Update` record onto `Coyote_GUI.Updates`. A GLib idle handler
  drains the queue on the GTK main-loop thread and dispatches it to
  `Coyote_GUI.Conversation_Stack`. Markdown parsing and widget mutation occur
  on the GTK main task.
- `Read_Prompt` — blocks on `Coyote_GUI.Prompt_Queue.Dequeue`.
- **Preferences dialog:** `Options → Preferences...` is constructed and operated
  on the GTK main task. Its two shared-picker buttons edit the default model
  and default subagent model; each picker selects a model and thinking level
  together. There is no standalone thinking control. Picker clicks update only
  draft state and the button label; no queue item is sent until Save, and
  Cancel discards every draft. Save enqueues one typed `Set_Preferences`
  record carrying `Thinking` and `Subagent_Thinking`, so the agent task
  persists `defaultThinkingLevel` and `defaultSubagentThinkingLevel` without
  mutating the active `LLM.Agent.Session`. In the subagent picker, `Use
  default model` clears only the model draft and the thinking inherit choice
  clears only the thinking draft; explicit `Off` is distinct from inherit.
  The dialog also edits persistent defaults for sandbox profile, maximum
  subagent recursion depth, completion notifications, price-display mode, and
  the ordered additional skill-directory list. The price-display combo offers
  SI prefixes ($/tok) and dB ($/tok), and the selected mode applies when the
  Change Model dialog is next opened. The directory list uses a
  single-selection list, a folder chooser for `Add Directory...`, and explicit
  `Remove Selected`, `Move Up`, and `Move Down` actions. The agent task
  performs the atomic settings-file update and sends a success or failure
  notice back through the frontend. On successful persistence, the
  notification setting is applied to the current GUI through
  `Coyote_GUI.Updates`.
- **Menu and window conventions:** The main menu is ordered `File`, `Edit`,
  `View`, `Agent`, `Options`, `Help`, with Help rightmost. The Edit menu
  provides Cut, Copy, Paste, Select All, and Deselect All. The View menu
  includes the check item `Agents Window`, which shows or hides the modeless
  `coyote : Agents` support window. Agent Stop, Pause, and Resume are disabled
  when they cannot apply. Agent provides `Models...` for the current session
  and `Subagent Model...` for coordinator-wide future-launch overrides; there
  is no Thinking Level submenu or `Ctrl+1` through `Ctrl+6` accelerator. The
  shared model picker is the sole GUI thinking-level selector. Support windows
  close or hide on Ctrl+W without shutting down the main application. The main
  title identifies coyote and an
  optional instance label without lifecycle status. Dialogs and support
  windows other than the Agents Window use application-prefixed titles and are
  transient for the main window; the Agents Window is an independent
  top-level companion so a tiling window manager may tile it. The status area
  carries the selected agent's lifecycle state as the newest activity entry.
- **Help menu:** Click for Help, Overview, task topics, Index, and Keys &
  Shortcuts launch the corresponding Mallard topic in Yelp. Product
  Information is an in-process dialog built from
  `Coyote_Help.Product_Information_Text` so name, version, and license remain
  available when Yelp is missing. It presents the themed `coyote` application
  icon at a prominent 96-pixel size above that text. The root URI is
  help:coyote; topic URIs use `help:coyote/<topic>`. F1 opens Overview.
  Shift+F1 and Help → Click for Help arm a question-mark cursor on the whole
  main window; a generic GTK event handler consumes the next left click before
  widget activation and opens the mapped contextual topic. If Yelp is
  unavailable, the frontend emits an error notice. Conversation tool/action
  handling remains a separate canvas callback.
- **Sandbox Profiles manager:** `Options → Sandbox Profiles...` opens one
  reusable, modeless co-primary titled `coyote : Sandbox Profiles`. It is
  constructed on the GTK main task, remains transient for the main window, and
  owns no agent task. A left single-selection profile list is paired with one
  always-visible editable profile form. The manager keeps multiple typed
  in-memory drafts, marks dirty drafts in the list, stages New and Duplicate
  without writing files, validates and saves all dirty drafts with Save, and
  reloads persisted state with Cancel. Rename and Delete are intentionally
  absent from this UI. The five editable rule collections are presented by
  one single-selection `GtkTreeView` backed by a three-column `GtkListStore`:
  visible Rule category and Path columns plus a hidden numeric rule key. Rows
  are ordered by category and preserve path order. A shared bottom
  action row provides Add Path, Edit Selected, and Remove Selected. Add and
  Edit use an arbitrary-text path dialog; Add also chooses the rule category,
  preserving path spelling and missing paths. The device category validates
  path syntax on Save and explains that every command gains device access.
  Profile persistence is
  synchronous local backend access; a failed Save retains unsaved drafts and
  reports failed profiles. Use Profile enqueues typed `Set_Sandbox` for the
  selected agent. The existing Agent → Sandbox Profile... and Ctrl+Shift+S
  quick chooser remains distinct.
- **Providers manager:** `Options → Providers...` opens one reusable,
  modeless support window titled `coyote : Providers`, transient for the
  main window and constructed on the GTK main task.  A single-selection
  `GtkTreeView` (Provider and State columns) lists every implemented
  provider — OpenAI Codex (ChatGPT Plus/Pro), GitHub Copilot, OpenAI
  (Responses API), Anthropic Messages, OpenRouter, OpenCode Go, and Ollama
  Cloud — with credential state read live from `~/.coyote/auth.json` and
  `LLM.Settings.Resolve_Api_Key`.  A detail frame shows the selected
  provider's status plus either the ChatGPT account id (subscription rows)
  or a masked key preview (API-key rows; material shorter than nine
  characters is never echoed).  Buttons enable per state: Codex offers
  Login (browser OAuth via `LLM.Auth.Codex.Login`, run in a background task
  polled by a 250 ms GLib timeout so widgets stay on the main loop),
  Refresh (force token refresh via `Ensure_Valid`), and Logout (clears the
  credential entry).  API-key providers offer Enter/Set Key... (a modal
  dialog with a non-visible entry writing through `LLM.Auth.Save_Api_Key`),
  Refresh (a queued model-catalogue refresh), and Logout (removes only the
  stored `apiKey` field).  Copilot rows report state but keep credential
  management in the CLI.  Ctrl+W and the window close button hide the
  window without destroying the instance, matching the Sandbox Profiles
  manager.
- **Desktop identity and session roles:** The GUI sets the themed `coyote`
  icon name and a stable main-window role. After session creation, resume, or
  switch, the agent queues the session identifier through `Coyote_GUI.Updates`;
  the GTK idle drain sets role `coyote-session-<UUID>`. This uses GTK/GDK
  window-manager identity without sharing GTK widgets across tasks. Native
  session-manager command serialization is not available through the GTK3
  API used by this build and remains a documented qualification limitation.
- **Selection transfer:** The conversation renderer derives one plain-text
  selection value for both Ctrl+C and the desktop PRIMARY selection. Mouse
  selection and Ctrl+A publish PRIMARY without changing CLIPBOARD. A middle
  click in the prompt converts the pointer to a buffer iterator and pastes
  PRIMARY asynchronously at that position without selecting the inserted text.
- **Model picker:** `Coyote_GUI.Model_Picker` owns the shared modal
  searchable and sortable `GtkTreeView` used by `Agent → Models...`
  (`Ctrl+M`), `Agent → Subagent Model...`, and the two model buttons in
  Preferences. Model and thinking are chosen together in one dialog. A
  `GtkSearchEntry` filters rows through `GtkTreeModelFilter` +
  `GtkTreeModelSort` using `Model_Row_Matches` on provider, display name, and
  hidden `provider/id`. The thinking combo offers `Off`, `Minimal`, `Low`,
  `Medium`, `High`, and `X-High`; the subagent and Preferences-subagent
  invocations also offer an inherit entry. `Off` is an explicit level and is
  distinct from inherit. The dialog deliberately has no default response:
  selection commits only when the `_Select` button is activated, so Enter or
  row activation cannot bypass the thinking choice. The optional `Use default
  model` row returns a `Use_Default` result and clears only the caller's model
  selection; the chosen thinking value is returned separately. The picker
  returns a typed selection and never changes agent state or saves settings.
  `Agent → Models...` opens with the coordinator's current model and
  thinking and enqueues `Set_Model` with both values for the current session.
  `Agent → Subagent Model...` targets the root coordinator, opens with the
  current runtime model and thinking overrides (or the default/inherit
  entries), and enqueues `Set_Subagent_Model` with `Override_Spec` and
  `Override_Thinking`. Preferences invokes the same picker for its default
  model and default subagent model buttons; clicks update only draft state
  until Save enqueues `Set_Preferences`.
  **Subagent settings readout:** `Agent → Subagent Model...` sets independent
  runtime-only overrides for subsequently launched subagents. The agent task
  stores them in the package-level `Subagent_Model_Override_State` protected
  object, sets `COYOTE_SUBAGENT_MODEL` and `COYOTE_SUBAGENT_THINKING_LEVEL` in
  the process environment (empty strings clear the corresponding override),
  and confirms the change with a notice. After each override change and at
  bootstrap, New Session, settings-save, catalogue-refresh, and coordinator
  model/thinking-change boundaries that can alter the result, the agent task
  calls `LLM.Agent.Effective_Subagent_Model` and
  `LLM.Agent.Effective_Subagent_Thinking` and publishes
  `Publish_Subagent_Settings`. That operation enqueues
  `Set_Subagent_Settings_Readout` with `Text` = effective model and `Text2` =
  effective thinking, each carrying its own ` (Override)` marker. Model
  resolution remains read-only and follows the child precedence:
  `COYOTE_SUBAGENT_MODEL`, then the persistent
  `defaultSubagentProvider`/`defaultSubagentModel` pair, then the ordinary
  default provider/model, then a slash-qualified `defaultModel`, then the
  first catalogue entry; it returns `""` rather than raising when nothing
  resolves. Thinking resolution follows `COYOTE_SUBAGENT_THINKING_LEVEL`, then
  `defaultSubagentThinkingLevel`, then the coordinator's current thinking
  level, then `off`. The GTK drain applies both readouts regardless of the
  selected agent. Because they describe a *new* launch, the subagent fields
  are independent of the selected agent's own model and thinking, which
  continue to come from that agent's status snapshot.
  Typeahead is disabled; a count label shows `N models` or `N matches`; Escape
  clears a non-empty query, then cancels the dialog. The search row also contains
  the IRIX-compliant `_Refresh` pushbutton. It queues `Refresh_Models`, leaving
  catalogue work on `Agent_Task`; completion is delivered as
  `Model_Registry_Refreshed` and rebuilds the existing list store on the GTK main
  task while preserving the query and selected model where possible.
- **Completion notifications:** `Run_GUI` disables the feature for subagents and
  one-shot executions. For eligible runs, the agent task queues a completion
  update after `Session_Stats_Event`; the GTK idle callback checks
  `Gtk.Window.Is_Active` and calls `Coyote_Notify` only for an inactive window.
  Missing notification daemons and delivery failures are non-fatal.
- `Clear_Conversation` — queues a `Clear_Conversation` update; the GTK idle
  callback clears the active conversation renderer. The agent task uses this
  when handling the `New_Session` or `Clear` command.
- `Set_Stats_Summary` — not part of the abstract interface; queues a typed
  `Set_Stats` snapshot so `Coyote_GUI.Session_Stats_Window` refreshes its
  reusable modeless support window on the GTK main-loop thread.  The window
  is transient for the main window, grouped into selectable read-only Session,
  Last Turn, and Session Totals values, uses desktop font settings, keeps the
  report area scrollable, and provides Close and Ctrl+W.  `Clear_Stats` resets
  the report after a new session or session switch; ordinary conversation
  clearing does not alter session totals.
- **Keyboard navigation:** When a conversation text view has focus, the outer
  conversation viewport handles vi-style `j`/`k` line movement, `g` to the
  top, `G`/Shift+`g` to the bottom, Ctrl+D/Ctrl+U page movement, and native
  wheel scrolling. Prompt editing, agent-tree navigation, list navigation, and
  other controls retain their native key behavior. Focusable tool and fork
  controls remain reachable through GTK traversal and activate with Enter,
  keypad Enter, or Space. Escape cancels armed contextual Help; otherwise the
  main-window Escape accelerator performs Stop. Dialog support windows may
  close or hide on Escape; the Agents Window uses Ctrl+W for hide, and
  Deselect All is available from Edit and Ctrl+Shift+D.
- **Accessibility:** Send and Stop use text labels as well as icons. Native
  GTK conversation components expose their labels, selectable text, and
  focusable actions through GTK accessibility. Native text components provide
  local selection and the GTK theme supplies the active presentation colors.

- `Shutdown` — calls `Gtk.Main.Quit` from within the idle callback.
- **System font integration** (2026-07-30): On startup the frontend reads the
  system default proportional font family and point size from
  `Gtk.Settings.Get_Default` (`gtk-font-name` property) and uses these
  values as the baseline for the conversation view, prompt area, and status
  bar (all use the same family and size at zoom level 0).  Zoom (+/-)
  adjusts ±1 pt from the system baseline.  The previous hardcoded
  `"sans 11"` baseline is kept as a fallback if the system-font read fails.
- **Auto-scroll toggle** (2026-07-30): The conversation view auto-scrolls to
  the bottom during streaming via an `Auto_Scroll` flag (initially `True`).
  A `View → Auto-scroll` check menu item lets the user toggle this behaviour
  on or off.  When enabled, the `GtkAdjustment::changed` handler snaps the
  viewport to the bottom on every adjustment change (triggered by new content
  arrival).  When disabled, the viewport stays wherever the user has scrolled
  — there is no automatic detection or override of user-initiated scrolling.
- **Menu keyboard accelerators** (2026-09-05): The main GTK window attaches
  visible accelerators through one `Gtk_Accel_Group`. The primary set is
  Ctrl+N (New Window), Ctrl+Shift+N (New Session), Ctrl+O (Open Session),
  Ctrl+Q (Exit), Ctrl+X/C/V/A (Cut, Copy, Paste, Select All),
  Ctrl+Shift+D (Deselect All), Ctrl+, (Preferences), Ctrl+Return (Send),
  Ctrl+L (Clear Conversation), Escape (Stop), Ctrl+Shift+P (Pause), Ctrl+R
  (Resume), Ctrl+M (Models), Ctrl+Shift+S (Sandbox Profile), Ctrl+Shift+C
  (Compact Context), Ctrl+Shift+I (Session Stats), Ctrl+Shift+M (Render Markdown),
  Ctrl+Shift+A (Auto-scroll), Ctrl+F (Find conversation text), and
  Ctrl++/Ctrl+-/Ctrl+0 (Zoom In/Out/Reset).
  These primary accelerators use `Accel_Visible`; every menu and menu entry
  also has a mnemonic where GTK supports one. Help task entries and other
  informational Help items have mnemonics but no independent accelerators.
- **Ctrl+mouse-wheel zoom** (2026-08-15): The conversation `GtkLayout`
  enables `Scroll_Mask` in its event mask, and the frontend connects an
  `On_Conv_Scroll` handler to the layout's `scroll-event` signal.  When
  Ctrl is held, wheel up/down steps the zoom level via `Coyote_GUI.Zoom.
  Step_Zoom` and calls `Apply_Zoom`; smooth-scroll (touchpad) deltas are
  accumulated until they reach one wheel notch.  Ctrl+wheel events are
  always consumed (return `True`) so the viewport never scrolls while
  zooming; plain wheel events return `False` and propagate to the
  scrolled window for normal scrolling.  All zoom entry points (menu
  accelerators and wheel) share the `Coyote_GUI.Zoom` arithmetic,
  including the clamp bounds and the no-change short-circuit.

  This replaces the earlier follow-mode implementation that used
  `Programmatic_Scroll_Count` counter guards and `::value-changed` auto-detection
  to distinguish user from programmatic scrolls, along with a "↓ New output"
  scroll-to-bottom button.
---

### 5.35 `Coyote_GUI.Session_Stats_Window`

**Purpose:** Reusable live GTK support window for cumulative and last-turn
session statistics.

**Window model:** The package creates one modeless `GtkWindow`, transient for
`Coyote_App.Frontend.GUI`'s main window, titled `coyote : Session Stats`. It
has a 420×360 minimum and 560×430 default size, keeps the report area in a
vertical `Gtk.Scrolled_Window`, and places a visible Close button below the
scroll strip. Window-manager delete, Close, and Ctrl+W hide the window rather
than destroying it; later Session Stats commands present and reuse it.

**Presentation:** Session, Last Turn, and Session Totals are grouped in
frames. Each value is a selectable, read-only GTK label so users can copy
identifiers and measurements without entering an edit mode. Labels use the
GTK desktop font family and point size. `Update` changes all values in place;
`Clear` resets the retained snapshot and visible values.

**Currency:** `Coyote_GUI.Session_Stats_Record` is carried by `Set_Stats` in
the agent-to-GTK update queue. The record is retained even if the support
window has not yet been shown. `Clear_Stats` is queued after New Session and
Switch Session; ordinary Clear Conversation does not change statistics.

### 5.36 `Coyote_Help`

**Purpose:** Opens the installed Mallard application documentation in Yelp.

**`Help_URI (Topic)`:** Returns `help:coyote` for an empty topic and
`help:coyote/<topic>` otherwise.

**`Topic_For_Area (Area)`:** Maps each main-window contextual-help area to a
stable Mallard topic ID: `menu` to `ui-menu`, `prompt` to `ui-prompt`,
`controls` to `ui-controls`, `status` to `ui-status`, and all other areas to
`ui-conversation`.

**`Yelp_Available`:** Locates the `yelp` executable on `PATH`.

**`Open (Topic)`:** Locates Yelp, prepends the executable-relative
`$BASE/share` directory to `XDG_DATA_DIRS` when the installed Mallard tree is
present, launches Yelp detached with the Help URI, and restores the parent
process environment. It returns False when Yelp cannot be located or the
launch cannot be started. The GUI converts that result into a visible error
notice.

**`Help_Data_Directory (Executable)`:** Returns `$BASE/share`, using the same
`$BASE` derivation as `LLM.Skills.Install_Base`; it returns an empty string for
an executable outside a `bin/` layout.

**`Product_Information_Text`:** Returns the in-process Product Information
body (application name, crate version, and license) so the Help menu entry
works when Yelp is unavailable.

Mallard source files are installed below `share/help/C/coyote/` by the existing
GPR `Install` artifact declaration. Use `alr install` to install the project
under Alire's default prefix. Yelp owns the Help window, so it is not a GTK
transient child of the coyote main window.

---

### 5.37 `Coyote_App.Frontend.Plain`

**Purpose:** Line-oriented frontend for interactive Plain and one-shot runs.
`Coyote_App.Plain` initializes presentation and delegates the session lifecycle
to `Coyote_App.Headless`, also used by the RPC frontend.

**Rendering:** Interactive presentation goes to standard output; one-shot
presentation goes to standard error, leaving the final result JSON as the only
standard-output record. Thinking text, status, tool output and notices are
rendered as line-oriented text without GTK initialization. Typed turn-footer
data is ignored; Plain renders the legacy formatted `Text`, so line-oriented
output is unchanged.

**Prompt ownership:** The CLI resolves `--prompt`, including reading stdin for
`--prompt -`. The headless runner executes that initial prompt directly and
skips the interactive prompt loop for one-shot runs. Otherwise, Plain
`Read_Prompt` reads another line from standard input; EOF returns an empty
string and ends the loop.

**One-shot result:** Ordinary `--one-shot` retains its single JSON result
(REQ-CORE-121). `--subagent` uses `Coyote_App.Worker_Stdout` to emit the
session header first and an outcome second (REQ-CORE-191), including for
handled failures. The writer checks for a retained session after cleanup.
An empty reply becomes an error. A hard termination can prevent either
record from being emitted; diagnostics stay on stderr.

**Shutdown (PCR-126):** Plain has no asynchronous control channel, so its
control monitor may never receive Start. The monitor's initial selective
accept permits either Start or Shutdown; cleanup can therefore stop an
unstarted monitor, including the no-prompt one-shot error path. Started RPC
monitors continue their normal control loop until Shutdown. The runner then
shuts down the frontend and emits the one-shot result. Offline tests check
JSON/terminal delivery, natural EOF, and child exit; this is not a general
hard-deadline guarantee.

---

### 5.38 `Coyote_GUI`

**Purpose:** Root package for the GUI subsystem. Defines the `Update_Kind`
enumeration and the `Update` discriminated record.

**`Update_Kind` values:** `Append_Text`, `End_Text_Block`, `Append_Thinking`,
`Begin_Thinking`, `End_Thinking`, `Begin_Tool`, `End_Tool`, `Append_Notice`,
`Append_Turn_Footer`, `Set_Tool_Status`, `Set_Mode`, `Set_Stats`,
`Clear_Stats`, `Clear_Conversation`, `Set_Completion_Notifications`,
`Completion_Notification`, `Show_Detail`, `Append_Action_Strip`,
`Set_Source_Directory`, `Set_Status`, `Set_Status_Snapshot`,
`Set_Context_Progress`, `Reset_Agents`, `Set_Session_Identity`, `Resume_Canvas`,
`Canvas_Prompt_Result`, `Canvas_Model`, `Model_Registry_Refreshed`,
`Set_Subagent_Settings_Readout`, `Rpc_Frame`, `Steering_Result`, and `Shutdown`.

**`Update` record:** Discriminant is `Update_Kind`. Each variant carries the
payload fields appropriate to that kind. `Set_Stats` carries a typed
`Session_Stats_Record` containing session/model identity, last-turn values,
and cumulative token/cost totals; `Clear_Stats` carries no payload.
`Set_Status_Snapshot` carries the one-line lifecycle text plus a typed
`Status_Snapshot` record of current model, thinking level, sandbox profile,
working directory, session identifier, tool completed/running counts, and
optional cache-reuse data (`Cache_Read` with its known flag and
`Last_Call_Input`, both from the latest qualifying completed call); context
occupancy is deliberately excluded and travels as the separate
`Set_Context_Progress` update carrying `Context_Tokens` and `Context_Window`.
The RPC frontend encodes the optional status cache pair as `cacheRead` and
`lastCallInput`, emitted together only when the count is explicitly known.
`Set_Subagent_Settings_Readout` carries the effective subagent model in
`Text` and the effective subagent thinking level in `Text2`; either string may
include an independent ` (Override)` marker when its corresponding runtime
override is active. `Append_Turn_Footer` carries the legacy formatted `Text`
and `Text2` summary plus `Turn_Summary`, a presentation-neutral
`Coyote_Turn_Summaries.Snapshot` whose counts distinguish known values from
unavailable ones and may include the summary's same-call cached-read count
and normalized input total for the `Cache reuse rate` meter (the final call
of a Turn summary or the call that initiated a Step's tool batch); when the
snapshot is unavailable, the conversation renders the legacy summary label.

---

### 5.39 `Coyote_GUI.Updates`

**Purpose:** Thread-safe bounded queue from `Agent_Task` to the GTK main loop.

**Protected type `Queue`:** Bounded buffer of `Coyote_GUI.Update` records,
capacity 8 192. Operations: `Enqueue (U : Update; Wake_Needed : out Boolean)`
(blocks when full and atomically reserves the idle source when needed),
`Idle_Done (Keep_Active : out Boolean)` (completes one idle callback and
atomically releases the source when no work remains), `Stop` (closes the queue
and releases blocked producers), `Dequeue (U : out Update; Got : out Boolean)`
(non-blocking; sets `Got := False` if empty), and `Has_Pending`. Updates are
never silently dropped while the queue is open.

**GLib idle handler:** Registered on demand by `Enqueue_Update` when the
queue transitions from empty to non-empty.  On each idle callback, it
drains exactly one item from the queue and dispatches it to the selected
conversation renderer. The callback returns `False` when the
queue is empty, removing the source and allowing the GTK main loop to block
when there is no work.  Processing one item per invocation yields control to
the GLib main loop between updates, allowing pending redraws (priority 120)
to interleave with the drain (priority 200).  The queue-owned source state
prevents duplicate source registration while multiple updates are pending or
a callback is completing.

---

### 5.40 `Coyote_GUI.Prompt_Queue`

**Planned Canvas extension:** `User_Prompt` gains an ordered immutable image
payload, byte accounting and a session-bound submission identity. The table
below describes the current text-only item. See
[SDD-CANVAS §6](coyote-canvas-design.md#6-attach-queue-provider-and-replay).

**Purpose:** Thread-safe bounded queue from the GTK main loop to `Agent_Task`,
carrying typed command payloads via a discriminated `Item` type.

**Protected type `Queue`:** Bounded buffer of `Item` values, capacity 64.
Operations: `Enqueue (I : Item; Accepted : out Boolean)` (non-blocking;
reports rejection when full), `Enqueue (I : Item)` (compatibility wrapper),
`Dequeue (I : out Item)` (blocking entry; `Agent_Task` waits here between
turns), and `Shutdown` (unblocks any waiting `Dequeue`).

**`Item_Kind` discriminant values:**

| Kind | Payload | Purpose |
|---|---|---|
| `User_Prompt` | `Text` | Forward text to the LLM |
| `Stop` | — | Abort the current response |
| `Pause` | — | Pause after the current tool call |
| `Resume` | — | Resume from pause |
| `Compact` | — | Trigger manual context compaction |
| `New_Window` | — | Spawn a fresh coyote GUI window |
| `New_Session` | — | Replace the in-window session with a fresh one |
| `Set_Model` | `Model_Spec`, `Level` | Change the current session's model and reasoning level together |
| `Set_Subagent_Model` | `Override_Spec`, `Override_Thinking` | Set or clear (empty) the independent runtime-only subagent model and thinking overrides used by subsequently launched subagents; publishes `COYOTE_SUBAGENT_MODEL` and `COYOTE_SUBAGENT_THINKING_LEVEL` |
| `Set_Sandbox` | `Profile_Name` | Change the sandbox profile |
| `Switch_Session` | `Session_UUID` | Load a different session by UUID |
| `Set_Preferences` | Preferences record | Persist model, thinking, subagent model and thinking, sandbox, automatic compaction, threshold percentage, recursion-depth, notification, price-display, and skill-path defaults without changing the active session |
| `Shutdown_Item` | — | Queue is closing; `Agent_Task` should exit |

The `Preferences record` contains the selected
provider/model and thinking level, the optional subagent provider/model and
subagent thinking level, sandbox profile, maximum subagent recursion depth,
completion-notification, price-display mode, and the ordered Skill_Paths
vector. Model and thinking fields are independent: an empty subagent model
clears only `defaultSubagentProvider`/`defaultSubagentModel`, while an empty
subagent thinking string clears only `defaultSubagentThinkingLevel`. Empty
strings represent explicit clearing of string defaults except that an explicit
`off` thinking value is persisted as `off`; zero recursion depth disables
subagent spawning. An empty Skill_Paths vector clears `skillPaths`. The GTK task never writes settings
directly; persistence remains owned by the agent task.

---

### 5.40a `Coyote_GUI.Zoom`

**Purpose:** Pure-logic zoom arithmetic shared by the GUI frontend's zoom
entry points (View-menu accelerators and Ctrl+mouse-wheel).  Factored into
a display-independent package so the policy is unit-testable without GTK.

**Public operations:**

- `Zoom_Step_Pt`, `Min_Size_Pt`, `Max_Size_Pt` — step size and hard bounds
  for the effective font point size.
- `Effective_Size_Pt (Level, Base_Pt)` — effective point size for a zoom
  level, clamped to `[Min_Size_Pt, Max_Size_Pt]`.
- `Clamped_Base_Pt (Base_Pt)` — baseline clamped to the same range; used
  as the reference for the display-math scale factor.
- `Step_Zoom (Level, Steps, Base_Pt, Changed)` — advances `Level` by
  `Steps` (positive = zoom in), then walks back out of the clamp plateau
  so a large step request leaves the level at the first level that
  actually maps to the clamped size.  `Changed` reports whether the
  effective point size changed, so callers can skip the (expensive)
  font re-application and redraw when the size is pinned at a bound.

**Design notes:** the plateau walk-back keeps `Zoom_Level` finite even
when a touchpad emits a large accumulated smooth-scroll delta, and lets
zoom-out be immediately responsive after zooming into the clamp.

### 5.41 `Coyote_Utils`

**Purpose:** CLI argument resolution, session prefix stripping, active
executable resolution, and POSIX shell quoting utilities shared by the
entry-point and prompt packages.

**`Active_Executable_Path → String`:** Resolves `/proc/self/exe` with
link resolution on Linux so the running binary path is independent of
`argv[0]`; falls back to the command name when procfs is unavailable.

**`Shell_Quote (Value : String) → String`:** Returns `Value` as one
single-quoted POSIX shell word, escaping embedded apostrophes.

**`Read_Whole_File_Or_Raise (Path : String) → String`:** Reads the entire
contents of `Path` using 8 KB `Stream_IO` chunks, without a line-length
limit. GNAT's `shared=no` gives each read its own stream and file position,
including when another reader has the same path open. I/O errors propagate
so sandbox profile loading can distinguish unreadable files from bad JSON.

**`Read_Whole_File (Path : String) → String`:** Uses the same reader, but
returns `""` when the file cannot be read.

**`Read_File_If_Exists (Path : String) → String`:** Thin wrapper that
delegates to `Read_Whole_File`.  Preserved for backward compatibility.

**`Resolve_Prompt_Arg (Arg : String) → String`:** If `Arg` starts with `@`,
reads and returns the content of the named file; otherwise returns `Arg`
as-is.
**`Resolve_Prompt_Arg (Arg : String) → String`:** If `Arg` starts with `@`,
reads and returns the content of the named file; otherwise returns `Arg`
as-is.

**`Strip_Session_Prefix (S : String) → String`:** Removes a
`coyote-session+` prefix and any trailing path components from a plumb token,
returning just the UUID.

**`Bad_Arg_Error` exception:** Raised when a CLI argument is unrecognised or
malformed; caught in `coyote.adb` and printed to stderr.

---

### 5.42 Retired `Acme` subsystem (historical)

**Purpose:** Root package for the acme subsystem. Defines the
`Win_File_Path` helper.

**`Win_File_Path (Win_Id : Natural; File : String) → String`:** Returns the
9P path `"/<Win_Id>/<File>"` (e.g. `"/42/ctl"`, `"/42/data"`). Used by
`Acme.Window` and `Acme.Event_Parser` to construct VFS paths.

---

### 5.43 Retired `Acme.Window` (historical)

**Purpose:** High-level acme window operations over 9P.

**Key subprograms:**
- `Write_Body (Fs; Win_Id; Text)` — sets addr to `$`, writes `Text` to
  `/Win_Id/data`.
- `Write_Ctl (Fs; Win_Id; Cmd)` — writes a control command string to
  `/Win_Id/ctl`.
- `Write_Tag (Fs; Win_Id; Text)` — appends `Text` to the window tag.
- `Clear_Body (Fs; Win_Id)` — sets addr to `,`, writes empty string to data
  (erases the entire body).
- `Set_Name (Fs; Win_Id; Name)` — writes `"name <Name>"` to ctl.

All subprograms take an explicit `Fs : not null access Nine_P.Client.Fs` so
the caller's task-local connection is used; never shares an `Fs` across tasks.

---

### 5.44 Retired `Acme.Event_Parser` (historical)

**Purpose:** Parses acme event-file records into structured `Event` values.

**`Event` record fields:** `C1`, `C2` (origin and type characters), `Q0`,
`Q1` (character range), `Flag`, `Nr`, `Text` (event text).

**`Parse_Event (Raw : String) → Event`:** Parses one line from the acme event
file. Returns a zero-valued `Event` if the line is malformed.

**`Is_Button2_Exec (E : Event) → Boolean`:** Returns `True` when `C1 = 'E'`
and `C2 = 'x'` (button-2 execute in body).

---

### 5.45 Retired `Acme.Raw_Events` (historical)

**Purpose:** Low-level byte accumulator for the acme event file.

**`Feed (Bytes : String; On_Record : access procedure (R : String))`:**
Buffers bytes and calls `On_Record` for each complete newline-terminated
event record. Handles partial reads that split a record across two `Feed`
calls.

---

### 5.46 Retired `Nine_P` subsystem (historical)

**Purpose:** Root package for the 9P2000 protocol implementation. Defines
`Qid`, `Byte_Array`, and protocol constants (`NOTAG`, `NOFID`, version
string `"9P2000"`).

**No subprograms:** All logic lives in child packages.

---

### 5.47 Retired `Nine_P.Proto` (historical)

**Purpose:** Encodes and decodes 9P2000 T-messages and R-messages.

**Key subprograms:**
- `Encode_Tversion`, `Encode_Tattach`, `Encode_Twalk`, `Encode_Topen`,
  `Encode_Tread`, `Encode_Twrite`, `Encode_Tclunk` — build byte arrays for
  each T-message type.
- `Decode_Rversion`, `Decode_Rattach`, `Decode_Rwalk`, `Decode_Ropen`,
  `Decode_Rread`, `Decode_Rwrite` — parse R-message byte arrays into record
  fields.
- `Encode_String (S : String) → Byte_Array` — length-prefixed UTF-8 string
  per 9P2000 wire format.

**Error handling:** `Proto_Error` exception raised on truncated or malformed
R-message bytes.

---

### 5.48 Retired `Nine_P.Client` (historical)

**Purpose:** 9P2000 client; provides mount, open, read, write, and clunk
over a UNIX socket.

**`Fs` type:** Protected object wrapping a socket file descriptor and a fid
allocator. Each public operation acquires the lock, performs the T/R exchange,
and releases the lock.

**Key operations:**
- `Ns_Mount (Ns_Name : String) → Fs` — connects to the named namespace socket
  (e.g. `"/tmp/ns.user.:0/acme"`), performs `Tversion`/`Rattach` handshake.
- `Open (Fs; Path : String; Mode : Open_Mode) → File` — walks and opens a
  9P file; returns a `File` handle.
- `Read (File; Count : Natural) → String` — sends `Tread`; returns data.
- `Write (File; Data : String)` — sends `Twrite`.
- `Clunk (File)` — sends `Tclunk`; closes the fid.

**Critical constraint:** `Fs` instances must never be shared across Ada tasks.
Each task creates its own `Fs` via `Ns_Mount`.

---

### 5.49 `Session_Lister`

**Purpose:** Enumerates saved sessions for the current directory and formats
them for display.

**`List_Sessions (CWD : String) → Session_Info_Array`:** Scans
`~/.coyote/sessions/<cwd-slug>/` for `*.jsonl` files, reads the first record
of each to extract the session header (timestamp, model, first user message
preview), and returns the array sorted by creation time (newest first).

**`Format_For_Display (Info : Session_Info) → String`:** Formats one entry
as a human-readable line: `UUID  YYYY-MM-DD HH:MM  model  preview`.

**`Fork_Session (Source_UUID : String; After_Turn : Positive; After_Step : Natural := 0; Target_Cwd : String) → String`:**
Creates a new session by copying the source JSONL file up to a cut point.
When `After_Step = 0`, the cut point is after `After_Turn` complete turns
(user → assistant-with-text-content pairs). When `After_Step > 0`, the cut
point is after the `After_Step`-th assistant message within turn
`After_Turn`, including all tool results from that message's batch. Returns
the new session UUID, or "" on failure.

Used by `coyote_list_sessions` and by the GUI frontend's session-picker
menu.

---

### 5.50 `LLM.Agent` — `Request_Abort`, `Request_Pause`, and `Resume`

*(Supplement to §5.5, which covers `Create` and `Run_Prompt`.)*

**`Request_Abort (S : in out Session)`:** Sets the session-wide abort flag and
fans out cancellation to every registered tool flag. The libcurl transfer-info
callback and each tool executor poll their respective flags; a blocked
provider request is interrupted by libcurl and running tools are terminated
by their process-group watchers. `Run_Prompt` detects the session flag at the
top of its outer loop and exits cleanly. The GUI Stop callback requests the
abort directly through its protected session reference rather than queueing a
stale Stop item. `Dispatch_Event` treats `Agent_End_Event.Was_Aborted` as
authoritative when classifying completion.

**`Request_Tool_Abort (S, Tool_Id, Message)`:** Looks up the active or queued
call in the protected per-session registry, sets only that invocation's flag,
and records the optional message. A queued call receives a synthesized
cancelled result without a Running event. A running call preserves partial
shell output, emits one cancelled end event, appends the message to the result
text, persists the matching `Tool_Result`, and permits the agent loop to
continue. Unknown or already-finished IDs are harmless no-ops.

**`Request_Pause (S : in out Session)`:** Sets `S.Pause_Flg`. After the
current tool call completes (or immediately if no tool call is active),
`Run_Prompt` enters a `S.Pause_Flg.Wait_If_Cleared` entry call that blocks
`Agent_Task` until `Resume` is called. `Agent_Paused_Event` is emitted before
blocking; `Agent_Resumed_Event` is emitted after unblocking.

**`Resume (S : in out Session)`:** Clears `S.Pause_Flg`, unblocking the
`Wait_If_Cleared` entry.

### 5.51 Drawing Canvas and additive CLI

**Canvas revision and draft behavior (PCR-133).** View → Canvas opens the session workspace. Single-row revision
selection and **Show in Canvas** display the exact saved revision without
replacing the working draft. There is no separate Edit Revision action. Pencil,
Eraser, and Crop are enabled on a displayed writable revision when Show Markup
is on. A completed pointer/finger stroke or Apply Crop starts a working copy
based on that displayed revision; before switching from another dirty working
copy, checkpoint it as a child revision of its own base, and do not proceed
if checkpointing fails. Canceled gestures/crops and browsing, zoom, pan, or Fit do not change
drafts. Save creates an immutable child only for changed content; unchanged
Save creates no duplicate. Existing revisions, originals, and staged
attachments remain immutable.

**Eraser, editing tools, and Help.** The toolbar below the menu bar shows
Pencil, Eraser, and Crop icons with tooltips and accessible names. Cairo
paints the icons in GTK theme colors without requiring an icon pack. The
active button has a shaded background and underline. Toolbar styling hides
the radio indicators without changing GTK keyboard selection; the labeled
Edit radio group remains synchronized. Pencil is the default. Session-local
Pencil size and Eraser size controls each span 1–64 source pixels and default
to 3 and 16 at session start. Capture the active tool's size at gesture begin
and retain it for that gesture. Only Apply Crop commits; switching to a
drawing tool discards a pending crop. Apply, Cancel, and Escape restore the
previous drawing tool. A recognized eraser tip overrides the selected tool
for that gesture without changing selection; selected Crop takes precedence.

Pen pressure affects only alpha deposited by Pencil marks, not size. Mouse,
eligible finger, and pen without usable pressure deposit opaque Pencil marks.
Erasing removes ink only and ignores pressure. Pencil marks are
distance-spaced; retracing during one gesture deposits ink again, and
each completed gesture is one ordered undoable edit. One shared round
brush guide marks the pointer on hover and the contact point during mouse
or pen strokes for both ink tools at the effective tool's captured size; a
recognized eraser tip hovers with the Eraser size. It is painted over the
cached composite, the in-progress stroke, and the live erase preview,
and is absent for finger
contacts, pan, zoom, crop, Click for Help, and hidden markup. For mouse, pen and
eligible finger erasing, show immediate ink-only preview using the captured
round Eraser brush and matching guide. Preview, commit, and replay share
stroke rasterization, with premultiplied ARGB32 ink separate from the
background. The transient surface and dirty-rectangle
recomposition leave canonical output, saved revisions, staged attachments
and authoritative PNG unchanged until release commits one undoable edit.
Cancellation restores ink; preview failure shows canonical output and guide,
not partial output. Physical-device and performance qualification remain
pending. Tool choices add no shortcuts; native Tab/arrow toolbar navigation
and Edit mnemonics remain. Canvas Help uses Yelp for Overview, editing and
revision tasks, Index, and Keys & Shortcuts. Click for Help targets toolbar,
drawing area or Drawings list without changing tool, drawing or selection.
Product Information uses the existing in-app dialog, parented to Canvas.

**Finger editing.** The session-local, default-off **Options → Edit with
Finger** toggle enables one-contact editing on writable drawings with Show
Markup on. Capture operation and session size at contact begin and retain
through lift or cancellation; ignore additional contacts. Pencil uses its
captured size and opaque alpha; Eraser uses its captured size and removes ink
only. Lift commits one undoable edit; cancellation uses shared gesture
cancellation. Scroller capture is disabled while finger editing is available;
otherwise ordinary touch panning remains. Mouse/pen and Crop/Zoom behavior are
unchanged; no raw touchscreen device is opened.

**Zoom tools.** Plus/minus magnifiers are added to the existing
radio group and use a zoom cursor over the drawing. A magnifier suspends
the selected editing tool and preserves any pending crop. Escape restores
that tool without reversing zoom. View menu steps act immediately around
the viewport center and do not select a magnifier. Click zoom uses local
image widget coordinates and restores the scroll anchor after GTK allocates
the new scroll ranges; rapid input before allocation uses the last allocated
scale to calculate the new target. GTK clamps the anchor at image edges.
Pen side buttons 2 and 3 use the same anchor for one zoom-in or zoom-out
step without changing tools, focus, or crop. Canvas checks the event source,
not the master pointer, and does not change desktop mappings.
Zoom does not change the composite, revisions, or attachment payload.

**Fit view.** View → Fit uses the unframed scroller's current allocation,
not its reduced page size with scrollbars, and chooses the smaller of the
width and height ratios, capped at 400%. Fit can go below the manual
zoom-out floor. The drawing area rounds display bounds up to include edge
pixels, and GTK clamps the pan when the scroll ranges collapse. Fit is
one-shot, does not alter the current crop transaction, and uses the same
view transform as pointer mapping. Attachment composition uses the stored
extent and source pixels, not view geometry.

**Composite, crop, and ink.** The widget-independent `Coyote_Canvas.Composite`
rasterizes all stored ink into a premultiplied ARGB32 Cairo layer on the
original pixel grid and emits a tightly packed straight-alpha RGBA crop.
Because the ink layer spans the
Original, clipping never changes ink coverage at the crop edge. Replay
operations in source order: paint uses Cairo OVER and erase uses DEST_OUT
on the ink layer, never on the background. Later paint can cover erased ink.
Where ink has no coverage, source RGB is preserved even for zero or low alpha.
Covered pixels use source-over with the unrounded combined alpha for straight
RGB; alpha is rounded for storage. Display conversion creates one cropped
premultiplied Cairo surface. The GUI caches that surface by revision and ink
visibility; cache misses and composition currently run on the GTK task. Zoom
is a view-only Cairo transform and does not resample the canonical pixels.
Guides and the in-progress stroke are painted separately over the cached
composite; stored ink and transient ink share the same stroke painter.

Canvas composition accepts the local raster geometry limit: up to 8,192
pixels per side and 33,554,432 pixels per image. The full-source ARGB32
ink layer can add up to 128 MiB; it is destroyed before display conversion.
The cropped display cache can itself use up to 128 MiB, in addition to
retained rasters. These are separate allocations, not a process peak-memory
bound or a real-time guarantee. For Attach, preflight the output extent
against the independent 8,192-pixel side and 16,777,216-pixel area limits
before composition. The libpng encoder uses the same straight-alpha pixels
without color transforms and stops at the per-image PNG byte budget.

The composite suite has seven registered cases covering pixels/PNG, RGB
strides and offsets, crop/history, partial-alpha source-over, invalid-buffer
atomicity, PNG limits, and empty/invalid extents. Display-backed Canvas pixel
checks cover blank output, stroke, undo/redo, ink visibility and Original
selection. See the Frontends development log for regression evidence and
remaining qualification gates.

**Implemented local image intake.** Modeless File Selection accepts up to
eight regular files per batch, in locale-independent filename order, with no
final-component symlinks. The worker streams local PNG/JPEG files from the
same opened descriptor after dimension preflight. The decoded batch is ready
before GTK checks the remaining revision and raster budgets and adds independent
Originals without changing the displayed drawing, draft, or selection. Canvas
Paste still requests desktop CLIPBOARD asynchronously, preferring PNG to JPEG.
Newer Paste, Close, and session reset invalidate applicable pending requests.
Close and session transitions also stop direct file jobs between reads.

PNG/JPEG keep native dimensions. Static UTF-8 SVGs are checked against an
allowlist before librsvg receives reserialized XML with no base URI. The
subset includes common shapes, paths, text, gradients, and local fragment
references; CSS stylesheets and `style` attributes, embedded or remote
resources, scripting, animation, DTDs, and processing instructions are
excluded. SVGs render once to straight-alpha RGBA at their intrinsic pixel
size at 96 DPI or at the positive `viewBox` size, rounded up. Raster assets
are independent of the source bytes and Cairo display cache.

Local PNG/JPEG file selection has no encoded-byte cap. The flat path
retains the 8,192-pixel side and 33,554,432-pixel area ceilings. Durable
file selection falls back to disk tiles for supported encodings above
those ceilings, with a 32,768-pixel side guard and 2 GiB tiled batch cap.
No accepted raster is automatically resized. Buffered inputs remain limited
to 8 MiB per SVG, clipboard image, or agent-uploaded file and 32 MiB per
batch of SVG inputs or agent uploads. SVG rendering retains a 16,777,216-
pixel area ceiling and preflight caps of 64 levels and 50,000 nodes. The
flat recovery asset ceiling is 128 MiB per image; aggregate flat decoded batch
and live-workspace raster ceilings each remain 128 MiB. There is one
decode worker, with two worker slots and four GUI request slots.

**Internal workspace storage.** Each revision has a UUIDv4 assigned at
creation. Descendants use their Original's UUID as the drawing identity;
numeric revision indices remain internal. The manifest records those keys,
source-coordinate ink operations, crop extents, the latest draft, and asset
references without creating a revision. Canvas manifest versions encode editable strokes as follows. Default-color
paint-only workspaces write v2. Default-color workspaces with retained erases
write v3; non-default paint color requires v4, which permits a positive marker
of packed RGB plus one. V5 records distance-spaced Pencil strokes with
editable opacity. Its markers distinguish classic paint (`RGB + 1`), erase
(`16,777,217`), and deposited Pencil (`16,777,218 + RGB`); sample arrays are
`[X,Y,Width,Alpha]`. Versions v2–v4 replay exactly according to their legacy encodings.
Bounds, sample and operation counts, ancestry, ownership, and identity checks
apply across versions; readers reject unsupported versions rather than
silently dropping data. These are private Canvas manifest versions, distinct
from session JSONL format versions. Undo and Redo are transient. The
undeployed v1 metadata format remains rejected.

Imported Originals have immutable tightly packed straight-alpha RGBA8
rasters. Their SHA-256 file names bind the storage format, dimensions, and
pixel bytes. Equal rasters of the same dimensions may share an asset without
merging drawing identities. Blank Originals need no blob. Save publishes and
synchronizes assets before the manifest; an asset conflict or failure does
not replace an existing manifest. Load checks the manifest and each raster's
length and digest before adopting either metadata or pixels. The limits are
16 MiB per manifest, 64 MiB per asset, and 128 MiB of raster data per
workspace, counting shared assets once per Original against that limit.

The files live inside a private UUID-named sidecar beneath the caller's
trusted, resolved session directory. Transport rejects unsafe entries, writes
through a private temporary file, and synchronizes the directory after rename.
A directory-sync failure after manifest rename reports uncertain durability.
Raw single-entry reads take no lock. Workspace restores hold the shared
session guard through manifest and asset reads so explicit reclamation cannot
remove a raster needed by a reader of an older manifest.

**Shared session write guard.** A private, close-on-exec lock file in the
resolved session directory coordinates Canvas workspace commits and JSONL
mutations. UUID and timestamped UUID filenames use the same session key as
Canvas; other legacy filenames use a digest of their basename and do not
bind to durable Canvas. Keep the lock inode in place even when the session
file is removed. Canvas takes the guard once for all asset writes and the
manifest replacement, after encoding the manifest; if the guard is busy,
no asset is published and the current workspace remains available for
retry. JSONL creation, append, compaction records, model changes, and
cleanup use the same guard. Agent-side acquisition retries for up to two
seconds on contention; this is not a filesystem I/O deadline. Raw JSONL
readers do not wait. GTK holds the guard from editor admission through full
Canvas restore. Fork holds the source guard while copying the log,
releases it before acquiring the destination guard, and publishes the
complete destination via private staging, file sync, no-replace rename, and
sync of the resolved containing directory. New headers use the same path.
Legacy image migration uses the same native helper in checked replacement
mode. Both keep the session guard from staging through the directory sync.
The result is `Durable`, `Not_Published` (rename did not occur), or `Uncertain`
(rename occurred but directory sync failed).

Before acquiring the destination session guard, creation and fork prepare the
fixed hierarchy beneath an existing `HOME`, while persistence admits writes.
Missing `.coyote`, `sessions`, and project directories are created privately
(mode 0700 before umask); existing modes are unchanged. Sync the `sessions`,
`.coyote`, and `HOME` descriptors bottom-up, even if the entries already
exist: another creator or a failed attempt may have left visible but unsynced
directories. Native preparation tolerates concurrent `mkdirat` via `EEXIST`
and reopening the entry as a directory. Failure leaves existing data and any
new directories in place but does not reach staging or sidecar reservation.
A retry rechecks and syncs all three parents. Existing directory aliases are
supported; durability above `HOME` or above pre-existing external alias
targets is assumed, and concurrent external path replacement is unsupported.
New session and fork IDs use GLib UUIDv4 instead of clock-derived values;
existing IDs and no-replace publication rules are unchanged.

**GTK autosave and reopen.** The root session update supplies the UUID and
the resolved JSONL path, independent of the selected agent. The load worker
confirms the file still exists under the session guard before claiming the
Canvas editor lease. With no durable binding (including `--no-session`), Canvas stays in
memory. View → Canvas starts a lazy load; a competing window reads the last
published manifest without acquiring write ownership. A failed load leaves
editing disabled and does not replace the manifest. A writable window holds
a Canvas-only lease until session reset or teardown, separate from the
short shared session guard.

GTK packs imported rasters as immutable RGBA and takes independent revision
snapshots. A single job per Canvas performs storage work off GTK; completed
edits coalesce after 350 ms, including while the Canvas is hidden. Recovery
autosave checkpoints draft data and adds no revision nodes. File → Save creates
an immutable child revision for changed content and is a no-op when unchanged;
errors leave live edits available. Before an edit switches away from a different
dirty draft, checkpoint it as a child revision. User-initiated transitions
stop new Canvas edits and drain pending saves without a nested GTK loop;
reset drains and drops old results before binding a different session. These
waits are not hard time limits. Abrupt termination can lose uncommitted
changes. Empty-session cleanup rechecks the JSONL contents and sidecar under
the shared guard and never removes Canvas storage.

**Session fork and deletion.** The fork uses the existing turn/step cut and
copies retained JSONL records unchanged. For saved user image blocks, it
collects and validates the drawing/revision ID pairs in the retained prefix.
Under the source guard it selects the referenced checkpoints and their
ancestors, verifies only their required raster blobs, and remaps workspace
indices without changing stable IDs. The destination starts at an unmodified
checkpoint; unrelated drawings, later revisions, and the unsent draft are
not copied. Text-only forks do not create a sidecar. The destination guard
protects sidecar reservation and publication before the staged JSONL becomes
visible. A failure before JSONL publication does not expose a fork; sidecar
rollback is best-effort. If the log becomes visible but its parent sync
fails, preserve both the log and its sidecar. Raise a distinct exception
naming the fork UUID; GTK resumes the source rather than switching to the
unconfirmed fork. The fork does not interpret or re-encode inline PNG.

Explicit session-store deletion refuses a live editor or an unsafe layout.
It checks the requested identity, acquires the shared guard and sidecar
leases, and validates the private entries before removing anything. It removes
and synchronizes the JSONL entry first, then removes the flat sidecar without
following links or descending into directories. Failure after log removal
reports uncertainty; a crash can leave an unlisted sidecar, but a surviving
log is not intentionally left without its Canvas. The shared lock inode stays
in place. No session deletion command or menu is provided.

**Explicit Canvas reclamation.** `coyote canvas reclaim UUID` reports the
number and logical bytes of reclaimable files for one exact UUID under the
current project's session directory. `--apply` revalidates and unlinks them.
For a live log, require a unique eligible same-owner regular JSONL entry and a
matching v1/v3 header. Verify the entire committed manifest and every
referenced raster, including the revision graph and working-copy base. Keep
the manifest, guards, and all referenced assets. Only unreferenced digest
files and `.canvas.tmp` can be removed. A missing or invalid manifest is not
an empty keep set. `--orphan` is a distinct mode: any JSONL name containing
the UUID in that directory blocks removal, including timestamped names,
legacy aliases and dangling links. Otherwise the entire known flat sidecar
is eligible, including an incomplete or empty fork reservation.

Both modes try the session guard, existing GTK lease and publication lock
without waiting. The guard covers log checks, verification and removal. A
flat descriptor-relative inventory (at most 16,384 entries) refuses unknown
entries, directories, symlinks, hardlinks, and unsafe ownership or modes
before unlinking. In live mode recheck the manifest bytes under the native
publication lock and sync the current manifest and sidecar before removal.
In orphan mode sync the log's absence first, then sync removals from the
sidecar and its parent. A partial removal or failed post-removal sync reports
uncertainty, not success. The shared lock inode and JSONL are never removed.
Maintenance is opt-in; it does not sweep projects or reclaim anonymous JSONL
staging files.

**Authorized shell import.** The root GTK session publishes one private Unix
socket endpoint and a random 256-bit capability. The shell launch copies
these into its child environment only. Prompt text advertises the active,
shell-quoted executable and syntax but never the endpoint or capability.
The service checks same-user credentials and the capability before allowing
operands to be opened. It neither changes sandbox bindings nor accepts paths
or a target UUID. Closing Canvas leaves the binding live; a session reset
or shutdown revokes it. Startup with no private runtime directory leaves the
command unavailable.

The v1 binary protocol uses a 16-byte request ID, network-order 32-bit file
and response lengths, and sanitized ASCII basenames of at most 64 bytes.
It admits one batch at a time (eight files, 8 MiB each, 32 MiB aggregate).
Handshake and batch transfer each have a ten-second deadline; the server
waits up to 60 seconds for the result. The 32-entry receipt cache retains
terminal dispositions for two minutes and refuses admission if full rather
than evicting a live receipt. A client that loses the reply can query the
same ID, not upload again. Unknown results must be checked in Drawings.

GTK routes uploaded buffers through the existing bounded decode worker, then
packs native RGBA, checks workspace capacity, and saves a separate candidate
on the recovery worker. A successful commit adopts only the added revisions
and raster set, preserving the working copy, preview and selection. Labels
are optional bounded fields on Original nodes in the recovery manifest.
The worker can initialize recovery before any Canvas window is created.
Failed commits publish no live additions; an uncertain manifest rename is
adopted as visible but is not acknowledged as durable. Memory-only bindings
never write a sidecar.

**Native-size user attachments.** Attach checkpoints a changed working copy
or uses the selected saved rows in tree order. It freezes lossless PNGs from
the canonical composite, separate from the display surface and zoom; durable
Canvas revisions are saved before staging. The composer holds at most eight
PNGs, 8 MiB each and 16 MiB total. A complete typed item, bound to its session
and request ID, queues for the local root agent. The prompt filter sees text
only. Unsupported models, queue refusal, and provider rejection do not
silently discard image content. A rejected draft can be restored separately
from newer text. Only one image prompt per composer may await its outcome.

The agent checks model support and retained history. The three wire builders
keep user-image blocks distinct from tool results, add numbered markers, and
reject image-bearing requests beyond 32 MiB of serialized JSON before sending.
After payload checks and before HTTP, the first provider-start event commits
and syncs the image turn. Provider rejection does not remove a committed turn
or fall back to text-only. Compaction sends descriptive markers to the
summarizer and retains the exact blocks inside each keep boundary. Replay
uses inline PNG bytes, with display-only thumbnails and stable revision links.
Attachment encoding and replay thumbnail decode still execute on GTK;
large-batch responsiveness and provider-specific limits are not qualified.

[SDD-CANVAS](coyote-canvas-design.md) defines the architecture and detailed
interfaces for an IRIX-style local GTK Canvas, native-size clipboard and file
import, the Wacom Intuos and mouse input path, explicit crop, branching
revision storage, and exact multi-image user turns. The GUI binds drawing,
import and clipboard state to the originating session rather than to the
currently selected conversation widget. Disk image import stays in `shell`'s
file authority, and no new model-facing tool is exposed. Keep native drawing
pixels separate from display transforms, and keep normal Canvas composition,
editable history, and frozen attachment lifetimes distinct.

The local workflow extends the existing typed queue, provider and replay
contracts. Plain, virtual-agent image steering, assistant Markdown, and
shell tool-result capture and provider transport are unchanged. Native Tool
Call Details can explicitly import captured PNG or JPEG results into Canvas
(PCR-140). Comparison and explicitly
linked agent branches are specified as follow-on design. STP §4.6 identifies
planned qualification; no end-to-end qualification or product acceptance is claimed.

---

## 6. Requirements Traceability

| Requirement ID | Implementing unit(s) |
|---|---|
| REQ-CORE-001–005 | `Coyote` (entry point) |
| REQ-CORE-010–023 | `Coyote` (entry point), `Coyote_Utils` |
| REQ-CORE-020a–020c, 115, 115a, 115c | `Coyote_App.Frontend.RPC`, `Coyote_App.Agent_Registry`, `Coyote_App.Agent_RPC`, and `Coyote_App.Frontend.GUI` agents-panel and reset presentation |
| REQ-CORE-026–028 | `Coyote`, `Coyote_CLI`, `Session_Lister`, `Coyote_Canvas.Import_Service`; SDD-CANVAS §3 |
| REQ-CORE-030–032 | `Coyote` (entry point), `LLM.Session_Store` |
| REQ-CORE-219 | `Coyote_App`, `LLM.Agent`, OpenRouter provider |
| REQ-CORE-040–046 | `LLM.Agent`, `Coyote_App.Dispatch`, all frontends |
| Historical REQ-CORE-047–049 | Superseded incremental markup and format-selection requirements; original implementing units are retained only in dated records |
| Historical REQ-CORE-047a–047h | Superseded CSM grammar, presentation, prompt, and persistence requirements; see PCR-105 and dated PCR-101/PCR-103 evidence |
| REQ-CORE-050–055 | `LLM.Tools.Shell`, `LLM.Tools.Temp_File`, `LLM.Agent` |
| REQ-CORE-060–064 | `LLM.Agent`, `LLM.Compaction`, `LLM.Session_Store` |
| REQ-CORE-065–068 | `LLM.Agent`, `LLM.Compaction` |
| REQ-CORE-070–076 | `LLM.Agent`, `LLM.Settings`, `LLM.Model_Registry`, all providers |
| REQ-CORE-080–089 | `LLM.Session_Store`, `LLM.Agent`, `Coyote_App`, `Session_Lister` |
| REQ-CORE-113f–113i | `Coyote_App.Frontend.GUI`, `Coyote_GUI.Sandbox_Profile_Window`, `Coyote_GUI.Prompt_Queue`, `LLM.Tools.Sandbox` |
| REQ-CORE-143 | `Coyote_App.Frontend.GUI` (status area and `Publish_Subagent_Settings`/`Set_Subagent_Settings_Readout`), `Coyote_GUI.Model_Picker`, `Coyote_GUI.Prompt_Queue`, `Coyote_App` (`Subagent_Model_Override_State`), `LLM.Agent` (`Effective_Subagent_Model`, `Effective_Subagent_Thinking`) |
| REQ-CORE-235 | `LLM.Tools.Sandbox`, `LLM.Settings`, `LLM.Tools.Shell` |
| REQ-CORE-235a | `LLM.Tools.Sandbox`, `LLM.Tools.Shell`, `Coyote_GUI.Sandbox_Profile_Window` |
| REQ-CORE-260–262, 270–271 (planned) | `Coyote_GUI.Canvas`, `Coyote_Canvas.Document`, `Images`, `Store`; SDD-CANVAS §§4–5 |
| REQ-CORE-261 (PCR-135 live Eraser) | Transient ink-only preview; atomic release/cancel semantics | `Coyote_GUI.Canvas`, Canvas composition; SDD-CORE §5.51 and SDD-CANVAS §§4.2, 5.1 |
| REQ-CORE-263–266 | `Coyote_GUI.Canvas`, `Prompt_Queue`, `Coyote_App`, `LLM.Agent`, `LLM.Types`, adapter delegates, `Session_Store`, `History`, `Compaction`, Canvas `Store`; SDD-CANVAS §§5–6 |
| REQ-CORE-267 (planned) | Canvas `Import_Service`, `Images`, `LLM.Tools.Shell`; SDD-CANVAS §§2–3, 5 |
| REQ-CORE-268–269 (planned follow-on) | `Coyote_GUI.Canvas`, Canvas `Import_Service`, `Document`, `Store`; SDD-CANVAS §8 |

**PCR-044 synchronization design:** `Coyote_App` calls its local
`Synchronize_Sandbox` operation after agent creation and after every session
switch. The operation copies `LLM.Agent.Current_Sandbox` into the frontend
local state and `App_State`, and republishes the same value as
`COYOTE_SANDBOX_PROFILE` before bootstrap or the next tool call. Session-info
emission queries the agent directly rather than trusting stale frontend-local
state. The GUI agent task performs this synchronization before bootstrap and
before the next tool call; the Plain runner applies the same environment and
session-header rules synchronously.

| REQ-CORE-090, 090a–094 | `LLM.Skills`, `LLM.Settings`, `LLM.System_Prompt` |
| REQ-CORE-100–107 | Historical retired Acme frontend requirements; see PCR-090 |
| REQ-CORE-108–108b | `Coyote_App`, `Coyote_App.Dispatch`, `Coyote_App.Utils`, `Session_Lister` |
| REQ-CORE-109 | Historical retired Acme frontend requirement; see PCR-090 |
| REQ-CORE-110, 110a, 110b, 112–119, 125, 129, 132, 230 | `Coyote_App.Dispatch`, `Coyote_App.Frontend.GUI`, `Coyote_App.Frontend.RPC`, `Coyote_App.History`, `Coyote_Turn_Summaries`, `Coyote_GUI.Conversation_Stack`, `Coyote_GUI.Footer_Fields`, `Coyote_GUI.Prompt_Queue`, `Coyote_GUI.Zoom`, `Coyote_Cmark`, `Coyote_Renderer.Markup`, `Coyote_App.Utils`, `LLM.Settings` |
| REQ-CORE-111 | `Coyote_Renderer.Markup`, `Coyote_Renderer.Tables`, `Coyote_Renderer.Math`, `Coyote_GUI.Conversation_Stack`, `Coyote_GUI.Math_Element`, `Math_Syntax`, `Math_Layout`, `Math_Metrics`, `Math_Painter`, `Coyote_Math_Resources` |
| REQ-CORE-124 | `Coyote_Renderer.Math`, `Coyote_GUI.Conversation_Stack`, `Coyote_GUI.Math_Element`, `Math_Syntax`, `Math_Layout`, `Math_Metrics`, `Math_Painter`, `Coyote_Math_Resources` |
| REQ-CORE-120–121 | `Coyote_App.Frontend.Plain`, `Coyote_App.Headless` |
| REQ-CORE-130–131, 137 | `Coyote_App.History`, `Coyote_GUI.Conversation_Stack`, `Coyote_Renderer.Markup`, `Coyote_Renderer.Session_View` |
| REQ-CORE-140–142 | `LLM.Agent`, `Coyote_App.Dispatch`, all frontends |
| REQ-CORE-170–174 | `LLM.System_Prompt`, `LLM.Agent`, `share/coyote/system-prompt.md` |
| REQ-CORE-180–183 | `LLM.Memory`, `LLM.System_Prompt` |
| REQ-CORE-190–192 | `LLM.System_Prompt`, `LLM.Agent`, `LLM.Tools.Shell`, `Coyote_App.Headless`, `share/coyote/system-prompt.md` |
| REQ-CORE-144–148, REQ-CORE-200–208, REQ-CORE-215–219 | `LLM.Providers.*`, `LLM.HTTP`, `LLM.SSE`, `LLM.Auth.Codex`, `LLM.Model_Registry` |
| REQ-CORE-149 | `LLM.Credential_Locks`, `LLM.Auth`, `LLM.Auth.Codex`, `LLM.Auth.Codex.Login` |
| REQ-CORE-210–212 | Historical retired Acme 9P VFS requirements; see PCR-090 |
| REQ-CORE-220–221, 133–139 | `Coyote_App.Frontend.GUI`, `Coyote_GUI.Conversation_Stack`, `Coyote_GUI.Exchange_View`, `Coyote_GUI.*` |
| REQ-CORE-503b | `Coyote_App.Frontend.GUI`, `Coyote_Dictation_Jobs`, `Coyote_GUI.Dictation_Settings`, `LLM.Transcription` |
| REQ-CORE-503a | `alire.toml`, `coyote.gpr`, `test/coyote_test.gpr`, `Coyote_Dictation_Capture` |
| REQ-CORE-504a | `Coyote_Help`, `share/help/C/coyote/` Mallard documentation |
| REQ-CORE-025, 230–234 | `Coyote`, `LLM.Settings`, `LLM.Auth`, `LLM.Auth.GitHub_Copilot` |
| REQ-CORE-240–241 | `LLM.Session_Store` |
| REQ-CORE-300–302 | `Coyote_App.Frontend`, `LLM.Events`, `LLM.Tools.Temp_File` |
| REQ-CORE-400–402 | `LLM.Types`, `LLM.Compaction`, `LLM.Agent` |
| REQ-CORE-500–505 | Build system (Alire/GPRbuild); runtime dependencies |
| REQ-CORE-600–601, 135, 138 | `LLM.Compaction` (unbounded growth prevention); `Coyote_App` (GTK threading); `Coyote_GUI.Conversation_Stack` |
| REQ-CORE-700–704, 138 | `LLM.HTTP` (streaming latency); `LLM.Session_Store` (persistence); `Coyote_GUI.Conversation_Stack`, `Coyote_GUI.Exchange_View` |
| REQ-CORE-800–805 | Build system; `Coyote_App.Utils` (UC_* constants); all packages (.ads/.adb split) |
| REQ-CORE-160 | `share/man/man1/coyote.1` (static man page) |

---

## 7. Notes

**Relationship to AGENTS.md:**
`AGENTS.md` contains the authoritative agent working instructions — coding
standards, build commands, skill-loading discipline, and source layout
reference. This SDD extracts the design content from AGENTS.md and organises
it under the structured SDD checklist. The two documents are complementary:
AGENTS.md for day-to-day development guidance; this document for structured
design traceability and review. When they conflict, this document (as a
controlled artifact) takes precedence; AGENTS.md should be updated to match.

**Independence limitation:**
This design description was authored by the developer. The user (product
owner) is invited to review it before it advances to client-control status.

**Excluded scope:**
- `coyote_sqc` design: see `design/coyote-sqc-design.md`.
- Detailed design for catalogue packages (`OpenRouter.Catalogue`, etc.):
  deferred; covered adequately by AGENTS.md §Adding a New LLM Provider.


### 5.10b `Coyote_Process_Control` — SIGTERM shutdown

`Coyote_Process_Control` owns a protected registry of shell-tool process-group
leaders and launch reservations. `Begin_Launch` closes the Start/register race;
`Complete_Launch` registers the `setsid` group and signals it immediately if
shutdown began during spawning. `Coyote_Signal_Bridge` installs a process-wide
SIGTERM handler and nonblocking close-on-exec self-pipe. The handler only updates
`volatile sig_atomic_t` signal state and writes a byte; Ada monitor tasks defer
protected operations, process-tree signalling, persistence freezing, and
frontend wakeup to ordinary task context.

The bridge configures both pipe descriptors before publishing them globally.
Setup failure closes local descriptors, preserves the original `errno`, leaves
the bridge uninstalled and retryable; repeated successful installation is
idempotent. There is no production reset API. An absent/invalid write descriptor
or `EBADF` causes `_exit(128 + SIGTERM)`. Pipe saturation does not erase the
recorded signal state. The read operation drains a batch and reports 0 (none),
1 (a SIGTERM recorded), or 2 (at least two). POSIX standard-signal coalescing
means simultaneous SIGTERM deliveries are not guaranteed to be counted
individually.

The first SIGTERM freezes new JSONL writes, requests agent cancellation, sends
SIGTERM to all registered groups and nested shell-launched coyote groups, waits
0 through 30 configured seconds, then sends SIGKILL and waits for group cleanup.
The completed SIGKILL pass lets shell executors release any still-open output
pipe before reaping and unregistering. A second observed SIGTERM bypasses the
grace interval. GUI Stop requests direct agent cancellation. GUI window-close
and File → Exit use the frontend shutdown
operation, which requests direct cancellation, stops the monitor, wakes the
prompt queue, and stops update producers. The callbacks then quit GTK.

**Process-tree implementation boundary (PCR-117/120):** `Coyote_Process_Trees`
in Ada parses `/proc/<pid>/stat`, constructs snapshots, traverses descendants
breadth-first and coordinates process-group/descendant signalling. The reader
consumes bytes in chunks through EOF without relying on pseudo-file `Size`,
accepts complete records up to 64 KiB, and rejects larger records rather than
parsing a prefix. Parsing handles `comm` containing spaces and parentheses;
fixtures include LF/CR, tabs and parentheses, and records without final LF.
Complete-record reading supersedes PCR-117's historical newline-truncated
read limitation; LF and CR inside `comm` are preserved for parsing. PID-reuse
limitations remain.
Native C retains `pid_t` conversion and `kill`/`getpgid` adapters alongside the
signal bridge. Roots at or below PID 1 are rejected. Discovery is best effort:
if snapshot traversal or signalling raises, the root process group is still
signalled so SIGKILL escalation is not skipped. If the root is absent from the
snapshot, traversal still starts from it and selects discovered children.

Signal qualification uses isolated subprocesses because handler disposition
and bridge state are process-wide. `test/tools/check-signal-bridge.sh` builds and
runs the C harness with strict C11 warnings-as-errors and ASan/UBSan, bounded
at 30 seconds per run. Its subprocess cases cover handler `errno`, first/second
state and draining, saturation, idempotence and descriptor leakage, EINTR,
fd flags, bad-fd exit, and injected setup failures with cleanup/retry. The
harness is single-threaded per worker; standard-signal coalescing limits claims
about counting concurrent signals. The isolated Ada worker and Process-Control
suite cover first-SIGTERM grace and second-SIGTERM expedite behavior. Recorded
qualification passed: both development builds passed with development
profiles, Process-Control passed 7/7, isolated Ada shutdown cases passed 2/2,
and the logged full suite passed 1017/1017 with zero failures/errors in 79.42
seconds wall (exit 0). The native harness passed 48 parent fork/wait/status
checks per strict C11 and ASan/UBSan run across 16 isolated cases; this is not
48 semantic assertions. Its saturation case sends 100,000 signals
sequentially; simultaneous standard signals may coalesce. The eight distinct
`fcntl` failure targets were exercised. The final rerun verifies the exact-64-KiB
reader fixture and CR inside `comm`. Installation
is serialized at startup before agent/frontend tasks; no concurrent-init or
thread-safety claim is made. The isolated Ada worker invokes
`Complete_Shutdown` directly after signal read/`Begin_Shutdown` and has no
registered groups, so it does not establish full-application shutdown or real
group cleanup. No production reset API is exposed. Real desktop shutdown
qualification remains manual.

The GTK Preferences dialog persists `shellTerminationGraceSeconds` as an
integer number of seconds. The active process applies a saved value immediately;
new coyote children inherit the setting through normal environment/settings
startup. Only session records whose writes completed before the persistence
freeze are retained.
