--  LLM.Transcription — OpenRouter speech catalog discovery and client.
--
--  Maintains public speech-model metadata, optional public ZDR route
--  metadata, provider names, and display pricing.  Eligibility reported
--  here is public catalog evidence only; it is not confirmation of account
--  guardrails, credits, or key access.  Production requests remain bound to
--  OpenRouter HTTPS; the explicit loopback configuration is for offline
--  tests with fixture credentials.  No credentials are stored by this
--  package.
--
--  Project: coyote
--  For revision history, see the project version-control log.

with Ada.Containers.Vectors;
with Ada.Strings.Unbounded;
with Interfaces;
with LLM.Tools;

package LLM.Transcription is

   Production_Base_Url : constant String := "https://openrouter.ai";
   Speech_Models_Path : constant String :=
     "/api/v1/audio/transcriptions/models";
   Zdr_Routes_Path : constant String := "/api/v1/endpoints/zdr";
   Transcription_Path : constant String :=
     "/api/v1/audio/transcriptions";
   Model_Endpoints_Path : constant String := "/api/v1/models/";
   Model_Endpoints_Suffix : constant String := "/endpoints";

   --  Request bounds for one completed-file transcription.
   Connect_Timeout_Seconds : constant := 5;
   Total_Timeout_Seconds : constant := 30;
   Max_Transcription_Response_Bytes : constant := 65_536;
   Max_Catalog_Response_Bytes : constant := 4 * 1_024 * 1_024;

   --  Metadata field and collection bounds.
   Max_Model_Id_Length : constant := 256;
   Max_Name_Length : constant := 512;
   Max_Slug_Length : constant := 128;
   Max_Tag_Length : constant := 256;
   Max_Models : constant := 4_096;
   Max_Routes_Per_Model : constant := 64;
   Max_Zdr_Entries : constant := 50_000;

   --  Explicitly known pricing units.  Unknown is retained for new models
   --  whose billing unit has not been checked; prices are never inferred
   --  from magnitude.
   type Pricing_Unit is
     (Unknown_Pricing,
      Per_Audio_Second,
      Per_Audio_Hour,
      Per_Million_Tokens);

   type Route_Info is record
      Provider_Slug : Ada.Strings.Unbounded.Unbounded_String :=
        Ada.Strings.Unbounded.Null_Unbounded_String;
      Tag : Ada.Strings.Unbounded.Unbounded_String :=
        Ada.Strings.Unbounded.Null_Unbounded_String;
      Provider_Name : Ada.Strings.Unbounded.Unbounded_String :=
        Ada.Strings.Unbounded.Null_Unbounded_String;
      Json_Supported : Boolean := False;
      --  True only for a public strict-ZDR route that supports JSON
      --  transcription and survived the overlapping-prefix guard.
      Strict_Eligible : Boolean := False;
      --  Effective USD price per Unit (discount applied), or -1 when
      --  OpenRouter supplied no fixed price.
      Price_Prompt : Long_Float := -1.0;
      Price_Completion : Long_Float := -1.0;
      Has_Price : Boolean := False;
      Unit : Pricing_Unit := Unknown_Pricing;
   end record;

   package Route_Vectors is new Ada.Containers.Vectors
     (Index_Type => Positive, Element_Type => Route_Info);

   type Model_Info is record
      Model_Id : Ada.Strings.Unbounded.Unbounded_String :=
        Ada.Strings.Unbounded.Null_Unbounded_String;
      Name : Ada.Strings.Unbounded.Unbounded_String :=
        Ada.Strings.Unbounded.Null_Unbounded_String;
      Routes : Route_Vectors.Vector;
   end record;

   package Model_Vectors is new Ada.Containers.Vectors
     (Index_Type => Positive, Element_Type => Model_Info);

   type Refresh_Result is record
      Success : Boolean := False;
      --  Retained for callers that treat a successful speech refresh as
      --  fresh routing metadata.  ZDR metadata is reported separately.
      Fresh : Boolean := False;
      --  True when the optional public ZDR catalog was available.  Speech
      --  models and standard routing remain usable when this is False.
      Zdr_Loaded : Boolean := False;
      Models : Model_Vectors.Vector;
      --  Sanitized diagnostic; never contains response bodies or creds.
      Error_Message : Ada.Strings.Unbounded.Unbounded_String :=
        Ada.Strings.Unbounded.Null_Unbounded_String;
   end record;

   --  Explicit endpoint injection.  Empty Api_Key resolves through
   --  LLM.Settings.Resolve_Api_Key ("openrouter").  Base_Url must be the
   --  production HTTPS origin or a loopback HTTP(S) origin used by tests.
   type Client_Config is record
      Base_Url : Ada.Strings.Unbounded.Unbounded_String :=
        Ada.Strings.Unbounded.To_Unbounded_String (Production_Base_Url);
      Api_Key : Ada.Strings.Unbounded.Unbounded_String :=
        Ada.Strings.Unbounded.Null_Unbounded_String;
   end record;

   Default_Client_Config : constant Client_Config :=
     (Base_Url =>
        Ada.Strings.Unbounded.To_Unbounded_String (Production_Base_Url),
      Api_Key => Ada.Strings.Unbounded.Null_Unbounded_String);

   type Transcription_Status is
     (Ok,
      Invalid_Input,
      Missing_Api_Key,
      No_Fresh_Eligibility,
      Refresh_Failed,
      Canceled,
      Timeout,
      Transport_Error,
      Http_Error,
      Invalid_Response,
      Response_Too_Large);

   type Transcription_Result is record
      Ok : Boolean := False;
      Status : Transcription_Status := Invalid_Input;
      Text : Ada.Strings.Unbounded.Unbounded_String :=
        Ada.Strings.Unbounded.Null_Unbounded_String;
      --  Sanitized actionable diagnostic; never echoes server bodies,
      --  headers, audio bytes, or credentials.
      Error_Message : Ada.Strings.Unbounded.Unbounded_String :=
        Ada.Strings.Unbounded.Null_Unbounded_String;
      Http_Status : Natural := 0;
   end record;

   --  True when the model has at least one JSON-capable route and, when
   --  Require_ZDR is true, at least one guarded strict-ZDR route.
   function Eligible
     (Model : Model_Info;
      Require_ZDR : Boolean) return Boolean;

   --  Comma-separated provider display names for the active policy.  If no
   --  route is eligible under Require_ZDR, all JSON-capable providers are
   --  returned so the picker can explain which providers serve the model.
   function Provider_Text
     (Model : Model_Info;
      Require_ZDR : Boolean) return String;

   --  Public-evidence explanation for the active policy.
   function Eligibility_Reason
     (Model : Model_Info;
      Require_ZDR : Boolean;
      Zdr_Loaded : Boolean) return String;

   --  Fetch current public speech metadata, best-effort optional ZDR
   --  metadata, and provider/endpoint pricing.  Call on a worker; public
   --  route evidence does not confirm account settings.  A ZDR fetch
   --  failure does not fail standard routing.
   procedure Discover
     (Result : out Refresh_Result;
      Abort_Check : LLM.Tools.Abort_Flag_Access := null;
      Config : Client_Config := Default_Client_Config);

   --  Submit one completed WAV recording.  Before any POST, fresh metadata
   --  is re-established for the exact model.
   --
   --  When Require_ZDR is true, provider.zdr, data_collection: deny, and a
   --  provider.only allowlist restricted to verified strict routes are sent.
   --  When Require_ZDR is false, no provider restrictions are sent: standard
   --  OpenRouter routing applies, including ordinary provider fallbacks.
   --  Production uses https://openrouter.ai with the resolved OpenRouter
   --  credential; Config supplies only explicit loopback test injection.
   --  Never performs automatic retries or model/format fallback.
   procedure Transcribe
     (WAV_Bytes : String;
      Model_Id : String;
      Result : out Transcription_Result;
      Abort_Check : LLM.Tools.Abort_Flag_Access := null;
      Config : Client_Config := Default_Client_Config;
      Before_Upload : access function return Boolean := null;
      Require_ZDR : Boolean := True);

   --  Bounded-memory source for a single finalized RIFF/WAV. Read_WAV
   --  returns exactly Count bytes at a zero-based Offset. No assumed
   --  provider upload-size limit is applied.
   procedure Transcribe
     (WAV_Size : Interfaces.Unsigned_64;
      Read_WAV : not null access function
        (Offset : Interfaces.Unsigned_64; Count : Natural) return String;
      Model_Id : String;
      Result : out Transcription_Result;
      Abort_Check : LLM.Tools.Abort_Flag_Access := null;
      Config : Client_Config := Default_Client_Config;
      Before_Upload : access function return Boolean := null;
      Require_ZDR : Boolean := True);

end LLM.Transcription;
