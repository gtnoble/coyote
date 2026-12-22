# Component Development Log — Frontends

## 2026-12-22 — Disk-backed dictation and streamed WAV upload

The existing SDL2 capture callback now feeds a bounded ring; the worker
writes an unlinked temporary WAV and stops at the classic RIFF format ceiling
rather than a recording timer. After explicit consent, it streams a single
base64 JSON request without a guessed provider payload limit or total upload
deadline. A failed transcription can be saved without overwriting a file.

Both development builds, the full Xvfb suite (1273/1273), standalone capture
checks (including the sparse RIFF boundary), loopback worker checks, and
Help/Mallard checks passed. The worker uploaded and
verified a 25,000,046-byte WAV and saved it byte-for-byte after a simulated
HTTP 413. No real microphone capture or live provider upload was performed.

## 2026-12-22 — Bound dictation encoding stack use

Transcription now encodes the WAV in fixed-size chunks and reserves the full
Base64 output capacity in a managed heap string. The worker stack and recording
limit are unchanged. Encoding observes cancellation between chunks, and the
existing upload authorization gate and routing policy remain in force.

Both development builds and the full Xvfb AUnit suite (1273/1273) passed. The
native fake-device check passed, and the real-worker loopback check verified
byte-for-byte WAV uploads at a chunk boundary, for both padding lengths, and
at 1,920,042 WAV bytes. Live audio and provider qualification remain open.

## 2026-12-22 — GTK dictation button icons

The composer displays a microphone for `Dictate`, a page and pencil for
`Stop & Transcribe`, and an X for `Cancel Dictation`. The GTK theme icons
supplement the existing text labels; button availability, recording, and
upload and cancellation behavior are unchanged.

## 2026-12-22 — Direct-linked SDL2 capture adapter

`Coyote_Dictation_Capture` imports SDL2 device lifecycle functions directly.
Its C shim handles `SDL_AudioSpec`, the callback, and bounded PCM storage;
Ada owns device lifetime and writes the in-memory 16 kHz mono PCM WAV only
after closing the device. The initial adapter uses SDL2's PulseAudio backend
(including PipeWire's PulseAudio service), with monitor filtering and no
fallback to a different input. The owner must call it from a worker, not GTK.

`sh test/tools/check-dictation-capture.sh` uses fake SDL devices and clocks to
check startup failures, single ownership, format, limits, disconnect, and
cleanup. Both development builds and the standalone check passed. A direct
link probe with real SDL2 kept audio uninitialized; the existing display-backed
GTK interaction checks passed 9/9. These checks do not qualify real microphone
capture. No microphone was opened and no audio was uploaded.

The worker, GTK controls, model picker and OpenRouter client are now wired.
`Options > Dictation Model...` opens a searchable model/provider/price table
with an explicit `Require strict ZDR routes` option (default on); disabling it
uses standard OpenRouter routing with a retention/training warning. The atomic
preference file stores model and policy, and legacy one-line files default to
strict ZDR. `Dictate`, `Stop & Transcribe`, and `Cancel Dictation` drive the
composer; results insert at the cursor without sending. Agent/session changes
and accepted sends cancel pending work. Tests add nine loopback transcription
cases and four GTK cases, including preference persistence, ZDR legacy
migration, and modal-picker opening/cancellation. Final developer verification
on 2026-12-22 passed both development builds, the full Xvfb suite (1273/1273,
zero failed assertions or unexpected errors), Help/Mallard checks, the
standalone fake-device capture harness, and the existing GTK interaction
harness. Direct interactive model/provider selection and live
microphone/provider qualification remain open. See the
[offline test guide](../plan/integration-test-guide.md#offline-sdl2-capture-adapter)
and the [remaining live gates](../plan/openrouter-dictation-plan.md).

## 2026-12-12 — Typed turn summaries and shared footer fields

Completed turn and step summaries in the GUI now render from a typed
`Coyote_Turn_Summaries.Snapshot` when one is available. They use the same
wrapped caption/value and context-meter cells as the persistent status bar,
now factored into `Coyote_GUI.Footer_Fields`. A native `Gtk.Progress_Bar`
appears only when a used-token count and a positive context limit are both
known; otherwise a known context count is shown as text, and unknown counts
are omitted. The previous formatted summary label remains the fallback when
no typed data is present.

Live dispatch marks a count measured only when the corresponding `App_State`
value is positive, because zero cannot be distinguished from the default.
History replay marks usage counts known only when the session record supplied
the fields used by replay, leaves the context-window and cost counts unknown,
and therefore does not substitute the current model limit; a context count is
shown only when recorded. Session JSONL files and their fields are unchanged.

RPC footers add only an optional `metrics` object containing known counts
(including measured zeros), `modelText`, and `stopReasonText`; unknown counts
are omitted. Legacy `text`, `summary`, and `kind` fields remain unchanged, and
producers that omit `metrics` stay valid. Plain continues to print the legacy
formatted text.

The design inventory adds `Coyote_Turn_Summaries` and
`Coyote_GUI.Footer_Fields`; design §§5.3, 5.31, 5.34, 5.37, and 5.38 and the
Status Area Help topic record the behavior. No tests, build, qualification,
or acceptance verification was performed for this documentation change.

## 2026-12-10 — Busy Send steers Canvas images

Send with attachments now tries root steering first; an inactive inbox falls
back to the existing Canvas_Prompt queue. Attachments are locked while an
image steering request is pending: Applied clears them and Rejected retains
and unlocks them. `Begin_Image_Request` carries `Request_Kind`, so live and
replayed image steering render as Steer. Remote targets retain the draft
with a local-agent notice.

The GUI regression covers busy Send into the root inbox, applied draft
clearing, and rejected attachment retention/unlocking. Development builds
and the full Xvfb suite pass 1,226/1,226. GTK interactions pass 9/9 and the
runner containment self-test passes with its two induced failure cases.

## 2026-11-29 — Shared round brush guide for the ink tools (PCR-158)

One round brush guide now serves both ink tools. It marks the pointer on
hover and the contact point during mouse or pen strokes, sized from the
effective tool's captured brush size and independent of zoom and pressure.
A recognized tablet eraser tip hovers with the Eraser size even when the
Pencil is selected. The guide is display-only: painted over the cached
composite, the in-progress stroke, and the live erase preview, with the
tip hole leaving the mark visible beneath it, and never part of canonical
pixels. Finger contacts, pan, zoom, crop, Click for Help, and hidden
markup show no guide. Hover state is tracked from motion events, cleared
on leave-notify, release, cancellation, suspend, and reset.

The mapped GUI regression covers hover and drag for both tools, captured
size stability mid-gesture, eraser-tip hover routing, leave clearing, and
suppression in Crop mode and with hidden markup. SRS-CORE REQ-CORE-261,
SDD-CORE §5.51, STP CAN-GUI-01, and Canvas editing Help are updated.

Both development builds passed; the full Xvfb suite passed 1,170/1,170 in
about 3 minutes 33 seconds cumulative, Canvas GUI cases passed 13/13,
GTK interactions passed 9/9 with runner containment, the offline HTTP
lifecycle check passed, and Help/Mallard/CLI checks passed. Physical
device, Wayland, and end-to-end desktop acceptance remain open.

## 2026-11-28 — Unify inline tool-call fields (PCR-152)

Metadata and argument previews now share one two-column grid with bold field
names and aligned values. A small gap marks the first visible argument.
Argument values stay selectable and wrapped, and the inspector is unchanged.

The mapped regression failed against the two-grid renderer and passed with
one grid. It checks alignment, literal argument names, the gap after
metadata, wrapping, selection, and elapsed-row visibility. Both development
builds passed; Xvfb-backed AUnit passed 1,154/1,154, GTK interactions passed
9/9, and runner containment passed. No manual desktop review was performed.

## 2026-11-28 — Align inline tool-call headers (PCR-151)

Inline tool cards use a compact two-column header with bold Tool, Status,
and Elapsed keys. Long status values still wrap, and both elapsed cells
hide for terminal calls with no recorded runtime. Argument previews, card
actions, and the Tool Call Details window are unchanged.

Both development builds passed. Xvfb-backed GUI tests passed 140/140,
including the new header regression, and the final Conversation Stack run
passed 59/59. GTK interactions (9/9), runner containment, and Help checks
passed. The full Xvfb-backed AUnit rerun passed 1,154/1,154 after the
initial attempt reached its time limit. No independent desktop acceptance
was performed.

## 2026-11-28 — Adaptive GFM response-table layout (PCR-150)

The shared `Coyote_GUI.Conversation_Stack` renderer realizes native GFM tables
through private `Coyote_GUI.Response_Table`. Columns use natural text widths
and 8-em/grapheme minima; surplus is shared equally up to natural widths.
Cells wrap by word, then character/grapheme. Below the combined minimum, a
local horizontal scrollbar appears with no vertical scrollbar. Canvas capture
includes the full grid beyond the visible viewport without moving the
scrollbar. Both development builds, Xvfb-backed AUnit (1,153/1,153), GTK
interactions (9/9), and runner containment passed.

## 2026-11-27 — Reflow the transcript when the window shrinks (PCR-149)

Wrapped transcript text now follows the viewport's width instead of asking
GTK to preserve its previous wrap width. One deferred resize per text view
lets its height catch up after a width change. Fork and Add Response to
Canvas keep their layout and remain inside the viewport. The composer and
other windows are unchanged.

The mapped GTK regression shrinks from 1,200 to 636 px and grows back,
checking the viewport, action bounds, and text height. Saved-session replay
also verified the reported 1,920-to-1,510 px resize. Both development builds,
Xvfb-backed AUnit (1,152/1,152), GTK interactions (9/9), and runner containment
passed. No independent visual acceptance was performed.

## 2026-11-27 — Add tool images to Canvas from result cards (PCR-148)

Successful PNG and JPEG result cards offer Add to Canvas above the preview.
The card resolves its own recorded image and binding, including after a
later request reuses the tool ID. This uses the same importer and eligibility
rules as Tool Call Details without widening the existing action row.

Developer verification: both development builds passed; display-backed
AUnit passed 1,151/1,151; GTK interactions passed 9/9; and runner containment
and Help validation passed. The focused regressions cover the 636-pixel
layout, saved PNG pixels, live JPEG dimensions, stale binding, and exclusion
of text, failed, empty, and unsupported results. No independent visual
acceptance was performed.

## 2026-11-26 — Preserve older tool call details (PCR-145)

Each View Details button now opens its own card's arguments, status, and
result. Card payloads live until transcript clear; request-local tool IDs
still route status and result updates. Saved history uses the same path.

The GTK click regression failed on the original code and passes after a
follow-up request and tool ID reuse. The saved-session image import test
now opens the older card in a multi-request transcript. Both development
builds passed, along with display-backed AUnit (1,142/1,142), GTK interaction
checks (9/9), and the runner containment self-test. This is developer
verification, not independent acceptance.

## 2026-11-26 — Keep transcript actions in view (PCR-144)

Long tool argument values and status text now wrap at word boundaries,
with character wrapping for unbroken strings. This keeps those fields
from pushing the transcript's right-aligned actions out of view.

The 636-pixel GTK regression failed against the original layout and
passes with both actions at their natural widths. Both development
builds passed, as did the display-backed AUnit suite (1,141/1,141), GTK
interaction checks (9/9), and the GTK runner containment self-test.

## 2026-11-26 — Preserve large records when forking (PCR-143)

The fork writer now writes the record and LF separately rather than
allocating a second copy of the record on the agent task stack. The
fork publication transaction and output format are unchanged.

A new AUnit case forks a session containing a 3 MiB tool-result payload
on a 2 MiB Ada task stack. It failed with the original writer and passes
with the fix, checking exact record bytes and the following line boundary.
The development application and test builds passed. The display-backed
suite passed 1,140/1,140, GTK interactions passed 9/9, and the GTK runner
fault-containment self-test passed. This is developer verification.

## 2026-11-22 — Add whole rendered responses to Canvas (PCR-142)

**Add Response to Canvas** captures the text blocks of one completed
assistant message, including content outside the conversation viewport.
The GTK recording uses the current rendered layout and display scale.
Saved sessions rasterize it in bands into tiles; memory-only sessions use
flat raster limits. The Canvas publication path adds one Original without
replacing the draft, changing selection, or staging an attachment.

Both development builds and all 1,139 display-backed AUnit tests passed
(full suite run from `test/`). GTK interactions passed 9/9; runner fault
containment and Help checks passed. Native tiles passed 33/33 in strict
and ASan/UBSan runs. The whole-response regression checks a tall multi-block
reply, exact offscreen inline-image pixels, exclusion of the next reply,
selection preservation, session reset, durable recovery, memory-only import,
and grouping on saved-session replay.

## 2026-11-22 — Add rendered response images to Canvas (PCR-141)

A loaded local PNG or JPEG in an assistant response offers **Add to Canvas**
through its context menu. The preview worker records a rooted source
reference and SHA-256 digest. The Canvas worker verifies a bounded reread
and decodes the verified bytes at native size. The action does not use the
thumbnail, fetch remote data, change the draft, or attach or send anything.

Both development builds, display-backed AUnit (1,138/1,138), GTK
interactions (9/9), interaction-runner fault handling, and Help checks
passed. The new GTK case verifies right-click and Menu-key dispatch, exact
native pixels, durable recovery without the source, failure on changed or
missing files, and pending import cancellation on session reset.

## 2026-11-22 — Add tool-result images to Canvas (PCR-140)

Tool Call Details offers **Add to Canvas** for successful, captured PNG
and JPEG results, including replayed calls. The worker validates the
original payload under the ordinary raster limits. The import creates a
new Original without changing the current draft, selection, or staged
attachments. Session transitions invalidate old actions and pending
requests. Durable imports use the existing Canvas save transaction;
memory-only imports do not write a sidecar.

Both development builds, display-backed AUnit (1,137/1,137), GTK
interactions (9/9), runner fault containment, and Help checks passed.
The new GTK regression covers saved PNG replay, live JPEG, native pixels,
failed publication, malformed data, and stale inspectors.

## 2026-11-22 — Canvas hold-to-pan from the Intuos pad (PCR-139)

The far-right ExpressKey of the CTL-4100WL arms pen panning with the
standard X11 Wacom mapping. Held F8 is the fallback. Canvas changes only
the viewport offsets; the current tool, zoom, and pending crop survive.
Releasing the modifier first stops the drag without turning the held pen
into a stroke. No desktop settings are changed.

Both development builds, the full Xvfb suite (1,136/1,136), GTK
interactions (9/9), runner fault handling, and Help checks passed. The
connected Intuos BT S reported the standard X11 button 8 mapping. Actual
button-and-pen operation still needs a hands-on check; direct Wayland pad
binding is not implemented.

## 2026-11-22 — Scale-aware tiled Canvas zoom (PCR-138)

Fit now sets only the scale. Canvas requests a viewport region from a
resolution level selected by zoom and display scale. The worker builds
private temporary levels on demand, reuses them across zoom and pan, and
rejects stale frames. Zoom Out can reverse steps below 25% back to Fit.
Native-size crop attachments and the durable asset format are unchanged.

Both development builds and the full Xvfb suite (1,136/1,136) passed. The
20,000-square GTK run resolved detailed stripes before 25%, checked the
pointer anchor, and zoomed back to Fit: 39.07 s and 164,784 KiB peak process
RSS for the complete import, edit, and reopen scenario. Strict and sanitized
native checks passed 32/32; the large native run passed 33/33. GTK
interactions (9/9), runner fault handling, and Help checks also passed.
Cold-cache latency on slow storage and physical desktop interaction are
not qualified.

## 2026-11-22 — Tiled Canvas file import and viewport (PCR-137)

Durable file imports fall back from the flat geometry check to disk tiles
for supported PNG and JPEG files. Mixed batches are published before being
adopted by GTK. Viewport regions and a reduced Fit preview compose on a
worker; cropped attachments use the same source-grid compositor. The
attachment, clipboard, agent, SVG, and memory-only limits did not change.
Tiled erasure is rendered on commit; its live guide remains available.

Both development builds and all 1,135 display-backed AUnit tests passed.
Standalone GTK interactions (9/9), runner fault handling, Canvas CLI and
protocol, reclaim, tile codec (27/27), and Help checks passed. A 20,000 ×
20,000 PNG also passed import, pan, Fit, crop attachment and reopen after
source removal under Xvfb (~35 s, ~162 MiB process peak RSS, excluding
kernel page cache). Reproduce with `python3 test/tools/check-canvas-tiled-gtk.py`.
These developer checks do not qualify desktop interaction or bound latency.

## 2026-11-22 — Durable tiled Canvas workspaces (PCR-137)

Workspace save and recovery accept mixed flat RGBA and disk-backed tiled
Originals. Tiled files are streamed, hashed, and published before the
manifest; recovery checks digest and geometry without loading the whole
tile file into memory. Fork holds the source guard until copying is
complete. Reclaim retains exact live filenames for both asset types.
Raster-only readers reject mixed workspaces without changing state.

Development builds, the full Xvfb suite (1,133/1,133), GTK interactions
(9/9), and Canvas CLI, import protocol, and reclaim checks passed. Focused
cases cover failed publication, malformed or missing tiles, exact reclaim,
and fork recovery after source deletion. The GTK recovery worker, import
path, viewport, and attachments still use the flat raster path. No
interactive large-image performance or product acceptance is claimed.

## 2026-11-22 — Disk-backed Canvas raster foundation (PCR-137)

The native decoder streams PNG (including Adam7) and single-scan
grayscale/RGB JPEG into a private staging descriptor as packed 256-pixel
RGBA tiles. It retains one tile band, checks a caller-supplied disk budget,
and rolls staging back on failure or cancellation. The Ada API exposes
import, inspect, and tile reads without taking ownership of descriptors.
Progressive/multiscan and CMYK/YCCK JPEG are not supported by this backend.

Developer checks passed: both development builds, Xvfb AUnit (1,132/1,132),
GTK interactions (9/9), runner fault isolation, and the strict native and
ASan/UBSan checks (27 each). The opt-in native run passed 28 checks,
including a 20,000 × 20,000 PNG-to-tile round trip under a 128 MiB address-
space limit (17.26 s; approximately 30 MiB peak RSS, not counting kernel
page cache). This qualifies neither interactive performance nor memory use
of the full application. Durable session publication/recovery and viewport
rendering are not yet wired to the backend; live import and attachment limits
are unchanged.

## 2026-11-22 — Native 8K Canvas raster import (PCR-136)

Canvas PNG/JPEG accepts 33,554,432 pixels per image at native size, with
the existing 8,192-pixel side limit. Side and area rejections show the
source dimensions and the limit hit. Flat recovery assets can now hold
one 128 MiB RGBA raster; the 128 MiB decoded-batch and live-workspace
budgets are unchanged. SVG rendering and buffered encoded input limits
are unchanged. Attach preflights its separate geometry limit and suggests
cropping without altering the original.

Developer self-check: root and test development builds, Xvfb AUnit
(1,131/1,131), GTK interactions (9/9), runner fault containment, Canvas
CLI/protocol, and Help passed. The tests exercise real 7680 × 4320 PNG
decodes and file-picker import, crop, autosave, reopen, oversized
attachment rejection, and separate side/area preflight failures. The
isolated recovery test peaked at about 633 MiB RSS for the test process,
including the fixture and reload checks; 128 MiB is not a process-memory
cap. Large-image interactive performance and tiled editing are not
qualified.

## 2026-11-22 — Stream direct Canvas PNG and JPEG imports

File Selection no longer rejects PNG or JPEG by encoded byte length. The
worker preflights native dimensions and streams the same regular file in
bounded chunks; Canvas close and session transitions cancel between reads
and discard stale results. Batch publication remains atomic. Decoded
budgets, SVG and clipboard input limits, agent transport, and attachment
limits are unchanged. Disk-backed raster tiles and off-GTK composition
remain planned; the native decoder still returns a full raster.

Development builds and the full Xvfb suite passed (1,131/1,131). The GUI
regression opens a high-entropy PNG above 8 MiB at native dimensions. Codec
coverage includes large encoded input, JPEG short reads, oversized geometry,
truncation, and cancellation. Canvas CLI and import protocol, Help, GTK
interactions (9/9), and runner fault-handling checks passed.

## 2026-11-22 — Canvas brush sizes and pen-pressure opacity

Separate Pencil and Eraser toolbar controls select 1–64 source pixels,
with session defaults of 3 and 16. Pointer and eligible touch gestures
capture the size at start, including recognized eraser tips. Pen pressure
changes Pencil opacity only. Marks are spaced by distance traveled and
can build up when the same gesture crosses or retraces its path. Eraser
size drives both ink removal and its live guide; pressure does not affect
it. The v5 manifest retains editable opacity and rendering mode alongside
legacy replay; the larger bounded manifest accommodates the sample limit.

Development builds and the full Xvfb suite passed (1,128/1,128). Added
coverage for toolbar defaults and focus, brush size, synthetic pen
pressure and eraser routing, spacing and retracing, and v5 recovery.
Help, GTK interactions (9/9), and runner fault-handling checks passed.
Physical Intuos feel, touchscreen operation, Wayland, and long-stroke
performance were not qualified.

## 2026-11-22 — Canvas stylus-button zoom

Pen buttons 2 and 3 take one anchored zoom-in or zoom-out step over the
drawing without switching tools, moving focus, changing a pending crop,
or remapping the desktop. Canvas checks the event source rather than the
master pointer; mouse buttons retain their existing behavior.

The Xvfb Canvas tests exercise panned anchors, duplicate press events,
mouse pass-through, active stroke/crop protection, and pending crop
bounds. Physical Intuos button presses and Wayland remain unverified.

## 2026-11-22 — Canvas Pencil color

The toolbar swatch selects opaque RGB for future Pencil strokes without
changing tools or history. Mouse, pen, and finger snapshot it at gesture
start. Canvas uses one premultiplied ARGB32 ink renderer for all strokes,
including legacy near-black ones; the same replay and blend rules serve
live erase, display, and native-size PNGs. Fully erased pixels retain the
exact original RGBA, and an allocated ink layer can use up to 64 MiB.
Private Canvas manifests use v4 only for non-default colors. v2 and v3
still load as near-black ink. Older builds reject v4 rather than dropping
color. Physical stylus and peak-memory qualification remain open.

## 2026-11-22 — Live Canvas Eraser preview (PCR-135)

Finger, mouse, and pen erase visibly while dragged. The first preview
frame replays the displayed ink into a full-source A8 mask and builds a
transient display surface. Later frames rasterize only new samples and
recompose the affected display rectangle against the immutable background.
Preview and commit share stroke geometry and compositing math. Lift still
commits one undoable edit. Cancel discards the preview without changing
working-copy history, saved revisions, or frozen attachments. Allocation
or rendering failure falls back to the canonical view and brush guide.

Both development builds, nine compositor cases, seven Canvas GUI cases,
and the full Xvfb suite (1,125/1,125) passed. Pixel tests compare the live
and committed display surfaces for overlapping segments, a nonzero crop
origin, and partial alpha, including batched and unchanged redraws. GTK
tests verify pointer and touch feedback before lift and restoration on
cancellation. Help/Mallard, standalone GTK (9/9), and runner containment
passed. On a 4,096 × 4,096 source, the native recomposition probe measured
about 0.008 ms for a 40 × 24 region versus 90 ms for the whole image;
this excludes mask replay, GTK drawing, and display presentation. The C
probe also passed with address and undefined-behavior sanitizers. Logs
and probe: `/tmp/coyote-pcr135/`. Physical input and end-to-end timing
remain unqualified.

## 2026-11-22 — Touchscreen Pencil and Eraser (PCR-134)

Options → Edit with Finger replaces Draw with Finger. It stays off by
default in each session. One contact takes the selected Pencil or Eraser
operation at touch begin, using three or sixteen source pixels. The
shared ink path commits one undoable gesture on lift and discards it on
cancellation. Touch panning remains available outside eligible finger
editing modes. Mouse, pen, Crop, and Zoom input are unchanged. Erasing
removes only ink and uses the existing revision and recovery format.

Root and test development builds passed. The seven focused Canvas GUI
cases and full Xvfb suite (1,124/1,124) passed. Synthetic touch coverage
includes erase at 125% zoom, one-step undo/redo, cancellation, extra
contacts, touch opt-out, and branching without overwriting a revision.
Help/Mallard, standalone GTK (9/9), and runner containment checks passed.
Logs: `/tmp/coyote-pcr134/`. Physical touchscreen and Wayland
qualification remain open.

## 2026-11-22 — Edit Canvas revisions directly (PCR-133)

Selecting one revision or opening it from replay displays the exact
saved image without replacing the working copy. Pencil, Eraser, and
Crop work directly on that image when edits are allowed. Committing a
stroke or applying a non-identity crop starts a working copy from the
shown revision and checkpoints any prior dirty copy under its own base.
Save appends a child only for changed content. Browsing, zoom, and
canceled gestures do not checkpoint or switch the working copy. Existing
revisions, attachment ordering, and frozen PNGs are unchanged.

Development builds passed. All seven focused Canvas GUI cases and the
full Xvfb suite (1,124/1,124) passed, including direct pointer and finger
edits, crop from replay, original pixels, dirty-copy checkpointing,
unchanged Save, and writer lease gating. Help/Mallard checks, standalone
GTK (9/9), and the runner containment self-test passed. Logs are under
`/tmp/coyote-pcr133/`. Physical device and desktop qualification remain
open.

## 2026-11-21 — Canvas finger drawing (PCR-132)

Options → Draw with Finger is a default-off, session-local checkbox.
Native GTK touch events feed one contact into the shared Pencil stroke
buffer at three source pixels. A lift commits one undoable stroke;
cancellation discards the unfinished stroke. Other contacts do not take
over. The viewport's kinetic scrolling is disabled while finger Pencil
is available, and the drawing area consumes touch events to prevent GTK
from synthesizing another pointer gesture. Mouse and stylus width rules,
revision storage and exact PNG composition are unchanged.

Development builds passed. Synthetic GDK tests verified exact width,
zoom mapping, undo/redo, cancellation, extra-contact rejection and no
finger erasing. All 1,124 Xvfb tests passed, as did Help validation and
standalone GTK checks (9/9) with runner containment. Physical ELAN
and Wayland verification remain open in CAN-TOUCH-01.

## 2026-11-21 — Canvas toolbar magnifiers (PCR-130)

Zoom In and Zoom Out magnifiers change the scale one step at the clicked
point, clamping the scroll anchor after GTK updates the layout. The View
menu keeps immediate center-anchored zoom. Magnifiers work on read-only
previews and with markup hidden; they do not start ink or crop gestures.
Escape resumes the editing tool without resetting zoom or pending crop
bounds. Tab can reach a magnifier when the selected editing tool is dimmed.

Root and test development builds passed. The serial Xvfb suite passed
(1,123/1,123), including toolbar focus, anchored zoom in a panned view,
crop and contextual Help preservation, and identical native-size PNGs.
Workspace checks passed in Adwaita light, dark, and HighContrast; Help,
standalone GTK (9/9), and runner containment checks passed. Physical
Intuos and Wayland qualification remain open.

## 2026-11-21 — Canvas Fit view (PCR-130)

View → Fit uses uniform, one-shot zoom in the available viewport. It
clears panning without changing the displayed draft or revision and
preserves pending crop bounds. Fit is disabled during active gestures.
Actual Size restores 100% display scale.

Development builds and the serial Xvfb suite passed (1,123/1,123).
Focused Canvas cases covered fitting from a panned view, read-only
preview, gesture gating, crop preservation, and identical native PNG
bytes before and after Fit. Desktop Help validation, standalone GTK
checks (9/9), and runner containment also passed. This is developer
regression evidence, not physical tablet or Wayland qualification.

## 2026-11-21 — Canvas toolbar icons (PCR-130)

Cairo draws the Pencil, Eraser, and Crop icons in GTK theme colors. The
active tool has a shaded background and underline. The toolbar hides the
radio indicators through local styling so GTK arrow-key selection still
works; the labeled Edit menu remains synchronized. Each icon has a tooltip
and an accessible name.

Development builds and the serial Xvfb suite passed (1,123/1,123). Toolbar
checks and captured views covered Adwaita light, dark, and HighContrast.
Contextual Help, Mallard validation, standalone GTK (9/9), and runner
containment checks passed. This is developer evidence, not desktop or
physical tablet qualification.

## 2026-11-21 — Canvas tool toolbar (PCR-130)

The toolbar below the menu bar and the Edit radio group share one active
Pencil, Eraser, or Crop selection. Pencil is the session default. Crop
applies only through Apply Crop; switching tools discards the pending
rectangle, and Apply, Cancel, and Escape restore the prior drawing tool.
Read-only previews and hidden markup disable both groups. Toolbar focus
and arrow navigation use the native GTK radio controls.

Development builds and the serial Xvfb suite passed (1,123/1,123). Focused
checks verified tool synchronization, Pencil and Eraser pixels, pending
crop cancellation, keyboard navigation, read-only state, and Click for
Help without changing tools. Help validation and standalone GTK checks
(9/9) passed. Physical Intuos and Wayland qualification remain open.

## 2026-11-21 — Canvas ink eraser and desktop Help (PCR-130)

Edit → Eraser and recognized tablet eraser tips commit one undoable ink
operation on release. Cairo removes coverage only from the original-grid
ink mask, leaving background bytes and saved revisions intact. Erase-aware
Canvas manifests use v3; paint-only v2 manifests remain readable and writable.
The Canvas Help menu provides Mallard topics via Yelp, contextual drawing
and tree clicks, and the existing in-app Product Information dialog.

Development builds and the serial Xvfb suite passed (1,123/1,123). Focused
checks cover exact restored RGBA, Undo/Redo, crop, recovery, forks, and PNG
encoding, and fake-Yelp routing without drawing on a Help click. Mallard
validation and link checks, standalone Canvas checks, and GTK checks (9/9)
passed. Actual Intuos eraser-tip detection, Wayland behavior, and desktop
Help navigation remain to be qualified.

## 2026-11-21 — Guarded Canvas recovery reads (PCR-130)

The GTK recovery worker holds the session guard through lease admission,
manifest verification, and reads of all referenced raster files. A competing
editor can still see the last committed Canvas read-only. Reclamation does
not run automatically during open, save, or exit.

The serial Xvfb suite passed 1,121/1,121, including guarded restore and
existing GTK Canvas cases. Standalone GTK checks passed 9/9; the containment
self-test passed. Physical tablet and Wayland qualification remain open.

## 2026-11-21 — Local Canvas attachment composer and replay (PCR-130)

Attach freezes saved revisions or the working copy in native-size PNGs. The
composer supports image-only turns, ordering, removal, and revision links.
A failed request can restore its text and attachments without overwriting
newer text. Conversation thumbnails use the frozen PNG but never alter the
submitted bytes; there is no outgoing preview.

The display-backed case verifies disabled Attach during crop, tree order,
manual reorder, preservation through Undo, unsupported-model retention,
image-only handoff, rejected-draft restoration, and Show in Canvas. The serial
Xvfb suite passed 1,120/1,120; standalone GTK checks passed 9/9 and the runner
containment self-test passed. Intuos, Wayland, and large-batch responsiveness
remain unqualified.

## 2026-11-21 — Background shell additions to Canvas (PCR-130)

The bounded worker decodes ordered bytes for the originating Canvas. A
persisted addition is acknowledged only after its candidate manifest commits.
Successful additions keep the current draft and selection, retain sanitized
Original labels, and do not open Canvas or stage a prompt. Reset revokes the
old socket. Memory-only bindings do not publish sidecars.

Five focused Canvas cases passed with fatal GTK criticals enabled, including
the real shell/CLI import fixture and decode/storage rollback. Full serial
Xvfb AUnit passed 1,114/1,114. Standalone GTK checks passed 9/9 and the runner
containment self-test passed. Attachment submission and replay, tablet, and
Wayland qualification remain open.

## 2026-11-21 — Canvas session write coordination (PCR-130)

The GTK editor lease remains separate from the shared transaction guard.
Canvas saves take the guard before publishing any assets and retain edits
for retry on contention. The GTK load worker checks that the resolved JSONL
still exists under the guard before opening a writable workspace.

Four focused Canvas store tests and four Xvfb Canvas tests passed, the latter
with fatal GTK criticals enabled. The GTK regression covers refusal to create
a Canvas for a removed session. Full serial Xvfb AUnit passed 1,112/1,112
(exit 0); standalone GTK interactions passed 9/9 and the runner containment
self-test passed. Physical desktop qualification remains open.

## 2026-11-21 — GTK Canvas autosave and reopen (PCR-130)

The local root GTK session supplies its resolved session directory and UUID.
Canvas opens its workspace lazily, saves independent revision snapshots and
immutable native-size rasters off GTK, and restores the draft without creating
revision nodes. A competing Canvas opens read-only. Session transitions drain
pending saves or ask before discarding; `--no-session` stays memory-only.
The storage status reports failure and File → Save can retry publication.

Root and test development builds passed. The four focused Xvfb Canvas tests
passed with fatal GTK criticals enabled. The recovery case verifies native
raster bytes, dirty crop recovery, session isolation, Canvas lease contention,
stable IDs and retry after a blocked publication. The final serial regression
passed 1,111/1,111 (exit 0). Standalone GTK checks passed 9/9, the runner
containment self-test passed, and CLI compatibility passed. These are
developer results; shared JSONL writer ownership, Canvas fork/deletion,
agent import, attachments, and physical desktop qualification remain open.

## 2026-11-21 — Canvas raster assets and stable identities (PCR-130)

The internal workspace store now preserves revisions, the latest draft,
and exact straight-alpha source RGBA8, including RGB under zero alpha.
Revision UUIDs survive reload; descendants share their Original's drawing
identity. SHA-256 asset names bind the format, dimensions, and pixels. Save
synchronizes immutable assets before replacing the manifest; Load checks
all referenced assets before replacing the workspace. Failed saves can leave
unreferenced blobs but do not replace the manifest on an asset failure.

Both development builds and all seven focused recovery/store tests passed.
Serial Xvfb AUnit passed 1,110/1,110 (exit 0). Standalone GTK checks passed
9/9, the runner containment self-test passed, and the Canvas CLI compatibility
check passed. This is developer evidence, not end-to-end qualification. The
store is not yet connected to live sessions or GTK; session writer ownership,
autosave/reopen, provenance labels, and fork/deletion remain pending.

## 2026-11-21 — Canvas recovery foundation (PCR-130)

The internal snapshot codec preserves saved branches, source-coordinate ink,
crop extents, Original raster indices, and the latest draft without adding a
revision. It validates the complete revision graph before adopting it; Undo
and Redo history is transient. The UUID-scoped manifest transport bounds
reads, rejects unsafe entries, and publishes a flushed private file by atomic
rename under a nonblocking per-manifest writer lock. Readers ignore temporary
files and can read the published version while a writer holds the lock.

Both development builds and five focused tests passed. The serial Xvfb suite
passed 1,108/1,108 (exit 0); standalone GTK checks passed 9/9, the runner
containment self-test passed, and Canvas CLI compatibility passed. This is
internal developer verification, not session recovery or qualification.
Raster assets and stable public IDs are not yet persisted; shared session
writer ownership, GTK autosave/reopen, and fork/deletion are not wired.

## 2026-11-21 — Canonical Canvas pixels and lossless PNG (PCR-130/131)

The normal Canvas view uses the native-size straight-alpha composite. Cairo
rasterizes stored ink on the Original's pixel grid, preserving the exact
subrectangle after crop. Source-over composition leaves all bytes unchanged
where ink has no coverage, including RGB under zero or low alpha. GTK caches
one cropped display surface; zoom, crop guides, and live ink are display-only.
The internal lossless PNG encoder enforces an 8 MiB output cap without resizing
or returning partial bytes. It is not connected to a user command or worker.

Root and test development builds passed. Seven focused compositor cases
cover exact PNG round trips, partial-alpha blending, nested crop and history,
invalid input, and output limits. Display-backed checks verify ink, history,
markup visibility, and retained crop pixels. The final serial Xvfb suite passed
1,103/1,103 with zero failures or errors (exit 0). Standalone GTK interaction
checks passed 9/9, the runner containment self-test passed, and the Canvas CLI
compatibility check passed. These are developer results, not desktop, tablet,
or end-to-end qualification. Authorized shell import, durable recovery, and
prompt attachments remain pending.

## 2026-11-21 — Static SVG and atomic Canvas file import (PCR-130/131)

Modeless File Selection accepts up to eight mixed PNG/JPEG/static SVG files,
in filename order. The single worker validates the entire batch before GTK
checks revision and retained raster capacity and adds Originals. Failure adds
no roots and leaves the current draft, preview and selection unchanged. The
SVG path validates a restricted UTF-8 XML tree and renders once at intrinsic
96 DPI size or rounded-up positive viewBox dimensions. Clipboard format and
lifetime rules are unchanged.

Root and test development builds passed. Focused checks verified the SVG
size and pixel policies, rejection of unsupported and external content,
revision-limit rejection, and display-backed mixed import, rollback and
session reset. Full serial Xvfb AUnit passed 1,096/1,096 with no failures or
errors; standalone GTK checks passed 9/9, the runner self-test passed, and
Canvas CLI compatibility passed. No desktop, tablet or end-to-end product
qualification was performed. The authorized shell import service, durable
recovery, and prompt attachments remain pending.

## 2026-11-21 — Native Canvas raster imports (PCR-130/131)

Modeless File Selection accepts one local PNG or JPEG; Edit → Paste requests
raw CLIPBOARD image targets, preferring PNG. Bounded worker decoding retains
native dimensions and PNG alpha. GTK publishes a separate Original without
switching the working copy or selection. Close, session reset, and newer
paste requests invalidate the applicable callbacks. Crop clips and translates
the shared source background without rewriting it.

Root and test development builds passed. Focused verification exercised native
dimensions beyond the thumbnail policy, hidden transparent RGB, mismatched
and oversized input, file import, clipboard lifecycle, and display of a
retained source pixel after crop. Full serial Xvfb AUnit passed 1,088/1,088;
standalone GTK interaction checks passed 9/9, the runner self-test passed,
and the Canvas CLI compatibility check passed. This is developer verification,
not physical Intuos, Wayland, cross-application clipboard, or end-to-end
qualification. SVG, batch import, the authorized CLI service, durable recovery,
and prompt attachment submission remain pending.

## 2026-11-21 — GTK Canvas workspace (PCR-130/131)

View → Canvas opens a modeless blank workspace. Multiple Originals and
immutable in-memory checkpoints support branching, read-only previews,
working-copy undo/redo, Cairo ink, and explicit pointer or numeric crop.
Close retains drawings in the current session; a session reset clears them.
User-initiated session changes and exit warn before discarding drawings.
The GDK pressure path is implemented with a fixed-width fallback; it has
not been exercised on an Intuos.

Root and test development builds passed. The focused crop primitives,
revision model and GTK workspace cases passed (5, 4 and 1 respectively).
The GTK case was repeated with fatal GTK criticals and its log checked for
Ada callback exceptions after fixing reset-time reentrant selection. Full
Xvfb AUnit: 1,084/1,084, zero failures or errors. CLI compatibility and the
standalone GTK interaction suite (9/9) and runner self-test also passed.
This is developer verification, not desktop or product qualification.
Clipboard and file import, durable recovery and image submission remain
pending; no installed binary or running instance was updated.

## 2026-11-22 — Canvas attachment composer sizing

The attachment picker yields width before the action buttons. It ellipsizes
long labels without changing stored names or revision IDs and exposes the
full selection in a tooltip. The upload note wraps and Restore Draft has
space beside the note, so rejected prompts use the same action-row layout.

## 2026-11-22 — Canvas Attach button (PCR-130/131)

Added a bottom-right Attach button beside the Canvas status text. It shares
eligibility and staging with Selected → Attach and preserves the drawing or
revision selection when it takes keyboard focus. Updated Canvas Help and design.
Focused GTK coverage checks placement, sensitivity, and that both entry points
stage the expected native-size images without sending them.

## 2026-11-21 — Canvas crop primitives (PCR-130/131)

The GTK-independent Canvas units implement integer half-open rectangles,
pointer rounding and clamping, nested source extents, and checked RGBA row
copy. Five focused AUnit cases passed, including exact low-alpha and
transparent bytes, padded input rows, and invalid buffer rejection. The
Canvas window, pen and clipboard callbacks, revision model and image
submission remain unimplemented and unqualified.

## 2026-11-21 — Canvas interaction design (PCR-130/131)

[SDD-CANVAS](../design/coyote-canvas-design.md) specifies the planned IRIX
co-primary, revision tree, immutable composer attachments, generation-bound
clipboard paste and pixel-grid crop interaction. Keep native-size drawing
composition separate from zoom, crop preview and other view transforms.
Qualify pressure and crop on a physical Intuos; document review and earlier
synthetic Xvfb probes are not hardware or user acceptance.

## 2026-11-07 — Text boundary and isolated interactions (PCR-128)

First robustness increment adds shared `Text_Safety` configuration, NUL-safe
UTF-8 insertion and response/thinking stream decoders. Tails flush on ordinary
closure; clear discards them. First Configure binds its Ada task; later off-task
boundary mutations fail before GTK. Initial GTK binding and all other GTK calls
remain caller responsibilities. Plain behavior and persisted source are unchanged.

Five new AUnit cases cover task rejection, request/stream bytes and lifecycle.
An isolated GTK worker plus Python runner exercise nine processes: text/copy,
Unicode/bidi, inline math, resize/font reflow/scroll/repopulation and existing
real click/hover/boundary cases. Finite deadlines, process-group cleanup, private
logs and GTK/Pango metadata are retained. Offline self-test checks intentional
SIGKILL/timeout and subsequent-case execution. SIGTRAP injection was delayed by
the host crash handler; deterministic SIGKILL checks abnormal-exit containment.

A cancelled subagent left incomplete harness files; coordinator reviewed and
completed them locally. Initial compile and multiline-copy-oracle failures were
corrected. Builds pass with existing warnings; focused5/5, isolated9/9 and
full1074/1074, zero failures/errors, 146.502911s cumulative/146.65s wall.
Evidence: `plan/evidence/gtk-text-safety-2026-11-07/`. Repository executable
rebuilt, installed binary unchanged. Developer self-review is not independent
acceptance. No source-only recovery UI, full GUI containment, document-model
rewrite or native-math qualification. Broader robustness remains open; no commit.


## 2026-11-07 — Reproduce and avoid GTK hidden-text hit-test crash (PCR-127)

The user's native backtrace identifies GTK's event hit-testing visible-index
conversion. A focused native reproducer and new conversation-stack regression
both reproduce the same B-tree assertion (offset 23 rather than 228). Hidden
inline math source with nonzero below-line padding makes GTK feed a raw line
byte count to its visible-index converter; that walker can reach a shorter
following line with the previous line's accumulated byte offset.

`Configure_Text_View` now sets below-line pixels to zero and retains the two
above-line pixels. No source hiding, pixbuf, rise, copying, search, wrapping or
margin behavior was changed. Native spacing matrix (above,below): (0,0)/(2,0)
pass; (0,2)/(2,2) SIGTRAP. New realized-widget regression aborts before the fix
and passes afterward, including line-center hits, boundary sweep and reflow.

Both development builds pass with existing warnings. Conversation stack50/50;
final full suite1069/1069 from `test/`, zero failures/errors, 142.032699 seconds
cumulative, 142.11 wall. Final focused repeat1/1. An earlier full run from root
failed fixture-dependent cases and is retained, not counted as passing.
Evidence and commands: `plan/evidence/gtk-hit-test-2026-11-07/`.

Repository `bin/coyote` rebuilt; running processes need restart. This is a
scoped application workaround for GTK3.24.41, not a general GTK repair or
native-math acceptance. CSS warnings remain. No installed binary update, live
provider or physical desktop qualification, release or independent acceptance.
Developer self-review/agent review is not independent user acceptance.
The following initial investigation entry is historical and superseded here.

## 2026-11-07 — Initial GTK byte-index investigation (PCR-127, historical)

User reports `gtktextbtree.c:4048` followed by fatal byte index 220 beyond the
line. No retained core was located. Read-only source audits and isolated native
GTK probes did not identify a confirmed causal defect. Both idle and interactive
bounded replay of the saved halftoning session failed to reproduce the crash;
original stream chunk boundaries and the original pointer/selection state are
not retained. Startup CSS warnings reproduce independently and are not shown
to cause this failure. The original crash remains unresolved.

Added `tools/capture-gtk-crash.sh`: run it from the affected project directory,
optionally passing normal `--session UUID` arguments. It runs the repository's
`bin/coyote --frontend gui` under batch GDB and writes a unique private transcript
containing full all-thread stacks and shared-library details. It does not enable
fatal warnings, so the existing theme warnings do not stop the debugger first.
The transcript can expose conversation text, paths or credentials; review before
sharing. Session behavior is unchanged unless the caller passes `--no-session`.

Verified shell syntax, real GDB help/exit, and isolated fake-debugger success and
failure exits, argument forwarding, paths containing spaces, caller cwd, 0600
log mode and missing-dependency diagnostics. No production source edits, builds,
full-suite reruns, acceptance claims or installed-binary changes. Developer
self-review is not independent acceptance. See PCR-127 for the required next
failure evidence. Plain presentation is the interim workaround.

## 2026-11-07 — Shut down unstarted headless control monitor (PCR-126)

Offline HTTP-timeout lifecycle testing found Plain one-shot runs could finish
an agent turn but never emit the final JSON or exit. Plain has no control
channel, so its control monitor remained at `accept Start`; cleanup called
`Shutdown`, which that task could not accept. The initial selective accept now
permits Start or Shutdown, and the normal started RPC polling loop remains.
The change also permits cleanup before a control monitor has been started.

`test/tools/check-http-timeout-lifecycle.py` uses isolated HOME/settings,
fake credentials, cached model metadata and a loopback Responses SSE endpoint.
It checks early no-prompt Plain shutdown, Plain timeout JSON/exit, RPC failed
terminal/natural EOF/exit after four stalled attempts, and zero-disable delayed
success. Every child has an outer deadline and terminate/reap cleanup. Both
development builds, the offline harness, and the 1068/1068 full Xvfb suite pass;
see `plan/evidence/http-timeout-2026-11-07/`. GUI startup shares Agent.Create
configuration by inspection; interactive desktop/provider qualification was
not performed. Existing running instances and installed binary are unchanged.

Documentation follow-up adds timeout configuration/recovery guidance to README
and Mallard Main Menu Help, corrects the Plain rendering/prompt/shutdown design,
and links the offline harness and REQ-CORE-117 traceability. The focused Help
check passes 12/12 core and 1/1 widget cases, Mallard validation/links, and CLI
checks; existing GTK theme CSS warnings remain. Output is retained as
`plan/evidence/http-timeout-2026-11-07/documentation-help.log`. No interactive
Yelp navigation or live-provider demonstration was performed.

## 2026-10-22 — Scope libcmark ownership and string boundary (PCR-118)

Production Markdown consumers now use scope-owned `Coyote_Cmark.Document` and
`Coyote_Cmark.Iterator` values. Finalization handles normal scope exit,
early-return, and exception paths; accessors return copied Ada strings, with
null values normalized to empty strings. Legacy low-level manual entry points
remain public for binding tests and are not access-restricted; production
renderer paths use scoped owners. Borrowed nodes and iterators depend on the
document lifetime: finalize iterators first and do not `Parse` a replacement
while an iterator still borrows the document. Ada does not statically enforce
this relationship. PCR-117's dated cmark deferral is superseded for the
current baseline.

Verification: The root and test development builds passed with both generated
profiles set to development. The full suite passed 1014/1014, zero errors, in
78.70 seconds wall. Focused cmark passed 17/17 (three added PCR-118 tests),
renderer passed 10/10, and native ownership instrumentation passed 27
assertions. No general Ada/native allocation-failure injection, live-provider
qualification, or end-user visual acceptance was performed. Developer
self-evaluation/read-only review is not independent user acceptance.

## 2026-10-22 — Synchronous detached exec-status contract (PCR-119)

The Ada Boolean status reflects setup and status-pipe completion, not eventual
application exit. An errno payload reports setup/exec errors. EOF with the
intermediate child reaped means no error was reported and normally indicates
successful exec, but unexpected pre-exec grandchild death is indistinguishable.
Linux `pipe2(O_CLOEXEC)` and C/POSIX-only post-fork mechanics remain; no Ada
runtime calls occur after fork. The post-fork `execvp` behavior retains a
Linux/glibc assumption and is not claimed portable or async-signal-safe.
Both final normal and ASan/UBSan logs report 28 dynamically counted native
detached-spawn checks passed. The intermediate unused-counter strict-build
failure was corrected before both runs.
## 2026-10-22 — Move selected frontend native-boundary policy into Ada (PCR-117)

This approved behavior-preserving refactor moves libnotify initialization,
notification creation/show/error cleanup, object release, and finalization into
`Coyote_Notify` using private Ada imports. The obsolete
`src/coyote_notify_c.c` implementation is removed. The isolated worker
`test/tools/notify_test_worker.adb` exercises repeated show/finalize calls; its
registered lifecycle smoke test runs it with a timeout and an unavailable
D-Bus address. The isolated lifecycle test passed 1/1; this verifies lifecycle
cleanup under an unavailable bus, not successful daemon delivery.

`Coyote_Cmark` now calls libcmark string accessors directly and normalizes null
results to an Ada-owned empty C string. Non-null accessor values remain borrowed
libcmark pointers, not copies; their lifetime is bounded by the owning node or
document. `coyote_cmark_c.c` retains enum constants, GFM parser construction,
and scalar table metadata only. The focused cmark suite passed 14/14,
including the existing null-string regression (whose registered name says
"shim" although it exercises the Ada accessor contract).

Root `alr build --development` and test `cd test && alr build --development
--profiles=coyote=development` passed, each with `Build_Profile=development`.
The full Xvfb suite passed 1005/1005 with zero errors in 74.98 seconds wall
(exit 0). Help passed 12/12 core and 1/1 display-backed GUI; Mallard validation,
link, and CLI checks passed. Existing GTK theme CSS warnings appeared in the
GUI check. `git diff --check` passed. The source reduction is seven to six C
files and 761 to 575 physical lines (186 fewer, approximately 24%). The final run includes all parser assertions and live-process
readiness changes. Physical GUI qualification remains pending; developer
self-evaluation/read-only review is not human acceptance.
## 2026-10-22 — Refactor local image loading into Ada (PCR-116)

PCR-116 implementation and automated verification are complete; image behavior
is preserved. The synchronous Ada `Coyote_Image_Loader` owns URI parsing, root
containment, secure traversal, encoded limits, PNG/JPEG signature and dimension
checks, and thumbnail scaling. Typed private decoder handles bind opaque Gdk
worker results to GTK-main-task adoption. Typed Ada POSIX I/O is isolated from
the minimal 74-line C interoperability shim (macros/stat, EINTR, signal hookup,
and GError access only; no loader policy or scheduler).

`Coyote_Image_Jobs` uses 32 fixed protected slots and two Ada workers. A GLib
main-loop pump performs lazy submission and termination; no worker accesses
widgets. `Coyote_GUI.Rich_Text` consumes typed interfaces and has no raw C
callback. PNG/JPEG-only support and visible alt-text fallback are preserved;
SVG, remote fetching, Plain/SQC image widgets, and table-cell image widgets
remain unsupported. The former 460-line C loader was removed. Loader tests
pass 8/8, jobs tests 3/3, and native shim checks pass 15/15 in normal and
ASan/UBSan modes. The complete suite passes 1001/1001 under Xvfb with zero
errors in 70.87 seconds (exit 0); Help, CLI/Mallard, and headless help checks
also pass. DEM-060 desktop visual and interaction qualification remains
pending.

## 2026-10-22 — Implement session-contained assistant Markdown images (PCR-114; historical C implementation)

Completed assistant Markdown blocks in GTK now resolve local raster images
against the active session source directory. The persisted session header's
`workDir` is read through `LLM.Session_Store.Session_Work_Dir`; live dispatch,
history replay, and coordinator RPC carry that source context. Ordinary Clear
clears conversation widgets but preserves the source root; session replay sets
the root from its session header (including an empty value when absent), and
`Reset_Agents` remains the distinct accepted-session reset operation.

The sole loader implementation is `src/coyote_gui/coyote_image_loader.c`.
It uses two workers, a 32-job cap, an 8 MiB file limit, 8192-pixel dimension
limits, a 16-million-pixel limit, 640×600 no-upscale thumbnails, and at most
16 inserted images per response. PNG and JPEG are supported; GIF, WebP, SVG,
remote images, table-cell image widgets, and image loading without a source root
are not supported. Alt captions remain visible/selectable/searchable beside the
inline anchored image; when linked, the caption remains clickable. There is no
full-size viewer or resize reflow. No remote assets are fetched or persisted.

Verification: production and test development builds pass; the full Xvfb suite
passes 990/990 on the final repeat (66.37 s wall, exit 0). Focused renderer
tests pass 10/10 and `Conversation_Stack` 38/38. Additional assertions verify
UTF-8 anchor positions, images around native tables/math, a shared 16-image
budget across split text segments, and source-root preservation after Clear. Renderer, GUI, and RPC additions contribute eight AUnit tests (three,
three, and two respectively); history coverage was extended. The native C
loader check, `test/tools/check-image-loader.sh`, passes all 20 checks in both
normal and AddressSanitizer/UndefinedBehaviorSanitizer modes with zero failures.
Help coverage passes 12/12 core and 1/1 display-backed widget tests; Mallard
validation/link and CLI checks pass. DEM-060 remains pending for human desktop
qualification of allocation, fonts, scrolling, links, and clipboard behavior.
Developer self-review and a separate read-only worker review are not independent
acceptance.

## 2026-10-06 — Search conversation text

Added Edit → Find (Ctrl+F) with an inline query row, case-insensitive match
highlighting, Next/Previous navigation with wraparound, match counts, and
Escape/Close dismissal with prior-focus restoration. Search covers request
text, assistant text, and thinking text in native GTK text buffers, including
active streaming content. Highlighting uses a dedicated buffer tag and does not
replace the conversation's selection or clipboard state. Native table/math
widgets and tool-card content are not searched.

Conversation-stack coverage exercises matching across request, thinking, and
streaming response text, navigation, refresh during streaming, and clearing.
Focused stack suite passed 32/32. A full-suite run with a 90-second timeout
reached the pre-existing display-backed GUI window tests and timed out at
Sandbox Profiles manager coverage; focused search coverage passed independently.

## 2026-10-06 — Show image tool-result thumbnails in conversation cards

The native conversation stack now decodes image tool results and displays a
bounded thumbnail in the completed tool card. The thumbnail is scaled to fit
within 320×320 while preserving aspect ratio; invalid or oversized encoded
data displays a compact fallback without affecting tool completion. Image
payloads remain captured for the Details window and are omitted from inline
status text.

The implementation uses the existing GTK-thread tool completion path and
secure temporary-file helper. Conversation-stack regression coverage checks
valid image display, invalid image handling, payload retention, and status
redaction. Manual visual qualification remains useful for representative
large and animated images.

## 2026-09-26 — Preserve conversation step boundaries after tool cancellation

Cancelled tool batches ending a `toolUse` step now finalize the current GUI
step without rendering a normal footer or fork action. The following assistant
response therefore starts in a separate step frame. The boundary is exposed by
the frontend contract, marshalled through the GTK update queue and coordinator
RPC protocol, and is a no-op for line-oriented Plain output.

**Regression coverage:** Conversation_Stack verifies cancelled-step
finalization and continuation into a new frame; Agent_RPC verifies the new
`endStep` event round trip.

## Historical — 2026-09-15 — Complete CSM retirement and Markdown-only frontend baseline (PCR-105; math superseded by PCR-123)

The frontend no longer selects or presents CSM. The environment toggle, prompt
branch, response-format fields/events, persistence metadata writing, replay
selection, and deleted parser/semantic/presenter/streaming-owner units have no
operational path. Assistant output followed direct libcmark-gfm Markdown;
Conversation_Stack retained native GFM tables and Lasem-backed Presentation
MathML display blocks in that 2026-09-15 baseline. The math implementation and
qualification claims in this entry are superseded by the 2026-10-23 native Ada
math engine record below. Plain output remains line-oriented.

New assistant JSONL records have no `format` or `formatVersion` fields. Legacy
records containing those fields remain readable because the fields are ignored
and content is handled as Markdown. The prior CSM entries below are retained as
historical records and are superseded wherever they describe the current
frontend architecture.

**Historical verification (PCR-105, 2026-09-15):** The full suite passed
890/890 at that checkpoint. Focused frontend results included
Conversation_Stack 28/28 and GUI Updates 9/9; the retained Markdown, table,
MathML, Math_Element, selection, lifecycle, and reset paths were covered. New
native-stack regressions covered configured font inheritance for response views
and native table labels, plus focus-safe Clear. This historical count is
superseded by the current PCR-114 990/990 verification recorded above.

**Historical boundary:** Older CSM implementation and qualification entries
below are retained for factual chronology and are superseded by PCR-105; they
do not describe the current frontend baseline.

## Historical — 2026-09-14 — Final CSM-2 renderer migration audit and closure (PCR-104 Stage 9; superseded by PCR-105)

The staged migration is complete. Production CSM-2 presentation now consists of
`Coyote_Renderer.Incremental` semantic mutations and canonical
`Coyote_Renderer.Semantics`, owned per response by the
`Coyote_GUI.Streaming_Response` transaction and reconciled by the persistent
`Coyote_GUI.Semantic_Response_Presenter`. `Conversation_Stack` no longer owns a
live renderer or provisional-subtree replacement path. Normal finish performs
`Flush` and snapshot reconciliation directly; `Response_Renderer.Replace` is
not called by the streaming path.

Architecture decisions: semantic document state is authoritative; provider
delta boundaries are observational only; root identity is stable across
snapshots and local reconciliation; malformed source is conserved visibly;
native table/MathML promotion occurs at committed boundaries; GTK cleanup
runs on the GTK main task with presenter widgets cleared before the response
section is detached. The parser `Event`/`Event_Handler` facade is retained as
deprecated test-only compatibility because bounded parser qualification still
uses it and removing it would add parser-regression risk. `Live_Event` and
`Coyote_GUI.Live_Response_Renderer` are retired and absent from production.

Defects fixed during final audit: semantic handles now include document
identity (including copied nested references), response cleanup preserves GTK
ownership order, and response-section detachment prevents stale roots during
reuse. New tests cover cross-document handle rejection, semantic mutations,
root/range/lifecycle invariance, presenter reconciliation, response-owner
handles, identity, scaling, and reset stress.

**Verification:** Production/test development builds passed. The complete
registered suite passed 990/990 twice. Focused suites passed: semantic mutation 6/6; Semantics model 6/6; Stage 6 5/5;
presenter 4/4; streaming owner 18/18; CSM-2 GUI 16/16;
Conversation_Stack 25/25; Response_Renderer 3/3; and Zoom 12/12. Display tests
ran on X11 and emitted only existing GTK theme color-parser warnings.

## Historical — 2026-09-13 — CSM-2 localized live recovery enhancement (PCR-101 follow-on; superseded by PCR-105)

This historical entry records the superseded live-renderer implementation.
The completed implementation is documented in the PCR-104 Stage 9 closure entry above;
at that historical checkpoint, the production path used semantic mutations,
`Streaming_Response`, and the persistent `Semantic_Response_Presenter`.
The shared semantic path presents inline corruption as escaped, unstyled
`Raw_Markup`; tables, code, terminal MathML, and structural containers remain
atomic.

**Verification:** Production and test development builds succeeded. The
complete AUnit suite passed 955/955; CSM-2 focused qualification passed 49/49;
semantic qualification passed 5/5. Historical PCR-101 closure evidence and its
919/919 baseline remain unchanged below.

## Current baseline amendment (2026-08-31)

The native GTK conversation cutover is complete. The historical Phase 6 checkpoint was 934/934; the superseded pre-Stage-9 baseline was 955/955. The PCR-104 Stage 9 closure entry above is historical superseded evidence for the CSM-2 presentation record; it is not the current suite baseline. `Coyote_GUI.Conversation_Stack`
is the sole GTK conversation presentation; the custom `Gtk.Layout`/Cairo/Pango
renderer, its test accessors, and the `COYOTE_NATIVE_STACK` runtime flag were
removed after native qualification. The Plain frontend remains supported and
unchanged.

Historical implementation notes below that mention the retired renderer are
retained for chronology only and do not describe active source or behavior.

The Acme frontend and Nine_P subsystem were removed from the supported
product, along with Acme-only plumbing, `coyote_open`, and their tests. The
current frontends are GTK and Plain. Historical rationale and PCR entries
below are retained as historical records; they no longer describe active
components.

**Components:** `Coyote_App`, `Coyote_App.Dispatch`, `Coyote_App.History`,
`Coyote_App.Utils`, `Coyote_App.Frontend`, `Coyote_App.Frontend.GUI`,
`Coyote_App.Frontend.Plain`, `Coyote_GUI.*`,
`Coyote_GUI.Conversation_Stack`, `Coyote_Renderer.*`, and `Coyote_Cmark`

**Source files:** `src/coyote_app*.ads/.adb`, `src/coyote_gui/*`,
`src/coyote_help.ads/.adb`, `share/help/C/coyote/*.page`,
`share/applications/coyote.desktop`, and
`share/icons/hicolor/scalable/apps/coyote.svg`,
`src/coyote_cmark*.ads/.adb`, `src/coyote_cmark_c.c`,
`src/coyote_lasem*.ads/.adb`, `src/coyote_lasem_c.c`,
`src/coyote_renderer/*.ads/.adb`
---

## Historical — 2026-09-12 — Live CSM-2 event rendering and final reconciliation (superseded by PCR-105)

This historical implementation note describes the superseded `Live_Event`/
`Live_Response_Renderer` path. It is retained for chronology only; current
production uses semantic mutations, `Streaming_Response`, and the persistent
`Semantic_Response_Presenter` as recorded in the PCR-104 Stage 9 closure entry.

At `End_Text_Block`, `Conversation_Stack` calls parser `Flush`, finalizes the
live renderer, takes the typed `Snapshot`, removes the provisional subtree, and
replaces it authoritatively through `Coyote_GUI.Response_Renderer`. Native
tables/math are therefore created only at complete boundaries/final
reconciliation; malformed source remains visible, and invalid live events roll
back optimistic content. Clear, repeated finalization, format changes, and
session reset are idempotent and do not retain stale widgets.

**Verification:** Production and test development builds passed. The complete
historical development-suite checkpoint passed 934/934 with zero failed
assertions or unexpected errors. The CSM-2 parser/live/headless/GUI aggregate filter passed 32/32; the
CSM-2 GUI qualification passed 7/7, standalone live renderer 4/4,
`Conversation_Stack` 24/24, and `Coyote.GUI.Updates` 10/10. GUI qualification
ran on the available X11 display with existing GTK theme warnings only.
Provider, Plain, and RPC behavior was unchanged.

## Design Rationale

### Historical — CSM-2 Phase 10 consolidated GUI qualification (2026-09-12; superseded by PCR-105)

`Coyote_GUI_CSM2_Qualification_Tests` adds three display-gated AUnit tests for
paired CSM-2 versus semantically equivalent Markdown presentation. The fixture
checks normalized visible text and representative block order, native table
cells/geometry/alignment, terminal MathML validity and retained source,
introspectable response styles, selection/copy, deterministic response child
counts, split-delta reconciliation, and malformed completion without stale
native content. It emits an explicit `[SKIP display unavailable]` diagnostic and
returns only when neither `DISPLAY` nor `WAYLAND_DISPLAY` is available. The
checks use normalized snapshots and geometry properties, not pixel identity.

**Verification:** With the available display, the consolidated GUI qualification
passes 3/3. Existing GUI CSM-2 parity/reconciliation tests remain unchanged and
pass. GTK theme color warnings are environmental and do not affect assertions.

### Historical — CSM-2 Phase 9 version-aware persistence and replay compatibility (2026-09-12; superseded by PCR-105)

At this historical checkpoint, the response-format type distinguished
`Format_Coyote_Stream` (the then-current CSM-1 value) from
`Format_Coyote_Stream_2`. New live CSM selection in `Coyote_App` used CSM-2;
Markdown and Plain remained unchanged. Assistant JSONL
records retain the existing `format: "coyote-stream"` spelling for readability,
and CSM-2 records add integer `formatVersion: 2`. CSM-1 records remain
versionless, so old JSONL is readable without migration or reinterpretation.

Replay maps versionless `coyote-stream` to CSM-1, maps exactly version 2 to
CSM-2, and maps missing/unknown format or version metadata to Markdown. Since
the CSM-1 parser is no longer available, CSM-1 replay selects an isolated raw,
selectable source path; it is never passed to the CSM-2 parser or Markdown/cmark
table interpretation. The GUI and headless RPC response-format event carry
`formatVersion: 2` for CSM-2, while legacy events remain accepted. Replay
restores the configured live CSM-2 selection after mixed-format history.

**Verification:** Session-store tests cover CSM-2 version persistence,
versionless CSM-1 persistence, and unknown/missing fallback; history tests cover
mixed CSM-1/CSM-2/Markdown replay and live restoration; RPC tests cover the
versioned event payload. Production and test development builds pass.

### Historical — CSM-2 Phase 8 shared CSM GUI presentation (2026-09-12; superseded by PCR-105)

CSM-2 GUI responses now use `Coyote_Renderer.Incremental.Snapshot` and the
shared `Coyote_GUI.Response_Renderer` semantic backend. `Conversation_Stack`
retains exchange, step, stream, tool, and selection lifecycle; it no longer
constructs CSM-specific heading, quote, code, rule, table, or MathML widgets,
reparses explicit CSM tables as Markdown, or slices raw tag wrappers. Each
delta is processed synchronously. One provisional selectable source view is
kept for incomplete content; complete structural boundaries reconcile through
the shared renderer, and `End_Text_Block` flushes, snapshots, and authoritatively
reconciles malformed/incomplete source so no stale widgets remain. CSM table
rows/cells and alignment are consumed directly from typed semantics. Terminal
MathML is normalized to a complete `<math>` document for Lasem while original
CSM source is retained for fallback/copy.

Focused GUI parity, malformed fallback, parser, semantic, cmark, and selection
coverage pass; GTK theme warnings remain environmental.

### Historical — CSM-2 Phase 7 shared GUI response presentation (2026-09-12; superseded by Phase 8)

`Coyote_GUI.Response_Renderer` now owns shared completed-response semantic
presentation. It consumes `Coyote_Renderer.Semantics` and centralizes the
existing Markdown visual policy: Pango inline/block styles, headings, lists,
quotes, code, rules, response CSS/layout, native table grids, native MathML,
source-order packing, selectable response text, and font/zoom hooks.
`Conversation_Stack` remains responsible for exchange/step/tool lifecycle,
streaming state, selection routing, and the independent CSM parser lifecycle.
CSM snapshot presentation is migrated to this backend in Phase 8.

The completed Markdown path parses into the existing semantic document before
rendering. Native table cells and MathML are retained through the renderer's
non-owning inspection registries; heap-stable MathML elements are detached and
freed exactly once during stack clear. A presentation-only display-math
boundary fallback preserves the previous adjacent-prose Markdown behavior.

The focused GUI suite passes 25/25 after adding direct semantic response table
coverage; existing Cmark, MathML, and semantic Pango/model regressions remain
passing. Production and test development builds pass and `git diff --check` is
clean. GTK theme parsing warnings remain an environment/theme limitation.

### Historical — CSM-2 Phase 12 GUI closure evidence (PCR-101, 2026-09-12; superseded by PCR-105)

The independent CSM-2 GUI presentation is qualified through the shared
semantic-to-GTK/Pango response renderer and `Conversation_Stack` lifecycle.
Display-backed qualification passed 3/3 on `DISPLAY=:0.0` (X11; no Wayland
display), covering paired Markdown parity, normalized visible content and block
order, semantic styles, shared spacing, native table cells/alignment, terminal
MathML validity/source, selection/copy, deterministic child counts, split-delta
reconciliation, and malformed stale-widget recovery. The native
`Conversation_Stack` suite passed 24/24. GTK theme color-parser warnings were
environmental and did not affect assertions.

At that historical checkpoint, versionless CSM-1 replay was recorded as visible raw source because the CSM-1
parser is retired; it is not rendered as CSM-1 and is not reinterpreted as
Markdown. Pixel identity and clipboard retrieval are outside the contract.
Manual demonstrations assigned to other historical GUI procedures remain
pending and are not implied by this automated CSM-2 closure.

### Historical — Accepted incremental-markup decisions (2026-09-06; superseded by PCR-105)

`COYOTE_INCREMENTAL_MARKUP=1` is the opt-in flag for incremental markup.
When the flag is unset or set to `0`, the existing Markdown behavior is
preserved. `coyote`, not the model, owns format selection and the associated
metadata. When enabled, provider deltas are processed and rendered
immediately; this mode does not use timer batching.

The implemented CSM-2 path wires the independent bounded parser and shared
semantic response renderer into `Coyote_GUI.Conversation_Stack` when
`COYOTE_INCREMENTAL_MARKUP=1`. Each provider delta is processed synchronously;
complete semantic boundaries reconcile into native/selectable components,
while incomplete or malformed fragments remain visible source. CSM-2 tables
use typed explicit rows/cells, terminal Presentation MathML remains native, and
selection/copy follows the shared response policy. Markdown remains the default
path, and Plain remains unchanged. The selected response format also controls
model-facing prompt guidance: CSM-2 receives its restricted grammar
instructions, while Markdown and Plain retain the Markdown-only response
contract and do not receive the active CSM policy from auto-loaded repository
instructions. Versionless CSM-1 records remain replay compatibility input and
are shown as raw source because the CSM-1 parser is retired.

### Historical — CSM-1 focused incremental-markup implementation verification (2026-09-06)

The CSM-1 implementation is covered by focused parser, message-format,
persistence, legacy-fallback, environment-flag, and incremental
native-component lifecycle tests. The code-block test verifies literal
characters, delimiter removal, and prefix/code/suffix order; parser coverage
also verifies empty complete table, MathML, and code blocks. The complete
development suite passes 854/854 with zero failed assertions and zero
unexpected errors; the display-backed conversation-stack suite passes 26/26.
README documents the opt-in flag and restricted CSM scope.

### Historical — CSM-1 horizontal-rule extension verification (2026-09-07)

The display-backed suite now verifies split-boundary `<hr/>` and `<hr />`
recognition, native `GtkHSeparator` realization, and ordered
text-rule-text-rule-text components. The complete development suite had passed
856/856 with zero failed assertions and zero unexpected errors; the focused
parser suite had passed 14/14 and the display-backed conversation-stack suite
had passed 27/27 before the heading slice. Existing Markdown/default-off
behavior remains unchanged.

### Historical — CSM-1 heading extension verification (2026-09-07)

The display-backed suite verifies split h1/h4 headings, native selectable
heading labels, literal heading text, and text-heading-text-heading-text order.
The complete development suite passes 858/858 with zero failed assertions and
zero unexpected errors; the focused parser suite passes 15/15 and the
display-backed conversation-stack suite passes 28/28. Existing Markdown and
COYOTE_INCREMENTAL_MARKUP default-off behavior are unchanged.

### Historical — CSM-1 blockquote extension verification (2026-09-07)

The display-backed suite verifies split-boundary blockquote recognition, framed
selectable native text, literal-character preservation, and ordered
text-blockquote-text components. The complete development suite passes 862/862
with zero failed assertions and zero unexpected errors; the focused parser suite
passes 16/16 and the display-backed conversation-stack suite passes 29/29.
Existing Markdown and COYOTE_INCREMENTAL_MARKUP default-off behavior are
unchanged.

### Historical — CSM-1 replay-format compatibility verification (2026-09-07)

The GUI frontend now receives a per-assistant replay-format update through the
protected update queue. Persisted Coyote Stream messages use the incremental
stack, while legacy or missing-format messages use Markdown; the configured
live mode is restored after replay. The coordinator RPC frontend emits a
versioned `responseFormat` event so selected child-agent history retains the
same semantics. Focused replay and RPC codec tests pass; display-backed GUI
qualification remains subject to the available display.

### AUnit GUI fixture hierarchy and shutdown verification (2026-09-05)

GUI fixture packages now expose leaf AUnit `Suite` functions and are composed
under `Test_GUI_Suite`, preserving the existing display-name order. The
product-information fixture explicitly requests frontend shutdown before
 destroying its GTK windows, preventing the RPC service task from surviving
fixture scope. This dated fixture record is historical; the 919-test baseline recorded at that
point was qualified through PCR-101; it is not the current suite baseline.
display-backed GUI tests remain subject to the available display environment.

### Sandbox Profiles manager (2026-09-05, superseded)
The initial manager opened one reusable modeless co-primary window titled
`coyote : Sandbox Profiles` and established the separate quick chooser. Its
browse/edit interaction was superseded by the multi-profile draft editor
recorded below; backend path preservation and Use Profile routing remain
unchanged.

`Coyote_GUI.Sandbox_Profile_Window` is constructed on the GTK main task,
transient for the main window, and reused rather than recreated. The manager
lifecycle/name-validation tests pass; display-backed qualification of the full
manager interaction remains pending under DEM-054.

### Sandbox Profiles manager drafts (2026-09-06)
The manager now uses one always-visible editable form with a single-selection
profile list and multiple typed in-memory drafts. New and Duplicate Profile
stage changes without writing files; dirty drafts are marked in the list; Save
validates and processes all dirty drafts; Cancel reloads persisted profiles and
discards all drafts; Refresh preserves dirty drafts. Rename and Delete are not
provided by the manager. The four path-rule collections are presented in one
single-selection `GtkTreeView` backed by a three-column `GtkListStore`, with
visible Rule category and Path columns plus a hidden numeric rule key. Rows
remain grouped in category order and preserve path order. Add Path, Edit
Selected, and Remove Selected are consolidated into one bottom action row. Add
and Edit use arbitrary-text path dialogs; Add explicitly chooses the category,
preserving `~`, `.`, `./`, absolute, and missing paths. Backend compatibility
rename remains available for historical session support. Use Profile continues
to route through the selected agent's local queue or RPC channel. The focused
path-editor regression passes; full interaction remains display-gated under
DEM-054.

### Native GTK Markdown tables (2026-09-03)

Completed GFM response blocks containing tables now pass through the
GTK-independent `Coyote_Renderer.Tables` extractor. It copies table rows,
cell text, header state, column counts, and cmark alignment metadata before the
cmark tree is released, and masks table source lines with ordered placeholders.
`Coyote_GUI.Conversation_Stack` combines table and display-math placeholders so
mixed responses retain source order, removes the streaming view at completion,
and realizes tables as theme-styled native `Gtk.Grid` components with wrapping,
selectable cells and bold header markup. Retained cells receive font updates
and table state is cleared with the exchange hierarchy.

The shared `Coyote_Renderer.Markup` contract remains unchanged for SQC session
replay and text fallback. cmark column count and alignment are exposed through
scalar C shims; the alignment pointer remains confined to the C boundary.
Headless extraction tests cover metadata and line-preserving masking. Native
GUI tests cover grid/cell realization, alignment, stream replacement, and the
Markdown toggle; display-backed execution remains pending where no virtual
X11 display is available.

### Agent endpoint unification (2026-09-05)

`Coyote_App.Agent_Registry` now records an explicit `Endpoint_Kind` for every
agent node. `Register_Agent` is the common registration primitive; the retained
`Register_Root` and `Register_Child` operations are compatibility wrappers that
select `Local_Endpoint` and `RPC_Endpoint`, respectively. The GTK coordinator
uses the same generic primitive for the root and RPC handshakes for children.

Selected prompt, Stop, Pause, and Resume routing now consults the selected node's
endpoint rather than comparing its runtime identity with the literal `root`.
Local nodes use the existing prompt queue and direct session abort path; RPC
nodes continue through `Agent_RPC.Service`. Local lifecycle/status projection
uses the same endpoint classification. This keeps the root in-process while
making root and subagent nodes uniform at the registry and coordinator-routing
levels.

Focused registry coverage verifies generic local/RPC registration, child
endpoint classification, and endpoint preservation through status updates.
The production and test development builds pass. The full suite reached the
registered tests but timed out with unrelated environment/fixture failures in
recursion-limit, authentication, and SQC session/workspace tests.

### Selected-agent status bar (2026-10-18)

The GUI status bar now follows the selected virtual agent. Local root status
updates and RPC child `Status` events are cached independently by runtime agent
ID; only the selected agent's updates change the visible label. Selecting a row
restores its latest status, with lifecycle state used until an agent reports
status. A session reset clears the cache and returns the selected root to its
Ready state. A GTK regression test covers background-update isolation,
selection changes, and reset behavior.

### Selected virtual-agent controls (2026-09-01)

### Accepted virtual-agent-window amendment (2026-08-31)

The GUI coordinator presents short-lived subagents through a virtual-agent
tree rather than one top-level window per headful subagent. The tree is
implemented as a modeless `coyote : Agents` independent top-level companion
window associated with the coordinator window but not transient for it. This
allows tiling window managers to tile the Agents window normally. It is
visible by default. `View → Agents Window` toggles
its visibility; closing it hides only the support window. The main agent is the
tree root and recursively launched subagents are child virtual windows.
Selecting a live node replaces the conversation shown in the shared
conversation view and routes prompts and applicable controls to that agent,
reproducing the current multi-window "driver's seat" behavior without desktop
pollution.

The amendment is organizational only. Coordinator-launched subagents remain
short-lived `--subagent` processes: they process the initial prompt, accept
steering while active, emit the final response, and exit. Completed, aborted,
failed, or disconnected nodes remain as presentation records for review; they
do not keep a worker process alive or create a persistent interactive session.
The coordinator path now uses a headless, bidirectional local RPC frontend
for structured conversation and lifecycle events. The runtime registry, shared
conversation replay, selected-agent prompt/control routing, active control
polling, and terminal retention are implemented. Focused registry, codec,
transport, and service qualification passes; display-backed and real-provider
end-to-end qualification remain open.

### GTK IRIX alignment slice (2026-08-23)

The GTK main menu now follows the implemented desktop order `File`, `Edit`,
`View`, `Agent`, `Options`, `Help`; Preferences is under Options and Help is
rightmost. Edit provides Cut, Copy, Paste, Select All, and Deselect All. The main window and transient support/dialog windows use
application-identifying titles without lifecycle status, and lifecycle state
remains in the status area. The Help menu launches Yelp topics for Overview,
task help, Index, and Keys & Shortcuts. Product Information is an in-process
dialog with the prominent themed coyote application icon above the name,
version, and license text. Click for Help arms contextual help. Pause uses
Ctrl+Shift+P so the reserved Ctrl+P accelerator remains available for Print.
Help task entries use GTK mnemonics (`_Send a Prompt`, `_Manage Sessions`,
and `_Agent Controls`); standard Help entries also have mnemonics. F1 opens
Overview and Shift+F1 arms Click for Help.

The implementation does not claim complete IRIX conformance. F1 and Help →
Click for Help arm a question-mark pointer for the whole main window. The
next left click in a menu, prompt, control, transcript, status, or
conversation area is consumed before activation and opens area-specific help.
The GUI publishes the themed `coyote` icon identity and queues a distinct
`coyote-session-<UUID>` window role for each active session. Native desktop
session-manager command serialization remains unavailable through the GTK3
API used by this build. Conversation selection publishes plain text through
PRIMARY independently of CLIPBOARD, and a prompt middle click inserts PRIMARY
at the pointer without highlighting the result.

On the available X11 host, live checks verified the session-specific window
role, F1 Overview, transient support-window parenting, Shift+F1 contextual
help, and Escape cancellation. The light-theme warning and footer colors are
selected for measured contrast of 5.98:1 and 5.74:1 against white; the
corresponding dark-theme values are 9.96:1 and 4.57:1. The desktop entry
passes `desktop-file-validate`. AT-SPI inspection is blocked because the host
has accessibility disabled, and native session-manager restoration remains a
platform-specific follow-up.

The contextual-help mapping was verified independently for all six supported
areas. Contextual requests now map to stable Mallard topic IDs and launch the
corresponding `help:coyote/<topic>` URI in Yelp. The Help menu also exposes the
Mallard guide root, task topics, Index, keyboard shortcuts, and product
information. `Coyote_Help` locates Yelp on `PATH`, launches it detached, and
converts launch failure into a visible frontend error notice. Mallard pages
are validated with `yelp-check validate` and `yelp-check links`.

### GTK IRIX usability increment (2026-08-23)

Added an Edit menu (Cut/Copy/Paste/Select All/Deselect All) with
focus-aware prompt vs conversation behaviour. File, Agent, View, and
standard Help mnemonics are unique within each menu. Overview and Keys
open Yelp; Product Information uses `Coyote_Help.Product_Information_Text`.
Agent Stop/Pause/Resume follow `Coyote_GUI.Stop_Available` /
`Pause_Available` / `Resume_Available`. Support and tool-detail windows
close on Ctrl+W.

### Yelp/Mallard Help integration (2026-08-23)

The GTK Help menu now launches the external Yelp viewer for the Mallard
application guide. `Coyote_Help` owns URI construction, contextual area
mapping, executable detection, and detached launch. Documentation is installed
under `share/help/C/coyote/`, with `index.page` as the root and task/topic
pages for overview, prompts, sessions, controls, shortcuts, product
information, and each main-window area. Yelp is a required GUI runtime
dependency; `yelp-tools` and `itstool` are contributor-time validation and
translation dependencies. Because Yelp owns its window, Help windows are not
GTK transient children of the coyote window.

### GTK application icon search-path correction (2026-09-01)

The Product Information dialog and main window use the themed icon name
`coyote`, while GTK does not automatically search the checkout or a private
Alire prefix for the application-owned `share/icons` tree. The GUI frontend
now registers the executable-relative `$BASE/share/icons` directory with the
default GTK icon theme before creating windows. A parent-prefix fallback also
covers the nested `test/bin` layout used by display-backed tests. The existing
Product Information regression now verifies that GTK resolves `coyote` to a
source file rather than only checking the widget metadata.

### Help data-path correction (2026-08-29)

The initial implementation shipped Mallard pages in the repository but did not
make them discoverable by Yelp from the built checkout or installed binary.
`Coyote_Help.Open` now derives `$BASE/share` from the running `bin/coyote`
path, prepends it to `XDG_DATA_DIRS` when `share/help/C/coyote` exists, launches
Yelp, and restores the coyote process environment. The existing GPR `Install`
artifact declaration installs the complete `share/` tree; use `alr install` to
install under Alire's default prefix. The new Help data-directory regression
covers standard and non-standard executable layouts.

### GTK Change Model dialog filter (2026-08-22)

The Change Model dialog wraps the registry `GtkListStore` in
`GtkTreeModelFilter` + `GtkTreeModelSort` so column-header sort survives
filtering. A `GtkSearchEntry` drives `Refilter` via library-level callbacks
and package-level picker state (no `Unrestricted_Access`). Matching is a
case-insensitive substring of provider, display name, and hidden
`provider/id`, implemented as the display-free `Model_Row_Matches` helper.
The count label shows `N models` when unfiltered and `N matches` when a
query is active. Escape clears a non-empty query, then cancels the dialog.
Typeahead search is disabled so it does not fight the filter.

The picker is implemented by `Coyote_GUI.Model_Picker` and returns a typed
selection without changing agent state or persisting settings. `Models...`
enqueues `Set_Model`; Preferences invokes the same picker from its primary and
subagent model buttons, retaining draft selections until Save. The subagent
picker adds an explicit `Use default model` row that clears both persisted
subagent fields.

### GTK model-picker refresh (2026-09-22)

The shared model picker now provides an IRIX-compliant `_Refresh` pushbutton in
its search row, between the expanding search entry and the model count. The
button queues a typed `Refresh_Models` command instead of performing catalogue
work on the GTK task. `Agent_Task` performs a forced catalogue refresh and
publishes `Model_Registry_Refreshed` through the protected GTK update queue.
The picker rebuilds its existing list store on the GTK main task, preserving
its query and selected model where possible; Preferences also receives the
refreshed snapshot. The update is applied even when a different virtual agent
is selected.

### Dedicated subagent model in GTK Preferences (2026-08-08)

The Preferences dialog now provides a separate subagent model selector with a
`Use default model` fallback. The selected provider/model is carried through
the typed `Set_Preferences` queue item and persisted by the agent task without
changing the active session. `--subagent` consumes the dedicated preference;
ordinary sessions continue using the ordinary default.

### GTK completion desktop notifications (2026-08-15)

The GTK Preferences dialog now persists `completionNotifications` in
`~/.coyote/settings.json`, defaulting to enabled when absent. The existing typed
`Set_Preferences` queue item carries the value; the agent task writes it
atomically and applies the successful change to the current GUI through the
agent-to-GTK update queue. Subagents and one-shot executions remain disabled by
an independent mode gate.

A non-aborted interactive root-agent turn queues a completion update after
the final `Session_Stats_Event`. The GTK idle callback checks
`Gtk.Window.Is_Active` and calls the native `Coyote_Notify` libnotify binding
only when the window is inactive. This notification is global rather than
scoped to the selected virtual agent, so selecting a child does not hide the
signal that the root agent may need user input. Child request completion only
updates its virtual conversation. Notification-daemon absence or delivery
failure does not affect the agent session.

### Why GUI and Plain share one `Dispatch_Event` function

### GUI Preferences implementation (2026-08-06)

The GTK Preferences dialog is implemented as an `Options → Preferences...`
workflow. It edits persistent model, thinking-level, sandbox, optional
subagent-model, recursion-depth, termination-grace, completion-notification,
price-display, HTTP low-speed timeout, and ordered skill-directory defaults on
the GTK main task, then sends a typed `Set_Preferences` payload through the
protected prompt queue to
the agent task. The agent task owns settings-file persistence and reports write
success or failure through the frontend. Saving defaults does not change the
active session; the existing Agent menu controls remain the runtime override
path. New GUI sessions reload the persisted preferences before agent creation.
Save is the default dialog response, the Default model control receives initial
focus, Escape cancels, and each editable control has a GTK mnemonic association.

Automated coverage includes the typed queue round-trip, settings persistence,
and agent sandbox-default precedence tests. Display-backed DEM-033 remains
pending because no GTK display is available in this environment.

`Coyote_App.Dispatch.Dispatch_Event` is the single current function that maps
`LLM.Events.Agent_Event'Class` values to `Frontend'Class` primitives. All
the current GUI and Plain execution paths use the same dispatcher. The
alternative — per-frontend dispatch functions — would duplicate the event
→ action logic and make adding a new event type a multi-file change.
The cost is that `Dispatch_Event` must use `App_State` for side effects
(e.g. accumulating statistics) that are not part of the frontend interface.

### `Frontend'Class` interface at structured-event granularity

See `sdfs/core-agent.md` §Design Rationale for the full motivation.
In the frontend context: the `Begin_Tool` / `End_Tool` distinction exists
so the GUI can insert a box-drawing text block at `Begin_Tool` time and
replace the placeholder footer in-place when `End_Tool` arrives.  A simpler
"emit text" interface would require the GUI to buffer the tool-call content
and insert it retrospectively, which is harder to implement.

### Retired 9P connection-per-task rule (historical)

Historical note: each former Acme task accessed the 9P VFS through its own `Nine_P.Client.Fs`
connection (`Ns_Mount ("acme")` or `Ns_Mount ("plumb")`). The rule is enforced
by the type system: `Fs` is `limited` and cannot be shared or copied. This
avoids cross-task I/O interleaving, which would corrupt 9P message framing.

### Retired Acme addr→data write pair serialisation (historical)

Writing text to an acme window body requires two sequential 9P writes:
(1) write to `/N/addr` to set the insertion point, (2) write to `/N/data`
to insert the text. If two tasks interleave these writes, the wrong task's
text is inserted at the wrong position. The `Addr_Mutex` protected object
inside `Acme.Window.Win` serialises the addr→data pair within one window
across the `Agent_Task` and `Acme_Event_Task`. Each task holds its own `Fs`
but shares the `Win` object (which contains the mutex).

### GTK event-loop separation via `Coyote_GUI.Updates`

The GTK event loop and the agent loop run in separate tasks. The
`Coyote_GUI.Updates` bounded queue (8192 items) decouples them: the agent
task enqueues update records; a GLib idle callback drains the queue on the
GTK thread. Enqueue applies backpressure when the queue is full rather than
dropping an update; shutdown closes the queue and releases blocked producers.
The idle callback is registered on demand when the update queue transitions
from empty to non-empty and fires until the queue is empty.

Each GUI text stream also owns a stateful UTF-8 decoder. It retains incomplete
multibyte suffixes across update records and emits U+FFFD only for malformed
bytes or an incomplete sequence at stream end. This applies independently to
assistant text and thinking output.

### Thinking-text buffering and collapsing (PCR-022)

SSE streaming from LLM providers delivers thinking tokens as short chunks with
leading/trailing newlines and internal line breaks. Naive per-chunk rendering
produced illegible fragmented output. The solution: each frontend buffers all
thinking deltas between `Begin_Thinking` and `End_Thinking` events, then
collapses them to flowing prose on flush.

**Implementation:** `Coyote_App.Utils.Collapse_Thinking_Delta` (pure function)
replaces single `\n`/`\r` with spaces, preserves `\n\n` as paragraph breaks,
and trims leading/trailing whitespace. The GUI and Plain frontends apply the
same pattern: buffer during accumulation, collapse and emit once on `End_Thinking`.

**Rationale:** Display layer owns rendering semantics. Providers remain
wire-format-neutral. Buffering occurs in the frontend, not the provider or
dispatch layer, keeping concerns isolated.

**Test coverage:** The current frontend and application tests exercise thinking
delta dispatch and buffer-management semantics. The former dedicated dispatch
fixture was removed with PCR-090.

### PCR-044 session sandbox synchronization (2026-08-04)

The GUI agent task keeps sandbox state synchronized at the frontend boundary; the Plain runner applies the same rules synchronously.
boundary. After agent creation, new-session creation, and session switching,
they copy `LLM.Agent.Current_Sandbox` into the frontend-local state and
`App_State`, then republish `COYOTE_SANDBOX_PROFILE` before bootstrap or the
next tool call. Session-info events query the agent directly, avoiding stale
frontend-local values. A resumed or switched session with no `sandboxProfile`
field therefore clears the displayed profile as well as the agent and child
process state.

**Test status:** The agent and session-store portions are covered by the PCR-044
AUnit regressions. End-to-end frontend and child-process behavior remains in
manual qualification demonstrations DEM-031 and DEM-032.

### PCR-046 GUI status sandbox display (2026-08-06)

The shared `Coyote_App.Dispatch.Format_Status` formatter now includes the
active `App_State.Current_Sandbox` profile. The GUI local status-label
helpers return only the lifecycle state, preventing duplicate profile suffixes
when explicit menu updates refresh the status. Added formatter and dispatch
regressions; the complete AUnit suite passes with 825 tests.


### Historical — legacy GTK renderer implementation notes

### Historical — Drawing_Area-based virtualized rendering (2026-07-31)

The conversation view was migrated from `GtkTextView`/`GtkTextBuffer` to a
`Gtk.Drawing_Area` with Cairo + Pango rendering (`Coyote_GUI.Conversation`).
The primary motivation was resize performance: `GtkTextView` reflows the entire
document on every width change, which becomes unusably slow with large
conversation buffers.  The Drawing_Area renders only visible lines, giving
acme-like O(visible) resize cost regardless of document size.

**Revision — GtkLayout for native GtkScrollable support (2026-07-31):**
The `Gtk.Drawing_Area` does not implement the `GtkScrollable` interface.
`GtkScrolledWindow` wraps a non-scrollable child in a `GtkViewport` that
translates the entire widget surface by `(-scroll_value)`.  The virtualized
renderer draws content at widget-relative offsets (0..viewport_height),
so content drawn at Y=0 ends up at viewport Y=scroll_value after the
viewport translation — scrolled entirely off-screen.  The fix: replace
`Gtk.Drawing_Area` with `Gtk.Layout`, which natively implements
`GtkScrollable`.  `GtkLayout` has a bin window that GTK repositions at
`(-scroll_x, -scroll_y)` rather than translating the whole widget, so the
`draw` callback's Cairo coordinates remain viewport-relative.  The
`Recompute_Vis_Lines` procedure now calls `Layout_W.Set_Size (Width,
Doc_Height)` to tell GTK the total scrollable extent; the adjustments are
shared automatically.  No document-sized surface allocation — the widget
stays viewport-sized.  Visual-line counts are cached per logical line, and
in-place streaming mutations invalidate the affected line so the canvas
height expands as wrapping changes.

**Trade-offs:**
- Markdown rendering is implemented via `Render_Markdown_Block` in
  `Coyote_GUI.Conversation`.  When enabled (default), `End_Text_Block`
  parses GFM through `Coyote_Cmark` and emits styled `Logical_Line`
  entries with block-level `Line_Style` values and inline Pango markup
  (`Has_Markup = True`).  Tables render as box-drawing ASCII art.
  Nested list markers receive two leading spaces for each level below the
  top-level list, and ordered lists preserve their declared starting ordinal.
  Selection copy strips markup tags for plain-text clipboard output.
- Selection, copy-to-clipboard, tool-click detail windows, action strips,
  thinking blocks, notices, and turn footers are all supported.
- The obsolete `Coyote_GUI.Buffer` package was removed; `Coyote_Renderer.Markup` is the maintained shared converter.

### Native GTK conversation presentation (qualified 2026-08-31)

`Coyote_GUI.Conversation_Stack` is now the sole GTK conversation renderer. The
frontend constructs it unconditionally and routes every conversation update,
selection operation, clear operation, font update, zoom event, and auto-scroll
operation directly to the stack. The runtime `COYOTE_NATIVE_STACK` switch and
the retired custom canvas have been removed.

The qualified native presentation provides one outer scroller, exchange and
step frames, streaming and completed Markdown response widgets, localized
Lasem-backed display MathML with selectable fallback, local selection/PRIMARY,
responsive native tool cards, retained Details payloads, focusable Fork
controls, live/replay parity, and session-reset callback invalidation.

| Capability | Native stack | Plain | SQC replay |
|---|---|---|---|
| GFM Markdown response content | Qualified | Plain text | Implemented |
| Markdown toggle and zoom | Qualified | N/A | N/A |
| Display MathML and fallback | Qualified | Plain text | Separate |
| Live/replay native hierarchy | Qualified | N/A | Replay model |
| Large-history behavior | Qualified | N/A | Separate |

### `Coyote_Lasem` binding

`Coyote_Lasem` wraps the locally installed Lasem 0.6 library through
`coyote_lasem_c.c`. The C shim converts Lasem `GError` values to allocated
messages and releases the document/view GObjects before returning. It parses
Presentation MathML with `lsm_dom_document_new_from_memory`; the primary GUI
renderer retains the original delimiter-wrapped source in the `Display_Math`
logical line for display and selection, while Lasem receives only the inner
MathML document. Inline math and the legacy shared Pango renderer remain
outside this increment. MathML element whitelisting is deferred until a
concrete compatibility problem is observed.
### Historical — `Coyote_Cmark` C shim for enum resolution

libcmark-gfm exposes `cmark_node_type`, `cmark_list_type`, and
`cmark_event_type` as C enum values. These are resolved once at Ada package
elaboration time by calling the C shim getter functions
(`cmark_shim_node_paragraph()`, etc.) and storing the results in integer
variables. All GUI comparisons use these stored integers.
This means the Ada code is correct regardless of which installed version of
libcmark-gfm is used — it never assumes a specific numeric value.

### Historical — System font integration (2026-07-30)

The GUI frontend reads the system default proportional font from
`Gtk.Settings.Get_Default` (`gtk-font-name`) at startup
(`Init_System_Font`).  The conversation view, prompt `GtkTextView`, and
status bar all use this family and size as their baseline (zoom level 0).
Zoom adjusts ±1 pt from the system baseline. `Coyote_GUI.Conversation_Stack`
propagates the effective font description to native text and math widgets.
Display math is remeasured and rendered through the Lasem resolution scale at
the same factor.  The SQC
tool-detail window
reads the same GTK setting lazily (`Ensure_System_Font_Init`) and applies
the point size to its monospace `GtkTextView` widgets while using the
generic `"monospace"` family name, which Pango resolves to the users
configured monospace font.

### GUI top-level region separation (2026-08-30)

The native GTK main window now makes the three primary regions explicit. The
conversation scroller remains the sole expanding work area. A horizontal
`Gtk.Separator` separates it from a prompt control box with four pixels of
internal border spacing; a second separator divides that control area from a
four-pixel padded status box. The status box retains its outer vertical layout
and contains an inner horizontal box with the lifecycle label and a fixed-width
context-window progress indicator. Typed context updates cross the existing
protected queue and are applied only on the GTK main task; session reset clears
the indicator. This follows the IRIX work-area/control-area/status-area
grouping without adding nested scrolling or changing prompt and status
behavior. The structural regression `Coyote.GUI layout and shutdown lifecycle`
verifies the widget order, configured borders, inner orientation, and initial
progress state. Display-backed human review remains required to confirm the
indicator's sizing and theme contrast.

### Historical — GUI visual spacing and layout

The initial GUI conversation view felt cramped — content blocks ran into
each other with no vertical rhythm.  The following changes were applied to
create visual separation between distinct content regions:

**Turn separators:** `Append_Turn_Footer` had been a no-op in the GUI
frontend (the retired Acme frontend rendered a turn footer with fork tokens, which
are not meaningful in a GTK window).  It now inserts a dim horizontal rule
(60 × `UC_HORIZ` in the `footer` tag, grey `#888888`) with blank lines
above and below, giving each turn a clear visual boundary.

**Inter-block breathing room:** Blank lines (`LF LF`) are now emitted at
every content-section transition:
- `End_Text_Block` — blank line after assistant text
- `End_Thinking` — blank line after thinking blocks
- `Begin_Tool` — blank line before tool-call text block
- `Append_Notice` — blank line before notice text

**Tool-call box-drawing text blocks (2026-07-30; revised 2026-08-04):**
The live conversation renderer originally used plain box-drawing text blocks.
This remains the text content for selection and copying, but the visual layer
now draws graphical cards around those rows.

**Graphical tool cards (2026-08-05):**
The native `Coyote_GUI.Conversation_Stack` presents tool calls as native
frames with status labels, selectable argument fields, retained detail payloads,
and focusable Details buttons. Completed cards use native GTK state and do not
require a custom canvas or coordinate-based hit testing.


**Markdown rendering improvements** (in `Coyote_Renderer.Markup`):
- *Headings* sized by level: `<span size="larger">` for h1–2,
  `<span size="medium">` for h3–4, plain bold for h5–6; each preceded by
  `LF` and followed by `LF LF`.
- *Paragraphs* now separated by `LF LF` (blank line) instead of `LF`.
- *Code blocks* wrapped in `<span background="#f4f4f4"><tt>…</tt></span>`
  with a leading `LF` for visual distinction.
- *Blockquotes* prefixed with `UC_BOX_V` (`╎`) and rendered with a single
  `<span alpha="50%" font_style="italic">` instead of nested tags; opened
  with `LF` and closed with `LF LF`.

---
**Conversation view margins** increased from 8/6 px to 16/12 px
(left/right 8→16, top/bottom 6→12) in `Coyote_App.Frontend.GUI.Create`.

### Context-local GTK mnemonic validation (2026-09-06)

`Coyote_GUI.Mnemonics` extracts GTK underscore mnemonics, normalizes keys
case-insensitively, and rejects duplicate keys within a menu or dialog
registry. The main File, Edit, Options, Agent, Thinking Level, View, and Help
menus and the Sandbox Profiles menus reserve their labels while constructing
GTK items. The Preferences dialog reserves all labels and action buttons in
one dialog-local registry. Existing collisions were corrected: Agent Session
Stats uses `I`, Sandbox File Cancel uses `L`, and Preferences labels/actions
use distinct keys. Repeated dynamic tool-card controls remain unmarked.
The unit tests cover extraction, escaped underscores, duplicate rejection, and
separate-context reuse.

### Menu keyboard accelerators (2026-09-05, REQ-CORE-132)

The main GTK window attaches visible primary accelerators through one
`Gtk_Accel_Group`: Ctrl+N (New Window), Ctrl+Shift+N (New Session), Ctrl+O
(Open Session), Ctrl+Q (Exit), Ctrl+X/C/V/A (Cut, Copy, Paste, Select All),
Ctrl+Shift+D (Deselect All), Ctrl+, (Preferences), Ctrl+Return (Send), Ctrl+L
(Clear Conversation), Escape (Stop), Ctrl+Shift+P (Pause), Ctrl+R (Resume),
Ctrl+M (Models), Ctrl+1 through Ctrl+6 (Thinking Level: Off through X-High),
Ctrl+Shift+S (Sandbox Profile), Ctrl+Shift+C (Compact Context), Ctrl+Shift+I
(Session Stats), Ctrl+Shift+M (Render Markdown), Ctrl+Shift+A (Auto-scroll),
Ctrl+F (Find), and Ctrl++/Ctrl+-/Ctrl+0 (Zoom In/Out/Reset).

These entries use `Accel_Visible`, so GTK renders their shortcut labels. Every
menu and menu entry also has a mnemonic where GTK supports one. Informational
Help entries have mnemonics but do not require independent accelerators.
The separate conversation context-menu Copy item and Preferences dialog
combo-box choices are outside this main-menu accelerator set.

The zoom shortcuts remain proper GTK accelerators rather than raw window
key handling; the top-level key-press callback remains a no-op.

### Menu keyboard accelerators (2026-07-30)

All frequently used menu items now carry GTK `Gtk_Accel_Group` accelerator
shortcuts with `Accel_Visible` so labels render in menu text.  The accel
group is created in `Coyote_App.Frontend.GUI.Create` and attached to the
main `GtkWindow`.  Nine menu items that previously used a shared `Item`
local variable were promoted to dedicated named variables so each could
hold its own `Add_Accelerator` call.

The zoom shortcuts (Ctrl++/Ctrl+-/Ctrl+0) were previously implemented as a
raw `On_Window_Key_Press` event handler on the top-level window, which
shadowed the menu items without showing labels.  They are now proper
accelerators; the key-press handler is reduced to a no-op.

### Historical — Ctrl+mouse-wheel zoom (2026-08-15, REQ-CORE-125)

Ctrl+wheel over the native conversation view now zooms. The frontend
connects the scroll callback to the native stack's scrollable widget.  With
Ctrl held, wheel up/down steps the zoom level and calls `Apply_Zoom`;
smooth-scroll (touchpad) deltas are accumulated in persistent frontend
state until they reach one wheel notch (±1.0).  Ctrl+wheel events are
always consumed (`return True`) so the viewport never scrolls mid-zoom;
plain wheel events return `False` and fall through to the scrolled
window.

Zoom arithmetic is factored into the new pure-logic package
`Coyote_GUI.Zoom` (`Zoom_Step_Pt`, `Min_Size_Pt`/`Max_Size_Pt`,
`Effective_Size_Pt`, `Clamped_Base_Pt`, `Step_Zoom`).  `Step_Zoom`
advances the level by the requested number of steps, then walks back out
of the clamp plateau so the level never grows unboundedly behind a pinned
font size (this also makes zoom-out immediately responsive after a large
zoom-in).  It reports `Changed := False` when the effective size did not
move, letting callers skip the expensive `Apply_Zoom` redraw at the
bounds.  All three menu handlers and the wheel handler share this policy;
`Apply_Zoom` itself is unchanged apart from delegating size computation
to `Coyote_GUI.Zoom`.

The package is display-independent and unit-tested by
`coyote_gui_zoom_tests.adb` (12 tests, no GTK display required).

**Shortcut assignments:**

| Menu | Item | Shortcut |
|---|---|---|
| File | New Window | Ctrl+N |
| File | New Session | Ctrl+Shift+N |
| File | Open Session… | Ctrl+O |
| File | Exit | Ctrl+Q |
| Agent | Stop | Escape |
| Agent | Pause | Ctrl+Shift+P |
| Agent | Resume | Ctrl+R |
| Agent | Change Model… | Ctrl+M |
| Agent | Compact Context | Ctrl+Shift+C |
| View | Zoom In | Ctrl++ |
| View | Zoom Out | Ctrl+- |
| View | Reset Zoom | Ctrl+0 |

The `Gdk.Types.Control_Mask or Gdk.Types.Shift_Mask` expressions for
Ctrl+Shift+C and Ctrl+Shift+N require a `use type Gdk.Types.Gdk_Modifier_Type`
clause at the package-body level because the `or` operator on the modular
type is not directly visible.  (Previously a local `use type` block was used
for Ctrl+Shift+C alone; it was promoted to file scope when Ctrl+Shift+N was
added.)

### Auto-scroll toggle (2026-07-30)

The conversation view includes an explicit `View → Auto-scroll` check menu
item, enabled by default.  When checked, the viewport automatically snaps to
the bottom whenever new content arrives (driven by the
`GtkAdjustment::changed` signal).  When unchecked, the viewport stays
wherever the user has scrolled — there is no automatic detection or override
of user-initiated scrolling.

This toggle replaces the earlier "follow mode" implementation, which used a
`Programmatic_Scroll_Count : Natural` counter with `::value-changed`
auto-detection to distinguish user from programmatic scroll events, along
with a "↓ New output" scroll-to-bottom button.  That design had inherent
complexity from the counter guard (needed to work around GTK's
delete-then-reinsert double-signal pattern in `End_Text_Block`) and did not
let the user explicitly control the behaviour.
---

## Key Constraints

- All GTK widget operations must execute on the main Ada task (the GTK main
  loop task). Ada tasks other than the main task must not call any GTK function
  directly; they communicate via `Coyote_GUI.Updates`.
- `Read_Prompt` is owned by the active GUI or Plain frontend and uses the
  typed prompt queue or standard input; no external frontend event task or
  9P file handle is part of the current architecture.
- GTK widget operations remain confined to the GTK main task; the Plain
  frontend remains synchronous and headless.

---

## Unit Test Coverage Notes

- `Coyote_GUI.Tool_Detail_Window`: compiled and linked into the main GUI.
  Implemented redesign: independent render-time snapshots in a modeless co-primary
  transient `coyote : Tool Call Details` window. The accepted contract specifies
  compact fixed selectable metadata, one-line ellipsized long values with
  complete selectable/copyable values and tooltips, File/Edit/Help menus, stationary
  Close and Help actions, and a vertical `Gtk.Paned` without an outer scroller.
  The arguments pane contains one scrollable read-only monospace view for all
  labelled decoded arguments; the result pane contains one scrollable
  read-only monospace result view or image presentation. Hidden-argument
  filtering, image fallback, status meaning, keyboard behavior, and snapshot/no
  session-reread behavior are preserved. Five dedicated display-backed tests
  passed under Xvfb for structure/default/minimum sizing, independent scrolling,
  remapping and resizing, full metadata clipboard selection, independent and
  running snapshots, argument formatting/filtering, image rendering/fallback.
  **Historical verification (2026-10-21):** Full suite: 982/982. This count is
  superseded by the current 990/990 PCR-114 baseline above. DEM-041 desktop,
  theme/font, and physical keyboard qualification remains manual.
- `Coyote_Lasem`: covered by five AUnit tests for MathML fraction and matrix
  measurement, zoom scaling, relation entities, and invalid MathML error
  handling.  `Coyote_Renderer.MathML` adds headless extraction tests protecting
  fenced and indented code, preserving source, and preserving unmatched
  delimiters. `Coyote_GUI.Conversation_Stack` has 17 native presentation tests
  covering realization, Markdown, MathML, step lifecycle, tool flow, selection,
  reset, and zoom propagation.
- `Coyote_Cmark`: covered by AUnit tests — parse round-trips for each GFM
  node type; extension handling; null-safety of `cmark_shim_get_literal`.
- `Coyote_Help`: covered by display-independent AUnit tests for root/topic URI
  construction, contextual-area mapping, and Yelp executable detection.
  Mallard syntax and cross-page links are checked with `yelp-check`.
- Acme/Nine_P integration tests were removed with PCR-090; no active coverage remains.

---

## Open Questions / Future Work

### Historical PCR-021 — Acme session-loading frontend selection (2026-06-07)

**Problem:**  Button-3 on a `coyote-session+UUID` token in the acme Sessions
window spawned `coyote --session UUID` via the plumber, which inherited
`$DISPLAY` but not `$winid`, so the child process selected the GUI frontend
instead of opening a new acme window.

**Fix:**  Two complementary mechanisms:
1. `--frontend acme|gui|plain` CLI flag that overrides all automatic
   detection.  The plumb rule for session tokens now uses `--frontend acme`.
2. `COYOTE_FRONTEND=acme` environment-variable propagation when the Acme
   frontend is selected (symmetric with `COYOTE_FRONTEND=gui` for GUI).


- The GUI frontend currently uses a `GtkTextView` for the prompt input area.
  A multi-line `GtkSourceView` with syntax highlighting would improve the
  editing experience for long prompts, but adds a dependency on `gtksourceview`.
- Native-stack qualification is complete. Future frontend work is limited to
  independent prompt-editing improvements and maintenance.

### Historical — variable-height block layout (2026-08-15)

`Coyote_GUI.Conversation` no longer places every logical line on a uniform
`Line_Height_Px` grid.  Each `Logical_Line` caches a real `Pixel_Height`
from Pango (`Get_Pixel_Size`) or Lasem.  Document height is the sum of
those heights; `On_Draw` and `Hit_Test` walk pixel boxes rather than
`visual_line_index × Line_Height_Px`.  Headings wrap their already-escaped
inline markup in a bold / sized `<span>` so they measure and draw taller
than body text.  Display math keeps its Lasem measurement instead of being
rounded up to the next body-line multiple.  Wrapped-line selection uses
`Index_To_Pos` rectangles for the start and end glyphs rather than a
single `Line_Height_Px` slab.

`Line_Height_Px` remains the body-text metric (fallback for empty blocks,
zoom baseline, and `Vis_Count` denominator for tests).  The public
streaming API is unchanged.

### PCR-058 — Tool-detail argument sizing (2026-08-15)

The GTK tool-call detail window previously assigned fixed 76 px or 110 px
minimum heights to every argument text view. The implementation now estimates
height from explicit and conservatively estimated wrapped lines, clamps it to
30–120 px, suppresses empty raw argument views, and makes the result view the
expanding child. Display-backed qualification remains manual.

### PCR-057 — Upward drag-select invisible (2026-08-15)

**Problem:** Click-drag downward highlighted text, but an upward or
leftward drag painted nothing.  `On_Draw` and clipboard extraction treated
`Sel_Start_*` as the earlier endpoint, while motion only updated
`Sel_End_*`.  Button-release swapped the pair but never queued a redraw.

**Fix:** `Ordered_Selection` returns the stored endpoints in document
order.  Highlight drawing and clipboard extraction use that ordered pair
during the drag.  Button-release writes the ordered pair back and calls
`Queue_Draw`.

### Keyboard-driven GUI and accessibility (2026-08-23)

When a conversation text view has focus, the outer conversation viewport
implements vi-style navigation: `j`/`k` move by one body line, `g` moves to
the top, `G`/Shift+`g` moves to the bottom, and Ctrl+D/Ctrl+U moves by one
page. Native wheel scrolling remains available. Prompt editing, the agents
tree, list dialogs, and other controls retain native key handling. The pure
`Coyote_GUI.Navigation` package clamps movement to the adjustment bounds and
is unit tested.

Native tool cards and fork action strips participate in GTK traversal. Enter,
keypad Enter, or Space activates the focused native control. Escape cancels
armed contextual Help; otherwise the main-window Escape accelerator performs
Stop. Support windows close or hide on Escape.

The prompt queue now reports whether an enqueue was accepted. Prompt text is
cleared only after acceptance, and full-queue rejection leaves the text intact
and emits a visible notice. GUI stats and conversation clearing are marshalled
through the GTK update queue. The session reference used by Stop is protected.

The GUI exposes explicit Send and Clear Conversation actions and renames the
model action to Models, with visible accelerators. Send and Stop buttons have
text labels as well as icons. Normal windows focus the prompt on startup;
Open Session, Sandbox Profile, Preferences, and model dialogs establish
initial keyboard focus explicitly.

Native GTK conversation components expose selectable text, labels, and
focusable actions through GTK accessibility. The native stack provides local selection, focusable actions, and GTK
accessibility. Display-backed AT-SPI qualification and full color-contrast
measurement remain independent GUI work.

Automated coverage added three navigation-policy tests, two prompt-queue
acceptance/overflow tests, and conversation focus-cycle tests.

### Live Session Stats support window (2026-08-23, REQ-CORE-113d)

The GTK `Agent → Session Stats` action now owns one reusable modeless support
window, titled `coyote : Session Stats` and transient for the main window.
`Coyote_GUI.Session_Stats_Window` renders selectable read-only values in
Session, Last Turn, and Session Totals frames, uses the GTK desktop font
family and size, places the report in a vertical scrolled area, and provides
both a visible Close button and Ctrl+W.  Repeated activations present the
same window instead of creating duplicate snapshots.

The agent-to-GTK update record carries a typed `Session_Stats_Record`; the
GTK idle callback updates the visible labels in place.  `Clear_Stats` is a
separate update kind used after new-session and session-switch resets, so an
old session's report cannot remain visible.  Ordinary Clear Conversation
leaves session statistics unchanged.

The support-window package retains the latest typed snapshot even before its
first display, and clears that snapshot with the report.  Snapshot retention,
clear behavior, and idempotent construction are covered by three AUnit tests;
the construction test is display-backed and the other two are display
independent.

### Historical — Visible per-step frame amendment (2026-08-25)

The native stack now distinguishes the exchange container from the assistant/tool
steps inside it. The submitted request remains an exchange-level native text
component. The first assistant thinking, response, or tool operation lazily
creates a titled visible `Gtk.Frame` with an inner vertical `Gtk.Box`. Thinking,
assistant response blocks, nested tool-card frames, and the corresponding step or
final footer and fork action are packed into that step box. The frame closes after
the footer's fork action; subsequent assistant/tool content creates a new step
frame. `Complete_Request` closes the enclosing exchange and preserves the partial
step on abort or error.

This is implemented privately by `Coyote_GUI.Conversation_Stack` using
`Step_Frame`, `Step_Box`, `Step_Frames`, `Step_Open`, and `Footer_Pending`. Replay
now emits step footer/fork boundaries for persisted assistant messages with
`stopReason` `toolUse`, so replay can construct the same step hierarchy as live
rendering. The native stack is now the sole GTK conversation presentation. The
historical fallback and runtime selection flag were removed after qualification.

### Historical — native component-stack migration record (2026-08-24, PCR-073)

The approved target for the next GUI build is a native component stack rather
than the current single `Gtk.Layout` canvas. One `Exchange_View` represents one
submitted request and its complete agent response, bounded by the final turn
footer. Each exchange is a vertical GTK container stacked in one outer
vertical `Gtk.Scrolled_Window`/`Gtk.Box` host.

The exchange contains separate graphic elements for the user request,
thinking blocks, assistant response blocks, tool calls, step and final footers,
fork actions, notices, and display math. Text-bearing elements use native
read-only `Gtk.Text_View`/`Gtk.Text_Buffer` widgets with local selection where
applicable. Native tool cards use a titled `Gtk.Frame` containing native labels and a
`Gtk.Grid` of top-level argument fields
showing the tool name, individually selectable top-level argument-field labels, and
textual running or terminal status. They do not show raw
argument JSON, full results, or image result content. Each card has a focusable
`View Details` pushbutton that opens a captured `coyote : Tool Call Details`
snapshot; active snapshots show invocation metadata, arguments, and `Running`,
while completed snapshots add the captured result. Math remains a localized
Lasem-backed child widget or cached image with
readable source/fallback content.

The native stack is the qualified implementation baseline. Its
Markdown, UTF-8, thinking, tool-ID, and MathML logic uses
`Coyote_Renderer.Markup`. The
`Coyote_Renderer.Markup` provides the shared GFM-to-Pango conversion used by
both the native conversation stack and GTK session replay.

An exchange remains open across multiple assistant/tool steps. Intermediate
step footers remain inside the exchange; only the final turn footer completes
it. Tool cards are updated by `Tool_Id`, so starts-before-completions and
multiple tool steps do not depend on visual order. Abort and error termination
preserve partial content and mark the exchange terminal without inventing a
normal completion footer.

Selection is intentionally local to one semantic component. The GUI does not
require a range spanning assistant text, thinking, tools, footers, or exchanges.
When the prompt has focus, Copy and Select All target the prompt; otherwise
conversation commands resolve the focused conversation text view, then a
retained conversation selection, then the active response view. CLIPBOARD and
PRIMARY remain independent. This removes the previous global selection/
hit-testing model as a migration requirement.

The presentation interface must gain an explicit request-start operation, an
explicit distinction between step and final footers, and an exchange-completion
state. Prompt echoes must not be overloaded as generic notices for determining
exchange boundaries. Live and replayed sessions must construct equivalent
hierarchies. All widget mutation remains on the GTK main task through the
existing `Coyote_GUI.Updates` queue.

The initial realization strategy is one native GTK hierarchy per exchange in a
vertical `Gtk.Box`; no component creates a nested scrolling region for ordinary
content. Text and thinking deltas update existing widgets rather than creating
widgets per token. If large histories make full realization unacceptable,
qualification may select lazy realization or retain the current renderer as a
large-history fallback.

The qualified implementation is present in
`Coyote_GUI.Conversation_Stack`. It realizes one outer vertical scrolled window,
one exchange container per request, native selectable text views for request,
thinking, and response content, native focusable fork controls, structured native
tool-card labels, retained `Tool_Info` payloads, and `View Details` buttons that
are enabled when the card starts. Active cards open captured, non-live detail
snapshots showing invocation metadata, arguments, and `Running`; completed
cards add the captured result. Completed responses with standalone display math
are realized as ordered native text views and Lasem-backed
`Coyote_GUI.Math_Element` widgets; invalid expressions retain selectable source
fallback. The cmark-backed `Coyote_Renderer.MathML` extractor protects code-block
ranges before masking display math. The native stack is constructed unconditionally and is the sole GTK
conversation presentation. The four native MathML tests and parser-safety
regressions are registered. Production and test development builds succeed;
native qualification is closed under DEM-042 through DEM-048. DEM-047
live/replay Markdown parity was accepted by the user on 2026-08-28.
The native footer presentation was refined to use a semantic `Step N summary`
or `Turn summary` heading above the existing non-selectable metadata label. The
footer keeps its native separator and Fork pushbutton, but no longer adds a
second padded/recessed treatment inside the required visible step frame. This
is a GUI-only presentation change; footer transport, Plain output, replay
semantics, and the typed step/final distinction remain unchanged.

The separately named `Exchange_View`, `Text_Element`, `Tool_Card`,
`Math_Element`, and `Footer_Element` abstractions remain private to
`Conversation_Stack`; no separate compilation units are required for the
qualified implementation. Native footers now use a GTK separator, a
non-selectable summary label, and a right-aligned action row with a stable
`Fork` pushbutton. The button captures UUID/turn/step data and invokes the
registered GUI fork handler; normal completion does not add a duplicate
standalone status widget. The typed summary travels separately from the
formatted text through the GUI update queue, so native rendering does not parse
frontend display text. Plain output remains unchanged. Native qualification covers 100, 500, and
2,000 exchanges; streaming first-token latency; widget count and memory; resize
and zoom; auto-scroll; local selection and PRIMARY; tool-card activation;
clear/session-switch callback invalidation; replay/live parity; and keyboard
focus traversal.

### Historical — responsive native tool-card flow (2026-08-30, PCR-089)

Native tool cards in `Coyote_GUI.Conversation_Stack` are now grouped per
assistant/tool step in a non-homogeneous horizontal `Gtk.Flow_Box`. The flow
uses four-pixel row and column spacing and inserts cards in event order, so
multiple natural-width cards can share a row and automatically wrap when the
available step width changes. The flow is created lazily on the first tool card
of a step and is discarded with the active step; footers and fork actions remain
below it in the vertical step box. Stable `Tool_Id` updates, retained details,
callbacks, replay parity, and the single outer scroller are unchanged.

Added the `Coyote.GUI.Conversation_Stack uses responsive tool flow` regression,
which verifies the flow host, variable-width configuration, spacing, child
count, and insertion order. Production/test development builds and the full
941-test suite pass. Display-backed multi-column placement and narrow-window
reflow remain pending under DEM-043.

### Physical Fork and New Window processes (2026-09-02)

The native GTK `Fork` action now creates the durable branch through
`Session_Lister.Fork_Session` and launches it as an independent physical GUI
process using the active executable, explicit `--frontend gui`,
`--physical-window`, the forked `--session` UUID, the target working directory,
and a `Fork @ turn[/step]` window label. `File → New Window` uses the same
physical launch mode without a session argument. Neither path uses
`--subagent`, so neither path is registered as a coordinator virtual agent or
subject to the short-lived one-shot lifecycle. The entry point clears inherited
coordinator and session-lineage variables for these children. Fork-copy failures
are reported through the originating GUI's notice path; detached-spawn callers
now receive and handle initial process-creation status. The existing native
button and session-copy tests pass; display-backed two-window qualification
remains required.

### GTK recursion-depth preference (2026-08-29)

The GTK Preferences dialog now exposes the persistent maximum subagent
recursion depth alongside model, thinking, sandbox, subagent-model, and
completion-notification defaults. The value is carried through the typed
`Set_Preferences` queue item and saved by the agent task as
`maxRecursionDepth`; enforcement remains in the executable entry point before
frontend and session startup. Queue and settings persistence regressions cover
non-default and zero values.

### Historical — GTK footer-summary propagation correction (2026-08-25)

The GUI frontend now preserves the typed footer summary in `Update.Text2` and
passes it to the native conversation stack. The native stack renders the typed footer summary through its native
status row while retaining the update-queue payload round trip. Added
regressions cover the queue payload and native summary visibility.

### Configurable skill directories in GTK Preferences (2026-08-29)

The GTK `Options → Preferences...` dialog now edits additional skill roots with
a single-selection scrollable list. `Add Directory...` opens a folder chooser;
`Remove Selected`, `Move Up`, and `Move Down` are explicit keyboard-accessible
actions. These four actions use GTK mnemonic buttons (`Alt+A`, `Alt+R`, `Alt+U`,
and `Alt+D`). The pending ordered vector travels through the typed
`Set_Preferences` queue item; the agent task persists it as `skillPaths` without
changing the active session. The dialog default size was increased to provide
room for the resizable directory list. Queue, settings, and skill-discovery
regressions cover the transport and persistence behavior; display-backed
interaction remains part of the Preferences qualification procedure DEM-033.
The main Send and Stop controls, support-window actions, and static SQC action
controls likewise expose context-appropriate GTK mnemonics. Repeated dynamic
tool-card buttons remain unmarked to avoid ambiguous mnemonic groups.

### GTK model-picker price display (2026-08-30, PCR-087)

The GTK Preferences dialog now persists `priceDisplay` as `"si"` or `"db"`.
The Change Model picker reads this preference when opened, formats positive
prices in dB from their true $/tok values (`10 × log10 (p / 1,000,000)` for
stored $/MTok `p`) when selected, and updates the column headers accordingly.
Zero-valued cells display `free`; negative values are blank. Raw prices remain
the sort keys because the logarithm is monotonic for positive values. SI
prefixes remain the default.

### GUI application shutdown correction (2026-08-30, PCR-088)

The GTK window-manager close and File → Exit callbacks now share the
`Request_Shutdown` operation. It requests agent cancellation through the
registered session reference, stops the process-control shutdown monitor,
wakes the prompt queue, and stops update producers. The callbacks then quit
GTK; window-manager close permits the normal GTK destruction handler instead
of suppressing it. This prevents `Run_GUI` from waiting indefinitely for its
nested monitor and agent tasks. A display-backed regression covers monitor
stop and release of a blocked prompt reader.

### Removal of the redundant accessibility transcript (2026-08-30)

The collapsed `Accessible transcript` expander and its plain-text mirror were
removed. Native GTK conversation widgets now provide the GUI accessibility
surface directly; the legacy canvas retains local selection and keyboard
interaction without maintaining a second transcript buffer. The dead
`Set_Transcript` update kind, renderer mirror accumulators, transcript-specific
contextual Help mapping, Mallard page, tests, and qualification wording were
removed. The native component stack's selectable text, labels, and focusable
actions remain unchanged.

### Native response rendering visibility correction (2026-08-30)

The native component-stack response replacement now removes the temporary raw
streaming `Gtk.Text_View` from its response section after the stream buffer and
mark have been finalized, before packing Markdown text and Lasem-backed math.
This prevents the raw response from being restored by later recursive
`Show_All` calls. Rendered response text remains the active selectable text
component when text surrounds display math.

Native MathML drawing areas and source-fallback labels are now excluded from
recursive `Show_All` operations and are explicitly shown or hidden according
to parse validity. Valid MathML therefore presents only the rendered formula;
invalid MathML continues to present selectable source fallback. Response text,
MathML roots, and drawing areas share the theme-aware
`coyote-response-content` GTK style class and use the GTK theme base/text
colors.

Display-backed regressions cover raw-stream removal, rendered-text selection,
valid and invalid MathML visibility after `Show_All`, and shared response
styling. Production and test development builds succeed; the complete suite
passes 806/806 with zero failed assertions and zero unexpected errors.

### Sandbox Profiles menu integration (2026-09-06)

The GTK frontend registers the documented `Options → Sandbox Profiles...`
item and opens the reusable modeless manager lazily. Repeated opens reuse the
same window and refresh the selected-agent target immediately before
presentation. The manager now presents the always-visible multi-profile draft
editor; the existing `Agent → Sandbox Profile...` quick chooser remains
unchanged.


Added a display-backed GUI regression for menu-item registration, lazy manager
creation, manager reuse, and title/lifecycle behavior. The focused Sandbox
Profiles test, existing GUI layout/shutdown test, standalone manager lifecycle
test, and `Set_Sandbox` RPC codec test pass. Use Profile routes through the
selected agent's local typed queue or versioned RPC control channel.

## 2026-09-06 — Detailed tool-call statuses (PCR-096)

Native tool cards now render `Queued`, `Running`, `Completed`, `Error`,
`Timed out`, and `Cancelled`. Cards update by stable tool ID; detail windows
and RPC/replay presentations carry the same terminal vocabulary. The card is
created queued and transitions to running only when its worker starts, so
later run groups no longer appear active prematurely.

The native conversation lifecycle regression covers queued → running → timed
out transitions and passes 1/1 focused, 22/22 in the conversation-stack group.

## 2026-09-09 — Icon-assisted action controls and session relations

Native tool-card `View Details`, `Abort`, and `Abort With Message...` buttons
now use semantic GTK theme icons (`document-properties`, `process-stop`, and
`mail-message-new`) while retaining their text labels, focus behavior,
sensitivity, and tooltips. The SQC `Show All` and `Y-Fit` toolbar actions use
`zoom-fit-best` beside their mnemonic labels and expose action-specific
tooltips. The Open Session tree now labels its relation column and renders
`Root`, `Subagent`, or `Fork` text alongside the existing relation glyphs,
so session lineage remains understandable without relying on a glyph alone.

No emoji were added: menus, statistical content, chart markers, and user
content remain text- or data-led in accordance with the IRIX interaction and
accessibility guidance. Production and test development builds succeed; the
focused conversation GUI group passes 24/24 and the complete AUnit suite
passes 874/874.

## 2026-09-09 — Horizontal tool-card action row

Tool-card `View Details`, `Abort`, and `Abort With Message...` controls now share
one horizontal GTK action row inside each card instead of being packed directly
into the card's vertical content box. Existing callbacks, sensitivity transitions,
button order, and the responsive flow of multiple cards are unchanged. Added a
conversation-stack regression that verifies the row orientation, child count, and
native button order.

## 2026-09-07 — Options → Subscriptions… manager (Codex provider GUI)

The GTK frontend registers `Options → Subscriptions...` (mnemonic
`b`, no accelerator — account management is not a high-frequency
action) after the Sandbox Profiles item and opens one reusable, modeless
support window titled `coyote : Subscriptions`, transient for the main
window and lazily created on the GTK main task, following the Sandbox
Profiles manager pattern.

The window lists managed provider subscriptions in a single-selection
`GtkTreeView` (Provider / State columns): OpenAI Codex (ChatGPT Plus/Pro)
and GitHub Copilot, with state read live from `~/.coyote/auth.json`.
A detail frame shows the selected provider's login status and — for
Codex — the ChatGPT account id extracted from the access-token JWT.
Buttons enable per selection state: Codex offers Login (browser OAuth
via `LLM.Auth.Codex.Login` running in a background task polled by a
250 ms GLib timeout, so all widget access stays on the main loop),
Refresh (forced token refresh via `Ensure_Valid`), and Logout (clears
the `codex` credential entry).  Copilot rows report state only; CLI
credential management remains authoritative there.  The IRIX guideline
"disable, do not remove" governs all button states, including while a
login is active (all three disabled).  Login progress surfaces in the
bottom status area; Ctrl+W and the close button hide the window without
destroying the instance, matching the Sandbox Profiles manager.

No display-backed GUI regression was added for this window yet; the
underlying OAuth flow is covered by 15 headless AUnit cases in
`LLM.Auth.Codex` / `LLM.Providers.Codex`.  A display-backed
menu-registration and lifecycle test is the natural follow-up, mirroring
the Sandbox Profiles regression.  (Superseded 2026-11-28: display-backed
window tests now exist under PCR-155.)

Post-merge the browser login path was exercised end-to-end and works:
xdg-open launches the authorize URL, the callback lands on the local
listener, and credentials persist to ~/.coyote/auth.json. Fixes made
during bring-up (callback port 1455, CRLF CRLF head terminator,
SO_REUSEADDR + error-path listener cleanup, percent-decoded query
values, and sending the S256 challenge rather than the verifier in the
authorize URL) are recorded in the providers SDF.

## 2026-09-07 — Ephemeral subagent model override (REQ-CORE-143)

The GTK `Agent` menu gains `Subagent Mo_del...` next to `Models...`. The item
opens the shared model picker with `Allow_Default => True`, preselecting the
current override, or `Use default model` when unset. Selecting a model
enqueues a typed `Set_Subagent_Model` item targeting the root agent;
selecting `Use default model` enqueues the same item with an empty spec. The
agent task stores the spec in the package-level
`Coyote_App.Subagent_Model_Override_State` protected object, publishes
`COYOTE_SUBAGENT_MODEL` for subsequently launched subagent processes
(descendants inherit it), and confirms with an informational notice. The
override is runtime-only: it never touches `settings.json`, survives
`File → New Session`, and disappears at process exit. The status bar gains a
persistent `▶sub provider/model-id` segment (via `Format_Status`) while the
override is active, and physical windows clear the variable so independent
GUI sessions do not inherit coordinator-only subagent policy.

**Verification:** Production and test development builds succeed; the full
AUnit suite passes 849/849, including the new `Set_Subagent_Model` queue
round-trip test and GUI lifecycle tests (mnemonic conflict with `Ctrl+M`
fixed by moving the mnemonic to `Subagent Mo_del...`).

## 2026-09-07 — Fix picker crash on empty initial spec

`Coyote_GUI.Model_Picker.Choose` held its pre-selection in a String
constrained by the initial value's bounds; with `Allow_Default => True` and
an empty `Initial_Spec` the object had null bounds (1..0), so assigning
`Default_Spec` raised `Constraint_Error: length check failed` when the new
`Agent → Subagent Model...` dialog opened without an active override. The
holder is now an `Unbounded_String`, which also fixes the latent same crash
in the Preferences subagent-model button when `defaultSubagentModel` is
unset. An unrelated unused-`Button` warning in the same procedure was
silenced with a pragma.

**Verification:** Production and test development builds succeed; the full
Historical AUnit suite passes 864/864 including all GUI domain tests; the suite baseline recorded at that historical point was 919/919.

## 2026-09-09 — Auto-compaction Preferences (REQ-CORE-116..119)

The GTK Preferences dialog now exposes automatic compaction enablement and a
1..100 compaction threshold percentage, defaulting to 80. Values are carried
through `Coyote_GUI.Prompt_Queue.Preferences_Record` and persisted by the agent
task as `autoCompaction` and `compactionThresholdPercent`, while preserving the
existing rule that persistent preference changes apply to new sessions rather
than silently changing the active session.

Verification: queue and settings regressions cover typed transport, persistence,
malformed/out-of-range defaults, and unrelated-field preservation. The complete
AUnit suite passes 875/875.

## 2026-09-21 — RPC targeted-abort delivery while a tool is running

The RPC frontend now has one reader task that owns inbound socket reads and
routes prompt/steer frames and control frames into separate protected FIFO
mailboxes. The headless runner keeps its control monitor active for the entire
child lifetime, including while `LLM.Agent.Run_Prompt` is blocked in provider or
tool I/O. `abortTool` therefore reaches `LLM.Agent.Request_Tool_Abort` without
waiting for another agent event; shutdown closes the prompt mailbox so an idle
prompt read wakes. A focused frontend regression verifies prompt/control
demultiplexing over the coordinator service path; existing RPC, agent, and
shell cancellation tests remain complementary.

## 2026-09-08 — IRIX-style targeted tool actions (REQ-CORE-055c..055d)

Native tool cards now provide focusable `Abort` and `Abort With Message...`
pushbuttons beside `View Details`. The actions are enabled for queued/running
calls and disabled for terminal calls; `View Details` remains available for
review. The Agent menu provides equivalent selected-tool actions, while the
existing Agent `Stop` remains whole-turn cancellation. The message prompt is a
transient `coyote : Prompt` dialog with a multiline field and specific Abort,
Cancel, and Help responses. Local actions call the protected session bridge;
virtual-agent actions send the typed `abortTool` RPC command. Focused GUI tests
cover active/terminal sensitivity and terminal detail availability.

## 2026-10-11 — Open rendered Markdown links

Rendered Markdown link labels now retain their cmark destinations and receive
GTK text tags in live responses and session replay. A left-button release on a
tagged range launches `xdg-open` with the destination as a separate argv item;
control characters and unsupported URI schemes are rejected. Allowed targets
are HTTP(S), mailto, and relative/local paths. Renderer tests cover Unicode
labels and destination capture; the destination policy is covered by the GUI
stack suite. Native table-cell links remain out of scope.


### Follow-up — Connect streamed Markdown link activation

A live-response regression left links tagged but did not connect the release
handler: streaming rerenders deliberately skip signal setup, and no handler was
installed when the response view was created. Signal registration now occurs
once during text-view creation (and once for session replay), independently of
markup insertion. Pointer hit-testing also resolves the event's actual text-view
window before converting coordinates. Focused Conversation_Stack tests pass
33/33, including verification that rendered link ranges receive a target tag.


## 2026-10-18 — Correct native Markdown link click dispatch (PCR-106)

GTK releases normally arrive on `Text_Window_Text`; filtering only for
`Text_Window_Widget` rejected them. The handler now accepts both text windows,
ignores border events, and maps coordinates using the shared Markdown text
subwindow. The tag-list head remains available for freeing. The streamed
response regression dispatches press/release through GTK and checks the exact
`xdg-open` destination, including query and fragment, as well as non-left and
untagged clicks. The corrected regression fails with the old filter and passes
with the fix. Development application and test builds passed; Xvfb-backed
Conversation_Stack passes 34/34 and the full suite passes 911/911 when run from
`test/`. An initial full-suite run from the repository root failed due to the
working-directory requirement. This is developer self-evaluation; independent
confirmation in the user's desktop remains an acceptance check.


## 2026-10-18 — Markdown link hover feedback (PCR-107)

The user confirmed that activation works in the new GUI instance; absent cursor
feedback, rather than an inactive opener, explained the perceived failure.
Shared Markdown text views now use the same safe-destination hit test for
clicks, pointer motion, and tooltip queries. Actionable links show the desktop
hand cursor and plain-text destination tooltips; ordinary text and leave events
restore the text cursor. A post-draw callback refreshes the physical pointer
after scrolling or rerendering. Ancestor scroll adjustments queue redraws through
view-bound slot connections that disconnect on view finalization; there is no
polling timer. Target changes requery GTK tooltips so stale URLs disappear on
scrolling away. Registration is idempotent and cursor creation references are
released after assignment. Native table cells remain outside this text-view
link path.

Explicit development application and test builds (including the application
as a development dependency) pass. Conversation_Stack passes 35/35 and the full
suite passes 912/912, 39.64 s wall. Real X11 pointer qualification under Xvfb
confirmed hand/text transitions, plain tooltip text containing ampersands and
angle brackets, dismissal on scrolling away, and restoration on scrolling back
beneath a stationary pointer after redraw; hovering did not invoke the fake
opener. Qualification found and corrected a test-tooltip ownership fault and a
scroll-return gap where GTK reused pixels without redrawing the text child.
This is developer self-evaluation; independent user desktop acceptance remains.


## 2026-10-18 — Session-scoped Agents window reset (PCR-108)

Accepted New Session, session Switch, and in-place Fork transitions now queue
an unfiltered GTK reset before bootstrap/replay. The reset removes worker rows
and descendants, clears the runtime registry and every retained in-memory
conversation (including root), recreates/selects the main root in Ready, and
refreshes agent controls. Ordinary conversation Clear and independent physical
Fork windows keep their existing behavior. Saved JSONL files are unchanged.
Switch refreshes COYOTE_SESSION_ID so later workers inherit current lineage.

The RPC service prepares a unique replacement listener before retiring the old
one. Nonblocking best-effort Shutdown commands precede channel closure. Service
callbacks tag frames with their generation and enqueue the reset marker before
polling fresh connections, so delayed old frames cannot restore histories or
rows. Old descendants inherit a retired endpoint. Listener preparation failure
falls back to graceful Detach, clears endpoint inheritance, and displays a
warning while allowing the loaded root session to bootstrap; the still-live
service task can recover on the next transition. Retired listener/channel
allocations are reclaimed. Reset does not force-kill worker processes or wait
for their exit.

Explicit development application and test builds pass (including the coyote
dependency in the test build). Focused RPC is 34/34, display-backed GUI 94/94,
and the final complete suite is 920/920 under Xvfb, 39.66 s wall. New tests cover
selected-worker/nested reset, stale handshake/event/terminal rejection, root
history isolation, ordinary Clear preservation, failed-listener detach/recovery,
shutdown/marker ordering, old-endpoint refusal, and a saturated unread peer.
Existing live-provider and subprocess guards remain opt-in. git diff --check
passes. Verification is developer self-evaluation; the user retains independent
desktop acceptance. One optional hardening subagent invocation was aborted
without edits after the user reported it appeared hung; that check was completed
locally and is included in the final verified suite.


## 2026-10-19 — Help regression coverage (PCR-112)

`Coyote_Help_Tests` now registers 12 cases (previously five). New coverage checks
all area topics and unknown/empty fallback, detached root/topic arguments,
executable-relative share discovery from a prefix containing spaces,
existing/empty/unset XDG child values and exact parent restoration, missing
bundled data, and missing Yelp. Availability no longer requires a desktop Yelp
installation. `Help_Test_Worker` is a test-build main copied into an isolated
bin/share prefix by `test/tools/check-help-launch.sh`; the fake Yelp writes argv,
its environment and completion marker. Polling and subprocess deadlines bound
failures. This exercises production `Open` without test hooks or API changes.

`Coyote_App.Frontend.GUI.Help_Tests` adds one display-backed fixture checking
real top-level and Help submenu order, labels and GTK mnemonic keyvals. With
Yelp unavailable it builds Product Information and verifies title, transient
parent, visible icon and application/version/license text. Lists and widgets
are cleaned up; PATH is restored on success or assertion failure. It follows
the existing no-display fixture convention, so use the dedicated workflow for
qualification rather than interpreting a headless suite pass as GUI evidence.

`test/check-help.sh` combines the 12 core and one GTK test with `yelp-check`
validation/links and CLI `-h`/`--help` stdout/stderr/exit assertions. Run
`xvfb-run -a sh test/check-help.sh` after both development builds. Source/test
inventories and coverage claims are updated. Eight net new registrations bring
the current total from 969 to 977; older baseline totals are historical.

Development builds and focused workflow pass. Full suite from `test/` under
Xvfb passes 977/977, no failures or unexpected errors, 58.39 s wall. An initial
root-cwd full run failed existing fixture lookup assumptions; no production
fix was needed. Existing GTK theme CSS warnings appeared. Live providers were
not enabled. Review found no implementation blocker after prerequisite and
cleanup refinements; this is developer self-evaluation, not independent user
acceptance.

F1/Shift+F1 activation, contextual-click routing and non-activation, cursor state,
Escape, visible launch errors, real Yelp rendering/navigation and installation
remain DEM-036..039 manual checks. Attempts at callback-level GTK probes stalled
and were removed. Fork/spawn failure and exceptional restoration are not injected.
These are explicit remaining coverage gaps, not completed qualification.

## 2026-10-21 — Accepted Tool Call Details redesign

The accepted main Coyote GUI redesign makes Tool Call Details a modeless
co-primary inspection window, still transient for its parent, with independent
captured snapshots. Requirements and design specify fixed selectable metadata,
ellipsized single-line long values with complete selectable/copyable values
and full-value tooltips, File/Edit/Help menus, stationary Close and Help actions,
no outer scroller, and a two-pane arguments/result work area.

Production and test builds explicitly use `alr build --development`. The five
new inspector tests pass under Xvfb. They verify 760 × 600 default and
600 × 400 minimum allocation with long metadata, approximately 40/60 initial
split, exactly two independent scrollers, sash usability/remap preservation,
full argument and metadata clipboard selection, independent snapshots,
running/no-result snapshots, argument decoding/filtering/empty/raw fallback,
and valid/invalid image results. GTK ellipsized-label selection clamps to its
shortened layout; Select All temporarily selects against the full layout and
restores ellipsization synchronously, preserving compact geometry and copying
the full value. Snapshot/file APIs and the separate SQC inspector are unchanged.

Full registered suite: 982/982, zero failed assertions or unexpected errors,
60.36 s wall from `test/` under Xvfb. Help checks pass 12/12 core and 1/1 GUI,
plus Mallard validation/links and CLI aliases. Existing theme CSS warnings occur
on focused GUI runs. Developer self-evaluation and a separate read-only review
were performed; these are not independent human acceptance. DEM-041 desktop,
light/dark theme, enlarged fonts, wheel/touchpad and physical keyboard/menu
interaction, and actual Yelp navigation remain manual qualification.


## 2026-10-22 — Reference-guided native Ada math feasibility slice (superseded)

This earlier prototype entry records the exploratory work and its standalone
results. It was subsequently promoted and replaced by the production engine
recorded below; its non-production status and deferred-scope statements are
historical and no longer describe the current product baseline. PCR-122 remains
a factual record of the feasibility work.

## 2026-10-22 — Production native math cutover qualified (PCR-123)

The user authorized production completion and removal, not preservation, of the
legacy MathML renderer. The production engine now lives in `src/coyote_math/`
with shared font assets/notices under `share/coyote/math/`; duplicated prototype
code and fonts were removed. `Coyote_Renderer.Math` replaces the old extractor.
Inline GTK formulas retain hidden exact source for Copy, stable marks for zoom
reflow, baseline offsets and theme colours. Display formulas draw natively.
Unsupported input and resource-limit/font failures retain visible source.

The MathML/Lasem binding, C bridge, extractor, five registered tests and link
settings are removed. Historical entries are superseded, not current support.
The prompt and active requirements now request LaTeX. Final development builds
pass; Xvfb full suite passes 1042/1042 with no failures/unexpected errors.
Native qualification passes 151 assertions; Valgrind has zero errors/lost bytes;
metrics regenerate byte-identically. See `plan/native-math-test-report.md` for
full evidence and explicit qualification gaps. These are developer/agent checks,
not independent human visual acceptance or a promise of complete TeX support.


## 2026-10-23 — Tool-card elapsed runtime stopwatch (PCR-124)

Implemented REQ-CORE-112a after the user's investigation/implementation request.
Each live native tool card has a separate elapsed label: queued calls display
`Elapsed: -`; first Running begins a monotonic interval; terminal outcomes freeze
whole seconds as `MM:SS` or `H:MM:SS`. Cancellation counts until acknowledged
completion, not just the button click. Duplicate/late events cannot restart the
interval. Initially terminal history cards hide unknown duration while retaining
their first result/media payload.

One GLib timeout per stack refreshes running labels only when their displayed
second changes. It is removed on idle, clear, next request and widget destruction.
Original monotonic timestamps in retained GUI updates survive virtual-agent
switching. RPC terminal/disconnect produces retained request completion for
unfinished tools, and exceptional Agent_End diagnostics now guarantee failed
request completion after output. No session format, worker protocol, dependency
or new production source unit was added. The counter is frontend-observed and
not an exact execution profiler; RPC timing uses parent receipt time.

Production/test development builds pass. Focused stack 41/41, RPC tool 3/3,
history 2/2 and dispatcher 1/1 pass under Xvfb. Full registered suite passes
1047/1047, no failed assertions/unexpected errors, 76.32 s wall; evidence is in
`/tmp/coyote-stopwatch-{build,test-build,focused,full}.log`. Tests cover fractional
flooring, minute/hour formatting, queued cancellation, all terminal outcomes,
request fallback, retained history payloads, concurrent cards, real GTK callback,
idle/reset/destroy cleanup, switching and background child termination. Initial
fixture cleanup failure was corrected before successful focused/full reruns.
Existing GTK theme warnings remain. Self-evaluation and a read-only agent review
are not independent acceptance; desktop allocation/theme/font interaction and
live-provider/subagent execution remain unqualified. No persistence of elapsed
durations across application restart is claimed.


## 2026-10-24 — Native KaTeX compatibility P0 (PCR-125, historical status snapshot)

The user approved `plan/native-math-parity-plan.md`. P0 produced a proposed
requirements annex (`requirements/native-math-compatibility.md`) and the pinned
KaTeX 0.16.22 inventory (`plan/native-math-katex-0.16.22-inventory.md`/`.json`).
The generator `tools/inventory_katex.cjs` verifies the npm archive SHA-256 and
relevant extracted paths/bytes before VM registry inspection. It snapshots
309 function names, 33 environments, 338 built-in macros, 2236 mode-specific
symbol keys, 14 actual option defaults, implicit/Unicode tables, and 20 font
faces. Registry counts include aliases/internal entries and are not feature
coverage. Per-entry native coverage remains unassessed; family-level gaps are
code observations, not newly passing tests.

Proposed scope is complete core mathematical behavior within a reviewed native/
untrusted profile and finite resource domain. Browser/API/trusted-mode deviations
are individually listed for approval; textual macros and explicit shared state
remain required. Quantitative geometry/image/resource proposals are not measured
results; calibration and test-readiness approval remain separate gates.

`node test/tools/check-math-inventory.cjs /tmp/coyote-katex-support-check/katex.tgz`
passes deterministic artifact/count/default/Unicode checks and seven rejection
cases (bad archive, wrong version, modified bundle/source/font/contrib and extra
source file). Both scripts pass `node --check`. Read-only agent review found no
remaining blocker to presenting the requirements proposal after corrections;
this and developer self-evaluation are not independent human acceptance.
At this dated P0 checkpoint, no production sources, existing SRS-CORE math
contracts, runtime dependencies, or GUI behavior had changed. No development
builds/native suites were rerun at that checkpoint. The requirements review and
native design/test planning were then the next gates.

## 2026-10-24 — Native compatibility design/test review package (PCR-125, historical status snapshot)

The user approved SRS-MATH (recorded as v1.0) after the P0 requirements review.
SRS-CORE was updated to reference that target amendment without claiming the
bounded engine qualified the target at that checkpoint. Proposed design was
`design/native-math-compatibility.md` v0.2 and combined STP/STD was
`plan/native-math-compatibility-tests.md` v0.2. At this historical checkpoint,
both awaited design review; production source, public Ada APIs and runtime
dependencies were unchanged.

Design separates typed source/tokens/expansion and explicit macro contexts from
syntax, visual boxes/draw commands and native semantic content. P1 first exports
existing native/reference results with case/configuration hashes and explicit
missing capabilities; no gap is counted as passing. Later workers own their
FT/Cairo/Pango objects; only generation-validated immutable results reach GTK.
Final native-library thread-safety, latency and accessibility feasibility are
explicit prototype/qualification gates, not assurances.

Reference-only KaTeX 0.16.22 probes found global definitions survive a later
parse error; default top-level local definitions unwind, but survive with
`globalGroup=true`. Design therefore separates atomic epoch-checked semantic
publication from visual success and gives cancellation/reset precedence rules.
The initial probe attempted to JSON-serialize circular lexer-backed definitions;
it was rerun using token text/definition keys only. This is exploratory reference
evidence, not a native state implementation or qualified test result.

Read-only review led to precise publication race tests, context accounting,
worker-API ownership and tile/completion timing rules. Proposed additional
aggregate shared-context caps (RD-CTX-01) need requirements disposition before
P3; design approval does not authorize rejecting approved in-domain requests.
The P1 harness does not depend on those caps. Final visual calibration/readiness
and independent human acceptance remain pending. No Ada build, production
regression, native parity or physical GUI acceptance was run in this design turn.

## 2026-10-25 — Native math implementation status update (PCR-125; superseded by current report)

This dated implementation snapshot remains useful for component history but
its test/status statements are superseded by the current final evidence report.
The user-approved design and P0–P6 execution remain active; there is no further
P1 approval wait. No full KaTeX parity or acceptance is claimed. The current
qualification, coverage, and completion status is explicitly NOT COMPLETE.

The fresh 2026-10-25 full development-suite regression passed 1060/1060 with
zero failed assertions and unexpected errors (`/tmp/coyote-parity-final3-full.log`).
This updates the previously qualified 1057/1057 historical count but establishes
regression only, not parity or product acceptance. See
`plan/native-math-parity-test-report.md` for the complete current result: two
geometry cases fail, three image comparisons fail, 16 differential cases are
blocked, 277 coverage rows are missing, 2,652 are partial/unqualified, and 17
callable core built-ins remain missing. P1 matching/readiness; P3/P4 and P5
implementation; P6 traceability/regression; GUI, resource, performance,
accessibility, and human acceptance gates remain open. P1–P6 are not complete.
RD-CTX-01 additional context caps remain unauthorized and do not pause the
approved work. Continue implementation and qualification without another
approval loop. No source changes are implied by this documentation entry.

## 2026-10-25 — Documentation reconciled to native-math checkpoint (PCR-125)

Updated the root/profile READMEs, provenance, current SRS/SDD and Test Plan
references, detailed compatibility test plan, port plan/version inventory, and
conversation Help. Documented actual parser/layout limits separately from the
approved targets, generated-template/symbol counts separately from supported
behavior, pending formula source and Math structure presentation, and the
partial implementation/qualification state. Corrected the font-metrics hash
against the pinned source and identified the verified browser-asset manifest.
Historical PCR-123 and other dated results remain historical. SRS requirements
and runtime sources are unchanged by this documentation pass.

Current evidence remains final3 regression 1060/1060, geometry 22/24, three
image failures, 16 blocked structured cases and 277 missing core rows. The
original exact-source heat-balance export succeeds; the separate image pilot
does not qualify the full original equation. Full native KaTeX parity and
human acceptance remain open.

Documentation verification: `xvfb-run -a sh test/check-help.sh` passed 12 core
and one widget test, Mallard validation/links, and CLI help checks. Existing GTK
theme CSS warnings remain. Log: `/tmp/coyote-math-docs-help-check.log`.
Developer/read-only review is not independent human acceptance; no build,
full suite or math qualification was rerun for these prose changes.


## 2026-10-26 — Native-math project-state reconciliation (PCR-125)

Documentation now points to `plan/native-math-parity-test-report.md` §8 as the
current checkpoint. The last completed full development suite passed 1061/1061
in 82.378580 seconds (`/tmp/coyote-completion-final2-full.log`), before later
generalized fractions, mathchoice, minimum-rule and color-scope work. Frozen
structured and image pilots passed 16/16 and 3/3; the expanded focused geometry
corpus subsequently passed 145/145. These are separate source snapshots and
evidence classes, not full native KaTeX parity.

The latest color-scope validation was interrupted and its log is empty. The
last earlier engine probe reported 40/41; no pass is inferred for the candidate.
Current source coverage was regenerated: 2930 core rows, 116 missing, 2813
partial/unqualified, one approved deviation, zero qualified. Macro probe counts
are assertions, not numbers of implemented definitions or qualified entries.

Updated profile/provenance, working instructions, design and plan status,
SRS baseline references, acceptance procedure, artifact versions and PCR-125
records. Historical test reports and dated implementation entries remain
historical. Approved requirements and runtime code were not changed in this
documentation pass. Full candidate regression, reference/component and option
qualification, whole-job memory/deadline/cache/GTK enforcement, and independent
human visual/accessibility acceptance remain open. No further design/execution
authorization is needed to continue the approved project.

Documentation checks comprise coverage determinism, local Markdown targets,
artifact versions, evidence-file presence and whitespace. No build or test
suite was rerun for this documentation request. Developer/agent review is not
independent human acceptance.


## 2026-10-27 — Native math scope, alignment and delimited arguments (PCR-125)

Implemented default remainder-scoped color with group/array/right-delimiter
boundaries, display-only fleqn metadata through engine/jobs/GTK, and scale-aware
2 em indentation without changing formula width or the centered default. Added
one display-backed alignment regression (48 total Conversation_Stack cases).
Native definitions now retain literal prefixes and per-parameter delimiters,
including special opening-brace terminators. Review corrected prefix expansion
charges, group-crossing partial matches and quadratic token front deletion.
Layout depth/command admission now matches the approved 256/131072 targets;
all command appends are checked. Exact-limit and whole-memory qualification
remain open. Export/state controls compare actual definitions and build their
own native exporter rather than relying on an earlier scratch executable.

Full root/test development builds pass. Frozen full suite passes 1062/1062
in 82.228506 seconds; a same-binary repeat passes 1062/1062 in 82.167636 seconds.
Two intermediate runs failed the tool-detail exact-allocation assertion. The
test now pumps GTK against a monotonic deadline while retaining exactly 760×600
and reporting observed dimensions; production window sizing is unchanged.
Those failed runs remain in report §9 rather than being discarded.

Focused evidence: macros 622 checks, engine 57 assertions, jobs 133 assertions
and 2000/2000 valid warm requests; geometry 145/145; structured pilot 16/16;
image pilot 3/3; seeded fuzz 10000 with zero layout errors and identical replay.
Native admission probe passes 156 assertions, including 100 nested groups and
17000 glyphs. These are scoped checks, not complete parity or human acceptance.
Peak isolated exporter RSS is 46184 KiB; headless p95 is 0.750889 ms excluding
GUI scheduling. Coverage is 115 missing/2814 partial/one deviation/zero qualified
core rows. Full artifacts and chronology are in
`plan/native-math-parity-test-report.md` §9. Whole-job allocation, hard deadlines,
GTK/cache limits, remaining core behavior, complete mapping and human visual/
assistive-technology acceptance remain open. No release or commit was made in
this increment; approved requirements and deviations are unchanged.


## 2026-10-27 — Core literal/box primitives and job phase checks (PCR-125)

Added typed verbatim, vcenter and poor-man-bold nodes through syntax, semantic
projection, layout, export and accessibility labels. Raw verbatim tokens own
payloads/spans and bypass comments/expansion; parser lookahead no longer treats
payload-leading grammar characters as syntax. Typewriter advances remain the
pinned 0.525 em metric. A temporary 13/24 em pilot fit was reviewed and reverted.
Native glyph shadows use bounded Gaussian taps, not qualified exact CSS blur;
raster overflow and actual rounded allocation bounds are checked. GTK adoption
uses padded raster dimensions. One new primitive widget test brings the
Conversation_Stack suite to 49 cases.

Jobs now check cancellation/expiry around pipeline phases and skip expired
queued inputs before copying/parsing. These checks are not intra-phase
preemption or hard queue-inclusive deadline enforcement. Successful-result
coverage is preserved separately from paused-queue expiry tests.

Development builds and frozen full suite pass 1063/1063, zero failures/errors,
82.418882 seconds; repeat passes 1063/1063 in 83.167815 seconds. Focused results:
157 geometry, 211 additional PASS records, 56 token assertions, 622 macro checks,
57 engine, 137 jobs, 156 native, 67 accessibility and 54 raster checks. Raster
Valgrind reports zero errors/lost bytes in its standalone scope, with reachable
allocations. Structured pilot passes 16/16; seeded fuzz remains deterministic.

Expanded raster pilot preserves the original three cases and adds six. The
current result is 7/9: verbatim punctuation fails width/mask comparison and
starred spaces fail width comparison. Intermediate 9/9 used the reverted width
fit and is not current-source evidence. Measuring all direct reference bases
corrected an oracle omission for pmb relations; omitted-base, wrong-origin and
shifted-baseline controls reject. No comparison threshold was relaxed.

Current coverage: 112 missing, 2817 partial/unqualified, one approved deviation,
zero qualified core rows. General Unicode range data exists but is unused by
runtime shaping. Whole-job allocation, process-wide cache, hard deadlines,
GTK timing, remaining core behavior, complete reference mapping and independent
human visual/accessibility acceptance remain open. See authoritative report
§10 for logs and evidence boundaries. No commit or release was made for this
increment; approved requirements and deviations remain unchanged.


## 2026-11-06 — Native-math implementation/status reconciliation (PCR-125)

Reconciled the working-tree native implementation with coordinator-owned test
report §11. Sections 1–10 remain historical. Source now includes CD and expanded
delimiter/contour/array-rule paths, accents and color enclosures, conditional
native Pango shaping, target-size font advances/fragment extents, cooperative
work-control polling and shared retained-raster leases. Inline painting is
still on GTK; fallback fonts are unpinned; whole-job allocation, hard deadlines,
complete tiling/cache behavior and human visual/AT acceptance remain open.

Latest recorded results are 235/235 geometry, 16/16 structured pilot and 28/29
images (`utilde-long` below the 0.990 mask criterion). All 338 callable outcomes
matched; 278 scoped semantic comparisons matched and 60 comparison gaps remain.
The map has 2929 partial core rows, one approved deviation and zero qualified
or missing core rows; source coverage is not behavioral completion. Full-suite
1063/1063 passes and failed non-math repeats are retained separately. Raster
functional assertions passed 111/111, but strict Valgrind failed with 6656 bytes
definite and 2183 indirect loss; fixed totals through 1000 isolated shaping
calls do not prove zero leaks or aggregate resource safety.

These are prior recorded outcomes, not new runtime verification. Temporary raw
logs are unavailable at this reconciliation; §11 records that limitation and
former retrieval identifiers. No application tests/builds were rerun for this
documentation-only update. Requirements v1.0 and D01–D15 are unchanged; RD-CTX-01
extra context caps remain unauthorized. Developer self-review is not independent
acceptance. PCR-125 remains open and the feature NOT COMPLETE. Implementation
changes remain uncommitted; this update makes no release or acceptance claim.


## 2026-11-06 — Measured stretchy-accent span correction (PCR-125)

Reproduced the unchanged image pilot's 28/29 result using the verified pinned
KaTeX archive. The `utilde-long` path was fitted/clipped before the final italic
correction was added to its box width. The shared widehat/widecheck/widetilde/
utilde branch now consistently uses the corrected measured body width; no
path-data, vertical-origin or tolerance fit was introduced. Unmeasured layouts
are unchanged. Added 96 width/path/control regressions over four accents,
italic/non-italic endings and six pixel sizes; final raster probe is 207/207.
The initial regression run retains 24 failures against the original code.

Image pilot and repeat pass 29/29, with utilde-long coverage 1.0 in both
directions. Geometry 235/235, additional probe 280 PASS records, structured
pilot 16/16. Incremental root/test development builds pass and one fresh Xvfb
full suite passes 1063/1063 (88.930779 s cumulative). Prior non-math failed
repeats are not reconciled by this pass; Valgrind was not rerun. Durable raw
evidence, implementation patch and hashes are under
`plan/evidence/native-math-2026-11-06-accent-width/`; controlling report is §11.6.
Developer/agent review is not independent acceptance. Remaining accent behavior,
60 callable gaps, inline GTK work, whole-job budgets, deadlines, font/lifecycle
and human qualification remain open. PCR-125 remains OPEN; no release or commit.


## 2026-11-07 — Ordinary-accent syntax skew and measured span (PCR-125)

Replaced painted-glyph-count skew inference with a bounded syntax nucleus walk
for ordinary accents. Measured above accents consume the body italic margin
once for width and centering; nested accents do not reapply it. Below/full and
unmeasured branches preserve prior behavior. Review caught an intermediate
below/full regression, resolved by above-only gating and six-size guards.

Final raster 363/363; final development builds and full Xvfb suite 1063/1063
(82.909971 s cumulative); geometry 235/235. Expanded image baseline 31/53 improves
to 49/53 and repeats identically; original29 pass both baseline and final, with
separate final pilot/repeat29/29. Four overline-vertical/cancel-mask failures
remain. Thresholds unchanged. Evidence and limitations: report §11.7 and
`plan/evidence/native-math-2026-11-07-accent-skew/`. Valgrind/resource/GTK/callable
and human acceptance gates remain open; developer/agent review is not independent
acceptance. PCR-125 OPEN, feature NOT COMPLETE; no release or commit.

## 2026-11-28 — Input Modes column in the Select Model dialog (PCR-153)

`Coyote_GUI.Model_Picker.Choose` now shows an **Input Modes** column after
the cache-write price column, rendering
`LLM.Model_Registry.Model_Info.Input_Modes` (see the core-agent SDF entry of
the same date). The list store gains one string column; row fill, column
sorting, and search-filter behaviour are unchanged. The column is
informational only and never gates model selection or requests. Verification
summary and evidence are recorded with PCR-153 in `plan/problems.md` and
`plan/evidence/model-input-modes-2026-11-28/`.

## 2026-11-28 — Options → Providers… manager and API-key entry (PCR-155)

The subscription manager is renamed and generalized: `Options → Providers...`
(mnemonic `v`) opens the reusable modeless `coyote : Providers` window
(`Coyote_GUI.Providers_Window`, replacing `Coyote_GUI.Subscription_Window`).
The Provider/State tree now lists every implemented provider — OpenAI Codex
(ChatGPT Plus/Pro), GitHub Copilot, OpenAI (Responses API), Anthropic
Messages, OpenRouter, OpenCode Go, and Ollama Cloud — with state derived live
from `~/.coyote/auth.json` and `LLM.Settings.Resolve_Api_Key`. Row identity is
still a positional enum index; `Provider_Index` is now derived from the enum
range instead of a hand-kept `0 .. 1` bound.

API-key rows gain an `Enter _Key...` / `Set _Key...` action (label from the
pure `Coyote_App.Utils.Key_Action_Label` policy) opening a modal
`coyote : Enter API Key` dialog whose `Gtk_Entry` is in invisible-char
password mode; the key value is never shown again. The detail frame's second
row is now a `Key:` / `Account:` caption: key rows show a masked preview from
`Coyote_App.Utils.Stored_Api_Key_Label` (keys shorter than nine characters are
never echoed), subscription rows keep the ChatGPT account id. Refresh on a key
row rebuilds state and enqueues `Refresh_Models`; Logout removes only the
stored `apiKey` field. Copilot remains report-only. The old window's
never-freed login task handle and never-stopped poll source are fixed: the
task is reaped before the next login (guarded `Unchecked_Deallocation`, which
refuses unfinished tasks) and the poll source is stopped on hide.

Verification: full Xvfb AUnit 1167/1167 including the new display-backed
`coyote_gui_providers_window_tests` (3 cases: idempotent create/title, seven
provider rows with Provider/State columns, key-action labels), focused
providers 3/3, GTK interactions 9/9, runner containment PASS. Evidence:
`plan/evidence/providers-api-keys-2026-11-28/`; entry recorded as PCR-155 in
`plan/problems.md`. The modal dialog and stored-key request path were not
exercised interactively or against live providers.

## 2026-11-29 — Retained-history streaming merge (PCR-156)

`Coyote_App.Frontend.GUI.Retain_Update` no longer copies the whole per-agent
history entry (GNAT vector `Adjust` deep-copy) on every streamed fragment.
The history vector is mutated in place via `Update_Element`, and adjacent
`Append_Text`/`Append_Thinking` fragments merge into one retained run of at
most `Max_Merged_Text` (4096) characters. Retained-run granularity for
streams is now run-based rather than fragment-based; replayed visible text
is unchanged because a merged run's text equals its fragment concatenation.
New test accessors `History_Update_Text` (GUI testing child package) and
`Conversation_Thinking_Text`/`Thinking_Text` (conversation-stack testing
child package) support the new display-backed regression
`Test_History_Merges_Streaming_Fragments` in
`coyote_app_frontend_gui_tests`.

Verification: root and test development builds pass; focused case 1/1; full
Xvfb suite 1168/1168 (203.317743 s cumulative); five neighboring
display-geometry cases pass isolated; GTK interactions 9/9 and runner
containment PASS. Evidence: `plan/evidence/history-merge-2026-11-29/`;
entry recorded as PCR-156 in `plan/problems.md`. This fixes one identified
thinking-stream cost (quadratic retained-history copying); the other
per-fragment costs in that analysis remain open. Not a performance
qualification; no live-provider or interactive acceptance.

## 2026-11-29 — Tablet pad Undo in the Canvas (PCR-157)

The Canvas recognizes the CTL-4100WL's second-from-right top ExpressKey —
X11 pad button 3 under the standard Wacom mapping (verified against the
live driver: `xsetwacom -s get` shows pad actions `button +1/+2/+3/+8`) —
as an Undo control alongside the far-right button-8 hold-to-pan
(PCR-139). `Coyote_GUI.Canvas` routes both through the shared
`Intuos_Pad_Button` predicate (tablet-pad source, non-master device,
Wacom vendor `056a` and model IDs `0376/0377/03c5/03c6`);
`Intuos_Undo_Button` consumes press, release, and click-echo deliveries
without repeating and sends real presses to the new `Pad_Undo`, which
applies exactly one Edit → Undo of the active working copy. The control
is a no-op with nothing to undo, during a live pointer or finger gesture,
during pan, while Crop is selected or a crop is pending, under Click for
Help, or while the canvas is suspended; it takes no focus and leaves tool
selection, zoom, pan, and pending crops unchanged. Pen side zoom
(buttons 2/3) and pad pan are unchanged.

REQ-CORE-261, SDD-CANVAS §§4.1–4.2, STP CAN-GUI-01/CAN-PAD-UNDO-01, and
the Canvas Help topics `canvas-editing` and `keyboard-shortcuts` now
document the control. Verification: root and test development builds
pass; focused `Coyote.GUI Canvas pad undo` passes 1/1; full Xvfb suite
1169/1169, zero failed assertions or unexpected errors, 229.261978 s
cumulative (wall 209.38 s); GTK interaction checks 9/9 and runner
containment PASS; Help AUnit 2/2 with Mallard validation/links and CLI
checks pass. Evidence: `plan/evidence/pad-undo-2026-11-29/`; entry
recorded as PCR-157 in `plan/problems.md`. Synthetic GTK pad events only;
the physical CTL-4100WL press gesture and other-driver mappings remain
unqualified. Not an acceptance.

## 2026-11-29 — Immediate Stop response during thinking (PCR-160)

The Stop button and Agent > Stop now share a `Request_Stop` helper in
`Coyote_App.Frontend.GUI`. For a local root selection it acts on the GTK task
at click time: it sets the new `Stop_Pending` flag, closes the open thinking
section and active step (`End_Thinking`, `End_Step`, flushing the decoder
tail), and reports "stopping" in the status bar, agents tree, and registry
before handing the abort request to the session reference. While
`Stop_Pending` is set, `Apply_Update` retains but does not apply trailing
`Append_Text`/`Append_Thinking` fragments, block finalizers, step and turn
footers, action strips, and status/context updates for the local agent
stream, so a queued delta backlog can no longer keep the thinking section
alive after the click. The `Complete_Request` handler clears `Stop_Pending`,
so the real turn-end notice, completion (Aborted), "ready" status, and Idle
mode apply in their queued order and the agents tree reports the final
"aborted" lifecycle state. Subagent selections keep the RPC Stop path and
worker status mirrors are unaffected.

New display-backed case `Coyote.GUI stop during thinking ends the stream at
once` (`test/src/coyote_app_frontend_gui_tests.adb`) drives the RPC event
stream, invokes `Request_Stop`, and asserts the immediate "stopping" status
and closed step, the suppression of trailing thinking deltas and finalizers,
and recovery at `Request_End`/Mode/Status. Testing accessors added in
`Coyote_App.Frontend.GUI.Testing` (`Request_Stop`, `Stop_Pending`,
`Root_Status_Text`, `Conversation_Step_Open`, `Conversation_Completed`) and
`Coyote_GUI.Conversation_Stack.Testing` (`Step_Open`). Verification: full Xvfb
suite 1175/1175, zero failures/errors, 200.578313 s cumulative; GTK
interaction checks 9/9 with runner containment PASS. Evidence:
`plan/evidence/stop-thinking-2026-11-29/`. Not an acceptance.

## 2026-11-29 — Batched idle drain for replay and stream floods (PCR-161)

`Coyote_App.Frontend.GUI`'s GLib idle drain applied one queued update per
callback, so session-history replay and streaming floods paid a main-loop
round trip (and an auto-scroll viewport jump) per update. `Drain_Idle` now
dequeues up to 256 updates per callback before yielding, keeping the queue's
`Idle_Done` registration contract unchanged. Replay still constructs widgets
on the GTK main task (PCR-128 `Text_Safety` binding preserved); deferred or
lazy conversation realization is not implemented.

Verification: full Xvfb suite 1176/1176 (199.14 s wall), GTK interaction
checks 9/9 with runner containment PASS. See PCR-161. Not an acceptance.


## 2026-12-01 — Follow-mode click protection and per-strip Fork buttons (PCR-162)

Reported symptom: clicking the Fork button while auto-scroll was enabled
scrolled the conversation to the bottom without forking; disabling auto-scroll
made the same click work. Root cause was a GTK click-gesture race: follow-mode
snapping teleported content between pointer press and release, so the button
received the press but the release no longer completed on it and GTK cancelled
the activation without emitting `clicked`. `On_Native_Fork` and
`Session_Lister.Fork_Session` were never involved.

`Coyote_GUI.Conversation_Stack` now tracks action-button presses
(`Protect_Action_Button` on every Fork, Canvas and abort action button) and
`Scroll_To_End` refuses to snap while a press is in progress or a search is
navigating; `Set_Following`/`Set_Searching` own that state. A watchdog timer
releases presses whose release is lost (destroyed widget or broken grab).
Each fork strip owns its own button instance with its own callback payload,
replacing the single stale `Fork_Button` field whose accessor returned only
the most recently created button.

`Coyote_App.Frontend.GUI` routes viewport gestures through
`Note_Viewport_Gesture`: wheel, touchpad and j/k/g/C-d/C-u moves adopt the
reached position (away from the bottom detaches the auto-scroll preference
and its View menu check; returning to the bottom re-attaches); un-commanded
motion can only detach, so the fold cannot move under a reader or a click in
progress. The View menu remains an authoritative control through
`Set_Auto_Scroll`, which keeps the preference, the stack follow mode and the
check item in agreement.

Testing accessors added in `Coyote_GUI.Conversation_Stack.Testing`
(`Fork_Button_Count`, indexed `Fork_Button`, `Viewport_Adjustment`,
`Snap_Held`) and `Coyote_App.Frontend.GUI.Testing` (`Auto_Scroll`,
`Auto_Scroll_Item`, `Conversation_Vadjustment`, `Conversation_Fork_Button`,
`Conversation_Following`). Four new display-backed cases cover follow-mode
gating, press-held snapping with click/drag-off/broken-grab completion,
per-strip fork buttons and payloads, and gesture-driven auto-scroll with menu
mirroring.

Verification: full AUnit suite 1180/1180, zero failures/errors, 217 s wall
under Xvfb (1920x1200); GTK interaction checks 9/9 with runner containment
PASS; HTTP-timeout lifecycle harness PASS. Evidence:
`plan/evidence/autoscroll-fork-click-2026-12-01/`. Scoped developer
verification only; no live-provider, interactive desktop or acceptance
testing performed.

## 2026-12-02 — Scroll responsiveness quick wins (per-append show, batched snapping, O(1) link-hover refresh)

Investigation of long-session scrolling found three compounding hot paths:
every conversation append ran a recursive `Show_All` over the entire
transcript subtree; every applied update snapped the outer viewport
adjustment (up to 256 snaps per idle batch, one per replayed update); and
every text view connected its own scroll-adjustment callback that queued a
full redraw of that view on every scroll tick and re-ran a pointer hit test
in its draw handler — effective whole-conversation invalidation per tick,
growing with session length.

`Coyote_GUI.Conversation_Stack` now shows only the subtree each append site
builds (`Show_All` on the new section, step frame, footer, fork strip or tool
card; `Show` for single labels, the exchange box and tool-flow container).
This preserves the PCR-091 no-show-all contract because `Show_All` on a new
subtree still honors `no-show-all` children (math area/fallback, tool elapsed
row, canvas feedback). The tool card also shows its internal GtkFlowBox
wrapper child after insertion.

`Coyote_App.Frontend.GUI` coalesces follow-mode snapping: `Apply_Update_Visible`
no longer snaps per update; `Drain_Idle` snaps once per drained batch and
`Replay_Selected_History` snaps once at the end of a replay. Follow/search/
gesture guards (PCR-162) are unchanged.

`Coyote_GUI.Markdown_Links` replaces per-view scroll slot callbacks
(`Slot => Self`) with one shared `On_Scroll` handler per scrolled-window
adjustment. A scroll tick now performs a single pointer→view resolution
(`Gdk.Window.Get_User_Data` on the pointer window) and hit-tests only the
view under the pointer, updating hover cursor/tooltip state without any
`Queue_Draw`; the per-view `On_Draw` hover refresh remains as the redraw-path
backstop. Registration stays idempotent.

Verification: root and test development builds pass; full Xvfb suite
1181/1181, zero failed assertions or unexpected errors, 225.34 s wall
(3min 45.28s cumulative); `check-gtk-interactions.py` 9/9 including
link-click and link-hover; `check-gtk-interaction-runner.py` containment
PASS. The new display-backed case
`Coyote.GUI.Conversation_Stack appends show only new subtrees` covers
append-time visibility and mapping of text, exchanges, step frames, fork
strips, late tool thumbnails and tool image fallback after the removal of
the whole-transcript `Show_All`; the focused
`Coyote.GUI.Conversation_Stack` pass is 63/63. Developer self-evaluation;
no qualification or acceptance implied.

## 2026-12-05 — Prompt-box steering for the selected live agent

Send submits text locally for an active main run or via `Steer` over local
RPC for an active subagent. An idle main agent still starts a new turn.
Command IDs associate queued, applied, or rejected delivery results with
pending drafts. Late results do not clear newer or differently targeted
text; rejected input remains in the composer or is recoverable from the
target conversation. Completed and disconnected subagents remain available
for review but cannot receive new messages.

The full Xvfb suite passed 1,198/1,198, including the GTK tests for local
Send, Send through a live RPC connection, and draft retention on terminal
transition. GTK interactions passed 9/9; the runner fault-containment
self-test passed with its deliberate crash and timeout cases. The installed
binary was not updated.

## 2026-12-05 — Organized persistent GTK status footer with effective subagent model

The GTK status bar is now an organized, persistent footer built from three
`Gtk.Flow_Box` groups with a thin separator after the activity group. Each
group keeps whole fields together and wraps onto another line at narrow
widths instead of clipping. Every text-field value is a fixed, read-only,
selectable and copyable `GtkEntry` with a mnemonic caption and a full-value
tooltip, and fields are never removed when a value is unavailable.

The **Activity** group holds a 150-pixel-wide, vertically scrolling
non-editable wrapping `Gtk.Text_View` of recent non-critical lifecycle
messages (newest first, at most 60 retained, scroll returned to the top on
selection and reset rebuilds), the `Tools` field (`N completed, M running`),
and a `Context used` progress meter that shows SI token counts against the
limit and a percentage, or `Unavailable` with an empty fraction when the
limit is unknown. The **Model and settings** group holds `Current model`,
`Subagent model`, `Thinking`, and `Sandbox`. The **Session** group holds
`Working directory` and the full `Session` identifier.

`Coyote_App.Dispatch.Publish_Status` now sends one typed
`Coyote_GUI.Set_Status_Snapshot` (model, thinking, sandbox, working
directory, session id, tools completed/running) alongside the
`Format_Status` line used by the base frontend default for Plain output.
`Set_Context_Progress` stays a separate update. The GUI frontend caches these
snapshots and the bounded lifecycle message list per runtime agent, so status,
activity, tool counts, and context occupancy follow the selected agent and
are not built from retained conversation history; replay and clear cannot
overwrite them with historical status text. A session resume still seeds the
restored session's context occupancy, and switching agents re-renders that
agent's cache. RPC workers publish the same snapshot fields and the GTK RPC
decoder rebuilds the typed snapshot.

The `Subagent model` field now always reports the model a newly launched
subagent would resolve to without an explicit `--model`, not only while an
override is active. The agent task publishes
`LLM.Agent.Effective_Subagent_Model` (read-only, never raising, empty when
nothing resolves) as `Set_Subagent_Model_Readout` at bootstrap and after
override, New Session, settings-save, and catalogue-refresh boundaries. The
resolution order is the ephemeral `COYOTE_SUBAGENT_MODEL` override, then the
persistent subagent preference, then the ordinary normal-launch fallback
(default provider/model, then a slash-qualified `defaultModel`, then the
first catalogue entry). The GTK drain appends `(Override)` only when the
environment override is non-empty, so a preference-derived or fallback value
is never mislabeled. `Current model` still comes from the selected agent's
snapshot.

Status-area contextual Help still resolves to the Status Area topic, every
field participates in Click for Help, and the Overview topic is retained. The
Status Area and Agent Controls Help pages were updated to describe the
groups, the meter's unavailable state, field empty states, selected-agent
scope, wrapping, and the effective subagent model with its `(Override)`
label.

Both development builds passed. The final AUnit run under Xvfb with GTK
criticals fatal passed 1,199/1,199, including selected-agent snapshot and
context isolation, terminal worker updates, visible scrollback at 560 pixels,
and model override/default/fallback precedence. GTK interactions passed
9/9 and the runner's fault-containment self-test passed. The Help harness
passed its AUnit, Mallard validation/link and CLI checks. No live-provider
run or interactive desktop acceptance was performed; the installed binary
was not updated.

## 2026-12-05 — Sandbox Profiles device category (PCR-167)

The existing path editor now supports Allow devices. Device rows participate
in draft comparison, validation, Save, and reload without changing the
active-session chooser. The path dialog explains that all commands using the
profile can use granted devices; built-in Help describes the same boundary.

## 2026-12-06 — Two-record subagent stdout (PCR-168)

Plain, RPC, and GUI subagents share `Coyote_App.Worker_Stdout`. After cleanup,
they write a session identity record with the exact retained path (or null),
then one outcome record. Diagnostics remain on stderr. Ordinary `--one-shot`
output keeps its single-record format. The loopback steering and HTTP
lifecycle fixtures verify the new protocol without a live provider.

## 2026-12-06 — Compact GTK status and context footer

The selected agent's latest lifecycle message now appears in a single-line,
read-only `Status` entry with selection, copy, and a full-value tooltip.
The activity scrollbar and message history were removed. Agent selection,
reset, and replay isolation retain their existing behavior. The context
meter draws the token counts and percentage inside the native progress bar
instead of using a separate row. The exact-count tooltip and the empty
`Unavailable` state are unchanged. The Help, requirements, and design
text describe the new footer.

Both development builds passed. The Xvfb `Coyote.GUI` suite passed 153/153
with GTK criticals fatal, including copy, wrapping at 560 pixels, and the
inline meter layout. GTK interactions passed 9/9, the runner containment
self-test passed, and the Help harness passed. The installed binary was
not updated.

## 2026-12-06 — Natural-width status-footer packing

The status footer's existing three groups now use the internal
`Coyote_GUI.Footer_Group` GTK helper
(`src/coyote_gui/coyote_gui-footer_group.ads/.adb`). It measures each caption
and value at its natural width for the current font and theme, then packs
whole fields left-to-right. When the next field does not fit, the group starts
a new line; spare space remains trailing instead of stretching fields. A
field is ellipsized only when its natural width exceeds a line by itself, and
its complete value remains selectable, copyable, and available in a tooltip.
Text-field values are single-line framed selectable labels rather than
entries. The `Context used` meter derives its width from its readout and theme
so the token and percentage text stays inside the bar. No fixed pixel width,
character count, or field-count cap governs the layout.

The application and test development builds passed. Under Xvfb with GTK
criticals fatal, the GUI frontend group passed 43/43. The compact footer
regression also passed on Breeze, Adwaita, and Adwaita Dark; it checks
natural-width packing, narrow-window ellipsis, copying the full value, inline
meter geometry, and zoom. GTK interactions passed 9/9, the runner containment
self-test passed, and the Help harness passed. An earlier full-suite attempt
reported 1,169 passes before timing out in the Conversation Stack tests; the
two queued-image cases at that point passed individually. No full-suite pass,
formal qualification, or acceptance is claimed. Requirements are unchanged.

## 2026-12-06 — Width-adaptive GTK status footer

The Activity, Models, and Session groups now share a natural-width flow.
They sit side by side when they fit and wrap in reading order otherwise.
A group wider than the available line still wraps its fields internally.
Wider gaps distinguish groups without a full-width divider. No status
fields, copy behavior, or contextual Help targets were removed.

Both development builds passed. Under Xvfb with GTK criticals fatal,
153/153 GUI tests passed. The compact footer regression covers one,
two, and three group rows and resizing back to one, and passed with
Adwaita, Adwaita Dark, and Kokodi. GTK interactions passed 9/9, the
runner containment self-test passed, and the Help harness passed.
At 1920×1080 under Xfwm, an offline fixture showed two rows at default
zoom and one after zooming out, with all fields present in both cases.
The installed binary was not updated.

## 2026-12-06 — Borderless GTK status readouts

The status footer's text values now sit directly beside their captions as
borderless, selectable labels. Copy, full-value tooltips, contextual Help,
and natural-width wrapping remain; the `Context used` meter is unchanged.
The layout regression checks that the value is not wrapped in a frame.

Both development builds passed. With GTK criticals fatal under Xvfb, the
GUI suite passed 153/153; the compact footer and layout regressions also
passed on Kokodi. GTK interactions passed 9/9, the runner containment
self-test passed, and the Help harness passed. The installed binary was
not updated.

## 2026-12-06 — More readable GTK status captions

Bold captions distinguish all nine field names, including `Context used`,
from their values. A 4-pixel gap still pairs each caption with its value;
16-pixel gaps separate fields within a group, and 24-pixel gaps separate
groups. Wrapped rows at both levels have 4-pixel gaps. The footer keeps
its theme colors, borderless values, natural-width wrapping, tooltips,
and copy behavior.

Both development builds passed, as did 153/153 GUI tests under Xvfb with
GTK criticals fatal. The layout and compact-footer tests also passed with
Kokodi and Adwaita Dark. GTK interactions passed 9/9, the runner containment
self-test passed, and the Help harness passed. Developer visual review used
an offline fixture at 640 and 1920 pixels; the previews are in
`obj/status-preview/`. The installed binary was not updated.

## 2026-12-06 — Shared picker is the sole thinking selector; subagent thinking readout

`Agent → Models...` now opens the shared model picker with the current
session's model and thinking and enqueues the combined `Set_Model`
item for the current session. `Agent → Subagent Model...` uses the same
picker with the default-model and inherit-thinking choices, then enqueues
the combined `Set_Subagent_Model` item targeting the root coordinator. The
item carries independent `Override_Spec` and `Override_Thinking` values and
publishes `COYOTE_SUBAGENT_MODEL` and `COYOTE_SUBAGENT_THINKING_LEVEL`.
`Use default model` clears only the model override, inherit clears only the
thinking override, and explicit `Off` is distinct from inherit. The picker
has no default response: selection commits only through `_Select`.

The Preferences dialog keeps two shared-picker buttons for the default model
and default subagent model. Their model and thinking choices are drafts until
Save, which persists `defaultThinkingLevel` and
`defaultSubagentThinkingLevel`; Cancel discards both. The standalone
Preferences thinking field and the Agent Thinking Level submenu with
`Ctrl+1` through `Ctrl+6` are not present.

`Publish_Subagent_Settings` enqueues `Set_Subagent_Settings_Readout` with
`Text` = effective model and `Text2` = effective subagent thinking; this is
the current name, superseding the former `Set_Subagent_Model_Readout` name
recorded in the 2026-12-05 footer entry. Each string
carries its own `(Override)` marker when its corresponding runtime override
is active. The footer keeps the selected agent's
own `Thinking`; `Subagent model` and `Subagent thinking` are
coordinator-global. New physical windows clear `COYOTE_THINKING_LEVEL`,
`COYOTE_SUBAGENT_MODEL`, and `COYOTE_SUBAGENT_THINKING_LEVEL`.

Development application and test builds passed. Focused Xvfb AUnit passed
17/17 (picker, footer, and queue). The GTK interaction and runner checks,
Help widget tests, Mallard validation/links, and CLI Help checks passed.
The full Xvfb run was interrupted after a sandbox device-bind assertion
and a stall; a separate full run without a display timed out during
provider retry tests. No full-suite pass or visual acceptance is claimed.

## 2026-12-06 — GUI layout test shutdown cleanup

The layout and shutdown test now expects five model-footer fields, including
`Subagent thinking`. If an assertion fails before normal shutdown, the test
stops the frontend's RPC task and destroys the window before re-raising the
exception. This lets AUnit report the failure instead of waiting indefinitely
for the RPC task at Ada task finalization. Production code is unchanged.

With the old count and the new cleanup, the isolated Xvfb test reported the
expected assertion failure without timing out. With the corrected count, the
isolated test and the full Xvfb AUnit suite passed (1,223/1,223). The GTK
interaction suite (9/9) and its runner containment self-test also passed.

## 2026-12-13 — Cache reuse rate status meter (PCR-169)

The activity group places the native `Cache reuse rate` meter next to
`Context used`. It shows the selected agent's latest completed model call,
including tool-use stops, using cached prefix reads divided by that call's
normalized input. The bar shares the context meter layout but not its data.
The typed status snapshot and worker RPC carry the measurement per agent.
Resumed sessions restore it when possible; a reset or missing telemetry
shows `Unavailable`, distinct from a reported `0%`.

Development application and test builds, full Xvfb AUnit (1,244/1,244),
GTK interactions (9/9), runner containment, and Help checks passed.

## 2026-12-13 — Final Turn summary cache meter (PCR-170)

The GTK final Turn summary uses the same native `Cache reuse rate` meter
as the live status bar, but freezes the final model call's counts. The typed
snapshot and optional worker footer metrics carry both counts. A confirmed
zero remains visible and a missing or invalid measurement is omitted. The
meter does not need the model context limit. Step and Plain summaries are
unchanged.

Development builds, full Xvfb AUnit (1,254/1,254), GTK interactions (9/9),
runner containment, and Help checks passed.

## 2026-12-13 — Step summary cache meter (PCR-171)

Step summaries show the same cache reuse meter as final Turn summaries,
using the cache reads and normalized input from the call that launched
that step's tool batch. The existing typed footer and worker RPC carry
these counts. Replayed summaries use the same assistant record; a measured
zero renders and a missing pair is omitted. Final Turn summary and live
status behavior, footer timing, Plain output, and saved format do not change.

Development builds, full Xvfb AUnit (1,259/1,259), GTK interactions (9/9),
runner containment, and Help checks passed.
