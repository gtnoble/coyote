with AUnit.Assertions;
with AUnit.Test_Caller;
with Ada.Directories;
with Ada.Environment_Variables;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Text_IO;
with Coyote_App;
with Coyote_App.Frontend;
with Coyote_App.History;
with Coyote_Turn_Summaries;
with LLM.Session_Store;
with LLM.Types;
with Session_Fixture;

package body Coyote_App_History_Tests is

   use AUnit.Assertions;
   use type Coyote_App.Frontend.Footer_Kind;
   use type Coyote_App.Frontend.Tool_Status;

   type Text_Block_Array is
     array (Positive range 1 .. 8) of Unbounded_String;

   type Tool_Event_Array is array (Positive range 1 .. 8) of Unbounded_String;

   type Tool_Status_Array is
     array (Positive range 1 .. 8) of Coyote_App.Frontend.Tool_Status;

   type Tool_End_Status_Array is
     array (Positive range 1 .. 8) of Coyote_App.Frontend.Tool_End_Status;

   type Footer_Kind_Array is
     array (Positive range 1 .. 8) of Coyote_App.Frontend.Footer_Kind;

   type Footer_Data_Array is
     array (Positive range 1 .. 8) of Coyote_Turn_Summaries.Snapshot;

   type Recorder is new Coyote_App.Frontend.Instance with record
      Source_Directory       : Unbounded_String;
      Tool_Source_Directory  : Unbounded_String;
      Source_Set_Before_Text : Boolean := False;
      Text_Block_Count       : Natural := 0;
      Text_Block_Texts       : Text_Block_Array :=
        (others => Null_Unbounded_String);
      Begin_Tool_Count       : Natural := 0;
      Begin_Tool_Ids         : Tool_Event_Array :=
        (others => Null_Unbounded_String);
      Begin_Tool_Statuses    : Tool_Status_Array :=
        (others => Coyote_App.Frontend.Running);
      End_Tool_Count         : Natural := 0;
      End_Tool_Ids           : Tool_Event_Array :=
        (others => Null_Unbounded_String);
      End_Tool_Statuses      : Tool_End_Status_Array :=
        (others => Coyote_App.Frontend.Success);
      End_Tool_Results       : Tool_Event_Array :=
        (others => Null_Unbounded_String);
      Footer_Count           : Natural := 0;
      Footer_Kinds           : Footer_Kind_Array :=
        (others => Coyote_App.Frontend.Final_Footer);
      Footer_Texts           : Text_Block_Array :=
        (others => Null_Unbounded_String);
      Footer_Summaries       : Text_Block_Array :=
        (others => Null_Unbounded_String);
      Footer_Data            : Footer_Data_Array :=
        (others => (others => <>));
   end record;

   overriding procedure Set_Source_Directory
     (F : in out Recorder; Directory : String);
   overriding procedure Set_Status
     (F : in out Recorder; Text : String);
   overriding procedure Set_Mode
     (F : in out Recorder; Mode : Coyote_App.Frontend.Run_Mode);
   overriding procedure Append_Text
     (F : in out Recorder; Text : String);
   overriding procedure End_Text_Block (F : in out Recorder);
   overriding procedure Begin_Thinking (F : in out Recorder);
   overriding procedure Append_Thinking
     (F : in out Recorder; Text : String);
   overriding procedure End_Thinking (F : in out Recorder);
   overriding procedure Begin_Tool
     (F               : in out Recorder;
      Name            : String;
      Args_Json       : String;
      Session_Id      : String;
      Tool_Id         : String;
      Model           : String := "";
      Source_Directory : String := "";
      Session_Start   : String := "";
      Turn_Index      : Positive := 1;
      Call_In_Turn    : Positive := 1;
      Initial_Status  : Coyote_App.Frontend.Tool_Status :=
        Coyote_App.Frontend.Running);
   overriding procedure Set_Tool_Status
     (F       : in out Recorder;
      Tool_Id : String;
      Status  : Coyote_App.Frontend.Tool_Status);
   overriding procedure End_Tool
     (F           : in out Recorder;
      Tool_Id     : String;
      Status      : Coyote_App.Frontend.Tool_End_Status;
      Result_Text : String := "";
      Media_Type  : String := "");
   overriding procedure Append_Turn_Footer
     (F       : in out Recorder;
      Text    : String;
      Kind    : Coyote_App.Frontend.Footer_Kind :=
        Coyote_App.Frontend.Final_Footer;
      Summary : String := "";
      Data    : Coyote_Turn_Summaries.Snapshot := (others => <>));
   overriding procedure Append_Fork_Action
     (F      : in out Recorder;
      UUID   : String;
      Turn_N : Positive;
      Step_N : Natural := 0);
   overriding procedure Append_Notice
     (F    : in out Recorder;
      Kind : Coyote_App.Frontend.Notice_Kind;
      Text : String);
   overriding procedure Show_Detail
     (F       : in out Recorder;
      Title   : String;
      Content : String);
   overriding function Read_Prompt (F : in out Recorder) return String;
   overriding procedure Shutdown (F : in out Recorder);

   overriding
   procedure Set_Source_Directory
     (F : in out Recorder; Directory : String) is
   begin
      F.Source_Directory := To_Unbounded_String (Directory);
   end Set_Source_Directory;

   overriding
   procedure Set_Status
     (F : in out Recorder; Text : String) is
   begin
      null;
   end Set_Status;

   overriding
   procedure Set_Mode
     (F : in out Recorder; Mode : Coyote_App.Frontend.Run_Mode) is
   begin
      null;
   end Set_Mode;

   overriding
   procedure Append_Text
     (F : in out Recorder; Text : String) is
   begin
      F.Source_Set_Before_Text := Length (F.Source_Directory) > 0;
      F.Text_Block_Count := F.Text_Block_Count + 1;
      if F.Text_Block_Count <= F.Text_Block_Texts'Last then
         F.Text_Block_Texts (F.Text_Block_Count) :=
           To_Unbounded_String (Text);
      end if;
   end Append_Text;

   overriding
   procedure End_Text_Block (F : in out Recorder) is
   begin
      null;
   end End_Text_Block;

   overriding
   procedure Begin_Thinking (F : in out Recorder) is
   begin
      null;
   end Begin_Thinking;

   overriding
   procedure Append_Thinking
     (F : in out Recorder; Text : String) is
   begin
      null;
   end Append_Thinking;

   overriding
   procedure End_Thinking (F : in out Recorder) is
   begin
      null;
   end End_Thinking;

   overriding
   procedure Begin_Tool
     (F               : in out Recorder;
      Name            : String;
      Args_Json       : String;
      Session_Id      : String;
      Tool_Id         : String;
      Model           : String := "";
      Source_Directory : String := "";
      Session_Start   : String := "";
      Turn_Index      : Positive := 1;
      Call_In_Turn    : Positive := 1;
      Initial_Status  : Coyote_App.Frontend.Tool_Status :=
        Coyote_App.Frontend.Running) is
   begin
      F.Tool_Source_Directory := To_Unbounded_String (Source_Directory);
      F.Begin_Tool_Count := F.Begin_Tool_Count + 1;
      if F.Begin_Tool_Count <= F.Begin_Tool_Ids'Last then
         F.Begin_Tool_Ids (F.Begin_Tool_Count) :=
           To_Unbounded_String (Tool_Id);
         F.Begin_Tool_Statuses (F.Begin_Tool_Count) := Initial_Status;
      end if;
   end Begin_Tool;

   overriding
   procedure Set_Tool_Status
     (F       : in out Recorder;
      Tool_Id : String;
      Status  : Coyote_App.Frontend.Tool_Status) is
   begin
      null;
   end Set_Tool_Status;

   overriding
   procedure End_Tool
     (F           : in out Recorder;
      Tool_Id     : String;
      Status      : Coyote_App.Frontend.Tool_End_Status;
      Result_Text : String := "";
      Media_Type  : String := "") is
   begin
      F.End_Tool_Count := F.End_Tool_Count + 1;
      if F.End_Tool_Count <= F.End_Tool_Ids'Last then
         F.End_Tool_Ids (F.End_Tool_Count) :=
           To_Unbounded_String (Tool_Id);
         F.End_Tool_Statuses (F.End_Tool_Count) := Status;
         F.End_Tool_Results (F.End_Tool_Count) :=
           To_Unbounded_String (Result_Text);
      end if;
   end End_Tool;

   overriding
   procedure Append_Turn_Footer
     (F       : in out Recorder;
      Text    : String;
      Kind    : Coyote_App.Frontend.Footer_Kind :=
        Coyote_App.Frontend.Final_Footer;
      Summary : String := "";
      Data    : Coyote_Turn_Summaries.Snapshot := (others => <>)) is
   begin
      F.Footer_Count := F.Footer_Count + 1;
      if F.Footer_Count <= F.Footer_Kinds'Last then
         F.Footer_Kinds (F.Footer_Count) := Kind;
         F.Footer_Texts (F.Footer_Count) := To_Unbounded_String (Text);
         F.Footer_Summaries (F.Footer_Count) :=
           To_Unbounded_String (Summary);
         F.Footer_Data (F.Footer_Count) := Data;
      end if;
   end Append_Turn_Footer;

   overriding
   procedure Append_Fork_Action
     (F      : in out Recorder;
      UUID   : String;
      Turn_N : Positive;
      Step_N : Natural := 0) is
   begin
      null;
   end Append_Fork_Action;

   overriding
   procedure Append_Notice
     (F    : in out Recorder;
      Kind : Coyote_App.Frontend.Notice_Kind;
      Text : String) is
   begin
      null;
   end Append_Notice;

   overriding
   procedure Show_Detail
     (F       : in out Recorder;
      Title   : String;
      Content : String) is
   begin
      null;
   end Show_Detail;

   overriding
   function Read_Prompt (F : in out Recorder) return String is
   begin
      return "";
   end Read_Prompt;

   overriding
   procedure Shutdown (F : in out Recorder) is
   begin
      null;
   end Shutdown;

   function Assistant_JSON (Text : String) return String is
   begin
      return "{""role"":""assistant"",""content"":[{""type"":""text"""
        & ",""text"":"""
        & Text
        & """}],""usage"":{},""stopReason"":""stop"""
        & "}";
   end Assistant_JSON;

   procedure Append_Assistant_Record
     (Home        : String;
      Cwd_Slug    : String;
      UUID        : String;
      Text        : String;
      Stop_Reason : String;
      Usage_Json  : String)
   is
      File : Ada.Text_IO.File_Type;
   begin
      Ada.Text_IO.Open
        (File, Ada.Text_IO.Append_File,
         Session_Fixture.Session_File_Path (Home, Cwd_Slug, UUID));
      Ada.Text_IO.Put_Line
        (File,
         "{""role"":""assistant"",""provider"":""anthropic"""
         & ",""model"":""m1"","
         & """content"":[{""type"":""text"",""text"":"""
         & Text
         & """}]"
         & (if Usage_Json'Length > 0 then ",""usage"":" & Usage_Json
            else "")
         & ",""stopReason"":"""
         & Stop_Reason
         & """}");
      Ada.Text_IO.Close (File);
   exception
      when others =>
         if Ada.Text_IO.Is_Open (File) then
            Ada.Text_IO.Close (File);
         end if;
         raise;
   end Append_Assistant_Record;

   procedure Append_Result_Status
     (Home     : String;
      Cwd_Slug : String;
      UUID     : String;
      Tool_Id  : String;
      Result   : String;
      Status   : String);

   procedure Test_Legacy_Format_Metadata_Ignored
     (T : in out Test)
   is
      pragma Unreferenced (T);
      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String :=
        Ada.Environment_Variables.Value ("HOME", "");
      Root         : constant String := "/tmp/coyote_history_format_test";
      Session_Id   : Unbounded_String;
      Path         : Unbounded_String;
      File         : Ada.Text_IO.File_Type;
      Frontend     : Recorder;
      State        : Coyote_App.App_State;
   begin
      if Ada.Directories.Exists (Root) then
         Ada.Directories.Delete_Tree (Root);
      end if;
      Ada.Directories.Create_Path (Root & "/.coyote");
      Ada.Environment_Variables.Set ("HOME", Root);

      Session_Id := To_Unbounded_String
        (LLM.Session_Store.Create_Session ("/tmp"));
      Path := To_Unbounded_String
        (LLM.Session_Store.Session_File_Path (To_String (Session_Id)));
      Ada.Text_IO.Open
        (File, Ada.Text_IO.Append_File, To_String (Path));
      Ada.Text_IO.Put_Line
        (File, "{""role"":""user"",""content"":[]}");
      Ada.Text_IO.Put_Line
        (File,
         "{""role"":""assistant"",""format"":""coyote-stream"""
         & ",""formatVersion"":2,""content"":[{""type"":""text"""
         & ",""text"":""<p>legacy response</p>""}]"
         & ",""usage"":{},""stopReason"":""stop""}");
      Ada.Text_IO.Put_Line
        (File, "{""role"":""user"",""content"":[]}");
      Ada.Text_IO.Put_Line (File, Assistant_JSON ("legacy"));
      Ada.Text_IO.Put_Line
        (File,
         "{""role"":""assistant"",""format"":""future"",""content"""
         & ":[{""type"":""text"",""text"":""future-format""}]"
         & ",""usage"":{},""stopReason"":""stop""}");
      Ada.Text_IO.Close (File);

      Coyote_App.History.Render_Session_History
        (UUID     => To_String (Session_Id),
         Frontend => Frontend,
         State    => State);

      Assert (Frontend.Text_Block_Count = 3,
              "replay should render all three assistant text blocks");
      Assert
        (To_String (Frontend.Source_Directory) = "/tmp",
         "replay should set the session source directory");
      Assert
        (Frontend.Source_Set_Before_Text,
         "replay should set the source directory before rendering text");
      Assert
        (To_String (Frontend.Text_Block_Texts (1)) =
           "<p>legacy response</p>",
         "legacy XML-shaped response is delivered as source content");
      Assert
        (To_String (Frontend.Text_Block_Texts (2)) = "legacy",
         "ordinary legacy text remains visible during replay");
      Assert
        (To_String (Frontend.Text_Block_Texts (3)) = "future-format",
         "unknown format metadata does not suppress replay content");

      if Ada.Text_IO.Is_Open (File) then
         Ada.Text_IO.Close (File);
      end if;
      if Ada.Directories.Exists (Root) then
         Ada.Directories.Delete_Tree (Root);
      end if;
      if Home_Was_Set then
         Ada.Environment_Variables.Set ("HOME", Old_Home);
      else
         Ada.Environment_Variables.Clear ("HOME");
      end if;
   exception
      when others =>
         if Ada.Text_IO.Is_Open (File) then
            Ada.Text_IO.Close (File);
         end if;
         if Ada.Directories.Exists (Root) then
            Ada.Directories.Delete_Tree (Root);
         end if;
         if Home_Was_Set then
            Ada.Environment_Variables.Set ("HOME", Old_Home);
         else
            Ada.Environment_Variables.Clear ("HOME");
         end if;
         raise;
   end Test_Legacy_Format_Metadata_Ignored;

   procedure Test_Tool_Replay_Status_And_Result (T : in out Test) is
      pragma Unreferenced (T);
      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home : constant String :=
        Ada.Environment_Variables.Value ("HOME", "");
      Root : constant String := "/tmp/coyote_history_tool_test";
      Cwd_Slug : constant String := "--tmp--";
      Session_Id : Unbounded_String;
      Frontend : Recorder;
      State : Coyote_App.App_State;
   begin
      if Ada.Directories.Exists (Root) then
         Ada.Directories.Delete_Tree (Root);
      end if;
      Ada.Directories.Create_Path (Root);
      Ada.Environment_Variables.Set ("HOME", Root);

      Session_Id := To_Unbounded_String
        (Session_Fixture.Create_Native_Session
           (Home => Root, Cwd_Slug => Cwd_Slug, Name => "tool replay"));
      Session_Fixture.Append_Assistant_Tool_Call
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id), Tool_Id => "success-id",
         Tool_Name => "shell", Args_JSON => "{""command"":""true""}");
      Session_Fixture.Append_Tool_Result
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id), Tool_Id => "success-id",
         Result => "success payload");
      Session_Fixture.Append_Assistant_Tool_Call
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id), Tool_Id => "timeout-id",
         Tool_Name => "shell", Args_JSON => "{}");
      Append_Result_Status (Root, Cwd_Slug, To_String (Session_Id),
                           "timeout-id", "timeout payload", "timed_out");
      Session_Fixture.Append_Assistant_Tool_Call
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id), Tool_Id => "cancel-id",
         Tool_Name => "shell", Args_JSON => "{}");
      Append_Result_Status (Root, Cwd_Slug, To_String (Session_Id),
                           "cancel-id", "cancel payload", "cancelled");
      Session_Fixture.Append_Assistant_Tool_Call
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id), Tool_Id => "error-id",
         Tool_Name => "shell", Args_JSON => "{}");
      Session_Fixture.Append_Tool_Result
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id), Tool_Id => "error-id",
         Result => "error payload", Is_Error => True);
      Session_Fixture.Append_Assistant_Tool_Call
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id), Tool_Id => "unmatched-id",
         Tool_Name => "shell", Args_JSON => "{}");

      Coyote_App.History.Render_Session_History
        (UUID => To_String (Session_Id), Frontend => Frontend,
         State => State);

      Assert (Frontend.Begin_Tool_Count = 5,
              "replay begins each recorded tool call");
      Assert (Frontend.End_Tool_Count = 5,
              "replay ends each recorded tool call");
      Assert
        (To_String (Frontend.Begin_Tool_Ids (1)) = "success-id"
         and then Frontend.Begin_Tool_Statuses (1) =
           Coyote_App.Frontend.Success,
         "successful history begins in terminal Success state");
      Assert
        (To_String (Frontend.End_Tool_Ids (1)) = "success-id"
         and then Frontend.End_Tool_Statuses (1) =
           Coyote_App.Frontend.Success
         and then To_String (Frontend.End_Tool_Results (1)) =
           "success payload",
         "successful history retains result payload and matching ID");
      Assert
        (Frontend.Begin_Tool_Statuses (2) = Coyote_App.Frontend.Timed_Out
         and then Frontend.End_Tool_Statuses (2) =
           Coyote_App.Frontend.Timed_Out,
         "timed-out history begins and ends with Timed_Out");
      Assert
        (To_String (Frontend.End_Tool_Ids (2)) = "timeout-id"
         and then To_String (Frontend.End_Tool_Results (2)) =
           "timeout payload",
         "timed-out history retains result ID and payload");
      Assert
        (Frontend.Begin_Tool_Statuses (3) = Coyote_App.Frontend.Cancelled
         and then Frontend.End_Tool_Statuses (3) =
           Coyote_App.Frontend.Cancelled,
         "cancelled history begins and ends with Cancelled");
      Assert
        (Frontend.Begin_Tool_Statuses (4) = Coyote_App.Frontend.Error
         and then Frontend.End_Tool_Statuses (4) =
           Coyote_App.Frontend.Error,
         "error history begins and ends with Error");
      Assert
        (Frontend.Begin_Tool_Statuses (5) = Coyote_App.Frontend.Cancelled
         and then Frontend.End_Tool_Statuses (5) =
           Coyote_App.Frontend.Cancelled,
         "unmatched tool call begins and ends as Cancelled");

      if Ada.Directories.Exists (Root) then
         Ada.Directories.Delete_Tree (Root);
      end if;
      if Home_Was_Set then
         Ada.Environment_Variables.Set ("HOME", Old_Home);
      else
         Ada.Environment_Variables.Clear ("HOME");
      end if;
   exception
      when others =>
         if Ada.Directories.Exists (Root) then
            Ada.Directories.Delete_Tree (Root);
         end if;
         if Home_Was_Set then
            Ada.Environment_Variables.Set ("HOME", Old_Home);
         else
            Ada.Environment_Variables.Clear ("HOME");
         end if;
         raise;
   end Test_Tool_Replay_Status_And_Result;

   procedure Test_Replay_Footer_Typed_Provenance (T : in out Test) is
      pragma Unreferenced (T);
      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String :=
        Ada.Environment_Variables.Value ("HOME", "");
      Root         : constant String :=
        "/tmp/coyote_history_footer_test";
      Cwd_Slug     : constant String := "--tmp--";
      Live_Window  : constant Natural := 200_000;
      Session_Id   : Unbounded_String;
      Frontend     : Recorder;
      State        : Coyote_App.App_State;
   begin
      if Ada.Directories.Exists (Root) then
         Ada.Directories.Delete_Tree (Root);
      end if;
      Ada.Directories.Create_Path (Root);
      Ada.Environment_Variables.Set ("HOME", Root);

      Session_Id := To_Unbounded_String
        (Session_Fixture.Create_Native_Session
           (Home => Root, Cwd_Slug => Cwd_Slug,
            Name => "footer provenance"));

      --  Turn one records every usage field that a typed footer can
      --  report and stops at a tool step.
      Session_Fixture.Append_User_Message
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id), Text => "first prompt");
      Append_Assistant_Record
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id),
         Text => "step response", Stop_Reason => "toolUse",
         Usage_Json => "{""input"":100,""output"":20,"
           & """cacheRead"":5,""cacheWrite"":7,"
           & """contextTokens"":112}");

      --  A second step records an explicit zero cache-read with its own
      --  positive normalized context count.
      Append_Assistant_Record
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id),
         Text => "zero step response", Stop_Reason => "toolUse",
         Usage_Json => "{""input"":120,""output"":10,"
           & """cacheRead"":0,""cacheReadKnown"":true,"
           & """cacheWrite"":0,""contextTokens"":120}");

      --  An assistant message without usage must not inherit the previous
      --  step's cache measurement.
      Append_Assistant_Record
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id),
         Text => "missing step response", Stop_Reason => "toolUse",
         Usage_Json => "");

      --  The final call of turn one carries distinct values so isolation
      --  from each step is observable.
      Append_Assistant_Record
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id),
         Text => "final response", Stop_Reason => "stop",
         Usage_Json => "{""input"":140,""output"":15,"
           & """cacheRead"":9,""cacheReadKnown"":true,"
           & """cacheWrite"":1,""contextTokens"":200}");

      --  Turn two records input and output but omits the cache counters
      --  that the context fallback would otherwise sum as zeroes.
      Session_Fixture.Append_User_Message
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id), Text => "second prompt");
      Append_Assistant_Record
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id),
         Text => "partial usage response", Stop_Reason => "stop",
         Usage_Json => "{""input"":100,""output"":40}");

      --  Turn three records no usage fields at all.
      Session_Fixture.Append_User_Message
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id), Text => "third prompt");
      Append_Assistant_Record
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id),
         Text => "absent usage response", Stop_Reason => "stop",
         Usage_Json => "{}");

      --  Turn four records explicit zeroes, which stay measurable.
      Session_Fixture.Append_User_Message
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id), Text => "fourth prompt");
      Append_Assistant_Record
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id),
         Text => "zero usage response", Stop_Reason => "stop",
         Usage_Json => "{""input"":0,""output"":0,"
           & """cacheRead"":0,""cacheWrite"":0,"
           & """contextTokens"":0}");

      --  A live context window is present, but replay may not promote it
      --  into the typed footer limit.
      State.Set_Context_Window (Live_Window);
      Coyote_App.History.Render_Session_History
        (UUID => To_String (Session_Id), Frontend => Frontend,
         State => State);

      Assert (Frontend.Footer_Count = 7,
              "replay should preserve every step and final footer");

      for I in 1 .. Frontend.Footer_Count loop
         Assert (Frontend.Footer_Data (I).Available,
                 "replay footer" & Natural'Image (I)
                 & " should carry typed data");
         Assert (not Frontend.Footer_Data (I).Context_Window.Known,
                 "replay footer" & Natural'Image (I)
                 & " should not adopt the live context window");
      end loop;

      Assert (Frontend.Footer_Kinds (1) =
                Coyote_App.Frontend.Step_Footer
              and then Frontend.Footer_Kinds (2) =
                Coyote_App.Frontend.Step_Footer
              and then Frontend.Footer_Kinds (3) =
                Coyote_App.Frontend.Step_Footer,
              "tool-use replay should emit one step footer per call");
      Assert (Frontend.Footer_Data (1).Context_Tokens.Known
              and then Frontend.Footer_Data (1).Context_Tokens.Value = 112,
              "recorded context count should survive replay");
      Assert (Frontend.Footer_Data (1).Output_Tokens.Known
              and then Frontend.Footer_Data (1).Output_Tokens.Value = 20,
              "recorded output count should survive replay");
      Assert (To_String (Frontend.Footer_Data (1).Model_Text) =
                "anthropic/m1",
              "typed footer should retain the recorded model");
      Assert (To_String (Frontend.Footer_Data (1).Stop_Reason_Text) =
                "toolUse",
              "typed footer should retain the step stop reason");
      Assert (not Frontend.Footer_Data (1).Turn_Cost_Dmil.Known
              and then
                not Frontend.Footer_Data (1).Session_Cost_Dmil.Known,
              "replay should not borrow live cost counters");
      Assert (Frontend.Footer_Data (1).Cache_Read.Known
              and then Frontend.Footer_Data (1).Cache_Read.Value = 5
              and then Frontend.Footer_Data (1).Cache_Input_Tokens.Known
              and then
                Frontend.Footer_Data (1).Cache_Input_Tokens.Value = 112,
              "a positive step should report its call's cache provenance");

      --  A zero cache-read stays measurable at step scope, and its
      --  denominator is that call's normalized contextTokens value.
      Assert (Frontend.Footer_Data (2).Cache_Read.Known
              and then Frontend.Footer_Data (2).Cache_Read.Value = 0
              and then Frontend.Footer_Data (2).Cache_Input_Tokens.Known
              and then
                Frontend.Footer_Data (2).Cache_Input_Tokens.Value = 120,
              "a zero step should report its measured cache provenance");
      Assert (Frontend.Footer_Data (2).Context_Tokens.Known
              and then Frontend.Footer_Data (2).Context_Tokens.Value = 120,
              "a zero step should retain its own context count");

      --  An absent usage object leaves the cache measurement unavailable.
      Assert (not Frontend.Footer_Data (3).Cache_Read.Known
              and then
                not Frontend.Footer_Data (3).Cache_Input_Tokens.Known,
              "a missing step should not inherit cache provenance");

      Assert (Frontend.Footer_Kinds (4) =
                Coyote_App.Frontend.Final_Footer
              and then Frontend.Footer_Kinds (5) =
                Coyote_App.Frontend.Final_Footer
              and then Frontend.Footer_Kinds (6) =
                Coyote_App.Frontend.Final_Footer
              and then Frontend.Footer_Kinds (7) =
                Coyote_App.Frontend.Final_Footer,
              "completed replay should preserve final footers");

      --  The final call's values are its own, not any step's.
      Assert (To_String (Frontend.Footer_Data (4).Stop_Reason_Text) =
                "stop",
              "typed footer should retain the final stop reason");
      Assert (Frontend.Footer_Data (4).Context_Tokens.Known
              and then Frontend.Footer_Data (4).Context_Tokens.Value = 200,
              "a final call should report its own context count");
      Assert (Frontend.Footer_Data (4).Cache_Read.Known
              and then Frontend.Footer_Data (4).Cache_Read.Value = 9
              and then Frontend.Footer_Data (4).Cache_Input_Tokens.Known
              and then
                Frontend.Footer_Data (4).Cache_Input_Tokens.Value = 200,
              "a final call should report only its own cache provenance");

      Assert (not Frontend.Footer_Data (5).Context_Tokens.Known,
              "partial usage should not manufacture a context count");
      Assert (not Frontend.Footer_Data (5).Cache_Read.Known
              and then
                not Frontend.Footer_Data (5).Cache_Input_Tokens.Known,
              "a partial final call should not inherit the step cache hit");
      Assert (Frontend.Footer_Data (5).Output_Tokens.Known
              and then Frontend.Footer_Data (5).Output_Tokens.Value = 40,
              "recorded output should survive partial usage");
      Assert (not Frontend.Footer_Data (6).Context_Tokens.Known
              and then
                not Frontend.Footer_Data (6).Output_Tokens.Known,
              "absent usage should remain unknown");
      Assert (not Frontend.Footer_Data (6).Cache_Read.Known
              and then
                not Frontend.Footer_Data (6).Cache_Input_Tokens.Known,
              "absent usage should not inherit cache provenance");
      Assert (Frontend.Footer_Data (7).Context_Tokens.Known
              and then Frontend.Footer_Data (7).Context_Tokens.Value = 0,
              "a recorded zero context count should stay measured");
      Assert (Frontend.Footer_Data (7).Output_Tokens.Known
              and then Frontend.Footer_Data (7).Output_Tokens.Value = 0,
              "a recorded zero output count should stay measured");
      Assert (not Frontend.Footer_Data (7).Cache_Read.Known
              and then
                not Frontend.Footer_Data (7).Cache_Input_Tokens.Known,
              "legacy zero cache and zero context should remain unknown");

      if Ada.Directories.Exists (Root) then
         Ada.Directories.Delete_Tree (Root);
      end if;
      if Home_Was_Set then
         Ada.Environment_Variables.Set ("HOME", Old_Home);
      else
         Ada.Environment_Variables.Clear ("HOME");
      end if;
   exception
      when others =>
         if Ada.Directories.Exists (Root) then
            Ada.Directories.Delete_Tree (Root);
         end if;
         if Home_Was_Set then
            Ada.Environment_Variables.Set ("HOME", Old_Home);
         else
            Ada.Environment_Variables.Clear ("HOME");
         end if;
         raise;
   end Test_Replay_Footer_Typed_Provenance;

   procedure Test_Replay_Final_Cache_Provenance (T : in out Test) is
      pragma Unreferenced (T);
      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String :=
        Ada.Environment_Variables.Value ("HOME", "");
      Root         : constant String :=
        "/tmp/coyote_history_cache_reuse_test";
      Cwd_Slug     : constant String := "--tmp--";
      Session_Id   : Unbounded_String;
      Frontend     : Recorder;
      State        : Coyote_App.App_State;
   begin
      if Ada.Directories.Exists (Root) then
         Ada.Directories.Delete_Tree (Root);
      end if;
      Ada.Directories.Create_Path (Root);
      Ada.Environment_Variables.Set ("HOME", Root);

      Session_Id := To_Unbounded_String
        (Session_Fixture.Create_Native_Session
           (Home => Root, Cwd_Slug => Cwd_Slug,
            Name => "final cache provenance"));

      --  The step records a cache hit.  The final call in the same turn
      --  records an explicit zero cache-read but no context denominator.
      Session_Fixture.Append_User_Message
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id), Text => "cache prompt");
      Append_Assistant_Record
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id),
         Text => "cache step", Stop_Reason => "toolUse",
         Usage_Json => "{""input"":100,""output"":20,"
           & """cacheRead"":5,""cacheReadKnown"":true,"
           & """cacheWrite"":7,""contextTokens"":112}");
      Append_Assistant_Record
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id),
         Text => "zero final", Stop_Reason => "length",
         Usage_Json => "{""input"":200,""output"":30,"
           & """cacheRead"":0,""cacheReadKnown"":true,"
           & """cacheWrite"":0,""contextTokens"":0}");

      --  A measured zero cache-read with a recorded denominator.
      Session_Fixture.Append_User_Message
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id), Text => "zero denominator prompt");
      Append_Assistant_Record
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id),
         Text => "measured zero", Stop_Reason => "stop",
         Usage_Json => "{""input"":300,""output"":40,"
           & """cacheRead"":0,""cacheReadKnown"":true,"
           & """cacheWrite"":0,""contextTokens"":300}");

      --  Legacy session without the marker can prove a positive count.
      Session_Fixture.Append_User_Message
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id), Text => "legacy prompt");
      Append_Assistant_Record
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id),
         Text => "legacy cache", Stop_Reason => "stop",
         Usage_Json => "{""input"":400,""output"":50,"
           & """cacheRead"":9,""cacheWrite"":0,"
           & """contextTokens"":350}");

      --  An explicit false marker overrides a positive recorded count.
      Session_Fixture.Append_User_Message
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id), Text => "false marker prompt");
      Append_Assistant_Record
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id),
         Text => "false marker", Stop_Reason => "stop",
         Usage_Json => "{""input"":500,""output"":60,"
           & """cacheRead"":11,""cacheReadKnown"":false,"
           & """cacheWrite"":0,""contextTokens"":400}");

      --  A non-boolean marker is malformed and must not become legacy.
      Session_Fixture.Append_User_Message
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id), Text => "malformed marker prompt");
      Append_Assistant_Record
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id),
         Text => "malformed marker", Stop_Reason => "stop",
         Usage_Json => "{""input"":600,""output"":70,"
           & """cacheRead"":13,""cacheReadKnown"":""true"","
           & """cacheWrite"":0,""contextTokens"":450}");

      --  An aborted final call is not a completed live-footer call.
      Session_Fixture.Append_User_Message
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id), Text => "aborted prompt");
      Append_Assistant_Record
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id),
         Text => "aborted final", Stop_Reason => "aborted",
         Usage_Json => "{""input"":700,""output"":80,"
           & """cacheRead"":17,""cacheReadKnown"":true,"
           & """cacheWrite"":0,""contextTokens"":500}");

      Coyote_App.History.Render_Session_History
        (UUID => To_String (Session_Id), Frontend => Frontend,
         State => State);

      Assert (Frontend.Footer_Count = 7,
              "cache replay should emit one step and six final footers");
      Assert (Frontend.Footer_Kinds (1) =
                Coyote_App.Frontend.Step_Footer,
              "first cache footer should be a step");
      for I in 2 .. Frontend.Footer_Count loop
         Assert (Frontend.Footer_Kinds (I) =
                   Coyote_App.Frontend.Final_Footer,
                 "cache footer" & Natural'Image (I)
                 & " should be final");
      end loop;

      Assert (Frontend.Footer_Data (1).Cache_Read.Known
              and then Frontend.Footer_Data (1).Cache_Read.Value = 5
              and then Frontend.Footer_Data (1).Cache_Input_Tokens.Known
              and then
                Frontend.Footer_Data (1).Cache_Input_Tokens.Value = 112,
              "step footer should expose its call's cache provenance");

      Assert (Frontend.Footer_Data (2).Cache_Read.Known
              and then Frontend.Footer_Data (2).Cache_Read.Value = 0,
              "final zero cache-read should override the earlier step hit");
      Assert (not Frontend.Footer_Data (2).Cache_Input_Tokens.Known,
              "cache denominator should not fall back to turn context");
      Assert (Frontend.Footer_Data (2).Context_Tokens.Known
              and then Frontend.Footer_Data (2).Context_Tokens.Value = 200,
              "turn context fallback should remain separate");

      Assert (Frontend.Footer_Data (3).Cache_Read.Known
              and then Frontend.Footer_Data (3).Cache_Read.Value = 0
              and then Frontend.Footer_Data (3).Cache_Input_Tokens.Known
              and then
                Frontend.Footer_Data (3).Cache_Input_Tokens.Value = 300,
              "measured zero cache-read should retain its denominator");

      Assert (Frontend.Footer_Data (4).Cache_Read.Known
              and then Frontend.Footer_Data (4).Cache_Read.Value = 9
              and then Frontend.Footer_Data (4).Cache_Input_Tokens.Known
              and then
                Frontend.Footer_Data (4).Cache_Input_Tokens.Value = 350,
              "legacy positive cache-read should stay measurable");

      Assert (not Frontend.Footer_Data (5).Cache_Read.Known
              and then Frontend.Footer_Data (5).Cache_Input_Tokens.Known
              and then
                Frontend.Footer_Data (5).Cache_Input_Tokens.Value = 400,
              "explicit false marker should hide only the cache-read count");

      Assert (not Frontend.Footer_Data (6).Cache_Read.Known
              and then Frontend.Footer_Data (6).Cache_Input_Tokens.Known
              and then
                Frontend.Footer_Data (6).Cache_Input_Tokens.Value = 450,
              "malformed marker should not fall back to legacy");

      Assert (not Frontend.Footer_Data (7).Cache_Read.Known
              and then
                not Frontend.Footer_Data (7).Cache_Input_Tokens.Known,
              "non-qualifying final stop should hide cache provenance");

      if Ada.Directories.Exists (Root) then
         Ada.Directories.Delete_Tree (Root);
      end if;
      if Home_Was_Set then
         Ada.Environment_Variables.Set ("HOME", Old_Home);
      else
         Ada.Environment_Variables.Clear ("HOME");
      end if;
   exception
      when others =>
         if Ada.Directories.Exists (Root) then
            Ada.Directories.Delete_Tree (Root);
         end if;
         if Home_Was_Set then
            Ada.Environment_Variables.Set ("HOME", Old_Home);
         else
            Ada.Environment_Variables.Clear ("HOME");
         end if;
         raise;
   end Test_Replay_Final_Cache_Provenance;

   procedure Test_Replay_Last_Call_Usage (T : in out Test) is
      pragma Unreferenced (T);
      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String :=
        Ada.Environment_Variables.Value ("HOME", "");
      Root         : constant String :=
        "/tmp/coyote_history_last_usage_test";
      Cwd_Slug     : constant String := "--tmp--";
      Session_Id   : Unbounded_String;
      Frontend     : Recorder;
      State        : Coyote_App.App_State;
   begin
      if Ada.Directories.Exists (Root) then
         Ada.Directories.Delete_Tree (Root);
      end if;
      Ada.Directories.Create_Path (Root);
      Ada.Environment_Variables.Set ("HOME", Root);

      Session_Id := To_Unbounded_String
        (Session_Fixture.Create_Native_Session
           (Home => Root, Cwd_Slug => Cwd_Slug,
            Name => "last call usage"));

      --  The first completed call is superseded by the second.
      Session_Fixture.Append_User_Message
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id), Text => "first prompt");
      Append_Assistant_Record
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id),
         Text => "first response", Stop_Reason => "stop",
         Usage_Json => "{""input"":100,""output"":20,"
           & """cacheRead"":5,""cacheReadKnown"":true,"
           & """cacheWrite"":7,""contextTokens"":112}");

      --  The latest qualifying call reports a measured zero cache-read.
      Session_Fixture.Append_User_Message
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id), Text => "second prompt");
      Append_Assistant_Record
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id),
         Text => "second response", Stop_Reason => "toolUse",
         Usage_Json => "{""input"":200,""output"":30,"
           & """cacheRead"":0,""cacheReadKnown"":true,"
           & """cacheWrite"":4,""contextTokens"":230}");

      --  An aborted call is not a completed model call and must be skipped.
      Session_Fixture.Append_User_Message
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id), Text => "third prompt");
      Append_Assistant_Record
        (Home => Root, Cwd_Slug => Cwd_Slug,
         UUID => To_String (Session_Id),
         Text => "aborted response", Stop_Reason => "aborted",
         Usage_Json => "{""input"":300,""output"":40,"
           & """cacheRead"":11,""cacheReadKnown"":true,"
           & """cacheWrite"":0,""contextTokens"":340}");

      Coyote_App.History.Render_Session_History
        (UUID => To_String (Session_Id), Frontend => Frontend,
         State => State);

      declare
         U : constant LLM.Types.Usage := State.Last_Call_Usage;
      begin
         Assert (U.Input = 200,
                 "replay should restore the latest qualifying input count");
         Assert (U.Output = 30,
                 "replay should restore the latest qualifying output count");
         Assert
           (U.Cache_Read = 0 and then U.Cache_Read_Known,
            "replay should preserve a measured zero cache-read");
         Assert (U.Cache_Write = 4,
                 "replay should restore the latest cache-write count");
         Assert (U.Context_Tokens = 230,
                 "replay should restore the latest context count");
      end;

      if Ada.Directories.Exists (Root) then
         Ada.Directories.Delete_Tree (Root);
      end if;
      if Home_Was_Set then
         Ada.Environment_Variables.Set ("HOME", Old_Home);
      else
         Ada.Environment_Variables.Clear ("HOME");
      end if;
   exception
      when others =>
         if Ada.Directories.Exists (Root) then
            Ada.Directories.Delete_Tree (Root);
         end if;
         if Home_Was_Set then
            Ada.Environment_Variables.Set ("HOME", Old_Home);
         else
            Ada.Environment_Variables.Clear ("HOME");
         end if;
         raise;
   end Test_Replay_Last_Call_Usage;

   procedure Append_Result_Status
     (Home     : String;
      Cwd_Slug : String;
      UUID     : String;
      Tool_Id  : String;
      Result   : String;
      Status   : String)
   is
      File : Ada.Text_IO.File_Type;
   begin
      Ada.Text_IO.Open
        (File, Ada.Text_IO.Append_File,
         Session_Fixture.Session_File_Path (Home, Cwd_Slug, UUID));
      Ada.Text_IO.Put_Line
        (File, "{""role"":""toolResult"",""toolCallId"":"""
         & Tool_Id & """,""content"":[{""type"":""text"",""text"":"""
         & Result & """}],""isError"":false,""status"":"""
         & Status & """}");
      Ada.Text_IO.Close (File);
   end Append_Result_Status;

   package Caller is new AUnit.Test_Caller (Test);

   function Suite return AUnit.Test_Suites.Access_Test_Suite is
      Result : constant AUnit.Test_Suites.Access_Test_Suite :=
        AUnit.Test_Suites.New_Suite;
   begin
      Result.Add_Test
        (Caller.Create
           ("Coyote_App.History ignores legacy format metadata",
            Test_Legacy_Format_Metadata_Ignored'Access));
      Result.Add_Test
        (Caller.Create
           ("Coyote_App.History replays terminal tool results",
            Test_Tool_Replay_Status_And_Result'Access));
      Result.Add_Test
        (Caller.Create
           ("Coyote_App.History preserves typed footer provenance",
            Test_Replay_Footer_Typed_Provenance'Access));
      Result.Add_Test
        (Caller.Create
           ("Coyote_App.History freezes final cache provenance",
            Test_Replay_Final_Cache_Provenance'Access));
      Result.Add_Test
        (Caller.Create
           ("Coyote_App.History restores latest call usage",
            Test_Replay_Last_Call_Usage'Access));
      return Result;
   end Suite;

end Coyote_App_History_Tests;
