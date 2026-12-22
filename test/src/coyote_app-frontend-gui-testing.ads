--  Coyote_App.Frontend.GUI.Testing — test-only widget accessors.
--
--  Project: coyote

with Ada.Real_Time;
with Coyote_App.Agent_RPC;
with Coyote_GUI;
with Gtk.Adjustment;
with Gtk.Box;
with Gtk.Button;
with Gtk.Check_Menu_Item;
with Gtk.Dialog;
with Gtk.Event_Box;
with Gtk.Flow_Box;
with Gtk.Label;
with Gtk.Image;
with Gtk.Menu_Item;
with Gtk.Progress_Bar;
with Gtk.Separator;
with Gtk.Tree_View;
with Gtk.Window;

package Coyote_App.Frontend.GUI.Testing is

   function Status_Text
     (F : Coyote_App.Frontend.GUI.Instance) return String;

   --  Every footer value is a selectable Gtk.Label: read-only in the sense
   --  that it cannot be edited, but focusable and copyable.
   function Status_Fields_Read_Only
     (F : Coyote_App.Frontend.GUI.Instance) return Boolean;

   --  Every typed footer field and caption is mapped, including the model
   --  and session groups that remain visible for every selected agent.
   function Status_Fields_Visible
     (F : Coyote_App.Frontend.GUI.Instance) return Boolean;

   --  Typed status snapshot readouts for the selected agent.
   function Tool_Counts_Text
     (F : Coyote_App.Frontend.GUI.Instance) return String;

   function Current_Model_Text
     (F : Coyote_App.Frontend.GUI.Instance) return String;

   function Subagent_Model_Text
     (F : Coyote_App.Frontend.GUI.Instance) return String;

   function Subagent_Thinking_Text
     (F : Coyote_App.Frontend.GUI.Instance) return String;

   function Thinking_Level_Text
     (F : Coyote_App.Frontend.GUI.Instance) return String;

   function Sandbox_Profile_Text
     (F : Coyote_App.Frontend.GUI.Instance) return String;

   function Working_Directory_Text
     (F : Coyote_App.Frontend.GUI.Instance) return String;

   function Session_Identifier_Text
     (F : Coyote_App.Frontend.GUI.Instance) return String;

   --  Context meter text and tooltip for the selected agent.
   function Context_Text
     (F : Coyote_App.Frontend.GUI.Instance) return String;

   function Context_Tooltip_Text
     (F : Coyote_App.Frontend.GUI.Instance) return String;

   --  Cache-reuse meter widgets, text, and tooltip for the selected agent.
   --  The meter shows the cached share of the last model call's input.
   function Cache_Reuse_Progress
     (F : Coyote_App.Frontend.GUI.Instance)
     return Gtk.Progress_Bar.Gtk_Progress_Bar;

   function Cache_Reuse_Readout
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Label.Gtk_Label;

   function Cache_Reuse_Caption
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Label.Gtk_Label;

   function Cache_Reuse_Text
     (F : Coyote_App.Frontend.GUI.Instance) return String;

   function Cache_Reuse_Tooltip_Text
     (F : Coyote_App.Frontend.GUI.Instance) return String;

   function Main_Window
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Window.Gtk_Window;

   procedure Click_Send (F : in out Instance);
   function Attachment_Count (F : Instance) return Natural;

   function Canvas_Window
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Window.Gtk_Window;

   function Canvas_Item
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Menu_Item.Gtk_Menu_Item;

   function Outer_Box
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Box.Gtk_Box;

   function Prompt_Box
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Box.Gtk_Box;

   function Status_Box
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Box.Gtk_Box;

   --  The status content box remains a vertical Gtk.Box whose sole child
   --  is the width-adaptive footer group.
   function Status_Content_Box
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Box.Gtk_Box;

   --  The status area is a vertical box whose sole child is the help
   --  EventBox; the content box lives inside that EventBox.
   function Status_Event_Box
     (F : Coyote_App.Frontend.GUI.Instance)
      return Gtk.Event_Box.Gtk_Event_Box;

   --  Width-adaptive footer: the status content box's sole child is an
   --  outer footer flow whose three framed cells wrap the field groups.
   function Status_Footer_Group
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Flow_Box.Gtk_Flow_Box;

   --  Footer groups inside the outer flow, in packing order: Activity,
   --  Models, Session.
   function Status_Activity_Group
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Flow_Box.Gtk_Flow_Box;
   function Status_Models_Group
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Flow_Box.Gtk_Flow_Box;
   function Status_Session_Group
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Flow_Box.Gtk_Flow_Box;

   --  Selectable single-line Status value label; the Edit menu copies the
   --  focused label through GTK's copy-clipboard action.
   function Status_Value
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Label.Gtk_Label;

   --  Edit > Copy menu item, used to exercise the focused-label copy path.
   function Copy_Menu_Item
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Menu_Item.Gtk_Menu_Item;

   function Context_Progress
     (F : Coyote_App.Frontend.GUI.Instance)
     return Gtk.Progress_Bar.Gtk_Progress_Bar;

   function Context_Readout
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Label.Gtk_Label;

   function Conversation_Prompt_Separator
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Separator.Gtk_Separator;

   function Prompt_Status_Separator
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Separator.Gtk_Separator;

   function Agents_Window
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Window.Gtk_Window;

   function Agents_View
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Tree_View.Gtk_Tree_View;

   function Sandbox_Profiles_Item
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Menu_Item.Gtk_Menu_Item;

   function Sandbox_Profiles_Created
     (F : Coyote_App.Frontend.GUI.Instance) return Boolean;

   function Sandbox_Profiles_Title
     (F : Coyote_App.Frontend.GUI.Instance) return String;

   procedure Apply_Handshake
     (F               : in out Coyote_App.Frontend.GUI.Instance;
      Agent_Id        :        String;
      Parent_Agent_Id :        String;
      Label           :        String);

   procedure Apply_Handshake
     (F               : in out Coyote_App.Frontend.GUI.Instance;
      RPC_Generation  :        Natural;
      Agent_Id        :        String;
      Parent_Agent_Id :        String;
      Label           :        String);

   procedure Apply_Event
     (F          : in out Coyote_App.Frontend.GUI.Instance;
      Agent_Id   :        String;
      Sequence   :        Natural;
      Event_Name :        Coyote_App.Agent_RPC.Event_Kind;
      Payload    :        String;
      At_Time    :        Ada.Real_Time.Time := Ada.Real_Time.Clock);

   procedure Apply_Event
     (F              : in out Coyote_App.Frontend.GUI.Instance;
      RPC_Generation :        Natural;
      Agent_Id       :        String;
      Sequence       :        Natural;
      Event_Name     :        Coyote_App.Agent_RPC.Event_Kind;
      Payload        :        String;
      At_Time        :        Ada.Real_Time.Time := Ada.Real_Time.Clock);

   procedure Apply_Terminal
     (F              : in out Coyote_App.Frontend.GUI.Instance;
      RPC_Generation :        Natural;
      Agent_Id       :        String;
      Status         :        Coyote_App.Agent_RPC.Terminal_Status;
      At_Time        :        Ada.Real_Time.Time := Ada.Real_Time.Clock);

   procedure Reset_Agents_From_Task
     (F : in out Coyote_App.Frontend.GUI.Instance);

   procedure Select_Agent
     (F : in out Coyote_App.Frontend.GUI.Instance;
      Agent_Id :        String);

   function GTK_Selected_Agent
     (F : Coyote_App.Frontend.GUI.Instance) return String;

   function RPC_Generation
     (F : Coyote_App.Frontend.GUI.Instance) return Natural;

   function RPC_Service_Running
     (F : Coyote_App.Frontend.GUI.Instance) return Boolean;

   function RPC_Service_Endpoint
     (F : Coyote_App.Frontend.GUI.Instance) return String;

   function Next_RPC_Endpoint
     (F : Coyote_App.Frontend.GUI.Instance) return String;

   function Non_Root_History_Count
     (F : Coyote_App.Frontend.GUI.Instance) return Natural;

   function Root_Session_Identity
     (F : Coyote_App.Frontend.GUI.Instance) return String;

   function Registry_Count
     (F : Coyote_App.Frontend.GUI.Instance) return Natural;

   function History_Entry_Count
     (F : Coyote_App.Frontend.GUI.Instance) return Natural;

   function History_Update_Count
     (F : Coyote_App.Frontend.GUI.Instance) return Natural;

   function History_Update_Text
     (F          : Coyote_App.Frontend.GUI.Instance;
      Runtime_Id : String;
      Index      : Positive) return String;
   --  Text of the Index-th retained update for Runtime_Id; "" when absent.

   function Selected_Agent
     (F : Coyote_App.Frontend.GUI.Instance) return String;

   function Root_Ready
     (F : Coyote_App.Frontend.GUI.Instance) return Boolean;

   function Image_Source_Directory
     (F : Coyote_App.Frontend.GUI.Instance) return String;

   function Conversation_Has_Exchange
     (F : Coyote_App.Frontend.GUI.Instance) return Boolean;

   function Conversation_Active_Text
     (F : Coyote_App.Frontend.GUI.Instance) return String;

   function Conversation_Thinking_Text
     (F : Coyote_App.Frontend.GUI.Instance) return String;

   function Conversation_Tool_Count
     (F : Coyote_App.Frontend.GUI.Instance) return Natural;

   function Tool_Status_Label
     (F       : Coyote_App.Frontend.GUI.Instance;
      Tool_Id : String)
      return String;

   function Tool_Elapsed_Label
     (F : Coyote_App.Frontend.GUI.Instance; Tool_Id : String) return String;

   procedure Refresh_Tool_Times
     (F : in out Coyote_App.Frontend.GUI.Instance;
      At_Time : Ada.Real_Time.Time);

   function Tool_Detail
     (F       : Coyote_App.Frontend.GUI.Instance;
      Tool_Id : String)
      return Coyote_GUI.Tool_Info;

   procedure Build_Product_Information
     (F      :     Coyote_App.Frontend.GUI.Instance;
      Dialog : out Gtk.Dialog.Gtk_Dialog;
      Image  : out Gtk.Image.Gtk_Image);

   --  Drive the local Stop request path used by the Agent menu and Stop
   --  button. With no registered agent session it exercises the
   --  immediate visible-state response only.
   procedure Request_Stop (F : in out Coyote_App.Frontend.GUI.Instance);

   function Stop_Pending
     (F : Coyote_App.Frontend.GUI.Instance) return Boolean;

   function Root_Status_Text
     (F : Coyote_App.Frontend.GUI.Instance) return String;

   function Conversation_Step_Open
     (F : Coyote_App.Frontend.GUI.Instance) return Boolean;

   function Conversation_Completed
     (F : Coyote_App.Frontend.GUI.Instance) return Boolean;

   --  Auto-scroll preference and its View menu check (PCR-162).
   function Auto_Scroll
     (F : Coyote_App.Frontend.GUI.Instance) return Boolean;

   function Auto_Scroll_Item
     (F : Coyote_App.Frontend.GUI.Instance)
      return Gtk.Check_Menu_Item.Gtk_Check_Menu_Item;

   --  Outer conversation viewport adjustment (PCR-162).
   function Conversation_Vadjustment
     (F : Coyote_App.Frontend.GUI.Instance)
      return Gtk.Adjustment.Gtk_Adjustment;

   --  The Index'th Fork button in the conversation (PCR-162).
   function Conversation_Fork_Button
     (F     : Coyote_App.Frontend.GUI.Instance;
      Index : Positive := 1) return Gtk.Button.Gtk_Button;

   --  The conversation stack's follow-mode state (PCR-162).
   function Conversation_Following
     (F : Coyote_App.Frontend.GUI.Instance) return Boolean;

   --  Prompt draft accessors for steering tests.
   procedure Set_Prompt (F : in out Instance; Text : String);
   --  Replace the prompt draft text.

   function Prompt_Text (F : Instance) return String;

   procedure Set_Prompt_Caret (F : in out Instance; Offset : Natural);
   procedure Deliver_Dictation_Result
     (F : in out Instance; Text : String);
   --  Current prompt draft text.

end Coyote_App.Frontend.GUI.Testing;
