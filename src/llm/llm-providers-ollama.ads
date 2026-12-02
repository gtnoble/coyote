--  LLM.Providers.Ollama — minimal parent spec.
--
--  The native Ollama chat provider has been retired.  All Ollama chat
--  traffic now flows through the OpenAI-compatible /v1/responses endpoint
--  via LLM.Providers.OpenAI_Responses (Ollama v0.13.3 and later).  This
--  spec exists only so that LLM.Providers.Ollama.Catalogue remains a
--  valid child package.
--
--  Project: coyote
--  For revision history, see the project version-control log.

package LLM.Providers.Ollama is

   --  Normalize a configured Ollama base URL to its API root.
   --
   --  Accepts either the API root (for example https://ollama.com or
   --  http://localhost:11434) or an OpenAI-compatible base carrying a
   --  trailing /v1, with or without a final slash.  The returned root has
   --  no trailing slash and no /v1 suffix: OpenAI-compatible endpoints
   --  hang off Root & "/v1/..." while the native catalogue endpoints
   --  hang off Root & "/api/...".  An empty input returns "".
   function Api_Root (Base_Url : String) return String;

end LLM.Providers.Ollama;
