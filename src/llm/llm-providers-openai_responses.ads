--  LLM.Providers.OpenAI_Responses — OpenAI Responses API adapter.
--
--  Implements the OpenAI `/responses` wire format used by native OpenAI
--  and by OpenRouter.  Sibling of OpenAI_Completions; not a replacement.
--
--  Project: coyote
--  For revision history, see the project version-control log.

with Ada.Containers.Vectors;
with Ada.Strings.Unbounded;
with GNATCOLL.JSON;
with LLM.Providers;
with LLM.Types;

package LLM.Providers.OpenAI_Responses is

   type Provider is new LLM.Providers.Provider with private;

   --  Construct a provider with Base_Url and Api_Key.
   --
   --  Requests are sent to Base_Url & "/responses" using bearer
   --  authentication.
   function Create (Base_Url : String; Api_Key : String) return Provider;

   --  Replace the configured base URL.
   procedure Set_Base_Url (P : in out Provider; Base_Url : String);

   --  Return the configured base URL.
   function Get_Base_Url (P : Provider) return String;

   --  Replace the configured bearer token.
   procedure Set_Api_Key (P : in out Provider; Api_Key : String);

   --  Set the provider name used in user-facing protocol errors.  The
   --  Responses wire is shared by several providers, so each should identify
   --  itself rather than blaming OpenAI.  Empty restores the default.
   procedure Set_Provider_Label (P : in out Provider'Class; Label : String);

   --  Return the configured provider label, or "OpenAI Responses" when the
   --  label is empty.
   function Get_Provider_Label (P : Provider'Class) return String;

   --  Enable or disable provider-independent inline cache hints.
   procedure Set_Inline_Cache_Hints (P : in out Provider; Enabled : Boolean);

   --  When Omit_Max_Tokens is True the request body leaves out
   --  max_output_tokens.  The Codex backend rejects or ignores that
   --  field; reference clients never send it.
   procedure Set_Omit_Max_Tokens (P : in out Provider; Enabled : Boolean);

   --  When Allow_OpenAI_Extras is False the request body leaves out
   --  the "store" and "include" fields.  Ollama documents only a subset
   --  of the Responses request schema and rejects or ignores fields
   --  outside it; OpenAI-compatible backends tolerate unknown fields.
   procedure Set_Allow_OpenAI_Extras (P : in out Provider; Enabled : Boolean);

   --  When Store_Enabled is False the request body carries
   --  "store": false.  When True (the default) the store field is
   --  omitted entirely and the server default applies.  The Codex
   --  backend requires store to be false and rejects requests that
   --  omit it (HTTP 400 "Store must be set to false"); reference
   --  clients always send store: false there.
   procedure Set_Store_Enabled (P : in out Provider; Enabled : Boolean);

   --  When Prompt_Cache_Key is non-empty the request body carries it as
   --  the prompt_cache_key field for backend cache affinity.
   procedure Set_Prompt_Cache_Key (P : in out Provider; Key : String);

   --  Return the configured bearer token.
   function Get_Api_Key (P : Provider) return String;

   --  Add one extra HTTP request header.
   --
   --  This is used for provider-specific extensions such as OpenRouter
   --  metadata headers.
   procedure Add_Header (P : in out Provider; Name : String; Value : String);

   --  Replace an extra header, or add it if absent (case-insensitive name).
   procedure Set_Header (P : in out Provider; Name : String; Value : String);

   --  Inject reasoning-effort configuration into the request.
   --
   --  Maps Thinking_Level to the Responses reasoning.effort field
   --  ("none", "minimal", "low", "medium", "high", "xhigh").  When
   --  Thinking is Off this is a no-op.  Descendants may override to
   --  add provider-specific logic.
   procedure Customize_Request
     (P        : in out Provider;
      Model_Id :        String;
      Thinking :        LLM.Providers.Thinking_Level;
      Request  :        GNATCOLL.JSON.JSON_Value);

   --  Internal helper used by derived providers after they resolve any
   --  provider-specific configuration. Dispatching on Customize_Request is
   --  preserved when P is a descendant object. Raises
   --  Transient_Provider_Error after HTTP callbacks finish for an overload
   --  code or service-unavailable error type, with concise error text.
   --  Recover_Auth, when supplied, replaces rejected credentials after HTTP
   --  401. The request is replayed once before publishing a terminal error.
   --  Rejected bodies are not parsed as streamed content. Cancellation is
   --  checked before recovery and replay; callback failures propagate.
   procedure Send_Request
     (P             : in out Provider'Class;
      Model_Id      :        String;
      System_Prompt :        String;
      Messages      :        LLM.Types.Message_Vectors.Vector;
      Tools_Json    :        String;
      Thinking      :        LLM.Providers.Thinking_Level;
      Max_Tokens    :        Positive;
      Handler       :        LLM.Providers.Event_Handler;
      Abort_Check   :        LLM.Providers.Abort_Callback := null;
      Recover_Auth  : access procedure (P : in out Provider'Class) := null);

   overriding procedure Send
     (P             : in out Provider;
      Model_Id      :        String;
      System_Prompt :        String;
      Messages      :        LLM.Types.Message_Vectors.Vector;
      Tools_Json    :        String;
      Thinking      :        LLM.Providers.Thinking_Level;
      Max_Tokens    :        Positive;
      Handler       :        LLM.Providers.Event_Handler;
      Abort_Check   :        LLM.Providers.Abort_Callback := null);

private

   type Header_Entry is record
      Name  : Ada.Strings.Unbounded.Unbounded_String;
      Value : Ada.Strings.Unbounded.Unbounded_String;
   end record;

   package Header_Entry_Vectors is new Ada.Containers.Vectors
     (Index_Type => Positive, Element_Type => Header_Entry);

   type Provider is new LLM.Providers.Provider with record
      Base_Url           : Ada.Strings.Unbounded.Unbounded_String;
      Api_Key            : Ada.Strings.Unbounded.Unbounded_String;
      Extra_Headers      : Header_Entry_Vectors.Vector;
      Use_Streaming      : Boolean := True;
      Inline_Cache_Hints : Boolean := True;
      OpenAI_Extras      : Boolean := True;
      Omit_Max_Tokens    : Boolean := False;
      Store_Enabled      : Boolean := True;
      Prompt_Cache_Key   : Ada.Strings.Unbounded.Unbounded_String;
      Provider_Label     : Ada.Strings.Unbounded.Unbounded_String;
   end record;

end LLM.Providers.OpenAI_Responses;
