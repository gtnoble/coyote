with AUnit.Assertions;
with Ada.Calendar;
with Ada.Containers;
with Ada.Containers.Vectors;
with Ada.Directories;
with Ada.Environment_Variables;
with Ada.Exceptions;
with Ada.Real_Time;
with Ada.Strings.Fixed;
with AUnit.Test_Caller;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Text_IO;
with GNATCOLL.JSON;
with Test_HTTP_Server;
with LLM.Compaction;
with LLM.Agent;
with LLM.Agent.Testing;
with LLM.Events;
with LLM.HTTP;
with LLM.Session_Store;
with LLM.Steering;
with LLM.System_Prompt;
with LLM.Types;
with LLM.User_Images;
with LLM.Model_Registry;
with LLM.Providers;
with Coyote_Canvas.Import_Service;
with Coyote_Canvas.Composite;
with Coyote_Canvas.Revisions;

package body LLM_Agent_Tests is

   use AUnit.Assertions;
   use type Ada.Containers.Count_Type;
   use type Ada.Exceptions.Exception_Id;
   use type Ada.Real_Time.Time;
   use type GNATCOLL.JSON.JSON_Value_Type;
   use type LLM.Events.Message_Update_Kind;
   use type LLM.Steering.Submission;
   use type LLM.Types.Content_Block_Kind;
   use type LLM.Types.Role;
   use type LLM.Types.Stop_Reason;

   type Recorded_Event_Kind is
     (Other_Event_Kind,
      Model_Select_Kind,
      Agent_Start_Kind,
      Message_Start_Kind,
      Message_Update_Kind,
      Message_End_Kind,
      Tool_Execution_Start_Kind,
      Tool_Execution_End_Kind,
      Agent_End_Kind,
      Session_Stats_Kind,
      Auto_Retry_Start_Kind,
      Auto_Retry_End_Kind,
      Auto_Compaction_Start_Kind,
      Auto_Compaction_End_Kind,
      Context_Update_Kind);

   package Recorded_Event_Vectors is new Ada.Containers.Vectors
     (Index_Type => Natural, Element_Type => Recorded_Event_Kind);

   No_Event_Index : constant Natural := Natural'Last;

   function To_Recorded_Event_Kind
     (E : LLM.Events.Agent_Event'Class) return Recorded_Event_Kind
   is
   begin
      if E in LLM.Events.Model_Select_Event then
         return Model_Select_Kind;
      elsif E in LLM.Events.Context_Update_Event then
         return Context_Update_Kind;
      elsif E in LLM.Events.Agent_Start_Event then
         return Agent_Start_Kind;
      elsif E in LLM.Events.Message_Start_Event then
         return Message_Start_Kind;
      elsif E in LLM.Events.Message_Update_Event then
         return Message_Update_Kind;
      elsif E in LLM.Events.Message_End_Event then
         return Message_End_Kind;
      elsif E in LLM.Events.Tool_Execution_Start_Event then
         return Tool_Execution_Start_Kind;
      elsif E in LLM.Events.Tool_Execution_End_Event then
         return Tool_Execution_End_Kind;
      elsif E in LLM.Events.Agent_End_Event then
         return Agent_End_Kind;
      elsif E in LLM.Events.Session_Stats_Event then
         return Session_Stats_Kind;
      elsif E in LLM.Events.Auto_Retry_Start_Event then
         return Auto_Retry_Start_Kind;
      elsif E in LLM.Events.Auto_Retry_End_Event then
         return Auto_Retry_End_Kind;
      elsif E in LLM.Events.Auto_Compaction_Start_Event then
         return Auto_Compaction_Start_Kind;
      elsif E in LLM.Events.Auto_Compaction_End_Event then
         return Auto_Compaction_End_Kind;
      else
         return Other_Event_Kind;
      end if;
   end To_Recorded_Event_Kind;

   function First_Event_Index
     (Events : Recorded_Event_Vectors.Vector;
      Kind   : Recorded_Event_Kind;
      Start  : Natural := 0)
      return Natural
   is
   begin
      if Events.Is_Empty then
         return No_Event_Index;
      end if;

      for Index in Events.First_Index .. Events.Last_Index loop
         if Index >= Start and then Events.Element (Index) = Kind then
            return Index;
         end if;
      end loop;

      return No_Event_Index;
   end First_Event_Index;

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

   function Natural_Image (Value : Natural) return String is
      Image : constant String := Natural'Image (Value);
   begin
      return Image (Image'First + 1 .. Image'Last);
   end Natural_Image;

   procedure Restore_Env (Name : String; Was_Set : Boolean; Value : String) is
   begin
      if Was_Set then
         Ada.Environment_Variables.Set (Name, Value);
      else
         Ada.Environment_Variables.Clear (Name);
      end if;
   end Restore_Env;

   procedure Prepare_Test_Home (Home : String) is
   begin
      if Ada.Directories.Exists (Home) then
         Ada.Directories.Delete_Tree (Home);
      end if;

      Ada.Directories.Create_Path (Home & "/.coyote");
   end Prepare_Test_Home;

   procedure Cleanup_Test_Home (Home : String) is
   begin
      if Ada.Directories.Exists (Home) then
         Ada.Directories.Delete_Tree (Home);
      end if;
   exception
      when others =>
         null;
   end Cleanup_Test_Home;

   function Read_File (Path : String) return String is
      File    : Ada.Text_IO.File_Type;
      Content : Unbounded_String;
   begin
      if not Ada.Directories.Exists (Path) then
         return "";
      end if;

      Ada.Text_IO.Open (File, Ada.Text_IO.In_File, Path);

      while not Ada.Text_IO.End_Of_File (File) loop
         declare
            Line : constant String := Ada.Text_IO.Get_Line (File);
         begin
            Append (Content, Line);
            Append (Content, ASCII.LF);
         end;
      end loop;

      Ada.Text_IO.Close (File);
      return To_String (Content);
   exception
      when others =>
         if Ada.Text_IO.Is_Open (File) then
            Ada.Text_IO.Close (File);
         end if;

         raise;
   end Read_File;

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

   function Fixture_Data_Array return String is
      Parsed : constant GNATCOLL.JSON.Read_Result :=
        GNATCOLL.JSON.Read
          (Read_File
             (Ada.Directories.Current_Directory
              & "/fixtures/openrouter_models.json"));
   begin
      if not Parsed.Success then
         raise Constraint_Error with "Failed to parse OpenRouter fixture";
      end if;

      if Parsed.Value.Kind /= GNATCOLL.JSON.JSON_Object_Type
        or else not Parsed.Value.Has_Field ("data")
      then
         raise Constraint_Error
           with "OpenRouter fixture is missing the data field";
      end if;

      return GNATCOLL.JSON.Write (Parsed.Value.Get ("data"));
   end Fixture_Data_Array;

   procedure Write_OpenRouter_Cache (Home : String) is
   begin
      Write_File
        (Home & "/.coyote/openrouter_models_cache.json",
         "{""fetched_at"":" & Long_Long_Image (Current_Unix_S) & ",""data"":"
         & Fixture_Data_Array & "}");
   end Write_OpenRouter_Cache;

   procedure Write_Settings_File
     (Home              : String;
      Default_Provider  : String := "";
      Default_Model     : String := "";
      Default_Thinking  : String := "";
      Subagent_Provider : String := "";
      Subagent_Model    : String := "";
      Subagent_Thinking : String := "")
   is
   begin
      Write_File
        (Home & "/.coyote/settings.json",
         "{""defaultProvider"":""" & Default_Provider
         & """,""defaultModel"":""" & Default_Model
         & """,""defaultThinkingLevel"":""" & Default_Thinking
         & """,""defaultSubagentProvider"":""" & Subagent_Provider
         & """,""defaultSubagentModel"":""" & Subagent_Model
         & """,""defaultSubagentThinkingLevel"":""" & Subagent_Thinking
         & """}");
   end Write_Settings_File;

   function First_Line (Path : String) return String is
      Content : constant String := Read_File (Path);
      Lf      : constant Natural :=
        Ada.Strings.Fixed.Index (Content, String'(1 => ASCII.LF));
   begin
      if Lf = 0 then
         return Content;
      end if;

      return Content (Content'First .. Lf - 1);
   end First_Line;

   procedure Write_OpenRouter_Models_File (Home : String; Api_Key : String) is
   begin
      Write_File
        (Home & "/.coyote/models.json",
         "{""providers"":{""openrouter"":{""apiKey"":""" & Api_Key & """}}}");
   end Write_OpenRouter_Models_File;

   procedure Write_Minimal_OpenRouter_Cache (Home : String; Model_Id : String)
   is
   begin
      Write_File
        (Home & "/.coyote/openrouter_models_cache.json",
         "{""fetched_at"":9999999999,""data"":[{""id"":""" & Model_Id
         & """,""name"":""" & Model_Id & """,""context_length"":128000,"
         & """architecture"":{""input_modalities"":[""text""],"
         & """output_modalities"":[""text""]},"
         & """pricing"":{""prompt"":""0.000001"","
         & """completion"":""0.000002"","
         & """input_cache_read"":""0.0000005""},"
         & """top_provider"":{""context_length"":128000,"
         & """max_completion_tokens"":4096},"
         & """supported_parameters"":[""max_tokens"",""tools""]}]}");
   end Write_Minimal_OpenRouter_Cache;

   --  Write fresh OpenCode Go and OpenRouter catalogues.  The OpenCode Go
   --  entry selects the Anthropic Messages wire; the matching OpenRouter
   --  entry supplies nonzero per-million token prices for cost assertions.
   procedure Write_Cache_Heavy_OpenCode_Go_Caches (Home : String) is
   begin
      Write_File
        (Home & "/.coyote/opencode_go_models_cache.json",
         "{""fetched_at"":9999999999,""data"":"
         & "[{""id"":""minimax-m2.7"",""object"":""model""}]}");
      Write_File
        (Home & "/.coyote/openrouter_models_cache.json",
         "{""fetched_at"":9999999999,""data"":"
         & "[{""id"":""minimax-m2.7"",""name"":""MiniMax M2.7"","
         & """context_length"":200000,"
         & """architecture"":{""input_modalities"":[""text""],"
         & """output_modalities"":[""text""]},"
         & """pricing"":{""prompt"":""0.000003"","
         & """completion"":""0.000015"","
         & """input_cache_read"":""0.0000003"","
         & """input_cache_write"":""0.00000375""},"
         & """top_provider"":{""context_length"":200000,"
         & """max_completion_tokens"":4096},"
         & """supported_parameters"":[""max_tokens"",""tools""]}]}");
   end Write_Cache_Heavy_OpenCode_Go_Caches;

   --  Build a two-event SSE payload that streams Text then closes with stop.
   --  The payload matches the OpenAI Responses streaming format:
   --    data: <delta-content event>\n\n
   --    data: <finish event with usage>\n\n
   --    data: [DONE]\n\n
   function Legacy_Message_Array
     (Request : GNATCOLL.JSON.JSON_Value) return GNATCOLL.JSON.JSON_Array
   is
      use GNATCOLL.JSON;
      Result        : JSON_Array          := Empty_Array;
      Pending_Calls : JSON_Array          := Empty_Array;
      Pending_Has   : Boolean             := False;
      Input         : constant JSON_Array := Request.Get ("input").Get;

      procedure Flush_Pending_Calls is
         Legacy : constant JSON_Value := Create_Object;
      begin
         if not Pending_Has then
            return;
         end if;
         Legacy.Set_Field ("role", "assistant");
         Legacy.Set_Field ("content", JSON_Null);
         Legacy.Set_Field ("tool_calls", Pending_Calls);
         Append (Result, Legacy);
         Pending_Calls := Empty_Array;
         Pending_Has   := False;
      end Flush_Pending_Calls;
   begin
      if Request.Has_Field ("instructions") then
         declare
            Item : constant JSON_Value := Create_Object;
         begin
            Item.Set_Field
              ("content", String'(Request.Get ("instructions").Get));
            Item.Set_Field ("role", "system");
            Append (Result, Item);
         end;
      end if;

      for I in 1 .. GNATCOLL.JSON.Length (Input) loop
         declare
            Item      : constant JSON_Value := GNATCOLL.JSON.Get (Input, I);
            Item_Type : constant String     :=
              (if Item.Has_Field ("type") then String'(Item.Get ("type").Get)
               else "");
         begin
            if Item_Type = "message" then
               Flush_Pending_Calls;
               declare
                  Legacy  : constant JSON_Value := Create_Object;
                  Content : constant JSON_Value := Item.Get ("content");
                  Text    : constant String     :=
                    (if Content.Kind = JSON_String_Type then Content.Get
                     elsif
                       Content.Kind = JSON_Array_Type
                       and then GNATCOLL.JSON.Length (Content.Get) > 0
                     then
                       String'
                         (GNATCOLL.JSON.Get (Content.Get, 1).Get ("text").Get)
                     else "");
               begin
                  Legacy.Set_Field ("role", String'(Item.Get ("role").Get));
                  Legacy.Set_Field ("content", Text);
                  Append (Result, Legacy);
               end;
            elsif Item_Type = "function_call" then
               declare
                  Call : constant JSON_Value := Create_Object;
                  Func : constant JSON_Value := Create_Object;
               begin
                  Call.Set_Field ("id", String'(Item.Get ("call_id").Get));
                  Call.Set_Field ("type", "function");
                  Func.Set_Field ("name", String'(Item.Get ("name").Get));
                  Func.Set_Field
                    ("arguments", String'(Item.Get ("arguments").Get));
                  Call.Set_Field ("function", Func);
                  Append (Pending_Calls, Call);
                  Pending_Has := True;
               end;
            elsif Item_Type = "function_call_output" then
               Flush_Pending_Calls;
               declare
                  Legacy : constant JSON_Value := Create_Object;
                  Output : constant JSON_Value := Item.Get ("output");
                  Text   : constant String     :=
                    (if Output.Kind = JSON_String_Type then Output.Get
                     elsif
                       Output.Kind = JSON_Array_Type
                       and then GNATCOLL.JSON.Length (Output.Get) > 0
                     then
                       String'
                         (GNATCOLL.JSON.Get (Output.Get, 1).Get ("text").Get)
                     else "");
               begin
                  Legacy.Set_Field ("role", "tool");
                  Legacy.Set_Field
                    ("tool_call_id", String'(Item.Get ("call_id").Get));
                  Legacy.Set_Field ("content", Text);
                  Append (Result, Legacy);
               end;
            end if;
         end;
      end loop;
      Flush_Pending_Calls;
      return Result;
   end Legacy_Message_Array;

   function Text_SSE_Payload
     (Text              : String;
      Prompt_Tokens     : Natural := 8;
      Completion_Tokens : Natural := 3)
      return String
   is
      use GNATCOLL.JSON;
      Delta_Event : constant JSON_Value := Create_Object;
      Completed   : constant JSON_Value := Create_Object;
      Response    : constant JSON_Value := Create_Object;
      Item        : constant JSON_Value := Create_Object;
      Part        : constant JSON_Value := Create_Object;
      Output      : JSON_Array          := Empty_Array;
      Content     : JSON_Array          := Empty_Array;
      Usage       : constant JSON_Value := Create_Object;
   begin
      Delta_Event.Set_Field ("type", "response.output_text.delta");
      Delta_Event.Set_Field ("item_id", "msg_test");
      Delta_Event.Set_Field ("output_index", Integer (0));
      Delta_Event.Set_Field ("content_index", Integer (0));
      Delta_Event.Set_Field ("delta", Text);
      Part.Set_Field ("type", "output_text");
      Part.Set_Field ("text", Text);
      Append (Content, Part);
      Item.Set_Field ("id", "msg_test");
      Item.Set_Field ("type", "message");
      Item.Set_Field ("role", "assistant");
      Item.Set_Field ("status", "completed");
      Item.Set_Field ("content", Content);
      Append (Output, Item);
      Usage.Set_Field ("input_tokens", Integer (Prompt_Tokens));
      Usage.Set_Field ("output_tokens", Integer (Completion_Tokens));
      Usage.Set_Field
        ("total_tokens", Integer (Prompt_Tokens + Completion_Tokens));
      Response.Set_Field ("id", "resp_test");
      Response.Set_Field ("object", "response");
      Response.Set_Field ("status", "completed");
      Response.Set_Field ("output", Output);
      Response.Set_Field ("usage", Usage);
      Completed.Set_Field ("type", "response.completed");
      Completed.Set_Field ("response", Response);
      return
        "event: response.output_text.delta" & ASCII.LF & "data: "
        & Write (Delta_Event) & ASCII.LF & ASCII.LF
        & "event: response.completed" & ASCII.LF & "data: " & Write (Completed)
        & ASCII.LF & ASCII.LF;
   end Text_SSE_Payload;

   --  Append a Content-Type: text/event-stream header to a response.
   procedure Add_SSE_Header (Res : in out Test_HTTP_Server.Response) is
   begin
      Res.Headers.Append
        ((Name  => To_Unbounded_String ("Content-Type"),
          Value => To_Unbounded_String ("text/event-stream")));
   end Add_SSE_Header;

   --  An OpenAI Responses reasoning summary delta without any terminating
   --  response event, as delivered while the model is still thinking.
   function Thinking_SSE_Payload (Text : String) return String is
   begin
      return
        "event: response.reasoning_summary_text.delta" & ASCII.LF
        & "data: {""type"":"
        & """response.reasoning_summary_text.delta"","
        & """item_id"":""rs_test"",""output_index"":0,"
        & """summary_index"":0,""delta"":"
        & GNATCOLL.JSON.Write (GNATCOLL.JSON.Create (Text)) & "}"
        & ASCII.LF & ASCII.LF;
   end Thinking_SSE_Payload;

   type Tool_Call_Definition is record
      Tool_Call_Id   : Unbounded_String;
      Tool_Name      : Unbounded_String;
      Arguments_Json : Unbounded_String;
   end record;

   type Tool_Call_Definition_Array is
     array (Positive range <>)
     of Tool_Call_Definition;

   function Tool_Call_Def
     (Tool_Call_Id   : String;
      Tool_Name      : String;
      Arguments_Json : String)
      return Tool_Call_Definition
   is
   begin
      return
        (Tool_Call_Id   => To_Unbounded_String (Tool_Call_Id),
         Tool_Name      => To_Unbounded_String (Tool_Name),
         Arguments_Json => To_Unbounded_String (Arguments_Json));
   end Tool_Call_Def;

   function Tool_Call_SSE_Payload
     (Calls             : Tool_Call_Definition_Array;
      Prompt_Tokens     : Natural := 12;
      Completion_Tokens : Natural := 6)
      return String
   is
      use GNATCOLL.JSON;
      Completed : constant JSON_Value := Create_Object;
      Response  : constant JSON_Value := Create_Object;
      Output    : JSON_Array          := Empty_Array;
      Usage     : constant JSON_Value := Create_Object;
   begin
      for I in Calls'Range loop
         declare
            Item : constant JSON_Value := Create_Object;
         begin
            Item.Set_Field ("id", "fc_" & To_String (Calls (I).Tool_Call_Id));
            Item.Set_Field ("type", "function_call");
            Item.Set_Field ("call_id", To_String (Calls (I).Tool_Call_Id));
            Item.Set_Field ("name", To_String (Calls (I).Tool_Name));
            Item.Set_Field ("arguments", To_String (Calls (I).Arguments_Json));
            Item.Set_Field ("status", "completed");
            Append (Output, Item);
         end;
      end loop;
      Usage.Set_Field ("input_tokens", Integer (Prompt_Tokens));
      Usage.Set_Field ("output_tokens", Integer (Completion_Tokens));
      Usage.Set_Field
        ("total_tokens", Integer (Prompt_Tokens + Completion_Tokens));
      Response.Set_Field ("id", "resp_tool");
      Response.Set_Field ("object", "response");
      Response.Set_Field ("status", "completed");
      Response.Set_Field ("output", Output);
      Response.Set_Field ("usage", Usage);
      Completed.Set_Field ("type", "response.completed");
      Completed.Set_Field ("response", Response);
      return
        "event: response.completed" & ASCII.LF & "data: " & Write (Completed)
        & ASCII.LF & ASCII.LF;
   end Tool_Call_SSE_Payload;

   function Assistant_Text (Msg : LLM.Types.Message) return String is
      Result : Unbounded_String;
   begin
      for Block of Msg.Content loop
         if Block.Kind = LLM.Types.Text_Block then
            Append (Result, To_String (Block.Text));
         end if;
      end loop;

      return To_String (Result);
   end Assistant_Text;

   procedure Append_Text_Message
     (Session_Id : String; Role : LLM.Types.Role; Text : String)
   is
      Content : LLM.Types.Content_Block_Vectors.Vector;
   begin
      Content.Append
        ((Kind => LLM.Types.Text_Block,
          Text => To_Unbounded_String (Text)));

      LLM.Session_Store.Append_Message
        (Session_Id,
        (Role       => Role,
          Content   => Content,
          Tok_Usage =>
            (others => <>),
          Stop      =>
            (if Role = LLM.Types.Assistant then LLM.Types.Stop
             else LLM.Types.Unknown_Stop),
          Timestamp => Null_Unbounded_String));
   end Append_Text_Message;

   procedure Seed_Compaction_History (S : in out LLM.Agent.Session) is
      Session_UUID : constant String := LLM.Agent.Session_Id (S);
      Large_User_1 : constant String := (1 .. 50_000 => 'u');
      Large_Asst_1 : constant String := (1 .. 50_000 => 'a');
      Large_User_2 : constant String := (1 .. 50_000 => 'v');
      Large_Asst_2 : constant String := (1 .. 50_000 => 'b');
   begin
      Append_Text_Message (Session_UUID, LLM.Types.User, Large_User_1);
      Append_Text_Message (Session_UUID, LLM.Types.Assistant, Large_Asst_1);
      Append_Text_Message (Session_UUID, LLM.Types.User, Large_User_2);
      Append_Text_Message (Session_UUID, LLM.Types.Assistant, Large_Asst_2);
      LLM.Agent.Switch_Session (S, Session_UUID);
   end Seed_Compaction_History;

   procedure Test_Single_Turn_Prompt (T : in out Test) is
      pragma Unreferenced (T);

      Home           : constant String   := "/tmp/coyote_llm_agent_test_1";
      Port           : constant Positive := 18_781;
      Agent_Session  : LLM.Agent.Session;
      Messages       : LLM.Types.Message_Vectors.Vector;
      Server_Stopped : Boolean           := False;
      Home_Was_Set   : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home       : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key        : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url        : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      procedure Ignore_Event (E : LLM.Events.Agent_Event'Class) is
         pragma Unreferenced (E);
      begin
         null;
      end Ignore_Event;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         Res.Status := 200;
         Add_SSE_Header (Res);
         Append (Res.Body_Data, Text_SSE_Payload ("Hello", 10, 5));
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => True);

      Srv.Bind (Port);

      LLM.Agent.Run_Prompt
        (S        => Agent_Session,
         Prompt   => "Say hello",
         On_Event => Ignore_Event'Access);

      Srv.Stop;
      Server_Stopped := True;

      Messages :=
        LLM.Session_Store.Load_Messages (LLM.Agent.Session_Id (Agent_Session));

      Assert (Messages.Length = 2, "Expected user + assistant messages");
      Assert
        (Messages.Element (0).Role = LLM.Types.User,
         "First message should be the user prompt");
      Assert
        (Messages.Element (1).Role = LLM.Types.Assistant,
         "Second message should be the assistant reply");
      Assert
        (Assistant_Text (Messages.Element (1)) = "Hello",
         "Assistant text should round-trip through session storage");
      Assert
        (Ada.Directories.Exists
           (LLM.Session_Store.Session_File_Path
              (LLM.Agent.Session_Id (Agent_Session))),
         "Session file should exist on disk after Run_Prompt");

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Single_Turn_Prompt;

   procedure Test_Tool_Call_Loop (T : in out Test) is
      pragma Unreferenced (T);

      Home           : constant String   := "/tmp/coyote_llm_agent_test_2";
      Port           : constant Positive := 18_782;
      Agent_Session  : LLM.Agent.Session;
      Messages       : LLM.Types.Message_Vectors.Vector;
      Server_Stopped : Boolean           := False;
      Home_Was_Set   : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home       : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key        : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url        : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      procedure Ignore_Event (E : LLM.Events.Agent_Event'Class) is
         pragma Unreferenced (E);
      begin
         null;
      end Ignore_Event;

      Request_Count : aliased Natural := 0;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         use GNATCOLL.JSON;
         Parsed   : constant Read_Result := Read (To_String (Req.Body_Data));
         Req_Body : constant JSON_Value  := Parsed.Value;
         All_Msgs : constant JSON_Array  := Legacy_Message_Array (Req_Body);

         function Is_System (M : JSON_Value) return Boolean is
         begin
            return String'(M.Get ("role").Get) = "system";
         end Is_System;

         Msgs : JSON_Array;
      begin
         for I in 1 .. Length (All_Msgs) loop
            if not Is_System (Get (All_Msgs, I)) then
               Append (Msgs, Get (All_Msgs, I));
            end if;
         end loop;

         Request_Count := Request_Count + 1;
         Res.Status    := 200;
         Add_SSE_Header (Res);

         if Request_Count = 1 then
            Assert (Length (Msgs) = 1, "Tool call req 1: expected 1 msg");
            Assert
              (Ada.Strings.Fixed.Index
                 (String'(Get (Msgs, 1).Get ("content").Get), "Use a tool")
               = 1,
               "Tool call req 1: wrong prompt");
            declare
               Tool_Call_SSE : constant String :=
                 Tool_Call_SSE_Payload
                   ((1 =>
                       Tool_Call_Def
                         (Tool_Call_Id   => "call_1",
                          Tool_Name      => "shell",
                          Arguments_Json => "{""command"":""echo tool-ok""}")),
                    Prompt_Tokens     => 12,
                    Completion_Tokens => 6);
            begin
               Append (Res.Body_Data, Tool_Call_SSE);
            end;
         else
            Assert (Length (Msgs) = 3, "Tool call req 2: expected 3 msgs");
            Assert
              (String'
                 (Get (Get (Msgs, 2).Get ("tool_calls").Get, 1).Get ("id").Get)
               = "call_1",
               "Tool call req 2: wrong tool call id");
            Assert
              (String'(Get (Msgs, 3).Get ("role").Get) = "tool",
               "Tool call req 2: expected tool result");
            Assert
              (Ada.Strings.Fixed.Index
                 (Get (Msgs, 3).Get ("content").Get, "tool-ok")
               > 0,
               "Tool call req 2: tool output not present");
            Append (Res.Body_Data, Text_SSE_Payload ("Done", 20, 4));
         end if;
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => False);

      Srv.Bind (Port);

      LLM.Agent.Run_Prompt
        (S        => Agent_Session,
         Prompt   => "Use a tool",
         On_Event => Ignore_Event'Access);

      Srv.Stop;
      Server_Stopped := True;

      Messages :=
        LLM.Session_Store.Load_Messages (LLM.Agent.Session_Id (Agent_Session));

      Assert
        (Messages.Length = 4, "Expected user, tool call, tool result, reply");
      Assert
        (Messages.Element (1).Role = LLM.Types.Assistant,
         "Second message should be the assistant tool-call message");
      Assert
        (Messages.Element (1).Content.Element (0).Kind
         = LLM.Types.Tool_Call_Block,
         "Assistant tool-call message should contain a tool call block");
      Assert
        (Messages.Element (2).Role = LLM.Types.Tool_Result,
         "Third message should be the tool result");
      Assert
        (Messages.Element (3).Role = LLM.Types.Assistant,
         "Fourth message should be the final assistant reply");
      Assert
        (Assistant_Text (Messages.Element (3)) = "Done",
         "Final assistant text should round-trip through session storage");

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Tool_Call_Loop;

   procedure Test_Two_Tool_Call_Loop (T : in out Test) is
      pragma Unreferenced (T);

      Home           : constant String   := "/tmp/coyote_llm_agent_test_7";
      Port           : constant Positive := 18_789;
      Agent_Session  : LLM.Agent.Session;
      Messages       : LLM.Types.Message_Vectors.Vector;
      Server_Stopped : Boolean           := False;
      Home_Was_Set   : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home       : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key        : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url        : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      procedure Ignore_Event (E : LLM.Events.Agent_Event'Class) is
         pragma Unreferenced (E);
      begin
         null;
      end Ignore_Event;

      Two_Tool_SSE : constant String := Tool_Call_SSE_Payload
          ((1 =>
              Tool_Call_Def
                (Tool_Call_Id   => "call_1",
                 Tool_Name      => "shell",
                 Arguments_Json => "{""command"":""printf first-ok""}"),
            2 =>
              Tool_Call_Def
                (Tool_Call_Id   => "call_2",
                 Tool_Name      => "shell",
                 Arguments_Json => "{""command"":""printf second-ok""}")),
           Prompt_Tokens     => 14,
           Completion_Tokens => 7);

      Request_Count : aliased Natural := 0;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         use GNATCOLL.JSON;
         Parsed   : constant Read_Result := Read (To_String (Req.Body_Data));
         Req_Body : constant JSON_Value  := Parsed.Value;
         All_Msgs : constant JSON_Array  := Legacy_Message_Array (Req_Body);

         function Is_System (M : JSON_Value) return Boolean is
         begin
            return String'(M.Get ("role").Get) = "system";
         end Is_System;

         Msgs : JSON_Array;
      begin
         for I in 1 .. Length (All_Msgs) loop
            if not Is_System (Get (All_Msgs, I)) then
               Append (Msgs, Get (All_Msgs, I));
            end if;
         end loop;

         Request_Count := Request_Count + 1;
         Res.Status    := 200;
         Add_SSE_Header (Res);

         if Request_Count = 1 then
            Assert (Length (Msgs) = 1, "Two-tool req 1: expected 1 msg");
            Assert
              (Ada.Strings.Fixed.Index
                 (String'(Get (Msgs, 1).Get ("content").Get), "Use two tools")
               = 1,
               "Two-tool req 1: wrong prompt");
            Append (Res.Body_Data, Two_Tool_SSE);
         else
            Assert (Length (Msgs) = 4, "Two-tool req 2: expected 4 msgs");
            Assert
              (String'(Get (Msgs, 2).Get ("role").Get) = "assistant",
               "Two-tool req 2: second msg should be assistant");
            Assert
              (GNATCOLL.JSON.Length (Get (Msgs, 2).Get ("tool_calls").Get) = 2,
               "Two-tool req 2: expected 2 tool calls");
            Assert
              (String'(Get (Msgs, 3).Get ("role").Get) = "tool",
               "Two-tool req 2: third msg should be tool");
            Assert
              (String'(Get (Msgs, 3).Get ("tool_call_id").Get) = "call_1",
               "Two-tool req 2: first tool result id wrong");
            Assert
              (Ada.Strings.Fixed.Index
                 (Get (Msgs, 3).Get ("content").Get, "first-ok")
               > 0,
               "Two-tool req 2: first-ok not in tool result");
            Assert
              (String'(Get (Msgs, 4).Get ("role").Get) = "tool",
               "Two-tool req 2: fourth msg should be tool");
            Assert
              (String'(Get (Msgs, 4).Get ("tool_call_id").Get) = "call_2",
               "Two-tool req 2: second tool result id wrong");
            Assert
              (Ada.Strings.Fixed.Index
                 (Get (Msgs, 4).Get ("content").Get, "second-ok")
               > 0,
               "Two-tool req 2: second-ok not in tool result");
            Append (Res.Body_Data, Text_SSE_Payload ("All done", 24, 5));
         end if;
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => False);

      Srv.Bind (Port);

      LLM.Agent.Run_Prompt
        (S        => Agent_Session,
         Prompt   => "Use two tools",
         On_Event => Ignore_Event'Access);

      Srv.Stop;
      Server_Stopped := True;

      Messages :=
        LLM.Session_Store.Load_Messages (LLM.Agent.Session_Id (Agent_Session));

      Assert
        (Messages.Length = 5,
         "Expected user, assistant tool batch, two results, and reply");
      Assert
        (Messages.Element (1).Role = LLM.Types.Assistant,
         "Second message should be the assistant tool-call batch");
      Assert
        (Messages.Element (1).Content.Length = 2,
         "Assistant tool-call batch should contain two tool-call blocks");
      Assert
        (Messages.Element (1).Content.Element (0).Kind
         = LLM.Types.Tool_Call_Block,
         "First assistant block should be a tool call");
      Assert
        (Messages.Element (1).Content.Element (1).Kind
         = LLM.Types.Tool_Call_Block,
         "Second assistant block should be a tool call");
      Assert
        (Messages.Element (2).Role = LLM.Types.Tool_Result,
         "Third message should be the first tool result");
      Assert
        (Messages.Element (3).Role = LLM.Types.Tool_Result,
         "Fourth message should be the second tool result");
      Assert
        (Ada.Strings.Fixed.Index
           (To_String (Messages.Element (2).Content.Element (0).Result_Text),
            "first-ok")
         > 0,
         "First tool result should contain first-ok");
      Assert
        (Ada.Strings.Fixed.Index
           (To_String (Messages.Element (3).Content.Element (0).Result_Text),
            "second-ok")
         > 0,
         "Second tool result should contain second-ok");
      Assert
        (Messages.Element (4).Role = LLM.Types.Assistant,
         "Fifth message should be the final assistant reply");
      Assert
        (Assistant_Text (Messages.Element (4)) = "All done",
         "Final assistant reply should round-trip through session storage");

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Two_Tool_Call_Loop;

   procedure Test_Tool_Execution_Failure (T : in out Test) is
      pragma Unreferenced (T);

      Home              : constant String   := "/tmp/coyote_llm_agent_test_8";
      Port              : constant Positive := 18_793;
      Agent_Session     : LLM.Agent.Session;
      Messages          : LLM.Types.Message_Vectors.Vector;
      Saw_Tool_End      : Boolean           := False;
      Tool_End_Is_Error : Boolean           := False;
      Tool_End_Result   : Unbounded_String  := Null_Unbounded_String;
      Server_Stopped    : Boolean           := False;
      Home_Was_Set      : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home          : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set       : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key           : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set       : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url           : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      procedure On_Event (E : LLM.Events.Agent_Event'Class) is
      begin
         if E in LLM.Events.Tool_Execution_End_Event then
            declare
               Event : constant LLM.Events.Tool_Execution_End_Event :=
                 LLM.Events.Tool_Execution_End_Event (E);
            begin
               Saw_Tool_End      := True;
               Tool_End_Is_Error := Event.Is_Error;
               Tool_End_Result   := Event.Result_Text;
            end;
         end if;
      end On_Event;

      Missing_Path : constant String :=
        "/tmp/coyote_missing_tool_input_" & Natural_Image (Port) & ".txt";

      Request_Count : aliased Natural := 0;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         use GNATCOLL.JSON;
         Parsed   : constant Read_Result := Read (To_String (Req.Body_Data));
         Req_Body : constant JSON_Value  := Parsed.Value;
         All_Msgs : constant JSON_Array  := Legacy_Message_Array (Req_Body);

         function Is_System (M : JSON_Value) return Boolean is
         begin
            return String'(M.Get ("role").Get) = "system";
         end Is_System;

         Msgs : JSON_Array;
      begin
         for I in 1 .. Length (All_Msgs) loop
            if not Is_System (Get (All_Msgs, I)) then
               Append (Msgs, Get (All_Msgs, I));
            end if;
         end loop;

         Request_Count := Request_Count + 1;
         Res.Status    := 200;
         Add_SSE_Header (Res);

         if Request_Count = 1 then
            Assert (Length (Msgs) = 1, "Tool-fail req 1: expected 1 msg");
            Assert
              (Ada.Strings.Fixed.Index
                 (String'(Get (Msgs, 1).Get ("content").Get),
                  "Use failing tool")
               = 1,
               "Tool-fail req 1: wrong prompt");
            declare
               Args : constant JSON_Value := Create_Object;
            begin
               Args.Set_Field ("path", Missing_Path);

               declare
                  Read_SSE : constant String :=
                    Tool_Call_SSE_Payload
                      ((1 => Tool_Call_Def ("call_1", "read", Write (Args))),
                       Prompt_Tokens     => 12,
                       Completion_Tokens => 6);
               begin
                  Append (Res.Body_Data, Read_SSE);
               end;
            end;
         else
            Assert (Length (Msgs) = 3, "Tool-fail req 2: expected 3 msgs");
            Assert
              (String'(Get (Msgs, 3).Get ("role").Get) = "tool",
               "Tool-fail req 2: third msg should be tool result");
            Assert
              (String'(Get (Msgs, 3).Get ("tool_call_id").Get) = "call_1",
               "Tool-fail req 2: wrong tool call id");
            Assert
              (Ada.Strings.Fixed.Index
                 (Get (Msgs, 3).Get ("content").Get, "unknown tool")
               > 0,
               "Tool-fail req 2: error text not present");
            Append
              (Res.Body_Data, Text_SSE_Payload ("Handled failure", 18, 4));
         end if;
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => False);

      Srv.Bind (Port);

      LLM.Agent.Run_Prompt
        (S        => Agent_Session,
         Prompt   => "Use failing tool",
         On_Event => On_Event'Access);

      Srv.Stop;
      Server_Stopped := True;

      Messages :=
        LLM.Session_Store.Load_Messages (LLM.Agent.Session_Id (Agent_Session));

      Assert (Saw_Tool_End, "Tool_Execution_End_Event should be emitted");
      Assert
        (Tool_End_Is_Error,
         "Tool_Execution_End_Event.Is_Error should be True");
      Assert
        (Ada.Strings.Fixed.Index (To_String (Tool_End_Result), "unknown tool")
         > 0,
         "Tool failure result text should describe the unknown tool");
      Assert
        (Messages.Length = 4,
         "Failed tool turn should persist user, tool call, result, and reply");
      Assert
        (Messages.Element (2).Role = LLM.Types.Tool_Result,
         "Third message should be the persisted tool result");
      Assert
        (Messages.Element (2).Content.Element (0).Is_Error,
         "Persisted tool result block should preserve Is_Error=True");
      Assert
        (Ada.Strings.Fixed.Index
           (To_String (Messages.Element (2).Content.Element (0).Result_Text),
            "unknown tool")
         > 0,
         "Persisted tool result text should describe the unknown tool");
      Assert
        (Assistant_Text (Messages.Element (3)) = "Handled failure",
         "Final assistant reply should still complete after tool failure");

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Tool_Execution_Failure;

   procedure Test_Switch_Session_Loads_History (T : in out Test) is
      pragma Unreferenced (T);

      Home          : constant String  := "/tmp/coyote_llm_agent_test_9";
      Agent_Session : LLM.Agent.Session;
      Existing_Id   : Unbounded_String;
      User_Content  : LLM.Types.Content_Block_Vectors.Vector;
      Reply_Content : LLM.Types.Content_Block_Vectors.Vector;
      Home_Was_Set  : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home      : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set   : constant Boolean :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key       : constant String  :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");

      Existing_Id :=
        To_Unbounded_String
          (LLM.Session_Store.Create_Session
             (Ada.Directories.Current_Directory));

      User_Content.Append
        ((Kind => LLM.Types.Text_Block,
          Text => To_Unbounded_String ("Earlier question")));
      LLM.Session_Store.Append_Message
        (To_String (Existing_Id),
         (Role      => LLM.Types.User,
          Content   => User_Content,
          Tok_Usage =>
            (others => <>),
          Stop      => LLM.Types.Unknown_Stop,
          Timestamp => Null_Unbounded_String));

      Reply_Content.Append
        ((Kind => LLM.Types.Text_Block,
         Text  => To_Unbounded_String ("Earlier answer")));
      LLM.Session_Store.Append_Message
        (To_String (Existing_Id),
         (Role      => LLM.Types.Assistant,
          Content   => Reply_Content,
          Tok_Usage =>
            (Input       => 3,
             Output      => 2,
             Cache_Read     => 0,
             Cache_Read_Known => False,
             Cache_Write    => 0,
             Thinking       => 0,
             Context_Tokens => 3),
          Stop      => LLM.Types.Stop,
          Timestamp => Null_Unbounded_String));

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => True);

      LLM.Agent.Switch_Session (Agent_Session, To_String (Existing_Id));

      Assert
        (LLM.Agent.Session_Id (Agent_Session) = To_String (Existing_Id),
         "Switch_Session should update the active session id");
      Assert
        (LLM.Agent.Testing.History_Length (Agent_Session) = 2,
         "Switch_Session should pre-load the persisted history");
      Assert
        (LLM.Agent.Testing.History_Element (Agent_Session, 0).Role
         = LLM.Types.User,
         "First pre-loaded message should be the stored user message");
      Assert
        (To_String
           (LLM.Agent.Testing.History_Element (Agent_Session, 0).Content
              .Element
              (0)
              .Text)
         = "Earlier question",
         "Stored user text should be pre-loaded into S.History");
      Assert
        (LLM.Agent.Testing.History_Element (Agent_Session, 1).Role
         = LLM.Types.Assistant,
         "Second pre-loaded message should be the stored assistant reply");
      Assert
        (Assistant_Text (LLM.Agent.Testing.History_Element (Agent_Session, 1))
         = "Earlier answer",
         "Stored assistant text should be pre-loaded into S.History");

      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Switch_Session_Loads_History;

   procedure Test_Abort_Request (T : in out Test) is
      pragma Unreferenced (T);

      Home           : constant String   := "/tmp/coyote_llm_agent_test_3";
      Port           : constant Positive := 18_783;
      Agent_Session  : LLM.Agent.Session;
      Messages       : LLM.Types.Message_Vectors.Vector;
      Server_Stopped : Boolean           := False;
      Home_Was_Set   : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home       : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key        : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url        : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      protected State is
         procedure Note_End (Was_Aborted : Boolean);
         procedure Note_Error;
         function Saw_Aborted_End return Boolean;
         function Had_Error return Boolean;
      private
         Aborted_End : Boolean := False;
         Task_Error  : Boolean := False;
      end State;

      protected body State is
         procedure Note_End (Was_Aborted : Boolean) is
         begin
            Aborted_End := Was_Aborted;
         end Note_End;

         procedure Note_Error is
         begin
            Task_Error := True;
         end Note_Error;

         function Saw_Aborted_End return Boolean is
         begin
            return Aborted_End;
         end Saw_Aborted_End;

         function Had_Error return Boolean is
         begin
            return Task_Error;
         end Had_Error;
      end State;

      procedure On_Event (E : LLM.Events.Agent_Event'Class) is
      begin
         if E in LLM.Events.Agent_End_Event then
            State.Note_End (LLM.Events.Agent_End_Event (E).Was_Aborted);
         end if;
      end On_Event;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         delay 1.0;
         Res.Status := 200;
         Add_SSE_Header (Res);
         Append (Res.Body_Data, Text_SSE_Payload ("Too late", 1, 1));
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => True);

      Srv.Bind (Port);

      declare
         task Runner;

         task body Runner is
         begin
            LLM.Agent.Run_Prompt
              (S        => Agent_Session,
               Prompt   => "Abort this prompt",
               On_Event => On_Event'Access);
         exception
            when others =>
               State.Note_Error;
         end Runner;
      begin
         delay 0.10;
         LLM.Agent.Request_Abort (Agent_Session);

         for I in 1 .. 200 loop
            exit when Runner'Terminated;
            delay 0.05;
         end loop;

         Assert
           (Runner'Terminated, "Abort request must terminate within 10 s");
      end;

      Srv.Stop;
      Server_Stopped := True;

      Messages :=
        LLM.Session_Store.Load_Messages (LLM.Agent.Session_Id (Agent_Session));

      Assert (not State.Had_Error, "Run_Prompt task should not raise");
      Assert
        (State.Saw_Aborted_End,
         "Agent_End_Event should report Was_Aborted=True");
      Assert (Messages.Length = 0, "Abort should not persist any messages");

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Abort_Request;

   procedure Test_Abort_During_Thinking (T : in out Test) is
      pragma Unreferenced (T);

      Home : constant String := "/tmp/coyote_llm_agent_thinking_abort";
      Port : constant Positive := 18_792;
      Agent_Session : LLM.Agent.Session;
      Messages      : LLM.Types.Message_Vectors.Vector;
      Saw_Thinking_Delta : Boolean := False;
      Saw_Thinking_End   : Boolean := False;
      Saw_Message_End    : Boolean := False;
      End_Was_Aborted    : Boolean := True;
      Server_Stopped     : Boolean := False;
      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home : constant String :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key : constant String :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url : constant String :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      procedure On_Event (E : LLM.Events.Agent_Event'Class) is
      begin
         if E in LLM.Events.Message_Update_Event then
            if LLM.Events.Message_Update_Event (E).Kind
              = LLM.Events.Thinking_Delta
            then
               if not Saw_Thinking_Delta then
                  --  Stop while the provider is mid-thinking: the next
                  --  streamed event must abort the HTTP stream and close
                  --  the still-open thinking block.
                  Saw_Thinking_Delta := True;
                  LLM.Agent.Request_Abort (Agent_Session);
               end if;
            elsif LLM.Events.Message_Update_Event (E).Kind
              = LLM.Events.Thinking_End
            then
               Saw_Thinking_End := True;
            end if;
         elsif E in LLM.Events.Message_End_Event then
            Saw_Message_End := True;
         elsif E in LLM.Events.Agent_End_Event then
            End_Was_Aborted := LLM.Events.Agent_End_Event (E).Was_Aborted;
         end if;
      end On_Event;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         Res.Status := 200;
         Add_SSE_Header (Res);
         Append (Res.Body_Data, Thinking_SSE_Payload ("ponder"));
         Append (Res.Body_Data, Thinking_SSE_Payload ("ing"));
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => True);

      Srv.Bind (Port);

      LLM.Agent.Run_Prompt
        (S        => Agent_Session,
         Prompt   => "Abort during thinking",
         On_Event => On_Event'Access);

      Srv.Stop;
      Server_Stopped := True;

      Assert
        (Saw_Thinking_Delta,
         "the mock stream should deliver a thinking delta");
      Assert
        (Saw_Thinking_End,
         "abort during thinking must close the thinking block");
      Assert
        (End_Was_Aborted,
         "Agent_End_Event should report Was_Aborted=True");
      --  With no tool calls the aborted turn still preserves the partial
      --  assistant record; the message must be finalized at the abort,
      --  not delivered early from the unwind.
      Assert
        (not Saw_Message_End,
         "abort during thinking must not end the message early");
      Messages :=
        LLM.Session_Store.Load_Messages (LLM.Agent.Session_Id (Agent_Session));
      Assert
        (Messages.Length = 2,
         "the aborted thinking turn keeps the prompt and partial reply");

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Abort_During_Thinking;

   procedure Test_Abort_Batched_Tools_Keep_History_Valid (T : in out Test) is
      pragma Unreferenced (T);

      Home           : constant String   := "/tmp/coyote_llm_agent_test_5";
      Capture_Path   : constant String   := Home & "/resume_request.json";
      Abort_Port     : constant Positive := 18_786;
      Resume_Port    : constant Positive := 18_787;
      Agent_Session  : LLM.Agent.Session;
      Messages       : LLM.Types.Message_Vectors.Vector;
      Abort_Stopped  : Boolean           := False;
      Resume_Stopped : Boolean           := False;
      Home_Was_Set   : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home       : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key        : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url        : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      protected State is
         procedure Note_First_Tool_End;
         procedure Note_End (Was_Aborted : Boolean);
         procedure Note_Error;
         function Saw_First_Tool_End return Boolean;
         function Saw_Aborted_End return Boolean;
         function Had_Error return Boolean;
      private
         First_Tool_Ended : Boolean := False;
         Aborted_End      : Boolean := False;
         Task_Error       : Boolean := False;
      end State;

      protected body State is
         procedure Note_First_Tool_End is
         begin
            First_Tool_Ended := True;
         end Note_First_Tool_End;

         procedure Note_End (Was_Aborted : Boolean) is
         begin
            Aborted_End := Was_Aborted;
         end Note_End;

         procedure Note_Error is
         begin
            Task_Error := True;
         end Note_Error;

         function Saw_First_Tool_End return Boolean is
         begin
            return First_Tool_Ended;
         end Saw_First_Tool_End;

         function Saw_Aborted_End return Boolean is
         begin
            return Aborted_End;
         end Saw_Aborted_End;

         function Had_Error return Boolean is
         begin
            return Task_Error;
         end Had_Error;
      end State;

      procedure On_Event (E : LLM.Events.Agent_Event'Class) is
      begin
         if E in LLM.Events.Tool_Execution_End_Event then
            declare
               Tool_End : constant LLM.Events.Tool_Execution_End_Event :=
                 LLM.Events.Tool_Execution_End_Event (E);
            begin
               if To_String (Tool_End.Tool_Call_Id) = "call_1" then
                  State.Note_First_Tool_End;
                  LLM.Agent.Request_Abort (Agent_Session);
               end if;
            end;
         elsif E in LLM.Events.Agent_End_Event then
            State.Note_End (LLM.Events.Agent_End_Event (E).Was_Aborted);
         end if;
      end On_Event;

      procedure Ignore_Event (E : LLM.Events.Agent_Event'Class) is
         pragma Unreferenced (E);
      begin
         null;
      end Ignore_Event;

      Two_Tool_SSE : constant String := Tool_Call_SSE_Payload
          ((1 =>
              Tool_Call_Def
                (Tool_Call_Id   => "call_1",
                 Tool_Name      => "shell",
                 Arguments_Json => "{""command"":""printf first-ok""}"),
            2 =>
              Tool_Call_Def
                (Tool_Call_Id   => "call_2",
                 Tool_Name      => "shell",
                 Arguments_Json => "{""command"":""printf second-ok""}")),
           Prompt_Tokens     => 14,
           Completion_Tokens => 7);

      procedure Handle_Abort
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         Res.Status := 200;
         Add_SSE_Header (Res);
         Append (Res.Body_Data, Two_Tool_SSE);
      end Handle_Abort;

      Srv_Abort : Test_HTTP_Server.Server (Handle_Abort'Unrestricted_Access);

      procedure Handle_Resume
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         File : Ada.Text_IO.File_Type;
      begin
         Ada.Text_IO.Create (File, Ada.Text_IO.Out_File, Capture_Path);
         Ada.Text_IO.Put (File, To_String (Req.Body_Data));
         Ada.Text_IO.Close (File);

         Res.Status := 200;
         Add_SSE_Header (Res);
         Append (Res.Body_Data, Text_SSE_Payload ("Recovered", 16, 3));
      end Handle_Resume;

      Srv_Resume : Test_HTTP_Server.Server (Handle_Resume'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Abort_Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => False);

      Srv_Abort.Bind (Abort_Port);

      declare
         task Runner;

         task body Runner is
         begin
            LLM.Agent.Run_Prompt
              (S        => Agent_Session,
               Prompt   => "Use two tools",
               On_Event => On_Event'Access);
         exception
            when others =>
               State.Note_Error;
         end Runner;
      begin
         for I in 1 .. 100 loop
            exit when State.Saw_First_Tool_End;
            delay 0.05;
         end loop;

         Assert
           (State.Saw_First_Tool_End,
            "First tool should complete before the abort callback fires");

         for I in 1 .. 100 loop
            exit when Runner'Terminated;
            delay 0.05;
         end loop;

         Assert (Runner'Terminated, "Aborted Run_Prompt should terminate");
      end;

      Srv_Abort.Stop;
      Abort_Stopped := True;

      Assert (not State.Had_Error, "Aborted Run_Prompt should not raise");
      Assert
        (State.Saw_Aborted_End,
         "Agent_End_Event should report Was_Aborted=True");

      Messages :=
        LLM.Session_Store.Load_Messages (LLM.Agent.Session_Id (Agent_Session));
      Assert
        (Messages.Length = 4,
         "Aborted turn should persist tool results for recoverability");

      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Resume_Port) & "/api/v1");
      Srv_Resume.Bind (Resume_Port);

      LLM.Agent.Run_Prompt
        (S        => Agent_Session,
         Prompt   => "After abort",
         On_Event => Ignore_Event'Access);

      Srv_Resume.Stop;
      Resume_Stopped := True;

      declare
         Parsed : constant GNATCOLL.JSON.Read_Result :=
           GNATCOLL.JSON.Read (Read_File (Capture_Path));
      begin
         Assert (Parsed.Success, "Captured resume request should parse");

         declare
            function Json_String
              (Value : GNATCOLL.JSON.JSON_Value; Field : String) return String
            is
            begin
               return Value.Get (Field).Get;
            end Json_String;

            Request    : constant GNATCOLL.JSON.JSON_Value := Parsed.Value;
            Msgs       : constant GNATCOLL.JSON.JSON_Array :=
              Legacy_Message_Array (Request);
            Sys_Offset : constant Natural                  :=
              (if
                 GNATCOLL.JSON.Length (Msgs) > 0
                 and then Json_String (GNATCOLL.JSON.Get (Msgs, 1), "role")
                   = "system"
               then
                 1
               else 0);
            Calls      : constant GNATCOLL.JSON.JSON_Array :=
              GNATCOLL.JSON.Get (Msgs, 2 + Sys_Offset).Get ("tool_calls").Get;
         begin
            Assert
              (GNATCOLL.JSON.Length (Msgs) = 5 + Sys_Offset,
               "Resume request should include the aborted tool batch"
               & " in memory");
            Assert
              (Json_String (GNATCOLL.JSON.Get (Msgs, 1 + Sys_Offset), "role")
               = "user",
               "First request message should be the original user prompt");
            Assert
              (Ada.Strings.Fixed.Index
                 (Json_String
                    (GNATCOLL.JSON.Get (Msgs, 1 + Sys_Offset), "content"),
                  "Use two tools")
               = 1,
               "Original user prompt should remain in history");
            Assert
              (Json_String (GNATCOLL.JSON.Get (Msgs, 2 + Sys_Offset), "role")
               = "assistant",
               "Assistant tool-call message should precede tool results");
            Assert
              (GNATCOLL.JSON.Length (Calls) = 2,
               "Assistant history message should include both tool calls");
            Assert
              (Json_String (GNATCOLL.JSON.Get (Calls, 1), "id") = "call_1",
               "First tool call id should be preserved");
            Assert
              (Json_String (GNATCOLL.JSON.Get (Calls, 2), "id") = "call_2",
               "Second tool call id should be preserved");
            Assert
              (Json_String (GNATCOLL.JSON.Get (Msgs, 3 + Sys_Offset), "role")
               = "tool",
               "First tool result should follow the assistant tool call");
            Assert
              (Json_String
                 (GNATCOLL.JSON.Get (Msgs, 3 + Sys_Offset), "tool_call_id")
               = "call_1",
               "First tool result should match call_1");
            Assert
              (Ada.Strings.Fixed.Index
                 (Json_String
                    (GNATCOLL.JSON.Get (Msgs, 3 + Sys_Offset), "content"),
                  "first-ok")
               > 0,
               "First tool result should contain the real command output");
            Assert
              (Json_String (GNATCOLL.JSON.Get (Msgs, 4 + Sys_Offset), "role")
               = "tool",
               "Second tool result should be present after abort");
            Assert
              (Json_String
                 (GNATCOLL.JSON.Get (Msgs, 4 + Sys_Offset), "tool_call_id")
               = "call_2",
               "Second tool result should match call_2");
            Assert
              (Json_String (GNATCOLL.JSON.Get (Msgs, 5 + Sys_Offset), "role")
               = "user",
               "Final message should be the after-abort user prompt");
            Assert
              (Ada.Strings.Fixed.Index
                 (Json_String
                    (GNATCOLL.JSON.Get (Msgs, 5 + Sys_Offset), "content"),
                  "After abort")
               = 1,
               "After-abort user prompt should be preserved in history");
         end;
      end;

      Messages :=
        LLM.Session_Store.Load_Messages (LLM.Agent.Session_Id (Agent_Session));
      Assert
        (Messages.Length = 6,
         "Session file should contain aborted tool results plus completed turn");
      Assert
        (Assistant_Text (Messages.Element (5)) = "Recovered",
         "Second prompt should still complete after the aborted turn");

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Abort_Stopped then
            begin
               Srv_Abort.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         if not Resume_Stopped then
            begin
               Srv_Resume.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Abort_Batched_Tools_Keep_History_Valid;

   --  ── Steering checkpoint ──────────────────────────────────────────────

   --  Steering submitted from a tool-execution callback stays queued until
   --  the whole batch has been appended to history.  The next request
   --  carries the messages FIFO after every tool result, each is reported
   --  Applied exactly once, and the run emits a single Agent_End.
   procedure Test_Steering_FIFO_After_Tool_Batch (T : in out Test) is
      pragma Unreferenced (T);

      Home           : constant String   :=
        "/tmp/coyote_llm_agent_steering_batch";
      Port           : constant Positive := 18_890;
      Agent_Session  : LLM.Agent.Session;
      Messages       : LLM.Types.Message_Vectors.Vector;
      Server_Stopped : Boolean           := False;
      Home_Was_Set   : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home       : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key        : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url        : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      Steer_Inbox : aliased LLM.Steering.Inbox;

      protected State is
         procedure Note_Submit (Result : LLM.Steering.Submission);
         procedure Note_Applied (Request_Id : String);
         procedure Note_Rejected (Request_Id : String; Reason : String);
         procedure Note_End (Was_Aborted : Boolean);
         procedure Note_Request1
           (One_Msg, Has_Prompt, Had_Steer : Boolean);
         procedure Note_Request2 (Msg_Count : Natural; Fifo_Ok : Boolean);
         function Queued_Count return Natural;
         function Other_Submit_Count return Natural;
         function Applied_Count return Natural;
         function Applied_Ids return String;
         function Rejected_Count return Natural;
         function Last_Reject_Text return String;
         function End_Count return Natural;
         function Saw_Aborted_End return Boolean;
         function Request1_Ok return Boolean;
         function Request2_Msgs return Natural;
         function Request2_Fifo_Ok return Boolean;
      private
         Queued_N    : Natural          := 0;
         Other_N     : Natural          := 0;
         Applied_N   : Natural          := 0;
         Applied_Seq : Unbounded_String := Null_Unbounded_String;
         Rejected_N  : Natural          := 0;
         Reject_Text : Unbounded_String := Null_Unbounded_String;
         End_N       : Natural          := 0;
         Aborted_End : Boolean          := False;
         Req1_Ok     : Boolean          := False;
         Req2_Count  : Natural          := 0;
         Req2_Fifo   : Boolean          := False;
      end State;

      protected body State is
         procedure Note_Submit (Result : LLM.Steering.Submission) is
         begin
            if Result = LLM.Steering.Queued then
               Queued_N := Queued_N + 1;
            else
               Other_N := Other_N + 1;
            end if;
         end Note_Submit;

         procedure Note_Applied (Request_Id : String) is
         begin
            Applied_N := Applied_N + 1;
            if Length (Applied_Seq) > 0 then
               Append (Applied_Seq, ",");
            end if;
            Append (Applied_Seq, Request_Id);
         end Note_Applied;

         procedure Note_Rejected (Request_Id : String; Reason : String) is
         begin
            Rejected_N  := Rejected_N + 1;
            Reject_Text := To_Unbounded_String (Request_Id & ": " & Reason);
         end Note_Rejected;

         procedure Note_End (Was_Aborted : Boolean) is
         begin
            End_N       := End_N + 1;
            Aborted_End := Was_Aborted;
         end Note_End;

         procedure Note_Request1
           (One_Msg, Has_Prompt, Had_Steer : Boolean) is
         begin
            Req1_Ok := One_Msg and then Has_Prompt and then not Had_Steer;
         end Note_Request1;

         procedure Note_Request2 (Msg_Count : Natural; Fifo_Ok : Boolean) is
         begin
            Req2_Count := Msg_Count;
            Req2_Fifo  := Fifo_Ok;
         end Note_Request2;

         function Queued_Count return Natural is (Queued_N);
         function Other_Submit_Count return Natural is (Other_N);
         function Applied_Count return Natural is (Applied_N);
         function Applied_Ids return String is (To_String (Applied_Seq));
         function Rejected_Count return Natural is (Rejected_N);
         function Last_Reject_Text return String is (To_String (Reject_Text));
         function End_Count return Natural is (End_N);
         function Saw_Aborted_End return Boolean is (Aborted_End);
         function Request1_Ok return Boolean is (Req1_Ok);
         function Request2_Msgs return Natural is (Req2_Count);
         function Request2_Fifo_Ok return Boolean is (Req2_Fifo);
      end State;

      procedure On_Event (E : LLM.Events.Agent_Event'Class) is
      begin
         if E in LLM.Events.Tool_Execution_End_Event then
            declare
               Tool_End : constant LLM.Events.Tool_Execution_End_Event :=
                 LLM.Events.Tool_Execution_End_Event (E);
            begin
               if To_String (Tool_End.Tool_Call_Id) = "call_1" then
                  declare
                     Result : LLM.Steering.Submission;
                  begin
                     Steer_Inbox.Submit
                       (Item =>
                          (Request_Id => To_Unbounded_String ("steer-a"),
                           Text       => To_Unbounded_String ("STEER-ALPHA"),
                           Images     => LLM.Types.User_Images.Empty_Vector),
                        Result => Result);
                     State.Note_Submit (Result);
                     Steer_Inbox.Submit
                       (Item =>
                          (Request_Id => To_Unbounded_String ("steer-b"),
                           Text       => To_Unbounded_String ("STEER-BRAVO"),
                           Images     => LLM.Types.User_Images.Empty_Vector),
                        Result => Result);
                     State.Note_Submit (Result);
                  end;
               end if;
            end;
         elsif E in LLM.Events.Agent_End_Event then
            State.Note_End (LLM.Events.Agent_End_Event (E).Was_Aborted);
         end if;
      end On_Event;

      procedure On_Steering
        (Item   : LLM.Steering.Message;
         Status : LLM.Steering.Delivery_Status;
         Reason : String)
      is
      begin
         case Status is
            when LLM.Steering.Applied =>
               State.Note_Applied (To_String (Item.Request_Id));
            when LLM.Steering.Rejected =>
               State.Note_Rejected (To_String (Item.Request_Id), Reason);
         end case;
      end On_Steering;

      Two_Tool_SSE : constant String := Tool_Call_SSE_Payload
          ((1 =>
              Tool_Call_Def
                (Tool_Call_Id   => "call_1",
                 Tool_Name      => "shell",
                 Arguments_Json => "{""command"":""printf first-ok""}"),
            2 =>
              Tool_Call_Def
                (Tool_Call_Id   => "call_2",
                 Tool_Name      => "shell",
                 Arguments_Json => "{""command"":""printf second-ok""}")),
           Prompt_Tokens     => 14,
           Completion_Tokens => 7);

      Request_Count : aliased Natural := 0;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         use GNATCOLL.JSON;
         Request_Text     : constant String     := To_String (Req.Body_Data);
         Parsed   : constant Read_Result := Read (Request_Text);
         Req_Body : constant JSON_Value  := Parsed.Value;
         All_Msgs : constant JSON_Array  := Legacy_Message_Array (Req_Body);

         function Is_System (M : JSON_Value) return Boolean is
         begin
            return String'(M.Get ("role").Get) = "system";
         end Is_System;

         Msgs : JSON_Array;
      begin
         for I in 1 .. Length (All_Msgs) loop
            if not Is_System (Get (All_Msgs, I)) then
               Append (Msgs, Get (All_Msgs, I));
            end if;
         end loop;

         Request_Count := Request_Count + 1;
         Res.Status    := 200;
         Add_SSE_Header (Res);

         if Request_Count = 1 then
            --  Observations are recorded here and asserted from the test
            --  task: a raising server task would only drop the response.
            State.Note_Request1
              (One_Msg => Length (Msgs) = 1,
               Has_Prompt =>
                 Length (Msgs) = 1
                 and then Ada.Strings.Fixed.Index
                   (String'(Get (Msgs, 1).Get ("content").Get),
                    "Use two tools") = 1,
               Had_Steer =>
                 Ada.Strings.Fixed.Index (Request_Text, "STEER-ALPHA") > 0
                 or else Ada.Strings.Fixed.Index (Request_Text, "STEER-BRAVO") > 0);
            Append (Res.Body_Data, Two_Tool_SSE);
         else
            declare
               N_Msgs : constant Natural := Length (Msgs);
               Roles_Ok : constant Boolean :=
                 N_Msgs = 6
                 and then String'(Get (Msgs, 2).Get ("role").Get)
                   = "assistant"
                 and then
                   GNATCOLL.JSON.Length
                     (Get (Msgs, 2).Get ("tool_calls").Get) = 2
                 and then String'(Get (Msgs, 3).Get ("tool_call_id").Get)
                   = "call_1"
                 and then String'(Get (Msgs, 4).Get ("tool_call_id").Get)
                   = "call_2"
                 and then String'(Get (Msgs, 5).Get ("role").Get) = "user"
                 and then String'(Get (Msgs, 6).Get ("role").Get) = "user"
                 and then
                   Ada.Strings.Fixed.Index
                     (String'(Get (Msgs, 5).Get ("content").Get),
                      "STEER-ALPHA") = 1
                 and then
                   Ada.Strings.Fixed.Index
                     (String'(Get (Msgs, 6).Get ("content").Get),
                      "STEER-BRAVO") = 1;
               --  Message order in Legacy_Message_Array already proves the
               --  steering turns follow both tool results; the raw body
               --  probes add their internal FIFO order.
               Alpha  : constant Natural :=
                 Ada.Strings.Fixed.Index (Request_Text, "STEER-ALPHA");
               Bravo  : constant Natural :=
                 Ada.Strings.Fixed.Index (Request_Text, "STEER-BRAVO");
            begin
               State.Note_Request2
                 (Msg_Count => N_Msgs,
                  Fifo_Ok => Roles_Ok
                    and then Alpha > 0
                    and then Bravo > Alpha);
            end;
            Append (Res.Body_Data, Text_SSE_Payload ("Steered done", 22, 5));
         end if;
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => False);

      Srv.Bind (Port);

      LLM.Agent.Run_Prompt
        (S           => Agent_Session,
         Prompt      => "Use two tools",
         On_Event    => On_Event'Access,
         Steering    => Steer_Inbox'Access,
         On_Steering => On_Steering'Access);

      Srv.Stop;
      Server_Stopped := True;

      Assert
        (Request_Count = 2,
         "A steered tool batch should make exactly two provider requests");
      Assert
        (State.Request1_Ok,
         "The first request carries only the prompt, without steering");
      Assert
        (State.Request2_Msgs = 6,
         "The second request should carry prompt, batch, two results, and"
         & " both steering turns");
      Assert
        (State.Request2_Fifo_Ok,
         "The second request should place steering FIFO after all results");
      Assert
        (State.Queued_Count = 2,
         "Both steering submissions should be accepted as Queued");
      Assert
        (State.Other_Submit_Count = 0,
         "Steering submissions must not be rejected or inactive");
      Assert
        (State.Applied_Count = 2,
         "Each queued steering message must be applied exactly once");
      Assert
        (State.Applied_Ids = "steer-a,steer-b",
         "Applied steering callbacks must preserve FIFO order");
      Assert
        (State.Rejected_Count = 0,
         "A completed steered run must not report rejections");
      Assert
        (State.Last_Reject_Text = "",
         "No rejection reason should be recorded for a completed run");
      Assert
        (State.End_Count = 1,
         "A steered run must emit exactly one Agent_End_Event");
      Assert
        (not State.Saw_Aborted_End,
         "A steered run should complete normally");

      Messages :=
        LLM.Session_Store.Load_Messages (LLM.Agent.Session_Id (Agent_Session));
      Assert
        (Messages.Length = 7,
         "Steering should append after prompt, tool batch, and both results"
         & " and before the final reply");
      Assert
        (Messages.Element (0).Role = LLM.Types.User,
         "First history message should be the prompt");
      Assert
        (Messages.Element (1).Role = LLM.Types.Assistant,
         "Second history message should be the tool-call batch");
      Assert
        (Messages.Element (2).Role = LLM.Types.Tool_Result
         and then Messages.Element (3).Role = LLM.Types.Tool_Result,
         "Both tool results should immediately follow the tool batch");
      Assert
        (To_String (Messages.Element (2).Content.Element (0).Result_Id)
         = "call_1"
         and then
           To_String (Messages.Element (3).Content.Element (0).Result_Id)
           = "call_2",
         "Tool results should retain call order");
      Assert
        (Messages.Element (4).Role = LLM.Types.User
         and then Messages.Element (5).Role = LLM.Types.User,
         "Steering turns should follow all matching tool results");
      Assert
        (Assistant_Text (Messages.Element (4)) = "STEER-ALPHA",
         "First steering turn should be appended first (FIFO)");
      Assert
        (Assistant_Text (Messages.Element (5)) = "STEER-BRAVO",
         "Second steering turn should be appended second (FIFO)");
      Assert
        (Messages.Element (6).Role = LLM.Types.Assistant
         and then Assistant_Text (Messages.Element (6)) = "Steered done",
         "Final reply should follow the steering turns");

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Steering_FIFO_After_Tool_Batch;

   --  Steering submitted while the loop is paused before its first request
   --  is applied to that request FIFO and reported Applied exactly once.
   procedure Test_Steering_Applied_After_Pause (T : in out Test) is
      pragma Unreferenced (T);

      Home           : constant String   :=
        "/tmp/coyote_llm_agent_steering_pause";
      Port           : constant Positive := 18_891;
      Agent_Session  : LLM.Agent.Session;
      Messages       : LLM.Types.Message_Vectors.Vector;
      Server_Stopped : Boolean           := False;
      Home_Was_Set   : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home       : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key        : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url        : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      Steer_Inbox : aliased LLM.Steering.Inbox;

      protected State is
         procedure Note_Paused;
         procedure Note_Paused_Submitted;
         procedure Note_Submit (Result : LLM.Steering.Submission);
         procedure Note_Applied (Request_Id : String);
         procedure Note_Rejected (Request_Id : String; Reason : String);
         procedure Note_End (Was_Aborted : Boolean);
         procedure Note_Error;
         procedure Note_Body_Order (Alpha, Bravo : Natural);
         function Saw_Paused return Boolean;
         function Saw_Paused_Submitted return Boolean;
         function Queued_Count return Natural;
         function Applied_Count return Natural;
         function Applied_Ids return String;
         function Rejected_Count return Natural;
         function Last_Reject_Text return String;
         function End_Count return Natural;
         function Saw_Aborted_End return Boolean;
         function Had_Error return Boolean;
         function Body_Had_FIFO return Boolean;
      private
         Paused      : Boolean          := False;
         Submitted   : Boolean          := False;
         Queued_N    : Natural          := 0;
         Applied_N   : Natural          := 0;
         Applied_Seq : Unbounded_String := Null_Unbounded_String;
         Rejected_N  : Natural          := 0;
         Reject_Text : Unbounded_String := Null_Unbounded_String;
         End_N       : Natural          := 0;
         Aborted_End : Boolean          := False;
         Task_Error  : Boolean          := False;
         Body_FIFO   : Boolean          := False;
      end State;

      protected body State is
         procedure Note_Paused is
         begin
            Paused := True;
         end Note_Paused;

         procedure Note_Paused_Submitted is
         begin
            Submitted := True;
         end Note_Paused_Submitted;

         procedure Note_Submit (Result : LLM.Steering.Submission) is
         begin
            if Result = LLM.Steering.Queued then
               Queued_N := Queued_N + 1;
            end if;
         end Note_Submit;

         procedure Note_Applied (Request_Id : String) is
         begin
            Applied_N := Applied_N + 1;
            if Length (Applied_Seq) > 0 then
               Append (Applied_Seq, ",");
            end if;
            Append (Applied_Seq, Request_Id);
         end Note_Applied;

         procedure Note_Rejected (Request_Id : String; Reason : String) is
         begin
            Rejected_N  := Rejected_N + 1;
            Reject_Text := To_Unbounded_String (Request_Id & ": " & Reason);
         end Note_Rejected;

         procedure Note_End (Was_Aborted : Boolean) is
         begin
            End_N       := End_N + 1;
            Aborted_End := Was_Aborted;
         end Note_End;

         procedure Note_Error is
         begin
            Task_Error := True;
         end Note_Error;

         procedure Note_Body_Order (Alpha, Bravo : Natural) is
         begin
            Body_FIFO := Alpha > 0 and then Bravo > Alpha;
         end Note_Body_Order;

         function Saw_Paused return Boolean is (Paused);
         function Saw_Paused_Submitted return Boolean is (Submitted);
         function Queued_Count return Natural is (Queued_N);
         function Applied_Count return Natural is (Applied_N);
         function Applied_Ids return String is (To_String (Applied_Seq));
         function Rejected_Count return Natural is (Rejected_N);
         function Last_Reject_Text return String is (To_String (Reject_Text));
         function End_Count return Natural is (End_N);
         function Saw_Aborted_End return Boolean is (Aborted_End);
         function Had_Error return Boolean is (Task_Error);
         function Body_Had_FIFO return Boolean is (Body_FIFO);
      end State;

      procedure On_Event (E : LLM.Events.Agent_Event'Class) is
      begin
         if E in LLM.Events.Agent_Paused_Event then
            State.Note_Paused;
            declare
               Result : LLM.Steering.Submission;
            begin
               Steer_Inbox.Submit
                 (Item =>
                    (Request_Id => To_Unbounded_String ("steer-a"),
                     Text       => To_Unbounded_String ("STEER-ALPHA"),
                     Images     => LLM.Types.User_Images.Empty_Vector),
                  Result => Result);
               State.Note_Submit (Result);
               Steer_Inbox.Submit
                 (Item =>
                    (Request_Id => To_Unbounded_String ("steer-b"),
                     Text       => To_Unbounded_String ("STEER-BRAVO"),
                     Images     => LLM.Types.User_Images.Empty_Vector),
                  Result => Result);
               State.Note_Submit (Result);
            end;
            --  Resume is issued by the test task, so the queue is known to
            --  hold both messages before the paused loop resumes and drains.
            State.Note_Paused_Submitted;
         elsif E in LLM.Events.Agent_End_Event then
            State.Note_End (LLM.Events.Agent_End_Event (E).Was_Aborted);
         end if;
      end On_Event;

      procedure On_Steering
        (Item   : LLM.Steering.Message;
         Status : LLM.Steering.Delivery_Status;
         Reason : String)
      is
      begin
         case Status is
            when LLM.Steering.Applied =>
               State.Note_Applied (To_String (Item.Request_Id));
            when LLM.Steering.Rejected =>
               State.Note_Rejected (To_String (Item.Request_Id), Reason);
         end case;
      end On_Steering;

      Request_Count : aliased Natural := 0;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         Request_Text  : constant String := To_String (Req.Body_Data);
         Alpha : constant Natural :=
           Ada.Strings.Fixed.Index (Request_Text, "STEER-ALPHA");
         Bravo : constant Natural :=
           Ada.Strings.Fixed.Index (Request_Text, "STEER-BRAVO");
      begin
         Request_Count := Request_Count + 1;
         Res.Status    := 200;
         Add_SSE_Header (Res);

         if Request_Count = 1 then
            State.Note_Body_Order (Alpha, Bravo);
            Append (Res.Body_Data, Text_SSE_Payload ("Pause steered", 12, 4));
         else
            --  Request_Count is asserted by the test task; keep the
            --  server answer well formed rather than raising in this task.
            Append (Res.Body_Data, Text_SSE_Payload ("Unexpected", 1, 1));
         end if;
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => True);

      --  Pause fires at the first turn boundary, before any request.
      LLM.Agent.Request_Pause (Agent_Session);

      Srv.Bind (Port);

      declare
         task Runner;

         task body Runner is
         begin
            LLM.Agent.Run_Prompt
              (S           => Agent_Session,
               Prompt      => "Pause then steer",
               On_Event    => On_Event'Access,
               Steering    => Steer_Inbox'Access,
               On_Steering => On_Steering'Access);
         exception
            when others =>
               State.Note_Error;
         end Runner;
      begin
         --  The event callback queues both messages from the paused task;
         --  only then does this task release the loop to drain them.
         for I in 1 .. 100 loop
            exit when State.Saw_Paused_Submitted;
            delay 0.05;
         end loop;

         --  Harmless when the pause never fired; releases the loop if it did.
         LLM.Agent.Resume (Agent_Session);

         for I in 1 .. 200 loop
            exit when Runner'Terminated;
            delay 0.05;
         end loop;

         if not Runner'Terminated then
            --  Never leave the runner alive across fixture teardown.
            LLM.Agent.Request_Abort (Agent_Session);
            for I in 1 .. 200 loop
               exit when Runner'Terminated;
               delay 0.05;
            end loop;
         end if;

         Assert (Runner'Terminated, "Paused Run_Prompt should terminate");
      end;

      Srv.Stop;
      Server_Stopped := True;

      Assert
        (not State.Had_Error,
         "Paused Run_Prompt should not raise");
      Assert
        (State.Saw_Paused_Submitted,
         "Pause should fire and accept steering within 5 s");
      Assert (State.Saw_Paused, "Pause should fire at the turn boundary");
      Assert
        (Request_Count = 1,
         "Paused steering should not trigger an extra provider request");
      Assert
        (State.Body_Had_FIFO,
         "Paused steering should reach the next request FIFO");
      Assert
        (State.Queued_Count = 2,
         "Both paused steering submissions should be Queued");
      Assert
        (State.Applied_Count = 2,
         "Each paused steering message must be applied exactly once");
      Assert
        (State.Applied_Ids = "steer-a,steer-b",
         "Paused steering callbacks must preserve FIFO order");
      Assert
        (State.Rejected_Count = 0,
         "Paused steering should not be rejected");
      Assert
        (State.Last_Reject_Text = "",
         "No rejection reason should be recorded for a paused run");
      Assert
        (State.End_Count = 1,
         "A paused steered run must emit exactly one Agent_End_Event");
      Assert
        (not State.Saw_Aborted_End,
         "A paused steered run should complete normally");

      Messages :=
        LLM.Session_Store.Load_Messages (LLM.Agent.Session_Id (Agent_Session));
      Assert
        (Messages.Length = 4,
         "Prompt and both steering turns plus the reply should persist");
      Assert
        (Messages.Element (0).Role = LLM.Types.User,
         "First history message should be the prompt");
      Assert
        (Assistant_Text (Messages.Element (1)) = "STEER-ALPHA"
         and then Assistant_Text (Messages.Element (2)) = "STEER-BRAVO",
         "Steering turns should be appended FIFO after the prompt");
      Assert
        (Assistant_Text (Messages.Element (3)) = "Pause steered",
         "Final reply should follow the steering turns");

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Steering_Applied_After_Pause;

   --  A Stop requested after a steering message is queued but before the
   --  next drain rejects that message once with the stop reason, never
   --  appends it to history, and still emits one aborted Agent_End.
   procedure Test_Steering_Rejected_When_Stopped_While_Queued
     (T : in out Test)
   is
      pragma Unreferenced (T);

      Home           : constant String   :=
        "/tmp/coyote_llm_agent_steering_stop";
      Port           : constant Positive := 18_892;
      Agent_Session  : LLM.Agent.Session;
      Messages       : LLM.Types.Message_Vectors.Vector;
      Server_Stopped : Boolean           := False;
      Home_Was_Set   : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home       : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key        : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url        : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      Steer_Inbox : aliased LLM.Steering.Inbox;

      protected State is
         procedure Claim_Submission (Claimed : out Boolean);
         procedure Note_Submit (Result : LLM.Steering.Submission);
         procedure Note_Applied (Request_Id : String);
         procedure Note_Rejected (Request_Id : String; Reason : String);
         procedure Note_End (Was_Aborted : Boolean);
         function Queued_Count return Natural;
         function Applied_Count return Natural;
         function Rejected_Count return Natural;
         function Last_Reject_Text return String;
         function End_Count return Natural;
         function Saw_Aborted_End return Boolean;
      private
         Submitted   : Boolean          := False;
         Queued_N    : Natural          := 0;
         Applied_N   : Natural          := 0;
         Rejected_N  : Natural          := 0;
         Reject_Text : Unbounded_String := Null_Unbounded_String;
         End_N       : Natural          := 0;
         Aborted_End : Boolean          := False;
      end State;

      protected body State is
         procedure Claim_Submission (Claimed : out Boolean) is
         begin
            Claimed   := not Submitted;
            Submitted := True;
         end Claim_Submission;

         procedure Note_Submit (Result : LLM.Steering.Submission) is
         begin
            if Result = LLM.Steering.Queued then
               Queued_N := Queued_N + 1;
            end if;
         end Note_Submit;

         procedure Note_Applied (Request_Id : String) is
            pragma Unreferenced (Request_Id);
         begin
            Applied_N := Applied_N + 1;
         end Note_Applied;

         procedure Note_Rejected (Request_Id : String; Reason : String) is
         begin
            Rejected_N  := Rejected_N + 1;
            Reject_Text := To_Unbounded_String (Request_Id & ": " & Reason);
         end Note_Rejected;

         procedure Note_End (Was_Aborted : Boolean) is
         begin
            End_N       := End_N + 1;
            Aborted_End := Was_Aborted;
         end Note_End;

         function Queued_Count return Natural is (Queued_N);
         function Applied_Count return Natural is (Applied_N);
         function Rejected_Count return Natural is (Rejected_N);
         function Last_Reject_Text return String is (To_String (Reject_Text));
         function End_Count return Natural is (End_N);
         function Saw_Aborted_End return Boolean is (Aborted_End);
      end State;

      procedure On_Event (E : LLM.Events.Agent_Event'Class) is
      begin
         if E in LLM.Events.Tool_Execution_End_Event then
            declare
               Claimed : Boolean;
            begin
               State.Claim_Submission (Claimed);
               if Claimed then
                  declare
                     Result : LLM.Steering.Submission;
                  begin
                     Steer_Inbox.Submit
                       (Item =>
                          (Request_Id => To_Unbounded_String ("steer-stop"),
                           Text       =>
                             To_Unbounded_String ("STEER-STOPPED"),
                           Images     =>
                             LLM.Types.User_Images.Empty_Vector),
                        Result => Result);
                     State.Note_Submit (Result);
                  end;
                  LLM.Agent.Request_Abort (Agent_Session);
               end if;
            end;
         elsif E in LLM.Events.Agent_End_Event then
            State.Note_End (LLM.Events.Agent_End_Event (E).Was_Aborted);
         end if;
      end On_Event;

      procedure On_Steering
        (Item   : LLM.Steering.Message;
         Status : LLM.Steering.Delivery_Status;
         Reason : String)
      is
      begin
         case Status is
            when LLM.Steering.Applied =>
               State.Note_Applied (To_String (Item.Request_Id));
            when LLM.Steering.Rejected =>
               State.Note_Rejected (To_String (Item.Request_Id), Reason);
         end case;
      end On_Steering;

      Two_Tool_SSE : constant String := Tool_Call_SSE_Payload
          ((1 =>
              Tool_Call_Def
                (Tool_Call_Id   => "call_1",
                 Tool_Name      => "shell",
                 Arguments_Json => "{""command"":""printf first-ok""}"),
            2 =>
              Tool_Call_Def
                (Tool_Call_Id   => "call_2",
                 Tool_Name      => "shell",
                 Arguments_Json => "{""command"":""printf second-ok""}")),
           Prompt_Tokens     => 14,
           Completion_Tokens => 7);

      Request_Count : aliased Natural := 0;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         Request_Count := Request_Count + 1;
         Res.Status    := 200;
         Add_SSE_Header (Res);

         if Request_Count = 1 then
            Append (Res.Body_Data, Two_Tool_SSE);
         else
            --  Request_Count is asserted by the test task; keep the
            --  server answer well formed rather than raising in this task.
            Append (Res.Body_Data, Text_SSE_Payload ("Unexpected", 1, 1));
         end if;
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => False);

      Srv.Bind (Port);

      LLM.Agent.Run_Prompt
        (S           => Agent_Session,
         Prompt      => "Use two tools then stop",
         On_Event    => On_Event'Access,
         Steering    => Steer_Inbox'Access,
         On_Steering => On_Steering'Access);

      Srv.Stop;
      Server_Stopped := True;

      Assert
        (Request_Count = 1,
         "Stopping before the drain must not issue another request");
      Assert
        (State.Queued_Count = 1,
         "Steering submitted during the tool batch should be Queued");
      Assert
        (State.Applied_Count = 0,
         "Steering queued when Stop arrives must never be applied");
      Assert
        (State.Rejected_Count = 1,
         "Queued steering should be rejected exactly once on Stop");
      Assert
        (State.Last_Reject_Text = "steer-stop: The run was stopped.",
         "Rejection should carry the stop reason and request id");
      Assert
        (State.End_Count = 1,
         "A stopped steered run must emit exactly one Agent_End_Event");
      Assert
        (State.Saw_Aborted_End,
         "Agent_End_Event should report Was_Aborted=True");

      Messages :=
        LLM.Session_Store.Load_Messages (LLM.Agent.Session_Id (Agent_Session));
      Assert
        (Messages.Length = 4,
         "Stopped turn should persist the prompt, tool batch, and both"
         & " results but no steering turn");
      Assert
        (Messages.Element (0).Role = LLM.Types.User
         and then Messages.Element (1).Role = LLM.Types.Assistant,
         "Stopped history should start with the prompt and tool batch");
      Assert
        (Messages.Element (2).Role = LLM.Types.Tool_Result
         and then Messages.Element (3).Role = LLM.Types.Tool_Result,
         "Stopped history should retain both tool results");
      Assert
        (To_String (Messages.Element (2).Content.Element (0).Result_Id)
         = "call_1"
         and then
           To_String (Messages.Element (3).Content.Element (0).Result_Id)
           = "call_2",
         "Stopped history should retain tool results in call order");
      Assert
        (Ada.Strings.Fixed.Index
           (Read_File
              (LLM.Session_Store.Session_File_Path
                 (LLM.Agent.Session_Id (Agent_Session))),
            "STEER-STOPPED")
         = 0,
         "Rejected steering text must not appear in the session log");
      Assert
        (Ada.Strings.Fixed.Index
           (Read_File
              (LLM.Session_Store.Session_File_Path
                 (LLM.Agent.Session_Id (Agent_Session))),
            "steer-stop")
         = 0,
         "Rejected steering request id must not appear in the session log");

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Steering_Rejected_When_Stopped_While_Queued;

   procedure Test_Abort_During_Shell_With_Timeout (T : in out Test) is
      pragma Unreferenced (T);

      Home : constant String   := "/tmp/coyote_llm_agent_test_timeout_abort";
      Port           : constant Positive := 18_790;
      Agent_Session  : LLM.Agent.Session;
      Messages       : LLM.Types.Message_Vectors.Vector;
      Server_Stopped : Boolean           := False;
      Home_Was_Set   : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home       : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key        : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url        : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      protected State is
         procedure Note_End (Was_Aborted : Boolean);
         procedure Note_Error;
         function Saw_Aborted_End return Boolean;
         function Had_Error return Boolean;
      private
         Aborted_End : Boolean := False;
         Task_Error  : Boolean := False;
      end State;

      protected body State is
         procedure Note_End (Was_Aborted : Boolean) is
         begin
            Aborted_End := Was_Aborted;
         end Note_End;

         procedure Note_Error is
         begin
            Task_Error := True;
         end Note_Error;

         function Saw_Aborted_End return Boolean is
         begin
            return Aborted_End;
         end Saw_Aborted_End;

         function Had_Error return Boolean is
         begin
            return Task_Error;
         end Had_Error;
      end State;

      procedure On_Event (E : LLM.Events.Agent_Event'Class) is
      begin
         if E in LLM.Events.Agent_End_Event then
            State.Note_End (LLM.Events.Agent_End_Event (E).Was_Aborted);
         end if;
      end On_Event;

      --  SSE payload for a single shell tool call that sleeps 100 s
      --  with a 60 s timeout.  Without the abort fix, the Timer task
      --  would wait the full 60 s before killing the child; with it the
      --  abort flag should win the select-or-delay race immediately.
      Timeout_Tool_SSE : constant String :=
        Tool_Call_SSE_Payload
          ((1 =>
              Tool_Call_Def
                (Tool_Call_Id   => "call_timeout",
                 Tool_Name      => "shell",
                 Arguments_Json =>
                   "{""command"":""sleep 100"",""timeout"":60}")),
           Prompt_Tokens     => 14,
           Completion_Tokens => 7);

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         Res.Status := 200;
         Add_SSE_Header (Res);
         Append (Res.Body_Data, Timeout_Tool_SSE);
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => False);

      Srv.Bind (Port);

      declare
         task Runner;

         task body Runner is
         begin
            LLM.Agent.Run_Prompt
              (S        => Agent_Session,
               Prompt   => "Run a command with a timeout",
               On_Event => On_Event'Access);
         exception
            when others =>
               State.Note_Error;
         end Runner;
      begin
         --  Let the shell tool start executing (the child process
         --  starts sleep 100).
         delay 0.20;
         LLM.Agent.Request_Abort (Agent_Session);

         --  The abort must terminate quickly: the child should be
         --  killed via the Timer task's select-or-delay, not by the
         --  60 s timeout.  200 * 0.05 = 10 s maximum wait.
         for I in 1 .. 200 loop
            exit when Runner'Terminated;
            delay 0.05;
         end loop;

         Assert
           (Runner'Terminated,
            "Aborted timeout tool call must terminate within 10 s");
      end;

      Srv.Stop;
      Server_Stopped := True;

      Assert (not State.Had_Error, "Run_Prompt task should not raise");
      Assert
        (State.Saw_Aborted_End,
         "Agent_End_Event should report Was_Aborted=True");

      Messages :=
        LLM.Session_Store.Load_Messages (LLM.Agent.Session_Id (Agent_Session));

      --  Aborted turn should persist: user, assistant tool call,
      --  and tool result with the abort marker.
      Assert
        (Messages.Length = 3,
         "Aborted timeout turn should persist user, assistant,"
         & " and tool result");
      Assert
        (Messages.Element (1).Role = LLM.Types.Assistant,
         "Second message should be the assistant tool-call");
      Assert
        (Messages.Element (1).Content.Length = 1,
         "Assistant tool-call batch should contain 1 tool-call block");
      Assert
        (Messages.Element (2).Role = LLM.Types.Tool_Result,
         "Third message should be the tool result");

      --  The tool result should show it was aborted (not timed out).
      Assert
        (Messages.Element (2).Content.Length = 1,
         "Tool result should have one content block");
      Assert
        (Ada.Strings.Unbounded.Length
           (Messages.Element (2).Content.Element (0).Result_Text)
         > 0,
         "Tool result should have non-empty text");
      Assert
        (Ada.Strings.Fixed.Index
           (Ada.Strings.Unbounded.To_String
              (Messages.Element (2).Content.Element (0).Result_Text),
            "aborted")
         > 0,
         "Tool result text should contain ""aborted""");

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Abort_During_Shell_With_Timeout;

   procedure Test_Session_File_Written_Only_After_Turn_End (T : in out Test) is
      pragma Unreferenced (T);

      Home           : constant String   := "/tmp/coyote_llm_agent_test_6";
      Port           : constant Positive := 18_788;
      Agent_Session  : LLM.Agent.Session;
      Mid_Messages   : LLM.Types.Message_Vectors.Vector;
      End_Messages   : LLM.Types.Message_Vectors.Vector;
      Server_Stopped : Boolean           := False;
      Home_Was_Set   : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home       : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key        : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url        : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      protected State is
         procedure Note_Tool_End;
         procedure Note_Error;
         function Saw_Tool_End return Boolean;
         function Had_Error return Boolean;
      private
         Tool_Ended : Boolean := False;
         Task_Error : Boolean := False;
      end State;

      protected body State is
         procedure Note_Tool_End is
         begin
            Tool_Ended := True;
         end Note_Tool_End;

         procedure Note_Error is
         begin
            Task_Error := True;
         end Note_Error;

         function Saw_Tool_End return Boolean is
         begin
            return Tool_Ended;
         end Saw_Tool_End;

         function Had_Error return Boolean is
         begin
            return Task_Error;
         end Had_Error;
      end State;

      procedure On_Event (E : LLM.Events.Agent_Event'Class) is
      begin
         if E in LLM.Events.Tool_Execution_End_Event then
            State.Note_Tool_End;
         end if;
      end On_Event;

      Request_Count : aliased Natural := 0;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         use GNATCOLL.JSON;
         Parsed   : constant Read_Result := Read (To_String (Req.Body_Data));
         Req_Body : constant JSON_Value  := Parsed.Value;
         All_Msgs : constant JSON_Array  := Legacy_Message_Array (Req_Body);

         function Is_System (M : JSON_Value) return Boolean is
         begin
            return String'(M.Get ("role").Get) = "system";
         end Is_System;

         Msgs : JSON_Array;
      begin
         for I in 1 .. Length (All_Msgs) loop
            if not Is_System (Get (All_Msgs, I)) then
               Append (Msgs, Get (All_Msgs, I));
            end if;
         end loop;

         Request_Count := Request_Count + 1;
         Res.Status    := 200;
         Add_SSE_Header (Res);

         if Request_Count = 1 then
            Assert
              (Ada.Strings.Fixed.Index
                 (String'(Get (Msgs, 1).Get ("content").Get),
                  "Use delayed tool")
               = 1,
               "Delayed-tool req 1: wrong prompt");
            Assert
              (GNATCOLL.JSON.Length (Req_Body.Get ("tools").Get) > 0,
               "Delayed-tool req 1: tools should be present");
            declare
               Args : constant JSON_Value := Create_Object;
            begin
               Args.Set_Field ("command", "printf slow-ok");

               declare
                  Tool_SSE : constant String :=
                    Tool_Call_SSE_Payload
                      ((1 => Tool_Call_Def ("call_1", "shell", Write (Args))),
                       Prompt_Tokens     => 12,
                       Completion_Tokens => 6);
               begin
                  Append (Res.Body_Data, Tool_SSE);
               end;
            end;
         else
            Assert
              (String'(Get (Msgs, 2).Get ("role").Get) = "assistant",
               "Delayed-tool req 2: second msg should be assistant");
            Assert
              (String'
                 (Get (Get (Msgs, 2).Get ("tool_calls").Get, 1).Get ("id").Get)
               = "call_1",
               "Delayed-tool req 2: wrong tool call id");
            Assert
              (String'(Get (Msgs, 3).Get ("role").Get) = "tool",
               "Delayed-tool req 2: third msg should be tool result");
            Assert
              (Ada.Strings.Fixed.Index
                 (Get (Msgs, 3).Get ("content").Get, "slow-ok")
               > 0,
               "Delayed-tool req 2: slow-ok not in result");
            delay 1.0;
            Append (Res.Body_Data, Text_SSE_Payload ("Done", 20, 4));
         end if;
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => False);

      Srv.Bind (Port);

      declare
         task Runner;

         task body Runner is
         begin
            LLM.Agent.Run_Prompt
              (S        => Agent_Session,
               Prompt   => "Use delayed tool",
               On_Event => On_Event'Access);
         exception
            when others =>
               State.Note_Error;
         end Runner;
      begin
         for I in 1 .. 100 loop
            exit when State.Saw_Tool_End;
            delay 0.05;
         end loop;

         Assert
           (State.Saw_Tool_End,
            "Tool execution should finish before checking mid-turn storage");

         delay 0.20;
         Mid_Messages :=
           LLM.Session_Store.Load_Messages
             (LLM.Agent.Session_Id (Agent_Session));

         Assert
           (Mid_Messages.Length = 3,
            "Session file should contain user, tool call, and tool result"
            & " as soon as the tool batch completes");
         Assert
           (Mid_Messages.Element (0).Role = LLM.Types.User,
            "First mid-turn message should be the user prompt");
         Assert
           (Mid_Messages.Element (1).Role = LLM.Types.Assistant,
            "Second mid-turn message should be the assistant tool-call");
         Assert
           (Mid_Messages.Element (2).Role = LLM.Types.Tool_Result,
            "Third mid-turn message should be the tool result");

         for I in 1 .. 100 loop
            exit when Runner'Terminated;
            delay 0.05;
         end loop;

         Assert
           (Runner'Terminated,
            "Run_Prompt should finish after the delayed final response");
      end;

      Srv.Stop;
      Server_Stopped := True;

      Assert (not State.Had_Error, "Delayed Run_Prompt should not raise");

      End_Messages :=
        LLM.Session_Store.Load_Messages (LLM.Agent.Session_Id (Agent_Session));

      Assert
        (End_Messages.Length = 4,
         "Completed turn should persist user, tool call, tool result, reply");
      Assert
        (End_Messages.Element (1).Role = LLM.Types.Assistant,
         "Second persisted message should be the assistant tool call");
      Assert
        (End_Messages.Element (2).Role = LLM.Types.Tool_Result,
         "Third persisted message should be the tool result");
      Assert
        (Assistant_Text (End_Messages.Element (3)) = "Done",
         "Final assistant reply should persist after the turn ends");

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Session_File_Written_Only_After_Turn_End;

   procedure Test_Session_Resume (T : in out Test) is
      pragma Unreferenced (T);

      Home : constant String   := "/tmp/coyote_llm_agent_test_4";
      First_Port            : constant Positive := 18_784;
      Second_Port           : constant Positive := 18_785;
      First_Session         : LLM.Agent.Session;
      Resume_Session        : LLM.Agent.Session;
      Session_UUID          : Unbounded_String;
      Messages              : LLM.Types.Message_Vectors.Vector;
      First_Server_Stopped  : Boolean           := False;
      Second_Server_Stopped : Boolean           := False;
      Home_Was_Set          : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home              : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set           : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key               : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set           : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url               : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      procedure Ignore_Event (E : LLM.Events.Agent_Event'Class) is
         pragma Unreferenced (E);
      begin
         null;
      end Ignore_Event;

      procedure Handle_First_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         Res.Status := 200;
         Add_SSE_Header (Res);
         Append (Res.Body_Data, Text_SSE_Payload ("Hello", 10, 5));
      end Handle_First_Request;

      Srv_First :
        Test_HTTP_Server.Server (Handle_First_Request'Unrestricted_Access);

      procedure Handle_Second_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         use GNATCOLL.JSON;
         Parsed   : constant Read_Result := Read (To_String (Req.Body_Data));
         Req_Body : constant JSON_Value  := Parsed.Value;
         All_Msgs : constant JSON_Array  := Legacy_Message_Array (Req_Body);

         function Is_System (M : JSON_Value) return Boolean is
         begin
            return String'(M.Get ("role").Get) = "system";
         end Is_System;

         Msgs : JSON_Array;
      begin
         for I in 1 .. Length (All_Msgs) loop
            if not Is_System (Get (All_Msgs, I)) then
               Append (Msgs, Get (All_Msgs, I));
            end if;
         end loop;

         Assert (Length (Msgs) = 3, "Resume req: expected 3 non-sys msgs");
         Assert
           (String'(Get (Msgs, 1).Get ("role").Get) = "user",
            "Resume req: first msg should be user");
         Assert
           (Ada.Strings.Fixed.Index
              (String'(Get (Msgs, 1).Get ("content").Get), "Say hello")
            = 1,
            "Resume req: wrong original user prompt");
         Assert
           (String'(Get (Msgs, 2).Get ("role").Get) = "assistant",
            "Resume req: second msg should be assistant");
         Assert
           (String'(Get (Msgs, 2).Get ("content").Get) = "Hello",
            "Resume req: wrong original assistant response");
         Assert
           (String'(Get (Msgs, 3).Get ("role").Get) = "user",
            "Resume req: third msg should be user");
         Assert
           (Ada.Strings.Fixed.Index
              (String'(Get (Msgs, 3).Get ("content").Get), "Second prompt")
            = 1,
            "Resume req: wrong second user prompt");

         Res.Status := 200;
         Add_SSE_Header (Res);
         Append (Res.Body_Data, Text_SSE_Payload ("Resumed", 9, 3));
      end Handle_Second_Request;

      Srv_Second :
        Test_HTTP_Server.Server (Handle_Second_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (First_Port) & "/api/v1");

      LLM.Agent.Create
        (S          => First_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => True);

      Srv_First.Bind (First_Port);
      LLM.Agent.Run_Prompt
        (S        => First_Session,
         Prompt   => "Say hello",
         On_Event => Ignore_Event'Access);
      Srv_First.Stop;
      First_Server_Stopped := True;

      Session_UUID :=
        To_Unbounded_String (LLM.Agent.Session_Id (First_Session));

      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Second_Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Resume_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => True,
         Session_Id => To_String (Session_UUID));

      Srv_Second.Bind (Second_Port);

      LLM.Agent.Run_Prompt
        (S        => Resume_Session,
         Prompt   => "Second prompt",
         On_Event => Ignore_Event'Access);
      Srv_Second.Stop;
      Second_Server_Stopped := True;

      Messages := LLM.Session_Store.Load_Messages (To_String (Session_UUID));

      Assert
        (Messages.Length = 4, "Resumed session should contain four messages");
      Assert
        (Assistant_Text (Messages.Element (1)) = "Hello",
         "Resumed session should preserve the original assistant reply");
      Assert
        (Assistant_Text (Messages.Element (3)) = "Resumed",
         "Second Run_Prompt should append the resumed reply");

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not First_Server_Stopped then
            begin
               Srv_First.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         if not Second_Server_Stopped then
            begin
               Srv_Second.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Session_Resume;

   procedure Test_OpenRouter_Session_Id_Inherited_By_Subagents
     (T : in out Test)
   is
      pragma Unreferenced (T);

      Home : constant String  := "/tmp/coyote_llm_agent_openrouter_session_id";
      Root_Session  : LLM.Agent.Session;
      Child_Session : LLM.Agent.Session;
      Grandchild    : LLM.Agent.Session;
      Fallback      : LLM.Agent.Session;
      Home_Was_Set  : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home      : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
      Id_Was_Set    : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_SESSION_ID");
      Old_Id        : constant String  :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_SESSION_ID", "");
   begin
      Prepare_Test_Home (Home);
      Write_Settings_File
        (Home             => Home,
         Default_Provider => "openrouter",
         Default_Model    => "test/default-model");
      Write_OpenRouter_Models_File (Home, "settings-key");
      Write_Minimal_OpenRouter_Cache
        (Home => Home, Model_Id => "test/default-model");
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Clear ("COYOTE_OPENROUTER_SESSION_ID");

      LLM.Agent.Create
        (S          => Root_Session,
         Model_Spec => "openrouter/test/default-model",
         No_Tools   => True);

      Assert
        (LLM.Agent.OpenRouter_Session_Id (Root_Session)
         = LLM.Agent.Session_Id (Root_Session),
         "root Broadcast ID should default to its durable session UUID");

      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_SESSION_ID",
         LLM.Agent.OpenRouter_Session_Id (Root_Session));
      LLM.Agent.Create
        (S          => Child_Session,
         Model_Spec => "openrouter/test/default-model",
         No_Tools   => True,
         Subagent   => True);
      Assert
        (LLM.Agent.Session_Id (Child_Session)
         /= LLM.Agent.Session_Id (Root_Session),
         "subagent should have a distinct durable session UUID");
      Assert
        (LLM.Agent.OpenRouter_Session_Id (Child_Session)
         = LLM.Agent.OpenRouter_Session_Id (Root_Session),
         "subagent should inherit the root Broadcast session ID");

      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_SESSION_ID",
         LLM.Agent.OpenRouter_Session_Id (Child_Session));
      LLM.Agent.Create
        (S          => Grandchild,
         Model_Spec => "openrouter/test/default-model",
         No_Tools   => True,
         Subagent   => True);
      Assert
        (LLM.Agent.Session_Id (Grandchild)
         /= LLM.Agent.Session_Id (Child_Session),
         "grandchild should have a distinct durable session UUID");
      Assert
        (LLM.Agent.OpenRouter_Session_Id (Grandchild)
         = LLM.Agent.OpenRouter_Session_Id (Root_Session),
         "grandchild should preserve the root Broadcast session ID");

      Ada.Environment_Variables.Clear ("COYOTE_OPENROUTER_SESSION_ID");
      LLM.Agent.Create
        (S          => Fallback,
         Model_Spec => "openrouter/test/default-model",
         No_Tools   => True,
         Subagent   => True);
      Assert
        (LLM.Agent.OpenRouter_Session_Id (Fallback)
         = LLM.Agent.Session_Id (Fallback),
         "subagent without inherited ID should use its own UUID");

      Restore_Env ("COYOTE_OPENROUTER_SESSION_ID", Id_Was_Set, Old_Id);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         Restore_Env ("COYOTE_OPENROUTER_SESSION_ID", Id_Was_Set, Old_Id);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_OpenRouter_Session_Id_Inherited_By_Subagents;

   procedure Test_Create_Without_Model_Spec_Uses_Settings_Default
     (T : in out Test)
   is
      pragma Unreferenced (T);

      Home             : constant String   := "/tmp/coyote_llm_agent_test_10";
      Port             : constant Positive := 18_794;
      Agent_Session    : LLM.Agent.Session;
      Subagent_Session : LLM.Agent.Session;
      Explicit_Session : LLM.Agent.Session;
      Fallback_Session : LLM.Agent.Session;
      Saw_Model        : Boolean           := False;
      Selected_Prov    : Unbounded_String  := Null_Unbounded_String;
      Selected_Model   : Unbounded_String  := Null_Unbounded_String;
      Server_Stopped   : Boolean           := False;
      Home_Was_Set     : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home         : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set      : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key          : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set      : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url          : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");
      Ovr_Was_Set      : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_SUBAGENT_MODEL");
      Old_Ovr          : constant String :=
        Ada.Environment_Variables.Value ("COYOTE_SUBAGENT_MODEL", "");

      procedure On_Event (E : LLM.Events.Agent_Event'Class) is
      begin
         if E in LLM.Events.Model_Select_Event then
            declare
               Event : constant LLM.Events.Model_Select_Event :=
                 LLM.Events.Model_Select_Event (E);
            begin
               Saw_Model      := True;
               Selected_Prov  := Event.Provider;
               Selected_Model := Event.Model_Id;
            end;
         end if;
      end On_Event;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         Res.Status := 200;
         Add_SSE_Header (Res);
         Append (Res.Body_Data, Text_SSE_Payload ("default reply", 8, 3));
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_Settings_File
        (Home              => Home,
         Default_Provider  => "openrouter",
         Default_Model     => "test/default-model",
         Subagent_Provider => "openrouter",
         Subagent_Model    => "test/subagent-model");
      Write_OpenRouter_Models_File (Home, "settings-key");
      Write_Minimal_OpenRouter_Cache
        (Home => Home, Model_Id => "test/default-model");

      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Clear ("OPENROUTER_API_KEY");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");
      Ada.Environment_Variables.Clear ("COYOTE_SUBAGENT_MODEL");

      LLM.Agent.Create
        (S => Agent_Session, Model_Spec => "", No_Tools => True);

      Assert
        (LLM.Agent.Current_Model_Spec (Agent_Session)
         = "openrouter/test/default-model",
         "Create should use the settings.json default model");

      LLM.Agent.Create
        (S          => Subagent_Session,
         Model_Spec => "",
         No_Tools   => True,
         Subagent   => True);
      Assert
        (LLM.Agent.Current_Model_Spec (Subagent_Session)
         = "openrouter/test/subagent-model",
         "Subagent should use the dedicated settings default model");

      LLM.Agent.Create
        (S          => Explicit_Session,
         Model_Spec => "openrouter/test/default-model",
         No_Tools   => True,
         Subagent   => True);
      Assert
        (LLM.Agent.Current_Model_Spec (Explicit_Session)
         = "openrouter/test/default-model",
         "Explicit model should override the subagent default");

      Write_Settings_File
        (Home             => Home,
         Default_Provider => "openrouter",
         Default_Model    => "test/default-model");
      LLM.Agent.Create
        (S          => Fallback_Session,
         Model_Spec => "",
         No_Tools   => True,
         Subagent   => True);
      Assert
        (LLM.Agent.Current_Model_Spec (Fallback_Session)
         = "openrouter/test/default-model",
         "Incomplete subagent preference should fall back to ordinary default");

      Srv.Bind (Port);

      LLM.Agent.Run_Prompt
        (S        => Agent_Session,
         Prompt   => "Use the default model",
         On_Event => On_Event'Access);

      Srv.Stop;
      Server_Stopped := True;

      Assert (Saw_Model, "Model_Select_Event should be emitted");
      Assert
        (To_String (Selected_Prov) = "openrouter",
         "Default provider should resolve to openrouter");
      Assert
        (To_String (Selected_Model) = "test/default-model",
         "Default model id should come from settings.json");

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Restore_Env ("COYOTE_SUBAGENT_MODEL", Ovr_Was_Set, Old_Ovr);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Restore_Env ("COYOTE_SUBAGENT_MODEL", Ovr_Was_Set, Old_Ovr);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Create_Without_Model_Spec_Uses_Settings_Default;

   --  Effective model precedence for subagents when the GUI's ephemeral
   --  COYOTE_SUBAGENT_MODEL override is set: an explicit model still
   --  wins, the override outranks the persistent subagent default, an
   --  empty override value falls back to the persistent default, and
   --  non-subagent sessions ignore the variable entirely.
   procedure Test_Subagent_Model_Env_Override (T : in out Test) is
      pragma Unreferenced (T);

      Home         : constant String  := "/tmp/coyote_llm_agent_test_10c";
      Sub_Session  : LLM.Agent.Session;
      Sub_Clear    : LLM.Agent.Session;
      Sub_Explicit : LLM.Agent.Session;
      Ord_Session  : LLM.Agent.Session;
      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
      Ovr_Was_Set  : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_SUBAGENT_MODEL");
      Old_Ovr      : constant String  :=
        Ada.Environment_Variables.Value ("COYOTE_SUBAGENT_MODEL", "");
   begin
      Prepare_Test_Home (Home);
      Write_Settings_File
        (Home              => Home,
         Default_Provider  => "openrouter",
         Default_Model     => "test/default-model",
         Subagent_Provider => "openrouter",
         Subagent_Model    => "test/subagent-model");
      Write_OpenRouter_Models_File (Home, "settings-key");
      Write_Minimal_OpenRouter_Cache
        (Home => Home, Model_Id => "test/default-model");

      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set
        ("COYOTE_SUBAGENT_MODEL", "openrouter/test/ephemeral-model");

      --  Override outranks the persistent subagent default.
      LLM.Agent.Create
        (S          => Sub_Session,
         Model_Spec => "",
         No_Tools   => True,
         Subagent   => True);
      Assert
        (LLM.Agent.Current_Model_Spec (Sub_Session)
         = "openrouter/test/ephemeral-model",
         "ephemeral override should outrank the persistent subagent default");
      Assert
        (LLM.Agent.Effective_Subagent_Model = "openrouter/test/ephemeral-model",
         "status readout resolves the same ephemeral override as launch");

      --  An explicit model still outranks the override.
      LLM.Agent.Create
        (S          => Sub_Explicit,
         Model_Spec => "openrouter/test/default-model",
         No_Tools   => True,
         Subagent   => True);
      Assert
        (LLM.Agent.Current_Model_Spec (Sub_Explicit)
         = "openrouter/test/default-model",
         "explicit model should outrank the ephemeral override");

      --  An empty override value means no override.
      Ada.Environment_Variables.Set ("COYOTE_SUBAGENT_MODEL", "");
      LLM.Agent.Create
        (S => Sub_Clear, Model_Spec => "", No_Tools => True, Subagent => True);
      Assert
        (LLM.Agent.Current_Model_Spec (Sub_Clear)
         = "openrouter/test/subagent-model",
         "empty override should fall back to the persistent default");
      Assert
        (LLM.Agent.Effective_Subagent_Model = "openrouter/test/subagent-model",
         "clearing the override exposes the saved default to the status bar");
      Write_Settings_File
        (Home             => Home,
         Default_Provider => "openrouter",
         Default_Model    => "test/default-model");
      Assert
        (LLM.Agent.Effective_Subagent_Model = "openrouter/test/default-model",
         "without a dedicated default, the status bar uses the primary one");

      --  Ordinary (non-subagent) sessions ignore the override.
      Ada.Environment_Variables.Set
        ("COYOTE_SUBAGENT_MODEL", "openrouter/test/ephemeral-model");
      LLM.Agent.Create (S => Ord_Session, Model_Spec => "", No_Tools => True);
      Assert
        (LLM.Agent.Current_Model_Spec (Ord_Session)
         = "openrouter/test/default-model",
         "ordinary sessions should ignore the ephemeral override");

      Restore_Env ("COYOTE_SUBAGENT_MODEL", Ovr_Was_Set, Old_Ovr);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         Restore_Env ("COYOTE_SUBAGENT_MODEL", Ovr_Was_Set, Old_Ovr);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Subagent_Model_Env_Override;

   procedure Test_Memory_Enabled_By_Env_Var (T : in out Test) is
      pragma Unreferenced (T);

      Home          : constant String  := "/tmp/coyote_llm_agent_test_10b";
      Agent_Session : LLM.Agent.Session;
      Home_Was_Set  : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home      : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
      Mem_Was_Set   : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_ENABLE_MEMORY");
      Old_Mem       : constant String  :=
        Ada.Environment_Variables.Value ("COYOTE_ENABLE_MEMORY", "");
   begin
      Prepare_Test_Home (Home);
      Write_Settings_File
        (Home             => Home,
         Default_Provider => "openrouter",
         Default_Model    => "test/default-model");
      Write_OpenRouter_Models_File (Home, "settings-key");
      Write_Minimal_OpenRouter_Cache
        (Home => Home, Model_Id => "test/default-model");

      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("COYOTE_ENABLE_MEMORY", "1");

      LLM.Agent.Create
        (S => Agent_Session, Model_Spec => "", No_Tools => True);

      Assert
        (Ada.Strings.Fixed.Index
           (LLM.Agent.Testing.System_Prompt (Agent_Session), "# Memory System")
         > 0,
         "COYOTE_ENABLE_MEMORY=1 should inject memory taxonomy");

      Restore_Env ("COYOTE_ENABLE_MEMORY", Mem_Was_Set, Old_Mem);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         Restore_Env ("COYOTE_ENABLE_MEMORY", Mem_Was_Set, Old_Mem);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Memory_Enabled_By_Env_Var;

   procedure Test_Memory_Disabled_By_Default (T : in out Test) is
      pragma Unreferenced (T);

      Home          : constant String  := "/tmp/coyote_llm_agent_test_10c";
      Agent_Session : LLM.Agent.Session;
      Home_Was_Set  : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home      : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
      Mem_Was_Set   : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_ENABLE_MEMORY");
      Old_Mem       : constant String  :=
        Ada.Environment_Variables.Value ("COYOTE_ENABLE_MEMORY", "");
   begin
      Prepare_Test_Home (Home);
      Write_Settings_File
        (Home             => Home,
         Default_Provider => "openrouter",
         Default_Model    => "test/default-model");
      Write_OpenRouter_Models_File (Home, "settings-key");
      Write_Minimal_OpenRouter_Cache
        (Home => Home, Model_Id => "test/default-model");

      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Clear ("COYOTE_ENABLE_MEMORY");

      LLM.Agent.Create
        (S => Agent_Session, Model_Spec => "", No_Tools => True);

      Assert
        (Ada.Strings.Fixed.Index
           (LLM.Agent.Testing.System_Prompt (Agent_Session), "# Memory System")
         = 0,
         "memory taxonomy should be absent when COYOTE_ENABLE_MEMORY is unset");

      Restore_Env ("COYOTE_ENABLE_MEMORY", Mem_Was_Set, Old_Mem);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         Restore_Env ("COYOTE_ENABLE_MEMORY", Mem_Was_Set, Old_Mem);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Memory_Disabled_By_Default;

   --  Coordinator guidance is gated on No_Tools and on the process
   --  COYOTE_RECURSION_DEPTH staying strictly below the settings
   --  maxRecursionDepth limit. An absent depth counts as 0; malformed
   --  values, including an empty value, fail closed. Limit is ignored
   --  when Limit_Set is False and the settings default applies. The
   --  fixture uses the cached model catalogue without network access.
   procedure Run_Coordinator_Gate_Case
     (Case_Name      : String;
      Depth_Set      : Boolean;
      Depth_Value    : String;
      Limit_Set      : Boolean;
      Limit          : Natural;
      No_Tools       : Boolean;
      Expect_Present : Boolean)
   is
      Home        : constant String :=
        "/tmp/coyote_llm_agent_coord_" & Case_Name;
      Limit_Field : constant String  :=
        (if Limit_Set then
           ",""maxRecursionDepth"":" & Natural_Image (Limit)
         else "");

      Agent_Session : LLM.Agent.Session;

      Home_Was_Set    : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home        : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Depth_Was_Set   : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_RECURSION_DEPTH");
      Old_Depth       : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_RECURSION_DEPTH", "");
      Refresh_Was_Set : constant Boolean  :=
        Ada.Environment_Variables.Exists
          ("COYOTE_TEST_NO_CATALOGUE_REFRESH");
      Old_Refresh     : constant String   :=
        Ada.Environment_Variables.Value
          ("COYOTE_TEST_NO_CATALOGUE_REFRESH", "");

      procedure Restore_Fixture is
      begin
         Restore_Env
           ("COYOTE_TEST_NO_CATALOGUE_REFRESH", Refresh_Was_Set, Old_Refresh);
         Restore_Env ("COYOTE_RECURSION_DEPTH", Depth_Was_Set, Old_Depth);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
      end Restore_Fixture;
   begin
      Prepare_Test_Home (Home);
      Write_File
        (Home & "/.coyote/settings.json",
         "{""defaultProvider"":""openrouter"","
         & """defaultModel"":""test/default-model"""
         & Limit_Field & "}");
      Write_OpenRouter_Models_File (Home, "settings-key");
      Write_Minimal_OpenRouter_Cache
        (Home => Home, Model_Id => "test/default-model");

      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("COYOTE_TEST_NO_CATALOGUE_REFRESH", "1");
      if Depth_Set then
         Ada.Environment_Variables.Set ("COYOTE_RECURSION_DEPTH", Depth_Value);
      else
         Ada.Environment_Variables.Clear ("COYOTE_RECURSION_DEPTH");
      end if;

      LLM.Agent.Create
        (S => Agent_Session, Model_Spec => "", No_Tools => No_Tools);

      declare
         Prompt : constant String :=
           LLM.Agent.Testing.System_Prompt (Agent_Session);
      begin
         if Expect_Present then
            Assert
              (Ada.Strings.Fixed.Index
                 (Prompt, "# Coordinator Subagent Orchestration")
               > 0,
               Case_Name & ": coordinator guidance should be rendered");
         else
            Assert
              (Ada.Strings.Fixed.Index
                 (Prompt, "# Coordinator Subagent Orchestration")
               = 0,
               Case_Name & ": coordinator guidance should be absent");
            Assert
              (Ada.Strings.Fixed.Index (Prompt, "--subagent") = 0,
               Case_Name & ": rendered subagent command should be absent");
         end if;
      end;

      Restore_Fixture;
   exception
      when others =>
         Restore_Fixture;
         raise;
   end Run_Coordinator_Gate_Case;

   procedure Test_Coordinator_Guidance_Top_Level_Default (T : in out Test) is
      pragma Unreferenced (T);
   begin
      Run_Coordinator_Gate_Case
        (Case_Name      => "top_level_default",
         Depth_Set      => False,
         Depth_Value    => "",
         Limit_Set      => False,
         Limit          => 0,
         No_Tools       => False,
         Expect_Present => True);
   end Test_Coordinator_Guidance_Top_Level_Default;

   procedure Test_Coordinator_Guidance_Limit_Zero (T : in out Test) is
      pragma Unreferenced (T);
   begin
      Run_Coordinator_Gate_Case
        (Case_Name      => "limit_zero",
         Depth_Set      => False,
         Depth_Value    => "",
         Limit_Set      => True,
         Limit          => 0,
         No_Tools       => False,
         Expect_Present => False);
   end Test_Coordinator_Guidance_Limit_Zero;

   procedure Test_Coordinator_Guidance_Worker_At_Cap (T : in out Test) is
      pragma Unreferenced (T);
   begin
      Run_Coordinator_Gate_Case
        (Case_Name      => "worker_at_cap",
         Depth_Set      => True,
         Depth_Value    => "1",
         Limit_Set      => False,
         Limit          => 0,
         No_Tools       => False,
         Expect_Present => False);
   end Test_Coordinator_Guidance_Worker_At_Cap;

   procedure Test_Coordinator_Guidance_Nested_Allowed (T : in out Test) is
      pragma Unreferenced (T);
   begin
      Run_Coordinator_Gate_Case
        (Case_Name      => "nested_allowed",
         Depth_Set      => True,
         Depth_Value    => "1",
         Limit_Set      => True,
         Limit          => 2,
         No_Tools       => False,
         Expect_Present => True);
   end Test_Coordinator_Guidance_Nested_Allowed;

   procedure Test_Coordinator_Guidance_No_Tools (T : in out Test) is
      pragma Unreferenced (T);
   begin
      Run_Coordinator_Gate_Case
        (Case_Name      => "no_tools",
         Depth_Set      => True,
         Depth_Value    => "1",
         Limit_Set      => True,
         Limit          => 2,
         No_Tools       => True,
         Expect_Present => False);
   end Test_Coordinator_Guidance_No_Tools;

   procedure Test_Coordinator_Guidance_Malformed_Depth (T : in out Test) is
      pragma Unreferenced (T);
   begin
      Run_Coordinator_Gate_Case
        (Case_Name      => "malformed_text",
         Depth_Set      => True,
         Depth_Value    => "bad",
         Limit_Set      => True,
         Limit          => 2,
         No_Tools       => False,
         Expect_Present => False);
      Run_Coordinator_Gate_Case
        (Case_Name      => "malformed_empty",
         Depth_Set      => True,
         Depth_Value    => "",
         Limit_Set      => True,
         Limit          => 2,
         No_Tools       => False,
         Expect_Present => False);
   end Test_Coordinator_Guidance_Malformed_Depth;

   procedure Test_Multi_Turn_Same_Session_Carries_History (T : in out Test) is
      pragma Unreferenced (T);

      Home           : constant String   := "/tmp/coyote_llm_agent_test_11";
      Port           : constant Positive := 18_795;
      Agent_Session  : LLM.Agent.Session;
      Server_Stopped : Boolean           := False;
      Request_Count  : Natural           := 0;
      Home_Was_Set   : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home       : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key        : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url        : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      procedure Ignore_Event (E : LLM.Events.Agent_Event'Class) is
         pragma Unreferenced (E);
      begin
         null;
      end Ignore_Event;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         Request_Count := Request_Count + 1;
         Res.Status    := 200;
         Add_SSE_Header (Res);
         if Request_Count = 1 then
            Append (Res.Body_Data, Text_SSE_Payload ("turn one reply", 8, 3));
         else
            Append (Res.Body_Data, Text_SSE_Payload ("turn two reply", 8, 3));
         end if;
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => True);

      Srv.Bind (Port);

      LLM.Agent.Run_Prompt
        (S        => Agent_Session,
         Prompt   => "first question",
         On_Event => Ignore_Event'Access);

      LLM.Agent.Run_Prompt
        (S        => Agent_Session,
         Prompt   => "second question",
         On_Event => Ignore_Event'Access);

      Srv.Stop;
      Server_Stopped := True;

      Assert
        (LLM.Agent.Testing.History_Length (Agent_Session) >= 4,
         "Same session should retain both user and assistant turns");
      Assert
        (Assistant_Text (LLM.Agent.Testing.History_Element (Agent_Session, 1))
         = "turn one reply",
         "First assistant reply should remain in the in-memory history");
      Assert
        (Assistant_Text (LLM.Agent.Testing.History_Element (Agent_Session, 3))
         = "turn two reply",
         "Second assistant reply should be appended to the same session");

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Multi_Turn_Same_Session_Carries_History;

   procedure Test_Event_Sequence_Agent_Start_Through_Session_Stats
     (T : in out Test)
   is
      pragma Unreferenced (T);

      Home               : constant String := "/tmp/coyote_llm_agent_test_13";
      Port               : constant Positive := 18_798;
      Agent_Session      : LLM.Agent.Session;
      Events             : Recorded_Event_Vectors.Vector;
      Model_Select_Pos   : Natural;
      Agent_Start_Pos    : Natural;
      Message_Update_Pos : Natural;
      Message_End_Pos    : Natural;
      Context_Update_Pos : Natural;
      Agent_End_Pos      : Natural;
      Session_Stats_Pos  : Natural;
      Server_Stopped     : Boolean           := False;
      Home_Was_Set       : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home           : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set        : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key            : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set        : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url            : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      procedure On_Event (E : LLM.Events.Agent_Event'Class) is
      begin
         Events.Append (To_Recorded_Event_Kind (E));
      end On_Event;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         Res.Status := 200;
         Add_SSE_Header (Res);
         Append (Res.Body_Data, Text_SSE_Payload ("event reply", 8, 3));
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => True);

      Srv.Bind (Port);

      LLM.Agent.Run_Prompt
        (S        => Agent_Session,
         Prompt   => "Show the event sequence",
         On_Event => On_Event'Access);

      Srv.Stop;
      Server_Stopped := True;

      Model_Select_Pos := First_Event_Index (Events, Model_Select_Kind);
      Assert
        (Model_Select_Pos /= No_Event_Index,
         "Model_Select_Event should be present");

      Agent_Start_Pos :=
        First_Event_Index (Events, Agent_Start_Kind, Model_Select_Pos + 1);
      Assert
        (Agent_Start_Pos /= No_Event_Index,
         "Agent_Start_Event should occur after model selection");

      Message_Update_Pos :=
        First_Event_Index (Events, Message_Update_Kind, Agent_Start_Pos + 1);
      Assert
        (Message_Update_Pos /= No_Event_Index,
         "At least one Message_Update_Event should be emitted");

      Message_End_Pos :=
        First_Event_Index (Events, Message_End_Kind, Message_Update_Pos + 1);
      Assert
        (Message_End_Pos /= No_Event_Index,
         "Message_End_Event should follow the message updates");

      Context_Update_Pos :=
        First_Event_Index (Events, Context_Update_Kind, Message_End_Pos + 1);
      Assert
        (Context_Update_Pos /= No_Event_Index,
         "Context_Update_Event should follow Message_End_Event");

      Agent_End_Pos :=
        First_Event_Index (Events, Agent_End_Kind, Context_Update_Pos + 1);
      Assert
        (Agent_End_Pos /= No_Event_Index,
         "Agent_End_Event should be emitted after Message_End_Event");

      Session_Stats_Pos :=
        First_Event_Index (Events, Session_Stats_Kind, Agent_End_Pos + 1);
      Assert
        (Session_Stats_Pos /= No_Event_Index,
         "Session_Stats_Event should follow Agent_End_Event");

      Assert
        (Agent_Start_Pos < Agent_End_Pos,
         "Agent_Start_Event should precede Agent_End_Event");
      Assert
        (Message_End_Pos < Context_Update_Pos,
         "Message_End_Event should precede Context_Update_Event");
      Assert
        (Context_Update_Pos < Agent_End_Pos,
         "Context_Update_Event should precede Agent_End_Event");
      Assert
        (Agent_End_Pos < Session_Stats_Pos,
         "Session_Stats_Event should follow Agent_End_Event");

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Event_Sequence_Agent_Start_Through_Session_Stats;

   --  Anthropic reports Input excluding cache traffic while Context_Tokens
   --  includes it.  A cache-heavy turn must therefore bill the normalized
   --  uncached remainder without a negative intermediate cost.
   procedure Test_Anthropic_Cache_Heavy_Usage_Billing
     (T : in out Test)
   is
      pragma Unreferenced (T);

      Home                  : constant String   :=
        "/tmp/coyote_llm_agent_cache_billing";
      Port                  : constant Positive := 19_140;
      Agent_Session         : LLM.Agent.Session;
      End_Usage             : LLM.Types.Usage   := (others => <>);
      End_Cost_Dmil         : Natural           := 0;
      Saw_Message_End       : Boolean           := False;
      Saw_Anthropic_Request : Boolean           := False;
      Request_Count         : Natural           := 0;
      Server_Stopped        : Boolean           := False;
      Home_Was_Set          : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home              : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set           : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENCODE_API_KEY");
      Old_Key               : constant String   :=
        Ada.Environment_Variables.Value ("OPENCODE_API_KEY", "");
      Url_Was_Set           : constant Boolean  :=
        Ada.Environment_Variables.Exists
          ("COYOTE_OPENCODE_GO_BASE_URL");
      Old_Url               : constant String   :=
        Ada.Environment_Variables.Value
          ("COYOTE_OPENCODE_GO_BASE_URL", "");

      procedure On_Event (E : LLM.Events.Agent_Event'Class) is
      begin
         if E in LLM.Events.Message_End_Event then
            declare
               Msg : constant LLM.Events.Message_End_Event :=
                 LLM.Events.Message_End_Event (E);
            begin
               End_Usage       := Msg.Tok_Usage;
               End_Cost_Dmil   := Msg.Cost_Dmil;
               Saw_Message_End := True;
            end;
         end if;
      end On_Event;

      function Cache_Heavy_SSE return String is
         Lf : constant Character := ASCII.LF;
      begin
         return
           "event: message_start" & Lf
           & "data: {""type"":""message_start"",""message"":{"
           & """id"":""msg_cache_billing"",""type"":""message"","
           & """role"":""assistant"",""content"":[ ],"
           & """usage"":{""input_tokens"":100,""output_tokens"":0,"
           & """cache_read_input_tokens"":900,"
           & """cache_creation_input_tokens"":100}}}"
           & Lf & Lf
           & "event: content_block_start" & Lf
           & "data: {""type"":""content_block_start"",""index"":0,"
           & """content_block"":{""type"":""text"",""text"":""""}}"
           & Lf & Lf
           & "event: content_block_delta" & Lf
           & "data: {""type"":""content_block_delta"",""index"":0,"
           & """delta"":{""type"":""text_delta"","
           & """text"":""cached reply""}}"
           & Lf & Lf
           & "event: content_block_stop" & Lf
           & "data: {""type"":""content_block_stop"",""index"":0}"
           & Lf & Lf
           & "event: message_delta" & Lf
           & "data: {""type"":""message_delta"","
           & """delta"":{""stop_reason"":""end_turn""},"
           & """usage"":{""output_tokens"":50}}"
           & Lf & Lf
           & "event: message_stop" & Lf
           & "data: {""type"":""message_stop""}"
           & Lf & Lf;
      end Cache_Heavy_SSE;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
      begin
         Request_Count := Request_Count + 1;
         if To_String (Req.Path) = "/v1/messages" then
            Saw_Anthropic_Request := True;
         end if;
         Res.Status := 200;
         Add_SSE_Header (Res);
         Append (Res.Body_Data, Cache_Heavy_SSE);
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_Cache_Heavy_OpenCode_Go_Caches (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENCODE_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENCODE_GO_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port));
      --  The suite disables automatic refresh during Agent.Create.
      LLM.Model_Registry.Refresh_OpenCode_Go;

      LLM.Agent.Create        (S          => Agent_Session,
         Model_Spec => "opencode-go/minimax-m2.7",
         No_Tools   => True);

      Srv.Bind (Port);

      LLM.Agent.Run_Prompt
        (S        => Agent_Session,
         Prompt   => "Bill a cache-heavy turn",
         On_Event => On_Event'Access);

      Srv.Stop;
      Server_Stopped := True;

      Assert
        (Request_Count = 1,
         "Cache-heavy turn should make exactly one provider request");
      Assert
        (Saw_Anthropic_Request,
         "OpenCode Go should dispatch minimax-m2.7 through /v1/messages");
      Assert
        (Saw_Message_End,
         "Message_End_Event should be emitted for the cache-heavy turn");
      Assert
        (End_Usage.Input = 100,
         "Anthropic input_tokens should remain the uncached count");
      Assert
        (End_Usage.Cache_Read = 900,
         "Anthropic cache-read tokens should be preserved");
      Assert
        (End_Usage.Cache_Write = 100,
         "Anthropic cache-creation tokens should be preserved");
      Assert
        (End_Usage.Context_Tokens = 1_100,
         "Anthropic Context_Tokens should include cache traffic");
      Assert
        (End_Usage.Output = 50,
         "Anthropic output tokens should be preserved");
      Assert
        (End_Cost_Dmil = 17,
         "Normalized uncached billing should cost 17 dmil, got "
         & Natural_Image (End_Cost_Dmil));

      Restore_Env
        ("COYOTE_OPENCODE_GO_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENCODE_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env
           ("COYOTE_OPENCODE_GO_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENCODE_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Anthropic_Cache_Heavy_Usage_Billing;

   procedure Test_Unknown_Tool_Becomes_Error_And_Agent_Continues
     (T : in out Test)
   is
      pragma Unreferenced (T);

      Home            : constant String   := "/tmp/coyote_llm_agent_test_14";
      Port            : constant Positive := 18_799;
      Agent_Session   : LLM.Agent.Session;
      Saw_Tool_Start  : Boolean           := False;
      Saw_Tool_End    : Boolean           := False;
      Saw_Agent_End   : Boolean           := False;
      Tool_End_Error  : Boolean           := False;
      End_Was_Aborted : Boolean           := True;
      Tool_Name       : Unbounded_String  := Null_Unbounded_String;
      Session_Text    : Unbounded_String  := Null_Unbounded_String;
      Server_Stopped  : Boolean           := False;
      Request_Count   : Natural           := 0;
      Home_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home        : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set     : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key         : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set     : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url         : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      procedure On_Event (E : LLM.Events.Agent_Event'Class) is
      begin
         if E in LLM.Events.Tool_Execution_Start_Event then
            declare
               Event : constant LLM.Events.Tool_Execution_Start_Event :=
                 LLM.Events.Tool_Execution_Start_Event (E);
            begin
               Saw_Tool_Start := True;
               Tool_Name      := Event.Tool_Name;
            end;
         elsif E in LLM.Events.Tool_Execution_End_Event then
            declare
               Event : constant LLM.Events.Tool_Execution_End_Event :=
                 LLM.Events.Tool_Execution_End_Event (E);
            begin
               Saw_Tool_End   := True;
               Tool_End_Error := Event.Is_Error;
            end;
         elsif E in LLM.Events.Agent_End_Event then
            Saw_Agent_End   := True;
            End_Was_Aborted := LLM.Events.Agent_End_Event (E).Was_Aborted;
         end if;
      end On_Event;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
         Tool_SSE : constant String :=
           Tool_Call_SSE_Payload
             ((1 =>
                 Tool_Call_Def
                   (Tool_Call_Id   => "call_1",
                    Tool_Name      => "nonexistent_tool_xyz",
                    Arguments_Json => "{}")),
              Prompt_Tokens     => 11,
              Completion_Tokens => 5);
      begin
         Request_Count := Request_Count + 1;
         Res.Status    := 200;
         Add_SSE_Header (Res);
         if Request_Count = 1 then
            Append (Res.Body_Data, Tool_SSE);
         else
            Append (Res.Body_Data, Text_SSE_Payload ("done", 15, 3));
         end if;
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => False);

      Srv.Bind (Port);

      LLM.Agent.Run_Prompt
        (S        => Agent_Session,
         Prompt   => "Call the unknown tool",
         On_Event => On_Event'Access);

      Srv.Stop;
      Server_Stopped := True;

      Session_Text :=
        To_Unbounded_String
          (Read_File
             (LLM.Session_Store.Session_File_Path
                (LLM.Agent.Session_Id (Agent_Session))));

      Assert
        (Saw_Tool_Start,
         "Tool_Execution_Start_Event should be emitted for the unknown tool");
      Assert
        (To_String (Tool_Name) = "nonexistent_tool_xyz",
         "Tool start event should preserve the requested tool name");
      Assert
        (Saw_Tool_End,
         "Tool_Execution_End_Event should be emitted for the unknown tool");
      Assert
        (Tool_End_Error,
         "Unknown tools should become tool errors rather than hard failures");
      Assert
        (Saw_Agent_End and then not End_Was_Aborted,
         "Agent should continue after an unknown tool and end normally");
      Assert
        (Ada.Strings.Fixed.Index
           (To_String (Session_Text), """role"":""toolResult""")
         > 0,
         "Session file should contain a persisted tool-result record");
      Assert
        (Ada.Strings.Fixed.Index (To_String (Session_Text), """isError"":true")
         > 0,
         "Persisted tool-result record should preserve Is_Error=True");

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Unknown_Tool_Becomes_Error_And_Agent_Continues;

   procedure Test_Create_Applies_HTTP_Low_Speed_Settings
     (T : in out Test)
   is
      pragma Unreferenced (T);

      Home : constant String := "/tmp/coyote_agent_http_settings";
      Agent_Session : LLM.Agent.Session;
      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home : constant String :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key : constant String :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Refresh_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists
          ("COYOTE_TEST_NO_CATALOGUE_REFRESH");
      Old_Refresh : constant String :=
        Ada.Environment_Variables.Value
          ("COYOTE_TEST_NO_CATALOGUE_REFRESH", "");
      Old_HTTP_Time : constant Natural :=
        LLM.HTTP.Configured_Low_Speed_Time_Seconds;

      procedure Create_With_Settings (Content : String) is
      begin
         Write_File (Home & "/.coyote/settings.json", Content);
         LLM.Agent.Create
           (S          => Agent_Session,
            Model_Spec => "openrouter/openai/gpt-4o-mini",
            No_Tools   => True);
      end Create_With_Settings;
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_TEST_NO_CATALOGUE_REFRESH", "1");

      Create_With_Settings ("{}");
      Assert
        (LLM.HTTP.Configured_Low_Speed_Time_Seconds = 30,
         "Create should apply the absent-setting default of 30 seconds");

      Create_With_Settings
        ("{""httpLowSpeedTimeSeconds"":1}");
      Assert
        (LLM.HTTP.Configured_Low_Speed_Time_Seconds = 1,
         "Create should apply a custom one-second setting");

      Create_With_Settings
        ("{""httpLowSpeedTimeSeconds"":0}");
      Assert
        (LLM.HTTP.Configured_Low_Speed_Time_Seconds = 0,
         "Create should apply zero to disable low-speed timeout");

      Create_With_Settings
        ("{""httpLowSpeedTimeSeconds"":999}");
      Assert
        (LLM.HTTP.Configured_Low_Speed_Time_Seconds = 300,
         "Create should apply the 300-second clamp");

      Create_With_Settings
        ("{""httpLowSpeedTimeSeconds"":7}");
      Assert
        (LLM.HTTP.Configured_Low_Speed_Time_Seconds = 7,
         "subsequent Create should reload the saved preference");

      LLM.HTTP.Configure (Old_HTTP_Time);
      Restore_Env
        ("COYOTE_TEST_NO_CATALOGUE_REFRESH", Refresh_Was_Set, Old_Refresh);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         LLM.HTTP.Configure (Old_HTTP_Time);
         Restore_Env
           ("COYOTE_TEST_NO_CATALOGUE_REFRESH", Refresh_Was_Set, Old_Refresh);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Create_Applies_HTTP_Low_Speed_Settings;

   type Low_Speed_Retry_Case is
     (Timeout_Then_Success, Timeout_Exhaustion,
      Timeout_Backoff_Cancelled, Active_Request_Cancelled);

   procedure Run_HTTP_Low_Speed_Retry_Case
     (Kind : Low_Speed_Retry_Case)
   is
      Home : constant String :=
        "/tmp/coyote_agent_low_speed_retry_" &
        Natural_Image (Low_Speed_Retry_Case'Pos (Kind));
      Port : constant Positive :=
        18_880 + Low_Speed_Retry_Case'Pos (Kind);
      Agent_Session : LLM.Agent.Session;
      Server_Stopped : Boolean := False;
      Request_Count : Natural := 0;
      Aborter_Stopped : Boolean := False;

      task Aborter is
         entry Start;
         entry Stop;
      end Aborter;
      Retry_Seen : Boolean := False;
      Retry_Error : Unbounded_String := Null_Unbounded_String;
      Retry_End_Seen : Boolean := False;
      Retry_Succeeded : Boolean := False;
      Retry_Final_Error : Unbounded_String := Null_Unbounded_String;
      Text_Result : Unbounded_String := Null_Unbounded_String;
      Saw_Agent_End : Boolean := False;
      End_Was_Aborted : Boolean := True;
      Raised : Boolean := False;
      Failure : Ada.Exceptions.Exception_Occurrence;

      protected Request_Started is
         procedure Mark;
         function Is_Started return Boolean;
      private
         Seen : Boolean := False;
      end Request_Started;

      protected body Request_Started is
         procedure Mark is
         begin
            Seen := True;
         end Mark;

         function Is_Started return Boolean is
         begin
            return Seen;
         end Is_Started;
      end Request_Started;

      task body Aborter is
      begin
         select
            accept Start;
         or
            accept Stop;
            Aborter_Stopped := True;
         end select;
         if not Aborter_Stopped and then Kind = Active_Request_Cancelled then
            Poll_Request :
            for Attempt in 1 .. 100 loop
               select
                  accept Stop;
                  Aborter_Stopped := True;
                  exit Poll_Request;
               or
                  delay 0.05;
               end select;
               exit when Request_Started.Is_Started;
            end loop Poll_Request;
            if Request_Started.Is_Started then
               delay until Ada.Real_Time.Clock
                 + Ada.Real_Time.Milliseconds (100);
               LLM.Agent.Request_Abort (Agent_Session);
            end if;
         end if;
         if not Aborter_Stopped then
            accept Stop;
            Aborter_Stopped := True;
         end if;
      exception
         when others =>
            null;
      end Aborter;
      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home : constant String :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key : constant String :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url : constant String :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");
      Fast_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_TEST_FAST_RETRY");
      Old_Fast : constant String :=
        Ada.Environment_Variables.Value ("COYOTE_TEST_FAST_RETRY", "");
      Refresh_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists
          ("COYOTE_TEST_NO_CATALOGUE_REFRESH");
      Old_Refresh : constant String :=
        Ada.Environment_Variables.Value
          ("COYOTE_TEST_NO_CATALOGUE_REFRESH", "");
      Old_HTTP_Time : constant Natural :=
        LLM.HTTP.Configured_Low_Speed_Time_Seconds;

      procedure On_Event (E : LLM.Events.Agent_Event'Class) is
      begin
         if E in LLM.Events.Auto_Retry_Start_Event then
            Retry_Seen := True;
            Retry_Error :=
              LLM.Events.Auto_Retry_Start_Event (E).Error_Msg;
            if Kind = Timeout_Backoff_Cancelled then
               LLM.Agent.Request_Abort (Agent_Session);
            end if;
         elsif E in LLM.Events.Auto_Retry_End_Event then
            declare
               Event : constant LLM.Events.Auto_Retry_End_Event :=
                 LLM.Events.Auto_Retry_End_Event (E);
            begin
               Retry_End_Seen := True;
               Retry_Succeeded := Event.Success;
               Retry_Final_Error := Event.Final_Error;
            end;
         elsif E in LLM.Events.Message_Update_Event then
            declare
               Event : constant LLM.Events.Message_Update_Event :=
                 LLM.Events.Message_Update_Event (E);
            begin
               if Event.Kind = LLM.Events.Text_Delta then
                  Append (Text_Result, To_String (Event.Delta_Text));
               end if;
            end;
         elsif E in LLM.Events.Agent_End_Event then
            Saw_Agent_End := True;
            End_Was_Aborted := LLM.Events.Agent_End_Event (E).Was_Aborted;
         end if;
      end On_Event;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         Request_Count := Request_Count + 1;
         if Kind = Active_Request_Cancelled then
            Request_Started.Mark;
         end if;
         Res.Status := 200;
         Add_SSE_Header (Res);
         if Kind = Timeout_Then_Success and then Request_Count > 1 then
            Append (Res.Body_Data, Text_SSE_Payload ("timeout recovered"));
         else
            Append (Res.Body_Data, Text_SSE_Payload ("late response"));
            Res.Body_Delay :=
              (if Kind = Active_Request_Cancelled then 2.0 else 8.0);
         end if;
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Write_File
        (Home & "/.coyote/settings.json",
         "{""httpLowSpeedTimeSeconds"":1}");
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");
      Ada.Environment_Variables.Set ("COYOTE_TEST_FAST_RETRY", "1");
      Ada.Environment_Variables.Set
        ("COYOTE_TEST_NO_CATALOGUE_REFRESH", "1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => True);
      Srv.Bind (Port);
      Aborter.Start;
      Assert
        (LLM.HTTP.Configured_Low_Speed_Time_Seconds = 1,
         "Create must configure one-second timeout for the HTTP test");
      begin
         LLM.Agent.Run_Prompt
           (S        => Agent_Session,
            Prompt   => "Exercise the HTTP low-speed timeout",
            On_Event => On_Event'Access);
      exception
         when E : others =>
            Raised := True;
            Ada.Exceptions.Save_Occurrence (Failure, E);
      end;
      Srv.Stop;
      Server_Stopped := True;
      Aborter.Stop;
      Aborter_Stopped := True;

      case Kind is
         when Timeout_Then_Success =>
            Assert
              (not Raised and then Request_Count = 2 and then Retry_Seen,
               "a stalled SSE response should time out, retry, and succeed");
            Assert
              (Ada.Strings.Fixed.Index
                 (To_String (Retry_Error), "curl code 28") > 0,
               "retry must follow curl timeout code 28");
            Assert
              (Ada.Strings.Fixed.Index
                 (To_String (Text_Result), "timeout recovered") > 0,
               "the successful retry response text must be emitted");
            Assert
              (Saw_Agent_End and then not End_Was_Aborted,
               "successful retry should end the turn normally");
            Assert
              (Retry_End_Seen and then Retry_Succeeded,
               "successful retry should emit successful Auto_Retry_End_Event");
         when Timeout_Exhaustion =>
            Assert
              (Raised and then Request_Count = 4 and then Retry_Seen,
               "repeated stalled SSE responses should exhaust four attempts");
            Assert
              (Ada.Strings.Fixed.Index
                 (To_String (Retry_Error), "curl code 28") > 0,
               "retry must follow curl timeout code 28");
            Assert
              (Ada.Exceptions.Exception_Identity (Failure)
                 = LLM.HTTP.Curl_Error'Identity,
               "exhaustion must raise LLM.HTTP.Curl_Error");
            Assert
              (Ada.Strings.Fixed.Index
                 (Ada.Exceptions.Exception_Message (Failure),
                  "curl code 28") > 0,
               "exhaustion must preserve curl timeout code 28");
            Assert
              (Retry_End_Seen and then not Retry_Succeeded
                 and then Ada.Strings.Fixed.Index
                   (To_String (Retry_Final_Error), "curl code 28") > 0,
               "exhaustion should emit failed Auto_Retry_End_Event " &
               "with timeout");
         when Timeout_Backoff_Cancelled =>
            Assert
              (not Raised and then Request_Count = 1 and then Retry_Seen,
               "cancelling during retry backoff should prevent " &
               "another request");
            Assert
              (Ada.Strings.Fixed.Index
                 (To_String (Retry_Error), "curl code 28") > 0,
               "backoff cancellation must follow curl timeout code 28");
         when Active_Request_Cancelled =>
            Assert
              (not Raised and then Request_Count = 1 and then not Retry_Seen
                 and then not Retry_End_Seen,
               "active request cancellation should not retry");
            Assert
              (Saw_Agent_End and then End_Was_Aborted,
               "active request cancellation should emit an aborted " &
               "Agent_End_Event");
      end case;

      LLM.HTTP.Configure (Old_HTTP_Time);
      Restore_Env ("COYOTE_TEST_NO_CATALOGUE_REFRESH", Refresh_Was_Set,
                   Old_Refresh);
      Restore_Env ("COYOTE_TEST_FAST_RETRY", Fast_Was_Set, Old_Fast);
      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         LLM.HTTP.Configure (Old_HTTP_Time);
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
            Server_Stopped := True;
         end if;
         if not Aborter_Stopped then
            begin
               Aborter.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
            Aborter_Stopped := True;
         end if;
         Restore_Env ("COYOTE_TEST_NO_CATALOGUE_REFRESH", Refresh_Was_Set,
                      Old_Refresh);
         Restore_Env ("COYOTE_TEST_FAST_RETRY", Fast_Was_Set, Old_Fast);
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Run_HTTP_Low_Speed_Retry_Case;

   procedure Test_HTTP_Low_Speed_Timeout_Retry_Succeeds
     (T : in out Test)
   is
      pragma Unreferenced (T);
   begin
      Run_HTTP_Low_Speed_Retry_Case (Timeout_Then_Success);
   end Test_HTTP_Low_Speed_Timeout_Retry_Succeeds;

   procedure Test_HTTP_Low_Speed_Timeout_Retry_Exhausts
     (T : in out Test)
   is
      pragma Unreferenced (T);
   begin
      Run_HTTP_Low_Speed_Retry_Case (Timeout_Exhaustion);
   end Test_HTTP_Low_Speed_Timeout_Retry_Exhausts;

   procedure Test_HTTP_Low_Speed_Timeout_Retry_Can_Be_Cancelled
     (T : in out Test)
   is
      pragma Unreferenced (T);
   begin
      Run_HTTP_Low_Speed_Retry_Case (Timeout_Backoff_Cancelled);
   end Test_HTTP_Low_Speed_Timeout_Retry_Can_Be_Cancelled;

   procedure Test_HTTP_Low_Speed_Active_Request_Can_Be_Cancelled
     (T : in out Test)
   is
      pragma Unreferenced (T);
   begin
      Run_HTTP_Low_Speed_Retry_Case (Active_Request_Cancelled);
   end Test_HTTP_Low_Speed_Active_Request_Can_Be_Cancelled;

   procedure Test_Auto_Retry_On_HTTP_500_Then_Success (T : in out Test) is
      pragma Unreferenced (T);

      Home            : constant String   := "/tmp/coyote_llm_agent_test_15";
      Port            : constant Positive := 18_800;
      Agent_Session   : LLM.Agent.Session;
      Saw_Retry       : Boolean           := False;
      Saw_Text_Delta  : Boolean           := False;
      End_Was_Aborted : Boolean           := True;
      Text_Result     : Unbounded_String  := Null_Unbounded_String;
      Server_Stopped  : Boolean           := False;
      Request_Count   : Natural           := 0;
      Home_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home        : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set     : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key         : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set     : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url         : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      procedure On_Event (E : LLM.Events.Agent_Event'Class) is
      begin
         if E in LLM.Events.Auto_Retry_Start_Event then
            Saw_Retry := True;
         elsif E in LLM.Events.Message_Update_Event then
            declare
               Event : constant LLM.Events.Message_Update_Event :=
                 LLM.Events.Message_Update_Event (E);
            begin
               if Event.Kind = LLM.Events.Text_Delta then
                  Saw_Text_Delta := True;
                  Append (Text_Result, To_String (Event.Delta_Text));
               end if;
            end;
         elsif E in LLM.Events.Agent_End_Event then
            End_Was_Aborted := LLM.Events.Agent_End_Event (E).Was_Aborted;
         end if;
      end On_Event;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         Request_Count := Request_Count + 1;
         if Request_Count = 1 then
            Res.Status := 500;
            Res.Headers.Append
              ((Name  => To_Unbounded_String ("Content-Type"),
                Value => To_Unbounded_String ("application/json")));
            Append (Res.Body_Data, "{""error"":""server error""}");
         else
            Res.Status := 200;
            Add_SSE_Header (Res);
            Append (Res.Body_Data, Text_SSE_Payload ("retried reply", 8, 3));
         end if;
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => True);

      Srv.Bind (Port);

      --  The current implementation uses a fixed two-second first retry.
      LLM.Agent.Run_Prompt
        (S        => Agent_Session,
         Prompt   => "Retry this prompt",
         On_Event => On_Event'Access);

      Srv.Stop;
      Server_Stopped := True;

      Assert (Saw_Retry, "HTTP 500 should trigger Auto_Retry_Start_Event");
      Assert
        (not End_Was_Aborted,
         "Successful retry should still end the turn normally");
      Assert
        (Saw_Text_Delta and then To_String (Text_Result) = "retried reply",
         "Retry success should still stream the final assistant text");

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Auto_Retry_On_HTTP_500_Then_Success;

   procedure Test_Auto_Retry_On_Transport_Error_Then_Success (T : in out Test)
   is
      pragma Unreferenced (T);

      Home : constant String   := "/tmp/coyote_llm_agent_test_transport_retry";
      Port            : constant Positive := 18_801;
      Agent_Session   : LLM.Agent.Session;
      Saw_Retry       : Boolean           := False;
      Saw_Text_Delta  : Boolean           := False;
      End_Was_Aborted : Boolean           := True;
      Text_Result     : Unbounded_String  := Null_Unbounded_String;
      Server_Stopped  : Boolean           := False;
      Request_Count   : Natural           := 0;
      Home_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home        : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set     : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key         : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set     : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url         : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      procedure On_Event (E : LLM.Events.Agent_Event'Class) is
      begin
         if E in LLM.Events.Auto_Retry_Start_Event then
            Saw_Retry := True;
         elsif E in LLM.Events.Message_Update_Event then
            declare
               Event : constant LLM.Events.Message_Update_Event :=
                 LLM.Events.Message_Update_Event (E);
            begin
               if Event.Kind = LLM.Events.Text_Delta then
                  Saw_Text_Delta := True;
                  Append (Text_Result, To_String (Event.Delta_Text));
               end if;
            end;
         elsif E in LLM.Events.Agent_End_Event then
            End_Was_Aborted := LLM.Events.Agent_End_Event (E).Was_Aborted;
         end if;
      end On_Event;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         Request_Count := Request_Count + 1;
         if Request_Count = 1 then
            --  Close the connection without a response so libcurl sees a
            --  transport-level receive failure (CURLE_RECV_ERROR) rather
            --  than an HTTP status code.
            raise Constraint_Error with "drop connection";
         end if;
         Res.Status := 200;
         Add_SSE_Header (Res);
         Append (Res.Body_Data, Text_SSE_Payload ("transport retried", 8, 3));
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => True);

      Srv.Bind (Port);

      --  The current implementation uses a fixed two-second first retry.
      LLM.Agent.Run_Prompt
        (S        => Agent_Session,
         Prompt   => "Retry this transport failure",
         On_Event => On_Event'Access);

      Srv.Stop;
      Server_Stopped := True;

      Assert
        (Saw_Retry, "transport error should trigger Auto_Retry_Start_Event");
      Assert
        (not End_Was_Aborted,
         "Successful transport retry should end the turn normally");
      Assert
        (Saw_Text_Delta and then To_String (Text_Result) = "transport retried",
         "Transport retry success should stream the final text");

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Auto_Retry_On_Transport_Error_Then_Success;

   type Responses_Retry_Case is
     (Overload_Succeeds,
      Overload_Exhausts,
      Overload_Cancelled,
      Overload_Then_Permanent,
      Permanent_Failure,
      Partial_Output_Rollback,
      Partial_Output_Cancelled_On_End,
      Permanent_Partial_Output_Cancelled_On_End,
      Partial_Output_Cancelled_Backoff,
      Permanent_Failure_With_Tool);

   function Has_Partial_Output
     (Kind : Responses_Retry_Case) return Boolean
   is
   begin
      return Kind in Partial_Output_Rollback
        | Partial_Output_Cancelled_On_End
        | Permanent_Partial_Output_Cancelled_On_End
        | Partial_Output_Cancelled_Backoff
        | Permanent_Failure_With_Tool;
   end Has_Partial_Output;

   function Has_Streamed_Tool
     (Kind : Responses_Retry_Case) return Boolean
   is
   begin
      return Kind in Partial_Output_Rollback | Permanent_Failure_With_Tool;
   end Has_Streamed_Tool;

   procedure Run_Responses_Retry_Case
     (Kind : Responses_Retry_Case)
   is
      Home           : constant String :=
        "/tmp/coyote_agent_responses_retry_" &
        Natural_Image (Responses_Retry_Case'Pos (Kind));
      Port           : constant Positive :=
        18_850 + Responses_Retry_Case'Pos (Kind);
      Agent_Session  : LLM.Agent.Session;
      Server_Stopped : Boolean := False;
      Raised         : Boolean := False;
      Request_Count  : Natural := 0;
      Retry_Seen         : Boolean := False;
      Retry_End_Seen     : Boolean := False;
      Retry_Succeeded    : Boolean := True;
      Retry_Final_Error  : Unbounded_String := Null_Unbounded_String;
      Tool_Started       : Boolean := False;
      Last_Stop          : LLM.Types.Stop_Reason := LLM.Types.Unknown_Stop;
      Home_Was_Set       : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home       : constant String :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set    : constant Boolean :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key        : constant String :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set    : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url        : constant String :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");
      Fast_Was_Set   : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_TEST_FAST_RETRY");
      Old_Fast       : constant String :=
        Ada.Environment_Variables.Value ("COYOTE_TEST_FAST_RETRY", "");

      function Failed_Response return String is
         Prefix : constant String :=
           (if Has_Partial_Output (Kind) then
              "event: response.output_text.delta" & ASCII.LF
              & "data: {""type"":""response.output_text.delta"","
              & """item_id"":""partial"",""delta"":""leaked text""}"
              & (if Has_Streamed_Tool (Kind) then
                   ASCII.LF & ASCII.LF
                   & "event: response.output_item.added" & ASCII.LF
                   & "data: {""type"":""response.output_item.added"","
                   & """output_index"":0,""item"":{""id"":""item_failed"","
                   & """type"":""function_call"",""call_id"":""failed_call"","
                   & """name"":""shell"",""arguments"":""""}}"
                   & ASCII.LF & ASCII.LF
                   & "event: response.function_call_arguments.delta" & ASCII.LF
                   & "data: {""type"":"
                   & """response.function_call_arguments.delta"","
                   & """item_id"":""item_failed"",""delta"":"
                   & GNATCOLL.JSON.Write
                     (GNATCOLL.JSON.Create
                        ("{""command"":""echo must-not-run""}"))
                   & "}" & ASCII.LF & ASCII.LF
                   & "event: response.function_call_arguments.done" & ASCII.LF
                   & "data: {""type"":"
                   & """response.function_call_arguments.done"","
                   & """item_id"":""item_failed"",""arguments"":"
                   & GNATCOLL.JSON.Write
                     (GNATCOLL.JSON.Create
                        ("{""command"":""echo must-not-run""}"))
                   & "}" & ASCII.LF & ASCII.LF
                 else ASCII.LF & ASCII.LF)
            else "");
      begin
         return Prefix
           & "event: response.failed" & ASCII.LF
           & "data: {""type"":""response.failed"",""response"":{"
           & """status"":""failed"",""error"":{"
           & (if Kind in Permanent_Failure | Permanent_Failure_With_Tool
                   | Permanent_Partial_Output_Cancelled_On_End
                   or else (Kind = Overload_Then_Permanent
                            and then Request_Count > 1)
              then
                """code"":""invalid_request_error"","
                & """type"":""invalid_request_error"","
                & """message"":""Invalid request""}}}"
              else
                """code"":""server_is_overloaded"","
                & """type"":null,""message"":""Busy""}}}")
           & ASCII.LF & ASCII.LF;
      end Failed_Response;

      procedure On_Event (E : LLM.Events.Agent_Event'Class) is
      begin
         if E in LLM.Events.Auto_Retry_Start_Event then
            Retry_Seen := True;
            if Kind in Overload_Cancelled | Partial_Output_Cancelled_Backoff
            then
               LLM.Agent.Request_Abort (Agent_Session);
            end if;
         elsif E in LLM.Events.Auto_Retry_End_Event then
            declare
               Event : constant LLM.Events.Auto_Retry_End_Event :=
                 LLM.Events.Auto_Retry_End_Event (E);
            begin
               Retry_End_Seen := True;
               Retry_Succeeded := Event.Success;
               Retry_Final_Error := Event.Final_Error;
            end;
         elsif E in LLM.Events.Tool_Execution_Start_Event then
            Tool_Started := True;
         elsif E in LLM.Events.Message_End_Event then
            Last_Stop := LLM.Events.Message_End_Event (E).Stop;
            if Kind in Partial_Output_Cancelled_On_End
              | Permanent_Partial_Output_Cancelled_On_End
            then
               LLM.Agent.Request_Abort (Agent_Session);
            end if;
         end if;
      end On_Event;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
      begin
         Request_Count := Request_Count + 1;
         Res.Status := 200;
         Add_SSE_Header (Res);
         if Request_Count = 1 or else Kind = Overload_Exhausts
           or else Kind = Partial_Output_Cancelled_On_End
           or else Kind = Permanent_Partial_Output_Cancelled_On_End
           or else Kind = Partial_Output_Cancelled_Backoff
         then
            Append (Res.Body_Data, Failed_Response);
         elsif Kind in Permanent_Failure | Permanent_Failure_With_Tool
           | Overload_Then_Permanent
         then
            Append (Res.Body_Data, Failed_Response);
         else
            if Kind = Partial_Output_Rollback then
               declare
                  use GNATCOLL.JSON;
                  Parsed : constant Read_Result :=
                    Read (To_String (Req.Body_Data));
                  Input  : constant JSON_Array :=
                    Parsed.Value.Get ("input").Get;
                  Req_Text : constant String := To_String (Req.Body_Data);
               begin
                  Assert (Length (Input) = 1,
                    "retry request should contain only the original prompt");
                  Assert
                    (Ada.Strings.Fixed.Index (Req_Text, "leaked text") = 0,
                    "failed-attempt text must not enter retry history");
                  Assert
                    (Ada.Strings.Fixed.Index (Req_Text, "failed_call") = 0,
                    "failed-attempt tool call must not enter retry history");
               end;
            end if;
            Append (Res.Body_Data, Text_SSE_Payload ("clean reply"));
         end if;
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");
      Ada.Environment_Variables.Set ("COYOTE_TEST_FAST_RETRY", "1");
      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => not Has_Streamed_Tool (Kind));
      Srv.Bind (Port);
      begin
         LLM.Agent.Run_Prompt
           (S        => Agent_Session,
            Prompt   => "retry responses request",
            On_Event => On_Event'Access);
      exception
         when others =>
            Raised := True;
      end;
      Srv.Stop;
      Server_Stopped := True;
      if Kind = Overload_Succeeds then
         Assert (not Raised and then Request_Count = 2 and then Retry_Seen,
           "overload should retry once then succeed");
      elsif Kind = Overload_Then_Permanent then
         Assert
           (not Raised and then Request_Count = 2 and then Retry_Seen
            and then Retry_End_Seen and then not Retry_Succeeded,
            "permanent second attempt should end retry as unsuccessful");
         Assert
           (To_String (Retry_Final_Error)
            = "OpenRouter: Invalid request "
              & "[invalid_request_error; invalid_request_error]",
            "retry end should report the concise permanent error");
         Assert (not Tool_Started,
           "permanent second attempt must not execute tools");
         Assert
           (LLM.Session_Store.Load_Messages
              (LLM.Agent.Session_Id (Agent_Session)).Length = 0,
            "permanent retry failure must not persist prompt or response");
      elsif Kind = Overload_Exhausts then
         Assert (Raised and then Request_Count = 4,
           "overload exhaustion should make four attempts");
         Assert (LLM.Agent.Testing.History_Length (Agent_Session) = 0,
           "exhausted request must roll back in-memory prompt/history");
         Assert (LLM.Session_Store.Load_Messages
           (LLM.Agent.Session_Id (Agent_Session)).Length = 0,
           "exhausted request must not persist messages");
      elsif Kind in Overload_Cancelled | Partial_Output_Cancelled_Backoff then
         Assert (not Raised and then Request_Count = 1 and then Retry_Seen,
           "abort during retry backoff must prevent next attempt");
         if Kind = Partial_Output_Cancelled_Backoff then
            Assert (LLM.Agent.Testing.History_Length (Agent_Session) = 1,
              "cancelled failure must retain only the original prompt");
            Assert (LLM.Session_Store.Load_Messages
              (LLM.Agent.Session_Id (Agent_Session)).Length = 0,
              "cancelled partial failure must not persist failed text");
         end if;
      elsif Kind in Partial_Output_Cancelled_On_End
        | Permanent_Partial_Output_Cancelled_On_End
      then
         Assert (not Raised and then Request_Count = 1
           and then Last_Stop = LLM.Types.Error_Stop,
           "abort at Error_Stop Message_End should stop the turn");
         Assert (LLM.Agent.Testing.History_Length (Agent_Session) = 1,
           "cancelled failure must retain only the original prompt");
         Assert (LLM.Session_Store.Load_Messages
           (LLM.Agent.Session_Id (Agent_Session)).Length = 0,
           "cancelled partial failure must not persist failed text");
         Assert
           (Assistant_Text
              (LLM.Agent.Testing.History_Element (Agent_Session, 0))
            = "retry responses request" & ASCII.LF & ASCII.LF
              & LLM.System_Prompt.Build_Reminder_Instructions
                (Has_Tools => False),
            "in-memory history must retain only the original prompt");
      elsif Kind = Permanent_Failure_With_Tool then
         Assert
           (not Raised and then Request_Count = 1 and then not Retry_Seen
            and then Last_Stop = LLM.Types.Error_Stop
            and then not Tool_Started,
            "permanent failure must discard streamed tool calls");
         Assert (LLM.Session_Store.Load_Messages
           (LLM.Agent.Session_Id (Agent_Session)).Length = 0,
           "permanent failed response must not persist text or tools");
      elsif Kind = Permanent_Failure then
         Assert
           (not Raised and then Request_Count = 1 and then not Retry_Seen
            and then Last_Stop = LLM.Types.Error_Stop,
            "permanent failure should stop with Error_Stop, not retry");
      else
         declare
            Messages : constant LLM.Types.Message_Vectors.Vector :=
              LLM.Session_Store.Load_Messages
                (LLM.Agent.Session_Id (Agent_Session));
         begin
            Assert (not Raised and then Request_Count = 2
              and then not Tool_Started,
              "failed-attempt tool must not execute");
            Assert (Messages.Length = 2,
              "only the user prompt and successful reply should persist");
            Assert (Assistant_Text (Messages.Element (1)) = "clean reply",
              "failed-attempt partial output must not leak into reply");
         end;
      end if;
      Restore_Env ("COYOTE_TEST_FAST_RETRY", Fast_Was_Set, Old_Fast);
      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error => null;
            end;
         end if;
         Restore_Env ("COYOTE_TEST_FAST_RETRY", Fast_Was_Set, Old_Fast);
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Run_Responses_Retry_Case;

   procedure Test_Retry_Responses_Overload_Then_Success (T : in out Test) is
      pragma Unreferenced (T);
   begin
      Run_Responses_Retry_Case (Overload_Succeeds);
   end Test_Retry_Responses_Overload_Then_Success;

   procedure Test_Retry_Responses_Overload_Then_Permanent
     (T : in out Test)
   is
      pragma Unreferenced (T);
   begin
      Run_Responses_Retry_Case (Overload_Then_Permanent);
   end Test_Retry_Responses_Overload_Then_Permanent;

   procedure Test_Responses_Permanent_Partial_Failure_Cancelled_On_End
     (T : in out Test)
   is
      pragma Unreferenced (T);
   begin
      Run_Responses_Retry_Case
        (Permanent_Partial_Output_Cancelled_On_End);
   end Test_Responses_Permanent_Partial_Failure_Cancelled_On_End;

   procedure Test_Retry_Responses_Overload_Exhaustion_Rolls_Back
     (T : in out Test)
   is
      pragma Unreferenced (T);
   begin
      Run_Responses_Retry_Case (Overload_Exhausts);
   end Test_Retry_Responses_Overload_Exhaustion_Rolls_Back;

   procedure Test_Retry_Responses_Overload_Can_Be_Cancelled
     (T : in out Test)
   is
      pragma Unreferenced (T);
   begin
      Run_Responses_Retry_Case (Overload_Cancelled);
   end Test_Retry_Responses_Overload_Can_Be_Cancelled;

   procedure Test_Responses_Permanent_Failure_Not_Retried
     (T : in out Test)
   is
      pragma Unreferenced (T);
   begin
      Run_Responses_Retry_Case (Permanent_Failure);
   end Test_Responses_Permanent_Failure_Not_Retried;

   procedure Test_Responses_Retry_Discards_Partial_Output_And_Tools
     (T : in out Test)
   is
      pragma Unreferenced (T);
   begin
      Run_Responses_Retry_Case (Partial_Output_Rollback);
   end Test_Responses_Retry_Discards_Partial_Output_And_Tools;

   procedure Test_Responses_Partial_Failure_Cancelled_On_End
     (T : in out Test)
   is
      pragma Unreferenced (T);
   begin
      Run_Responses_Retry_Case (Partial_Output_Cancelled_On_End);
   end Test_Responses_Partial_Failure_Cancelled_On_End;

   procedure Test_Responses_Partial_Failure_Cancelled_In_Backoff
     (T : in out Test)
   is
      pragma Unreferenced (T);
   begin
      Run_Responses_Retry_Case (Partial_Output_Cancelled_Backoff);
   end Test_Responses_Partial_Failure_Cancelled_In_Backoff;

   procedure Test_Responses_Permanent_Failure_Discards_Tool
     (T : in out Test)
   is
      pragma Unreferenced (T);
   begin
      Run_Responses_Retry_Case (Permanent_Failure_With_Tool);
   end Test_Responses_Permanent_Failure_Discards_Tool;

   procedure Test_Compatible_History_Filters_Foreign_Thinking (T : in out Test)
   is
      pragma Unreferenced (T);

      History         : LLM.Types.Message_Vectors.Vector;
      User_Content    : LLM.Types.Content_Block_Vectors.Vector;
      Grok_Content    : LLM.Types.Content_Block_Vectors.Vector;
      Luna_Content    : LLM.Types.Content_Block_Vectors.Vector;
      Unknown_Content : LLM.Types.Content_Block_Vectors.Vector;
      Grok_View       : LLM.Types.Message_Vectors.Vector;
      Luna_View       : LLM.Types.Message_Vectors.Vector;

      function Thinking_Count
        (Messages : LLM.Types.Message_Vectors.Vector) return Natural
      is
         Result : Natural := 0;
      begin
         for Msg of Messages loop
            for Block of Msg.Content loop
               if Block.Kind = LLM.Types.Thinking_Block then
                  Result := Result + 1;
               end if;
            end loop;
         end loop;
         return Result;
      end Thinking_Count;
   begin
      User_Content.Append
        ((Kind => LLM.Types.Text_Block,
          Text => To_Unbounded_String ("question")));
      History.Append
        ((Role      => LLM.Types.User,
          Content   => User_Content,
          Tok_Usage =>
            (others => <>),
          Stop      => LLM.Types.Unknown_Stop,
          Timestamp => Null_Unbounded_String));

      Grok_Content.Append
        ((Kind            => LLM.Types.Thinking_Block,
          Thinking        => To_Unbounded_String ("grok reasoning"),
          Signature       => To_Unbounded_String ("grok-ciphertext"),
          Origin_Provider => To_Unbounded_String ("openrouter"),
          Origin_Model    => To_Unbounded_String ("x-ai/grok-4.6")));
      Grok_Content.Append
        ((Kind => LLM.Types.Text_Block,
         Text  => To_Unbounded_String ("grok answer")));
      History.Append
        ((Role      => LLM.Types.Assistant,
          Content   => Grok_Content,
          Tok_Usage =>
            (others => <>),
          Stop      => LLM.Types.Stop,
          Timestamp => Null_Unbounded_String));

      Luna_Content.Append
        ((Kind            => LLM.Types.Thinking_Block,
          Thinking        => To_Unbounded_String ("luna reasoning"),
          Signature       => To_Unbounded_String ("luna-ciphertext"),
          Origin_Provider => To_Unbounded_String ("openrouter"),
          Origin_Model    => To_Unbounded_String ("openai/gpt-5.6-luna")));
      Luna_Content.Append
        ((Kind => LLM.Types.Text_Block,
         Text  => To_Unbounded_String ("luna answer")));
      History.Append
        ((Role      => LLM.Types.Assistant,
          Content   => Luna_Content,
          Tok_Usage =>
            (others => <>),
          Stop      => LLM.Types.Stop,
          Timestamp => Null_Unbounded_String));

      Unknown_Content.Append
        ((Kind            => LLM.Types.Thinking_Block,
          Thinking        => To_Unbounded_String ("unknown reasoning"),
          Signature       => To_Unbounded_String ("unknown-ciphertext"),
          Origin_Provider => Null_Unbounded_String,
          Origin_Model    => Null_Unbounded_String));
      History.Append
        ((Role      => LLM.Types.Assistant,
          Content   => Unknown_Content,
          Tok_Usage =>
            (others => <>),
          Stop      => LLM.Types.Stop,
          Timestamp => Null_Unbounded_String));

      Grok_View :=
        LLM.Agent.Testing.Compatible_History
          (History  => History,
           Provider => "openrouter",
           Model_Id => "x-ai/grok-4.6");
      Luna_View :=
        LLM.Agent.Testing.Compatible_History
          (History  => History,
           Provider => "openrouter",
           Model_Id => "openai/gpt-5.6-luna");

      Assert
        (Thinking_Count (Grok_View) = 1,
         "switching back to Grok should restore only Grok reasoning");
      Assert
        (Thinking_Count (Luna_View) = 1,
         "switching to Luna should retain only Luna reasoning");
      Assert
        (Assistant_Text (Grok_View.Element (1)) = "grok answer",
         "Grok view should retain ordinary Grok assistant text");
      Assert
        (Assistant_Text (Grok_View.Element (2)) = "luna answer",
         "Grok view should retain ordinary Luna assistant text");
      Assert
        (Grok_View.Length = 3 and then Luna_View.Length = 3,
         "unknown-origin thinking-only messages must be omitted");
      Assert
        (History.Element (1).Content.Length = 2
         and then History.Element (2).Content.Length = 2
         and then History.Element (3).Content.Length = 1,
         "request filtering must not mutate durable history");
   end Test_Compatible_History_Filters_Foreign_Thinking;

   procedure Test_Non_Retryable_Error_Rolls_Back_Prompt (T : in out Test) is
      pragma Unreferenced (T);

      Home : constant String := "/tmp/coyote_llm_agent_non_retryable_rollback";
      Port           : constant Positive := 18_840;
      Agent_Session  : LLM.Agent.Session;
      Server_Stopped : Boolean           := False;
      Raised         : Boolean           := False;
      Home_Was_Set   : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home       : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key        : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url        : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      procedure Ignore_Event (E : LLM.Events.Agent_Event'Class) is
         pragma Unreferenced (E);
      begin
         null;
      end Ignore_Event;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         Res.Status := 404;
         Append
           (Res.Body_Data,
            "{""error"":{"
            & """message"":""encrypted content from another model""}}");
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_Minimal_OpenRouter_Cache
        (Home => Home, Model_Id => "openai/gpt-5.6-luna");
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-5.6-luna",
         No_Tools   => True);
      Srv.Bind (Port);

      begin
         LLM.Agent.Run_Prompt
           (S        => Agent_Session,
            Prompt   => "This prompt must roll back",
            On_Event => Ignore_Event'Access);
      exception
         when others =>
            Raised := True;
      end;

      Srv.Stop;
      Server_Stopped := True;

      Assert (Raised, "HTTP 404 should propagate as non-retryable");
      Assert
        (LLM.Agent.Testing.History_Length (Agent_Session) = 0,
         "failed prompt should be removed from in-memory history");
      Assert
        (not LLM.Agent.Has_Submitted_Prompts (Agent_Session),
         "failed first prompt should restore submitted-state flag");
      Assert
        (LLM.Session_Store.Load_Messages (LLM.Agent.Session_Id (Agent_Session))
           .Length
         = 0,
         "failed prompt should remain absent from persisted history");

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Non_Retryable_Error_Rolls_Back_Prompt;

   procedure Test_Retry_Exhaustion_Rolls_Back_Prompt (T : in out Test) is
      pragma Unreferenced (T);

      Home           : constant String   :=
        "/tmp/coyote_llm_agent_retry_exhaustion_rollback";
      Port           : constant Positive := 18_841;
      Agent_Session  : LLM.Agent.Session;
      Server_Stopped : Boolean           := False;
      Raised         : Boolean           := False;
      Request_Count  : Natural           := 0;
      Home_Was_Set   : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home       : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key        : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url        : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      procedure Ignore_Event (E : LLM.Events.Agent_Event'Class) is
         pragma Unreferenced (E);
      begin
         null;
      end Ignore_Event;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         Request_Count := Request_Count + 1;
         Res.Status    := 500;
         Append (Res.Body_Data, "{""error"":""server error""}");
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_Minimal_OpenRouter_Cache
        (Home => Home, Model_Id => "openai/gpt-5.6-luna");
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-5.6-luna",
         No_Tools   => True);
      Srv.Bind (Port);

      begin
         LLM.Agent.Run_Prompt
           (S        => Agent_Session,
            Prompt   => "This exhausted prompt must roll back",
            On_Event => Ignore_Event'Access);
      exception
         when others =>
            Raised := True;
      end;

      Srv.Stop;
      Server_Stopped := True;

      Assert (Raised, "exhausted HTTP 500 retries should propagate");
      Assert (Request_Count = 4, "HTTP 500 should use all four attempts");
      Assert
        (LLM.Agent.Testing.History_Length (Agent_Session) = 0,
         "retry-exhausted prompt should leave in-memory history empty");
      Assert
        (not LLM.Agent.Has_Submitted_Prompts (Agent_Session),
         "retry exhaustion should restore submitted-state flag");
      Assert
        (LLM.Session_Store.Load_Messages (LLM.Agent.Session_Id (Agent_Session))
           .Length
         = 0,
         "retry-exhausted prompt should remain absent from JSONL history");

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Retry_Exhaustion_Rolls_Back_Prompt;

   procedure Test_Is_Context_Overflow_Error_Detects_Known_Phrases
     (T : in out Test)
   is
      pragma Unreferenced (T);

      type Phrase_Array is
        array (Positive range <>)
        of Unbounded_String;

      Home          : constant String       := "/tmp/coyote_llm_agent_test_24";
      Summary_Text  : constant String       :=
        "## Goal" & ASCII.LF & "overflow detection";
      Reply_Text    : constant String       := "overflow detection reply";
      Exact_Phrases : constant Phrase_Array :=
        (To_Unbounded_String ("prompt is too long"),
         To_Unbounded_String ("context_length_exceeded"),
         To_Unbounded_String ("maximum context length"),
         To_Unbounded_String ("too many tokens"),
         To_Unbounded_String ("reduce the length of the messages"));
      Mixed_Phrases : constant Phrase_Array :=
        (To_Unbounded_String ("Prompt Is Too Long"),
         To_Unbounded_String ("Context_Length_Exceeded"),
         To_Unbounded_String ("Maximum Context Length"),
         To_Unbounded_String ("Too Many Tokens"),
         To_Unbounded_String ("Reduce The Length Of The Messages"));
      Next_Port     : Positive              := 18_810;
      Home_Was_Set  : constant Boolean      :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home      : constant String       :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set   : constant Boolean      :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key       : constant String       :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set   : constant Boolean      :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url       : constant String       :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      procedure Run_Case
        (Port : Positive; Error_Text : String; Expect_Overflow : Boolean)
      is
         Agent_Session        : LLM.Agent.Session;
         Saw_Compaction_Start : Boolean          := False;
         Text_Result          : Unbounded_String := Null_Unbounded_String;
         Raised               : Boolean          := False;
         Server_Stopped       : Boolean          := False;
         Request_Count        : Natural          := 0;

         procedure On_Event (E : LLM.Events.Agent_Event'Class) is
         begin
            if E in LLM.Events.Auto_Compaction_Start_Event then
               Saw_Compaction_Start := True;
            elsif E in LLM.Events.Message_Update_Event then
               declare
                  Event : constant LLM.Events.Message_Update_Event :=
                    LLM.Events.Message_Update_Event (E);
               begin
                  if Event.Kind = LLM.Events.Text_Delta then
                     Append (Text_Result, To_String (Event.Delta_Text));
                  end if;
               end;
            end if;
         end On_Event;

         procedure Handle_Request
           (Req :     Test_HTTP_Server.Request;
            Res : out Test_HTTP_Server.Response)
         is
            pragma Unreferenced (Req);
         begin
            Request_Count := Request_Count + 1;
            if Expect_Overflow then
               case Request_Count is
                  when 1 =>
                     Res.Status := 400;
                     Append (Res.Body_Data, Error_Text);
                  when 2 =>
                     Res.Status := 200;
                     Add_SSE_Header (Res);
                     Append
                       (Res.Body_Data, Text_SSE_Payload (Summary_Text, 8, 3));
                  when others =>
                     Res.Status := 200;
                     Add_SSE_Header (Res);
                     Append
                       (Res.Body_Data, Text_SSE_Payload (Reply_Text, 8, 3));
               end case;
            else
               Res.Status := 400;
               Append (Res.Body_Data, Error_Text);
            end if;
         end Handle_Request;

         Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
      begin
         Ada.Environment_Variables.Set
           ("COYOTE_OPENROUTER_BASE_URL",
            "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

         LLM.Agent.Create
           (S          => Agent_Session,
            Model_Spec => "openrouter/openai/gpt-4o-mini",
            No_Tools   => True);
         Seed_Compaction_History (Agent_Session);

         Srv.Bind (Port);

         begin
            LLM.Agent.Run_Prompt
              (S        => Agent_Session,
               Prompt   => "Detect overflow text",
               On_Event => On_Event'Access);
         exception
            when others =>
               Raised := True;
         end;

         Srv.Stop;
         Server_Stopped := True;

         if Expect_Overflow then
            Assert (not Raised, "Overflow case should recover and return");
            Assert
              (Saw_Compaction_Start,
               "Known overflow phrase should trigger compaction");
            Assert
              (To_String (Text_Result) = Reply_Text,
               "Recovered overflow case should still return the reply");
         else
            Assert (Raised, "Non-overflow error should still raise");
            Assert
              (not Saw_Compaction_Start,
               "Non-overflow error should not trigger compaction");
         end if;
      exception
         when others =>
            if not Server_Stopped then
               begin
                  Srv.Stop;
               exception
                  when Tasking_Error =>
                     null;
               end;
            end if;
            raise;
      end Run_Case;
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");

      for Phrase of Exact_Phrases loop
         Run_Case
           (Port            => Next_Port,
            Error_Text      => To_String (Phrase),
            Expect_Overflow => True);
         Next_Port := Next_Port + 1;
      end loop;

      for Phrase of Mixed_Phrases loop
         Run_Case
           (Port            => Next_Port,
            Error_Text      => To_String (Phrase),
            Expect_Overflow => True);
         Next_Port := Next_Port + 1;
      end loop;

      Run_Case
        (Port            => Next_Port,
         Error_Text      => "validation failed",
         Expect_Overflow => False);

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Is_Context_Overflow_Error_Detects_Known_Phrases;

   procedure Test_Overflow_Triggers_Compact_And_Retry (T : in out Test) is
      pragma Unreferenced (T);

      Home : constant String       := "/tmp/coyote_llm_agent_test_25";
      Port                 : constant Positive     := 18_821;
      Agent_Session        : LLM.Agent.Session;
      Saw_Compaction_Start : Boolean               := False;
      Compaction_Reason    : Unbounded_String      := Null_Unbounded_String;
      Final_Text           : Unbounded_String      := Null_Unbounded_String;
      Final_Stop           : LLM.Types.Stop_Reason := LLM.Types.Unknown_Stop;
      End_Was_Aborted      : Boolean               := True;
      Summary_Text         : constant String       :=
        "## Goal" & ASCII.LF & "overflow retry";
      Reply_Text           : constant String       := "overflow recovered";
      Server_Stopped       : Boolean               := False;
      Request_Count        : Natural               := 0;
      Home_Was_Set         : constant Boolean      :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home             : constant String       :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set          : constant Boolean      :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key              : constant String       :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set          : constant Boolean      :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url              : constant String       :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      procedure On_Event (E : LLM.Events.Agent_Event'Class) is
      begin
         if E in LLM.Events.Auto_Compaction_Start_Event then
            Saw_Compaction_Start := True;
            Compaction_Reason    :=
              LLM.Events.Auto_Compaction_Start_Event (E).Reason;
         elsif E in LLM.Events.Message_Update_Event then
            declare
               Event : constant LLM.Events.Message_Update_Event :=
                 LLM.Events.Message_Update_Event (E);
            begin
               if Event.Kind = LLM.Events.Text_Delta then
                  Append (Final_Text, To_String (Event.Delta_Text));
               end if;
            end;
         elsif E in LLM.Events.Message_End_Event then
            Final_Stop := LLM.Events.Message_End_Event (E).Stop;
         elsif E in LLM.Events.Agent_End_Event then
            End_Was_Aborted := LLM.Events.Agent_End_Event (E).Was_Aborted;
         end if;
      end On_Event;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         Request_Count := Request_Count + 1;
         case Request_Count is
            when 1 =>
               Res.Status := 400;
               Append (Res.Body_Data, "prompt is too long");
            when 2 =>
               Res.Status := 200;
               Add_SSE_Header (Res);
               Append (Res.Body_Data, Text_SSE_Payload (Summary_Text, 8, 3));
            when others =>
               Res.Status := 200;
               Add_SSE_Header (Res);
               Append (Res.Body_Data, Text_SSE_Payload (Reply_Text, 8, 3));
         end case;
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => True);
      Seed_Compaction_History (Agent_Session);

      Srv.Bind (Port);

      LLM.Agent.Run_Prompt
        (S        => Agent_Session,
         Prompt   => "Recover from overflow",
         On_Event => On_Event'Access);

      Srv.Stop;
      Server_Stopped := True;

      Assert
        (Saw_Compaction_Start,
         "Overflow should emit Auto_Compaction_Start_Event");
      Assert
        (To_String (Compaction_Reason) = "overflow",
         "Overflow compaction should record the overflow reason");
      Assert
        (not End_Was_Aborted, "Recovered overflow turn should end normally");
      Assert
        (Final_Stop = LLM.Types.Stop,
         "Recovered overflow turn should finish with Stop");
      Assert
        (To_String (Final_Text) = Reply_Text,
         "Recovered overflow turn should stream the retried reply");
      Assert
        (LLM.Agent.Testing.History_Element (Agent_Session, 0).Role
         = LLM.Types.Compaction_Summary,
         "Overflow recovery should compact the in-memory history");

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Overflow_Triggers_Compact_And_Retry;

   procedure Test_Overflow_Recovery_Not_Attempted_Twice (T : in out Test) is
      pragma Unreferenced (T);

      Home               : constant String := "/tmp/coyote_llm_agent_test_26";
      Port               : constant Positive := 18_822;
      Agent_Session      : LLM.Agent.Session;
      Saw_Aborted_End    : Boolean           := False;
      Aborted_Error_Text : Unbounded_String  := Null_Unbounded_String;
      Saw_Agent_End      : Boolean           := False;
      Summary_Text       : constant String   :=
        "## Goal" & ASCII.LF & "overflow retry failure";
      Server_Stopped     : Boolean           := False;
      Request_Count      : Natural           := 0;
      Home_Was_Set       : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home           : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set        : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key            : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set        : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url            : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      procedure On_Event (E : LLM.Events.Agent_Event'Class) is
      begin
         if E in LLM.Events.Auto_Compaction_End_Event then
            declare
               Event : constant LLM.Events.Auto_Compaction_End_Event :=
                 LLM.Events.Auto_Compaction_End_Event (E);
            begin
               if Event.Aborted then
                  Saw_Aborted_End    := True;
                  Aborted_Error_Text := Event.Err_Msg;
               end if;
            end;
         elsif E in LLM.Events.Agent_End_Event then
            Saw_Agent_End := True;
         end if;
      end On_Event;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         Request_Count := Request_Count + 1;
         if Request_Count = 2 then
            Res.Status := 200;
            Add_SSE_Header (Res);
            Append (Res.Body_Data, Text_SSE_Payload (Summary_Text, 8, 3));
         else
            Res.Status := 400;
            Append (Res.Body_Data, "prompt is too long");
         end if;
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => True);
      Seed_Compaction_History (Agent_Session);

      Srv.Bind (Port);

      LLM.Agent.Run_Prompt
        (S        => Agent_Session,
         Prompt   => "Overflow twice",
         On_Event => On_Event'Access);

      Srv.Stop;
      Server_Stopped := True;

      Assert
        (Saw_Aborted_End,
         "Second overflow should emit an aborted compaction end event");
      Assert
        (Ada.Strings.Fixed.Index
           (To_String (Aborted_Error_Text),
            "Context overflow recovery failed after one attempt.")
         > 0,
         "Second overflow should report the one-attempt failure message");
      Assert
        (Saw_Agent_End, "Run_Prompt should still emit Agent_End and return");

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Overflow_Recovery_Not_Attempted_Twice;

   procedure Test_Overflow_Will_Retry_Event_Emitted (T : in out Test) is
      pragma Unreferenced (T);

      Home           : constant String   := "/tmp/coyote_llm_agent_test_27";
      Port           : constant Positive := 18_823;
      Agent_Session  : LLM.Agent.Session;
      Event_Count    : Natural           := 0;
      Will_Retry_Pos : Natural           := No_Event_Index;
      Final_Text_Pos : Natural           := No_Event_Index;
      Summary_Text   : constant String   :=
        "## Goal" & ASCII.LF & "overflow retry event";
      Server_Stopped : Boolean           := False;
      Request_Count  : Natural           := 0;
      Home_Was_Set   : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home       : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key        : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url        : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      procedure On_Event (E : LLM.Events.Agent_Event'Class) is
      begin
         Event_Count := Event_Count + 1;

         if E in LLM.Events.Auto_Compaction_End_Event then
            declare
               Event : constant LLM.Events.Auto_Compaction_End_Event :=
                 LLM.Events.Auto_Compaction_End_Event (E);
            begin
               if Event.Will_Retry and then Will_Retry_Pos = No_Event_Index
               then
                  Will_Retry_Pos := Event_Count;
               end if;
            end;
         elsif E in LLM.Events.Message_Update_Event then
            declare
               Event : constant LLM.Events.Message_Update_Event :=
                 LLM.Events.Message_Update_Event (E);
            begin
               if Event.Kind = LLM.Events.Text_Delta
                 and then Final_Text_Pos = No_Event_Index
               then
                  Final_Text_Pos := Event_Count;
               end if;
            end;
         end if;
      end On_Event;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         Request_Count := Request_Count + 1;
         case Request_Count is
            when 1 =>
               Res.Status := 400;
               Append (Res.Body_Data, "prompt is too long");
            when 2 =>
               Res.Status := 200;
               Add_SSE_Header (Res);
               Append (Res.Body_Data, Text_SSE_Payload (Summary_Text, 8, 3));
            when others =>
               Res.Status := 200;
               Add_SSE_Header (Res);
               Append (Res.Body_Data, Text_SSE_Payload ("retry reply", 8, 3));
         end case;
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => True);
      Seed_Compaction_History (Agent_Session);

      Srv.Bind (Port);

      LLM.Agent.Run_Prompt
        (S        => Agent_Session,
         Prompt   => "Emit retry event",
         On_Event => On_Event'Access);

      Srv.Stop;
      Server_Stopped := True;

      Assert
        (Will_Retry_Pos /= No_Event_Index,
         "Overflow recovery should emit an Auto_Compaction_End"
         & " will-retry event");
      Assert
        (Final_Text_Pos /= No_Event_Index,
         "Successful retry should eventually emit streamed text");
      Assert
        (Will_Retry_Pos < Final_Text_Pos,
         "Will_Retry event should be emitted before the retried text"
         & " arrives");

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Overflow_Will_Retry_Event_Emitted;

   procedure Test_Compact_Produces_Summary_Message (T : in out Test) is
      pragma Unreferenced (T);

      Home           : constant String   := "/tmp/coyote_llm_agent_test_16";
      Port           : constant Positive := 18_801;
      Agent_Session  : LLM.Agent.Session;
      Summary_Text   : constant String   :=
        "## Goal" & ASCII.LF & "Verify compact creates a summary." & ASCII.LF
        & ASCII.LF & "## Constraints & Preferences" & ASCII.LF & "- (none)";
      Server_Stopped : Boolean           := False;
      Home_Was_Set   : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home       : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key        : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url        : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      procedure Ignore_Event (E : LLM.Events.Agent_Event'Class) is
         pragma Unreferenced (E);
      begin
         null;
      end Ignore_Event;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         Res.Status := 200;
         Add_SSE_Header (Res);
         Append (Res.Body_Data, Text_SSE_Payload (Summary_Text, 8, 3));
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
      Compact_OK : Boolean;
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => True);
      Seed_Compaction_History (Agent_Session);

      Srv.Bind (Port);

      LLM.Agent.Compact
        (S         => Agent_Session,
         On_Event  => Ignore_Event'Access,
         Succeeded => Compact_OK);

      Srv.Stop;
      Server_Stopped := True;

      Assert
        (LLM.Agent.Testing.History_Length (Agent_Session) = 3,
         "Compact should replace old history with summary plus kept tail");
      Assert
        (LLM.Agent.Testing.History_Element (Agent_Session, 0).Role
         = LLM.Types.Compaction_Summary,
         "First history message should be the synthetic summary");
      Assert
        (Assistant_Text (LLM.Agent.Testing.History_Element (Agent_Session, 0))
         = Summary_Text,
         "Summary text should be stored in the first history message");

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Compact_Produces_Summary_Message;

   procedure Test_Compact_Emits_Start_And_End_Events (T : in out Test) is
      pragma Unreferenced (T);

      Home           : constant String   := "/tmp/coyote_llm_agent_test_17";
      Port           : constant Positive := 18_802;
      Agent_Session  : LLM.Agent.Session;
      Events         : Recorded_Event_Vectors.Vector;
      End_Aborted    : Boolean           := True;
      Server_Stopped : Boolean           := False;
      Home_Was_Set   : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home       : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key        : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url        : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      procedure On_Event (E : LLM.Events.Agent_Event'Class) is
      begin
         Events.Append (To_Recorded_Event_Kind (E));
         if E in LLM.Events.Auto_Compaction_End_Event then
            End_Aborted := LLM.Events.Auto_Compaction_End_Event (E).Aborted;
         end if;
      end On_Event;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         Res.Status := 200;
         Add_SSE_Header (Res);
         Append
           (Res.Body_Data,
            Text_SSE_Payload ("## Goal" & ASCII.LF & "event test", 8, 3));
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
      Compact_OK : Boolean;
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => True);
      Seed_Compaction_History (Agent_Session);

      Srv.Bind (Port);

      LLM.Agent.Compact
        (S         => Agent_Session,
         On_Event  => On_Event'Access,
         Succeeded => Compact_OK);

      Srv.Stop;
      Server_Stopped := True;

      declare
         Start_Pos : constant Natural :=
           First_Event_Index (Events, Auto_Compaction_Start_Kind);
         End_Pos   : constant Natural :=
           First_Event_Index (Events, Auto_Compaction_End_Kind);
      begin
         Assert
           (Start_Pos /= No_Event_Index,
            "Compact should emit Auto_Compaction_Start_Event");
         Assert
           (End_Pos /= No_Event_Index,
            "Compact should emit Auto_Compaction_End_Event");
         Assert
           (Start_Pos < End_Pos,
            "Auto_Compaction_Start_Event should precede end event");
         Assert (not End_Aborted, "Successful compaction should not abort");
      end;

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Compact_Emits_Start_And_End_Events;

   procedure Test_Compact_Short_History_Aborts (T : in out Test) is
      pragma Unreferenced (T);

      Home            : constant String  := "/tmp/coyote_llm_agent_test_18";
      Agent_Session   : LLM.Agent.Session;
      Saw_End         : Boolean          := False;
      End_Aborted     : Boolean          := False;
      Original_Length : Ada.Containers.Count_Type;
      Original_Text   : Unbounded_String := Null_Unbounded_String;
      Home_Was_Set    : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home        : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set     : constant Boolean :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key         : constant String  :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");

      procedure On_Event (E : LLM.Events.Agent_Event'Class) is
      begin
         if E in LLM.Events.Auto_Compaction_End_Event then
            Saw_End     := True;
            End_Aborted := LLM.Events.Auto_Compaction_End_Event (E).Aborted;
         end if;
      end On_Event;
      Compact_OK : Boolean;
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => True);
      Append_Text_Message
        (LLM.Agent.Session_Id (Agent_Session),
         LLM.Types.User,
         "Only one message");
      LLM.Agent.Switch_Session
        (Agent_Session, LLM.Agent.Session_Id (Agent_Session));

      Original_Length := LLM.Agent.Testing.History_Length (Agent_Session);
      Original_Text   :=
        To_Unbounded_String
          (Assistant_Text
             (LLM.Agent.Testing.History_Element (Agent_Session, 0)));

      LLM.Agent.Compact
        (S         => Agent_Session,
         On_Event  => On_Event'Access,
         Succeeded => Compact_OK);

      Assert (Saw_End, "Short-history compaction should emit an end event");
      Assert (End_Aborted, "Short histories should abort compaction");
      Assert
        (LLM.Agent.Testing.History_Length (Agent_Session) = Original_Length,
         "Short-history abort should leave history unchanged");
      Assert
        (Assistant_Text (LLM.Agent.Testing.History_Element (Agent_Session, 0))
         = To_String (Original_Text),
         "Short-history abort should preserve the original message text");

      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Compact_Short_History_Aborts;

   procedure Test_Compact_Persists_Entry (T : in out Test) is
      pragma Unreferenced (T);

      Home           : constant String   := "/tmp/coyote_llm_agent_test_19";
      Port           : constant Positive := 18_803;
      Agent_Session  : LLM.Agent.Session;
      Messages       : LLM.Types.Message_Vectors.Vector;
      Server_Stopped : Boolean           := False;
      Home_Was_Set   : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home       : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key        : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url        : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      procedure Ignore_Event (E : LLM.Events.Agent_Event'Class) is
         pragma Unreferenced (E);
      begin
         null;
      end Ignore_Event;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         Res.Status := 200;
         Add_SSE_Header (Res);
         Append
           (Res.Body_Data,
            Text_SSE_Payload ("## Goal" & ASCII.LF & "persist", 8, 3));
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
      Compact_OK : Boolean;
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => True);
      Seed_Compaction_History (Agent_Session);

      Srv.Bind (Port);

      LLM.Agent.Compact
        (S         => Agent_Session,
         On_Event  => Ignore_Event'Access,
         Succeeded => Compact_OK);

      Srv.Stop;
      Server_Stopped := True;

      Messages :=
        LLM.Session_Store.Load_Messages (LLM.Agent.Session_Id (Agent_Session));
      Assert
        (not Messages.Is_Empty,
         "Compacted session should reload from disk with synthetic history");
      Assert
        (Messages.First_Element.Role = LLM.Types.Compaction_Summary,
         "Reloaded session should begin with Compaction_Summary");

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Compact_Persists_Entry;

   procedure Test_Auto_Compact_Fires_At_Threshold (T : in out Test) is
      pragma Unreferenced (T);

      Home : constant String   := "/tmp/coyote_llm_agent_test_21";
      Port                 : constant Positive := 18_805;
      Agent_Session        : LLM.Agent.Session;
      Saw_Compaction_Start : Boolean           := False;
      Compaction_Reason    : Unbounded_String  := Null_Unbounded_String;
      Summary_Text         : constant String   :=
        "## Goal" & ASCII.LF & "threshold compaction";
      Server_Stopped       : Boolean           := False;
      Home_Was_Set         : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home             : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set          : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key              : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set          : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url              : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      procedure On_Event (E : LLM.Events.Agent_Event'Class) is
      begin
         if E in LLM.Events.Auto_Compaction_Start_Event then
            Saw_Compaction_Start := True;
            Compaction_Reason    :=
              LLM.Events.Auto_Compaction_Start_Event (E).Reason;
         end if;
      end On_Event;

      Request_Count : aliased Natural := 0;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         Request_Count := Request_Count + 1;
         Res.Status    := 200;
         Add_SSE_Header (Res);
         if Request_Count = 1 then
            Append
              (Res.Body_Data,
               Tool_Call_SSE_Payload
                 ((1 =>
                     Tool_Call_Def
                       (Tool_Call_Id   => "call_threshold",
                        Tool_Name      => "shell",
                        Arguments_Json =>
                          "{""command"":""printf threshold-tool""}")),
                  Prompt_Tokens     => 120_000,
                  Completion_Tokens => 616));
         else
            Append (Res.Body_Data, Text_SSE_Payload (Summary_Text, 8, 3));
         end if;
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => False);

      Srv.Bind (Port);

      LLM.Agent.Run_Prompt
        (S        => Agent_Session,
         Prompt   => "Trigger threshold compaction",
         On_Event => On_Event'Access);

      Srv.Stop;
      Server_Stopped := True;

      Assert
        (Saw_Compaction_Start,
         "Threshold usage should emit Auto_Compaction_Start_Event");
      Assert
        (To_String (Compaction_Reason) = "threshold",
         "Auto-compaction reason should be threshold");
      Assert
        (LLM.Agent.Testing.History_Length (Agent_Session) >= 1,
         "Auto-compaction should leave a non-empty in-memory history");
      Assert
        (LLM.Agent.Testing.History_Element (Agent_Session, 0).Role
         = LLM.Types.Compaction_Summary,
         "Auto-compaction should prepend a Compaction_Summary message");
      Assert
        (Assistant_Text (LLM.Agent.Testing.History_Element (Agent_Session, 0))
         = Summary_Text,
         "Threshold compaction should store the returned summary text");

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Auto_Compact_Fires_At_Threshold;

   procedure Test_Auto_Compact_Does_Not_Fire_Below_Threshold (T : in out Test)
   is
      pragma Unreferenced (T);

      Home : constant String   := "/tmp/coyote_llm_agent_test_22";
      Capture_Path : constant String   := Home & "/threshold_request.json";
      Port                 : constant Positive := 18_806;
      Agent_Session        : LLM.Agent.Session;
      Saw_Compaction_Start : Boolean           := False;
      Server_Stopped       : Boolean           := False;
      Home_Was_Set         : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home             : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set          : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key              : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set          : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url              : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      procedure On_Event (E : LLM.Events.Agent_Event'Class) is
      begin
         if E in LLM.Events.Auto_Compaction_Start_Event then
            Saw_Compaction_Start := True;
         end if;
      end On_Event;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         File : Ada.Text_IO.File_Type;
      begin
         Ada.Text_IO.Create (File, Ada.Text_IO.Out_File, Capture_Path);
         Ada.Text_IO.Put (File, To_String (Req.Body_Data));
         Ada.Text_IO.Close (File);
         Res.Status := 200;
         Add_SSE_Header (Res);
         Append (Res.Body_Data, Text_SSE_Payload ("small reply", 16, 3));
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => True);

      Srv.Bind (Port);

      LLM.Agent.Run_Prompt
        (S        => Agent_Session,
         Prompt   => "Stay below the threshold",
         On_Event => On_Event'Access);

      Srv.Stop;
      Server_Stopped := True;

      Assert
        (not Saw_Compaction_Start,
         "Below-threshold usage should not emit auto-compaction events");
      Assert
        (LLM.Agent.Testing.History_Length (Agent_Session) = 2,
         "Below-threshold prompt should leave just user and assistant turns");
      Assert
        (LLM.Agent.Testing.History_Element (Agent_Session, 0).Role
         = LLM.Types.User,
         "Below-threshold history should remain un-compacted");

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Auto_Compact_Does_Not_Fire_Below_Threshold;

   procedure Test_Auto_Compact_Session_Persisted_After_Threshold
     (T : in out Test)
   is
      pragma Unreferenced (T);

      Home           : constant String   := "/tmp/coyote_llm_agent_test_23";
      Port           : constant Positive := 18_807;
      Agent_Session  : LLM.Agent.Session;
      Messages       : LLM.Types.Message_Vectors.Vector;
      Server_Stopped : Boolean           := False;
      Summary_Text   : constant String   :=
        "## Goal" & ASCII.LF & "persisted threshold";
      Home_Was_Set   : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home       : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key        : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url        : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      procedure On_Event (E : LLM.Events.Agent_Event'Class) is
         pragma Unreferenced (E);
      begin
         null;
      end On_Event;

      Request_Count : aliased Natural := 0;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         Request_Count := Request_Count + 1;
         Res.Status    := 200;
         Add_SSE_Header (Res);
         if Request_Count = 1 then
            Append
              (Res.Body_Data,
               Tool_Call_SSE_Payload
                 ((1 =>
                     Tool_Call_Def
                       (Tool_Call_Id   => "call_persist_threshold",
                        Tool_Name      => "shell",
                        Arguments_Json =>
                          "{""command"":""printf persisted-tool""}")),
                  Prompt_Tokens     => 120_000,
                  Completion_Tokens => 616));
         else
            Append (Res.Body_Data, Text_SSE_Payload (Summary_Text, 8, 3));
         end if;
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => False);

      Srv.Bind (Port);

      LLM.Agent.Run_Prompt
        (S        => Agent_Session,
         Prompt   => "Persist threshold compaction",
         On_Event => On_Event'Access);

      Srv.Stop;
      Server_Stopped := True;

      Messages :=
        LLM.Session_Store.Load_Messages (LLM.Agent.Session_Id (Agent_Session));
      Assert
        (not Messages.Is_Empty,
         "Threshold compaction should leave a reloadable session history");
      Assert
        (Messages.First_Element.Role = LLM.Types.Compaction_Summary,
         "Reloaded threshold-compacted session should start with summary");

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Auto_Compact_Session_Persisted_After_Threshold;

   procedure Test_Set_Compact_Settings_Disabled (T : in out Test) is
      pragma Unreferenced (T);

      Home : constant String   := "/tmp/coyote_llm_agent_test_24";
      Port                 : constant Positive := 18_808;
      Agent_Session        : LLM.Agent.Session;
      Saw_Compaction_Start : Boolean           := False;
      Server_Stopped       : Boolean           := False;
      Home_Was_Set         : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home             : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set          : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key              : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set          : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url              : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      procedure On_Event (E : LLM.Events.Agent_Event'Class) is
      begin
         if E in LLM.Events.Auto_Compaction_Start_Event then
            Saw_Compaction_Start := True;
         end if;
      end On_Event;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         Res.Status := 200;
         Add_SSE_Header (Res);
         Append
           (Res.Body_Data,
            Text_SSE_Payload ("disabled compact reply", 120_000, 616));
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => True);
      LLM.Agent.Set_Compact_Settings
        (Agent_Session,
        (Enabled               => False,
          Threshold_Percent       =>
            LLM.Compaction.Default_Compact_Settings.Threshold_Percent,
          Keep_Recent_Tokens   =>
            LLM.Compaction.Default_Compact_Settings.Keep_Recent_Tokens,
          Consecutive_Failures => 0,
          Tripped              => False));

      Srv.Bind (Port);

      LLM.Agent.Run_Prompt
        (S        => Agent_Session,
         Prompt   => "Trigger threshold but compaction is disabled",
         On_Event => On_Event'Access);

      Srv.Stop;
      Server_Stopped := True;

      Assert
        (not Saw_Compaction_Start,
         "Compaction should not fire when disabled via Set_Compact_Settings");
      Assert
        (LLM.Agent.Testing.History_Length (Agent_Session) = 2,
         "History should contain only user and assistant turns");
      Assert
        (LLM.Agent.Testing.History_Element (Agent_Session, 0).Role
         /= LLM.Types.Compaction_Summary,
         "Disabled compaction should not prepend a Compaction_Summary"
         & " message");

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Set_Compact_Settings_Disabled;

   procedure Test_Compact_Then_Resume (T : in out Test) is
      pragma Unreferenced (T);

      Home           : constant String   := "/tmp/coyote_llm_agent_test_20";
      Port           : constant Positive := 18_804;
      Agent_Session  : LLM.Agent.Session;
      Session_UUID   : Unbounded_String  := Null_Unbounded_String;
      Server_Stopped : Boolean           := False;
      Home_Was_Set   : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home       : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key        : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url        : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      procedure Ignore_Event (E : LLM.Events.Agent_Event'Class) is
         pragma Unreferenced (E);
      begin
         null;
      end Ignore_Event;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         Res.Status := 200;
         Add_SSE_Header (Res);
         Append
           (Res.Body_Data,
            Text_SSE_Payload ("## Goal" & ASCII.LF & "resume", 8, 3));
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
      Compact_OK : Boolean;
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => True);
      Seed_Compaction_History (Agent_Session);
      Session_UUID :=
        To_Unbounded_String (LLM.Agent.Session_Id (Agent_Session));

      Srv.Bind (Port);

      LLM.Agent.Compact
        (S         => Agent_Session,
         On_Event  => Ignore_Event'Access,
         Succeeded => Compact_OK);

      Srv.Stop;
      Server_Stopped := True;

      LLM.Agent.Switch_Session (Agent_Session, To_String (Session_UUID));
      Assert
        (LLM.Agent.Testing.History_Length (Agent_Session) >= 1,
         "Switch_Session should reload compacted history");
      Assert
        (LLM.Agent.Testing.History_Element (Agent_Session, 0).Role
         = LLM.Types.Compaction_Summary,
         "Reloaded in-memory history should start with Compaction_Summary");

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Compact_Then_Resume;

   procedure Test_Compact_Live_Summarises_Conversation (T : in out Test) is
      pragma Unreferenced (T);

      Guard_Name    : constant String := "COYOTE_TEST_LIVE";
      Auth_Path     : constant String :=
        Ada.Environment_Variables.Value ("HOME", "") & "/.coyote/auth.json";
      Agent_Session : LLM.Agent.Session;

      procedure Ignore_Event (E : LLM.Events.Agent_Event'Class) is
         pragma Unreferenced (E);
      begin
         null;
      end Ignore_Event;
      Compact_OK : Boolean;
   begin
      if Ada.Environment_Variables.Value (Guard_Name, "") /= "1" then
         return;
      end if;

      if not Ada.Directories.Exists (Auth_Path) then
         Ada.Text_IO.Put_Line
           ("[SKIP] GitHub Copilot live compaction test requires "
            & Auth_Path);
         return;
      end if;

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "github-copilot/claude-sonnet-4.6",
         No_Tools   => True);

      LLM.Agent.Run_Prompt
        (S        => Agent_Session,
         Prompt   =>
           "We are testing live context compaction. Please note that the"
           & " goal is to verify the summary format.",
         On_Event => Ignore_Event'Access);

      LLM.Agent.Run_Prompt
        (S        => Agent_Session,
         Prompt   =>
           "Constraint: keep the summary concise and preserve exact phrases"
           & " when possible.",
         On_Event => Ignore_Event'Access);

      LLM.Agent.Compact
        (S         => Agent_Session,
         On_Event  => Ignore_Event'Access,
         Succeeded => Compact_OK);

      Assert
        (LLM.Agent.Testing.History_Length (Agent_Session) >= 1,
         "Live compaction should leave a non-empty history");
      Assert
        (LLM.Agent.Testing.History_Element (Agent_Session, 0).Role
         = LLM.Types.Compaction_Summary,
         "Live compaction should prepend a Compaction_Summary message");
      declare
         Summary : constant String :=
           Assistant_Text
             (LLM.Agent.Testing.History_Element (Agent_Session, 0));
      begin
         Assert
           (Summary'Length > 0,
            "Live compaction summary text should not be empty");
         Assert
           (Ada.Strings.Fixed.Index (Summary, "## Goal") > 0,
            "Live compaction summary should contain the required heading");
      end;
   end Test_Compact_Live_Summarises_Conversation;

   --  ── Test_Tool_Result_Has_Stats_Footer ────────────────────────────────
   --
   --  After a single tool call the persisted tool result text should end
   --  with a [coyote: turn=...in/...out session=...in/...out...] footer.

   procedure Test_Tool_Result_Has_Stats_Footer (T : in out Test) is
      pragma Unreferenced (T);

      Home           : constant String   := "/tmp/coyote_llm_agent_footer_1";
      Port           : constant Positive := 18_860;
      Agent_Session  : LLM.Agent.Session;
      Messages       : LLM.Types.Message_Vectors.Vector;
      Server_Stopped : Boolean           := False;
      Home_Was_Set   : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home       : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key        : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url        : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      procedure Ignore_Event (E : LLM.Events.Agent_Event'Class) is
         pragma Unreferenced (E);
      begin
         null;
      end Ignore_Event;

      Request_Count : aliased Natural := 0;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         Request_Count := Request_Count + 1;
         Res.Status    := 200;
         Add_SSE_Header (Res);

         if Request_Count = 1 then
            Append
              (Res.Body_Data,
               Tool_Call_SSE_Payload
                 ((1 =>
                     Tool_Call_Def
                       (Tool_Call_Id   => "call_footer_1",
                        Tool_Name      => "shell",
                        Arguments_Json => "{""command"":""echo footer-ok""}")),
                  Prompt_Tokens     => 50,
                  Completion_Tokens => 20));
         else
            Append (Res.Body_Data, Text_SSE_Payload ("Done", 10, 5));
         end if;
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_Minimal_OpenRouter_Cache (Home, "openai/gpt-4o-mini");
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => False);

      Srv.Bind (Port);

      LLM.Agent.Run_Prompt
        (S        => Agent_Session,
         Prompt   => "Use a tool",
         On_Event => Ignore_Event'Access);

      Srv.Stop;
      Server_Stopped := True;

      Messages :=
        LLM.Session_Store.Load_Messages (LLM.Agent.Session_Id (Agent_Session));

      --  Messages: user, assistant tool call, tool result, assistant reply.
      Assert (Messages.Length = 4, "Footer test: expected 4 messages");
      Assert
        (Messages.Element (2).Role = LLM.Types.Tool_Result,
         "Footer test: third message should be the tool result");

      declare
         Result_Text : constant String :=
           To_String (Messages.Element (2).Content.Element (0).Result_Text);
      begin
         Assert
           (Ada.Strings.Fixed.Index (Result_Text, "footer-ok") > 0,
            "Footer test: tool output should be present in result text");
         Assert
           (Ada.Strings.Fixed.Index (Result_Text, "[coyote: turn=") > 0,
            "Footer test: stats footer should be present in result text");
         Assert
           (Ada.Strings.Fixed.Index (Result_Text, "in/") > 0,
            "Footer test: in/ token separator should be in footer");
         Assert
           (Ada.Strings.Fixed.Index (Result_Text, "out") > 0,
            "Footer test: out token label should be in footer");
         Assert
           (Ada.Strings.Fixed.Index (Result_Text, "session=") > 0,
            "Footer test: session= field should be in footer");
         Assert
           (Ada.Strings.Fixed.Index (Result_Text, "50in/20out") > 0
            or else Ada.Strings.Fixed.Index (Result_Text, "turn=50in") > 0,
            "Footer test: turn token counts should reflect SSE payload");
      end;

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Tool_Result_Has_Stats_Footer;

   --  ── Test_Stats_Footer_Only_On_Last_Tool_In_Batch ─────────────────────
   --
   --  In a two-tool batch only the last tool result should carry the stats
   --  footer; the first should contain only its raw tool output.

   procedure Test_Stats_Footer_Only_On_Last_Tool_In_Batch (T : in out Test) is
      pragma Unreferenced (T);

      Home           : constant String   := "/tmp/coyote_llm_agent_footer_2";
      Port           : constant Positive := 18_861;
      Agent_Session  : LLM.Agent.Session;
      Messages       : LLM.Types.Message_Vectors.Vector;
      Server_Stopped : Boolean           := False;
      Home_Was_Set   : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home       : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key        : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url        : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      procedure Ignore_Event (E : LLM.Events.Agent_Event'Class) is
         pragma Unreferenced (E);
      begin
         null;
      end Ignore_Event;

      Request_Count : aliased Natural := 0;

      Two_Tool_SSE : constant String := Tool_Call_SSE_Payload
          ((1 =>
              Tool_Call_Def
                (Tool_Call_Id   => "call_f1",
                 Tool_Name      => "shell",
                 Arguments_Json => "{""command"":""printf first-ok""}"),
            2 =>
              Tool_Call_Def
                (Tool_Call_Id   => "call_f2",
                 Tool_Name      => "shell",
                 Arguments_Json => "{""command"":""printf second-ok""}")),
           Prompt_Tokens     => 30,
           Completion_Tokens => 10);

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         Request_Count := Request_Count + 1;
         Res.Status    := 200;
         Add_SSE_Header (Res);

         if Request_Count = 1 then
            Append (Res.Body_Data, Two_Tool_SSE);
         else
            Append (Res.Body_Data, Text_SSE_Payload ("All done", 12, 4));
         end if;
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_Minimal_OpenRouter_Cache (Home, "openai/gpt-4o-mini");
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => False);

      Srv.Bind (Port);

      LLM.Agent.Run_Prompt
        (S        => Agent_Session,
         Prompt   => "Use two tools",
         On_Event => Ignore_Event'Access);

      Srv.Stop;
      Server_Stopped := True;

      Messages :=
        LLM.Session_Store.Load_Messages (LLM.Agent.Session_Id (Agent_Session));

      --  Messages: user, assistant tool batch, first result,
      --  second result, assistant reply.
      Assert
        (Messages.Length = 5, "Two-tool footer test: expected 5 messages");

      declare
         First_Result  : constant String :=
           To_String (Messages.Element (2).Content.Element (0).Result_Text);
         Second_Result : constant String :=
           To_String (Messages.Element (3).Content.Element (0).Result_Text);
      begin
         Assert
           (Ada.Strings.Fixed.Index (First_Result, "first-ok") > 0,
            "Two-tool footer: first tool output should be present");
         Assert
           (Ada.Strings.Fixed.Index (First_Result, "[coyote:") = 0,
            "Two-tool footer: first tool result should NOT have the footer");
         Assert
           (Ada.Strings.Fixed.Index (Second_Result, "second-ok") > 0,
            "Two-tool footer: second tool output should be present");
         Assert
           (Ada.Strings.Fixed.Index (Second_Result, "[coyote: turn=") > 0,
            "Two-tool footer: second (last) result should have the footer");
      end;

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Stats_Footer_Only_On_Last_Tool_In_Batch;

   --  ── Test_Image_Tool_Result_No_Footer ──────────────────────────────
   --
   --  Image tool results are base64 blobs and must NOT have the stats
   --  footer appended; the footer would corrupt the base64 and break image
   --  decoding.

   procedure Test_Image_Tool_Result_No_Footer (T : in out Test) is
      pragma Unreferenced (T);

      Home           : constant String   := "/tmp/coyote_llm_agent_footer_3";
      Port           : constant Positive := 18_862;
      Agent_Session  : LLM.Agent.Session;
      Messages       : LLM.Types.Message_Vectors.Vector;
      Server_Stopped : Boolean           := False;
      Home_Was_Set   : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home       : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key        : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url        : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      procedure Ignore_Event (E : LLM.Events.Agent_Event'Class) is
         pragma Unreferenced (E);
      begin
         null;
      end Ignore_Event;

      Request_Count : aliased Natural := 0;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         Request_Count := Request_Count + 1;
         Res.Status    := 200;
         Add_SSE_Header (Res);

         if Request_Count = 1 then
            Append
              (Res.Body_Data,
               Tool_Call_SSE_Payload
                 ((1 =>
                     Tool_Call_Def
                       (Tool_Call_Id   => "call_footer_3",
                        Tool_Name      => "shell",
                        Arguments_Json =>
                          "{""command"":""printf 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=' | base64 -d"",""media_type"":""image/png""}")),
                  Prompt_Tokens     => 50,
                  Completion_Tokens => 20));
         else
            Append (Res.Body_Data, Text_SSE_Payload ("Done", 10, 5));
         end if;
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_Minimal_OpenRouter_Cache (Home, "openai/gpt-4o-mini");
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => False);

      Srv.Bind (Port);

      LLM.Agent.Run_Prompt
        (S        => Agent_Session,
         Prompt   => "Use a tool",
         On_Event => Ignore_Event'Access);

      Srv.Stop;
      Server_Stopped := True;

      Messages :=
        LLM.Session_Store.Load_Messages (LLM.Agent.Session_Id (Agent_Session));

      --  Messages: user, assistant tool call, tool result, assistant reply.
      Assert (Messages.Length = 4, "Footer test: expected 4 messages");
      Assert
        (Messages.Element (2).Role = LLM.Types.Tool_Result,
         "Footer test: third message should be the tool result");

      declare
         Block : LLM.Types.Content_Block :=
           Messages.Element (2).Content.Element (0);
      begin
         Assert
           (Ada.Strings.Unbounded.Length (Block.Media_Type) > 0,
            "Image tool result should have non-empty Media_Type");
         Assert
           (Ada.Strings.Fixed.Index
              (Ada.Strings.Unbounded.To_String (Block.Result_Text),
               "[coyote: turn=")
            = 0,
            "Stats footer must not be appended to base64 image data");
      end;

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Image_Tool_Result_No_Footer;

   --  ── Pause_Flag agent integration tests ───────────────────────────────

   procedure Test_Pause_Fires_At_Turn_Boundary (T : in out Test) is
      pragma Unreferenced (T);

      Home           : constant String   := "/tmp/coyote_llm_agent_pause_1";
      Port           : constant Positive := 18_870;
      Agent_Session  : LLM.Agent.Session;
      Server_Stopped : Boolean           := False;
      Home_Was_Set   : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home       : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key        : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url        : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      protected State is
         procedure Note_Paused;
         procedure Note_Resumed;
         procedure Note_End (Was_Aborted : Boolean);
         procedure Note_Error;
         function Saw_Paused return Boolean;
         function Saw_Resumed return Boolean;
         function Saw_End return Boolean;
         function Was_Aborted return Boolean;
         function Had_Error return Boolean;
      private
         P_Paused  : Boolean := False;
         P_Resumed : Boolean := False;
         P_End     : Boolean := False;
         P_Aborted : Boolean := False;
         P_Error   : Boolean := False;
      end State;

      protected body State is
         procedure Note_Paused is
         begin
            P_Paused := True;
         end Note_Paused;
         procedure Note_Resumed is
         begin
            P_Resumed := True;
         end Note_Resumed;
         procedure Note_End (Was_Aborted : Boolean) is
         begin
            P_End     := True;
            P_Aborted := Was_Aborted;
         end Note_End;
         procedure Note_Error is
         begin
            P_Error := True;
         end Note_Error;
         function Saw_Paused return Boolean is (P_Paused);
         function Saw_Resumed return Boolean is (P_Resumed);
         function Saw_End return Boolean is (P_End);
         function Was_Aborted return Boolean is (P_Aborted);
         function Had_Error return Boolean is (P_Error);
      end State;

      procedure On_Event (E : LLM.Events.Agent_Event'Class) is
      begin
         if E in LLM.Events.Agent_Paused_Event then
            State.Note_Paused;
         elsif E in LLM.Events.Agent_Resumed_Event then
            State.Note_Resumed;
         elsif E in LLM.Events.Agent_End_Event then
            State.Note_End (LLM.Events.Agent_End_Event (E).Was_Aborted);
         end if;
      end On_Event;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         Res.Status := 200;
         Add_SSE_Header (Res);
         Append (Res.Body_Data, Text_SSE_Payload ("Resumed and done", 10, 5));
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => True);

      --  Arm the pause before the loop starts: it will fire at the first
      --  iteration boundary, before any LLM call is made.
      LLM.Agent.Request_Pause (Agent_Session);

      Srv.Bind (Port);

      declare
         task Runner;

         task body Runner is
         begin
            LLM.Agent.Run_Prompt
              (S        => Agent_Session,
               Prompt   => "Pause then continue",
               On_Event => On_Event'Access);
         exception
            when others =>
               State.Note_Error;
         end Runner;
      begin
         --  Wait up to 5 s for the loop to pause.
         for I in 1 .. 100 loop
            exit when State.Saw_Paused;
            delay 0.05;
         end loop;

         Assert
           (State.Saw_Paused,
            "Agent_Paused_Event should be received within 5 s");
         Assert
           (not State.Saw_Resumed,
            "Agent_Resumed_Event should not fire before Resume");

         LLM.Agent.Resume (Agent_Session);

         --  Wait for the runner to finish.
         for I in 1 .. 200 loop
            exit when Runner'Terminated;
            delay 0.05;
         end loop;

         Assert
           (Runner'Terminated, "Runner must finish after Resume within 10 s");
      end;

      Srv.Stop;
      Server_Stopped := True;

      Assert (not State.Had_Error, "Run_Prompt task should not raise");
      Assert
        (State.Saw_Resumed,
         "Agent_Resumed_Event should be received after Resume");
      Assert (State.Saw_End, "Agent_End_Event should be received");
      Assert
        (not State.Was_Aborted, "Run should complete normally (not aborted)");

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Pause_Fires_At_Turn_Boundary;

   procedure Test_Stop_While_Paused (T : in out Test) is
      pragma Unreferenced (T);

      Home           : constant String   := "/tmp/coyote_llm_agent_pause_2";
      Port           : constant Positive := 18_871;
      Agent_Session  : LLM.Agent.Session;
      Server_Stopped : Boolean           := False;
      Home_Was_Set   : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home       : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key        : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url        : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");

      protected State is
         procedure Note_Paused;
         procedure Note_End (Was_Aborted : Boolean);
         procedure Note_Error;
         function Saw_Paused return Boolean;
         function Saw_End return Boolean;
         function Was_Aborted return Boolean;
         function Had_Error return Boolean;
      private
         P_Paused  : Boolean := False;
         P_End     : Boolean := False;
         P_Aborted : Boolean := False;
         P_Error   : Boolean := False;
      end State;

      protected body State is
         procedure Note_Paused is
         begin
            P_Paused := True;
         end Note_Paused;
         procedure Note_End (Was_Aborted : Boolean) is
         begin
            P_End     := True;
            P_Aborted := Was_Aborted;
         end Note_End;
         procedure Note_Error is
         begin
            P_Error := True;
         end Note_Error;
         function Saw_Paused return Boolean is (P_Paused);
         function Saw_End return Boolean is (P_End);
         function Was_Aborted return Boolean is (P_Aborted);
         function Had_Error return Boolean is (P_Error);
      end State;

      procedure On_Event (E : LLM.Events.Agent_Event'Class) is
      begin
         if E in LLM.Events.Agent_Paused_Event then
            State.Note_Paused;
         elsif E in LLM.Events.Agent_End_Event then
            State.Note_End (LLM.Events.Agent_End_Event (E).Was_Aborted);
         end if;
      end On_Event;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         pragma Unreferenced (Req);
      begin
         --  Should never be reached: the loop aborts before calling the
         --  provider.  Return a valid response anyway for robustness.
         Res.Status := 200;
         Add_SSE_Header (Res);
         Append (Res.Body_Data, Text_SSE_Payload ("Unexpected", 1, 1));
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_OpenRouter_Cache (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OPENROUTER_API_KEY", "test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OPENROUTER_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/openai/gpt-4o-mini",
         No_Tools   => True);

      LLM.Agent.Request_Pause (Agent_Session);

      Srv.Bind (Port);

      declare
         task Runner;

         task body Runner is
         begin
            LLM.Agent.Run_Prompt
              (S        => Agent_Session,
               Prompt   => "Stop while paused",
               On_Event => On_Event'Access);
         exception
            when others =>
               State.Note_Error;
         end Runner;
      begin
         --  Wait for the pause to fire.
         for I in 1 .. 100 loop
            exit when State.Saw_Paused;
            delay 0.05;
         end loop;

         Assert
           (State.Saw_Paused,
            "Agent_Paused_Event should be received within 5 s");

         --  Abort while paused: should unblock the loop and exit.
         LLM.Agent.Request_Abort (Agent_Session);

         for I in 1 .. 200 loop
            exit when Runner'Terminated;
            delay 0.05;
         end loop;

         Assert
           (Runner'Terminated,
            "Runner must terminate after Abort while paused within 10 s");
      end;

      Srv.Stop;
      Server_Stopped := True;

      Assert (not State.Had_Error, "Run_Prompt task should not raise");
      Assert (State.Saw_End, "Agent_End_Event should be received");
      Assert
        (State.Was_Aborted, "Agent_End_Event should report Was_Aborted=True");

      Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OPENROUTER_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OPENROUTER_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Stop_While_Paused;

   --  ── Thinking resolution ───────────────────────────────────────────────

   procedure Test_Thinking_Canonical_Images (T : in out Test) is
      pragma Unreferenced (T);
      use type LLM.Providers.Thinking_Level;
   begin
      Assert
        (LLM.Agent.Thinking_Image (LLM.Providers.Off) = "off",
         "Off should render as off");
      Assert
        (LLM.Agent.Thinking_Image (LLM.Providers.Minimal) = "minimal",
         "Minimal should render as minimal");
      Assert
        (LLM.Agent.Thinking_Image (LLM.Providers.Low) = "low",
         "Low should render as low");
      Assert
        (LLM.Agent.Thinking_Image (LLM.Providers.Medium) = "medium",
         "Medium should render as medium");
      Assert
        (LLM.Agent.Thinking_Image (LLM.Providers.High) = "high",
         "High should render as high");
      Assert
        (LLM.Agent.Thinking_Image (LLM.Providers.X_High) = "xhigh",
         "X_High should render as xhigh");

      Assert
        (LLM.Agent.Thinking_From_String ("OFF") = LLM.Providers.Off,
         "parse should accept case-insensitive off");
      Assert
        (LLM.Agent.Thinking_From_String ("minimal")
         = LLM.Providers.Minimal,
         "parse should accept minimal");
      Assert
        (LLM.Agent.Thinking_From_String ("xhigh")
         = LLM.Providers.X_High,
         "parse should accept xhigh");
      Assert
        (LLM.Agent.Thinking_From_String ("x_high")
         = LLM.Providers.X_High,
         "parse should accept x_high");
      Assert
        (LLM.Agent.Thinking_From_String ("unsupported")
         = LLM.Providers.Off,
         "unknown images should parse as Off");
      Assert
        (LLM.Agent.Thinking_From_String ("") = LLM.Providers.Off,
         "empty images should parse as Off");
   end Test_Thinking_Canonical_Images;

   procedure Test_Effective_Subagent_Thinking_Resolution
     (T : in out Test)
   is
      pragma Unreferenced (T);

      Home : constant String :=
        "/tmp/coyote_llm_agent_subagent_thinking_resolution";
      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home : constant String :=
        Ada.Environment_Variables.Value ("HOME", "");
      Env_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists
          ("COYOTE_SUBAGENT_THINKING_LEVEL");
      Old_Env : constant String :=
        Ada.Environment_Variables.Value
          ("COYOTE_SUBAGENT_THINKING_LEVEL", "");
   begin
      Prepare_Test_Home (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Clear
        ("COYOTE_SUBAGENT_THINKING_LEVEL");

      Write_Settings_File
        (Home              => Home,
         Default_Thinking  => "low",
         Subagent_Thinking => "medium");
      Assert
        (LLM.Agent.Effective_Subagent_Thinking ("high") = "medium",
         "settings subagent default should outrank the parent");

      Ada.Environment_Variables.Set
        ("COYOTE_SUBAGENT_THINKING_LEVEL", "xhigh");
      Assert
        (LLM.Agent.Effective_Subagent_Thinking ("low") = "xhigh",
         "subagent environment override should outrank settings");

      Ada.Environment_Variables.Set
        ("COYOTE_SUBAGENT_THINKING_LEVEL", "OFF");
      Assert
        (LLM.Agent.Effective_Subagent_Thinking ("high") = "off",
         "an explicit Off environment override should be honoured");

      Ada.Environment_Variables.Set
        ("COYOTE_SUBAGENT_THINKING_LEVEL", "bogus");
      Assert
        (LLM.Agent.Effective_Subagent_Thinking ("high") = "medium",
         "an invalid environment override should fall through");

      Ada.Environment_Variables.Clear
        ("COYOTE_SUBAGENT_THINKING_LEVEL");
      Write_Settings_File
        (Home              => Home,
         Default_Thinking  => "low",
         Subagent_Thinking => "bogus");
      Assert
        (LLM.Agent.Effective_Subagent_Thinking ("XHIGH") = "xhigh",
         "an invalid settings default should fall through to the parent");

      Write_Settings_File
        (Home             => Home,
         Default_Thinking => "high");
      Assert
        (LLM.Agent.Effective_Subagent_Thinking ("") = "off",
         "the ordinary default thinking should not seed subagents");
      Assert
        (LLM.Agent.Effective_Subagent_Thinking ("bogus") = "off",
         "an invalid parent with no other source should resolve to off");

      Restore_Env
        ("COYOTE_SUBAGENT_THINKING_LEVEL", Env_Was_Set, Old_Env);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         Restore_Env
           ("COYOTE_SUBAGENT_THINKING_LEVEL", Env_Was_Set, Old_Env);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Effective_Subagent_Thinking_Resolution;

   procedure Test_Create_Thinking_Resolution (T : in out Test) is
      pragma Unreferenced (T);

      Home : constant String :=
        "/tmp/coyote_llm_agent_create_thinking";
      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home : constant String :=
        Ada.Environment_Variables.Value ("HOME", "");
      Think_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_THINKING_LEVEL");
      Old_Think : constant String :=
        Ada.Environment_Variables.Value ("COYOTE_THINKING_LEVEL", "");
      Sub_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists
          ("COYOTE_SUBAGENT_THINKING_LEVEL");
      Old_Sub : constant String :=
        Ada.Environment_Variables.Value
          ("COYOTE_SUBAGENT_THINKING_LEVEL", "");
      Refresh_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists
          ("COYOTE_TEST_NO_CATALOGUE_REFRESH");
      Old_Refresh : constant String :=
        Ada.Environment_Variables.Value
          ("COYOTE_TEST_NO_CATALOGUE_REFRESH", "");
      No_Session_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_NO_SESSION");
      Old_No_Session : constant String :=
        Ada.Environment_Variables.Value ("COYOTE_NO_SESSION", "");

      procedure Create_And_Expect
        (Expected    : String;
         As_Subagent : Boolean)
      is
         S : LLM.Agent.Session;
      begin
         LLM.Agent.Create
           (S          => S,
            Model_Spec => "openrouter/test/default-model",
            No_Tools   => True,
            Subagent   => As_Subagent);
         Assert
           (LLM.Agent.Current_Thinking (S) = Expected,
            "expected " & Expected & ", got "
            & LLM.Agent.Current_Thinking (S));
      end Create_And_Expect;
   begin
      Prepare_Test_Home (Home);
      Write_Settings_File
        (Home             => Home,
         Default_Provider => "openrouter",
         Default_Model    => "test/default-model",
         Default_Thinking => "low");
      Write_OpenRouter_Models_File (Home, "settings-key");
      Write_Minimal_OpenRouter_Cache
        (Home => Home, Model_Id => "test/default-model");

      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set
        ("COYOTE_TEST_NO_CATALOGUE_REFRESH", "1");
      Ada.Environment_Variables.Clear ("COYOTE_NO_SESSION");
      Ada.Environment_Variables.Clear
        ("COYOTE_SUBAGENT_THINKING_LEVEL");
      Ada.Environment_Variables.Set ("COYOTE_THINKING_LEVEL", "high");

      Create_And_Expect ("low", False);

      Create_And_Expect ("high", True);

      Write_Settings_File
        (Home              => Home,
         Default_Provider  => "openrouter",
         Default_Model     => "test/default-model",
         Default_Thinking  => "low",
         Subagent_Thinking => "medium");
      Create_And_Expect ("medium", True);

      Ada.Environment_Variables.Set
        ("COYOTE_SUBAGENT_THINKING_LEVEL", "xhigh");
      Create_And_Expect ("xhigh", True);

      Ada.Environment_Variables.Set
        ("COYOTE_SUBAGENT_THINKING_LEVEL", "off");
      Create_And_Expect ("off", True);

      Ada.Environment_Variables.Set
        ("COYOTE_SUBAGENT_THINKING_LEVEL", "bogus");
      Create_And_Expect ("medium", True);

      Ada.Environment_Variables.Clear
        ("COYOTE_SUBAGENT_THINKING_LEVEL");
      Ada.Environment_Variables.Clear ("COYOTE_THINKING_LEVEL");
      Write_Settings_File
        (Home             => Home,
         Default_Provider => "openrouter",
         Default_Model    => "test/default-model",
         Default_Thinking => "bogus");
      Create_And_Expect ("off", True);
      Create_And_Expect ("off", False);

      Restore_Env ("COYOTE_NO_SESSION", No_Session_Was_Set, Old_No_Session);
      Restore_Env
        ("COYOTE_TEST_NO_CATALOGUE_REFRESH", Refresh_Was_Set, Old_Refresh);
      Restore_Env
        ("COYOTE_SUBAGENT_THINKING_LEVEL", Sub_Was_Set, Old_Sub);
      Restore_Env ("COYOTE_THINKING_LEVEL", Think_Was_Set, Old_Think);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         Restore_Env ("COYOTE_NO_SESSION", No_Session_Was_Set, Old_No_Session);
         Restore_Env
           ("COYOTE_TEST_NO_CATALOGUE_REFRESH", Refresh_Was_Set, Old_Refresh);
         Restore_Env
           ("COYOTE_SUBAGENT_THINKING_LEVEL", Sub_Was_Set, Old_Sub);
         Restore_Env ("COYOTE_THINKING_LEVEL", Think_Was_Set, Old_Think);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Create_Thinking_Resolution;

   procedure Test_Create_Records_Resolved_Thinking_In_Header
     (T : in out Test)
   is
      pragma Unreferenced (T);

      Home : constant String :=
        "/tmp/coyote_llm_agent_create_thinking_header";
      Root_Session : LLM.Agent.Session;
      Child_Session : LLM.Agent.Session;
      Inherited_Session : LLM.Agent.Session;
      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home : constant String :=
        Ada.Environment_Variables.Value ("HOME", "");
      Think_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_THINKING_LEVEL");
      Old_Think : constant String :=
        Ada.Environment_Variables.Value ("COYOTE_THINKING_LEVEL", "");
      Sub_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists
          ("COYOTE_SUBAGENT_THINKING_LEVEL");
      Old_Sub : constant String :=
        Ada.Environment_Variables.Value
          ("COYOTE_SUBAGENT_THINKING_LEVEL", "");
      Refresh_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists
          ("COYOTE_TEST_NO_CATALOGUE_REFRESH");
      Old_Refresh : constant String :=
        Ada.Environment_Variables.Value
          ("COYOTE_TEST_NO_CATALOGUE_REFRESH", "");
      No_Session_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_NO_SESSION");
      Old_No_Session : constant String :=
        Ada.Environment_Variables.Value ("COYOTE_NO_SESSION", "");

      function Header_Thinking (Session_Id : String) return String is
         Parsed : constant GNATCOLL.JSON.Read_Result :=
           GNATCOLL.JSON.Read
             (First_Line
                (LLM.Session_Store.Session_File_Path (Session_Id)));
         Header : constant GNATCOLL.JSON.JSON_Value := Parsed.Value;
      begin
         if not Parsed.Success
           or else not Header.Has_Field ("thinkingLevel")
         then
            return "";
         end if;

         return Header.Get ("thinkingLevel").Get;
      end Header_Thinking;
   begin
      Prepare_Test_Home (Home);
      Write_Settings_File
        (Home             => Home,
         Default_Provider => "openrouter",
         Default_Model    => "test/default-model",
         Default_Thinking => "low");
      Write_OpenRouter_Models_File (Home, "settings-key");
      Write_Minimal_OpenRouter_Cache
        (Home => Home, Model_Id => "test/default-model");

      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set
        ("COYOTE_TEST_NO_CATALOGUE_REFRESH", "1");
      Ada.Environment_Variables.Clear ("COYOTE_NO_SESSION");
      Ada.Environment_Variables.Clear
        ("COYOTE_SUBAGENT_THINKING_LEVEL");
      Ada.Environment_Variables.Set ("COYOTE_THINKING_LEVEL", "high");

      LLM.Agent.Create
        (S          => Root_Session,
         Model_Spec => "openrouter/test/default-model",
         No_Tools   => True);
      Assert
        (LLM.Agent.Current_Thinking (Root_Session) = "low",
         "non-subagent Create should use the settings thinking level");
      Assert
        (Header_Thinking (LLM.Agent.Session_Id (Root_Session)) = "low",
         "header should record the resolved non-subagent level, not the"
         & " inherited environment");

      Write_Settings_File
        (Home              => Home,
         Default_Provider  => "openrouter",
         Default_Model     => "test/default-model",
         Default_Thinking  => "low",
         Subagent_Thinking => "minimal");
      Ada.Environment_Variables.Set
        ("COYOTE_SUBAGENT_THINKING_LEVEL", "off");
      LLM.Agent.Create
        (S          => Child_Session,
         Model_Spec => "openrouter/test/default-model",
         No_Tools   => True,
         Subagent   => True);
      Assert
        (LLM.Agent.Current_Thinking (Child_Session) = "off",
         "explicit Off should win over settings and the parent");
      Assert
        (Header_Thinking (LLM.Agent.Session_Id (Child_Session)) = "off",
         "header should record an explicit Off instead of the inherited"
         & " environment value");

      Ada.Environment_Variables.Clear
        ("COYOTE_SUBAGENT_THINKING_LEVEL");
      Write_Settings_File
        (Home             => Home,
         Default_Provider => "openrouter",
         Default_Model    => "test/default-model",
         Default_Thinking => "low");
      Ada.Environment_Variables.Set ("COYOTE_THINKING_LEVEL", "medium");
      LLM.Agent.Create
        (S          => Inherited_Session,
         Model_Spec => "openrouter/test/default-model",
         No_Tools   => True,
         Subagent   => True);
      Assert
        (LLM.Agent.Current_Thinking (Inherited_Session) = "medium",
         "subagent Create should inherit a valid parent level");
      Assert
        (Header_Thinking
           (LLM.Agent.Session_Id (Inherited_Session)) = "medium",
         "header should record the resolved inherited level");

      Restore_Env ("COYOTE_NO_SESSION", No_Session_Was_Set, Old_No_Session);
      Restore_Env
        ("COYOTE_TEST_NO_CATALOGUE_REFRESH", Refresh_Was_Set, Old_Refresh);
      Restore_Env
        ("COYOTE_SUBAGENT_THINKING_LEVEL", Sub_Was_Set, Old_Sub);
      Restore_Env ("COYOTE_THINKING_LEVEL", Think_Was_Set, Old_Think);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         Restore_Env ("COYOTE_NO_SESSION", No_Session_Was_Set, Old_No_Session);
         Restore_Env
           ("COYOTE_TEST_NO_CATALOGUE_REFRESH", Refresh_Was_Set, Old_Refresh);
         Restore_Env
           ("COYOTE_SUBAGENT_THINKING_LEVEL", Sub_Was_Set, Old_Sub);
         Restore_Env ("COYOTE_THINKING_LEVEL", Think_Was_Set, Old_Think);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Create_Records_Resolved_Thinking_In_Header;

   procedure Test_Request_Carries_Resolved_Thinking (T : in out Test) is
      pragma Unreferenced (T);

      Home : constant String :=
        "/tmp/coyote_llm_agent_request_thinking";
      Port : constant Positive := 19_131;
      Agent_Session : LLM.Agent.Session;
      Captured_Path : constant String := Home & "/captured_request.json";
      Saw_Request   : Boolean := False;
      Server_Stopped : Boolean := False;
      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home : constant String :=
        Ada.Environment_Variables.Value ("HOME", "");
      Url_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_OLLAMA_BASE_URL");
      Old_Url : constant String :=
        Ada.Environment_Variables.Value ("COYOTE_OLLAMA_BASE_URL", "");
      Key_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("OLLAMA_API_KEY");
      Old_Key : constant String :=
        Ada.Environment_Variables.Value ("OLLAMA_API_KEY", "");
      Sub_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists
          ("COYOTE_SUBAGENT_THINKING_LEVEL");
      Old_Sub : constant String :=
        Ada.Environment_Variables.Value
          ("COYOTE_SUBAGENT_THINKING_LEVEL", "");
      Refresh_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists
          ("COYOTE_TEST_NO_CATALOGUE_REFRESH");
      Old_Refresh : constant String :=
        Ada.Environment_Variables.Value
          ("COYOTE_TEST_NO_CATALOGUE_REFRESH", "");
      No_Session_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_NO_SESSION");
      Old_No_Session : constant String :=
        Ada.Environment_Variables.Value ("COYOTE_NO_SESSION", "");

      procedure Ignore_Event (E : LLM.Events.Agent_Event'Class) is
         pragma Unreferenced (E);
      begin
         null;
      end Ignore_Event;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request;
         Res : out Test_HTTP_Server.Response)
      is
         Path : constant String := To_String (Req.Path);
      begin
         if Path = "/v1/responses" then
            Saw_Request := True;
            Write_File (Captured_Path, To_String (Req.Body_Data));
            Res.Status := 200;
            Add_SSE_Header (Res);
            Append (Res.Body_Data, Text_SSE_Payload ("captured", 8, 4));
         else
            Res.Status := 404;
         end if;
      end Handle_Request;

      Srv : Test_HTTP_Server.Server
        (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OLLAMA_API_KEY", "ollama-test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OLLAMA_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/v1/");
      Ada.Environment_Variables.Set
        ("COYOTE_TEST_NO_CATALOGUE_REFRESH", "1");
      Ada.Environment_Variables.Clear ("COYOTE_NO_SESSION");
      Ada.Environment_Variables.Set
        ("COYOTE_SUBAGENT_THINKING_LEVEL", "high");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "ollama/test-model",
         No_Tools   => True,
         Subagent   => True);
      Assert
        (LLM.Agent.Current_Thinking (Agent_Session) = "high",
         "Create should resolve the subagent thinking override");

      Srv.Bind (Port);

      LLM.Agent.Run_Prompt
        (S        => Agent_Session,
         Prompt   => "Capture the reasoning request",
         On_Event => Ignore_Event'Access);

      Srv.Stop;
      Server_Stopped := True;

      Assert (Saw_Request, "the provider request should be captured");
      declare
         Parsed : constant GNATCOLL.JSON.Read_Result :=
           GNATCOLL.JSON.Read (Read_File (Captured_Path));
      begin
         Assert (Parsed.Success, "captured request should parse as JSON");
         declare
            Request : constant GNATCOLL.JSON.JSON_Value := Parsed.Value;
         begin
            Assert
              (Request.Has_Field ("reasoning"),
               "resolved thinking should reach the request");
            declare
               Reasoning : constant GNATCOLL.JSON.JSON_Value :=
                 Request.Get ("reasoning");
            begin
               Assert
                 (Reasoning.Has_Field ("effort")
                  and then String'(Reasoning.Get ("effort").Get) = "high",
                  "request reasoning effort should match the resolved level");
            end;
         end;
      end;

      Restore_Env ("COYOTE_NO_SESSION", No_Session_Was_Set, Old_No_Session);
      Restore_Env
        ("COYOTE_TEST_NO_CATALOGUE_REFRESH", Refresh_Was_Set, Old_Refresh);
      Restore_Env
        ("COYOTE_SUBAGENT_THINKING_LEVEL", Sub_Was_Set, Old_Sub);
      Restore_Env ("OLLAMA_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("COYOTE_OLLAMA_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_NO_SESSION", No_Session_Was_Set, Old_No_Session);
         Restore_Env
           ("COYOTE_TEST_NO_CATALOGUE_REFRESH", Refresh_Was_Set, Old_Refresh);
         Restore_Env
           ("COYOTE_SUBAGENT_THINKING_LEVEL", Sub_Was_Set, Old_Sub);
         Restore_Env ("OLLAMA_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("COYOTE_OLLAMA_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Request_Carries_Resolved_Thinking;

   --  ── Sandbox ──────────────────────────────────────────────────────────

   procedure Test_Sandbox_Set_And_Get (T : in out Test) is
      pragma Unreferenced (T);

      Home          : constant String  := "/tmp/coyote_llm_agent_sandbox_1";
      Agent_Session : LLM.Agent.Session;
      Home_Was_Set  : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home      : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
      Sbx_Was_Set   : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_SANDBOX_PROFILE");
      Old_Sbx       : constant String  :=
        Ada.Environment_Variables.Value ("COYOTE_SANDBOX_PROFILE", "");
   begin
      Prepare_Test_Home (Home);
      Write_Settings_File
        (Home             => Home,
         Default_Provider => "openrouter",
         Default_Model    => "test/default-model");
      Write_OpenRouter_Models_File (Home, "settings-key");
      Write_Minimal_OpenRouter_Cache
        (Home => Home, Model_Id => "test/default-model");

      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Clear ("COYOTE_SANDBOX_PROFILE");

      LLM.Agent.Create
        (S => Agent_Session, Model_Spec => "", No_Tools => True);

      --  Initially empty.
      Assert
        (LLM.Agent.Current_Sandbox (Agent_Session) = "",
         "sandbox should be empty initially");

      --  Set a profile and verify round-trip.
      LLM.Agent.Set_Sandbox_Profile (Agent_Session, "restricted");
      Assert
        (LLM.Agent.Current_Sandbox (Agent_Session) = "restricted",
         "sandbox should return ""restricted"" after set, got: "
         & LLM.Agent.Current_Sandbox (Agent_Session));

      --  Change to a different profile.
      LLM.Agent.Set_Sandbox_Profile (Agent_Session, "full-access");
      Assert
        (LLM.Agent.Current_Sandbox (Agent_Session) = "full-access",
         "sandbox should return ""full-access"" after second set, got: "
         & LLM.Agent.Current_Sandbox (Agent_Session));

      --  Clear the profile.
      LLM.Agent.Set_Sandbox_Profile (Agent_Session, "");
      Assert
        (LLM.Agent.Current_Sandbox (Agent_Session) = "",
         "sandbox should return """" after clearing, got: "
         & LLM.Agent.Current_Sandbox (Agent_Session));

      Restore_Env ("COYOTE_SANDBOX_PROFILE", Sbx_Was_Set, Old_Sbx);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         Restore_Env ("COYOTE_SANDBOX_PROFILE", Sbx_Was_Set, Old_Sbx);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Sandbox_Set_And_Get;

   procedure Test_Sandbox_Env_Var_Inherited (T : in out Test) is
      pragma Unreferenced (T);

      Home          : constant String  := "/tmp/coyote_llm_agent_sandbox_2";
      Agent_Session : LLM.Agent.Session;
      Home_Was_Set  : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home      : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
      Sbx_Was_Set   : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_SANDBOX_PROFILE");
      Old_Sbx       : constant String  :=
        Ada.Environment_Variables.Value ("COYOTE_SANDBOX_PROFILE", "");
   begin
      Prepare_Test_Home (Home);
      Write_Settings_File
        (Home             => Home,
         Default_Provider => "openrouter",
         Default_Model    => "test/default-model");
      Write_OpenRouter_Models_File (Home, "settings-key");
      Write_Minimal_OpenRouter_Cache
        (Home => Home, Model_Id => "test/default-model");

      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set
        ("COYOTE_SANDBOX_PROFILE", "child-profile");

      LLM.Agent.Create
        (S => Agent_Session, Model_Spec => "", No_Tools => True);

      --  The COYOTE_SANDBOX_PROFILE env var should be inherited.
      Assert
        (LLM.Agent.Current_Sandbox (Agent_Session) = "child-profile",
         "sandbox should inherit from COYOTE_SANDBOX_PROFILE, got: "
         & LLM.Agent.Current_Sandbox (Agent_Session));

      Restore_Env ("COYOTE_SANDBOX_PROFILE", Sbx_Was_Set, Old_Sbx);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         Restore_Env ("COYOTE_SANDBOX_PROFILE", Sbx_Was_Set, Old_Sbx);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Sandbox_Env_Var_Inherited;

   procedure Test_Sandbox_Default_From_Settings (T : in out Test) is
      pragma Unreferenced (T);

      Home          : constant String  := "/tmp/coyote_llm_agent_sandbox_3b";
      Agent_Session : LLM.Agent.Session;
      Home_Was_Set  : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home      : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
      Sbx_Was_Set   : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_SANDBOX_PROFILE");
      Old_Sbx       : constant String  :=
        Ada.Environment_Variables.Value ("COYOTE_SANDBOX_PROFILE", "");
   begin
      Prepare_Test_Home (Home);
      Write_Settings_File
        (Home             => Home,
         Default_Provider => "openrouter",
         Default_Model    => "test/default-model");
      Write_File
        (Home & "/.coyote/settings.json",
         "{""defaultProvider"":""openrouter"","
         & """defaultModel"":""test/default-model"","
         & """defaultThinkingLevel"":"""","
         & """defaultSandboxProfile"":""settings-profile""}");
      Write_OpenRouter_Models_File (Home, "settings-key");
      Write_Minimal_OpenRouter_Cache
        (Home => Home, Model_Id => "test/default-model");

      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Clear ("COYOTE_SANDBOX_PROFILE");
      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/test/default-model",
         No_Tools   => True);
      Assert
        (LLM.Agent.Current_Sandbox (Agent_Session) = "settings-profile",
         "sandbox should use defaultSandboxProfile from settings.json");

      Restore_Env ("COYOTE_SANDBOX_PROFILE", Sbx_Was_Set, Old_Sbx);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         Restore_Env ("COYOTE_SANDBOX_PROFILE", Sbx_Was_Set, Old_Sbx);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Sandbox_Default_From_Settings;

   procedure Test_Sandbox_Default_Empty (T : in out Test) is
      pragma Unreferenced (T);

      Home          : constant String  := "/tmp/coyote_llm_agent_sandbox_3";
      Agent_Session : LLM.Agent.Session;
      Home_Was_Set  : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home      : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
      Sbx_Was_Set   : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_SANDBOX_PROFILE");
      Old_Sbx       : constant String  :=
        Ada.Environment_Variables.Value ("COYOTE_SANDBOX_PROFILE", "");
   begin
      Prepare_Test_Home (Home);
      Write_Settings_File
        (Home             => Home,
         Default_Provider => "openrouter",
         Default_Model    => "test/default-model");
      Write_OpenRouter_Models_File (Home, "settings-key");
      Write_Minimal_OpenRouter_Cache
        (Home => Home, Model_Id => "test/default-model");

      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Clear ("COYOTE_SANDBOX_PROFILE");

      LLM.Agent.Create
        (S => Agent_Session, Model_Spec => "", No_Tools => True);

      Assert
        (LLM.Agent.Current_Sandbox (Agent_Session) = "",
         "sandbox should be empty when COYOTE_SANDBOX_PROFILE"
         & " is absent, got: " & LLM.Agent.Current_Sandbox (Agent_Session));

      Restore_Env ("COYOTE_SANDBOX_PROFILE", Sbx_Was_Set, Old_Sbx);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         Restore_Env ("COYOTE_SANDBOX_PROFILE", Sbx_Was_Set, Old_Sbx);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Sandbox_Default_Empty;

   procedure Test_Sandbox_Profile_Restored_On_Resume (T : in out Test) is
      pragma Unreferenced (T);

      Home : constant String  := "/tmp/coyote_llm_agent_sandbox_resume";
      Agent_Session : LLM.Agent.Session;
      Session_Id    : Unbounded_String;
      Home_Was_Set  : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home      : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
      Sbx_Was_Set   : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_SANDBOX_PROFILE");
      Old_Sbx       : constant String  :=
        Ada.Environment_Variables.Value ("COYOTE_SANDBOX_PROFILE", "");
   begin
      Prepare_Test_Home (Home);
      Write_Settings_File
        (Home             => Home,
         Default_Provider => "openrouter",
         Default_Model    => "test/default-model");
      Write_OpenRouter_Models_File (Home, "settings-key");
      Write_Minimal_OpenRouter_Cache
        (Home => Home, Model_Id => "test/default-model");

      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("COYOTE_SANDBOX_PROFILE", "restricted");
      Session_Id :=
        To_Unbounded_String
          (LLM.Session_Store.Create_Session
             (Ada.Directories.Current_Directory));

      Ada.Environment_Variables.Clear ("COYOTE_SANDBOX_PROFILE");
      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/test/default-model",
         No_Tools   => True,
         Session_Id => To_String (Session_Id));

      Assert
        (LLM.Agent.Current_Sandbox (Agent_Session) = "restricted",
         "resuming a session should restore its persisted sandbox profile");

      Restore_Env ("COYOTE_SANDBOX_PROFILE", Sbx_Was_Set, Old_Sbx);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         Restore_Env ("COYOTE_SANDBOX_PROFILE", Sbx_Was_Set, Old_Sbx);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Sandbox_Profile_Restored_On_Resume;

   procedure Test_Sandbox_Profile_Restored_And_Cleared_On_Switch
     (T : in out Test)
   is
      pragma Unreferenced (T);

      Home : constant String  := "/tmp/coyote_llm_agent_sandbox_switch";
      Agent_Session : LLM.Agent.Session;
      Profiled_Id   : Unbounded_String;
      Unprofiled_Id : Unbounded_String;
      Home_Was_Set  : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home      : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
      Sbx_Was_Set   : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_SANDBOX_PROFILE");
      Old_Sbx       : constant String  :=
        Ada.Environment_Variables.Value ("COYOTE_SANDBOX_PROFILE", "");
   begin
      Prepare_Test_Home (Home);
      Write_Settings_File
        (Home             => Home,
         Default_Provider => "openrouter",
         Default_Model    => "test/default-model");
      Write_OpenRouter_Models_File (Home, "settings-key");
      Write_Minimal_OpenRouter_Cache
        (Home => Home, Model_Id => "test/default-model");

      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("COYOTE_SANDBOX_PROFILE", "restricted");
      Profiled_Id :=
        To_Unbounded_String
          (LLM.Session_Store.Create_Session
             (Ada.Directories.Current_Directory));

      Ada.Environment_Variables.Clear ("COYOTE_SANDBOX_PROFILE");
      Unprofiled_Id :=
        To_Unbounded_String
          (LLM.Session_Store.Create_Session
             (Ada.Directories.Current_Directory));

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "openrouter/test/default-model",
         No_Tools   => True);
      LLM.Agent.Set_Sandbox_Profile (Agent_Session, "stale-profile");

      LLM.Agent.Switch_Session
        (S => Agent_Session, UUID => To_String (Profiled_Id));
      Assert
        (LLM.Agent.Current_Sandbox (Agent_Session) = "restricted",
         "switching should restore the target session sandbox profile");

      LLM.Agent.Switch_Session
        (S => Agent_Session, UUID => To_String (Unprofiled_Id));
      Assert
        (LLM.Agent.Current_Sandbox (Agent_Session) = "",
         "switching to an unprofiled session should clear the old profile");

      Restore_Env ("COYOTE_SANDBOX_PROFILE", Sbx_Was_Set, Old_Sbx);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         Restore_Env ("COYOTE_SANDBOX_PROFILE", Sbx_Was_Set, Old_Sbx);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Sandbox_Profile_Restored_And_Cleared_On_Switch;

   procedure Test_Canvas_Record_Before_HTTP (T : in out Test) is
      pragma Unreferenced (T);
      use GNATCOLL.JSON;
      package Rev renames Coyote_Canvas.Revisions;
      package Composite renames Coyote_Canvas.Composite;
      package Store renames LLM.Session_Store;
      package Env renames Ada.Environment_Variables;
      Home : constant String := "/tmp/coyote_llm_agent_canvas_commit";
      Port : constant := 19_122;
      Url : constant String := "COYOTE_OPENROUTER_BASE_URL";
      Key : constant String := "OPENROUTER_API_KEY";
      Home_Was_Set : constant Boolean := Env.Exists ("HOME");
      Old_Home : constant String := Env.Value ("HOME", "");
      Url_Was_Set : constant Boolean := Env.Exists (Url);
      Old_Url : constant String := Env.Value (Url, "");
      Key_Was_Set : constant Boolean := Env.Exists (Key);
      Old_Key : constant String := Env.Value (Key, "");
      S : LLM.Agent.Session;
      Id : Unbounded_String;
      W : Rev.Workspace;
      Rendered : Composite.Image;
      Image : LLM.Types.User_Image;
      Images : LLM.Types.User_Images.Vector;
      Requests : Natural := 0;
      Saw_Committed, Saw_PNG, Refused, Stopped : Boolean := False;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response) is
         Loaded : constant LLM.Types.Message_Vectors.Vector :=
           Store.Load_Messages (To_String (Id));
         Parsed : constant Read_Result := Read (To_String (Req.Body_Data));
         Items : constant JSON_Array := Parsed.Value.Get ("input");
         Parts : constant JSON_Array := Get (Items, 1).Get ("content");
      begin
         Requests := Requests + 1;
         Saw_Committed := Loaded.Length = 1 and then
           Loaded (0).Content (1).Image.PNG = Image.PNG;
         Saw_PNG := Length (Parts) = 3 and then
           String'(Get (Parts, 3).Get ("image_url").Get) =
             "data:image/png;base64," & LLM.User_Images.Base64 (Image);
         Res.Status := 400;
         Res.Body_Data := To_Unbounded_String ("{""error"":{""message"":""image rejected""}}");
      end Handle_Request;

      procedure Ignore_Event (E : LLM.Events.Agent_Event'Class) is
         pragma Unreferenced (E);
      begin
         null;
      end Ignore_Event;

      procedure Cleanup is
      begin
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Restore_Env (Url, Url_Was_Set, Old_Url);
         Restore_Env (Key, Key_Was_Set, Old_Key);
         Cleanup_Test_Home (Home);
      end Cleanup;
      Server : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_File (Home & "/.coyote/openrouter_models_cache.json",
        "{""fetched_at"":" & Long_Long_Image (Current_Unix_S) &
        ",""data"":[{""id"":""canvas/vision"",""name"":""Canvas Vision""," &
        """architecture"":{""input_modalities"":[""text"",""image""]}," &
        """context_length"":128000,""top_provider"":{""max_completion_tokens"":4096}}]}");
      Env.Set ("HOME", Home);
      Env.Set (Key, "test-key");
      Env.Set (Url, "http://127.0.0.1:19122/api/v1");
      LLM.Model_Registry.Refresh_OpenRouter;
      LLM.Agent.Create (S, Model_Spec => "openrouter/canvas/vision", No_Tools => True);
      Id := To_Unbounded_String (LLM.Agent.Session_Id (S));
      Assert (LLM.Agent.Supports_User_Images (S), "fixture advertises image input");
      Rev.New_Drawing (W, 9, 7);
      Composite.Render (W, 1, Rendered);
      Image := (PNG => Composite.Encode_PNG (Rendered),
                Label => To_Unbounded_String ("agent fixture"),
                Drawing_Id => To_Unbounded_String (Rev.Drawing_Key (W, 1)),
                Revision_Id => To_Unbounded_String (Rev.Revision_Key (W, 1)),
                Width => 9, Height => 7);
      Images.Append (Image);
      Server.Bind (Port);
      begin
         LLM.Agent.Run_Image_Prompt (S, "inspect", Images, Ignore_Event'Access);
      exception
         when others => Refused := True;
      end;
      Server.Stop;
      Stopped := True;
      Assert (Refused and then Requests = 1 and then Saw_Committed and then Saw_PNG,
              "provider receives exact PNG only after commit; rejects without fallback");
      declare
         Loaded : constant LLM.Types.Message_Vectors.Vector :=
           Store.Load_Messages (To_String (Id));
      begin
         Assert (Loaded.Length = 1 and then Loaded (0).Content (1).Image.PNG = Image.PNG,
                 "provider rejection preserves the committed user turn");
      end;
      LLM.Agent.Set_Model (S, "openrouter/canvas/text-only");
      Refused := False;
      begin
         LLM.Agent.Run_Prompt (S, "next", Ignore_Event'Access);
      exception
         when LLM.User_Images.Invalid_Image => Refused := True;
      end;
      Assert (Refused, "a text-only target cannot drop retained images");
      Cleanup;
   exception
      when others =>
         if not Stopped then
            begin
               Server.Stop;
            exception
               when Tasking_Error => null;
            end;
         end if;
         Cleanup;
         raise;
   end Test_Canvas_Record_Before_HTTP;

   procedure Test_Steering_Inbox_Images (T : in out Test) is
      pragma Unreferenced (T);
      Inbox : LLM.Steering.Inbox;
      Messages : LLM.Steering.Message_List;
      Result : LLM.Steering.Submission;
      Image : LLM.Types.User_Image;
      Images : LLM.Types.User_Images.Vector;
      type String_Access is access String;
      Big : constant String_Access :=
        new String'(1 .. LLM.Steering.Max_Queued_Image_Bytes => 'x');
   begin
      Image.PNG := To_Unbounded_String ("tiny");
      Image.Label := To_Unbounded_String ("fixture");
      Images.Append (Image);
      Inbox.Submit
        ((Request_Id => To_Unbounded_String ("req-image"),
          Text => Null_Unbounded_String, Images => Images), Result);
      Assert (Result = LLM.Steering.Inactive,
              "image steering is inactive before a run opens");

      Inbox.Open_Run;
      Inbox.Submit
        ((Request_Id => To_Unbounded_String ("req-image"),
          Text => Null_Unbounded_String, Images => Images), Result);
      Assert (Result = LLM.Steering.Queued,
              "an image-only steering message is accepted");
      Inbox.Drain (Messages);
      declare
         Msg : constant LLM.Steering.Message := Messages.First_Element;
      begin
         Assert (Natural (Messages.Length) = 1
                 and then Length (Msg.Text) = 0
                 and then Natural (Msg.Images.Length) = 1
                 and then To_String (Msg.Images (1).PNG) = "tiny",
                 "the inbox preserves image-only payloads");
      end;

      Inbox.Submit
        ((Request_Id => To_Unbounded_String ("req-empty"),
          Text => Null_Unbounded_String,
          Images => LLM.Types.User_Images.Empty_Vector), Result);
      Assert (Result = LLM.Steering.Invalid,
              "text and images cannot both be empty");

      Image.PNG := To_Unbounded_String (Big.all);
      Images.Clear;
      Images.Append (Image);
      Inbox.Submit
        ((Request_Id => To_Unbounded_String ("req-big"),
          Text => Null_Unbounded_String, Images => Images), Result);
      Assert (Result = LLM.Steering.Queued,
              "one full image turn fits the steering byte budget");
      Image.PNG := To_Unbounded_String ("tiny");
      Images.Clear;
      Images.Append (Image);
      Inbox.Submit
        ((Request_Id => To_Unbounded_String ("req-over"),
          Text => Null_Unbounded_String, Images => Images), Result);
      Assert (Result = LLM.Steering.Full,
              "queued image bytes are bounded, not just message count");
      Inbox.Drain (Messages);

      Inbox.Submit
        ((Request_Id => To_Unbounded_String ("req-small"),
          Text => To_Unbounded_String ("small"),
          Images => LLM.Types.User_Images.Empty_Vector), Result);
      Assert (Result = LLM.Steering.Queued,
              "draining restores the byte budget");
   end Test_Steering_Inbox_Images;

   procedure Test_Steering_Image_After_Text (T : in out Test) is
      pragma Unreferenced (T);
      package Rev renames Coyote_Canvas.Revisions;
      package Composite renames Coyote_Canvas.Composite;
      package Store renames LLM.Session_Store;
      package Env renames Ada.Environment_Variables;
      Home : constant String := "/tmp/coyote_llm_agent_image_steering";
      Port : constant := 19_123;
      Url : constant String := "COYOTE_OPENROUTER_BASE_URL";
      Key : constant String := "OPENROUTER_API_KEY";
      Home_Was_Set : constant Boolean := Env.Exists ("HOME");
      Old_Home : constant String := Env.Value ("HOME", "");
      Url_Was_Set : constant Boolean := Env.Exists (Url);
      Old_Url : constant String := Env.Value (Url, "");
      Key_Was_Set : constant Boolean := Env.Exists (Key);
      Old_Key : constant String := Env.Value (Key, "");
      S : LLM.Agent.Session;
      Id : Unbounded_String;
      W : Rev.Workspace;
      Rendered : Composite.Image;
      Image : LLM.Types.User_Image;
      Images : LLM.Types.User_Images.Vector;
      Steer_Inbox : aliased LLM.Steering.Inbox;
      Requests : Natural := 0;
      Submitted : Boolean := False;
      Submit_Status : LLM.Steering.Submission := LLM.Steering.Queued;
      Applied_Count, Rejected_Count : Natural := 0;
      Saw_Image : Boolean := False;
      Text_Only_Saw_Image : Boolean := False;
      Server_Stopped : Boolean := False;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
      begin
         Requests := Requests + 1;
         Res.Status := 200;
         Add_SSE_Header (Res);
         if Requests = 1 or else Requests = 3 then
            Append (Res.Body_Data, Text_SSE_Payload ("first answer", 10, 2));
         else
            declare
               Body_Text : constant String := To_String (Req.Body_Data);
            begin
               if Requests = 2 then
                  Saw_Image :=
                    Ada.Strings.Fixed.Index (Body_Text, "STEER-IMAGE") > 0
                    and then Ada.Strings.Fixed.Index
                      (Body_Text, "data:image/png;base64,") > 0;
               else
                  Text_Only_Saw_Image :=
                    Ada.Strings.Fixed.Index
                      (Body_Text, "data:image/png;base64,") > 0;
               end if;
            end;
            Append (Res.Body_Data, Text_SSE_Payload ("steered answer", 12, 3));
         end if;
      end Handle_Request;

      procedure On_Event (E : LLM.Events.Agent_Event'Class) is
      begin
         if E in LLM.Events.Message_End_Event and then not Submitted then
            Submitted := True;
            Steer_Inbox.Submit
              ((Request_Id => To_Unbounded_String ("steer-image"),
                Text => To_Unbounded_String ("STEER-IMAGE"),
                Images => Images), Submit_Status);
         end if;
      end On_Event;

      procedure On_Steering
        (Item : LLM.Steering.Message;
         Status : LLM.Steering.Delivery_Status;
         Reason : String)
      is
         pragma Unreferenced (Item, Reason);
      begin
         case Status is
            when LLM.Steering.Applied => Applied_Count := Applied_Count + 1;
            when LLM.Steering.Rejected => Rejected_Count := Rejected_Count + 1;
         end case;
      end On_Steering;

      procedure Cleanup is
      begin
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Restore_Env (Url, Url_Was_Set, Old_Url);
         Restore_Env (Key, Key_Was_Set, Old_Key);
         Cleanup_Test_Home (Home);
      end Cleanup;
      Server : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_File (Home & "/.coyote/openrouter_models_cache.json",
        "{""fetched_at"":" & Long_Long_Image (Current_Unix_S) &
        ",""data"":[{""id"":""canvas/vision"",""name"":""Canvas Vision""," &
        """architecture"":{""input_modalities"":[""text"",""image""]}," &
        """context_length"":128000,""top_provider"":{""max_completion_tokens"":4096}," &
        """supported_parameters"":[""tools""]},{""id"":""canvas/text-only""," &
        """name"":""Canvas Text"",""architecture"":{""input_modalities"":[""text""]}," &
        """context_length"":128000,""top_provider"":{""max_completion_tokens"":4096}}]}");
      Env.Set ("HOME", Home);
      Env.Set (Key, "test-key");
      Env.Set (Url, "http://127.0.0.1:19123/api/v1");
      LLM.Model_Registry.Refresh_OpenRouter;
      LLM.Agent.Create
        (S, Model_Spec => "openrouter/canvas/vision", No_Tools => True);
      Id := To_Unbounded_String (LLM.Agent.Session_Id (S));
      Rev.New_Drawing (W, 9, 7);
      Composite.Render (W, 1, Rendered);
      Image := (PNG => Composite.Encode_PNG (Rendered),
                Label => To_Unbounded_String ("steering fixture"),
                Drawing_Id => To_Unbounded_String (Rev.Drawing_Key (W, 1)),
                Revision_Id => To_Unbounded_String (Rev.Revision_Key (W, 1)),
                Width => 9, Height => 7);
      Images.Append (Image);
      Server.Bind (Port);
      LLM.Agent.Run_Prompt
        (S => S, Prompt => "first prompt", On_Event => On_Event'Access,
         Steering => Steer_Inbox'Access, On_Steering => On_Steering'Access);
      Assert (Requests = 2 and then Saw_Image,
              "the next provider request carries the steering image");
      Assert (Submit_Status = LLM.Steering.Queued
              and then Applied_Count = 1 and then Rejected_Count = 0,
              "accepted image steering is applied exactly once");
      declare
         Loaded : constant LLM.Types.Message_Vectors.Vector :=
           Store.Load_Messages (To_String (Id));
      begin
         Assert (Loaded.Length = 4
                 and then Loaded (2).Role = LLM.Types.User
                 and then LLM.User_Images.Has_Images (Loaded (2))
                 and then Loaded (2).Content (1).Image.PNG = Image.PNG,
                 "the image steering turn is persisted in order");
      end;
      Assert
        (Ada.Strings.Fixed.Index
           (Read_File (Store.Session_File_Path (To_String (Id))),
            """steering"":true") > 0,
         "the persisted image turn retains its steering marker");

      --  A text-only target rejects just the steering item; the run itself
      --  continues and no image or steering record is added to history.
      LLM.Agent.Create
        (S, Model_Spec => "openrouter/canvas/text-only", No_Tools => True);
      Id := To_Unbounded_String (LLM.Agent.Session_Id (S));
      Submitted := False;
      Submit_Status := LLM.Steering.Queued;
      Applied_Count := 0;
      Rejected_Count := 0;
      LLM.Agent.Run_Prompt
        (S => S, Prompt => "text-only prompt", On_Event => On_Event'Access,
         Steering => Steer_Inbox'Access, On_Steering => On_Steering'Access);
      Server.Stop;
      Server_Stopped := True;
      Assert (Requests = 4 and then not Text_Only_Saw_Image,
              "an incompatible image is not sent to a text-only model");
      Assert (Submit_Status = LLM.Steering.Queued
              and then Applied_Count = 0 and then Rejected_Count = 1,
              "an incompatible image steering item is rejected once");
      declare
         Loaded : constant LLM.Types.Message_Vectors.Vector :=
           Store.Load_Messages (To_String (Id));
      begin
         Assert (Loaded.Length = 3
                 and then not LLM.User_Images.Has_Images (Loaded),
                 "rejected image steering leaves no history record");
      end;
      Cleanup;
   exception
      when others =>
         if not Server_Stopped then
            begin
               Server.Stop;
            exception
               when Tasking_Error => null;
            end;
         end if;
         Cleanup;
         raise;
   end Test_Steering_Image_After_Text;

   procedure Test_Canvas_Instructions_Are_Sent (T : in out Test) is
      pragma Unreferenced (T);
      use GNATCOLL.JSON;
      package Env renames Ada.Environment_Variables;
      package Import_Service renames Coyote_Canvas.Import_Service;
      Home : constant String := "/tmp/coyote_llm_agent_canvas_instructions";
      Port : constant Positive := 19_123;
      Url : constant String := "COYOTE_OPENROUTER_BASE_URL";
      Key : constant String := "OPENROUTER_API_KEY";
      Socket_Path : constant String := "/tmp/coyote-canvas-private.sock";
      Capability : constant String := "canvas-capability-private";
      Home_Was_Set : constant Boolean := Env.Exists ("HOME");
      Old_Home : constant String := Env.Value ("HOME", "");
      Url_Was_Set : constant Boolean := Env.Exists (Url);
      Old_Url : constant String := Env.Value (Url, "");
      Key_Was_Set : constant Boolean := Env.Exists (Key);
      Old_Key : constant String := Env.Value (Key, "");
      Target : constant Import_Service.Endpoint :=
        (Path => To_Unbounded_String (Socket_Path),
         Capability => To_Unbounded_String (Capability));
      Request_Number : Natural := 0;
      Stopped : Boolean := False;

      procedure Ignore_Event (E : LLM.Events.Agent_Event'Class) is
         pragma Unreferenced (E);
      begin
         null;
      end Ignore_Event;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         Parsed : constant Read_Result := Read (To_String (Req.Body_Data));
         Instructions : constant String :=
           String'(Parsed.Value.Get ("instructions").Get);
         Request_Text : constant String := To_String (Req.Body_Data);
      begin
         Request_Number := Request_Number + 1;
         Assert (Parsed.Success, "provider request is valid JSON");
         Assert
           (Ada.Strings.Fixed.Index (Request_Text, Socket_Path) = 0
            and then Ada.Strings.Fixed.Index (Request_Text, Capability) = 0,
            "Canvas endpoint and capability are not sent to provider");

         case Request_Number is
            when 1 =>
               Assert
                 (Ada.Strings.Fixed.Index (Instructions, "Attach") = 0
                  and then
                    Ada.Strings.Fixed.Index
                      (Instructions, "canvas add --") = 0,
                  "no-Canvas prompt has neither Canvas instruction");
            when 2 =>
               Assert
                 (Ada.Strings.Fixed.Index (Instructions, "Attach") > 0
                  and then Ada.Strings.Fixed.Index (Instructions, "Send") > 0
                  and then
                    Ada.Strings.Fixed.Index
                      (Instructions, "saved revision") > 0,
                  "vision attachment instructions are sent without tools");
               Assert
                 (Ada.Strings.Fixed.Index
                    (Instructions, "canvas add -- FILE...") = 0,
                  "attachment-only prompt has no import instructions");
            when 3 =>
               Assert
                 (Ada.Strings.Fixed.Index
                    (Instructions, "canvas add -- FILE...") > 0
                  and then
                    Ada.Strings.Fixed.Index
                      (Instructions, "does not submit a prompt") > 0
                  and then
                    Ada.Strings.Fixed.Index
                      (Instructions, "control editing tools") > 0,
                  "imports are limited to files, not prompts or editing");
               Assert
                 (Ada.Strings.Fixed.Index (Instructions, "Attach") = 0,
                  "imports-only prompt does not request image attachment");
            when 4 =>
               Assert
                 (Ada.Strings.Fixed.Index
                    (Instructions, "canvas add -- FILE...") > 0
                  and then
                    Ada.Strings.Fixed.Index
                      (Instructions, "does not submit a prompt") > 0
                  and then
                    Ada.Strings.Fixed.Index
                      (Instructions, "control editing tools") > 0,
                  "combined prompt describes import limits");
               Assert
                 (Ada.Strings.Fixed.Index (Instructions, "Attach") > 0
                  and then Ada.Strings.Fixed.Index (Instructions, "Send") > 0
                  and then
                    Ada.Strings.Fixed.Index
                      (Instructions, "saved revision") > 0,
                  "combined prompt includes attachment guidance");
            when 5 =>
               Assert
                 (Ada.Strings.Fixed.Index (Instructions, "Attach") = 0
                  and then
                    Ada.Strings.Fixed.Index
                      (Instructions, "canvas add --") = 0,
                  "non-tool model suppresses Canvas instructions");
            when others =>
               Assert (False, "unexpected provider request");
         end case;

         Res.Status := 200;
         Add_SSE_Header (Res);
         Append (Res.Body_Data, Text_SSE_Payload ("ok", 1, 1));
      end Handle_Request;

      procedure Send_Prompt
        (Model_Spec : String;
         No_Tools : Boolean;
         Attachments : Boolean;
         Has_Target : Boolean)
      is
         S : LLM.Agent.Session;
      begin
         LLM.Agent.Create
           (S => S,
            Model_Spec => Model_Spec,
            No_Tools => No_Tools,
            Canvas_Attachments => Attachments);
         if Has_Target then
            LLM.Agent.Set_Canvas_Target (S, Target);
         end if;
         LLM.Agent.Run_Prompt (S, "inspect canvas", Ignore_Event'Access);
      end Send_Prompt;

      procedure Cleanup is
      begin
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Restore_Env (Url, Url_Was_Set, Old_Url);
         Restore_Env (Key, Key_Was_Set, Old_Key);
         Cleanup_Test_Home (Home);
      end Cleanup;

      Server : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_File
        (Home & "/.coyote/openrouter_models_cache.json",
         "{""fetched_at"":" & Long_Long_Image (Current_Unix_S) &
         ",""data"":[{""id"":""canvas/vision-tools"",""name"":""Canvas Vision""," &
         """architecture"":{""input_modalities"":[""text"",""image""]}," &
         """context_length"":128000,""top_provider"":{""max_completion_tokens"":4096}," &
         """supported_parameters"":[""tools""]},{""id"":""canvas/text-tools"",""name"":""Canvas Text Tools""," &
         """architecture"":{""input_modalities"":[""text""]}," &
         """context_length"":128000,""top_provider"":{""max_completion_tokens"":4096}," &
         """supported_parameters"":[""tools""]},{""id"":""canvas/text-only""," &
         """name"":""Canvas Text"",""architecture"":{""input_modalities"":[""text""]}," &
         """context_length"":128000,""top_provider"":{""max_completion_tokens"":4096}}]}");
      Env.Set ("HOME", Home);
      Env.Set (Key, "test-key");
      Env.Set
        (Url, "http://127.0.0.1:" & Natural_Image (Port) & "/api/v1");
      LLM.Model_Registry.Refresh_OpenRouter;
      Server.Bind (Port);

      Send_Prompt
        ("openrouter/canvas/vision-tools", False, False, False);
      Send_Prompt
        ("openrouter/canvas/vision-tools", True, True, True);
      Send_Prompt
        ("openrouter/canvas/text-tools", False, False, True);
      Send_Prompt
        ("openrouter/canvas/vision-tools", False, True, True);
      Send_Prompt
        ("openrouter/canvas/text-only", False, True, True);

      Server.Stop;
      Stopped := True;
      Assert (Request_Number = 5, "all Canvas prompt variants reached provider");
      Cleanup;
   exception
      when others =>
         if not Stopped then
            begin
               Server.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Cleanup;
         raise;
   end Test_Canvas_Instructions_Are_Sent;

   --  ── Ollama Responses wire ───────────────────────────────────────────

   --  The ollama provider speaks the non-stateful OpenAI Responses wire
   --  against the resolved Ollama endpoint (COYOTE_OLLAMA_BASE_URL, then
   --  the models.json baseUrl override, then Ollama Cloud).  The request
   --  must target /v1/responses, carry Responses-format input items and
   --  tools, and omit the OpenAI-only store/include extras.
   procedure Test_Ollama_Uses_Responses_Wire (T : in out Test) is
      pragma Unreferenced (T);

      Home           : constant String   := "/tmp/coyote_llm_agent_ollama_1";
      Port           : constant Positive := 19_124;
      Agent_Session  : LLM.Agent.Session;
      Messages       : LLM.Types.Message_Vectors.Vector;
      Server_Stopped : Boolean           := False;
      Home_Was_Set   : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home       : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Url_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OLLAMA_BASE_URL");
      Old_Url        : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OLLAMA_BASE_URL", "");
      Key_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OLLAMA_API_KEY");
      Old_Key        : constant String   :=
        Ada.Environment_Variables.Value ("OLLAMA_API_KEY", "");

      Captured_Path : constant String := Home & "/captured_request.json";
      Saw_Request   : Boolean         := False;

      procedure Ignore_Event (E : LLM.Events.Agent_Event'Class) is
         pragma Unreferenced (E);
      begin
         null;
      end Ignore_Event;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         Path : constant String := To_String (Req.Path);
      begin
         if Path = "/v1/responses" then
            Saw_Request := True;
            Write_File (Captured_Path, To_String (Req.Body_Data));
            Res.Status := 200;
            Add_SSE_Header (Res);
            Append
              (Res.Body_Data, Text_SSE_Payload ("Hello from ollama", 7, 4));
         else
            Res.Status := 404;
         end if;
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OLLAMA_API_KEY", "ollama-test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OLLAMA_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port) & "/v1/");

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "ollama/test-model",
         No_Tools   => False);

      Srv.Bind (Port);

      LLM.Agent.Run_Prompt
        (S        => Agent_Session,
         Prompt   => "Say hello",
         On_Event => Ignore_Event'Access);

      Srv.Stop;
      Server_Stopped := True;

      Assert
        (Saw_Request,
         "Ollama traffic should target the /v1/responses endpoint");

      Messages :=
        LLM.Session_Store.Load_Messages (LLM.Agent.Session_Id (Agent_Session));
      Assert (Messages.Length = 2, "Expected user + assistant messages");
      Assert
        (Assistant_Text (Messages.Element (1)) = "Hello from ollama",
         "Assistant text should round-trip through session storage");

      declare
         Parsed : constant GNATCOLL.JSON.Read_Result :=
           GNATCOLL.JSON.Read (Read_File (Captured_Path));
      begin
         Assert
           (Parsed.Success, "Captured Ollama request should parse as JSON");
         declare
            Req_J  : constant GNATCOLL.JSON.JSON_Value := Parsed.Value;
            Input  : GNATCOLL.JSON.JSON_Array;
            First  : GNATCOLL.JSON.JSON_Value;
            Tools  : GNATCOLL.JSON.JSON_Array;
            Tool_0 : GNATCOLL.JSON.JSON_Value;
         begin
            Assert (Req_J.Has_Field ("model"), "Request should carry model");
            Assert
              (not Req_J.Has_Field ("messages"),
               "Responses wire must not send chat-completions messages");
            Assert
              (not Req_J.Has_Field ("store"),
               "store must be omitted for the Ollama subset");
            Assert
              (not Req_J.Has_Field ("include"),
               "include must be omitted for the Ollama subset");
            Assert
              (Req_J.Has_Field ("instructions"),
               "Request should carry the system prompt as instructions");

            Input := Req_J.Get ("input").Get;
            First := GNATCOLL.JSON.Get (Input, 1);
            declare
               First_Type : constant String := First.Get ("type").Get;
               First_Role : constant String := First.Get ("role").Get;
            begin
               Assert
                 (First_Type = "message" and then First_Role = "user",
                  "First input item should be a Responses user message");
            end;

            Tools  := Req_J.Get ("tools").Get;
            Tool_0 := GNATCOLL.JSON.Get (Tools, 1);
            declare
               Tool_Type : constant String := Tool_0.Get ("type").Get;
            begin
               Assert
                 (Tool_Type = "function"
                  and then Tool_0.Has_Field ("parameters")
                  and then not Tool_0.Has_Field ("function"),
                  "Tools should use the Responses flat function shape");
            end;
         end;
      end;

      Restore_Env ("COYOTE_OLLAMA_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OLLAMA_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OLLAMA_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OLLAMA_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Ollama_Uses_Responses_Wire;

   --  Compaction for an ollama session summarises through the same
   --  Responses wire and endpoint as ordinary turns.
   procedure Test_Ollama_Compaction_Uses_Responses_Wire (T : in out Test) is
      pragma Unreferenced (T);

      Home           : constant String   := "/tmp/coyote_llm_agent_ollama_2";
      Port           : constant Positive := 19_125;
      Agent_Session  : LLM.Agent.Session;
      Summary_Text   : constant String   :=
        "## Goal" & ASCII.LF & "Verify ollama compaction wire." & ASCII.LF
        & ASCII.LF & "## Constraints & Preferences" & ASCII.LF & "- (none)";
      Server_Stopped : Boolean           := False;
      Home_Was_Set   : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home       : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Url_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("COYOTE_OLLAMA_BASE_URL");
      Old_Url        : constant String   :=
        Ada.Environment_Variables.Value ("COYOTE_OLLAMA_BASE_URL", "");
      Key_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OLLAMA_API_KEY");
      Old_Key        : constant String   :=
        Ada.Environment_Variables.Value ("OLLAMA_API_KEY", "");

      Saw_Path  : Unbounded_String := Null_Unbounded_String;
      Compact_OK : Boolean;

      procedure Ignore_Event (E : LLM.Events.Agent_Event'Class) is
         pragma Unreferenced (E);
      begin
         null;
      end Ignore_Event;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
      begin
         Saw_Path  := Req.Path;
         Res.Status := 200;
         Add_SSE_Header (Res);
         Append (Res.Body_Data, Text_SSE_Payload (Summary_Text, 8, 3));
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("OLLAMA_API_KEY", "ollama-test-key");
      Ada.Environment_Variables.Set
        ("COYOTE_OLLAMA_BASE_URL",
         "http://127.0.0.1:" & Natural_Image (Port));

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => "ollama/test-model",
         No_Tools   => True);
      Seed_Compaction_History (Agent_Session);

      Srv.Bind (Port);

      LLM.Agent.Compact
        (S         => Agent_Session,
         On_Event  => Ignore_Event'Access,
         Succeeded => Compact_OK);

      Srv.Stop;
      Server_Stopped := True;

      Assert (Compact_OK, "Ollama compaction should succeed");
      Assert
        (To_String (Saw_Path) = "/v1/responses",
         "Ollama compaction should target the /v1/responses endpoint");
      Assert
        (LLM.Agent.Testing.History_Element (Agent_Session, 0).Role
         = LLM.Types.Compaction_Summary,
         "First history message should be the synthetic summary");

      Restore_Env ("COYOTE_OLLAMA_BASE_URL", Url_Was_Set, Old_Url);
      Restore_Env ("OLLAMA_API_KEY", Key_Was_Set, Old_Key);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Home (Home);
   exception
      when others =>
         if not Server_Stopped then
            begin
               Srv.Stop;
            exception
               when Tasking_Error =>
                  null;
            end;
         end if;
         Restore_Env ("COYOTE_OLLAMA_BASE_URL", Url_Was_Set, Old_Url);
         Restore_Env ("OLLAMA_API_KEY", Key_Was_Set, Old_Key);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Home (Home);
         raise;
   end Test_Ollama_Compaction_Uses_Responses_Wire;

   package LLM_Agent_Caller is new AUnit.Test_Caller (LLM_Agent_Tests.Test);

   function Suite return AUnit.Test_Suites.Access_Test_Suite is
      Result : constant AUnit.Test_Suites.Access_Test_Suite :=
        AUnit.Test_Suites.New_Suite;
   begin
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent commits a typed Canvas prompt before HTTP",
            Test_Canvas_Record_Before_HTTP'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent sends Canvas instructions in provider requests",
            Test_Canvas_Instructions_Are_Sent'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent runs a single-turn prompt and persists it",
            LLM_Agent_Tests.Test_Single_Turn_Prompt'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent uses the Ollama Responses wire",
            Test_Ollama_Uses_Responses_Wire'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent compacts through the Ollama Responses wire",
            Test_Ollama_Compaction_Uses_Responses_Wire'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent executes a tool call and loops for the final reply",
            LLM_Agent_Tests.Test_Tool_Call_Loop'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent executes two tool calls in one turn",
            LLM_Agent_Tests.Test_Two_Tool_Call_Loop'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent preserves tool execution failures",
            LLM_Agent_Tests.Test_Tool_Execution_Failure'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent Switch_Session pre-loads existing history",
            LLM_Agent_Tests.Test_Switch_Session_Loads_History'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent honours cross-task abort requests",
            LLM_Agent_Tests.Test_Abort_Request'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent keeps aborted multi-tool history structurally valid",
            LLM_Agent_Tests.Test_Abort_Batched_Tools_Keep_History_Valid'
              Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent aborts shell tool with timeout promptly",
            LLM_Agent_Tests.Test_Abort_During_Shell_With_Timeout'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent flushes tool batch to session file as soon as it"
            & " completes",
            LLM_Agent_Tests.Test_Session_File_Written_Only_After_Turn_End'
              Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent resumes persisted session history",
            LLM_Agent_Tests.Test_Session_Resume'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent preserves OpenRouter Broadcast ID across subagents",
            LLM_Agent_Tests.Test_OpenRouter_Session_Id_Inherited_By_Subagents'
              Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent uses settings defaults when Model_Spec is empty",
            LLM_Agent_Tests
              .Test_Create_Without_Model_Spec_Uses_Settings_Default'
              Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent ephemeral COYOTE_SUBAGENT_MODEL override precedence",
            LLM_Agent_Tests.Test_Subagent_Model_Env_Override'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent thinking images canonicalise including Off",
            LLM_Agent_Tests.Test_Thinking_Canonical_Images'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent subagent thinking resolution precedence",
            LLM_Agent_Tests.Test_Effective_Subagent_Thinking_Resolution'
              Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent Create resolves subagent and root thinking",
            LLM_Agent_Tests.Test_Create_Thinking_Resolution'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent session header records resolved thinking",
            LLM_Agent_Tests.Test_Create_Records_Resolved_Thinking_In_Header'
              Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent request carries the resolved thinking level",
            LLM_Agent_Tests.Test_Request_Carries_Resolved_Thinking'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent memory enabled by COYOTE_ENABLE_MEMORY=1",
            LLM_Agent_Tests.Test_Memory_Enabled_By_Env_Var'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent memory disabled by default (env var unset)",
            LLM_Agent_Tests.Test_Memory_Disabled_By_Default'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent renders coordinator guidance at top level",
            LLM_Agent_Tests.Test_Coordinator_Guidance_Top_Level_Default'
              Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent omits coordinator guidance at recursion limit zero",
            LLM_Agent_Tests.Test_Coordinator_Guidance_Limit_Zero'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent omits coordinator guidance for a worker at the cap",
            LLM_Agent_Tests.Test_Coordinator_Guidance_Worker_At_Cap'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent renders coordinator guidance when nested is allowed",
            LLM_Agent_Tests.Test_Coordinator_Guidance_Nested_Allowed'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent omits coordinator guidance for No_Tools sessions",
            LLM_Agent_Tests.Test_Coordinator_Guidance_No_Tools'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent fails closed on malformed COYOTE_RECURSION_DEPTH",
            LLM_Agent_Tests.Test_Coordinator_Guidance_Malformed_Depth'
              Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent reuses history across multiple turns in one session",
            LLM_Agent_Tests.Test_Multi_Turn_Same_Session_Carries_History'
              Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent emits model/start/update/end/stats in order",
            LLM_Agent_Tests
              .Test_Event_Sequence_Agent_Start_Through_Session_Stats'
              Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent bills cache-heavy Anthropic usage without negative cost",
            LLM_Agent_Tests.Test_Anthropic_Cache_Heavy_Usage_Billing'
              Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent turns unknown tool calls into tool errors",
            LLM_Agent_Tests
              .Test_Unknown_Tool_Becomes_Error_And_Agent_Continues'
              Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent applies persistent HTTP low-speed settings on Create",
            LLM_Agent_Tests.Test_Create_Applies_HTTP_Low_Speed_Settings'
              Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent retries stalled SSE and succeeds after timeout",
            LLM_Agent_Tests.Test_HTTP_Low_Speed_Timeout_Retry_Succeeds'
              Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent exhausts retries after repeated HTTP low-speed timeouts",
            LLM_Agent_Tests.Test_HTTP_Low_Speed_Timeout_Retry_Exhausts'
              Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent cancels during HTTP low-speed retry backoff",
            LLM_Agent_Tests
              .Test_HTTP_Low_Speed_Timeout_Retry_Can_Be_Cancelled'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent cancels an active stalled HTTP request",
            LLM_Agent_Tests
              .Test_HTTP_Low_Speed_Active_Request_Can_Be_Cancelled'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent retries HTTP 500 errors and succeeds on retry",
            LLM_Agent_Tests.Test_Auto_Retry_On_HTTP_500_Then_Success'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent retries curl transport errors and succeeds on retry",
            LLM_Agent_Tests.Test_Auto_Retry_On_Transport_Error_Then_Success'
              Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent retries Responses overload then succeeds",
            Test_Retry_Responses_Overload_Then_Success'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent reports permanent failure after Responses overload",
            Test_Retry_Responses_Overload_Then_Permanent'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent rolls back partial text on permanent Responses failure",
            Test_Responses_Permanent_Partial_Failure_Cancelled_On_End'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent rolls back after Responses overload exhaustion",
            Test_Retry_Responses_Overload_Exhaustion_Rolls_Back'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent cancels during Responses retry backoff",
            Test_Retry_Responses_Overload_Can_Be_Cancelled'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent does not retry permanent Responses failures",
            Test_Responses_Permanent_Failure_Not_Retried'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent discards failed Responses output and tool calls",
            Test_Responses_Retry_Discards_Partial_Output_And_Tools'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent cancels partial Responses failure at message end",
            Test_Responses_Partial_Failure_Cancelled_On_End'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent cancels partial Responses failure in backoff",
            Test_Responses_Partial_Failure_Cancelled_In_Backoff'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent discards tool calls on permanent Responses failure",
            Test_Responses_Permanent_Failure_Discards_Tool'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent filters encrypted thinking across model switches",
            LLM_Agent_Tests.Test_Compatible_History_Filters_Foreign_Thinking'
              Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent rolls back prompts after non-retryable errors",
            LLM_Agent_Tests.Test_Non_Retryable_Error_Rolls_Back_Prompt'
              Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent rolls back prompts after retry exhaustion",
            LLM_Agent_Tests.Test_Retry_Exhaustion_Rolls_Back_Prompt'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent detects known context-overflow error phrases",
            LLM_Agent_Tests
              .Test_Is_Context_Overflow_Error_Detects_Known_Phrases'
              Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent compacts and retries after a context overflow",
            LLM_Agent_Tests.Test_Overflow_Triggers_Compact_And_Retry'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent gives up after one overflow recovery attempt",
            LLM_Agent_Tests.Test_Overflow_Recovery_Not_Attempted_Twice'
              Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent emits a compaction will-retry event on overflow",
            LLM_Agent_Tests.Test_Overflow_Will_Retry_Event_Emitted'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent Compact replaces old history with a summary message",
            LLM_Agent_Tests.Test_Compact_Produces_Summary_Message'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent Compact emits compaction start and end events",
            LLM_Agent_Tests.Test_Compact_Emits_Start_And_End_Events'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent Compact aborts cleanly on very short history",
            LLM_Agent_Tests.Test_Compact_Short_History_Aborts'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent Compact persists a resumable compaction entry",
            LLM_Agent_Tests.Test_Compact_Persists_Entry'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent auto-compacts when the context threshold is reached",
            LLM_Agent_Tests.Test_Auto_Compact_Fires_At_Threshold'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent skips auto-compaction below the context threshold",
            LLM_Agent_Tests.Test_Auto_Compact_Does_Not_Fire_Below_Threshold'
              Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent persists threshold-triggered compaction entries",
            LLM_Agent_Tests
              .Test_Auto_Compact_Session_Persisted_After_Threshold'
              Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent Set_Compact_Settings Enabled=False prevents compaction",
            LLM_Agent_Tests.Test_Set_Compact_Settings_Disabled'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent Compact survives a session reload round-trip",
            LLM_Agent_Tests.Test_Compact_Then_Resume'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("[live] LLM.Agent Compact summarises a GitHub Copilot conversation",
            LLM_Agent_Tests.Test_Compact_Live_Summarises_Conversation'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("Tool result contains [coyote: turn=...] stats footer",
            LLM_Agent_Tests.Test_Tool_Result_Has_Stats_Footer'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("Stats footer appears only on last tool in a batch",
            LLM_Agent_Tests.Test_Stats_Footer_Only_On_Last_Tool_In_Batch'
              Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("Image tool results have no stats footer appended",
            LLM_Agent_Tests.Test_Image_Tool_Result_No_Footer'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent pause fires at turn boundary and resumes normally",
            LLM_Agent_Tests.Test_Pause_Fires_At_Turn_Boundary'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent Request_Abort while paused exits with Was_Aborted",
            LLM_Agent_Tests.Test_Stop_While_Paused'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent abort during provider thinking closes the block",
            LLM_Agent_Tests.Test_Abort_During_Thinking'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent steering applies FIFO after a tool batch",
            LLM_Agent_Tests.Test_Steering_FIFO_After_Tool_Batch'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent steering applies FIFO from a paused boundary",
            LLM_Agent_Tests.Test_Steering_Applied_After_Pause'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent steering rejects queued input when stopped",
            LLM_Agent_Tests.Test_Steering_Rejected_When_Stopped_While_Queued'
              Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent steering inbox accepts images within its byte budget",
            LLM_Agent_Tests.Test_Steering_Inbox_Images'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent image steering reaches the next request",
            LLM_Agent_Tests.Test_Steering_Image_After_Text'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent Set_Sandbox_Profile and Current_Sandbox round-trip",
            LLM_Agent_Tests.Test_Sandbox_Set_And_Get'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent COYOTE_SANDBOX_PROFILE inherited by Create",
            LLM_Agent_Tests.Test_Sandbox_Env_Var_Inherited'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent sandbox defaults to empty without env var",
            LLM_Agent_Tests.Test_Sandbox_Default_Empty'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent persistent sandbox default from settings",
            LLM_Agent_Tests.Test_Sandbox_Default_From_Settings'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent restores sandbox profile on session resume",
            LLM_Agent_Tests.Test_Sandbox_Profile_Restored_On_Resume'Access));
      Result.Add_Test
        (LLM_Agent_Caller.Create
           ("LLM.Agent restores and clears sandbox profile on session switch",
            LLM_Agent_Tests
              .Test_Sandbox_Profile_Restored_And_Cleared_On_Switch'
              Access));

      return Result;
   end Suite;

end LLM_Agent_Tests;
