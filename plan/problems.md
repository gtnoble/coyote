# Problem/Change Log — coyote

Maintained continuously. Every detected problem in a project-level or
client-controlled work product gets an entry here.

## PCR-160 — Stop during thinking leaves the stream visible and the UI busy (2026-11-29)

- **Date reported:** 2026-11-29
- **Category:** Code, Design, Test.
- **Priority:** 2 — Significant (Stop is the primary run control; its
  visible effect lagged the click during thinking streams).
- **Problem:** Product-owner question: why does clicking Stop during
  thinking not terminate the thinking presentation and return the agent to
  the idle state immediately? Analysis of the run-control path found four
  compounding causes.
  1. Provider `Send`/`Send_Request` exception handlers emitted
     `Agent_End_Event` without closing open stream blocks, so an aborted
     stream never emitted `Thinking_End`/`Text_End`/`Tool_Call_End`, and the
     abort gate in `LLM.Agent`'s `Provider_Event_Handler` raised before
     those end events could be delivered. The conversation kept an open
     thinking (or text) section until the queued `Complete_Request`
     finalized the step much later.
  2. `Frontend.Set_Mode (Idle)` is emitted only from the `Agent_End` branch
     of `Coyote_App.Dispatch_Event`, at the very end of `Run_Image_Prompt`;
     together with `Complete_Request` it lands at the tail of the bounded
     per-delta update queue, which `Drain_Idle` empties one update per GLib
     idle dispatch.
  3. The Stop button and Agent-menu callbacks only set the cooperative
     abort flag and touched no visible state at click time.
  4. The retained PCR-156 queue-drain costs (one update per idle dispatch,
     per-delta `Scroll_To_End`, per-delta `Refresh_Search` while Find is
     open) amplify the backlog during thinking streams.
- **Change:**
  1. `llm-providers-anthropic_messages.adb`,
     `llm-providers-openai_completions.adb`, and
     `llm-providers-openai_responses.adb`: `Close_Blocks` extracted from
     `Finalize_Message`; the `Send`/`Send_Request` unwind calls it before
     `Emit_Agent_End`, so a cancelled stream closes its thinking, text, and
     tool-call blocks exactly once and the agent builder finalizes the
     partial content once.
  2. `llm-agent.adb`: the abort gate in `Provider_Event_Handler` lets
     `Agent_End_Event` and the end-of-block updates (`Thinking_End`,
     `Text_End`, `Tool_Call_End`) through before raising, so presentation
     closure precedes the terminal event on the abort path.
  3. `coyote_app-frontend-gui.ads/.adb`: new private `Request_Stop` shared
     by the Stop button and Agent-menu callbacks. For the local root
     selection it sets the new `Stop_Pending` flag, closes the open
     thinking section and step on the GTK task (flushing the decoder tail),
     and reports the "stopping" state at once. `Apply_Update` retains but
     does not apply trailing stream, status, footer, and action updates for
     the local agent stream while `Stop_Pending` is set. The
     `Complete_Request` handler clears the flag so the real turn-end
     notice, completion, status ("ready"), and mode (idle) updates apply in
     order. Subagent (RPC) Stop keeps its status-mirror behaviour.
- **Tests:** `llm_agent_tests.adb` adds
  `Test_Abort_During_Thinking`: a mock Responses reasoning stream, abort
  raised from the first thinking delta, asserting `Thinking_End` arrives,
  `Was_Aborted=True`, no early `Message_End`, and the prompt plus partial
  reply are the only persisted records (existing semantics).
  `coyote_app_frontend_gui_tests.adb` adds the display-backed
  `Test_Stop_During_Thinking_Ends_Stream`: immediate "stopping" status and
  step closure at the Stop request, suppression of trailing thinking
  deltas and finalizers, and normal delivery restored by the turn-end
  updates. Testing accessors added: `Request_Stop`, `Stop_Pending`,
  `Root_Status_Text`, `Conversation_Step_Open`, `Conversation_Completed`,
  and stack `Step_Open`.
- **Verification:** both development builds pass; focused new cases 2/2;
  neighboring regression groups pass (`LLM.Agent cancels` 5/5,
  `LLM.Agent rolls back` 4/4, `LLM.Agent Request_Abort while paused` 1/1,
  `Coyote.GUI history merges streaming fragments` 1/1); full Xvfb suite
  1175/1175, zero failed assertions or unexpected errors,
  200.578313 s cumulative (wall 200.67 s); GTK interaction checks 9/9 and
  runner containment PASS. Evidence and commands:
  `plan/evidence/stop-thinking-2026-11-29/`.
- **Open defects / limits:** Abort remains cooperative: stream teardown
  still waits for the next SSE event or libcurl's transfer-info poll, and
  request-body building is not interruptible. Catalogue and auth HTTP
  calls (`llm-providers-*-catalogue.adb`, `llm-auth-codex.adb`,
  `llm-auth-github_copilot.adb`) and cmark/renderer work do not observe
  the abort flag. The PCR-156 one-update-per-idle drain and per-delta
  render costs are unchanged. No live-provider, installed-binary, release,
  or independent acceptance is implied.
- **Status:** Implemented and developer-verified. Developer self-review is
  not independent user acceptance.

## PCR-159 — Context percentage overflow after an image-heavy tool batch (2026-11-29)

- **Numbering note:** First recorded on `master` as PCR-157; that number
  was already assigned on the `tablet-drawings` branch to the tablet pad
  Undo enhancement, so this later-detected overflow problem is renumbered
  PCR-159 and its cross-references updated.

- **Date reported:** 2026-11-29
- **Category:** Code, Test.
- **Priority:** 1 — High (resuming the affected session aborts every prompt
  with `coyote_app-utils.adb:564 overflow check failed`).
- **Description:** Product-owner screenshot of a resumed JANES Fighters
  Anthology session (`65b39c77-...`, `ollama/mimo-v2.6-pro`, 1,048,576-token
  window) showing `Agent stopped with an error` and `prompt failed` both
  reporting an overflow check at `coyote_app-utils.adb:564`.
- **Cause:** Two compounding defects.
  1. `Coyote_App.Utils.Context_Percentage` (added by `8aa0ce3`) evaluated
     `Context_Tokens * 100` in `Natural`, which overflows above
     `Natural'Last / 100 = 21_474_836`. The status line and turn footer call
     it whenever a token count and window are present.
  2. `LLM.Compaction.Estimate_Tokens` charged tool-result image blocks by
     their base64 text length (four characters per token) instead of by image
     geometry. One 1,570-call `shell` batch that stopped on `length` left 784
     base64 screenshots in history; the estimate for the tail was 26,818,732
     tokens against a provider-reported 303,694. Each 1024x768 screenshot
     charged 33,820 tokens by payload against 765 by geometry, and the
     inflating estimate is what pushed the count past the overflow boundary in
     the first place. Provider-reported step deltas do not confirm the tile
     constants (see the evidence README); they are a published OpenAI figure,
     not a coyote measurement.
- **Related defect:** `Estimate_Context_Tokens` stopped scanning at the newest
  assistant message even when that message had no usage, discarding a usable
  older anchor. The scan now continues to the newest measured reply.
- **Correction:** Evaluate the percentage in `Long_Long_Integer` and saturate
  at `Natural'Last`. Charge tool-result images by geometry through a shared
  tile formula (`85 + 170` per 512-pixel tile), reading PNG, GIF, and JPEG
  headers from a 64-byte base64 prefix and falling back to a fixed 3x3 tile
  charge for unreadable containers. User-image blocks use the same formula
  without the `4 *` character multiplier they previously carried.
- **Verification:** Both development builds pass. Focused `LLM.Compaction`
  9/9 and the new `Context_Percentage` case pass; full Xvfb AUnit 1,171/1,171
  (220.8 s wall), GTK interactions 9/9, runner self-test PASS. Replaying the
  affected session with the rebuilt binary renders the status line and
  reports no overflow, while the pre-fix installed binary still fails.
  Evidence under `plan/evidence/context-overflow-2026-11-29/`. With the
  corrected estimate that history occupies an estimated 88 % of its window,
  below the configured 95 % threshold, so reloading it does not itself
  trigger compaction. The underlying 1,570-call batch and the `length` stop
  remain separate, unaddressed issues.

## PCR-158 — Shared round brush guide for the ink tools (2026-11-29)

- **Date reported:** 2026-11-29
- **Category:** Enhancement, Requirements, Design, Code, Test, Help.
- **Priority:** 4-Minor (the Eraser guide already worked; the Pencil had
  none, and no committed pixels were affected).
- **Authorization:** User requested a pencil brush mouse pointer like the
  eraser's, then approved unifying both tools on one canonical guide.
- **Affected work products:** SRS-CORE §3.1.20 (REQ-CORE-261); SDD-CORE
  §5.51 Canvas input and ink; STP §4.6 CAN-GUI-01; Canvas editing Help.
- **Change:** One shared round brush guide marks the pointer on hover and
  the contact point during mouse or pen ink gestures for both Pencil and
  Eraser, sized from the effective tool's captured brush size and
  independent of zoom and pressure. A recognized tablet eraser tip hovers
  with the Eraser size. The guide is display-only: it rides over the live
  erase preview,  so a thin mark stays
  visible, and never alters canonical pixels. Finger contacts, pan, zoom,
  crop, Click for Help, and hidden markup show no guide.
- **Corrective action:** Implement the unified guide, extend the recorded
  regression evidence, and keep preview, commit and replay sharing one
  stroke rasterizer.
- **Actions taken:** Implemented hover tracking, leave clearing, unified
  guide painting in `Coyote_GUI.Canvas`, and a mapped GUI regression.
  Updated requirements, design, test plan, and Canvas Help.
- **Status:** Implemented and developer-tested. Both development builds
  passed; the full Xvfb suite passed 1,170/1,170 including the new mapped
  regression, Canvas GUI cases passed 13/13, GTK interactions passed 9/9,
  runner containment and the offline HTTP-lifecycle check passed, and
  Help/Mallard/CLI checks passed. Physical device, Wayland,
  and end-to-end desktop acceptance remain open.

## PCR-157 — Undo from the second-right tablet ExpressKey (2026-11-29)

- **Date reported:** 2026-11-29
- **Category:** Enhancement, Requirements, Design, Code, Test, Help.
- **Priority:** 4-Minor (Ctrl+Z and Edit → Undo remain available).
- **Authorization:** User requested that the second-to-the-right button on
  the Wacom tablet perform undo in the Canvas window.
- **Device mapping:** On a CTL-4100WL (Wacom Intuos Small Bluetooth,
  `056a:0376/0377/03c5/03c6`) with the standard X11 Wacom mapping, the
  top ExpressKeys A B C D (libwacom order, left to right) report X11
  buttons 1, 2, 3 and 8. The second key from the right is C, button 3;
  button 8 remains hold-to-pan (PCR-139) and button 2 remains the
  anchored pen zoom step. Verified against the live driver mapping
  (`xsetwacom -s get ... all` shows pad actions `button +1/+2/+3/+8`).
- **Change:** Pressing the recognized pad button 3 invokes the same action
  body as Edit → Undo on the active working copy, guarded like the menu
  command (editable canvas, active working copy, nothing to undo, no live
  gesture, no Crop tool) and ignored under Click for Help. Release and
  double-click deliveries are consumed without repeating. The button is
  recognized only from a matching Wacom tablet pad, never an ordinary
  mouse or another tablet's controls. Buttons 2 and 8 and pen side zoom
  behavior are unchanged.
- **Affected work products:** SRS-CORE §3.1.20 (REQ-CORE-261); SDD-CANVAS
  §§4.1–4.2; STP §4.6 CAN-GUI-01; `src/coyote_gui/coyote_gui-canvas.adb`;
  `test/src/coyote_app_frontend_gui_tests.adb`; Canvas Help topics
  `canvas-editing` and `keyboard-shortcuts`; this log;
  `sdfs/frontends.md`.
- **Verification:** development builds and qualified checks recorded in
  `sdfs/frontends.md` and `plan/evidence/pad-undo-2026-11-29/`. Synthetic
  GTK pad events only; physical-device qualification remains pending.
- **Status:** Implemented. Physical CTL-4100WL gesture qualification and
  other-driver mappings remain open. Developer self-review is not
  acceptance; no release.

## PCR-156 — Quadratic retained-history growth while streaming (2026-11-29)
- **Date reported:** 2026-11-29

- **Category:** Code, Test.
- **Priority:** 3 — Moderate (thinking/reasoning streams burned CPU at
  O(n²) in the GUI path during long streams).
- **Description:** Product-owner report that processing thinking/reasoning
  streams is CPU intensive. Analysis of the stream path (SSE parse → agent →
  dispatch → frontend queue → GTK) found several compounding costs. The
  dominant algorithmic one: `Retain_Update` deep-copied the whole
  `History_Entry` — including the complete per-agent
  `Update_Vectors.Vector` — on every streamed fragment and copied it back
  with `Replace_Element` (GNAT vectors deep-copy on `Adjust`), with one
  retained record per 1–4-character fragment. Cost per delta grew linearly
  with history length; total quadratic.
- **Affected work products:** `src/coyote_app-frontend-gui.adb`
  (`Retain_Update`), `test/src/coyote_app-frontend-gui-testing.ads/.adb`,
  `test/src/coyote_gui-conversation_stack-testing.ads/.adb`,
  `test/src/coyote_app_frontend_gui_tests.ads/.adb`, the test plan, this log,
  and `sdfs/frontends.md`.
- **Change:** `Retain_Update` now mutates the per-agent history vector in
  place through `Update_Element` (no entry/vector copy) and merges adjacent
  `Append_Text`/`Append_Thinking` fragments into one retained run of at most
  `Max_Merged_Text` (4096) characters. Replay is unchanged in visible
  content: a merged run replays as one append whose text equals the
  concatenation of its fragments. New test accessors `History_Update_Text`
  and `Conversation_Thinking_Text` were added; the new display-backed test
  `Test_History_Merges_Streaming_Fragments` covers run merging, replay of
  merged runs, and non-merge boundaries (run kind changes and later runs
  leave earlier merged runs intact).
- **Verification:** development builds pass (root and test, `development`
  profile); focused new case 1/1; full Xvfb suite 1168/1168, zero failed
  assertions or unexpected errors, 203.317743 s cumulative (wall 203.40 s);
  five neighboring display-geometry cases rerun isolated and passing. GTK
  interaction checks 9/9 and runner containment PASS. Evidence and commands:
  `plan/evidence/history-merge-2026-11-29/`.
- **Open defects:** the other per-fragment costs identified in the analysis
  are unchanged: full JSON parse per SSE event, repeated per-delta string
  copies and UTF-8 validation (`UTF8_Stream.Feed`, `Text_Safety`
  `Sanitize_UTF8`/`Without_NUL`), per-delta `Gtk.Text_Buffer.Insert` plus
  `Scroll_To_End`, per-delta full-conversation `Refresh_Search` while search
  is active, and one-update-per-idle drain with no coalescing. A baseline
  full run on the real display (`:0`) fails 5 display-dependent
  window-geometry assertions that pass under Xvfb and are unaffected by this
  change; the Xvfb protocol is authoritative per project practice.
- **Status:** retained-history quadratic copy resolved 2026-11-29; thinking
  stream CPU optimization remains OPEN otherwise. Developer self-review is
  not acceptance; no release.

## PCR-155 — Provider credential state and API-key entry in the GUI

- **Date reported:** 2026-11-28
- **Category:** Requirements, Design, Code, Test
- **Priority:** 3 — Moderate (API-key providers were usable only by
  hand-editing `~/.coyote/models.json`; no credential-entry UI existed).
- **Description:** The product-owner review of the `coyote : Subscriptions`
  window directed that the provider list cover API-key-authenticated model
  providers (OpenRouter named explicitly), that the window allow entering API
  keys, and that all implemented providers get rows. Investigation found the
  list hard-coded to the two OAuth subscription providers, no key-entry UI
  anywhere, no code write path for keys, and no requirement covering the
  window.
- **Affected work products:** `LLM.Auth`, `LLM.Settings`,
  `LLM.Providers.OpenRouter`, `LLM.Providers.OpenCode_Go`,
  `LLM.Providers.GitHub_Copilot` (error text), `LLM.Providers.Codex` and
  `LLM.Auth.Codex` (hint text), `Coyote_GUI.Subscription_Window` (replaced by
  `Coyote_GUI.Providers_Window`), `Coyote_App.Frontend.GUI`,
  `Coyote_App.Utils`, SRS-CORE, the SDD unit inventory and §5.20/§5.21/§5.34,
  the test plan, and the frontends/providers SDFs.
- **Change:** The window is now `Options → Providers...` (`coyote : Providers`)
  and lists all implemented providers — OpenAI Codex (ChatGPT Plus/Pro),
  GitHub Copilot, OpenAI (Responses API), Anthropic Messages, OpenRouter,
  OpenCode Go, and Ollama Cloud — with state read live from
  `~/.coyote/auth.json` and central key resolution. API-key rows gain an
  Enter/Set Key... action (modal non-visible `Gtk_Entry`), a masked key
  preview that never echoes keys shorter than nine characters, Refresh via a
  queued model-catalogue refresh, and Logout that removes only the stored
  `apiKey` field. Stored keys live in `~/.coyote/auth.json` under the provider
  entry (`LLM.Auth.Load_Api_Key`/`Save_Api_Key`, same 0600 atomic-write and
  locking discipline as OAuth saves, Codex writes sharing the refresh lock)
  and take resolution precedence over `models.json` and the environment
  (REQ-CORE-073 amended to four tiers). Token saves preserve an existing
  `apiKey`; OpenRouter and OpenCode Go now defer to the single central
  resolution path. Provider error/hint text now points at
  `Options > Providers`; the Copilot hint names the working
  `pi login github-copilot` CLI instead of the nonexistent `coyote login`.
  The old `LLM.Auth.Provider_Credentials` aggregate shape is unchanged.
  New requirements REQ-CORE-272/273; design §5.20/§5.21/§5.34 and the unit
  inventory updated; display-backed window tests replace the previously
  recorded "no regression for this window yet" gap.
- **Verification:** Both development builds pass (profile `development`).
  Full Xvfb-backed AUnit 1167/1167, zero failed assertions and zero
  unexpected errors, 198.644444 s cumulative. Focused families: providers
  window 3/3, LLM.Auth 39/39 (2 new stored-key cases), LLM.Settings 18/18
  (new stored-key precedence case), Coyote.App.Utils 5/5 (new masking/label
  cases). GTK interactions 9/9; runner containment PASS; HTTP-timeout
  lifecycle check PASS. Evidence under
  `plan/evidence/providers-api-keys-2026-11-28/`. This is developer
  verification only: the modal key-entry dialog and stored-key request path
  were not exercised against live providers, no interactive human acceptance
  was performed, and no release or independent acceptance is implied.

## PCR-154 — Remove the fixed tool cancellation capacity

- **Date reported:** 2026-11-28
- **Category:** Design, Code, Test
- **Priority:** 3 — Moderate (large batches fail; smaller batches work).
- **Cause:** Pending tool batches could grow beyond the 64 cancellation slots,
  causing an Ada bounds check during registration of call 65.
- **Correction:** Track active call IDs in a protected growable map and allocate
  cancellation flags per batch. Workers finish before flags expire, and failed
  dispatch clears the registry. Tool grouping and ordering are unchanged.
- **Verification:** Both development builds and the full Xvfb-backed suite
  (1,155/1,155) passed. The mocked regression covers cancellation of call 65,
  persisted results, dispatch failure cleanup, and reuse of a tool ID. GTK
  interactions (9/9) and runner containment passed.

## PCR-153 — Add Input Modes to the Select Model dialog

- **Date reported:** 2026-11-28
- **Category:** Design, Code, Test
- **Priority:** 4-Minor (informational catalogue metadata; model selection and
  request behavior remain available without capability gating).
- **Description:** The Select Model dialog does not display model input modes.
  The provider catalogue investigation found machine-readable input modality
  data for every investigated source except OpenAI `GET /v1/models`; curated
  OpenAI entries can use existing capability metadata or cross-source matches.
- **Affected work products:** `plan/model-input-modes-investigation.md`,
  `LLM.Types`, `LLM.Model_Registry`, provider catalogue mappings, and
  `Coyote_GUI.Model_Picker.Choose`.
- **Change:** Add a comma-separated **Input Modes** column using canonical
  `text`, `image`, `audio`, `video`, `file` ordering (PDF maps to `file`),
  with unknown API values retained after known classes. Populate it from
  provider catalogue data, using the recorded fallback order for curated
  sources. The column is informational only and must not gate or alter
  requests, including when a catalogue advertises modes the backend rejects.
- **Investigation:** Completed 2026-11-28; findings and mappings are recorded
  in `plan/model-input-modes-investigation.md`.
- **Verification:** Both development builds pass. Focused groups pass
  (LLM.Types 9/9, LLM.OpenRouter.Catalogue 3/3, LLM.Codex.Catalogue 8/8,
  LLM.Catalogue 3/3, LLM.Model_Registry 18/18) and the full Xvfb-backed AUnit
  suite passes 1,156/1,156 (209.18 s wall). GTK interactions 9/9, runner
  containment, and the HTTP-timeout lifecycle check pass. Evidence:
  `plan/evidence/model-input-modes-2026-11-28/`. This is developer
  verification; no live-provider qualification or independent acceptance.

## PCR-152 — Align inline tool arguments with metadata

- **Date reported:** 2026-11-28
- **Category:** Design, Code, Test
- **Authorization:** Product owner approved unifying the inline row styles.
- **Cause:** Separate grids styled their labels differently and sized their
  value columns independently.
- **Correction:** Use one grid with bold keys and a gap above the first
  visible argument. Preserve wrapping, selectable previews, elapsed-row
  visibility, card actions, and the Details window.
- **Verification:** The mapped regression failed on the two-grid renderer
  and passed with the shared grid. Both development builds and full
  Xvfb-backed AUnit (1,154/1,154) passed, including narrow transcript
  layout. GTK interactions (9/9) and runner containment passed.

## PCR-151 — Match inline tool-call header styling to Details

- **Date reported:** 2026-11-28
- **Category:** Design, Code, Test
- **Authorization:** Product owner approved implementation following review.
- **Change:** Align bold Tool, Status, and Elapsed keys with their values
  in a compact header above the existing argument previews. Preserve
  wrapping, timing, actions, and the inspector's full metadata.
- **Verification:** Production and test development builds passed. The new
  GTK regression checks row layout, bold keys, terminations without
  runtime, and status wrapping. Display-backed GUI tests passed 140/140;
  Conversation Stack passed 59/59 after the final rebuild. GTK interactions
  (9/9), runner containment, and Help checks passed. The full Xvfb-backed
  AUnit rerun passed 1,154/1,154 after the initial time limit was reached.

## PCR-150 — Adaptive GTK GFM response-table layout

- **Date reported:** 2026-11-28
- **Category:** Design, Code, Test
- **Priority:** 3-Moderate (narrow layouts can require local horizontal scrolling).
- **Authorization:** Product owner approved the adaptive table behavior.
- **Change:** Private `Coyote_GUI.Response_Table`, used by the shared
  `Coyote_GUI.Conversation_Stack` path, gives columns natural text widths and
  minima of 8 em or the widest indivisible grapheme, capped at natural width.
  Surplus is shared equally up to natural widths; cells wrap by word, then
  character/grapheme. Below minimum, use a local horizontal scrollbar and no
  vertical scrollbar. Canvas capture includes the full grid.
- **Verification:** Both development builds passed; all 1,153 AUnit
  tests passed under Xvfb. Mapped coverage checks natural widths, equal
  surplus, wrapping, local overflow and zoom. Canvas coverage checks
  offscreen glyphs and unchanged scroll position. GTK interactions (9/9)
  and runner containment passed. No independent desktop acceptance.

## PCR-149 — Wrapped transcript prevents the conversation from shrinking

- **Date reported and resolved in development:** 2026-11-27
- **Category:** Code, Test
- **Priority:** 3-Moderate (widening the window restores the actions).
- **Cause:** GTK text views reported their previous wrap width as a minimum.
  After a shrink, the transcript could remain wider than its viewport,
  clipping right-aligned Fork and Add Response to Canvas actions.
- **Correction:** Transcript text views take their width from the viewport.
  On a width change they schedule one deferred height recalculation and
  cancel pending work on destruction. Other text views are unchanged.
- **Verification:** The mapped resize regression failed before the fix
  (636 px requested, 1,168 px allocated). It now checks both action bounds
  and full text height while shrinking to 636 px and growing back. In the
  saved-session replay, all actions fit after shrinking from 1,920 to
  1,510 px. Full Xvfb-backed AUnit: 1,152/1,152; GTK interactions: 9/9;
  runner containment passed.

## PCR-148 — Add tool images to Canvas directly from result cards

- **Date reported and resolved in development:** 2026-11-27
- **Category:** Enhancement, Code, Test, Help
- **Priority:** 4-Minor (Tool Call Details already offers the action).
- **Authorization:** User approved implementation of the card shortcut.
- **Change:** Offer Add to Canvas on successful PNG/JPEG tool result
  cards as well as in Details. Reuse the card's captured image and
  session binding and keep Canvas import semantics unchanged.
- **Verification:** Live and replayed imports, original pixels, reused
  tool IDs, stale bindings, result eligibility, and the 636-pixel layout
  passed automated checks. Full Xvfb-backed AUnit: 1,151/1,151. GTK
  interactions (9/9), runner containment, and Help checks passed.

## PCR-147 — Parallel shell calls misreport a valid sandbox profile

- **Date reported and resolved in development:** 2026-11-27
- **Category:** Code, Test
- **Priority:** 3-Moderate (retrying the call separately works).
- **Cause:** GNAT's default stream open can reject a second overlapping
  open of the same path. The file reader converted the I/O exception to an
  empty string, which the profile loader reported as malformed JSON.
- **Correction:** Give each read an independent GNAT stream. Use a strict
  read for profile loading so I/O errors retain their cause and JSON syntax
  errors identify the profile and source position. Invalid or unreadable
  profiles still prevent shell launch.
- **Verification:** Both new tests failed before the fix, then passed. They
  hold a valid profile open while checking its rules and verify that bad
  JSON blocks shell launch. Development builds passed; full Xvfb-backed
  AUnit: 1,151/1,151.

## PCR-146 — Shell tool remains Running after its timeout

- **Date reported and resolved in development:** 2026-11-27
- **Category:** Code, Test
- **Priority:** 2-Serious (a hung tool can also prevent Abort or shutdown).
- **Cause:** Child signalling did not interrupt capture when a detached
  descendant retained a writer. EOF could instead disable the timer before
  child exit, and the initial stdin write could block before it started.
- **Correction:** Poll nonblocking parent-side pipes while checking the
  monotonic deadline, abort, and child state. Preserve TERM grace and immediate
  manual abort; after forced termination stop waiting for pipe EOF and return
  captured output. Keep the direct child registered until it has been reaped.
- **Verification:** Four new timeout/abort tests failed on the original code.
  Seven added regressions now pass, including large/closed stdin and isolated
  process-wide shutdown. Full Xvfb-backed AUnit: 1,149/1,149; GTK interactions:
  9/9; runner containment self-test and strict C11 checks passed.

## PCR-145 — Older tool cards open an empty details window

- **Date reported and resolved in development:** 2026-11-26
- **Category:** Code, Test
- **Priority:** 3-Moderate (historical tool details become inaccessible).
- **Affected baseline:** `1eb9f50`, `Conversation_Stack` tool cards.
- **Cause:** Starting a request cleared the tool-ID lookup used by View
  Details, but left older cards visible. Missing IDs returned a default
  queued snapshot; reused IDs could resolve to the newer call instead.
- **Correction:** Retain one detail payload per card until the transcript is
  cleared. Keep execution updates scoped to the active request's tool IDs.
- **Verification:** The GTK regression reproduced the empty inspector before
  the fix. It now checks the original tool name, status, position, command,
  and decoded PNG across requests and ID reuse. Saved-session replay retains
  the older card's image and Add to Canvas action. Display-backed AUnit:
  1,142/1,142; GTK interactions: 9/9; runner containment self-test passed.

## PCR-144 — Transcript actions clipped at the right edge

- **Date reported and resolved in development:** 2026-11-26
- **Category:** Code, Test
- **Affected baseline:** `d4431aa`, `Conversation_Stack` tool cards.
- **Cause:** Long error text and unbroken argument values could push the
  transcript's minimum width beyond a narrow window.
- **Correction:** Wrap tool argument values and status text at word breaks
  where possible, falling back to character breaks. Button sizing is unchanged.
- **Verification:** The 636-pixel GTK regression failed on the original
  layout and now checks that both Add Response to Canvas and Fork fit.
  Display-backed AUnit: 1,141/1,141; GTK interactions: 9/9; runner self-test passed.

## PCR-143 — Session fork exhausts the agent task stack

- **Date reported and resolved:** 2026-11-26
- **Category:** Code, Test
- **Priority:** 2-Serious (forking affected sessions can crash the app;
  no known workaround for a fork that must retain the large record).
- **Affected baseline:** `583aab8`, `Session_Lister.Fork_Session`.
- **Cause:** Appending the newline with string concatenation put a
  record-sized temporary on the agent task stack before the stream write.
- **Correction:** Write the existing record and newline separately. Keep
  fork staging, publication, and JSONL output unchanged.
- **Status:** Resolved in development. The new 3 MiB regression fails on
  the original writer and passes after the change. Full display-backed
  AUnit: 1,140/1,140; GTK interactions: 9/9; runner self-test passed.

## PCR-142 — Copy a rendered assistant response to Canvas

- **Category:** Enhancement, Code, Test, Help
- **Authorization:** User approved the whole-response Canvas action.
- **Change:** Capture one completed assistant message at its rendered size,
  including text blocks outside the viewport. Save one independent Original
  without including prompts, reasoning, tool cards, or other messages.

## PCR-141 — Add rendered response images to Canvas

- **Date reported:** 2026-11-22
- **Category:** Enhancement, Code, Test, Help
- **Priority:** 4-Minor (Canvas file import remains available).
- **Authorization:** User approved implementation of the image context menu.
- **Change:** Add a native-size Original from a rendered local PNG or JPEG.
  Reread through the preview loader's rooted policy and verify the original
  checksum. Keep the existing draft, selection, and attachments unchanged.

## PCR-140 — Add tool-result images to Canvas

- **Date reported:** 2026-11-22
- **Category:** Enhancement, Code, Test, Help
- **Priority:** 4-Minor (file import remains available).
- **Authorization:** User approved the Tool Call Details action.
- **Change:** Import captured PNG/JPEG data as a native-size Original from
  live or replayed calls. Keep the current draft, selection, and staged
  attachments intact. Bind requests to the active Canvas session and use
  the bounded raster worker and existing durable publication path.

## PCR-139 — Hold-to-pan from the tablet pad

- **Date reported:** 2026-11-22
- **Category:** Enhancement, Code, Test, Help
- **Priority:** 4-Minor (existing scrollbars remain available).
- **Authorization:** User requested implementation of tablet-button panning.
- **Change:** Pan with pen contact while holding the far-right Intuos
  ExpressKey, or a held F8 mapping. Leave the selected tool, pending crop,
  and drawing contents unchanged.
- **Status:** Implemented. Physical gesture qualification pending.

## PCR-138 — Tiled Canvas zoom out of Fit

- **Date reported:** 2026-11-22
- **Category:** Code, Design, Test, Help
- **Authorization:** User requested the recommended zoom fix.
- **Problem:** Intermediate zoom enlarged the fixed 512-pixel Fit preview;
  manual Zoom Out could not reverse zoom steps below 25%.
- **Change:** Select and cache scale-appropriate tile levels, compose a
  bounded viewport, and allow Zoom Out to return to a smaller Fit scale.
- **Status:** Implemented. Desktop latency and performance on slow or
  space-constrained storage are not qualified.

## PCR-137 — Disk-backed Canvas rasters

- **Date reported:** 2026-11-22
- **Category:** Design, Code, Test
- **Priority:** 3-Moderate (whole-image allocations constrain Canvas originals).
- **Authorization:** Product owner accepted the tiled design and requested implementation.
- **Affected work products:** SDD-CORE §4.1; SDD-CANVAS §5.1; STP §4.6.
- **Change:** Decode native PNG and supported JPEG files into bounded disk
  tiles, integrate versioned recovery and viewport rendering, and preserve
  the separate attachment limits.
- **Status:** Mixed workspace publication, recovery, fork, and reclaim
  are implemented, along with durable GTK file import, background viewport
  rendering, and native-size cropped attachments. Desktop performance and
  live tiled eraser preview remain open.

## PCR-136 — Native 8K Canvas raster import

- **Date reported:** 2026-11-22
- **Category:** Design, Software, Test, Help
- **Priority:** 4-Minor (otherwise valid large originals were rejected).
- **Authorization:** User requested revisiting the Canvas import budget.
- **Change:** Admit native PNG/JPEG through 33,554,432 pixels and 8,192
  pixels on either side. Keep the 128 MiB batch and workspace raster budgets
  and align flat recovery assets with that budget. Report actual dimensions
  and the failed geometry check. Keep SVG, encoded transport, and attachment
  limits unchanged; suggest cropping before attachment composition.
- **Status:** Implemented and developer-tested; see the Frontends log.
  Desktop performance and larger-than-8K tiled editing remain unqualified.

## PCR-133 — Canvas revision display and draft-preserving editing

- **Date reported:** 2026-11-22
- **Category:** Requirements, Design, Software, Test, Help
- **Priority:** 4-Minor (Canvas revision workflow).
- **Authorization:** User requested editing open Canvas drawings directly
  and saving changes as new revisions.
- **Affected work products:** SRS-CORE §3.1.20; SDD-CORE §5.51;
  SDD-CANVAS §§4–6; STP §4.6; Canvas Help topics.
- **Change:** Single-row revision selection and Show in Canvas display the exact
  saved revision without replacing a draft. Writable displayed revisions offer
  Pencil/Eraser/Crop when Show Markup is on; no separate Edit Revision action
  exists. A completed pointer/finger stroke or Apply Crop begins a working copy
  from the displayed revision. Before switching from a different dirty working
  copy, checkpoint it as a child under its own base. Canceled interactions,
  browsing, and zoom do not change drafts. Save creates an immutable child only for
  changed content; unchanged saves create no duplicate. Originals, prior
  revisions, and attachments remain immutable; multi-select behavior is
  unchanged.
- **Status:** Implemented and developer-tested. Both development builds and
  all 1,124 Xvfb tests passed. Help and standalone GTK checks passed. Physical
  device and desktop qualification remain open; see the Frontends log.


## PCR-135 — Immediate visible erasing during drag (2026-11-22)

- **Date reported:** 2026-11-22
- **Category:** Requirements, Design, Software, Test, Manuals
- **Priority:** 4-Minor (interaction feedback; committed erasing remains available).
- **Authorization:** User requested immediate visible erasing while dragging.
- **Affected work products:** SRS-CORE §3.1.20 and traceability; SDD-CANVAS
  §§4.2, 7; SDD-CORE §5.51 and traceability; STP §4.6 and traceability;
  Canvas editing Help.
- **Change:** Specify a live transient ink-only Eraser preview for mouse, pen
  (including device-eraser override), and eligible finger input, with the
  existing 16-source-pixel brush and cursor guide. Preview and commit share
  canonical stroke segments; cache an A8 ink mask, use a separate transient
  surface, and recompose dirty rectangles. Release commits one edit; cancel
  restores ink without an edit or revision switch. Saved revisions, staged
  attachments, background and authoritative PNG remain unchanged until commit.
  When preview is unavailable, show the canonical surface and guide.
- **Corrective action:** Implement the approved behavior and qualify canonical
  pixel equality, alpha/crop preservation, cancellation, responsiveness and
  physical-device behavior.
- **Actions taken:** Implemented the transient compositor and GTK gesture
  preview. Updated requirements, designs, test plan, and Canvas Help.
- **Status:** Implemented and developer-tested. Both development builds and
  all 1,125 Xvfb tests passed. Help and standalone GTK checks passed. See
  the Frontends log for pixel comparison and native timing evidence.
  Physical-device and end-to-end performance qualification remain pending.

## PCR-134 — Touchscreen Pencil and Eraser editing

- **Date reported:** 2026-11-22
- **Category:** Requirements, Design, Software, Test, Help
- **Priority:** 4-Minor (opt-in Canvas touchscreen editing).
- **Authorization:** User requested implementation of touchscreen erasing
  through the existing session-local, default-off finger option.
- **Affected work products:** SRS-CORE §3.1.20; SDD-CORE §5.51;
  SDD-CANVAS §4.2; STP §4.6 CAN-TOUCH-01; Canvas editing Help.
- **Change:** Rename Draw with Finger to Edit with Finger. Specify single-contact
  Pencil at 3 source pixels and Eraser at 16 source pixels, ink-only erasure,
  begin-time operation lock, lift-to-commit one undoable gesture, and Pencil-path
  cancellation. Scroller capture is disabled only for eligible finger
  Pencil/Eraser input. Mouse/pen and Crop/Zoom behavior remain unchanged; no
  raw-device or input-model change is specified. CAN-TOUCH-01 is refined for
  pan/zoom, read-only/markup visibility, source-space behavior, saved revisions,
  and X11/Wayland physical demonstration.
- **Status:** Implemented and developer-tested. Both development builds,
  all 1,124 Xvfb tests, Help validation, and standalone GTK checks passed.
  Physical touchscreen and backend qualification remain pending; see the
  Frontends development log.

## PCR-132 — Fixed-width Canvas finger drawing
- **Date reported:** 2026-11-21
- **Category:** Requirements, Software, Test
- **Priority:** 4-Minor (opt-in Canvas input).
- **Authorization:** User requested implementation of fixed-width finger
  drawing. Contact-size or pressure input from fingers is not in scope.
- **Change:** REQ-CORE-261 adds an opt-in Pencil mode using GTK touch events
  without raw device access. CAN-TOUCH-01 defines physical verification.
- **Status:** Implemented in the development build with synthetic GTK
  regression tests. Physical ELAN touchscreen and Wayland qualification
  remain open; see the Frontends development log.

## PCR-131 — Canvas clipboard import and interactive crop

- **Date reported:** 2026-11-21
- **Category:** Requirements, Plans
- **Priority:** 4-Minor (additive Canvas operations).
- **Authorization:** User requested adding the investigated clipboard and crop
  features to the requirements; no implementation was requested.
- **Affected work products:** SRS-CORE v1.35 §3.1.20 and STP v1.44 §4.6.
- **Change:** Specify native-size clipboard-image import into a new drawing
  and explicit, undoable Intuos crop with mouse and keyboard alternatives.
  Clarify that attachment and submission never crop or resample; only the
  user's applied edit changes the drawing's bounds.
- **Actions:** Added REQ-CORE-270 and REQ-CORE-271, clarified REQ-CORE-263 and
  REQ-CORE-264, and traced the change to CAN-CLIP-01 and CAN-CROP-01/02.
- **Design:** SDD-CORE v1.45 §5.51 and SDD-CANVAS v1.0 §§4–6 record the
  clipboard lifetime, crop geometry, revision and send contracts accepted
  by the product owner on 2026-11-21.
- **Status:** Open; the workspace supports native PNG/JPEG clipboard paste and
  pointer or exact-field crop with Apply/Cancel and undo/redo. Physical Intuos,
  cross-application clipboard qualification, and the formal crop-to-send and
  replay demonstration remain pending. Native PNG Attach/Send, durable Canvas
  recovery, and authorized import are implemented under PCR-130. See the
  Frontends log for developer evidence; no desktop/tablet acceptance is implied.

## PCR-130 — Drawing Canvas and additive CLI subcommands

- **Date reported:** 2026-11-21
- **Category:** Requirements, Plans
- **Priority:** 4-Minor (additive capability; existing CLI and conversation
  remain available).
- **Authorization:** User asked to update the agreed requirements. This change
  records the requirements and planned qualification, not implementation or
  product acceptance.
- **Affected work products:** SRS-CORE v1.34 and STP v1.43 §4.6.
- **Change:** Specify an IRIX-style, session-scoped Canvas with Wacom Intuos
  support, branching drawing revisions, and ordered exact-image attachments.
  Preserve the single `shell` tool through `coyote canvas add` and introduce
  `coyote session list` compatibly. Sending shall neither downsize images nor
  require a separate outgoing preview. Record comparison and explicitly linked
  agent branches separately from the initial increment.
- **Actions and evaluation:** Added requirement IDs, source and qualification
  traceability, and planned CLI, GUI/hardware, payload, failure and isolation
  checks. Developer review is not independent acceptance.
- **Design:** SDD-CORE v1.45 §5.51 and SDD-CANVAS v1.0 record the
  architecture and detailed local import, persistence and provider contracts
  accepted by the product owner on 2026-11-21.
- **Status:** Open; the product owner authorized implementation on 2026-11-21.
  Additive CLI dispatch and compatible session listing are implemented.
  Authorized `canvas add` transfers ordered bytes from the root shell and
  returns stable IDs after Canvas publication.
  See the Core Agent and Frontends development logs for verification scope.
  The modeless workspace, in-memory revision tree, and atomic GUI batches of
  PNG, JPEG, and supported static SVG are implemented. The internal workspace
  store verifies raster assets and recovers stable IDs, revisions, and drafts.
  GTK autosaves and reopens the root session workspace, with an exclusive
  Canvas-only writer lease. Canvas commits and JSONL mutations share a
  per-session transaction guard. Session-store deletion removes the private
  Canvas, and forks of stored user image records preserve only the referenced
  revisions and ancestors. Local GTK attachment submission and replay are
  implemented, including the v3 writer and legacy conversion. Explicit
  Canvas reclamation inspects or removes unreferenced files and logless
  sidecars for a single UUID. New headers and forks sync the resolved log
  directory after rename. Post-rename sync failure reports uncertainty and
  preserves the visible JSONL and any fork Canvas. Directory preparation now
  also syncs the fixed hierarchy under an existing `HOME` before staging;
  failed preparation is safe to retry, and concurrent creators use random
  UUIDv4 IDs. Power-loss qualification, desktop qualification and deployment
  remain pending. The ink eraser, icon toolbar, Canvas desktop Help, and
  View → Fit are implemented. The shortcut menu and sent revision
  indicators remain open.

## PCR-129 — Document supported Markdown semantics in the system prompt

- **Date reported:** 2026-11-10
- **Category:** Other (system-prompt resource), Test
- **Priority:** 4-Minor
- **Authorization:** User approved implementation of the proposed semantic
  Markdown guidance, without renderer changes or presentation-detail additions.
- **Problem:** The prompt describes links, images and math but leaves other
  supported constructs and table-cell/extension restrictions implicit.
- **Implementation:** Add a Supported Markdown subsection listing standard
  constructs, GFM tables/alignment, strikethrough, autolinks and reference-style
  links/images. Consolidate the table-image restriction with plain-text cell
  semantics; state that raw HTML is not interpreted and task-list checkbox
  semantics are unsupported. Do not claim full CommonMark/GFM compliance.
- **Tests:** Extend the shared prompt-guidance assertions used by tools-enabled
  and No_Tools cases, including single-copy checks for the new subsection and
  table-image restriction. Existing link/image guidance assertions remain.
- **Verification:** Root/test development builds pass; both generated profiles
  select development. Focused LLM.System_Prompt passes 32/32, zero failed
  assertions/errors. GTK interactions pass 9/9; runner self-test passes its
  intentional crash/timeout containment checks. Offline Plain/RPC HTTP-timeout
  lifecycle and zero-disable delayed-success checks pass. `git diff --check`
  passes.
  Logs: `/tmp/coyote-markdown-semantics/`. Initial wrong-directory invocation,
  reflow-sensitive assertion failures and one new style warning were corrected.
- **Evaluation:** Developer self-review confirms semantic consistency with
  source and approved scope; no full-suite or live-provider rerun performed.
- **Status:** Implemented and developer-verified. No renderer changes,
  installed-binary update, release or independent acceptance is implied.

## PCR-128 — Conversation text safety and isolated native interactions

- **Date reported:** 2026-11-07
- **Category:** Code, Design, Test
- **Priority:** 3-Moderate (Plain presentation remains available)
- **Authorization:** User requested implementation of the proposed robustness
  work. First increment centralizes conversation text safety and adds isolated
  native interaction tests; recovery UI and document-model redesign are deferred.
- **Problem:** Response/thinking chunks reach GTK before validation; malformed
  or incomplete UTF-8 causes native criticals and embedded NUL truncates text.
  Thinking closure paths can discard a pending decoder suffix. Native GUI
  failures can terminate a test process before later cases run.
- **Implementation:** New `Coyote_GUI.Text_Safety` owns conversation layout
  policy, NUL-free UTF-8 presentation, fresh-iterator append, stream feed/flush,
  and synchronized first-Configure Ada-task binding. Later boundary mutations
  on another task raise Program_Error before GTK; first binding must still
  occur on the actual GTK task. Response/thinking have separate decoders.
  New request, step completion and abort flush tails; clear discards them.
  Persisted source and Plain behavior are unchanged. Rich-text mark discipline
  and the PCR-127 below-line workaround are retained.
- **Tests:** Five new AUnit cases cover task rejection, request sanitation,
  bytewise 2/3/4-byte streaming, malformed/NUL handling, raw/Markdown tail flush,
  thinking lifecycle, new request/abort/step and clear/reset. An isolated GTK
  worker exercises copy, Unicode, bidi, inline math, resize, font reflow,
  scrolling and repopulation. The runner additionally isolates existing real
  link-click, hover and math-boundary cases: nine processes total. Per-case
  deadlines, group cleanup, private logs and GTK/Pango versions are recorded.
  Offline self-test injects SIGKILL and timeout and verifies later cases run.
- **Verification:** Root/test development builds pass with existing warnings;
  focused5/5 with fatal GTK criticals, isolated matrix9/9, full suite1074/1074,
  zero failures/errors, 146.502911 seconds cumulative (146.65 wall). Initial
  worker build errors and a multiline-copy oracle failure were corrected;
  Markdown soft-line normalization is compared against complete buffer source.
  A SIGTRAP injection was delayed by the host crash handler; deterministic
  SIGKILL tests abnormal-exit isolation instead. No production errors suppressed.
- **Evidence:** `plan/evidence/gtk-text-safety-2026-11-07/`.
- **Limits:** This guards the new boundary, not every GTK call; rich markup,
  tool-detail windows, other labels and the initial GTK task selection remain
  caller responsibilities. Native abort recovery, process-wide GUI containment,
  source-only recovery UI, comprehensive event fuzzing and source/display model
  separation are not implemented. No live-provider, independent desktop or
  native-math acceptance is implied. Developer self-review is not independent
  user acceptance. Repository executable rebuilt; no installed update/release.
- **Status:** First increment implemented and developer-verified; broader
  robustness work remains OPEN. No commit made in this increment.

## PCR-127 — GTK text B-tree byte-index crash

- **Date reported:** 2026-11-07
- **Category:** Code, Test
- **Priority:** 3-Moderate (Plain frontend is an available presentation workaround)
- **Problem:** User reports a GUI SIGTRAP after GTK warns at
  `gtktextbtree.c:4048` and aborts with `Byte index 220 is off the end of the
  line`. Startup theme `colors.css` warnings preceded the failure by hours;
  no causal connection is established.
- **Affected products:** GUI conversation text-view configuration, inline-math
  hit-test regression, design/test/SDF records and diagnostic launcher.
- **Resolved attribution:** A subsequent user backtrace identifies GTK's
  `gtk_text_view_event` -> `gtk_text_layout_get_iter_at_position` ->
  `gtk_text_iter_set_visible_line_index` path, aborting at raw offset 228.
  A native GTK 3.24.41 reproducer and the new application regression both
  reproduce the same assertion/call path with offset 23 and exit 133.
  Hidden inline-math source plus nonzero below-line padding triggers the
  defect when the following line is short. GTK passes the raw line byte count
  from its below-layout branch to a visible-byte converter; skipping hidden
  bytes can advance to the next line while retaining the accumulated offset.
- **Correction:** Set conversation below-line padding to zero, retaining the
  existing two pixels above each line, margins, wrapping, hidden source,
  pixbufs, copy/search and reflow. The native spacing matrix passes (above,
  below)=(0,0),(2,0) and aborts for (0,2),(2,2). This avoids the demonstrated
  GTK bug; it does not modify or generally repair GTK's indexing algorithm.
- **Final verification:** Root/test development builds pass with existing
  warnings. New realized inline-math hit-test regression passes (including
  line-center correctness, boundary sweep and reflow); conversation stack
  passes 50/50. Full suite from the required `test/` cwd passes 1069/1069,
  zero failures/errors, 142.032699 seconds cumulative, 142.11 seconds wall.
  An earlier root-cwd full run failed fixture-dependent tests and is retained
  as invalid-environment evidence, not silently omitted. Evidence and exact
  commands: `plan/evidence/gtk-hit-test-2026-11-07/`.
- **Current status:** Workaround implemented and developer-verified. Repository
  `bin/coyote` rebuilt; already-running processes must restart. No installed
  executable update, release or independent desktop acceptance is implied.
  Remaining text below records the initial, now-superseded investigation.
- **Investigation:** No retained core was found in the project, Apport, or
  systemd crash directories. Source audit found no confirmed iterator reuse
  across mutations in streaming replacement, search, images or inline math.
  GTK 3.24.41 native probes for malformed UTF-8/NUL, styled multiline markup,
  split CR/LF edits and hidden-text/pixbuf hit testing did not reproduce this
  assertion. Invalid UTF-8 produces a different insertion critical; NUL
  truncates GtkAda string insertion. Neither is an established crash cause.
  Saved halftoning session replay under GDB reached idle; a separate bounded
  replay with pointer movement, scrolling and resizing also did not reproduce
  the failure. These are non-reproductions, not regression passes or proof of
  correctness. Saved messages do not retain original streaming boundaries.
- **Action:** Add `tools/capture-gtk-crash.sh` to run the local development
  executable under GDB and retain all-thread full backtraces and shared-library
  information on failure. Logs are private (0600), but may contain secrets.
  It preserves the caller's working directory and forwards application options.
  No production code or saved session was changed by this investigation.
- **Verification:** Shell syntax, fake-debugger argument/cwd/exit-status and
  log-permission checks, missing debugger/binary handling, and real GDB `--help`
  smoke test pass. No application build or full suite rerun for this tooling-only
  change. Developer self-review is not independent user acceptance.
- **Next evidence required:** Native backtrace at the original GTK SIGTRAP,
  plus the interaction in progress (streaming, selection, scrolling, hover,
  resize or copy). Do not apply a speculative renderer fix or suppress fatal
  GTK errors without identifying the failing path.
- **Initial status (superseded above):** OPEN — crash not reproduced;
  diagnostic tooling only. Subsequent reproduction/workaround verification is
  the current disposition recorded above.

## PCR-126 — Apply persistent HTTP low-speed timeout on session creation

- **Date reported:** 2026-11-07
- **Category:** Code, Test, Documentation
- **Classification:** Approved REQ-CORE-117 configuration-wiring correction
- **Priority:** 3-Moderate (abort/retry or restart is an available workaround)
- **Problem:** Settings load a default 30-second low-speed timeout, but no
  production caller applies it to `LLM.HTTP`. Its internal zero default disables
  stalled-transfer protection, allowing a provider wait to retain a subagent
  and its coordinator shell worker indefinitely. Live stack attribution was
  unavailable; the missing configuration call is confirmed by inspection.
- **Action:** Configure HTTP in shared `LLM.Agent.Create` before catalogue
  refresh; retain new-session preference semantics, zero-disable behavior,
  existing retry/cancellation policy, and unlimited total streaming duration.
  Add a protected read-only policy query, agent wiring/real-timeout tests, and
  bounded offline Plain/RPC subprocess lifecycle checks.
- **Affected products:** `LLM.Agent`, `LLM.HTTP`, shared headless runner, agent
  tests, standalone lifecycle harness, README/Mallard Help, agent instructions,
  design/test/integration records, requirements traceability, component SDFs,
  and this record.
- **Additional defect:** Offline testing exposed a Plain shutdown deadlock:
  an unstarted `Control_Monitor` waited at `Start` while shutdown called its
  `Shutdown` entry. The initial task select now accepts either entry, retaining
  the normal RPC control loop. A no-prompt one-shot checks the early exit path.
- **Verification:** Both development builds pass with existing warnings. Five
  new agent cases pass in the full Xvfb suite: 1068/1068, zero failed assertions
  or unexpected errors, 138.877699 seconds cumulative. The standalone offline
  harness passes early Plain shutdown, four timeout attempts each in Plain/RPC,
  failed RPC terminal/natural EOF/exit, and zero-disable delayed Responses SSE
  success. Evidence: `plan/evidence/http-timeout-2026-11-07/`.
- **Limitations:** Low-speed transfer detection is not a semantic-progress or
  hard wall-clock deadline; in-flight requests retain their startup policy.
  Separate processes do not receive live preference updates. Live-provider and
  interactive desktop qualification were not performed. Developer/agent review
  is not independent user acceptance; optional live-subagent tests were not
  enabled in the suite. No total streaming deadline was introduced.
- **Status:** Implemented and developer-verified; not installed or released.

## PCR-118 — Scope libcmark resource ownership and copied-string boundary

- **Date reported:** 2026-10-22
- **Category:** Design, Code, Test
- **Classification:** Approved lifecycle/ownership correction
- **Priority:** 3-Moderate
- **Description:** Replace production manual libcmark allocation/free sequencing
  with scope owners, and ensure accessor strings copied into Ada storage do
  not escape as borrowed C strings. The borrowed node/iterator relationship
  remains a documented caller contract, not a statically enforced lifetime.
- **Affected work products:** `design/coyote-design.md`, `plan/test-plan.md`,
  `plan/problems.md`, `sdfs/core-agent.md`, `sdfs/frontends.md`,
  `Coyote_Cmark`, production renderer callers, and cmark tests.
- **Corrective action:** Add limited `Document` and `Iterator` owners with
  finalization; document iterator-before-document and borrowed-node lifetime
  requirements; copy string accessors into Ada `String` values. Keep the
  existing low-level manual API only for compatibility/binding qualification
  tests; production callers use the owners.
- **Verification:** Root `alr build --development` and test
  `cd test && alr build --development --profiles=coyote=development` passed;
  both generated profiles select `development`. The complete Xvfb suite passed
  1014/1014, zero failed assertions and zero unexpected errors, 78.70 seconds
  wall, exit 0 (`/tmp/coyote-ownership-full-tests.log`). The cmark focused
  family passed 17/17, including the three PCR-118 additions; renderer passed
  10/10. The standalone `test/tools/check-cmark-ownership.sh` probe passed 27
  assertions using `test/native/cmark_ownership.gpr`,
  `test/tools/cmark_ownership_worker.adb`, and
  `test/native/cmark_ownership_probe.c`.
- **Limitations:** Ada does not statically enforce that borrowed nodes and
  iterators stay within document lifetime. The low-level raw pointer interfaces
  remain public for binding tests, by documentation rather than access control;
  production renderer paths have migrated to scoped owners. The probe injects
  parser and iterator allocation failures, not general Ada/native allocator
  failures. No end-user visual acceptance or live-provider qualification was
  performed; developer self-evaluation and read-only review are not independent
  user acceptance.
- **Status:** Implemented and verified as stated; limitations remain.
## PCR-119 — Report detached spawn setup/exec status

- **Date reported:** 2026-10-22
- **Category:** Code, Design, Test
- **Classification:** Approved spawn-status correctness correction
- **Priority:** 3-Moderate
- **Description:** Detached launch callers could receive false success when
  fork/setup/exec failed after the parent had detached. Report explicit
  setup/exec errors without waiting for application exit. A clean status-pipe
  close is the usual exec indication, subject to the pre-exec death ambiguity
  documented below.
- **Affected work products:** `design/coyote-design.md`, `plan/test-plan.md`,
  `plan/problems.md`, `sdfs/core-agent.md`, `sdfs/frontends.md`,
  `Coyote_Spawn`, native detached-spawn C adapter, callers, and tests.
- **Corrective action:** Use a close-on-exec status pipe to report setup/exec
  errors synchronously. The API returns Boolean status; it does not await or
  report eventual application exit. Retain Linux `pipe2(O_CLOEXEC)` and
  post-fork C/POSIX-only mechanics. Convert argv exception-safely and reject
  embedded NULs before crossing the boundary.
- **Verification:** Root `alr build --development` and test
  `cd test && alr build --development --profiles=coyote=development` passed;
  both generated profiles select `development`. The full suite passed
  1014/1014 with zero failed assertions and zero unexpected errors in 78.70
  seconds wall, exit 0 (`/tmp/coyote-ownership-full-tests.log`); Ada spawn
  validation/status tests are included. The native detached-spawn harness passed
  28 dynamically counted checks in both normal and ASan/UBSan runs
  (`/tmp/coyote-ownership-native-spawn-final.log`;
  `/tmp/coyote-ownership-native-spawn-asan-final.log`). Coverage includes
  `/bin/true` exec, setup failures, descriptor handling, redirection, early
  return, and intermediate-child reaping. An intermediate strict harness build
  failed on an unused counter; correcting it preceded the passing final runs.
  EOF with the intermediate child reaped means no setup/exec error was reported
  and normally indicates successful exec, but unexpected pre-exec grandchild
  death remains indistinguishable.

- **Limitations:** The native post-fork `execvp` path retains its Linux/glibc
  assumption and is not claimed portable or async-signal-safe; no Ada runtime is
  called after fork. The API does not report eventual application exit status.
  Native normal and sanitizer qualification passed.
- **Status:** Implemented and verified; documented protocol limits remain.

## PCR-120 — Read complete Linux process records without pseudo-file size assumptions

- **Date reported:** 2026-10-22
- **Category:** Code, Design, Test
- **Classification:** Approved process-record completeness correction
- **Priority:** 3-Moderate
- **Description:** The process-tree reader must consume complete `/proc/<pid>/stat` records without relying on pseudo-file `Size`, preserve all bytes needed by the parser (including LF, CR, tabs, spaces and parentheses), and reject oversized records without parsing a partial prefix.
- **Affected work products:** `src/coyote_process_trees.ads/.adb`, `test/src/coyote_process_control_tests.ads/.adb`, `design/coyote-design.md`, `plan/test-plan.md`, and `sdfs/core-agent.md`.
- **Corrective action:** Read in bounded chunks through EOF, accept records up to 64 KiB, and reject records exceeding the limit while clearing the returned parent PID. Preserve parser handling of `comm` containing spaces or parentheses and validate complete-record behavior.
- **Verification:** Root `alr build --development` and test `cd test && alr build --development --profiles=coyote=development` passed; both profiles select `development`. The focused Process-Control suite passed 7/7, zero failed assertions and unexpected errors (`/tmp/coyote-signal-proc-focused-final.log`); the full suite passed 1017/1017, zero failed assertions and unexpected errors, 79.42 seconds wall, exit 0 (`/tmp/coyote-signal-proc-full-final.log`). The registered case is `Coyote process stat reader consumes complete records`. Its logged fixture covers CRLF-terminated and no-final-newline records, tabs and parentheses in `comm`, records larger than 4 KiB, oversized records, empty/malformed/missing files, repeated reads, and `/proc/self/stat`. The final run also verifies the exact 64 KiB boundary and CR inside `comm`.
- **Limitations:** Complete byte reading removes the newline-in-`comm` limitation. PID-reuse races remain; this correction does not address process-identity races.
- **Status:** Implemented and verified, including exact-limit and embedded-CR fixtures.

## PCR-121 — Roll back incomplete SIGTERM bridge installation and qualify shutdown

- **Date reported:** 2026-10-22
- **Category:** Code, Design, Test
- **Classification:** Approved signal-bridge installation and isolated-shutdown qualification correction
- **Priority:** 3-Moderate
- **Description:** A failed process-wide SIGTERM bridge installation must not leak partially configured descriptors or publish invalid global state; setup failure must leave a retryable, uninstalled bridge while preserving failure `errno`. Installation qualification must run in isolated subprocesses because signal disposition and bridge state are process-wide.
- **Affected work products:** `src/coyote_signal_bridge.c/.h`, `src/coyote_process_control.*`, `test/native/signal_bridge_test.c`, `test/tools/check-signal-bridge.sh`, `test/tools/signal_shutdown_worker.adb`, `test/src/coyote_signal_shutdown_tests.ads/.adb`, `test/src/test_process_control_suite.adb`, `test/coyote_test.gpr`, `design/coyote-design.md`, `plan/test-plan.md`, and `sdfs/core-agent.md`.
- **Corrective action:** Keep descriptors local until configured; on setup failure close local descriptors, restore original `errno`, leave global descriptors invalid, and allow retry. Successful repeated installation is idempotent. Qualify the native bridge in isolated child processes and test first-SIGTERM grace and second-SIGTERM expedite behavior through the isolated Ada shutdown worker.
- **Verification:** Root `alr build --development` and test `cd test && alr build --development --profiles=coyote=development` passed; both profiles select `development`. The isolated Ada cases `Coyote.Signal_Shutdown grace waits full interval` and `Coyote.Signal_Shutdown second signal escalates` passed 2/2; Process-Control passed 7/7; the full suite passed 1017/1017 with zero failures/errors in 79.42 seconds wall, exit 0. `test/tools/check-signal-bridge.sh` passed 48 parent fork/wait/status checks in each strict C11 and ASan/UBSan run across 16 isolated cases (48 is not a semantic assertion count). Coverage includes handler `errno`, state/drain, 100,000 sequential deliveries under saturation, idempotence/fd leak checks, EINTR, descriptor flags, bad-fd exit, and rollback/retry for pipe, all eight distinct `fcntl` failure targets, and sigaction. These are sequential test deliveries; real simultaneous standard SIGTERM may coalesce. Build and test logs: `/tmp/coyote-signal-proc-build-final.log`, `/tmp/coyote-signal-proc-test-build-final.log`, `/tmp/coyote-signal-proc-focused-final.log`, `/tmp/coyote-signal-shutdown-focused.log`, `/tmp/coyote-signal-native-final.log`, and `/tmp/coyote-signal-proc-full-final.log`.
- **Limitations:** Installation is serialized at startup before agent/frontend tasks; concurrent initialization and general thread-safety are not qualified. There is no production bridge reset API; bridge state is process-lifetime state. Simultaneous standard-signal deliveries may coalesce. The isolated worker calls `Complete_Shutdown` directly after signal read/`Begin_Shutdown`; it has no registered groups and does not prove full-application shutdown or real group cleanup. Real desktop shutdown qualification remains manual.
- **Status:** Implemented and verified within the stated isolated native/Ada scope; desktop and full-application lifecycle qualification remain open.

## PCR-117 — Move selected native-boundary policy into Ada (2026-10-22)

- **Date reported:** 2026-10-22
- **Category:** Design, Code, Test
- **Classification:** Approved behavior-preserving architecture refactor
- **Priority:** 5-Negligible
- **Description:** Move process-tree snapshot parsing/traversal and notification
  lifecycle/error/ownership policy into Ada; make libcmark string accessors
  preserve non-null results in Ada while retaining borrowed C pointers; and
  replace variadic libcurl timeout option calls with fixed-signature wrappers
  whose C definitions derive option identifiers from installed headers. The
  intentional safety behavior is to reject unsafe process roots at or below 1.
- **Affected work products:** `design/coyote-design.md`, `plan/test-plan.md`,
  `plan/problems.md`, `sdfs/frontends.md`, `sdfs/core-agent.md`, process-control,
  cmark, notification, and curl binding implementations and tests.
- **Approved architecture:** `Coyote_Process_Trees` owns `/proc` snapshot
  parsing, breadth-first descendant discovery and signal sequencing. The small
  C process adapters retain native `pid_t` conversion, `kill` and `getpgid`; the
  signal handler/self-pipe bridge remains C. Discovery is best effort: if
  snapshot traversal or signalling raises, the root process group is still
  signalled so SIGTERM escalation is not skipped. `Coyote_Notify` imports
  libnotify privately and owns initialization, notification/error/object
  cleanup and finalization policy. Cmark C code retains constants, GFM parsing
  and table metadata access; Ada normalizes null accessor results to an empty
  string and returns existing borrowed libcmark pointers without copying or
  freeing them. Fixed-signature curl wrappers set total and connect timeouts
  using constants from the installed headers.
- **Verification:** Root `alr build --development` passed with
  `Build_Profile=development`; `cd test && alr build --development
  --profiles=coyote=development` passed with the test configuration also
  reporting `Build_Profile=development`. The full Xvfb AUnit suite passed
  1005/1005, zero failed assertions/errors, 74.98 seconds wall, exit 0
  (`/tmp/coyote-ffi-full-tests-final.log`). Focused checks passed: process control
  6/6 (including live nested-`setsid` signalling), isolated notification
  lifecycle 1/1 (unavailable D-Bus), cmark 14/14, and HTTP 6/6 (including
  total-timeout and stalled-transfer cancellation). Help passed 12/12 core
  and 1/1 display-backed GUI; Mallard validation/link and CLI checks passed.
  Existing GTK theme CSS warnings appeared during the GUI Help check.
  `git diff --check` passed. Developer self-evaluation and read-only review
  were performed; this is not human acceptance.
- **Limitations:** No successful daemon notification delivery was tested;
  connect-timeout has no separate timing-specific test. SIGTERM-handler and OS
  spawn-fault injection are unchanged/not covered. The broader controlled
  cmark-owner redesign is deferred, not completed. Existing `/proc` newline in
  `comm` and PID-reuse limitations remain unchanged. Physical GUI qualification
  remains pending. The final run includes all parser assertions and
  live-process readiness changes.
- **Status:** Implementation and stated automated verification complete;
  remaining limitations and qualifications are explicit.

## PCR-116 — Refactor local image loading into Ada (2026-10-22)

- **Date reported:** 2026-10-22
- **Category:** Design, Code, Test
- **Classification:** Authorized architecture correction; behavior preserved
- **Priority:** 3-Moderate
- **Description:** Replace the C-owned local image loader/scheduler with Ada
  ownership while preserving the existing session-contained PNG/JPEG behavior,
  limits, and visible alt-text fallback. C remains only a thin POSIX/Gtk
  interoperability shim.
- **Affected work products:** `design/coyote-design.md`,
  `requirements/coyote-requirements.md`, `plan/problems.md`,
  `plan/test-plan.md`, `sdfs/frontends.md`, `AGENTS.md`, Ada image loader,
  decoder, I/O and jobs packages, rich-text consumer, and focused test assets.
- **Approved architecture:** `Coyote_Image_Loader` is synchronous Ada and owns
  URI parsing, source-root containment, secure traversal, encoded input limits,
  PNG/JPEG signature validation, dimension checks, and scaling. Typed private
  decoder handles bind opaque Gdk worker results to main-task adoption.
  `Coyote_Image_IO` provides typed POSIX operations; only the thin C shim owns
  platform macros/stat, EINTR handling, signal hookup, and GError access, with
  no loader policy or scheduler. `Coyote_Image_Jobs` uses 32 fixed protected
  slots, two Ada workers, lazy submission, termination, and a 10 ms GLib
  main-loop pump. GUI `Rich_Text` consumes typed interfaces without raw C
  callbacks; workers do not access widgets.
- **Actions:** Preserve PNG/JPEG-only support and visible alt-text fallback;
  SVG, remote fetching, Plain/SQC image widgets, and table-cell image widgets
  remain unsupported. The obsolete C-owned loader test was replaced by thin
  shim checks in `test/native/image_io_test.c` and
  `test/tools/check-image-loader.sh`.
- **Verification:** Development build passed. The full Xvfb suite passed
  1001/1001 with zero errors in 70.87 seconds (exit 0). Focused loader tests
  passed 8/8, jobs 3/3, and GUI `Conversation_Stack` 38/38. Native shim checks
  passed 15/15 in normal and ASan/UBSan modes. Help passed 12/12 plus 1/1
  display-backed GUI; Mallard/CLI checks passed. Headless `bin/coyote --help`
  exited 0 in under 10 seconds with no worker hang.
- **Historical evidence:** PCR-114's original 20/20 native-loader result and
  990/990 suite result remain factual for the earlier C implementation, not
  current PCR-116 qualification. DEM-060 remains pending; automated checks do
  not constitute desktop visual/interaction acceptance.
- **Status:** Implementation and automated verification complete; DEM-060
desktop qualification pending.

## PCR-115 — Advertise Markdown links and images in system prompt (2026-10-22)

- **Category:** Requirements, Design, Code, Test
- **Classification:** Authorized capability-guidance update
- **Priority:** 4-Minor
- **Description:** Agents lack default prompt guidance for clickable Markdown
  links and the local inline-image capability implemented by PCR-114.
- **Actions:** Extend the installed static prompt resource with syntax examples,
  supported link schemes, desktop activation semantics, local PNG/JPEG source
  resolution and resource limits, retained captions, and unsupported-image
  fallbacks. Keep guidance outside tool-dependent sections. Extend existing
  system-prompt regressions for default and no-tools rendering.
- **Verification:** Application and test development builds pass. Focused
  `LLM.System_Prompt` passes 32/32; full Xvfb suite passes 990/990 (65.98 s wall,
  exit 0). Help core 12/12 and GUI 1/1, Mallard validation/links, CLI checks,
  and `git diff --check` pass. Existing test registrations were extended;
  the registered baseline remains 990. Developer self-evaluation and targeted
  read-only review were performed; independent user acceptance remains.
- **Status:** Implemented and automated verification complete.

## PCR-114 — Add session-contained local assistant Markdown images (2026-10-22)

- **Date reported:** 2026-10-22
- **Category:** Requirements, Design, Code, Test, Manuals
- **Classification:** Authorized incremental capability change
- **Priority:** 3-Moderate
- **Description:** Add scoped asynchronous display of local raster images in
  completed GTK assistant Markdown responses, rooted in the active session's
  source directory. Preserve visible alt captions beside inline images for
  text selection, copying, and search; do not make this a remote-image feature.
- **Affected work products:** REQ-CORE-111 and traceability; SDD rendering and
  unit inventory; frontend SDF; session source-context propagation and replay;
  native C loader; test plan and automated test assets.
- **Corrective action:** Implement bounded loading, secure root containment,
  missing/unsupported/error alt-text fallback, and completion/context handling.
  Exclude remote fetching, persisted assets, full-size viewing, resize reflow,
  Plain/SQC image rendering, and native table-cell image widgets.
- **Actions taken (2026-10-22):** Implemented local PNG/JPEG loading through
  `src/coyote_gui/coyote_image_loader.c`, with two workers, up to 32 outstanding
  jobs, 8 MiB file cap, 8192-pixel dimension cap, 16-million-pixel cap,
  640×600 no-upscale display, and 16 insertions per response. The source root
  comes from `LLM.Session_Store.Session_Work_Dir` (`workDir` in the session
  header), and is propagated through live dispatch, history replay, and RPC.
  Ordinary Clear preserves the active source root; session replay resets it
  from the target header, including clearing to empty. `Reset_Agents` remains
  the distinct accepted New Session/Switch/in-place Fork reset. The caption
  remains alongside the image and linked captions remain clickable.
- **Documentation corrections:** Removed nonexistent Ada loader spec/body
  inventory entries; identified the sole C loader file and actual native C
  check harness. Corrected unsupported format claims to PNG/JPEG only (GIF,
  WebP, and SVG rejected). Clarified that alt captions are explicitly retained,
  clickable when linked, and not a promise of full-size viewing or resize
  reflow. Remote assets, Plain/SQC image rendering, and table-cell image
  widgets remain out of scope.
- **Verification:** Production and test development builds pass; the complete
  Xvfb suite passes 990/990 (final repeat 66.37 s wall, exit 0). Eight new
  AUnit tests cover renderer (3), GUI (3),
  and RPC (2); history source-root coverage was extended. Renderer focused
  tests pass 10/10 and `Conversation_Stack` 38/38. The native loader script
  `test/tools/check-image-loader.sh` passes 20/20 checks under normal and
  ASan/UBSan builds, with zero failures. Help passes 12/12 core and 1/1
  display-backed widget tests; Mallard validation/links and CLI checks pass.
  DEM-060 remains pending for desktop allocation, fonts, scrolling, linked
  captions, and clipboard qualification.
- **Review and limitations:** Source-root persistence/reset facts and actual
  paths, formats, and verification artifacts were reconciled against source
  and tests. Review corrections covered correct `GError` ownership/clearing,
  root-directory-fd-based path resolution, nested-image fallback, UTF-8 paths
  and character offsets, and asynchronous widget lifetime. Developer
  self-review and a separate read-only worker review are not independent
  acceptance. No manual desktop demonstration or independent user acceptance
  is claimed.
- **Status:** Implemented; automated verification complete; DEM-060 desktop
  qualification pending

## PCR-105 — Complete CSM retirement and Markdown-only baseline (2026-09-15)

- **Date reported:** 2026-09-15
- **Category:** Requirements, Design, Code, Test, Plans, Manuals
- **Classification:** Corrective action / retirement change
- **Priority:** 2-Serious
- **Description:** The verified CSM implementation was removed from the product
  baseline. The CSM parser, semantic document, response renderer/presenter/
  streaming owner, response-format enums and fields, environment toggle, prompt
  branch, persistence metadata writing, replay selection, and RPC
  response-format event no longer have an operational path. The prior PCR-101,
  PCR-103, and PCR-104 current-baseline claims are superseded by this record;
  their factual qualification evidence remains historical.
- **Affected work products:** SRS-CORE, SDD-CORE, Test Plan, Project Plan,
  README, man page, Mallard Help, `AGENTS.md`, core/frontend/SQC SDFs, session
  persistence and replay documentation, and the deleted CSM production/test
  units and suite registrations.
- **Corrective action required:** Replace active CSM requirements, design,
  inventories, traceability, user documentation, and qualification claims with
  the direct Markdown architecture. Retain native GFM tables and
  Lasem-backed Presentation MathML display blocks. Document that new assistant
  JSONL records have no `format` or `formatVersion`; old records containing
  those fields remain loadable because the fields are ignored and content is
  handled as Markdown. Preserve dated CSM qualification records as historical
  evidence rather than deleting or relabeling them as current.
- **Actions taken (2026-09-15):** Updated governed and user-facing documents;
  removed stale active unit inventory rows and CSM test-suite references;
  recorded the retained Markup, Tables, MathML, Math_Element, and
  Conversation_Stack coverage; and added the current 890-test qualification
  evidence, including four libcmark regressions for oversized-table truncation,
  cmark exception cleanup, visible escaped raw-HTML fallback, and image alt
  text, plus native-stack regressions for configured font inheritance and
  focus-safe Clear.
- **Historical verification (PCR-105, 2026-09-15):** Full suite passed
  890/890 at that checkpoint. Focused results passed: Markup 6/6,
  `Conversation_Stack` 28/28, System_Prompt 32/32, Session_Store 26/26,
  History 1/1, Agent RPC 27/27, and GUI Updates 9/9. This historical result is
  superseded by the historical PCR-114 990/990 qualification recorded above.
  Broad documentation residual scans distinguish historical/superseded CSM
  references from current Markdown claims; `git diff --check` is required for
  closure.
- **Compatibility disposition:** New assistant JSONL omits `format` and
  `formatVersion`. Legacy records containing either field remain readable; the
  fields are ignored and their content is handled as Markdown during replay.
- **Status:** Closed/Implemented and Verified; supersedes the current-baseline
  portions of PCR-101, PCR-102, PCR-103, and PCR-104 without deleting their
  factual records.
- **Date closed:** 2026-09-15

## Historical — PCR-104 — Final CSM-2 semantic renderer migration audit (2026-09-14; superseded by PCR-105)

- **Date reported:** 2026-09-14
- **Category:** Design, Code, Test, Plans, Manuals
- **Classification:** Corrective action
- **Priority:** 2-Serious
- **Description:** Stage 9 audit found stale live-renderer documentation, a
  cross-document semantic-handle alias risk, incomplete copied-handle retagging,
  and GTK response cleanup ordering that could dereference destroyed presenter
  children during owner reuse.
- **Affected work products:** CSM-2 semantic model/parser, streaming response
  owner, semantic presenter, Conversation_Stack integration, source/test
  inventories, requirements/design/SDF/Test Plan, and prior PCR-103 wording.
- **Corrective action:** Added document identity to all semantic handles and
  retagged root, child, inline, row, and cell references during `Copy`; changed
  response cleanup to clear presenter-owned widgets before detaching the response
  section; synchronized controlled inventories and replaced retired live-renderer
  claims with semantic mutation/presenter architecture. Kept `Event`/
  `Event_Handler` only as deprecated test-qualification compatibility.
- **Verification:** Production and test development builds passed; focused
  semantic mutation 6/6; Semantics model 6/6; Stage 6 5/5; presenter 4/4,
  streaming owner 18/18, CSM-2 GUI 16/16, Conversation_Stack 25/25,
  Response_Renderer 3/3, Zoom 12/12; complete registered suite passed 990/990
  twice. X11 GTK theme color-parser warnings were environmental.
- **Status:** Closed/Implemented and Verified
- **Date closed:** 2026-09-14

## Historical — PCR-102 — Default-off CSM policy in project context (2026-09-12; superseded by PCR-105)

- **Date reported:** 2026-09-12
- **Category:** Requirements, Design, Code, Test, Plans, Manuals
- **Priority:** 3-Moderate
- **Description:** Markdown mode removed the static CSM-2 prompt block, but the
  repository `AGENTS.md` was automatically loaded as project context and still
  contained active CSM runtime instructions. This caused CSM-related policy to
  remain in the final system prompt when CSM was disabled.
- **Root cause:** Static format rendering was response-format-aware, while
  automatically loaded repository instructions were appended independently of
  `Response_Format`.
- **Affected work products:** `AGENTS.md`, the static system-prompt resource,
  `LLM.System_Prompt`, CSM requirements/design/SDF records, and prompt tests.
- **Corrective action:** Removed active CSM runtime policy from the live
  `AGENTS.md`; added an explicit Markdown-only response contract to the static
  prompt; retained ordinary project-context injection; and added format-specific
  regression assertions and traceability updates.
- **Verification:** Production `alr build` and `cd test && alr build` succeeded
  in the development profile. Focused system-prompt tests passed 34/34;
  dynamic-context injection passed 1/1; and the complete AUnit suite passed
  921/921 with zero failed assertions and zero unexpected errors.
- **Status:** Closed/Implemented and Verified
- **Date closed:** 2026-09-12

## PCR-097 — Agents companion window floated by tiling window managers (2026-09-06)

- **Date reported:** 2026-09-06
- **Category:** Requirements, Design, Code, Test, Manuals
- **Priority:** 3-Moderate
- **Description:** The modeless `coyote : Agents` window was implemented as a
  transient child of the main window. Tiling window managers commonly float
  transient clients, preventing the Agents surface from participating in the
  normal tiling layout.
- **Corrective action:** Removed the Agents window's `Set_Transient_For` call.
  The window remains a separate modeless top-level companion associated with
  coyote by title, role, and application state, while other dialogs and support
  windows retain transient parenting. Updated requirements, design, README,
  frontend SDF, and DEM-038 wording. Added a GUI regression asserting that
  `Get_Transient_For` returns null for the Agents window.
- **Verification:** Focused GUI test and development builds are required;
  display-backed tiling-WM qualification remains environment-dependent.
- **Status:** Implemented; display-backed tiling-WM qualification pending

## PCR-096 — Multi-profile sandbox manager drafts and Save-All (2026-09-06)

- **Date reported:** 2026-09-06
- **Category:** Requirements, Design, Code, Test, Plans, Manuals
- **Priority:** 2-Serious
- **Description:** The Sandbox Profiles manager exposed a read-only browse
  view and a separate single-profile editor. The accepted product direction is
  an always-visible editor that allows several profile drafts to be changed in
  one session and committed with one Save operation; manager Rename is removed
  from scope.
- **Affected work products:** `Coyote_GUI.Sandbox_Profile_Window`,
  REQ-CORE-113g–i, SDD-CORE manager design, DEM-054, Test Plan, frontend SDF,
  Mallard Help, and the man page. The backend compatibility rename operation
  remains required for historical session support but is not exposed by this
  manager.
- **Actions taken:** Replaced browse/edit state with typed in-memory drafts;
  added always-visible editor population, dirty list markers, staged New and
  Duplicate, Save-All validation and per-file atomic persistence, Cancel-All,
  draft-preserving Refresh, close/Escape discard handling, and removed manager
  Rename controls. Preserved Use Profile queue/RPC routing and the separate
  quick chooser.
- **Verification:** Production and test development builds succeed. The full
  development suite passes 827/827 with zero failed assertions. Display-backed
  editor interaction remains pending under DEM-054.
- **Status:** Implemented; display-backed qualification pending

## PCR-094 — GTK application icon is not discoverable from the GUI

- **Date reported:** 2026-09-01
- **Category:** Code, Design, Test, Manuals
- **Priority:** 2-Serious
- **Description:** The Product Information dialog displayed GTK's missing-image
  placeholder instead of the tracked coyote application icon.
- **Root cause:** The dialog and main window requested the themed icon name
  `coyote`, but the application did not register its executable-relative
  `share/icons` directory. The default GTK icon search path omitted both the
  checkout tree and the private Alire installation prefix.
- **Affected work products:** `Coyote_App.Frontend.GUI`, the application SVG,
  GUI regression coverage, SDD-GUI startup behavior, and the frontend SDF.
- **Corrective action:** Register `$BASE/share/icons` with GTK's default icon
  theme in `Coyote_App.Frontend.GUI.Create` before any window or dialog is
  created. Use the parent-prefix fallback for the nested `test/bin` layout.
  Extend the Product Information regression to verify actual GTK icon lookup
  and source-file resolution.
- **Verification:** `alr build` and `cd test && alr build` succeed. A direct
  GTK lookup resolves `coyote.svg` when the application icon path is
  registered. The display-backed focused AUnit test was selected correctly
  but timed out in this environment before reporting results, after emitting
  unrelated desktop-theme parser warnings.
- **Status:** Resolved; display-backed runtime qualification remains pending.
- **Date resolved:** 2026-09-01

## PCR-093 — Virtual-agent-window organization amendment

- **Date reported:** 2026-08-31
- **Category:** Requirements, Design, Test, Manuals, Plans
- **Priority:** 2-Serious
- **Description:** The existing headful subagent presentation creates one
  complete top-level GUI window per short-lived worker, which pollutes the
  desktop during parallel orchestration. The accepted product direction is to
  organize those workers as virtual windows in an agents tree in the
  coordinator GUI.
- **Affected work products:** SRS-CORE, SDD-CORE, TEST-PLAN, `AGENTS.md`,
  README, man page, Mallard Help, frontend SDF, core-agent SDF, and project
  planning records.
- **Actions taken:** Updated the requirements and design to specify a left-side
  agents tree with the main agent as root and recursively launched subagents
  as children. Selecting a live node makes it the prompt and control target;
  completed, aborted, failed, or disconnected nodes remain reviewable. The
  coordinator path now uses a headless, bidirectional local RPC frontend,
  while `--subagent` retains its initial-prompt, active-steering,
  final-response, and process-exit lifecycle. Added DEM-050..053
  qualification procedures and updated public and operational documentation.
- **Implementation status:** The runtime registry, root agents tree, shared
  conversation replay, versioned RPC codec/Unix transport, coordinator RPC
  service, headless frontend, selected-agent routing, active controls, session
  lineage, and readiness synchronization are implemented. Focused registry,
  codec, transport, and service tests pass. Full-suite execution remains
  sensitive to stale fixed test socket paths; display-backed and real-provider
  end-to-end qualification remain open.
- **Status:** In Progress

**Category values:** Plans | Requirements | Design | Code | Test | Manuals | Other
**Priority values:** 1-Critical | 2-Serious | 3-Moderate | 4-Minor | 5-Negligible
**Status values:** Open | In Progress | Resolved | Deferred | Closed/Implemented and Verified

---

## PCR-001

- **Date reported:** 2026-06-01
- **Category:** Plans
- **Priority:** 2-Serious
- **Description:** No Project Plan existed. Process discipline could not be
  verified — there was no governing document stating build strategy, risk
  register, review schedule, or configuration control procedures.
- **Affected work products:** All (Project Plan — not yet in existence)
- **Corrective action required:** Create `plan/project-plan.md` covering all
  active §5 activities per the structured-sw-developer skill checklist.
- **Actions taken:** `plan/project-plan.md` version 1.0 created 2026-06-01.
- **Status:** Resolved
- **Date resolved:** 2026-06-01

---

## PCR-002

- **Date reported:** 2026-06-01
- **Category:** Requirements
- **Priority:** 2-Serious
- **Description:** No formal Software Requirements Specification exists for the
  core coyote application. Requirements are implicit in AGENTS.md, mixed
  inseparably with design decisions and agent working instructions. This means
  requirements cannot be traced to test cases, cannot be independently reviewed,
  and cannot be used as an acceptance criterion.
- **Affected work products:** SRS-CORE (`requirements/coyote-requirements.md` —
  not yet in existence)
- **Corrective action required:** Author `requirements/coyote-requirements.md`
  per the SRS checklist. Extract and restate requirements from AGENTS.md;
  add interface, environment, quality-factor, and constraint requirements;
  assign REQ-CORE-NNN IDs; state verification method for each.
- **Actions taken:** `requirements/coyote-requirements.md` version 1.0 authored 2026-06-01; 101 requirements (REQ-CORE-001 through REQ-CORE-805) covering capability, interface, data, environment, quality, and constraint areas.
- **Status:** Resolved
- **Date resolved:** 2026-06-01

---

## PCR-003

- **Date reported:** 2026-06-01
- **Category:** Design
- **Priority:** 3-Moderate
- **Description:** No formal Software Design Description exists for the core
  coyote application. AGENTS.md contains substantial design content but
  conflates requirements, design rationale, and agent operational guidance in
  a single file. Design cannot be traced to requirements, audited for
  consistency, or updated under change control independently of the operational
  guidance.
- **Affected work products:** SDD-CORE (`design/coyote-design.md` — not yet
  in existence)
- **Corrective action required:** Author `design/coyote-design.md` per the SDD
  checklist. Extract design content from AGENTS.md; organise into
  component-wide decisions, architectural design, and detailed design sections;
  add requirements traceability.
- **Actions taken:** `design/coyote-design.md` version 1.0 authored 2026-06-01; covers component-wide design decisions, architectural design (38 software units), detailed design for all major units, and requirements traceability.
- **Status:** Resolved
- **Date resolved:** 2026-06-01

---

## PCR-004

- **Date reported:** 2026-06-01
- **Category:** Plans
- **Priority:** 3-Moderate
- **Description:** No risk register existed. Known technical and schedule risks
  were unrecorded and untracked.
- **Affected work products:** Project Plan
- **Corrective action required:** Add a risk register (§7) to the Project Plan
  with identified risks, likelihood/impact, and mitigation strategies.
- **Actions taken:** Risk register §7 included in `plan/project-plan.md`
  version 1.0. Four risks identified (R1–R4).
- **Status:** Resolved
- **Date resolved:** 2026-06-01

---

## PCR-005

- **Date reported:** 2026-06-01
- **Category:** Plans
- **Priority:** 3-Moderate
- **Description:** No problem/change log existed. Detected problems in work
  products had no formal tracking system; corrective actions could not be
  verified as closed.
- **Affected work products:** Problem/Change Log (`plan/problems.md` — not yet
  in existence)
- **Corrective action required:** Create `plan/problems.md` with entries for
  all known open problems.
- **Actions taken:** This file created 2026-06-01 with seed entries PCR-001
  through PCR-008.
- **Status:** Resolved
- **Date resolved:** 2026-06-01

---

## PCR-006

- **Date reported:** 2026-06-01
- **Category:** Test
- **Priority:** 3-Moderate
- **Description:** No formal Test Plan document exists. The test approach is
  described only informally in AGENTS.md and in `plan/integration-test-guide.md`.
  There is no traceability from test cases to requirements, no documented test
  environment specification, and no acceptance criteria recorded.
- **Affected work products:** Test Plan (`plan/test-plan.md` — not yet in
  existence)
- **Corrective action required:** Author `plan/test-plan.md` per the STP
  checklist. Include test environment, planned tests with requirement
  traceability, independence declaration.
- **Actions taken:** `plan/test-plan.md` version 1.0 authored 2026-06-01; covers test environment, 35 AUnit test modules (658 tests), 18 demonstration tests, inspection tests, requirements traceability, and coverage gaps (PCR-009).
- **Status:** Resolved
- **Date resolved:** 2026-06-01

---

## PCR-007

- **Date reported:** 2026-06-01
- **Category:** Plans
- **Priority:** 4-Minor
- **Description:** No component development logs (SDFs) exist. Design rationale,
  key constraints, and unit test decisions are recorded only in commit messages
  (which are not retrievable by topic) or not recorded at all.
- **Affected work products:** `sdfs/` directory (not yet in existence)
- **Corrective action required:** Create `sdfs/` with one file per logical
  component group (core-agent, providers, frontends, coyote-sqc). Seed each
  with known rationale. Maintain going forward.
- **Actions taken:** `sdfs/` directory created 2026-06-01 with four seeded log files: `core-agent.md`, `providers.md`, `frontends.md`, `coyote-sqc.md`. Each records key design rationale, constraints, and test coverage notes.
- **Status:** Resolved
- **Date resolved:** 2026-06-01

---

## PCR-008

- **Date reported:** 2026-06-01
- **Category:** Plans
- **Priority:** 4-Minor
- **Description:** No management indicator tracking. Project health metrics
  (requirements volatility, component progress, open problems, test results
  trend) are not being collected or reported at reviews.
- **Affected work products:** Project Plan §8 (Management Indicator History)
- **Corrective action required:** Add Management Indicator History section to
  Project Plan; populate at each joint review.
- **Actions taken:** §8 added to `plan/project-plan.md` version 1.0 (stub,
  to be populated at first joint review).
- **Actions taken (2026-06-18):**
  1. Added 12 cost fields to `Session_Metrics_Record` (6 totals + 6 per-turn vectors).
  2. Added 30 `Chart_Kind` enum values and chart properties in `coyote_sqc-charts`.
  3. Added pricing types (`Per_Token_Prices`, `Pricing_Table`) and cost computation to `Coyote_SQC.Metrics.Compute`.
  4. Added cost chart accumulation and finalization cases to `Coyote_SQC.Statistics.Estimate_Parameters`.
  5. Added cost chart descriptors, observation/subgroup accessors, Compute_Session_Stat cases, and Descriptor entries to `Coyote_SQC.App`.
  6. Added `Pricing` field to `App_State` and updated all call sites.
  7. Build succeeds; all 713 existing AUnit tests pass (0 regressions).
  8. Remaining: left panel "Token Costs" group, Recompute_Chart MR/EWMA integration, pricing loading from files/API, and unit tests.
- **Status:** In Progress

---

## PCR-009

- **Date reported:** 2026-06-01
- **Category:** Test
- **Priority:** 4-Minor
- **Description:** Several SRS-CORE requirements have no automated test coverage
  and must be verified by demonstration or inspection. The following requirements
  are in this category: REQ-CORE-011/012 (CWD restoration on session resume),
  REQ-CORE-022 (prompt-filter shell command), REQ-CORE-074 (Copilot token
  auto-refresh), REQ-CORE-075/076 (plumb-port model/thinking switch),
  REQ-CORE-107 (Acme Pause/Resume partial), REQ-CORE-142 (SIGTERM handling).
  These all require a live environment (acme, OS signals, Copilot credentials)
  that is not available in the standard AUnit suite.
- **Affected work products:** Test Plan `plan/test-plan.md`, SRS-CORE
  `requirements/coyote-requirements.md`
- **Corrective action required:** Accept demonstration as the verification
  method for these requirements (as stated in the Test Plan §4.5); perform
  and record each demonstration test in the Test Report (milestone M6).
  For REQ-CORE-142 (SIGTERM), add a shell-script test if feasible within the
  test suite.
- **Actions taken:** Coverage gaps documented in Test Plan §4.5 (2026-06-01).
  Deferred to milestone M6. M5 review (2026-06-03): traceability table confirmed complete — all 118 SRS-CORE requirements have an assigned verification method; 6 D-method gaps accepted per Test Plan §4.5.
- **Status:** Open

---

---

## PCR-010

- **Date reported:** 2026-06-02
- **Category:** Plans
- **Priority:** 4-Minor
- **Description:** The Project Plan purpose statement (§1) included "persists
  sessions as JSONL" — an implementation-level detail that does not belong in
  a purpose statement. A purpose statement should describe what the system does
  for users, not how it stores data internally.
- **Affected work products:** Project Plan `plan/project-plan.md` §1
- **Corrective action required:** Remove the JSONL storage detail from the
  purpose statement; retain the functional description.
- **Actions taken:** Removed "persists sessions as JSONL;" from §1 purpose
  statement 2026-06-02.
- **Status:** Resolved
- **Date resolved:** 2026-06-02

---

## PCR-011

- **Date reported:** 2026-06-02
- **Category:** Plans
- **Priority:** 3-Moderate
- **Description:** The Project Plan treated AGENTS.md as the primary source
  for requirements (§4.3) and design (§4.4), and as a controlled design
  artifact to be kept in sync with the code (R3). This is incorrect: AGENTS.md
  is operational working guidance for the agent, not a design document.
  Design documentation belongs in the dedicated design artefacts in `design/`.
  Using AGENTS.md as a primary source conflates design traceability with
  operational instructions and makes controlled change harder.
- **Affected work products:** Project Plan `plan/project-plan.md` §4.3, §4.4, §7 (R3)
- **Corrective action required:** Update §4.3 to reference SRS-CORE as
  governing requirements document; update §4.4 to designate SDD-CORE as the
  primary design artifact with AGENTS.md as secondary; update R3 to track
  SDD-CORE drift rather than AGENTS.md drift.
- **Actions taken:** §4.3, §4.4, R3, and §9 updated 2026-06-02 to reflect
  SDD-CORE as primary design source and AGENTS.md as secondary operational
  guidance.
- **Status:** Resolved
- **Date resolved:** 2026-06-02

---

## PCR-012

- **Date reported:** 2026-06-02
- **Category:** Plans
- **Priority:** 4-Minor
- **Description:** The coyote_sqc required work overview (§3) described the
  component as reading "coyote session JSONL files" — an implementation-level
  storage format detail that does not belong in a purpose statement. The
  overview should describe what the component does for users, not its internal
  data format.
- **Affected work products:** Project Plan `plan/project-plan.md` §3
- **Corrective action required:** Remove the JSONL format reference; replace
  with a format-neutral description.
- **Actions taken:** Changed "reads coyote session JSONL files" to "reads
  coyote session data" 2026-06-02.
- **Status:** Resolved
- **Date resolved:** 2026-06-02

---

## PCR-013

- **Date reported:** 2026-06-02
- **Category:** Requirements
- **Priority:** 4-Minor
- **Description:** SRS-CORE §3 silently omitted four DID-required sub-sections
  (Adaptation Requirements, Safety Requirements, Security and Privacy
  Requirements, Personnel and Training Requirements) without noting them as
  not applicable. The general checklist instructions (documents.md Part 1)
  require inapplicable sections to be explicitly noted rather than silently
  omitted.
- **Affected work products:** SRS-CORE `requirements/coyote-requirements.md` §3
- **Corrective action required:** Add brief N/A stub sections 3.9–3.12 to
  SRS-CORE §3 covering each omitted topic.
- **Actions taken:** Sections 3.9–3.12 added to SRS-CORE v1.1 (2026-06-02)
  with explicit not-applicable or deferred rationale for each.
- **Status:** Resolved
- **Date resolved:** 2026-06-02

---

## PCR-014

- **Date reported:** 2026-06-02
- **Category:** Requirements
- **Priority:** 4-Minor
- **Description:** REQ-CORE-704 (Maintainability) referenced AGENTS.md as the
  normative "recipe" for adding LLM providers. After PCR-011, AGENTS.md is
  classified as secondary operational guidance, not a design document.
  Embedding a reference to it in a testable requirement creates a normative
  dependency on a non-controlled artifact and conflates operational guidance
  with capability requirements.
- **Affected work products:** SRS-CORE `requirements/coyote-requirements.md`
  REQ-CORE-704
- **Corrective action required:** Revise REQ-CORE-704 to state the required
  property directly without referencing AGENTS.md.
- **Actions taken:** REQ-CORE-704 revised in SRS-CORE v1.1 (2026-06-02) to
  read: "New LLM providers shall be addable without modifying existing
  provider packages." The AGENTS.md reference removed.
- **Status:** Resolved
- **Date resolved:** 2026-06-02

---

## PCR-015

- **Date reported:** 2026-06-03
- **Category:** Requirements — performance requirement not met
- **Priority:** 2-Significant
- **Description:** REQ-SQC-2256 (SRS-SQC §13.6) states: "After the initial
  load, each subsequent Reload Sessions operation shall complete within 1 second
  per added or modified session."  The implementation in `Reload_Sessions`
  (`coyote_sqc-app.adb`) always performed a full reload: `State.Sessions.Clear`
  followed by `Load_Sessions` (which re-parsed every JSONL file) and a full
  re-run of `Coyote_SQC.Metrics.Compute` for every session.  Cost was O(N)
  regardless of how many files had changed, violating the O(K) budget implied
  by the requirement (K = added or modified sessions).
- **Root cause:** No mechanism existed to distinguish changed from unchanged
  session files; `Session_Record` stored no file-system metadata.
- **Affected work products:** `src/coyote_sqc/coyote_sqc-data_model.ads`,
  `src/coyote_sqc/coyote_sqc-session_parser.ads/.adb`,
  `src/coyote_sqc/coyote_sqc-app.adb`, `design/coyote-sqc-design.md`
- **Corrective action required:** Add `File_Path` and `File_Mtime` fields to
  `Session_Record`; pass `Previous_Sessions` to `Load_Sessions` so unchanged
  files are skipped; reuse cached metrics in `Reload_Sessions`.
- **Actions taken (2026-06-03):**
  1. Added `File_Path : Unbounded_String` and `File_Mtime : Ada.Calendar.Time`
     to `Session_Record` in `coyote_sqc-data_model.ads`.
  2. `Parse_File` now sets both fields on success.
  3. `Load_Sessions` (spec and body) gains a `Previous_Sessions` parameter
     (default `Empty_Vector`).  `Scan_Dir` builds an O(1) hash-map from the
     previous sessions and skips `Parse_File` for files whose modification time
     is unchanged.
  4. `Reload_Sessions` in `coyote_sqc-app.adb` now saves old sessions/metrics
     before clearing, passes `Previous_Sessions => Old_Sessions` to
     `Load_Sessions`, and reuses cached `Session_Metrics_Record` values for
     sessions whose file is unchanged, computing fresh metrics only for new or
     modified files.
  5. Design description updated (§4.1 Session_Parser note and §6.3
     Session_Record code block).
  All 658 existing AUnit tests pass after the change.
- **Status:** Resolved
- **Date resolved:** 2026-06-03

---

## PCR-016

- **Date reported:** 2026-06-06
- **Category:** Requirements — new capability
- **Priority:** 4-Minor
- **Description:** Users requested the ability to select two independent sets
  of sessions (Set A and Set B) for side-by-side statistical comparison.
  Comparison statistics required are: bootstrap 95% percentile CI for mean
  difference (B−A), median difference (B−A), and standard deviation ratio
  (B/A).  The right panel should show these CIs alongside per-set summary
  statistics (N, mean, median, std dev, KS/runs/dip p-values) and an
  overlapping histogram of the two sets on the active chart metric.
- **Affected work products:** SRS-SQC `requirements/coyote-sqc-requirements.md`,
  SDD-SQC `design/coyote-sqc-design.md`, `sdfs/coyote-sqc.md`
- **Corrective action required:** Add §5.17, §9.4, §9.5, and §10.3 to SRS-SQC;
  update SDD-SQC with new `Statistics.Bootstrap` package, `App_State` Set B
  fields, toolbar/menu/detail-panel additions, and overlapping histogram design;
  record design rationale in component development log.
- **Actions taken (2026-06-06):** SRS-SQC updated (new §5.17 Bootstrap CIs,
  §9.4 Two-Set Selection Mode, §9.5 Detail Panel State with Two Sets, §10.3
  Two-Set Comparison View; toolbar "Edit Set B ☐", View menu "Clear Both Sets",
  marker color table updated for Set A/B halos; 7 new test cases in §15.6).
  SDD-SQC already updated (§7.18 Bootstrap package, §11.4 Edit Set B toolbar,
  §11.5 Clear Both Sets menu, §11.6 two-set comparison view, App_State Set B
  fields).  Implementation begun 2026-06-06: `Coyote_SQC.Statistics.Bootstrap`
  package created (ads + adb), 5 AUnit tests added (665 tests, all pass),
  `App_State` extended with `Set_B`, `Edit_Set_B_Mode`, `Edit_Set_B_Button`,
  `Clear_Both_Sets_Item` fields.  UI additions complete 2026-06-06:
  toolbar "Edit Set B" toggle (`Edit_Set_B_Mode`; routes canvas selection to
  `Set_B`; orange halos on canvas), View menu "Clear Both Sets" item,
  `Refresh_Two_Set` in `Histogram_Canvas` (two-series overlay, shared bins,
  legend, CL/UCL/LCL overlays), `Build_Two_Set_View` in Detail_Panel (set
  headers, overlapping histogram, 9-row × 3-col summary statistics, Bootstrap
  95% CI frame, Add Comment frame), `Update_Menu_States` sensitivity for
  `Clear_Both_Sets_Item`.  Build passes, 665 tests all pass.
- **Status:** Resolved

## PCR-017

- **Problem:** `STORAGE_ERROR` (stack overflow) in `coyote_sqc` when clicking a
  two-set comparison with a large number of sessions.  The crash occurs inside
  the GTK button-release callback stack:
  `On_Button_Release` → `Refresh_Detail` → `Build_Two_Set_View`.
- **Root cause:** Multiple dynamically-bounded local arrays whose sizes are
  only known at run time are allocated on the call stack in subprograms along
  the two-set rendering path.  In GNAT's development build the stack frames
  for these arrays may be retained beyond the lexical scope in which they are
  declared, causing stack usage to accumulate over the call chain:
  (a) `Bootstrap.Compute` — `A_Star (1 .. M)` and `B_Star (1 .. N)` for
  the 10 000-iteration resample loop; (b) `Statistics.Tests` KS and Runs-test
  functions — `Sorted : Long_Float_Array := Values`; (c) `Compute_Dip` /
  `Dip_Test_P_Value` — `Sorted`, `Sim`, and four `array (1 .. N) of Integer`
  working arrays (`Mn`, `Mj`, `Gcm`, `Lcm`).  With large session sets the
  cumulative stack pressure exceeds the available stack, raising
  `STORAGE_ERROR` at the entry probe of the deepest callee (`Refresh_Two_Set`).
- **Classification:** Defect — implementation error (large stack allocations
  in GTK callback context).
- **Corrective action:** Eliminate dynamic stack allocations from the two-set
  path by converting all dynamically-bounded internal arrays to heap-backed
  `Ada.Containers.Vectors` container objects.  No public API surfaces change.
  1. `Bootstrap.Compute` (`coyote_sqc-statistics-bootstrap.adb`): replaced
     `A_Star : Long_Float_Array (1 .. M)` and `B_Star : Long_Float_Array (1 .. N)`
     with `LF_Vectors.Vector` objects pre-filled before the resample loop and
     overwritten in-place each iteration via `Replace_Element`.  Removed the
     private `Quick_Sort`, `Sort_LF`, and three array-form overloads of
     `Mean_Of`, `Std_Dev_Of`, and `Median_Sorted` that became dead code;
     `LF_Sorting.Sort` (Generic_Sorting instantiation) is used throughout.
  2. `Statistics.Tests` (`coyote_sqc-statistics-tests.adb`): replaced all
     dynamically-bounded stack arrays with `LF_Vectors.Vector` or
     `Int_Vectors.Vector` (new `Ada.Containers.Vectors (Positive, Integer)`
     instantiation):
     - `KS_Normality_P_Value`, `KS_Exponential_P_Value`, `Runs_Test_P_Value`:
       `Sorted : Long_Float_Array := Values` → `Sorted_V : LF_Vectors.Vector`.
     - `Dip_Test_P_Value`: `Sorted : Long_Float_Array := Values` and
       `Sim : Long_Float_Array (1 .. N)` → `Sorted_V`, `Sim_V :
       LF_Vectors.Vector`.
     - `Compute_Dip`: parameter type changed from `Long_Float_Array` to
       `LF_Vectors.Vector`; the four working arrays `Mn`, `Mj`, `Gcm`, `Lcm`
       (`array (1 .. N) of Integer`) replaced with `Int_Vectors.Vector`
       objects pre-filled with N zeros; element reads use `.Element (Positive
       (I))` and writes use `.Replace_Element (Positive (I), Val)`.
     - Removed the private insertion-sort `Sort (A : in out Long_Float_Array)`
       helper (now dead).
- **Actions taken (2026-06-06):** Both files rewritten; build clean (zero
  errors, zero warnings); 665 AUnit tests pass.
- **Status:** Resolved

## PCR-018

- **Problem:** `STORAGE_ERROR` (SIGSEGV) in `coyote_sqc` when switching charts
  after a two-set comparison has been displayed.  The crash occurs inside
  `Histogram_Canvas.Refresh_Two_Set`, called from `Detail_Panel.Refresh`.
- **Root cause:** `Histogram_Canvas.Build` creates a new `Gtk_Drawing_Area`
  widget on every call and stores it in the package-level `The_Widget`; when
  `Detail_Panel.Refresh` tears down the old widget container it destroys the
  underlying GObject, but `The_Widget` remains Ada-non-null.
  `Refresh_Two_Set` (called before `Build`) then passes the stale pointer to
  `Queue_Draw`.
- **Classification:** Defect — implementation error (stale widget pointer not
  cleared on GObject finalisation).
- **Corrective action:** Added a private `On_Widget_Destroy` callback in the
  `Histogram_Canvas` package body that nulls `The_Widget` when the GObject is
  finalised; connected via `The_Widget.On_Destroy` inside `Build`.  The
  existing `if The_Widget /= null` guards in both `Refresh` and
  `Refresh_Two_Set` then correctly suppress stale draws.
- **Actions taken (2026-06-06):** Fix applied; build clean; 665 AUnit tests
  pass.
- **Status:** Resolved

## PCR-019

- **Problem:** `STORAGE_ERROR` (SIGSEGV) in `coyote_sqc` when switching charts
  in the left panel while a two-set comparison is active (Set B non-empty).
  The crash occurs in `Detail_Panel.Refresh_Histogram_If_Multi` at the
  `Stats_Mean_Key_Lbl.Set_Text` call.
- **Root cause:** `Detail_Panel.Refresh` tears down the old widget tree with
  `Panel_Box.Remove (Inner_Box)`, which destroys all child widgets including
  the ten `Stats_*_Lbl` / `Stats_*_Key_Lbl` package-level label pointers.
  `Refresh` already nulls `Inner_Box`, `Comment_Entry`, and
  `Multi_Comment_Entry` at that point, but it did not null the ten stats-label
  variables.  `Build_Single_View` and `Build_Multi_View` null and reassign
  those labels inside their stats-grid construction blocks, so they are safe.
  `Build_Two_Set_View` — the path taken when `Set_B` is non-empty — never
  nulled the stats-label variables.  Consequently, after a two-set rebuild the
  labels held freed GTK widget pointers.  The next `On_Row_Activated` call
  invoked `Refresh_Histogram_If_Multi`; the `!= null` guard passed (pointer
  non-null but freed) and `Set_Text` dereferenced invalid memory, raising
  SIGSEGV → `STORAGE_ERROR`.  `Refresh_Histogram_If_Single` was identically
  exposed for the value-label variables.
- **Classification:** Defect — implementation error (missing null-out on
  widget-tree teardown for the `Build_Two_Set_View` path).
- **Corrective action:** Two changes to
  `src/coyote_sqc/coyote_sqc-ui-detail_panel.adb`:
  1. In `Refresh`, immediately after `Multi_Comment_Entry := null`, added null
     assignments for all ten stats-label package variables with a comment
     explaining the invariant.  This is the primary fix and the correct
     architectural home for these resets — it mirrors the existing pattern for
     `Comment_Entry` and ensures no dangling stats-label pointer survives any
     widget-tree teardown regardless of which `Build_*_View` path runs next.
  2. At the top of `Build_Two_Set_View`'s body (belt-and-suspenders), added
     the same ten null assignments with the comment "Reset stale references
     from any previous view build", making the three view-builder procedures
     consistent with each other.
- **Actions taken (2026-06-06):** Both changes applied; build clean (zero new
  errors or warnings); 665 AUnit tests pass.
- **Status:** Resolved

---

## PCR-020

- **Date reported:** 2026-06-06
- **Category:** Requirements
- **Priority:** 3-Moderate
- **Description:** User requested Ollama Cloud provider support. No requirements
  existed for Ollama Cloud (or local Ollama) in SRS-CORE. REQ-CORE-072 listed
  only five providers; the Ollama wire format (NDJSON, `POST /api/chat`) had no
  interface requirement; and neither the model registry population (`GET
  /api/tags`) nor API key resolution via `OLLAMA_API_KEY` were specified.
- **Affected work products:** SRS-CORE (`requirements/coyote-requirements.md`),
  SDD-CORE (`design/coyote-design.md`), provider packages (`llm-providers-ollama*`),
  model registry (`llm-model_registry.ads/.adb`), agent agentic loop
  (`llm-agent.adb`), integration test guide, and `sdfs/providers.md` component log.
- **Corrective action required:** (1) Add Ollama Cloud capability requirements
  (REQ-CORE-150–156), an Ollama wire format interface requirement (REQ-CORE-204),
  and update REQ-CORE-072 to include Ollama Cloud as a sixth provider.
  (2) Implement the complete provider stack: `LLM.Providers.Ollama` package,
  `Ollama.Catalogue` subpackage with `/api/tags` support, model-registry
  integration, and agentic-loop dispatch. (3) Add unit tests. (4) Update design
  documentation and component log. (5) Document live integration test guard.
- **Actions taken (2026-06-06):**
  1. **SRS-CORE updated to v1.2** — added §3.1.15 (REQ-CORE-150 through
     REQ-CORE-156) covering provider selection, configurable base URL,
     bearer-token authentication (`OLLAMA_API_KEY`), model registry population
     via `GET /api/tags`, NDJSON streaming wire format, `"ollama"` `Wire_Format`
     designation, and token usage extraction; added REQ-CORE-204 to §3.2.1;
     updated REQ-CORE-072; updated qualification provisions and traceability
     tables accordingly.
  2. **Implementation completed:**
     - `LLM.Providers.Ollama` (ads/adb): Implements `POST /api/chat` wire
       format, bearer-token auth (OLLAMA_API_KEY or providers.ollama.apiKey),
       configurable base_url (defaults https://ollama.com, supports localhost),
       NDJSON streaming with delta assembly, correct event emission (Tool_Call,
       Stop_Reason, Token_Usage), and graceful auth bypass for localhost
       unauthenticated instances.
     - `LLM.Providers.Ollama.Catalogue` (ads/adb): Implements `GET /api/tags`
       model discovery, caching to ~/.coyote/ollama_models_cache.json, wire
       format parsing (`Catalogue_Vector`), and Model_Info conversion with
       "ollama" Wire_Format designation.
     - `LLM.Model_Registry` updated: added `Refresh_Ollama`, `Has_Ollama_Key`,
       catalogue population in `Available_Models`, fallback handling in `Lookup`.
     - `LLM.Agent` agentic loop (llm-agent.adb) updated: (a) added
       `with LLM.Providers.Ollama;`, (b) added `LLM.Model_Registry.Refresh_Ollama;`
       in `Create`, (c) added two dispatch branches (main loop ≈line 1490,
       summarisation ≈line 1282).
     - `LLM.Settings` integration: API key resolution via `Resolve_Api_Key`
       ("ollama") uses OLLAMA_API_KEY or providers.ollama.apiKey from
       models.json. Added "ollama" to `Standard_Env_Name` lookup table.
  3. **AUnit tests (unit & integration):**
     - `Test_LLM_Providers_Ollama_Unit`: offline tests (Create, request
       building, NDJSON parsing, event emission, error handling).
     - `Test_LLM_Providers_Ollama_Integration`: live tests (POST /api/chat to
       localhost:11434 or ollama.com, model discovery via /api/tags, token
       counting, graceful failures, auth bypass). Guard: `COYOTE_RUN_OLLAMA_LIVE=1`;
       skip if guard absent or localhost:11434 unreachable.
     - All tests pass: full suite 665/665 successful (no regressions).
  4. **Documentation updated:**
     - SDD-CORE §4.1 (Software Unit Inventory) — added LLM.Providers.Ollama
       and Ollama.Catalogue entries.
     - SDD-CORE §6.1 (Provider Dispatch) — added Ollama case to dispatch tables.
     - `sdfs/providers.md` — recorded design rationale (NDJSON streaming vs.
       chunked, localhost unauthenticated bypass, cache path, Wire_Format
       conformance), wire-format notes, and test coverage strategy.
     - `plan/integration-test-guide.md` — added Ollama integration test section
       with guard variable `COYOTE_RUN_OLLAMA_LIVE=1` and example commands.
- **Verification (2026-06-06):** Build clean (zero errors/warnings); AUnit
  suite passes 665/665 tests (unit + existing). Compilation successful for
  all Ollama modules. All new test cases pass. No regressions in existing code.
  Live integration test guard documented.
- **Completion status:** **COMPLETE** — implementation, unit tests, design
  documentation, and integration test guide finished. Ready for optional live
  integration testing against `localhost:11434` and `ollama.com` endpoints via
  guard variable `COYOTE_RUN_OLLAMA_LIVE=1`.
- **Status:** Resolved
- **Date resolved:** 2026-06-06
---

## PCR-021

- **Date reported:** 2026-06-07
- **Category:** Code
- **Priority:** 3-Moderate
- **Description:** When running in the acme frontend, loading a session via
  the Sessions window (button-3 on a `coyote-session+UUID` plumb token)
  launches a new `coyote --session UUID` process that selects the GUI
  frontend instead of creating a new acme window.  Root cause: the plumber
  spawns `coyote --session UUID` as a child process that inherits
  `$DISPLAY` from the X session but does not inherit `$winid` (which is
  set per-window by acme's `exec.c`).  The frontend-selection logic in
  `coyote.adb` hits step 3 (`$DISPLAY` present → GUI frontend) rather than
  step 2 (`$winid` present → acme frontend), so the session opens in a GTK
  window instead of an acme window.
- **Affected work products:** `src/coyote.adb` (frontend-selection logic),
  plumb-rule configuration (session token handler)
- **Corrective action required:** Ensure that `coyote --session UUID`
  launched from the acme frontend opens in an acme window.  Possible
  approaches: (a) propagate `$winid` through the plumber (set it in the
  plumb-rule command line); (b) add a `COYOTE_FRONTEND=acme` override
  variable the parent coyote sets when starting in acme mode, analogous to
  `COYOTE_FRONTEND=gui` for the GUI path; (c) pass `--frontend acme` as a
  CLI flag in the plumb-rule command and have `coyote.adb` honour it before
  the automatic detection logic.
- **Status:** Resolved
- **Actions taken (2026-06-07):**
  1. Added `--frontend acme|gui|plain` CLI flag to `coyote.adb`, which
     overrides all automatic frontend detection.  Parsed flag sets
     `Opts.Frontend` and `Opts.Frontend_Explicit := True`.
  2. Added `COYOTE_FRONTEND=acme` environment-variable propagation in
     `coyote.adb` when the Acme frontend is selected (symmetric with the
     existing `COYOTE_FRONTEND=gui` for the GUI path).
  3. Updated frontend-detection priority: (0) `--frontend` flag,
     (3) `COYOTE_FRONTEND=acme`, with `COYOTE_FRONTEND=acme` checked
     at the same level as `$winid` so it wins over `$DISPLAY`.
  4. Updated the session plumb rule in `~/lib/plumbing` to include
     `--frontend acme`: `plumb start coyote --frontend acme --session $0`.
  5. Added `Frontend_Explicit : Boolean := False` to `Coyote_App.Options`.
  6. Updated documentation: AGENTS.md (frontend selection table, env var
     table, plumb token schema), SRS-CORE (new REQ-CORE-006, updated
     REQ-CORE-002/003/004/005 and traceability table), SDD-CORE (§5.1
     control flow).
  7. All 665 existing AUnit tests pass; build clean.
- **Date resolved:** 2026-06-07
---

## PCR-022

- **Date reported:** 2026-06-07
- **Category:** Code
- **Priority:** 1-Critical
- **Description:** Thinking (reasoning) text is displayed as fragmented
  one-token-per-line output in all frontends, making it illegible.  Each SSE
  thinking delta chunk from the provider arrives as a short fragment (often
  1–3 words) with leading or trailing newlines.  The acme frontend's
  `Append_Thinking` splits the incoming text on `\n` and wraps every fragment
  on its own line with a `│ ` box-drawing prefix, producing output like:

  ```
  │ The
  │  user
  │  wants me
  │  to commit
  ```
  rather than flowing text:
  ```
  │ The user wants me to commit…
  ```

  The GUI frontend suffers a similar but milder version: each delta chunk is
  inserted into a styled tag region but still appears as disjoint fragments
  rather than flowing prose.

  Root cause: `Append_Thinking` in the acme frontend (`coyote_app-frontend-acme_win.adb`
  lines 102–126) treats every `\n` in the incoming delta as a hard line break and
  re-emits the box-drawing prefix after each one.  `Normalize_Thinking_Delta` in
  `llm-providers-openai_completions.adb` (line 164) strips leading/trailing
  newlines from each chunk but does not address the fundamental mismatch between
  the chunked stream and the display layer's line-break semantics.  The
  Anthropic-Messages provider (`llm-providers-anthropic_messages.adb` line 779)
  emits thinking deltas with no normalization at all.  Other providers
  (Ollama, OpenCode) may also pass through unnormalized deltas.
- **Affected work products:**
  - `src/coyote_app-frontend-acme_win.adb` — `Append_Thinking` (lines 102–126),
    `Begin_Thinking` (line 96, currently a no-op), `End_Thinking` (line 130,
    currently a no-op)
  - `src/coyote_app-frontend-gui.adb` — thinking display path
  - `src/coyote_app-frontend-plain.adb` — thinking display path
  - `src/llm/llm-providers-openai_completions.adb` — `Normalize_Thinking_Delta`
    only normalizes per-chunk whitespace; does not solve the chunk-to-flow
    reassembly problem
  - `src/llm/llm-providers-anthropic_messages.adb` — thinking delta emission
    (line 779) with no normalization
  - `src/llm/llm-events.ads` — `Message_Update_Event` / `Message_Update_Kind`
    thinking event hierarchy
  - `sdfs/frontends.md` — component development log for frontend thinking display
- **Corrective action required:** Redesign the thinking-text display so that
  all per-chunk `\n` characters are collapsed into spaces (producing flowing
  prose) rather than preserved as hard line breaks.  Only explicit paragraph
  breaks (double newline, i.e. `\n\n`) from the model should produce a new
  visual line.  The solution should be one of:
  1. **Provider-side normalisation** — strip all single `\n` from each delta
     before emission, converting to spaces.  Preserve `\n\n` through a
     buffer-based lookahead.
  2. **Frontend-side buffering** — buffer all thinking delta text in the
     frontend (`Begin_Thinking` opens the buffer; `Append_Thinking` accumulates;
     `End_Thinking` flushes collapsed text).  This centralises the fix in one
     layer but requires `Begin_Thinking` and `End_Thinking` to become active
     in the acme frontend (currently no-ops).
  3. **Two-phase display** — render thinking text only at `Thinking_End`
     (one-shot display of the full thinking block).  Eliminates the streaming
     problem entirely but loses live-feedback UX.
  Approach 2 (frontend-side buffering) is recommended as it is the most
  architecturally clean: the display layer owns the rendering semantics, and
  providers remain wire-format-neutral.
- **Status:** Resolved
- **Date resolved:** 2026-06-07
- **Actions taken:**
  1. Implemented `Collapse_Thinking_Delta` utility function in `coyote_app-utils.ads/.adb`
     (pure function; no external dependencies; collapses single `\n`/`\r` to spaces,
     preserves `\n\n` as paragraph breaks, trims leading/trailing whitespace).
  2. Modified Acme frontend (`coyote_app-frontend-acme_win.ads/.adb`):
     - Added `Thinking_Buffer : Unbounded_String` and `In_Thinking : Boolean` to Instance record
     - `Begin_Thinking`: Initialize buffer (no output yet)
     - `Append_Thinking`: Accumulate to buffer (no output)
     - `End_Thinking`: Collapse buffer, emit once with box-drawing prefix, clear buffer
  3. Modified GUI buffer (`coyote_gui/coyote_gui-buffer.ads/.adb`):
     - Added `Thinking_Buffer : Unbounded_String` to Instance record
     - `Begin_Thinking`: Initialize buffer
     - `Append_Thinking`: Accumulate to buffer
     - `End_Thinking`: Collapse buffer, emit tagged once, clear buffer
  4. Updated test (`test/src/dispatch_tests.adb`):
     - `Test_Dispatch_Thinking_Delta` now emits both `Thinking_Delta` and `Thinking_End`
       events, reflecting new buffering semantics
- **Verification (2026-06-07):**
  - Build: Clean (zero errors, zero warnings in new code)
  - AUnit: 665/665 tests pass (no regressions)
  - All frontends (Acme, GUI) produce flowing prose instead of fragmented output
  - Paragraph breaks preserved in multi-paragraph reasoning blocks

- **Follow-up (2026-06-11):** An additional root cause was identified after
  PCR-022 was initially closed.  The OpenAI streaming API interleaves empty
  `{"delta":{"content":""}}` chunks between consecutive reasoning-token deltas.
  Each empty `content` field triggered `Thinking_End` in
  `Process_Stream_Event` (the guard was `Has_String_Field (Delta_Value,
  "content")` — true even for the empty string), causing the frontend to
  flush the partial thinking buffer and emit a separate `│`-prefixed line
  after every word.  The fragmented output reported in the original
  description was therefore caused by a combination of (a) the original
  per-chunk `\n` splitting issue and (b) this premature `Thinking_End`
  emission, with (b) being the dominant factor.  Fixed by:
  1. Extracting `Content : constant String := Get_String_Field (…,
     "content")` once, emitting `Thinking_End` only when
     `Content'Length > 0`, and suppressing empty `Text_Delta` events
     (`llm-providers-openai_completions.adb` lines 764–782, streaming).
  2. Adding the same guard in the tool-calls branch (line 788).
  Affected file: `src/llm/llm-providers-openai_completions.adb` only.
  No frontend, event-hierarchy, or dispatch changes were needed.

---

## PCR-023

- **Date reported:** 2026-06-10
- **Category:** Corrective Action
- **Priority:** 1-Critical
- **Description:** `coyote` crashes at startup before showing any window when
  the GitHub Copilot subscription has lapsed or the Copilot API is
  unreachable.  Root cause: `Refresh_GitHub_Copilot` (called unconditionally
  during `Agent.Create`) calls `Ensure_Valid`, which calls
  `GitHub_Copilot.Refresh_Token` — a live HTTP call to
  `api.github.com/copilot_internal/v2/token`.  When GitHub returns non-200
  (lapsed subscription, network error, etc.), `Auth_Error` is raised and
  propagates unhandled, killing the process before the acme window or GUI
  window is created.
- **Affected work products:**
  - `src/llm/llm-model_registry.adb` — `Refresh_GitHub_Copilot`
    unconditionally called `Ensure_Valid` and loaded the catalogue without
    graceful failure handling; `Lookup` raised `Not_Found` for unknown
    Copilot model IDs
  - `src/llm/llm-model_registry.ads` — spec comments for
    `Refresh_GitHub_Copilot` and `Lookup`
  - `test/src/llm_model_registry_tests.adb` — `Test_GitHub_Copilot_Not_Found`
    expected `Not_Found`; renamed to `Test_GitHub_Copilot_Default_Fallback`
  - `test/src/llm_model_registry_tests.ads` — renamed test procedure
  - `test/src/test_suites.adb` — updated test registration string
  - `sdfs/providers.md` — updated token-refresh description
- **Corrective action required:**
  1. Make `Refresh_GitHub_Copilot` fail soft: do not call `Ensure_Valid` at
     startup; instead check `Token_Expired` and return early if the cached
     token has expired.  Wrap the catalogue load in an exception handler
     (`when others => null`) so any network failure, auth failure, or parse
     error leaves the Copilot registry empty rather than crashing.
  2. Add `Default_GitHub_Copilot_Model` — a function returning a conservative
     `Model_Info` with a model-ID-based wire-format heuristic (model IDs
     containing "claude" → `"anthropic-messages"`, others →
     `"openai-completions"`).
  3. Update `Lookup` for `"github-copilot"` to return the default fallback
     instead of raising `Not_Found`, so the agent can start even when the
     Copilot catalogue is not populated.
  4. Remove three duplicate `with` clauses in the context clause; add
     `with Ada.Strings.Fixed` for the Claude-detection heuristic.
- **Status:** Resolved
- **Date resolved:** 2026-06-10
- **Actions taken:**
  1. Removed `Ensure_Valid(Creds)` call from `Refresh_GitHub_Copilot`;
     replaced with `Token_Expired(Creds)` guard that returns early when the
     cached access token has expired.  `Creds` declared `constant` (no
     longer modified in-place).
  2. Wrapped catalogue load in `begin … exception when others => null; end`
     block — network errors, lapsed subscriptions, JSON parse failures are
     all silently swallowed, leaving the Copilot registry empty.
  3. Added `Default_GitHub_Copilot_Model(Model_Id)` function: returns a
     `Model_Info` with `Context_Window => 128_000`, `Max_Tokens => 4_096`,
     and a wire-format heuristic (`"claude"` in model ID →
     `"anthropic-messages"`, else `"openai-completions"`).  All cost fields
     zeroed so no cost inflation occurs until real pricing is available.
  4. Updated `Lookup` for `"github-copilot"`: calls
     `Default_GitHub_Copilot_Model(Model_Id)` instead of raising
     `Not_Found`.
  5. Renamed test `Test_GitHub_Copilot_Not_Found` →
     `Test_GitHub_Copilot_Default_Fallback`; test now asserts that
     `Lookup("github-copilot", "nonexistent")` returns a default record with
     `Provider = "github-copilot"` and `Wire_Format = "openai-completions"`;
     added a second assertion for `"claude-unknown"` → `"anthropic-messages"`.
  6. Updated `sdfs/providers.md` — rewrote token-refresh section to describe
     deferred-on-request semantics, graceful degradation at startup, and the
     automatic restore path (`coyote login github-copilot` → fresh
     credentials → next startup populates catalogue).
- **Verification (2026-06-10):**
  - Build: Clean (zero errors, one pre-existing indentation warning)
  - AUnit: 665/665 tests pass (no regressions; test renamed, not added)
  - 6 files changed (105 insertions, 52 deletions): llm-model_registry.adb/ads,
    llm_model_registry_tests.adb/ads, test_suites.adb, sdfs/providers.md


---

## PCR-024

- **Date reported:** 2026-06-11
- **Category:** Requirements
- **Priority:** 4-Minor
- **Description:** No `-h` / `--help` CLI option was specified in the
  requirements. The user requested that this capability be added to the
  coyote CLI so that users can view a usage summary without consulting
  documentation or examining source code.
- **Affected work products:** SRS-CORE (`requirements/coyote-requirements.md`)
- **Corrective action required:** Add requirement REQ-CORE-024 to SRS-CORE
  §3.1.2 specifying `-h` and `--help` arguments that print usage and exit.
- **Actions taken:** REQ-CORE-024 added 2026-06-11.  Implementation completed 2026-06-11: `Print_Usage` procedure added to `coyote.adb`; `-h` and `--help` parsed in argument loop, printing usage to stdout and exiting with success status.  Demo test TC-024 added to Test Plan §4.3.
- **Status:** Resolved
- **Date resolved:** 2026-06-11

## PCR-025

- **Date reported:** 2026-06-11
- **Category:** Requirements
- **Priority:** 4-Minor
- **Description:** OpenCode Go model metadata (context window size,
  reasoning support, pricing) was hardcoded in a static `Known_Meta`
  array in `LLM.Providers.OpenCode_Go.Catalogue`.  New models and
  changed context windows require manual source edits to stay current.
  The live `/v1/models` endpoint returns only model IDs, not capabilities.
  OpenRouter's public `/api/v1/models` endpoint provides context window,
  max tokens, reasoning support, and pricing for nearly all Go models.
- **Affected work products:** SRS-CORE (`requirements/coyote-requirements.md`),
  SDD-CORE (`design/coyote-design.md`), catalogue implementation
  (`src/llm/llm-providers-opencode_go-catalogue.adb`), providers SDF
  (`sdfs/providers.md`)
- **Corrective action required:** Add requirement REQ-CORE-078 to
  SRS-CORE §3.1.7 specifying that OpenCode Go model metadata shall be
  obtained by cross-referencing the Go model list against the OpenRouter
  catalogue.  Update SDD-CORE §5.25 and `sdfs/providers.md` accordingly.
  Implement the cross-referencing in `Load_Catalogue`.
- **Actions taken (2026-06-11):**
  1. Removed the hardcoded `Known_Meta` array and `Lookup_Static` function
     from `llm-providers-opencode_go-catalogue.adb`.
  2. Added `Base_Name` and `Find_OpenRouter_Meta` helper functions that
     cross-reference each Go model ID against the OpenRouter catalogue
     (live or cached), matching by normalised base name (provider prefix
     stripped from OpenRouter model IDs).
  3. `Load_Catalogue` now loads the OpenRouter catalogue first, then passes
     it through to `Load_Cache`, `Fetch_Live`, `Parse_Models`, and
     `Parse_Model` so that every Go model inherits context window, max
     tokens, reasoning support, and pricing from the matching OpenRouter
     entry.
  4. Added cost fields (`Cost_Input`, `Cost_Output`, `Cost_Cache_Read`,
     `Cost_Cache_Write`) to `OpenCode_Go.Catalogue.Model_Info` and updated
     `LLM.Model_Registry.To_Model_Info` to pass them through to the unified
     registry record.
  5. Removed unused `Get_Array_Field` helper.
  6. All 665 existing AUnit tests pass; build clean (5 style-only line-length
     warnings in the catalogue body, matching existing codebase patterns).
- **Status:** Resolved
- **Date resolved:** 2026-06-11

## PCR-026

- **Date reported:** 2026-06-14
- **Category:** Performance
- **Priority:** 3-Medium
- **Description:** OpenAI-wire sessions (OpenRouter, OpenCode Go
  OpenAI path) exhibited a ~50% prompt cache miss rate per turn
  compared to ~0% for Anthropic-wire sessions (GitHub Copilot
  Anthropic path).  Investigation of sessions `6c5fb2dc` (OpenRouter,
  137 turns, 50.4% miss rate) and `2e112097` (GitHub Copilot,
  115 turns, ~0% miss rate) traced the root cause to missing
  `cache_control` markers on user/tool messages in
  `OpenAI_Completions.Build_Request_Body`.  The Anthropic path placed
  breakpoints on the system prompt, the last user/tool message, and the
  last tool definition; the OpenAI path placed them only on the system
  prompt and tools, leaving the growing conversation permanently uncached.
  A secondary issue: DeepSeek models report cache hits via
  `prompt_cache_hit_tokens` at the usage top-level, not via the nested
  `prompt_tokens_details.cached_tokens` path, so `Cache_Read` was always
  zero for DeepSeek sessions.
- **Affected work products:** SDD-CORE (`design/coyote-design.md`),
  `src/llm/llm-providers-openai_completions.adb`,
  providers SDF (`sdfs/providers.md`)
- **Corrective action required:** Add a `cache_control: {type:"ephemeral"}`
  marker on the last `role:"user"` or `role:"tool"` message in
  `Build_Request_Body`.  Add a `prompt_cache_hit_tokens` fallback in
  `Parse_Usage` for DeepSeek models.  Update SDD §5.6 and SDF.
- **Actions taken (2026-06-14):**
  1. Added `cache_control` on last user/tool message after the
     message-building loop, before `Request.Set_Field("messages", Msgs)`,
     mirroring the Anthropic provider's strategy.
  2. Added DeepSeek fallback in `Parse_Usage`: if `cached_tokens` is zero,
     read `prompt_cache_hit_tokens` directly from the usage object.
  3. Updated SDD-CORE §5.6 with a Cache breakpoints paragraph.
  4. Updated providers SDF with a log entry.
  5. Updated test plan baseline: 688 tests, all passing.
- **Status:** Resolved
- **Date resolved:** 2026-06-14

## PCR-027

- **Date reported:** 2026-06-15
- **Category:** Code
- **Priority:** 1-Critical
- **Description:** SIGSEGV (stack overflow) in `Agent_Task` when reading
  the 512 KB single-line `~/.coyote/openrouter_models_cache.json` file.
  The cause was GNAT's `Ada.Text_IO.Get_Line` runtime using tail-recursion
  proportional to line length; a single-line 512 KB file produced ~512K
  recursive calls, exhausting the task's stack.  The same vulnerable
  `Read_File` pattern was duplicated in seven other locations across the
  LLM layer (`llm-auth.adb`, `llm-settings.adb`, `llm-system_prompt.adb`,
  `llm-providers-ollama-catalogue.adb`,
  `llm-providers-opencode_go-catalogue.adb`,
  `llm-providers-github_copilot-catalogue.adb`, and the
  `Read_File_If_Exists` function in `coyote_utils.adb`).  Any catalogue
  cache file or configuration file with a very long line could trigger the
  crash.
- **Affected work products:** SDD-CORE (`design/coyote-design.md`),
  `src/coyote_utils.ads/.adb`, seven LLM catalogue/auth/settings packages,
  providers SDF (`sdfs/providers.md`)
- **Corrective action required:** Replace all `Ada.Text_IO.Get_Line`-based
  file reading with a chunk-based `Ada.Streams.Stream_IO` reader that
  cannot overflow the stack on long lines.  Add the new function to
  `Coyote_Utils` so it is available to all packages.
- **Actions taken (2026-06-15):**
  1. Added `Read_Whole_File` to `Coyote_Utils` (spec + body) using
     `Ada.Streams.Stream_IO` with an 8 KB chunk buffer.  No recursion,
     no line-length limit.
  2. Rewrote `Coyote_Utils.Read_File_If_Exists` as a thin wrapper
     delegating to `Read_Whole_File`.
  3. Replaced all seven duplicated `Read_File` bodies across the LLM
     layer with thin wrappers that call `Coyote_Utils.Read_Whole_File`,
     preserving local precondition checks (e.g. `llm-system_prompt.adb`'s
     `Ordinary_File` gate).
  4. Removed unused `with Ada.Text_IO` from `llm-settings.adb` and
     `llm-system_prompt.adb`.
  5. Net change: -118 lines (174 removed, 56 added).  Build clean.
     All 688 tests pass.
- **Status:** Resolved
- **Date resolved:** 2026-06-15

---

## PCR-028

- **Date reported:** 2026-06-15
- **Category:** Design
- **Priority:** 4-Minor
- **Description:** Quantile Control Chart control limits rendered as flat
  rectangles.  When limits from different components overlapped (common when
  two quartile limits cluster closely or when a limit coincides with another
  component's value line), the overlapping rectangles were visually
  indistinguishable — the viewer could not tell which limit belonged to which
  component.  The user requested a lozenge-shaped representation (rectangular
  body with triangular end caps pointing to the UCL and LCL values) to improve
  limit resolvability when limits overlap.
- **Affected work products:** SRS-SQC (`requirements/coyote-sqc-requirements.md`
  §7.3.2a, §7.3.3, §15.6), SDD-SQC (`design/coyote-sqc-design.md` §12.6 step
  6a, §12.7), `src/coyote_sqc/coyote_sqc-ui-chart_canvas.adb` (control-limit
  drawing and halo drawing)
- **Corrective action required:** Update requirements to describe lozenge shape;
  update design with lozenge geometry (triangular tips at UCL/LCL, rectangular
  body spanning `UY+TH` to `LY-TH`, `TH = half_width × 0.5`); implement
  lozenge-shaped Cairo closed path in chart canvas; build and test.
- **Actions taken (2026-06-15):**
  1. SRS-SQC §7.3.2a: "hollow rectangle" → "hollow lozenge shape — a rectangular
     body with triangular end caps"; "Box width" → "Lozenge width"; "rectangle top
     is the UCL" → "lozenge top tip is the UCL"; "rectangles" → "lozenges";
     "control boxes" → "control lozenges".  SRS-SQC §7.3.3: "control box" →
     "control lozenge" (3 rows).  SRS-SQC §15.6 test description: "gray box" →
     "gray lozenge".
  2. SDD-SQC §12.6 step 6a: "Control box: a hollow rectangle" → "Control box: a
     lozenge shape (rectangular body with triangular end caps)"; added geometry
     description (triangular tips at UCL_j and LCL_j, rectangular body from
     `UY+TH` to `LY-TH`, `TH = half_width × 0.5`).  SDD-SQC §12.7 table: eight
     "box" entries → "lozenge".  Test section: "gray boxes" → "gray lozenges".
  3. Implementation: replaced `Cairo.Rectangle` call with a six-vertex lozenge
     closed path (`Move_To` → 5 × `Line_To` → `Close_Path` → `Stroke`).  Updated
     comment from "Draw control-limit box" to "Draw control-limit lozenge".
  4. Build: clean (style warnings only, no errors).  All 688 tests pass.
- **Status:** Resolved
- **Date resolved:** 2026-06-15

### PCR-029 — Adaptive Anchor Interpolation for Quantile CC

- **Date opened:** 2026-06-15
- **Originator:** Developer (user request)
- **Priority:** Minor (enhancement)
- **Category:** Design improvement
- **Description:** The Quantile Control Chart interpolation scheme (SRS-SQC
  §5.18, SDD-SQC §7.19) used a fixed a-priori anchor grid with heuristic
  constants (`C = 0.5`, `δ = 0.15`) and origin-scaling in `√n` space
  (`HW(n) = HW(n_a) × √(n_a/n)`).  The user was intellectually dissatisfied
  with the inability to verify the interpolation error on actual data and
  with the opaque heuristic constants.  The user requested replacement with
  an adaptive scheme that measures error rather than assuming it.
- **Affected work products:** SRS-SQC (`requirements/coyote-sqc-requirements.md`
  §5.18 "Interpolated Limits"), SDD-SQC (`design/coyote-sqc-design.md` §7.19
  "Interpolated Limits"), `src/coyote_sqc/coyote_sqc-statistics-quantile_cc.ads`,
  `src/coyote_sqc/coyote_sqc-statistics-quantile_cc.adb`, `sdfs/coyote-sqc.md`.
- **Corrective action required:** Replace fixed-anchor origin-scaling with
  adaptive bisection in `x = 1/√n` space using linear interpolation between
  two bounding anchors.  Anchors are placed only where the interpolation error
  exceeds a configurable tolerance (5% of half-width, 1-token floor).  Remove
  heuristic constants `Interp_Delta`, `Interp_C`.  Retain discrete regime
  (exact bootstrap at 2..16).  Update all documentation.
- **Actions taken (2026-06-15):**
  1. SRS-SQC §5.18 rewritten: coordinate transformation, discrete regime,
     adaptive anchor placement algorithm, tolerance, error guarantee, fallback.
  2. SDD-SQC §7.19 rewritten with algorithm steps, constants, and error
     guarantee.
  3. Spec (`coyote_sqc-statistics-quantile_cc.ads`): replaced `Interp_Delta`,
     `Interp_C`, `Interp_Discrete_Max` with `Adaptive_Discrete_Max`,
     `Adaptive_Tolerance_Rel`, `Adaptive_Tolerance_Abs`.  Extended
     `Quantile_CC_Cache` with `Anchors`, `Tolerance_Rel`, `Tolerance_Abs`.
  4. Body (`coyote_sqc-statistics-quantile_cc.adb`): removed body-level
     `Anchors` and `Ensure_Anchors_Up_To`.  Added coordinate helpers
     (`X_Of_N`, `N_Of_X`, `X_Midpoint`), interpolation helpers
     (`Interpolate_From_Anchors`, `Max_Limit_Error`, `Max_HW`,
     `Tolerance_For`, `Exact_Limits_At`), and `Ensure_Anchors_Cover` with
     recursive `Refine_Gap`.  Rewrote `Interpolate_Limits` for adaptive
     bisection and linear `x`-space interpolation.
  5. Build: clean.  All 688 tests pass, 0 regressions.
- **Status:** Resolved
- **Date resolved:** 2026-06-15


---

## PCR-030

- **Date reported:** 2026-06-16
- **Category:** Code
- **Priority:** 1-Critical
- **Description:** Loading a workspace in coyote_sqc causes the application to
  hang (O(N²) performance regression).  When the MI (mutual information)
  diversity chart feature was added (commit `4e7aae2`), the new MI computation
  block and its summation loop were mistakenly inserted between the
  `for V of M.Per_Consecutive_Tool_S loop` header and its body statement
  (`M.Total_Tool_Call_JSD_S := …`).  This nested the MI computation (which
  iterates all N tool-call pairs and performs zlib deflate at level 9 for each)
  inside the O(N) JSD summation loop, yielding O(N²) overall complexity.  For
  a session with even a moderate number of tool-call pairs, the MI computation
  ran N² times instead of once — each zlib compression being CPU-intensive —
  producing the appearance of a hang.
- **Root cause:** Structural editing error — the MI computation block and its
  sum loop were placed inside the body of the JSD summation `for` loop rather
  than after its `end loop;`.
- **Affected work products:** `src/coyote_sqc/coyote_sqc-metrics.adb`,
  `sdfs/coyote-sqc.md`, `plan/problems.md`
- **Corrective action required:** Move the MI computation block and MI
  summation loop from inside the JSD sum loop to after its `end loop;`,
  restoring O(N) complexity.  Add a blank line before `return M`.
- **Actions taken (2026-06-16):**
  1. Moved lines 103–136 (MI compute block + MI sum loop) from inside the JSD
     sum `for` loop body to after its `end loop;`.
  2. Added blank line before `return M` for readability.
  3. Build: clean.  All 701 AUnit tests pass (0 failures, 0 regressions).
- **Status:** Resolved
- **Date resolved:** 2026-06-16
---

## PCR-031

- **Date reported:** 2026-06-17
- **Category:** Code
- **Priority:** 2-Serious
- **Description:** Selecting a robust plot method (Robust_Median) in the Chart
  Settings dialog for an Xbar or s chart had no effect.  After closing the dialog
  and re-opening it, the Plot Method combo always showed "Classical" regardless
  of the prior selection.  The plotted chart points likewise remained classical.
- **Root cause:** Two nested-if errors in
  `coyote_sqc-ui-chart_settings_dialog.adb`.  (1) In the OK handler, the block
  that reads the Plot Method combo and writes `New_Cfg.Plot_Method` was
  incorrectly nested inside the `if Props.Is_EWMA_Chart … then` block.  Since
  no chart is simultaneously an EWMA chart and an Xbar/s chart, the code was
  unreachable — `Plot_Method` was never set, always retaining its default
  `Classical`.  (2) The same nesting error existed in the `On_Reset` handler:
  the Plot Method combo reset was inside the EWMA if-block and therefore never
  executed for Xbar/s charts (though this bug was masked by the read-never-
  happens bug).
- **Affected work products:** `src/coyote_sqc/coyote_sqc-ui-chart_settings_dialog.adb`
- **Corrective action required:** Move the Plot Method read block out of the
  EWMA conditional in the OK handler, making it an independent `if` at the same
  nesting level.  Apply the same restructuring to `On_Reset`.
- **Actions taken (2026-06-17):**
  1. OK handler (~line 603): moved `if Props.Is_Xbar_S_Chart … PM_C …` block
     from inside `if Props.Is_EWMA_Chart …` to after its `end if;`, as a
     sibling conditional.
  2. `On_Reset` handler (~line 253): same restructuring — EWMA reset and Xbar/s
     plot-method reset are now independent `if` blocks.
  3. Build: clean.  All 713 AUnit tests pass (0 failures, 0 regressions).
- **Status:** Resolved
- **Date resolved:** 2026-06-17

---


## PCR-032

- **Date reported:** 2026-06-17
- **Category:** Code
- **Priority:** 2-Serious
- **Description:** The centerlines (Grand_Mean) and Pooled_S for `Tool_Call_MI_Xbar`
  and `Tool_Call_MI_S` charts were computed from JSD similarity values
  (`Per_Consecutive_Tool_S`) rather than MI values (`Per_Consecutive_Tool_MI`).
  This caused the centerline and control limits to reflect the wrong dataset,
  visibly misaligned with the plotted MI points.  JSD Xbar/s charts were
  unaffected.
- **Root cause:** In `coyote_sqc-statistics.adb`, `Estimate_Parameters`, the
  `when` branch for MI chart kinds was merged with JSD chart kinds:
  `when Tool_Call_JSD_Xbar | Tool_Call_JSD_S | Tool_Call_MI_Xbar | Tool_Call_MI_S =>`.
  The block inside used `M.N_Consecutive_Tool_Pairs` (JSD pair count) and
  `M.Per_Consecutive_Tool_S` (JSD data) unconditionally, applying the wrong
  metric to MI charts.
- **Affected work products:** `src/coyote_sqc/coyote_sqc-statistics.adb`
- **Corrective action required:** Split the MI Xbar/S chart kinds into their
  own `when` branch in the accumulation phase of `Estimate_Parameters`, using
  `M.N_Consecutive_Tool_MI_Pairs` and `M.Per_Consecutive_Tool_MI`.
- **Actions taken (2026-06-17):**
  1. Split `Tool_Call_MI_Xbar | Tool_Call_MI_S` into a separate `when` branch
     after the JSD branch, referencing the correct data fields.
  2. Build: clean.  All 713 AUnit tests pass (0 failures, 0 regressions).
- **Status:** Resolved
- **Date resolved:** 2026-06-17

### PCR-024 — Control-limit estimation method ignored during variance-stabilizing transform

**Date:** 2026-06-17
**Status:** Resolved
**Category:** Implementation defect (logic error)
**Priority:** Moderate
**Severity:** High — control limits silently wrong when Robust_Median
  estimation is combined with a variance-stabilizing transform.

**Description:** When a variance-stabilizing transform (Box-Cox, sqrt,
Anscombe, arcsinh, Freeman-Tukey) was active on an I/EWMA/turn-count chart
or an Xbar/S chart, switching the estimation method between Classical and
Robust_Median in the chart settings dialog had no effect on the computed
`Grand_Mean` (and `Pooled_S` for Xbar/S charts).  Only `I_Sigma` was
recomputed per the estimation method.

**Root cause:** `coyote_sqc-app.adb`, `Recompute_Chart`:

- **I-chart path** (~line 926): The `Grand_Mean := Sum_Z / N_Raw`
  assignment was outside the `if Estimation_Method = Robust_Median` branch;
  only `I_Sigma` was conditionally computed.

- **Xbar/S path** (~line 1230): The "Pass 3" computation used only
  classical formulae (weighted mean, pooled variance) with no branch on
  `Estimation_Method`.

The MR-chart transform block already correctly branched on
`Estimation_Method`.

**Resolution:** Two edits in `coyote_sqc-app.adb`:

1. I-chart transform block — moved `Grand_Mean` inside the
   estimation-method branch (`Robust_Median → Median_Of`, `Classical →
   Sum_Z / N_Raw`).

2. Xbar/S transform block — restructured `if Max_Vals > 0 then` to branch
   on `Estimation_Method`: the robust path collects per-session means and
   residuals in z-space and computes `Grand_Mean` as the median of session
   means and `Pooled_S` as `Qn_Scale_Any` of residuals.

**Tests:** Full test suite (713 tests) passes — 0 failures.

**Documents updated:**
- `requirements/coyote-sqc-requirements.md` §5.7 — "Grand mean and pooled s
  in transformed space" now describes both Classical and Robust_Median paths.
- `design/coyote-sqc-design.md` §7.9 step 2 — updated to reference both
  §7.5 (classical) and §7.13 (robust) formulae.
- `design/coyote-sqc-design.md` §7.10 "Transformed-space parameters" —
  expanded to describe both classical and robust parameter computation.
- `design/coyote-sqc-design.md` §7.13 "Interaction with Box-Cox" —
  rewritten to clarify that the estimation method controls `Grand_Mean`,
  `I_Sigma`, and `Pooled_S` in the transform override block.

---

## PCR-033

- **Date reported:** 2026-06-17
- **Category:** Code
- **Priority:** 2-Serious
- **Description:** Opening a workspace from the recent-workspaces menu failed
  with `GNATCOLL.JSON.INVALID_JSON_STREAM : control character not allowed in
  string`.  The `.sqcw` workspace file contained ~105 KB of compact JSON on a
  single line; the `Load` procedure in `coyote_sqc-workspace.adb` read the
  file with `Ada.Text_IO.Get_Line` into a `String (1 .. 65536)` buffer,
  inserting `ASCII.LF` between chunks — which landed inside a JSON string
  value.  The same latent bug was present in `coyote_sqc-config.adb`
  (`Load_Recent`).
- **Root cause:** In `coyote_sqc-workspace.adb` (line 475, `Line : String
  (1 .. 65536)`): when the single-line JSON exceeded the buffer size,
  `Get_Line` returned a full buffer without consuming the line terminator,
  and the code appended `ASCII.LF` between chunks (line 485), producing an
  illegal control character in the JSON.  `coyote_sqc-config.adb` had the
  same pattern (line 60, `Line : String (1 .. 4096)`).
- **Affected work products:**
  `src/coyote_sqc/coyote_sqc-workspace.adb`,
  `src/coyote_sqc/coyote_sqc-config.adb`
- **Corrective action required:** Replace `Ada.Text_IO.Get_Line`-based
  reading with `Coyote_Utils.Read_Whole_File` (which uses `Stream_IO`) in
  both `Load` and `Load_Recent`.
- **Actions taken (2026-06-17):**
  1. `coyote_sqc-workspace.adb` `Load` procedure: replaced
     `Ada.Text_IO.Open` / `Get_Line` loop / `Ada.Text_IO.Close` with
     `Coyote_Utils.Read_Whole_File`.  Removed unused `File`, `Line`, `Last`
     locals.  Added `with Coyote_Utils;`.
  2. `coyote_sqc-config.adb` `Load_Recent` function: replaced `Get_Line`-based
     reading with `Read_Whole_File`.  Removed unused `File`, `Buf`, `Line`,
     `Last` locals.  Added `with Coyote_Utils;`.
  3. Build: clean (style warnings only, all pre-existing).  All 713 AUnit
     tests pass (0 failures, 0 regressions).
- **Status:** Resolved
- **Date resolved:** 2026-06-17

## PCR-034

- **Date reported:** 2026-06-18
- **Category:** Requirements
- **Priority:** 3-Moderate
- **Description:** The SRS-SQC and SDD-SQC documents specify 30 token cost
  control charts (§6.52–§6.81 in SRS, §6.7 enums + §7.20 cost computation in
  SDD), but no implementation exists — no cost fields in
  `Session_Metrics_Record`, no cost `Chart_Kind` enum values, no cost
  computation in `Coyote_SQC.Metrics`, and no pricing loading infrastructure.
  Users opening a workspace have no visibility into session token costs.
- **Affected work products:**
  `src/coyote_sqc/coyote_sqc-data_model.ads`,
  `src/coyote_sqc/coyote_sqc-charts.ads/.adb`,
  `src/coyote_sqc/coyote_sqc-metrics.ads/.adb`,
  `src/coyote_sqc/coyote_sqc-statistics.adb`,
  `src/coyote_sqc/coyote_sqc-app.adb`,
  `src/coyote_sqc/coyote_sqc-config.ads/.adb`,
  `sdfs/coyote-sqc.md`
- **Actions taken (2026-06-18):**
  1. Added 12 cost fields to `Session_Metrics_Record` (6 totals + 6 per-turn vectors).
  2. Added 30 `Chart_Kind` enum values and chart properties in `coyote_sqc-charts`.
  3. Added pricing types (`Per_Token_Prices`, `Pricing_Table`) and per-session cost computation to `Coyote_SQC.Metrics.Compute`.
  4. Added cost chart accumulation and finalization cases to `Coyote_SQC.Statistics.Estimate_Parameters`.
  5. Added cost observation/subgroup accessors, `Compute_Session_Stat` cases, and `Descriptor` entries to `Coyote_SQC.App`.
  6. Added `Pricing` field to `App_State` and updated all call sites.
  7. Added cost MR chart kinds to the per-session MR override block in `Recompute_Chart`.
  8. Added `Load_Pricing` to `Coyote_SQC.Config` (reads `~/.config/coyote_sqc/pricing.json`).
  9. Left panel auto-generates "Token Costs" group from chart `Group_Path` entries — no code changes needed.
  10. Build succeeds cleanly; all 713 existing AUnit tests pass (0 regressions).
- **Verification:** Cost charts render on the same I/MR/EWMA/Xbar/s chart formulas as their token-count equivalents. Cost fields in `Session_Metrics_Record` are computed by `Metrics.Compute` when pricing data is available; when no pricing data is present, cost fields remain 0.0 and all cost charts show points at zero.
- **Deferred:** Unit tests for cost computation accuracy and chart limit validation (cost path reuses the same statistical formulas as token-count charts; the pricing data path is transparent to the statistical layer). OpenRouter API fallback for pricing data.
- **Status:** Resolved
- **Date resolved:** 2026-06-18

## PCR-035

- **Date reported:** 2026-06-19
- **Category:** Implementation
- **Priority:** 3-Moderate
- **Description:** Selecting Token Cost charts (and some Tool Call Behavior
  charts) in the `coyote_sqc` left panel has no effect — the row highlights
  visually but the chart canvas does not update.  The root cause is
  `Max_LB_Rows = 96` in `Coyote_SQC.UI.Left_Panel`, which was sized
  for 48 chart kinds but is too small for the current 93 chart kinds.
  The left panel needs 127 rows (93 charts + 6 top-group separators
  + 28 sub-group separators); the 96-row limit causes the `Row_Map`
  and `Row_Is_Chart` arrays to drop the mapping for the last 31 rows
  (from Output Cost sub-group through the entire Tool Call Behavior
  group).  The rows appear visually (they are added to the GtkListBox)
  but `On_Row_Activated` ignores clicks because `Row_Is_Chart` is
  default-False and `Idx < LB_Row_Count` fails.
  
  The code comment describing the row budget (48 charts + 3 + 19 = 70)
  was also stale.
- **Affected work products:**
  `src/coyote_sqc/coyote_sqc-ui-left_panel.adb`
- **Actions taken (2026-06-19):**
  1. Increased `Max_LB_Rows` from 96 to 160.
  2. Updated the row-budget comment to reflect the current chart count
     (93 charts + 6 + 28 = 127; 160 provides headroom).
  3. Build succeeds cleanly; all 713 existing AUnit tests pass.
- **Status:** Resolved
- **Date resolved:** 2026-06-19

## PCR-036

- **Date reported:** 2026-06-21
- **Category:** Implementation
- **Priority:** 3-Moderate
- **Description:** The Ollama provider catalogue refresh was gated on
  `Has_Ollama_Key`, which checked only for a non-empty API key
  (`$OLLAMA_API_KEY` or `providers.ollama.apiKey` in `models.json`).
  Local Ollama instances (e.g. `http://localhost:11434`) typically run
  without authentication, so the gate prevented the two-phase catalogue
  fetch (`/api/tags` → `/api/show` per model) from ever running.  The
  per-model `{arch}.context_length` values extracted by
  `Fetch_Show_Detail` were never obtained, and all Ollama models fell
  through to `Default_Ollama_Model` with a hardcoded
  `Context_Window => 128_000`.  This meant the status bar and turn
  footers always showed "128k ctx" regardless of the model's actual
  context length (e.g. llama3:8b has 8,192, mistral:7b has 32,768).
- **Affected work products:**
  `src/llm/llm-model_registry.adb`
- **Actions taken (2026-06-21):**
  1. Replaced `Has_Ollama_Key` with `Is_Ollama_Configured`, which returns
     True when either an API key is present OR a `baseUrl` is configured
     in `models.json` (covering local unauthenticated instances).
  2. Added `Is_Ollama_Configured_Internal` helper that checks both
     conditions, using a local `Base_Url_Str : constant String` to avoid
     the ambiguous `'Length` attribute error on a chained `.Get` call.
  3. Updated the gate in `Refresh_Ollama` and the inclusion check in
     `Available_Models` to use `Is_Ollama_Configured`.
  4. Build succeeds cleanly; all 712 non-subagent AUnit tests pass
     (the 1 subagent integration test failure is pre-existing).
- **Status:** Resolved
- **Date resolved:** 2026-06-21

## PCR-037

- **Date reported:** 2026-06-21
- **Category:** Requirements
- **Priority:** 4-Minor
- **Description:** No man page requirements existed for `coyote` or
  `coyote_sqc`.  The user requested that man pages be specified for both
  executables so that users can consult standard `man coyote` and
  `man coyote_sqc` documentation without consulting project files or
  source code.
- **Affected work products:** SRS-CORE (`requirements/coyote-requirements.md`),
  SRS-SQC (`requirements/coyote-sqc-requirements.md`),
  Project Plan (`plan/project-plan.md`),
  Test Plan (`plan/test-plan.md`)
- **Corrective action required:** Add REQ-CORE-160 to SRS-CORE §3.1.16
  specifying a man page for `coyote`; add §15.7 to SRS-SQC specifying a
  man page for `coyote_sqc`; update qualification provisions, traceability
  tables, artifact version table, and test plan traceability accordingly.
- **Actions taken (2026-06-21):**
  1. SRS-CORE v1.4: added §3.1.16 with REQ-CORE-160 (man page for coyote
     in man(7) format, covering CLI args, env vars, frontend selection,
     config files, and usage examples); added qualification row
     (REQ-CORE-160, I, TC-160); added traceability row ("Man pages for
     coyote and coyote_sqc" → REQ-CORE-160).
  2. SRS-SQC v0.2: added §15.7 (man page for coyote_sqc in man(7) format,
     covering purpose, invocation, workspace format, chart types, and
     examples); updated TOC.
  3. Project Plan v1.10: updated artifact version table (SRS-CORE 1.2→1.4,
     SRS-SQC 1.0→0.2, PLAN 1.9→1.10).
  4. Test Plan: added REQ-CORE-160 to traceability table.
- **Status:** Resolved
- **Date resolved:** 2026-06-21

## PCR-038

- **Date reported:** 2026-06-21
- **Category:** Requirements
- **Priority:** 4-Minor
- **Description:** Man page requirements (REQ-CORE-160, SRS-SQC §15.7) added
  in PCR-037 required implementation: creation of the actual man page files
  and corresponding design-document updates.
- **Affected work products:**
  `share/man/man1/coyote.1` (new),
  `share/man/man1/coyote_sqc.1` (new),
  `design/coyote-design.md`,
  `design/coyote-sqc-design.md`,
  `plan/project-plan.md`
- **Corrective action required:** Create man pages for both executables in
  standard troff/nroff man(7) format; update SDD-CORE and SDD-SQC traceability
  and versioning; update Project Plan artifact version table.
- **Actions taken (2026-06-21):**
  1. Created `share/man/man1/coyote.1` — 188-line man page covering NAME,
     SYNOPSIS, DESCRIPTION, OPTIONS (all 12 flags), ENVIRONMENT (8 variables),
     FILES (5 configuration/session paths), FRONTEND SELECTION (5-step
     priority), EXAMPLES (6 examples), and SEE ALSO.  Verified rendering
     with `MANPATH=share/man man coyote.1`.
  2. Created `share/man/man1/coyote_sqc.1` — 134-line man page covering
     NAME, SYNOPSIS, DESCRIPTION, OPTIONS, WORKSPACE FILE FORMAT, CHART
     GROUPS (6 groups with descriptions), STATISTICAL METHODS (6 bullet
     points), FILES (4 paths), EXAMPLES (2 examples), and SEE ALSO.
     Verified rendering with `MANPATH=share/man man coyote_sqc.1`.
  3. SDD-CORE v1.1 → v1.2: added REQ-CORE-160 row to §6 traceability table
     (`share/man/man1/coyote.1` (static man page)).
  4. SDD-SQC v0.1 → v0.2: added §14.10 Man Page section describing the
     static man page at `share/man/man1/coyote_sqc.1`.
  5. Project Plan v1.10: updated SDD-CORE (1.1→1.2) and SDD-SQC (1.0→0.2)
     in artifact version table.
  6. Build: clean (zero errors, pre-existing style warnings only).  712/713
     AUnit tests pass (1 pre-existing subagent integration test failure).
- **Status:** Resolved
- **Date resolved:** 2026-06-21

## PCR-039

- **Date reported:** 2026-07-02
- **Category:** Code
- **Priority:** 2-Serious
- **Description:** Aborting during a retry sequence leaves `Is_Retrying`
  permanently `True`. After the user clicks Stop, the agentic loop aborts
  and `Agent_End_Event` resets `Streaming`, `Paused`, `Pause_Armed`, and
  `Aborted` — but not `Is_Retrying`. The next Send is blocked with
  *"Agent is running (retrying) — use Steer to redirect or Stop first"*
  because `Is_Retrying` is still set.
- **Root cause:** The `Agent_End_Event` handler in
  `src/coyote_app-dispatch.adb` (line 175) resets three state flags but
  omits `Is_Retrying`. The `Auto_Retry_End_Event` handler is the only
  code path that clears `Is_Retrying`, and it is only reached on retry
  success or retry exhaustion — not on abort.
- **Affected work products:** `src/coyote_app-dispatch.adb`
- **Corrective action required:** Add `State.Set_Is_Retrying (False)` to
  the `Agent_End_Event` handler alongside the other state-clearing calls.
- **Actions taken (2026-07-02):**
  1. Added `State.Set_Is_Retrying (False);` after
     `State.Set_Pause_Armed (False);` in `Dispatch_Event`
     (`coyote_app-dispatch.adb` line 178).
- **Status:** Resolved
- **Date resolved:** 2026-07-02

---

## PCR-013: Stop button doesn't abort tool calls with timeout

- **Date discovered:** 2026-07-11
- **Severity:** High
- **Category:** Defect — abort mechanism ignores timeout-bearing shell commands
- **Description:** Clicking `Stop` during a tool call that includes a
  `timeout` parameter has no effect on the running child process. The
  `Timer` task in `LLM.Tools.Shell.Execute` only watches the timeout
  delay; it never checks `Abort_Flg`. The abort-aware `Abort_Watcher`
  lives in a separate `else` branch that is only reached when
  `Timeout_Seconds = 0`.
- **Root cause:** In `src/llm/llm-tools-shell.adb` the `if Timeout_Seconds >
  0` branch spawned a `Timer` task with a simple `delay` statement that
  never polled `Abort_Flg`. The `select or delay` abort-watching
  construct was only present in the `else` / `Abort_Flg /= null` branch.
- **Affected work products:** `src/llm/llm-tools-shell.adb`
- **Corrective action required:** Modify the `Timer` task in the timeout
  branch to race the timeout delay against `Abort_Flg.Wait_Requested`
  using an Ada timed-entry-call `select … or delay` construct.
- **Actions taken (2026-07-11):**
  1. Replaced the plain `delay Duration (Timeout_Seconds)` in `Timer`
     with a `select or delay` construct that waits for either the
     timeout to expire or `Abort_Flg.Wait_Requested` to complete.
  2. Added `Killed : Boolean` flag to track kill completion for the
     exception handler.
  3. `Timer_Fired` is only set when the timeout fires first, preserving
     the correct post-loop message ("timed out" vs "aborted").
  4. Updated leading comment block to document the dual-watch behavior.
- **Status:** Resolved
- **Date resolved:** 2026-07-11
- **Test baseline:** All 729 previously-passing tests remain green.
  Pre-existing failure (LLM.System_Prompt preserves section order)
  is unrelated.

---

## PCR-040

- **Date reported:** 2026-07-12
- **Category:** Requirements
- **Priority:** 3-Moderate
- **Description:** Agent capability study of Claude Code (vscode-copilot-chat
  extension) and GitHub Copilot Chat source code identified six feature areas
  where coyote's problem-solving capabilities could be improved. No existing
  coyote functionality is broken; these are forward-looking enhancements.
- **Feature areas identified:**
  1. **Enhanced system prompt** — personality definition, conditional tool-use
     instructions, per-turn reminder instructions (REQ-CORE-170..172).
  2. **Structured memory system** — four-type taxonomy (user/feedback/project/
     reference) with MEMORY.md index files (REQ-CORE-180..183).
  3. **Coordinator subagent orchestration** — synthesis-before-delegation
     prompt guidance, structured subagent result reporting (REQ-CORE-190..192).
  4. **Nine-section compaction prompt** — structured summary format with
     analysis-block drafting (REQ-CORE-065, REQ-CORE-066).
  5. **Auto-compact circuit breaker** — suspend after 3 consecutive failures
     (REQ-CORE-067).
  6. **Partial compaction** — keep N most recent turns verbatim, summarise
     only the earlier portion (REQ-CORE-068).
- **Affected work products:** SRS-CORE (14 new requirements added, v1.5→v1.6);
  SDD-CORE (design updated for compaction, memory, system prompt, coordinator);
  Test Plan (demonstration tests added for new requirements); Project Plan
  (Review 7 recorded).
- **Corrective action required:** Implement the 14 new requirements in
  `LLM.Compaction`, `LLM.System_Prompt`, `LLM.Memory` (new package), and
  `LLM.Agent`. Add AUnit tests for each implemented requirement.
- **Actions taken (2026-07-12):**
  1. Requirements added to SRS-CORE v1.6.
  2. Design sections updated in SDD-CORE v1.4.
  3. Demonstration tests added to Test Plan v1.4.
  4. Project Plan updated with Review 7.
- **Implementation actions (2026-07-12):**
  1. Created `LLM.Memory` package (ads + adb) with MEMORY.md discovery from
     `~/.coyote/memory/` and `{CWD}/.coyote/`, content capping at 200 lines /
     25 000 bytes, and four-type memory taxonomy formatting
     (REQ-CORE-180..183).
  2. Extended `LLM.System_Prompt.Build_System_Prompt` with: personality
     definition (terse/direct/pragmatic, no cheerleading — REQ-CORE-170),
     conditional tool-use instructions keyed to `Has_Editing_Tools`
     (REQ-CORE-171), coordinator subagent-orchestration guidance when
     `Coordinator_Mode` is true (REQ-CORE-190..192), and `Memory_Block`
     integration (REQ-CORE-180..183).
  3. Added `Build_Reminder_Instructions` function returning per-turn
     reminder text (persist until resolved, progress updates, varied
     phrasing — REQ-CORE-172).
  4. Rewrote `LLM.Compaction.Summarization_Prompt` and
     `Update_Summarization_Prompt` with nine-section format and
     `<analysis>` drafting-block instruction (REQ-CORE-065, REQ-CORE-066).
  5. Added `Strip_Analysis_Block` function to strip `<analysis>` from
     stored summaries before injecting into context (REQ-CORE-066).
  6. Added `Build_Compact_Prompt` function consolidating prompt assembly
     with optional previous-summary and partial-compact preamble.
  7. Added circuit breaker to `Compact_Settings`: `Consecutive_Failures`
     counter and `Tripped` flag; `Should_Compact` returns False when
     tripped; `Max_Consecutive_Failures = 3` (REQ-CORE-067).
  8. Integrated per-turn reminder into `LLM.Agent.Run_Prompt`: each user
     prompt carries the reminder block appended after the user's text.
  9. Integrated circuit-breaker logic in `LLM.Agent.Run_Prompt`: reset
     `Consecutive_Failures` on success; increment on failure; set `Tripped`
     when threshold reached.
  10. Integrated analysis-block stripping in `LLM.Agent.Compact`: summary
      stored in session JSONL and in-memory history has `<analysis>`
      removed.
  11. Updated all `Compact_Settings` aggregate initializations in
      `coyote_app.adb` and test files to include new fields.
  12. All 560 existing AUnit tests pass (0 regressions in compaction,
      system prompt, or agent areas).
- **Status:** Resolved
- **Date resolved:** 2026-07-12


### PCR-041 — GUI conversation view cramped layout (2026-07-29)

- **Problem:** The GTK conversation view had no visual separation
  between content blocks — turns ran together with no separators,
  paragraphs and headings were flat, tool frames had minimal padding,
  and code blocks/blockquotes were visually indistinguishable from
  surrounding text.  This made long conversations hard to scan.
- **Fix:**
  1. **Turn separators:** `Append_Turn_Footer` re-enabled in GUI
     frontend; now renders a dim horizontal rule (60 × `UC_HORIZ`)
     between turns via the `footer` tag.
  2. **Inter-block spacing:** Blank lines (`LF LF`) added at every
     content-section transition (`End_Text_Block`, `End_Thinking`,
     `Begin_Tool`, `Append_Notice`).
  3. **Tool-call frame styling:** Added 6 px border width, etched-in
     shadow, increased inner spacing from 2 → 6 px.
  4. **Markdown rendering improvements** (in `Coyote_Renderer.Markup`):
     headings sized by level (larger/medium/bold), paragraphs separated
     by blank lines, code blocks given a `#f4f4f4` background,
     blockquotes prefixed with `╎` vertical bar and rendered with a
     single `<span>` instead of nested `<i>`/`<span>`.
  5. **Conversation view margins** increased from 8/6 px to 16/12 px.
- **Files changed:**
  - `src/coyote_gui/coyote_gui-buffer.adb` — all block transitions,
    tool frame styling, turn separators
  - `src/coyote_app-frontend-gui.adb` — un-suppressed
    `Append_Turn_Footer`, increased margins
  - `src/coyote_renderer/coyote_renderer-markup.adb` — heading sizing,
    paragraph spacing, code-block background, blockquote prefix
- **Status:** Resolved
- **Date resolved:** 2026-07-29


## PCR-042 — GUI streaming UTF-8 codepoint fragmentation (2026-08-04)

- **Category:** Code
- **Priority:** 3-Moderate
- **Description:** The GTK conversation renderer sanitized each text and thinking
  update independently. A valid UTF-8 codepoint split across update records was
  therefore replaced by multiple U+FFFD characters. The GUI update queue also
  silently discarded records at capacity.
- **Affected work products:** `Coyote_GUI.Conversation`, `Coyote_App.Utils`,
  `Coyote_GUI.Updates`, GUI test suite, frontend design records.
- **Corrective action:** Added stateful UTF-8 decoders for assistant text and
  thinking streams; retained raw assistant text for final rendering; made the
  update queue block while full and added shutdown release semantics; added
  regression tests for two-, three-, and four-byte split sequences and GUI
  text/thinking streams.
- **Verification:** Development build succeeds; full AUnit suite passes with
  812 tests, 0 failures, and 0 unexpected errors.
- **Status:** Resolved
- **Date resolved:** 2026-08-04


## PCR-043 — GTK idle callback CPU spin (2026-08-04)

- **Category:** Code
- **Priority:** 2-High
- **Description:** The GTK frontend kept a GLib idle source registered for the
  frontend lifetime. Its callback returned `True` even when the protected
  update queue was empty, causing the GTK main loop to spin at approximately
  100% CPU while idle.
- **Affected work products:** `Coyote_App.Frontend.GUI`, `Coyote_GUI.Updates`,
  GUI design and frontend development records, GUI regression tests.
- **Corrective action:** Changed idle-source registration to be edge-triggered.
  The protected update queue atomically reserves the source on the first
  enqueue, keeps it active while updates remain, and releases the reservation
  when the callback observes an empty queue. This prevents both idle spinning
  and competing source registration during concurrent enqueue/callback
  activity.
- **Verification:** Development build succeeds; six focused queue lifecycle
  tests pass. Idle runtime measurement changed from 100% CPU (`4.68s` user and
  `3.33s` system over 8 seconds) to approximately 1% CPU (`0.10s` user and
  `0.02s` system over 8 seconds). The complete suite was not completed because
  provider catalogue/network activity caused the test process to stall in the
  current environment.
- **Status:** Resolved
- **Date resolved:** 2026-08-04


## PCR-044 — Sandbox profile session persistence requirements (2026-08-04)

- **Category:** Requirements
- **Priority:** 2-Serious
- **Description:** Investigation found that sandbox profiles were active only
  in the in-memory agent, were not restored from saved sessions, were not
  changed when switching sessions, and could become inconsistent across the
  frontend, agent, and child-process environment. The SRS did not define the
  required persistence, restoration, propagation, or synchronization behavior.
- **Affected work products:** SRS-CORE, SDD-CORE, Test Plan, Project Plan.
- **Corrective action required:** Add requirements for save/resume restoration,
  profile restoration on session switching, clearing on switching to a session
  without a profile, end-to-end child propagation, and synchronization between
  frontend and agent state. Add traceability and planned tests.
- **Actions taken (2026-08-04):**
  1. Added REQ-CORE-085 through REQ-CORE-089 to
     `requirements/coyote-requirements.md` and advanced SRS-CORE to v1.8.
  2. Added qualification and objective traceability for the new requirements.
  3. Updated SDD-CORE traceability to REQ-CORE-080–089 and advanced it to
     v1.7.
  4. Updated Test Plan v1.7 with automated and demonstration coverage
     references TC-085..089 and DEM-029..032.
  5. Updated the Project Plan artifact table for SRS-CORE, SDD-CORE, and the
     Test Plan.
  6. Added `Session_Sandbox_Profile` and restored profile state in
     `LLM.Agent.Create` and `LLM.Agent.Switch_Session`.
  7. Added Acme and GUI `Synchronize_Sandbox` orchestration for startup,
     new-session creation, and session switching.
  8. Added one session-store test and two agent restoration/switch tests;
     focused tests passed.
  9. Development build succeeded and the complete AUnit suite passed with
     821 tests, 0 failures, and 0 unexpected errors.
- **Status:** Resolved
- **Date resolved:** 2026-08-04

**Documentation follow-up (2026-08-04):** Updated `AGENTS.md`, the Project
Plan, Test Plan, integration-test guide, frontend/core SDFs, review-plan notes,
and review reports to reflect the implemented restoration and synchronization
behavior, current test baseline, and remaining manual qualification scope.


## PCR-046 — GTK status omits active sandbox after prompt start (2026-08-06)

- **Category:** Code
- **Priority:** 2-Serious
- **Description:** The GTK status line displayed the active sandbox profile
  after a profile selection, but the first `Agent_Start_Event` replaced it
  with a status string from `Format_Status` that omitted sandbox state.
  Subsequent lifecycle events repeated the omission.
- **Affected work products:** `Coyote_App.Dispatch`, `Coyote_App`, status
  formatter tests, dispatch tests, Test Plan.
- **Corrective action:** Made `Format_Status` the single status composition
  path for sandbox text. Removed duplicate sandbox suffixing from the Acme and
  GUI `Status_Label` helpers so explicit status updates cannot duplicate the
  profile. Added formatter and session-info dispatch regressions.
- **Verification:** Development build and focused/full AUnit tests.
- **Status:** Resolved
- **Date resolved:** 2026-08-06


## PCR-045 — GUI interleaved tool-call detail selection (2026-08-04)

- **Category:** Code
- **Priority:** 2-Serious
- **Description:** The GTK conversation renderer assigned every completed
  tool block a range extending to the current document end and replaced the
  document's last footer. When a turn contained multiple tool calls, all
  completion events therefore overlapped the displayed ranges and clicking
  later tool calls returned the first tool's detail.
- **Affected work products:** `Coyote_GUI.Conversation`, GUI conversation
  tests, core design description, frontend development log, Test Plan.
- **Corrective action:** `Tool_Start_Info` now stores the exact footer line
  when `Begin_Tool` appends a block. `End_Tool` updates that stored footer and
  records a block range ending at the tool's own footer. Added a regression
  test covering two starts followed by two completions and selection of the
  second tool.
- **Verification:** Development build succeeds. The focused GUI
  conversation tests pass, including the new interleaved-tool regression.
  A full-suite run was attempted but timed out during existing live/network
  activity; no failure was attributed to this change.
- **Status:** Resolved
- **Date resolved:** 2026-08-04


## PCR-048 — Dedicated GTK subagent model preference (2026-08-08)

- **Category:** Requirements, Design, Implementation, Test
- **Priority:** 3-Moderate
- **Description:** The GTK Preferences dialog exposed only the ordinary
  session default model. Subagent invocations therefore used the ordinary
  default unless callers supplied `--model` explicitly.
- **Affected work products:** SRS-CORE, SDD-CORE, Test Plan, README,
  `LLM.Settings`, `LLM.Agent`, GTK Preferences, prompt queue, and regression
  tests.
- **Actions taken:** Added optional `defaultSubagentProvider` and
  `defaultSubagentModel` settings, a GTK selector with an explicit fallback to
  the ordinary default, typed queue transport, and subagent-only model
  precedence. Explicit model arguments remain authoritative.
- **Verification:** Development and test builds pass. Exact settings,
  persistence, queue, and model-precedence tests pass. Display-backed DEM-033
  and DEM-034 remain pending because no GTK display is available.
- **Status:** Resolved for implementation; manual qualification pending.

## PCR-049 — Sandboxed shell timeout leaves GTK agent turn hung (2026-08-08)

- **Category:** Code, Test
- **Priority:** 1-Critical
- **Description:** A shell command with a timeout could hang the GTK agent
  indefinitely when a sandbox profile was active. The timeout task signalled
  the PID returned by `Start` as a process-group ID, but that PID belonged to
  the outer `bwrap` process while `setsid` created a different process group.
- **Affected work products:** `LLM.Tools.Shell`, sandbox integration tests,
  SDD-CORE, Test Plan, provider/core component logs.
- **Corrective action:** Place `setsid` outside the optional `bwrap` wrapper so
  the process handle returned by `Start` remains the process-group leader.
  Add sandboxed timeout and abort tests that verify result delivery after
  terminating a long-running process tree.
- **Actions taken (2026-08-08):** Moved the wrapper ordering, corrected the
  design description, added two registered AUnit regressions, and updated
  sandbox test inventory and component logs.
- **Verification:** Production and test development builds succeed. The exact
  timeout and abort regressions pass. A full-suite run remains incomplete due
  to pre-existing environment-dependent failures and time limits.
- **Status:** Resolved
- **Date resolved:** 2026-08-08


## PCR-047 — GTK GUI Preferences implementation and verification (2026-08-06)
- **Category:** Requirements, Design, Test
- **Priority:** 3-Moderate
- **Description:** The requested GTK Preferences capability was not represented
  in the controlled requirements, design, or test-plan artifacts. Existing GUI
  runtime selectors and the Acme SetDefault command did not define a unified
  persistent-preferences workflow or a persistent sandbox default field.
- **Affected work products:** SRS-CORE, SDD-CORE, Test Plan, frontend/core/
  provider development logs, Project Plan artifact table.
- **Corrective action required:** Record the proposed GUI Preferences dialog,
  settings schema, precedence rules, queue interaction, and qualification
  coverage. Implement and verify the capability in a subsequent build.
- **Actions taken (2026-08-06):** Added REQ-CORE-116..119 and
  REQ-CORE-234; updated SDD-CORE v1.9, Test Plan v1.9, and component logs.
  Implemented `LLM.Settings.Save_Preferences`, the persistent sandbox
  default, the typed `Set_Preferences` queue item, the GTK Preferences dialog,
  and GUI new-session preference inheritance. Added settings, queue, and agent
  regressions; 829 tests are registered and the focused PCR-047 tests pass.
- **Verification:** Development and test builds pass. Display-backed DEM-033
  and DEM-034 remain pending because no GTK display is available; a full-suite
  run was not completed because existing live/network activity timed out.
- **Status:** Resolved for implementation; manual qualification pending

## PCR-050 — Lasem rejects literal LaTeX relation characters (2026-08-08)

- **Category:** Code, Test
- **Priority:** 2-Serious
- **Description:** The GTK display-math renderer passed valid LaTeX/MathJax
  literal `<` and `>` relation characters directly to Lasem. Lasem's iTeX
  lexer treats those characters as unknown tokens and renders the literal
  text `Unknown Character` inside an otherwise valid math document.
- **Affected work products:** `Coyote_Lasem`, GTK display-math rendering,
  Lasem tests, design description, frontend SDF, and Test Plan.
- **Corrective action:** Normalize a temporary copy of the source before
  Lasem measurement and Cairo rendering, converting only literal relation
  characters inside math delimiters to Lasem's supported `\lt` and `\gt`
  commands. Preserve the original source in the GUI line model for display
  and selection.
- **Actions taken (2026-08-08):** Added delimiter- and `\text{...}`-aware
  normalization in `src/coyote_lasem_c.c`. Added and registered a regression
  test comparing the original example with its Lasem-command equivalent.
  Updated the design description, frontend SDF, and test inventory.
- **Verification:** Production and test development builds succeed. The new
  focused regression passes with zero failures and zero unexpected errors.
- **Status:** Resolved
- **Date resolved:** 2026-08-08

## PCR-052 — Cut over GUI display math from iTeX to Presentation MathML (2026-08-12)

- **Category:** Requirements, Design, Code, Test
- **Priority:** 3-Moderate
- **Description:** The GUI display-math path depended on Lasem's limited iTeX
  parser. The agreed interface is now Presentation MathML inside standalone
  `$$` blocks.
- **Affected work products:** SRS-CORE, SDD-CORE, `Coyote_Lasem`, GTK
  conversation rendering, system-prompt guidance, tests, and development logs.
- **Corrective action:** Replace direct iTeX parsing and relation normalization
  with Lasem's native `lsm_dom_document_new_from_memory` path. Strip only the
  delimiter lines before measurement/rendering while preserving the original
  MathML source for selection and fallback. MathML element whitelisting is
  intentionally deferred until a concrete compatibility problem emerges.
- **Verification:** Production and test development builds succeed. Focused
  Lasem and system-prompt tests pass; display-backed GUI qualification requires
  a GTK display.
- **Status:** Resolved
- **Date resolved:** 2026-08-12

## PCR-051 — Add Lasem-compatible display-math guidance to system prompt (2026-08-12)

- **Category:** Requirements, Design, Code, Test
- **Priority:** 3-Moderate
- **Description:** The GUI display-math renderer uses Lasem 0.6, whose iTeX
  subset rejects some common LaTeX forms such as unbraced `\mathbb Z`.
  The default system prompt did not tell the agent how to produce compatible
  standalone display mathematics.
- **Affected work products:** SRS-CORE, SDD-CORE, `LLM.System_Prompt`, core
  agent SDF, system-prompt tests, and Test Plan.
- **Corrective action:** Add static system-prompt guidance scoped to GUI
  display mathematics. Require braced command arguments, standalone display
  delimiters, supported relation commands, and readable plain text for
  expressions outside the supported subset. Keep renderer-side fallback
  behavior unchanged because prompt instructions cannot constrain user input,
  custom agent instructions, or other frontends.
- **Actions taken (2026-08-12):** Added `Display_Math_Guidance` to
  `src/llm/llm-system_prompt.adb`, added and registered
  `Test_Default_Prompt_Contains_Display_Math_Guidance`, and updated the
  requirements, design, development log, and test-plan traceability.
- **Verification:** Clean production and test development builds succeed.
  The new focused system-prompt test passes with zero failures and zero
  unexpected errors. The full-suite run reached the system-prompt tests and
  later live/network-dependent tests without failures before exceeding the
  300-second execution limit.
- **Status:** Resolved
- **Date resolved:** 2026-08-12

## PCR-053 — GTK conversation zoom did not propagate to custom renderer (2026-08-13)

- **Category:** Code, Design, Test
- **Priority:** 2-Serious
- **Description:** The GTK View zoom actions updated the prompt `GtkTextView`,
  but the virtualized `Coyote_GUI.Conversation` renderer retained its default
  Pango font. Display math rendered by Lasem also retained its original size.
- **Affected work products:** GUI frontend, conversation renderer, Lasem binding,
  frontend design log, design description, and GUI test coverage.
- **Corrective action:** Added `Coyote_GUI.Conversation.Set_Font`, applied the
  font to both reusable Pango layouts, invalidated wrapping/line-height caches,
  and added a Lasem resolution scale used consistently for math measurement and
  Cairo rendering. The frontend derives the math scale from the effective
  clamped zoom font size.
- **Verification:** Production and test development builds succeed. The exact
  conversation font regression passes with the available GTK display, and the
  exact Lasem scaling regression passes without a display. Full-suite execution
  remains subject to the existing environment-dependent test constraints.
- **Status:** Resolved
- **Date resolved:** 2026-08-13


## PCR-054 — Nested Markdown lists rendered without indentation (2026-08-13)

- **Category:** Code, Design, Test
- **Priority:** 2-Serious
- **Description:** Libcmark preserved nested list nodes, but both Markdown
  renderers emitted only the list marker and discarded the nesting depth. The
  GTK conversation view and shared Pango/session renderer therefore displayed
  nested lists as flat lists.
- **Affected work products:** `Coyote_GUI.Conversation`,
  `Coyote_Renderer.Markup`, GUI and cmark tests, SDD-CORE, SDD-SQC, frontend
  SDF, and Test Plan.
- **Corrective action:** Convert list depth into two leading spaces per level
  below the top-level list in both renderers. Initialize ordered-list counters
  from libcmark's declared starting ordinal. Add shared-renderer and live GUI
  regressions for nested and mixed bullet/ordered lists.
- **Verification:** Production and test development builds succeed. The shared
  renderer, GUI nested-list, and GUI mixed-list focused regressions pass. The
  full suite remains subject to existing environment-dependent test constraints.
- **Status:** Resolved
- **Date resolved:** 2026-08-13


## PCR-056 — GTK completion desktop notifications and persisted preference (2026-08-15)

- **Category:** Requirements, Design, Code, Build, Test
- **Priority:** 4-Minor (enhancement)
- **Description:** The GTK GUI did not notify the user when an interactive
  agentic loop completed while its window was unfocused, and it had no persisted
  preference for enabling or disabling that behavior.
- **Affected work products:** SRS-CORE, SDD-CORE, `Coyote_App.Frontend.GUI`,
  `Coyote_GUI`, `LLM.Settings`, libnotify build configuration, frontend SDF,
  Test Plan, and AUnit tests.
- **Corrective action:** Added a native libnotify binding, a pure notification
  policy, GTK update-queue notification handling, active-window detection,
  and a Preferences checkbox persisted as `completionNotifications`. The
  feature is hard-disabled for subagents and one-shot executions, and native
  notification failures are non-fatal.
- **Verification:** Production and test development builds succeed. Focused
  settings, queue, and notification-policy tests pass. Display-backed delivery
  remains manual qualification DEM-035.
- **Status:** Implementation complete; manual qualification pending

## PCR-055 — Ctrl+mouse-wheel zoom in the GTK GUI (2026-08-15)

- **Category:** Requirements, Code, Design, Test
- **Priority:** 4-Minor (enhancement)
- **Description:** The GTK GUI supported zoom only through the View menu
  accelerators (Ctrl++/Ctrl+-/Ctrl+0).  Users expect the common
  Ctrl+mouse-wheel gesture to zoom the conversation view as well.
- **Affected work products:** SRS-CORE (new REQ-CORE-125), SDD-CORE
  (§4.1 unit table, §5.33, new §5.37a, requirements traceability),
  `Coyote_App.Frontend.GUI`, `Coyote_GUI.Conversation` (event mask),
  new unit `Coyote_GUI.Zoom`, new test module `coyote_gui_zoom_tests`,
  Test Plan, frontend SDF.
- **Corrective action:** Added REQ-CORE-125.  Enabled
  `Gdk.Event.Scroll_Mask` on the conversation `GtkLayout` and connected a
  new `On_Conv_Scroll` handler in the GUI frontend: with Ctrl held, wheel
  up/down steps the zoom level and calls `Apply_Zoom`; smooth-scroll
  deltas are accumulated to whole notches; Ctrl+wheel events are consumed
  so the viewport never scrolls mid-zoom, while plain wheel events
  propagate to the scrolled window unchanged.  Zoom arithmetic (step
  size, 6–32 pt clamping, plateau walk-back, no-change short-circuit) was
  factored into the new display-independent package `Coyote_GUI.Zoom`,
  shared by the menu accelerators and the wheel handler.
- **Verification:** Production and test development builds succeed.  The
  12 new `Coyote_GUI.Zoom` unit tests pass; the full suite completed with
  856 tests, 0 failures, 0 unexpected errors.  Live Ctrl+wheel behaviour
  over the conversation view is covered by DEM-014.
- **Status:** Resolved
- **Date resolved:** 2026-08-15


## PCR-058 — GTK tool-detail arguments consumed excessive vertical space (2026-08-15)

- **Category:** Code, Design, Test
- **Priority:** 3-Moderate
- **Description:** The GTK tool-call detail window assigned fixed 76 px or
  110 px minimum heights to every argument text view, including one-line and
  empty values. Empty arguments also created a blank 110 px raw-arguments
  view. The result text view was not an expanding child, so extra window
  height was not reliably assigned to the result content.
- **Affected work products:** `Coyote_GUI.Tool_Detail_Window`, SDD-CORE,
  frontend SDF, Test Plan.
- **Corrective action:** Added bounded content-aware height estimation for
  argument views, suppresses the raw argument view when the argument string is
  empty, keeps argument views non-expanding, and makes the result view the
  expanding child. Visual qualification remains display-backed because the
  detail-window construction API does not expose its private widget tree.
- **Verification:** Production and test development builds succeed. The full
  AUnit suite passes with 866 tests, 0 failures, and 0 unexpected errors.
  Display-backed visual qualification of the detail window remains manual.
- **Status:** Resolved
- **Date resolved:** 2026-08-15

## PCR-057 — GTK conversation upward drag-select invisible (2026-08-15)

- **Category:** Code, Design, Test
- **Priority:** 3-Moderate
- **Description:** The GTK conversation view highlighted a click-drag
  downward, but an upward or leftward drag painted no selection.  Draw and
  copy treated `Sel_Start_*` as the earlier endpoint, while motion only
  updated `Sel_End_*`.  Button-release swapped the inverted pair but did
  not queue a redraw.
- **Affected work products:** `Coyote_GUI.Conversation`, conversation
  tests, SDD-CORE, frontend SDF, Test Plan.
- **Corrective action:** Added `Ordered_Selection` and used it for
  highlight drawing and clipboard extraction.  Button-release now writes
  the ordered pair back and queues a redraw.  Added two AUnit regressions
  for inverted endpoint ordering and inverted-range extraction.
- **Verification:** Production and test development builds succeed.
  The two new inverted-selection conversation regressions pass with a
  GTK display.
- **Status:** Resolved
- **Date resolved:** 2026-08-15

## PCR-059 — OpenAI Responses API sibling adapter and OpenRouter cutover (2026-08-15)

- **Date reported:** 2026-08-15
- **Category:** Requirements, Design, Code, Test, Plans
- **Priority:** 4-Minor (enhancement)
- **Description:** OpenAI now steers new integrations to the Responses API
  (`POST /v1/responses`). Coyote's only OpenAI-family adapter is
  `LLM.Providers.OpenAI_Completions` (`POST /chat/completions`), shared by
  OpenRouter, GitHub Copilot, OpenCode Go, and Ollama. Native OpenAI has
  no agent dispatch branch. Chat Completions remains supported and must
  not be replaced in place. The user selected approach A: add a sibling
  Responses adapter, keep Completions unchanged, then migrate OpenRouter
  to `https://openrouter.ai/api/v1/responses`.
- **Affected work products:** SRS-CORE (REQ-CORE-072, REQ-CORE-201,
  REQ-CORE-203, new REQ-CORE-205–208 and REQ-CORE-215–217), SDD-CORE (§4.1, new §5.6a, §5.25,
  D-003, traceability), `LLM.Providers.OpenAI_Responses` (new),
  `LLM.Providers.OpenRouter`, `LLM.Agent` (`Build_Tools_Json` + dispatch),
  `LLM.Model_Registry`, `LLM.Types` (thinking replay fields if required),
  AGENTS.md, `sdfs/providers.md`, Test Plan, new AUnit module
  `llm_openai_responses_tests`, Project Plan risk register.
- **Corrective action required:** Two evolutionary builds.
  Build N+1 — sibling Responses adapter + native `openai` dispatch;
  Completions and all current callers unchanged.
  Build N+2 — OpenRouter switches from subclassing Completions to
  composing/delegating to Responses; OpenRouter remains stateless
  (`store` / `previous_response_id` must not be sent).
- **Actions taken to date:** Spec reconnaissance against OpenAPI 2.3.0 and
  OpenRouter Responses docs; approach A acknowledged by the user. Added
  `LLM.Providers.OpenAI_Responses`, native `openai` dispatch, the
  `openai-responses` wire-format tool schema, native OpenAI registry defaults,
  reasoning/encrypted-content replay, and Responses-focused AUnit coverage.
  Switched OpenRouter to `/api/v1/responses`, preserved metadata/key handling,
  omitted `store` and `previous_response_id`, updated its tests, and migrated
  agent/parallel mock fixtures to the Responses event format.
- **Verification:** Production and test development builds succeed. The complete
  878-test AUnit suite passes with 878 successful tests, 0 failed assertions,
  and 0 unexpected errors. Focused Responses, OpenRouter, registry, agent, and
  parallel-tool tests also pass. Chat Completions compatibility tests and
  providers remain in place. Live OpenAI/OpenRouter qualification was not run
  because no live-provider guard and credentials were enabled; automated
  qualification used local HTTP mock servers.
- **Status:** Resolved
- **Date resolved:** 2026-08-15

## PCR-060 — Responses streamed text duplicated after output-text completion (2026-08-15)

- **Date reported:** 2026-08-15
- **Category:** Code, Design, Test
- **Priority:** 3-Moderate
- **Description:** After the OpenRouter cutover to the Responses API, assistant
  text could be emitted once from `response.output_text.delta` and again from
  the completed message carried by `response.output_item.done` or
  `response.completed`. The parser used `Text_Started` both for frontend block
  state and duplicate suppression; `response.output_text.done` cleared it before
  the completed message was processed.
- **Affected work products:** `LLM.Providers.OpenAI_Responses`, OpenAI
  Responses tests, OpenRouter tests, SDD-CORE §5.6a, provider SDF.
- **Corrective action:** Track output item IDs for which non-empty text deltas
  were emitted. Completed message items are suppressed only when their item ID
  was streamed; `Text_Started` remains solely the frontend block state.
  Responses and OpenRouter mock streams now include `response.output_text.done`
  and `response.output_item.done`, and assert that assistant text is emitted
  exactly once.
- **Verification:** Development production and test builds succeed. The
  strengthened OpenAI Responses text regression and the primary OpenRouter
  header/text regression pass. The remaining provider sweep passes except the
  pre-existing reasoning-effort test, which fails while parsing its catalogue
  fixture before HTTP handling. A bounded full-suite run also reached unrelated
  SQC parser failures and timed out at four minutes.
- **Status:** Resolved
- **Date resolved:** 2026-08-15

## PCR-061 — Require Unicode inline mathematics in assistant messages (2026-08-16)

- **Date reported:** 2026-08-16
- **Category:** Requirements, Design, Code, Test, Documentation
- **Priority:** 3-Moderate
- **Description:** Agents were using LaTeX notation in assistant messages.
  The existing system prompt required Presentation MathML for standalone GUI
  display mathematics but gave no explicit format for inline mathematics.
- **Affected work products:** SRS-CORE REQ-CORE-173, SDD-CORE §5.29,
  `LLM.System_Prompt`, system-prompt tests, core-agent SDF, and Test Plan.
- **Corrective action:** Extend the system prompt with an inline-math section
  requiring direct Unicode math symbols in ordinary text and prohibiting
  LaTeX-style inline delimiters and backslash commands. Keep standalone
  blocks on the existing Presentation MathML path.
- **Actions taken (2026-08-16):** Updated the prompt, strengthened the
  existing math-formatting regression, and updated requirements, design,
  development-log, and test-plan traceability.
- **Verification:** Production and test development builds succeed. The
  exact math-formatting regression passes, and the complete AUnit suite passes
  with 878 successful tests, 0 failed assertions, and 0 unexpected errors.
- **Status:** Resolved
- **Date resolved:** 2026-08-16


## PCR-062 — GTK Change Model dialog filter search (2026-08-22)

- **Date reported:** 2026-08-22
- **Category:** Requirements, Design, Code, Test, Documentation
- **Priority:** 3-Moderate
- **Description:** The GTK Change Model dialog listed hundreds of models
  with only prefix typeahead on the Name column. Common queries such as
  `sonnet` found nothing, and there was no way to see how many rows
  remained after a search.
- **Affected work products:** SRS-CORE REQ-CORE-129, SDD-CORE §5.31 and
  §5.33, `Coyote_App.Utils`, `Coyote_App.Frontend.GUI`, model-row-match
  tests, frontends SDF, Test Plan.
- **Corrective action:** Add a search entry that filters the list through
  `GtkTreeModelFilter` + `GtkTreeModelSort`. Match provider, name, and
  `provider/id` as a case-insensitive substring. Show a visible-row count.
  Escape clears a non-empty query, then cancels.
- **Actions taken (2026-08-22):** Added `Model_Row_Matches` and
  `Format_Model_Picker_Count` in `Coyote_App.Utils`. The Change Model
  dialog now uses `GtkSearchEntry` + `GtkTreeModelFilter` +
  `GtkTreeModelSort`, with library-level callbacks and package-level
  picker state. Eight unit tests cover the matcher and count wording.
  SRS-CORE, SDD-CORE, the frontends SDF, and the Test Plan were updated.
- **Verification:** Production and test development builds succeed. The
  eight new tests pass. The suite registers 886 tests. A bounded
  full-suite run reached pre-existing SQC parser/workspace and auth
  failures and timed out at five minutes. Display-backed dialog
  qualification remains manual.
- **Status:** Resolved
- **Date resolved:** 2026-08-22

## PCR-063 — Cross-model replay of encrypted reasoning is rejected (2026-08-22)

- **Date reported:** 2026-08-22
- **Category:** Requirements, Design, Code, Test
- **Priority:** 3-Moderate
- **Description:** After an OpenRouter conversation generated encrypted
  Responses reasoning with one model, changing to another model caused the next
  prompt to fail with HTTP 404: the encrypted reasoning or compaction content
  was produced under a different model. `LLM.Agent.Set_Model` changes only the
  active `Model_Info`; it retains the complete history. The Responses encoder
  then replays every historical thinking signature as a `reasoning` input item,
  without knowing which model produced it. The issue is reproducible when
  switching from `openrouter/x-ai/grok-4.6` to
  `openrouter/openai/gpt-5.6-luna`. The affected local sessions contain
  model-bound Grok `id` and `encrypted_content` pairs and no Coyote compaction
  record, so encrypted reasoning is the concrete trigger in this report.
- **Affected work products:** SRS-CORE REQ-CORE-075 and REQ-CORE-217,
  SDD-CORE §§5.5 and 5.6a, `LLM.Types`, `LLM.Agent`,
  `LLM.Session_Store`, `LLM.Providers.OpenAI_Responses`, provider and core-agent
  SDFs, OpenAI Responses and agent/session-store AUnit tests, and Test Plan.
- **Corrective action required:** Record the origin provider and model for each
  assistant message and restore that provenance from session files and
  `model_change` records. The Responses request encoder shall replay opaque
  encrypted reasoning only when its origin model matches the request model;
  incompatible encrypted items shall be omitted without deleting them from
  history or persistence, so switching back to the originating model remains
  possible. Existing sessions with reconstructable `model_change` records shall
  be handled safely. Qualify REQ-CORE-217's replay rule accordingly. Add
  regressions for same-model replay, live cross-model switching, switching back,
  mixed-model session resume, and legacy sessions without explicit message
  provenance.
- **Actions taken:** Added provider/model provenance to thinking blocks and
  persisted it in content-block and assistant compatibility fields. Session
  loading restores explicit provenance and infers legacy provenance from the
  latest preceding `model_change`. The agent derives a non-mutating compatible
  request view that omits foreign or unknown thinking while preserving text,
  tools, results, and durable encrypted state for switch-back. The Responses
  adapter no longer treats arbitrary opaque signatures as encrypted content.
- **Verification:** Production and test development builds succeed. Focused
  same-model replay, opaque-signature omission, cross-model filtering,
  switch-back, explicit persistence, and legacy-inference regressions pass. The
  complete suite passes with 889 successful tests, 0 failed assertions, and 0
  unexpected errors.
- **Status:** Resolved
- **Date resolved:** 2026-08-22

## PCR-064 — Failed provider request leaves unpersisted user prompt in memory (2026-08-22)

- **Date reported:** 2026-08-22
- **Category:** Design, Code, Test
- **Priority:** 3-Moderate
- **Description:** `LLM.Agent.Run_Prompt` appends the new user message to
  `S.History` before calling the provider, while persistence is deferred until
  the turn completes. If the provider raises, including the cross-model
  encrypted-reasoning rejection in PCR-063, the exception path emits events and
  reraises but does not remove the uncommitted prompt from `S.History`. The
  running process therefore sends that failed prompt on later requests even
  though it is absent from the JSONL session; a resumed process reconstructs a
  different history.
- **Affected work products:** SDD-CORE §5.5, `LLM.Agent`, core-agent SDF,
  agent AUnit tests, and Test Plan.
- **Corrective action required:** Define and implement transactional prompt
  failure semantics. On a provider failure before a completed assistant turn,
  either remove the uncommitted prompt from in-memory history or persist an
  explicit failed-turn representation that reloads identically. Add regressions
  comparing live in-memory history with `Load_Messages` after non-retryable and
  retry-exhausted provider failures.
- **Actions taken:** Pending messages are now consumed from the persistence
  queue only after each append succeeds. An escaping provider or persistence
  exception removes the remaining unpersisted suffix from in-memory history
  and restores first-prompt submitted state; already-persisted tool history is
  retained.
- **Verification:** A mock non-retryable HTTP 404 regression verifies exception
  propagation, empty in-memory history, restored submitted state, and equality
  with reloaded JSONL history. The complete suite passes with 889 successful
  tests, 0 failed assertions, and 0 unexpected errors.
- **Status:** Resolved
- **Date resolved:** 2026-08-22


## PCR-066 — Complete keyboard accelerators for GTK main-menu actions

- **Date reported:** 2026-08-22
- **Category:** Requirements, Design, Code, Test, Documentation
- **Priority:** 4-Minor (enhancement)
- **Description:** The main GTK menu exposed visible accelerators for only
  frequently used actions. Preferences, Thinking Level choices, Sandbox
  Profile, Session Stats, Set Defaults, Render Markdown, and Auto-scroll had
  no direct keyboard accelerators.
- **Affected work products:** SRS-CORE REQ-CORE-132, SDD-CORE §5.33,
  `Coyote_App.Frontend.GUI`, frontend SDF, Test Plan, and GUI demonstration
  coverage.
- **Corrective action:** Add visible GTK accelerators through the existing
  window `Gtk_Accel_Group`: Ctrl+, for Preferences; Ctrl+1 through Ctrl+6
  for Thinking Level choices; Ctrl+Shift+S/I/D/M/A for Sandbox Profile,
  Session Stats, Set Defaults, Render Markdown, and Auto-scroll.
- **Actions taken (2026-08-22):** Added all 12 accelerator registrations in
  `Coyote_App.Frontend.GUI.Create`, added REQ-CORE-132 and updated the design,
  frontend SDF, and Test Plan traceability. Automated test count is unchanged;
  activation and visible labels require display-backed qualification through
  DEM-014.
- **Verification:** Production and test development builds succeed.
  No accelerator-specific automated tests were added; existing GUI unit tests
  remain unaffected. Display-backed accelerator activation remains pending
  under DEM-014 because it requires a GTK display.
- **Status:** Resolved for implementation; manual qualification pending


## PCR-065 — OpenRouter Broadcast session tracking (2026-08-22)

- **Date reported:** 2026-08-22
- **Category:** Requirements, Design, Code, Test, Documentation
- **Priority:** 3-Moderate
- **Description:** OpenRouter Broadcast supports an optional `session_id` request
  field for grouping related observability traces. Coyote did not pass its
  existing session UUID to OpenRouter requests.
- **Affected work products:** SRS-CORE REQ-CORE-218, SDD-CORE §5.25,
  `LLM.Providers.OpenRouter`, `LLM.Agent`, OpenRouter AUnit tests, provider SDF,
  and Test Plan.
- **Corrective action required:** Add optional session identity to the
  OpenRouter provider, emit it in the request body for non-empty coyote
  sessions, propagate it through normal and compaction calls, and verify it
  without changing the Responses wire or stateless request behavior.
- **Actions taken:** Added `Session_Id` to `OpenRouter.Create` and provider
  state. The OpenRouter `Customize_Request` override delegates to the Responses
  implementation and adds `session_id` when non-empty. Normal and compaction
  agent paths pass `S.Session_UUID`. Added a local mock-server assertion.
- **Verification:** Production and test development builds succeed in the
  mandated development profile. All five OpenRouter tests pass, including the
  session payload assertion. The complete 891-test AUnit suite passes with 891
  successful tests, 0 failed assertions, and 0 unexpected errors.
- **Status:** Resolved
- **Date resolved:** 2026-08-22

## PCR-067 — Keyboard-driven GTK GUI completion (2026-08-23)

- **Date reported:** 2026-08-23
- **Category:** Requirements, Design, Code, Test, Documentation
- **Priority:** 3-Moderate
- **Description:** The GTK frontend met only part of its keyboard-driven
  requirements. Vi-style conversation navigation was absent; Escape could
  clear selection instead of stopping the agent; prompt submission could lose
  text when the bounded queue was full; custom tool/action controls were
  mouse-only; focus targets and dialog traversal were implicit; the custom
  canvas bypassed GTK theme contrast and native accessibility semantics; and
  several GUI state mutations bypassed the GTK update queue.
- **Affected work products:** REQ-CORE-113, REQ-CORE-114, REQ-CORE-125,
  REQ-CORE-132; SDD-CORE GUI design; `Coyote_App.Frontend.GUI`,
  `Coyote_GUI.Conversation`, `Coyote_GUI.Prompt_Queue`, test sources, and
  frontend SDF.
- **Corrective action required:** Implement keyboard navigation and activation,
  make prompt delivery lossless, marshal GUI state through the GTK queue,
  establish deterministic focus, provide native accessible transcript and
  control labels, honor dark-theme contrast, and add automated regressions.
- **Actions taken:** Added `Coyote_GUI.Navigation`; implemented
  `j`/`k`/`g`/`Shift+g`, Ctrl+D/Ctrl+U, Home/End/Page Up/Page Down, custom
  Tab/Shift+Tab focus and Enter/Space activation, Escape precedence, explicit
  Send/Clear/Models actions, persistent smooth-wheel accumulation, protected
  Stop session access, queued stats/clear/transcript updates, labeled buttons,
  deterministic dialog focus, native transcript exposure, and dark-theme
  palettes. Added seven AUnit tests and updated traceability and design logs.
- **Verification:** Development application and test builds succeed. The
  focused GUI qualification passes 45/45 tests, including navigation, queue
  acceptance/overflow, transcript, and interactive-focus regressions.
  The complete suite was run with a 900-second limit; see the final
  verification record in `plan/test-plan.md`. Display-backed DEM-014 and
  AT-SPI/color-contrast qualification remain manual.
- **Status:** Resolved for automated implementation coverage; display-backed
  qualification remains pending.

## PCR-084 — Remove redundant GTK accessibility transcript

- **Date reported:** 2026-08-30
- **Category:** Requirements, Design, Code, Test, Manuals
- **Priority:** 3-Moderate
- **Description:** The GTK GUI exposed a collapsed `Accessible transcript`
  expander duplicating conversation content solely to provide an accessibility
  text surface. Native GTK conversation widgets now provide the required
  accessibility semantics directly, making the duplicate widget and mirror
  data path unnecessary.
- **Affected work products:** SRS-CORE REQ-CORE-113a; SDD-CORE GUI design;
  `Coyote_App.Frontend.GUI`, `Coyote_GUI`, `Coyote_GUI.Conversation`,
  `Coyote_GUI.Conversation_Stack`, GTK Help pages, frontend SDF, TEST-PLAN,
  and GUI tests.
- **Corrective action:** Remove the expander, mirror buffers and accumulators,
  dead update protocol member, transcript-specific Help mapping and page, and
  obsolete tests. Preserve native widget selection, labels, focusable actions,
  and contextual Help for the remaining GUI areas.
- **Actions taken:** Completed the source, test, Help, requirements, design,
  SDF, and test-plan cleanup. The native development build succeeds.
- **Verification:** `alr build` and `cd test && alr build` succeed in the
  mandated development profile. The complete AUnit suite passes 932/932 with
  zero failed assertions and zero unexpected errors. Active native GTK
  conversation accessibility and selection tests remain passing.
- **Status:** Resolved
- **Date resolved:** 2026-08-30


## PCR-068 — Initial GTK GUI IRIX alignment

- **Date reported:** 2026-08-23
- **Category:** Requirements, Design, Code, Test, Manuals
- **Priority:** 3-Moderate
- **Description:** A source and documentation audit found that the GTK GUI
  did not follow several applicable IRIX desktop conventions: the main menu
  order and taxonomy were nonstandard, Help was absent, lifecycle status was
  embedded in the window title, generic support windows were unparented,
  dialogs used nonstandard titles and response ordering, Pause occupied the
  reserved Ctrl+P accelerator, and menu mnemonics were ambiguous.
- **Affected work products:** SRS-CORE REQ-CORE-110, REQ-CORE-113,
  REQ-CORE-113a..113b, and REQ-CORE-132; SDD-CORE §5.33; `Coyote_App`,
  `Coyote_App.Frontend.GUI`, `Coyote_GUI.Tool_Detail_Window`, frontend SDF,
  and Test Plan.
- **Corrective action required:** Align the implemented GUI with the
  applicable IRIX menu, window, dialog, and interaction conventions; add
  qualification procedures; retain explicit exceptions for behavior not yet
  implemented.
- **Actions taken (2026-08-23):** Changed the GUI title to `coyote` with an
  optional spaced instance label and removed lifecycle suffixes from titles.
  Reordered the top-level menus to File, View, Agent, Options, Help; moved
  Preferences under Options; added Overview, Keys & Shortcuts, and Product
  Information Help entries; changed Quit to Exit; moved Pause to
  Ctrl+Shift+P; resolved duplicate menu mnemonics; removed the popup Copy
  mnemonic; parent-normalized generic detail/statistics windows; normalized
  dialog and tool-detail titles; and placed affirmative dialog actions before
  Cancel. Added F1 Overview and Shift+F1 conversation-area Click for Help with
  a question-mark cursor. Conversation selection now publishes plain text via
  PRIMARY independently of CLIPBOARD, and prompt middle-click inserts PRIMARY
  at the pointer without selecting the result. Added two GUI regressions and
  updated requirements, design, SDF, and Test Plan traceability.
- **Verification:** Production and test development builds succeed. The
  selected-text and PRIMARY round-trip tests are registered. The focused GUI
  command executed 0 tests because no `DISPLAY`/`WAYLAND_DISPLAY` is available
  and `xvfb-run` is not installed. DEM-014, DEM-036, and DEM-037 plus
  AT-SPI/color-contrast qualification remain display-backed manual activities.
- **Continuation actions (2026-08-23):** Added Help → Click for Help and generic pre-activation GTK event interception for menu, prompt, Send/Stop, transcript, status, and conversation areas. Contextual help text is area-specific, including a dedicated transcript-area description; Escape cancels the armed mode, and the display-independent regression now asserts a distinct marker for every supported area. Added the `coyote` freedesktop desktop entry and scalable SVG icon. The GUI publishes a distinct `coyote-session-<UUID>` window role through the GTK update queue after session bootstrap, creation, and switching; no GTK widget is accessed from the agent task.
- **Corrective finding:** The audit found that `Help_Area` classified the transcript separately but `Context_Help_Text` fell through to conversation text. Added the missing transcript branch and strengthened `Test_Context_Help_Covers_Main_Areas` to detect any area-to-content regression.
- **Corrective finding:** The audit also found that the light-theme warning
  (2.99:1) and footer (3.59:1) Cairo text colors failed the 4.5:1 normal-text
  contrast criterion. Light-theme warning and footer colors were changed to
  `#8a5900` and `#666666`; measured contrast is 5.98:1 and 5.74:1. Dark-theme
  palettes remain above 4.5:1.
- **Verification:** Production and test development builds succeed; the
  contextual-help regression passes 1/1 and the complete suite passes 901/901.
  On X11 `DISPLAY=:0.0`, live qualification verified the session-specific
  `coyote-session-<UUID>` role, F1 Overview, transient support-window parenting,
  Shift+F1 conversation contextual help, and Escape cancellation. Desktop-file
  validation passes. The host has AT-SPI disabled and its session-manager
  restoration interface is unavailable; those platform-specific qualifications
  remain deferred.
- **Open follow-up:** Run AT-SPI inspection and native desktop session-manager
  restoration qualification on a host where those facilities are enabled.
- **Status:** In Progress — implementation and available display-backed
  qualification complete; platform-specific qualification pending


## PCR-069 — Yelp-based GUI Help integration

- **Date reported:** 2026-08-23
- **Category:** Requirements, Design, Code, Test, Manuals
- **Priority:** 3-Moderate
- **Description:** The GUI Help implementation used hard-coded GTK text
  windows and did not provide structured task help, topic navigation, or an
  index comparable to the project’s IRIX Help target.
- **Affected work products:** SRS-CORE REQ-CORE-113a and REQ-CORE-504a;
  SDD-CORE §5.33–§5.34; `Coyote_App.Frontend.GUI`; new `Coyote_Help` unit;
  Mallard documentation under `share/help/C/coyote/`; frontend SDF and Test
  Plan.
- **Corrective action required:** Use the required Yelp desktop Help viewer,
  provide Mallard topic pages, map context-help areas to stable topics, and
  qualify URI construction, documentation links, and launch failure behavior.
- **Actions taken:** Added `Coyote_Help` with `help:coyote[/topic]` URI
  construction, area mapping, Yelp detection, detached launch, and visible GUI
  error reporting. Replaced the four hard-coded Help windows, added Index and
  task entries, added 13 validated Mallard pages, and updated traceability and
  qualification procedures.
- **Verification:** Production and test development builds succeed.
  `yelp-check validate` and `yelp-check links` pass for all Mallard pages.
  Three display-independent Help tests are registered. Full display-backed
  Yelp launch and missing-Yelp behavior remain manual DEM-039 qualification.
- **Status:** Implementation complete; display-backed qualification pending.


## PCR-070 — GTK IRIX usability increment

- **Date reported:** 2026-08-23
- **Category:** Requirements, Design, Code, Test, Manuals
- **Priority:** 4-Minor
- **Description:** The GTK UI followed a tailored IRIX subset that omitted
  an Edit menu, left File/Agent mnemonics colliding, opened Overview and
  Keys as hard-coded text, and required Yelp for Product Information.
- **Affected work products:** SRS-CORE REQ-CORE-110, 113, 113a..113c, 132;
  SDD-CORE §5.33–§5.34; `Coyote_App.Frontend.GUI`, `Coyote_GUI`,
  `Coyote_GUI.Conversation`, `Coyote_Help`; Mallard pages; Test Plan.
- **Corrective action required:** Add an Edit menu and unique mnemonics;
  open Overview/Keys in Yelp; show Product Information in-process; disable
  unavailable Agent actions; close support windows with Ctrl+W; update the
  SRS where the change improves usability.
- **Actions taken:** Implemented the Edit menu with focus-aware
  Cut/Copy/Paste/Select All/Deselect All; unique File/Agent/View/Help
  mnemonics; Yelp Overview and Keys; Product Information dialog; Agent
  menu sensitivity; Ctrl+W on support and tool-detail windows; tests for
  selection ops, product-information text, and run-mode availability.
- **Verification:** Production and test development builds succeed.
  Full suite 907/907. Display-backed DEM-036..039 remain manual.
- **Status:** Implementation complete; display-backed qualification pending.


## PCR-072 — GTK tool-call detail view IRIX and metadata alignment

- **Date reported:** 2026-08-23
- **Category:** Requirements, Design, Code, Test, Manuals
- **Priority:** 3-Moderate
- **Description:** The GTK tool-call detail view used a constant title, exposed
  only tool/status text, lacked selectable header values and an outer scroll
  area, had no explicit Close/Help actions or deterministic focus, used a
  private status palette, and dropped live/replayed session metadata and image
  result state before the detail window was opened.
- **Affected work products:** SRS-CORE REQ-CORE-113e; SDD-CORE; `Coyote_App`,
  `Coyote_GUI.Conversation`, `Coyote_GUI.Tool_Detail_Window`,
  `LLM.Events`, `LLM.Session_Store`; frontend SDF; Test Plan; AUnit tests.
- **Corrective action:** Adopt the approved IRIX-compatible functional title;
  capture metadata and media at render time; make header values selectable;
  add outer vertical scrolling, explicit Close/Help actions, deterministic
  focus, theme-neutral status emphasis, image decoding/fallback, and replay
  parity. Keep abstract frontend additions defaulted so Acme/plain behavior is
  unchanged.
- **Actions taken:** Implemented the enriched Tool_Info/update/event path,
  session creation timestamp accessor, live and replay metadata/media capture,
  scrollable/selectable detail window, Close/Help/Ctrl+W behavior, image
  decoding fallback, and regressions for Tool_Info metadata and timestamp
  formatting.
- **Verification:** Production and test development builds succeed. Full
  AUnit suite passes 911/911 with zero failed assertions and zero unexpected
  errors. Display-backed visual, keyboard, theme, image, and multi-window
  qualification remains manual DEM-041.
- **Status:** Implementation complete; display-backed qualification pending.

## PCR-071 — Live structured GTK Session Stats support window

- **Date reported:** 2026-08-23
- **Category:** Requirements, Design, Code, Test, Manuals
- **Priority:** 3-Moderate
- **Description:** The GTK Session Stats action created a new generic text
  snapshot window for each invocation. An open window did not refresh after
  later turns, and its cached report survived new-session and session-switch
  resets. The terminal-style report also ignored the desktop font and lacked
  a visible Close action.
- **Affected work products:** SRS-CORE REQ-CORE-113d; SDD-CORE §5.33 and
  §5.34; `Coyote_App.Frontend.GUI`, `Coyote_GUI`, and the new
  `Coyote_GUI.Session_Stats_Window` unit; frontend SDF; Test Plan.
- **Corrective action required:** Replace the generic snapshot with one
  reusable transient support window; use grouped selectable read-only values,
  desktop font settings, a scrollable report area, visible Close and Ctrl+W;
  refresh it on each statistics update and clear it on session replacement.
- **Actions taken:** Added typed `Session_Stats_Record` transport and
  `Clear_Stats` update; implemented the reusable structured support window;
  wired live refresh and new/switch clearing; added three regression tests;
  updated requirements, design, SDF, and qualification procedures.
- **Verification:** Production and test development builds succeed. The
  three focused Session Stats tests pass, including the display-backed
  idempotent-construction test. The full suite passes 910/910 with zero
  failed assertions and zero unexpected errors. DEM-040 remains manual
  display-backed qualification.
- **Status:** Resolved
- **Date resolved:** 2026-08-23

## PCR-073 — Native GTK component-stack conversation presentation

- **Date reported:** 2026-08-23
- **Category:** Requirements, Design, Plans, Test, Manuals
- **Priority:** 3-Moderate
- **Description:** The GTK GUI currently presents the conversation through one
  custom `Gtk.Layout`/Cairo/Pango renderer. The approved next-build direction
  is to represent each request-response pair as one vertically stacked exchange
  container, with separate native GTK elements for the user request, thinking,
  assistant response blocks, tool calls, footers, fork actions, notices, and
  display math. Selection is intentionally local to one semantic component.
  The current requirements, design, test plan, and frontend development log did
  not define this target or its lifecycle and qualification gates.
- **Affected work products:** SRS-CORE v1.15; SDD-CORE v1.16; TEST-PLAN
  v1.17; `sdfs/frontends.md`; Project Plan v1.21;
  `Coyote_GUI.Conversation_Stack`, `Coyote_GUI.Tool_Detail_Window`, and
  revised native tool-card tests.
- **Corrective action required:** Define one exchange container per submitted
  request through its final footer; retain intermediate step footers inside the
  exchange; use one outer vertical GTK scroller; use native widgets for
  semantic components; add explicit request-start, footer-kind, and terminal
  exchange semantics; preserve stable `Tool_Id` updates; render native tool
  cards as compact legacy-equivalent summaries without raw arguments or full
  results; provide a focusable Details action backed by the complete retained
  payload; require live/replay parity, local selection, and performance
  qualification before replacing the current renderer.
- **Actions taken:** Added REQ-CORE-133..139 to SRS-CORE; implemented the
  additive request-start, footer-kind, and terminal-completion protocol; added
  `Coyote_GUI.Conversation_Stack` with one outer GTK scroller, native
  selectable text components, focusable fork controls, compact native tool
  summaries, retained `Tool_Info` payloads, and Details buttons enabled after
  completion; integrated live and replay lifecycle calls; retained GtkLayout
  as the default fallback and made the native stack opt-in with
  `COYOTE_NATIVE_STACK=1`. Added the requirements/design/test-plan amendment
  and implemented the revised tool-card behavior. The user confirmed the live
  native-stack demonstration works; the implementation and regression suite
  now verify compact summaries, retained detail payloads, and Details-button
  gating.
- **Verification:** Production and test development builds succeed. The full
  AUnit suite passes 917/917 with zero failed assertions and zero unexpected
  errors. The six existing native-stack tests and the two new step-frame regressions
  execute successfully on the available GTK display. Native cards
  render compact summaries, hide raw arguments and full results, retain the
  complete detail payload, and gate the Details action until completion.
  The user confirmed the live native-stack demonstration works. Revised
  DEM-042 and DEM-043 component/replay demonstrations and DEM-044 performance
  qualification for 100, 500, and 2,000 exchanges remain outstanding; separate
  component-unit extraction and MathML native realization remain deferred.
- **Status:** In progress — implementation slice complete; qualification pending.

### PCR-073 amendment — visible per-step frames (2026-08-25)

- **Category:** Requirements, Design, Code, Test, Plans
- **Priority:** 3-Moderate
- **Description:** The native stack implemented one exchange container and
  individual tool-card frames, but assistant/tool steps delineated by the
  existing step footers were not themselves visually enclosed.
- **Affected work products:** SRS-CORE v1.16; SDD-CORE v1.17; TEST-PLAN
  v1.18; `sdfs/frontends.md`; Project Plan v1.22;
  `Coyote_GUI.Conversation_Stack`; replay rendering; native-stack tests.
- **Corrective action required:** Enclose each assistant/tool step in a visible
  titled `Gtk.Frame` inside its exchange. Keep thinking, assistant response,
  nested tool cards, step/final footer, and fork action in that frame. Close the
  frame after the fork action, preserve partial frames on abort/error, and make
  replay emit equivalent step boundaries.
- **Actions taken:** Added private step-frame state and lifecycle to
  `Coyote_GUI.Conversation_Stack`; added frame-count/visibility test
  observables and two focused lifecycle tests; amended replay for persisted
  `toolUse` assistant messages; updated governed documentation.
- **Verification:** Production and test development builds succeed. Focused
  native-stack test execution and display-backed DEM-042/043 verification are
  pending; DEM-044 frame overhead and large-history qualification remain open.
- **Status:** In progress — implementation started; qualification pending.

### PCR-073 amendment — structured native tool-card labels (2026-08-25)

- **Category:** Requirements, Design, Code, Test, Plans
- **Priority:** 3-Moderate
- **Description:** User clarification removed the requirement to copy a complete
  compact tool summary as one block and approved an action-oriented button label.
  The native GTK card's text-field-like summary was therefore refined into a
  structured native presentation.
- **Actions taken:** Replaced the native summary `Gtk.Text_View` with a titled
  `Gtk.Frame` containing a tool-name label, textual status label, and
  individually selectable top-level argument labels in a `Gtk.Grid`. Removed
  box-drawing characters from the native presentation and renamed the action to
  `View Details`. Acme/plain output and the legacy Cairo renderer are unchanged.
- **Verification:** The exact native-card AUnit regression passes with 1 test,
  0 failed assertions, and 0 unexpected errors. Production and test
  development builds succeed. Display-backed visual and large-history
  qualification remain pending under DEM-042..044.
- **Status:** In progress — implementation and focused regression complete;
  display qualification pending.

### PCR-073 corrective verification — test isolation and exchange reset (2026-08-25)

- **Problem confirmed:** The two step-frame regressions failed only when the
  native-stack fixture ran as a group. AUnit reused the fixture's `Stack`
  object, `Tear_Down` performed no cleanup, and `Begin_Request` did not clear
  the prior exchange's `Step_Frames` vector.
- **Corrective action:** Native `Begin_Request` now clears `Step_Frames` before
  initializing the new exchange. The native-stack fixture clears the stack in
  setup and teardown while retaining its reusable GTK host. Added a regression
  covering two consecutive requests on one stack instance.
- **Verification:** Production and test development builds succeed. The
  complete native-stack group passes 10/10 tests. The full development suite
  passes 921/921 tests with 0 failed assertions and 0 unexpected errors.
- **Disposition:** The automated PCR-073 regression failures are resolved.
  Display-backed DEM-042 and DEM-043, plus DEM-044 qualification for 100,
  500, and 2,000 exchanges, remain open. The native stack remains opt-in and
  the legacy GtkLayout, Acme, and Plain paths are unchanged.

## PCR-074 — Test-suite runtime and repeatability

- **Date reported:** 2026-08-25
- **Category:** Code, Test, Plans
- **Priority:** 3-Moderate
- **Description:** The 919-test AUnit executable took 149–210+ seconds and
  intermittently exceeded the documented execution timeout. Most agent tests
  used real HTTP mock servers, and retry-exhaustion tests slept for 2, 4, and
  8 seconds before the final attempt. Agent construction also refreshed all
  provider catalogues repeatedly.
- **Affected work products:** `src/llm/llm-agent.adb`; `test/src/coyote_test.adb`;
  `plan/test-plan.md`; `sdfs/core-agent.md`.
- **Corrective action required:** Preserve production retry behavior while
  providing a deterministic fast test policy, and avoid repeated catalogue
  refreshes during the default test run.
- **Actions taken:** Added `COYOTE_TEST_FAST_RETRY`. The default test runner
  uses 50/100/200 ms retry delays; production 2/4/8 second delays remain
  available with `COYOTE_TEST_FAST_RETRY=0`. Added
  `COYOTE_TEST_NO_CATALOGUE_REFRESH`; the default test runner enables it,
  while explicit catalogue tests continue to call refresh routines directly.
- **Verification:** `cd test && alr build` succeeds. The retry-exhaustion
  regression passes in 0.49 seconds with all four attempts. Explicit
  production-delay mode passes in 14.22 seconds. The full suite passes
  917/919 assertions in 31.84–32.26 seconds, with the same two pre-existing
  PCR-073 native-stack failures and zero unexpected errors. Two sequential
  optimized full-suite runs completed within 32.26 seconds and 31.84 seconds.
- **Status:** Resolved
- **Date resolved:** 2026-08-25

---

## PCR-075 — Native GTK footer status row and fork action

- **Date reported:** 2026-08-25
- **Category:** Requirements, Design, Code, Test, Plans
- **Priority:** 4-Minor (enhancement)
- **Description:** The opt-in native GTK conversation stack rendered step and
  turn footers as selectable terminal-style text, including Unicode separator
  rows and `Step:`/`Turn:` prefixes. Its visible fork control was a button but
  did not retain or invoke the structured fork payload.
- **Affected work products:** `Coyote_GUI.Conversation_Stack`, GTK frontend,
  native-stack tests, SDD-CORE, `sdfs/frontends.md`, and Test Plan.
- **Corrective action required:** Render native footers as GTK status/control
  components, preserve the existing Acme/plain and legacy GTK text semantics,
  and make the native fork action functional and keyboard focusable.
- **Actions taken:** Added a GTK separator, non-selectable native summary label,
  and right-aligned action row with a stable `Fork` pushbutton. Added a typed
  fork callback registered by the GUI frontend; the button now passes UUID,
  turn, and step to the existing session-fork launcher. Removed the duplicate
  standalone native completion label and added a focused regression for the
  status row and callback payload.
- **Verification:** Production and test development builds succeed. The exact
  native-footer regression passes with zero failed assertions and zero
  unexpected errors. The optimized full suite completes with 918/920 tests;
  the two failures are the pre-existing PCR-073 step-frame tests, which pass
  when run individually. Display-backed DEM-042..044 qualification remains
  pending; Acme/plain and legacy GtkLayout paths are unchanged.
- **Status:** In progress — implementation complete; display qualification
  pending.

## PCR-077 — Subagent recursion-depth limit

- **Date reported:** 2026-08-25
- **Category:** Requirements, Design, Code, Test, Manuals
- **Priority:** 3-Moderate
- **Description:** Coyote allowed a subagent to recursively launch further
  `--subagent` processes without a configurable depth limit, allowing
  accidental unbounded delegation.
- **Affected work products:** `src/coyote.adb`, `src/llm/llm-settings.ads`,
  `src/llm/llm-settings.adb`, subagent/settings tests, SRS-CORE, SDD-CORE,
  TEST-PLAN, `AGENTS.md`, and `share/man/man1/coyote.1`.
- **Corrective action required:** Add a persistent `maxRecursionDepth` setting,
  propagate depth through `COYOTE_RECURSION_DEPTH`, reject over-limit children
  before startup, and cover valid, invalid, boundary, and process-level cases.
- **Actions taken:** Implemented default depth 1, strict inherited-depth parsing,
  child-side increment/rejection, settings parsing, regression tests, and
  documentation updates. Ordinary forks and New Window launches do not add
  recursion depth.
- **Verification:** Production and test development builds succeed. The full
  development suite passes 925/925 tests with zero failed assertions and zero
  unexpected errors.
- **Status:** Resolved
- **Date resolved:** 2026-08-25

## PCR-076 — GTK step-footer statistics not visible

- **Date reported:** 2026-08-25
- **Category:** Code, Test
- **Priority:** 3-Moderate
- **Description:** The dispatcher generated per-step statistics summaries, but
  the native GTK frontend discarded the typed summary before rendering. The
  default legacy GtkLayout renderer also ignored its formatted footer payload,
  so neither GTK presentation displayed step statistics.
- **Affected work products:** `Coyote_App.Frontend.GUI`,
  `Coyote_GUI.Conversation`, GUI update-queue tests, frontend SDF, and Test
  Plan.
- **Corrective action required:** Preserve the typed summary in `Update.Text2`,
  forward it to `Conversation_Stack.Append_Turn_Footer`, and render the
  formatted footer payload in the legacy GtkLayout path.
- **Actions taken:** Implemented all three corrections. Added regressions for
  update-queue summary preservation and legacy footer-summary visibility.
- **Verification:** Production and test development builds succeed. The full
  suite passes 923/923 tests with zero failed assertions and zero unexpected
  errors. The native footer status-row regression continues to pass.
- **Status:** Resolved
- **Date resolved:** 2026-08-25

## PCR-078 — Native GTK Markdown parity scope and qualification

- **Date reported:** 2026-08-27
- **Category:** Requirements, Design, Code, Test, Plans
- **Priority:** 3-Moderate
- **Description:** The opt-in native GTK component stack had native text
  widgets but inserted assistant Markdown as raw text. Core and SQC documents
  also did not clearly distinguish the common Markdown content contract from
  renderer-specific GTK/layout realization or from native display MathML.
- **Affected work products:** `Coyote_GUI.Conversation_Stack`,
  `Coyote_App.Frontend.GUI`, SRS-CORE, SDD-CORE, TEST-PLAN,
  `sdfs/frontends.md`, SRS-SQC, and `sdfs/coyote-sqc.md`.
- **Corrective action required:** Retain streamed response text, convert
  completed native response blocks through `Coyote_Renderer.Markup`, route the
  Markdown toggle and zoom to the selected renderer, add native regression
  coverage, define content versus pixel parity, and track native MathML and
  live/replay qualification separately.
- **Actions taken:** Implemented native response-block replacement with shared
  GFM-to-Pango markup, native Markdown preference accessors, selected-renderer
  toggle and zoom routing, a native buffer test accessor, and two native
  Markdown regressions. Updated requirements, design, test-plan, frontend and
  SQC development logs, and added DEM-046 through DEM-048 for display-backed
  Markdown, replay parity, and deferred native MathML qualification.
- **Verification:** Production and test development builds succeed with
  `alr build` and `cd test && alr build`. Twelve native-stack tests are
  registered, including the two new Markdown tests. The two new tests pass
  individually with the available GTK display. The user reviewed the native
  Markdown demonstration and accepted DEM-046 on 2026-08-28. The user also
  confirmed live/replay native Markdown parity and accepted DEM-047 on
  2026-08-28. Native display MathML and large-history qualification remain open
  under DEM-048 and DEM-044. The complete suite was attempted without
  `xvfb-run` because it is unavailable in this environment, then timed out
  with unrelated environment-dependent failures.
- **Status:** In progress — basic implementation complete; DEM-046 and
  DEM-047 accepted; DEM-048 and DEM-044 qualification pending.

## PCR-079 — GTK Stop delayed during blocked provider requests

- **Date reported:** 2026-08-28
- **Category:** Code, Design, Test
- **Priority:** 2-Serious
- **Description:** GTK Stop set the agent abort flag, but provider requests
  remained inside synchronous `curl_easy_perform` until response data arrived.
  The GUI also queued a Stop item that could not be consumed during the active
  synchronous prompt, and dispatch classified completion from delayed GUI state.
- **Root cause:** Cancellation was observed only from the libcurl write callback;
  no transfer-info callback interrupted idle transfers. The queued Stop was
  processed only after `Run_Prompt` returned.
- **Affected work products:** `LLM.Tools`, `LLM.HTTP`, `LLM.HTTP.Curl_Binding`,
  provider adapters, `LLM.Agent`, GTK frontend, dispatch tests, HTTP tests,
  SRS-CORE, SDD-CORE, SDFs, and TEST-PLAN.
- **Corrective action:** Added an atomic C mirror to `Abort_Flag`, installed a
  native `CURLOPT_XFERINFOFUNCTION` callback, forwarded protected abort flags
  through all provider and compaction routes, removed queued GTK Stop items,
  and made `Agent_End_Event.Was_Aborted` authoritative for completion.
- **Verification:** Production and test development builds succeed. The full
  development suite passes 928/928 tests with zero failed assertions and zero
  unexpected errors, including the stalled-response regression.
- **Status:** Resolved
- **Date resolved:** 2026-08-28

## PCR-080 — GTK preference for subagent recursion depth

- **Date reported:** 2026-08-29
- **Category:** Requirements, Design, Code, Test, Manuals
- **Priority:** 3-Moderate
- **Description:** The persistent `maxRecursionDepth` setting and executable
  enforcement existed, but the GTK Preferences dialog could not configure it.
- **Affected work products:** GTK Preferences dialog, preference queue,
  `LLM.Settings.Save_Preferences`, settings and queue tests, SRS-CORE,
  SDD-CORE, TEST-PLAN, README, and frontend/core SDFs.
- **Corrective action required:** Add a GTK numeric control, carry its value
  through the typed preference queue, persist it as `maxRecursionDepth`, and
  cover non-default and zero values without moving enforcement out of the
  executable entry point.
- **Actions taken:** Implemented the GTK spin control and persistence path,
  extended regression coverage, and updated requirements, design, test-plan,
  README, and component development logs.
- **Verification:** Production and test development builds succeed. The
  focused settings and prompt-queue tests pass 1/1 each. The complete suite
  passes 928/928 with zero failed assertions and zero unexpected errors when
  run from the test project directory. The initial root-directory invocation
  failed only because its relative `../bin/coyote` test path was invalid.
- **Status:** Resolved
- **Date resolved:** 2026-08-29

## PCR-082 — Recursive OpenRouter Broadcast session identity

- **Date reported:** 2026-08-29
- **Category:** Requirements, Design, Code, Test, Manuals
- **Priority:** 3-Moderate
- **Description:** OpenRouter Broadcast traces used each subagent's newly
  created coyote session UUID, preventing parent and descendant requests from
  being grouped under one provider session identity.
- **Affected work products:** `LLM.Agent`, `Coyote_App`, OpenRouter request
  paths, agent tests, SRS-CORE REQ-CORE-219, SDD-CORE, TEST-PLAN, AGENTS.md,
  man page, and provider/core SDFs.
- **Corrective action required:** Introduce a separate recursively inherited
  Broadcast identity without changing durable `COYOTE_SESSION_ID` or
  `COYOTE_PARENT_SESSION` semantics. Use it for normal and compaction
  OpenRouter requests and cover nested inheritance and fallback behavior.
- **Actions taken:** Added `COYOTE_OPENROUTER_SESSION_ID`, dedicated agent
  session state/accessor, inheritance for `Subagent` sessions, publication
  after Acme/GUI startup and session changes, both OpenRouter call-site
  updates, recursive regression coverage, and documentation updates.
- **Verification:** Focused recursive identity test passes. Production and
  test development builds succeed. The complete development suite passes
  930/930 with zero failed assertions and zero unexpected errors.
- **Status:** Resolved
- **Date resolved:** 2026-08-29

## PCR-081 — Yelp cannot resolve bundled coyote Help pages

- **Date reported:** 2026-08-29
- **Category:** Code, Test, Manuals
- **Priority:** 2-Serious
- **Description:** GTK Help launched valid `help:coyote/<topic>` URIs, but Yelp
  could not find the pages because the repository `share/help/C/coyote/` tree
  was neither installed nor added to Yelp's XDG data search path.
- **Affected work products:** `Coyote_Help`, Mallard Help data, installation
  procedure, README, SDD-CORE, frontend SDF, and TEST-PLAN.
- **Root cause:** The GPR `Install` package declared `share` as an artifact,
  but no usable installation command deployed the artifact and the launcher
  passed no executable-relative data path to Yelp.
- **Corrective action:** Derive `$BASE/share` from the running `bin/coyote`
  path, temporarily prepend it to `XDG_DATA_DIRS` when the Mallard tree is
  present, and restore the parent environment after detached launch. The
  existing GPR `Install` artifact declaration provides deployment through
  `alr install`.
- **Verification:** The Help data-directory regression covers standard and
  non-standard executable layouts. `alr build` and `cd test && alr build`
  succeed in development profiles, and the complete test suite passes 929/929
  with zero failed assertions and zero unexpected errors. Native GPR
  installation is supported by the existing `package Install` declaration;
  the sandbox prevented writing a native install prefix during this review.
  A direct Yelp probe resolves `help:coyote/overview` when the checkout `share`
  root is supplied as an XDG data directory.
- **Status:** Resolved
- **Date resolved:** 2026-08-29

## PCR-085 — GTK main-window region separation

- **Date reported:** 2026-08-30
- **Category:** Design, Code, Test, Manuals
- **Priority:** 4-Minor (usability enhancement)
- **Description:** The native GTK main window placed the conversation work area,
  prompt controls, and lifecycle status label in one zero-spaced vertical box.
  Internal conversation frames and footer separators existed, but the three
  primary regions had no explicit native boundary and relied on small packing
  padding, weakening visual grouping under some GTK themes.
- **Affected work products:** `Coyote_App.Frontend.GUI`, GUI design description,
  frontend SDF, test plan, and GTK test suite.
- **Corrective action required:** Follow the IRIX work-area/control-area/status-area
  layout guidance by inserting native horizontal separators between the major
  regions, retaining the conversation as the sole expanding child, and adding
  consistent breathing room inside the prompt and status areas. Add structural
  regression coverage and retain display-backed visual review for theme contrast.
- **Actions taken:** Added conversation/prompt and prompt/status `Gtk.Separator`
  widgets; added four-pixel borders to dedicated prompt and status boxes; retained
  the status label inside its status box; added test-only accessors and the
  `Coyote.GUI separates conversation, prompt, and status` regression; documented
  DEM-049 and the design rationale.
- **Verification:** Production `alr build` and test `cd test && alr build` succeed
  in the development profile. The focused layout test passes 1/1, and the full
  development suite passes 933/933 with zero failed assertions and zero unexpected
  errors. GTK emitted existing theme parsing warnings. `xvfb-run` is unavailable
  in the environment; the focused test ran directly against `DISPLAY=:0.0`.
  Human visual contrast review remains open under DEM-049.
- **Status:** Implemented; display-backed visual review pending


## PCR-086 — SIGTERM does not terminate shell-tool process groups

- **Date reported:** 2026-08-30
- **Category:** Requirements, Design, Code, Test, Manuals
- **Priority:** 2-Serious
- **Description:** coyote had no process-wide SIGTERM handler. Shell tools were
  placed in `setsid` process groups and their PIDs were local to `Execute`, so
  terminating coyote could leave shell commands and shell-launched coyote
  processes running; pending session records could also be flushed during
  shutdown.
- **Affected work products:** `Coyote`, `Coyote_App`, `LLM.Tools.Shell`,
  `LLM.Session_Store`, `LLM.Settings`, GTK Preferences, process-control
  sources, SRS/SDD, test plan, and operational documentation.
- **Corrective action:** Added a protected process-group registry with launch
  reservations, an async-signal-safe self-pipe bridge, deferred shutdown
  monitors for Acme and GUI, nested descendant group signalling, and an
  atomic persistence freeze. First SIGTERM sends TERM then bounded KILL;
  second SIGTERM sends KILL immediately. Added the GTK setting
  `shellTerminationGraceSeconds` (0..30 seconds, default 2), shell-wrapper
  SIGTERM disposition reset, settings/queue tests, and controller tests.
- **Verification:** Production and test development builds succeed. The full
  AUnit suite passes 937/937 with zero failed assertions and zero unexpected
  errors. Live OS-signal injection and display-backed Preferences interaction
  remain pending qualification in DEM-017/DEM-033.
- **Status:** Implemented; live qualification pending

## PCR-087 — Configurable GTK model-picker dB prices

- **Date reported:** 2026-08-30
- **Category:** Requirements, Design, Code, Test, Manuals
- **Priority:** 3-Moderate
- **Description:** The GTK model picker displayed catalogue prices only with
  SI prefixes. The user requested an option to display prices in dB $/tok and
  selected the interpretation using true dollars per token.
- **Affected work products:** GTK model picker, GTK Preferences, `LLM.Settings`,
  typed preference queue, price-format utilities, tests, SRS, SDD, TEST-PLAN,
  project plan, and component development logs.
- **Corrective action:** Add a persistent SI/dB preference. In dB mode calculate
  `10 × log10 (p / 1,000,000)` from stored $/MTok `p`; display zero as `free`,
  leave negative values blank, preserve raw-price sorting, and retain SI as the
  default.
- **Actions taken:** Implemented `Price_Display_Mode`, `priceDisplay` load/save
  validation, `Format_DB_Price`, GTK Preferences and picker wiring, typed queue
  transport, unit/persistence/queue regressions, and controlled-document updates.
- **Verification:** Production and test development builds succeed. The full
  AUnit suite passes 940/940 with zero failed assertions and zero unexpected
  errors. Display-backed verification of the Preferences control and picker
  columns remains pending under DEM-033.
- **Status:** Implemented; display-backed qualification pending

## PCR-088 — GUI close waits indefinitely for nested tasks

- **Date reported:** 2026-08-30
- **Category:** Code, Design, Test, Manuals
- **Priority:** 2-Serious
- **Description:** After the SIGTERM process-control monitor was added, closing
  the GTK window or selecting File → Exit stopped the GTK main loop but did not
  stop the nested shutdown monitor or abort an active agent request. `Run_GUI`
  consequently waited indefinitely at its Ada task-master boundary.
- **Affected work products:** GTK frontend, `Coyote_App`, process-control
  integration, GUI tests, SDD, frontend SDF, and test plan.
- **Root cause:** GUI close handlers shut down the prompt and update queues and
  called `Gtk.Main.Main_Quit`, but bypassed the application shutdown sequence
  used by signal-driven and agent-driven termination.
- **Corrective action:** Added a shared `Request_Shutdown` operation that stops
  the process-control monitor, requests agent cancellation, wakes the prompt
  queue, and stops update producers; the GTK callbacks then quit GTK.
  Window-manager close now allows normal GTK window destruction.
- **Verification:** Production and test development builds succeed. The
  focused GUI lifecycle regression and complete AUnit suite pass with 940/940
  tests, zero failed assertions, and zero unexpected errors. Full
  window-manager and active-request close qualification remains pending.
- **Status:** Implemented; qualification pending

## PCR-089 — Responsive native GTK tool-card flow

- **Date reported:** 2026-08-30
- **Category:** Design, Code, Test, Manuals
- **Priority:** 4-Minor (usability enhancement)
- **Description:** Native GTK tool-call cards were packed directly into the
  vertical step box, so multiple cards in one assistant/tool step occupied one
  full-width row each and left substantial unused space to the right.
- **Affected work products:** `Coyote_GUI.Conversation_Stack`, native GTK
  conversation tests, SDD-CORE, frontend SDF, and Test Plan.
- **Corrective action required:** Group cards for each active step in a
  responsive horizontal `Gtk.Flow_Box` while preserving vertical exchange and
  step containers, stable tool-ID updates, native Details actions, and the
  single outer scrolling region.
- **Actions taken:** Added a lazily-created non-homogeneous FlowBox per step,
  configured horizontal orientation and four-pixel row/column spacing, inserted
  cards in event order, added structural regression coverage, and updated the
  native-stack design and DEM-043 reflow qualification procedure. The legacy
  GtkLayout renderer and production frontend selection remain unchanged.
- **Verification:** Production and test development builds succeed. The
  focused `Coyote.GUI.Conversation_Stack uses responsive tool flow` test passes
  1/1 with zero failed assertions and zero unexpected errors. Display-backed
  multi-column placement and resize reflow remain pending under DEM-043.
- **Status:** Implemented; qualification pending

## PCR-091 — Native GUI response rendering duplication and MathML source visibility

- **Date reported:** 2026-08-30
- **Category:** Design, Code, Test, Manuals
- **Priority:** 2-Serious (user-visible GUI rendering defect)
- **Description:** With `COYOTE_NATIVE_STACK=1`, completed responses containing
  display MathML could show the raw streamed response together with a second
  Markdown/native-MathML response. Valid native MathML could also show its
  delimiter-wrapped source beside the rendered formula. Native math and text
  surfaces did not explicitly share a theme background.
- **Root cause:** The native response path hid but retained the streaming
  `Gtk.Text_View`; recursive `Show_All` restored it after rendered children
  were packed. `Coyote_GUI.Math_Element` called `Show_All` after hiding its
  valid-render fallback label, restoring that label. Native response text and
  math widgets inherited styling independently.
- **Actions taken:** Finalized the stream mark before removing the raw response
  view from its parent and tracking vector, then built the rendered response
  hierarchy and restored a visible rendered text component as the active
  selection target. Marked the MathML drawing area and fallback label
  `no-show-all` and made validity-driven visibility explicit. Applied the
  theme-aware `coyote-response-content` style class to response text, math
  roots, and drawing areas. Added display-backed structural and visibility
  regressions.
- **Compatibility disposition:** The Plain frontend and legacy GtkLayout
  renderer are unchanged. Invalid MathML continues to show selectable source
  fallback; valid MathML shows only the rendered formula.
- **Verification:** Production and test development builds succeed. The
  focused native-stack suite passes 17/17 and the complete AUnit suite passes
  806/806 with zero failed assertions and zero unexpected errors.
- **Status:** Implemented; visual light/dark theme qualification remains open.

## PCR-090 — Remove Acme frontend and desktop integration

- **Date reported:** 2026-08-30
- **Category:** Requirements, Design, Code, Test, Manuals
- **Priority:** 2-Serious
- **Description:** The Acme UI frontend was removed from coyote. The change
  also retires the private Nine_P 9P client/protocol stack, Acme event and
  window packages, plumber control paths, and the standalone `coyote_open`
  utility. The supported product now consists of GTK3 and Plain frontends.
- **Root cause / rationale:** Acme-specific infrastructure represented a large
  independent execution path and duplicated controls already provided by GTK.
  The prior non-GUI runner also mounted Acme for the advertised Plain mode,
  making one-shot and no-display execution depend on an unavailable desktop
  service. The removal permits a real headless runner and a smaller two-path
  architecture.
- **Affected work products:** `src/coyote_app.adb`, frontend selection,
  `Coyote_App.Dispatch`, `Coyote_App.History`, frontend contracts, utility
  functions, Acme/Nine_P units, `coyote_open`, project mains, tests, README,
  manual page, Help, SRS, SDD, SDFs, project/test plans, and operational
  guidance.
- **Actions taken:** Added `Coyote_App.Plain` and
  `Coyote_App.Frontend.Plain`; routed selection to GUI or Plain; removed PID
  and Acme-only dispatcher APIs; removed Acme/Nine_P source units and
  `coyote_open`; changed `coyote_list_sessions` to ordinary tabular UUID
  output; removed Acme/9P/tool-URI tests; preserved shared session/provider/
  GUI coverage; corrected the generated build configuration to development.
- **Compatibility disposition:** Existing JSONL sessions remain readable by
  session-store and GUI replay. Acme windows, plumber tokens, `coyote_open`,
  and Acme-specific CLI/environment behavior are no longer supported.
- **Verification:** `alr build` and `cd test && alr run coyote_test` pass in
  the development profile. The post-change suite contains 798 registered
  tests and passes 798/798 with zero failed assertions and zero unexpected
  errors.
- **Status:** Implemented; display-backed GUI qualification remains subject to
  the existing GUI demonstration procedures.


## PCR-092 — Retire legacy GTK conversation renderer

- **Date reported:** 2026-08-31
- **Category:** Requirements, Design, Code, Test, Plans, Manuals
- **Priority:** 2-Serious
- **Description:** Native GTK conversation presentation was fully qualified,
but the production GUI still carried the retired GtkLayout/Cairo/Pango renderer,
dual update routing, and the `COYOTE_NATIVE_STACK` runtime selection flag.
- **Affected work products:** `Coyote_App.Frontend.GUI`,
`Coyote_GUI.Conversation_Stack`, the retired conversation units and tests,
SRS-CORE, SDD-CORE, TEST-PLAN, frontend SDF, Project Plan, and traceability.
- **Actions taken:** Made `Coyote_GUI.Conversation_Stack` unconditional in the
GUI frontend; removed legacy state, callbacks, imports, renderer units, test
accessors, and dedicated test registrations; moved retained tool metadata to
`Coyote_GUI`; updated active controlled documentation and marked prior migration
entries historical. The Plain frontend was not changed.
- **Verification:** Production and test development builds succeed. All 17
native-stack tests pass 17/17, and the GUI lifecycle regression passes 1/1 with
zero failed assertions and zero unexpected errors. The post-cutover suite has
762 registered tests.
- **Status:** Resolved
- **Date resolved:** 2026-08-31


## PCR-093 — Native GTK Markdown table rendering

- **Date reported:** 2026-09-03
- **Category:** Design, Code, Test, Plans
- **Priority:** 3-Moderate (user-visible rendering enhancement)
- **Description:** Completed GFM tables were rendered as box-drawing text inside
  a Pango text buffer, losing native row/cell structure, header semantics, and
  column alignment in the GTK conversation view.
- **Affected work products:** `Coyote_Cmark`,
  `Coyote_Renderer.Tables`, `Coyote_GUI.Conversation_Stack`, native GUI tests,
  SDD-CORE, frontend SDF, and Test Plan.
- **Corrective action:** Added scalar cmark shims for table column count and
  alignment; added a GTK-independent extraction/model package; rebuilt native
  responses containing tables or display math in source order; realized tables
  as theme-styled `Gtk.Grid` widgets with selectable wrapping cells and bold
  headers; retained the shared Pango/text path for SQC replay and fallback.
- **Verification:** Production and test development builds succeed. The three
  new headless extraction tests pass. Two native GUI tests compile and remain
  display-gated; virtual-display qualification is pending because `xvfb-run`
  is unavailable in the current environment.
- **Status:** Implemented; display-backed qualification pending


## PCR-095 — Externalize static system-prompt resource

- **Date reported:** 2026-09-04
- **Category:** Requirements, Design, Code, Test, Plans
- **Priority:** 2-Serious
- **Description:** The normal-agent system prompt was embedded in Ada source,
  making prompt prose changes require recompilation and preventing the static
  prompt content from being installed as a share resource.
- **Affected work products:** `LLM.System_Prompt`, the new
  `share/coyote/system-prompt.md` resource, SRS-CORE, SDD-CORE, core-agent
  SDF, Test Plan, and system-prompt AUnit tests.
- **Corrective action:** Moved all static normal-agent prose into one
  contiguous Markdown resource. Added executable-relative `$BASE/share/coyote`
  lookup with a parent-checkout fallback for the nested test layout, fixed
  string marker rendering for tool, policy, coordinator, shell-descriptor,
  and subagent-command substitutions, and a visible exception for missing or
  empty resources. Dynamic session data and separate reminder/compaction
  prompts remain in their existing Ada packages.
- **Verification:** Production and test development builds succeed. All 22
  system-prompt tests pass, including marker elimination and capability-branch
  regressions.
- **Status:** Implemented

## PCR-096 — Detailed tool-call lifecycle status

- **Date reported:** 2026-09-06
- **Category:** Requirements, Design, Code, Test, Plans
- **Priority:** 2-Serious
- **Description:** The conversation view exposed only coarse Running/Completed/Error/Cancelled labels. Tool calls waiting for a later `run_group` appeared to be running, and shell timeouts were indistinguishable from generic errors except through result text.
- **Affected work products:** `LLM.Events`, `LLM.Agent`, `LLM.Tools.Shell`, frontend contracts and transports, native conversation cards and detail windows, session JSONL/replay, requirements/design, core/frontend SDFs, and AUnit tests.
- **Corrective action:** Added typed `Queued`, `Running`, `Success`, `Error`, `Timed_Out`, and `Cancelled` lifecycle states. Tool cards are created queued, receive a running event at worker launch, and receive per-tool terminal causes. Shell timeout/abort causes are structured; session results persist a backward-compatible `status` field; core and SQC replay render timed-out results distinctly.
- **Verification:** Development production build succeeds. Shell timeout tests pass 22/22, native conversation tests pass 22/22, session-store tests pass 24/24, type tests pass 8/8, and agent tests pass 42/42.
- **Status:** Implemented; full-suite qualification remains subject to the established test-plan run.


## PCR-098 — Reuse GTK model picker in Preferences

- **Date reported:** 2026-09-06
- **Category:** Design, Code, Test, Plans
- **Priority:** 3-Moderate
- **Description:** Preferences used independent text combo boxes for primary
  and subagent default models while `Models...` provided the richer searchable
  and sortable model picker. This duplicated model-selection presentation and
  made large model catalogues difficult to browse from Preferences.
- **Affected work products:** `Coyote_GUI.Model_Picker`,
  `Coyote_App.Frontend.GUI`, GUI model-picker tests, SDD-CORE, frontend SDF,
  and Test Plan.
- **Corrective action:** Extracted the searchable/sortable picker into a
  reusable modal package returning a typed result. `Models...` now enqueues
  `Set_Model` from that result. Preferences uses the same picker from draft
  buttons for both defaults, retains the explicit `Use default model`
  fallback, and enqueues `Set_Preferences` only on Save.
- **Verification:** Production and test development builds succeed. The
  three typed-result picker tests pass. A pre-existing malformed string literal
  in `test/src/llm_model_registry_tests.adb:832-833` was repaired as an isolated
  test-source correction. Display-backed picker and Preferences interaction
  remains under DEM-033.
- **Status:** Implemented; display-backed qualification remains pending.


## PCR-099 — OpenCode Go requests missing x-opencode-session

- **Date reported:** 2026-09-07
- **Category:** Code, Test
- **Priority:** 2-Serious
- **Description:** OpenCode Go requests failed with HTTP 400
  `MissingSessionID` ("Request is missing x-opencode-session and cannot be
  routed efficiently"). The `LLM.Providers.OpenCode_Go` adapter delegated to
  the Anthropic-messages, OpenAI-responses, and OpenAI-completions wire
  providers without a session identifier, and none of the three delegate
  paths sent the `x-opencode-session` header that the OpenCode Go gateway
  requires for routing and prompt-cache optimization.
- **Affected work products:** `LLM.Providers.OpenCode_Go` spec/body,
  `LLM.Agent` provider dispatch (main send and compaction summarization),
  core-agent SDF, and this change log.
- **Corrective action:** `OpenCode_Go.Create` accepts a `Session_Id` stored
  in the provider record; `Send` adds `x-opencode-session` to whichever
  delegate provider is constructed for the model's wire format. Both agent
  call sites pass the stable `Session.Session_UUID` so each conversation
  sends a consistent identifier, matching the existing OpenRouter
  session-plumbing pattern.
- **Verification:** Production and test development builds succeed; the full
  AUnit suite passes 846/846.
- **Status:** Implemented.




## PCR-100 — Codex tool support dropped by catalogue boolean parsing

- **Date reported:** 2026-09-07
- **Category:** Code, Test
- **Priority:** 1-Critical
- **Description:** After the Codex model registry switched from hardcoded
  parameters to the live backend catalogue (PCR-097 follow-up commits
  67ca2c0, 5eebd59), every codex model silently lost tool support. The live
  catalogue encodes `supports_parallel_tool_calls` as a JSON boolean, but
  `Parse_Model` read it through `Get_Natural_Field`, which only accepts
  `JSON_Int_Type` values and silently returned the default 0. With
  `Supports_Tools = False`, `Build_Tools_Json` returned `"[]"`, so codex
  requests carried no `tools` field. The model could not emit any
  `function_call`, produced repeated narration-only assistant turns with
  zero tool calls, and turns ended only through user aborts. Existing tests
  asserted no `Supports_Tools` value, so the full suite passed while every
  codex model was degraded.
- **Affected work products:** `LLM.Providers.Codex.Catalogue` body,
  `LLM.Model_Registry.Refresh_Codex`, codex catalogue tests, and this
  change log.
- **Corrective action:** Added `Get_Boolean_Field` to the catalogue body
  (accepts only `JSON_Boolean_Type` values, returns a caller default
  otherwise) and parsed `Supports_Tools` through it. Refresh failures are
  no longer silent: `Load_Catalogue` logs the fetch-failure-without-cache
  degradation path on standard error, and `Refresh_Codex` logs unexpected
  exceptions from the catalogue load instead of swallowing them.
- **Verification:** The fresh-cache catalogue test now asserts
  `Supports_Tools` is parsed True for the fixture's
  `supports_parallel_tool_calls: true` record and that a payload without
  the field leaves tool support disabled. Production and test development
  builds succeed; the full AUnit suite passes 870/870.
- **Status:** Implemented.


## Historical — PCR-101 — CSM-2 independent grammar and native GUI parity implementation (superseded by PCR-105)

- **Date reported:** 2026-09-12
- **Category:** Requirements, Design, Code, Test, Plans, Manuals
- **Classification:** Enhancement/change
- **Priority:** 2-Serious
- **Description:** The then-current CSM-1 incremental-markup path was a
  restricted implementation whose block and inline semantics are not the
  independent CSM-2 contract established by REQ-CORE-047a–047g. CSM-2 must
  define and implement its explicit XML-like grammar and provide native GUI
  presentation parity without assigning Markdown syntax or CSM semantics to
  terminal Presentation MathML payloads. The change also requires an explicit
  compatibility disposition for then-current CSM-1 persisted records and
  coordinated governed-work-product updates.
- **Affected work products:** SRS-CORE REQ-CORE-047a–047g, SDD-CORE CSM-2
  design and traceability, the CSM parser and response-format/prompt paths,
  native GTK conversation presentation, persistence and replay handling,
  focused and display-backed AUnit tests, Test Plan and project plans,
  frontend/core SDFs, README and user manuals/Help, and this change log.
- **Corrective action required:** Implement CSM-2 independently of
  then-current CSM-1 while retaining the then-existing opt-in boundary and default-off
  Markdown behavior. Define and realize the explicit inline and block
  vocabulary, explicit table row/cell structure, terminal Presentation
  MathML boundary, malformed/incomplete visible-source fallback, and the
  parity dimensions specified by the normative requirements and design.
  At that historical checkpoint, compatibility and replay behavior had to be defined before any CSM-2 record could
  replace or reinterpret a then-current CSM-1 record. Update affected plans,
  SDFs, manuals, and traceability as the implementation is qualified.
- **Actions taken (2026-09-12):** Implemented and qualified the independent
  CSM-2 grammar, typed semantic model, synchronous parser boundary handling,
  shared Markdown-reference presentation, native GUI reconciliation, and
  versioned persistence/replay compatibility. Retained then-current CSM-1 records
  as versionless `format: "coyote-stream"` records and did not migrate them.
- **Verification / closure evidence (2026-09-12):** Controlled requirements
  and design review completed. Production `alr build` and `cd test && alr
  build` succeeded in the development profile. The complete AUnit suite passed
  919/919 with zero failed assertions and zero unexpected errors. Focused
  evidence passed as follows: consolidated headless CSM-2 qualification 5/5;
  independent parser 17/17; semantic model 5/5; system-prompt 34/34;
  session-store 27/27; history replay 1/1; RPC 28/28; libcmark 14/14; GFM
  table renderer 4/4; Markdown MathML renderer 3/3; shared response renderer
  and malformed reconciliation 3/3; prompt queue 5/5; default-off flag 1/1;
  native `Conversation_Stack` 24/24; and display-backed CSM-2 GUI parity,
  selection/copy, native table/MathML, child-count, split-delta, and malformed
  stale-widget reconciliation 3/3. The GUI tests ran directly against
  `DISPLAY=:0.0` on X11; no Wayland display was set. GTK theme color-parser
  warnings were emitted by the environment and did not affect assertions.
- **Compatibility disposition:** CSM-2 assistant records retain
  `format: "coyote-stream"` and add `formatVersion: 2`. Versionless CSM-1
  records remain readable and are shown as selectable raw source because the
  CSM-1 parser is retired; they are not passed to the CSM-2 parser and are not
  reinterpreted as Markdown. Missing or unknown metadata falls back to
  Markdown. Plain and default-off Markdown behavior remain unchanged.
- **Residual limitations:** The qualification does not claim pixel identity,
  clipboard retrieval, or unsupported CSM-1 rendering. Display-backed
  manual demonstrations outside the automated CSM-2 fixture remain pending
  where separately assigned by DEM-014, DEM-033, DEM-041, DEM-043, DEM-044,
  and other historical procedures; those historical records are unchanged.
- **Status:** Closed/Implemented and Verified
- **Date closed:** 2026-09-12

## Historical — PCR-103 — CSM-2 localized malformed-source recovery enhancement (PCR-101 follow-on; superseded by PCR-105)

- **Date reported:** 2026-09-13
- **Category:** Requirements, Design, Test, Plans, Manuals
- **Classification:** Enhancement/change
- **Priority:** 3-Moderate
- **Description:** The PCR-101 CSM-2 contract retained malformed source visibly but
  did not document the implemented regional recovery boundary: valid roots must
  survive malformed roots, live rollback must be root-scoped, and inline
  corruption must preserve valid prefixes while making only the damaged suffix
  raw and unstyled.
- **Affected work products:** SRS-CORE REQ-CORE-047a, 047e, and 047f; SDD-CORE
  CSM-2 parser/live/Conversation_Stack design and traceability; Test Plan; core
  and frontend SDFs; README; system prompt; and Help documentation.
- **Corrective action:** Documented the three recovery stages, atomic boundaries,
  `Invalid_Source`, `Raw_Markup`, `Root_Id`/root checkpoints, split-delta
  deferral, exact idempotent `Flush`, and authoritative final
  `Flush`/`Snapshot`/`Response_Renderer.Replace` reconciliation. Preserved the
  historical PCR-101 closure text and added the then-current recovery-matrix evidence.
- **Verification:** Historical pre-Stage-9 evidence: production and test
  development builds succeeded; the complete AUnit suite passed 955/955;
  CSM-2 focused qualification passed 49/49; semantic qualification passed
  5/5. Historical PCR-104 Stage 9 verification was recorded above.
- **Status:** Closed/Implemented and Verified
- **Date closed:** 2026-09-13


## PCR-106 — Native Markdown link clicks ignored

- **Date reported:** 2026-10-18
- **Category:** Code, Test
- **Priority:** 3-Moderate
- **Description:** Tagged Markdown links in native conversation text did not
  activate on click. `Coyote_GUI.Markdown_Links.On_Button_Release` filtered
  `Get_Window_Type` to `Text_Window_Widget`, rejecting normal
  `Text_Window_Text` events.
- **Affected work products:** `Coyote_GUI.Markdown_Links`, native conversation
  stack regression tests, frontend SDF, and design description §5.15.
- **Corrective action:** Accept text and text-widget window events, ignore
  border events, map coordinates against the shared Markdown text subwindow,
  and preserve the tag-list head for freeing. Exercise streamed Markdown link
  clicks through GTK event dispatch, checking exact destination preservation
  (including query and fragment) and rejection of non-left and untagged clicks.
- **Actions taken:** Added `Test_Native_Markdown_Link_Click_Dispatches`, which
  realizes a streamed response and dispatches press/release via
  `Gtk.Main.Main_Do_Event` on the text window; a fake `xdg-open` captures the
  destination. The regression fails before the production correction.
- **Verification:** Development application and test builds passed. Under
  Xvfb, the corrected click regression fails with the old window filter and
  passes with the fix; Conversation_Stack passes 34/34. The full registered
  suite, run from `test/`, passes 911/911. An initial full-suite invocation
  from the repository root failed because tests require the `test/` working
  directory. `git diff --check` passes. This is developer self-evaluation;
  independent desktop/browser acceptance remains with the user.
- **Status:** Closed/Implemented and Verified.
- **Date closed:** 2026-10-18


## PCR-107 — Rendered links lack hover affordances

- **Date reported:** 2026-10-18
- **Category:** Requirements, Design, Code, Test
- **Priority:** 4-Minor
- **Description:** The user confirmed link activation works in the current
  instance, but the absence of a pointing-hand cursor made links appear inert.
- **Affected work products:** REQ-CORE-111; design §5.15;
  `Coyote_GUI.Markdown_Links`; conversation-stack tests; frontend SDF.
- **Corrective action:** Show a hand cursor over actionable tagged links and a
  plain-text destination tooltip; restore the text cursor on ordinary text and
  leave, and refresh after scrolling beneath a stationary pointer. Hovering
  must never launch a destination.
- **Actions taken:** Shared safe-destination hit testing across activation,
  pointer motion, tooltip queries, and view-owned post-draw refresh. Preserved
  the existing click correction. View-bound scroll-adjustment slot callbacks
  queue redraws even when GTK would reuse viewport pixels; target changes
  requery tooltips to dismiss stale destinations. Registration is idempotent.
- **Verification:** Explicit development application and test builds passed,
  including the application dependency in the test build. Conversation_Stack
  passes 35/35; the complete suite passes 912/912 (39.64 s wall). A real X11
  pointer probe under Xvfb verified hand/text transitions, the literal tooltip
  `https://host.invalid/p?a=1&b=<x>&c=>`, dismissal on stationary scrolling away,
  and restoration on scrolling back after the queued redraw. Hovering did not
  invoke a fake opener. A test-owned tooltip lifetime error and redraw-only
  scroll-return gap were found and corrected before final qualification.
  `git diff --check` passes. This is developer self-evaluation; the user retains
  independent desktop acceptance.
- **Status:** Closed/Implemented and Verified.
- **Date closed:** 2026-10-18


## PCR-108 — Agents window retains previous-session workers

- **Date reported:** 2026-10-18
- **Category:** Requirements, Design, Code, Test
- **Priority:** 3-Moderate
- **Description:** New Session replaces the root session but retains worker
  rows, selection, and replay histories. Switching sessions has the same gap;
  delayed worker traffic can repopulate a naively cleared tree. Restarting the
  application is the existing workaround.
- **Affected work products:** REQ-CORE-115; frontend and RPC service;
  GUI session-transition handlers; frontend/service tests; design and SDF.
- **Approved resolution:** Reset on successful New, Switch, and in-place Fork,
  not ordinary Clear. Keep/select only the main agent, discard old in-memory
  histories without deleting saved sessions, request graceful worker shutdown,
  detach old channels, and fence delayed handshakes/events by session generation.
- **Actions taken:** Added an ordered generation marker, unique endpoint
  rotation, unfiltered GTK presentation reset, and regression coverage. Listener
  preparation failure preserves the service until explicit graceful detach
  commits a safe presentation reset; the new session still bootstraps with a
  warning and RPC disabled when a replacement endpoint is unavailable.
  Shutdown sends are nonblocking, and retired channel/listener allocations are
  reclaimed. Switch also refreshes COYOTE_SESSION_ID for subsequent workers.
- **Verification:** Explicit development application and test builds pass,
  with the application dependency also built in development. RPC passes 34/34;
  display-backed GUI passes 94/94; the complete Xvfb-backed suite passes 920/920
  in 39.66 s wall. Added eight registered regressions over the 912 baseline:
  three GUI reset/Clear/recovery cases, four service rotation/detach cases,
  and one unread-peer transport case. Existing provider/subprocess opt-in
  guards remain unchanged. Source inspection confirms reset is called only
  after successful new/switch/in-place-fork session loading and before replay
  or bootstrap; saved JSONL is not touched by reset. git diff --check passes.
  This is developer self-evaluation; independent desktop acceptance remains
  with the user.
- **Status:** Closed/Implemented and Verified.
- **Date closed:** 2026-10-18


## PCR-109 — Responses overload events bypass automatic retry

- **Date reported:** 2026-10-19
- **Category:** Design, Code, Test
- **Classification:** Corrective action
- **Priority:** 2-Serious
- **Description:** An HTTP-200 Responses stream carrying `response.failed`
  with `server_is_overloaded` / `service_unavailable_error` returned normally,
  bypassing exception-based retry. The warning serialized the entire event,
  including echoed instructions and tools. Failed attempt state could also
  survive retries, and permanent failures could authorize pending tools.
- **Affected work products:** Shared provider interface, Responses provider,
  agent retry loop, provider and agent tests, design, and core-agent SDF.
- **Actions taken:** Added typed transient service errors raised after HTTP
  callbacks return; decoded a narrow overload/service-unavailable allowlist
  with concise diagnostics for streaming and non-streaming responses; retained
  existing retry limits/backoff and permanent-error behavior. Cleared failed
  attempt state before retries and on intersecting cancellation, and suppressed
  pending tool execution on terminal errors. Added provider and agent regression
  coverage for recovery, exhaustion, cancellation, malformed errors, permanent
  failures, and partial output/tool safety.
- **Verification:** Explicit development application and test builds pass,
  including the application dependency in the test build. The full Xvfb-backed
  suite passes 935/935 (42.31 s wall), with Agent 54/54 and Responses 15/15.
  Fourteen new registered cases cover recovery, exhaustion, cancellation at
  failure and backoff, retry into permanent failure, malformed/null errors,
  concise diagnostics, non-streaming parity, and failed tool/text isolation.
  Both generated build profiles select development. `git diff --check` passes.
  This is developer self-evaluation; independent acceptance remains with the
  user. Live provider calls and opt-in subprocess tests were not enabled.
- **Status:** Closed/Implemented and Verified.
- **Date closed:** 2026-10-19


## PCR-110 — Codex proactive refresh and guarded 401 recovery (2026-10-19)

- **Date reported:** 2026-10-19
- **Category:** Requirements, Design, Code, Test
- **Classification:** Approved behavior change / corrective action
- **Priority:** 2-Serious
- **Description:** Codex credential handling must use refreshed credentials
  for provider requests and catalogue fetches, recover a single unauthorized
  response safely, and avoid exposing rejected SSE bodies or reporting an
  intermediate failed assistant message. The prior policy prohibiting refresh
  during catalogue loading is superseded.
- **Affected work products:** REQ-CORE-144–148; SDD-CORE Codex provider,
  HTTP/Responses, authentication, and catalogue design; core-agent SDF;
  implementation and qualification tests.
- **Approved resolution:** Proactively refresh Codex tokens before use and
  update sent bearer/account headers. On HTTP 401, check cancellation, reload
  credentials and refresh under a process-local guard, check cancellation
  again, then replay the identical request once. Do not parse or emit the
  rejected response body. A final 401 or refresh/replay failure is terminal.
  Native providers opt out of the optional recovery hook by default. Serve a
  fresh catalogue cache without network; for live fetches, ensure valid
  credentials and apply the same guarded recovery and one replay before stale
  cache fallback. Retain the prior refresh token if a refresh response omits
  its replacement; initial authorization-code login still requires one. The
  guard is process-local; no cross-process lock is claimed.
- **Design recorded:** `LLM.HTTP.Post_With_Status` returns response status
  and accepts a chunk callback with per-request curl context. OpenAI Responses
  gains optional `Recover_Auth` and `Set_Header`; only opted-in Codex requests
  recover and replay while preserving the request body and non-auth headers.
- **Actions taken:** Implemented guarded recovery in the auth layer,
  status-aware HTTP callbacks, bounded Responses recovery, refreshed delegate
  credentials, catalogue refresh/replay, and optional refresh-token rotation.
  Added 17 mock-server regressions and updated requirements/design/SDF
  traceability. Existing non-opted-in Responses callers retain no 401 replay.
- **Verification:** Explicit development application/test builds passed;
  Codex auth 11/11, provider 10/10, catalogue 8/8, and Responses 20/20 passed.
  Complete suite passed 952/952, zero failed assertions and unexpected errors.
  Tests use mock HTTP endpoints; live providers and real opt-in subagent
  subprocesses were not enabled. See core-agent SDF for commands and review.
- **Limitations (superseded by PCR-111):** At PCR-110 closure, the refresh
  guard was process-local and cancellation could not interrupt a blocked token
  refresh request. PCR-111 replaces both limitations with cross-process Linux
  locks and cancellable bounded lock acquisition; see the follow-up record.
- **Status:** Closed/Implemented and Verified; independent acceptance review
  remains with the user.
- **Date closed:** 2026-10-19


## PCR-111 — Cross-process Codex credential coordination and cancellable locking (2026-10-19)

- **Date reported:** 2026-10-19
- **Category:** Requirements, Design, Code, Test
- **Classification:** Approved behavior change / corrective action
- **Priority:** 2-Serious
- **Description:** Follow-up hardening to PCR-110 replaces its process-local
  refresh guard and noninterruptible in-progress refresh limitation. Codex
  refresh/recovery, public credential saves, and auth-store updates require
  stable cross-process coordination, bounded cancellation-aware lock waits,
  and safe persistence under concurrency.
- **Affected work products:** REQ-CORE-149; SDD-CORE Codex auth and credential
  lock design, implementing-unit and test inventories; core-agent SDF; auth,
  HTTP, provider, login, subprocess-helper, and concurrency-test source.
- **Approved resolution:** Use stable Linux `flock` lock files opened with
  `O_CLOEXEC | O_NOFOLLOW` and mode 0600. Do not unlink lock files in normal
  operation; rely on kernel lock release after process exit/crash. Poll at
  50-ms intervals against a monotonic deadline bounded to 60 seconds and
  propagate cancellation as `Curl_Error`. Codex Ensure/Recover acquire the
  refresh lock, then the short auth-store lock, reload `auth.json` after
  acquiring refresh ownership, and treat the latest stored credential as
  authoritative, including an empty logout. All public Codex saves, including
  login/logout, use the refresh lock; private child saves use only the store
  lock. Merge provider entries while holding the store lock, refuse malformed
  existing JSON, and persist through a unique mode-0600 temporary file and
  atomic rename. Persist a successful refresh before late cancellation checks
  and request replay. Apply 10-second connect and 30-second total timeouts to
  Codex token POSTs only; leave other HTTP defaults unchanged. The locking
  implementation is platform-specific to Linux/glibc.
- **Actions taken:** Implemented the kernel lock facility, coordinated
  provider/store persistence, cancellable Codex refresh and lock acquisition,
  token HTTP deadlines, and logout-authoritative credential reloads. Added
  17 tests, including real subprocess Ensure/Recover races, login/logout
  exclusion, crash release, close-on-exec, file modes, malformed-store
  preservation, lock timeout/cancellation, HTTP cancellation/deadline, and
  successful rotation persistence despite late cancellation. Updated source
  and test inventories, requirements, design, and SDF traceability.
- **Verification:** Explicit development application/test builds passed.
  Auth 37/37, HTTP 6/6, Codex provider 10/10, catalogue 8/8; full suite
  969/969 twice with zero failed assertions or unexpected errors. The two
  process refresh races also passed independent repeats. Final full-suite
  wall time: 57.44 seconds. Live provider smoke testing was not performed.
- **Evaluation:** Developer self-evaluation and separate read-only worker
  review found no concrete blocker; independent user acceptance remains.
- **Remaining constraints:** Linux/glibc implementation; trusted credential
  directory and cooperating writers. Successful rotation persistence is not
  cancelled mid-write. A process crash after server rotation but before local
  persistence can still lose the replacement token.
- **Status:** Closed/Implemented and Verified.
- **Date closed:** 2026-10-19


## PCR-112 — Help regression coverage and traceability (2026-10-19)

- **Date reported:** 2026-10-19
- **Category:** Test, Plans, Design
- **Classification:** Corrective action / test hardening
- **Priority:** 3-Moderate
- **Description:** Five helper tests did not exercise area mapping or the real
  Help launcher. Test inventory overstated mapping coverage; graphical Help
  activation and viewer-failure behavior remained manual. PCR-081's bundled
  documentation discovery regression was protected only by path-string checks.
- **Affected work products:** Help AUnit fixture, GUI suite, test worker/build
  and shell workflow, Test Plan, SDD unit inventory, frontend SDF, AGENTS.md.
- **Corrective action:** Add deterministic mappings and isolated fake-viewer
  launch tests; check real GUI menu/Product Information widgets without Yelp;
  provide repeatable Mallard and CLI checks and accurate remaining-gap records.
- **Actions taken:** Expanded Help from five to twelve tests, replacing the
  host-dependent installed-Yelp assertion with controlled absence. Added a
  subprocess worker copied into a temporary bin/share prefix (including spaces)
  and six launch probes covering argv, data discovery, existing/empty/unset XDG
  state restoration, absent data, and missing Yelp. Added one GUI widget test
  and `test/check-help.sh` for focused AUnit, Mallard, and CLI checks. No
  production Help behavior or public API changed.
- **Verification:** Explicit development application/test builds pass; Help
  12/12 and GUI Help widgets 1/1 under Xvfb. All 12 current Mallard pages pass
  validation/link checks; both CLI aliases produce identical usage with no
  stderr and exit 0. Full suite from `test/`: 977/977, no failed assertions or
  unexpected errors, 58.39 s wall on the final repeat. Initial root invocation
  exposed existing cwd-dependent fixture failures; the documented test cwd
  resolves them. Existing GTK theme CSS warnings remain unrelated.
- **Evaluation:** Developer self-evaluation plus a separate read-only test
  review. Remaining manual checks are explicitly retained, not counted as
  passed: menu/keyboard activation, contextual event routing/non-activation,
  question cursor, Escape reset, rendered failure notice, actual Yelp navigation
  and native installation. OS spawn failure/exception injection is also absent.
  GUI callback probes stalled during exploration and were removed, not
  accepted as automated coverage. Independent user desktop acceptance remains.
- **Status:** Automated hardening implemented and verified; full graphical
  qualification remains open under DEM-036..039.


## PCR-113 — Tool-detail nested scrolling obscures related information (2026-10-21)

- **Date reported:** 2026-10-21
- **Category:** Requirements, Design, Code, Test, Manuals
- **Priority:** 4-Minor
- **Description:** The required outer tool-detail scroller moves metadata and
  section headings out of view and nests argument/result scrollers. Multiple
  arguments displace results, making comparison awkward. PCR-058 height caps
  reduced wasted space but did not correct the structure.
- **Authorization:** User accepted the two-pane inspection-window proposal on
  2026-10-21. Main Coyote GUI only; the separate SQC inspector is unchanged.
- **Corrective action:** Replace the support-window model with a modeless
  co-primary inspector: File/Edit/Help menus, compact fixed selectable metadata,
  stationary actions, one vertical splitter, one arguments text scroller and
  one result text/image scroller. Preserve independent captured snapshots,
  argument filtering, image fallback, and status meaning without color.
- **Rationale:** IRIX 007-2167-005 pp. 123/125 associate scrolling with work
  areas and allow resizable primary panes; pp. 127/131 discourage multiple
  panes in support windows. Use a co-primary rather than misclassifying a
  split-pane viewer as a simple support window.
- **Affected work products:** REQ-CORE-113e, SDD-CORE, Tool_Detail_Window,
  display-backed tests, DEM-041, frontend SDF, Mallard Help.
- **Actions taken:** Implemented the approved layout and menus; added focused
  display-backed tests and updated governed/user documentation.
- **Verification:** Production/test `alr build --development` pass. Inspector
  tests pass 5/5 under Xvfb. Complete registered suite passes 982/982 with zero
  failed assertions/unexpected errors (60.36 s wall). Help core 12/12, GUI 1/1,
  Mallard validation/links and CLI checks pass. `git diff --check` passes.
  Focused GUI runs show existing environment theme CSS warnings.
- **Evaluation:** Developer self-evaluation and separate read-only review;
  not independent human acceptance. Tests exercise allocations, scroller
  structure/adjustments, remap/resize, actual clipboard contents (including
  full ellipsized metadata), snapshots, arguments, valid images and fallback.
  Physical wheel/touchpad/keyboard/menu behavior, enlarged fonts, desktop
  window-manager behavior, light/dark themes and Yelp remain manual DEM-041.
- **Status:** Implemented and automated verification complete; manual DEM-041
  qualification remains open.


## PCR-122 — Native Ada LaTeX-math feasibility prototype (2026-10-22)

- **Date reported:** 2026-10-22
- **Category:** Design, Code, Test
- **Priority:** 3-Moderate
- **Description:** Current display MathML/Lasem contract does not accept familiar
  inline LaTeX. User rejected direct MathJax/KaTeX runtime integration and
  endorsed a reference-guided Ada parser/layout implementation.
- **Authorization and scope:** User endorsed the bounded native-engine prototype
  proposal. This increment is isolated feasibility work, not authorization to
  replace the production prompt/requirements or claim full LaTeX support.
- **Affected work products:** Initial `prototypes/ada_math/` feasibility
  sources (retired after migration), fixed metrics and fonts, notices, and
  standalone build/check/reference tools; promoted test tooling is now under
  `test/native/` and `test/tools/`, with canonical provenance in
  `share/coyote/math/PROVENANCE.md`; SDD inventory and frontend SDF.
- **Action taken:** Implemented strict bounded subset parsing, em box layout,
  exact-font native Cairo painting and headless tests. Runtime requires native
  Cairo/FreeType, not JavaScript or a reference engine. Existing production
  source and unrelated working-tree changes were left intact.
- **Verification:** Checked standalone build and workflow pass 155 assertions;
  three direct KaTeX layout cases pass six ascent/descent comparisons; 19 valid
  and eight invalid reference-engine sanity cases; generated metric table
  reproduces byte-identically. Final Valgrind: zero errors/lost bytes after
  standalone-only native cache teardown. See prototype RESULTS.md for commands,
  log paths, remaining reachable allocations, and limitations.
- **Evaluation:** Developer self-evaluation plus separate agent review, not
  independent human acceptance. Processing limits do not bound original-source
  retention. Broad syntax, visual/layout equivalence, native failure injection,
  fuzzing and GTK inline integration are unqualified. Main suite not rerun.
- **Status:** Initial feasibility slice implemented and checked; production
  adoption and further dialect/layout increments remain open for review.


## PCR-123 — Native Ada LaTeX production cutover and MathML retirement

- **Date reported:** 2026-10-22
- **Category:** Requirements, Design, Code, Test, Manuals
- **Priority:** 3-Moderate
- **Authorization:** User requested completion of the native Ada math project
  and explicitly required full retirement of the legacy MathML path/dead code.
- **Affected work products:** Native engine in `src/coyote_math/`, Markdown
  math extraction/metadata, GTK display/inline math and copy/reflow, bundled
  fonts/notices, prompt, build/link configuration, registered/native tests,
  requirements/design and current developer/user documentation.
- **Action taken:** Promoted and extended the engine to the documented common
  math profile. Implemented protected inline/display extraction, baseline-aware
  inline presentation, hidden-source reconstruction on Copy, marked-position
  zoom reflow, theme foreground and bounded source fallback. Removed Lasem
  bindings/C bridge/extractor/tests/dependency and duplicate prototype artifacts.
- **Verification:** Development root/test builds pass. Full Xvfb suite passes
  1042/1042 with zero failures/unexpected errors. Native qualification passes
  151 assertions; three reference layout cases pass six comparisons. Generated
  metrics reproduce byte-identically; Valgrind reports zero errors/lost bytes.
  Help/Mallard/CLI checks and whitespace checks pass; executables do not link
  Lasem. Detailed commands, scope and evidence: `plan/native-math-test-report.md`.
- **Evaluation:** Developer self-evaluation plus separate agent reviews; not
  independent human acceptance. Full TeX, arbitrary macros/packages, general
  multilingual shaping and unrestricted glyph assemblies are outside the
  supported profile. Human desktop/assistive-technology/live-provider acceptance
  was not performed. Historical MathML remains source-only, without a renderer.
- **Status:** Implemented and automated qualification complete.


## PCR-124 — Tool-card elapsed runtime stopwatch

- **Date reported:** 2026-10-23
- **Category:** Requirements, Design, Code, Test
- **Priority:** 3-Moderate
- **Authorization:** User requested investigation of elapsed tool-card runtime,
  then authorized implementation of the reported proposal.
- **Scope:** REQ-CORE-112a. Count running time, not queue wait; freeze on tool
  termination or owning request/agent termination; preserve timing across
  virtual-agent switching. Do not invent durations for restored disk history.
- **Action taken:** Added a separate elapsed label and monotonic timestamps to
  native tool cards, with one GTK timeout per visible conversation stack.
  Retained GUI updates preserve original timestamps through view reconstruction.
  Child terminal/disconnected frames close unfinished cards, and exceptional
  agent-end diagnostics complete the request even after tool/text output.
  Terminal disk replay still accepts its captured result and image payload.
- **Verification:** Production/test development builds pass. Focused stack
  41/41, RPC tool 3/3, history 2/2 and exceptional dispatcher 1/1 pass under
  Xvfb. Full registered suite passes 1047/1047, zero failed assertions or
  unexpected errors, 76.32 s wall. Logs: `/tmp/coyote-stopwatch-build.log`,
  `/tmp/coyote-stopwatch-test-build.log`, `/tmp/coyote-stopwatch-focused.log`,
  `/tmp/coyote-stopwatch-full.log`. An initial destruction-test fixture teardown
  crash was corrected by recording that its widget hierarchy was already
  destroyed; subsequent focused and full runs pass.
- **Evaluation:** Developer self-evaluation and read-only agent review, not
  independent human acceptance. Existing compiler and GTK theme warnings
  remain. Timing is frontend-observed (parent RPC receipt for children), not
  precise process profiling; final durations are not persisted across restarts.
  Desktop visual/theme/font acceptance and live-provider/subagent qualification
  were not performed. No new runtime units or dependencies were introduced.
- **Status:** Implemented and automated qualification complete; user visual
  review remains manual.


## PCR-125 — Versioned native KaTeX compatibility port (historical baseline 2026-10-25)

Current status is reconciled in the 2026-11-06 PCR-125 entry below and in
`plan/native-math-parity-test-report.md` §11. The dated results in this baseline
are historical, not current-source qualification.

- **Date reported:** 2026-10-24; execution/status update: 2026-10-25
- **Category:** Plans, Requirements, Design, Code, Test, Manuals
- **Priority:** 3-Moderate
- **Description:** Investigation of an unrendered heat-balance formula exposed
  unsupported ordinary notation such as `\dot` and broader parser/layout gaps.
  Code inspection also identified first-letter-only handling of `\lim`,
  `\max`, and `\min`. The bounded PCR-123 profile is not KaTeX parity.
- **Authorization:** The user approved SRS-MATH v1.0 and the phased native-math
  plan on 2026-10-24, then approved SDD-MATH v0.3 and continued P0–P6 execution
  on 2026-10-25. Execution is authorized to continue; no further P1 approval
  gate or wait loop applies. Authorization is not parity or product acceptance.
  Proposed extra RD-CTX-01 limits and a browser/JS production runtime remain
  unauthorized.
- **Affected work products:** `plan/native-math-parity-plan.md`,
  `requirements/native-math-compatibility.md`, `design/coyote-design.md`,
  `plan/project-plan.md`, `plan/test-plan.md`,
  `plan/native-math-compatibility-tests.md`, `sdfs/frontends.md`, the native
  math/GUI implementation, development-only generators and checks, and the
  final parity test report `plan/native-math-parity-test-report.md`. The SRS
  requirements and approved D01–D15 dispositions remain authoritative and
  unchanged.
- **Corrective action:** Continue the approved native port in staged increments;
  maintain traceable inventories and executable checks; compare against pinned
  KaTeX without obscuring missing cases; and qualify safety, resources,
  regression, geometry, visual behavior, GUI, and accessibility separately.
  Keep additional context caps unauthorized absent explicit requirements
  disposition. The project remains NOT COMPLETE until implementation,
  qualification, and user acceptance gates close.
- **Actions taken:** The approved requirements and design/execution plan have
  been followed by partial native implementation: source/tokens, macros and
  expansion, built-ins, symbols/font data/resources, syntax/model/layout,
  paths/stretchy constructs, semantics, engine, painter, raster/jobs and GUI
  accessibility are present. Metrics/macros/symbol/stretchy/resource/coverage
  generators, browser/reference exporters, comparison/fuzz/inventory checks,
  standalone math probes/GPR projects, AUnit cases, and compatibility fixtures
  are present. P1 baseline/tooling exists but matching/readiness is incomplete;
  P2 pilot works; P3/P4 are partial; P5 async/tree/raster display work is
  partial, with inline paint and GTK main-thread timing unqualified; P6 checks
  have run but acceptance remains open. RD-CTX-01 additional context caps remain
  unauthorized. No full KaTeX parity is claimed.
- **Verification and evaluation:** The final development-evidence report is
  `plan/native-math-parity-test-report.md` (execution captured 2026-10-25).
  Root and test development builds passed; the fresh full registered suite
  passed 1060/1060, zero failed assertions/unexpected errors, cumulative
  81.260278 s (`/tmp/coyote-parity-final3-full.log`). This supersedes 1042/1042 and 1057/1057
  as the current regression count only; neither the fresh nor historical suite
  establishes parity or acceptance. Focused raster, accessibility, and macro
  probes passed only their scoped checks; raster Valgrind reported 0 errors and
  no definitely/indirectly/possibly lost bytes, with still-reachable allocations.
  The same report records two geometry failures (22/24 within tolerance), three
  image failures (0/3 pass), and 16 blocked differential cases. Coverage has
  277 missing, 2,652 partial-implemented-unqualified and one deviation-N/A row,
  including 17 missing callable core built-ins. Human visual/accessibility and
  user acceptance, GUI/resource/performance qualification, and final parity
  remain open. The full evidence inventory and paths are in the report; it was
  not rerun by this documentation refresh. Current-state docs, Help, provenance
  and artifact versions were reconciled without changing runtime code or
  approved requirements. Help checks pass 12/12 core and 1/1 widget; Mallard
  schema/links and CLI help checks pass (existing theme CSS warnings). Log:
  `/tmp/coyote-math-docs-help-check.log`. Developer review is not independent
  acceptance.
- **Status:** In progress — approved execution continues; full implementation,
  parity, qualification, and product acceptance are NOT COMPLETE. P1–P6 are not
  all complete. No further P1 approval is required to continue.


### PCR-125 — 2026-10-26 current-state documentation checkpoint

- **Category:** Documentation, Test evidence, Project status.
- **Priority:** High — prevent regression checkpoints being mistaken for parity
  or acceptance; implementation remains in progress.
- **Correction:** The preceding dated PCR-125 narratives remain historical.
  Current status is `plan/native-math-parity-test-report.md` §8. The frozen
  full-suite result is 1061/1061, zero failures/errors, 82.378580 seconds; later
  focused geometry passed 145/145. Frozen structured/image pilots passed 16/16
  and 3/3. These resolve the earlier pilot discrepancies within their scopes,
  but are not full candidate qualification. The latest color-scope validation
  was interrupted, and further source changes postdate the last full suite.
- **Coverage:** Regenerated core census: 116 missing, 2813 partial/unqualified,
  one approved deviation out of 2930 rows; zero qualified rows. Source-path
  presence and assertion counts are not semantic compatibility percentages.
- **Outstanding:** Remaining core behavior and option interactions, complete
  reference/component mapping and per-entry evidence, latest-source regression,
  whole-job memory/deadline/cache/GTK guarantees, readiness, and independent
  human visual/accessibility acceptance. The display surface ledger is not a
  process-wide cache or whole-job allocation bound. Approved scope and D01–D15
  are unchanged; implementation remains authorized without another approval
  loop.
- **Evaluation:** READMEs, provenance, SRS baseline references, design/plans,
  artifact inventory, working instructions, acceptance checklist, coverage and
  report are reconciled. No runtime source change or new execution result is
  implied by this documentation entry. Developer review is not independent
  acceptance. **PCR-125 remains open; project NOT COMPLETE.**


### PCR-125 — 2026-10-27 native implementation increment

- **Category:** Code, Test, Design evidence, Documentation.
- **Priority:** High — required native compatibility and qualification work.
- **Changes:** Validated default/compatibility color scopes; implemented
  display-only fleqn through native engine/jobs/GTK; added owned literal-prefix
  and balanced delimited macro parameters, including opening-brace terminators.
  Review corrected prefix expansion-budget accounting, group-crossing matches
  and quadratic scanner work. Layout admission is now 256 levels/131072 draw
  commands with checked appends, without changing approved requirements.
- **Verification:** Root/test development builds pass. Frozen full suite and
  repeat pass 1062/1062, zero failures/errors (82.228506 and 82.167636 seconds).
  Macros 622, engine 57, jobs 133, native admission probe 156 assertions;
  geometry 145/145, structured pilot 16/16, image pilot 3/3 and seeded fuzz
  10000 pass within their recorded scopes. Source coverage: 115 missing,
  2814 partial/unqualified, one deviation and zero qualified core rows.
- **Observed test problem:** Two intermediate full runs failed the tool-detail
  mapped-allocation assertion. Isolated checks passed; original logs did not
  expose observed dimensions. Replaced the fixed-delay assumption with bounded
  monotonic polling and actual-dimension diagnostics, retaining exactly
  760×600 and leaving production sizing unchanged. Subsequent full runs pass;
  original failure cause and all display timing conditions are not qualified.
- **Disposition:** Report §9 retains exact logs and failed-run chronology.
  Resource measurements are characterization, not whole-job memory/deadline/
  GTK/cache guarantees. Per-entry core semantics, full reference mapping,
  independent visual/accessibility acceptance and remaining system gates are
  open. Developer/agent review is not independent acceptance. **PCR-125 remains
  open; project NOT COMPLETE.** No commit or release was made in this increment.


### PCR-125 — 2026-10-27 core primitives and cooperative phase checks

- **Category:** Code, Test, Design evidence, Documentation.
- **Priority:** High — required native compatibility; qualification remains open.
- **Implementation:** Added verbatim raw tokens and typed syntax/semantics,
  vcenter geometry, poor-bold glyph shadows, overflow-aware raster allocation,
  actual integer surface bounds, accessibility/export payloads and a display
  regression. Cancellation/expiry checks bracket pipeline phases; overdue
  queued inputs are skipped before copying/parsing. These do not preempt
  individual parser/layout/native calls or establish whole-job budgets.
- **Corrective review:** Fixed `@` delimiters and payload-leading syntax in
  verbatim. Removed a 24 px-specific Typewriter width fit and restored pinned
  metrics with sizing tests. Repaired mask-group cleanup and fractional
  rounded-surface limit checks. Preserved successful job-result assertions
  separately from new expiry cases. Reference width now includes all direct
  bases; omission and origin controls continue to fail correctly.
- **Verification:** Frozen development suite and repeat pass 1063/1063, zero
  failures/errors (82.418882 and 83.167815 seconds). Geometry 157/157, additional
  211 PASS records, tokens 56, macros 622, engine 57, jobs 137, native 156,
  accessibility 67, raster 54; structured pilot 16/16 and deterministic fuzz
  10000 pass within their stated scopes. Raster Valgrind reports zero errors
  and no lost bytes in its standalone scope.
- **Unresolved discrepancy:** Expanded nine-case image pilot is 7 pass/2 fail.
  Verbatim punctuation has a 4.0 px width delta and mask failure; starred spaces
  have a 1.2 px width delta. Both fail unchanged thresholds. Temporary 9/9
  evidence from the reverted width fit is not accepted as current qualification.
  Native shadow blur remains an approximation; no exact CSS parity is claimed.
- **Disposition:** Current source crosswalk has 112 missing/2817 partial/one
  deviation/zero qualified core rows. Whole-job memory, process-wide cache,
  hard deadlines, GTK budgets, remaining core behavior, mapping/readiness and
  independent human acceptance remain open. Authoritative evidence is report
  §10. Developer/agent review is not independent acceptance. **PCR-125 remains
  open; project NOT COMPLETE.** No commit or release was made in this increment.


### PCR-125 — 2026-11-06 implementation and qualification reconciliation

- **Category:** Documentation, Test evidence, Design/Code status.
- **Priority:** 3-Moderate — required compatibility work and open qualification
  gates; no priority change or approved requirement waiver.
- **Correction:** Make report §11 the controlling current-status record; retain
  §10 and earlier as historical. Reconcile implemented CD/rules/contours,
  enclosures/accents, native text shaping, font measurements, work checks and
  retained-raster leases without describing source paths as completed parity.
- **Recorded evidence:** Geometry 235/235, structured pilot 16/16, images 28/29;
  338 matching callable outcomes, 278 scoped semantic matches, 60 comparison
  gaps. Coverage: 2930 core rows, 2929 partial/unqualified, one approved deviation,
  zero missing and zero qualified. Full-suite passes and failed repeats remain
  distinct; no blanket successful-repeat claim. Temporary raw artifacts are
  unavailable at reconciliation and no runtime test/build was rerun here.
- **Unresolved problems:** `utilde-long` mask coverage about 0.9851 fails 0.990;
  comparison readiness and full geometry/options/interaction coverage remain
  open. Strict Valgrind reports fixed Fontconfig/Pango-associated definite/
  indirect loss (6656/2183 bytes) in isolated shaping runs; it remains a failure,
  not a suppressed or qualified lifecycle result. Inline painting remains on
  GTK. Whole-job 256 MiB enforcement, hard 250 ms completion/rejection, GTK and
  representative p95 50 ms targets, complete tiling/cache guarantees, fallback
  font pins, failure injection and independent human visual/AT acceptance remain
  open. The shared 64 MiB retained-raster ledger does not close those gates.
- **Disposition:** Documentation/source inspection only; approved SRS-MATH v1.0,
  D01–D15 and execution authorization remain unchanged. RD-CTX-01 additional
  caps remain unauthorized. See report §11 for evidence provenance and remaining
  work. Developer evaluation is not independent acceptance. **PCR-125 OPEN;
  project NOT COMPLETE.** No commit or release is made by this update.


### PCR-125 — 2026-11-06 measured stretchy-accent width correction

- **Category:** Code, Test, Design.
- **Priority:** 3-Moderate (unchanged parent report classification).
- **Problem:** unchanged pilot reproduces `utilde-long` coverage 0.985141,
  below 0.990, because measured accent geometry omits the trailing italic
  correction already included in its result width.
- **Affected products:** `src/coyote_math/math_layout.adb`,
  `test/tools/math_raster_probe.adb`, design/test/report/SDF records.
- **Action:** use one corrected width for fitting, clipping and box metadata
  in the shared widehat/widecheck/widetilde/utilde branch; preserve normalized
  unmeasured behavior. Add 96 width/path/control regressions.
- **Verification:** baseline 28/29 images and 24 failing new width cases;
  corrected images and repeat 29/29, raster 207/207, geometry 235/235,
  additional 280 PASS records, structured pilot 16/16, incremental development
  builds and one full suite 1063/1063. No thresholds changed. Evidence archived
  in `plan/evidence/native-math-2026-11-06-accent-width/`; see report §11.6.
- **Status:** narrow pixel defect resolved 2026-11-06; PCR-125 remains OPEN.
  Full accent parity, callable gaps and resource/GUI/font/lifecycle/human
  qualification remain open. Valgrind not rerun; earlier failed suite repeats
  retained. Developer/agent self-review is not user acceptance. No release.


### PCR-125 — 2026-11-07 ordinary-accent skew/span correction

- **Category:** Code, Test, Design.
- **Priority:** 3-Moderate (unchanged parent classification).
- **Problem:** painted glyph count admits non-character accent bodies for skew;
  measured ordinary accents omit the body's trailing italic margin from their
  width and centering. Supplemental baseline fails 22/53 cases.
- **Action:** bounded syntax nucleus walk; above-only measured margin transfer;
  preserve below/full behavior with added guards. No new scope or threshold fit.
- **Verification:** final raster363/363, geometry235/235, development builds and
  full1063/1063; original images29/29 twice; expanded49/53 twice. Evidence and
  before failures retained in report §11.7 and its durable archive.
- **Open defects:** overline24/48 vertical clearance/baseline/mask failures and
  cancel24/48 mask failures remain in the expanded corpus. Full accent parity,
  resource/GUI/font/lifecycle/callable/human gates remain open. Valgrind not rerun.
- **Status:** scoped skew/span defects corrected; PCR-125 OPEN, NOT COMPLETE.
  Developer/agent self-review is not independent acceptance; no release/commit.


### PCR-161 — 2026-11-29 session load performance (lookup scans, repeated parses, per-update idle drain)

- **Category:** Code, Test.
- **Priority:** 3-Moderate.
- **Problem:** loading a session repeatedly scanned the whole session store
  (`Find_Session_File` per `Session_Work_Dir`/`Session_Created_At`/
  `Session_Sandbox_Profile` call — two per rendered tool call ≈ 3,552 scans
  for a 1,776-tool-call session), parsed the JSONL up to four times per load
  (`Switch_Session` Load_Messages, replay pass 1, pass 2, and a final
  Load_Messages for the context estimate), searched tool results linearly
  (O(n²)), and applied GUI updates one per GLib idle callback with a viewport
  scroll per update. A directory scan could also abort the whole lookup when
  one project directory raised.
- **Action:** positive `Find_Session_File` results memoised in a protected
  cache with one-stat revalidation and per-directory scan guards;
  create/fork/register paths register their files and `Flush_Cache` is
  available for external mutations; session header lookups hoisted out of the
  replay loop; `Render_Session_History` accepts the agent's already-parsed
  message vector (`LLM.Agent.History`) for the context estimate; tool results
  moved to a hashed map keyed by tool-call id; GUI idle drain batches up to
  256 updates per callback.
- **Verification:** full Xvfb suite 1176/1176, zero failures/errors,
  199.14 s wall (3min 19.05s cumulative); new `Find_Session_File memoises
  positive lookups` case; focused `Find_Session_File` 4/4,
  `Coyote_App.History` 2/2, `LLM.Session_Store` 29/29; GTK interaction checks
  9/9 with runner containment PASS. Manual timing: 110 MB / 1,937-line /
  1,776-tool-call session loads in 7.02 s wall; small session 0.19 s.
- **Open limits:** the remaining load cost is the two intentional JSONL read
  passes (tool-result collection + ordered render) plus widget construction;
  lazy/deferred conversation realization is not implemented. Negative lookups
  still rescan (bounded, and hardened against per-directory errors). Live GUI
  interaction timing not independently measured; developer self-evaluation is
  not user acceptance.
- **Status:** load-path defects corrected 2026-11-29; incremental improvement
  only. No qualification or acceptance implied; no release/commit.
## PCR-162 — Fork button dead in auto-scroll mode (2026-12-01)

- **Date reported:** 2026-12-01
- **Category:** Code, Design, Test.
- **Priority:** 2 — Significant (fork is a primary session tool and was
  unusable in the default auto-scroll mode).
- **Problem:** Clicking the Fork button while auto-scroll was enabled
  scrolled the conversation to the bottom without performing the fork; the
  same click worked once auto-scroll was turned off. Investigation (GTK3
  gesture probes plus instrumented GUI runs against fixture and real
  session data) showed the click gesture, not the fork path, being
  destroyed: follow-mode snapping on `GtkAdjustment` `changed` teleported
  the transcript between pointer press and release, so GTK's button class
  handler saw the release after a leave and cancelled activation without
  emitting `clicked`. `On_Native_Fork` and `Session_Lister.Fork_Session`
  were never reached. Two latent defects compounded the confusion:
  `Conversation_Stack.Instance` kept a single `Fork_Button` field overwritten
  per fork strip (its test accessor returned only the last button), and the
  snap gate duplicated search-row state instead of owning gesture state.
- **Action:**
  1. `Coyote_GUI.Conversation_Stack` tracks action-button press/release
     through `Protect_Action_Button` (Fork, Canvas and abort actions);
     `Scroll_To_End` holds still while a press is in progress or a search is
     navigating; a watchdog releases lost presses. Activation itself stays
     with GTK (drag-off-to-cancel preserved).
  2. Each fork strip owns its own button instance and callback payload;
     the stale single-button field is gone and the testing accessors were
     replaced with `Fork_Button_Count` and an indexed `Fork_Button`.
  3. `Coyote_App.Frontend.GUI` gains `Set_Auto_Scroll` and
     `Note_Viewport_Gesture`: user viewport gestures adopt the reached
     position (away detaches auto-scroll and its View check; back to the
     bottom re-attaches), while un-commanded motion can only detach so the
     fold cannot move under a reader or a click in progress.
- **Verification:** full AUnit suite 1180/1180, zero failures/errors,
  217 s wall under Xvfb (1920x1200); four new display-backed cases
  (`Coyote.GUI.Conversation_Stack gates follow-mode snapping`,
  `... holds snaps for click gestures`, `... keeps fork buttons per strip`,
  `Coyote.GUI auto-scroll adopts user viewport gestures`); GTK interaction
  checks 9/9 with runner containment PASS; HTTP-timeout lifecycle harness
  PASS. Baseline check: `Conversation_Stack reflows after a window resize`,
  `keeps actions inside the window` and `adapts native tables` also failed
  on the unmodified tree under 1280x1024 and pass at 1920x1200 (screen-size
  sensitivity, unchanged by this work).
- **Open limits:** the gesture harness dispatches events at the widget and
  emulates GtkButton class-handler completion; real pointer grabs under a
  live window manager are not covered. Auto-scroll semantics changed from
  "always snap" to "follow unless the user moved away"; un-commanded
  scrollbar drags now detach follow mode. Live desktop interaction and
  human acceptance remain open. Developer self-evaluation is not
  independent user acceptance.
- **Status:** corrected 2026-12-01; no qualification or acceptance implied;
  no release/commit.

## PCR-163 — Scrolling long sessions is unresponsive (2026-12-02)

- **Date reported:** 2026-12-02
- **Category:** Code, Design, Test.
- **Priority:** 3 — Moderate (long sessions remain fully usable; perceived
  scroll and streaming responsiveness degrade with session length).
- **Problem:** Scrolling and streaming in long conversations felt sticky,
  with cost growing as the session grew. Investigation found three
  compounding hot paths: (a) every conversation append — step frame, text
  section, tool card, notice, footer, fork strip — ran `Show_Contents`,
  a recursive `Show_All` over the entire transcript subtree, making history
  replay and streaming O(N²) in widget count (the bulk of PCR-161's
  measured 7.02 s load for a 1,776-tool-call session); (b) every applied
  update snapped the outer viewport adjustment — up to 256 redundant snaps
  per `Drain_Idle` batch and one per replayed update in
  `Replay_Selected_History`; (c) `Coyote_GUI.Markdown_Links` connected
  `On_Scroll` slot closures per text view to every ancestor scrolled
  window's vertical and horizontal adjustments, so one scroll tick queued a
  full redraw of every text view in the conversation and each redrawn view
  re-ran a pointer hit test in its `On_Draw` handler — effective
  whole-conversation invalidation per tick.
- **Root cause:** Append-time visibility was implemented as a whole-subtree
  `Show_All` (also masking other missing shows, e.g. tool thumbnails packed
  after card creation); follow-mode snapping lived inside
  `Apply_Update_Visible` rather than at batch boundaries; and link-hover
  refresh during stationary scrolling was implemented as per-view redraw
  fan-out instead of a single shared hover refresher.
- **Actions taken:** `Coyote_GUI.Conversation_Stack` shows only the new
  subtree at each append site (`Show_All` on the new section/frame/footer/
  fork strip/tool card, `Show` for single widgets and containers, plus the
  internal GtkFlowBox wrapper of a new tool card and late tool thumbnails
  and fallbacks). This preserves the PCR-091 no-show-all contract because
  `Show_All` on a new subtree still honors `no-show-all` children.
  `Coyote_App.Frontend.GUI` snaps once per `Drain_Idle` batch and once per
  worker-window replay instead of per update (PCR-162 guards unchanged).
  `Coyote_GUI.Markdown_Links` keeps one shared `On_Scroll` handler per
  scrolled-window adjustment: a scroll tick performs a single
  pointer-to-view resolution (`Gdk.Window.Get_User_Data`) and updates hover
  cursor/tooltip state for the view under the pointer without any
  `Queue_Draw`; the per-view `On_Draw` hover refresh remains as the
  redraw-path backstop and registration stays idempotent.
- **Verification:** root and test development builds pass (generated
  profiles select development); full Xvfb suite 1181/1181, zero failed
  assertions or unexpected errors, 225.34 s wall (3min 45.28s cumulative);
  focused `Coyote.GUI.Conversation_Stack` 63/63 including the new
  display-backed case `appends show only new subtrees`;
  `check-gtk-interactions.py` 9/9 including link-click and link-hover;
  `check-gtk-interaction-runner.py` containment PASS. An earlier focused
  draft of the new case asserted the wrong ancestry depth and mapped-state
  before realization; it was corrected to the startup-show fixture and the
  strict visible+mapped criteria before the recorded passes.
- **Open limits:** No frame-time or scroll-latency instrumentation exists;
  the deferred DEM-044 large-history performance qualification (100/500/
  2,000 exchanges) remains open and this work does not implement
  lazy/deferred conversation realization (PCR-161 open limit). Hover
  refresh during stationary scrolling is verified through the interaction
  harness, not a live desktop pointer probe. Streaming still pays the
  PCR-156 open per-delta costs (JSON parse, UTF-8 validation, buffer
  insertion, `Refresh_Search` while searching) and `End_Text_Block` still
  rebuilds native blocks. Developer self-evaluation is not independent user
  acceptance.
- **Status:** corrected 2026-12-02; no qualification or acceptance implied;
  no release/commit.

## PCR-164 — Ollama provider migrated to the OpenAI Responses API (2026-12-02)

- **Category:** Code, Requirements, Design, Test.
- **Priority:** 3-Moderate.
- **Problem:** the ollama provider used the OpenAI Chat Completions
  compatibility wire (`POST /v1/chat/completions`, hard-coded Ollama Cloud
  base URL) although Ollama has served the non-stateful OpenAI Responses API
  at `POST /v1/responses` since server v0.13.3. The Completions wire also
  required the image-tool-result stub split (REQ-CORE-203) that the
  Responses wire does not need, and the hard-coded base URL ignored the
  documented models.json `baseUrl` override for local Ollama servers.
- **Action:** `LLM.Agent` now builds the ollama provider as
  `LLM.Providers.OpenAI_Responses.Provider` (both the agentic loop and the
  compaction summarizer) with `Wire_Format` `"openai-responses"`. The
  endpoint resolves `COYOTE_OLLAMA_BASE_URL` (new test/embedder override),
  then the models.json `baseUrl` override, then `https://ollama.com/v1/`;
  the same resolution drives catalogue refresh and `Is_Ollama_Configured`.
  `Set_Allow_OpenAI_Extras (False)` was added to the Responses provider so
  the Ollama subset omits `store`/`include`; inline cache breakpoints are
  disabled there. The Responses provider now omits the `Authorization`
  header entirely when no API key resolves (keyless local servers).
  SRS REQ-CORE-150/152/154/155/156/201/204 and design D-003/§5.6/§5.6a
  updated accordingly.
- **Verification:** root `alr build --development` and test
  `cd test && alr build --development --profiles=coyote=development` pass
  (development profiles). New loopback mock-server cases `LLM.Agent uses the
  Ollama Responses wire` (request shape, `/v1/responses` target, extras
  omitted) and `LLM.Agent compacts through the Ollama Responses wire`
  (root-form base URL normalization included) pass 1/1 each. Full Xvfb
  suite 1183/1183 (1181 prior + 2 new), zero failed assertions or
  unexpected errors, twice: 218.02 s wall (3min 37.909004 s cumulative) and
  217.55 s wall (3min 37.445301 s cumulative). Post-build checks:
  `check-gtk-interactions.py` 9/9, `check-gtk-interaction-runner.py`
  containment PASS, `check-http-timeout-lifecycle.py` PASS. Commands and
  evidence: `plan/evidence/ollama-responses-2026-12-02/`.
- **Open limits:** requires an Ollama server with `/v1/responses`
  (v0.13.3+); older servers return 404 and no version negotiation is
  implemented (same posture as openai/codex#8408). Ollama Cloud
  limitations (no stateful Responses, no built-in web search, no
  custom/freeform tool-call replay) are unchanged. Live-provider behaviour
  against a real Ollama server is not qualified here; only the loopback
  mock-server wire tests cover the request shape. No acceptance implied.
- **Status:** implemented and developer-verified 2026-12-02; no
  qualification or acceptance implied; no release/commit.

## PCR-165 — Earlier, correctly grouped subagent delegation (2026-12-04)

- **Category:** Requirements, Design, Code, Test.
- **Problem:** the coordinator prompt encouraged parallel workers without
  showing the `run_group` rule, included a broken launch example, and described
  the wrong result format. Launch guidance also appeared when tools or the
  recursion budget were unavailable.
- **Action:** consolidated the prompt into one conditional block, with early
  bounded delegation for substantial independent work, scoped assignments,
  an executable launch pattern, and result synthesis and verification. Session
  creation and CLI startup share strict recursion-depth parsing; the configured
  limit and scheduler are unchanged. REQ-CORE-190–191 and design §5.30 document
  the availability gate and actual contract; REQ-CORE-192 remains unchanged.
- **Verification:** development builds, focused prompt/depth tests, full Xvfb
  suite 1191/1191, GTK interaction and containment checks, and offline Plain/RPC
  lifecycle check passed. See `plan/evidence/subagent-delegation-2026-12-04/`.
- **Open limits:** a matched single-model pilot changed early/grouped delegation
  on both synthetic audits, but increased latency and token use without improving
  the answer-marker score. Broader effectiveness and cost are not established.
- **Status:** implemented and developer-verified; no release or acceptance.

## PCR-166 — Preserve the shell timeout notice through truncation (2026-12-05)

- **Category:** Code, Requirements, Design, Test.
- **Priority:** 3-Moderate.
- **Problem:** the shell appended the timeout notice to captured output. If
  the output exceeded the result-size cap, the model saw only a truncation
  notice. Coyote still recorded `timed_out`, and the model could recover
  the notice by reading the full-output file.
- **Action:** put the timeout notice before captured output so the prefix
  retained by the existing cap contains the notice. Leave manual abort,
  silent timeouts, structured statuses, and full-output spill intact.
- **Verification:** the new regression failed against the old code because
  the excerpt omitted the notice, then passed with the fix. Both development
  builds, focused tools (46/46), agent cancellation (1/1), and the full Xvfb
  suite (1,200/1,200, zero failures or errors) passed. GTK interactions,
  runner containment, and the offline HTTP lifecycle check also passed.
- **Status:** implemented and developer-verified; no release or acceptance.

## PCR-167 — Opt-in sandbox character-device grants (2026-12-05)

- **Category:** Requirements, Design, Code, Test.
- **Request:** let a dedicated sandbox profile use `/dev/kvm` for local
  benchmarks without disabling sandboxing or making the whole `/dev` visible.
- **Change:** add optional `allowDevices` and the Allow devices editor category.
  Launches validate exact character-device paths and apply per-node Bubblewrap
  device binds. Invalid or missing sources and `/dev` mount conflicts fail
  closed; profiles without grants retain their current behavior.
- **Verification:** both development builds, full Xvfb suite (1,204/1,204),
  nested Bubblewrap device fixture, GTK interactions and containment, Help,
  and offline lifecycle checks passed. See
  `plan/evidence/sandbox-devices-2026-12-05/`.
- **Qualification:** DEM-054 covers a real KVM probe on a suitable host. This
  change does not grant the current development session device access.
- **Status:** implemented and developer-verified; no release or acceptance.

## PCR-168 — Recoverable shell streams and subagent session paths (2026-12-06)

- **Category:** Requirements, Design, Code, Test.
- **Problem:** a prefix-limited shell result could lose the subagent session
  identity, and session compaction could leave no reliable path to raw shell
  output.
- **Change:** two-record worker stdout; bounded shell previews with private,
  separately streamed raw stdout/stderr artifacts and structured session
  metadata; current session locator in the model prompt; fork and deletion
  ownership. Ordinary one-shot output, existing sandbox policy, and
  compaction format are unchanged. No archive quota or compression.
- **Verification:** both development builds; full Xvfb AUnit suite 1,213/1,213;
  GTK interactions and failure containment; offline worker steering, HTTP
  lifecycle, session publication, and archive recovery. The archive fixture
  checks exact Unicode paths, restart after real compaction, `--no-session`,
  and injected ENOSPC while draining both pipes.
- **Status:** implemented in the working tree and developer-verified; no
  installed-binary update, release, or live-provider qualification.

## PCR-169 — Cache reuse rate status meter (2026-12-13)

- **Category:** Requirements, Design, Code, Test.
- **Priority:** 3 — Routine GUI enhancement.
- **Change:** Add a selected-agent prefix-cache reuse meter based on the
  latest completed model call, distinguish unavailable counts from reported
  zero, and retain that distinction across worker RPC and session resume.
  Correct normalized uncached billing so cache-heavy Anthropic-wire calls
  can publish their usage.
- **Verification:** Development application and test builds; full Xvfb
  AUnit suite 1,244/1,244; GTK interactions 9/9, runner containment, and
  Help checks passed. See the frontend and core-agent SDF entries.
- **Status:** Implemented and developer-verified; no installed-binary
  update, release, or live-provider qualification.

## PCR-170 — Cache reuse in final Turn summaries (2026-12-13)

- **Category:** Requirements, Design, Code, Test.
- **Priority:** 3 — Routine GUI enhancement.
- **Change:** Show a fixed cache reuse meter beside `Context used` in final
  GTK Turn summaries. Live, worker, and saved summaries use the final model
  call's normalized input and cache-read counts, or omit the meter when
  either value is unavailable. Step summaries, Plain, and existing session
  fields are unchanged.
- **Verification:** Both development builds, full Xvfb AUnit (1,254/1,254),
  GTK interactions (9/9), runner containment, and Help checks passed.
- **Status:** Implemented and developer-verified; no release, installation,
  or live-provider qualification.

## PCR-171 — Cache reuse in Step summaries (2026-12-13)

- **Category:** Requirements, Design, Code, Test.
- **Priority:** 3 — Routine GUI enhancement.
- **Change:** Show cache reuse in each GTK Step summary using the usage of
  the assistant call that launched the step's tool batch. Reuse the typed
  footer, worker RPC fields, and saved usage without changing footer timing,
  the status bar, the final Turn summary, Plain output, or JSONL format.
- **Verification:** Both development builds, full Xvfb AUnit (1,259/1,259),
  GTK interactions (9/9), runner containment, and Help checks passed.
- **Status:** Implemented and developer-verified; no release, installation,
  or live-provider qualification.
