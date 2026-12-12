--  Coyote_App.Frontend — abstract frontend interface.
--
--  All rendering of LLM agent events is routed through this interface.
--  Concrete implementations are the GTK graphical and Plain line-oriented
--  frontends.
--
--  Project: coyote
--  For revision history, see the project version-control log.

with Ada.Strings.Unbounded;
with Coyote_GUI;
with Coyote_Turn_Summaries;
with LLM.Steering;
with LLM.Types;
package Coyote_App.Frontend is

   type Instance is abstract tagged limited null record;

   type Control_Command_Kind is
     (Control_Stop,
      Control_Pause,
      Control_Resume,
      Control_Abort_Tool,
      Control_Set_Sandbox,
      Control_Shutdown);

   type Control_Command is record
      Kind            : Control_Command_Kind := Control_Stop;
      Sandbox_Profile : Ada.Strings.Unbounded.Unbounded_String;
      Tool_Id         : Ada.Strings.Unbounded.Unbounded_String;
      Abort_Message   : Ada.Strings.Unbounded.Unbounded_String;
   end record;

   function Has_Control_Channel (F : Instance) return Boolean is (False);
   function Read_Control
     (F : in out Instance; Command : out Control_Command) return Boolean is
     (False);

   --  Optional text steering path for an active agent run.
   function Steering_Inbox (F : in out Instance)
      return access LLM.Steering.Inbox is (null);
   procedure Report_Steering
     (F          : in out Instance;
      Request_Id : String;
      Status     : LLM.Steering.Delivery_Status;
      Reason     : String := "") is null;

   type Instance_Access is access all Instance'Class;
   --  Update the source directory used to resolve relative Markdown images.
   procedure Set_Source_Directory
     (F : in out Instance; Directory : String) is null;

   --  Update the persistent one-line status display in the GUI.  Text is
   --  already formatted by Coyote_App.Dispatch.Format_Status.
   procedure Set_Status (F : in out Instance; Text : String) is abstract;
   --  Publish a lifecycle status together with the typed data that produced
   --  it.  Text is the lowercase lifecycle word (for example "running" or
   --  "ready"); Snapshot carries model, thinking, sandbox, working
   --  directory, session identity, and tool counters.  Plain_Text is the
   --  formatted legacy status line.  The default implementation preserves
   --  non-GUI behaviour by rendering Plain_Text through Set_Status.
   procedure Set_Status_Snapshot
     (F          : in out Instance;
      Text       :        String;
      Snapshot   :        Coyote_GUI.Status_Snapshot;
      Plain_Text :        String);

   --  Update the context-window fill indicator.  Headless frontends do not
   --  need to render this optional GUI-only value.
   procedure Set_Context_Progress
     (F              : in out Instance;
      Context_Tokens :        Natural;
      Context_Window :        Natural) is null;

   type Run_Mode is
     (Idle,
      Running,
      Armed,
      Paused);

   --  Reflect the current agent lifecycle phase in the frontend.
   procedure Set_Mode (F : in out Instance; Mode : Run_Mode) is abstract;

   type Request_Kind is
     (Prompt,
      Steer);

   --  Identify the semantic start of a submitted request.
   procedure Begin_Request
     (F    : in out Instance;
      Text :        String;
      Kind :        Request_Kind := Prompt) is null;

   procedure Begin_Image_Request
     (F : in out Instance; Text : String;
      Images : LLM.Types.User_Images.Vector;
      Kind : Request_Kind := Prompt);

   --  Stream assistant text. A complete block ends at End_Text_Block.
   procedure Append_Text (F : in out Instance; Text : String) is abstract;

   procedure End_Text_Block (F : in out Instance) is abstract;

   --  Mark the end of one assistant response message.
   procedure End_Response (F : in out Instance) is null;

   --  Close the active assistant step without rendering a footer or action.
   procedure End_Step (F : in out Instance) is null;

   --  Stream a thinking block as flowing frontend text.
   procedure Begin_Thinking (F : in out Instance) is abstract;

   procedure Append_Thinking (F : in out Instance; Text : String) is abstract;

   procedure End_Thinking (F : in out Instance) is abstract;

   --  Tool execution lifecycle.  A card may be queued before an executor
   --  starts it; terminal values describe the execution outcome.
   type Tool_Status is
     (Queued,
      Running,
      Success,
      Error,
      Timed_Out,
      Cancelled);
   subtype Tool_End_Status is Tool_Status range Success .. Cancelled;

   procedure Begin_Tool
     (F                : in out Instance;
      Name             :        String;
      Args_Json        :        String;
      Session_Id       :        String;
      Tool_Id          :        String;
      Model            :        String      := "";
      Source_Directory :        String      := "";
      Session_Start    :        String      := "";
      Turn_Index       :        Positive    := 1;
      Call_In_Turn     :        Positive    := 1;
      Initial_Status   :        Tool_Status := Running) is abstract;

   procedure Set_Tool_Status
     (F : in out Instance; Tool_Id : String; Status : Tool_Status) is abstract;

   procedure End_Tool
     (F           : in out Instance;
      Tool_Id     :        String;
      Status      :        Tool_End_Status;
      Result_Text :        String := "";
      Media_Type  :        String := "") is abstract;

   type Footer_Kind is
     (Step_Footer,
      Final_Footer);

   --  Append a formatted turn footer.  Text and Summary carry the legacy
   --  presentation strings.  Data carries the same values as typed counts
   --  when the producer measured them; unavailable fields stay unknown.
   procedure Append_Turn_Footer
     (F       : in out Instance;
      Text    :        String;
      Kind    :        Footer_Kind := Final_Footer;
      Summary :        String      := "";
      Data    :        Coyote_Turn_Summaries.Snapshot :=
        (others => <>)) is abstract;

   type Completion_Status is
     (Completed,
      Aborted,
      Failed);

   --  Explicitly close the active request.
   procedure Complete_Request
     (F : in out Instance; Status : Completion_Status) is null;

   --  Append a frontend-specific fork action. Plain implementations may
   --  ignore this action; the GUI presents it as a clickable control.
   procedure Append_Fork_Action
     (F      : in out Instance;
      UUID   :        String;
      Turn_N :        Positive;
      Step_N :        Natural := 0) is abstract;

   type Notice_Kind is
     (Info,
      Warning,
      Error);

   --  Append a system notice outside the assistant message stream.
   procedure Append_Notice
     (F : in out Instance; Kind : Notice_Kind; Text : String) is abstract;

   --  Show a named block of content outside the main conversation view.
   procedure Show_Detail
     (F : in out Instance; Title : String; Content : String) is abstract;

   --  Return the next prompt, or "" when the frontend is closed.
   function Read_Prompt (F : in out Instance) return String is abstract;

   --  Signal the frontend to close and release resources.
   procedure Shutdown (F : in out Instance) is abstract;

end Coyote_App.Frontend;
