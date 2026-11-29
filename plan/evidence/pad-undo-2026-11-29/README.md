# PCR-157 evidence — tablet pad Undo in the Canvas (2026-11-29)

## Change under test

`src/coyote_gui/coyote_gui-canvas.adb`:

- shared `Intuos_Pad_Button (Event, Button)` recognizer (tablet-pad
  source, non-master device, Wacom `056a` vendor and
  `0376/0377/03c5/03c6` model IDs) behind `Intuos_Pan_Button` (8) and
  the new `Intuos_Undo_Button` (3);
- `Pad_Undo` applies exactly one Edit → Undo of the active working copy
  when there is an undoable edit and no live pointer/finger gesture,
  pan, pending crop, Crop tool selection, Click for Help, or suspension;
- `On_Press`/`On_Release` consume pad-button-3 deliveries, acting only
  on real presses (click echoes cannot repeat).

New regression: `Test_Canvas_Pad_Undo`
(`test/src/coyote_app_frontend_gui_tests.adb`), display-backed with
synthetic pad devices (matching pad, foreign vendor pad, ordinary
mouse), covering one-press/one-undo, empty-stack no-op, echo
non-repetition, live-stroke inertness, pan recognition after the
refactor, pending-crop inertness (crop geometry and undo state
unchanged), Crop-tool inertness with the edit surviving, and focus
stability. Registered as `Coyote.GUI Canvas pad undo`.

## Device mapping

`pad-mapping.txt` records the live standard CTL-4100WL X11 mapping:
pad actions `button +1/+2/+3/+8` for the four top ExpressKeys A B C D
(left to right per libwacom `intuos-s-p3-wl.tablet`), so the
second-from-right key (C) is X11 button 3. Button 8 remains
hold-to-pan (PCR-139) and pen-side button 2/3 zoom is unchanged.

## Commands

Development builds (both pass):

    alr build --development
    cd test && alr build --development --profiles=coyote=development

Focused new case (pass 1/1): `focused-pad-undo.log`

    cd test && xvfb-run -a ./bin/coyote_test "Coyote.GUI Canvas pad undo"

Full suite under Xvfb (pass 1169/1169, 229.261978 s cumulative,
wall 209.38 s): `full-suite-xvfb.log`

    cd test && /usr/bin/time -f 'wall=%e user=%U sys=%S exit=%x' \
      xvfb-run -a ./bin/coyote_test

GTK interaction checks (after development build): 9/9 pass and runner
containment PASS — `gtk-interactions.log` holds the source check; the
runner check passed on the same build.

    python3 test/tools/check-gtk-interactions.py
    python3 test/tools/check-gtk-interaction-runner.py

Help checks: `xvfb-run -a sh test/check-help.sh` — Help AUnit 2/2,
Mallard validation/links and CLI checks pass.

## Scope

Synthetic GTK pad events on Xvfb are developer evidence only. The
physical CTL-4100WL press gesture, other tablet models, non-standard
driver mappings, and Wayland remain unqualified. No acceptance or
release qualification is implied.
