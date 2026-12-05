# Coordinator subagent delegation (PCR-165) — 2026-12-04

Developer verification, not product acceptance.

## Regression checks

- Root: `alr build --development` passed.
- Test crate: `alr build --development --profiles=coyote=development` passed.
- Focused: `LLM.System_Prompt` 34/34; six `LLM.Agent.Create` prompt
  cases cover absent depth, limit zero, at the cap, nesting below the cap,
  no tools, and invalid depth (nondecimal and empty).
- Full suite (`cd test && xvfb-run -a ./bin/coyote_test`): 1191/1191,
  zero failed assertions or unexpected errors, 208.79 s wall.
- `python3 test/tools/check-gtk-interactions.py`: 9/9.
- `python3 test/tools/check-gtk-interaction-runner.py`: PASS; injected
  abnormal exit and timeout were contained.
- `python3 test/tools/check-http-timeout-lifecycle.py`: PASS when run
  separately with sufficient time; offline Plain/RPC timeout and zero-disable
  lifecycle. The first combined invocation's outer timeout was too short.

## Matched prompt pilot

One run per variant and task. Both variants used the same newly built
`bin/coyote`, with separate temporary install prefixes containing either
`HEAD:share/coyote/system-prompt.md` or the revised template. Each run used
an isolated synthetic project and HOME, Plain one-shot mode, the same Ollama
`mimo-v2.6-pro` coordinator and worker, low thinking, no auto-compaction, and
`maxRecursionDepth=1`. The two variants for each task ran concurrently.

| Task | Template | First batch delegated | Workers launched | Parallel multi-worker batches | Expected answer markers | Wall (s) | Input tokens | Output tokens | Cache-read tokens |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Product/price and route/owner audits | Before | No | 0 | 0/0 | 4/4 | 14.00 | 12,163 | 1,790 | 10,496 |
| Product/price and route/owner audits | After | Yes | 2 | 1/1 | 4/4 | 27.33 | 67,839 | 5,029 | 53,376 |
| Coverage and documented-default audits | Before | No | 0 | 0/0 | 4/4 | 9.80 | 12,011 | 1,354 | 10,496 |
| Coverage and documented-default audits | After | Yes | 2 | 1/1 | 4/4 | 17.36 | 49,568 | 3,121 | 38,784 |
| Single default lookup | Before | No | 0 | 0/0 | 1/1 | 1.98 | 7,020 | 59 | 6,016 |
| Single default lookup | After | No | 0 | 0/0 | 1/1 | 2.13 | 6,944 | 121 | 5,888 |

Parallel batches are classified from stored `run_group` arguments, not measured
child start times. Tokens are recorded usage summed across coordinator and child
assistant messages, not a cost estimate. Answer markers are string matches:
`widget-c`, `widget-d`, `/archive`, `/debug`; `erase_history`, `MAX_QUEUE`,
`30`, `60`; and `30` for the lookup. They are not a full correctness or citation
review. The revised prompt changed delegation behavior without improving marker
coverage on these fixtures, and increased latency and tokens on both delegated
cases. Two single-run synthetic audits do not establish a production benefit.
This same-model pilot did not test the intended cost substitution. Compare
coordinator-only work with delegation to a cheaper user-configured worker
on representative tasks. Use billed cost where available, or price the
coordinator and workers separately with their applicable rates and cache
pricing. Evaluate cost at comparable correctness and evidence quality; track
latency and token counts separately rather than using them as cost proxies.
