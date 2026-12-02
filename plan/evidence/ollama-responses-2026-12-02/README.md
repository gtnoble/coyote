# Ollama Responses-API migration (PCR-164) — developer verification 2026-12-02

Scope: ollama provider switched from the Chat Completions compatibility wire
to the non-stateful OpenAI Responses wire (`POST /v1/responses`). Developer
self-evaluation only; not qualification or acceptance.

## Commands and results

Root development build:

    alr build --development
    # Success: Build finished successfully (development profile)

Test development build:

    cd test && alr build --development --profiles=coyote=development
    # Success: Build finished successfully (development profile)

Focused new wire cases (loopback mock server, ports 19124/19125):

    cd test && ./bin/coyote_test "LLM.Agent uses the Ollama"
    # 1/1, 0 failed assertions, 0 unexpected errors (0.150435 s)
    cd test && ./bin/coyote_test "LLM.Agent compacts through the Ollama"
    # 1/1, 0 failed assertions, 0 unexpected errors (0.168231 s)

Full AUnit suite under Xvfb (run 1, before base-URL normalization):

    cd test && /usr/bin/time -f 'wall=%e user=%U sys=%S exit=%x' \
      xvfb-run -a ./bin/coyote_test
    # 1183/1183, 0 failed assertions, 0 unexpected errors,
    # 3min 37.909004 s cumulative; wall=218.02 exit=0

Full AUnit suite under Xvfb (run 2, final snapshot):

    # 1183/1183, 0 failed assertions, 0 unexpected errors,
    # 3min 37.445301 s cumulative; wall=217.55 exit=0

Post-build tooling checks:

    python3 test/tools/check-gtk-interactions.py        # 9/9 passed
    python3 test/tools/check-gtk-interaction-runner.py  # containment PASS
    python3 test/tools/check-http-timeout-lifecycle.py  # PASS (offline)

## What the new cases pin

- Requests go to `POST {base}/v1/responses`, never `/chat/completions`.
- Request body uses the Responses wire: `input` items (message/user),
  `instructions`, `max_output_tokens`, flat Responses tool shape
  (`type: function`, `parameters`, no nested `function` object).
- The Ollama subset omits `store` and `include`; inline cache breakpoints
  are disabled.
- Base-URL resolution accepts an API root (`http://127.0.0.1:PORT`) as well
  as a `/v1` base; the compaction case uses the root form.
- Compaction summarisation for ollama sessions uses the same wire and
  endpoint as ordinary turns.

## Open limits

- Requires an Ollama server exposing `/v1/responses` (v0.13.3+); no version
  negotiation or Completions fallback is implemented.
- Ollama Cloud limitations stand (no stateful Responses, no built-in web
  search through `/v1/responses`, no custom/freeform tool-call replay).
- No live Ollama server was exercised; only loopback mock-server wire tests
  cover the request/response shape. Developer self-evaluation is not
  independent user acceptance.
