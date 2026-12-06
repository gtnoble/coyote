# Component Development Log — Providers and HTTP

**Components:** `LLM.Providers.*`, `LLM.HTTP`, `LLM.HTTP.Curl_Binding`,
`LLM.SSE`, `LLM.Auth`, `LLM.Auth.GitHub_Copilot`, `LLM.Auth.Codex`,
`LLM.Auth.Codex.Login`, `LLM.Model_Registry`,
`LLM.Settings`, `LLM.Tools`, `LLM.Tools.Shell`, `LLM.Tools.Temp_File`

**Source files:** `src/llm/llm-providers-*.ads/.adb`, `src/llm/llm-http*.ads/.adb`,
`src/llm/llm-sse.*`, `src/llm/llm-auth*.ads/.adb`,
`src/llm/llm-model_registry.*`, `src/llm/llm-settings.*`,
`src/llm/llm-tools*.ads/.adb`

---

## 2026-11-07 — Restore settings-to-HTTP wiring (PCR-126)

`LLM.Agent.Create` now applies `httpLowSpeedTimeSeconds` before catalogue
refresh for all frontends. This corrects an unapplied policy, not a new curl
mechanism: the internal default was zero despite a settings default of 30.
Each request snapshots the protected process-wide value. Preferences remain
new-session defaults; existing requests and children are not reconfigured.

The one-byte-per-second threshold, 0–300-second setting and zero-disable
behavior are unchanged. Curl code 28 uses the existing four-attempt retry
policy with 2/4/8-second backoffs; cancellation stays non-retryable. There is
no total streaming deadline or semantic-progress watchdog. HTTP callbacks
run synchronously, so this policy cannot preempt a blocked application callback.

Five new agent cases and the offline Plain/RPC lifecycle harness pass; the
full Xvfb suite passes 1068/1068, zero failures/errors, 138.877699 s cumulative.
The lifecycle harness also exposed and now checks the unstarted Plain control
monitor's shutdown correction. See
[retained evidence](../plan/evidence/http-timeout-2026-11-07/README.md).
No live-provider or interactive GUI qualification, installation, or release
was performed. Developer/agent review is not independent user acceptance.

## Design Rationale

### AUnit provider-suite hierarchy (2026-09-05)

Provider and agent test callers now live in package-scoped leaf suites under
`Test_LLM_Suite`, rather than in one flat root registration body. The LLM
domain preserves 295 registrations and remains the dominant measured local
group at approximately 28–29 seconds; a historical full 919-test checkpoint
completed in 34.3 seconds with local fixtures and guarded external tests disabled.
The current full-suite baseline is recorded in the active qualification entry.

### OpenAI Responses sibling adapter (2026-08-15, PCR-059)

Approach A: add `LLM.Providers.OpenAI_Responses` as a sibling of
`OpenAI_Completions`. Completions stays the compatibility wire for Copilot,
OpenCode Go, and Ollama. Native `"openai"` and OpenRouter move to Responses.

Key implementation notes (do not rediscover these from the spec):

- Endpoint `POST {base}/responses`. Auth unchanged (Bearer).
- Request: `input[]` + `instructions` + flat tools + `max_output_tokens`.
  Never `messages`, never nested `{type:function, function:{…}}`.
- Never send `store: true` or `previous_response_id`. OpenRouter is
  stateless and returns 400 if either is set. Coyote owns history in JSONL.
- SSE: dispatch on `type`. No `[DONE]`. Finalize on `response.completed`
  / `failed` / `incomplete`. Usage lives on the completed event under
  `input_tokens` / `output_tokens` / `*_details`.
- Streamed text is tracked by Responses output-item ID. The `.done` event
  closes the frontend text block, but the completed message item is suppressed
  only when that item already emitted a non-empty text delta; this prevents
  duplicate assistant content without conflating parser history with block
  state.
- Tool identity: persist `call_id` as coyote `Tool_Call_Id`. Echo
  `function_call` items (with `call_id`, `name`, `arguments`) plus matching
  `function_call_output` items on later turns.
- Reasoning replay: persist item `id` + `encrypted_content` on
  `Thinking_Block`. `Signature` holds encrypted content. Request
  `include: ["reasoning.encrypted_content"]` so later turns can send the
  item back. Effort map: Off omit/`none`, Minimal `minimal`, Low `low`,
  Medium `medium`, High `high`, X_High `xhigh`.
- Image tool results: `input_image` inside `function_call_output.output`.
  Do not use the Completions stub + follow-up user message.
- Cache: `prompt_cache_breakpoint: {mode:"explicit"}` on content parts,
  not Completions `cache_control`.
- Native OpenAI sibling adapter and OpenRouter Responses cutover are
  implemented. The complete 878-test AUnit regression suite passes with no
  failures or unexpected errors; focused provider, registry, agent, and
  parallel-tool tests also pass. Live-provider qualification remains an
  optional guarded activity and was not enabled in this environment.


### Dedicated subagent model preference (2026-08-08)

`LLM.Settings` persists the optional `defaultSubagentProvider` and
`defaultSubagentModel` fields alongside the existing GUI preferences. Empty
values remove the fields, preserving unrelated settings through the same atomic
replacement path. The agent resolves the dedicated model only in subagent
mode, after an explicit model argument and before the ordinary default.

### GUI Preferences settings and persistence (2026-08-06)

`LLM.Settings` now loads the optional `defaultSandboxProfile` field and exposes
`Save_Preferences` for model, thinking, and sandbox defaults. The save operation
preserves unrelated JSON fields, removes empty preference fields, and uses the
existing same-directory atomic replacement. The GTK-only `priceDisplay`
preference changes presentation of catalogue prices but never changes provider
pricing metadata or request costs. Write failures propagate to the GUI
agent-task command handler, which reports an error notice without changing
the active session. Settings and agent tests cover field loading, preservation,
clearing, atomic temporary-file cleanup, and sandbox-default precedence.

### Provider routing pattern (Copilot, OpenCode Go)

Both GitHub Copilot and OpenCode Go provide models on both the OpenAI
Completions and the Anthropic Messages wire formats. Rather than implementing
two separate wire-format parsers in each routing provider, the routing providers
delegate to the canonical `OpenAI_Completions.Provider` and
`Anthropic_Messages.Provider` packages. The model ID (inspected at `Send`
call time) determines which delegate is used. This pattern means a bug fix
in the Anthropic SSE parser automatically benefits Copilot Claude models.

### Wire-format selection via `Model_Info.Wire_Format`

`LLM.Model_Registry.Model_Info` carries a `Wire_Format` string
(`"openai-completions"`, `"openai-responses"`, or `"anthropic-messages"`).
This field is used by `LLM.Agent` in `Build_Tools_Json` to select the
appropriate tool schema format (nested Completions function schema, flat
Responses function schema, or Anthropic tool schema). Routing providers
(Copilot, OpenCode Go) set this field dynamically at dispatch time rather
than storing it in the catalogue, because the same model ID may map to
different wire formats depending on the provider's current routing logic.

### OpenCode Go model metadata via OpenRouter cross-reference

The live OpenCode Go `/v1/models` endpoint returns only model identifiers
(`id`, `object`, `created`, `owned_by`) — no context window, reasoning
support, or pricing fields.  Rather than maintaining a hardcoded
`Known_Meta` array that must be manually updated for every new model or
capability change, the catalogue builder cross-references each Go model ID
against the OpenRouter catalogue.  Matching is by normalised base name
(provider prefix stripped), which maps 17 of the 19 Go models to exact
OpenRouter entries (`glm-5` → `z-ai/glm-5`, `kimi-k2.6` →
`moonshotai/kimi-k2.6`, etc.).  Unmatched models (currently `mimo-v2-omni`
and `mimo-v2-pro`) fall back to conservative defaults (128k context, no
reasoning).  This approach eliminates the manual-update burden and keeps
the catalogue current with OpenRouter's model-list refreshes.


### SSE parser is stateless between chunks

`LLM.SSE` maintains no inter-chunk state of its own. The provider adapter
holds the partial-line buffer between `Curl_Binding` write callback invocations.
This design was chosen because the SSE spec requires lines to be terminated
by `\n` or `\r\n`, and libcurl delivers chunks of arbitrary size that may
split a line at any byte boundary. Having the provider adapter own the buffer
simplifies the SSE parser (pure function on a complete line) and avoids a
shared mutable object between the HTTP layer and the parser.

### `Result_Threshold` policy

`LLM.Tools.Temp_File.Result_Threshold` allocates `BYTES_PER_TOKEN ×
context_window / CONTEXT_SHARE` bytes to a single tool result. With the
default constants (4 bytes/token, share = 8), a 200k-token context window
yields a 100 KB threshold, clamped to the [4 KB, 200 KB] range. This policy
was chosen because:
- A single tool result should not occupy more than 1/8 of the context window
  (leaving headroom for the system prompt, prior history, and model response).
- The 4 KB floor ensures useful output even for very small context windows.
- The 200 KB ceiling prevents runaway memory use if the heuristic overestimates
  for an unusually large model.

### libcurl cancellation for streaming requests

`LLM.HTTP.Post` and `LLM.HTTP.Get` accept an optional protected
`LLM.Tools.Abort_Flag_Access`. When supplied, the native binding enables
`CURLOPT_XFERINFOFUNCTION` and passes the abort flag's atomic C mirror to a
C callback. The callback returns nonzero when the flag is set, so a blocked
`curl_easy_perform` exits without waiting for a response-body write callback.
Provider adapters forward this optional value through all wire-format and
routing delegates, including compaction requests. Existing direct HTTP and
provider callers remain source-compatible because the parameter defaults to
null.

### libcurl binding: no CURLOPT_TIMEOUT_MS on streaming requests

The libcurl binding does not set a per-request timeout (`CURLOPT_TIMEOUT_MS`)
on streaming SSE calls. Provider responses for complex tasks can take many
minutes (long tool chains). A fixed timeout would abort legitimate long-running
sessions. The `CURLOPT_LOW_SPEED_LIMIT` / `CURLOPT_LOW_SPEED_TIME` options are set for
all subsequently started requests. The low-speed limit is fixed at one byte
per second; `httpLowSpeedTimeSeconds` is loaded from the GUI Preferences
settings, defaults to 30 seconds, and zero disables the low-speed protection.
If the transfer rate remains below the limit for the configured duration,
libcurl returns `CURLE_OPERATION_TIMEDOUT` (curl code 28). The agent classifies
that code, and the compatible timeout strings, as transient and retries with
normal backoff. User cancellation remains non-retryable.

### GitHub Copilot token refresh

Token refresh is deferred to request time.  The provider's `Send` calls
`Ensure_Valid` (which may exchange the refresh token for a new access token
via the GitHub token endpoint) only when a Copilot completion request is
actually made.  At startup, `Refresh_GitHub_Copilot` populates the model
registry using the cached access token when that token is present and
non-expired; no live refresh is performed.  If the cached token has expired
or the catalogue load fails (network error, lapsed subscription, etc.),
the Copilot portion of the registry remains empty and the agent starts
normally — `Lookup` returns a conservative default record with a
model-ID-based wire-format heuristic ("claude" → anthropic-messages,
else openai-completions).  The restore path is automatic: running
`coyote login github-copilot` writes fresh credentials to auth.json,
and the next startup will see a non-expired token and load the catalogue.

---

## Key Constraints

- Provider adapters must not retain mutable state between `Send` calls.
  `Session` in `LLM.Agent` owns all history; providers are stateless.
- The libcurl write callback runs in the same task that called
  `curl_easy_perform`. No libcurl handle is accessed from multiple tasks.
- `LLM.Tools.Shell.Execute` reads `$SHELL` from the environment at call time
  (not at package elaboration). This allows the user's shell to be changed
  without restarting coyote.
- For timeout and abort signalling, `setsid` is the outer wrapper. When a
  sandbox profile is active, it execs `bwrap`, preserving the process-group
  leader PID returned by `Start` for signals to the entire command tree.

---

## 2026-08-28 — Cancellable provider transfers

Added optional abort-flag propagation to the provider interface and all
OpenAI, Anthropic, GitHub Copilot, OpenRouter, and OpenCode Go routing paths.
The HTTP binding uses a C-native libcurl transfer-info callback and an atomic
mirror maintained by `LLM.Tools.Abort_Flag`; no Ada nested callback crosses the
C ABI. `test/src/llm_http_tests.adb` verifies that an idle response terminates
promptly after the flag is set. The development suite passes 928/928 tests.

## Unit Test Coverage Notes

- `LLM.SSE`: covered by AUnit tests — line parsing, multi-chunk events,
  data-only lines, comment lines.
- `LLM.Tools.Temp_File`: covered by AUnit tests — threshold calculation,
  truncation, temp-file naming uniqueness.
- `LLM.Settings`: covered by AUnit tests — JSON parsing, missing fields,
  env-var interpolation in models.json.
- Provider `Send` procedures: not directly unit-tested (require live endpoints
  or recording). Covered by integration tests (opt-in, env-var guarded).

---

## Open Questions / Future Work

- OpenRouter and OpenCode Go model catalogues use the existing
  `~/.coyote/*_models_cache.json` files for normal startup loads. The shared
  GTK model picker provides an explicit `_Refresh` action; its request is
  serialized through `Agent_Task`, which performs a forced live fetch and
  returns the resulting snapshot through the GTK update queue. The picker
  remains responsive while the operation runs. Failed provider operations
  retain the prior aggregate registry snapshot when an exception is raised.
- The Anthropic thinking beta header (`anthropic-beta: interleaved-thinking-...`)
  is hardcoded to the 2025-05-14 version. This should be made configurable
  or updated when Anthropic graduates the feature from beta.

---

## 2026-06-14: OpenAI Prompt Caching Parity with Anthropic

Two changes in `llm-providers-openai_completions.adb` to bring OpenAI-wire
caching performance in line with the Anthropic provider:

1. **`cache_control` on last user/tool message** (`Build_Request_Body`):
   After building the message array and before `Request.Set_Field("messages",
   Msgs)`, a `cache_control: {type:"ephemeral"}` marker is placed on the last
   message with `role:"user"` or `role:"tool"`.  This mirrors the Anthropic
   provider's strategy of placing a cache breakpoint on the conversation
   prefix so that the entire history up to the most recent tool result is
   cached.  Providers that honor `cache_control` (OpenRouter routing to
   Anthropic backends, GitHub Copilot) benefit from full conversation
   caching.  Providers that don't support `cache_control` (native OpenAI,
   DeepSeek via OpenRouter) silently ignore the unknown field and continue
   with automatic prefix caching as before.

   Prior to this change, only the system prompt and tool definitions carried
   `cache_control` markers; the conversation history was never explicitly
   cached.  On sessions where the conversation grew significantly (e.g., 137
   turns with large tool results), roughly half the request was uncached
   every turn (~50% miss rate).  The fix reduces miss rate to near zero for
   providers that honor the marker.

2. **DeepSeek `prompt_cache_hit_tokens` fallback** (`Parse_Usage`):
   DeepSeek's API reports cached tokens via `prompt_cache_hit_tokens` at the
   usage level, not via the nested `prompt_tokens_details.cached_tokens`
   path that OpenAI uses.  Added a fallback: if `cached_tokens` is zero or
   absent, `prompt_cache_hit_tokens` is read directly from the usage object.
   This ensures `Cache_Read` is populated correctly for DeepSeek models.

Both changes are backward-compatible: they add fields to outgoing requests
only when message arrays are non-empty, and they add an additional JSON
field read that defaults to zero when absent.

Root cause analysis from session comparison:
- Session `6c5fb2dc` (OpenRouter, 137 turns, thinking on): 50.4% cache miss
  rate, cacheWrite=0 on all turns, ~12M uncached tokens
- Session `2e112097` (GitHub Copilot→Anthropic, 115 turns, thinking off):
  ~0% miss rate, 156K cacheWrite, ~900 uncached tokens
The difference was driven by absence of `cache_control` on user/tool messages
in the OpenAI-wire path; the Anthropic path already had this.

## 2026-06-15: Eliminate `Ada.Text_IO.Get_Line` Stack-Overflow Vulnerability

**Problem:** The local `Read_File` helper functions in `LLM.Auth`,
`LLM.Settings`, `LLM.System_Prompt`, and all four catalogue packages
(`OpenRouter`, `Ollama`, `OpenCode_Go`, `GitHub_Copilot`) used
`Ada.Text_IO.Get_Line` in a loop.  GNAT's runtime implementation of
`Get_Line` uses tail-recursion proportional to line length; a single-line
512 KB JSON file (such as `~/.coyote/openrouter_models_cache.json`) caused
~512K recursive calls, exhausting the `Agent_Task`'s stack and producing
SIGSEGV.

**Fix:** Added `Coyote_Utils.Read_Whole_File`, a chunk-based
`Ada.Streams.Stream_IO` reader with an 8 KB buffer — zero recursion, no
line-length limit.  All eight duplicated `Read_File` bodies were replaced
with thin wrappers that call `Coyote_Utils.Read_Whole_File`, preserving any
local pre-condition checks.  The `Read_File_If_Exists` function in
`Coyote_Utils` was also rewritten to delegate to `Read_Whole_File`.

**Files changed:**
- `src/coyote_utils.ads` — added `Read_Whole_File` spec
- `src/coyote_utils.adb` — added `Read_Whole_File` body; rewrote
  `Read_File_If_Exists` as wrapper
- `src/llm/llm-auth.adb` — replaced local `Read_File` with `Coyote_Utils`
- `src/llm/llm-settings.adb` — replaced local `Read_File`; removed unused
  `with Ada.Text_IO`, `with GNATCOLL.JSON`
- `src/llm/llm-system_prompt.adb` — replaced local `Read_File`; removed
  unused `with Ada.Text_IO`
- `src/llm/llm-providers-openrouter-catalogue.adb` — replaced local
  `Read_File`
- `src/llm/llm-providers-ollama-catalogue.adb` — replaced local `Read_File`
- `src/llm/llm-providers-opencode_go-catalogue.adb` — replaced local
  `Read_File`
- `src/llm/llm-providers-github_copilot-catalogue.adb` — replaced local
  `Read_File`

**Result:** Net -118 lines (174 removed, 56 added).  Build clean.  688 tests
passing.  No more unbounded `Get_Line` recursion anywhere in the codebase.

## 2026-06-20: Migrate Ollama Chat to OpenAI-Compatible Endpoint

**Change:** Retired the native Ollama chat provider (`llm-providers-ollama.adb`,
957 lines) and migrated all Ollama chat traffic to use the OpenAI-compatible
`POST /v1/chat/completions` endpoint via `LLM.Providers.OpenAI_Completions`.
The native NDJSON streaming parser, custom request builder, thinking-block
state machine, and tool-call accumulator are replaced by the shared OpenAI SSE
pipeline — one less streaming protocol to maintain.

The catalogue (`llm-providers-ollama-catalogue.adb`) now performs a two-phase
fetch: `/api/tags` for the model list, then `/api/show` per model to extract
real capabilities (thinking, vision), context length (from
`model_info.{arch}.context_length`), and model family.  Previously the
catalogue hardcoded 128K context for Cloud models and guessed reasoning/vision
support from a small hardcoded family-name table.

**Files changed:**
- `src/llm/llm-providers-ollama.adb` — **deleted** (957 lines)
- `src/llm/llm-providers-ollama.ads` — replaced with minimal parent spec (the
  `Ollama.Catalogue` child package still needs a parent)
- `src/llm/llm-providers-ollama-catalogue.adb` — rewritten: removed
  `Estimated_Ctx`, added `Get_Natural_Field`, rewrote `Parse_Model` to read
  enriched fields from `/api/show`, rewrote `Fetch_Live` to call `/api/show`
  per model (+272/-66 lines)
- `src/llm/llm-agent.adb` — replaced `with LLM.Providers.Ollama` with
  `with LLM.Providers.OpenAI_Completions`; both dispatcher branches
  (summarization and agentic loop) now create `OpenAI_Completions.Provider`
  pointing at `https://ollama.com/v1/`
- `src/llm/llm-model_registry.adb` — changed `Wire_Format` from `"ollama"` to
  `"openai-completions"` in both `To_Model_Info` and `Default_Ollama_Model`
- `requirements/coyote-requirements.md` — updated REQ-CORE-150..156 and
  REQ-CORE-204 to reflect the OpenAI-compatible endpoint

**Result:** Net -841 lines (1,073 deleted, 232 added).  Build clean.  All
existing tests pass.  Ollama models now share the mature, well-tested OpenAI
SSE streaming pipeline.

## 2026-08-22 — Responses reasoning ownership (PCR-063)

Responses encrypted reasoning is owned by the provider/model identity that
produced it. `Thinking_Block` provenance is persisted explicitly, with legacy
session inference from the preceding `model_change` record. The agent filters
foreign and unknown thinking before every provider call without deleting it,
so switching back remains lossless. `OpenAI_Responses` now interprets only JSON
signatures containing Responses `id` or `encrypted_content`; arbitrary opaque
signatures from other wires no longer become reasoning input items.

Focused same-model replay, opaque-signature omission, cross-model filtering,
switch-back, explicit persistence, and legacy-inference tests pass.


### OpenRouter Broadcast session tracking (2026-08-22, PCR-065)

OpenRouter's Broadcast documentation defines an optional `session_id` request
field, up to 256 characters, for grouping related observability traces. It may
also be supplied through the `x-session-id` header. Coyote uses the request-body
field because the requested integration is payload-based. The current provider
uses OpenRouter's Responses endpoint rather than the Chat Completions endpoint
shown in the API example, so the field is added through the Responses provider's
existing customization hook without changing wire format or enabling server-side
conversation state.

The active coyote session UUID is passed into OpenRouter for normal agent turns
and compaction requests. Empty identifiers are omitted. A local HTTP mock test
asserts the exact JSON field while preserving the existing `store` and
`previous_response_id` omissions.

### OpenRouter Broadcast identity inheritance (2026-08-29, REQ-CORE-219)

`LLM.Agent` keeps the durable coyote session UUID separate from its OpenRouter
Broadcast identity. Root and ordinary sessions use their own UUID. Subagents
adopt `COYOTE_OPENROUTER_SESSION_ID` when present and retain that value through
recursive subagent creation; missing inheritance falls back to the new
subagent's own UUID. Both normal and compaction OpenRouter requests use the
stable identity. The application republishes it after startup, session
switches, and GUI new-session creation without altering `COYOTE_SESSION_ID`.

## 2026-09-07: OpenAI Codex Subscription Provider

Adds the `codex` provider for ChatGPT Plus/Pro subscription accounts,
sourced from the pi (`packages/ai` OpenAI Codex) and opencode
(`plugin/openai/codex`) reference implementations.

### Design decisions

- **Provider id `codex`**, originator header `coyote`, User-Agent
  `coyote/0.1.0-dev` (no platform components per decision D3).
- **SSE only** (decision D10): both references treat the WebSocket
  transport as an optimisation with SSE fallback; coyote's `LLM.HTTP` +
  `LLM.SSE` plumbing covers the SSE path end-to-end.
- **Static curated catalogue** (decision D15) rather than a live fetch:
  the Codex model list changes rarely and pi hand-maintains it.  Eight
  models, zero cost (subscription billing), 272k/128k limits.
- **Strict JWT account extraction** (decision D7, pi's rule): the
  `chatgpt_account_id` must appear in the `https://api.openai.com/auth`
  claim; login and dispatch hard-fail otherwise.  opencode's fallback
  chain (`organizations[0].id`) was rejected as speculative.
- **Browser login only for v1** (decision D8): the GUI runs on a desktop
  with a browser available; pi arms the manual-code path unconditionally,
  which covers remote-browser cases without the device flow.  The device
  flow is deferred.
- **No retry-logic changes** (decision D17): authentication failures are
  converted to `Constraint_Error` so `Send_With_Retry` does not retry
  them; other errors flow through the existing policy untouched.  404
  retries (opencode quirk) omitted per D18.

### Key implementation notes

- The access token is a JWT; `Account_Id_From_Jwt` decodes the unpadded
  base64url payload with `Interfaces.Unsigned_32` arithmetic (Natural
  overflows on real tokens) and `Interfaces.Shift_Right` for the byte
  extraction.  `use type Interfaces.Unsigned_32` is required for modular
  operators.
- `Ensure_Valid` follows the Copilot pattern: protected mutex,
  re-read `auth.json` under the lock, refresh only when the latest stored
  credential is still expired (pi's 5-minute window).
- `Refresh_Token` persists immediately after success; the refresh
  endpoint may omit `refresh_token` (rotation optional) — keep the
  previous token in that case.  The account id is re-extracted from the
  new access token and may rotate.
- `Exchange_Code` does NOT persist; the login flow owns persistence so
  failed exchanges never clobber a working credential.
- The shared `OpenAI_Responses` provider gained `Set_Omit_Max_Tokens`
  (Codex rejects/ignores `max_output_tokens`; both reference clients
  never send it) and `Set_Prompt_Cache_Key` (backend cache affinity;
  session id clamped to 64 characters).  Defaults preserve the existing
  native-OpenAI and OpenRouter wire behaviour.
- The base URL passed to the delegate is `{base}/codex` so requests land
  on `/codex/responses`; `Endpoint_Url` appends `/responses` per the
  shared provider.
- Login callback listener uses `GNAT.Sockets` with `Check_Selector` in a
  1-second poll loop; the shared 300 s deadline bounds the whole flow.
  Manual code, cancel, and timeout all race the browser redirect.
- GUI window: background login task + 250 ms `Glib.Main.Timeout_Add`
  poll on the GTK main loop (poll touches widgets only when the outcome
  is final).  `Sock_Addr_Type` aggregate needs an explicit
  `Family => Family_Inet` discriminant.  `Append_Column` returns
  `Glib.Gint` and must be called as a function.

### Files changed

- `src/llm/llm-auth-codex.ads/.adb` — new: OAuth credential machinery
- `src/llm/llm-auth-codex-login.ads/.adb` — new: browser login flow
- `src/llm/llm-providers-codex.ads/.adb` — new: provider adapter
- `src/llm/llm-auth.ads/.adb` — `Account_Id` field in
  `Provider_Credentials`, persisted as `accountId` (only when non-empty)
- `src/llm/llm-providers-openai_responses.ads/.adb` —
  `Set_Omit_Max_Tokens` / `Set_Prompt_Cache_Key` hooks
- `src/llm/llm-model_registry.ads/.adb` — `Refresh_Codex`,
  `Has_Codex_Credentials`, `Default_Codex_Model`, codex in `Lookup` and
  `Available_Models`
- `src/llm/llm-settings.adb` — `codex → CODEX_API_KEY` env mapping
- `src/llm/llm-agent.adb` — `Refresh_Codex` at session start; `"codex"`
  branches in both provider dispatch chains
- `src/coyote_gui/coyote_gui-subscription_window.ads/.adb` — new:
  Options → Subscriptions support window
- `src/coyote_app-frontend-gui.ads/.adb` — Instance fields,
  `Show_Subscriptions`, menu item + handler
- `alire.toml` — `sha2 = "^2.0.0"` dependency
- `test/src/llm_codex_tests.ads/.adb` — 15 AUnit cases (PKCE, state,
  authorize URL, JWT extraction, expiry, refresh success/failure,
  headers/endpoint, credential guards, body shape, thinking replay,
  registry visibility)
- `test/src/test_llm_suite.adb` — suite registration
- `test/src/llm_auth_tests.adb` — aggregate literals updated for the
  new `Account_Id` component

**Result:** 3,507 insertions across 30 files.  861/861 tests pass
(historical baseline 822 + 39 new/extended).  Build clean, no warnings in new code.

### Login bring-up fixes (2026-09-07, post-merge verification)

First live login surfaced a chain of defects fixed in eight commits
now merged to master (02eeb57..6ef9cca):

- **Callback port** was 14_555 while the registered redirect URI points
  at localhost:1455 — the browser redirected to nothing. Fixed to 1455.
- **Request-head terminator** searched for LF LF; browsers send CRLF
  CRLF, which contains no 0A 0A, so Read_Request blocked forever in a
  second Receive_Socket and the browser hung on "Waiting for
  localhost...". Now accepts CRLF CRLF (and bare LF LF).
- **Leaked listener**: Socket_Type is not controlled, so error paths
  that skipped Close_Socket kept the bound port for the process
  lifetime; every retry failed with errno 98. Error paths now close
  the socket and selector; SO_REUSEADDR set before Bind_Socket so
  TIME_WAIT residue does not block an immediate retry.
- **Spurious instant failure**: the click handler reset the limited
  Login_Outcome with Record_Failure(""), so the first 250 ms poll
  reported "Login failed:" with an empty message. Login_Outcome gained
  a Clear entry.
- **Wrong PKCE parameter**: the authorize URL was built with the
  verifier as code_challenge; the server compares S256(verifier) and
  failed every exchange with 400 token_exchange_user_error. The
  challenge is now passed.
- Also: browser launch (xdg-open via Coyote_Spawn) wired into the GUI
  login task, query values percent-decoded before the exchange, and
  selector created before Check_Selector ("closed selector" Program_
  Error).

### Exception message length cap and full-body diagnostics (2026-09-07)

The GNAT runtime truncates exception messages at
`System.Parameters.Default_Exception_Msg_Max_Length` (200 characters).
Auth providers must not rely on response bodies surviving inside
`Exception_Message`: the established convention (see
`LLM.Events.Agent_End_Event.Error_Msg`, "kept outside Ada
exception-message storage") is to move complete diagnostics into
regular storage.

For token-endpoint failures the convention is now: log the complete
response body to stderr with the `[!]` prefix at the failure site, and
raise `Auth_Error` with a short message plus a pointer to the stderr
log. Applied to `LLM.Auth.Codex.Exchange_Code`,
`LLM.Auth.Codex.Refresh_Token`, and
`LLM.Auth.GitHub_Copilot.Ensure_Valid_Token` (which previously had the
same latent truncation). New code adding response bodies to exception
messages should follow this pattern instead.

## 2026-11-28 — Stored API keys and central resolution (PCR-155)

`LLM.Auth` gains `Load_Api_Key` / `Save_Api_Key` for a per-provider `apiKey`
field in `~/.coyote/auth.json`, independent of the OAuth token fields of
`Provider_Credentials` (whose aggregate shape is unchanged). Saves use the
same store-lock / 0600 unique-staging-file / atomic-rename discipline as
`Save_Credentials`; Codex key writes additionally take `codex-refresh.lock`
first through a private unlocked variant, matching the public-save lock
order. `Save_Credentials_Unlocked` preserves an existing `apiKey` across token
refreshes, and `Save_Api_Key` with an empty key removes only the `apiKey`
field.

`LLM.Settings.Resolve_Api_Key` becomes the single precedence point:
(1) stored `auth.json` `apiKey`, (2) literal `models.json`
`providers.<id>.apiKey`, (3) `${ENV_VAR}` interpolation, (4) the
provider-standard environment variable (REQ-CORE-073 amended). OpenRouter and
OpenCode Go previously checked their own env vars before the central helper;
they now defer to it entirely, so a stored key beats a configured env var for
every request path alike. Missing-key errors for both now point at
Options > Providers; the GitHub Copilot missing-credential hint names the
actually implemented `pi login github-copilot` flow instead of the nonexistent
`coyote login` subcommand; Codex hints say Options > Providers.

Verification: LLM.Auth 39/39 (2 new cases: round-trip/clear/collateral
preservation and 0600 modes), LLM.Settings 18/18 (new stored-key precedence
case incl. removal fallback to models.json), full Xvfb AUnit 1167/1167.
Evidence: `plan/evidence/providers-api-keys-2026-11-28/`. No live-provider
requests with stored keys were made.

## 2026-12-06 — Independent defaultSubagentThinkingLevel persistence

`LLM.Settings` exposes `Default_Subagent_Thinking` loaded from
`defaultSubagentThinkingLevel`. `Save_Preferences` persists the subagent
thinking level independently from the subagent model pair: clearing
`defaultSubagentProvider`/`defaultSubagentModel` leaves the thinking value
intact, and choosing inherit clears only the thinking field. An explicit
`off` is stored as `"off"` rather than as an empty string. The two Preferences
shared-picker buttons carry these values as drafts until Save.

The focused settings round-trip test passed. Four offline subprocess
cases verified the reasoning sent to the loopback OpenRouter Responses
fixture; no live-provider qualification is claimed.
