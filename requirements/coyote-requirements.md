# coyote Requirements Specification (SRS-CORE)

**Component:** coyote (core agent executable and shared libraries)
**Version:** 1.47
**Date:** 2026-12-22
**Status:** PCR-130/131 Canvas and CLI design accepted; PCR-133 revision display/edit behavior, PCR-134 finger Pencil/Eraser behavior, and PCR-135 live Eraser implemented and developer-tested. Formal and physical-device/performance qualification remain pending. The existing PCR-116 automated qualification remains complete; DEM-060 desktop qualification remains pending.

**Dictation amendment (2026-12-22):** REQ-CORE-503a records the required SDL2
build/runtime dependency without mandatory audio initialization at startup.
REQ-CORE-503b specifies opt-in Linux GTK dictation through an explicitly
selected OpenRouter speech model, explicit stop-and-transcribe upload authority,
strict public zero-data-retention routing by default, an explicit per-user
standard-routing opt-out, and draft-only insertion. Automated evidence is
developer testing only; live microphone and provider qualification remain
pending.

PCR-101, PCR-103, and PCR-104 closure text below remains historical. This
revision records the Canvas and CLI amendments, including clipboard-image
import, user-applied crop, PCR-133 draft/revision behavior, and the PCR-134
finger-editing specification, without changing the scoped local-image contract
or PCR-116 evidence. The native-math checkpoint status and open gaps are
recorded in `plan/native-math-parity-test-report.md`.

**Status footer amendment (2026-12-05):** REQ-CORE-110 now specifies the
organized, persistent, read-only GTK status footer with its status and context,
model and settings, and session groups, and REQ-CORE-143 now requires the
always-present effective `Subagent model` field with `(Override)` marking in
addition to the ephemeral override. Implementation and Help updates are
recorded as developer work; no test, build, qualification, or acceptance
claim is made here.

**Shared thinking-picker amendment (2026-12-06):** REQ-CORE-116 and
REQ-CORE-143 now make the shared model picker the sole GUI thinking-level
selector, require the two Preferences picker buttons to hold model and thinking
drafts until Save, and specify independent runtime subagent model and thinking
overrides. REQ-CORE-110 adds the coordinator-global `Subagent thinking` status
field, REQ-CORE-132 removes the former thinking-level accelerators, and
REQ-CORE-117 persists `defaultSubagentThinkingLevel`. These are documentation
amendments; no source build, test run, qualification, or acceptance claim is
made here.

**Cache reuse meter amendment (2026-12-13):** REQ-CORE-110 retains the
status group scope, and REQ-CORE-110a specifies the status-bar
`Cache reuse rate` meter beside `Context used`. The status meter reports the
selected agent's latest qualifying completed call as cached prefix reads over
its normalized prompt total, excluding cache writes as reuse; it shows
`Unavailable` for unknown counts, zero prompt totals, new sessions, and
legacy records without a recoverable normalized total, and restores on
resume. Optional status-snapshot fields `cacheRead` and `lastCallInput` carry
the pair. New REQ-CORE-110b specifies an additional `Cache reuse rate` meter
in the GTK final `Turn summary`; it reports the frozen fraction of cached
prefix reads over the final model call's normalized recorded input, needs no
model context-window limit, shows a measured zero, and omits an absent or
invalid pair. Optional footer `metrics` fields `cacheRead` and
`cacheInputTokens` carry that pair, and new and legacy replay render the meter
when valid. Step summaries were unchanged at that revision, as were Plain
output and the session schema. This is a documentation amendment; no build,
test run, qualification, or acceptance claim is made.

**Cache reuse Step-summary amendment (2026-12-13):** REQ-CORE-110b is
extended from the final `Turn summary` to both the final `Turn summary` and
the GTK `Step summary`. A Step summary reports the same-call snapshot for the
model call that initiated its tool batch, that is, the assistant call whose
tool-use stop produced the tools summarized by that step. It uses the same
optional footer `metrics` fields `cacheRead` and `cacheInputTokens`, shows a
measured zero, and omits the meter when either value is absent or invalid or
the recorded input total is zero. Step-footer timing, Plain output, and
the JSONL schema are unchanged; the values come from the existing saved usage
fields of that assistant call. The earlier `Cache reuse meter` and `Cache
reuse Turn-summary` amendments remain historical records of their revisions
and are superseded only where they state that Step summaries do not show the
meter. This is a documentation amendment; no build, test run, qualification,
or acceptance claim is made.

**Project Plan:** `plan/project-plan.md`
**Approved native-math target amendment (2026-10-24, PCR-125):**
`requirements/native-math-compatibility.md` v1.0 extends REQ-CORE-111/124 with
the approved pinned KaTeX core/native profile, D01–D15 dispositions and resource
targets. Existing bounded-profile descriptions below remain the implemented
baseline, not the final approved compatibility scope. Design and execution
are approved; the extension is partially implemented, while full implementation,
test readiness, qualification and product acceptance remain open.

---

## Table of Contents

1. [Scope](#1-scope)
2. [Referenced Documents](#2-referenced-documents)
3. [Requirements](#3-requirements)
   - 3.1 Capability Requirements
     - 3.1.17 Enhanced System Prompt (REQ-CORE-170)
     - 3.1.18 Structured Memory System (REQ-CORE-180)
     - 3.1.19 Coordinator Subagent Orchestration (REQ-CORE-190)
     - [3.1.20 Drawing Canvas and Image Attachments](#3120-drawing-canvas-and-image-attachments-pcr-130)
   - 3.2 External Interface Requirements
   - 3.3 Internal Interface Requirements
   - 3.4 Internal Data Requirements
   - 3.5 Environment Requirements
   - 3.6 Resource Requirements
   - 3.7 Software Quality Factors
   - 3.8 Design and Implementation Constraints
   - 3.9 Adaptation Requirements
   - 3.10 Safety Requirements
   - 3.11 Security and Privacy Requirements
   - 3.12 Personnel and Training Requirements
4. [Qualification Provisions](#4-qualification-provisions)
5. [Requirements Traceability](#5-requirements-traceability)
6. [Notes](#6-notes)

---

## 1. Scope

**Current baseline amendment (2026-08-30):** The Acme UI frontend, its 9P
VFS and plumber interfaces, and the standalone `coyote_open` utility were
withdrawn from the supported product. The current executable supports GTK3
and Plain frontends. Historical Acme requirements below are retained for
traceability and are superseded by this amendment.

**Accepted virtual-agent-window amendment (2026-08-31):** The coordinator UI
organizes short-lived subagent processes as selectable virtual windows in an
agents tree rather than opening one top-level GUI window per subagent. This
amendment changes the GUI presentation and inter-process interface; it does not
make subagents persistent. The existing one-shot completion, final-response
exit, and steering-while-active semantics remain in force until the process
exits.
**Component identifier:** coyote

**System context:** coyote is a self-contained LLM coding agent. It manages
a conversation session with a large language model, executes tool calls on
behalf of the model, and presents streaming output to the user via a GTK3
graphical window or Plain text output. A companion utility
`coyote_list_sessions` lists sessions saved for the current working directory.
PCR-130 adds requirements for a GTK drawing workspace, multi-image user
prompts and additive CLI subcommands; the existing launch interface remains.

**Document overview:** This specification states the capability, interface,
data, environment, resource, quality, and constraint requirements for the
coyote component. Each requirement carries a unique identifier
(`REQ-CORE-NNN`) and a stated verification method:

- **T** — Test (automated AUnit test case)
- **D** — Demonstration (manually demonstrated by running the application)
- **I** — Inspection (review of source code or configuration)
- **A** — Analysis (examination of design documents or build artefacts)

---

## 2. Referenced Documents

| ID | Title | Location |
|---|---|---|
| PLAN | Project Plan | `plan/project-plan.md` |
| SDD-CORE | coyote Design Description | `design/coyote-design.md` |
| AGENTS | Agent Working Instructions | `AGENTS.md` |
| SKILL-FORMAT | Skills file format reference | `docs/skills.md` |
| SESSION-FORMAT | coyote-session-format skill | `~/.coyote/skills/coyote-session-format/SKILL.md` |
| IRIX-UI | IRIX Interactive Desktop User Interface Guidelines, SGI 007-2167-005 | Windows, menus, interactions, controls, dialogs, and desktop Help |

---

## 3. Requirements

### 3.1 Capability Requirements

#### 3.1.1 Frontend Selection

**REQ-CORE-001** (D)
The executable shall select the Plain frontend when the `--one-shot` flag is
given without the `--subagent` flag, regardless of any display environment.

**REQ-CORE-002** (D)
**Superseded by the 2026-08-30 baseline amendment:** Acme selection by
`$winid` or `COYOTE_FRONTEND=acme` is no longer supported. When no explicit
frontend is selected and no display is available, the executable selects Plain.

**REQ-CORE-003** (D)
The executable shall select the GUI frontend when none of the above apply,
no `--frontend` flag overrides the selection, and at least one of the following
is true: `$DISPLAY` is non-empty, `$WAYLAND_DISPLAY` is non-empty, or
`COYOTE_FRONTEND` equals `"gui"`.

**REQ-CORE-004** (D)
When no display environment is detected, no `--frontend` flag overrides the
selection, and none of REQ-CORE-001, REQ-CORE-002, or REQ-CORE-003 applies,
the executable shall select the Plain frontend.

**REQ-CORE-005** (I)
When the GUI frontend launches an ordinary child coyote process that is
intended to have its own GUI window, it shall propagate
`COYOTE_FRONTEND=gui`. A coordinator-launched `--subagent` shall instead use
the coordinator's headless agent-presentation channel and shall not open a
separate top-level GUI window merely because a display is available.

**REQ-CORE-006** (T)
The executable shall accept an optional `--frontend gui|plain`
command-line argument that overrides all automatic frontend detection.
When `--frontend` is given, the named frontend shall be used regardless
of the display environment.

---

#### 3.1.2 Command-Line Interface

**REQ-CORE-010** (T)
The executable shall accept a `--session UUID` argument. When provided, the
session identified by UUID shall be resumed (conversation history reloaded)
rather than a new session created.

**REQ-CORE-011** (D)
When `--session UUID` is given and the session's recorded working directory
exists, the executable shall change the process working directory to that
path before opening the frontend.

**REQ-CORE-012** (D)
When `--session UUID` is given and the session's recorded working directory
no longer exists, the executable shall emit a warning notice visible to the
user and continue without changing directory.

**REQ-CORE-013** (T)
The executable shall accept a `--model PROVIDER/ID` argument that overrides
the default model for the session.

**REQ-CORE-014** (T)
The executable shall accept an `--agent TEXT|@PATH` argument. When the value
begins with `@`, the remainder is treated as a file path; the file's contents
are appended to the system prompt. Otherwise the value string itself is
appended to the system prompt.

**REQ-CORE-015** (T)
The executable shall accept a `--no-tools` flag. When set, the built-in tool
set shall be disabled for the session; the model receives no tool definitions.

**REQ-CORE-016** (T)
The executable shall accept a `--no-session` flag. When set, the conversation
shall not be persisted to disk.

**REQ-CORE-017** (T)
The executable shall accept a `--prompt TEXT` argument that sends TEXT as the
first user prompt immediately after startup, without waiting for interactive
input.

**REQ-CORE-018** (T)
When `--prompt -` is given, the executable shall read the initial prompt from
standard input (until EOF) and send it as the first user prompt.

**REQ-CORE-019** (D)
The executable shall accept an `--one-shot` flag. When set, the executable
shall exit automatically after the first complete agent turn and print the
REQ-CORE-121 JSON result contract to standard output.

**REQ-CORE-020** (D)
The executable shall accept a `--subagent` flag. When set, the executable
shall retain the one-shot lifecycle: it shall process its initial prompt,
accept steering messages while its agentic turn is active, emit its final
response, and exit. When launched by a coyote coordinator, the subagent shall
use a headless RPC frontend to publish its conversation and lifecycle events
and shall not open a separate top-level GUI window. When no coordinator RPC
channel is supplied, the subagent shall use the Plain frontend. A completed,
aborted, failed, or disconnected subagent shall not become a persistent
interactive session as a consequence of this requirement.

**REQ-CORE-020a** (D/T/I)
The coordinator GUI shall present the main agent and coordinator-launched
subagents as nodes in an agents tree. The main agent shall be the root, and
subagents shall be attached below their launching agent. Selecting a node
shall display that agent's conversation state in the shared conversation view
and shall make that live agent the target of typed prompts and agent controls.
A completed or exited agent shall remain selectable for conversation review,
but shall not accept new prompts.

**REQ-CORE-020b** (D/T/I)
The coordinator shall maintain a distinct runtime identity for each live or
completed virtual agent, including its parent runtime identity, durable
session identity when available, display label, lifecycle state, and
conversation state. The coordinator shall preserve completed virtual-agent
records for the lifetime of the coordinator process without making the
subagent process persistent.

**REQ-CORE-020c** (D/T/I)
The coordinator and a coordinator-launched subagent shall communicate through
a local, bidirectional, versioned RPC interface. The subagent shall publish
structured conversation, status, tool, statistics, and terminal lifecycle
events. The coordinator shall route prompts, including steering messages,
and applicable Stop, Pause, Resume, and shutdown controls to the selected
live subagent. RPC loss shall mark the virtual agent disconnected and shall
not by itself convert it into a persistent session.

**REQ-CORE-025** (T)
When `--subagent` is given, the executable shall read the optional
`maxRecursionDepth` nonnegative integer from `~/.coyote/settings.json`,
where the default value is 1. It shall read the inherited
`COYOTE_RECURSION_DEPTH` value as a nonnegative integer, treating an absent
value as 0, increment it for the new subagent, and reject the invocation with
a non-zero exit status before frontend or session startup when the incremented
value exceeds the configured maximum. A successful invocation shall export the
incremented value for descendant processes. Invalid inherited depth values
shall be rejected with an error.

**REQ-CORE-021** (D)
The executable shall accept a `--name LABEL` argument. When provided, the
label shall be appended to the window or process name so that the user can
distinguish multiple concurrent coyote instances.

**REQ-CORE-022** (D)
The executable shall accept a `--prompt-filter CMD` argument. When provided,
each interactive prompt shall be passed through the shell command CMD (via
`$SHELL -c CMD`) before being sent to the agent; the filtered output becomes
the prompt.

**REQ-CORE-023** (D)
The executable shall emit an error message on stderr and set a non-zero exit
status when an unrecognised command-line argument is given.

**REQ-CORE-024** (D)
The executable shall accept `-h` and `--help` command-line arguments.
When either is given, the executable shall write a summary of all accepted
arguments and their meanings to standard output and exit with a success
status, without starting a session or opening a frontend window.

**REQ-CORE-026** (T) — Additive subcommand dispatch

The executable shall accept `canvas` and `session` as first-argument command
names while retaining the existing launcher and flags, including `--one-shot`,
`--subagent` and `--physical-window`. Top-level help shall list subcommands;
`-h` and `--help` shall be supported at group and leaf command levels.
Subcommand help and execution shall not start an agent, open a new window,
create a conversation or contact a model provider. Unknown subcommands and
invalid operands shall produce a diagnostic on stderr and a nonzero status
without falling through to normal launch. This amendment does not migrate
launcher callers or change the separate `coyote_sqc` executable.

**REQ-CORE-027** (T) — Session listing compatibility

`coyote session list` shall list saved sessions for the current working
directory, newest first, using the legacy tab-separated UUID, name, date and
snippet columns. With no sessions it shall succeed with no rows.
`coyote_list_sessions` shall remain available and retain equivalent stdout
and exit behavior for existing callers (REQ-CORE-084).

**REQ-CORE-028** (T/D) — Adding drawings by command

`coyote canvas add [--] FILE...` shall accept one or more PNG, JPEG or
self-contained SVG file operands, including names with spaces and names
beginning with a dash after `--`. It shall add one drawing with an Original
revision per file, in argument order, to the authorized live GUI session.
Success shall report the added names and stable identifiers in order. An
unavailable or stale target, or failure of any file in the batch, shall
produce an explanatory stderr diagnostic and a nonzero exit, with no partial
addition. The command shall not guess a target, raise or open a window,
replace an existing drawing, attach an image or send a prompt. Repeated
filenames shall not imply revision ancestry. REQ-CORE-267 governs import
authority; REQ-CORE-269 is a separate follow-on for explicit ancestry.

---

#### 3.1.3 Session Lineage Propagation

**REQ-CORE-030** (I)
When a session is created, its UUID shall be exported as the environment
variable `COYOTE_SESSION_ID` so that child processes can record the parent
lineage.

**REQ-CORE-031** (I)
When the environment variable `COYOTE_SESSION_ID` is already set at startup
and `COYOTE_PARENT_SESSION` is not set, the executable shall promote the
inherited value to `COYOTE_PARENT_SESSION` and record it in the new session's
JSONL header.

**REQ-CORE-032** (I)
When the `--no-session` flag is active, the executable shall export
`COYOTE_NO_SESSION=1` so that subagent processes inherit the no-session
behaviour.

---

#### 3.1.4 Streaming Output

**REQ-CORE-040** (D)
The agent shall stream assistant text to the active frontend incrementally
as tokens arrive, without buffering the full response before display.

**REQ-CORE-041** (D)
The agent shall stream thinking-block content to the active frontend
incrementally when the model produces extended thinking output.

**REQ-CORE-042** (D)
The agent shall display tool-call start and end events to the active frontend,
including the tool name, arguments, and result summary.

**REQ-CORE-043** (D)
The agent shall display model-selection events (provider, model ID, context
window size) to the active frontend at the start of each session.

**REQ-CORE-044** (D)
The agent shall display session statistics (total tokens, cache tokens, cost
estimate in deci-mils) to the active frontend after each completed turn.

**REQ-CORE-045** (D)
The agent shall display automatic-retry events (attempt number, delay,
error message) to the active frontend when a transient provider error causes
the agent to retry a request.

**REQ-CORE-046** (D)
The agent shall display compaction events (start and end, with summary or
error) to the active frontend when context compaction occurs.

---

**Historical — REQ-CORE-047 (then-current CSM-1 behavior; superseded by REQ-CORE-047a–047g)**
When the environment variable `COYOTE_INCREMENTAL_MARKUP` is set to `1`, the
GUI frontend shall opt into the accepted incremental-markup presentation path.
When the variable is absent or set to `0`, the existing Markdown presentation
path shall remain the default. The variable shall affect live GUI assistant
rendering only; Plain output and existing Markdown history replay shall retain
their then-current semantics. Session replay shall use the persisted format of each
assistant message; missing or unknown format metadata shall mean Markdown.

**Historical — REQ-CORE-048 (then-current CSM-1 behavior; superseded by REQ-CORE-047a–047g)**
In incremental-markup mode, coyote shall select and record the response format
application-side before the first assistant text delta. The model shall not be
relied upon to author authoritative message metadata. Missing format metadata
in older session records shall mean Markdown. Markdown shall remain a supported
input and persistence format. When `Format_Coyote_Stream` is selected, the
system prompt shall instruct the model to use only coyote's restricted CSM
syntax and shall prohibit arbitrary HTML/XML and Markdown `$$` display-math
delimiters. Markdown and Plain mode shall retain the existing Markdown prompt
guidance.

**Historical — REQ-CORE-049 (then-current CSM-1 behavior; superseded by REQ-CORE-047a–047g)**
In incremental-markup mode, each provider text delta shall be consumed by the
incremental parser and applied to the active GUI component immediately, without
intentional timer-based batching or coalescing. The implementation shall update
stable active components rather than create a widget per token. Structures that
require completion, including tables, display math, and literal code blocks, may remain
provisional until their complete boundary is received and shall then be
realized as native or selectable components. Self-closing horizontal rules
shall emit and realize as native separators immediately. Complete `<h1>` through
`<h6>` blocks shall become selectable native heading labels at their closing
boundaries. Complete `<blockquote>...</blockquote>` blocks shall become framed,
selectable native text components at their closing boundaries. Invalid markup
shall fall back to visible escaped or plain source.

---

#### 3.1.4a Current Markdown response and persistence baseline

The CSM parser, semantic document, response renderer/presenter/streaming owner,
format enums and fields, environment toggle, prompt branch, persistence metadata
writing, replay selection, and RPC response-format event are not part of the
current product baseline. Assistant output uses direct libcmark-gfm Markdown
rendering, with native GFM tables and the native Ada math engine for supported
standalone and inline math. Earlier Presentation MathML rendering is superseded;
legacy MathML-shaped source is shown visibly as unsupported text.

New assistant JSONL records contain no `format` or `formatVersion` fields. Older
records containing those fields remain loadable because the fields are ignored;
their content is handled normally as Markdown during replay. These statements
specify the current implementation baseline and compatibility disposition; they
do not add a separate user-visible response-format requirement.

Historical REQ-CORE-047a through REQ-CORE-047h grammar, recovery, prompt,
presentation, and persistence requirements are superseded by this baseline.
Their original qualification evidence remains in the dated PCR-101/PCR-103
records in this specification and in the Test Plan.

#### 3.1.5 Tool Execution

**REQ-CORE-050** (T)
The agent shall provide a built-in `shell` tool that executes a shell command
and returns its combined stdout/stderr output as the tool result.

**REQ-CORE-051** (T)
When the `shell` tool is called with a non-empty `media_type` argument, the
tool shall capture stdout as raw bytes, base64-encode them, and return an
image content block of the specified MIME type instead of a text result.

**REQ-CORE-052** (T)
The shell shall bound the model-facing text preview without discarding
archive data. With session persistence enabled, it shall stream raw stdout
and stderr separately into private session-owned files, with no application
storage quota. Tool results shall identify capture paths outside the preview
budget and distinguish preview truncation, stream capture status, and command
outcome. Archive failures shall not stop the shell from draining output.
Memory-only runs shall not write durable tool artifacts.

**REQ-CORE-053** (I)
Image tool results (non-empty `media_type`) shall bypass the size cap entirely
and be returned without truncation.

**REQ-CORE-054** (D)
When the model invokes a tool and `--no-tools` is active, the agent shall
return an error result to the model rather than executing the tool.

**REQ-CORE-055** (D)
Tool execution shall be abortable: when the user triggers an abort (via the
GUI Stop action), a running tool invocation
shall be cancelled and the agent loop shall terminate cleanly. A running
provider HTTP/SSE request shall also be interruptible without waiting for the
next response-body chunk.

**REQ-CORE-055a** (D)
A live or queued tool invocation shall support targeted cancellation by its
stable tool-call ID without cancelling unrelated tools or the enclosing agent
turn. A queued target shall produce one terminal cancelled tool result without
being started. Global GUI Stop shall retain its existing whole-turn semantics.

**REQ-CORE-055b** (D)
Targeted cancellation shall preserve the existing tool-result identity and
status contract: the result shall retain the original tool-call ID, use
`status: "cancelled"`, set the error flag, and remain in the ordered tool
result batch sent to the provider and persisted to session JSONL. A supplied
user message shall be appended to that cancelled result text rather than
persisted as a separate semantic user message.

**REQ-CORE-055c** (D/T)
The GTK GUI shall expose targeted cancellation as card-level `Abort` and
`Abort With Message...` actions, preserve `View Details` for terminal cards,
and keep targeted actions disabled after completion. The Agent menu shall
provide equivalent actions and distinguish them from whole-turn `Stop`.

**REQ-CORE-055d** (D/T)
Coordinator RPC shall carry an `abortTool` command containing a required
`toolId` string and optional `message` string. Local and RPC controls shall
remain distinct from whole-agent Stop.


**REQ-CORE-057** (T)
When the shell tool receives a positive `timeout` value, it shall send SIGTERM
to the command process group when the timeout expires, allow the configured
`shellTerminationGraceSeconds` interval for clean termination, and send SIGKILL
if the process group remains active. The result shall remain an error with the
existing timeout notice and collected partial output, subject to the result-size
cap. The timeout notice shall remain in the result sent to the model even if
captured output is truncated. A zero, negative, absent, or non-integer timeout
shall remain unlimited.

**REQ-CORE-056** (I)
The shell tool shall accept an optional integer `run_group` argument. When
every tool call in a turn carries a valid `run_group > 0`, tool calls shall
be executed in groups: calls within the same group run concurrently, groups
run sequentially in ascending group-number order. When any tool call lacks a
`run_group` (or has `run_group = 0`), all calls in the turn shall execute
sequentially in the original call order. The `run_group` field shall be
stripped from the arguments JSON before the command executor receives it.

---

#### 3.1.6 Context Compaction

**REQ-CORE-060** (D)
When the estimated token count of the conversation history reaches or exceeds
the configured compaction threshold, the agent shall automatically trigger
context compaction before sending the next provider request. The threshold
shall be expressed as a percentage of the active model's context window:
`floor(Context_Window × Compaction_Threshold_Percent / 100)`. The percentage
shall be configurable from 1 through 100, with a default of 80 percent.
Automatic compaction shall be evaluated on a step-wise basis: after each
completed model/tool step has been appended and persisted, and before another
model request is sent. It shall not wait for the complete user turn to finish.

**REQ-CORE-061** (D)
The agent shall support manual compaction triggered by the user through the
`:compact` GUI command.

**REQ-CORE-062** (D)
Context compaction shall call the active model once with a structured
summarisation prompt, replace the in-memory history with one compaction
summary message followed by a retained tail of the transcript, and record a
compaction entry in the session JSONL file.

**REQ-CORE-063** (D)
When compaction fails (provider error, parsing failure), the in-memory
history shall be left unchanged and an error notice shall be displayed to
the user.

**REQ-CORE-064** (I)
The `--one-shot` and `--subagent` modes shall disable automatic compaction.

**REQ-CORE-065** (D)
The compaction summarisation prompt shall use a structured nine-section
format: (1) Primary Request and Intent, (2) Key Technical Concepts,
(3) Files and Code Sections (with full code snippets and rationale),
(4) Errors and Fixes, (5) Problem Solving, (6) All User Messages (not
tool results), (7) Pending Tasks, (8) Current Work (with verbatim quotes
from the most recent conversation), and (9) Optional Next Step.

**REQ-CORE-066** (D)
The agent shall include an analysis-block drafting phase in the compaction
prompt where the model organises its reasoning before writing the summary.
The analysis block shall be stripped from the stored summary after
compaction completes, retaining only the summary content in context.

**REQ-CORE-067** (D)
The agent shall implement a circuit breaker for automatic compaction:
after three consecutive compaction failures (any cause — provider error,
parsing failure, or empty summary), automatic compaction shall be
suspended for the remainder of the session. Manual compaction shall
still be available.

**REQ-CORE-068** (D)
The agent shall support partial compaction: when the conversation history
reaches the configured percentage compaction threshold, the agent may keep the
most recent N
turns verbatim and summarise only the earlier portion. The summarised
portion shall be presented as a continuation preamble prefixed with
"This session is being continued from a previous conversation that ran
out of context."

---

#### 3.1.7 Model and Provider Selection

**REQ-CORE-070** (D)
When no `--model` argument is given, the agent shall read the default model
from `~/.coyote/settings.json` (`defaultProvider` / `defaultModel` fields).

**REQ-CORE-071** (D)
When neither `--model` nor `settings.json` specifies a model, the agent shall
select the first available model from the live model registry.

**REQ-CORE-072** (D)
The agent shall support the following LLM providers: OpenAI (Responses API),
Anthropic Messages, GitHub Copilot, OpenRouter, OpenCode Go, Ollama Cloud,
and OpenAI Codex (ChatGPT subscription backend).

**REQ-CORE-073** (D)
API keys for each provider shall be resolved in the following order: (1) a
stored `apiKey` credential in `~/.coyote/auth.json`, (2) a literal `apiKey`
in `~/.coyote/models.json`, (3) a `${ENV_VAR}` interpolation in `models.json`,
(4) the provider-standard environment variable name.
**REQ-CORE-074** (D)
GitHub Copilot tokens that are expired or near expiry shall be automatically
refreshed using the stored refresh token before the request is sent.

**REQ-CORE-144** (D/T)
The Codex provider shall proactively refresh an expired or near-expiry OAuth
access token before sending a request, and shall use the resulting access token
and account identifier in that request's bearer and account headers.

**REQ-CORE-145** (D/T)
For Codex requests, an HTTP 401 response shall trigger a guarded credential
reload and refresh, followed by one replay of the identical request at most.
The provider shall check cancellation before recovery and before replay. If
recovery or replay fails, or the replay also returns HTTP 401, the request
shall terminate without another recovery attempt. A rejected response body
shall not be emitted as SSE content or as an intermediate failed assistant
message.

**REQ-CORE-146** (D/T)
The shared Responses request helper shall not perform authentication recovery
on HTTP 401 by default; a provider shall explicitly enable its recovery hook
to reload, refresh, and replay a request. Independent provider recovery paths,
such as GitHub Copilot's, remain unchanged.

**REQ-CORE-147** (D/T)
A fresh Codex catalogue cache shall be returned without a network request. A
live catalogue fetch shall first ensure valid credentials; if the fetch returns
HTTP 401, it shall perform guarded credential recovery and one identical fetch
replay at most before applying stale-cache fallback. The existing policy that
prohibited refresh during catalogue loading is superseded.

**REQ-CORE-148** (D/T)
A successful Codex refresh response may omit `refresh_token`; in that case the
previous refresh token shall be retained. Initial authorization-code login
shall continue to require a non-empty `refresh_token`.

**REQ-CORE-149** (D/T/I)
Codex refresh and recovery shall coordinate across coyote processes using a
stable Linux credential-lock facility. Lock acquisition shall be cancellable,
use a monotonic timeout bounded to 60 seconds, and poll every 50 ms. Ensure
and recovery shall reload `auth.json` after acquiring the refresh lock and
treat the latest stored credential as authoritative, including an empty or
missing Codex credential after logout. A successful refresh shall be persisted
before a late cancellation check and request replay. Credential updates shall
preserve unrelated provider credentials, and malformed existing JSON shall
not be overwritten. Public Codex saves, including login and logout, shall
share the refresh lock; private child persistence shall use only the short
auth-store lock. Lock files shall use mode 0600, close-on-exec, and no-follow
semantics, shall not be unlinked during normal operation, and shall rely on
kernel lock release after process exit or crash. Codex token POSTs shall use
10-second connect and 30-second total timeouts; other HTTP request timeout
defaults shall remain unchanged.

**REQ-CORE-075** (D)
In the retired Acme frontend, the model could be switched at runtime by sending a
`coyote-model+PID/PROVIDER/ID` token via the `/coyote-model` plumb port.
The switch shall take effect on the next `Run_Prompt` call.

**REQ-CORE-076** (D)
In the retired Acme frontend, the thinking level could be switched at runtime by
sending a `coyote-thinking+PID/LEVEL` token via the `/coyote-thinking` plumb
port.

**REQ-CORE-077** (D)
The agent shall start and operate normally (display the selected frontend
window and accept user input) even when a configured provider's credentials
are invalid, expired, or the provider API is unreachable at startup.  The
provider's portion of the model registry shall be left empty and any
provider-specific failure shall be reported only when the user explicitly
attempts to use that provider's models.

**REQ-CORE-078** (D)
When constructing the OpenCode Go model catalogue, the agent shall obtain
per-model metadata — context window size, maximum output tokens, reasoning
support, and per-token pricing — by cross-referencing the model identifier
list from the OpenCode Go `/v1/models` endpoint against the OpenRouter
model catalogue.  For each Go model ID, the agent shall locate the
matching entry in the OpenRouter catalogue (or its on-disk cache) and
populate the catalogue `Model_Info` record from the OpenRouter fields
(`context_length`, `top_provider.max_completion_tokens`,
`supported_parameters` membership for reasoning, and pricing sub-fields).
Models not found on OpenRouter shall fall back to conservative defaults
(context window 128,000, max tokens 16,384, no reasoning).


---

#### 3.1.8 Session Persistence

**REQ-CORE-080** (T)
Each session shall be persisted as a JSONL file in
`~/.coyote/sessions/<cwd-slug>/` where `<cwd-slug>` is the URL-encoded
representation of the current working directory path.

**REQ-CORE-081** (T)
The session JSONL file shall contain a header record, one record per message
(user, assistant, tool result), compaction records, and model-change records,
in the v3 envelope format. Tool-result records shall persist a terminal
`status` of `success`, `error`, `timed_out`, or `cancelled` alongside the
legacy `isError` flag. Readers shall derive the terminal status from `isError`
when loading older records that lack `status`.

**REQ-CORE-082** (T)
When `--session UUID` is given, the agent shall reload the conversation
history from the existing JSONL file and resume the session.

**REQ-CORE-083** (T)
When `--no-session` is active, no JSONL file shall be created or written.

**REQ-CORE-084** (D)
The `coyote_list_sessions` utility shall list all sessions saved for the
current working directory, showing session UUID, name, and date.

**REQ-CORE-085** (T)
When a saved session is resumed with `--session UUID`, the agent shall restore
the sandbox profile recorded in that session's header. If the header contains
no sandbox profile, the resumed agent shall use no sandbox profile.

**REQ-CORE-086** (T)
When the active agent switches to another saved session, it shall restore the
sandbox profile recorded in the target session's header before processing the
next tool call.

**REQ-CORE-087** (T)
When the active agent switches to a saved session whose header contains no
sandbox profile, it shall clear the previously active sandbox profile before
processing the next tool call.

**REQ-CORE-088** (T)
The active sandbox profile shall propagate end-to-end to child coyote
processes: a child process created by the agent shall receive the effective
profile, initialize its agent session with that profile, and apply it to its
shell tool commands.

**REQ-CORE-089** (T)
The frontend state and the agent state shall remain synchronized for the
sandbox profile. At startup, after profile changes, and after session resume
or switching, the displayed profile, the agent's effective profile, and the
profile propagated to child processes shall identify the same value.
---

#### 3.1.9 Skill Discovery

**REQ-CORE-090** (T)
The agent shall discover SKILL.md files from the following root groups, in order:
`~/.coyote/skills/*/SKILL.md`, `~/.agents/skills/*/SKILL.md`,
`$BASE/share/agents/skills/*/SKILL.md`, the configured `skillPaths` roots
in JSON-array order, `{CWD}/.coyote/skills/*/SKILL.md`, and
`{CWD}/.agents/skills/*/SKILL.md`. Each configured root shall contain child
skill directories with `SKILL.md` files.

**REQ-CORE-090a** (T)
The optional `skillPaths` setting shall be a JSON array of additional absolute
skill-root directory paths in `~/.coyote/settings.json`. Missing, malformed,
empty, or non-string entries shall result in no entry for that element without
preventing startup. Later roots shall shadow earlier skills with the same name.

**REQ-CORE-091** (T)
A SKILL.md file that is missing a `name` or `description` YAML frontmatter
field shall be silently skipped.

**REQ-CORE-092** (D)
Discovered skills shall be formatted into an XML-style block and included in
the system prompt sent to the model.

**REQ-CORE-093** (I)
Project-local skills (CWD roots) shall shadow global skills of the same name.

**REQ-CORE-094** (I)
When the executable path is of the form `$BASE/bin/coyote`, the agent shall
derive the installation prefix `$BASE` by resolving the real path of the
executable and taking the parent of its parent directory; otherwise
`$BASE` shall be empty and the installation-relative skill root
(`$BASE/share/agents/skills/`) shall be skipped.

---

#### 3.1.10 Retired Acme Frontend Requirements (historical)

**REQ-CORE-100** (D)
The Acme frontend shall open a named window in the running acme instance via
the 9P VFS, using the window ID from `$winid`.

**REQ-CORE-101** (D)
The Acme frontend shall support the following tag commands: Send, Stop, New,
Clear, Continue, Models, Sessions, Thinking, Stats, Compact, Pause, Resume, SetDefault.

**REQ-CORE-102** (D)
The Send tag command shall read the window body text below the last prompt
separator and send it as a new user prompt.

**REQ-CORE-103** (D)
The Stop tag command shall abort the currently running agent turn, cancel
any in-progress tool execution, and interrupt a blocked provider request.

**REQ-CORE-104** (D)
The New tag command shall spawn a new coyote instance in a new acme window.

**REQ-CORE-105** (D)
The Sessions tag command shall display the list of sessions for the current
working directory in the window.

**REQ-CORE-106** (D)
The Stats tag command shall display cumulative session statistics (total
tokens, cost) in the window.

**REQ-CORE-107** (D)
The Pause and Resume tag commands shall pause and resume the agent loop at
the next turn boundary.

**REQ-CORE-108** (D)
In the Acme frontend, a `coyote-fork+PID/UUID/N[/S]` token sent via the
`/coyote-fork` plumb port shall fork the session at turn N (and optionally
step S within that turn) and open the forked session in a new coyote window.
When the optional step suffix `/S` is present, the fork shall capture the
conversation up to and including the S-th assistant message and all tool
results from that message's tool-call batch. When the step suffix is absent,
the fork shall capture all complete turns up to and including turn N (the
current behaviour).

**REQ-CORE-108a** (D)
A turn footer carrying a fork token shall be emitted after every assistant
message — both intermediate tool-call responses (stop reason `toolUse`) and
final text responses (stop reason `stop` or `length`). The final footer of
each turn shall use the full-turn token format (`coyote-fork+PID/UUID/N`,
no step suffix) and a double-line separator; intermediate footers shall use
the step-level token format (`coyote-fork+PID/UUID/N/S`) and a single-line
separator to visually distinguish step boundaries from turn boundaries.

**REQ-CORE-108b** (D)
Step-level footers shall be emitted after the last tool result of the
corresponding tool-call batch, so that the forked session includes both the
assistant's tool-call message and the tool results, forming a valid and
loadable conversation state.

**REQ-CORE-109** (D)
The SetDefault tag command shall write the active model identifier and
thinking level to `~/.coyote/settings.json` under the `defaultProvider`,
`defaultModel`, and `defaultThinkingLevel` keys, so that subsequent coyote
sessions inherit the current configuration as their default.

---

#### 3.1.11 GUI Frontend

**REQ-CORE-110** (D)
The GUI frontend shall open a GTK3 application window containing a
conversation view, a prompt input area, a menu bar, and a status bar.  The
status bar shall remain persistent at the bottom of the window and shall
present organized information in three groups whose text fields are
read-only, selectable, and copyable: (a) status and context — a single-line
`Status` field showing the latest lifecycle message without scrollback, a tool
count reporting tools completed and tools running, and a context-window fill
indicator captioned `Context used` that displays prompt tokens used against
the active model context limit and the used percentage inside the meter, or
`Unavailable` when the limit is unknown, and a cache reuse indicator
captioned `Cache reuse rate` that compares the latest qualifying call's
cached prefix reads with its normalized prompt token total, or `Unavailable`
when that call's values are not known, as detailed in REQ-CORE-110a; (b)
model and settings — the current model and the selected agent's own thinking
level; the coordinator-global subagent model and subagent thinking level that
a newly launched subagent without an explicit `--model` would resolve to, each
marked `(Override)` independently only while its corresponding ephemeral
runtime override is
active; the sandbox profile; and (c) session — the working directory and the
full session identifier.
Fields shall remain present when their value is
unavailable; they shall report `Unavailable`, or the applicable empty state
such as `None` or `Default`, rather than being omitted.  At narrower window
widths the status bar may wrap whole fields onto additional lines while
keeping each field intact.  The indicator shall use the active model context
window as its denominator and canonical prompt-context occupancy as its
numerator.  Generated output and reasoning tokens shall not contribute to
occupancy; provider-reported cache components shall not be double-counted.
The indicator shall clamp its displayed fraction to [0, 1], display an empty
fraction when the context window is unavailable, and refresh after
completed model messages, tool-result batches, compaction, and session
replay.  Status text, tool counts, context occupancy, and cache reuse data
shall reflect the selected agent and shall be carried outside the replayable
transcript: replaying or clearing a conversation shall not overwrite them from
historical
updates.  Session resume may seed the restored session's context occupancy
and cache reuse data, and selecting an agent shall present that agent's own
live status.  The status bar and its fields shall remain contextual Help
targets for the Status
Area topic, and the overview Help topic shall be retained.  The main menu bar
shall use the top-level order `File`, `Edit`, `View`, custom agent controls,
`Options`, and `Help`; `Help` shall be the rightmost menu.  The window title
shall identify the application and optional instance label, shall use spaces
around the colon separator, and shall not contain transient lifecycle status.

**REQ-CORE-110a** (D)
The status bar shall place a `Cache reuse rate` meter next to the `Context
used` meter in the status and context group.  The meter shall report the
selected agent's latest completed model call whose stop reason is normal
(`stop`), length (`length`), or tool use (`toolUse`); an aborted, failed, or
otherwise incomplete call shall not replace it.  The numerator shall be the
provider-reported cached prefix-read token count for that call, and the
denominator shall be the provider-normalized prompt token total reported for
the same call.  Cache writes shall not be counted as reuse; they remain part
of the prompt total when the provider includes them.
The readout shall show SI-abbreviated cached and prompt token counts and the
truncated reuse percentage, and the tooltip shall expose the exact counts.
The meter fill shall use `min(cached, normalized) / normalized`.  The meter
shall show `Unavailable` with an empty fraction when that call lacks an
explicitly reported cache-read count or its normalized prompt total is zero;
an explicitly reported zero read with a positive prompt total is a measurable
zero.  A legacy saved session without the explicit cache-read-known marker
shall treat a positive recorded cache read as known only when a normalized
prompt total is also recorded; otherwise the meter shall show `Unavailable`.
A resumed saved session shall restore the meter from the latest qualifying
assistant message when the needed values are available, and a new or reset
session shall show `Unavailable` until a qualifying call completes.  The
meter shall follow the selected agent and be retained per runtime agent
independently of transcript replay.

**REQ-CORE-110b** (D)
In addition to the status bar meter, the GTK final `Turn summary` and each
GTK `Step summary` shall place a `Cache reuse rate` meter beside `Context
used` when that summary's recorded cache pair is valid.  A Step summary shall
report the same-call snapshot for the model call that initiated its tool
batch: the assistant call whose tool-use stop produced the tools summarized
by that step.  Each meter shall report that call as the frozen fraction of
provider-reported cached prefix-read tokens over the call's normalized
recorded input token total.  The normalized recorded input shall be the
prompt total used for that call, with cache reads and writes included where
the provider reports them separately; cache writes shall not count as reuse.
The meter shall use the recorded input total as its denominator and shall
neither require nor substitute a model context-window limit.  It shall show
the cached and input token counts and the truncated percentage inside the
meter.  It shall show a measured zero when a zero cached-read count is
recorded with a positive input total, and shall omit the field when the
cached-read count or the input total is absent or invalid, or when the input
total is zero.  The optional footer `metrics` fields `cacheRead` and
`cacheInputTokens` shall carry the pair for final and Step summaries.  A live
summary and a replayed summary, including a legacy session record, shall
render the meter when its recorded values are valid.  The summary shall use
the existing saved usage fields without adding a session field. Step-footer
timing, Plain output, and the JSONL schema shall be unchanged.

**REQ-CORE-111** (D)
Completed assistant response blocks in the GTK conversation shall be rendered
as GitHub Flavored Markdown through libcmark-gfm. The contract includes
headings, emphasis, inline and fenced code, links, strikethrough, block quotes,
lists, nested-list indentation, ordered-list starting values, tables, images,
and thematic breaks. A response may remain plain text while streaming and
shall be converted when the completed response block is rendered. Conversion
failure shall preserve visible source text, and copying rendered text shall
not expose Pango markup. Native GFM tables remain native GTK tables. The
native Ada math engine shall render supported inline and standalone math in completed response blocks. It
shall protect code spans and code blocks from math parsing and preserve
unsupported math source visibly as text. Supported math includes common symbols,
fractions, scripts, square roots, indexed roots, text/roman content, arrays,
font styles, delimiters, limits, and accents. This is a bounded common-math
contract, not full TeX compatibility.

For completed assistant Markdown blocks in the GTK conversation, local image
destinations may resolve only when the active session source directory is
non-empty. Relative paths (including percent-escaped components) and valid
local `file:` URIs are resolved only to files beneath that source directory;
all symlink components are rejected. PNG and JPEG images shall be decoded and
scaled for inline GTK display within the stated resource limits. Loader policy
and scheduling shall be owned by Ada; any C interoperability code shall remain
a thin POSIX/Gtk shim without loader policy or scheduling.

This is a scoped local-image capability, not a general Markdown guarantee:
remote images are not fetched, and Plain output and SQC replay retain text
fallback; native table cells expose image alt text only. The GUI preserves each
image's alt caption visibly beside its inline image for selection, copying, and
search; linked captions remain clickable. Image loading uses at most two
workers and 32 outstanding jobs. Source files are limited to 8 MiB,
each dimension to 8192 pixels, and total pixels to 16 million. Displayed images
fit within 640×600 without upscaling, with at most 16 insertions per response.
Missing source context, remote or unsupported destinations, missing files,
paths outside the session directory, symlink components, and decode failures
retain visible alt-text fallback. No remote assets are fetched or persisted,
and no full-size viewer or resize reflow is provided.

Actionable rendered links in GTK text views shall show a pointing-hand cursor
on hover and expose their destination as a plain-text tooltip. Ordinary text
and leaving a link shall restore the normal text cursor; hovering shall not
activate a link. Scrolling beneath a stationary pointer shall refresh this
feedback.

The native GTK widget hierarchy is the supported GUI conversation presentation.
Legacy `format` and `formatVersion` fields in old JSONL are ignored during replay,
whose content is handled as Markdown.

**REQ-CORE-112** (D)
Tool calls shall be rendered in the conversation view as graphical cards
using the GTK renderer, showing the tool name, argument summary, and a
status indicator.  The lifecycle vocabulary shall distinguish `Queued`,
`Running`, `Completed`, `Error`, `Timed out`, and `Cancelled`.  A card shall
remain `Queued` until its worker starts; this is required for sequential and
run-group execution.  Every card shall be clickable to open a captured
tool-call detail snapshot.  While execution is active, the snapshot shall
show the invocation metadata and arguments, `Queued` or `Running` status,
and an explicit message that no result is available yet.  Completed,
failed, timed-out, and cancelled snapshots shall additionally show the
captured result or diagnostic text.

**REQ-CORE-112a** (D/T)
Live tool-call cards shall show elapsed running time, excluding queued wait.
The counter shall stop when the call terminates, including success, failure,
timeout, cancellation, or termination of its owning request/agent. Switching
between virtual agents shall preserve running and final elapsed values.
Restored session history without recorded timing shall not fabricate a
duration.

**REQ-CORE-113** (D)
The GUI frontend shall provide the following native menu actions: Send, Stop,
New, Clear Conversation, Models, Session Stats, Compact, Pause, and Resume.
The runtime actions shall be grouped under a custom Agent menu, and persistent
preferences shall be grouped under Options. Stop, Pause, and Resume shall be
disabled in the Agent menu when they cannot apply to the current run mode.
Selecting File → Exit or closing the main window shall cancel any active
request, terminate the GUI agent and shutdown-monitor tasks, and exit the
process cleanly.

**REQ-CORE-113a** (D)
The GUI frontend shall provide a rightmost Help menu containing Click for
Help, Overview, task-oriented Help entries, Index, Keys & Shortcuts, and
Product Information. Overview, task entries, Index, and Keys & Shortcuts
shall be opened in the external Yelp viewer using the `help:coyote` URI
scheme; the Help viewer is not required to be a GTK transient child of the
coyote window. Product Information shall be an in-process dialog that shows
the application name, version, and license even when Yelp is unavailable. Click for Help shall arm
contextual help rather than open a topic immediately. F1 shall open Overview;
Shift+F1 shall arm Click for Help with the question-mark pointer; and the next
left click in any main-window control area, menu, prompt, status area, or
conversation area shall open the corresponding contextual topic in Yelp
without activating the clicked control.

**REQ-CORE-113b** (D)
GUI dialogs and support windows other than the Agents window specified by
REQ-CORE-115 shall use application-identifying titles, shall be transient for
the main window, shall close on Ctrl+W, and shall place the affirmative
specific action before Cancel where both actions are present. The Agents
window is a modeless, independent top-level companion and shall not be
transient for the main window, so tiling window managers may tile it normally.
Escape shall cancel armed contextual Help; otherwise it shall retain native
widget behavior or invoke the applicable Stop action. Transient support
windows shall also close or hide on Escape. The Change Model search field
shall clear a non-empty query on Escape and cancel the dialog when the query is
empty. List dialogs shall select an initial row when available, and Enter,
keypad Enter, Space, or row activation shall perform the affirmative action.
Lifecycle status shall be displayed in the status area rather than the window
title. The conversation selection shall own the desktop PRIMARY selection
without changing the ordinary clipboard. Middle-button transfer into the
prompt shall insert PRIMARY text at the pointer location without highlighting
it.

**REQ-CORE-113c** (D)
The GUI frontend shall provide an Edit menu containing Cut, Copy, Paste,
Select All, and Deselect All. Cut and Paste shall operate on the prompt.
When the prompt has focus, Copy, Select All, and Deselect All shall operate on
the prompt. Otherwise conversation commands shall resolve the focused
conversation text view, then a retained conversation selection, then the
active response view. Unavailable Edit actions shall be disabled rather than
removed. Return and keypad Enter shall submit the prompt; Ctrl+Return shall
also submit explicitly, while Shift+Return and Alt+Return shall preserve
multi-line prompt editing. Prompt text shall be cleared only after queue
acceptance.

**REQ-CORE-113d** (D)
The GUI Session Stats action shall open one reusable, modeless support window
transient for the main window, titled `coyote : Session Stats`. The window
shall present selectable read-only values grouped into Session, Last Turn,
and Session Totals sections, use the desktop font settings, provide a
scrollable report area and a visible Close action, and close on Ctrl+W. New
statistics shall refresh an open window, and starting or switching sessions
shall clear the previous session's statistics.

**REQ-CORE-113e** (D/T/I)
Each GUI tool card shall provide a `View Details` action that opens an
independent, non-modal, modeless co-primary inspection window titled
`coyote : Tool Call Details`, transient for its parent conversation window.
The default size shall be 760 × 600 pixels and the minimum size 600 × 400
pixels. Multiple activations shall create independent windows, each retaining
its own captured snapshot. The conversation card shall display only the compact
tool summary and status; it shall not display raw arguments, full results, or
image result content.

The detail window shall present compact, fixed metadata fields that are
selectable. Long metadata values shall remain on one line and be ellipsized;
the complete value shall remain selectable and copyable and shall be available
as a tooltip. The window shall provide File → Close, Edit → Copy and Select
All, and Help menus, plus the existing stationary visible Close and Help
actions. It shall not place the content in an outer scroller. Its work area
shall use a vertical `Gtk.Paned` with one sash initially positioned at
approximately 40% of the work-area height for arguments and 60% for result.
Pane headings and status shall remain fixed as content scrolls.

The arguments pane shall contain exactly one scrollable, read-only monospace
text view containing all labelled decoded arguments. Individual arguments
shall not have separate scrollers. The result pane shall contain exactly one
scrollable read-only monospace text view for textual results, or one scrollable
image presentation for image results. For an active call, the snapshot shall
show tool name, `Queued` or `Running` status, session timestamp, model, source
directory, turn number, call position, captured arguments, and an explicit
no-result-yet message. For a completed call, it shall show the full captured
result or decode an image result into a GTK image. Existing hidden-argument
filtering, image fallback, result status, and status-color-independent meaning
shall be preserved. The window shall capture all detail data at render time and
shall not re-read the session file when opened. Missing result records shall be
shown as cancelled. The active snapshot is not live-updating; users may reopen
the card after completion to inspect the terminal result. The window shall
retain keyboard operation and Ctrl+W closure.

**REQ-CORE-113f** (D/T/I)
The interactive GTK frontend shall provide `Options → Sandbox Profiles...` as
one reusable, modeless co-primary window titled `coyote : Sandbox Profiles`.
The existing `Agent → Sandbox Profile...` action and Ctrl+Shift+S accelerator
shall remain the quick chooser for changing the active session's profile; they
shall not be replaced by the manager.

**REQ-CORE-113g** (D/T/I)
The Sandbox Profiles manager shall provide New, Duplicate Profile, Save,
Cancel, Refresh, and Use Profile operations and shall not provide Rename or
Delete. It shall present a single-selection profile list on the left and one
always-visible editable profile form on the right. The form shall expose the
profile name and five editable rule categories: allow write, deny write, deny
read, allow read, and allow devices. The manager shall retain multiple
in-memory profile drafts, visibly identify dirty drafts, and allow switching
among drafts without losing unsaved changes. New and Duplicate Profile shall
create drafts without writing profile files. Save shall validate and process
all dirty drafts; Cancel shall discard all drafts and reload persisted profiles. A
failed Save shall retain unsaved drafts and identify profiles that were not
saved.

**REQ-CORE-113h** (D/T/I)
Sandbox profile filesystem rules shall preserve user-entered `~`, relative
paths (including `.`, `..`, `./`, and `../` forms), absolute paths, and
missing paths in the profile definition. At execution time, relative paths shall be
normalized against the command working directory. Paths that do not exist
shall be skipped rather than rejected by profile editing or runtime argument
construction.

**REQ-CORE-113i** (T/I)
Sandbox profile draft persistence shall use synchronous local profile-file
access. Use Profile shall remain a runtime operation: it shall route the typed
`Set_Sandbox` operation to the selected live agent through the local prompt
queue for an in-process agent or the versioned RPC control channel for a
coordinator-launched child, rather than changing the active session directly
from the manager.

**REQ-CORE-114** (D)
The GUI frontend shall support vi-style scroll navigation (`j`, `k`, `g`,
`G`/Shift+`g`, Ctrl+D, and Ctrl+U) in the conversation view. These bindings
shall apply when a conversation text view has keyboard focus and shall not
intercept prompt editing, agent-tree navigation, list navigation, or other
focusable controls. Plain wheel scrolling shall retain native behavior.

**REQ-CORE-115** (D/T/I)
The GUI frontend shall retain the application identity `coyote` for desktop
launchers and shall provide an agents panel implemented as a tree view. The
panel shall be presented as a modeless `coyote : Agents` independent
top-level companion window associated with the coordinator's main window but
not transient for it. It shall be visible by default, hideable and
reopenable through `View → Agents Window`, and closable without stopping the
coordinator. The main agent shall be the top-level tree element and each
subagent shall appear as a child of the agent that launched it. Each tree
element shall identify the agent label and lifecycle state in text as well as
any status indicator. Selecting an agent shall make its virtual window active:
the shared conversation view shall display that agent's conversation state,
typed prompts shall be sent to that live agent, and Stop, Pause, and Resume
shall target that live agent. Selection shall not create or map a top-level
desktop window for that agent. Completed, aborted, failed, or disconnected
agents shall remain selectable for review within the current session, but
controls that require a live process shall be disabled. Ordinary
`File → New Window` behavior, when requested explicitly, remains a separate
physical-window operation.

**REQ-CORE-115a** (D/T/I)
When a coordinator launches a `--subagent`, the child shall use a headless
frontend connected to the coordinator through a local, bidirectional,
versioned RPC channel. The channel shall carry the child's structured
conversation and lifecycle events, including streaming text and thinking,
tool execution, notices, turn completion, statistics, errors, and terminal
state. The coordinator shall route selected-agent prompts and steering
messages over the channel. The RPC interface shall carry a runtime agent
identity and parent runtime identity so recursively launched agents can be
placed correctly in the tree.

**REQ-CORE-115b** (I/T)
The GUI `Fork` action shall create a new durable session branch and launch it
as an independent physical GUI window. The child shall be started with the
active executable, explicit `--frontend gui`, `--physical-window`, and the
new `--session` UUID, using the fork target working directory. It shall not
be launched as a coordinator `--subagent` or registered in the parent's
virtual-agent tree. `File → New Window` shall use the same independent
physical-window launch mode without a session argument. Physical-window
launches shall clear inherited coordinator and session-lineage environment
variables before startup.

**REQ-CORE-115c** (D/T/I)
After a successful GUI New Session, session Switch, or in-place Fork that
replaces the active coordinator session, the coordinator shall discard all
prior virtual-agent worker rows, nested worker records, and in-memory agent
conversation histories, then reselect the root agent in the Ready state.
Completed agents shall remain available for review only within the same active
session. Session reset shall not modify saved JSONL files; ordinary conversation
Clear shall retain its existing behavior. Root-session bootstrap and history
replay shall follow the unfiltered GTK conversation reset. A GUI Fork launched
in a separate physical window shall not clear or otherwise alter the original
window's agent tree or histories. If binding the replacement RPC endpoint fails
after the durable session is loaded, the GUI shall detach the old service, commit
the agent reset with a warning that RPC is disabled, and leave the service able
to recover on a later rotation; it shall not force-kill worker processes.

**REQ-CORE-125** (D)
The GUI frontend shall support zooming the conversation view, prompt area,
and status bar text via menu accelerators (Ctrl++/Ctrl+-/Ctrl+0) and via
Ctrl+mouse-wheel over the conversation view.  Zoom steps shall adjust the
effective font point size from the system-font baseline and shall clamp the
effective size to a bounded range so that text remains legible and layout
remains usable.  Plain (non-Ctrl) wheel scrolling shall retain its normal
viewport-scrolling behaviour.

**REQ-CORE-124** (D)
The GUI conversation view shall recognize inline math delimited by `$...$` or
`\(...\)` and standalone display math delimited by `$$...$$` or
`\[...\]`. Code spans and code blocks shall be protected from math extraction.
Supported expressions shall be laid out with the native Ada math engine;
unsupported expressions and legacy MathML source shall remain visible as source
text. The engine shall support common symbols, fractions, scripts, square roots,
indexed roots, text/roman content, arrays, font styles, delimiters, limits, and
accents. This requirement does not promise full TeX compatibility.
**REQ-CORE-116** (D)
The GUI frontend shall provide an `Options → Preferences...` dialog for editing
persistent defaults without changing the active session. The dialog shall
expose two shared model-picker buttons: default model and default subagent
model. Each picker shall select a model and a thinking level together, making
the shared model picker the sole GUI thinking-level selector. The dialog shall
not provide a standalone thinking field, and the Agent menu shall not provide a
Thinking Level submenu. The dialog shall also expose the default sandbox
profile, automatic compaction enablement, the compaction threshold percentage,
maximum subagent recursion depth, the shell termination grace period, the
ordered list of additional skill directories, and whether the GTK model picker
displays SI-prefixed or dB prices. The threshold percentage shall be an integer
from 1 through 100 and shall default to 80. Model and thinking changes made
through either picker button shall remain drafts until Save; Cancel shall
discard them. Save shall persist the default thinking level as
`defaultThinkingLevel` and the subagent thinking level as
`defaultSubagentThinkingLevel`. The subagent picker's `Use default model`
choice shall clear only the persisted subagent model preference, and its
inherit thinking choice shall clear only `defaultSubagentThinkingLevel`.
Explicit `Off` shall remain a distinct persisted reasoning level.

**REQ-CORE-117** (D)
The GUI Preferences dialog shall also provide an HTTP low-speed timeout from 0
through 300 seconds, defaulting to 30; zero disables the timeout. It shall be
persisted as `httpLowSpeedTimeSeconds` in `~/.coyote/settings.json` and apply to
subsequently created sessions. Provider requests shall use a fixed one-byte per
second low-speed limit; curl operation timeouts shall be retried by the normal
agent retry policy, while user cancellation shall remain non-retryable.

When the user saves GUI preferences, the frontend shall persist the default
model as `defaultProvider` and `defaultModel`, the thinking level as
`defaultThinkingLevel`, the sandbox profile as `defaultSandboxProfile`, the
subagent model as `defaultSubagentProvider` and `defaultSubagentModel`, and the
subagent thinking level as `defaultSubagentThinkingLevel` in
`~/.coyote/settings.json`. A no-sandbox selection shall clear the persisted
sandbox default. The explicit subagent `Use default model` selection shall
clear only `defaultSubagentProvider` and `defaultSubagentModel`; the subagent
inherit thinking choice shall clear only `defaultSubagentThinkingLevel`.
Model and thinking selections shall be independent, and an explicit `off`
shall persist as the string `off` rather than clearing the field. The
maximum subagent recursion depth shall be persisted as the nonnegative
integer `maxRecursionDepth`, with zero disabling subagent spawning. The additional skill directories shall be persisted as the
ordered `skillPaths` JSON array; an empty list shall clear that field. The
termination grace period shall be persisted as the nonnegative integer
`shellTerminationGraceSeconds`, in seconds, bounded to 0 through 30 with a
default of 2. Zero shall send SIGTERM and escalate immediately to SIGKILL; a
second SIGTERM shall escalate immediately to SIGKILL. The value applies to the
running process and subsequent shell-tool launches without changing active
session model, thinking, or sandbox state.
The dialog shall provide Add Directory, Remove Selected, Move Up, and Move Down
controls, and Add Directory shall use a folder-selection dialog. The price
format preference shall be persisted as the optional `priceDisplay` string in
`~/.coyote/settings.json`, using `"si"` or `"db"`; absent or invalid values
shall default to `"si"`. In `"db"` mode, each positive stored price `p` in
$/MTok shall be displayed as `10 × log10 (p / 1,000,000)` dB, representing
$/tok. Zero-valued fields shall display `free`, and negative fields shall be
blank. The preference shall affect subsequently opened GTK model pickers. Automatic
compaction enablement shall be persisted as the boolean `autoCompaction`, and
the threshold percentage shall be persisted as the integer
`compactionThresholdPercent`. Missing or malformed `autoCompaction` shall
default to enabled. Missing, malformed, or out-of-range threshold percentages
shall default to 80. These preferences affect subsequently created sessions
without changing the active session.

**REQ-CORE-118** (T)
GUI preference persistence shall preserve unrelated fields in
`~/.coyote/settings.json`, update the file atomically, and report a write
failure without terminating the active session.

**REQ-CORE-119** (D)
Changing a persistent preference shall affect subsequently created sessions;
it shall not silently change the model, thinking level, sandbox profile, or
recursion limit of the active session. Existing runtime controls shall remain
available for changing the active session.

**REQ-CORE-126** (D)
The interactive GTK GUI shall issue a desktop notification after a non-aborted
agentic loop completes when its top-level window is not the active window.

**REQ-CORE-127** (T/I)
Completion notifications shall not be issued for `--subagent`, `--one-shot`,
Acme, Plain, or other noninteractive execution modes, regardless of the
persisted notification preference.

**REQ-CORE-128** (D/T)
The GTK Preferences dialog shall provide a persistent enable/disable control
for completion notifications. The setting shall be stored as the boolean
`completionNotifications` field in `~/.coyote/settings.json`; an absent or
malformed field shall default to enabled. A successful save shall update the
current interactive GUI and subsequently created sessions without changing the
active agent session.

**REQ-CORE-129** (T)
The GTK Change Model dialog shall provide a search field that filters the
model list to rows whose provider, display name, or `provider/id`
specification contain the query as a case-insensitive substring. An empty
or whitespace-only query shall show all models. The dialog shall display
the number of visible rows. Escape shall clear a non-empty query; Escape
on an empty query shall cancel the dialog. The four price columns shall use
the configured SI-prefixed or dB display mode; zero values shall show `free`,
negative values shall be blank, and numeric price ordering shall be retained. The dialog shall provide a `_Refresh` pushbutton in the search control row. Activating it shall request an explicit live catalogue refresh without blocking the GTK main loop. On completion, the dialog shall replace its rows while preserving the search query, sort state, and selected model when available. Refresh failures shall preserve the previous registry snapshot when possible and report through the existing GUI notice/status path.

**REQ-CORE-132** (D)
The interactive GTK GUI shall provide visible keyboard accelerators for the
primary actionable items in the main menu bar. The implemented accelerator set
shall include Ctrl+N (New Window), Ctrl+Shift+N (New Session), Ctrl+O (Open
Session), Ctrl+Q (Exit), Ctrl+X/C/V/A (Cut, Copy, Paste, Select All),
Ctrl+Shift+D (Deselect All), Ctrl+, (Preferences), Ctrl+Return (Send),
Ctrl+L (Clear Conversation), Escape (Stop), Ctrl+Shift+P (Pause), Ctrl+R
(Resume), Ctrl+M (Models), Ctrl+Shift+S (Sandbox Profile), Ctrl+Shift+C
(Compact Context), Ctrl+Shift+I (Session Stats), Ctrl+Shift+M
(Render Markdown), Ctrl+Shift+A (Auto-scroll), Ctrl+F (Find), and
Ctrl++/Ctrl+-/Ctrl+0 (Zoom In/Out/Reset).
Find shall open an inline search control for case-insensitive text search over
user requests, assistant responses, and thinking text, with next/previous
navigation and wraparound. Escape shall dismiss search before invoking Stop.
Every menu and menu entry shall also provide a mnemonic where GTK supports one.
Informational
Help entries have mnemonics but do not require independent accelerators.


**REQ-CORE-133** (D)
The interactive GTK conversation work area shall represent each submitted
request and its complete agent response as one vertically stacked exchange
container. An exchange shall remain open across thinking blocks, assistant
response blocks, tool calls and results, retries, and intermediate tool-step
footers. Only the final turn footer shall complete the exchange; an
intermediate step footer shall remain within it.

**REQ-CORE-134** (D/T/I)
Each exchange container shall present its content as separate native GTK
graphic elements. At minimum, the design shall provide distinct
elements for the user request, thinking output, each assistant response
block, each tool call, step and final footers, and fork actions. Each
assistant/tool step shall additionally be enclosed by a visible native GTK
`Gtk.Frame` within its owning exchange. The step frame shall contain that
step's thinking output, assistant response blocks, tool cards, and its step
or final footer and fork action; distinct assistant/tool steps shall use
distinct frames. A native tool card shall display only the same compact
tool-name, top-level argument-field, and status summary information as the
established custom Pango renderer; it shall not display raw argument JSON,
full tool results, or image result content. Each card shall provide a focusable
`View Details` action that opens the existing tool-call detail snapshot. Active
snapshots show invocation metadata, arguments, and `Running`; completed
snapshots additionally show the captured result.
Text-bearing elements shall use native selectable GTK text widgets where
selection is applicable; tool calls, the `View Details` action, and fork actions
shall use native focusable controls.

**REQ-CORE-135** (D/T/I)
The GTK conversation work area shall stack exchange containers in one
vertical host inside one outer vertical scrolled window. Individual
conversation components shall not introduce nested scrolling regions for
ordinary content. The host shall preserve normal wheel scrolling and
maintain auto-scroll behaviour while the active exchange grows when
auto-scroll is enabled.

**REQ-CORE-136** (D/T/I)
Selection in the GTK conversation work area shall be local to the selected
semantic component. The GUI shall not require selection ranges to span the
user request, thinking output, assistant response, tool card, footer, or
another exchange. When the prompt has focus, Copy and Select All shall operate
on the prompt. Otherwise conversation commands shall resolve the focused
conversation text view, then a retained conversation selection, then the
active response view. CLIPBOARD and PRIMARY shall remain independent.

**REQ-CORE-137** (D/T/I)
Live and replayed GUI conversations shall construct equivalent exchange and
component hierarchies. Tool cards shall be updated by stable tool-call ID,
including when tool starts precede completions or when multiple tool steps
occur in one exchange. Each stable tool-call ID shall retain the complete
captured detail payload while its card displays only the compact summary, and
the `View Details` action shall use that payload consistently for live and replayed
cards. Clearing or switching sessions shall remove the old exchange
hierarchy, active selections, and component callbacks before new content is
displayed.

**REQ-CORE-138** (D/T/I)
The GUI component-stack implementation shall preserve incremental streaming:
text and thinking deltas shall update an existing active component rather than
create a widget per token. Native tool cards shall update one existing compact
summary component per tool call rather than creating raw argument or full-result
widgets for streamed or completed content. The implementation shall preserve
the 200-ms first-token display objective, and shall qualify widget count,
memory, resize, zoom, replay, and repeated session-reset behaviour for histories
of at least 100, 500, and 2,000 exchanges. Qualification shall establish the
retained native Markdown, GFM table, display-math, lifecycle, selection, and
reset behavior under the same history and scaling objectives.

**REQ-CORE-139** (D/T/I)
The GUI presentation interface shall identify the start of a submitted
request and shall distinguish an intermediate step footer from a final turn
footer without parsing formatted display text. The interface shall provide
an explicit exchange-completion state for normal completion, abort, and
error termination. The Plain frontend shall retain its
current output semantics.

**REQ-CORE-143** (D/T/I)
The GTK frontend shall provide an `Agent → Subagent Model...` action that
sets ephemeral, runtime-only model and thinking overrides used by subsequently
launched subagents of the running coordinator instance. The overrides shall be
process-scoped: they shall survive `File → New Session`, shall not be written
to `~/.coyote/settings.json`, and shall disappear when the coordinator exits.
The shared model picker shall be reused with an explicit `Select` action and
shall present model and thinking as independent choices. Its `Use default
model` row shall clear only the model override and restore the persistent
`defaultSubagentProvider`/`defaultSubagentModel` behavior; the thinking
combo's inherit entry shall clear only the thinking override; an explicit
`Off` shall be a distinct level, not an inherit request. The coordinator shall
publish the overrides to child processes as `COYOTE_SUBAGENT_MODEL` and
`COYOTE_SUBAGENT_THINKING_LEVEL`, which descendants inherit. An explicit
`--model` on a subagent invocation shall outrank the model override, and
non-subagent sessions shall ignore both overrides. A valid non-empty
`COYOTE_SUBAGENT_THINKING_LEVEL` shall outrank the persistent
`defaultSubagentThinkingLevel`, which shall outrank the coordinator's current
thinking level, which shall outrank `Off`. The picker shall open with the
current model override selected, or the `Use default model` row when unset,
and the current thinking override selected, or the inherit entry when unset.
The status bar's coordinator-global `Subagent model` and `Subagent thinking`
fields shall always report what a newly launched subagent without an explicit
`--model` would resolve to. Model precedence shall be the ephemeral
coordinator override, then the persistent subagent preference when configured,
then the ordinary normal-launch model fallback. Thinking precedence shall be
`COYOTE_SUBAGENT_THINKING_LEVEL`, then the persistent subagent thinking
preference when configured, then the coordinator's current thinking level,
then `Off`. Each field shall be labeled `(Override)` independently only while
its own ephemeral override is active; a preference-derived or fallback value
shall not be labeled. The selected agent's own `Thinking` field shall remain
that agent's level and shall not be replaced by the coordinator-global
subagent values. A change shall be confirmed with an informational notice.
Physical windows shall clear `COYOTE_SUBAGENT_MODEL` and
`COYOTE_SUBAGENT_THINKING_LEVEL` so they do not inherit coordinator-only
subagent policy.

---

#### 3.1.12 Plain Frontend

**REQ-CORE-120** (D)
The Plain frontend shall write assistant text, tool summaries, and notices
to standard output as plain text with no ANSI escape codes.

**REQ-CORE-121** (D)
In ordinary `--one-shot` mode (without `--subagent`), the Plain frontend
shall write the JSON result to standard output and then exit: a single JSON object with exactly one of `output` or
`error`, `session_id` when a session is available, no guaranteed usage
metadata, and an empty final response reported as an error rather than
success.

---

#### 3.1.13 Session History Replay

**REQ-CORE-130** (D)
When a session is resumed, the agent shall replay the stored conversation
history into the active frontend so the user can see the prior exchange.

**REQ-CORE-131** (D)
History replay shall render assistant messages with the same supported
Markdown content contract and native component hierarchy as live GUI rendering.
GUI history replay uses the native GTK rendering contract; Plain history replay
remains line-oriented plain text.

---

#### 3.1.14 Error Handling

**REQ-CORE-140** (D)
All errors detected during an agent turn (provider errors, tool execution
failures, JSON parse errors) shall be displayed as notices in the active
frontend; they shall not be silently discarded.

**REQ-CORE-141** (D)
Errors shall also be written to standard error for logging purposes.

**REQ-CORE-142** (D)
The executable shall handle SIGTERM gracefully. On the first SIGTERM it shall
request cancellation of in-progress tool executions, send SIGTERM to every
running shell-tool process group including shell-launched coyote descendants,
and escalate to SIGKILL after the configured grace period. The grace period is
`0` through `30` seconds, defaults to `2`, and is configurable in the GTK
Preferences dialog. A second SIGTERM shall escalate immediately to SIGKILL.
Only records whose JSONL writes completed before shutdown are retained; pending
records shall not be flushed during shutdown. The process shall exit cleanly.

---

#### 3.1.15 Ollama Cloud Provider
#### 3.1.15 Ollama Cloud Provider

**REQ-CORE-150** (D)
The agent shall support Ollama Cloud as an LLM provider, identified by the
provider name `"ollama"`. When selected, the agent shall communicate with the
Ollama API using the OpenAI-compatible `/v1/responses` endpoint
described in REQ-CORE-154.
**REQ-CORE-151** (I)
The Ollama provider base URL shall be configurable. The cloud default is
`https://ollama.com/v1/`. When a `baseUrl` key is present in the
`~/.coyote/models.json` entry for the `"ollama"` provider, that value shall
be used instead, permitting use with a locally-running Ollama instance (e.g.
`http://localhost:11434`). The `COYOTE_OLLAMA_BASE_URL` environment
variable shall override the models.json value when set. The configured
value may be either an API root (e.g. `http://localhost:11434`) or an
OpenAI-compatible base carrying a `/v1` suffix; both normalize to the same
API root from which `/v1/responses` and `/api/tags` derive.

**REQ-CORE-152** (D)
Ollama API authentication shall use a bearer token in the `Authorization:
Bearer <token>` HTTP header. The token shall be resolved using the standard
API key resolution order (REQ-CORE-073), with the provider-standard
environment variable `OLLAMA_API_KEY`. When no API key resolves, the
`Authorization` header shall be omitted entirely, permitting keyless local
Ollama servers.

**REQ-CORE-153** (D)
The Ollama provider shall populate the model registry at startup by issuing
`GET /api/tags` against the API root derived from the configured base URL
and then enriching each
model entry via `POST /api/show` to extract capabilities (thinking, vision,
tools), context length, and model family. Each entry's `name` field becomes
the model identifier in the registry. When no API key is configured and the
base URL is not a localhost address, registry population shall be skipped.
localhost address, registry population shall be skipped.

**REQ-CORE-154** (I)
**REQ-CORE-154** (I)
Ollama requests shall be sent to `POST /v1/responses` (the OpenAI-compatible
Responses endpoint, added in Ollama v0.13.3) using the non-stateful OpenAI
Responses wire format. The JSON request body shall include `model`, `input`,
`instructions`, `tools`, `stream` (set to `true`), `max_output_tokens`, and —
for thinking-capable models when a non-zero thinking level is requested — a
`reasoning` object with an `effort` field mapping to `"minimal"`, `"low"`,
`"medium"`, `"high"`, or `"xhigh"`. Fields outside Ollama's documented
request subset (`store`, `include`, `prompt_cache_breakpoint`,
`previous_response_id`, `conversation`, `truncation`) shall not be sent. The
streaming response shall be parsed as Responses SSE (Server-Sent Events).

**REQ-CORE-155** (I)
The Ollama wire format shall be designated `"openai-responses"` in the
model registry `Wire_Format` field. Tool definitions sent to Ollama models
shall use the Responses flat function shape
`{type: "function", name: ..., parameters: ...}`.

**REQ-CORE-156** (D)
Token usage for Ollama responses shall be extracted from the terminal
Responses `usage` object, using the `input_tokens` and `output_tokens`
fields. Cache token counts are not reported by the Ollama compat API and
shall be recorded as zero.
Cache token counts are not reported by the Ollama API and shall be recorded as zero.

#### 3.1.16 Man Page

**REQ-CORE-160** (I)
A man page for the `coyote` executable shall be provided in standard
troff/nroff man(7) format, installed as `coyote.1` in the appropriate
man directory.  The man page shall document all command-line arguments,
environment variables used by coyote (`COYOTE_SESSION_ID`,
`COYOTE_PARENT_SESSION`, `COYOTE_OPENROUTER_SESSION_ID`, `COYOTE_NO_SESSION`,
`COYOTE_FRONTEND`, and `COYOTE_RECURSION_DEPTH`), frontend selection,
configuration files, Markdown response rendering, session compatibility, and
basic usage
examples.  It shall include the standard man-page sections: NAME,
SYNOPSIS, DESCRIPTION, OPTIONS, ENVIRONMENT, FILES, EXAMPLES, and
SEE ALSO.


---

#### 3.1.17 Enhanced System Prompt

**REQ-CORE-170** (D)
The system prompt shall include a personality definition section that
specifies the agent's communication style: terse, direct, pragmatic; no
cheerleading, motivational language, or artificial reassurance; no
conversational interjections as response openers ("Done —", "Got it",
"Great question").

**REQ-CORE-171** (D)
The system prompt shall include conditional tool-use instructions keyed to
the capabilities currently available in the session. When editing tools are
available, the prompt shall instruct the agent to use them rather than
printing code blocks. When terminal tools are available, the prompt shall
instruct the agent to run commands rather than printing them. When no
editing tools are available, the prompt shall instruct the agent to print
code blocks as suggestions.

**REQ-CORE-172** (D)
Each turn's prompt shall carry a reminder instruction section appended
to the user message. The reminder shall reinforce: persist until the task
is completely resolved before ending the turn; report progress after
3 to 5 tool calls with varied, concise 1-to-2-sentence updates; avoid
repeating verbatim plans across turns; preface each tool batch with a
one-sentence preamble stating why, what, and expected outcome.

**REQ-CORE-173** (D)
The system prompt shall instruct the agent to use `$...$` or `\(...\)` for
inline mathematics and `$$...$$` or `\[...\]` for standalone display
mathematics intended for the GUI. It shall describe the native engine's
supported common-math subset and instruct the agent to keep unsupported
expressions readable as visible source rather than inventing unsupported
markup or implying full TeX compatibility. Code spans and code blocks are not
math input. Inline math may also use Unicode math symbols directly in ordinary
text.

**REQ-CORE-174** (I/T)
The static system-prompt prose shall be shipped as one contiguous resource at
`share/coyote/system-prompt.md`. At runtime it shall be located below the
installation base derived from the active executable's `bin/` directory.
Capability-dependent sections and runtime values shall be rendered without
leaving template markers in the prompt. A missing or empty resource shall
raise a visible prompt-resource error rather than silently producing an
incomplete system prompt. The existing test executable layout may resolve the
resource from the parent checkout share tree.

The static response-format guidance shall describe clickable Markdown links
and the local PNG/JPEG inline-image capability of REQ-CORE-111, including syntax
examples, session-source-relative resolution, retained alt text, local-file
restrictions, and remote/unsupported-format fallback. This guidance shall
remain present when tool-specific sections are omitted. It shall not promise
source-line navigation for ordinary desktop-opened links.

#### 3.1.18 Structured Memory System

**REQ-CORE-180** (D)
The agent shall discover and load MEMORY.md index files from
~/.coyote/memory/MEMORY.md and {CWD}/.coyote/MEMORY.md, respecting
a content cap of 200 lines or 25,000 bytes per file with a truncation
warning when exceeded. Memory loading shall be disabled by default
and enabled only when the environment variable COYOTE_ENABLE_MEMORY
is set to "1". When enabled, the loaded content shall be included in
the system prompt as persistent project context.

**REQ-CORE-181** (D)
The system prompt shall describe a four-type memory taxonomy
(user, feedback, project, reference) with explicit when_to_save and
how_to_use guidance for each type. Memories shall be stored as
individual Markdown files in ~/.coyote/memory/.

**REQ-CORE-182** (I)
The feedback memory type shall require a "Why:" line capturing the reason
behind the user's correction or confirmation, enabling future agent
instances to judge edge cases rather than blindly following the rule.
The project memory type shall require absolute dates (converting relative
references like "Thursday") so they remain interpretable over time.

**REQ-CORE-183** (D)
The system prompt shall instruct the agent to search existing memories
before writing new ones, to avoid duplicates. Memory files shall be
indexed via a MEMORY.md file that lists topic files and their purposes;
the agent shall write new topic files and update the index when saving
memories.


#### 3.1.19 Coordinator Subagent Orchestration

**REQ-CORE-190** (D)
When tool execution is enabled and the process recursion depth is below
the configured `maxRecursionDepth`, the system prompt shall render exactly
one coordinator orchestration block. Otherwise it shall omit all built-in
subagent launch guidance. For substantial work with an independent workstream,
the block shall make early default delegation of one or two bounded
independent tasks the expected behaviour, rather than inline-only work or
late delegation. Worker assignments shall be concrete and scoped:
read-only by default, with non-overlapping write ownership when writes are
required, and exact file paths and line numbers rather than vague "based
on your findings" directives. The block shall require synthesis and
verification of all worker results before follow-up prompts, and shall
never delegate understanding — the coordinator shall read all worker
results and synthesize them itself. Independent shell calls shall follow
the exact parallel batch rule: independent calls in one batch run in
parallel only when they share the same positive `run_group`, and any
ungrouped (or zero) call makes the whole batch sequential in the original
call order. The prompt shall instruct the coordinator to leave worker model
selection to Coyote's configured subagent model resolution and not select,
override, or substitute a worker model.

**REQ-CORE-191** (D)
A subagent reaching result reporting shall write two stdout JSON lines:
a session header with `type: "session"`, `session_id` and the exact absolute
`session_path`, then a result with exactly one of `output` or `error`.
Unavailable identity or path fields shall be null. Report a path only for
an existing retained session; keep diagnostics on stderr. An empty response
shall be reported as an error. The coordinator prompt shall not promise usage
metadata or interpret a missing outcome as success.

**REQ-CORE-192** (I)
The coordinator prompt shall prohibit the coordinator from fabricating
or predicting subagent results before they arrive. When the user asks
about an in-flight subagent, the coordinator shall report status only,
without guessing at findings.


---

#### 3.1.20 Drawing Canvas and Image Attachments (PCR-130)

Initial scope is the local agent in the GTK frontend. Plain and headless
frontends and virtual-agent image steering are outside this increment.
These requirements do not change assistant Markdown image presentation
(REQ-CORE-111) or shell image tool results (REQ-CORE-051 and REQ-CORE-053).

**REQ-CORE-260** (D/I) — Canvas window and desktop conventions

The conversation window shall offer **View → Canvas**, opening one resizable,
modeless `coyote : Canvas` co-primary for the current conversation. Its menus
shall follow IRIX order: File, Selected, Edit, View, Help. Core actions shall
be discoverable in menus with mnemonics and keyboard access, without requiring
drag-and-drop or pen buttons. The Canvas shall follow the IRIX focus,
selection, help, dialog and accelerator conventions in §2, including `Ctrl+N`
for New, `Ctrl+S` for Save, `Ctrl+W` for Close, `Ctrl+Z` for Undo and
`Shift+Ctrl+Z` for Redo. Closing the Canvas shall not exit Coyote or discard
its drawings. Agent additions shall update the status area without taking
focus, switching the active drawing, or posting a modal confirmation.

**REQ-CORE-261** (D/T) — Drawing, tablet input, and editing tools

The user shall be able to create a blank drawing or import one or more local
PNG, JPEG or self-contained SVG files through a modeless File Selection
dialog. REQ-CORE-270 specifies clipboard import, and REQ-CORE-271 specifies
user-applied crop. A working copy shall retain its background separately
from editable ink. Undo and Redo shall operate by completed gesture or edit.
Undo and Redo shall also be reachable from a recognized tablet pad control.
On a matching Wacom Intuos Small pad, pressing the ExpressKey reported as
button 3 (second from the right under the standard driver mapping) shall
perform one Undo of the active working copy, with the same editability and
gesture restrictions as the Edit menu command. The control shall be
recognized only from a matching Wacom tablet pad, never from an ordinary
mouse or another tablet. It shall not select a tool, change zoom or pan,
take focus, or affect a pending crop, and it shall not modify the document
when pressed while a pointer or finger gesture is in progress.

The Canvas shall provide separate session-local **Pencil size** and **Eraser
size** settings, each an integer number of source pixels from 1 through 64,
with defaults of 3 and 16 respectively at the start of each session. The
setting for the active tool shall be captured when a mouse, pen, or eligible
finger gesture begins and remain fixed through that gesture. Widths and brush
diameters shall be measured in source-image pixels, independent of zoom.

Pencil shall deposit marks at the captured size. Pen pressure, when usable,
shall affect only the alpha of deposited Pencil marks, not their width.
Mouse, eligible finger, and pen input without usable pressure shall deposit
opaque Pencil marks. A recognized tablet eraser tip shall override the
selected tool for that gesture and use the captured Eraser size without
changing the selected tool; selected Crop takes precedence. Erasing shall
remove ink only, never background, and shall be independent of pressure.

Pencil marks shall be placed using distance-based spacing, independent of
input report frequency. Retracing a path within one gesture deposits ink
again, so repeated Pencil coverage can darken according to its alpha. Each
completed gesture that deposits or erases ink is one ordered, undoable edit.

A round brush cursor guide shall mark the pointer while it is over the
drawing and the contact point during a mouse or pen ink gesture, for both
Pencil and Eraser. The guide shall match the effective tool's captured
brush size, remain independent of zoom and pressure, and never alter
canonical pixels. A recognized tablet eraser tip shall hover with the
Eraser size. Finger gestures, pan, zoom, crop, Click for Help, and hidden
markup shall show no brush guide. Eraser interaction shall show ink removal immediately while
the pointer or eligible finger is dragged, including when a recognized tablet
eraser overrides the selected tool. Its transient preview shall use the
captured Eraser size and same round brush and cursor guide as committed
erasing. It shall remove ink only; background, saved revisions, staged
attachments, and authoritative PNG remain unchanged until release. Release
shall commit exactly one ordered edit from the gesture's canonical stroke
segments. Escape, loss of capture, option disable, window close, or session
change shall discard preview and restore original ink without an edit,
working-revision switch, or revision-state change. If preview is unavailable,
show the canonical surface and brush guide, not a partial preview. Use one
stroke rasterizer for preview, committed rendering, and replay. The Eraser
preview uses a cached ARGB32 ink layer, a separate transient surface, and
dirty-rectangle recomposition.
Physical-device and performance qualification remain pending.

PNG and JPEG imports shall retain source pixel dimensions. Direct local file
imports shall not be rejected solely for their encoded byte length; inputs
that cannot be edited at native size shall be rejected, not resized. Imported
files shall not be overwritten. Pan and zoom shall not alter the drawing. **View → Show
Markup** shall hide or show ink without changing the drawing or attachments.

**Options → Edit with Finger** shall enable touchscreen editing only when
checked, default off for each session, and apply only to that session. For
one eligible contact at a time, the selected Pencil or Eraser shall use the
corresponding captured session size. Width/diameter shall be independent of
zoom and contact size; pressure shall not affect finger input. The operation
shall be fixed at contact begin; additional contacts shall neither mark nor
take over. Lifting the tracked contact shall commit exactly one undoable edit.
Cancellation, loss of capture, option disable, window close, or session
change shall discard the unfinished operation without switching or mutating
drafts. Eligibility requires the option on, one contact beginning in the
drawing area, a writable displayed drawing, Show Markup on, and Pencil or
Eraser selected. Read-only drawings, hidden markup, and Crop or Zoom modes
shall not accept finger edits. Disable GTK kinetic scrolling while finger
editing is available; ordinary touch panning/scrolling remains available
otherwise. Mouse/pen behavior shall be unchanged. Use the existing GTK touch
sequence path, without raw-device access, new permissions, or input-model
changes.

The Canvas shall provide mutually exclusive **Pencil**, **Eraser**, **Crop**,
**Zoom In**, and **Zoom Out** icon buttons below the menu bar. The active
button shall be visibly marked, and each icon shall have a tooltip and
accessible name. Pencil is the default. The **Edit** radio choices shall
reflect the current or suspended editing tool. The three editing choices
shall remain available for a displayed writable revision or working copy
when **Show Markup** is on, including to leave a pending crop; they shall be
disabled when no drawing is displayed, it is not writable, or **Show Markup**
is off. Only **Apply Crop** shall commit a pending crop; switching to an ink
tool shall discard it. Apply Crop, Cancel, and Escape from Crop shall return to
the previous ink tool. A pen eraser override applies to an ink gesture only.

The zoom tools shall zoom one step around a mouse click or pen tap on the
displayed drawing, including in a read-only revision, without changing
drawing content or pending crop bounds. Pressing Escape in a zoom tool shall
return to the previous editing tool. The zoom controls shall be unavailable
without a displayed drawing or during an active ink stroke or crop drag.
Tool choices add no new shortcuts; Tab and arrow keys shall use native
toolbar navigation, and Edit and View mnemonics shall remain available.

**REQ-CORE-262** (D/T) — Drawing tree and revisions

The labeled Drawings tree shall group each drawing under its own root with an
Original revision. Saving changed content shall create an immutable child
revision under the working copy's exact base revision, with a stable
identifier. Saving unchanged content shall not create a node. Selecting one
revision or using **Show in Canvas** shall display that exact saved revision
without replacing the working copy or staging an attachment. There shall be
no separate **Selected → Edit Revision** action. When a displayed revision is
writable and **Show Markup** is on, Pencil, Eraser, and Crop shall be enabled.
A completed pointer or finger stroke, or **Apply Crop**, shall begin a working
copy based on the displayed revision. Beginning an unfinished gesture,
canceling a gesture or pending crop, browsing revisions, and zooming shall not
change or switch drafts. Before an edit switches from a different dirty
working copy, checkpoint that copy as a child revision of its own base.
If checkpointing fails, the requested edit shall not proceed. Editing an older
revision and saving shall create a branch without modifying that revision's
descendants. Undo and Redo shall act on the active working copy, not on saved
nodes or other drawings. The tree and Canvas shall distinguish selection, the
displayed revision or draft, and read-only or sent state with text, not color
alone. Any operation that would discard edits shall identify the affected
drawing and allow cancellation.

**REQ-CORE-263** (D/T) — Multi-image staging

The tree shall support keyboard-accessible discontiguous selection.
**Selected → Attach** shall stage the selected revisions, including multiple
revisions of one drawing, in visible tree order within each batch. Attaching
a changed working copy shall first checkpoint it so the staged image refers to
an exact revision. The composer shall list numbered attachment names and
revision identifiers and allow keyboard-accessible reordering and removal
without altering the tree. The composer shall indicate that attached images go
to the selected provider on Send and are retained when session persistence is
enabled. Staged images shall remain frozen despite later edits or selection
changes. Selecting, importing, pasting, cropping or viewing a drawing shall
not stage or send it. Attaching shall require the normal Canvas view, not the
markup-hidden or comparison view or an unapplied crop. There shall be no separate outgoing preview:
the Canvas shall display the same composite used for attachment, subject only
to display transforms such as zoom and pan.

**REQ-CORE-264** (T/D) — Exact image submission

Send shall submit the prompt text and ordered images, or the image set alone,
as one user message. Each submitted image shall match the drawing's complete
normal Canvas composite at native pixel dimensions and decoded pixel values.
Coyote shall encode the composite losslessly. Attach and Send shall not
resize, crop, add lossy recompression, substitute thumbnails or combine
separate images. An explicit crop applied before attachment (REQ-CORE-271)
changes the drawing itself; the resulting full composite shall be submitted
at its resulting native dimensions without further cropping or resampling.
For SVG, display and submission shall use the same raster rendering at the
drawing's defined pixel dimensions. This guarantee applies to the payload
Coyote submits, not provider preprocessing. The composer, model input and
replay shall preserve the same image numbering and order.

**REQ-CORE-265** (T/D) — Capability, limits and queue behavior

Coyote shall check the selected model and adapter for user-image support and
enforce known per-image and total submission limits, including image count.
The OpenAI Responses, OpenAI Chat Completions and Anthropic Messages adapters
shall preserve ordered user images on supported models. For an unsupported
target, exceeded limit, full queue or other submission rejection, Coyote shall
identify the reason, retain the complete draft and not send a partial or
text-only turn. An accepted busy submission shall steer the active local run
as one intact user message at the next model boundary; if no run can accept
it, it shall queue as one intact turn. It shall not modify an already
streaming request. The configured prompt filter (REQ-CORE-022) shall affect
only the text, not the images or their order.

**REQ-CORE-266** (T/D) — Recovery, replay and traceability

For persisted sessions, reopening shall restore the drawing tree, revision
identifiers, parentage and recoverable working drafts without requiring the
original files. Recovery autosaves shall not create visible revision nodes.
Coyote shall retain the exact submitted images and their order and revision
references with each recorded turn. Replay shall display the images and offer
**Show in Canvas**, selecting the exact revision rather than its latest
descendant. Sending or replaying shall not duplicate revision nodes.
Compaction shall not alter persisted images or their replay. It shall preserve
images in the retained tail and indicate older omitted images as attachments
in the summarization input. Older v1 and v3 sessions without attachments shall
remain readable (REQ-CORE-241). With `--no-session`, Canvas history, drafts
and attachments shall not be persisted as session data.

**REQ-CORE-267** (T/I) — Scoped and bounded imports

The agent shall use the existing `shell` tool to run `coyote canvas add`
(REQ-CORE-028); Canvas shall not introduce another model-facing tool. The
command shall access only its authorized live Canvas session. File reads shall
have no authority beyond that of the calling shell. Concurrent windows and
session switches shall not deliver data to a different session. SVG imports
shall not execute scripts or resolve external file or network references.
Invalid, unsupported or over-limit inputs shall be rejected without changing
the collection. Decoding and rendering shall not block normal Canvas interaction.

**REQ-CORE-270** (D/T) — New drawing from a clipboard image (PCR-131)

In the Canvas drawing context, **Edit → Paste** (`Ctrl+V`) shall request an
image from the desktop clipboard only in response to the user's action. It
shall use `CLIPBOARD`, not `PRIMARY`, without changing either selection or
ordinary text paste in editable fields and the conversation composer. It
shall accept PNG and JPEG image data, preferring PNG when both are offered;
clipboard text, URLs and file references shall not be followed as images.
A successful paste shall create a separate drawing labeled **Clipboard Image**
with its own Original revision, preserving the decoded pixels and source
pixel dimensions, including alpha when present. It shall not replace an
existing drawing or stage or send an attachment. The pasted drawing shall
follow the same session persistence and recovery rules as other drawings
(REQ-CORE-266), and shall not depend on the clipboard after creation.

Clipboard retrieval and decoding shall not block normal Canvas interaction.
Coyote shall enforce encoded-size and decoded-dimension limits before full
image decoding and shall reject over-limit images rather than resize them.
If the clipboard is empty, unsupported, invalid, over limit or unavailable,
Coyote shall explain the failure and leave the drawings and staged images
unchanged. An outstanding request shall not create a drawing after its Canvas
closes or its session changes, even if that same session is reopened.

**REQ-CORE-271** (D/T) — Interactive, undoable Canvas crop (PCR-131)

**Edit → Crop…** shall enter an in-place rectangular crop mode for an editable
working copy. The user shall be able to draw, move and resize the selection
with the Wacom Intuos pen tip or mouse; pen pressure shall not affect crop
geometry. Keyboard-accessible position and size fields shall support exact
adjustment and keyboard-only application or cancellation. While the crop is
pending, the Canvas shall show its boundary and resulting pixel dimensions
and dim the excluded area. No drawing changes shall occur until **Apply Crop**.
**Cancel** and `Esc` shall leave the drawing unchanged; closing the Canvas or
switching drawings or sessions shall not implicitly apply the crop.

The rectangle shall select a nonempty, in-bounds region on integer pixel
boundaries in drawing coordinates, independent of zoom, pan and display
scaling. Applying the crop shall clip the background and editable ink to that
region without resampling, retaining the composite pixel values within it.
Each applied crop shall be one Undo/Redo edit. Saving or attaching the changed
working copy shall create a child revision under its base (REQ-CORE-262 and
REQ-CORE-263), leaving the original, prior revisions and frozen attachments
unchanged. Neither crop mode nor applying a crop shall attach or send an image.

**Follow-on scope:** REQ-CORE-268 and REQ-CORE-269 are not initial-release
qualification gates.

**REQ-CORE-268** (D/T) — Revision comparison

**Selected → Compare** shall display exactly two selected revisions side by
side with synchronized pan and zoom. Comparing shall not modify a revision,
working copy or staged attachment.

**REQ-CORE-269** (T/D) — Explicit agent-proposed branches

A later `canvas add` extension shall accept an explicit base revision ID and
add an agent-labeled child to that revision in the authorized session. An
invalid or foreign ID shall be rejected without changes. Filename matching
shall not infer ancestry, and the addition shall not replace a user draft or
stage an attachment.

**REQ-CORE-272** (D) — Provider credential state in the GUI (PCR-155)

The GUI shall provide an `Options → Providers...` menu item opening one
reusable modeless `coyote : Providers` support window, transient for the main
window and closable with Ctrl+W. The window shall list every implemented
provider — OpenAI Codex (ChatGPT Plus/Pro), GitHub Copilot, OpenAI (Responses
API), Anthropic Messages, OpenRouter, OpenCode Go, and Ollama Cloud — with its
credential state read live from `~/.coyote/auth.json` and key resolution per
REQ-CORE-073. Subscription rows shall report Login state and the ChatGPT
account identifier; API-key rows shall report a masked key preview that never
echoes stored key material of fewer than nine characters.

**REQ-CORE-273** (D/T) — API key entry and removal (PCR-155)

For API-key providers the window shall offer an `Enter Key...` action opening
a modal dialog with a non-visible key entry field. Storing shall persist the
key as the provider's `apiKey` field in `~/.coyote/auth.json` through the
shared credential store: mode-0600 unique staging file, atomic rename,
refusal to overwrite malformed existing JSON, and preservation of unrelated
provider entries and of the provider's other credential fields. `Logout`
shall remove only the stored `apiKey` field and shall not touch keys resolved
from `models.json` or the environment. Storing or removing a key shall
request a model-catalogue refresh. Secrets shall not be written to
`settings.json` or `models.json`, and stored keys shall take precedence over
manual `models.json` and environment configuration per REQ-CORE-073.

---

### 3.2 External Interface Requirements

#### 3.2.1 LLM Provider APIs

**REQ-CORE-200** (I)
The coyote HTTP client shall communicate with LLM provider APIs using
server-sent event (SSE) streaming over HTTPS, implemented via libcurl.

**REQ-CORE-201** (I)
The OpenAI Chat Completions wire format (`POST /chat/completions`,
`Wire_Format` value `"openai-completions"`) shall be used for:
GitHub Copilot (for OpenAI-compatible models) and OpenCode Go (for
OpenAI-compatible models). Completions remains a
supported compatibility wire; it shall not be removed while any
configured provider still requires it.

**REQ-CORE-202** (I)
The Anthropic Messages wire format shall be used for: direct Anthropic
API access, GitHub Copilot (for Claude models), and OpenCode Go
(for Claude models).

**REQ-CORE-203** (D)
When an image tool result is being sent to a provider using the OpenAI
Chat Completions wire format, the image content shall be split: a
plain-text stub in the tool message and a follow-up user message carrying
the `image_url`, because Chat Completions does not support vision content
inside `role=tool` messages. This requirement does not apply to the
OpenAI Responses wire format (see REQ-CORE-208).

**REQ-CORE-204** (I)
Ollama Cloud and locally-configured Ollama models shall use the
non-stateful OpenAI Responses wire format (`"openai-responses"`). The
endpoint is `POST /v1/responses` and the response stream is standard
server-sent events (SSE). The request shall carry only Ollama's documented
subset of the Responses schema (see REQ-CORE-154); stateful Responses
(`previous_response_id`, `conversation`) shall not be used.

**REQ-CORE-205** (I)
The OpenAI Responses wire format shall be implemented as a sibling
provider package distinct from Chat Completions. Requests shall be sent
to `POST {base}/responses` using bearer authentication. The Chat
Completions adapter shall remain in service for providers that still
speak `/chat/completions`.

**REQ-CORE-206** (I)
The OpenAI Responses request shall encode conversation history as the
`input` array (not Completions `messages`), place the system prompt in
`instructions`, encode tools as flat `{type, name, description,
parameters}` objects, and limit output with `max_output_tokens`.
`Wire_Format` value `"openai-responses"` shall select this tool schema
in `Build_Tools_Json`.

**REQ-CORE-207** (I)
The OpenAI Responses streaming parser shall dispatch on SSE event `type`
values (`response.output_text.delta`, `response.reasoning_text.delta`,
`response.function_call_arguments.delta`, `response.completed`,
`response.failed`, `response.incomplete`, `error`, and the matching
`.done` / `output_item.added` events). There is no `[DONE]` sentinel.
Usage shall be taken from `response.completed` (`input_tokens`,
`output_tokens`, `input_tokens_details.cached_tokens`,
`input_tokens_details.cache_write_tokens`,
`output_tokens_details.reasoning_tokens`).

**REQ-CORE-208** (D)
When an image tool result is being sent on the OpenAI Responses wire,
the image shall be placed inside `function_call_output.output` as an
`input_image` part. The Completions stub-plus-follow-up-user-message
split shall not be used on this wire.

**REQ-CORE-215** (D)
The agent shall dispatch provider name `"openai"` to the OpenAI
Responses adapter. API-key resolution shall follow REQ-CORE-073 with
the standard environment variable `OPENAI_API_KEY`. The default base
URL shall be `https://api.openai.com/v1`.

**REQ-CORE-216** (I)
OpenRouter shall use the OpenAI Responses wire format at
`https://openrouter.ai/api/v1/responses` (overridable via
`COYOTE_OPENROUTER_BASE_URL`). OpenRouter requests shall remain
stateless: `store` shall not be true and `previous_response_id` shall
not be sent. Existing OpenRouter headers (`HTTP-Referer`, `X-Title`)
and API-key resolution shall be preserved.

**REQ-CORE-217** (D)
Reasoning output items produced on the Responses wire (`type:
reasoning`, including `id` and any `encrypted_content`) shall be
persisted on the corresponding assistant message with their origin provider and
model. They shall be replayed on subsequent turns only when that origin matches
the active provider and model. Incompatible or unknown-origin reasoning items
shall remain persisted but shall be omitted from provider input. Thinking effort
shall be sent as `reasoning.effort` using the Responses enum (`none`, `minimal`,
`low`, `medium`, `high`, `xhigh`); coyote `X_High` maps to `xhigh`.

**REQ-CORE-218** (I/T)
For each non-empty coyote session UUID, OpenRouter shall include that UUID as
the optional `session_id` string in every `/responses` request. This field is
used only to group OpenRouter Broadcast traces; it shall not enable server-side
conversation state. Empty session identifiers shall omit the field, and the
identifier shall be limited to OpenRouter's documented maximum of 256
characters.

**REQ-CORE-219** (I/T)
A subagent and all recursively spawned subagents shall reuse the parent's
OpenRouter Broadcast session identifier in every OpenRouter `/responses`
request. This observability identifier shall be propagated separately from
`COYOTE_SESSION_ID` and `COYOTE_PARENT_SESSION`, which retain their durable
coyote session-lineage semantics. A root or ordinary session shall use its own
coyote session UUID as its Broadcast identifier when no inherited identifier
exists.

---

#### 3.2.2 Retired Acme 9P VFS Requirements (historical)

**REQ-CORE-210** (I)
The Acme frontend shall access the acme window VFS by mounting the `acme`
namespace using the plan9port 9P client library.

**REQ-CORE-211** (I)
Each concurrent task in the Acme frontend path that accesses the 9P VFS
shall use its own `Nine_P.Client.Fs` connection; connections shall not be
shared between tasks.

**REQ-CORE-212** (D)
Plumb port access (`/coyote-model`, `/coyote-thinking`, `/coyote-fork`) shall
use the `plumb` namespace, mounted separately from the acme namespace.

---

#### 3.2.3 GTK3

**REQ-CORE-220** (I)
The GUI frontend shall use GTK3 (version 3.x) for window management,
widget layout, and event handling.

**REQ-CORE-221** (I)
All GTK operations shall execute on the GTK main loop task (the main Ada
task). Agent events shall be transferred to the GTK main loop via a
thread-safe protected queue.

---

#### 3.2.4 Configuration Files

**REQ-CORE-230** (T)
The agent shall read `~/.coyote/settings.json` at startup to obtain the
default provider, model, thinking level, optional subagent provider/model,
compaction settings, `promptFilter`, `completionNotifications`, the
optional nonnegative `maxRecursionDepth` setting, `shellTerminationGraceSeconds`,
and the optional `skillPaths` array, and the optional `priceDisplay` string.
The compaction settings shall include the boolean `autoCompaction` and the
integer `compactionThresholdPercent`. An absent or malformed
`autoCompaction` shall default to enabled. An absent, malformed, or
out-of-range `compactionThresholdPercent` shall default to 80; valid values
shall be limited to 1 through 100.
An absent or invalid `maxRecursionDepth` shall default to 1. An absent,
negative, non-integer, or over-limit
`shellTerminationGraceSeconds` shall default to 2 and values above 30 shall
be clamped. An absent or malformed `skillPaths` value shall be treated as empty.
The optional `priceDisplay` value shall be `"si"` or `"db"`; absent,
malformed, or other values shall select SI-prefixed prices.

**REQ-CORE-231** (T)
The agent shall read `~/.coyote/models.json` at startup to obtain per-provider
model overrides and API key configuration.

**REQ-CORE-232** (T)
GitHub Copilot OAuth tokens shall be read from and written to
`~/.coyote/auth.json`. Token refresh shall update this file atomically.

**REQ-CORE-233** (I)
When a configuration file is absent or malformed, the agent shall proceed
with defaults and shall not abort startup.

**REQ-CORE-234** (T)
The settings file shall support the optional `defaultSandboxProfile` string
field. An absent or empty field shall mean that no default sandbox profile is
selected. The session header shall remain authoritative when a session is
resumed or switched, including clearing the active profile when the header has
no sandbox profile.

**REQ-CORE-235** (T/I)
The sandbox profile store shall use validated profile-name stems and JSON
profile files under `~/.coyote/sandbox/`. The five rule arrays are optional and
shall default to empty when omitted. Typed profile load, save, create, edit,
copy, and compatibility-preserving rename operations shall reject unsafe names
and invalid profile data with `Sandbox_Error`; runtime construction for a
non-empty invalid, missing, or malformed profile shall fail closed. A
compatibility rename shall create the new profile and retain the old definition
for historical session headers; it shall update `defaultSandboxProfile` when
that setting names the old profile, and shall not rewrite historical session
headers.

**REQ-CORE-235a** (T/I)
A sandbox profile may explicitly grant host character-device access through
`allowDevices`. Each entry shall be a literal absolute `/dev/...` path; it
shall refer to a character device without symbolic links at launch. Missing
or invalid entries and filesystem rules targeting `/`, `/dev`, or paths under
`/dev` shall prevent command execution when grants are present. Grants shall
add only the listed nodes to the private `/dev`, subject to existing host
permissions. Omitted and empty lists shall grant no additional access.

---

#### 3.2.5 Session JSONL Files

**REQ-CORE-240** (T)
Session files shall be written in the v3 JSONL envelope format as specified
in the coyote-session-format skill documentation.

**REQ-CORE-241** (T)
The agent shall be able to read and replay session files in both v1 and v3
formats, for backward compatibility.

---

### 3.3 Internal Interface Requirements

**REQ-CORE-300** (I)
The `Frontend'Class` abstract interface shall define the contract between the
agent dispatch layer and all frontend implementations. All frontend-specific
operations (text append, tool frame management, notice display, status update,
prompt reading, shutdown) shall be routed through this interface.

**REQ-CORE-301** (I)
The `LLM.Events.Agent_Event'Class` hierarchy shall define the contract between
the agent loop (`LLM.Agent`) and the dispatch layer (`Coyote_App.Dispatch`).
No frontend-specific code shall appear in `LLM.Agent`.

**REQ-CORE-302** (I)
The model-dependent preview threshold shall be centralized. The session log
shall index published tool artifacts by tool-call ID and relative name; the
current session path shall be available to the agent for on-demand recovery
where policy permits. Compaction shall not discard the persisted references.
Session deletion shall remove its artifacts, and a fork shall retain its own
copies of artifacts referenced by the inherited history.

---

### 3.4 Internal Data Requirements

**REQ-CORE-400** (I)
The conversation history shall be maintained in memory as an ordered sequence
of `LLM.Types.Message` records throughout a session.

**REQ-CORE-401** (I)
Each message record shall carry role, content blocks (text, thinking, tool
call, tool result, image), and token usage metadata.

**REQ-CORE-402** (I)
The compaction cut point shall be computed using the token estimation
functions in `LLM.Compaction` based on the `Keep_Recent_Tokens` setting.

---

### 3.5 Environment Requirements

**REQ-CORE-500** (I)
The executable shall be built with GNAT (GCC Ada 2022) using Alire and
GPRbuild. No other Ada compiler is required to be supported.

**REQ-CORE-501** (I)
The current GUI and Plain frontends shall not require plan9port, Acme,
plumber, or any other desktop integration service for ordinary operation.
The documented shared-library dependencies still apply.

**REQ-CORE-502** (I)
The GUI frontend shall require GTK3 runtime libraries to be present on the
target system.

**REQ-CORE-503** (I)
All frontends require libcurl (HTTPS) at runtime.

**REQ-CORE-503a** (I)
The Coyote application and test builds shall require SDL2 development files
at version 2.24 or later. The linked Coyote executable shall require the
compatible SDL2 shared library at runtime. Ordinary startup and prompt entry
shall not initialize SDL audio or require an audio server or microphone.

**REQ-CORE-503b** (A)
The Linux GTK frontend shall provide opt-in dictation through an explicitly
selected OpenRouter speech model. Audio shall be captured only while recording
and be sent only after an explicit stop-and-transcribe action. By default,
transcription shall use publicly listed strict zero-data-retention routes
without automatic fallback to a weaker route. An explicit per-user opt-out
shall permit standard OpenRouter provider routing with a visible warning that
providers may retain or train on audio and that account or guardrail policy
still applies. Transcription results shall be inserted at the prompt cursor
without sending; cancellation, target changes and shutdown shall discard
uncommitted results.

**REQ-CORE-504** (I)
The GUI frontend requires libcmark-gfm at runtime for Markdown rendering.
Native math layout uses the bundled resources under `share/coyote/math/fonts/`;
Lasem and system-installed Computer Modern math fonts are not runtime
requirements.

**REQ-CORE-504a** (I)
The GUI frontend requires the Yelp Help viewer at runtime. The installed
application shall provide Mallard documentation under `share/help/C/coyote/`
and shall open the root and topic documents through `help:coyote` and
`help:coyote/<topic>` URIs.

**REQ-CORE-505** (I)
The executable shall run on Linux. macOS support via plan9port is possible
but is not a stated requirement.

---

### 3.6 Resource Requirements

**REQ-CORE-600** (A)
Memory usage shall be bounded by the conversation history and the GTK widget
tree. There shall be no unbounded accumulation of history in memory without
compaction.

**REQ-CORE-601** (A)
The agent shall not block the GTK main loop. All LLM API calls and tool
executions shall occur on a separate Ada task.

---

### 3.7 Software Quality Factors

**REQ-CORE-700** (D)
**Streaming latency:** The first streamed token from the LLM shall appear in
the active frontend within 200 ms of arrival from the network, under normal
system load.

**REQ-CORE-701** (D)
**Session persistence reliability:** When the executable exits normally
(including after `--one-shot`), all conversation turns sent during the session
shall be present in the session JSONL file.

**REQ-CORE-702** (D)
**Error visibility:** No error condition encountered during an agent turn
shall be silently discarded. All errors shall produce a visible notice in the
frontend or a message on stderr.

**REQ-CORE-703** (I)
**Frontend isolation:** A panic or exception in one frontend implementation
shall not propagate to affect other components. Exceptions at task boundaries
shall be caught and converted to error notices.

**REQ-CORE-704** (I)
**Maintainability:** New LLM providers shall be addable without modifying
existing provider packages.

---

### 3.8 Design and Implementation Constraints

**REQ-CORE-800** (I)
The implementation language shall be Ada 2022.

**REQ-CORE-801** (I)
The build system shall be Alire with GPRbuild. The build profile for
development shall always be `development` (`alr build` with no flags).
Release builds use `alr build --release` and are only produced on explicit
user request.

**REQ-CORE-802** (I)
JSON processing shall use the GNATCOLL.JSON library.

**REQ-CORE-803** (I)
HTTP and SSE streaming shall use the native libcurl binding in
`LLM.HTTP.Curl_Binding`. No external HTTP subprocess shall be used.

**REQ-CORE-804** (I)
Unicode glyphs used in output shall be expressed via the `UC_*` constants
in `Coyote_App.Utils`. Raw Unicode string literals above Latin-1 shall not
appear in Ada source.

**REQ-CORE-805** (I)
New packages shall follow the existing `.ads`/`.adb` split convention. Public
APIs shall be fully commented in the `.ads` file.

---


### 3.9 Adaptation Requirements

Not applicable to this project. coyote has no installation-dependent or
site-dependent parameters requiring separate specification; all configuration
is user-managed via `~/.coyote/settings.json` and `~/.coyote/models.json`.

---

### 3.10 Safety Requirements

Not applicable to this project. coyote is a developer tool; no
safety-critical hazards have been identified.

---

### 3.11 Security and Privacy Requirements

The Project Plan defers a separate security and privacy activity (§5.19.3).
Canvas image data may be sensitive: REQ-CORE-263 and REQ-CORE-264 govern
explicit attachment and submission, REQ-CORE-266 governs local retention,
REQ-CORE-267 governs file-import authority and session isolation, and
REQ-CORE-270 governs user-initiated clipboard access and stale results.

---

### 3.12 Personnel and Training Requirements

Not applicable to this project. No training programme or operator
qualification requirements are identified.

## 4. Qualification Provisions

Traceability from requirements to test cases. Current test procedures and
status are maintained in `plan/test-plan.md`. The latest completed full-suite
checkpoint passed 1061/1061 before subsequent candidate changes; it is regression
evidence, not latest-source qualification. Current evidence boundaries and open
gates are recorded in `plan/native-math-parity-test-report.md` §8. PCR-116 verification covers
Ada loader and job tests,
native thin-shim checks, and GTK presentation regressions; focused and full
suite results are recorded in the Test Plan. DEM-060 desktop qualification
remains pending. PCR-101, PCR-103, and PCR-104 qualification matrices remain
historical and superseded. The table below retains historical `TC-*`
identifiers. PCR-130 and PCR-131 case IDs refer to planned, unexecuted qualification in
STP §4.6.

| Requirement ID | Description (abbreviated) | Verification | Test Case |
|---|---|---|---|
| REQ-CORE-001 | Plain frontend on --one-shot | D | TC-001 |
| REQ-CORE-002 | Retired Acme frontend selection (historical) | D | TC-002 |
| REQ-CORE-003 | GUI frontend on $DISPLAY/$WAYLAND_DISPLAY/COYOTE_FRONTEND=gui | D | TC-003 |
| REQ-CORE-004 | Plain frontend fallback after all checks fail | D | TC-004 |
| REQ-CORE-005 | GUI child frontend propagation and coordinator presentation-channel selection | I | TC-005 |
| REQ-CORE-006 | --frontend flag overrides detection | T | TC-006 |
| REQ-CORE-010 | --session UUID resumes session | T | TC-010 |
| REQ-CORE-011 | CWD restored on session resume | D | TC-011 |
| REQ-CORE-012 | Warning on missing CWD | D | TC-012 |
| REQ-CORE-013 | --model overrides default | T | TC-013 |
| REQ-CORE-070a | Subagent default model and fallback precedence | T | TC-070a |
| REQ-CORE-143 | Ephemeral GUI subagent model and thinking overrides, `COYOTE_SUBAGENT_MODEL` and `COYOTE_SUBAGENT_THINKING_LEVEL` propagation, and the always-present coordinator-global `Subagent model` and `Subagent thinking` status fields with independent `(Override)` marking | D/T/I | Prompt-queue and agent-precedence tests; DEM-033 |
| REQ-CORE-014 | --agent TEXT appended to prompt | T | TC-014 |
| REQ-CORE-015 | --no-tools disables tools | T | TC-015 |
| REQ-CORE-016 | --no-session suppresses file creation | T | TC-016 |
| REQ-CORE-017 | --prompt TEXT sends initial prompt | T | TC-017 |
| REQ-CORE-018 | --prompt - reads from stdin | T | TC-018 |
| REQ-CORE-019 | --one-shot exits and prints JSON | D | TC-019 |
| REQ-CORE-020 | --subagent one-shot lifecycle and steering while active | D | TC-020 |
| REQ-CORE-020a..020c | Virtual-agent tree, selected-agent routing, runtime records, and coordinator RPC | D/T/I | DEM-050..053; source inspection |
| REQ-CORE-025 | maxRecursionDepth limits inherited --subagent depth | T | TC-025 |
| REQ-CORE-021 | --name LABEL appended to window | D | TC-021 |
| REQ-CORE-022 | --prompt-filter applied to prompts | D | TC-022 |
| REQ-CORE-023 | Unknown arg → error + non-zero exit | D | TC-023 |
| REQ-CORE-024 | -h/--help prints usage and exits | D | TC-024 |
| REQ-CORE-026–028 | Additive CLI dispatch, legacy-compatible session listing and ordered Canvas imports | T/D | CAN-CLI-01, CAN-IMPORT-01 (planned) |
| REQ-CORE-030 | COYOTE_SESSION_ID exported | I | TC-030 |
| REQ-CORE-031 | Parent session lineage recorded | I | TC-031 |
| REQ-CORE-032 | COYOTE_NO_SESSION propagated | T | TC-032 |
| REQ-CORE-219 | OpenRouter Broadcast ID inherited recursively | T/I | Agent identity regression; code inspection |
| REQ-CORE-040 | Streaming assistant text | D | TC-040 |
| REQ-CORE-041 | Streaming thinking blocks | D | TC-041 |
| REQ-CORE-042 | Tool call events displayed | D | TC-042 |
| Historical REQ-CORE-047..049 | Superseded incremental markup and format-selection requirements | D/T/I | Dated historical DEM/PCR records |
| Historical REQ-CORE-047a..047h | Superseded CSM grammar, presentation, prompt, and persistence requirements | A/I/T | Dated PCR-101/PCR-103 qualification matrix |
| REQ-CORE-111 | Direct libcmark-gfm Markdown rendering, native GFM tables and common inline/display math, and session-contained local assistant images with visible alt text/fallback | D/T/I | `Coyote_Renderer.Markup`, `Coyote_Renderer.Tables`, `Coyote_Renderer.Math`, `Coyote_GUI.Conversation_Stack`, `Coyote_GUI.Rich_Text`, `Coyote_Image_Loader`, `Coyote_Image_Decoder`, `Coyote_Image_IO`, `Coyote_Image_Jobs`, `Coyote_GUI.Math_Element`, `Math_Syntax`, `Math_Layout`, `Math_Metrics`, `Math_Painter`, `Coyote_Math_Resources`; PCR-123 math qualification (1042/1042) is historical; current PCR-125 checkpoint and open gaps: `plan/native-math-parity-test-report.md`; DEM-060 pending |
| REQ-CORE-240–241 | Current session JSONL behavior, including ignoring legacy `format`/`formatVersion` fields during Markdown replay | T | `LLM.Session_Store`, `Coyote_App.History`, `llm_session_store_tests.adb`, `coyote_app_history_tests.adb` |

| REQ-CORE-043 | Model-select event displayed | D | TC-043 |
| REQ-CORE-044 | Session stats displayed | D | TC-044 |
| REQ-CORE-045 | Auto-retry events displayed | D | TC-045 |
| REQ-CORE-046 | Compaction events displayed | D | TC-046 |
| REQ-CORE-050 | shell tool executes commands | T | TC-050 |
| REQ-CORE-051 | shell tool media_type → image block | T | TC-051 |
| REQ-CORE-052 | Bounded tool preview and session-owned raw archives | T | TC-052 |
| REQ-CORE-053 | Image results bypass size cap | I | TC-053 |
| REQ-CORE-054 | --no-tools returns error to model | D | TC-054 |
| REQ-CORE-055 | Stop aborts tool execution | D | TC-055 |
| REQ-CORE-055a..055d | Targeted tool cancellation, result-channel message, GTK actions, and abortTool RPC | D/T | New targeted-abort agent, GUI, and RPC tests |
| REQ-CORE-056 | run_group controls parallel/sequential execution | T | TC-056 |
| REQ-CORE-057 | shell timeout TERM/grace/KILL escalation | T | `llm_tools_tests.adb` |
| REQ-CORE-060 | Auto compaction at threshold | D | TC-060 |
| REQ-CORE-061 | Manual compaction via command | D | TC-061 |
| REQ-CORE-062 | Compaction summarises and trims history | D | TC-062 |
| REQ-CORE-063 | Compaction failure leaves history intact | D | TC-063 |
| REQ-CORE-064 | --one-shot/--subagent disable auto-compact | I | TC-064 |
| REQ-CORE-065 | 9-section structured compaction prompt | D | TC-065 |
| REQ-CORE-066 | Auto-compact circuit breaker (max 3 failures) | D | TC-066 |
| REQ-CORE-067 | Partial compaction (keep last N turns) | D | TC-067 |
| REQ-CORE-068 | Compaction analysis-block drafting | I | TC-068 |
| REQ-CORE-070 | Default model from settings.json | D | TC-070 |
| REQ-CORE-071 | Fallback to first registry model | D | TC-071 |
| REQ-CORE-072 | All seven providers supported | D | TC-072 |
| REQ-CORE-073 | API key resolution order | T | TC-073 |
| REQ-CORE-074 | Copilot token auto-refresh | D | TC-074 |
| REQ-CORE-144–148 | Codex proactive refresh, guarded 401 recovery/replay, fresh-cache behavior, refresh-token retention | D/T | PCR-110; Codex auth/provider/catalogue and Responses mock-server tests (49/49); full suite 952/952 |
| REQ-CORE-149 | Linux cross-process Codex refresh/recovery locking, cancellable bounded waits, and safe credential-store updates | D/T/I | PCR-111; auth 37/37, HTTP 6/6, Codex provider 10/10, catalogue 8/8; full suite 969/969 |
| REQ-CORE-075 | Retired Acme/plumber model switch (historical) | D | TC-075 |
| REQ-CORE-076 | Retired Acme/plumber thinking switch (historical) | D | TC-076 |
| REQ-CORE-077 | Provider graceful startup | D | TC-077 |
| REQ-CORE-078 | OpenCode Go metadata from OpenRouter | D | TC-078 |

| REQ-CORE-080 | Session saved to correct path | T | TC-080 |
| REQ-CORE-081 | Session uses v3 JSONL format | T | TC-081 |
| REQ-CORE-082 | Session resume loads history | T | TC-082 |
| REQ-CORE-083 | --no-session suppresses file | T | TC-083 |
| REQ-CORE-084 | coyote_list_sessions lists sessions | D | TC-084 |
| REQ-CORE-085 | Sandbox profile restored on session resume | T | TC-085 |
| REQ-CORE-086 | Sandbox profile restored on session switch | T | TC-086 |
| REQ-CORE-087 | Sandbox cleared when target session has none | T | TC-087 |
| REQ-CORE-088 | Sandbox profile propagated end-to-end to child coyote | T | TC-088 |
| REQ-CORE-089 | Frontend, agent, and child sandbox state synchronized | T | TC-089 |

| REQ-CORE-090, 090a | Skill discovery from built-in and configured roots; malformed configured entries ignored | T | TC-090, TC-090a |
| REQ-CORE-091 | Incomplete SKILL.md silently skipped | T | TC-091 |
| REQ-CORE-092 | Skills included in system prompt | D | TC-092 |
| REQ-CORE-093 | Local skills shadow global | T | TC-093 |
| REQ-CORE-094 | BASE derived from binary path | I | TC-094 |
| REQ-CORE-100..107 | Retired Acme frontend commands (historical) | D | TC-100..107 |
| REQ-CORE-108..108b | Retired Acme fork-token interface (historical) | D | TC-108..108b |
| REQ-CORE-109 | Retired Acme SetDefault command (historical) | D | TC-109 |
| REQ-CORE-110, 110a, 110b, 111..119, 124..129, 133..139 | GUI frontend capabilities, including Preferences with shared-picker model and thinking defaults, ordered skill-directory editing, display math, zoom, component-stack conversation presentation, completion notifications, Change Model search, the organized per-agent status footer with a single-line Status field, tool counts, `Context used` and `Cache reuse rate` meters, coordinator-global subagent fields, session fields, and the final-Turn- and Step-summary `Cache reuse rate` meters | D/T/I | TC-110..119, TC-124..129, TC-133..139; GUI regression tests including `Coyote.GUI layout and shutdown lifecycle`; status cache-reuse and legacy cache-read inference tests; final-Turn- and Step-summary cache-reuse and legacy replay tests; DEM-033, DEM-042..044 |
| REQ-CORE-117 | Persistent HTTP low-speed timeout, new-session application, retry and cancellation policy | D/T/I | Settings/queue/HTTP tests; PCR-126 agent wiring, timeout and cancellation cases; offline Plain/RPC lifecycle harness; `plan/evidence/http-timeout-2026-11-07/`; DEM-033 remains interactive qualification |
| REQ-CORE-115, 115a, 115c | Virtual-agent tree, selected-agent routing, headless subagent RPC, and session-scoped reset/review semantics | D/T/I | DEM-050..053; frontend GUI and RPC service/transport reset tests; source inspection |
| REQ-CORE-113a..113c | GUI Help menu, Yelp topics, Edit menu, Product Information dialog, menu taxonomy, title, dialog, support-window, lifecycle-status, and desktop interaction conventions | D/T/I | DEM-036..039; Coyote_Help tests; Mallard validation; source inspection |
| REQ-CORE-113d | Live structured Session Stats support window and session-reset currency | D/T/I | `coyote_gui_session_stats_window_tests.adb`; DEM-040; source inspection |
| REQ-CORE-113e | Compact tool-card summary and View Details action opening the structured GTK tool-call detail window | D/T/I | `coyote_gui_conversation_stack_tests.adb`, `llm_session_store_tests.adb`; DEM-041..043; source inspection |
| REQ-CORE-113f..113i | Sandbox Profiles manager, rule editing, path preservation, synchronous CRUD, and queued Use Profile | D/T/I | DEM-054; `sandbox_tests.adb`, `llm_settings_tests.adb`, `coyote_gui_sandbox_profile_window_tests.adb`; display-backed qualification pending |
| REQ-CORE-235a | Explicit character-device grants | T/I | `sandbox_tests.adb`, `coyote_gui_sandbox_profile_window_tests.adb`; DEM-054 for manual device qualification |
| REQ-CORE-235 | Typed sandbox profile store, optional arrays, fail-closed runtime, and compatibility rename | T/I | `sandbox_tests.adb`, `llm_settings_tests.adb`; source inspection |
| REQ-CORE-132 | Complete visible accelerators for main GTK menu items | D/T | DEM-014; GUI regression tests |
| REQ-CORE-133..139 | Native GTK exchange/component stack, local component selection, lifecycle, parity, and qualification | D/T/I | `coyote_gui_conversation_stack_tests.adb`; DEM-042..044; source inspection; performance analysis |
| REQ-CORE-120..121 | Plain frontend capabilities | D | TC-120..121 |
| REQ-CORE-130..131 | Session history replay | D | TC-130..131 |
| REQ-CORE-140..142 | Error handling | D | TC-140..142 |
| REQ-CORE-150..156 | Ollama Cloud provider | D/I | TC-150..156 |
| REQ-CORE-272 | Provider credential state window | D/T | `coyote_gui_providers_window_tests.adb` |
| REQ-CORE-273 | API key entry, storage, and removal | D/T | `llm_auth_tests.adb`, `llm_settings_tests.adb`, `api_key_label_tests.adb` |
| REQ-CORE-160 | Man page for coyote executable | I | TC-160 |
| REQ-CORE-170 | Personality and interaction rules in prompt | D | TC-170 |
| REQ-CORE-171 | Conditional tool-use instructions by capability | D | TC-171 |
| REQ-CORE-172 | Per-turn reminder instructions appended to prompt | D | TC-172 |
| REQ-CORE-173 | Inline/display delimiters and bounded common-math visible-source guidance in prompt | D/T | TC-173 |
| REQ-CORE-174 | Static prompt resource installed and loaded from executable-relative share/coyote | I/T | TC-174 |
| REQ-CORE-180 | MEMORY.md index file discovery | D | TC-180 |
| REQ-CORE-181 | Four-type memory taxonomy in system prompt | D | TC-181 |
| REQ-CORE-182 | Memory save/retrieval behaviour guidance | I | TC-182 |
| REQ-CORE-183 | Memory search and content caps | D | TC-183 |
| REQ-CORE-190 | Single coordinator block: early bounded delegation, scoped assignments, synthesis/verification, and exact parallel batch rule | D | TC-190 |
| REQ-CORE-191 | One-shot subagent JSON results and missing-result handling | D | TC-191 |
| REQ-CORE-192 | Prohibition on fabricating in-flight subagent results | I | TC-192 |
| REQ-CORE-200..208, REQ-CORE-215..219 | Provider API interfaces | I/T | TC-200..208, TC-215..219 |
| REQ-CORE-210..212 | Retired Acme 9P VFS interface (historical) | I | TC-210..212 |
| REQ-CORE-220..221 | GTK3 interface | I | TC-220..221 |
| REQ-CORE-090a, 230..234 | Configuration file interface, including skillPaths, sandbox default, and priceDisplay | T | TC-090a, TC-230..234 |
| REQ-CORE-240..241 | Session JSONL format | T | TC-240..241 |
| REQ-CORE-260–263 | IRIX Canvas, Intuos and mouse input, branching revisions, multi-image staging | D/T/I | CAN-GUI-01, CAN-DATA-01, CAN-LIMIT-01, CAN-IMPORT-01 (planned) |
| REQ-CORE-261 (finger Pencil/Eraser) | Touchscreen Pencil/Eraser input and selective scroller capture | D/T | CAN-TOUCH-01 (planned physical demonstration; X11/Wayland backend recorded) |
| REQ-CORE-261 (pad undo) | Tablet pad control for Undo | D/T | CAN-PAD-UNDO-01 (synthetic pad events; physical demonstration pending) |
| REQ-CORE-261 (live Eraser) | Immediate transient ink-only preview; atomic commit/cancel and unchanged authoritative PNG | D/T | CAN-GUI-01, CAN-TOUCH-01 (planned; physical-device and performance qualification pending) |
| REQ-CORE-264–266 | Exact image submission, rejection/queue behavior, recovery and replay | T/D | CAN-DATA-01, CAN-LIMIT-01, CAN-GUI-01 (planned) |
| REQ-CORE-267 | Bounded imports, shell authority and session isolation | T/I | CAN-IMPORT-01 (planned) |
| REQ-CORE-268–269 | Revision comparison and explicit agent branches | D/T | CAN-FOLLOW-01 (follow-on; planned) |
| REQ-CORE-270 | User-initiated clipboard import at native dimensions, with failure and session isolation | D/T | CAN-CLIP-01 (planned) |
| REQ-CORE-271, REQ-CORE-264 | Explicit Intuos crop, revision behavior, and lossless submission of the resulting composite | D/T | CAN-CROP-01, CAN-CROP-02 (planned) |
| REQ-CORE-300..302 | Internal interfaces | I | TC-300..302 |
| REQ-CORE-400..402 | Internal data | I | TC-400..402 |
| REQ-CORE-500..505 | Environment requirements | I | TC-500..505 |
| REQ-CORE-503a | SDL2 build and runtime dependency; no audio initialization for ordinary use | I | TC-503a |
| REQ-CORE-503b | Opt-in Linux GTK dictation, upload authorization and draft-only insertion | D/T/I | TC-503b; live microphone/provider demonstration |
| REQ-CORE-504a | Yelp runtime dependency and installed Mallard Help | I/T | TC-504a; DEM-039 |
| REQ-CORE-600..601 | Resource requirements | A | TC-600..601 |
| REQ-CORE-700..704 | Quality factors | D/I | TC-700..704 |
| REQ-CORE-800..805 | Constraints | I | TC-800..805 |


---

## 5. Requirements Traceability

Requirements in this specification derive from the Project Plan (PLAN §1 and
§3) or from subsequent product-owner amendments in `plan/problems.md`:

| Objective | Derived Requirements |
|---|---|
| Self-contained Ada LLM agent with no Node.js dependency | REQ-CORE-024, REQ-CORE-500–505, REQ-CORE-800–805 |
| Markdown response rendering and session compatibility | REQ-CORE-111 (including scoped GTK local images), REQ-CORE-131, REQ-CORE-240–241 |
| Multi-frontend support (GTK3 and Plain) | REQ-CORE-001–004, REQ-CORE-110–139 |
| Streaming output | REQ-CORE-040–049, REQ-CORE-700, REQ-CORE-138 |
| Tool execution | REQ-CORE-050–057 |
| Session persistence and resume | REQ-CORE-080–089, REQ-CORE-701 |
| Context compaction | REQ-CORE-060–064 |
| Multi-provider LLM support | REQ-CORE-070–078, REQ-CORE-150–156, REQ-CORE-200–208, REQ-CORE-215–219 |
| Provider credential state and API key entry in the GUI | REQ-CORE-073, REQ-CORE-272–273 |
| Man pages for coyote and coyote_sqc | REQ-CORE-160 |
| Skill discovery, configurable roots, and system prompt construction | REQ-CORE-090, 090a–094 |
| Subagent spawning with session lineage and virtual-window organization | REQ-CORE-019–020c, REQ-CORE-030–032, REQ-CORE-115, 115a, 115c |
| Error visibility and graceful shutdown | REQ-CORE-140–142, REQ-CORE-139, REQ-CORE-702–703 |
| Enhanced system prompt with personality, resource loading, and task constraints | REQ-CORE-170–174 |
| Structured memory system (four-type taxonomy) | REQ-CORE-180–183 |
| Coordinator subagent orchestration | REQ-CORE-190–192 |
| Sandbox profile management and GTK profile administration | REQ-CORE-080–089, REQ-CORE-113f–113i, REQ-CORE-234–235a |
| Compaction quality and robustness | REQ-CORE-065–068 |
| PCR-130: graphical interaction with the agent, editable drawing history, and exact native-size multi-image prompts | REQ-CORE-260–269 |
| PCR-130: single-tool Canvas CLI and compatible migration of session listing | REQ-CORE-026–028, REQ-CORE-267 |
| PCR-131: create drawings from the clipboard and crop interactively without changing exact-image submission | REQ-CORE-270–271, REQ-CORE-263–264 |

---

## 6. Notes

**Abbreviations:**
- SRS: Software Requirements Specification
- SDD: Software Design Description
- JSONL: JSON Lines (newline-delimited JSON)
- SSE: Server-Sent Events
- VFS: Virtual File System
- CWD: Current Working Directory
- GFM: GitHub Flavored Markdown
- UUID: Universally Unique Identifier
- CSM: historical Coyote Stream Markup terminology retained only in dated superseded records

**Excluded scope:**
- coyote_sqc requirements are in `requirements/coyote-sqc-requirements.md` (SRS-SQC).
- The shared `coyote_renderer` library requirements are covered implicitly
  under the GUI frontend and coyote_sqc requirements.
- The GTK tool-detail window is specified by REQ-CORE-113e. The former
  `coyote_open` utility is retired and is not part of the current product.
**Independence limitation:**
This specification was authored by the developer. The user (product owner)
is invited to review it and raise any issues before it advances to
client-control status.
