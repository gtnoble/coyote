--  Coyote_GUI — GTK3 graphical frontend subsystem root package.
--
--  Defines the shared Update_Kind enumeration and Update record used to
--  pass agent events from Agent_Task to the GTK main loop via the
--  Coyote_GUI.Updates protected queue.  The idle callback on the GTK
--  thread dequeues these updates and applies them to the GTK conversation renderer.
--
--  Project: coyote

with Ada.Real_Time;
with Ada.Strings.Unbounded;
with Coyote_Turn_Summaries;
with LLM.Model_Registry;

with LLM.Types;

package Coyote_GUI is

   --  Tool status shared by native cards and the GTK update queue.
   type Tool_Status is
     (Queued,
      Running,
      Success,
      Error,
      Timed_Out,
      Cancelled);
   subtype Tool_End_Status is Tool_Status range Success .. Cancelled;

   --  Tool metadata retained for native detail windows and tool cards.
   type Tool_Info is record
      --  Identity remains with the captured payload when it leaves the map.
      Tool_Id          : Ada.Strings.Unbounded.Unbounded_String;
      Session_Id       : Ada.Strings.Unbounded.Unbounded_String;
      Name             : Ada.Strings.Unbounded.Unbounded_String;
      Args             : Ada.Strings.Unbounded.Unbounded_String;
      Result_Text      : Ada.Strings.Unbounded.Unbounded_String;
      Media_Type       : Ada.Strings.Unbounded.Unbounded_String;
      Result_Status    : Tool_Status := Queued;
      Completed        : Boolean     := False;
      Model            : Ada.Strings.Unbounded.Unbounded_String;
      Source_Directory : Ada.Strings.Unbounded.Unbounded_String;
      Session_Start    : Ada.Strings.Unbounded.Unbounded_String;
      Turn_Index       : Positive    := 1;
      Call_In_Turn     : Positive    := 1;
   end record;

   type Action_Kind is
     (Fork);

   type Action_Info (Kind : Action_Kind := Fork) is record
      case Kind is
         when Fork =>
            Fork_UUID   : Ada.Strings.Unbounded.Unbounded_String;
            Fork_Turn_N : Positive;
            Fork_Step_N : Natural;
      end case;
   end record;

   type Tool_Action_Kind is
     (Abort_Tool,
      Abort_With_Message);

   type Tool_Action_Handler is
     access procedure
       (Tool_Id : String; Action : Tool_Action_Kind; Message : String);

   type Tool_Click_Result (Found : Boolean := False) is record
      case Found is
         when True =>
            Info : Tool_Info;
         when False =>
            null;
      end case;
   end record;

   type Action_Click_Result (Found : Boolean := False) is record
      case Found is
         when True =>
            Action : Action_Info;
         when False =>
            null;
      end case;
   end record;

   --  ── Run mode ──────────────────────────────────────────────────────────
   --  Mirrors Coyote_App.Frontend.Run_Mode.

   type Run_Mode is
     (Idle,
      Running,
      Armed,
      Paused);

   --  Agent-menu availability.  Stop applies to any live turn; Pause
   --  applies only while a turn is running; Resume applies only while
   --  paused.  Armed means Pause has been requested but not yet taken.
   function Stop_Available (Mode : Run_Mode) return Boolean is (Mode /= Idle);
   function Pause_Available (Mode : Run_Mode) return Boolean is
     (Mode = Running);
   function Resume_Available (Mode : Run_Mode) return Boolean is
     (Mode = Paused);

   --  ── Request lifecycle ─────────────────────────────────────────────────
   --  These types mirror the abstract frontend lifecycle values while
   --  keeping the update queue independent of frontend implementation types.

   type Request_Kind is
     (Prompt,
      Steer);
   type Footer_Kind is
     (Step_Footer,
      Final_Footer);
   type Completion_Status is
     (Completed,
      Aborted,
      Failed);
   --  ── Notice severity ───────────────────────────────────────────────────
   --  Mirrors Coyote_App.Frontend.Notice_Kind.

   type Notice_Kind is
     (Info,
      Warning,
      Error);

   --  ── Update variant record ─────────────────────────────────────────────
   --
   --  Every Frontend.GUI primitive enqueues exactly one Update value.
   --  Fields unused for a given Kind carry their defaults; the drain
   --  callback ignores them.
   --
   --  Field usage by Kind:
   --
   --    Begin_Request      Text = submitted prompt; R_Kind = request kind
   --    Complete_Request   C_Status = terminal exchange state
   --    Append_Text        Text = chunk text
   --    End_Text_Block     (no extra fields)
   --    Begin_Thinking     (no extra fields)
   --    Append_Thinking    Text = chunk text
   --    End_Thinking       (no extra fields)
   --    Begin_Tool         Text  = tool name
   --                       Text2 = args JSON
   --                       Text3 = session id
   --                       Text4 = tool id
   --                       Text5 = model
   --                       Text6 = source directory
   --                       Text7 = session start
   --                       Tool_Turn / Tool_Call = position
   --    End_Tool           Text  = tool id
   --                       Text2 = result text
   --                       Text3 = media type
   --                       T_Status = status
   --    Set_Tool_Status    Text  = tool id; T_Status = lifecycle status
   --    Append_Notice      Text = message; N_Kind = severity
   --    Append_Turn_Footer Text = formatted footer; Text2 = typed summary;
   --                       F_Kind = step or final;
   --                       Turn_Summary = optional typed counts and text
   --    Append_Action_Strip Text = display label;
   --                        Text2 = action kind ("fork");
   --                        Text3 = action data JSON (uuid, turn, step, pid)
   --    Set_Status         Text = status bar text
   --    Set_Subagent_Settings_Readout Text = model; Text2 = thinking
   --                                  (with any override markers)
   --    Set_Status_Snapshot Text = lifecycle status text;
   --                       Snapshot = typed model/thinking/sandbox/cwd/
   --                       session/tool data (context stays separate)
   --    Set_Context_Progress Context_Tokens = current context usage;
   --                         Context_Window = active model context window
   --    Set_Mode           Mode = new mode
   --    Set_Stats          Stats = typed session statistics snapshot
   --    Clear_Stats        (no extra fields)
   --    Clear_Conversation (no extra fields)
   --    Reset_Agents       RPC_Generation = new coordinator generation

   --  Session statistics transported from the agent task to the GTK task.
   --  Strings identify the active session; counters are cumulative unless
   --  explicitly labelled as last-turn values.
   type Session_Stats_Record is record
      Model          : Ada.Strings.Unbounded.Unbounded_String;
      Session_Id     : Ada.Strings.Unbounded.Unbounded_String;
      Turn_Count     : Natural := 0;
      Last_Input     : Natural := 0;
      Last_Output    : Natural := 0;
      Last_Cost_Dmil : Natural := 0;
      Input          : Natural := 0;
      Cache_Read     : Natural := 0;
      Cache_Write    : Natural := 0;
      Output         : Natural := 0;
      Cost_Dmil      : Natural := 0;
   end record;
   --    Set_Session_Identity Text = session identifier for window role
   --    Show_Detail          Text = window title; Text2 = content
   --    Rpc_Frame            Text = encoded coyote-agent-rpc frame
   --    Shutdown           (no extra fields)

   --  Typed status data transported alongside the one-line status text.
   --  Context-window occupancy is deliberately excluded and remains on the
   --  separate Set_Context_Progress update.
   type Status_Snapshot is record
      Current_Model     : Ada.Strings.Unbounded.Unbounded_String;
      Thinking          : Ada.Strings.Unbounded.Unbounded_String;
      Sandbox           : Ada.Strings.Unbounded.Unbounded_String;
      Working_Directory : Ada.Strings.Unbounded.Unbounded_String;
      Session_Id        : Ada.Strings.Unbounded.Unbounded_String;
      Tools_Running     : Natural := 0;
      Tools_Done        : Natural := 0;
      --  Both counts describe the same completed model call, not occupancy.
      Cache_Read        : Coyote_Turn_Summaries.Count;
      Last_Call_Input   : Natural := 0;
   end record;

   type Update_Kind is
     (Begin_Request,
      Complete_Request,
      Append_Text,
      End_Text_Block,
      End_Response,
      End_Step,
      Begin_Thinking,
      Append_Thinking,
      End_Thinking,
      Begin_Tool,
      Set_Tool_Status,
      End_Tool,
      Append_Notice,
      Append_Turn_Footer,
      Append_Action_Strip,
      Set_Source_Directory,
      Set_Status,
      Set_Status_Snapshot,
      Set_Context_Progress,
      Set_Mode,
      Set_Stats,
      Clear_Stats,
      Clear_Conversation,
      Reset_Agents,
      Set_Session_Identity,
      Resume_Canvas,
      Canvas_Prompt_Result,
      Canvas_Model,
      Set_Completion_Notifications,
      Completion_Notification,
      Show_Detail,
      Model_Registry_Refreshed,
      Set_Subagent_Settings_Readout,
      Rpc_Frame,
      Steering_Result,
      Shutdown);

   type Update is record
      Kind             : Update_Kind       := Append_Text;
      --  Captured once, before queueing; retained replay must not retime tools.
      Occurred_At      : Ada.Real_Time.Time := Ada.Real_Time.Clock;
      --  Originating runtime agent; empty is the legacy single-agent value.
      Runtime_Agent_Id : Ada.Strings.Unbounded.Unbounded_String;
      --  RPC frames and session-reset markers share service ordering.
      RPC_Generation   : Natural := 0;
      Text             : Ada.Strings.Unbounded.Unbounded_String;
      Text2            : Ada.Strings.Unbounded.Unbounded_String;
      Text3            : Ada.Strings.Unbounded.Unbounded_String;
      Text4            : Ada.Strings.Unbounded.Unbounded_String;
      Text5            : Ada.Strings.Unbounded.Unbounded_String;
      Text6            : Ada.Strings.Unbounded.Unbounded_String;
      Text7            : Ada.Strings.Unbounded.Unbounded_String;
      Images           : LLM.Types.User_Images.Vector;
      Request_Id       : Natural := 0;
      Tool_Turn        : Natural           := 0;
      Tool_Call        : Natural           := 0;
      Context_Tokens   : Natural           := 0;
      Context_Window   : Natural           := 0;
      Stats            : Session_Stats_Record;
      Snapshot         : Status_Snapshot;
      Turn_Summary     : Coyote_Turn_Summaries.Snapshot;
      Models           : LLM.Model_Registry.Model_Info_Vectors.Vector;
      T_Status         : Tool_Status       := Queued;
      Mode             : Run_Mode          := Idle;
      N_Kind           : Notice_Kind       := Info;
      R_Kind           : Request_Kind      := Prompt;
      F_Kind           : Footer_Kind       := Final_Footer;
      C_Status         : Completion_Status := Completed;
      Enabled          : Boolean           := False;
   end record;

end Coyote_GUI;
