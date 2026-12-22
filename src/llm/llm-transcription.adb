with Ada.Exceptions;
with Ada.Streams; use Ada.Streams;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Coyote_Utils;
with GNATCOLL.Coders;
with GNATCOLL.Coders.Base64;
with GNATCOLL.JSON; use GNATCOLL.JSON;
with LLM.HTTP;
with LLM.Settings;

package body LLM.Transcription is
   use type LLM.Tools.Abort_Flag_Access;
   use type Interfaces.Unsigned_64;
   Malformed, Too_Large, Encoding_Canceled : exception;

   type ZDR_Match is record
      Found : Boolean := False;
      Duplicate : Boolean := False;
      Policy_Valid : Boolean := False;
      Safety_Retention : Boolean := False;
      Provider_Name : Unbounded_String := Null_Unbounded_String;
      Has_Price : Boolean := False;
      Price_Prompt : Long_Float := -1.0;
      Price_Completion : Long_Float := -1.0;
   end record;

   function Str (Obj : JSON_Value; Key : String) return String;
   function Arr (Obj : JSON_Value; Key : String) return JSON_Array;
   function Prefix (Text, Head : String) return Boolean;
   function Valid_Id (Id : String; Maximum : Positive) return Boolean;
   function Valid_Config (Config : Client_Config) return Boolean;
   function Aborted (Flag : LLM.Tools.Abort_Flag_Access) return Boolean;
   Input_Chunk_Size : constant := 3 * 4_096;
   Encoded_Chunk_Size : constant := 4 * (Input_Chunk_Size / 3);
   function Base64 (Data : String) return String
   with Pre => Data'Length in 1 .. Input_Chunk_Size;
   function Get_JSON
     (Config : Client_Config; Path : String;
      Flag : LLM.Tools.Abort_Flag_Access) return JSON_Value;
   function Get_Public
     (Config : Client_Config; Path : String;
      Flag : LLM.Tools.Abort_Flag_Access) return JSON_Array;
   function Supports_JSON (Endpoint : JSON_Value) return Boolean;
   function Pricing_Unit_For (Model_Id : String) return Pricing_Unit;
   procedure Parse_Number
     (Obj : JSON_Value; Key : String;
      Value : out Long_Float; Present : out Boolean);
   procedure Apply_Pricing
     (Endpoint : JSON_Value; Model_Id : String; Route : in out Route_Info);
   function Find_ZDR
     (Routes : JSON_Array; Model, Tag : String) return ZDR_Match;
   function Collect
     (Item : JSON_Value; Routes : JSON_Array) return Model_Info;
   procedure Fetch_Model_Prices
     (Config : Client_Config; Model : in out Model_Info;
      Flag : LLM.Tools.Abort_Flag_Access);
   function Needs_Price (Model : Model_Info) return Boolean;

   function Str (Obj : JSON_Value; Key : String) return String is
   begin
      if Obj.Kind /= JSON_Object_Type or else not Obj.Has_Field (Key) then
         return "";
      end if;
      declare
         V : constant JSON_Value := Obj.Get (Key);
      begin
         return (if V.Kind = JSON_String_Type then V.Get else "");
      end;
   end Str;

   function Arr (Obj : JSON_Value; Key : String) return JSON_Array is
      V : JSON_Value;
   begin
      if Obj.Kind /= JSON_Object_Type or else not Obj.Has_Field (Key) then
         raise Malformed;
      end if;
      V := Obj.Get (Key);
      if V.Kind /= JSON_Array_Type then
         raise Malformed;
      end if;
      return V.Get;
   end Arr;

   function Prefix (Text, Head : String) return Boolean is
     (Text'Length >= Head'Length
      and then Text (Text'First .. Text'First + Head'Length - 1) = Head);

   function Valid_Id (Id : String; Maximum : Positive) return Boolean is
     (Id'Length in 1 .. Maximum
      and then (for all C of Id => C in 'a' .. 'z' | 'A' .. 'Z' |
                '0' .. '9' | '-' | '_' | '.' | '/' | ':'));

   function Valid_Config (Config : Client_Config) return Boolean is
      URL : constant String := To_String (Config.Base_Url);
      Local_Origin : constant String := "http://127.0.0.1:";
   begin
      if URL = Production_Base_Url then
         return True;
      end if;
      if not Prefix (URL, Local_Origin)
        or else URL'Length not in Local_Origin'Length + 1 ..
          Local_Origin'Length + 5
        or else Length (Config.Api_Key) = 0
      then
         return False;
      end if;
      return (for all I in Local_Origin'Length + 1 .. URL'Last =>
                URL (I) in '0' .. '9');
   end Valid_Config;

   function Aborted (Flag : LLM.Tools.Abort_Flag_Access) return Boolean is
     (Flag /= null and then Flag.Requested);

   function Base64 (Data : String) return String is
      package Codec renames GNATCOLL.Coders.Base64;
      Encoder : Codec.Encoder_Type;
      Input : Stream_Element_Array (1 .. Stream_Element_Offset (Data'Length));
      Output : Stream_Element_Array (1 .. Encoded_Chunk_Size + 1);
      In_Last, Out_Last : Stream_Element_Offset;
   begin
      for I in Input'Range loop
         Input (I) := Character'Pos (Data (Data'First + Integer (I) - 1));
      end loop;
      Codec.Initialize (Encoder);
      Codec.Transcode
        (Coder => Encoder, In_Data => Input, In_Last => In_Last,
         Out_Data => Output, Out_Last => Out_Last,
         Flush => GNATCOLL.Coders.Finish);
      if In_Last /= Input'Last
        or else Out_Last /= Stream_Element_Offset (4 * ((Data'Length + 2) / 3))
        or else not Codec.Finished (Encoder)
      then
         raise Malformed;
      end if;
      return Text : String (1 .. Integer (Out_Last)) do
         for I in Text'Range loop
            Text (I) := Character'Val (Output (Stream_Element_Offset (I)));
         end loop;
      end return;
   end Base64;

   function Get_JSON
     (Config : Client_Config; Path : String;
      Flag : LLM.Tools.Abort_Flag_Access) return JSON_Value
   is
      Headers : HTTP.Header_List;
      Status : Natural;
      Payload : Unbounded_String;
      procedure Chunk (Data : String);
      procedure Chunk (Data : String) is
      begin
         if Data'Length > Max_Catalog_Response_Bytes - Length (Payload) then
            raise Too_Large;
         end if;
         Append (Payload, Data);
      end Chunk;
   begin
      if Aborted (Flag) then
         raise Malformed;
      end if;
      HTTP.Get
        (To_String (Config.Base_Url) & Path, Headers, Chunk'Access, Status,
         Flag, Connect_Timeout_Seconds, Total_Timeout_Seconds);
      if Status /= 200 then
         raise Malformed;
      end if;
      return Read (To_String (Payload));
   end Get_JSON;

   function Get_Public
     (Config : Client_Config; Path : String;
      Flag : LLM.Tools.Abort_Flag_Access) return JSON_Array
   is
   begin
      return Arr (Get_JSON (Config, Path, Flag), "data");
   end Get_Public;

   function Supports_JSON (Endpoint : JSON_Value) return Boolean is
      Outputs : constant JSON_Array := Arr (Endpoint, "output_modalities");
   begin
      for I in 1 .. Length (Outputs) loop
         declare
            O : constant JSON_Value := Get (Outputs, I);
         begin
            if Str (O, "type") = "transcription" then
               declare
                  Params : constant JSON_Value := O.Get ("supported_parameters");
                  Format : constant JSON_Value := Params.Get ("response_format");
                  Values : constant JSON_Array := Arr (Format, "values");
               begin
                  for J in 1 .. Length (Values) loop
                     declare
                        V : constant JSON_Value := Get (Values, J);
                        S : constant String :=
                          (if V.Kind = JSON_String_Type then V.Get else "");
                     begin
                        if S = "json" then
                           return True;
                        end if;
                     end;
                  end loop;
               end;
            end if;
         end;
      end loop;
      return False;
   exception
      when others => return False;
   end Supports_JSON;

   function Pricing_Unit_For (Model_Id : String) return Pricing_Unit is
   begin
      --  Explicit current-catalog unit metadata.  Unknown models deliberately
      --  remain Unknown_Pricing rather than depending on price magnitude.
      if Model_Id = "microsoft/mai-transcribe-2"
        or else Model_Id = "microsoft/mai-transcribe-2.5"
        or else Model_Id = "microsoft/azure-llm-speech"
      then
         return Per_Audio_Hour;
      elsif Model_Id = "qwen/qwen-audio-3.1-asr-flash"
        or else Model_Id = "qwen/qwen-audio-3.1-asr-flash-filetrans"
        or else Model_Id = "google/gemini-3.5-transcribe"
        or else Model_Id = "openai/gpt-4o-transcribe"
        or else Model_Id = "openai/gpt-4o-mini-transcribe"
      then
         return Per_Million_Tokens;
      elsif Model_Id = "assemblyai/universal-3-5-pro"
        or else Model_Id = "assemblyai/universal-3-6-pro"
        or else Model_Id = "cohere/transcribe-2"
        or else Model_Id = "cohere/transcribe-2-nano"
        or else Model_Id = "deepgram/nova-3"
        or else Model_Id = "elevenlabs/scribe-v2"
        or else Model_Id = "elevenlabs/scribe-v2-medical"
        or else Model_Id = "elevenlabs/scribe-v3"
        or else Model_Id = "fish-audio/transcribe-1"
        or else Model_Id = "fish-audio/transcribe-1-pro"
        or else Model_Id = "google/chirp-3"
        or else Model_Id = "inworld/inworld-stt-1.5"
        or else Model_Id = "meta/muse-voice-transcribe-1.0"
        or else Model_Id = "mistralai/voxtral-mini-3b-2507"
        or else Model_Id = "mistralai/voxtral-mini-transcribe"
        or else Model_Id = "mistralai/voxtral-mini-transcribe-3-0"
        or else Model_Id = "mistralai/voxtral-mini-transcribe-3-1"
        or else Model_Id = "mistralai/voxtral-small-24b-2507-stt"
        or else Model_Id = "mistralai/voxtral-small-transcribe-3-0"
        or else Model_Id = "mistralai/voxtral-small-transcribe-3-1"
        or else Model_Id = "moondream/parakeet-ultra"
        or else Model_Id = "nvidia/nemotron-3.5-asr-streaming-multilingual-0.6b"
        or else Model_Id = "nvidia/nemotron-3.5-transcribe"
        or else Model_Id = "nvidia/parakeet-tdt-0.6b-v3"
        or else Model_Id = "openai/gpt-transcribe"
        or else Model_Id = "openai/whisper-1"
        or else Model_Id = "openai/whisper-large-v3"
        or else Model_Id = "openai/whisper-large-v3-turbo"
        or else Model_Id = "qwen/qwen3-asr-0.6b"
        or else Model_Id = "qwen/qwen3-asr-1.7b"
        or else Model_Id = "stepfun/stepaudio-3-asr-max"
        or else Model_Id = "x-ai/grok-stt-2.0"
      then
         return Per_Audio_Second;
      else
         return Unknown_Pricing;
      end if;
   end Pricing_Unit_For;

   procedure Parse_Number
     (Obj : JSON_Value; Key : String;
      Value : out Long_Float; Present : out Boolean)
   is
      V : JSON_Value;
   begin
      Value := -1.0;
      Present := False;
      if Obj.Kind /= JSON_Object_Type or else not Obj.Has_Field (Key) then
         return;
      end if;
      V := Obj.Get (Key);
      if V.Kind = JSON_String_Type then
         declare
            Text : constant String := V.Get;
         begin
            if Text'Length = 0 then
               return;
            end if;
            Value := Long_Float'Value (Text);
            Present := Value >= 0.0;
         exception
            when others =>
               Value := -1.0;
               Present := False;
         end;
      elsif V.Kind = JSON_Int_Type then
         Value := Long_Float (Long_Integer'(V.Get));
         Present := Value >= 0.0;
      elsif V.Kind = JSON_Float_Type then
         Value := Get_Long_Float (Obj, Key);
         Present := Value >= 0.0;
      end if;
   end Parse_Number;

   procedure Apply_Pricing
     (Endpoint : JSON_Value; Model_Id : String; Route : in out Route_Info)
   is
      P, C, D : Long_Float;
      PP, CP, DP : Boolean;
   begin
      if Endpoint.Kind /= JSON_Object_Type
        or else not Endpoint.Has_Field ("pricing")
      then
         return;
      end if;
      declare
         Pricing : constant JSON_Value := Endpoint.Get ("pricing");
      begin
         if Pricing.Kind /= JSON_Object_Type then
            return;
         end if;
         Parse_Number (Pricing, "prompt", P, PP);
         if not PP then
            return;
         end if;
         Parse_Number (Pricing, "completion", C, CP);
         if not CP then
            C := 0.0;
         end if;
         Parse_Number (Pricing, "discount", D, DP);
         if not DP or else D < 0.0 or else D > 1.0 then
            D := 0.0;
         end if;
         Route.Price_Prompt := P * (1.0 - D);
         Route.Price_Completion := C * (1.0 - D);
         Route.Has_Price := True;
         Route.Unit := Pricing_Unit_For (Model_Id);
      end;
   end Apply_Pricing;

   function Find_ZDR
     (Routes : JSON_Array; Model, Tag : String) return ZDR_Match
   is
      Result : ZDR_Match;
   begin
      for I in 1 .. Length (Routes) loop
         declare
            R : constant JSON_Value := Get (Routes, I);
         begin
            if Str (R, "model_id") = Model and then Str (R, "tag") = Tag then
               if Result.Found then
                  Result.Duplicate := True;
               end if;
               Result.Found := True;
               if R.Has_Field ("safety_retention") then
                  declare
                     Policy : constant JSON_Value := R.Get ("safety_retention");
                  begin
                     if Policy.Kind = JSON_Boolean_Type then
                        Result.Policy_Valid := True;
                        Result.Safety_Retention := Policy.Get;
                     else
                        Result.Policy_Valid := False;
                     end if;
                  end;
               else
                  Result.Policy_Valid := False;
               end if;
               declare
                  Provider : constant String := Str (R, "provider_name");
                  Price_Route : Route_Info;
               begin
                  if Provider'Length in 1 .. Max_Name_Length then
                     Result.Provider_Name := To_Unbounded_String
                       (Coyote_Utils.Sanitize_UTF8 (Provider));
                  end if;
                  Apply_Pricing (R, Model, Price_Route);
                  if Price_Route.Has_Price then
                     Result.Has_Price := True;
                     Result.Price_Prompt := Price_Route.Price_Prompt;
                     Result.Price_Completion := Price_Route.Price_Completion;
                  end if;
               end;
            end if;
         end;
      end loop;
      return Result;
   end Find_ZDR;

   function Collect
     (Item : JSON_Value; Routes : JSON_Array) return Model_Info
   is
      Id : constant String := Str (Item, "id");
      Name : constant String := Str (Item, "name");
      Endpoints : constant JSON_Array := Arr (Item, "endpoints");
      Result : Model_Info;
   begin
      if not Valid_Id (Id, Max_Model_Id_Length)
        or else Length (Endpoints) > Max_Routes_Per_Model
      then
         raise Malformed;
      end if;
      Result.Model_Id := To_Unbounded_String (Id);
      Result.Name := To_Unbounded_String
        ((if Name'Length in 1 .. Max_Name_Length
          then Coyote_Utils.Sanitize_UTF8 (Name) else Id));
      for I in 1 .. Length (Endpoints) loop
         declare
            Endpoint : constant JSON_Value := Get (Endpoints, I);
            Slug : constant String := Str (Endpoint, "provider_slug");
            Provider : constant String := Str (Endpoint, "provider_name");
            Json : constant Boolean := Supports_JSON (Endpoint);
            Route : Route_Info;
            Match : ZDR_Match;
            Overlap : Boolean := False;
         begin
            if not Valid_Id (Slug, Max_Slug_Length) then
               raise Malformed;
            end if;
            Route.Provider_Slug := To_Unbounded_String (Slug);
            Route.Tag := To_Unbounded_String (Slug);
            Route.Provider_Name := To_Unbounded_String
              ((if Provider'Length in 1 .. Max_Name_Length
                then Coyote_Utils.Sanitize_UTF8 (Provider) else Slug));
            Route.Json_Supported := Json;
            if Json then
               Match := Find_ZDR (Routes, Id, Slug);
               if Match.Found then
                  if Length (Route.Provider_Name) = 0
                    and then Length (Match.Provider_Name) > 0
                  then
                     Route.Provider_Name := Match.Provider_Name;
                  end if;
                  if Match.Has_Price then
                     Route.Has_Price := True;
                     Route.Price_Prompt := Match.Price_Prompt;
                     Route.Price_Completion := Match.Price_Completion;
                     Route.Unit := Pricing_Unit_For (Id);
                  end if;
                  if Match.Policy_Valid
                    and then not Match.Safety_Retention
                    and then not Match.Duplicate
                  then
                     Route.Strict_Eligible := True;
                  end if;
               end if;
               --  An allowlist prefix can match other variants or regions.
               --  Reject overlap rather than depending on routing precedence.
               for J in 1 .. Length (Endpoints) loop
                  if I /= J then
                     declare
                        Other : constant String := Str
                          (Get (Endpoints, J), "provider_slug");
                     begin
                        if Valid_Id (Other, Max_Slug_Length)
                          and then (Other = Slug
                                    or else Prefix (Other, Slug & "/"))
                        then
                           Overlap := True;
                        end if;
                     end;
                  end if;
               end loop;
               if Overlap then
                  Route.Strict_Eligible := False;
               end if;
               Result.Routes.Append (Route);
            end if;
         end;
      end loop;
      return Result;
   end Collect;

   procedure Fetch_Model_Prices
     (Config : Client_Config; Model : in out Model_Info;
      Flag : LLM.Tools.Abort_Flag_Access)
   is
      Root : constant JSON_Value := Get_JSON
        (Config,
         Model_Endpoints_Path & To_String (Model.Model_Id)
         & Model_Endpoints_Suffix,
         Flag);
      Data : JSON_Value;
      Endpoints : JSON_Array;
   begin
      if Root.Kind /= JSON_Object_Type or else not Root.Has_Field ("data") then
         raise Malformed;
      end if;
      Data := Root.Get ("data");
      if Data.Kind /= JSON_Object_Type then
         raise Malformed;
      end if;
      Endpoints := Arr (Data, "endpoints");
      for I in 1 .. Length (Endpoints) loop
         declare
            Endpoint : constant JSON_Value := Get (Endpoints, I);
            Tag : constant String := Str (Endpoint, "tag");
            Provider : constant String := Str (Endpoint, "provider_name");
         begin
            if Tag'Length > 0 then
               for Index in Model.Routes.First_Index .. Model.Routes.Last_Index
               loop
                  declare
                     Route : Route_Info := Model.Routes.Element (Index);
                     Changed : Boolean := False;
                  begin
                     if To_String (Route.Tag) = Tag
                       or else To_String (Route.Provider_Slug) = Tag
                     then
                        if Length (Route.Provider_Name) = 0
                          and then Provider'Length in 1 .. Max_Name_Length
                        then
                           Route.Provider_Name := To_Unbounded_String
                             (Coyote_Utils.Sanitize_UTF8 (Provider));
                           Changed := True;
                        end if;
                        if not Route.Has_Price then
                           Apply_Pricing
                             (Endpoint, To_String (Model.Model_Id), Route);
                           if Route.Has_Price then
                              Changed := True;
                           end if;
                        end if;
                        if Changed then
                           Model.Routes.Replace_Element (Index, Route);
                        end if;
                     end if;
                  end;
               end loop;
            end if;
         end;
      end loop;
   end Fetch_Model_Prices;

   function Needs_Price (Model : Model_Info) return Boolean is
     (for some R of Model.Routes => R.Json_Supported and then not R.Has_Price);

   function Eligible
     (Model : Model_Info;
      Require_ZDR : Boolean) return Boolean
   is
   begin
      if Require_ZDR then
         return (for some R of Model.Routes =>
                   R.Json_Supported and then R.Strict_Eligible);
      else
         return (for some R of Model.Routes => R.Json_Supported);
      end if;
   end Eligible;

   function Provider_Text
     (Model : Model_Info;
      Require_ZDR : Boolean) return String
   is
      Result : Unbounded_String := Null_Unbounded_String;
      Eligible_Exists : constant Boolean := Eligible (Model, Require_ZDR);
      Include : Boolean;
   begin
      for R of Model.Routes loop
         Include := R.Json_Supported
           and then (if not Require_ZDR or else not Eligible_Exists
                     then True
                     else R.Strict_Eligible);
         if Include then
            declare
               Name : constant String := To_String (R.Provider_Name);
               Delimited : constant String := "|" & To_String (Result) & "|";
            begin
               if Name'Length > 0
                 and then Ada.Strings.Fixed.Index
                   (Delimited, "|" & Name & "|") = 0
               then
                  if Length (Result) > 0 then
                     Append (Result, ", ");
                  end if;
                  Append (Result, Name);
               end if;
            end;
         end if;
      end loop;
      return To_String (Result);
   end Provider_Text;

   function Eligibility_Reason
     (Model : Model_Info;
      Require_ZDR : Boolean;
      Zdr_Loaded : Boolean) return String
   is
      Has_JSON : constant Boolean :=
        (for some R of Model.Routes => R.Json_Supported);
      Has_Strict : constant Boolean :=
        (for some R of Model.Routes =>
           R.Json_Supported and then R.Strict_Eligible);
   begin
      if Require_ZDR then
         if Has_Strict then
            return "Strict ZDR route listed; account access may vary.";
         elsif not Has_JSON then
            return "No JSON transcription endpoint.";
         elsif not Zdr_Loaded then
            return "Strict ZDR route metadata unavailable.";
         else
            return "No unambiguous strict ZDR route supports JSON transcription.";
         end if;
      elsif Has_JSON then
         return "Standard OpenRouter routing; account policy may restrict providers.";
      else
         return "No JSON transcription endpoint.";
      end if;
   end Eligibility_Reason;

   procedure Discover
     (Result : out Refresh_Result;
      Abort_Check : LLM.Tools.Abort_Flag_Access := null;
      Config : Client_Config := Default_Client_Config)
   is
      Models : JSON_Array;
      Routes : JSON_Array := Empty_Array;
      Zdr_Loaded : Boolean := False;
      Stop_Prices : Boolean := False;
   begin
      Result := (others => <>);
      if not Valid_Config (Config) then
         raise Malformed;
      end if;
      Models := Get_Public (Config, Speech_Models_Path, Abort_Check);
      begin
         Routes := Get_Public (Config, Zdr_Routes_Path, Abort_Check);
         Zdr_Loaded := True;
      exception
         when others =>
            if Aborted (Abort_Check) then
               raise Malformed;
            end if;
            Zdr_Loaded := False;
            Routes := Empty_Array;
      end;
      if Length (Models) > Max_Models then
         raise Malformed;
      end if;
      if Zdr_Loaded and then Length (Routes) > Max_Zdr_Entries then
         Zdr_Loaded := False;
         Routes := Empty_Array;
      end if;
      for I in 1 .. Length (Models) loop
         if Aborted (Abort_Check) then
            raise Malformed;
         end if;
         declare
            Model : constant Model_Info := Collect (Get (Models, I), Routes);
         begin
            for Existing of Result.Models loop
               if Existing.Model_Id = Model.Model_Id then
                  raise Malformed;
               end if;
            end loop;
            Result.Models.Append (Model);
         end;
      end loop;
      Result.Success := True;
      Result.Fresh := True;
      Result.Zdr_Loaded := Zdr_Loaded;
      --  Fetch endpoint pricing for models whose ZDR route metadata does
      --  not already carry it.  This is best-effort and deliberately not
      --  cached; one failure stops further pricing requests.
      for Index in Result.Models.First_Index .. Result.Models.Last_Index loop
         exit when Stop_Prices;
         declare
            Model : Model_Info := Result.Models.Element (Index);
         begin
            if Needs_Price (Model) then
               begin
                  Fetch_Model_Prices (Config, Model, Abort_Check);
                  Result.Models.Replace_Element (Index, Model);
               exception
                  when others =>
                     if Aborted (Abort_Check) then
                        raise Malformed;
                     end if;
                     Stop_Prices := True;
               end;
            end if;
         end;
      end loop;
   exception
      when others =>
         Result := (others => <>);
         Result.Error_Message := To_Unbounded_String
           ((if Aborted (Abort_Check) then "Model refresh canceled."
             else "Could not refresh OpenRouter speech models."));
   end Discover;

   procedure Transcribe
     (WAV_Bytes : String;
      Model_Id : String;
      Result : out Transcription_Result;
      Abort_Check : LLM.Tools.Abort_Flag_Access := null;
      Config : Client_Config := Default_Client_Config;
      Before_Upload : access function return Boolean := null;
      Require_ZDR : Boolean := True)
   is
      function Read_WAV (Offset : Interfaces.Unsigned_64; Count : Natural)
         return String is
        (WAV_Bytes (WAV_Bytes'First + Natural (Offset) ..
                    WAV_Bytes'First + Natural (Offset) + Count - 1));
   begin
      Transcribe (Interfaces.Unsigned_64 (WAV_Bytes'Length), Read_WAV'Access,
                  Model_Id, Result, Abort_Check, Config, Before_Upload,
                  Require_ZDR);
   end Transcribe;

   procedure Transcribe
     (WAV_Size : Interfaces.Unsigned_64;
      Read_WAV : not null access function
        (Offset : Interfaces.Unsigned_64; Count : Natural) return String;
      Model_Id : String;
      Result : out Transcription_Result;
      Abort_Check : LLM.Tools.Abort_Flag_Access := null;
      Config : Client_Config := Default_Client_Config;
      Before_Upload : access function return Boolean := null;
      Require_ZDR : Boolean := True)
   is
      Models : Refresh_Result;
      Allowed : JSON_Array := Empty_Array;
      Reply : Unbounded_String;
      Overflow : Boolean := False;
      Headers : HTTP.Header_List;
      Has_JSON : Boolean := False;
      procedure Fail (Code : Transcription_Status; Message : String);
      procedure Chunk (Data : String; Status : Natural);
      procedure Fail (Code : Transcription_Status; Message : String) is
      begin
         Result.Status := Code;
         Result.Error_Message := To_Unbounded_String (Message);
      end Fail;
      procedure Chunk (Data : String; Status : Natural) is
      begin
         if Status /= 200 then
            return;
         end if;
         if Data'Length > Max_Transcription_Response_Bytes - Length (Reply) then
            Overflow := True;
            raise Too_Large;
         end if;
         Append (Reply, Data);
      end Chunk;
   begin
      Result := (others => <>);
      if not Valid_Config (Config) or else not Valid_Id (Model_Id, Max_Model_Id_Length)
        or else WAV_Size not in 46 .. 2 ** 32 + 6
        or else Read_WAV (0, 4) /= "RIFF"
        or else Read_WAV (8, 4) /= "WAVE"
      then
         Fail (Invalid_Input, "Invalid dictation recording or configuration.");
         return;
      end if;
      declare
         Key : constant String := (if Length (Config.Api_Key) /= 0
           then To_String (Config.Api_Key)
           else Settings.Resolve_Api_Key ("openrouter"));
      begin
         if Key'Length = 0 or else
           (for some C of Key => C not in '!' .. '~')
         then
            Fail (Missing_Api_Key, "Set an OpenRouter API key in Options > Providers.");
            return;
         end if;
         HTTP.Add_Header (Headers, "Authorization", "Bearer " & Key);
      end;
      Discover (Models, Abort_Check, Config);
      if Aborted (Abort_Check) then
         Fail (Canceled, "Dictation canceled; no audio uploaded.");
         return;
      elsif not Models.Success then
         Fail (Refresh_Failed, To_String (Models.Error_Message) & " No audio uploaded.");
         return;
      end if;
      for Model of Models.Models loop
         if To_String (Model.Model_Id) = Model_Id then
            for Route of Model.Routes loop
               if Route.Json_Supported then
                  Has_JSON := True;
                  if Require_ZDR and then Route.Strict_Eligible then
                     Append (Allowed, Create (To_String (Route.Tag)));
                  end if;
               end if;
            end loop;
         end if;
      end loop;
      if Require_ZDR then
         if Length (Allowed) = 0 then
            if not Models.Zdr_Loaded then
               Fail (No_Fresh_Eligibility,
                     "Strict ZDR route metadata unavailable; no audio uploaded.");
            else
               Fail (No_Fresh_Eligibility,
                     "No verified strict ZDR route; no audio uploaded.");
            end if;
            return;
         end if;
      elsif not Has_JSON then
         Fail (No_Fresh_Eligibility, "No JSON transcription route; no audio uploaded.");
         return;
      end if;
      HTTP.Add_Header (Headers, "Content-Type", "application/json");
      declare
         Req : constant JSON_Value := Create_Object;
      begin
         Req.Set_Field ("model", Model_Id);
         if Require_ZDR then
            declare
               Provider : constant JSON_Value := Create_Object;
            begin
               Provider.Set_Field ("zdr", True);
               Provider.Set_Field ("data_collection", "deny");
               Provider.Set_Field ("only", Allowed);
               Req.Set_Field ("provider", Provider);
            end;
         end if;
         declare
            Metadata : constant String := Req.Write;
            Head : constant String := "{""input_audio"":{""format"":""wav"",""data"":""";
            Tail : constant String := """}," & Metadata (Metadata'First + 1 .. Metadata'Last);
            Encoded : String (1 .. Encoded_Chunk_Size);
            Encoded_First : Positive := 1;
            Encoded_Last : Natural := 0;
            Offset : Interfaces.Unsigned_64 := 0;
            Head_Pos : Positive := Head'First;
            Tail_Pos : Positive := Tail'First;
            Length : constant Interfaces.Unsigned_64 :=
              Head'Length + 4 * ((WAV_Size + 2) / 3) + Tail'Length;
            function Fill (Data : out String) return Natural;
            function Fill (Data : out String) return Natural is
               Pos : Positive := Data'First;
               procedure Copy (Source : String; First : in out Positive);
               procedure Copy (Source : String; First : in out Positive) is
                  N : constant Natural := Natural'Min
                    (Source'Last - First + 1, Data'Last - Pos + 1);
               begin
                  if N > 0 then
                     Data (Pos .. Pos + N - 1) := Source (First .. First + N - 1);
                     First := First + N;
                     Pos := Pos + N;
                  end if;
               end Copy;
            begin
               if Aborted (Abort_Check) then
                  raise Encoding_Canceled;
               end if;
               Copy (Head, Head_Pos);
               Fill_Buffer : while Pos <= Data'Last loop
                  if Encoded_First <= Encoded_Last then
                     Copy (Encoded (1 .. Encoded_Last), Encoded_First);
                  elsif Offset < WAV_Size then
                     declare
                        Count : constant Natural := Natural
                          (Interfaces.Unsigned_64'Min
                             (Input_Chunk_Size, WAV_Size - Offset));
                        Bytes : constant String := Read_WAV (Offset, Count);
                     begin
                        if Bytes'Length /= Count then
                           raise Malformed;
                        end if;
                        Encoded_Last := 4 * ((Count + 2) / 3);
                        Encoded (1 .. Encoded_Last) := Base64 (Bytes);
                        Encoded_First := 1;
                        Offset := Offset + Interfaces.Unsigned_64 (Count);
                     end;
                  else
                     Copy (Tail, Tail_Pos);
                     exit Fill_Buffer;
                  end if;
               end loop Fill_Buffer;
               return Pos - Data'First;
            end Fill;
         begin
            if Aborted (Abort_Check) or else
              (Before_Upload /= null and then not Before_Upload.all)
            then
               Fail (Canceled, "Dictation canceled; no audio uploaded.");
               return;
            end if;
            HTTP.Post_Stream
              (To_String (Config.Base_Url) & Transcription_Path, Headers,
               Length, Fill'Access, Chunk'Access, Result.Http_Status,
               Abort_Check, Connect_Timeout_Seconds);
         end;
      end;
      if Result.Http_Status /= 200 then
         Fail (Http_Error, (case Result.Http_Status is
           when 401 | 403 => "OpenRouter denied the dictation request; check key and access.",
           when 402 => "OpenRouter credits are insufficient.",
           when 404 => (if Require_ZDR then
              "The selected strict transcription route is unavailable."
              else "The selected transcription route is unavailable."),
           when 413 => "OpenRouter rejected the WAV as too large.",
           when 429 => "OpenRouter is rate limiting dictation.",
           when others => "OpenRouter rejected the transcription request."));
         return;
      end if;
      declare
         Obj : constant JSON_Value := Read (To_String (Reply));
         Text : constant String := Str (Obj, "text");
      begin
         if (for all C of Text => C in ' ' | ASCII.HT | ASCII.CR | ASCII.LF)
           or else (for some C of Text => C = ASCII.NUL)
           or else Coyote_Utils.Sanitize_UTF8 (Text) /= Text
         then
            raise Malformed;
         end if;
         Result.Text := To_Unbounded_String (Text);
         Result.Status := Ok;
         Result.Ok := True;
      end;
   exception
      when Encoding_Canceled =>
         Fail (Canceled, "Dictation canceled; no audio uploaded.");
      when E : HTTP.Curl_Error =>
         if Overflow then
            Fail (Response_Too_Large, "Transcription response exceeded the size limit.");
         elsif Aborted (Abort_Check) then
            Fail (Canceled, "Canceled; OpenRouter may already have received audio.");
         elsif Ada.Strings.Fixed.Index
           (Ada.Exceptions.Exception_Message (E), "curl code 28") /= 0
         then
            Fail (Timeout, "Transcription timed out; audio may have been received.");
         else
            Fail (Transport_Error, "Transcription connection failed; audio may have been received.");
         end if;
      when others =>
         Fail (Invalid_Response, "Unable to process the transcription request or response.");
   end Transcribe;
end LLM.Transcription;
