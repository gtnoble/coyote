# PCR-155 — Provider credential state and API-key entry — evidence (2026-11-28)

Developer verification evidence for the Providers window rework and stored
API-key support. This is scoped developer verification only — no live-provider
qualification, no interactive-GUI acceptance, and no independent acceptance.

## Commands

Root development build and test development build (both `development` profile):

    alr build --development
    cd test && alr build --development --profiles=coyote=development

Full AUnit suite under Xvfb (run from `test/`):

    /usr/bin/time -f 'wall=%e user=%U sys=%S exit=%x' xvfb-run -a ./bin/coyote_test

Focused AUnit families (run from `test/`):

    xvfb-run -a ./bin/coyote_test providers
    xvfb-run -a ./bin/coyote_test LLM.Auth
    xvfb-run -a ./bin/coyote_test LLM.Settings
    xvfb-run -a ./bin/coyote_test Coyote.App.Utils

Post-build checks (run from the repository root):

    python3 test/tools/check-gtk-interactions.py
    python3 test/tools/check-gtk-interaction-runner.py
    python3 test/tools/check-http-timeout-lifecycle.py

## Results

| Check | Result |
|---|---|
| Root development build | pass |
| Test development build | pass |
| Full Xvfb AUnit suite | 1167/1167, 0 failed assertions, 0 unexpected errors, 198.644444 s cumulative |
| Focused `providers` (window) | 3/3 |
| Focused `LLM.Auth` (incl. 2 new stored-key cases) | 39/39 |
| Focused `LLM.Settings` (incl. stored-key precedence) | 18/18 |
| Focused `Coyote.App.Utils` (key masking/labels) | 5/5 |
| GTK interaction matrix | 9/9 |
| GTK interaction runner containment | PASS (abnormal exit/timeout containment, continuation, private logs, invalid arguments) |
| HTTP-timeout lifecycle check | PASS (loopback-only, offline fixture) |

## Logs

- `full-suite.log` — complete suite output and timing.
- `focused-providers.log`, `focused-auth.log`, `focused-settings.log`,
  `focused-labels.log` — focused family outputs.
- `gtk-interactions.log`, `gtk-interaction-runner.log`,
  `http-timeout-lifecycle.log` — post-build check outputs.

## Limits

The suite's display-backed Providers-window cases run under Xvfb and cover
window creation, row/column structure, and the pure key-action label policy.
The modal key-entry dialog, actual key storage through the GTK button path,
masked key rendering, and the catalogue-refresh enqueue were exercised only
by headless units and developer inspection; no human interactive acceptance
was performed. Live provider requests with stored keys were not made.
