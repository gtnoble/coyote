# PCR-160 — Stop during thinking: developer verification evidence (2026-11-29)

Scope: cooperative-abort stream-block closure (`LLM.Providers.*`,
`LLM.Agent`) and the immediate GTK Stop response
(`Coyote_App.Frontend.GUI.Request_Stop`, `Stop_Pending` suppression).
Scoped developer evidence only; no live-provider, installed-binary, release,
or acceptance activity.

## Commands

```sh
alr build --development
cd test && alr build --development --profiles=coyote=development
./bin/coyote_test "LLM.Agent abort during provider thinking closes the block"
./bin/coyote_test "LLM.Agent cancels"          # 5/5
./bin/coyote_test "LLM.Agent rolls back"       # 4/4
./bin/coyote_test "LLM.Agent Request_Abort while paused exits with Was_Aborted"
xvfb-run -a ./bin/coyote_test "Coyote.GUI stop during thinking ends the stream at once"
xvfb-run -a ./bin/coyote_test "Coyote.GUI history merges streaming fragments"
xvfb-run -a ./bin/coyote_test                  # full suite, see full-suite.log
cd .. && python3 test/tools/check-gtk-interactions.py
python3 test/tools/check-gtk-interaction-runner.py
```

## Results

- Both development builds pass with existing warnings.
- New cases 2/2: `LLM.Agent abort during provider thinking closes the block`
  (deterministic abort from the first thinking delta of a two-delta mock
  reasoning stream; asserts `Thinking_End`, `Was_Aborted=True`, no early
  `Message_End`, prompt-plus-partial-reply persistence) and the display-backed
  `Coyote.GUI stop during thinking ends the stream at once` (immediate
  "stopping" status and closed step, suppressed trailing thinking deltas and
  finalizers, normal delivery restored at turn end).
- Neighboring regression groups pass: `LLM.Agent cancels` 5/5,
  `LLM.Agent rolls back` 4/4, `LLM.Agent Request_Abort while paused` 1/1,
  `Coyote.GUI history merges streaming fragments` 1/1.
- Full Xvfb suite (captured in `full-suite.log`): 1175/1175, zero failed
  assertions or unexpected errors, 200.578313 s cumulative (wall 200.67 s).
- GTK interaction checks 9/9; interaction runner self-test containment PASS.

## Limits

Abort remains cooperative at the HTTP layer (next SSE event or libcurl
transfer-info poll); request-body building, catalogue/auth HTTP calls, and
cmark/renderer work do not observe the abort flag. The PCR-156
one-update-per-idle queue drain and per-delta render costs are unchanged.
Developer self-review is not independent user acceptance.
