# Context-percentage overflow on image-heavy histories (PCR-159)

Developer evidence captured 2026-11-29. Not qualification or acceptance.

## Symptom

Resuming session `65b39c77-71f2-46b7-aa9d-071ab054d7de` (JANES Fighters
Anthology, `ollama/mimo-v2.6-pro`, 1,048,576-token window) produced:

```
Warning: Agent stopped with an error: coyote_app-utils.adb:564 overflow check failed
Error: prompt failed: coyote_app-utils.adb:564 overflow check failed
```

Line 564 was `Context_Tokens * 100 / Context_Window` in
`Coyote_App.Utils.Context_Percentage`.

## Evidence

- `gdb -batch -q bin/coyote -ex 'break main' -ex run
  -ex 'p coyote_app__utils__context_percentage(26818732, 1048576)'`
  raises `CONSTRAINT_ERROR : coyote_app-utils.adb:564 overflow check failed`.
- `p coyote_app__utils__context_percentage(21474836, 1048576)` returns `2047`;
  the next integer raises. The product overflows above
  `Natural'Last / 100 = 21_474_836`.
- Session statistics (script over the JSONL, same algorithm as
  `LLM.Compaction.Estimate_Context_Tokens`):
  - 1,924 messages; 794 image tool results totalling 107,414,740 base64
    characters (average 135,283).
  - The last assistant usage record reports `contextTokens = 303694`.
  - The 1,570 messages after it (one 1,570-call `shell` batch that stopped on
    `length`, plus 1,570 tool results) estimated to 26,818,732 tokens with
    base64-charged images, i.e. 2,557 % of the window and 88x the
    provider-reported context.
  - With geometry accounting the same history estimates to 924,900 tokens
    (88 % of the window).
- All 784 tool-result images in the measured tail are 1024x768, so each costs
  765 tokens by tile accounting against 33,820 by payload charge.
- The provider's own step deltas do not reproduce the tile charge. Of the
  eight steps that added images, six added one and two added two; residual
  prompt growth is between -695 and +896 tokens per image, i.e. mostly below
  the 765 charged, and two are negative. Those deltas are confounded by
  caching, system-prompt and tool-schema changes, so they bound the error
  rather than calibrate it.
- 48.8 % of the character-based history estimate is thinking text. Anthropic
  resends thinking blocks (`Include_Thinking`), but the OpenAI-compatible
  path sends only text and tool calls (`Message_Text` ignores thinking), so
  for `mimo-v2.6-pro` the fallback estimate charges text the provider never
  sees. This does not affect the measured anchor plus tail path used here.

## Reproduction after the fix

`bin/coyote -F plain -S -T -s 65b39c77-...` on the same session now renders
`... 924.9k/872k (106%)` style status lines without raising; no
`overflow check failed`, `Constraint_Error`, or `prompt failed` text appears
in the replay output.

Two intermediate readings are recorded so they are not mistaken for the
current behaviour. An earlier build of this fix read PNG IHDR dimensions with
a three-byte big-endian read, which turned 1024x768 into 4x3 and charged 255
tokens per image instead of 765; the status line then read `525.06k`. The
difference to `924.9k` is exactly 784 x (765 - 255) = 399,840 tokens. The
window shown in that run was 128k because an intentionally invalid model
override fell back to a default model.

## Formula provenance

The tile constants were not invented for this change. `85 + 170` per 512x512
tile is OpenAI's documented image-input charge for GPT-4o/GPT-4.1-class
vision models (85 base tokens, plus 170 per 512x512 tile after scaling the
image to fit 2048x2048 and setting the shortest side to 768). Later families
differ: GPT-5.x documents 70 base plus 140 per tile, and GPT Image 1 with low
input fidelity documents 65 base plus 129 per tile. The constants arrived in
`1531f74` (PCR-130, 2026-11-21) together with Canvas attachment sending, with
no recorded derivation.

Calibration against provider usage from the same session is weak evidence and
is recorded as such: eight steps that added exactly one 1024x768 result or one
1920x1080 result imply roughly 100-900 extra prompt tokens per image, not the
765 the formula charges. Those deltas are noisy (two are negative) because
`contextTokens` moves for many reasons between requests, so they bound the
error rather than validate the constant.

The pre-fix installed binary `/home/gtnoble/.alire/bin/coyote` still shows
the original behaviour; it has not been reinstalled.
