--  Coyote_App.Headless body.
--
--  Project: coyote

with Ada.Environment_Variables;
with Ada.Exceptions;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Text_IO;
with GNATCOLL.JSON;         use GNATCOLL.JSON;
with LLM.Agent;
with LLM.Steering;
with LLM.Compaction;
with LLM.Events;
with LLM.Session_Store;
with LLM.Settings;
with LLM.Types;
with Coyote_App.Dispatch;   use Coyote_App.Dispatch;
with Coyote_App.History;    use Coyote_App.History;
with Coyote_App.Utils;      use Coyote_App.Utils;
with Coyote_App.Worker_Stdout;
with Coyote_Process_Control;

package body Coyote_App.Headless is

   use type LLM.Events.Message_Update_Kind;
   use type Coyote_App.Frontend.Control_Command_Kind;

   procedure Run
     (Opts     :        Coyote_App.Options;
      Frontend : in out Coyote_App.Frontend.Instance'Class)
   is
      State            : Coyote_App.App_State;
      Agent_Session    : aliased LLM.Agent.Session;
      Settings : constant LLM.Settings.Settings := LLM.Settings.Load_Settings;
      Current_Thinking : Unbounded_String;
      Current_Text     : Unbounded_String;
      Final_Text       : Unbounded_String;
      Final_Error      : Unbounded_String;
      Was_Aborted      : Boolean                        := False;
      Agent_Ready      : Boolean                        := False;
      Section          : Coyote_App.Section_Kind := Coyote_App.No_Section;

      task Shutdown_Monitor;
      task Control_Monitor is
         entry Start;
         entry Shutdown;
      end Control_Monitor;
      Control_Monitor_Started  : Boolean := False;
      Control_Monitor_Shutdown : Boolean := False;

      procedure Stop_Monitor is
      begin
         Coyote_Process_Control.Stop_Monitor;
      end Stop_Monitor;

      procedure Start_Control_Monitor is
      begin
         if not Control_Monitor_Started
           and then not Control_Monitor_Shutdown
           and then Coyote_App.Frontend.Has_Control_Channel (Frontend)
         then
            Control_Monitor.Start;
            Control_Monitor_Started := True;
         end if;
      end Start_Control_Monitor;

      procedure Shutdown_Control_Monitor is
      begin
         if not Control_Monitor_Shutdown then
            begin
               Control_Monitor.Shutdown;
            exception
               when others =>
                  null;
            end;
            Control_Monitor_Shutdown := True;
            Control_Monitor_Started  := False;
         end if;
      end Shutdown_Control_Monitor;

      procedure Signal_Shutdown is
      begin
         State.Signal_Shutdown;
      end Signal_Shutdown;

      procedure Store_One_Shot_Result is
         Result : constant JSON_Value := Create_Object;
      begin
         if Was_Aborted then
            Result.Set_Field ("error", Create ("aborted"));
         elsif Length (Final_Error) > 0 then
            Result.Set_Field ("error", Create (To_String (Final_Error)));
         elsif Length (Final_Text) > 0 then
            Result.Set_Field ("output", Create (To_String (Final_Text)));
         else
            Result.Set_Field ("error", Create ("No response from agent"));
         end if;
         if Agent_Ready then
            Result.Set_Field
              ("session_id", Create (LLM.Agent.Session_Id (Agent_Session)));
         end if;
         State.Set_One_Shot_Result (Write (Result));
      end Store_One_Shot_Result;

      procedure Emit_One_Shot_Result is
      begin
         if Opts.One_Shot and then not Opts.Subagent then
            Ada.Text_IO.Put_Line (State.One_Shot_Result);
         end if;
      end Emit_One_Shot_Result;

      --  Emit the two-record worker report on stdout.  This runs after all
      --  frontend, monitor and empty-session cleanup; the shared writer
      --  re-verifies that the recorded path still exists.  Diagnostic text
      --  stays on stderr.
      procedure Emit_Subagent_Report (Error_Text : String := "") is
         Session_Id_Value   : Unbounded_String;
         Session_Path_Value : Unbounded_String;
      begin
         if Agent_Ready then
            Session_Id_Value :=
              To_Unbounded_String
                (LLM.Agent.Session_Id (Agent_Session));
            Session_Path_Value :=
              To_Unbounded_String
                (LLM.Agent.Session_Path (Agent_Session));
         end if;
         if Error_Text'Length > 0 then
            --  An exception escaped the runner before it could store a
            --  result; report it directly and keep diagnostics on stderr.
            Coyote_App.Worker_Stdout.Write_Subagent_Report
              (Session_Id   => To_String (Session_Id_Value),
               Session_Path => To_String (Session_Path_Value),
               Output_Text  => "",
               Error_Text   => Error_Text);
         elsif Was_Aborted
           and then State.One_Shot_Result'Length = 0
         then
            --  Defensive fallback when no abort result object was stored.
            Coyote_App.Worker_Stdout.Write_Subagent_Report
              (Session_Id   => To_String (Session_Id_Value),
               Session_Path => To_String (Session_Path_Value),
               Output_Text  => "",
               Error_Text   => "aborted");
         else
            --  Opts.Subagent implies Opts.One_Shot, so every other path
            --  (success, abort, prompt failure, missing prompt) has already
            --  stored the selected result object.  The shared writer derives
            --  the outcome and its error/output precedence from it.
            Coyote_App.Worker_Stdout.Write_Result_Report
              (Session_Id           => To_String (Session_Id_Value),
               Session_Path         => To_String (Session_Path_Value),
               Result_Json          => State.One_Shot_Result);
         end if;
      end Emit_Subagent_Report;

      procedure Track_Event (Event : LLM.Events.Agent_Event'Class) is
      begin
         if Event in LLM.Events.Agent_Start_Event then
            Current_Text := Null_Unbounded_String;
            Final_Text   := Null_Unbounded_String;
            Final_Error  := Null_Unbounded_String;
         elsif Event in LLM.Events.Message_Update_Event then
            declare
               Update : constant LLM.Events.Message_Update_Event :=
                 LLM.Events.Message_Update_Event (Event);
            begin
               if Update.Kind = LLM.Events.Text_Delta then
                  Append (Current_Text, To_String (Update.Delta_Text));
               end if;
            end;
         elsif Event in LLM.Events.Message_End_Event then
            declare
               Message_End : constant LLM.Events.Message_End_Event :=
                 LLM.Events.Message_End_Event (Event);
            begin
               if Message_End.Stop in LLM.Types.Stop | LLM.Types.Length then
                  Final_Text := Current_Text;
               end if;
               if Length (Message_End.Err_Msg) > 0 then
                  Final_Error := Message_End.Err_Msg;
               end if;
               Current_Text := Null_Unbounded_String;
            end;
         elsif Event in LLM.Events.Agent_End_Event then
            declare
               Agent_End : constant LLM.Events.Agent_End_Event :=
                 LLM.Events.Agent_End_Event (Event);
            begin
               Was_Aborted := Agent_End.Was_Aborted;
               if Length (Agent_End.Error_Msg) > 0 then
                  Final_Error := Agent_End.Error_Msg;
               end if;
            end;
         end if;
      end Track_Event;

      procedure Poll_Control is
         Command : Coyote_App.Frontend.Control_Command;
      begin
         if not Coyote_App.Frontend.Has_Control_Channel (Frontend)
           or else not Coyote_App.Frontend.Read_Control (Frontend, Command)
         then
            return;
         end if;
         case Command.Kind is
            when Coyote_App.Frontend.Control_Stop
               | Coyote_App.Frontend.Control_Shutdown =>
               LLM.Agent.Request_Abort (Agent_Session);
               if Command.Kind = Coyote_App.Frontend.Control_Shutdown then
                  State.Signal_Shutdown;
               end if;
            when Coyote_App.Frontend.Control_Pause =>
               LLM.Agent.Request_Pause (Agent_Session);
            when Coyote_App.Frontend.Control_Resume =>
               LLM.Agent.Resume (Agent_Session);
            when Coyote_App.Frontend.Control_Abort_Tool =>
               declare
                  Accepted : constant Boolean :=
                    LLM.Agent.Request_Tool_Abort
                      (S       => Agent_Session,
                       Tool_Id => To_String (Command.Tool_Id),
                       Message => To_String (Command.Abort_Message));
                  pragma Unreferenced (Accepted);
               begin
                  null;
               end;
            when Coyote_App.Frontend.Control_Set_Sandbox =>
               LLM.Agent.Set_Sandbox_Profile
                 (S       => Agent_Session,
                  Profile => To_String (Command.Sandbox_Profile));
               State.Set_Sandbox (To_String (Command.Sandbox_Profile));
               Ada.Environment_Variables.Set
                 ("COYOTE_SANDBOX_PROFILE",
                  To_String (Command.Sandbox_Profile));
               Publish_Status (Frontend, State, "ready");
         end case;
      exception
         when others =>
            null;
      end Poll_Control;

      task body Control_Monitor is
         Should_Terminate : Boolean := False;
      begin
         select
            accept Start;
         or
            accept Shutdown do
               Should_Terminate := True;
            end Shutdown;
         end select;
         Monitor_Loop :
         while not Should_Terminate loop
            select
               accept Shutdown do
                  Should_Terminate := True;
               end Shutdown;
            or
               delay 0.01;
               if Coyote_App.Frontend.Has_Control_Channel (Frontend) then
                  Poll_Control;
               end if;
            end select;
         end loop Monitor_Loop;
      exception
         when others =>
            null;
      end Control_Monitor;


      procedure Dispatch_Agent_Event (Event : LLM.Events.Agent_Event'Class) is
      begin
         Track_Event (Event);
         Coyote_App.Dispatch.Dispatch_Event
           (Event    => Event,
            Frontend => Frontend,
            State    => State,
            Section  => Section);
      end Dispatch_Agent_Event;

      procedure Emit_Model_Select is
         Model_Spec : constant String :=
           LLM.Agent.Current_Model_Spec (Agent_Session);
         Slash      : Natural         := 0;
      begin
         if Model_Spec'Length = 0 then
            return;
         end if;
         for I in Model_Spec'Range loop
            if Model_Spec (I) = '/' then
               Slash := I;
               exit;
            end if;
         end loop;
         if Slash = 0 or else Slash = Model_Spec'First
           or else Slash = Model_Spec'Last
         then
            return;
         end if;
         declare
            Event : constant LLM.Events.Model_Select_Event :=
              (LLM.Events.Agent_Event with
               Provider       =>
                 To_Unbounded_String
                   (Model_Spec (Model_Spec'First .. Slash - 1)),
               Model_Id       =>
                 To_Unbounded_String
                   (Model_Spec (Slash + 1 .. Model_Spec'Last)),
               Context_Window => LLM.Agent.Context_Window (Agent_Session),
               Context_Tokens => LLM.Agent.Context_Tokens (Agent_Session));
         begin
            Dispatch_Agent_Event (Event);
         end;
      end Emit_Model_Select;

      procedure Emit_Session_Info is
         Session_Id : constant String := LLM.Agent.Session_Id (Agent_Session);
         Event      : constant LLM.Events.Session_Info_Event :=
           (LLM.Events.Agent_Event with
            Session_Id       => To_Unbounded_String (Session_Id),
            Thinking_Level   => Current_Thinking,
            Sandbox_Profile  =>
              To_Unbounded_String (LLM.Agent.Current_Sandbox (Agent_Session)),
            Model            =>
              To_Unbounded_String
                (LLM.Agent.Current_Model_Spec (Agent_Session)),
            Source_Directory =>
              To_Unbounded_String
                (LLM.Session_Store.Session_Work_Dir (Session_Id)),
            Working_Directory =>
              To_Unbounded_String
                (LLM.Agent.Current_Working_Directory (Agent_Session)),
            Session_Start    =>
              To_Unbounded_String
                (LLM.Session_Store.Session_Created_At (Session_Id)));
      begin
         Dispatch_Agent_Event (Event);
      end Emit_Session_Info;

      procedure Configure_Environment is
      begin
         if Length (Opts.Prompt_Filter) > 0 then
            State.Set_Prompt_Filter (To_String (Opts.Prompt_Filter));
         else
            State.Set_Prompt_Filter (To_String (Settings.Prompt_Filter));
         end if;
         declare
            Inherited_Session  : constant String :=
              Ada.Environment_Variables.Value ("COYOTE_SESSION_ID", "");
            Parent_Session     : constant String :=
              Ada.Environment_Variables.Value ("COYOTE_PARENT_SESSION", "");
         begin
            if Parent_Session'Length = 0 and then Inherited_Session'Length > 0
            then
               Ada.Environment_Variables.Set
                 ("COYOTE_PARENT_SESSION", Inherited_Session);
            end if;
         end;
      end Configure_Environment;

      procedure Publish_Environment is
         Session_Id : constant String := LLM.Agent.Session_Id (Agent_Session);
         Sandbox    : constant String :=
           LLM.Agent.Current_Sandbox (Agent_Session);
      begin
         if Session_Id'Length > 0 then
            Ada.Environment_Variables.Set ("COYOTE_SESSION_ID", Session_Id);
         end if;
         Ada.Environment_Variables.Set
           ("COYOTE_OPENROUTER_SESSION_ID",
            LLM.Agent.OpenRouter_Session_Id (Agent_Session));
         Ada.Environment_Variables.Set
           ("COYOTE_THINKING_LEVEL", To_String (Current_Thinking));
         Ada.Environment_Variables.Set ("COYOTE_SANDBOX_PROFILE", Sandbox);
      end Publish_Environment;

      procedure Reset_Prompt_Tracking is
      begin
         Current_Text := Null_Unbounded_String;
         Final_Text   := Null_Unbounded_String;
         Final_Error  := Null_Unbounded_String;
         Was_Aborted  := False;
      end Reset_Prompt_Tracking;

      procedure Observe_Steering
        (Item : LLM.Steering.Message; Status : LLM.Steering.Delivery_Status;
         Reason : String)
      is
         use type LLM.Steering.Delivery_Status;
      begin
         if Status = LLM.Steering.Applied then
            --  The earlier model reply was provisional, not the result.
            Reset_Prompt_Tracking;
            if Item.Images.Is_Empty then
               Frontend.Begin_Request
                 (To_String (Item.Text), Coyote_App.Frontend.Steer);
            else
               Frontend.Begin_Image_Request
                 (To_String (Item.Text), Item.Images,
                  Coyote_App.Frontend.Steer);
            end if;
         end if;
         Frontend.Report_Steering
           (To_String (Item.Request_Id), Status, Reason);
      end Observe_Steering;

      procedure Run_Prompt (Prompt : String) is
      begin
         Reset_Prompt_Tracking;
         declare
            Warning  : Unbounded_String;
            Filtered : constant String :=
              Apply_Prompt_Filter
                (Raw      => Prompt,
                 Filter   => State.Prompt_Filter,
                 Warn_Buf => Warning);
         begin
            if Length (Warning) > 0 then
               Frontend.Append_Notice
                 (Coyote_App.Frontend.Warning, To_String (Warning));
            end if;
            Frontend.Begin_Request (Filtered);
            LLM.Agent.Run_Prompt
              (S        => Agent_Session,
               Prompt      => Filtered,
               On_Event    => Dispatch_Agent_Event'Access,
               Steering    => Frontend.Steering_Inbox,
               On_Steering => Observe_Steering'Access);
         end;
         if Opts.One_Shot then
            Store_One_Shot_Result;
         end if;
      exception
         when Ex : others =>
            declare
               Error_Text : constant String :=
                 (if Length (Final_Error) > 0 then To_String (Final_Error)
                  else Ada.Exceptions.Exception_Message (Ex));
            begin
               Frontend.Append_Notice
                 (Coyote_App.Frontend.Error, "prompt failed: " & Error_Text);
               Ada.Text_IO.Put_Line
                 (Ada.Text_IO.Standard_Error,
                  "[!] prompt failed: " & Error_Text);
               if Opts.One_Shot then
                  Final_Error :=
                    To_Unbounded_String ("prompt failed: " & Error_Text);
                  Store_One_Shot_Result;
               end if;
            end;
      end Run_Prompt;

      task body Shutdown_Monitor is
         Signal : Natural;
         First  : Boolean;
      begin
         loop
            exit when Coyote_Process_Control.Monitor_Should_Stop;
            Signal := Coyote_Process_Control.Read_Signal;
            if Signal = 0 then
               delay 0.05;
            else
               Coyote_Process_Control.Begin_Shutdown (First);
               if First and then Agent_Ready then
                  Coyote_Process_Control.Freeze_Persistence;
                  LLM.Agent.Request_Abort (Agent_Session);
                  Coyote_Process_Control.Complete_Shutdown
                    (Immediate => Signal >= 2);
               end if;
               Signal_Shutdown;
               exit;
            end if;
         end loop;
      exception
         when others =>
            Signal_Shutdown;
      end Shutdown_Monitor;

   begin
      Coyote_Process_Control.Set_Grace_Seconds
        (Settings.Shell_Termination_Grace_Seconds);
      Configure_Environment;
      Frontend.Set_Status ("Initializing" & UC_ELLIP);

      LLM.Agent.Create
        (S          => Agent_Session,
         Model_Spec => To_String (Opts.Model),
         Agent      => To_String (Opts.Agent),
         No_Tools       => Opts.No_Tools,
         Session_Id     => To_String (Opts.Session_Id),
         Subagent       => Opts.Subagent);
      Current_Thinking := To_Unbounded_String
        (LLM.Agent.Current_Thinking (Agent_Session));
      Agent_Ready := True;
      State.Set_Agent_Ready (True);
      Start_Control_Monitor;
      State.Set_Sandbox (LLM.Agent.Current_Sandbox (Agent_Session));
      Publish_Environment;
      if Opts.No_Compact then
         LLM.Agent.Set_Compact_Settings
           (Agent_Session,
            (Enabled              => False,
             Threshold_Percent       =>
               LLM.Compaction.Default_Compact_Settings.Threshold_Percent,
             Keep_Recent_Tokens   =>
               LLM.Compaction.Default_Compact_Settings.Keep_Recent_Tokens,
             Consecutive_Failures => 0,
             Tripped              => False));
      end if;

      if Length (Opts.Session_Id) > 0 then
         Frontend.Append_Notice
           (Coyote_App.Frontend.Info,
            "Loading session " & To_String (Opts.Session_Id));
         Render_Session_History
           (UUID     => To_String (Opts.Session_Id),
            Frontend => Frontend,
            State    => State,
            Messages => LLM.Agent.History (Agent_Session));
      end if;
      if Length (Opts.Work_Dir_Warning) > 0 then
         Frontend.Append_Notice
           (Coyote_App.Frontend.Warning, To_String (Opts.Work_Dir_Warning));
      end if;
      Emit_Model_Select;
      Emit_Session_Info;

      if Length (Opts.Initial_Prompt) > 0 then
         Run_Prompt (To_String (Opts.Initial_Prompt));
      elsif Opts.One_Shot then
         Frontend.Append_Notice
           (Coyote_App.Frontend.Error,
            "one-shot requires --prompt (use --prompt - to read from stdin)");
         declare
            Result : constant JSON_Value := Create_Object;
         begin
            Result.Set_Field
              ("error",
               Create
                 ("one-shot requires --prompt (use --prompt - to read from "
                  & "stdin)"));
            State.Set_One_Shot_Result (Write (Result));
         end;
      end if;

      if not Opts.One_Shot then
         Prompt_Loop :
         loop
            declare
               Prompt : constant String := Frontend.Read_Prompt;
            begin
               exit Prompt_Loop when Prompt'Length = 0;
               Run_Prompt (Prompt);
            end;
         end loop Prompt_Loop;
      end if;

      Stop_Monitor;
      Shutdown_Control_Monitor;
      Frontend.Shutdown;
      Signal_Shutdown;
      if not Opts.No_Session and then Length (Opts.Session_Id) = 0
        and then not LLM.Agent.Has_Submitted_Prompts (Agent_Session)
      then
         declare
            Session_Id : constant String :=
              LLM.Agent.Session_Id (Agent_Session);
         begin
            if Session_Id'Length > 0 then
               LLM.Session_Store.Delete_Session
                 (Session_Id, Empty_Only => True);
            end if;
         exception
            when others =>
               null;
         end;
      end if;
      if Opts.Subagent then
         Emit_Subagent_Report;
      else
         Emit_One_Shot_Result;
      end if;
   exception
      when Ex : others =>
         Stop_Monitor;
         Ada.Text_IO.Put_Line
           (Ada.Text_IO.Standard_Error,
            "[!] headless runner: " & Ada.Exceptions.Exception_Message (Ex));
         if Opts.One_Shot then
            declare
               Result : constant JSON_Value := Create_Object;
            begin
               Result.Set_Field
                 ("error",
                  "headless runner: " & Ada.Exceptions.Exception_Message (Ex));
               if Agent_Ready then
                  Result.Set_Field
                    ("session_id",
                     Create (LLM.Agent.Session_Id (Agent_Session)));
               end if;
               State.Set_One_Shot_Result (Write (Result));
            end;
         end if;
         Shutdown_Control_Monitor;
         Frontend.Shutdown;
         Signal_Shutdown;
         if Opts.Subagent then
            Emit_Subagent_Report
              (Error_Text =>
                 "headless runner: "
                 & Ada.Exceptions.Exception_Message (Ex));
         else
            Emit_One_Shot_Result;
         end if;
   end Run;

end Coyote_App.Headless;
