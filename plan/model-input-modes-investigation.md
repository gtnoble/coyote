# Model input modes — API investigation

**Date:** 2026-11-28  
**Status:** Investigation complete; implementation underway under PCR-153.

## 1. Purpose and scope

This investigation evaluates machine-readable model input-mode metadata available from the provider catalogue APIs for the GTK Select Model dialog. The proposed dialog change is in `src/coyote_gui/coyote_gui-model_picker.adb`, in `Coyote_GUI.Model_Picker.Choose`: add an **Input Modes** column containing comma-separated values such as `text, image`. Findings were checked against live caches in `~/.coyote/`, fixtures in `test/fixtures/`, official specifications or documentation, or SDK sources as applicable.

The column is descriptive metadata, not a request policy. In particular, catalogue declarations can differ from backend behavior and must not be used to gate requests.

## 2. Provider API findings

### 2.1 OpenRouter

`GET https://openrouter.ai/api/v1/models` has a documented schema with required `architecture.input_modalities` and `architecture.output_modalities` arrays, plus a modality summary string such as `text+image->text`. The documented input filter vocabulary is `text`, `image`, `audio`, and `file`; output filters include `text`, `image`, `embeddings`, `audio`, `video`, `rerank`, `decisions`, `speech`, and `transcription`.

The live cache of 476 models contains five distinct input values—`text`, `image`, `audio`, `video`, and `file`—across 29 distinct input/output combinations. The current parser (`src/llm/llm-providers-openrouter-catalogue.adb:287-327`) reads `input_modalities` only to test whether `image` is present; it discards `output_modalities` and the modality summary.

### 2.2 Codex

`GET https://chatgpt.com/backend-api/codex/models?client_version=...` is semi-documented: it is referenced by ChatGPT gateway rollout documentation and is widely consumed. Entries include `input_modalities` arrays (observed commonly as `["text","image"]`, occasionally with audio) and `supports_*` flags. The current parser is `src/llm/llm-providers-codex-catalogue.adb:296-315`.

The catalogue depends on `client_version` and can advertise capabilities the serving backend does not accept. For example, `gpt-6.2-sol` advertised audio input and then returned HTTP 400 (openai/codex issue 62212; router-for-me/CLIProxyAPI issue 8036). Accordingly, displayed modes must remain informational and must never gate requests.

### 2.3 Ollama

`POST /api/show` returns a `capabilities` array. The authoritative enum in `ollama/ollama` `types/model/capability.go` is `completion`, `tools`, `insert`, `vision`, `embedding`, `thinking`, `image`, `audio`, `decision`, and `speech`. The current parser is `src/llm/llm-providers-ollama-catalogue.adb:372-421`.

Documented vision semantics (`docs.ollama.com/capabilities/vision`) identify `vision` as image input. `thinking`, `tools`, `insert`, and `embedding` describe behavior flags; `image`, `audio`, `speech`, and `decision` are generation-side capabilities. The parser currently reads only `thinking` and `vision`.

### 2.4 GitHub Copilot

The `GET .../models` catalogue has no official public schema. The live cache exposes `capabilities.supports.*` values including `tool_calls`, `vision`, `reasoning_effort`, `streaming`, `structured_outputs`, `parallel_tool_calls`, `adaptive_thinking`, `max_thinking_budget`, `min_thinking_budget`, and `dimensions`; it also exposes `capabilities.limits.vision` with `max_prompt_image_size`, `max_prompt_images`, and supported media types `image/jpeg`, `image/png`, `image/webp`, and `image/gif`.

Input modes can be derived as `text`, with `image` added when `capabilities.supports.vision` is true. No audio or video input is exposed by this catalogue. The parser is `src/llm/llm-providers-github_copilot-catalogue.adb:278-315`.

### 2.5 OpenAI `/v1/models`

The official `openai-openapi` `Model` schema for `GET https://api.openai.com/v1/models` contains only `id`, `created`, `object`, `owned_by`, and `shutdown_date`; it exposes no capability fields. Coyote does not call this endpoint: OpenAI model entries are curated in `src/llm/llm-model_registry.adb:263-332`.

This is the only investigated source that requires fallback input-mode data if it is used alone. Alternatives to per-model hardcoding are to cross-reference the Codex catalogue (same models, with `input_modalities`) or OpenRouter. Realtime session objects do have modality fields, but these are not model-list fields and do not solve the model catalogue gap.

### 2.6 Anthropic

The current `anthropic-sdk-python` `ModelInfo` schema includes `capabilities.image_input` and `capabilities.pdf_input` (`CapabilitySupport`), together with `max_input_tokens`, `max_tokens`, `lifecycle`, and `line`. Image and PDF input support is therefore programmatically available from `GET https://api.anthropic.com/v1/models`.

Coyote currently hardcodes curated Claude entries in `src/llm/llm-model_registry.adb:494-520` and sets `Supports_Images => True`. Fetching the real endpoint instead of curating entries is a possible future enhancement.

### 2.7 OpenCode Go

`GET https://opencode.ai/zen/go/v1/models` entries carry `modalities.input` and `modalities.output`, matching the models.dev schema verified against `models.dev/api.json`. The canonical models.dev vocabulary is input `text`, `image`, `video`, `audio`, `pdf`; output `text`, `image`, `video`, `audio`.

The live cache stores MIME types in `modalities.input`—including `image/jpeg`, `video/mp4`, `audio/ogg`, `application/pdf`, and bare `text`—so input values require documented MIME-prefix-to-class normalization. The parser (`src/llm/llm-providers-opencode_go-catalogue.adb:117-142`) currently ignores modalities and joins OpenRouter metadata by basename instead.

## 3. Synthesis

Every investigated source except OpenAI `GET /v1/models` exposes machine-readable modality information. For OpenAI, entries are curated rather than obtained from that endpoint, and capability data can be obtained by cross-source matching against Codex or OpenRouter. No per-model hardcoding is required.

## 4. Provisional implementation decisions

The following decisions are being applied during implementation; they are not provider guarantees:

1. **Canonical display vocabulary:** `text`, `image`, `audio`, `video`, `file`, the superset of the investigated input classes. PDF is represented as `file`. Display values are comma-separated in this canonical order.
2. **Registry representation:** `LLM.Model_Registry.Model_Info` gains `Input_Modes : Unbounded_String`, containing the canonical comma-separated value.
3. **Canonicalization:** A helper in `LLM.Types` orders known classes and preserves unknown tokens after known classes, so newly introduced API values remain visible.
4. **Provider mapping:**
   - OpenRouter: `architecture.input_modalities`.
   - Codex: `input_modalities`.
   - Ollama: `text`, plus `image` when `capabilities` contains `vision`.
   - GitHub Copilot: `text`, plus `image` when `capabilities.supports.vision` is true.
   - OpenCode Go: normalize `modalities.input` MIME values (`text`, `image/*`, `audio/*`, `video/*`, otherwise `file`); if absent, use the OpenRouter join match, then `text`.
   - Curated OpenAI and Anthropic entries: default to `text`, adding `image` when existing `Supports_Images` is set. This reuses the existing flag rather than adding per-model modality hardcoding.
5. **Dialog column:** Append one string column, **Input Modes**, to the Select Model list store after the CW price column. Leave filter and search behavior unchanged.
6. **Request behavior:** The column is informational only. It must not gate or modify requests; this is essential given the observed Codex catalogue/backend drift.

## 5. Investigation disposition

The API investigation is complete. The provider mappings and UI behavior above define the implementation underway. Test evidence and any resulting status update are to be appended to PCR-153 after implementation and verification.
