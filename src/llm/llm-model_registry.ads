--  LLM.Model_Registry — live in-memory model catalogue registry.
--
--  Unifies provider-specific catalogue data from GitHub Copilot, OpenRouter,
--  Anthropic, and OpenCode Go into one in-memory registry that can be
--  refreshed at startup and queried by provider/model identifier.
--
--  Project: coyote
--  For revision history, see the project version-control log.

with Ada.Containers.Vectors;
with Ada.Strings.Unbounded;
with LLM.Types;

package LLM.Model_Registry is

   --  Unified model information record combining data from both providers.
   type Model_Info is record
      Model_Id            : Ada.Strings.Unbounded.Unbounded_String;
      Name                : Ada.Strings.Unbounded.Unbounded_String;
      Provider            : Ada.Strings.Unbounded.Unbounded_String;
      Context_Window      : Natural := 128_000;
      Max_Tokens          : Natural := 4_096;
      Reasoning           : Boolean := False;
      Supports_Tools      : Boolean := True;
      Supports_Images     : Boolean := False;
      Max_Thinking_Budget : Natural := 0;
      Min_Thinking_Budget : Natural := 0;
      --  Canonical comma-separated input-mode list (see
      --  LLM.Types.Canonical_Input_Modes), for example "text, image".
      --  Empty when the source reported none.
      Input_Modes         : Ada.Strings.Unbounded.Unbounded_String;
      --  Wire format: "anthropic-messages", "openai-completions",
      --  or "openai-responses".
      Wire_Format         : Ada.Strings.Unbounded.Unbounded_String;
      Cost                : LLM.Types.Model_Cost;
   end record;

   package Model_Info_Vectors is new Ada.Containers.Vectors
     (Index_Type => Positive, Element_Type => Model_Info);

   Not_Found : exception;

   --  Populate the registry from the cached GitHub Copilot catalogue.
   --
   --  Uses the access token already stored in ~/.coyote/auth.json when
   --  that token is present and non-expired; no live token refresh is
   --  performed.  Token refresh is deferred to the provider's Send.
   --
   --  Load_Catalogue errors (network failure, expired subscription, etc.)
   --  are silently swallowed so the agent can start even when the Copilot
   --  API is unreachable or credentials are invalid.
   --
   --  All existing "github-copilot" entries are cleared before the refreshed
   --  catalogue data is appended. When no Copilot credentials are configured
   --  or the cached token has expired, the Copilot portion of the registry
   --  becomes empty.
   procedure Refresh_GitHub_Copilot
     (Force_Live : Boolean := False);

   --  Populate the registry from the live OpenRouter catalogue.
   --
   --  Calls LLM.Providers.OpenRouter.Catalogue.Load_Catalogue.
   --
   --  All existing "openrouter" entries are cleared before the refreshed
   --  catalogue data is appended.
   procedure Refresh_OpenRouter
     (Force_Live : Boolean := False);

   --  Populate the registry with the direct Anthropic model subset.
   --
   --  When an Anthropic API key resolves from the environment or models.json,
   --  the registry gains a curated set of well-known Claude models using the
   --  Anthropic Messages wire format. All existing "anthropic" entries are
   --  cleared before the refreshed data is appended.
   procedure Refresh_Anthropic;

   --  Populate the registry from the live OpenCode Go catalogue.
   --
   --  Calls LLM.Providers.OpenCode_Go.Catalogue.Load_Catalogue.
   --
   --  All existing "opencode-go" entries are cleared before the refreshed
   --  catalogue data is appended. When no OpenCode Go API key is configured,
   --  the OpenCode Go portion of the registry becomes empty.
   procedure Refresh_OpenCode_Go
     (Force_Live : Boolean := False);
   procedure Refresh_OpenAI;
   procedure Refresh_Ollama
     (Force_Live : Boolean := False);

   --  Populate the registry with the curated OpenAI Codex subscription
   --  catalogue.
   --
   --  Codex models are included when ~/.coyote/auth.json contains a
   --  "codex" OAuth credential entry. All existing "codex" entries are
   --  cleared before the refreshed catalogue data is appended.
   procedure Refresh_Codex
     (Force_Live : Boolean := False);

   --  Refresh every configured provider and republish the registry.
   --  Force_Live bypasses fresh catalogue caches for explicit user refreshes.
   procedure Refresh_All (Force_Live : Boolean := False);

   --  Look up one model by provider and model identifier.
   --
   --  For "openrouter", an unknown Model_Id returns a default record with
   --  OpenAI-Responses wire format and conservative limits rather than
   --  raising an exception.
   --
   --  For "opencode-go", an unknown Model_Id returns a default record with
   --  OpenAI-completions wire format and conservative limits.
   --
   --  For "github-copilot", a missing Model_Id returns a default record
   --  with conservative limits and a wire-format heuristic (Claude models
   --  use "anthropic-messages", all others "openai-completions").
   --
   --  For "openai", a missing Model_Id returns a default record with
   --  the Responses wire format and conservative limits.
   --
   --  For "codex", a missing Model_Id returns a default record with
   --  the Responses wire format and conservative limits.
   --
   --  Unknown providers also raise Not_Found.
   function Lookup (Provider : String; Model_Id : String) return Model_Info;

   --  Return all registered models for providers that are currently
   --  configured.
   --
   --  GitHub Copilot models are included when auth.json contains a
   --  github-copilot credential entry. OpenRouter and Anthropic models are
   --  included when an API key resolves from the environment or models.json.
   --  OpenCode Go models are included when an OPENCODE_API_KEY is available
   --  or providers.opencode-go.apiKey is configured. Codex models are
   --  included when auth.json contains a codex OAuth credential entry.
   function Available_Models return Model_Info_Vectors.Vector;

end LLM.Model_Registry;
