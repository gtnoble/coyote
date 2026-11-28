with AUnit.Assertions;
with Ada.Calendar;
with Ada.Containers;
with Ada.Directories;
with Ada.Environment_Variables;
with AUnit.Test_Caller;
with Ada.Strings.Unbounded;         use Ada.Strings.Unbounded;
with Ada.Text_IO;
with GNATCOLL.JSON;
with Test_HTTP_Server;
with LLM.Providers.Codex.Catalogue; use LLM.Providers.Codex.Catalogue;

package body LLM_Codex_Catalogue_Tests is

   use AUnit.Assertions;
   use type Ada.Containers.Count_Type;
   use type GNATCOLL.JSON.JSON_Value_Type;

   function Current_Unix_S return Long_Long_Integer is
      use Ada.Calendar;

      Epoch : constant Time :=
        Time_Of (Year => 1_970, Month => 1, Day => 1, Seconds => 0.0);
   begin
      return Long_Long_Integer (Clock - Epoch);
   end Current_Unix_S;

   function Long_Long_Image (Value : Long_Long_Integer) return String is
      Image : constant String := Long_Long_Integer'Image (Value);
   begin
      return Image (Image'First + 1 .. Image'Last);
   end Long_Long_Image;

   procedure Restore_Env (Name : String; Was_Set : Boolean; Value : String) is
   begin
      if Was_Set then
         Ada.Environment_Variables.Set (Name, Value);
      else
         Ada.Environment_Variables.Clear (Name);
      end if;
   end Restore_Env;

   procedure Ensure_Test_Home (Home : String) is
   begin
      Ada.Directories.Create_Path (Home & "/.coyote");
   end Ensure_Test_Home;

   procedure Delete_If_Exists (Path : String) is
   begin
      if Ada.Directories.Exists (Path) then
         Ada.Directories.Delete_File (Path);
      end if;
   exception
      when others =>
         null;
   end Delete_If_Exists;

   procedure Cleanup_Test_Home (Home : String) is
      Agent_Dir : constant String := Home & "/.coyote";
   begin
      Delete_If_Exists (Agent_Dir & "/codex_models_cache.json");
      Delete_If_Exists (Agent_Dir & "/codex_models_cache.json.tmp");
      Delete_If_Exists (Agent_Dir & "/auth.json");
      Delete_If_Exists (Agent_Dir & "/auth.json.tmp");
      Delete_If_Exists (Agent_Dir & "/auth-store.lock");
      Delete_If_Exists (Agent_Dir & "/codex-refresh.lock");

      if Ada.Directories.Exists (Agent_Dir) then
         Ada.Directories.Delete_Directory (Agent_Dir);
      end if;

      if Ada.Directories.Exists (Home) then
         Ada.Directories.Delete_Directory (Home);
      end if;
   exception
      when others =>
         null;
   end Cleanup_Test_Home;

   procedure Write_File (Path : String; Content : String) is
      File : Ada.Text_IO.File_Type;
   begin
      Ada.Text_IO.Create (File, Ada.Text_IO.Out_File, Path);
      Ada.Text_IO.Put (File, Content);
      Ada.Text_IO.Close (File);
   exception
      when others =>
         if Ada.Text_IO.Is_Open (File) then
            Ada.Text_IO.Close (File);
         end if;

         raise;
   end Write_File;

   --  Credential record with a long-lived access token.
   procedure Write_Credentials (Home : String) is
   begin
      Write_File
        (Home & "/.coyote/auth.json",
         "{""codex"":{" & """type"":""oauth"","
         & """refresh"":""codex-refresh""," & """access"":""codex-access"","
         & """expires"":9999999999000," & """accountId"":""acc-catalogue""}}");
   end Write_Credentials;

   --  Backend /codex/models response body used by the live-fetch test:
   --  one listed model plus one hidden review model.
   Catalogue_Payload : constant String :=
     "{""models"":[{""slug"":""gpt-5.4-mini"","
     & """display_name"":""GPT-5.4-Mini"","
     & """description"":""Small, fast model.""," & """context_window"":272000,"
     & """visibility"":""list""}," & "{""slug"":""codex-auto-review"","
     & """display_name"":""Codex Auto Review"","
     & """description"":""Review model.""," & """context_window"":272000,"
     & """visibility"":""hide""}]}";

   function Read_Fixture_File return String is
      File    : Ada.Text_IO.File_Type;
      Content : Unbounded_String;
      Line    : String (1 .. 4_096);
      Last    : Natural;
   begin
      Ada.Text_IO.Open
        (File,
         Ada.Text_IO.In_File,
         Ada.Directories.Current_Directory & "/fixtures/codex_models.json");
      while not Ada.Text_IO.End_Of_File (File) loop
         Ada.Text_IO.Get_Line (File, Line, Last);
         Append (Content, Line (1 .. Last));
         if not Ada.Text_IO.End_Of_File (File) then
            Append (Content, (1 => ASCII.LF));
         end if;
      end loop;
      Ada.Text_IO.Close (File);
      return To_String (Content);
   exception
      when others =>
         if Ada.Text_IO.Is_Open (File) then
            Ada.Text_IO.Close (File);
         end if;

         raise;
   end Read_Fixture_File;

   function Fixture_Data_Array return String is
      Parsed : constant GNATCOLL.JSON.Read_Result :=
        GNATCOLL.JSON.Read (Read_Fixture_File);
   begin
      if not Parsed.Success then
         raise Constraint_Error with "Failed to parse Codex catalogue fixture";
      end if;

      if Parsed.Value.Kind /= GNATCOLL.JSON.JSON_Object_Type
        or else not Parsed.Value.Has_Field ("models")
      then
         raise Constraint_Error with "Fixture is missing the models field";
      end if;

      return GNATCOLL.JSON.Write (Parsed.Value.Get ("models"));
   end Fixture_Data_Array;

   procedure Write_Cache
     (Home : String; Fetched_At : Long_Long_Integer; Data_Array : String)
   is
   begin
      Write_File
        (Home & "/.coyote/codex_models_cache.json",
         "{""fetched_at"":" & Long_Long_Image (Fetched_At) & ",""models"":"
         & Data_Array & "}");
   end Write_Cache;

   function Find_Model
     (Models : Catalogue_Vectors.Vector; Model_Id : String) return Natural
   is
   begin
      if Models.Is_Empty then
         return 0;
      end if;

      for I in Models.First_Index .. Models.Last_Index loop
         if To_String (Models.Element (I).Model_Id) = Model_Id then
            return I;
         end if;
      end loop;

      return 0;
   end Find_Model;

   procedure Test_Load_From_Fresh_Cache (T : in out Test) is
      pragma Unreferenced (T);

      Home         : constant String  := "/tmp/coyote_codex_catalogue_1";
      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
      Base_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_CODEX_BASE_URL");
      Old_Base     : constant String  :=
        Ada.Environment_Variables.Value ("COYOTE_CODEX_BASE_URL", "");
      Models       : Catalogue_Vectors.Vector;
      Astra        : Natural          := 0;
   begin
      Cleanup_Test_Home (Home);
      Ensure_Test_Home (Home);
      Write_Cache
        (Home       => Home,
         Fetched_At => Current_Unix_S,
         Data_Array => Fixture_Data_Array);
      Write_File
        (Home & "/.coyote/auth.json",
         "{""codex"":{""type"":""oauth"",""refresh"":""r"","
         & """access"":""expired"",""expires"":0}}");

      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set
        ("COYOTE_CODEX_BASE_URL", "http://127.0.0.1:9");

      Load_Catalogue (Models);

      Astra := Find_Model (Models, "gpt-6-astra");

      Assert (Models.Length = 6, "Expected six listed fixture models");
      Assert (Astra > 0, "Astra model should be parsed from cache");
      Assert
        (Find_Model (Models, "gpt-reserve") = 0,
         "Hidden models should be excluded from the catalogue");
      Assert
        (Find_Model (Models, "codex-auto-review") = 0,
         "Hidden review model should be excluded from the catalogue");
      Assert
        (Models.Element (Astra).Context_Window = 272_000,
         "context_window should be parsed from the fixture");
      Assert
        (Models.Element (Astra).Max_Context_Window = 872_000,
         "max_context_window should be parsed from the fixture");
      Assert
        (Models.Element (Astra).Supports_Tools,
         "supports_parallel_tool_calls (JSON boolean) should enable tools");
      Assert
        (To_String (Models.Element (Astra).Name) /= "",
         "display_name should become the model name");
      Assert
        (To_String (Models.Element (Astra).Input_Modes) = "text,image",
         "input_modalities should be kept as a raw list");

      Restore_Env ("COYOTE_CODEX_BASE_URL", Base_Was_Set, Old_Base);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         Restore_Env ("COYOTE_CODEX_BASE_URL", Base_Was_Set, Old_Base);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Load_From_Fresh_Cache;

   procedure Test_Cache_Missing_Triggers_Live_Fetch (T : in out Test) is
      pragma Unreferenced (T);

      Port         : constant Positive := 18_779;
      Home         : constant String   := "/tmp/coyote_codex_catalogue_2";
      Home_Was_Set : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Base_Was_Set : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_CODEX_BASE_URL");
      Old_Base     : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_CODEX_BASE_URL", "");
      Models       : Catalogue_Vectors.Vector;

      procedure Live_Handler
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
      begin
         Assert
           (To_String (Req.Path) = "/codex/models?client_version=99.0.0",
            "Codex catalogue request should target /codex/models with a "
            & "client_version query");
         Assert
           (Test_HTTP_Server.Get_Header (Req.Headers, "Authorization")
            = "Bearer codex-access",
            "Codex catalogue request should carry the bearer token");
         Res.Status := 200;
         Res.Headers.Append
           ((Name  => To_Unbounded_String ("Content-Type"),
             Value => To_Unbounded_String ("application/json")));
         Append (Res.Body_Data, Catalogue_Payload);
      end Live_Handler;

      Srv :
        Test_HTTP_Server.Server (Handler => Live_Handler'Unrestricted_Access);

   begin
      Srv.Bind (Port);
      Cleanup_Test_Home (Home);
      Ensure_Test_Home (Home);
      Write_Credentials (Home);

      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set
        ("COYOTE_CODEX_BASE_URL", "http://127.0.0.1:18779");

      Load_Catalogue (Models);

      Srv.Stop;

      Assert
        (Find_Model (Models, "gpt-5.4-mini") > 0,
         "Live fetch should parse the fixture models");
      Assert
        (Find_Model (Models, "codex-auto-review") = 0,
         "Live fetch should exclude hidden models");
      declare
         Mini : constant Natural := Find_Model (Models, "gpt-5.4-mini");
      begin
         Assert
           (Mini > 0 and then not Models.Element (Mini).Supports_Tools,
            "Payload without supports_parallel_tool_calls should leave "
            & "tool support disabled");
      end;

      Restore_Env ("COYOTE_CODEX_BASE_URL", Base_Was_Set, Old_Base);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         Srv.Stop;
         Restore_Env ("COYOTE_CODEX_BASE_URL", Base_Was_Set, Old_Base);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Cache_Missing_Triggers_Live_Fetch;

   procedure Test_Expired_Token_Refreshes_Before_Fetch (T : in out Test) is
      pragma Unreferenced (T);
      Home         : constant String := "/tmp/coyote_codex_catalogue_refresh";
      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String :=
        Ada.Environment_Variables.Value ("HOME", "");
      Base_Was_Set  : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_CODEX_BASE_URL");
      Old_Base      : constant String :=
        Ada.Environment_Variables.Value ("COYOTE_CODEX_BASE_URL", "");
      Token_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_CODEX_TOKEN_URL");
      Old_Token     : constant String :=
        Ada.Environment_Variables.Value ("COYOTE_CODEX_TOKEN_URL", "");
      Models        : Catalogue_Vectors.Vector;
      Token_Count   : Natural := 0;
      procedure Token_Handler
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         Token_Count := Token_Count + 1;
         Res.Status := 200;
         Append (Res.Body_Data,
            "{""access_token"":""fresh-token"",""expires_in"":3600}");
      end Token_Handler;
      procedure Catalogue_Handler
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
      begin
         Assert
           (Test_HTTP_Server.Get_Header (Req.Headers, "Authorization")
            = "Bearer fresh-token",
            "GET must use proactively refreshed token");
         Assert
           (Test_HTTP_Server.Get_Header (Req.Headers, "chatgpt-account-id")
            = "acc-catalogue",
            "GET should retain the account id after token refresh");
         Res.Status := 200;
         Append (Res.Body_Data, Catalogue_Payload);
      end Catalogue_Handler;
      Token_Server : Test_HTTP_Server.Server
        (Handler => Token_Handler'Unrestricted_Access);
      Server : Test_HTTP_Server.Server
        (Handler => Catalogue_Handler'Unrestricted_Access);
   begin
      Cleanup_Test_Home (Home);
      Ensure_Test_Home (Home);
      Write_File (Home & "/.coyote/auth.json",
         "{""codex"":{""type"":""oauth"",""refresh"":""r"","
         & """access"":""old-token"",""expires"":0,"
         & """accountId"":""acc-catalogue""}}");
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set
        ("COYOTE_CODEX_BASE_URL", "http://127.0.0.1:18780");
      Ada.Environment_Variables.Set
        ("COYOTE_CODEX_TOKEN_URL", "http://127.0.0.1:18781/oauth/token");
      Token_Server.Bind (18_781);
      Server.Bind (18_780);
      Load_Catalogue (Models);
      Token_Server.Stop;
      Server.Stop;
      Assert (Token_Count = 1, "Expired token should refresh once");
      Assert
        (Find_Model (Models, "gpt-5.4-mini") > 0,
         "Refreshed token should fetch catalogue");
      Restore_Env ("COYOTE_CODEX_TOKEN_URL", Token_Was_Set, Old_Token);
      Restore_Env ("COYOTE_CODEX_BASE_URL", Base_Was_Set, Old_Base);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         Token_Server.Stop;
         Server.Stop;
         Restore_Env ("COYOTE_CODEX_TOKEN_URL", Token_Was_Set, Old_Token);
         Restore_Env ("COYOTE_CODEX_BASE_URL", Base_Was_Set, Old_Base);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Expired_Token_Refreshes_Before_Fetch;

   procedure Test_401_Recovers_And_Replays_Once (T : in out Test) is
      pragma Unreferenced (T);
      Home         : constant String := "/tmp/coyote_codex_catalogue_401";
      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String :=
        Ada.Environment_Variables.Value ("HOME", "");
      Base_Was_Set  : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_CODEX_BASE_URL");
      Old_Base      : constant String :=
        Ada.Environment_Variables.Value ("COYOTE_CODEX_BASE_URL", "");
      Token_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_CODEX_TOKEN_URL");
      Old_Token     : constant String :=
        Ada.Environment_Variables.Value ("COYOTE_CODEX_TOKEN_URL", "");
      Models        : Catalogue_Vectors.Vector;
      Get_Count     : Natural := 0;
      Refresh_Count : Natural := 0;
      procedure Token_Handler
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         Refresh_Count := Refresh_Count + 1;
         Res.Status := 200;
         Append (Res.Body_Data,
            "{""access_token"":""recovered-token"",""expires_in"":3600}");
      end Token_Handler;
      procedure Catalogue_Handler
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
      begin
         Get_Count := Get_Count + 1;
         if Get_Count = 1 then
            Res.Status := 401;
         else
            Assert
              (Test_HTTP_Server.Get_Header (Req.Headers, "Authorization")
               = "Bearer recovered-token",
               "Retry should rebuild headers");
            Res.Status := 200;
            Append (Res.Body_Data, Catalogue_Payload);
         end if;
      end Catalogue_Handler;
      Token_Server : Test_HTTP_Server.Server
        (Handler => Token_Handler'Unrestricted_Access);
      Server : Test_HTTP_Server.Server
        (Handler => Catalogue_Handler'Unrestricted_Access);
   begin
      Cleanup_Test_Home (Home);
      Ensure_Test_Home (Home);
      Write_File (Home & "/.coyote/auth.json",
         "{""codex"":{""type"":""oauth"",""refresh"":""r"","
         & """access"":""old-token"",""expires"":9999999999000}}");
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set
        ("COYOTE_CODEX_BASE_URL", "http://127.0.0.1:18782");
      Ada.Environment_Variables.Set
        ("COYOTE_CODEX_TOKEN_URL", "http://127.0.0.1:18783/oauth/token");
      Token_Server.Bind (18_783);
      Server.Bind (18_782);
      Load_Catalogue (Models);
      Token_Server.Stop;
      Server.Stop;
      Assert (Get_Count = 2, "401 should cause exactly one retry");
      Assert (Refresh_Count = 1, "401 recovery should refresh exactly once");
      Assert
        (Find_Model (Models, "gpt-5.4-mini") > 0,
         "Recovery retry should load live models");
      Restore_Env ("COYOTE_CODEX_TOKEN_URL", Token_Was_Set, Old_Token);
      Restore_Env ("COYOTE_CODEX_BASE_URL", Base_Was_Set, Old_Base);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         Token_Server.Stop;
         Server.Stop;
         Restore_Env ("COYOTE_CODEX_TOKEN_URL", Token_Was_Set, Old_Token);
         Restore_Env ("COYOTE_CODEX_BASE_URL", Base_Was_Set, Old_Base);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_401_Recovers_And_Replays_Once;

   procedure Test_401_Recovery_Failure_Uses_Stale_Cache
     (T : in out Test)
   is
      pragma Unreferenced (T);
      Home         : constant String := "/tmp/coyote_codex_catalogue_stale";
      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String :=
        Ada.Environment_Variables.Value ("HOME", "");
      Base_Was_Set  : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_CODEX_BASE_URL");
      Old_Base      : constant String :=
        Ada.Environment_Variables.Value ("COYOTE_CODEX_BASE_URL", "");
      Token_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_CODEX_TOKEN_URL");
      Old_Token     : constant String :=
        Ada.Environment_Variables.Value ("COYOTE_CODEX_TOKEN_URL", "");
      Models        : Catalogue_Vectors.Vector;
      Get_Count     : Natural := 0;
      Refresh_Count : Natural := 0;
      procedure Token_Handler
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         Refresh_Count := Refresh_Count + 1;
         Res.Status := 200;
         Append
           (Res.Body_Data,
            "{""access_token"":""still-rejected"",""expires_in"":3600}");
      end Token_Handler;
      procedure Catalogue_Handler
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         Get_Count := Get_Count + 1;
         Res.Status := 401;
      end Catalogue_Handler;
      Token_Server : Test_HTTP_Server.Server
        (Handler => Token_Handler'Unrestricted_Access);
      Server : Test_HTTP_Server.Server
        (Handler => Catalogue_Handler'Unrestricted_Access);
   begin
      Cleanup_Test_Home (Home);
      Ensure_Test_Home (Home);
      Write_Credentials (Home);
      Write_Cache (Home, Current_Unix_S - 172_800, Fixture_Data_Array);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set
        ("COYOTE_CODEX_BASE_URL", "http://127.0.0.1:18784");
      Ada.Environment_Variables.Set
        ("COYOTE_CODEX_TOKEN_URL", "http://127.0.0.1:18785/oauth/token");
      Token_Server.Bind (18_785);
      Server.Bind (18_784);
      Load_Catalogue (Models);
      Token_Server.Stop;
      Server.Stop;
      Assert (Get_Count = 2, "Repeated 401 must have one replay only");
      Assert (Refresh_Count = 1, "Persistent 401 should refresh once");
      Assert
        (Find_Model (Models, "gpt-6-astra") > 0,
         "Persistent 401 should fall back to stale cache");
      Restore_Env ("COYOTE_CODEX_TOKEN_URL", Token_Was_Set, Old_Token);
      Restore_Env ("COYOTE_CODEX_BASE_URL", Base_Was_Set, Old_Base);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         Token_Server.Stop;
         Server.Stop;
         Restore_Env ("COYOTE_CODEX_TOKEN_URL", Token_Was_Set, Old_Token);
         Restore_Env ("COYOTE_CODEX_BASE_URL", Base_Was_Set, Old_Base);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_401_Recovery_Failure_Uses_Stale_Cache;

   procedure Test_Refresh_Failure_Uses_Stale_Cache (T : in out Test) is
      pragma Unreferenced (T);
      Home         : constant String :=
        "/tmp/coyote_codex_catalogue_refresh_fail";
      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String :=
        Ada.Environment_Variables.Value ("HOME", "");
      Base_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_CODEX_BASE_URL");
      Old_Base     : constant String :=
        Ada.Environment_Variables.Value ("COYOTE_CODEX_BASE_URL", "");
      Token_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_CODEX_TOKEN_URL");
      Old_Token     : constant String :=
        Ada.Environment_Variables.Value ("COYOTE_CODEX_TOKEN_URL", "");
      Models      : Catalogue_Vectors.Vector;
      Token_Count : Natural := 0;
      procedure Token_Handler
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         Token_Count := Token_Count + 1;
         Res.Status := 401;
         Append (Res.Body_Data, "{}");
      end Token_Handler;
      Token_Server : Test_HTTP_Server.Server
        (Handler => Token_Handler'Unrestricted_Access);
   begin
      Cleanup_Test_Home (Home);
      Ensure_Test_Home (Home);
      Write_File (Home & "/.coyote/auth.json",
         "{""codex"":{""type"":""oauth"",""refresh"":""r"","
         & """access"":""old-token"",""expires"":0}}");
      Write_Cache (Home, Current_Unix_S - 172_800, Fixture_Data_Array);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set
        ("COYOTE_CODEX_BASE_URL", "http://127.0.0.1:9");
      Ada.Environment_Variables.Set
        ("COYOTE_CODEX_TOKEN_URL", "http://127.0.0.1:18786/oauth/token");
      Token_Server.Bind (18_786);
      Load_Catalogue (Models);
      Token_Server.Stop;
      Assert
        (Token_Count = 1, "Expired credential should attempt one refresh");
      Assert
        (Find_Model (Models, "gpt-6-astra") > 0,
         "Failed proactive refresh should use stale cache");
      Restore_Env ("COYOTE_CODEX_TOKEN_URL", Token_Was_Set, Old_Token);
      Restore_Env ("COYOTE_CODEX_BASE_URL", Base_Was_Set, Old_Base);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         Token_Server.Stop;
         Restore_Env ("COYOTE_CODEX_TOKEN_URL", Token_Was_Set, Old_Token);
         Restore_Env ("COYOTE_CODEX_BASE_URL", Base_Was_Set, Old_Base);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Refresh_Failure_Uses_Stale_Cache;

   procedure Test_Fetch_Failure_No_Cache_Yields_Empty (T : in out Test) is
      pragma Unreferenced (T);

      Home         : constant String  := "/tmp/coyote_codex_catalogue_3";
      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
      Base_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_CODEX_BASE_URL");
      Old_Base     : constant String  :=
        Ada.Environment_Variables.Value ("COYOTE_CODEX_BASE_URL", "");
      Models       : Catalogue_Vectors.Vector;
   begin
      Cleanup_Test_Home (Home);
      Ensure_Test_Home (Home);
      Write_Credentials (Home);

      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set
        ("COYOTE_CODEX_BASE_URL", "http://127.0.0.1:9");

      Load_Catalogue (Models);

      Assert
        (Models.Is_Empty,
         "A failed live fetch without cache should yield an empty catalogue");

      Restore_Env ("COYOTE_CODEX_BASE_URL", Base_Was_Set, Old_Base);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         Restore_Env ("COYOTE_CODEX_BASE_URL", Base_Was_Set, Old_Base);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Fetch_Failure_No_Cache_Yields_Empty;

   procedure Test_No_Credentials_Yields_Empty (T : in out Test) is
      pragma Unreferenced (T);

      Home         : constant String  := "/tmp/coyote_codex_catalogue_4";
      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
      Base_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_CODEX_BASE_URL");
      Old_Base     : constant String  :=
        Ada.Environment_Variables.Value ("COYOTE_CODEX_BASE_URL", "");
      Models       : Catalogue_Vectors.Vector;
   begin
      Cleanup_Test_Home (Home);
      Ensure_Test_Home (Home);

      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set
        ("COYOTE_CODEX_BASE_URL", "http://127.0.0.1:9");

      Load_Catalogue (Models);

      Assert
        (Models.Is_Empty,
         "No credentials should yield an empty catalogue without a fetch");

      Restore_Env ("COYOTE_CODEX_BASE_URL", Base_Was_Set, Old_Base);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         Restore_Env ("COYOTE_CODEX_BASE_URL", Base_Was_Set, Old_Base);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_No_Credentials_Yields_Empty;

   package LLM_Codex_Catalogue_Caller is new AUnit.Test_Caller
     (LLM_Codex_Catalogue_Tests.Test);

   function Suite return AUnit.Test_Suites.Access_Test_Suite is
      Result : constant AUnit.Test_Suites.Access_Test_Suite :=
        AUnit.Test_Suites.New_Suite;
   begin
      Result.Add_Test
        (LLM_Codex_Catalogue_Caller.Create
           ("LLM.Codex.Catalogue loads and parses a fresh cached model list",
            LLM_Codex_Catalogue_Tests.Test_Load_From_Fresh_Cache'Access));
      Result.Add_Test
        (LLM_Codex_Catalogue_Caller.Create
           ("LLM.Codex.Catalogue fetches live when the cache is missing",
            LLM_Codex_Catalogue_Tests.Test_Cache_Missing_Triggers_Live_Fetch'
              Access));
      Result.Add_Test
        (LLM_Codex_Catalogue_Caller.Create
           ("LLM.Codex.Catalogue refreshes expired credentials before fetch",
            LLM_Codex_Catalogue_Tests
              .Test_Expired_Token_Refreshes_Before_Fetch'Access));
      Result.Add_Test
        (LLM_Codex_Catalogue_Caller.Create
           ("LLM.Codex.Catalogue recovers and retries a 401 once",
            LLM_Codex_Catalogue_Tests.Test_401_Recovers_And_Replays_Once'
              Access));
      Result.Add_Test
        (LLM_Codex_Catalogue_Caller.Create
           ("LLM.Codex.Catalogue bounds 401 recovery and uses stale cache",
            LLM_Codex_Catalogue_Tests
              .Test_401_Recovery_Failure_Uses_Stale_Cache'Access));
      Result.Add_Test
        (LLM_Codex_Catalogue_Caller.Create
           ("LLM.Codex.Catalogue uses stale cache when token refresh fails",
            LLM_Codex_Catalogue_Tests
              .Test_Refresh_Failure_Uses_Stale_Cache'Access));
      Result.Add_Test
        (LLM_Codex_Catalogue_Caller.Create
           ("LLM.Codex.Catalogue yields empty on fetch failure without cache",
            LLM_Codex_Catalogue_Tests.Test_Fetch_Failure_No_Cache_Yields_Empty'
              Access));
      Result.Add_Test
        (LLM_Codex_Catalogue_Caller.Create
           ("LLM.Codex.Catalogue yields empty without credentials",
            LLM_Codex_Catalogue_Tests.Test_No_Credentials_Yields_Empty'
              Access));

      return Result;
   end Suite;

end LLM_Codex_Catalogue_Tests;
