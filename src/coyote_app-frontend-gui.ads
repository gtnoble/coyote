with Ada.Real_Time;
--  Coyote_App.Frontend.GUI — GTK3 graphical frontend.
--
--  Implements Coyote_App.Frontend.Instance by:
--
--    * Owning a GTK window (GtkWindow with menu, conversation view,
--      prompt input, and status bar).
--
--    * Routing each Frontend primitive to an Update value enqueued in the
--      protected Updates queue.  A GLib idle callback drains the queue on
--      the GTK main loop thread and applies changes to the selected conversation renderer.
--
--    * Providing a Prompt_Queue for user input: the Send button and menu
--      item activations enqueue prompt strings and :command strings.
--      Agent_Task calls Read_Item (GUI-specific), which blocks on the queue.
--
--  Create must be called from the GTK main loop thread (the begin section
--  of Run_GUI) before Gtk.Main.Main is entered.  All other Frontend
--  primitives may be called from any task.
--
--  Project: coyote

with Ada.Containers.Vectors;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Coyote_GUI;
with Coyote_Turn_Summaries;
with Glib;                  use Glib;
with LLM.Agent;
with LLM.Steering;
with LLM.Types;
with LLM.Model_Registry;
with Coyote_GUI.Canvas;
with Coyote_Canvas.Import_Service;
with Coyote_GUI.Conversation_Stack;
with Coyote_GUI.Prompt_Queue;
with Coyote_GUI.Session_Stats_Window;
with Coyote_GUI.Sandbox_Profile_Window;
with Coyote_GUI.Providers_Window;
with Coyote_GUI.Updates;
with Coyote_App.Agent_Registry;
with Coyote_App.Agent_RPC.Service;
with Glib.Main;
with Gtk.Accel_Group;
with Gtk.Combo_Box_Text;
with Gtk.Box;
with Gtk.Tree_Model;
with Gtk.Tree_Store;
with Gtk.Tree_View;
with Gtk.Button;
with Gtk.Check_Button;
with Gtk.Css_Provider;
with Gtk.Dialog;
with Gtk.Image;
with Gtk.Label;
with Gtk.Menu_Bar;
with Gtk.Progress_Bar;
with Gtk.Menu_Item;
with Gtk.Check_Menu_Item;
with Gtk.Separator;
with Gtk.Search_Entry;
with Gtk.Text_Buffer;
with Gtk.Text_View;
with Gtk.Window;
with Gtk.Widget;

package Coyote_App.Frontend.GUI is

   type Instance is new Coyote_App.Frontend.Instance with private;

   --  Initialise the GTK window and register the idle drain callback.
   --  Must be called from the GTK main loop thread.
   procedure Create
     (F                     : in out Instance;
      Win_Name              :        String;
      Pop_Under             :        Boolean := False;
      Notifications_Allowed :        Boolean := True;
      Notifications_Enabled :        Boolean := True;
      Canvas_Waits_For_Session :     Boolean := False);

   --  ── Frontend.Instance overrides ───────────────────────────────────────

   overriding function Steering_Inbox (F : in out Instance)
      return access LLM.Steering.Inbox;
   overriding procedure Report_Steering
     (F          : in out Instance;
      Request_Id : String;
      Status     : LLM.Steering.Delivery_Status;
      Reason     : String := "");

   overriding procedure Set_Source_Directory
     (F : in out Instance; Directory : String);

   overriding procedure Set_Status (F : in out Instance; Text : String);
   overriding procedure Set_Status_Snapshot
     (F          : in out Instance;
      Text       :        String;
      Snapshot   :        Coyote_GUI.Status_Snapshot;
      Plain_Text :        String);

   --  Publish the effective settings for future subagent launches.
   procedure Publish_Subagent_Settings
     (F                   : in out Instance;
      Spec                : String;
      Thinking            : String;
      Model_Overridden    : Boolean;
      Thinking_Overridden : Boolean);

   overriding procedure Set_Context_Progress
     (F              : in out Instance;
      Context_Tokens :        Natural;
      Context_Window :        Natural);

   overriding procedure Set_Mode
     (F : in out Instance; Mode : Coyote_App.Frontend.Run_Mode);

   overriding procedure Begin_Request
     (F    : in out Instance;
      Text :        String;
      Kind : Coyote_App.Frontend.Request_Kind := Coyote_App.Frontend.Prompt);

   overriding procedure Append_Text (F : in out Instance; Text : String);

   overriding procedure End_Text_Block (F : in out Instance);

   overriding procedure End_Response (F : in out Instance);

   overriding procedure End_Step (F : in out Instance);

   overriding procedure Begin_Thinking (F : in out Instance);

   overriding procedure Append_Thinking (F : in out Instance; Text : String);

   overriding procedure End_Thinking (F : in out Instance);

   overriding procedure Begin_Tool
     (F                : in out Instance;
      Name             :        String;
      Args_Json        :        String;
      Session_Id       :        String;
      Tool_Id          :        String;
      Model            :        String                          := "";
      Source_Directory :        String                          := "";
      Session_Start    :        String                          := "";
      Turn_Index       :        Positive                        := 1;
      Call_In_Turn     :        Positive                        := 1;
      Initial_Status   :        Coyote_App.Frontend.Tool_Status :=
        Coyote_App.Frontend.Running);
   overriding procedure Set_Tool_Status
     (F       : in out Instance;
      Tool_Id :        String;
      Status  :        Coyote_App.Frontend.Tool_Status);
   overriding procedure End_Tool
     (F           : in out Instance;
      Tool_Id     :        String;
      Status      :        Coyote_App.Frontend.Tool_End_Status;
      Result_Text :        String := "";
      Media_Type  :        String := "");
   overriding procedure Append_Turn_Footer
     (F       : in out Instance;
      Text    :        String;
      Kind    :        Coyote_App.Frontend.Footer_Kind :=
        Coyote_App.Frontend.Final_Footer;
      Summary :        String                          := "";
      Data    :        Coyote_Turn_Summaries.Snapshot :=
        (others => <>));

   overriding procedure Complete_Request
     (F : in out Instance; Status : Coyote_App.Frontend.Completion_Status);

   overriding procedure Append_Fork_Action
     (F      : in out Instance;
      UUID   :        String;
      Turn_N :        Positive;
      Step_N :        Natural := 0);

   --  Mark the next conversation viewport adjustment change as coming from
   --  a user scroll or keyboard navigation gesture (wheel, touchpad, j/k/g
   --  moves).  The change then updates the auto-scroll preference: ending
   --  away from the bottom turns auto-scroll off, ending at the bottom
   --  turns it on.  Adjustment changes not preceded by this call (streaming,
   --  replay, follow-mode snaps) leave the preference untouched.
   procedure Note_Viewport_Gesture (F : in out Instance);

   overriding procedure Append_Notice
     (F    : in out Instance;
      Kind :        Coyote_App.Frontend.Notice_Kind;
      Text :        String);

   overriding procedure Show_Detail
     (F : in out Instance; Title : String; Content : String);

   --  Read the next item from the prompt queue.  Blocks until an item is
   --  available or Shutdown is called (returns Shutdown_Item in that case).
   --  Called from Agent_Task in Run_GUI; preferred over Read_Prompt.
   function Read_Item
     (F : in out Instance) return Coyote_GUI.Prompt_Queue.Item;

   overriding function Read_Prompt (F : in out Instance) return String;

   overriding procedure Shutdown (F : in out Instance);

   --  ── GUI-specific (not in abstract interface) ──────────────────────────

   --  Queue a typed session-statistics snapshot for the support window.
   procedure Set_Stats_Summary
     (F : in out Instance; Stats : Coyote_GUI.Session_Stats_Record);

   --  Clear the support-window report for a new or switched session.
   procedure Clear_Stats (F : in out Instance);

   --  Open the reusable sandbox profile manager.
   --  Must be called from the GTK main loop thread.
   procedure Show_Sandbox_Profiles (F : in out Instance);

   --  Open (lazily create) the Providers support window.  Must be
   --  called from the GTK main loop thread.
   procedure Show_Providers (F : in out Instance);

   --  Register the agent session so that Stop and application shutdown can
   --  call Request_Abort directly from the GTK callback thread, bypassing
   --  the prompt queue.  Must be called from Agent_Task after
   --  LLM.Agent.Create.
   procedure Register_Session
     (F : in out Instance; S : access LLM.Agent.Session);

   --  Request application shutdown from a GTK callback.  This stops the
   --  process-control monitor, aborts any active request, wakes Agent_Task,
   --  and stops update producers.  The callback is responsible for quitting
   --  the GTK main loop.
   procedure Request_Shutdown (F : in out Instance);

   --  Rotate the worker endpoint and queue a session-wide presentation reset.
   --  Call from Agent_Task after a successful new/switch/fork, before replay
   --  or bootstrap. Never call on GTK: service callbacks may need queue space.
   --  Old workers receive best-effort shutdown; inherited endpoints retire.
   procedure Reset_Agents (F : in out Instance);

   --  Clear only the conversation view, without discarding agent records.
   procedure Clear_Conversation (F : in out Instance);

   --  Enable or disable conversation debug logging to stderr.
   procedure Set_Debug_Logging (F : in out Instance; Enabled : Boolean);

   --  Apply a persisted notification setting to the active GUI.
   procedure Set_Completion_Notifications
     (F : in out Instance; Enabled : Boolean);

   --  Queue a completion notification for GTK-thread evaluation.
   procedure Notify_Completion (F : in out Instance);

   --  Update the window-manager identity for the active session.  The
   --  request is queued so the GTK window is changed only on the GTK task.
   procedure Set_Session_Identity
     (F : in out Instance; Session_Id : String; Canvas_Parent : String := "";
      Canvas_File : String := ""; Enable_Canvas_Import : Boolean := False);
   function Canvas_Target (F : Instance; Session_Id : String)
      return Coyote_Canvas.Import_Service.Endpoint;
   --  Agent-task-only bootstrap wait; normal prompt dispatch is nonblocking.
   procedure Await_Canvas_Target
     (F : in out Instance; Session_Id : String;
      Target : out Coyote_Canvas.Import_Service.Endpoint);

   procedure Resume_Canvas (F : in out Instance);
   procedure Canvas_Model (F : in out Instance; Supported : Boolean);
   procedure Canvas_Prompt_Result
     (F : in out Instance; Session : String; Request_Id : Natural;
      Accepted : Boolean);
   overriding procedure Begin_Image_Request
     (F : in out Instance; Text : String;
      Images : LLM.Types.User_Images.Vector;
      Kind : Coyote_App.Frontend.Request_Kind := Coyote_App.Frontend.Prompt);

   --  Request a forced model catalogue refresh from the Agent_Task.
   procedure Request_Model_Refresh (F : in out Instance);

   --  Publish a refreshed model snapshot to the GTK update queue.
   procedure Publish_Model_Registry
     (F : in out Instance;
      Models : LLM.Model_Registry.Model_Info_Vectors.Vector);

private

   use type Coyote_GUI.Update;

   procedure Build_Product_Information
     (Parent :     Gtk.Window.Gtk_Window;
      Dialog : out Gtk.Dialog.Gtk_Dialog;
      Image  : out Gtk.Image.Gtk_Image);

   procedure Apply_RPC_Frame (F : in out Instance; U : Coyote_GUI.Update);
   procedure Apply_Update (F : in out Instance; U : Coyote_GUI.Update);

   --  Handle a Stop request from the Agent menu or Stop button. A local
   --  selection closes the visible stream sections and reports "stopping"
   --  immediately on the GTK task before requesting the agent abort.
   procedure Request_Stop (F : in out Instance);
   function Poll_Dictation return Boolean;
   procedure Ensure_Dictation_Timer (F : in out Instance);

   protected type Session_Reference is
      procedure Set (Value : access LLM.Agent.Session);
      procedure Request_Abort;
      procedure Request_Tool_Abort (Tool_Id : String; Message : String);
   private
      Value : access LLM.Agent.Session := null;
   end Session_Reference;

   package Update_Vectors is new Ada.Containers.Vectors
     (Index_Type => Positive, Element_Type => Coyote_GUI.Update);

   type History_Entry is record
      Runtime_Id : Unbounded_String;
      Updates    : Update_Vectors.Vector;
   end record;

   package History_Vectors is new Ada.Containers.Vectors
     (Index_Type => Positive, Element_Type => History_Entry);

   type Agent_Status_Entry is record
      Runtime_Id     : Unbounded_String;
      Text           : Unbounded_String;
      Snapshot       : Coyote_GUI.Status_Snapshot;
      Has_Snapshot   : Boolean := False;
      Context_Tokens : Natural := 0;
      Context_Window : Natural := 0;
   end record;

   type Status_Field is
     (Lifecycle_Status, Tool_Counts, Current_Model, Subagent_Model,
      Thinking_Level, Subagent_Thinking, Sandbox_Profile, Working_Directory,
      Session_Identifier);
   type Status_Fields is array (Status_Field) of Gtk.Label.Gtk_Label;
   type Status_Captions is array (Status_Field) of Gtk.Label.Gtk_Label;
   package Agent_Status_Vectors is new Ada.Containers.Vectors
     (Index_Type => Positive, Element_Type => Agent_Status_Entry);

   type Steering_Delivery is record
      Request_Id  : Unbounded_String;
      Target      : Unbounded_String;
      Draft       : Unbounded_String;
      Images      : LLM.Types.User_Images.Vector;
      Revision    : Natural;
   end record;
   package Steering_Deliveries is new Ada.Containers.Vectors
     (Positive, Steering_Delivery);

   type Instance is new Coyote_App.Frontend.Instance with record
      Histories               : History_Vectors.Vector;
      Replaying               : Boolean                      := False;
      --  Latest status text is independent of replayable conversation history.
      Agent_Statuses          : Agent_Status_Vectors.Vector;
      --  Update queue: agent task → GTK idle drain.
      Updates                 : aliased Coyote_GUI.Updates.Queue;
      --  Prompt queue: GTK callbacks → agent task.
      PQ                      : aliased Coyote_GUI.Prompt_Queue.Queue;
      --  Native component-stack presentation.
      Stack                   : Coyote_GUI.Conversation_Stack.Instance;
      --  Runtime hierarchy; it owns no GTK objects.
      Agent_Registry          : Coyote_App.Agent_Registry.Registry;
      Root_Agent_Id           : Unbounded_String;
      --  Coordinator-side local RPC service.  Its callback only enqueues
      --  opaque frames; GTK state is applied by Drain_Idle.
      RPC_Service             : Coyote_App.Agent_RPC.Service.Service;
      RPC_Endpoint            : Unbounded_String;
      --  GTK-owned applied generation; callbacks carry immutable tags.
      RPC_Generation          : Natural := 0;
      Selected_Agent_Id : Unbounded_String := To_Unbounded_String ("root");
      RPC_Request_Sequence    : Natural                      := 0;
      Root_Steering           : aliased LLM.Steering.Inbox;
      Pending_Steering        : Steering_Deliveries.Vector;
      Prompt_Revision         : Natural := 0;
      --  GTK widgets.
      Win                     : Gtk.Window.Gtk_Window;
      Agents_Window           : Gtk.Window.Gtk_Window;
      Agents_Store            : Gtk.Tree_Store.Gtk_Tree_Store;
      Agents_View             : Gtk.Tree_View.Gtk_Tree_View;
      Agent_Root_Iter         : Gtk.Tree_Model.Gtk_Tree_Iter :=
        Gtk.Tree_Model.Null_Iter;
      Render_Markdown_Item    : Gtk.Check_Menu_Item.Gtk_Check_Menu_Item;
      Stop_Item               : Gtk.Menu_Item.Gtk_Menu_Item;
      Abort_Tool_Item         : Gtk.Menu_Item.Gtk_Menu_Item;
      Abort_Tool_Message_Item : Gtk.Menu_Item.Gtk_Menu_Item;
      Pause_Item              : Gtk.Menu_Item.Gtk_Menu_Item;
      Resume_Item             : Gtk.Menu_Item.Gtk_Menu_Item;
      Clear_Item              : Gtk.Menu_Item.Gtk_Menu_Item;
      Cut_Item                : Gtk.Menu_Item.Gtk_Menu_Item;
      Copy_Item               : Gtk.Menu_Item.Gtk_Menu_Item;
      Paste_Item              : Gtk.Menu_Item.Gtk_Menu_Item;
      Select_All_Item         : Gtk.Menu_Item.Gtk_Menu_Item;
      Deselect_Item           : Gtk.Menu_Item.Gtk_Menu_Item;
      Find_Item               : Gtk.Menu_Item.Gtk_Menu_Item;
      Search_Row              : Gtk.Box.Gtk_Box;
      Search_Entry            : Gtk.Search_Entry.Gtk_Search_Entry;
      Search_Count            : Gtk.Label.Gtk_Label;
      Search_Previous_Button  : Gtk.Button.Gtk_Button;
      Search_Next_Button      : Gtk.Button.Gtk_Button;
      Search_Close_Button     : Gtk.Button.Gtk_Button;
      Search_Previous_Focus   : Gtk.Widget.Gtk_Widget;
      Notification_Check      : Gtk.Check_Button.Gtk_Check_Button;
      Notifications_Allowed   : Boolean                      := False;
      Notifications_Enabled   : Boolean                      := False;
      Accel_Group             : Gtk.Accel_Group.Gtk_Accel_Group;
      Menu_Bar                : Gtk.Menu_Bar.Gtk_Menu_Bar;
      Prompt_View             : Gtk.Text_View.Gtk_Text_View;
      Prompt_Buf              : Gtk.Text_Buffer.Gtk_Text_Buffer;
      Dictate_Btn             : Gtk.Button.Gtk_Button;
      Dictation_Stop          : Gtk.Button.Gtk_Button;
      Dictation_Save          : Gtk.Button.Gtk_Button;
      Dictation_Cancel        : Gtk.Button.Gtk_Button;
      Dictation_Label         : Gtk.Label.Gtk_Label;
      Dictation_Timer         : Glib.Main.G_Source_Id := 0;
      Dictation_Model         : Unbounded_String;
      Dictation_Require_ZDR   : Boolean := True;
      Dictation_Started       : Ada.Real_Time.Time :=
        Ada.Real_Time.Time_First;
      Dictation_Error         : Unbounded_String;
      Dictation_Generation    : Natural := 0;
      Dictation_Chooser_Serial : Natural := 0;
      Dictation_Chooser_Active : Boolean := False;
      Dictation_Chooser_Generation : Natural := 0;
      Send_Btn                : Gtk.Button.Gtk_Button;
      Stop_Btn                : Gtk.Button.Gtk_Button;
      Displayed_Status        : Unbounded_String;
      Footer_Fields           : Status_Fields;
      Footer_Captions         : Status_Captions;
      Footer_Zoom_Style       : Gtk.Css_Provider.Gtk_Css_Provider;
      Context_Caption         : Gtk.Label.Gtk_Label;
      Context_Readout         : Gtk.Label.Gtk_Label;
      Status_Content_Box      : Gtk.Box.Gtk_Box;
      Context_Progress        : Gtk.Progress_Bar.Gtk_Progress_Bar;
      Cache_Reuse_Caption     : Gtk.Label.Gtk_Label;
      Cache_Reuse_Readout     : Gtk.Label.Gtk_Label;
      Cache_Reuse_Progress    : Gtk.Progress_Bar.Gtk_Progress_Bar;
      Prompt_Box              : Gtk.Box.Gtk_Box;
      Status_Box              : Gtk.Box.Gtk_Box;
      Conversation_Prompt_Sep : Gtk.Separator.Gtk_Separator;
      Prompt_Status_Sep       : Gtk.Separator.Gtk_Separator;
      Outer_Box               : Gtk.Box.Gtk_Box;
      --  State
      Win_Name                : Unbounded_String;
      Canvas_Window           : aliased Coyote_GUI.Canvas.Instance;
      Canvas_Publication      : aliased Coyote_Canvas.Import_Service.Binding;
      Canvas_Item             : Gtk.Menu_Item.Gtk_Menu_Item;
      Canvas_Transition       : Boolean := False;
      Canvas_Session          : Unbounded_String;
      Canvas_Binding          : Natural := 0;
      Canvas_Bound            : Boolean := False;
      Canvas_Model_OK         : Boolean := False;
      Attachments             : LLM.Types.User_Images.Vector;
      Attachment_Text         : Unbounded_String;
      Attachment_Serial           : Natural := 0;
      Attachment_Pending          : Boolean := False;
      Attachment_Pending_Steering : Boolean := False;
      Attachment_Rejected         : Boolean := False;
      Attachment_Panel        : Gtk.Box.Gtk_Box;
      Attachment_Label        : Gtk.Label.Gtk_Label;
      Attachment_Choice       : Gtk.Combo_Box_Text.Gtk_Combo_Box_Text;
      Attachment_Note         : Gtk.Label.Gtk_Label;
      Attachment_Up, Attachment_Down, Attachment_Remove,
        Attachment_Show, Attachment_Restore : Gtk.Button.Gtk_Button;
      Stats_Window            : Coyote_GUI.Session_Stats_Window.Instance;
      Sandbox_Profile_Window  : aliased Coyote_GUI.Sandbox_Profile_Window
        .Instance;
      Sandbox_Profiles_Item   : Gtk.Menu_Item.Gtk_Menu_Item;
      Providers_Window    : aliased Coyote_GUI.Providers_Window.Instance;
      Providers_Item      : Gtk.Menu_Item.Gtk_Menu_Item;
      Current_Mode : Coyote_App.Frontend.Run_Mode := Coyote_App.Frontend.Idle;
      Agent_Sess              : Session_Reference;
      --  Auto-scroll preference: when True, the conversation view follows
      --  new content at the bottom.  Controlled by the View > Auto-scroll
      --  check menu item and by user scroll gestures (scrolling away from
      --  the bottom turns it off; returning to the bottom turns it on).
      --  The stack applies it through Conversation_Stack.Set_Following and
      --  refuses to snap during an action-button press so clicks survive
      --  content motion (PCR-162).  Enabled by default.
      Auto_Scroll             : Boolean                      := True;
      Auto_Scroll_Item        : Gtk.Check_Menu_Item.Gtk_Check_Menu_Item;
      --  Set around user viewport gestures (wheel, keyboard moves) so the
      --  resulting adjustment change can update the auto-scroll state.
      Scroll_Gesture          : Boolean                      := False;
      Agents_Window_Item      : Gtk.Check_Menu_Item.Gtk_Check_Menu_Item;
      Zoom_Level              : Integer                      := 0;
      Smooth_Zoom_Accumulator : Gdouble                      := 0.0;
      --  True after Shift+F1 until the next click selects a help target.
      Help_Mode               : Boolean                      := False;
      --  Set on the GTK task when the user requests Stop, cleared when the
      --  turn ends. The queue drain suppresses trailing streamed content
      --  and finalize updates while it is set, so a Stop click stops the
      --  visible thinking or text stream immediately.
      Stop_Pending            : Boolean                      := False;
   end record;

end Coyote_App.Frontend.GUI;
