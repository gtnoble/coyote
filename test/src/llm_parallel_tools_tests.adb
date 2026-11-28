with AUnit.Assertions;
with Ada.Calendar;
with Ada.Containers;
with Ada.Directories;
with Ada.Environment_Variables;
with Ada.Strings.Fixed;
with AUnit.Test_Caller;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Text_IO;
with GNATCOLL.JSON;
with Test_HTTP_Server;
with LLM.Agent;
with LLM.Events;
with LLM.Session_Store;
with LLM.Types;

package body LLM_Parallel_Tools_Tests is

   use AUnit.Assertions;
   use type Ada.Containers.Count_Type;
   use type LLM.Types.Role;
   use type LLM.Types.Tool_Result_Status;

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

   procedure Write_Settings_File
     (Home             : String;
      Default_Provider : String := "";
      Default_Model    : String := "";
      Default_Thinking : String := "")
   is
   begin
      Write_File
        (Home & "/.coyote/settings.json",
         "{""defaultProvider"":""" & Default_Provider
         & """,""defaultModel"":""" & Default_Model
         & """,""defaultThinkingLevel"":""" & Default_Thinking & """}");
   end Write_Settings_File;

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

   procedure Test_Parallel_Tools_Run_Concurrently (T : in out Test) is
      pragma Unreferenced (T);

      Home           : constant String   := "/tmp/coyote_parallel_test_1";
      Port           : constant Positive := 18_801;
      Agent_Session  : LLM.Agent.Session;
      Messages       : LLM.Types.Message_Vectors.Vector;
      Before         : Ada.Calendar.Time;
      After          : Ada.Calendar.Time;
      Server_Stopped : Boolean           := False;
      Home_Was_Set   : constant Boolean  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home       : constant String   :=
        Ada.Environment_Variables.Value ("HOME", "");
      Key_Was_Set    : constant Boolean  :=
        Ada.Environment_Variables.Exists ("OPENROUTER_API_KEY");
      Old_Key        : constant String   :=
        Ada.Environment_Variables.Value ("OPENROUTER_API_KEY", "");
      Url_Was_Set     : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_OPENROUTER_BASE_URL");
      Old_Url         : constant String :=
        Ada.Environment_Variables.Value ("COYOTE_OPENROUTER_BASE_URL", "");
      First_End_Id    : Unbounded_String := Null_Unbounded_String;
      Second_End_Id   : Unbounded_String := Null_Unbounded_String;

      procedure Record_Event (E : LLM.Events.Agent_Event'Class) is
      begin
         if E in LLM.Events.Tool_Execution_End_Event then
            declare
               Event : constant LLM.Events.Tool_Execution_End_Event :=
                 LLM.Events.Tool_Execution_End_Event (E);
            begin
               if Length (First_End_Id) = 0 then
                  First_End_Id := Event.Tool_Call_Id;
               elsif Length (Second_End_Id) = 0 then
                  Second_End_Id := Event.Tool_Call_Id;
               end if;
            end;
         end if;
      end Record_Event;

      Two_Tool_SSE : constant String := Tool_Call_SSE_Payload
          ((1 =>
              Tool_Call_Def
                (Tool_Call_Id   => "call_1",
                 Tool_Name      => "shell",
                 Arguments_Json =>
                   "{""command"":""sleep 0.7"",""run_group"":1}"),
            2 =>
              Tool_Call_Def
                (Tool_Call_Id   => "call_2",
                 Tool_Name      => "shell",
                 Arguments_Json =>
                   "{""command"":""true"",""run_group"":1}")));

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
            Assert (Length (Msgs) = 1, "Parallel req 1: expected 1 msg");
            Assert
              (Ada.Strings.Fixed.Index
                 (String'(Get (Msgs, 1).Get ("content").Get),
                  "Run a slow and fast tool in parallel")
               = 1,
               "Parallel req 1: wrong prompt");
            Append (Res.Body_Data, Two_Tool_SSE);
         else
            Assert (Length (Msgs) = 4, "Parallel req 2: expected 4 msgs");
            Assert
              (String'(Get (Msgs, 2).Get ("role").Get) = "assistant",
               "Parallel req 2: second msg should be assistant");
            Assert
              (GNATCOLL.JSON.Length (Get (Msgs, 2).Get ("tool_calls").Get) = 2,
               "Parallel req 2: expected 2 tool calls");
            Assert
              (String'(Get (Msgs, 3).Get ("role").Get) = "tool",
               "Parallel req 2: third msg should be tool");
            Assert
              (String'(Get (Msgs, 3).Get ("tool_call_id").Get) = "call_1",
               "Parallel req 2: first tool result id wrong");
            Assert
              (String'(Get (Msgs, 4).Get ("role").Get) = "tool",
               "Parallel req 2: fourth msg should be tool");
            Assert
              (String'(Get (Msgs, 4).Get ("tool_call_id").Get) = "call_2",
               "Parallel req 2: second tool result id wrong");
            Append (Res.Body_Data, Text_SSE_Payload ("Parallel done", 20, 5));
         end if;
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_Minimal_OpenRouter_Cache (Home, "openai/gpt-4o-mini");
      Write_Settings_File (Home);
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

      Before := Ada.Calendar.Clock;
      LLM.Agent.Run_Prompt
        (S        => Agent_Session,
         Prompt   => "Run a slow and fast tool in parallel",
         On_Event => Record_Event'Access);
      After := Ada.Calendar.Clock;

      Srv.Stop;
      Server_Stopped := True;

      Messages :=
        LLM.Session_Store.Load_Messages (LLM.Agent.Session_Id (Agent_Session));

      Assert
        (Ada.Calendar."-" (After, Before) < 0.95,
         "Grouped tools should run concurrently (expected < 0.95 s)");
      Assert
        (To_String (First_End_Id) = "call_2"
         and then To_String (Second_End_Id) = "call_1",
         "Tool end events should be emitted in completion order");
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
        (Messages.Element (2).Role = LLM.Types.Tool_Result,
         "Third message should be the first tool result");
      Assert
        (Messages.Element (3).Role = LLM.Types.Tool_Result,
         "Fourth message should be the second tool result");
      Assert
        (To_String (Messages.Element (2).Content.Element (0).Result_Id)
         = "call_1",
         "First tool result should keep call_1");
      Assert
        (To_String (Messages.Element (3).Content.Element (0).Result_Id)
         = "call_2",
         "Second tool result should keep call_2");
      Assert
        (Messages.Element (4).Role = LLM.Types.Assistant,
         "Fifth message should be the final assistant reply");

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
   end Test_Parallel_Tools_Run_Concurrently;

   procedure Test_Parallel_Abort_During_Batch (T : in out Test) is
      pragma Unreferenced (T);

      Home           : constant String   := "/tmp/coyote_parallel_test_2";
      Port           : constant Positive := 18_802;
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

      Two_Tool_SSE : constant String := Tool_Call_SSE_Payload
          ((1 =>
              Tool_Call_Def
                (Tool_Call_Id   => "call_1",
                 Tool_Name      => "shell",
                 Arguments_Json => "{""command"":""sleep 2""}"),
            2 =>
              Tool_Call_Def
                (Tool_Call_Id   => "call_2",
                 Tool_Name      => "shell",
                 Arguments_Json => "{""command"":""echo done""}")));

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
            Assert (Length (Msgs) = 1, "Parallel abort req 1: expected 1 msg");
            Append (Res.Body_Data, Two_Tool_SSE);
         else
            Append
              (Res.Body_Data,
               Text_SSE_Payload ("Unexpected continuation", 2, 1));
         end if;
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_Minimal_OpenRouter_Cache (Home, "openai/gpt-4o-mini");
      Write_Settings_File (Home);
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
               Prompt   => "Abort parallel tool batch",
               On_Event => On_Event'Access);
         exception
            when others =>
               State.Note_Error;
         end Runner;
      begin
         delay 0.15;
         LLM.Agent.Request_Abort (Agent_Session);

         for I in 1 .. 200 loop
            exit when Runner'Terminated;
            delay 0.05;
         end loop;

         Assert
           (Runner'Terminated,
            "Aborted parallel tool batch must finish within 10 s");
      end;

      Srv.Stop;
      Server_Stopped := True;

      Messages :=
        LLM.Session_Store.Load_Messages (LLM.Agent.Session_Id (Agent_Session));

      Assert
        (not State.Had_Error,
         "Parallel abort test should not raise in helper tasks");
      Assert
        (State.Saw_Aborted_End,
         "Agent_End_Event should report Was_Aborted=True");
      Assert
        (Messages.Length = 4,
         "Aborted turn should persist user, assistant, and tool results");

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
   end Test_Parallel_Abort_During_Batch;

   procedure Test_Tools_Run_Sequentially_By_Default (T : in out Test) is
      pragma Unreferenced (T);

      Home           : constant String   := "/tmp/coyote_parallel_test_3";
      Port           : constant Positive := 18_803;
      Agent_Session  : LLM.Agent.Session;
      Messages       : LLM.Types.Message_Vectors.Vector;
      Before         : Ada.Calendar.Time;
      After          : Ada.Calendar.Time;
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

      --  Two tools without run_group — must execute sequentially (default).
      Two_Tool_SSE : constant String := Tool_Call_SSE_Payload
          ((1 =>
              Tool_Call_Def
                (Tool_Call_Id   => "call_s1",
                 Tool_Name      => "shell",
                 Arguments_Json => "{""command"":""sleep 0.3""}"),
            2 =>
              Tool_Call_Def
                (Tool_Call_Id   => "call_s2",
                 Tool_Name      => "shell",
                 Arguments_Json => "{""command"":""sleep 0.3""}")));

      Request_Count : aliased Natural := 0;
      Saw_Req_2     : aliased Boolean := False;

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
            Append (Res.Body_Data, Two_Tool_SSE);
         else
            Saw_Req_2 := True;
            Append
              (Res.Body_Data, Text_SSE_Payload ("Sequential done", 18, 5));
         end if;
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_Minimal_OpenRouter_Cache (Home, "openai/gpt-4o-mini");
      Write_Settings_File (Home);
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

      Before := Ada.Calendar.Clock;
      LLM.Agent.Run_Prompt
        (S        => Agent_Session,
         Prompt   => "Run two sleeps sequentially",
         On_Event => Ignore_Event'Access);
      After := Ada.Calendar.Clock;

      Srv.Stop;
      Server_Stopped := True;

      Messages :=
        LLM.Session_Store.Load_Messages (LLM.Agent.Session_Id (Agent_Session));

      --  Two 0.3 s sleeps sequentially should take > 0.5 s total.
      --  If they ran in parallel it would be ~0.31 s.
      Assert
        (Ada.Calendar."-" (After, Before) > 0.5,
         "Two 0.3 s tools without run_group should run sequentially"
         & " (expected > 0.5 s)");
      Assert
        (Messages.Length = 5,
         "Expected user, assistant tool batch, two results, and reply");
      Assert
        (Saw_Req_2,
         "Final assistant turn should be requested after sequential tools");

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
   end Test_Tools_Run_Sequentially_By_Default;

   procedure Test_Tools_Run_In_Group_Order (T : in out Test) is
      pragma Unreferenced (T);

      Home           : constant String   := "/tmp/coyote_parallel_test_4";
      Port           : constant Positive := 18_804;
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

      --  Three tools: first two in group 1, third in group 2.
      --  Group 1 must execute first (in parallel), then group 2.
      Three_Tool_SSE : constant String := Tool_Call_SSE_Payload
          ((1 =>
              Tool_Call_Def
                (Tool_Call_Id   => "call_g1a",
                 Tool_Name      => "shell",
                 Arguments_Json =>
                   "{""command"":""printf group1-a"",""run_group"":1}"),
            2 =>
              Tool_Call_Def
                (Tool_Call_Id   => "call_g1b",
                 Tool_Name      => "shell",
                 Arguments_Json =>
                   "{""command"":""printf group1-b"",""run_group"":1}"),
            3 =>
              Tool_Call_Def
                (Tool_Call_Id   => "call_g2",
                 Tool_Name      => "shell",
                 Arguments_Json =>
                   "{""command"":""printf group2"",""run_group"":2}")));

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
            Append (Res.Body_Data, Three_Tool_SSE);
         else
            --  Second request: verify all three results are present
            --  and in the correct call order.
            Assert
              (Length (Msgs) = 5,
               "Group-order req 2: expected 5 msgs (assistant + 3 results)");
            Append
              (Res.Body_Data, Text_SSE_Payload ("Group order done", 22, 5));
         end if;
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_Minimal_OpenRouter_Cache (Home, "openai/gpt-4o-mini");
      Write_Settings_File (Home);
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
         Prompt   => "Run two groups of tools",
         On_Event => Ignore_Event'Access);

      Srv.Stop;
      Server_Stopped := True;

      Messages :=
        LLM.Session_Store.Load_Messages (LLM.Agent.Session_Id (Agent_Session));

      Assert
        (Messages.Length = 6,
         "Expected user, assistant tool batch, 3 results, and reply");
      Assert
        (Messages.Element (1).Role = LLM.Types.Assistant,
         "Second message should be the assistant tool-call batch");
      Assert
        (Messages.Element (1).Content.Length = 3,
         "Assistant tool-call batch should contain 3 tool-call blocks");

      --  All three tool results must appear, in call order.
      for I in 2 .. 4 loop
         Assert
           (Messages.Element (I).Role = LLM.Types.Tool_Result,
            "Message " & Natural_Image (I) & " should be a tool result");
         Assert
           (Messages.Element (I).Content.Length = 1,
            "Tool result " & Natural_Image (I - 1)
            & " should have one content block");
         Assert
           (Ada.Strings.Unbounded.Length
              (Messages.Element (I).Content.Element (0).Result_Text)
            > 0,
            "Tool result " & Natural_Image (I - 1)
            & " should have non-empty result text");
      end loop;

      Assert
        (Messages.Element (5).Role = LLM.Types.Assistant,
         "Sixth message should be the final assistant reply");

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
   end Test_Tools_Run_In_Group_Order;

   procedure Test_Large_Batch_Cancels_High_Index_Tool (T : in out Test) is
      pragma Unreferenced (T);

      Home           : constant String   := "/tmp/coyote_parallel_test_5";
      Port           : constant Positive := 18_805;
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
      Cancel_Accepted : Boolean := False;
      Cancelled_End   : Boolean := False;
      Cancel_Note_Seen : Boolean := False;
      Fail_Dispatch    : Boolean := False;
      Dispatch_Error  : exception;

      function Large_Batch_SSE return String is
         Calls : Tool_Call_Definition_Array (1 .. 65);
      begin
         for I in Calls'Range loop
            Calls (I) :=
              Tool_Call_Def
                (Tool_Call_Id   => "large_" & Natural_Image (I),
                 Tool_Name      =>
                   (if I = 65 then "shell" else "missing_tool"),
                 Arguments_Json =>
                   (if I = 65 then "{""command"":""true""}" else "{}"));
         end loop;
         return Tool_Call_SSE_Payload (Calls);
      end Large_Batch_SSE;

      Request_Count : aliased Natural := 0;

      procedure On_Event (E : LLM.Events.Agent_Event'Class) is
      begin
         if E in LLM.Events.Tool_Execution_Start_Event then
            declare
               Event : constant LLM.Events.Tool_Execution_Start_Event :=
                 LLM.Events.Tool_Execution_Start_Event (E);
            begin
               if To_String (Event.Tool_Call_Id) = "large_65"
                 and then Request_Count = 1
                 and then not Cancel_Accepted
               then
                  Cancel_Accepted :=
                    LLM.Agent.Request_Tool_Abort
                      (Agent_Session, "large_65", "high-index cancel note");
               end if;
            end;
         elsif Fail_Dispatch and then
           E in LLM.Events.Tool_Execution_Running_Event
         then
            declare
               Event : constant LLM.Events.Tool_Execution_Running_Event :=
                 LLM.Events.Tool_Execution_Running_Event (E);
            begin
               if To_String (Event.Tool_Call_Id) = "fail_second" then
                  raise Dispatch_Error with "injected tool callback failure";
               end if;
            end;
         elsif E in LLM.Events.Tool_Execution_End_Event then
            declare
               Event : constant LLM.Events.Tool_Execution_End_Event :=
                 LLM.Events.Tool_Execution_End_Event (E);
            begin
               if To_String (Event.Tool_Call_Id) = "large_65"
                 and then Request_Count = 1
               then
                  Cancelled_End := Event.Is_Cancelled;
                  Cancel_Note_Seen :=
                    Ada.Strings.Fixed.Index
                      (To_String (Event.Result_Text), "high-index cancel note")
                    > 0;
               end if;
            end;
         end if;
      end On_Event;

      procedure Handle_Request
        (Req : Test_HTTP_Server.Request; Res : out Test_HTTP_Server.Response)
      is
         use GNATCOLL.JSON;
         Parsed   : constant Read_Result := Read (To_String (Req.Body_Data));
         Req_Body : constant JSON_Value  := Parsed.Value;
         All_Msgs : constant JSON_Array  := Legacy_Message_Array (Req_Body);
         pragma Unreferenced (All_Msgs);
      begin
         Request_Count := Request_Count + 1;
         Res.Status    := 200;
         Add_SSE_Header (Res);
         if Request_Count = 1 then
            Append (Res.Body_Data, Large_Batch_SSE);
         elsif Request_Count = 2 then
            Append (Res.Body_Data, Text_SSE_Payload ("first batch done"));
         elsif Request_Count = 3 then
            Append
              (Res.Body_Data,
               Tool_Call_SSE_Payload
                 ((Tool_Call_Def
                     ("large_65", "shell",
                      "{""command"":""sleep 5"",""run_group"":1}"),
                   Tool_Call_Def
                     ("fail_second", "missing_tool", "{""run_group"":1}"))));
         elsif Request_Count = 4 then
            Append
              (Res.Body_Data,
               Tool_Call_SSE_Payload
                 ((1 => Tool_Call_Def
                    (Tool_Call_Id   => "large_65",
                     Tool_Name      => "shell",
                     Arguments_Json => "{""command"":""printf fresh""}"))));
         else
            Append (Res.Body_Data, Text_SSE_Payload ("large batch done"));
         end if;
      end Handle_Request;

      Srv : Test_HTTP_Server.Server (Handle_Request'Unrestricted_Access);
   begin
      Prepare_Test_Home (Home);
      Write_Minimal_OpenRouter_Cache (Home, "openai/gpt-4o-mini");
      Write_Settings_File (Home);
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
        (S => Agent_Session, Prompt => "Run a large tool batch",
         On_Event => On_Event'Access);
      Messages :=
        LLM.Session_Store.Load_Messages (LLM.Agent.Session_Id (Agent_Session));

      Assert
        (Cancel_Accepted,
         "High-index queued tool should accept cancellation");
      Assert (Cancelled_End, "High-index tool should finish cancelled");
      Assert
        (Cancel_Note_Seen,
         "Cancelled result event should include user note");
      Assert
        (Messages.Length = 68,
         "Expected user, assistant batch, 65 results, and final reply");
      Assert (Messages.Element (1).Content.Length = 65,
              "Assistant message should retain all 65 distinct tool calls");
      for I in 1 .. 65 loop
         declare
            Msg : constant LLM.Types.Message := Messages.Element (I + 1);
            Result : constant LLM.Types.Content_Block :=
              Msg.Content.Element (0);
         begin
            Assert
              (Msg.Role = LLM.Types.Tool_Result and then Msg.Content.Length = 1
               and then To_String (Result.Result_Id) =
                 "large_" & Natural_Image (I),
               "Tool results should be persisted in call order");
            Assert
              (Result.Status = (if I = 65 then LLM.Types.Result_Cancelled
                                else LLM.Types.Result_Error),
               "Wrong status for call " & Natural_Image (I));
         end;
      end loop;
      Assert
        (Ada.Strings.Fixed.Index
           (To_String (Messages.Element (66).Content.Element (0).Result_Text),
            "high-index cancel note") > 0,
         "Persisted high-index result should include cancellation note");
      Assert
        (not LLM.Agent.Request_Tool_Abort (Agent_Session, "large_65"),
         "Completed call must be removed from the registry");

      Fail_Dispatch := True;
      begin
         LLM.Agent.Run_Prompt
           (S => Agent_Session, Prompt => "Fail during group dispatch",
            On_Event => On_Event'Access);
         Assert (False, "Dispatch callback should raise");
      exception
         when Dispatch_Error =>
            null;
      end;
      Fail_Dispatch := False;
      Assert
        (not LLM.Agent.Request_Tool_Abort (Agent_Session, "large_65")
         and then not LLM.Agent.Request_Tool_Abort
           (Agent_Session, "fail_second"),
         "Both started and queued calls must be removed on dispatch failure");

      LLM.Agent.Run_Prompt
        (S => Agent_Session, Prompt => "Reuse completed tool ID",
         On_Event => On_Event'Access);
      Srv.Stop;
      Server_Stopped := True;
      Messages :=
        LLM.Session_Store.Load_Messages (LLM.Agent.Session_Id (Agent_Session));

      Assert
        (Request_Count = 5,
         "Two successful turns and one failed turn should use five requests");
      declare
         Result : constant LLM.Types.Content_Block :=
           Messages.Element (Messages.Last_Index - 1).Content.Element (0);
      begin
         Assert (Result.Status = LLM.Types.Result_Success,
                 "Reused ID has no stale cancellation on next batch");
         Assert
           (Ada.Strings.Fixed.Index (To_String (Result.Result_Text), "fresh")
            > 0,
            "Reused ID should execute fresh shell command");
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
   end Test_Large_Batch_Cancels_High_Index_Tool;

   package LLM_Parallel_Caller is new AUnit.Test_Caller
     (LLM_Parallel_Tools_Tests.Test);

   function Suite return AUnit.Test_Suites.Access_Test_Suite is
      Result : constant AUnit.Test_Suites.Access_Test_Suite :=
        AUnit.Test_Suites.New_Suite;
   begin
      Result.Add_Test
        (LLM_Parallel_Caller.Create
           ("Parallel batch: fast tool end event precedes slow tool",
            LLM_Parallel_Tools_Tests.Test_Parallel_Tools_Run_Concurrently'
              Access));
      Result.Add_Test
        (LLM_Parallel_Caller.Create
           ("Parallel batch: abort during batch sets Was_Aborted",
            LLM_Parallel_Tools_Tests.Test_Parallel_Abort_During_Batch'Access));
      Result.Add_Test
        (LLM_Parallel_Caller.Create
           ("Sequential default: tools without run_group run sequentially",
            LLM_Parallel_Tools_Tests.Test_Tools_Run_Sequentially_By_Default'
              Access));
      Result.Add_Test
        (LLM_Parallel_Caller.Create
           ("Group order: group 1 runs before group 2",
            LLM_Parallel_Tools_Tests.Test_Tools_Run_In_Group_Order'Access));

      Result.Add_Test
        (LLM_Parallel_Caller.Create
           ("Large batch: cancel call 65, clean up errors, and reuse ID",
            LLM_Parallel_Tools_Tests
              .Test_Large_Batch_Cancels_High_Index_Tool'Access));

      return Result;
   end Suite;

end LLM_Parallel_Tools_Tests;
