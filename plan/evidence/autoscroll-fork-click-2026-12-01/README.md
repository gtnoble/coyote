# PCR-162 evidence — Fork click under auto-scroll (2026-12-01)

Scoped developer verification of the follow-mode click-protection fix and
per-strip Fork buttons. Not qualification, parity, or acceptance.

## Environment

- GNAT/GNATCOLL/GtkAda (GTK3) development profile build (`alr build --development`).
- Xvfb `-screen 0 1920x1200x24`; AUnit `coyote_test` with display-backed cases.

## Commands and results

1. `alr build --development` — passed (development profile).
2. `cd test && alr build --development --profiles=coyote=development` — passed.
3. Focused new cases (all passed):
   - `Coyote.GUI.Conversation_Stack gates follow-mode snapping`
   - `Coyote.GUI.Conversation_Stack holds snaps for click gestures`
   - `Coyote.GUI.Conversation_Stack keeps fork buttons per strip`
   - `Coyote.GUI auto-scroll adopts user viewport gestures`
   - `Coyote.GUI.Conversation_Stack uses native footer status row` (existing
     case retained, 1/1).
4. `cd test && xvfb-run -a --server-args="-screen 0 1920x1200x24" ./bin/coyote_test`
   — full suite 1180/1180, zero failed assertions, zero unexpected errors,
   217.18 s wall (3min 37.13 s cumulative), exit 0.
5. `python3 test/tools/check-gtk-interactions.py` — 9/9 PASS.
6. `python3 test/tools/check-gtk-interaction-runner.py` — containment PASS
   (expected 7/9 injected-failure summary asserted).
7. `python3 test/tools/check-http-timeout-lifecycle.py` — PASS (4+4 stalled
   requests, ZERO-disable delayed success).

## Baseline (unmodified tree) screen-size sensitivity

On the unmodified tree (git stash baseline), `Conversation_Stack reflows
after a window resize`, `keeps actions inside the window`, and `adapts
native tables` fail under a 1280x1024 Xvfb screen and pass at 1920x1200.
This is unchanged by PCR-162 work; all runs above used 1920x1200.

## Open limits

- The gesture test harness dispatches events at the widget and emulates
  GtkButton class-handler completion (press->release click, leave+release
  drag-off cancel, broken-grab release). Real pointer grabs under a live
  window manager are not covered.
- Auto-scroll semantics changed: user viewport gestures adopt the reached
  position (away from bottom detaches auto-scroll + View check; back to
  bottom re-attaches); un-commanded motion (e.g. scrollbar drag) can only
  detach. Live desktop interaction and human acceptance remain open.
