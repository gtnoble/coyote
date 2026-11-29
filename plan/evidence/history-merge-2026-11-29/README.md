# PCR-156 evidence — retained-history streaming merge (2026-11-29)

## Change under test

`Retain_Update` in `src/coyote_app-frontend-gui.adb`:

- per-agent history vector mutated in place via `Update_Element`
  (no `History_Entry`/vector deep copy per fragment);
- adjacent `Append_Text`/`Append_Thinking` fragments merge into one
  retained run of at most `Max_Merged_Text` (4096) characters.

New regression: `Test_History_Merges_Streaming_Fragments`
(`test/src/coyote_app_frontend_gui_tests.adb`), display-backed.

## Commands

Development builds (both pass):

    alr build --development
    cd test && alr build --development --profiles=coyote=development

Focused new case (pass 1/1):

    cd test && xvfb-run -a ./bin/coyote_test "Coyote.GUI history"

Full suite under Xvfb (pass 1168/1168, 203.317743 s cumulative):

    cd test && /usr/bin/time -f 'wall=%e user=%U sys=%S exit=%x' \
      xvfb-run -a ./bin/coyote_test

Log: `full-suite-xvfb.log` (1168 tests, 0 failed assertions,
0 unexpected errors).

Focused log: `focused-merge-test.log`.

GTK interaction checks (after development build):

    python3 test/tools/check-gtk-interactions.py      # 9/9
    python3 test/tools/check-gtk-interaction-runner.py # containment PASS

Neighboring display-geometry cases rerun isolated under Xvfb, all pass:
Canvas whole response import, Canvas typed attachments, Conversation_Stack
adapts native tables, Conversation_Stack reflows after a window resize,
tool detail stable layout and snapshots.

## Baseline note

A pre-change full run on the real display (`:0`, not the Xvfb protocol)
fails exactly those five display-geometry assertions (window allocation
1916 px instead of test-requested sizes). They pass under Xvfb and are
unrelated to the retained-history change.

## Scope

This evidence covers only the retained-history quadratic-copy fix
(analysis item 4). The remaining per-fragment stream costs (JSON parse per
SSE event, repeated string copies and UTF-8 validation, per-delta GTK
buffer insert and `Scroll_To_End`, per-delta `Refresh_Search`, one-update
per idle drain) are open. No performance qualification, live-provider test,
or human acceptance is implied.
