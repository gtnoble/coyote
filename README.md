# Coyote

**Coyote** is a native Ada LLM coding agent with GTK and plain-text frontends.
It runs an in-process agentic loop with streaming thinking, tool output,
assistant responses, session persistence, and context compaction.

Sessions are stored in JSONL format compatible with
[pi](https://github.com/mariozechner/pi-coding-agent), so session files can be
shared between coyote and pi.

## Features

- **GTK frontend** — graphical conversation view with Markdown, tool cards,
  session management, status, preferences, keyboard navigation, and Help
- **Linux GTK dictation** — opt-in SDL2 microphone capture with a separately
  selectable OpenRouter transcription model; transcripts insert at the prompt
  cursor without sending. Live microphone/provider qualification remains open.
- **Markdown responses** — assistant output uses direct libcmark-gfm rendering.
  GitHub Flavored Markdown tables are native tables. Inline `$...$` and
  `\(...\)` and display `$$...$$` and `\[...\]` math use the native Ada
  parser/layout engine, with code protected and unsupported input visible as
  source text. The bounded, uneven native profile includes textual definitions,
  fractions, scripts, roots, selected arrays and equation/tag cases, text/font
  styles, delimiters, limits, accents, color, `\mathchoice`, `\hbox`,
  generalized/infix fractions and CD helpers, angle/phase and selected text
  accents, color boxes, rules/dashed segments, and typed `\verb`, `\vcenter`, and `\pmb`
  forms guarded by raw-token literal grammar. Native Gaussian shadow is an
  approximation, not exact CSS; overflow and integer bounds are checked.
  Unsupported input remains visible as source. This is explicitly **not full
  TeX or complete KaTeX compatibility**. Bundled KaTeX 0.16.22 TTFs are in
  `share/coyote/math/fonts/`; retained MIT notices are in
  `share/coyote/math/licenses/`. Registered Unicode mappings and native Pango
  shaping with Unicode fallback are runtime paths; Unicode-range predicates
  are not themselves shaping. System font-family resolution remains unpinned,
  so fallback and shaping are not deterministic or fully qualified. See the
  [supported profile](share/coyote/math/README.md),
  [asset provenance](share/coyote/math/PROVENANCE.md), and
  [coverage map](plan/native-math-coverage.md). Plain output remains
  line-oriented.
- **Session compatibility** — newly written assistant JSONL records contain no
  `format` or `formatVersion` fields. Older records containing those fields
  remain loadable; the fields are ignored and their content is handled as
  Markdown during replay.
- **Plain frontend** — line-oriented output for pipes, scripts, and one-shot
  execution; one-shot mode emits exactly one JSON result on standard output
- **Built-in tools** — `bash`, `read`, `write`, `edit`, `find`, `glob`, and
  `shell`
- **Multiple providers** — OpenAI Chat Completions, Anthropic Messages,
  OpenRouter, GitHub Copilot, and Ollama
- **Context compaction** — automatic or manual summarisation of older history
- **Session persistence** — conversations saved under
  `~/.coyote/sessions/` as JSONL files
- **Subagent support** — invoke `coyote --subagent --prompt -` from a shell
  pipeline. The runtime system prompt replaces this portable command with the
  absolute, shell-quoted path of the active coyote executable. Coordinator-
  launched workers use the headless RPC presentation channel and report their
  short-lived virtual-window conversation to the coordinator; they do not open
  separate desktop windows. Standalone subagents without a coordinator
  channel use the Plain frontend. This virtual-window organization is
  implemented in the development build; display-backed and real-provider
  end-to-end qualification remain open.

## Requirements

- [GNAT](https://www.gnu.org/software/gnat/) Ada 2022 compiler (GCC-based)
- [Alire](https://alire.ada.dev/) package manager (`alr`)
- `libcurl` development headers (for example `libcurl4-openssl-dev`)
- `libcmark-gfm` and `libcmark-gfm-extensions` development headers
- libpng and libjpeg development headers and libraries (for example
  `libpng-dev` and `libjpeg-dev`)
- GTK3 and GtkAda development packages
- SDL2 ≥ 2.24 development files (`libsdl2-dev` on Debian/Ubuntu). Alire
  declares `libsdl2` as a system dependency. The Coyote executable links
  SDL2 directly, so the SDL2 shared library must also be present at runtime.
  Linking SDL2 does not enable dictation or initialize audio. Dictation
  additionally requires an explicitly saved model and an OpenRouter API key.
- librsvg ≥ 2.52 and libxml2 development headers (`librsvg2-dev` and
  `libxml2-dev` on Debian/Ubuntu)
- Bundled KaTeX 0.16.22 math fonts under `share/coyote/math/fonts/` and their
  retained MIT notices under `share/coyote/math/licenses/` (no Lasem runtime
  dependency)
- Yelp Help viewer for the GTK Help menu
- `gnatcoll` ≥ 25.0.0 (pulled automatically by Alire)

## Building

```sh
# Development build
alr build
```

Binaries are placed in `bin/`:

- `bin/coyote` — the main agent executable
- `bin/coyote_list_sessions` — lists sessions for the current directory
- `bin/coyote_sqc` — Statistical Quality Control application

### Linux GTK dictation

Dictation is available in the Linux GTK frontend. Set an OpenRouter API key
under `Options → Providers...`, choose a transcription model under
`Options → Dictation Model...`, then use `Dictate` and `Stop & Transcribe` in
the composer. The model dialog is a searchable table showing model IDs,
upstream providers, eligibility, and provider prices. `Cancel Dictation`
discards the recording or result. A transcript is inserted at the cursor; it
does not send the prompt. The selected speech model and routing policy are
saved separately in `~/.coyote/dictation-model`; no model is enabled by default.

Audio is stored in a temporary WAV and stays local until `Stop & Transcribe`.
There is no recording timer; the classic WAV format ceiling is about 4 GiB
(37 hours at the current audio format). Coyote streams one upload without
assuming a provider size limit. If transcription fails, use `Save WAV` to
keep the recording or `Cancel Dictation` to discard it. By default, **Require strict ZDR
routes** is enabled and only publicly listed routes with explicit
non-Safety-Retention ZDR evidence are allowed; verify that your OpenRouter
account or guardrail is set to **ZDR only** because public catalog evidence
does not prove your account policy. Clearing that option selects standard
OpenRouter routing: providers may retain or use audio for training, and
account or guardrail settings still apply. OpenRouter credit charges may apply.
Prices are shown with explicit per-hour or token units; a new model whose unit
has not been verified displays “price unit unavailable.” Capture uses SDL2's
PulseAudio backend, including PipeWire with `pipewire-pulse`; native PipeWire
without that service is not supported. No microphone is required at startup or
for ordinary typing. Automated tests use fake capture and loopback HTTP; live
microphone and OpenRouter qualification remain open. See the
[dictation plan](plan/openrouter-dictation-plan.md) and
[offline test instructions](plan/integration-test-guide.md#offline-sdl2-capture-adapter).

## Usage

```text
coyote [--session UUID] [--model PROVIDER/ID] [--agent TEXT|@PATH]
       [--no-tools] [--no-session]
       [--prompt TEXT|-] [--one-shot] [--subagent] [--name LABEL]
       [--prompt-filter CMD] [--frontend gui|plain]
```

| Flag | Description |
|---|---|
| `--session UUID` | Resume an existing session by UUID |
| `--model PROVIDER/ID` | Select a model |
| `--agent TEXT\|@PATH` | Append extra instructions to the system prompt |
| `--no-tools` | Disable the built-in tool set |
| `--no-session` | Do not persist the conversation |
| `--prompt TEXT\|-` | Send an initial prompt; `-` reads it from standard input |
| `--one-shot` | Exit after one turn and print a JSON result to standard output |
| `--subagent` | Behave as one-shot; coordinator-launched workers use the headless RPC presentation channel and retain active steering semantics |
| `--name LABEL` | Add an optional label to the GUI window title |
| `--prompt-filter CMD` | Filter interactive prompts through `$SHELL -c CMD` |
| `--frontend gui\|plain` | Override automatic frontend selection |

Physical windows are independent GUI processes. `File → New Window` and the
conversation `Fork` action launch a normal interactive GUI with explicit
`--frontend gui`; Fork additionally resumes the newly-created branch session.
These windows do not become coordinator virtual agents or inherit subagent
one-shot behavior.

Without an explicit frontend, coyote selects Plain for non-subagent one-shot
execution, GUI when a display or `COYOTE_FRONTEND=gui` is present, and Plain
otherwise. Coordinator-launched `--subagent` processes use the headless RPC
presentation channel instead of opening GUI windows. Ordinary child processes
intended to open their own GUI window may still inherit
`COYOTE_FRONTEND=gui`.

## GTK controls

The GTK frontend provides File, Edit, View, Agent, Options, and Help menus.
The Agent menu supports sending, stopping, pausing, resuming, compacting,
clearing, changing models, changing thinking level, and switching sessions.
The conversation `Fork` control opens a new physical GUI window containing the
new branch. `View → Agents Window` opens the modeless `coyote : Agents` independent
companion window, which presents the main agent as the root of a tree and
coordinator-launched short-lived subagents as child virtual windows. It is not
transient for the main window, allowing tiling window managers to tile it.
Closing the companion window hides it without stopping coyote; selecting a
live node still routes
prompts and applicable controls to that agent, while completed nodes remain
available for review but do not accept new prompts. Completed tool cards open
structured detail windows. This virtual-window organization is implemented in
the development build; display-backed and real-provider end-to-end
qualification remain open.

The Help menu opens the installed Mallard documentation through Yelp. F1 opens
the overview and Shift+F1 enables contextual help.

### HTTP stalled-transfer protection

Choose **Options → Preferences... → HTTP low-speed timeout (seconds)**, or set
`httpLowSpeedTimeSeconds` in `~/.coyote/settings.json`. The default is 30 seconds;
the supported range is 0–300, and **0 disables protection**. The setting applies
when a new session is created, including Plain and RPC subagent sessions. Saving
preferences does not change an in-flight request or an already-running child.

Transfers below one byte per second for the configured duration can fail with
curl code 28. The agent uses its normal retry policy: up to four attempts with
2-, 4-, and 8-second backoffs. Stop/cancellation does not restart the request.
This is not a total turn deadline or a detector of useful model progress:
heartbeat traffic may keep a stalled generation connected. If necessary, select
the affected agent in the Agents Window and choose **Agent → Stop** before
retrying. Very quiet legitimate responses may need a longer configured timeout.

## Canvas (development)

In the GTK conversation choose **View → Canvas**, then **File → New** to draw
on a blank 800 × 600 image. **File → Save** checkpoints the current edits in
the Drawings tree. Select a saved revision to preview it, or choose
**Selected → Edit Revision** to edit from that revision. Select the **Pencil**,
**Eraser**, or **Crop** icon below the menu bar, or use the matching **Edit**
menu item. The active icon stays highlighted; hover over an icon for its
name. Pencil is the default. Tab to the toolbar and use arrow keys to switch
tools. Select the **Zoom In (+)** or **Zoom Out (−)** magnifier, then click
or tap the area you want to inspect. Each tap zooms one step and keeps the
chosen point under the pointer where scrolling allows. Press `Esc` to
return to the previous editing tool. **View → Fit** shows the full drawing;
**View → Actual Size** returns to 100%. Zoom changes only the view.

On a touchscreen, turn on **Options → Draw with Finger** and select
**Pencil** on an editable drawing. Drag one finger to draw a fixed
3-pixel stroke; lift to commit it or press `Esc` to discard it. Turn the
option off to pan by touch with Pencil selected, or use the scrollbars.
The option starts off in each session and does not change pen pressure.

In **Crop**, drag a rectangle or enter exact pixel bounds. Only **Apply Crop**
changes the drawing. Apply, Cancel, and `Esc` return to the previous drawing
tool; selecting a different tool discards the pending crop. Use **Undo** or
**Redo** to step through edits.

Use **File → Import…** to select up to eight local PNG, JPEG, or supported
SVG files. A batch adds a separate Original for each file in filename order;
if any file fails, none are added. The displayed drawing, selection, and
working copy stay unchanged. **Edit → Paste** (`Ctrl+V` outside text fields)
accepts a PNG or JPEG from the clipboard. Select an Original to preview it,
or use **Edit Revision** to annotate or crop it.

PNG and JPEG keep their native dimensions. SVGs render once at their intrinsic
size (96 DPI for physical units), or at their rounded-up `viewBox` size.
Canvas accepts static SVG shapes, paths, text, and gradients with presentation
attributes and local references. Stylesheets, `style` attributes, scripts,
animation, and embedded or linked images are not supported. Oversized images
are rejected rather than shrunk.

Choose **Edit → Eraser** to remove ink with the pen or mouse. The background
stays unchanged, and Undo/Redo acts on the whole gesture. **Help → Overview**
or `F1` opens Canvas Help in Yelp.

Zoom changes only the view. An applied crop keeps the original pixel grid:
the retained pixels and ink are not resampled. Canvas encodes attachments as
lossless PNG; it does not offer a separate file export command.

Canvas autosaves completed edits and saved revisions to the local session.
Reopen the session and choose **View → Canvas** to recover the drawings and
working copy. Undo/Redo history is not restored. **File → Save** checkpoints
the draft and can retry a failed autosave. If another window owns the Canvas,
this window can view its last saved state but cannot edit it.

With `--no-session`, Canvas remains in memory only. An authorized `shell`
call from the local root GTK session can run `coyote canvas add -- FILE...`
to import up to eight PNG, JPEG, or supported static SVG files in operand
order. The command prints each drawing's label, drawing ID, and Original
revision ID after the whole batch is committed (or added to memory with
`--no-session`). It does not open Canvas, change selection, or attach images
to a prompt. A regular terminal or a subagent without the live capability
cannot use the command to find or target a session. If the command reports
an unknown outcome, check Drawings before submitting the files again.

Use **Selected → Attach** in Canvas to add the selected revisions, or the
working copy, to the prompt composer. The composer lists images in send order
and offers **Move Up**, **Move Down**, **Remove**, and **Show in Canvas**.
**Send** accepts an image-only prompt when the selected local model supports
images. Coyote sends lossless PNGs of the frozen revisions at their exact pixel
size, including any crop you already applied. It does not crop or rescale them
again and has no separate outgoing preview. The limits are eight images,
8 MiB per PNG, and 16 MiB of PNGs per turn; oversized requests are refused.

Send uploads the images to the provider. Saved sessions also store the exact
PNGs in the local conversation log; `--no-session` does not. Conversation
thumbnails are display-only. **Show in Canvas** opens the recorded revision
when its editable storage is available. If a turn fails, **Restore Draft**
recovers its text and attachments without overwriting newer text. If the
provider rejected a turn after it was saved, the original remains in history.

### Reclaim interrupted Canvas files

Run from the project directory that owns the session, with its Canvas editor
closed (closing the Canvas window alone does not release the editor lease):

```sh
coyote canvas reclaim UUID
coyote canvas reclaim --apply UUID
```

The first command reports the files and logical bytes eligible for removal.
The second rechecks everything and removes only unreferenced raster files and
an abandoned Canvas temporary file. The session log, committed manifest,
revisions, and referenced rasters stay intact. Inspection may create the
shared session lock file, but does not remove anything.

For a sidecar left by an interrupted fork or deletion, use `--orphan` with
either command. This mode refuses if a matching session log still exists in
the project session directory, and `--orphan --apply` removes the entire
logless sidecar. Both modes refuse active writers and unsafe layouts; live
cleanup also refuses a missing or corrupt manifest or referenced raster.
There is no automatic cleanup. If removal is reported as incomplete or
uncertain, inspect again before retrying.

## Session listing

```sh
coyote session list
```

The standalone `coyote_list_sessions` remains available with the same output
and exit behavior. Both commands print newest-first tab-separated rows for the
current working directory:

```text
UUID    name    date    snippet
```

Resume a session explicitly with:

```sh
coyote --session UUID
```

### Ephemeral subagent model override

In the GTK frontend, `Agent -> Subagent Model...` sets a runtime-only model
override used by subsequently launched subagents of the running coordinator.
The override is not written to `settings.json`, survives `New Session`, and
clears when coyote exits; `Use default model` in the picker restores the
persistent `defaultSubagent*` behavior. Precedence for a subagent is: an
explicit `--model` on the invocation, then this override (published to child
processes as `COYOTE_SUBAGENT_MODEL`), then the persistent
`defaultSubagentProvider`/`defaultSubagentModel`, then the ordinary default.
While active, the status bar shows a `sub provider/model-id` segment.

## Configuration

Configuration files live under `~/.coyote/`. The main settings file is
`~/.coyote/settings.json`:

```json
{
  "defaultProvider": "github-copilot",
  "defaultModel": "claude-sonnet-4.6",
  "defaultSubagentProvider": "openrouter",
  "defaultSubagentModel": "anthropic/claude-haiku",
  "defaultThinkingLevel": "low",
  "maxRecursionDepth": 1,
  "shellTerminationGraceSeconds": 2,
  "priceDisplay": "si",
  "promptFilter": "m4 -",
  "skillPaths": ["/opt/company/skills", "/home/user/project-skills"]
}
```

Assistant response text uses direct libcmark-gfm Markdown rendering. Native
GFM tables are retained in the GUI. Inline and standalone math use the native
Ada math engine with code protection and visible-source fallback for
unsupported input. Legacy MathML-shaped source is not typeset. Newly written
assistant JSONL has no `format` or `formatVersion` fields; older records
containing those fields remain loadable because the fields are ignored and
their content is handled as Markdown during replay.

## Architecture

Coyote has two supported execution paths:

| Path | Responsibilities |
|---|---|
| GUI | GTK main task owns widgets; an agent task drives prompts and sends updates through protected queues |
| Plain | A headless runner drives the agent synchronously and writes line-oriented output |

Both paths share `LLM.Agent`, session persistence, provider adapters, and
`Coyote_App.Dispatch.Dispatch_Event`. The frontend contract carries structured
streaming events rather than provider-specific wire data. Assistant response
text uses direct libcmark-gfm Markdown rendering. Native GFM tables remain,
and the native Ada math engine handles supported inline/display expressions
with visible-source fallback; legacy MathML source is not typeset. Production
math rendering has no JavaScript runtime. GUI parsing/layout now uses
background jobs. Display formulas are painted by native workers and adopted
in batches. Inline formulas still call `Render_Layout_Inline` on the GTK main
task and submit jobs without `Request_Raster`; do not infer off-thread inline
painting. All widget updates remain on the GTK main task. Display formulas
offer a collapsed **Math structure** expander with a
native semantic tree; human assistive-technology acceptance is still pending.
Inline formulas remain capped at 64 per text view. The worker pool has two
workers and a queue capacity of eight. Cooperative pipeline-loop and phase-boundary checks do not
preempt parser/layout loops or native calls and do not establish the approved
250 ms completion target. The shared 64 MiB `Math_Raster_Budget` applies retained-raster leases to
completed-job vectors, display Cairo surfaces and GTK inline Pixbufs through
weak references. It does not bound whole-job allocation, all actual retention,
transient allocation or process RSS. The approved whole-job 256 MiB and
process-wide cache limits remain unqualified. See
[math requirements](requirements/native-math-compatibility.md)
and the [compatibility test plan](plan/native-math-compatibility-tests.md).
Unsupported input retains visible source.

## Testing

Tests live in `test/src/` and use AUnit. Build once, then run the development
suite directly:

```sh
cd test && alr build --development --profiles=coyote=development
xvfb-run -a /usr/bin/time -f 'wall=%e exit=%x' ./bin/coyote_test
```

PCR-126 developer verification (2026-11-07) passed **1068/1068** in the full
Xvfb suite, with zero failed assertions or unexpected errors and 138.877699 s
cumulative test time. The offline Plain/RPC timeout lifecycle harness also
passed. Commands, logs, and limits are retained in
[the PCR-126 evidence summary](plan/evidence/http-timeout-2026-11-07/README.md).
Run `python3 test/tools/check-http-timeout-lifecycle.py` from the repository root
after a development build; it requires Python 3 and uses isolated fake
credentials and a loopback server, not a live provider. This scoped evidence
is not native-math qualification, end-user acceptance, or an installed-binary
update; existing project warnings remain.

See [the current native-math test report](plan/native-math-parity-test-report.md)
for evidence and qualification status; coordinator-owned §11 is the current
snapshot. Sections §10 and earlier are historical. A previously recorded frozen full
development suite passed 1063/1063 with zero failed assertions or unexpected
errors in 82.418882 s. That run predates the latest source changes and is
historical regression evidence only; it does not qualify the current snapshot,
parity, resource behavior or product acceptance. The original `/tmp` evidence
files are absent, so do not treat them as available or freshly verified. Two
intermediate frozen-suite runs each failed one GTK tool-allocation assertion.
After three isolated focused passes, a test-only correction added a one-second
monotonic GTK poll without weakening the exact 760×600 dimension criterion;
the recorded frozen full suite then passed. All are historical evidence.
Current evidence and qualification limits belong in coordinator-owned report §11. Live provider tests are opt-in;
subagent subprocess tests are guarded by `COYOTE_TEST_SUBAGENT=1`.

## License

MIT OR Apache-2.0 WITH LLVM-exception
