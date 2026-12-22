--  Coyote_App.Frontend.GUI.Testing — test-only widget accessors.
--
--  Project: coyote

with Ada.Real_Time;
with Ada.Exceptions;
with Ada.Strings;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Coyote_App.Agent_RPC;
with Coyote_Dictation_Jobs;
with Coyote_App.Agent_Registry;
with Coyote_App.Agent_RPC.Service;
with Coyote_GUI;
with Coyote_GUI.Conversation_Stack.Testing;
with GNAT.OS_Lib;
with Glib;
with Glib.Values;
with Gtk.Bin;
with Gtk.Box;
with Gtk.Flow_Box;
with Gtk.Flow_Box_Child;
with Gtk.Text_Buffer;
with Gtk.Text_Iter;
with Gtk.Widget;

package body Coyote_App.Frontend.GUI.Testing is
   use type Coyote_App.Agent_Registry.Lifecycle_Status;
   use type Gtk.Flow_Box.Gtk_Flow_Box;
   use type Gtk.Flow_Box_Child.Gtk_Flow_Box_Child;
   use type Gtk.Tree_Model.Gtk_Tree_Iter;
   use type Gtk.Widget.Gtk_Widget;

   function Status_Text
     (F : Coyote_App.Frontend.GUI.Instance) return String
   is
   begin
      return To_String (F.Displayed_Status);
   end Status_Text;

   function Status_Fields_Read_Only
     (F : Coyote_App.Frontend.GUI.Instance) return Boolean
   is
   begin
      --  Footer values are labels, not entries: they cannot be edited, and
      --  selectable labels remain focusable and copyable.
      for Id in Coyote_App.Frontend.GUI.Status_Field loop
         if not F.Footer_Fields (Id).Get_Selectable then
            return False;
         end if;
      end loop;
      return True;
   end Status_Fields_Read_Only;

   function Status_Fields_Visible
     (F : Coyote_App.Frontend.GUI.Instance) return Boolean
   is
   begin
      for Id in Coyote_App.Frontend.GUI.Status_Field loop
         if not F.Footer_Fields (Id).Get_Visible
           or else not F.Footer_Captions (Id).Get_Visible
         then
            return False;
         end if;
      end loop;
      return True;
   end Status_Fields_Visible;

   function Field_Text
     (F : Coyote_App.Frontend.GUI.Instance;
      Id : Coyote_App.Frontend.GUI.Status_Field) return String is
   begin
      return F.Footer_Fields (Id).Get_Text;
   end Field_Text;

   function Tool_Counts_Text
     (F : Coyote_App.Frontend.GUI.Instance) return String is
   begin
      return Field_Text (F, Coyote_App.Frontend.GUI.Tool_Counts);
   end Tool_Counts_Text;

   function Current_Model_Text
     (F : Coyote_App.Frontend.GUI.Instance) return String is
   begin
      return Field_Text (F, Coyote_App.Frontend.GUI.Current_Model);
   end Current_Model_Text;

   function Subagent_Model_Text
     (F : Coyote_App.Frontend.GUI.Instance) return String is
   begin
      return Field_Text (F, Coyote_App.Frontend.GUI.Subagent_Model);
   end Subagent_Model_Text;

   function Subagent_Thinking_Text
     (F : Coyote_App.Frontend.GUI.Instance) return String is
   begin
      return Field_Text (F, Coyote_App.Frontend.GUI.Subagent_Thinking);
   end Subagent_Thinking_Text;

   function Thinking_Level_Text
     (F : Coyote_App.Frontend.GUI.Instance) return String is
   begin
      return Field_Text (F, Coyote_App.Frontend.GUI.Thinking_Level);
   end Thinking_Level_Text;

   function Sandbox_Profile_Text
     (F : Coyote_App.Frontend.GUI.Instance) return String is
   begin
      return Field_Text (F, Coyote_App.Frontend.GUI.Sandbox_Profile);
   end Sandbox_Profile_Text;

   function Working_Directory_Text
     (F : Coyote_App.Frontend.GUI.Instance) return String is
   begin
      return Field_Text (F, Coyote_App.Frontend.GUI.Working_Directory);
   end Working_Directory_Text;

   function Session_Identifier_Text
     (F : Coyote_App.Frontend.GUI.Instance) return String is
   begin
      return Field_Text (F, Coyote_App.Frontend.GUI.Session_Identifier);
   end Session_Identifier_Text;

   function Context_Text
     (F : Coyote_App.Frontend.GUI.Instance) return String is
   begin
      return F.Context_Readout.Get_Text;
   end Context_Text;

   function Context_Tooltip_Text
     (F : Coyote_App.Frontend.GUI.Instance) return String is
   begin
      return F.Context_Progress.Get_Tooltip_Text;
   end Context_Tooltip_Text;

   function Cache_Reuse_Progress
     (F : Coyote_App.Frontend.GUI.Instance)
     return Gtk.Progress_Bar.Gtk_Progress_Bar
   is
   begin
      return F.Cache_Reuse_Progress;
   end Cache_Reuse_Progress;

   function Cache_Reuse_Readout
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Label.Gtk_Label is
   begin
      return F.Cache_Reuse_Readout;
   end Cache_Reuse_Readout;

   function Cache_Reuse_Caption
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Label.Gtk_Label is
   begin
      return F.Cache_Reuse_Caption;
   end Cache_Reuse_Caption;

   function Cache_Reuse_Text
     (F : Coyote_App.Frontend.GUI.Instance) return String is
   begin
      return F.Cache_Reuse_Readout.Get_Text;
   end Cache_Reuse_Text;

   function Cache_Reuse_Tooltip_Text
     (F : Coyote_App.Frontend.GUI.Instance) return String is
   begin
      return F.Cache_Reuse_Progress.Get_Tooltip_Text;
   end Cache_Reuse_Tooltip_Text;

   function Main_Window
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Window.Gtk_Window
   is
   begin
      return F.Win;
   end Main_Window;

   procedure Click_Send (F : in out Instance) is
   begin
      F.Send_Btn.Clicked;
   end Click_Send;

   function Attachment_Count (F : Instance) return Natural is
     (Natural (F.Attachments.Length));

   function Canvas_Window
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Window.Gtk_Window is
     (Coyote_GUI.Canvas.Window (F.Canvas_Window));

   function Canvas_Item
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Menu_Item.Gtk_Menu_Item is (F.Canvas_Item);

   function Outer_Box
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Box.Gtk_Box
   is
   begin
      return F.Outer_Box;
   end Outer_Box;

   function Prompt_Box
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Box.Gtk_Box
   is
   begin
      return F.Prompt_Box;
   end Prompt_Box;

   function Status_Box
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Box.Gtk_Box
   is
   begin
      return F.Status_Box;
   end Status_Box;

   function Status_Content_Box
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Box.Gtk_Box
   is
   begin
      return F.Status_Content_Box;
   end Status_Content_Box;

   function Status_Event_Box
     (F : Coyote_App.Frontend.GUI.Instance)
      return Gtk.Event_Box.Gtk_Event_Box
   is
      Parent : constant Gtk.Widget.Gtk_Widget :=
        F.Status_Content_Box.Get_Parent;
   begin
      return Gtk.Event_Box.Gtk_Event_Box (Parent);
   end Status_Event_Box;

   function Status_Footer_Group
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Flow_Box.Gtk_Flow_Box
   is
      Child : constant Gtk.Widget.Gtk_Widget :=
        Gtk.Box.Get_Child (F.Status_Content_Box, 0);
   begin
      if Child /= null
        and then Child.all in Gtk.Flow_Box.Gtk_Flow_Box_Record'Class
      then
         return Gtk.Flow_Box.Gtk_Flow_Box (Child);
      end if;
      return null;
   end Status_Footer_Group;

   procedure Status_Groups
     (F       :     Coyote_App.Frontend.GUI.Instance;
      Activity : out Gtk.Flow_Box.Gtk_Flow_Box;
      Models   : out Gtk.Flow_Box.Gtk_Flow_Box;
      Session  : out Gtk.Flow_Box.Gtk_Flow_Box)
   is
      Footer : constant Gtk.Flow_Box.Gtk_Flow_Box :=
        Status_Footer_Group (F);
      Cell   : Gtk.Flow_Box_Child.Gtk_Flow_Box_Child;
      Child  : Gtk.Widget.Gtk_Widget;
   begin
      Activity := null;
      Models   := null;
      Session  := null;
      if Footer = null then
         return;
      end if;
      for Index in 0 .. 2 loop
         Cell := Footer.Get_Child_At_Index (Glib.Gint (Index));
         exit when Cell = null;
         Child := Gtk.Bin.Get_Child (Gtk.Bin.Gtk_Bin (Cell));
         if Child /= null
           and then Child.all in Gtk.Flow_Box.Gtk_Flow_Box_Record'Class
         then
            case Index is
               when 0 =>
                  Activity := Gtk.Flow_Box.Gtk_Flow_Box (Child);
               when 1 =>
                  Models := Gtk.Flow_Box.Gtk_Flow_Box (Child);
               when 2 =>
                  Session := Gtk.Flow_Box.Gtk_Flow_Box (Child);
               when others =>
                  null;
            end case;
         end if;
      end loop;
   end Status_Groups;

   function Status_Activity_Group
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Flow_Box.Gtk_Flow_Box
   is
      Activity, Models, Session : Gtk.Flow_Box.Gtk_Flow_Box;
   begin
      Status_Groups (F, Activity, Models, Session);
      return Activity;
   end Status_Activity_Group;

   function Status_Models_Group
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Flow_Box.Gtk_Flow_Box
   is
      Activity, Models, Session : Gtk.Flow_Box.Gtk_Flow_Box;
   begin
      Status_Groups (F, Activity, Models, Session);
      return Models;
   end Status_Models_Group;

   function Status_Session_Group
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Flow_Box.Gtk_Flow_Box
   is
      Activity, Models, Session : Gtk.Flow_Box.Gtk_Flow_Box;
   begin
      Status_Groups (F, Activity, Models, Session);
      return Session;
   end Status_Session_Group;

   function Status_Value
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Label.Gtk_Label is
   begin
      return F.Footer_Fields (Lifecycle_Status);
   end Status_Value;

   function Copy_Menu_Item
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Menu_Item.Gtk_Menu_Item
   is
   begin
      return F.Copy_Item;
   end Copy_Menu_Item;

   function Context_Progress
     (F : Coyote_App.Frontend.GUI.Instance)
     return Gtk.Progress_Bar.Gtk_Progress_Bar
   is
   begin
      return F.Context_Progress;
   end Context_Progress;

   function Context_Readout
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Label.Gtk_Label is
   begin
      return F.Context_Readout;
   end Context_Readout;

   function Conversation_Prompt_Separator
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Separator.Gtk_Separator
   is
   begin
      return F.Conversation_Prompt_Sep;
   end Conversation_Prompt_Separator;

   function Prompt_Status_Separator
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Separator.Gtk_Separator
   is
   begin
      return F.Prompt_Status_Sep;
   end Prompt_Status_Separator;

   function Agents_Window
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Window.Gtk_Window
   is
   begin
      return F.Agents_Window;
   end Agents_Window;

   function Agents_View
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Tree_View.Gtk_Tree_View
   is
   begin
      return F.Agents_View;
   end Agents_View;

   function Sandbox_Profiles_Item
     (F : Coyote_App.Frontend.GUI.Instance) return Gtk.Menu_Item.Gtk_Menu_Item
   is
   begin
      return F.Sandbox_Profiles_Item;
   end Sandbox_Profiles_Item;

   function Sandbox_Profiles_Created
     (F : Coyote_App.Frontend.GUI.Instance) return Boolean
   is
   begin
      return
        Coyote_GUI.Sandbox_Profile_Window.Is_Created
          (F.Sandbox_Profile_Window);
   end Sandbox_Profiles_Created;

   function Sandbox_Profiles_Title
     (F : Coyote_App.Frontend.GUI.Instance) return String
   is
   begin
      return
        Coyote_GUI.Sandbox_Profile_Window.Window_Title
          (F.Sandbox_Profile_Window);
   end Sandbox_Profiles_Title;

   procedure Apply_Handshake
     (F               : in out Coyote_App.Frontend.GUI.Instance;
      Agent_Id        :        String;
      Parent_Agent_Id :        String;
      Label           :        String)
   is
   begin
      Apply_Handshake
        (F, RPC_Generation (F), Agent_Id, Parent_Agent_Id, Label);
   end Apply_Handshake;

   procedure Apply_Handshake
     (F               : in out Coyote_App.Frontend.GUI.Instance;
      RPC_Generation  :        Natural;
      Agent_Id        :        String;
      Parent_Agent_Id :        String;
      Label           :        String)
   is
      Update : Coyote_GUI.Update;
   begin
      Update.Kind           := Coyote_GUI.Rpc_Frame;
      Update.RPC_Generation := RPC_Generation;
      Update.Text :=
        To_Unbounded_String
          (Coyote_App.Agent_RPC.Encode
             (Coyote_App.Agent_RPC.Make_Handshake
                (Agent_Id        => Agent_Id,
                 Parent_Agent_Id => Parent_Agent_Id,
                 Label           => Label)));
      Coyote_App.Frontend.GUI.Apply_RPC_Frame (F, Update);
   end Apply_Handshake;

   procedure Apply_Event
     (F          : in out Coyote_App.Frontend.GUI.Instance;
      Agent_Id   :        String;
      Sequence   :        Natural;
      Event_Name :        Coyote_App.Agent_RPC.Event_Kind;
      Payload    :        String;
      At_Time    :        Ada.Real_Time.Time := Ada.Real_Time.Clock)
   is
   begin
      Apply_Event
        (F, RPC_Generation (F), Agent_Id, Sequence, Event_Name, Payload,
         At_Time);
   end Apply_Event;

   procedure Apply_Event
     (F              : in out Coyote_App.Frontend.GUI.Instance;
      RPC_Generation :        Natural;
      Agent_Id       :        String;
      Sequence       :        Natural;
      Event_Name     :        Coyote_App.Agent_RPC.Event_Kind;
      Payload        :        String;
      At_Time        :        Ada.Real_Time.Time := Ada.Real_Time.Clock)
   is
      Update : Coyote_GUI.Update;
   begin
      Update.Occurred_At := At_Time;
      Update.Kind           := Coyote_GUI.Rpc_Frame;
      Update.RPC_Generation := RPC_Generation;
      Update.Text :=
        To_Unbounded_String
          (Coyote_App.Agent_RPC.Encode
             (Coyote_App.Agent_RPC.Make_Event
                (Agent_Id     => Agent_Id,
                 Sequence     => Sequence,
                 Event_Name   => Event_Name,
                 Payload_Json => Payload)));
      Coyote_App.Frontend.GUI.Apply_RPC_Frame (F, Update);
   end Apply_Event;

   procedure Apply_Terminal
     (F              : in out Coyote_App.Frontend.GUI.Instance;
      RPC_Generation :        Natural;
      Agent_Id       :        String;
      Status         :        Coyote_App.Agent_RPC.Terminal_Status;
      At_Time        :        Ada.Real_Time.Time := Ada.Real_Time.Clock)
   is
      Update : Coyote_GUI.Update;
   begin
      Update.Occurred_At := At_Time;
      Update.Kind           := Coyote_GUI.Rpc_Frame;
      Update.RPC_Generation := RPC_Generation;
      Update.Text :=
        To_Unbounded_String
          (Coyote_App.Agent_RPC.Encode
             (Coyote_App.Agent_RPC.Make_Terminal
                (Agent_Id => Agent_Id, Status => Status)));
      Coyote_App.Frontend.GUI.Apply_RPC_Frame (F, Update);
   end Apply_Terminal;

   procedure Reset_Agents_From_Task
     (F : in out Coyote_App.Frontend.GUI.Instance)
   is
      Reset_Error  : Ada.Exceptions.Exception_Occurrence;
      Reset_Failed : Boolean := False;

      task Reset_Task is
         entry Complete;
      end Reset_Task;

      task body Reset_Task is
      begin
         begin
            Coyote_App.Frontend.GUI.Reset_Agents (F);
         exception
            when Error : others =>
               Ada.Exceptions.Save_Occurrence (Reset_Error, Error);
               Reset_Failed := True;
         end;
         accept Complete;
      end Reset_Task;
   begin
      Reset_Task.Complete;
      if Reset_Failed then
         Ada.Exceptions.Reraise_Occurrence (Reset_Error);
      end if;
   end Reset_Agents_From_Task;

   procedure Select_Agent
     (F : in out Coyote_App.Frontend.GUI.Instance;
      Agent_Id :        String)
   is
      Model : constant Gtk.Tree_Model.Gtk_Tree_Model :=
        Gtk.Tree_View.Get_Model (F.Agents_View);
      Iter  : Gtk.Tree_Model.Gtk_Tree_Iter;
      Value : Glib.Values.GValue;
      Found : Boolean := False;

      procedure Find_Agent
        (Parent : Gtk.Tree_Model.Gtk_Tree_Iter)
      is
         Child : Gtk.Tree_Model.Gtk_Tree_Iter;
      begin
         if Gtk.Tree_Model.N_Children (Model, Parent) = 0 then
            return;
         end if;
         Child := Gtk.Tree_Model.Children (Model, Parent);
         while Child /= Gtk.Tree_Model.Null_Iter loop
            Gtk.Tree_Model.Get_Value (Model, Child, 2, Value);
            declare
               Runtime_Id : constant String := Glib.Values.Get_String (Value);
            begin
               Glib.Values.Unset (Value);
               if Runtime_Id = Agent_Id then
                  Iter := Child;
                  Found := True;
                  return;
               end if;
            end;
            Find_Agent (Child);
            if Found then
               return;
            end if;
            Gtk.Tree_Model.Next (Model, Child);
         end loop;
      end Find_Agent;
   begin
      Find_Agent (Gtk.Tree_Model.Null_Iter);
      if not Found then
         raise Constraint_Error with "agent row not found: " & Agent_Id;
      end if;
      Gtk.Tree_View.Get_Selection (F.Agents_View).Select_Iter (Iter);
   end Select_Agent;

   function GTK_Selected_Agent
     (F : Coyote_App.Frontend.GUI.Instance) return String
   is
      Model : Gtk.Tree_Model.Gtk_Tree_Model;
      Iter  : Gtk.Tree_Model.Gtk_Tree_Iter;
      Value : Glib.Values.GValue;
   begin
      Gtk.Tree_View.Get_Selection (F.Agents_View).Get_Selected (Model, Iter);
      if Iter = Gtk.Tree_Model.Null_Iter then
         return "";
      end if;
      Gtk.Tree_Model.Get_Value (Model, Iter, 2, Value);
      declare
         Result : constant String := Glib.Values.Get_String (Value);
      begin
         Glib.Values.Unset (Value);
         return Result;
      end;
   end GTK_Selected_Agent;

   function RPC_Generation
     (F : Coyote_App.Frontend.GUI.Instance) return Natural is
   begin
      return F.RPC_Generation;
   end RPC_Generation;

   function RPC_Service_Running
     (F : Coyote_App.Frontend.GUI.Instance) return Boolean is
   begin
      return Coyote_App.Agent_RPC.Service.Is_Running (F.RPC_Service);
   end RPC_Service_Running;

   function RPC_Service_Endpoint
     (F : Coyote_App.Frontend.GUI.Instance) return String is
   begin
      return Coyote_App.Agent_RPC.Service.Endpoint (F.RPC_Service);
   end RPC_Service_Endpoint;

   function Next_RPC_Endpoint
     (F : Coyote_App.Frontend.GUI.Instance) return String
   is
      Pid_Image : constant String :=
        Ada.Strings.Fixed.Trim
          (Integer'Image
             (GNAT.OS_Lib.Pid_To_Integer
                (GNAT.OS_Lib.Current_Process_Id)),
           Ada.Strings.Both);
   begin
      return "/tmp/coyote-agent-" & Pid_Image & "-"
        & Ada.Strings.Fixed.Trim
            (Natural'Image
               (Natural
                  (Coyote_App.Agent_RPC.Service.Generation
                     (F.RPC_Service)) + 1),
             Ada.Strings.Both)
        & ".sock";
   end Next_RPC_Endpoint;

   function Non_Root_History_Count
     (F : Coyote_App.Frontend.GUI.Instance) return Natural
   is
      Count : Natural := 0;
   begin
      for History_Item of F.Histories loop
         if To_String (History_Item.Runtime_Id)
           /= To_String (F.Root_Agent_Id)
         then
            Count := Count + 1;
         end if;
      end loop;
      return Count;
   end Non_Root_History_Count;

   function Root_Session_Identity
     (F : Coyote_App.Frontend.GUI.Instance) return String
   is
      Root : constant Coyote_App.Agent_Registry.Agent_Record :=
        Coyote_App.Agent_Registry.Get_Agent
          (F.Agent_Registry,
           Coyote_App.Agent_Registry.Create_Agent_Id
             (To_String (F.Root_Agent_Id)));
   begin
      return To_String (Root.Durable_Session_Id);
   end Root_Session_Identity;

   function Registry_Count
     (F : Coyote_App.Frontend.GUI.Instance) return Natural is
   begin
      return Coyote_App.Agent_Registry.Agent_Count (F.Agent_Registry);
   end Registry_Count;

   function History_Entry_Count
     (F : Coyote_App.Frontend.GUI.Instance) return Natural is
   begin
      return Natural (F.Histories.Length);
   end History_Entry_Count;

   function History_Update_Count
     (F : Coyote_App.Frontend.GUI.Instance) return Natural is
      Count : Natural := 0;
   begin
      for History_Item of F.Histories loop
         Count := Count + Natural (History_Item.Updates.Length);
      end loop;
      return Count;
   end History_Update_Count;

   function History_Update_Text
     (F          : Coyote_App.Frontend.GUI.Instance;
      Runtime_Id : String;
      Index      : Positive) return String is
   begin
      for History_Item of F.Histories loop
         if To_String (History_Item.Runtime_Id) = Runtime_Id then
            if Index <= History_Item.Updates.Last_Index then
               return To_String (History_Item.Updates.Element (Index).Text);
            end if;
            return "";
         end if;
      end loop;
      return "";
   end History_Update_Text;

   function Selected_Agent
     (F : Coyote_App.Frontend.GUI.Instance) return String is
   begin
      return To_String (F.Selected_Agent_Id);
   end Selected_Agent;

   function Root_Ready
     (F : Coyote_App.Frontend.GUI.Instance) return Boolean is
   begin
      return Coyote_App.Agent_Registry.Get_Agent
        (F.Agent_Registry,
         Coyote_App.Agent_Registry.Create_Agent_Id
           (To_String (F.Root_Agent_Id))).Status
        = Coyote_App.Agent_Registry.Ready;
   end Root_Ready;

   function Image_Source_Directory
     (F : Coyote_App.Frontend.GUI.Instance) return String
   is
   begin
      return Coyote_GUI.Conversation_Stack.Testing.Image_Source_Directory
        (F.Stack);
   end Image_Source_Directory;

   function Conversation_Has_Exchange
     (F : Coyote_App.Frontend.GUI.Instance) return Boolean is
   begin
      return Coyote_GUI.Conversation_Stack.Testing.Has_Exchange (F.Stack);
   end Conversation_Has_Exchange;

   function Conversation_Active_Text
     (F : Coyote_App.Frontend.GUI.Instance) return String is
   begin
      return Coyote_GUI.Conversation_Stack.Testing.Active_Text (F.Stack);
   end Conversation_Active_Text;

   function Conversation_Thinking_Text
     (F : Coyote_App.Frontend.GUI.Instance) return String is
   begin
      return Coyote_GUI.Conversation_Stack.Testing.Thinking_Text (F.Stack);
   end Conversation_Thinking_Text;

   function Conversation_Tool_Count
     (F : Coyote_App.Frontend.GUI.Instance) return Natural is
   begin
      return Coyote_GUI.Conversation_Stack.Testing.Tool_Count (F.Stack);
   end Conversation_Tool_Count;

   function Tool_Status_Label
     (F       : Coyote_App.Frontend.GUI.Instance;
      Tool_Id : String)
      return String
   is
   begin
      return
        Coyote_GUI.Conversation_Stack.Testing.Tool_Status_Label
          (F.Stack, Tool_Id);
   end Tool_Status_Label;

   function Tool_Elapsed_Label
     (F : Coyote_App.Frontend.GUI.Instance; Tool_Id : String) return String
   is
   begin
      return Coyote_GUI.Conversation_Stack.Testing.Tool_Elapsed_Label
        (F.Stack, Tool_Id);
   end Tool_Elapsed_Label;

   procedure Refresh_Tool_Times
     (F : in out Coyote_App.Frontend.GUI.Instance;
      At_Time : Ada.Real_Time.Time) is
   begin
      F.Stack.Refresh_Tool_Times (At_Time);
   end Refresh_Tool_Times;

   function Tool_Detail
     (F       : Coyote_App.Frontend.GUI.Instance;
      Tool_Id : String)
      return Coyote_GUI.Tool_Info
   is
   begin
      return
        Coyote_GUI.Conversation_Stack.Testing.Tool_Detail
          (F.Stack, Tool_Id);
   end Tool_Detail;

   procedure Build_Product_Information
     (F      :     Coyote_App.Frontend.GUI.Instance;
      Dialog : out Gtk.Dialog.Gtk_Dialog;
      Image  : out Gtk.Image.Gtk_Image)
   is
   begin
      Coyote_App.Frontend.GUI.Build_Product_Information (F.Win, Dialog, Image);
   end Build_Product_Information;

   procedure Request_Stop (F : in out Coyote_App.Frontend.GUI.Instance) is
   begin
      Coyote_App.Frontend.GUI.Request_Stop (F);
   end Request_Stop;

   function Stop_Pending
     (F : Coyote_App.Frontend.GUI.Instance) return Boolean
   is
   begin
      return F.Stop_Pending;
   end Stop_Pending;

   function Root_Status_Text
     (F : Coyote_App.Frontend.GUI.Instance) return String
   is
   begin
      return Status_Text (F);
   end Root_Status_Text;

   function Conversation_Step_Open
     (F : Coyote_App.Frontend.GUI.Instance) return Boolean
   is
   begin
      return
        Coyote_GUI.Conversation_Stack.Testing.Step_Open (F.Stack);
   end Conversation_Step_Open;

   function Conversation_Completed
     (F : Coyote_App.Frontend.GUI.Instance) return Boolean
   is
   begin
      return
        Coyote_GUI.Conversation_Stack.Testing.Is_Completed (F.Stack);
   end Conversation_Completed;

   function Auto_Scroll
     (F : Coyote_App.Frontend.GUI.Instance) return Boolean is
   begin
      return F.Auto_Scroll;
   end Auto_Scroll;

   function Auto_Scroll_Item
     (F : Coyote_App.Frontend.GUI.Instance)
      return Gtk.Check_Menu_Item.Gtk_Check_Menu_Item
   is
   begin
      return F.Auto_Scroll_Item;
   end Auto_Scroll_Item;

   function Conversation_Vadjustment
     (F : Coyote_App.Frontend.GUI.Instance)
      return Gtk.Adjustment.Gtk_Adjustment
   is
   begin
      return
        Coyote_GUI.Conversation_Stack.Testing.Viewport_Adjustment (F.Stack);
   end Conversation_Vadjustment;

   function Conversation_Fork_Button
     (F     : Coyote_App.Frontend.GUI.Instance;
      Index : Positive := 1) return Gtk.Button.Gtk_Button
   is
   begin
      return
        Coyote_GUI.Conversation_Stack.Testing.Fork_Button (F.Stack, Index);
   end Conversation_Fork_Button;

   function Conversation_Following
     (F : Coyote_App.Frontend.GUI.Instance) return Boolean is
   begin
      return Coyote_GUI.Conversation_Stack.Following (F.Stack);
   end Conversation_Following;

   procedure Set_Prompt (F : in out Instance; Text : String) is
   begin
      F.Prompt_Buf.Set_Text (Text);
   end Set_Prompt;

   function Prompt_Text (F : Instance) return String is
      Start_Iter : Gtk.Text_Iter.Gtk_Text_Iter;
      End_Iter   : Gtk.Text_Iter.Gtk_Text_Iter;
   begin
      F.Prompt_Buf.Get_Start_Iter (Start_Iter);
      F.Prompt_Buf.Get_End_Iter (End_Iter);
      return F.Prompt_Buf.Get_Text (Start_Iter, End_Iter);
   end Prompt_Text;

   procedure Set_Prompt_Caret (F : in out Instance; Offset : Natural) is
      It : Gtk.Text_Iter.Gtk_Text_Iter;
   begin
      F.Prompt_Buf.Get_Iter_At_Offset (It, Glib.Gint (Offset));
      F.Prompt_Buf.Place_Cursor (It);
   end Set_Prompt_Caret;

   procedure Deliver_Dictation_Result
     (F : in out Instance; Text : String) is
   begin
      Coyote_Dictation_Jobs.Deliver_For_Testing (Text);
      Coyote_App.Frontend.GUI.Ensure_Dictation_Timer (F);
   end Deliver_Dictation_Result;

end Coyote_App.Frontend.GUI.Testing;
