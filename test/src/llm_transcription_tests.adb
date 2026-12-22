with AUnit.Assertions;
with AUnit.Test_Caller;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with GNATCOLL.JSON; use GNATCOLL.JSON;
with LLM.Transcription; use LLM.Transcription;
with LLM.Tools;
with Test_HTTP_Server;

package body LLM_Transcription_Tests is
   use AUnit.Assertions;
   use type Transcription_Status;
   Models_JSON : constant String :=
       "{""data"":[{""id"":""safe/model"",""name"":""Safe Speech"",""endpoints"":[{""provider_slug"":""strict"",""provider_name"":""Strict Provider"",""output_modalities"":[{""type"":""transcription"",""supported_parameters"":{""response_format"":{""type"":""enum"",""values"":[""json""]}}}]}]},{""id"":""unsafe/model"",""name"":""Unsafe Speech"",""endpoints"":[{""provider_slug"":""leaky"",""provider_name"":""Leaky Provider"",""output_modalities"":[{""type"":""transcription"",""supported_parameters"":{""response_format"":{""type"":""enum"",""values"":[""json""]}}}]}]},{""id"":""prefix/model"",""name"":""Prefix Speech"",""endpoints"":[{""provider_slug"":""base"",""provider_name"":""Base Provider"",""output_modalities"":[{""type"":""transcription"",""supported_parameters"":{""response_format"":{""type"":""enum"",""values"":[""json""]}}}]},{""provider_slug"":""base/variant"",""provider_name"":""Variant Provider"",""output_modalities"":[{""type"":""transcription"",""supported_parameters"":{""response_format"":{""type"":""enum"",""values"":[""json""]}}}]}]}]}";
   ZDR_JSON : constant String :=
       "{""data"":[{""model_id"":""safe/model"",""tag"":""strict"",""provider_name"":""Strict Provider"",""safety_retention"":false,""pricing"":{""prompt"":""0.00000333"",""completion"":""0"",""discount"":0}},{""model_id"":""unsafe/model"",""tag"":""leaky"",""provider_name"":""Leaky Provider"",""safety_retention"":true,""pricing"":{""prompt"":""0.00000333"",""completion"":""0"",""discount"":0}},{""model_id"":""prefix/model"",""tag"":""base"",""provider_name"":""Base Provider"",""safety_retention"":false,""pricing"":{""prompt"":""0.00000333"",""completion"":""0"",""discount"":0}},{""model_id"":""prefix/model"",""tag"":""base/variant"",""provider_name"":""Variant Provider"",""safety_retention"":false,""pricing"":{""prompt"":""0.00000333"",""completion"":""0"",""discount"":0}}]}";
   Price_Models_JSON : constant String :=
       "{""data"":[{""id"":""openai/gpt-4o-transcribe"",""name"":""GPT-4o Transcribe"",""endpoints"":[{""provider_slug"":""openai"",""provider_name"":""OpenAI"",""output_modalities"":[{""type"":""transcription"",""supported_parameters"":{""response_format"":{""type"":""enum"",""values"":[""json""]}}}]}]}]}";
   Price_ZDR_JSON : constant String := "{""data"":[]}";
   Price_Endpoints_JSON : constant String :=
       "{""data"":{""endpoints"":[{""tag"":""openai"",""provider_name"":""OpenAI"",""pricing"":{""prompt"":""0.0000025"",""completion"":""0.00001"",""discount"":0}}]}}";
   Nul4 : constant String (1 .. 4) := (others => Character'Val (0));
   Nul28 : constant String (1 .. 28) := (others => Character'Val (0));
   WAV : constant String := "RIFF" & Nul4 & "WAVEfmt " & Nul28 & "data";

   Preset_Flag : aliased LLM.Tools.Abort_Flag;

   protected Capture is
      procedure Add (Req : Test_HTTP_Server.Request);
      procedure Reset;
      function Count return Natural;
      function Last return Unbounded_String;
   private
      N : Natural := 0;
      Saved_Body : Unbounded_String;
   end Capture;
   protected body Capture is
      procedure Add (Req : Test_HTTP_Server.Request) is
      begin
         N := N + 1;
         Saved_Body := Req.Body_Data;
      end Add;
      procedure Reset is
      begin
         N := 0;
         Saved_Body := Null_Unbounded_String;
      end Reset;
      function Count return Natural is (N);
      function Last return Unbounded_String is (Saved_Body);
   end Capture;

   procedure Handler (Req : Test_HTTP_Server.Request;
                      Res : out Test_HTTP_Server.Response) is
   begin
      if To_String (Req.Path) = Speech_Models_Path then
         Res.Body_Data := To_Unbounded_String (Models_JSON);
      elsif To_String (Req.Path) = Zdr_Routes_Path then
         Res.Body_Data := To_Unbounded_String (ZDR_JSON);
      else
         Capture.Add (Req);
         Res.Body_Data := To_Unbounded_String ("{""text"":""hello world""}");
      end if;
   end Handler;

   procedure Test_Strict_Transcription (T : in out Test) is
      pragma Unreferenced (T);
      Server : Test_HTTP_Server.Server (Handler'Unrestricted_Access);
      C : Client_Config := Default_Client_Config;
      Result : Transcription_Result;
   begin
      Capture.Reset;
      Server.Bind (18_812);
      C.Base_Url := To_Unbounded_String ("http://127.0.0.1:18812");
      C.Api_Key := To_Unbounded_String ("fixture-key");
      Transcribe (WAV, "safe/model", Result, Config => C);
      Server.Stop;
      Assert (Result.Ok, "safe strict transcription should succeed");
      Assert (To_String (Result.Text) = "hello world", "transcript copied");
      Assert (Capture.Count = 1, "one upload request");
      declare
         Req : constant JSON_Value := Read (To_String (Capture.Last));
         Provider : constant JSON_Value := Req.Get ("provider");
         Only : constant JSON_Value := Provider.Get ("only");
      begin
         Assert (Provider.Get ("zdr").Get, "zdr true required");
         Assert (String' (Provider.Get ("data_collection").Get) = "deny",
                 "no collection");
         Assert (String' (Get (Only.Get, 1).Get) = "strict",
                 "only strict provider allowed");
         Assert (String' (Req.Get ("input_audio").Get ("format").Get) = "wav",
                 "WAV format");
         Assert (String' (Req.Get ("input_audio").Get ("data").Get)'Length > 0,
                 "audio encoded");
      end;
   end Test_Strict_Transcription;

   procedure Test_Ineligible_Model (T : in out Test) is
      pragma Unreferenced (T);
      Server : Test_HTTP_Server.Server (Handler'Unrestricted_Access);
      C : Client_Config := Default_Client_Config;
      Result : Transcription_Result;
   begin
      Capture.Reset;
      Server.Bind (18_813);
      C.Base_Url := To_Unbounded_String ("http://127.0.0.1:18813");
      C.Api_Key := To_Unbounded_String ("fixture-key");
      Transcribe (WAV, "unsafe/model", Result, Config => C);
      Server.Stop;
      Assert (not Result.Ok and then Result.Status = No_Fresh_Eligibility,
              "unsafe route must be rejected");
      Assert (Capture.Count = 0, "no audio upload for unsafe route");
   end Test_Ineligible_Model;

   procedure Test_Upload_Veto (T : in out Test) is
      pragma Unreferenced (T);
      Server : Test_HTTP_Server.Server (Handler'Unrestricted_Access);
      C : Client_Config := Default_Client_Config;
      Result : Transcription_Result;
      function Veto return Boolean is (False);
   begin
      Capture.Reset;
      Server.Bind (18_814);
      C.Base_Url := To_Unbounded_String ("http://127.0.0.1:18814");
      C.Api_Key := To_Unbounded_String ("fixture-key");
      Transcribe (WAV, "safe/model", Result, Config => C,
                  Before_Upload => Veto'Access);
      Server.Stop;
      Assert (Result.Status = Canceled, "veto cancels upload");
      Assert (Capture.Count = 0, "no audio upload when vetoed");
   end Test_Upload_Veto;

   procedure Test_HTTP_Error_Is_Sanitized (T : in out Test) is
      pragma Unreferenced (T);
      procedure Denied (Req : Test_HTTP_Server.Request;
                        Res : out Test_HTTP_Server.Response) is
      begin
         if To_String (Req.Path) = Speech_Models_Path then
            Res.Body_Data := To_Unbounded_String (Models_JSON);
         elsif To_String (Req.Path) = Zdr_Routes_Path then
            Res.Body_Data := To_Unbounded_String (ZDR_JSON);
         else
            Res.Status := 401;
            Res.Body_Data := To_Unbounded_String ("leaked-secret-body");
         end if;
      end Denied;
      Server : Test_HTTP_Server.Server (Denied'Unrestricted_Access);
      C : Client_Config := Default_Client_Config;
      Result : Transcription_Result;
   begin
      Server.Bind (18_815);
      C.Base_Url := To_Unbounded_String ("http://127.0.0.1:18815");
      C.Api_Key := To_Unbounded_String ("fixture-key");
      Transcribe (WAV, "safe/model", Result, Config => C);
      Server.Stop;
      Assert (Result.Status = Http_Error and then not Result.Ok,
              "401 maps to sanitized HTTP error");
      Assert (Ada.Strings.Fixed.Index
        (To_String (Result.Error_Message), "leaked-secret-body") = 0,
        "error must not echo response body");
   end Test_HTTP_Error_Is_Sanitized;

   procedure Test_Prefix_Guard (T : in out Test) is
      pragma Unreferenced (T);
      Server : Test_HTTP_Server.Server (Handler'Unrestricted_Access);
      C : Client_Config := Default_Client_Config;
      Result : Transcription_Result;
   begin
      Capture.Reset;
      Server.Bind (18_816);
      C.Base_Url := To_Unbounded_String ("http://127.0.0.1:18816");
      C.Api_Key := To_Unbounded_String ("fixture-key");
      Transcribe (WAV, "prefix/model", Result, Config => C);
      Server.Stop;
      Assert (Result.Ok, "the specific route remains usable");
      Assert (Capture.Count = 1, "one safe upload");
      declare
         Req : constant JSON_Value := Read (To_String (Capture.Last));
         Only : constant JSON_Value := Req.Get ("provider").Get ("only");
         Values : constant JSON_Array := Only.Get;
      begin
         Assert (Length (Values) = 1
                 and then String' (Get (Values, 1).Get) = "base/variant",
                 "broad provider base must not survive the prefix guard");
      end;
   end Test_Prefix_Guard;

   procedure Test_Preset_Cancel (T : in out Test) is
      pragma Unreferenced (T);
      C : Client_Config := Default_Client_Config;
      Result : Transcription_Result;
   begin
      Preset_Flag.Set;
      C.Base_Url := To_Unbounded_String ("http://127.0.0.1:18817");
      C.Api_Key := To_Unbounded_String ("fixture-key");
      Transcribe (WAV, "safe/model", Result, Abort_Check => Preset_Flag'Access,
                  Config => C);
      Assert (Result.Status = Canceled, "pre-set cancellation stops discovery");
   end Test_Preset_Cancel;

   procedure Test_Standard_Transcription (T : in out Test) is
      pragma Unreferenced (T);
      Server : Test_HTTP_Server.Server (Handler'Unrestricted_Access);
      C : Client_Config := Default_Client_Config;
      Result : Transcription_Result;
   begin
      Capture.Reset;
      Server.Bind (18_818);
      C.Base_Url := To_Unbounded_String ("http://127.0.0.1:18818");
      C.Api_Key := To_Unbounded_String ("fixture-key");
      Transcribe (WAV, "unsafe/model", Result, Config => C,
                  Require_ZDR => False);
      Server.Stop;
      Assert (Result.Ok, "standard routing may use a non-ZDR route");
      Assert (Capture.Count = 1, "one standard upload request");
      declare
         Req : constant JSON_Value := Read (To_String (Capture.Last));
      begin
         Assert (not Req.Has_Field ("provider"),
                 "standard routing sends no provider restrictions");
      end;
   end Test_Standard_Transcription;

   procedure Test_Discover_Prices (T : in out Test) is
      pragma Unreferenced (T);
      procedure Price_Handler
        (Req : Test_HTTP_Server.Request;
         Res : out Test_HTTP_Server.Response)
      is
      begin
         if To_String (Req.Path) = Speech_Models_Path then
            Res.Body_Data := To_Unbounded_String (Price_Models_JSON);
         elsif To_String (Req.Path) = Zdr_Routes_Path then
            Res.Body_Data := To_Unbounded_String (Price_ZDR_JSON);
         elsif To_String (Req.Path) =
           Model_Endpoints_Path & "openai/gpt-4o-transcribe/endpoints"
         then
            Res.Body_Data := To_Unbounded_String (Price_Endpoints_JSON);
         else
            Res.Body_Data := To_Unbounded_String ("{""text"":""unused""}");
         end if;
      end Price_Handler;
      Server : Test_HTTP_Server.Server (Price_Handler'Unrestricted_Access);
      C : Client_Config := Default_Client_Config;
      Result : Refresh_Result;
   begin
      Server.Bind (18_819);
      C.Base_Url := To_Unbounded_String ("http://127.0.0.1:18819");
      C.Api_Key := To_Unbounded_String ("fixture-key");
      Discover (Result, Config => C);
      Server.Stop;
      Assert (Result.Success and then Result.Zdr_Loaded,
              "speech and empty ZDR catalogs load");
      Assert (Natural (Result.Models.Length) = 1, "one priced model loaded");
      declare
         M : constant Model_Info := Result.Models.Element (1);
         R : constant Route_Info := M.Routes.Element (1);
      begin
         Assert (R.Has_Price, "endpoint pricing fetched");
         Assert (R.Unit = Per_Million_Tokens, "explicit token unit");
         Assert (abs (R.Price_Prompt - 0.0000025) < 1.0E-12,
                 "input token price parsed");
         Assert (abs (R.Price_Completion - 0.00001) < 1.0E-12,
                 "output token price parsed");
         Assert (Eligible (M, False) and then not Eligible (M, True),
                 "standard routing available without strict ZDR");
         Assert (Provider_Text (M, False) = "OpenAI", "provider display name");
      end;
   end Test_Discover_Prices;

   procedure Test_Discover_ZDR_Optional (T : in out Test) is
      pragma Unreferenced (T);
      procedure No_ZDR
        (Req : Test_HTTP_Server.Request;
         Res : out Test_HTTP_Server.Response)
      is
      begin
         if To_String (Req.Path) = Speech_Models_Path then
            Res.Body_Data := To_Unbounded_String (Models_JSON);
         else
            Res.Status := 500;
            Res.Body_Data := To_Unbounded_String ("unavailable");
         end if;
      end No_ZDR;
      Server : Test_HTTP_Server.Server (No_ZDR'Unrestricted_Access);
      C : Client_Config := Default_Client_Config;
      Result : Refresh_Result;
   begin
      Server.Bind (18_820);
      C.Base_Url := To_Unbounded_String ("http://127.0.0.1:18820");
      C.Api_Key := To_Unbounded_String ("fixture-key");
      Discover (Result, Config => C);
      Server.Stop;
      Assert (Result.Success, "speech catalog succeeds without ZDR catalog");
      Assert (not Result.Zdr_Loaded, "ZDR catalog failure is recorded");
      Assert (Natural (Result.Models.Length) = 3, "speech models remain usable");
      Assert (Eligible (Result.Models.Element (1), False),
              "standard routing remains available");
      Assert (not Eligible (Result.Models.Element (1), True),
              "strict ZDR requires ZDR metadata");
   end Test_Discover_ZDR_Optional;

   package Caller is new AUnit.Test_Caller (Test);
   function Suite return AUnit.Test_Suites.Access_Test_Suite is
      R : constant AUnit.Test_Suites.Access_Test_Suite :=
        AUnit.Test_Suites.New_Suite;
   begin
      R.Add_Test (Caller.Create ("LLM.Transcription strict request",
                                 Test_Strict_Transcription'Access));
      R.Add_Test (Caller.Create ("LLM.Transcription refuses unsafe route",
                                 Test_Ineligible_Model'Access));
      R.Add_Test (Caller.Create ("LLM.Transcription honors upload veto",
                                 Test_Upload_Veto'Access));
      R.Add_Test (Caller.Create ("LLM.Transcription sanitized HTTP error",
                                 Test_HTTP_Error_Is_Sanitized'Access));
      R.Add_Test (Caller.Create ("LLM.Transcription rejects provider overlap",
                                 Test_Prefix_Guard'Access));
      R.Add_Test (Caller.Create ("LLM.Transcription pre-set cancel",
                                 Test_Preset_Cancel'Access));
      R.Add_Test (Caller.Create ("LLM.Transcription standard routing",
                                 Test_Standard_Transcription'Access));
      R.Add_Test (Caller.Create ("LLM.Transcription endpoint prices",
                                 Test_Discover_Prices'Access));
      R.Add_Test (Caller.Create ("LLM.Transcription optional ZDR discovery",
                                 Test_Discover_ZDR_Optional'Access));
      return R;
   end Suite;
end LLM_Transcription_Tests;
