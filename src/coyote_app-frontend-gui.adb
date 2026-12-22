--  Coyote_App.Frontend.GUI body.
--
--  Project: coyote

with Ada.Characters.Handling;
with Ada.Real_Time;
with Ada.Strings;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Gdk.Cursor;
with Gdk.Event;
with Gdk.Types;
with Gdk.Types.Keysyms;
with Gdk.Window;
use type Gdk.Types.Gdk_Modifier_Type;
use type Gdk.Event.Gdk_Event_Type;
use type Gdk.Event.Gdk_Event;
with Glib;            use Glib;
with Glib.Main;
with Gtk.Adjustment;
with Glib.Properties; use Glib.Properties;
with Gtk.Accel_Group;
with Gtk.Box;
with Gtk.Cell_Renderer;
with Gtk.Combo_Box;
with Gtk.Combo_Box_Text;
with LLM.User_Images;
with Cairo;
with Coyote_Image_Loader;
with Gtk.Button;
with Gtk.Check_Button;
with Gtk.Clipboard;
with Gtk.Css_Provider;
with Gtk.Enums;
with Gtk.Event_Box;
with Gtk.Flow_Box;
with Gtk.Handlers;
with Gtk.Message_Dialog;
with Gtk.Image;
with Gtk.Icon_Theme;
with Gtk.Label;
with Gtk.Main;
with Gtk.Menu;
with Gtk.Menu_Item;
with Gtk.Menu_Shell;
with Gtk.Check_Menu_Item;
with Gtk.Settings;
with Gtk.Scrolled_Window;
with Gtk.Search_Entry;
with Gtk.Separator;
with Gtk.Selection_Data;
with Gtk.Separator_Menu_Item;
with Gtk.Style_Context;
with Gtk.Style_Provider;
with Gtk.Text_Iter;
with Gtk.Text_View;
with Gtk.Widget;
with Gtk.Window;
with Pango.Enums;
with Pango.Font;
with Pango.Context;
with Pango.Font_Metrics;
with Pango.Language;
with Pango.Layout;
with Ada.Directories;
with Ada.Environment_Variables;
with Ada.Exceptions;
with Ada.Text_IO;
with Glib.Values;
with Gtk.Cell_Renderer_Text;
with Gtk.Dialog;
with Gtk.Combo_Box_Text;
with Gtk.Spin_Button;
with Gtk.List_Store;
with Gtk.List_Box;
with Gtk.List_Box_Row;
with Gtk.File_Chooser;
with Gtk.File_Chooser_Dialog;
with LLM.Compaction;
with LLM.Settings;
with Gtk.Tree_Model;
with Gtk.Tree_Selection;
with Gtk.Tree_View;
with Gtk.Tree_View_Column;
with Gtk.Tree_Store;
with Session_Lister;
with GNATCOLL.JSON;
with LLM.Agent;
with Coyote_App.Utils;
with Coyote_Turn_Summaries;
with Coyote_Help;
with Coyote_GUI.Footer_Fields;
with Coyote_GUI.Dictation_Settings;
with Coyote_Dictation_Jobs;
with LLM.Transcription;
with Coyote_GUI.Footer_Group;
with Coyote_GUI.Session_Stats_Window;
with Coyote_GUI.Mnemonics;
with Coyote_GUI.Model_Picker;
with Coyote_GUI.Navigation;
with Coyote_GUI.Sandbox_Profile_Window;
with Coyote_GUI.Zoom;
with LLM.Model_Registry;
with LLM.Skills;
with LLM.Tools.Sandbox;
with Coyote_Notify;
with Coyote_GUI.Notification_Policy;
with Coyote_Process_Control;
with Coyote_App.Agent_RPC;
with Coyote_App.Agent_RPC.Service;
with GNAT.OS_Lib;

package body Coyote_App.Frontend.GUI is
   use Coyote_GUI.Prompt_Queue;
   use Coyote_App.Utils;
   use type Coyote_App.Agent_Registry.Lifecycle_Status;
   use type Coyote_App.Agent_Registry.Endpoint_Kind;
   use type Coyote_App.Agent_RPC.Command_Kind;
   use type Gdk.Types.Gdk_Key_Type;
   use type Gtk.Check_Menu_Item.Gtk_Check_Menu_Item;
   use type Gtk.Window.Gtk_Window;
   use type Gtk.Search_Entry.Gtk_Search_Entry;
   use type Gtk.Button.Gtk_Button;
   use type Gtk.Box.Gtk_Box;
   use type Gtk.Label.Gtk_Label;
   use type Gtk.Widget.Gtk_Widget;
   --  ── Package-body state ────────────────────────────────────────────────

   --  Global access for signal callbacks (single window per process).
   Current_Frontend : access Instance := null;

   package Dictation renames Coyote_Dictation_Jobs;
   package Dictation_Settings renames Coyote_GUI.Dictation_Settings;
   use type Dictation.Phase;
   use type Glib.Main.G_Source_Id;

   procedure Update_Dictation (F : in out Instance; Message : String := "");
   procedure Detach_Dictation (F : in out Instance);
   procedure Cancel_Dictation (F : in out Instance);
   procedure Invalidate_Dictation_Target (F : in out Instance);
   procedure Stop_Dictation_For_Target_Change (F : in out Instance);
   function Begin_Dictation_Chooser (F : in out Instance) return Natural;
   procedure End_Dictation_Chooser (F : in out Instance; Serial : Natural);
   function Dictation_Chooser_Matches
     (F : Instance; Serial : Natural; Generation : Natural) return Boolean;
   procedure On_Dictation_Model
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class);
   procedure On_Dictate
     (Self : access Gtk.Button.Gtk_Button_Record'Class);
   procedure On_Dictation_Stop
     (Self : access Gtk.Button.Gtk_Button_Record'Class);
   procedure On_Dictation_Save
     (Self : access Gtk.Button.Gtk_Button_Record'Class);
   procedure On_Dictation_Cancel
     (Self : access Gtk.Button.Gtk_Button_Record'Class);
   procedure Report_GUI_Exception
     (Context : String; Occurrence : Ada.Exceptions.Exception_Occurrence);

   procedure Update_Dictation (F : in out Instance; Message : String := "") is
      use Ada.Real_Time;
      Phase : constant Dictation.Phase := Dictation.Current;
      Model : constant String := To_String (F.Dictation_Model);
   begin
      F.Dictate_Btn.Set_Sensitive (Phase = Dictation.Idle and Model /= "");
      F.Dictation_Stop.Set_Sensitive
        (Phase in Dictation.Recording | Dictation.Limit_Ready);
      if Phase in Dictation.WAV_Available | Dictation.Saving then
         F.Dictation_Stop.Hide;
         F.Dictation_Save.Show;
      else
         F.Dictation_Save.Hide;
         F.Dictation_Stop.Show;
      end if;
      F.Dictation_Save.Set_Sensitive (Phase = Dictation.WAV_Available);
      F.Dictation_Cancel.Set_Sensitive
        (Phase not in Dictation.Idle | Dictation.Canceling
         | Dictation.Saving | Dictation.WAV_Saved);
      declare
         Policy : constant String :=
           (if F.Dictation_Require_ZDR then " (ZDR)" else " (standard)");
      begin
         F.Dictation_Label.Set_Text
           ((if Message /= "" then Message
             else (case Phase is
               when Dictation.Idle => (if Model = "" then
                 "Dictation off (Options > Dictation Model)" else Model & Policy),
               when Dictation.Loading_Models => "Loading speech models...",
               when Dictation.Opening => "Opening microphone: " & Model & Policy,
               when Dictation.Recording => "Recording (" & Natural'Image
                 (Natural (Duration'Max (0.0, To_Duration
                   (Clock - F.Dictation_Started)))) & " s): " & Model & Policy,
               when Dictation.Closing => "Closing microphone...",
               when Dictation.Limit_Ready =>
                 "Recording limit reached; microphone closed: "
                 & Model & Policy
                 & ". Choose Stop & Transcribe or Cancel.",
               when Dictation.Checking_Route => "Checking OpenRouter routes...",
               when Dictation.Uploading => "Transcribing with OpenRouter...",
               when Dictation.Canceling => "Canceling dictation...",
               when Dictation.WAV_Available =>
                 (if Length (F.Dictation_Error) > 0
                  then To_String (F.Dictation_Error)
                  else "Transcription failed; WAV retained. "
                    & "Choose Save WAV or Cancel."),
               when Dictation.Saving => "Saving WAV...",
               when Dictation.WAV_Saved => "WAV saved.",
               when others => "")));
      end;
   end Update_Dictation;

   procedure Invalidate_Dictation_Target (F : in out Instance) is
   begin
      F.Dictation_Generation := F.Dictation_Generation + 1;
      F.Dictation_Chooser_Active := False;
      F.Dictation_Error := Null_Unbounded_String;
   end Invalidate_Dictation_Target;

   function Begin_Dictation_Chooser (F : in out Instance) return Natural is
   begin
      F.Dictation_Chooser_Serial := F.Dictation_Chooser_Serial + 1;
      F.Dictation_Chooser_Active := True;
      F.Dictation_Chooser_Generation := F.Dictation_Generation;
      return F.Dictation_Chooser_Serial;
   end Begin_Dictation_Chooser;

   procedure End_Dictation_Chooser (F : in out Instance; Serial : Natural) is
   begin
      if F.Dictation_Chooser_Serial = Serial then
         F.Dictation_Chooser_Active := False;
      end if;
   end End_Dictation_Chooser;

   function Dictation_Chooser_Matches
     (F : Instance; Serial : Natural; Generation : Natural) return Boolean
   is
   begin
      return F.Dictation_Chooser_Serial = Serial
        and then F.Dictation_Chooser_Active
        and then F.Dictation_Chooser_Generation = Generation
        and then F.Dictation_Generation = Generation;
   end Dictation_Chooser_Matches;

   procedure Stop_Dictation_For_Target_Change (F : in out Instance) is
   begin
      Invalidate_Dictation_Target (F);
      Dictation.Cancel;
   end Stop_Dictation_For_Target_Change;

   procedure Detach_Dictation (F : in out Instance) is
   begin
      --  Only the GTK owner may remove this source. Background shutdown
      --  cancels via the protected worker and posts the existing GUI update.
      Invalidate_Dictation_Target (F);
      Dictation.Cancel;
      if F.Dictation_Timer /= 0 then
         Glib.Main.Remove (F.Dictation_Timer);
         F.Dictation_Timer := 0;
      end if;
   end Detach_Dictation;

   procedure Cancel_Dictation (F : in out Instance) is
   begin
      Invalidate_Dictation_Target (F);
      Dictation.Cancel;
      Ensure_Dictation_Timer (F);
   end Cancel_Dictation;

   function Poll_Dictation return Boolean is
      F : constant access Instance := Current_Frontend;
      Phase : constant Dictation.Phase := Dictation.Current;
      Text : Unbounded_String;
   begin
      if F = null or else F.Dictation_Timer = 0 then
         return False;
      end if;
      case Phase is
         when Dictation.Catalog_Ready =>
            if F.Dictation_Chooser_Active then
               return True;
            end if;
            declare
               Catalog : LLM.Transcription.Refresh_Result;
               Serial : Natural;
               Generation : Natural;
            begin
               Dictation.Take_Catalog (Catalog);
               F.Dictation_Timer := 0;
               Serial := Begin_Dictation_Chooser (F.all);
               Generation := F.Dictation_Generation;
               Dictation_Settings.Choose (F.Win, Catalog);
               if Current_Frontend = F and then F.Dictate_Btn /= null then
                  if Dictation_Chooser_Matches
                    (F.all, Serial, Generation)
                  then
                     F.Dictation_Model := To_Unbounded_String
                       (Dictation_Settings.Load_Model);
                     F.Dictation_Require_ZDR :=
                       Dictation_Settings.Load_Require_ZDR;
                  end if;
                  End_Dictation_Chooser (F.all, Serial);
                  Update_Dictation (F.all);
               elsif Current_Frontend = F then
                  End_Dictation_Chooser (F.all, Serial);
               end if;
               return False;
            end;
         when Dictation.Text_Ready =>
            Dictation.Take_Text (Text);
            Invalidate_Dictation_Target (F.all);
            if Length (Text) > 0 then
               F.Prompt_Buf.Insert_At_Cursor (To_String (Text));
               Update_Dictation (F.all, "Dictation inserted into draft.");
            else
               Update_Dictation (F.all);
            end if;
         when Dictation.Failed =>
            Dictation.Take_Error (Text);
            Invalidate_Dictation_Target (F.all);
            Update_Dictation (F.all, To_String (Text));
         when Dictation.WAV_Available =>
            Dictation.Take_Error (Text);
            if Length (Text) > 0 then
               F.Dictation_Error := Text;
            end if;
            Update_Dictation (F.all);
         when Dictation.WAV_Saved =>
            Dictation.Take_Saved (Text);
            Invalidate_Dictation_Target (F.all);
            Update_Dictation
              (F.all,
               (if Length (Text) > 0 then To_String (Text) else "WAV saved."));
         when Dictation.Idle =>
            Invalidate_Dictation_Target (F.all);
            Update_Dictation (F.all);
         when others =>
            Update_Dictation (F.all);
      end case;
      if Dictation.Current = Dictation.Idle then
         F.Dictation_Timer := 0;
         return False;
      end if;
      return True;
   exception
      when E : others =>
         Report_GUI_Exception ("Dictation update failed", E);
         if F /= null then
            Invalidate_Dictation_Target (F.all);
            Dictation.Cancel;
            F.Dictation_Timer := 0;
            Update_Dictation (F.all, "Dictation failed; see notice/error log.");
         end if;
         return False;
   end Poll_Dictation;

   procedure Ensure_Dictation_Timer (F : in out Instance) is
   begin
      if F.Dictation_Timer = 0 then
         F.Dictation_Timer := Glib.Main.Timeout_Add
           (100, Poll_Dictation'Access);
      end if;
      Update_Dictation (F);
   end Ensure_Dictation_Timer;

   procedure On_Dictation_Model
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
      Accepted : Boolean;
   begin
      if Current_Frontend /= null then
         Dictation.Load_Models (Accepted);
         if Accepted then
            Ensure_Dictation_Timer (Current_Frontend.all);
         end if;
      end if;
   end On_Dictation_Model;

   procedure On_Dictate
     (Self : access Gtk.Button.Gtk_Button_Record'Class)
   is
      pragma Unreferenced (Self);
      Accepted : Boolean;
   begin
      if Current_Frontend = null or else Dictation.Current /= Dictation.Idle then
         return;
      end if;
      declare
         F : Instance renames Current_Frontend.all;
         Model : constant String := Dictation_Settings.Load_Model;
         Require_ZDR : constant Boolean :=
           Dictation_Settings.Load_Require_ZDR;
      begin
         F.Dictation_Model := To_Unbounded_String (Model);
         F.Dictation_Require_ZDR := Require_ZDR;
         F.Dictation_Error := Null_Unbounded_String;
         if Model = "" then
            Update_Dictation (F);
         elsif LLM.Settings.Resolve_Api_Key ("openrouter") = "" then
            Update_Dictation (F, "Set an OpenRouter key in Options > Providers.");
         else
            Dictation.Start (Model, Require_ZDR, Accepted);
            if Accepted then
               F.Dictation_Generation := F.Dictation_Generation + 1;
               F.Dictation_Chooser_Active := False;
               F.Dictation_Started := Ada.Real_Time.Clock;
               Ensure_Dictation_Timer (F);
            end if;
         end if;
      end;
   end On_Dictate;

   procedure On_Dictation_Stop
     (Self : access Gtk.Button.Gtk_Button_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      if Current_Frontend = null then
         return;
      end if;
      if Dictation.Current in Dictation.Recording
        | Dictation.Limit_Ready
      then
         Dictation.Stop;
         Ensure_Dictation_Timer (Current_Frontend.all);
      end if;
   end On_Dictation_Stop;

   procedure On_Dictation_Save
     (Self : access Gtk.Button.Gtk_Button_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      if Current_Frontend = null then
         return;
      end if;
      declare
         F : constant access Instance := Current_Frontend;
         use Gtk.File_Chooser_Dialog;
         use Gtk.File_Chooser;
         use type Gtk.Dialog.Gtk_Response_Type;
         Dialog : Gtk_File_Chooser_Dialog;
         Dummy : Gtk.Widget.Gtk_Widget;
         pragma Unreferenced (Dummy);
         Response : Gtk.Dialog.Gtk_Response_Type;
         Serial : Natural;
         Generation : Natural;
      begin
         if F.Dictation_Chooser_Active
           or else Dictation.Current /= Dictation.WAV_Available
         then
            return;
         end if;
         Serial := Begin_Dictation_Chooser (F.all);
         Generation := F.Dictation_Generation;
         Gtk.File_Chooser_Dialog.Gtk_New
           (Dialog,
            Title  => "Save WAV",
            Parent => F.Win,
            Action => Gtk.File_Chooser.Action_Save);
         Dummy := Gtk.Dialog.Gtk_Dialog (Dialog).Add_Button
           ("_Cancel", Gtk.Dialog.Gtk_Response_Cancel);
         Dummy := Gtk.Dialog.Gtk_Dialog (Dialog).Add_Button
           ("_Save", Gtk.Dialog.Gtk_Response_OK);
         Gtk.Dialog.Gtk_Dialog (Dialog).Set_Default_Response
           (Gtk.Dialog.Gtk_Response_Cancel);
         Gtk.Dialog.Gtk_Dialog (Dialog).Set_Modal (True);
         Dialog.Set_Do_Overwrite_Confirmation (False);
         Dialog.Set_Local_Only (True);
         Dialog.Set_Current_Name ("dictation.wav");
         Dialog.Show_All;
         Response := Gtk.Dialog.Gtk_Dialog (Dialog).Run;
         declare
            Path : constant String :=
              (if Response = Gtk.Dialog.Gtk_Response_OK
               then Dialog.Get_Filename else "");
            Same_Job : constant Boolean :=
              Current_Frontend = F
              and then Dictation_Chooser_Matches
                (F.all, Serial, Generation)
              and then Dictation.Current = Dictation.WAV_Available;
         begin
            Dialog.Destroy;
            if Current_Frontend = F then
               End_Dictation_Chooser (F.all, Serial);
               if F.Dictate_Btn /= null then
                  if Response = Gtk.Dialog.Gtk_Response_OK
                    and then Path'Length > 0
                    and then Same_Job
                  then
                     Dictation.Save_WAV (Path);
                     Ensure_Dictation_Timer (F.all);
                  else
                     Update_Dictation (F.all);
                  end if;
               end if;
            end if;
         end;
      end;
   end On_Dictation_Save;

   procedure On_Dictation_Cancel
     (Self : access Gtk.Button.Gtk_Button_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      if Current_Frontend /= null then
         Cancel_Dictation (Current_Frontend.all);
      end if;
   end On_Dictation_Cancel;

   procedure Report_GUI_Exception
     (Context : String; Occurrence : Ada.Exceptions.Exception_Occurrence)
   is
      Message : constant String := Ada.Exceptions.Exception_Message (Occurrence);
   begin
      Ada.Text_IO.Put_Line
        (Ada.Text_IO.Standard_Error,
         "[!] " & Context & ": "
         & Ada.Exceptions.Exception_Information (Occurrence));
      if Current_Frontend /= null then
         begin
            Current_Frontend.Append_Notice
              (Coyote_App.Frontend.Error,
               Context & (if Message'Length > 0 then ": " & Message else ""));
         exception
            when Report_Error : others =>
               Ada.Text_IO.Put_Line
                 (Ada.Text_IO.Standard_Error,
                  "[!] " & Context & " could not be displayed: "
                  & Ada.Exceptions.Exception_Message (Report_Error));
         end;
      end if;
   exception
      when Report_Error : others =>
         Ada.Text_IO.Put_Line
           (Ada.Text_IO.Standard_Error,
            "[!] " & Context & " reporting failed: "
            & Ada.Exceptions.Exception_Message (Report_Error));
   end Report_GUI_Exception;

   procedure Register_Icon_Search_Path is
      Base : constant String := LLM.Skills.Install_Base;
   begin
      if Base'Length > 0 then
         declare
            Path : constant String := Base & "/share/icons";
         begin
            if Ada.Directories.Exists (Path) then
               Gtk.Icon_Theme.Get_Default.Append_Search_Path (Path);
            else
               declare
                  Parent      : constant String :=
                    Ada.Directories.Containing_Directory (Base);
                  Parent_Path : constant String := Parent & "/share/icons";
               begin
                  if Ada.Directories.Exists (Parent_Path) then
                     Gtk.Icon_Theme.Get_Default.Append_Search_Path
                       (Parent_Path);
                  end if;
               end;
            end if;
         end;
      end if;
   end Register_Icon_Search_Path;

   use type Gtk.Tree_Store.Gtk_Tree_Store;
   use type Gtk.Tree_Model.Gtk_Tree_Iter;
   use type Gtk.Tree_View.Gtk_Tree_View;
   use type Gtk.Text_View.Gtk_Text_View;
   use type Coyote_GUI.Update_Kind;
   use type GNATCOLL.JSON.JSON_Value_Type;

   function Drain_Idle return Boolean;
   function Selected_Is_Local return Boolean;

   procedure Update_Attachments (F : in out Instance; Select_Index : Natural := 1) is
      N : constant Natural := Natural (F.Attachments.Length);
      Editable : constant Boolean := not F.Attachment_Pending and then
        not F.Attachment_Rejected;
   begin
      F.Attachment_Choice.Remove_All;
      for I in 1 .. N loop
         F.Attachment_Choice.Append_Text
           (LLM.User_Images.Marker (F.Attachments (I), I) & "  " &
            To_String (F.Attachments (I).Revision_Id));
      end loop;
      if N /= 0 then
         F.Attachment_Choice.Set_Active (Gint'Max (0, Gint (Natural'Min (Select_Index, N)) - 1));
      end if;
      F.Attachment_Up.Set_Sensitive (Editable and then N > 1);
      F.Attachment_Down.Set_Sensitive (Editable and then N > 1);
      F.Attachment_Remove.Set_Sensitive (Editable and then N > 0);
      F.Attachment_Show.Set_Sensitive (N > 0);
      F.Attachment_Restore.Set_Visible (F.Attachment_Rejected);
      F.Attachment_Note.Set_Text
        ((if F.Attachment_Pending then
            (if F.Attachment_Pending_Steering then
                "Image steering pending; attachments remain locked until the receipt."
             else "Image prompt queued or running.")
          elsif F.Attachment_Rejected then
             "Image prompt retained. Clear any newer text before restoring."
          else "Send steers an active run, or queues an image turn when idle."));
      F.Attachment_Panel.Set_Visible (N /= 0);
   end Update_Attachments;

   procedure On_Attachment_Changed
     (Choice : access Gtk.Combo_Box.Gtk_Combo_Box_Record'Class)
   is
      Text_Choice : Gtk.Combo_Box_Text.Gtk_Combo_Box_Text_Record'Class
        renames Gtk.Combo_Box_Text.Gtk_Combo_Box_Text_Record'Class
          (Choice.all);
   begin
      Choice.Set_Tooltip_Text (Text_Choice.Get_Active_Text);
   end On_Attachment_Changed;

   function Stage_Attachments (Images : LLM.Types.User_Images.Vector)
      return Boolean is
   begin
      if Current_Frontend = null or else not Selected_Is_Local then
         return False;
      end if;
      declare
         F : Instance renames Current_Frontend.all;
         Candidate : LLM.Types.User_Images.Vector := F.Attachments;
      begin
         if F.Canvas_Transition or else F.Attachment_Pending or else
           F.Attachment_Rejected or else Length (F.Canvas_Session) = 0
         then
            return False;
         end if;
         for Image of Images loop
            Candidate.Append (Image);
         end loop;
         LLM.User_Images.Check_Turn (Candidate);
         LLM.Types.User_Images.Move (F.Attachments, Candidate);
         Update_Attachments (F, Natural (F.Attachments.Length));
         return True;
      end;
   exception
      when LLM.User_Images.Invalid_Image => return False;
   end Stage_Attachments;

   procedure On_Attachment_Button (Self : access Gtk.Button.Gtk_Button_Record'Class) is
      use Gtk.Text_Iter;
   begin
      if Current_Frontend = null then
         return;
      end if;
      declare
         F : Instance renames Current_Frontend.all;
         N : constant Natural := Natural (F.Attachments.Length);
         I : constant Natural := Natural (F.Attachment_Choice.Get_Active + 1);
         Action : constant String := Self.Get_Name;
         Start_Iter, End_Iter : Gtk_Text_Iter;
      begin
         if Action = "canvas-attachment-restore" and then F.Attachment_Rejected then
            F.Prompt_Buf.Get_Start_Iter (Start_Iter);
            F.Prompt_Buf.Get_End_Iter (End_Iter);
            if F.Prompt_Buf.Get_Text (Start_Iter, End_Iter) = "" then
               F.Prompt_Buf.Set_Text (To_String (F.Attachment_Text));
               F.Attachment_Text := Null_Unbounded_String;
               F.Attachment_Rejected := False;
               Update_Attachments (F, I);
            end if;
         elsif I in 1 .. N and then Action = "canvas-attachment-show" then
            Coyote_GUI.Canvas.Reveal
              (F.Canvas_Window, F.Win.all'Access,
               To_String (F.Attachments (I).Drawing_Id),
               To_String (F.Attachments (I).Revision_Id));
         elsif I in 1 .. N and then not F.Attachment_Pending and then
           not F.Attachment_Rejected
         then
            if Action = "canvas-attachment-up" and then I > 1 then
               F.Attachments.Swap (I, I - 1);
               Update_Attachments (F, I - 1);
            elsif Action = "canvas-attachment-down" and then I < N then
               F.Attachments.Swap (I, I + 1);
               Update_Attachments (F, I + 1);
            elsif Action = "canvas-attachment-remove" then
               F.Attachments.Delete (I);
               Update_Attachments (F, I);
            end if;
         end if;
      end;
   end On_Attachment_Button;

   procedure Reveal_Recorded_Revision (Drawing_Id, Revision_Id : String) is
   begin
      if Current_Frontend /= null and then Selected_Is_Local and then
        not Current_Frontend.Canvas_Transition
      then
         Coyote_GUI.Canvas.Reveal
           (Current_Frontend.Canvas_Window, Current_Frontend.Win.all'Access,
            Drawing_Id, Revision_Id);
      end if;
   end Reveal_Recorded_Revision;

   function Add_Tool_Image_To_Canvas
     (Parent : Gtk.Window.Gtk_Window; Binding : Natural;
      Data : Unbounded_String; Media_Type : String) return Boolean
   is
      F : constant access Instance := Current_Frontend;
   begin
      if F = null or else Parent = null or else F.Win /= Parent
        or else F.Canvas_Transition or else Binding /= F.Canvas_Binding
        or else not F.Canvas_Item.Get_Sensitive
      then
         return False;
      end if;
      Coyote_GUI.Canvas.Import_Tool_Image
        (F.Canvas_Window, Parent.all'Access, Data, Media_Type);
      return True;
   end Add_Tool_Image_To_Canvas;

   procedure Dismiss_Footer_Error
     (Self : access Gtk.Dialog.Gtk_Dialog_Record'Class;
      Response : Gtk.Dialog.Gtk_Response_Type)
   is
      pragma Unreferenced (Response);
   begin
      Self.Destroy;
   end Dismiss_Footer_Error;

   procedure Show_Canvas_Add_Error (F : Instance; Text : String) is
      Box : Gtk.Message_Dialog.Gtk_Message_Dialog;
   begin
      Gtk.Message_Dialog.Gtk_New
        (Box, F.Win, Gtk.Dialog.Destroy_With_Parent,
         Gtk.Message_Dialog.Message_Error, Gtk.Message_Dialog.Buttons_Close,
         Text);
      Box.Set_Title ("coyote : Error");
      Box.Set_Modal (True);
      Box.On_Response (Dismiss_Footer_Error'Access);
      Box.Show_All;
   end Show_Canvas_Add_Error;

   procedure Add_Response_Image_To_Canvas
     (Parent : Gtk.Window.Gtk_Window; Binding : Natural;
      Original : Coyote_Image_Loader.Source)
   is
      F : constant access Instance := Current_Frontend;
   begin
      if F /= null and then Parent /= null and then F.Win = Parent then
         if F.Canvas_Transition or else Binding /= F.Canvas_Binding
           or else not F.Canvas_Item.Get_Sensitive
         then
            Show_Canvas_Add_Error
              (F.all, "This response image cannot be added to the current Canvas.");
         else
            Coyote_GUI.Canvas.Import_Response_Image
              (F.Canvas_Window, Parent.all'Access, Original);
         end if;
      end if;
   end Add_Response_Image_To_Canvas;

   procedure Add_Rendered_Response_To_Canvas
     (Parent : Gtk.Window.Gtk_Window; Binding : Natural;
      Recording : Cairo.Cairo_Surface; Width, Height : Natural;
      Error : String)
   is
      F : constant access Instance := Current_Frontend;
   begin
      if F /= null and then Parent /= null and then F.Win = Parent then
         if F.Canvas_Transition or else Binding /= F.Canvas_Binding
           or else not F.Canvas_Item.Get_Sensitive
         then
            Show_Canvas_Add_Error
              (F.all, "This response cannot be added to the current Canvas.");
         elsif Error'Length > 0 then
            Show_Canvas_Add_Error (F.all, Error);
         else
            Coyote_GUI.Canvas.Import_Rendered_Response
              (F.Canvas_Window, Parent.all'Access, Recording, Width, Height);
         end if;
      end if;
   end Add_Rendered_Response_To_Canvas;

   procedure Advance_Canvas_Binding (F : in out Instance) is
   begin
      F.Canvas_Binding := F.Canvas_Binding + 1;
      F.Stack.Set_Tool_Image_Handler
        (Add_Tool_Image_To_Canvas'Access, F.Canvas_Binding);
   end Advance_Canvas_Binding;

   procedure Apply_Update_Visible (F : in out Instance; U : Coyote_GUI.Update);
   procedure Apply_Agent_Menu_Sensitivity (F : in out Instance);

   procedure On_RPC_Frame
     (Value      : Coyote_App.Agent_RPC.Frame;
      Generation : Coyote_App.Agent_RPC.Service.Generation_Id);

   function History_Index
     (F : Instance; Runtime_Id : String) return History_Vectors.Extended_Index
   is
   begin
      for Position in F.Histories.First_Index .. F.Histories.Last_Index loop
         if To_String (F.Histories.Element (Position).Runtime_Id) = Runtime_Id
         then
            return Position;
         end if;
      end loop;
      return History_Vectors.No_Index;
   end History_Index;

   Max_Merged_Text : constant := 4_096;
   --  Streaming runs merge up to this many characters into one retained
   --  update. Provider fragments arrive a few characters at a time, and one
   --  retained record per fragment forced whole-history vector copies.

   function Can_Merge_Runs
     (Left : Coyote_GUI.Update; Right : Coyote_GUI.Update) return Boolean
   is
   begin
      return
        (Right.Kind = Coyote_GUI.Append_Text
         or else Right.Kind = Coyote_GUI.Append_Thinking)
      and then Right.Kind = Left.Kind
      and then Length (Left.Text) + Length (Right.Text) <= Max_Merged_Text;
   end Can_Merge_Runs;

   procedure Retain_Update (F : in out Instance; U : Coyote_GUI.Update) is
      Runtime_Id : constant String := To_String (U.Runtime_Agent_Id);
      Position   : History_Vectors.Extended_Index;

      procedure Merge_Or_Append (Position_History : in out History_Entry) is
         Count : constant Natural := Natural (Position_History.Updates.Length);

         procedure Merge_Text (Chunk : in out Coyote_GUI.Update) is
         begin
            Append (Chunk.Text, U.Text);
         end Merge_Text;

      begin
         if Count = 0 then
            Position_History.Updates.Append (U);
         else
            declare
               Last_Update : constant Coyote_GUI.Update :=
                 Position_History.Updates.Element (Count);
            begin
               if Can_Merge_Runs (Last_Update, U) then
                  Position_History.Updates.Update_Element
                    (Count, Merge_Text'Access);
               else
                  Position_History.Updates.Append (U);
               end if;
            end;
         end if;
      end Merge_Or_Append;

   begin
      if Runtime_Id'Length = 0 or else U.Kind = Coyote_GUI.Rpc_Frame then
         return;
      end if;
      Position := History_Index (F, Runtime_Id);
      if Position = History_Vectors.No_Index then
         F.Histories.Append
           ((Runtime_Id => To_Unbounded_String (Runtime_Id),
             Updates    => Update_Vectors.Empty_Vector));
         Position := F.Histories.Last_Index;
      end if;
      F.Histories.Update_Element (Position, Merge_Or_Append'Access);
   end Retain_Update;

   procedure Replay_Selected_History (F : in out Instance) is
      Runtime_Id : constant String := To_String (F.Selected_Agent_Id);
      Position   : constant History_Vectors.Extended_Index :=
        History_Index (F, Runtime_Id);
   begin
      F.Stack.Clear;
      F.Stack.Set_Source_Directory ("");
      if Position = History_Vectors.No_Index then
         return;
      end if;
      F.Replaying := True;
      for U of F.Histories.Element (Position).Updates loop
         Apply_Update_Visible (F, U);
      end loop;
      F.Stack.Scroll_To_End;
      F.Stack.Refresh_Tool_Times;
      F.Replaying := False;
   exception
      when others =>
         F.Replaying := False;
   end Replay_Selected_History;

   function Agent_Status_Index
     (F : Instance; Runtime_Id : String)
      return Agent_Status_Vectors.Extended_Index
   is
   begin
      for Position in F.Agent_Statuses.First_Index
        .. F.Agent_Statuses.Last_Index
      loop
         if To_String
           (F.Agent_Statuses.Element (Position).Runtime_Id) = Runtime_Id
         then
            return Position;
         end if;
      end loop;
      return Agent_Status_Vectors.No_Index;
   end Agent_Status_Index;

   function Ensure_Agent_Status
     (F : in out Instance; Runtime_Id : String) return Positive
   is
      Position : constant Agent_Status_Vectors.Extended_Index :=
        Agent_Status_Index (F, Runtime_Id);
   begin
      if Position /= Agent_Status_Vectors.No_Index then
         return Position;
      end if;
      F.Agent_Statuses.Append
        ((Runtime_Id => To_Unbounded_String (Runtime_Id), others => <>));
      return F.Agent_Statuses.Last_Index;
   end Ensure_Agent_Status;

   procedure Set_Footer_Value
     (Field : Gtk.Label.Gtk_Label; Value : String;
      Missing : String := "Unavailable")
   is
      Display : constant String :=
        (if Value'Length > 0 then Value else Missing);
   begin
      if Field.Get_Text /= Display then
         Field.Set_Text (Display);
         Field.Select_Region (0, 0);
         Field.Set_Tooltip_Text (Display);
      end if;
   end Set_Footer_Value;

   procedure Show_Context
     (F : in out Instance; Tokens, Window : Natural)
   is
   begin
      Coyote_GUI.Footer_Fields.Set_Context
        (F.Context_Progress, F.Context_Readout, Tokens, Window);
   end Show_Context;

   procedure Show_Selected_Agent_Status (F : in out Instance) is
      Runtime_Id : constant String := To_String (F.Selected_Agent_Id);
      Position   : constant Agent_Status_Vectors.Extended_Index :=
        Agent_Status_Index (F, Runtime_Id);
      Lifecycle  : constant Coyote_App.Agent_Registry.Agent_Record :=
        Coyote_App.Agent_Registry.Get_Agent
          (F.Agent_Registry,
           Coyote_App.Agent_Registry.Create_Agent_Id (Runtime_Id));
      Fallback   : constant String :=
        (case Lifecycle.Status is
            when Coyote_App.Agent_Registry.Starting => "starting",
            when Coyote_App.Agent_Registry.Ready => "ready",
            when Coyote_App.Agent_Registry.Running => "running",
            when Coyote_App.Agent_Registry.Paused => "paused",
            when Coyote_App.Agent_Registry.Completed => "completed",
            when Coyote_App.Agent_Registry.Aborted => "aborted",
            when Coyote_App.Agent_Registry.Failed => "failed",
            when Coyote_App.Agent_Registry.Disconnected => "disconnected");
      Data : constant Agent_Status_Entry :=
        (if Position = Agent_Status_Vectors.No_Index then (others => <>)
         else F.Agent_Statuses.Element (Position));
      S : Coyote_GUI.Status_Snapshot renames Data.Snapshot;
      Latest : constant String :=
        (if Length (Data.Text) = 0 then Fallback else To_String (Data.Text));
      Display : String := Latest;
   begin
      if F.Footer_Fields (Lifecycle_Status) = null then
         return;
      end if;
      F.Displayed_Status := To_Unbounded_String (Latest);
      if Display (Display'First) in 'a' .. 'z' then
         Display (Display'First) :=
           Ada.Characters.Handling.To_Upper (Display (Display'First));
      end if;
      for Ch of Display loop
         if Ch in ASCII.CR | ASCII.LF then
            Ch := ' ';
         end if;
      end loop;
      Set_Footer_Value (F.Footer_Fields (Lifecycle_Status), Display);
      Set_Footer_Value
        (F.Footer_Fields (Current_Model), To_String (S.Current_Model));
      Set_Footer_Value
        (F.Footer_Fields (Thinking_Level), To_String (S.Thinking),
         (if Data.Has_Snapshot then "Default" else "Unavailable"));
      Set_Footer_Value
        (F.Footer_Fields (Sandbox_Profile), To_String (S.Sandbox),
         (if Data.Has_Snapshot then "None" else "Unavailable"));
      Set_Footer_Value
        (F.Footer_Fields (Working_Directory), To_String (S.Working_Directory));
      Set_Footer_Value
        (F.Footer_Fields (Session_Identifier), To_String (S.Session_Id));
      Set_Footer_Value
        (F.Footer_Fields (Tool_Counts),
         (if Data.Has_Snapshot then Natural_Image (S.Tools_Done)
            & " completed, " & Natural_Image (S.Tools_Running) & " running"
          else ""));
      Show_Context (F, Data.Context_Tokens, Data.Context_Window);
      Coyote_GUI.Footer_Fields.Set_Cache_Reuse
        (F.Cache_Reuse_Progress, F.Cache_Reuse_Readout,
         S.Cache_Read.Value, S.Last_Call_Input, S.Cache_Read.Known);
   end Show_Selected_Agent_Status;

   procedure Set_Agent_Status
     (F            : in out Instance;
      Runtime_Id   :        String;
      Text         :        String;
      Has_Snapshot :        Boolean := False;
      Snapshot     :        Coyote_GUI.Status_Snapshot := (others => <>))
   is
      Position : Positive;
   begin
      if Runtime_Id'Length = 0 or else F.Replaying then
         return;
      end if;
      Position := Ensure_Agent_Status (F, Runtime_Id);
      declare
         Data : Agent_Status_Entry renames F.Agent_Statuses (Position);
      begin
         if Text'Length > 0 then
            Data.Text := To_Unbounded_String (Text);
         end if;
         if Has_Snapshot then
            Data.Snapshot := Snapshot;
            Data.Has_Snapshot := True;
         end if;
      end;
      if Runtime_Id = To_String (F.Selected_Agent_Id) then
         Show_Selected_Agent_Status (F);
      end if;
   end Set_Agent_Status;

   procedure Set_Agent_Context
     (F : in out Instance; Runtime_Id : String; Tokens, Window : Natural)
   is
      Position : constant Positive := Ensure_Agent_Status (F, Runtime_Id);
      Data     : Agent_Status_Entry renames F.Agent_Statuses (Position);
   begin
      Data.Context_Tokens := Tokens;
      Data.Context_Window := Window;
      if Runtime_Id = To_String (F.Selected_Agent_Id) then
         Show_Context (F, Tokens, Window);
      end if;
   end Set_Agent_Context;

   procedure Stop_RPC_Service (F : in out Instance) is
   begin
      if Coyote_App.Agent_RPC.Service.Is_Running (F.RPC_Service) then
         Coyote_App.Agent_RPC.Service.Stop (F.RPC_Service);
      end if;
   exception
      when others =>
         null;
   end Stop_RPC_Service;

   function Selected_Is_Local return Boolean is
      Agent_Id : Coyote_App.Agent_Registry.Agent_Id;
   begin
      if Current_Frontend = null then
         return False;
      end if;
      Agent_Id :=
        Coyote_App.Agent_Registry.Create_Agent_Id
          (To_String (Current_Frontend.Selected_Agent_Id));
      return
        Coyote_App.Agent_Registry.Has_Agent
          (Current_Frontend.Agent_Registry, Agent_Id)
        and then
          Coyote_App.Agent_Registry.Get_Agent
            (Current_Frontend.Agent_Registry, Agent_Id)
            .Endpoint
          = Coyote_App.Agent_Registry.Local_Endpoint;
   end Selected_Is_Local;

   function Is_Local_Agent (F : Instance; Runtime_Id : String) return Boolean
   is
      Agent_Id : constant Coyote_App.Agent_Registry.Agent_Id :=
        Coyote_App.Agent_Registry.Create_Agent_Id (Runtime_Id);
   begin
      return
        Coyote_App.Agent_Registry.Has_Agent (F.Agent_Registry, Agent_Id)
        and then
          Coyote_App.Agent_Registry.Get_Agent (F.Agent_Registry, Agent_Id)
            .Endpoint
          = Coyote_App.Agent_Registry.Local_Endpoint;
   end Is_Local_Agent;

   function Next_RPC_Request_Id return String is
   begin
      if Current_Frontend = null then
         return "";
      end if;
      Current_Frontend.RPC_Request_Sequence :=
        Current_Frontend.RPC_Request_Sequence + 1;
      return
        "gui-request-"
        & Coyote_App.Utils.Natural_Image
          (Current_Frontend.RPC_Request_Sequence);
   end Next_RPC_Request_Id;

   procedure Steering_Notice
     (F : in out Instance; Target, Text : String;
      Kind : Coyote_GUI.Notice_Kind := Coyote_GUI.Info)
   is
      U : Coyote_GUI.Update;
   begin
      U.Kind := Coyote_GUI.Append_Notice;
      U.Runtime_Agent_Id := To_Unbounded_String (Target);
      U.Text := To_Unbounded_String (Text);
      U.N_Kind := Kind;
      Apply_Update (F, U);
   end Steering_Notice;

   procedure Apply_Steering_Result
     (F : in out Instance; Target, Request_Id, Status : String;
      Reason : String := "")
   is
      use Gtk.Text_Iter;
   begin
      for I in F.Pending_Steering.First_Index .. F.Pending_Steering.Last_Index
      loop
         declare
            Delivery : constant Steering_Delivery := F.Pending_Steering (I);
            First, Last : Gtk_Text_Iter;
         begin
            if Request_Id = Delivery.Request_Id and then Target = Delivery.Target
            then
               if Status = "queued" then
                  Steering_Notice (F, Target, "Steering queued.");
               elsif Status in "applied" | "rejected" then
                  F.Pending_Steering.Delete (I);
                  if not Delivery.Images.Is_Empty
                    and then F.Attachment_Pending_Steering
                  then
                     F.Attachment_Pending := False;
                     F.Attachment_Pending_Steering := False;
                     if Status = "applied" then
                        F.Attachments.Clear;
                     end if;
                     F.Attachment_Text := Null_Unbounded_String;
                     Update_Attachments (F);
                  end if;
                  F.Prompt_Buf.Get_Start_Iter (First);
                  F.Prompt_Buf.Get_End_Iter (Last);
                  declare
                     Draft : constant String := F.Prompt_Buf.Get_Text (First, Last);
                     Sent  : constant String := To_String (Delivery.Draft);
                     Owns_Draft : constant Boolean :=
                       F.Selected_Agent_Id = Delivery.Target
                       and then F.Prompt_Revision = Delivery.Revision;
                  begin
                     if Status = "applied" then
                        if Owns_Draft and then Draft = Sent then
                           F.Prompt_Buf.Set_Text ("");
                        end if;
                        Steering_Notice (F, Target, "Steering applied.");
                     else
                        --  Never overwrite a newer or different agent's draft.
                        --  If it changed, keep a copy in the target transcript.
                        Steering_Notice
                          (F, Target, "Steering not applied. " & Reason
                           & (if Owns_Draft and then Draft = Sent then ""
                              else ASCII.LF & "Unsent message: " & Sent),
                           Coyote_GUI.Warning);
                     end if;
                  end;
               end if;
               return;
            end if;
         end;
      end loop;
   end Apply_Steering_Result;

   procedure Reject_Steering_For
     (F : in out Instance; Target, Reason : String)
   is
   begin
      for I in reverse F.Pending_Steering.First_Index .. F.Pending_Steering.Last_Index
      loop
         declare
            Delivery : constant Steering_Delivery := F.Pending_Steering (I);
         begin
            if Target'Length = 0 or else Target = Delivery.Target then
               Apply_Steering_Result
                 (F, To_String (Delivery.Target), To_String (Delivery.Request_Id),
                  "rejected", Reason);
            end if;
         end;
      end loop;
   end Reject_Steering_For;

   procedure On_Prompt_Changed
     (Buffer : access Gtk.Text_Buffer.Gtk_Text_Buffer_Record'Class)
   is
   begin
      if Current_Frontend /= null
        and then Current_Frontend.Prompt_Buf = Buffer
      then
         Current_Frontend.Prompt_Revision :=
           (if Current_Frontend.Prompt_Revision = Natural'Last then 0
            else Current_Frontend.Prompt_Revision + 1);
      end if;
   end On_Prompt_Changed;

   procedure Send_Selected_RPC_Command
     (Command : Coyote_App.Agent_RPC.Command_Kind; Payload : String := "{}")
   is
      Request_Id : constant String := Next_RPC_Request_Id;
      Agent_Id   : Coyote_App.Agent_Registry.Agent_Id;
   begin
      if Current_Frontend = null or else Selected_Is_Local then
         return;
      end if;
      Agent_Id :=
        Coyote_App.Agent_Registry.Create_Agent_Id
          (To_String (Current_Frontend.Selected_Agent_Id));
      declare
         Status  : constant Coyote_App.Agent_Registry.Lifecycle_Status :=
           Coyote_App.Agent_Registry.Get_Agent
             (Current_Frontend.Agent_Registry, Agent_Id)
             .Status;
         Allowed : constant Boolean                                    :=
           Coyote_App.Agent_Registry.Can_Control
             (Current_Frontend.Agent_Registry, Agent_Id)
           and then
           (Command = Coyote_App.Agent_RPC.Stop
            or else
            (Command = Coyote_App.Agent_RPC.Pause
             and then Status = Coyote_App.Agent_Registry.Running)
            or else
            (Command = Coyote_App.Agent_RPC.Resume
             and then Status = Coyote_App.Agent_Registry.Paused)
            or else Command = Coyote_App.Agent_RPC.Prompt
            or else Command = Coyote_App.Agent_RPC.Steer
            or else Command = Coyote_App.Agent_RPC.Abort_Tool
            or else Command = Coyote_App.Agent_RPC.Set_Sandbox);
      begin
         if not Allowed then
            return;
         end if;
      end;
      Coyote_App.Agent_RPC.Service.Send_Command
        (S          => Current_Frontend.RPC_Service,
         Agent_Id   => To_String (Current_Frontend.Selected_Agent_Id),
         Request_Id => Request_Id,
         Command    => Command,
         Payload    => Payload);
   exception
      when others =>
         if Current_Frontend /= null then
            Current_Frontend.Append_Notice
              (Coyote_App.Frontend.Warning,
               "Selected agent is no longer available.");
         end if;
   end Send_Selected_RPC_Command;

   procedure On_Agent_Selection_Changed
     (Self : access Gtk.Tree_Selection.Gtk_Tree_Selection_Record'Class)
   is
      Model : Gtk.Tree_Model.Gtk_Tree_Model;
      Iter  : Gtk.Tree_Model.Gtk_Tree_Iter;
      Value : Glib.Values.GValue;
   begin
      if Current_Frontend = null then
         return;
      end if;
      Self.Get_Selected (Model, Iter);
      if Iter = Gtk.Tree_Model.Null_Iter then
         return;
      end if;
      Gtk.Tree_Model.Get_Value (Model, Iter, 2, Value);
      declare
         Runtime_Id : constant String := Glib.Values.Get_String (Value);
      begin
         Glib.Values.Unset (Value);
         if Runtime_Id'Length > 0
           and then Coyote_App.Agent_Registry.Select_Agent
             (Current_Frontend.Agent_Registry,
              Coyote_App.Agent_Registry.Create_Agent_Id (Runtime_Id))
         then
            if To_String (Current_Frontend.Selected_Agent_Id) /= Runtime_Id then
               Stop_Dictation_For_Target_Change (Current_Frontend.all);
            end if;
            Current_Frontend.Selected_Agent_Id :=
              To_Unbounded_String (Runtime_Id);
            Replay_Selected_History (Current_Frontend.all);
            Show_Selected_Agent_Status (Current_Frontend.all);
            Apply_Agent_Menu_Sensitivity (Current_Frontend.all);
         end if;
      end;
   end On_Agent_Selection_Changed;

   procedure Find_Agent_Iter
     (Model      :     Gtk.Tree_Model.Gtk_Tree_Model;
      Parent     :     Gtk.Tree_Model.Gtk_Tree_Iter;
      Runtime_Id :     String;
      Found      : out Boolean;
      Result     : out Gtk.Tree_Model.Gtk_Tree_Iter)
   is
      use Gtk.Tree_Model;
      Iter  : Gtk_Tree_Iter;
      Value : Glib.Values.GValue;
   begin
      Found  := False;
      Result := Null_Iter;
      Iter   := Children (Model, Parent);
      while Iter /= Null_Iter loop
         Get_Value (Model, Iter, 2, Value);
         declare
            Candidate : constant String := Glib.Values.Get_String (Value);
         begin
            Glib.Values.Unset (Value);
            if Candidate = Runtime_Id then
               Found  := True;
               Result := Iter;
               return;
            end if;
         end;
         Find_Agent_Iter (Model, Iter, Runtime_Id, Found, Result);
         exit when Found;
         Next (Model, Iter);
      end loop;
   end Find_Agent_Iter;

   procedure Expand_Agent_Iter
     (F : in out Instance; Iter : Gtk.Tree_Model.Gtk_Tree_Iter)
   is
      Path : Gtk.Tree_Model.Gtk_Tree_Path;
   begin
      if F.Agents_Store = null or else F.Agents_View = null then
         return;
      end if;
      Path := Gtk.Tree_Store.Get_Path (F.Agents_Store, Iter);
      F.Agents_View.Expand_To_Path (Path);
      Gtk.Tree_Model.Path_Free (Path);
   end Expand_Agent_Iter;

   procedure Set_Agent_Row_Status
     (F : in out Instance; Runtime_Id : String; Status : String)
   is
      Found : Boolean;
      Iter  : Gtk.Tree_Model.Gtk_Tree_Iter;
   begin
      if F.Agents_Store = null then
         return;
      end if;
      Find_Agent_Iter
        (Gtk.Tree_Store."+" (F.Agents_Store),
         Gtk.Tree_Model.Null_Iter,
         Runtime_Id,
         Found,
         Iter);
      if Found then
         Gtk.Tree_Store.Set (F.Agents_Store, Iter, 1, Status);
      end if;
   end Set_Agent_Row_Status;

   procedure Set_Child_Status
     (F              : in out Instance;
      Runtime_Id     :        String;
      Row_Status     :        String;
      Registry_State :        Coyote_App.Agent_Registry.Lifecycle_Status)
   is
   begin
      Set_Agent_Row_Status (F, Runtime_Id, Row_Status);
      if not Coyote_App.Agent_Registry.Set_Status
          (R          => F.Agent_Registry,
           Runtime_Id =>
             Coyote_App.Agent_Registry.Create_Agent_Id (Runtime_Id),
           Status     => Registry_State)
      then
         return;
      end if;
      if Runtime_Id = To_String (F.Selected_Agent_Id) then
         Show_Selected_Agent_Status (F);
         Apply_Agent_Menu_Sensitivity (F);
      end if;
   end Set_Child_Status;

   function Tool_Status_Value
     (Text    : String;
      Default : Coyote_GUI.Tool_Status := Coyote_GUI.Success)
      return Coyote_GUI.Tool_Status
   is
   begin
      if Text = "queued" then
         return Coyote_GUI.Queued;
      elsif Text = "running" then
         return Coyote_GUI.Running;
      elsif Text = "error" then
         return Coyote_GUI.Error;
      elsif Text = "timed_out" then
         return Coyote_GUI.Timed_Out;
      elsif Text = "cancelled" then
         return Coyote_GUI.Cancelled;
      elsif Text'Length = 0 then
         return Default;
      else
         return Coyote_GUI.Success;
      end if;
   end Tool_Status_Value;

   procedure Apply_RPC_Event
     (F : in out Instance;
      Value : Coyote_App.Agent_RPC.Frame;
      At_Time : Ada.Real_Time.Time)
   is
      use Coyote_App.Agent_RPC;
      Parsed : constant GNATCOLL.JSON.Read_Result :=
        GNATCOLL.JSON.Read (To_String (Value.Payload_Json));
      U      : Coyote_GUI.Update;
      Emit   : Boolean                            := False;
   begin
      if not Parsed.Success
        or else Parsed.Value.Kind /= GNATCOLL.JSON.JSON_Object_Type
      then
         return;
      end if;
      U.Runtime_Agent_Id := Value.Agent_Id;
      U.Occurred_At := At_Time;
      case Value.Event_Name is
         when Status =>
            declare
               use GNATCOLL.JSON;
               J : constant JSON_Value :=
                 (if Parsed.Value.Has_Field ("snapshot")
                  then Parsed.Value.Get ("snapshot") else JSON_Null);

               function Count (Field : String) return Natural is
                  V : constant JSON_Value :=
                    (if J.Has_Field (Field) then J.Get (Field) else JSON_Null);
                  N : Long_Integer;
               begin
                  if V.Kind /= JSON_Int_Type then
                     return 0;
                  end if;
                  N := V.Get;
                  return Natural (Long_Integer'Max
                    (0, Long_Integer'Min (N, Long_Integer (Natural'Last))));
               end Count;
            begin
               U.Kind := Coyote_GUI.Set_Status;
               U.Text := To_Unbounded_String (Get_String (Parsed.Value, "text"));
               if J.Kind = JSON_Object_Type then
                  U.Kind := Coyote_GUI.Set_Status_Snapshot;
                  U.Snapshot :=
                    (Current_Model => To_Unbounded_String
                       (Get_String (J, "currentModel")),
                     Thinking => To_Unbounded_String (Get_String (J, "thinking")),
                     Sandbox => To_Unbounded_String (Get_String (J, "sandbox")),
                     Working_Directory => To_Unbounded_String
                       (Get_String (J, "workingDirectory")),
                     Session_Id => To_Unbounded_String (Get_String (J, "sessionId")),
                     Tools_Running => Count ("toolsRunning"),
                     Tools_Done => Count ("toolsDone"),
                     Cache_Read =>
                       (Known => J.Has_Field ("cacheRead")
                          and then J.Get ("cacheRead").Kind = JSON_Int_Type
                          and then Long_Integer'(J.Get ("cacheRead").Get) >= 0,
                        Value => Count ("cacheRead")),
                     Last_Call_Input => Count ("lastCallInput"));
               end if;
               Emit := True;
            end;
         when Request_Start =>
            U.Kind   := Coyote_GUI.Begin_Request;
            U.Text   :=
              To_Unbounded_String
                (Coyote_App.Utils.Get_String (Parsed.Value, "text"));
            U.R_Kind :=
              (if
                 Coyote_App.Utils.Get_String (Parsed.Value, "kind") = "steer"
               then
                 Coyote_GUI.Steer
               else Coyote_GUI.Prompt);
            Emit     := True;
         when Request_End =>
            U.Kind     := Coyote_GUI.Complete_Request;
            U.C_Status :=
              (if
                 Coyote_App.Utils.Get_String (Parsed.Value, "status")
                 = "aborted"
               then
                 Coyote_GUI.Aborted
               elsif
                 Coyote_App.Utils.Get_String (Parsed.Value, "status")
                 = "failed"
               then
                 Coyote_GUI.Failed
               else Coyote_GUI.Completed);
            Emit       := True;
         when Text_Delta =>
            U.Kind := Coyote_GUI.Append_Text;
            U.Text :=
              To_Unbounded_String
                (Coyote_App.Utils.Get_String (Parsed.Value, "text"));
            Emit   := True;
         when Text_End =>
            U.Kind := Coyote_GUI.End_Text_Block;
            Emit   := True;
         when End_Response =>
            U.Kind := Coyote_GUI.End_Response;
            Emit   := True;
         when End_Step =>
            U.Kind := Coyote_GUI.End_Step;
            Emit   := True;
         when Thinking_Start =>
            U.Kind := Coyote_GUI.Begin_Thinking;
            Emit   := True;
         when Thinking_Delta =>
            U.Kind := Coyote_GUI.Append_Thinking;
            U.Text :=
              To_Unbounded_String
                (Coyote_App.Utils.Get_String (Parsed.Value, "text"));
            Emit   := True;
         when Thinking_End =>
            U.Kind := Coyote_GUI.End_Thinking;
            Emit   := True;
         when Tool_Start =>
            U.Kind      := Coyote_GUI.Begin_Tool;
            U.Text      :=
              To_Unbounded_String
                (Coyote_App.Utils.Get_String (Parsed.Value, "name"));
            U.Text2     :=
              To_Unbounded_String
                (Coyote_App.Utils.Get_Object (Parsed.Value, "args").Write);
            U.Text3     :=
              To_Unbounded_String
                (Coyote_App.Utils.Get_String (Parsed.Value, "sessionId"));
            U.Text4     :=
              To_Unbounded_String
                (Coyote_App.Utils.Get_String (Parsed.Value, "toolId"));
            U.Text5     :=
              To_Unbounded_String
                (Coyote_App.Utils.Get_String (Parsed.Value, "model"));
            U.Text6     :=
              To_Unbounded_String
                (Coyote_App.Utils.Get_String
                   (Parsed.Value, "sourceDirectory"));
            U.Text7     :=
              To_Unbounded_String
                (Coyote_App.Utils.Get_String (Parsed.Value, "sessionStart"));
            U.Tool_Turn := Coyote_App.Utils.Get_Integer (Parsed.Value, "turn");
            U.Tool_Call := Coyote_App.Utils.Get_Integer (Parsed.Value, "call");
            U.T_Status :=
              Tool_Status_Value
                (Coyote_App.Utils.Get_String (Parsed.Value, "status"),
                 Default => Coyote_GUI.Queued);
            Emit        := True;
         when Coyote_App.Agent_RPC.Tool_Status =>
            U.Kind := Coyote_GUI.Set_Tool_Status;
            U.Text :=
              To_Unbounded_String
                (Coyote_App.Utils.Get_String (Parsed.Value, "toolId"));
            U.T_Status :=
              Tool_Status_Value
                (Coyote_App.Utils.Get_String (Parsed.Value, "status"),
                 Default => Coyote_GUI.Queued);
            Emit := True;
         when Tool_End =>
            U.Kind     := Coyote_GUI.End_Tool;
            U.Text     :=
              To_Unbounded_String
                (Coyote_App.Utils.Get_String (Parsed.Value, "toolId"));
            U.Text2    :=
              To_Unbounded_String
                (Coyote_App.Utils.Get_String (Parsed.Value, "result"));
            U.Text3    :=
              To_Unbounded_String
                (Coyote_App.Utils.Get_String (Parsed.Value, "mediaType"));
            U.T_Status :=
              Tool_Status_Value
                (Coyote_App.Utils.Get_String (Parsed.Value, "status"),
                 Default => Coyote_GUI.Success);
            Emit       := True;
         when Footer =>
            U.Kind   := Coyote_GUI.Append_Turn_Footer;
            U.Text   :=
              To_Unbounded_String
                (Coyote_App.Utils.Get_String (Parsed.Value, "text"));
            U.Text2  :=
              To_Unbounded_String
                (Coyote_App.Utils.Get_String (Parsed.Value, "summary"));
            U.F_Kind :=
              (if
                 Coyote_App.Utils.Get_String (Parsed.Value, "kind") = "step"
               then
                 Coyote_GUI.Step_Footer
               else Coyote_GUI.Final_Footer);
            --  Optional typed metrics.  Absent or malformed data leaves the
            --  legacy text/summary presentation unchanged.
            if Parsed.Value.Has_Field ("metrics") then
               declare
                  use GNATCOLL.JSON;
                  Metrics : constant JSON_Value :=
                    Parsed.Value.Get ("metrics");

                  function Read_Count (Field : String)
                     return Coyote_Turn_Summaries.Count
                  is
                     V : constant JSON_Value :=
                       (if Metrics.Has_Field (Field)
                        then Metrics.Get (Field) else JSON_Null);
                     N : Long_Integer;
                  begin
                     if V.Kind /= JSON_Int_Type then
                        return (Known => False, Value => 0);
                     end if;
                     N := V.Get;
                     if N < 0 or else N > Long_Integer (Natural'Last) then
                        return (others => <>);
                     end if;
                     return Coyote_Turn_Summaries.Measured (Natural (N));
                  end Read_Count;
               begin
                  if Metrics.Kind = JSON_Object_Type then
                     U.Turn_Summary :=
                       (Available        => True,
                        Context_Tokens   => Read_Count ("contextTokens"),
                        Context_Window   => Read_Count ("contextWindow"),
                        Output_Tokens    => Read_Count ("outputTokens"),
                        Cache_Read       => Read_Count ("cacheRead"),
                        Cache_Input_Tokens => Read_Count ("cacheInputTokens"),
                        Turn_Cost_Dmil   => Read_Count ("turnCostDmil"),
                        Session_Cost_Dmil =>
                          Read_Count ("sessionCostDmil"),
                        Model_Text       => To_Unbounded_String
                          (Coyote_App.Utils.Get_String
                             (Metrics, "modelText")),
                        Stop_Reason_Text => To_Unbounded_String
                          (Coyote_App.Utils.Get_String
                             (Metrics, "stopReasonText")));
                  end if;
               end;
            end if;
            Emit     := True;
         when Steer_Result =>
            Apply_Steering_Result
              (F, To_String (Value.Agent_Id),
               Coyote_App.Utils.Get_String (Parsed.Value, "requestId"),
               Coyote_App.Utils.Get_String (Parsed.Value, "status"),
               Coyote_App.Utils.Get_String (Parsed.Value, "reason"));
         when Source_Directory =>
            U.Kind := Coyote_GUI.Set_Source_Directory;
            U.Text := To_Unbounded_String
              (Coyote_App.Utils.Get_String (Parsed.Value, "directory"));
            Emit := True;
         when Context_Update =>
            U.Kind           := Coyote_GUI.Set_Context_Progress;
            U.Context_Tokens :=
              Coyote_App.Utils.Get_Integer (Parsed.Value, "contextTokens");
            U.Context_Window :=
              Coyote_App.Utils.Get_Integer (Parsed.Value, "contextWindow");
            Emit              := True;
         when Notice =>
            U.Kind   := Coyote_GUI.Append_Notice;
            U.Text   :=
              To_Unbounded_String
                (Coyote_App.Utils.Get_String (Parsed.Value, "text"));
            U.N_Kind :=
              (if
                 Coyote_App.Utils.Get_String (Parsed.Value, "severity")
                 = "error"
               then
                 Coyote_GUI.Error
               elsif
                 Coyote_App.Utils.Get_String (Parsed.Value, "severity")
                 = "warning"
               then
                 Coyote_GUI.Warning
               else Coyote_GUI.Info);
            Emit     := True;
         when others =>
            null;
      end case;
      if Emit then
         Apply_Update (F, U);
      end if;
   end Apply_RPC_Event;

   procedure Apply_RPC_Frame (F : in out Instance; U : Coyote_GUI.Update) is
      use Coyote_App.Agent_RPC;
      Value      : constant Frame  := Decode (To_String (U.Text));
      Runtime_Id : constant String := To_String (Value.Agent_Id);
   begin
      if U.RPC_Generation /= F.RPC_Generation then
         return;
      end if;
      case Value.Kind is
         when Handshake =>
            declare
               Parent_Id      : constant String :=
                 To_String (Value.Parent_Agent_Id);
               Parent_Runtime : constant String :=
                 (if Parent_Id'Length = 0 then "root" else Parent_Id);
               Parent_Found   : Boolean;
               Parent_Iter    : Gtk.Tree_Model.Gtk_Tree_Iter;
               Child_Iter     : Gtk.Tree_Model.Gtk_Tree_Iter;
               Registered     : Boolean;
            begin
               Registered :=
                 Coyote_App.Agent_Registry.Register_Agent
                   (R                  => F.Agent_Registry,
                    Runtime_Id         =>
                      Coyote_App.Agent_Registry.Create_Agent_Id (Runtime_Id),
                    Parent_Runtime_Id  =>
                      Coyote_App.Agent_Registry.Create_Agent_Id
                        (Parent_Runtime),
                    Endpoint => Coyote_App.Agent_Registry.RPC_Endpoint,
                    Durable_Session_Id => To_String (Value.Session_Id),
                    Label              => To_String (Value.Label),
                    Status             => Coyote_App.Agent_Registry.Starting);
               if Registered then
                  Find_Agent_Iter
                    (Gtk.Tree_Store."+" (F.Agents_Store),
                     Gtk.Tree_Model.Null_Iter,
                     Parent_Runtime,
                     Parent_Found,
                     Parent_Iter);
                  if Parent_Found then
                     F.Agents_Store.Append (Child_Iter, Parent_Iter);
                     F.Agents_Store.Set
                       (Child_Iter, 0, To_String (Value.Label));
                     F.Agents_Store.Set (Child_Iter, 1, "starting");
                     F.Agents_Store.Set (Child_Iter, 2, Runtime_Id);
                     Expand_Agent_Iter (F, Child_Iter);
                  end if;
               end if;
            end;
         when Event =>
            Apply_RPC_Event (F, Value, U.Occurred_At);
            if Value.Event_Name = Session_Info then
               declare
                  Parsed  : constant GNATCOLL.JSON.Read_Result :=
                    GNATCOLL.JSON.Read (To_String (Value.Payload_Json));
                  Changed : Boolean;
               begin
                  if Parsed.Success
                    and then Parsed.Value.Kind = GNATCOLL.JSON.JSON_Object_Type
                  then
                     Changed :=
                       Coyote_App.Agent_Registry.Set_Durable_Session_Id
                         (R          => F.Agent_Registry,
                          Runtime_Id =>
                            Coyote_App.Agent_Registry.Create_Agent_Id
                              (Runtime_Id),
                          Session_Id =>
                            Coyote_App.Utils.Get_String
                              (Parsed.Value, "sessionId"));
                  end if;
               end;
            end if;
            case Value.Event_Name is
               when Request_Start
                  | Agent_Start
                  | Thinking_Start
                  | Tool_Start =>
                  Set_Child_Status
                    (F,
                     Runtime_Id,
                     "running",
                     Coyote_App.Agent_Registry.Running);
               when Request_End =>
                  Set_Child_Status
                    (F, Runtime_Id, "ready", Coyote_App.Agent_Registry.Ready);
               when Mode =>
                  declare
                     Mode_Result : constant GNATCOLL.JSON.Read_Result :=
                       GNATCOLL.JSON.Read (To_String (Value.Payload_Json));
                     Mode_Text   : Unbounded_String := Null_Unbounded_String;
                  begin
                     if Mode_Result.Success
                       and then Mode_Result.Value.Kind
                         = GNATCOLL.JSON.JSON_Object_Type
                     then
                        Mode_Text :=
                          To_Unbounded_String
                            (Coyote_App.Utils.Get_String
                               (Mode_Result.Value, "mode"));
                     end if;
                     if To_String (Mode_Text) = "running"
                       or else To_String (Mode_Text) = "armed"
                     then
                        Set_Child_Status
                          (F,
                           Runtime_Id,
                           "running",
                           Coyote_App.Agent_Registry.Running);
                     elsif To_String (Mode_Text) = "paused" then
                        Set_Child_Status
                          (F,
                           Runtime_Id,
                           "paused",
                           Coyote_App.Agent_Registry.Paused);
                     elsif To_String (Mode_Text) = "idle" then
                        Set_Child_Status
                          (F,
                           Runtime_Id,
                           "ready",
                           Coyote_App.Agent_Registry.Ready);
                     end if;
                  end;
               when others =>
                  null;
            end case;
         when Terminal =>
            Reject_Steering_For
              (F, Runtime_Id, "The subagent exited or disconnected.");
            --  A dead/disconnected child cannot send missing tool-end events.
            --  Retain cleanup even when its conversation is not selected.
            declare
               Completion : Coyote_GUI.Update;
            begin
               Completion.Kind := Coyote_GUI.Complete_Request;
               Completion.Runtime_Agent_Id := Value.Agent_Id;
               Completion.Occurred_At := U.Occurred_At;
               Completion.C_Status :=
                 (case Value.Status is
                    when Completed => Coyote_GUI.Completed,
                    when Aborted => Coyote_GUI.Aborted,
                    when Failed | Disconnected => Coyote_GUI.Failed);
               Apply_Update (F, Completion);
            end;
            declare
               Position : constant Positive :=
                 Ensure_Agent_Status (F, Runtime_Id);
               Final_Text : constant String :=
                 (case Value.Status is
                    when Completed => "completed",
                    when Aborted => "aborted",
                    when Failed => "failed",
                    when Disconnected => "disconnected");
            begin
               F.Agent_Statuses (Position).Snapshot.Tools_Running := 0;
               Set_Agent_Status (F, Runtime_Id, Final_Text);
               Set_Child_Status (F, Runtime_Id, Final_Text,
                 (case Value.Status is
                    when Completed => Coyote_App.Agent_Registry.Completed,
                    when Aborted => Coyote_App.Agent_Registry.Aborted,
                    when Failed => Coyote_App.Agent_Registry.Failed,
                    when Disconnected =>
                      Coyote_App.Agent_Registry.Disconnected));
            end;
         when Command =>
            null;
      end case;
   exception
      when others =>
         null;
   end Apply_RPC_Frame;

   procedure On_RPC_Frame
     (Value      : Coyote_App.Agent_RPC.Frame;
      Generation : Coyote_App.Agent_RPC.Service.Generation_Id)
   is
      Wake_Needed : Boolean;
      Idle_Id     : Glib.Main.G_Source_Id;
      pragma Unreferenced (Idle_Id);
      U : Coyote_GUI.Update;
   begin
      if Current_Frontend = null then
         return;
      end if;
      U.Kind             := Coyote_GUI.Rpc_Frame;
      U.Runtime_Agent_Id := Value.Agent_Id;
      U.RPC_Generation := Natural (Generation);
      U.Text := To_Unbounded_String (Coyote_App.Agent_RPC.Encode (Value));
      Current_Frontend.Updates.Enqueue (U, Wake_Needed);
      if Wake_Needed then
         Idle_Id := Glib.Main.Idle_Add (Drain_Idle'Access);
      end if;
   exception
      when others =>
         null;
   end On_RPC_Frame;

   procedure On_RPC_Rotate
     (Generation : Coyote_App.Agent_RPC.Service.Generation_Id)
   is
      Wake_Needed : Boolean;
      Idle_Id     : Glib.Main.G_Source_Id;
      pragma Unreferenced (Idle_Id);
      U : Coyote_GUI.Update;
   begin
      if Current_Frontend = null then
         return;
      end if;
      --  The service serializes this marker between old and new frames.
      U.Kind := Coyote_GUI.Reset_Agents;
      U.RPC_Generation := Natural (Generation);
      Current_Frontend.Updates.Enqueue (U, Wake_Needed);
      if Wake_Needed then
         Idle_Id := Glib.Main.Idle_Add (Drain_Idle'Access);
      end if;
   end On_RPC_Rotate;

   protected body Session_Reference is
      procedure Set (Value : access LLM.Agent.Session) is
      begin
         Session_Reference.Value := Value;
      end Set;

      procedure Request_Abort is
      begin
         if Session_Reference.Value /= null then
            LLM.Agent.Request_Abort (Session_Reference.Value.all);
         end if;
      end Request_Abort;

      procedure Request_Tool_Abort (Tool_Id : String; Message : String) is
         Accepted : Boolean;
      begin
         if Session_Reference.Value /= null then
            Accepted :=
              LLM.Agent.Request_Tool_Abort
                (S       => Session_Reference.Value.all,
                 Tool_Id => Tool_Id,
                 Message => Message);
         end if;
      end Request_Tool_Abort;
   end Session_Reference;

   use type Gtk.Dialog.Gtk_Dialog;
   use type Gtk.Label.Gtk_Label;
   use type Gtk.Text_Buffer.Gtk_Text_Buffer;
   use type Gtk.Menu_Item.Gtk_Menu_Item;
   use type Gtk.Text_View.Gtk_Text_View;
   use type Gtk.Tree_Store.Gtk_Tree_Store;
   use type Gtk.Tree_Model.Gtk_Tree_Iter;
   use type Gtk.Tree_View.Gtk_Tree_View;
   use type Gtk.List_Box.Gtk_List_Box;
   use type Gtk.List_Box_Row.Gtk_List_Box_Row;
   use type Gtk.Button.Gtk_Button;
   use type Gtk.Dialog.Gtk_Response_Type;
   use type Coyote_GUI.Model_Picker.Selection_Status;
   use type LLM.Settings.Price_Display_Mode;
   use type Coyote_GUI.Run_Mode;
   use type Coyote_GUI.Tool_Action_Kind;

   procedure On_Change_Model_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class);

   procedure On_Overview_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class);

   procedure On_Native_Fork
     (UUID : String; Turn_N : Positive; Step_N : Natural);

   procedure On_Native_Tool_Action
     (Tool_Id : String;
      Action  : Coyote_GUI.Tool_Action_Kind;
      Message : String);

   procedure Prompt_Tool_Abort_Message
     (Tool_Id  :     String;
      Message  : out Unbounded_String;
      Accepted : out Boolean);

   procedure On_Abort_Tool_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class);

   procedure On_Abort_Tool_Message_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class);

   function On_Prompt_Button_Press
     (Self  : access Gtk.Widget.Gtk_Widget_Record'Class;
      Event : Gdk.Event.Gdk_Event_Button)
      return Boolean;

   procedure Arm_Click_For_Help (F : in out Instance);
   procedure Reset_Click_For_Help (F : in out Instance);

   procedure Open_Help_Topic (Topic : String);
   procedure Show_Context_Help (Area : String);

   function On_Help_Event
     (Self  : access Gtk.Widget.Gtk_Widget_Record'Class;
      Event : Gdk.Event.Gdk_Event_Button)
      return Boolean;

   procedure On_Click_For_Help_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class);

   function On_Support_Window_Key_Press
     (Self  : access Gtk.Widget.Gtk_Widget_Record'Class;
      Event : Gdk.Event.Gdk_Event_Key)
      return Boolean;

   function On_Agents_Window_Delete
     (Self  : access Gtk.Widget.Gtk_Widget_Record'Class;
      Event : Gdk.Event.Gdk_Event)
      return Boolean;

   procedure On_Agents_Window_Toggled
     (Self : access Gtk.Check_Menu_Item.Gtk_Check_Menu_Item_Record'Class);

   function On_Agents_Window_Key_Press
     (Self  : access Gtk.Widget.Gtk_Widget_Record'Class;
      Event : Gdk.Event.Gdk_Event_Key)
      return Boolean;

   procedure On_Edit_Menu_Show
     (Self : access Gtk.Widget.Gtk_Widget_Record'Class);

   procedure On_Cut_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class);
   procedure On_Copy_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class);
   procedure On_Paste_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class);
   procedure On_Select_All_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class);
   procedure On_Deselect_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class);
   procedure Show_Search (F : in out Instance);
   procedure Hide_Search (F : in out Instance);
   procedure Update_Search (F : in out Instance);
   procedure On_Find_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class);
   procedure On_Search_Changed
     (Self : access Gtk.Search_Entry.Gtk_Search_Entry_Record'Class);
   procedure On_Search_Stop
     (Self : access Gtk.Search_Entry.Gtk_Search_Entry_Record'Class);
   procedure On_Search_Next
     (Self : access Gtk.Button.Gtk_Button_Record'Class);
   procedure On_Search_Previous
     (Self : access Gtk.Button.Gtk_Button_Record'Class);
   procedure On_Search_Close
     (Self : access Gtk.Button.Gtk_Button_Record'Class);
   procedure On_Search_Next_Match
     (Self : access Gtk.Search_Entry.Gtk_Search_Entry_Record'Class);
   procedure On_Search_Previous_Match
     (Self : access Gtk.Search_Entry.Gtk_Search_Entry_Record'Class);

   Active_List_Dialog : Gtk.Dialog.Gtk_Dialog := null;

   procedure On_List_Row_Activated
     (Self   : access Gtk.Tree_View.Gtk_Tree_View_Record'Class;
      Path   : Gtk.Tree_Model.Gtk_Tree_Path;
      Column : not null access Gtk.Tree_View_Column
        .Gtk_Tree_View_Column_Record'
        Class);

   procedure On_Agent_Row_Activated
     (Self   : access Gtk.Tree_View.Gtk_Tree_View_Record'Class;
      Path   : Gtk.Tree_Model.Gtk_Tree_Path;
      Column : not null access Gtk.Tree_View_Column
        .Gtk_Tree_View_Column_Record'
        Class);

   procedure On_List_Row_Activated
     (Self   : access Gtk.Tree_View.Gtk_Tree_View_Record'Class;
      Path   : Gtk.Tree_Model.Gtk_Tree_Path;
      Column : not null access Gtk.Tree_View_Column
        .Gtk_Tree_View_Column_Record'
        Class)
   is
      pragma Unreferenced (Self, Path, Column);
   begin
      if Active_List_Dialog /= null then
         Active_List_Dialog.Response (Gtk.Dialog.Gtk_Response_OK);
      end if;
   end On_List_Row_Activated;

   procedure On_Agent_Row_Activated
     (Self   : access Gtk.Tree_View.Gtk_Tree_View_Record'Class;
      Path   : Gtk.Tree_Model.Gtk_Tree_Path;
      Column : not null access Gtk.Tree_View_Column
        .Gtk_Tree_View_Column_Record'
        Class)
   is
      pragma Unreferenced (Self, Path, Column);
   begin
      if Current_Frontend /= null and then Current_Frontend.Prompt_View /= null
      then
         Current_Frontend.Prompt_View.Grab_Focus;
      end if;
   end On_Agent_Row_Activated;

   --  Prefix character used by menu-item handlers to pass commands through

   --  ── Show-detail secondary window ──────────────────────────────────────

   procedure Show_Text_Window
     (Main_Window : not null access Gtk.Window.Gtk_Window_Record'Class;
      Title       : String;
      Content     : String)
   is
      use Gtk.Window;
      use Gtk.Scrolled_Window;
      use Gtk.Text_View;
      use Gtk.Text_Buffer;
      use Gtk.Text_Iter;

      Win    : Gtk_Window;
      Scroll : Gtk_Scrolled_Window;
      View   : Gtk_Text_View;
      Buf    : Gtk_Text_Buffer;
      Iter   : Gtk_Text_Iter;
   begin
      Gtk.Window.Gtk_New (Win, Gtk.Enums.Window_Toplevel);
      Win.Set_Title (Title);
      Win.Set_Transient_For (Main_Window);
      Win.Set_Default_Size (700, 500);
      Win.On_Key_Press_Event (On_Support_Window_Key_Press'Access);

      Gtk.Scrolled_Window.Gtk_New (Scroll);
      Scroll.Set_Policy
        (Gtk.Enums.Policy_Automatic, Gtk.Enums.Policy_Automatic);

      Gtk.Text_View.Gtk_New (View);
      View.Set_Editable (False);
      View.Set_Wrap_Mode (Gtk.Enums.Wrap_Word_Char);

      declare
         Font_Desc : Pango.Font.Pango_Font_Description :=
           Pango.Font.From_String ("monospace 10");
      begin
         View.Modify_Font (Font_Desc);
         Pango.Font.Free (Font_Desc);
      end;

      Buf := View.Get_Buffer;
      Buf.Get_End_Iter (Iter);
      Buf.Insert (Iter, Content);

      Scroll.Add (View);
      Win.Add (Scroll);
      Win.Show_All;
   end Show_Text_Window;

   function Help_Area
     (Self : access Gtk.Widget.Gtk_Widget_Record'Class) return String
   is
      Name : constant String := Self.Get_Name;
   begin
      if Name = "coyote-help-menu" then
         return "menu";
      elsif Name = "coyote-help-prompt" then
         return "prompt";
      elsif Name = "coyote-help-controls" then
         return "controls";
      elsif Name = "coyote-help-status" then
         return "status";
      else
         return "conversation";
      end if;
   end Help_Area;

   procedure Open_Help_Topic (Topic : String) is
   begin
      if Current_Frontend /= null and then not Coyote_Help.Open (Topic) then
         Current_Frontend.Append_Notice
           (Coyote_App.Frontend.Error,
            "Unable to open Help: Yelp is not available.");
      end if;
   end Open_Help_Topic;

   procedure Show_Context_Help (Area : String) is
   begin
      Open_Help_Topic (Coyote_Help.Topic_For_Area (Area));
   end Show_Context_Help;

   function On_Help_Event
     (Self  : access Gtk.Widget.Gtk_Widget_Record'Class;
      Event : Gdk.Event.Gdk_Event_Button)
      return Boolean
   is
   begin
      if Current_Frontend = null or else not Current_Frontend.Help_Mode
        or else Event.The_Type /= Gdk.Event.Button_Press
        or else Event.Button /= 1
      then
         return False;
      end if;

      declare
         Area : constant String := Help_Area (Self);
      begin
         Reset_Click_For_Help (Current_Frontend.all);
         Show_Context_Help (Area);
      end;
      return True;
   end On_Help_Event;

   procedure Arm_Click_For_Help (F : in out Instance) is
      Cursor : Gdk.Gdk_Cursor;
   begin
      F.Help_Mode := True;
      Cursor      := Gdk.Cursor.Gdk_Cursor_New (Gdk.Cursor.Question_Arrow);
      Gdk.Window.Set_Cursor (F.Win.Get_Window, Cursor);
      Gdk.Cursor.Unref (Cursor);
   end Arm_Click_For_Help;

   procedure Reset_Click_For_Help (F : in out Instance) is
   begin
      F.Help_Mode := False;
      Gdk.Window.Set_Cursor (F.Win.Get_Window, null);
   end Reset_Click_For_Help;

   function On_Support_Window_Key_Press
     (Self  : access Gtk.Widget.Gtk_Widget_Record'Class;
      Event : Gdk.Event.Gdk_Event_Key)
      return Boolean
   is
      use type Gdk.Types.Gdk_Key_Type;
   begin
      if Event.Keyval = Gdk.Types.Keysyms.GDK_LC_w
        and then (Event.State and Gdk.Types.Control_Mask) /= 0
      then
         Self.Destroy;
         return True;
      elsif Event.Keyval = Gdk.Types.Keysyms.GDK_Escape then
         Self.Destroy;
         return True;
      end if;
      return False;
   end On_Support_Window_Key_Press;

   function On_Agents_Window_Delete
     (Self  : access Gtk.Widget.Gtk_Widget_Record'Class;
      Event : Gdk.Event.Gdk_Event)
      return Boolean
   is
      pragma Unreferenced (Event);
   begin
      Self.Hide;
      if Current_Frontend /= null
        and then Current_Frontend.Agents_Window_Item /= null
      then
         Current_Frontend.Agents_Window_Item.Set_Active (False);
      end if;
      return True;
   end On_Agents_Window_Delete;

   procedure On_Agents_Window_Toggled
     (Self : access Gtk.Check_Menu_Item.Gtk_Check_Menu_Item_Record'Class)
   is
   begin
      if Current_Frontend = null or else Current_Frontend.Agents_Window = null
      then
         return;
      end if;
      if Self.Get_Active then
         Current_Frontend.Agents_Window.Show_All;
      else
         Current_Frontend.Agents_Window.Hide;
      end if;
   end On_Agents_Window_Toggled;

   function On_Agents_Window_Key_Press
     (Self  : access Gtk.Widget.Gtk_Widget_Record'Class;
      Event : Gdk.Event.Gdk_Event_Key)
      return Boolean
   is
   begin
      if Event.Keyval = Gdk.Types.Keysyms.GDK_LC_w
        and then (Event.State and Gdk.Types.Control_Mask) /= 0
      then
         Self.Hide;
         if Current_Frontend /= null
           and then Current_Frontend.Agents_Window_Item /= null
         then
            Current_Frontend.Agents_Window_Item.Set_Active (False);
         end if;
         return True;
      end if;
      return False;
   end On_Agents_Window_Key_Press;

   procedure Apply_Agent_Menu_Sensitivity (F : in out Instance) is
      Mode           : constant Coyote_GUI.Run_Mode :=
        Coyote_GUI.Run_Mode'Val
          (Coyote_App.Frontend.Run_Mode'Pos (F.Current_Mode));
      Stop_Enabled   : Boolean                      := False;
      Pause_Enabled  : Boolean                      := False;
      Resume_Enabled : Boolean                      := False;
      Clear_Enabled  : Boolean                      := True;
      Tool_Enabled   : Boolean                      := False;
   begin
      if not Is_Local_Agent (F, To_String (F.Selected_Agent_Id))
        and then Coyote_App.Agent_Registry.Has_Agent
          (F.Agent_Registry,
           Coyote_App.Agent_Registry.Create_Agent_Id
             (To_String (F.Selected_Agent_Id)))
      then
         declare
            Agent_Id : constant Coyote_App.Agent_Registry.Agent_Id         :=
              Coyote_App.Agent_Registry.Create_Agent_Id
                (To_String (F.Selected_Agent_Id));
            Status   : constant Coyote_App.Agent_Registry.Lifecycle_Status :=
              Coyote_App.Agent_Registry.Get_Agent (F.Agent_Registry, Agent_Id)
                .Status;
         begin
            Stop_Enabled   :=
              Coyote_App.Agent_Registry.Can_Control
                (F.Agent_Registry, Agent_Id);
            Pause_Enabled  := Status = Coyote_App.Agent_Registry.Running;
            Resume_Enabled := Status = Coyote_App.Agent_Registry.Paused;
            Clear_Enabled  :=
              Status = Coyote_App.Agent_Registry.Starting
              or else Status = Coyote_App.Agent_Registry.Running
              or else Status = Coyote_App.Agent_Registry.Paused;
         end;
      else
         Stop_Enabled   := Coyote_GUI.Stop_Available (Mode);
         Pause_Enabled  := Coyote_GUI.Pause_Available (Mode);
         Resume_Enabled := Coyote_GUI.Resume_Available (Mode);
         Clear_Enabled  := Mode = Coyote_GUI.Idle;
      end if;
      declare
         Selected_Tool : constant String               :=
           Coyote_GUI.Conversation_Stack.Selected_Tool_Id (F.Stack);
         Selected_Info : constant Coyote_GUI.Tool_Info :=
           Coyote_GUI.Conversation_Stack.Tool_Detail (F.Stack, Selected_Tool);
      begin
         Tool_Enabled :=
           Selected_Tool'Length > 0 and then not Selected_Info.Completed
           and then Stop_Enabled;
      end;
      if F.Send_Btn /= null then
         F.Send_Btn.Set_Sensitive
           (Is_Local_Agent (F, To_String (F.Selected_Agent_Id))
            or else Stop_Enabled);
      end if;
      if F.Stop_Btn /= null then
         F.Stop_Btn.Set_Sensitive (Stop_Enabled);
      end if;
      if F.Abort_Tool_Item /= null then
         F.Abort_Tool_Item.Set_Sensitive (Tool_Enabled);
      end if;
      if F.Abort_Tool_Message_Item /= null then
         F.Abort_Tool_Message_Item.Set_Sensitive (Tool_Enabled);
      end if;
      if F.Stop_Item /= null then
         F.Stop_Item.Set_Sensitive (Stop_Enabled);
      end if;
      if F.Pause_Item /= null then
         F.Pause_Item.Set_Sensitive (Pause_Enabled);
      end if;
      if F.Resume_Item /= null then
         F.Resume_Item.Set_Sensitive (Resume_Enabled);
      end if;
      if F.Clear_Item /= null then
         F.Clear_Item.Set_Sensitive (Clear_Enabled);
      end if;
   end Apply_Agent_Menu_Sensitivity;

   package Footer_Label_Callbacks is new Gtk.Handlers.Callback
     (Gtk.Label.Gtk_Label_Record);

   function Focused_Footer_Field (F : Instance) return Gtk.Label.Gtk_Label
   is
      Focus : constant Gtk.Widget.Gtk_Widget := F.Win.Get_Focus;
   begin
      for Field of F.Footer_Fields loop
         if Field /= null and then Gtk.Widget.Gtk_Widget (Field) = Focus then
            return Field;
         end if;
      end loop;
      return null;
   end Focused_Footer_Field;

   procedure On_Edit_Menu_Show
     (Self : access Gtk.Widget.Gtk_Widget_Record'Class)
   is
      pragma Unreferenced (Self);
      Prompt_Sel : Boolean;
      Conv_Sel   : Boolean;
      Footer_Sel : Boolean := False;
      Readout    : Boolean;
      Field      : Gtk.Label.Gtk_Label;
      Clip       : Gtk.Clipboard.Gtk_Clipboard;
   begin
      if Current_Frontend = null then
         return;
      end if;
      Prompt_Sel :=
        Current_Frontend.Prompt_Buf /= null
        and then Current_Frontend.Prompt_Buf.Get_Has_Selection;
      Conv_Sel := Current_Frontend.Stack.Has_Selection;
      Field := Focused_Footer_Field (Current_Frontend.all);
      Readout := Field /= null;
      if Field /= null then
         declare
            First, Last : Gint;
         begin
            Field.Get_Selection_Bounds (First, Last, Footer_Sel);
         end;
      end if;
      Clip := Gtk.Clipboard.Get;
      if Current_Frontend.Cut_Item /= null then
         Current_Frontend.Cut_Item.Set_Sensitive (not Readout and then Prompt_Sel);
      end if;
      if Current_Frontend.Copy_Item /= null then
         Current_Frontend.Copy_Item.Set_Sensitive
           ((if Readout then Footer_Sel else Prompt_Sel or else Conv_Sel));
      end if;
      if Current_Frontend.Paste_Item /= null then
         Current_Frontend.Paste_Item.Set_Sensitive
           (not Readout and then Clip.Wait_Is_Text_Available);
      end if;
      if Current_Frontend.Select_All_Item /= null then
         Current_Frontend.Select_All_Item.Set_Sensitive (True);
      end if;
      if Current_Frontend.Deselect_Item /= null then
         Current_Frontend.Deselect_Item.Set_Sensitive
           ((if Readout then Footer_Sel else Prompt_Sel or else Conv_Sel));
      end if;
   end On_Edit_Menu_Show;

   procedure Update_Search (F : in out Instance) is
      Count : Natural;
   begin
      if F.Search_Entry = null or else F.Search_Count = null then
         return;
      end if;
      Count := F.Stack.Set_Search_Query (F.Search_Entry.Get_Text);
      if F.Search_Entry.Get_Text'Length = 0 then
         F.Search_Count.Set_Text ("");
      elsif Count = 0 then
         F.Search_Count.Set_Text ("No matches");
      else
         F.Search_Count.Set_Text
           (Ada.Strings.Fixed.Trim
              (Natural'Image (Count), Ada.Strings.Both)
            & (if Count = 1 then " match" else " matches"));
      end if;
   end Update_Search;

   procedure Show_Search (F : in out Instance) is
   begin
      if F.Search_Row = null then
         return;
      end if;
      if not F.Search_Row.Get_Visible then
         F.Search_Previous_Focus := F.Win.Get_Focus;
      end if;
      F.Search_Row.Set_Visible (True);
      F.Stack.Set_Searching (True);
      F.Search_Entry.Grab_Focus;
      F.Search_Entry.Select_Region (0, -1);
      Update_Search (F);
   end Show_Search;

   procedure Hide_Search (F : in out Instance) is
      Previous_Focus : constant Gtk.Widget.Gtk_Widget :=
        F.Search_Previous_Focus;
   begin
      if F.Search_Row = null or else not F.Search_Row.Get_Visible then
         return;
      end if;
      F.Stack.Clear_Search;
      F.Search_Entry.Set_Text ("");
      F.Search_Count.Set_Text ("");
      F.Search_Row.Set_Visible (False);
      F.Stack.Set_Searching (False);
      if Previous_Focus /= null then
         Previous_Focus.Grab_Focus;
      elsif F.Prompt_View /= null then
         F.Prompt_View.Grab_Focus;
      end if;
      F.Search_Previous_Focus := null;
   end Hide_Search;

   procedure On_Find_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      if Current_Frontend /= null then
         Show_Search (Current_Frontend.all);
      end if;
   end On_Find_Activate;

   procedure On_Search_Changed
     (Self : access Gtk.Search_Entry.Gtk_Search_Entry_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      if Current_Frontend /= null then
         Update_Search (Current_Frontend.all);
      end if;
   end On_Search_Changed;

   procedure On_Search_Stop
     (Self : access Gtk.Search_Entry.Gtk_Search_Entry_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      if Current_Frontend /= null then
         Hide_Search (Current_Frontend.all);
      end if;
   end On_Search_Stop;

   procedure On_Search_Next
     (Self : access Gtk.Button.Gtk_Button_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      if Current_Frontend /= null then
         Update_Search (Current_Frontend.all);
         Current_Frontend.Stack.Search_Next;
      end if;
   end On_Search_Next;

   procedure On_Search_Previous
     (Self : access Gtk.Button.Gtk_Button_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      if Current_Frontend /= null then
         Update_Search (Current_Frontend.all);
         Current_Frontend.Stack.Search_Previous;
      end if;
   end On_Search_Previous;

   procedure On_Search_Close
     (Self : access Gtk.Button.Gtk_Button_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      if Current_Frontend /= null then
         Hide_Search (Current_Frontend.all);
      end if;
   end On_Search_Close;

   procedure On_Search_Next_Match
     (Self : access Gtk.Search_Entry.Gtk_Search_Entry_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      if Current_Frontend /= null then
         Update_Search (Current_Frontend.all);
         Current_Frontend.Stack.Search_Next;
      end if;
   end On_Search_Next_Match;

   procedure On_Search_Previous_Match
     (Self : access Gtk.Search_Entry.Gtk_Search_Entry_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      if Current_Frontend /= null then
         Update_Search (Current_Frontend.all);
         Current_Frontend.Stack.Search_Previous;
      end if;
   end On_Search_Previous_Match;

   procedure On_Cut_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      if Current_Frontend = null or else Current_Frontend.Prompt_Buf = null
      then
         return;
      end if;
      if Focused_Footer_Field (Current_Frontend.all) /= null
      then
         return;
      end if;
      if Current_Frontend.Prompt_Buf.Get_Has_Selection then
         Current_Frontend.Prompt_Buf.Cut_Clipboard (Gtk.Clipboard.Get, True);
      end if;
   end On_Cut_Activate;

   procedure On_Copy_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      if Current_Frontend = null then
         return;
      end if;
      declare
         Field : constant Gtk.Label.Gtk_Label :=
           Focused_Footer_Field (Current_Frontend.all);
      begin
         if Field /= null then
            Footer_Label_Callbacks.Emit_By_Name
              (Field, Gtk.Label.Signal_Copy_Clipboard);
            return;
         end if;
      end;
      if Current_Frontend.Prompt_View /= null
        and then Current_Frontend.Prompt_View.Has_Focus
      then
         if Current_Frontend.Prompt_Buf /= null
           and then Current_Frontend.Prompt_Buf.Get_Has_Selection
         then
            Current_Frontend.Prompt_Buf.Copy_Clipboard (Gtk.Clipboard.Get);
         end if;
         return;
      end if;
      Current_Frontend.Stack.Copy_Selection;
   end On_Copy_Activate;

   procedure On_Paste_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      if Current_Frontend = null or else Current_Frontend.Prompt_Buf = null
      then
         return;
      end if;
      if Focused_Footer_Field (Current_Frontend.all) /= null
      then
         return;
      end if;
      if Current_Frontend.Prompt_View /= null then
         Current_Frontend.Prompt_View.Grab_Focus;
      end if;
      Current_Frontend.Prompt_Buf.Paste_Clipboard (Gtk.Clipboard.Get);
   end On_Paste_Activate;

   procedure On_Select_All_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
      Start_Iter : Gtk.Text_Iter.Gtk_Text_Iter;
      End_Iter   : Gtk.Text_Iter.Gtk_Text_Iter;
   begin
      if Current_Frontend = null then
         return;
      end if;
      declare
         Field : constant Gtk.Label.Gtk_Label :=
           Focused_Footer_Field (Current_Frontend.all);
      begin
         if Field /= null then
            Field.Select_Region (0, -1);
            return;
         end if;
      end;
      if Current_Frontend.Prompt_View /= null
        and then Current_Frontend.Prompt_View.Has_Focus
        and then Current_Frontend.Prompt_Buf /= null
      then
         Current_Frontend.Prompt_Buf.Get_Start_Iter (Start_Iter);
         Current_Frontend.Prompt_Buf.Get_End_Iter (End_Iter);
         Current_Frontend.Prompt_Buf.Select_Range (Start_Iter, End_Iter);
         return;
      end if;
      Current_Frontend.Stack.Select_All;
   end On_Select_All_Activate;

   procedure On_Deselect_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
      Insert : Gtk.Text_Iter.Gtk_Text_Iter;
   begin
      if Current_Frontend = null then
         return;
      end if;
      declare
         Field : constant Gtk.Label.Gtk_Label :=
           Focused_Footer_Field (Current_Frontend.all);
      begin
         if Field /= null then
            declare
               Position : constant Gint := Get_Property
                 (Field, Gtk.Label.Cursor_Position_Property);
            begin
               Field.Select_Region (Position, Position);
            end;
            return;
         end if;
      end;
      if Current_Frontend.Prompt_View /= null
        and then Current_Frontend.Prompt_View.Has_Focus
        and then Current_Frontend.Prompt_Buf /= null
        and then Current_Frontend.Prompt_Buf.Get_Has_Selection
      then
         Current_Frontend.Prompt_Buf.Get_Iter_At_Mark
           (Insert, Current_Frontend.Prompt_Buf.Get_Insert);
         Current_Frontend.Prompt_Buf.Place_Cursor (Insert);
      elsif Current_Frontend.Stack.Has_Focus
        or else Current_Frontend.Stack.Has_Selection
      then
         Current_Frontend.Stack.Clear_Selection;
      end if;
   end On_Deselect_Activate;

   function On_Prompt_Button_Press
     (Self  : access Gtk.Widget.Gtk_Widget_Record'Class;
      Event : Gdk.Event.Gdk_Event_Button)
      return Boolean
   is
      pragma Unreferenced (Self);
      use Gtk.Enums;
      use Gtk.Selection_Data;
      use Gtk.Clipboard;
      Buffer_X : Glib.Gint;
      Buffer_Y : Glib.Gint;
      Iter     : aliased Gtk.Text_Iter.Gtk_Text_Iter;
   begin
      if Current_Frontend = null
        or else Event.The_Type /= Gdk.Event.Button_Press
        or else Glib.Gint (Event.Button) /= Gdk.Event.Button_Middle
      then
         return False;
      end if;

      Current_Frontend.Prompt_View.Window_To_Buffer_Coords
        (Text_Window_Widget,
         Glib.Gint (Event.X),
         Glib.Gint (Event.Y),
         Buffer_X,
         Buffer_Y);
      if Current_Frontend.Prompt_View.Get_Iter_At_Location
          (Iter'Access, Buffer_X, Buffer_Y)
      then
         Current_Frontend.Prompt_Buf.Place_Cursor (Iter);
         Current_Frontend.Prompt_Buf.Paste_Clipboard (Get (Selection_Primary));
         Current_Frontend.Prompt_View.Grab_Focus;
         return True;
      end if;
      return False;
   end On_Prompt_Button_Press;

   --  ── Signal handlers for conversation-scroll follow mode ───────────────

   --  Single control point for the auto-scroll preference; defined with
   --  the menu handlers below.
   procedure Set_Auto_Scroll (F : in out Instance; Enabled : Boolean);

   --  Called after GTK recomputes the text-view layout and updates the
   --  vadjustment upper bound.  The stack snaps to the bottom when follow
   --  mode permits it: the auto-scroll preference is on, no search is
   --  navigating, and no action-button press is in progress.  Suppressing
   --  snaps during a press keeps content motion from destroying the click
   --  gesture (PCR-162).
   procedure On_Stack_Adj_Changed
     (Self : access Gtk.Adjustment.Gtk_Adjustment_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      if Current_Frontend = null then
         return;
      end if;
      Current_Frontend.Stack.Scroll_To_End;
   end On_Stack_Adj_Changed;

   procedure Note_Viewport_Gesture (F : in out Instance) is
   begin
      F.Scroll_Gesture := True;
   end Note_Viewport_Gesture;

   --  Follow-mode bookkeeping for viewport motion.  A user gesture (wheel,
   --  touchpad, keyboard move) adopts the reached position: ending away
   --  from the bottom turns auto-scroll off so the view stops snapping
   --  while the user reads, and ending at the bottom turns it back on.
   --  Un-commanded motion away from the bottom (for example a scrollbar
   --  drag) also disengages auto-scroll, so the fold never moves under a
   --  reader or a click in progress; un-commanded motion that ends at the
   --  bottom (follow-mode snaps, clamping after shrink) leaves the
   --  preference alone.
   procedure On_Stack_Adj_Value_Changed
     (Self : access Gtk.Adjustment.Gtk_Adjustment_Record'Class)
   is
      pragma Unreferenced (Self);
      Adj       : Gtk.Adjustment.Gtk_Adjustment;
      At_Bottom : Boolean;
   begin
      if Current_Frontend = null then
         return;
      end if;
      Adj := Current_Frontend.Stack.Widget.Get_Vadjustment;
      At_Bottom :=
        Adj.Get_Value + Adj.Get_Page_Size >= Adj.Get_Upper - 0.5;
      if Current_Frontend.Scroll_Gesture then
         Current_Frontend.Scroll_Gesture := False;
         Set_Auto_Scroll (Current_Frontend.all, At_Bottom);
      elsif not At_Bottom then
         Set_Auto_Scroll (Current_Frontend.all, False);
      end if;
   end On_Stack_Adj_Value_Changed;

   procedure Prompt_Tool_Abort_Message
     (Tool_Id : String; Message : out Unbounded_String; Accepted : out Boolean)
   is
      Dialog   : Gtk.Dialog.Gtk_Dialog;
      Content  : Gtk.Box.Gtk_Box;
      Row      : Gtk.Box.Gtk_Box;
      Label    : Gtk.Label.Gtk_Label;
      Buffer   : Gtk.Text_Buffer.Gtk_Text_Buffer;
      View     : Gtk.Text_View.Gtk_Text_View;
      Scroll   : Gtk.Scrolled_Window.Gtk_Scrolled_Window;
      Button   : Gtk.Widget.Gtk_Widget;
      Response : Gtk.Dialog.Gtk_Response_Type;
      Start_It : Gtk.Text_Iter.Gtk_Text_Iter;
      End_It   : Gtk.Text_Iter.Gtk_Text_Iter;
      pragma Unreferenced (Tool_Id);
      use type Gtk.Dialog.Gtk_Response_Type;
   begin
      Message  := Null_Unbounded_String;
      Accepted := False;
      if Current_Frontend = null then
         return;
      end if;
      Gtk.Dialog.Gtk_New (Dialog);
      Dialog.Set_Title ("coyote : Prompt");
      Dialog.Set_Default_Size (560, 300);
      Dialog.Set_Transient_For (Current_Frontend.Win);
      Content := Dialog.Get_Content_Area;
      Gtk.Box.Gtk_New_Hbox (Row, Homogeneous => False, Spacing => 8);
      Gtk.Label.Gtk_New (Label, "Message:");
      Label.Set_Xalign (0.0);
      Row.Pack_Start (Label, False, False, 0);
      Content.Pack_Start (Row, False, False, 4);
      Gtk.Text_Buffer.Gtk_New (Buffer);
      Gtk.Text_View.Gtk_New (View, Buffer);
      View.Set_Wrap_Mode (Gtk.Enums.Wrap_Word_Char);
      View.Set_Size_Request (500, 140);
      Gtk.Scrolled_Window.Gtk_New (Scroll);
      Scroll.Set_Policy (Gtk.Enums.Policy_Never, Gtk.Enums.Policy_Automatic);
      Scroll.Add (View);
      Content.Pack_Start (Scroll, True, True, 4);
      Button :=
        Dialog.Add_Button ("_Abort With Message", Gtk.Dialog.Gtk_Response_OK);
      Button := Dialog.Add_Button ("_Cancel", Gtk.Dialog.Gtk_Response_Cancel);
      Button := Dialog.Add_Button ("_Help", Gtk.Dialog.Gtk_Response_Help);
      Dialog.Set_Default_Response (Gtk.Dialog.Gtk_Response_OK);
      Dialog.Show_All;
      View.Grab_Focus;
      Response := Dialog.Run;
      if Response = Gtk.Dialog.Gtk_Response_OK then
         Buffer.Get_Start_Iter (Start_It);
         Buffer.Get_End_Iter (End_It);
         Message  := To_Unbounded_String (Buffer.Get_Text (Start_It, End_It));
         Accepted :=
           Ada.Strings.Fixed.Trim (To_String (Message), Ada.Strings.Both)'
             Length
           > 0;
      end if;
      Dialog.Destroy;
   end Prompt_Tool_Abort_Message;

   procedure On_Abort_Tool_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      if Current_Frontend /= null then
         On_Native_Tool_Action
           (Coyote_GUI.Conversation_Stack.Selected_Tool_Id
              (Current_Frontend.Stack),
            Coyote_GUI.Abort_Tool,
            "");
      end if;
   end On_Abort_Tool_Activate;

   procedure On_Abort_Tool_Message_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
      Tool_Id  : Unbounded_String;
      Message  : Unbounded_String;
      Accepted : Boolean;
   begin
      if Current_Frontend = null then
         return;
      end if;
      Tool_Id :=
        To_Unbounded_String
          (Coyote_GUI.Conversation_Stack.Selected_Tool_Id
             (Current_Frontend.Stack));
      Prompt_Tool_Abort_Message (To_String (Tool_Id), Message, Accepted);
      if Accepted then
         On_Native_Tool_Action
           (To_String (Tool_Id),
            Coyote_GUI.Abort_With_Message,
            To_String (Message));
      end if;
   end On_Abort_Tool_Message_Activate;

   procedure On_Native_Tool_Action
     (Tool_Id : String; Action : Coyote_GUI.Tool_Action_Kind; Message : String)
   is
      Payload : constant GNATCOLL.JSON.JSON_Value :=
        GNATCOLL.JSON.Create_Object;
   begin
      if Current_Frontend = null then
         return;
      end if;
      if Action = Coyote_GUI.Abort_With_Message
        and then (Message'Length = 0 or else Message = "__PROMPT__")
      then
         declare
            Entered  : Unbounded_String;
            Accepted : Boolean;
         begin
            Prompt_Tool_Abort_Message (Tool_Id, Entered, Accepted);
            if not Accepted then
               return;
            end if;
            On_Native_Tool_Action
              (Tool_Id, Coyote_GUI.Abort_With_Message, To_String (Entered));
            return;
         end;
      elsif Action /= Coyote_GUI.Abort_Tool
        and then Action /= Coyote_GUI.Abort_With_Message
      then
         return;
      end if;
      Payload.Set_Field ("toolId", Tool_Id);
      Payload.Set_Field ("message", Message);
      if Selected_Is_Local then
         Current_Frontend.Agent_Sess.Request_Tool_Abort (Tool_Id, Message);
      else
         Send_Selected_RPC_Command
           (Coyote_App.Agent_RPC.Abort_Tool, GNATCOLL.JSON.Write (Payload));
      end if;
   end On_Native_Tool_Action;

   function Confirm_Canvas_Discard (F : in out Instance) return Boolean;

   procedure On_Native_Fork
     (UUID : String; Turn_N : Positive; Step_N : Natural)
   is
      Accepted : Boolean;
   begin
      if Current_Frontend = null then
         return;
      end if;

      if not Confirm_Canvas_Discard (Current_Frontend.all) then
         return;
      end if;
      Current_Frontend.PQ.Enqueue
        ((Kind            => Fork_Session,
          Target_Agent_Id => Current_Frontend.Root_Agent_Id,
          Source_UUID     => To_Unbounded_String (UUID),
          Fork_Turn       => Turn_N,
          Fork_Step       => Step_N,
          Target_Cwd      =>
            To_Unbounded_String (Ada.Directories.Current_Directory)),
         Accepted);

      if not Accepted then
         Current_Frontend.Canvas_Transition := False;
         Coyote_GUI.Canvas.Suspend (Current_Frontend.Canvas_Window, False);
         Current_Frontend.Append_Notice
           (Coyote_App.Frontend.Error,
            "Unable to fork session: the agent request queue is full.");
      end if;
   end On_Native_Fork;

   procedure Set_Root_Agent_Status (F : in out Instance; Status : String) is
   begin
      if F.Agents_Store /= null
        and then F.Agent_Root_Iter /= Gtk.Tree_Model.Null_Iter
      then
         Gtk.Tree_Store.Set (F.Agents_Store, F.Agent_Root_Iter, 1, Status);
      end if;
   end Set_Root_Agent_Status;

   procedure Set_Root_Agent_Label (F : in out Instance; Session_Id : String) is
   begin
      if F.Agents_Store /= null
        and then F.Agent_Root_Iter /= Gtk.Tree_Model.Null_Iter
      then
         Gtk.Tree_Store.Set
           (F.Agents_Store,
            F.Agent_Root_Iter,
            0,
            "main ["
            & Session_Id
              (Session_Id'First ..
                   Integer'Min (Session_Id'Last, Session_Id'First + 7))
            & "]");
      end if;
   end Set_Root_Agent_Label;

   procedure Set_Root_Registry_Status
     (F : in out Instance; Status : Coyote_App.Agent_Registry.Lifecycle_Status)
   is
      Changed : Boolean;
      pragma Unreferenced (Changed);
   begin
      Changed :=
        Coyote_App.Agent_Registry.Set_Status
          (R          => F.Agent_Registry,
           Runtime_Id =>
             Coyote_App.Agent_Registry.Create_Agent_Id
               (To_String (F.Root_Agent_Id)),
           Status     => Status);
   end Set_Root_Registry_Status;

   --  ── Apply_Update — called on the GTK main thread by Drain_Idle ────────

   procedure Apply_Update_Visible (F : in out Instance; U : Coyote_GUI.Update)
   is
      use Coyote_GUI;
   begin
      case U.Kind is
         when Begin_Request =>
            F.Stack.Begin_Request
              (Text => To_String (U.Text),
               Kind => Coyote_GUI.Request_Kind (U.R_Kind));
            for I in U.Images.First_Index .. U.Images.Last_Index loop
               F.Stack.Append_User_Image
                 (U.Images (I), I, Reveal_Recorded_Revision'Access);
            end loop;
            if F.Search_Row.Get_Visible then
               Update_Search (F);
            end if;

         when Complete_Request =>
            F.Stack.Complete_Request
              (Coyote_GUI.Completion_Status (U.C_Status), U.Occurred_At);
            F.Stop_Pending := False;
            if Is_Local_Agent (F, To_String (U.Runtime_Agent_Id)) then
               case U.C_Status is
                  when Coyote_GUI.Completed =>
                     Set_Root_Agent_Status (F, "ready");
                     Set_Root_Registry_Status
                       (F, Coyote_App.Agent_Registry.Ready);
                  when Coyote_GUI.Aborted =>
                     Set_Root_Agent_Status (F, "aborted");
                     Set_Root_Registry_Status
                       (F, Coyote_App.Agent_Registry.Aborted);
                  when Coyote_GUI.Failed =>
                     Set_Root_Agent_Status (F, "failed");
                     Set_Root_Registry_Status
                       (F, Coyote_App.Agent_Registry.Failed);
               end case;
            end if;

         when Append_Text =>
            F.Stack.Append_Text (To_String (U.Text));
            if F.Search_Row.Get_Visible then
               Update_Search (F);
            end if;

         when End_Text_Block =>
            F.Stack.End_Text_Block;

         when End_Response =>
            F.Stack.End_Response;

         when End_Step =>
            F.Stack.End_Step;

         when Begin_Thinking =>
            F.Stack.Begin_Thinking;

         when Append_Thinking =>
            F.Stack.Append_Thinking (To_String (U.Text));
            if F.Search_Row.Get_Visible then
               Update_Search (F);
            end if;

         when End_Thinking =>
            F.Stack.End_Thinking;

         when Begin_Tool =>
            F.Stack.Begin_Tool
              (Name             => To_String (U.Text),
               Args             => To_String (U.Text2),
               Session_Id       => To_String (U.Text3),
               Tool_Id          => To_String (U.Text4),
               Model            => To_String (U.Text5),
               Source_Directory => To_String (U.Text6),
               Session_Start    => To_String (U.Text7),
               Turn_Index       => Positive'Max (U.Tool_Turn, 1),
               Call_In_Turn     => Positive'Max (U.Tool_Call, 1),
               Initial_Status   => U.T_Status,
               At_Time          => U.Occurred_At);
            Apply_Agent_Menu_Sensitivity (F);

         when Set_Tool_Status =>
            F.Stack.Set_Tool_Status
              (Tool_Id => To_String (U.Text), Status => U.T_Status,
               At_Time => U.Occurred_At);
            Apply_Agent_Menu_Sensitivity (F);

         when End_Tool =>
            F.Stack.End_Tool
              (Tool_Id    => To_String (U.Text),
               Status     => U.T_Status,
               Result     => To_String (U.Text2),
               Media_Type => To_String (U.Text3),
               At_Time    => U.Occurred_At);
            Apply_Agent_Menu_Sensitivity (F);

         when Append_Notice =>
            F.Stack.Append_Notice
              (Kind => U.N_Kind, Text => To_String (U.Text));

         when Append_Turn_Footer =>
            F.Stack.Append_Turn_Footer
              (Text    => To_String (U.Text),
               Kind    => U.F_Kind,
               Summary => To_String (U.Text2),
               Data    => U.Turn_Summary);

         when Append_Action_Strip =>
            declare
               UUID_Str : constant String := To_String (U.Text2);
               Turn_Str : constant String := To_String (U.Text3);
               Step_Str : constant String := To_String (U.Text4);
               Turn_Val : Positive;
               Step_Val : Natural         := 0;
            begin
               if UUID_Str'Length > 0 and then Turn_Str'Length > 0 then
                  Turn_Val := Positive'Value (Turn_Str);
                  if Step_Str'Length > 0 then
                     Step_Val := Natural'Value (Step_Str);
                  end if;
                  F.Stack.Append_Fork_Action
                    (Label  => To_String (U.Text),
                     UUID   => UUID_Str,
                     Turn_N => Turn_Val,
                     Step_N => Step_Val);
               end if;
            end;

         when Set_Source_Directory =>
            F.Stack.Set_Source_Directory (To_String (U.Text));

         when Set_Status | Set_Status_Snapshot | Set_Context_Progress =>
            --  Live status is routed directly to its agent cache, not replayed.
            null;

         when Set_Subagent_Settings_Readout =>
            Set_Footer_Value
              (F.Footer_Fields (Subagent_Model), To_String (U.Text));
            Set_Footer_Value
              (F.Footer_Fields (Subagent_Thinking), To_String (U.Text2));

         when Set_Mode =>
            if Is_Local_Agent (F, To_String (U.Runtime_Agent_Id)) then
               F.Current_Mode :=
                 Coyote_App.Frontend.Run_Mode'Val
                   (Coyote_GUI.Run_Mode'Pos (U.Mode));
               case U.Mode is
                  when Coyote_GUI.Idle =>
                     F.Stop_Pending := False;
                     Set_Root_Agent_Status (F, "ready");
                     Set_Root_Registry_Status
                       (F, Coyote_App.Agent_Registry.Ready);
                  when Coyote_GUI.Running =>
                     Set_Root_Agent_Status (F, "running");
                     Set_Root_Registry_Status
                       (F, Coyote_App.Agent_Registry.Running);
                  when Coyote_GUI.Armed =>
                     Set_Root_Agent_Status (F, "pause requested");
                     Set_Root_Registry_Status
                       (F, Coyote_App.Agent_Registry.Running);
                  when Coyote_GUI.Paused =>
                     Set_Root_Agent_Status (F, "paused");
                     Set_Root_Registry_Status
                       (F, Coyote_App.Agent_Registry.Paused);
               end case;
               Apply_Agent_Menu_Sensitivity (F);
            end if;

         when Set_Stats =>
            Coyote_GUI.Session_Stats_Window.Update (F.Stats_Window, U.Stats);

         when Clear_Stats =>
            Coyote_GUI.Session_Stats_Window.Clear (F.Stats_Window);

         when Clear_Conversation =>
            F.Stack.Clear;
            Apply_Agent_Menu_Sensitivity (F);

         when Reset_Agents =>
            Cancel_Dictation (F);
            Reject_Steering_For (F, "", "The coordinator session changed.");
            Advance_Canvas_Binding (F);
            F.Canvas_Bound := False;
            F.Canvas_Session := Null_Unbounded_String;
            F.Attachments.Clear;
            F.Attachment_Pending := False;
            F.Attachment_Pending_Steering := False;
            F.Attachment_Rejected := False;
            F.Attachment_Text := Null_Unbounded_String;
            Update_Attachments (F);
            Coyote_GUI.Canvas.Reset (F.Canvas_Window);
            if F.Canvas_Transition then
               Coyote_GUI.Canvas.Suspend (F.Canvas_Window, True);
            end if;
            declare
               Registered : Boolean;
               pragma Unreferenced (Registered);
            begin
               F.RPC_Generation := U.RPC_Generation;
               F.Replaying := False;
               F.Histories.Clear;
               F.Agent_Statuses.Clear;
               F.Selected_Agent_Id := F.Root_Agent_Id;
               F.Current_Mode := Coyote_App.Frontend.Idle;
               F.Stack.Clear;
               F.Stack.Set_Source_Directory ("");
               Coyote_App.Agent_Registry.Clear (F.Agent_Registry);
               --  Clear invalidates every iter, including the cached root.
               F.Agent_Root_Iter := Gtk.Tree_Model.Null_Iter;
               F.Agents_Store.Clear;
               Registered := Coyote_App.Agent_Registry.Register_Root
                 (R => F.Agent_Registry,
                  Runtime_Id => Coyote_App.Agent_Registry.Create_Agent_Id
                    (To_String (F.Root_Agent_Id)),
                  Label => "main",
                  Status => Coyote_App.Agent_Registry.Ready);
               F.Agents_Store.Append
                 (F.Agent_Root_Iter, Gtk.Tree_Model.Null_Iter);
               F.Agents_Store.Set (F.Agent_Root_Iter, 0, "main");
               F.Agents_Store.Set (F.Agent_Root_Iter, 1, "ready");
               F.Agents_Store.Set
                 (F.Agent_Root_Iter, 2, To_String (F.Root_Agent_Id));
               F.Agents_View.Get_Selection.Select_Iter (F.Agent_Root_Iter);
               Show_Selected_Agent_Status (F);
               Apply_Agent_Menu_Sensitivity (F);
            end;

         when Canvas_Model =>
            F.Canvas_Model_OK := U.Enabled;

         when Canvas_Prompt_Result =>
            if F.Attachment_Pending and then U.Text = F.Canvas_Session
              and then U.Request_Id = F.Attachment_Serial
            then
               F.Attachment_Pending := False;
               F.Attachment_Pending_Steering := False;
               F.Attachment_Rejected := not U.Enabled;
               if U.Enabled then
                  F.Attachments.Clear;
                  F.Attachment_Text := Null_Unbounded_String;
               end if;
               Update_Attachments (F);
            end if;

         when Resume_Canvas =>
            F.Canvas_Transition := False;
            Coyote_GUI.Canvas.Suspend (F.Canvas_Window, False);

         when Set_Session_Identity =>
            --  History is replayed before bootstrap publishes its identity.
            --  Reset_Agents already retired any previous binding.
            if F.Canvas_Bound and then F.Canvas_Session /= U.Text then
               Stop_Dictation_For_Target_Change (F);
               Advance_Canvas_Binding (F);
            end if;
            F.Canvas_Bound := True;
            F.Canvas_Transition := False;
            F.Canvas_Item.Set_Sensitive (True);
            F.Canvas_Session := U.Text;
            Coyote_GUI.Canvas.Bind
              (F.Canvas_Window, To_String (U.Text2), To_String (U.Text),
               To_String (U.Text3),
               (if U.Enabled then F.Canvas_Publication'Unchecked_Access
                else null));
            if not U.Enabled then
               F.Canvas_Publication.Set
                 (To_String (U.Text), (others => Null_Unbounded_String));
            end if;
            F.Win.Set_Role ("coyote-session-" & To_String (U.Text));
            declare
               Updated : Boolean;
               Session : constant String := To_String (U.Text);
               pragma Unreferenced (Updated);
            begin
               Updated :=
                 Coyote_App.Agent_Registry.Set_Durable_Session_Id
                   (R          => F.Agent_Registry,
                    Runtime_Id =>
                      Coyote_App.Agent_Registry.Create_Agent_Id
                        (To_String (F.Root_Agent_Id)),
                    Session_Id => Session);
               Set_Root_Agent_Label (F, Session);
            end;

         when Set_Completion_Notifications =>
            F.Notifications_Enabled :=
              F.Notifications_Allowed and then U.Enabled;

         when Completion_Notification =>
            if Coyote_GUI.Notification_Policy.Should_Notify_Completion
                (Allowed       => F.Notifications_Allowed,
                 Enabled       => F.Notifications_Enabled,
                 Window_Active => F.Win.Is_Active)
            then
               if not Coyote_Notify.Show_Completion then
                  null;
               end if;
            end if;

         when Show_Detail =>
            Show_Text_Window
              (Current_Frontend.Win.all'Access,
               "coyote : Detail",
               To_String (U.Text) & ASCII.LF & To_String (U.Text2));

         when Model_Registry_Refreshed =>
            Coyote_GUI.Model_Picker.Update_Models (U.Models);

         when Rpc_Frame =>
            Apply_RPC_Frame (F, U);

         when Steering_Result =>
            Apply_Steering_Result
              (F, To_String (U.Runtime_Agent_Id), To_String (U.Text),
               To_String (U.Text2), To_String (U.Text3));

         when Shutdown =>
            Detach_Dictation (F);
            if not Coyote_GUI.Canvas.Flush (F.Canvas_Window) then
               Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error,
                                     "Unsaved Canvas changes at shutdown.");
            end if;
            Coyote_GUI.Canvas.Destroy (F.Canvas_Window);
            --  Finalize response handles while their GTK parent is alive.
            F.Stack.Clear;
            F.PQ.Shutdown;
            Gtk.Main.Main_Quit;
      end case;

   end Apply_Update_Visible;

   procedure Apply_Update (F : in out Instance; U : Coyote_GUI.Update) is
      Runtime_Id : constant String := To_String (U.Runtime_Agent_Id);
      Selected   : constant String := To_String (F.Selected_Agent_Id);
   begin
      --  A Stop click cancels the visible stream at once: trailing
      --  streamed fragments, block finalizers, and their queued step and
      --  status footers are dropped once the turn is known to have ended.
      --  The completion, notice, and mode updates that mark the end of the
      --  turn clear Stop_Pending and restore normal delivery. Only the
      --  local agent stream (tagged with the root runtime id) is
      --  suppressed; worker status mirrors keep their delivery.
      if F.Stop_Pending
        and then Runtime_Id = To_String (F.Root_Agent_Id)
        and then U.Kind in Coyote_GUI.Append_Text
                        | Coyote_GUI.End_Text_Block
                        | Coyote_GUI.End_Response
                        | Coyote_GUI.End_Step
                        | Coyote_GUI.Append_Thinking
                        | Coyote_GUI.End_Thinking
                        | Coyote_GUI.Set_Status
                        | Coyote_GUI.Set_Status_Snapshot
                        | Coyote_GUI.Set_Context_Progress
                        | Coyote_GUI.Append_Turn_Footer
                        | Coyote_GUI.Append_Action_Strip
      then
         if U.Kind not in Coyote_GUI.Set_Status
              | Coyote_GUI.Set_Status_Snapshot | Coyote_GUI.Set_Context_Progress
         then
            Retain_Update (F, U);
         end if;
      elsif U.Kind = Coyote_GUI.Rpc_Frame then
         Apply_RPC_Frame (F, U);
      elsif U.Kind in Coyote_GUI.Set_Status | Coyote_GUI.Set_Status_Snapshot then
         Set_Agent_Status
           (F, Runtime_Id, To_String (U.Text),
            Has_Snapshot => U.Kind = Coyote_GUI.Set_Status_Snapshot,
            Snapshot     => U.Snapshot);
      elsif U.Kind = Coyote_GUI.Set_Context_Progress then
         if Runtime_Id'Length > 0 then
            Set_Agent_Context (F, Runtime_Id, U.Context_Tokens, U.Context_Window);
         end if;
      elsif U.Kind in Coyote_GUI.Reset_Agents | Coyote_GUI.Set_Session_Identity
        | Coyote_GUI.Resume_Canvas | Coyote_GUI.Canvas_Model
        | Coyote_GUI.Canvas_Prompt_Result | Coyote_GUI.Steering_Result
        | Coyote_GUI.Set_Subagent_Settings_Readout | Coyote_GUI.Shutdown
      then
         --  Session boundaries and coordinator settings do not depend on
         --  agent selection and are not replayed with the conversation.
         Apply_Update_Visible (F, U);
      else
         Retain_Update (F, U);
         if U.Kind = Coyote_GUI.Set_Mode and then Is_Local_Agent (F, Runtime_Id)
         then
            Apply_Update_Visible (F, U);
         elsif Coyote_GUI.Notification_Policy.Should_Apply_Update
              (Runtime_Agent_Id  => Runtime_Id,
               Selected_Agent_Id => Selected,
               Is_Global         =>
                 U.Kind = Coyote_GUI.Model_Registry_Refreshed
                 or else U.Kind = Coyote_GUI.Completion_Notification)
         then
            Apply_Update_Visible (F, U);
         end if;
      end if;
   end Apply_Update;

   --  ── GLib idle drain callback ──────────────────────────────────────────

   --  Updates applied per idle callback.  Session-history replay and
   --  streaming floods enqueue thousands of updates; draining one per
   --  callback paid a full main-loop round trip (and scrolled the
   --  viewport) per update.  A bounded batch keeps the cost at a few
   --  dozen callbacks while still yielding to input and redraw between
   --  batches.
   Max_Batch : constant := 256;

   function Drain_Idle return Boolean is
      U           : Coyote_GUI.Update;
      Got         : Boolean;
      Keep_Active : Boolean;
      Budget      : Natural := Max_Batch;
   begin
      if Current_Frontend = null then
         return False;
      end if;
      loop
         Current_Frontend.Updates.Dequeue (U, Got);
         exit when not Got;
         Apply_Update (Current_Frontend.all, U);
         Budget := Budget - 1;
         exit when Budget = 0;
      end loop;
      --  One follow-mode snap per drained batch replaces the former
      --  per-update snap (long replays queued thousands of redundant
      --  viewport adjustment writes).
      Current_Frontend.Stack.Scroll_To_End;
      Current_Frontend.Updates.Idle_Done (Keep_Active);
      return Keep_Active;
   end Drain_Idle;

   --  ── Enqueue_Update — enqueue and schedule idle drain if needed ────────

   procedure Enqueue_Update (F : in out Instance; U : Coyote_GUI.Update) is
      Wake_Needed : Boolean;
      Idle_Id     : Glib.Main.G_Source_Id;
      pragma Unreferenced (Idle_Id);
      Tagged_Update : Coyote_GUI.Update := U;
   begin
      Tagged_Update.Runtime_Agent_Id := F.Root_Agent_Id;
      F.Updates.Enqueue (Tagged_Update, Wake_Needed);
      if Wake_Needed then
         Idle_Id := Glib.Main.Idle_Add (Drain_Idle'Access);
      end if;
   end Enqueue_Update;

   procedure Request_Shutdown (F : in out Instance) is
   begin
      Detach_Dictation (F);
      Coyote_Process_Control.Stop_Monitor;
      Stop_RPC_Service (F);
      F.Agent_Sess.Request_Abort;
      F.PQ.Shutdown;
      F.Updates.Stop;
   exception
      when others =>
         F.PQ.Shutdown;
         F.Updates.Stop;
   end Request_Shutdown;

   --  ── Signal handlers ───────────────────────────────────────────────────

   function Confirm_Canvas_Discard (F : in out Instance) return Boolean is
      use Gtk.Dialog;
      Dialog : Gtk_Dialog;
      Button : Gtk.Widget.Gtk_Widget;
      pragma Unreferenced (Button);
      Label  : Gtk.Label.Gtk_Label;
      Answer : Gtk_Response_Type;
   begin
      if F.Canvas_Transition then
         return False;
      end if;
      F.Canvas_Transition := True;
      Coyote_GUI.Canvas.Suspend (F.Canvas_Window, True);
      if Coyote_GUI.Canvas.Flush (F.Canvas_Window) and then F.Attachments.Is_Empty then
         return True;
      end if;
      Gtk.Dialog.Gtk_New (Dialog);
      Dialog.Set_Title ("coyote : Warning");
      Dialog.Set_Transient_For (F.Win);
      Dialog.Set_Modal (True);
      Gtk.Label.Gtk_New
        (Label, "Leave this Canvas session?" & ASCII.LF &
         "Unsent attachments or unsaved drawings may be lost.");
      Dialog.Get_Content_Area.Pack_Start (Label, False, False, 12);
      Button := Dialog.Add_Button ("_Discard", Gtk_Response_OK);
      Button := Dialog.Add_Button ("_Cancel", Gtk_Response_Cancel);
      Dialog.Set_Default_Response (Gtk_Response_Cancel);
      Dialog.Show_All;
      Answer := Dialog.Run;
      Dialog.Destroy;
      if Answer /= Gtk_Response_OK then
         F.Canvas_Transition := False;
         Coyote_GUI.Canvas.Suspend (F.Canvas_Window, False);
      end if;
      return Answer = Gtk_Response_OK;
   end Confirm_Canvas_Discard;

   function On_Window_Delete
     (Self  : access Gtk.Widget.Gtk_Widget_Record'Class;
      Event : Gdk.Event.Gdk_Event)
      return Boolean
   is
      pragma Unreferenced (Self, Event);
   begin
      if Current_Frontend /= null then
         Cancel_Dictation (Current_Frontend.all);
         if not Confirm_Canvas_Discard (Current_Frontend.all) then
            return True;
         end if;
         Coyote_GUI.Canvas.Destroy (Current_Frontend.Canvas_Window);
         Current_Frontend.Stack.Clear;
         Current_Frontend.Request_Shutdown;
      end if;
      Gtk.Main.Main_Quit;
      return False;
   end On_Window_Delete;

   procedure Submit_Steering
     (F : in out Instance; Text : String;
      Images : LLM.Types.User_Images.Vector;
      Local : Boolean; Handled : out Boolean)
   is
      use type LLM.Steering.Submission;
      Target : constant String := To_String (F.Selected_Agent_Id);
      Id     : constant String := Next_RPC_Request_Id;
      Result : LLM.Steering.Submission;
   begin
      Handled := True;
      for Delivery of F.Pending_Steering loop
         if Delivery.Revision = F.Prompt_Revision then
            Steering_Notice
              (F, Target, "This draft is still pending.", Coyote_GUI.Warning);
            return;
         end if;
      end loop;
      if Natural (F.Pending_Steering.Length) = LLM.Steering.Max_Depth then
         Steering_Notice
           (F, Target, "The steering queue is full; draft retained.",
            Coyote_GUI.Warning);
         return;
      end if;
      if Local then
         if F.Stop_Pending then
            Steering_Notice (F, Target, "The run is stopping; draft retained.",
                             Coyote_GUI.Warning);
            return;
         end if;
         F.Root_Steering.Submit
           ((Request_Id => To_Unbounded_String (Id),
             Text => To_Unbounded_String (Text),
             Images => Images), Result);
         if Result = LLM.Steering.Inactive then
            if not Images.Is_Empty
              or else (F.Current_Mode = Coyote_App.Frontend.Idle
                       and then not F.Stop_Pending)
            then
               Handled := False;
               return;
            end if;
            Steering_Notice
              (F, Target, LLM.Steering.Rejection_Reason (Result),
               Coyote_GUI.Warning);
            return;
         elsif Result /= LLM.Steering.Queued then
            Steering_Notice
              (F, Target, LLM.Steering.Rejection_Reason (Result),
               Coyote_GUI.Warning);
            return;
         end if;
      else
         if not Images.Is_Empty then
            Steering_Notice
              (F, Target,
               "Image steering requires the local agent; draft retained.",
               Coyote_GUI.Warning);
            return;
         end if;
         if not Coyote_App.Agent_Registry.Can_Control
           (F.Agent_Registry, Coyote_App.Agent_Registry.Create_Agent_Id (Target))
         then
            Steering_Notice
              (F, Target,
               "Selected subagent is no longer available; draft retained.",
               Coyote_GUI.Warning);
            return;
         end if;
         declare
            Data : constant GNATCOLL.JSON.JSON_Value := GNATCOLL.JSON.Create_Object;
         begin
            Data.Set_Field ("text", Text);
            Coyote_App.Agent_RPC.Service.Send_Command
              (F.RPC_Service, Target, Id, Coyote_App.Agent_RPC.Steer,
               GNATCOLL.JSON.Write (Data));
         exception
            when Coyote_App.Agent_RPC.Service.Service_Error =>
               Steering_Notice
                 (F, Target,
                  "Selected subagent is no longer available; draft retained.",
                  Coyote_GUI.Warning);
               return;
         end;
      end if;
      Stop_Dictation_For_Target_Change (F);
      --  Keep the draft until application. Receipts are dispatched on GTK.
      F.Pending_Steering.Append
        (Steering_Delivery'
           (Request_Id => To_Unbounded_String (Id),
            Target => F.Selected_Agent_Id,
            Draft => To_Unbounded_String (Text),
            Images => Images,
            Revision => F.Prompt_Revision));
      if not Images.Is_Empty then
         F.Attachment_Pending := True;
         F.Attachment_Pending_Steering := True;
         F.Attachment_Text := To_Unbounded_String (Text);
         Update_Attachments (F);
      end if;
      if Local then
         Apply_Steering_Result (F, Target, Id, "queued");
      end if;
   end Submit_Steering;

   procedure On_Send_Clicked (Self : access Gtk.Button.Gtk_Button_Record'Class)
   is
      pragma Unreferenced (Self);
      use Gtk.Text_Iter;
      SI, EI : Gtk_Text_Iter;
   begin
      if Current_Frontend = null then
         return;
      end if;
      Current_Frontend.Prompt_Buf.Get_Start_Iter (SI);
      Current_Frontend.Prompt_Buf.Get_End_Iter (EI);
      declare
         Text     : constant String :=
           Current_Frontend.Prompt_Buf.Get_Text (SI, EI);
         Accepted : Boolean;
         Handled  : Boolean;
      begin
         if not Current_Frontend.Attachments.Is_Empty then
            declare
               F : Instance renames Current_Frontend.all;
            begin
               if not Selected_Is_Local then
                  F.Append_Notice (Coyote_App.Frontend.Warning,
                    "Canvas images require the local agent; draft retained.");
                  return;
               elsif not F.Canvas_Model_OK or else F.Canvas_Transition
                 or else F.Attachment_Pending or else F.Attachment_Rejected
               then
                  F.Append_Notice (Coyote_App.Frontend.Warning,
                    "Image request retained: select a supported local model and restore any rejected draft.");
                  return;
               end if;
               Submit_Steering
                 (F, Text, F.Attachments, Local => True, Handled => Handled);
               if Handled then
                  return;
               end if;
               F.Attachment_Serial := F.Attachment_Serial + 1;
               F.PQ.Enqueue
                 ((Kind => Canvas_Prompt, Target_Agent_Id => F.Root_Agent_Id,
                   Canvas_Text => To_Unbounded_String (Text), Canvas_Session => F.Canvas_Session,
                   Request_Id => F.Attachment_Serial, Images => F.Attachments), Accepted);
               if Accepted then
                  Cancel_Dictation (F);
                  F.Attachment_Text := To_Unbounded_String (Text);
                  F.Attachment_Pending := True;
                  F.Attachment_Pending_Steering := False;
                  F.Prompt_Buf.Set_Text ("");
                  Update_Attachments (F);
               else
                  F.Append_Notice (Coyote_App.Frontend.Warning,
                    "Image prompt queue is full; complete draft retained.");
               end if;
               return;
            end;
         elsif Ada.Strings.Fixed.Trim (Text, Ada.Strings.Both)'Length = 0 then
            return;
         end if;
         Submit_Steering
           (Current_Frontend.all, Text, LLM.Types.User_Images.Empty_Vector,
            Selected_Is_Local, Handled);
         if Handled then
            return;
         end if;
         Current_Frontend.PQ.Enqueue
           ((User_Prompt,
             Target_Agent_Id => Current_Frontend.Selected_Agent_Id,
             Text            => To_Unbounded_String (Text)),
            Accepted);
         if Accepted then
            Cancel_Dictation (Current_Frontend.all);
            Current_Frontend.Prompt_Buf.Set_Text ("");
         else
            Current_Frontend.Append_Notice
              (Coyote_App.Frontend.Warning,
               "Input queue is full; prompt retained.");
         end if;
         Current_Frontend.Prompt_View.Grab_Focus;
      end;
   end On_Send_Clicked;

   function On_Prompt_Key_Press
     (Self  : access Gtk.Widget.Gtk_Widget_Record'Class;
      Event : Gdk.Event.Gdk_Event_Key)
      return Boolean
   is
      pragma Unreferenced (Self);
      use type Gdk.Types.Gdk_Key_Type;
      use type Gdk.Types.Gdk_Modifier_Type;
   begin
      if
        (Event.Keyval = Gdk.Types.Keysyms.GDK_Return
         or else Event.Keyval = Gdk.Types.Keysyms.GDK_KP_Enter)
        and then
          (Event.State and (Gdk.Types.Shift_Mask or Gdk.Types.Mod1_Mask)) = 0
      then
         On_Send_Clicked (null);
         return True;
      end if;
      return False;
   end On_Prompt_Key_Press;

   --  ── Menu item handlers ────────────────────────────────────────────────

   procedure On_New_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      if Current_Frontend /= null then
         Current_Frontend.PQ.Enqueue
           ((Kind            => New_Window,
             Target_Agent_Id => Current_Frontend.Root_Agent_Id));
      end if;
   end On_New_Activate;

   procedure On_New_Session_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
      Accepted : Boolean;
   begin
      if Current_Frontend /= null
        and then Confirm_Canvas_Discard (Current_Frontend.all)
      then
         Current_Frontend.PQ.Enqueue
           ((Kind            => New_Session,
             Target_Agent_Id => Current_Frontend.Root_Agent_Id), Accepted);
         if not Accepted then
            Current_Frontend.Canvas_Transition := False;
            Coyote_GUI.Canvas.Suspend (Current_Frontend.Canvas_Window, False);
         end if;
      end if;
   end On_New_Session_Activate;

   procedure On_Clear_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
      Accepted : Boolean;
   begin
      if Current_Frontend /= null then
         Current_Frontend.PQ.Enqueue
           ((Kind            => Clear,
             Target_Agent_Id => Current_Frontend.Root_Agent_Id),
            Accepted);
      end if;
   end On_Clear_Activate;

   procedure On_Send_Menu_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      On_Send_Clicked (null);
   end On_Send_Menu_Activate;

   procedure On_Quit_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      if Current_Frontend /= null then
         Cancel_Dictation (Current_Frontend.all);
         if not Confirm_Canvas_Discard (Current_Frontend.all) then
            return;
         end if;
         Coyote_GUI.Canvas.Destroy (Current_Frontend.Canvas_Window);
         Current_Frontend.Stack.Clear;
         Current_Frontend.Request_Shutdown;
      end if;
      Gtk.Main.Main_Quit;
   end On_Quit_Activate;

   --  ── Stop request ───────────────────────────────────────────────────────

   procedure Request_Stop (F : in out Instance) is
   begin
      if Selected_Is_Local then
         --  The click runs on the GTK task, so it can act on the visible
         --  conversation immediately: close the open thinking or text
         --  section, flush its decoder tail, end the step, and report the
         --  stopping state. Apply_Update suppresses trailing queued stream
         --  fragments while Stop_Pending is set. Agent_Abort_Request then
         --  aborts the HTTP stream; the queued completion and mode
         --  updates report the final state.
         if To_String (F.Selected_Agent_Id)
           = To_String (F.Root_Agent_Id)
         then
            F.Stop_Pending := True;
            F.Stack.End_Thinking;
            F.Stack.End_Step;
            Set_Agent_Status (F, To_String (F.Root_Agent_Id), "stopping");
            Set_Root_Agent_Status (F, "stopping");
            Set_Root_Registry_Status (F, Coyote_App.Agent_Registry.Running);
            Apply_Agent_Menu_Sensitivity (F);
         end if;
         F.Agent_Sess.Request_Abort;
      else
         Send_Selected_RPC_Command (Coyote_App.Agent_RPC.Stop);
      end if;
   end Request_Stop;

   procedure On_Stop_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      if Current_Frontend /= null then
         Request_Stop (Current_Frontend.all);
      end if;
   end On_Stop_Activate;

   procedure On_Stop_Btn_Clicked
     (Self : access Gtk.Button.Gtk_Button_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      if Current_Frontend /= null then
         Request_Stop (Current_Frontend.all);
      end if;
   end On_Stop_Btn_Clicked;

   procedure On_Pause_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      if Current_Frontend /= null then
         if Selected_Is_Local then
            Current_Frontend.PQ.Enqueue
              ((Kind            => Pause,
                Target_Agent_Id => Current_Frontend.Selected_Agent_Id));
         else
            Send_Selected_RPC_Command (Coyote_App.Agent_RPC.Pause);
         end if;
      end if;
   end On_Pause_Activate;

   procedure On_Resume_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      if Current_Frontend /= null then
         if Selected_Is_Local then
            Current_Frontend.PQ.Enqueue
              ((Kind            => Resume,
                Target_Agent_Id => Current_Frontend.Selected_Agent_Id));
         else
            Send_Selected_RPC_Command (Coyote_App.Agent_RPC.Resume);
         end if;
      end if;
   end On_Resume_Activate;

   procedure On_Compact_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      if Current_Frontend /= null then
         Current_Frontend.PQ.Enqueue
           ((Kind            => Compact,
             Target_Agent_Id => Current_Frontend.Root_Agent_Id));
      end if;
   end On_Compact_Activate;

   procedure On_Canvas_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      if Current_Frontend /= null then
         Coyote_GUI.Canvas.Show
           (Current_Frontend.Canvas_Window, Current_Frontend.Win.all'Access);
      end if;
   end On_Canvas_Activate;

   procedure On_Main_Destroy
     (Self : access Gtk.Widget.Gtk_Widget_Record'Class)
   is
      use type Gtk.Widget.Gtk_Widget;
   begin
      if Current_Frontend /= null and then
        Gtk.Widget.Gtk_Widget (Current_Frontend.Win) = Gtk.Widget.Gtk_Widget (Self)
      then
         Coyote_GUI.Canvas.Destroy (Current_Frontend.Canvas_Window);
         Detach_Dictation (Current_Frontend.all);
         Current_Frontend.Dictate_Btn := null;
         Current_Frontend.Footer_Zoom_Style := null;
      end if;
   end On_Main_Destroy;

   procedure On_Stats_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      if Current_Frontend /= null then
         if not Coyote_GUI.Session_Stats_Window.Is_Created
             (Current_Frontend.Stats_Window)
         then
            Coyote_GUI.Session_Stats_Window.Create
              (Current_Frontend.Stats_Window, Current_Frontend.Win.all'Access);
         end if;
         Coyote_GUI.Session_Stats_Window.Show (Current_Frontend.Stats_Window);
      end if;
   end On_Stats_Activate;

   procedure On_Use_Sandbox_Profile (Profile_Name : String) is
      Accepted : Boolean;
      Data     : GNATCOLL.JSON.JSON_Value;
   begin
      if Current_Frontend = null then
         return;
      end if;
      if Selected_Is_Local then
         Current_Frontend.PQ.Enqueue
           ((Kind            => Set_Sandbox,
             Target_Agent_Id => Current_Frontend.Selected_Agent_Id,
             Profile_Name    => To_Unbounded_String (Profile_Name)),
            Accepted);
         if not Accepted then
            Current_Frontend.Append_Notice
              (Coyote_App.Frontend.Warning,
               "The agent command queue is full.");
         end if;
      else
         Data := GNATCOLL.JSON.Create_Object;
         Data.Set_Field ("profile", Profile_Name);
         Send_Selected_RPC_Command
           (Coyote_App.Agent_RPC.Set_Sandbox, GNATCOLL.JSON.Write (Data));
      end if;
   end On_Use_Sandbox_Profile;

   procedure On_Sandbox_Profiles_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      if Current_Frontend /= null then
         Show_Sandbox_Profiles (Current_Frontend.all);
      end if;
   end On_Sandbox_Profiles_Activate;

   procedure On_Providers_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      if Current_Frontend /= null then
         Show_Providers (Current_Frontend.all);
      end if;
   end On_Providers_Activate;
   procedure On_Click_For_Help_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      if Current_Frontend /= null then
         Arm_Click_For_Help (Current_Frontend.all);
      end if;
   end On_Click_For_Help_Activate;

   procedure On_Overview_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      Open_Help_Topic ("overview");
   end On_Overview_Activate;

   procedure On_Keys_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      Open_Help_Topic ("keyboard-shortcuts");
   end On_Keys_Activate;

   procedure Build_Product_Information
     (Parent :     Gtk.Window.Gtk_Window;
      Dialog : out Gtk.Dialog.Gtk_Dialog;
      Image  : out Gtk.Image.Gtk_Image)
   is
      Label   : Gtk.Label.Gtk_Label;
      Btn     : Gtk.Widget.Gtk_Widget;
      Content : Gtk.Box.Gtk_Box;
   begin
      Gtk.Dialog.Gtk_New (Dialog);
      Dialog.Set_Title ("coyote : Product Information");
      Dialog.Set_Transient_For (Parent);
      Dialog.Set_Default_Size (420, 270);
      Btn := Dialog.Add_Button ("_OK", Gtk.Dialog.Gtk_Response_OK);
      Dialog.Set_Default_Response (Gtk.Dialog.Gtk_Response_OK);
      Content := Dialog.Get_Content_Area;
      Content.Set_Orientation (Gtk.Enums.Orientation_Vertical);
      Content.Set_Spacing (6);
      Gtk.Image.Gtk_New_From_Icon_Name
        (Image, "coyote", Gtk.Enums.Icon_Size_Dialog);
      Image.Set_Pixel_Size (96);
      Image.Set_Halign (Gtk.Widget.Align_Center);
      Content.Pack_Start (Image, False, False, 4);
      Gtk.Label.Gtk_New (Label, Coyote_Help.Product_Information_Text);
      Label.Set_Line_Wrap (True);
      Label.Set_Xalign (0.0);
      Label.Set_Margin_Start (12);
      Label.Set_Margin_End (12);
      Label.Set_Margin_Top (4);
      Label.Set_Margin_Bottom (10);
      Content.Pack_Start (Label, True, True, 0);
      Dialog.Show_All;
   end Build_Product_Information;

   procedure Show_Product_Information (Parent : Gtk.Window.Gtk_Window) is
      Dialog : Gtk.Dialog.Gtk_Dialog;
      Image  : Gtk.Image.Gtk_Image;
      Resp   : Gtk.Dialog.Gtk_Response_Type;
      pragma Unreferenced (Resp);
   begin
      Build_Product_Information (Parent, Dialog, Image);
      Resp := Dialog.Run;
      Dialog.Destroy;
   end Show_Product_Information;

   procedure On_Product_Information_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      if Current_Frontend /= null then
         Show_Product_Information (Current_Frontend.Win);
      end if;
   end On_Product_Information_Activate;

   procedure On_Index_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      Open_Help_Topic ("");
   end On_Index_Activate;

   procedure On_Send_Help_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      Open_Help_Topic ("send-prompt");
   end On_Send_Help_Activate;

   procedure On_Session_Help_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      Open_Help_Topic ("manage-sessions");
   end On_Session_Help_Activate;

   procedure On_Controls_Help_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      Open_Help_Topic ("agent-controls");
   end On_Controls_Help_Activate;

   --  ── Open Session dialog ───────────────────────────────────────────────

   procedure On_Open_Session_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
      use Gtk.Dialog;
      use Gtk.Tree_Store;
      use Gtk.Tree_Model;
      use Gtk.Tree_View;

      --  ↳  U+21B3 DOWNWARDS ARROW WITH TIP RIGHTWARDS (subagent)
      UC_Hook_R : constant String :=
        Character'Val (16#E2#) & Character'Val (16#86#)
        & Character'Val (16#B3#);

      --  ⎇  U+2387 ALTERNATIVE KEY SYMBOL (fork)
      UC_Fork_R : constant String :=
        Character'Val (16#E2#) & Character'Val (16#8E#)
        & Character'Val (16#87#);

      --  Column indices (Guint for GType_Array / Set_Tooltip_Column;
      --  cast to Gint at Store.Set / Add_Text_Column / Get_Value call sites).
      Col_Relation : constant Glib.Guint := 0;
      Col_Name    : constant Glib.Guint := 1;
      Col_Date    : constant Glib.Guint := 2;
      Col_Snippet : constant Glib.Guint := 3;
      Col_UUID    : constant Glib.Guint := 4;

      Sessions : Session_Lister.Session_Vectors.Vector;
      Store    : Gtk_Tree_Store;
      View     : Gtk_Tree_View;
      Scroll   : Gtk.Scrolled_Window.Gtk_Scrolled_Window;
      Content  : Gtk.Box.Gtk_Box;
      Dialog   : Gtk_Dialog;
      Resp     : Gtk_Response_Type;
      Sel      : Gtk.Tree_Selection.Gtk_Tree_Selection;
      Model    : Gtk_Tree_Model;
      Iter     : Gtk_Tree_Iter;
      Val      : Glib.Values.GValue;
      Dummy    : Glib.Gint;
      pragma Unreferenced (Dummy);
      Btn : Gtk.Widget.Gtk_Widget;
      pragma Unreferenced (Btn);

      --  ── Column helpers ──────────────────────────────────────────────
      procedure Add_Text_Column (Title : String; Col_Num : Glib.Guint) is
         Col      : Gtk.Tree_View_Column.Gtk_Tree_View_Column;
         Renderer : Gtk.Cell_Renderer_Text.Gtk_Cell_Renderer_Text;
      begin
         Gtk.Cell_Renderer_Text.Gtk_New (Renderer);
         Gtk.Tree_View_Column.Gtk_New (Col);
         Col.Set_Title (Title);
         Col.Pack_Start (Renderer, Expand => True);
         Col.Add_Attribute (Renderer, "text", Glib.Gint (Col_Num));
         Dummy := View.Append_Column (Col);
      end Add_Text_Column;

      --  ── Recursive tree population ────────────────────────────────────
      --  Mirrors the Render_Session logic in Coyote_App.Utils.Format_Session_List.
      --  Escape Pango markup special characters so raw text can be used
      --  as a tooltip string rendered by Set_Tooltip_Column.
      function Escape_Markup (S : String) return String is
         use Ada.Strings.Unbounded;
         Result : Unbounded_String;
      begin
         for C of S loop
            case C is
               when '&' =>
                  Append (Result, "&amp;");
               when '<' =>
                  Append (Result, "&lt;");
               when '>' =>
                  Append (Result, "&gt;");
               when others =>
                  Append (Result, C);
            end case;
         end loop;
         return To_String (Result);
      end Escape_Markup;

      procedure Render_Session
        (Info : Session_Lister.Session_Info; Parent : Gtk_Tree_Iter)
      is
         use Ada.Strings.Unbounded;
         Row        : Gtk_Tree_Iter;
         Relation_Text : constant String :=
           (if Ada.Strings.Unbounded.Length (Info.Parent_Id) = 0 then "Root"
            elsif Info.Is_Fork then UC_Fork_R & " Fork"
            else UC_Hook_R & " Subagent");
      begin
         Store.Append (Row, Parent);
         Store.Set (Row, Glib.Gint (Col_Relation), Relation_Text);
         Store.Set (Row, Glib.Gint (Col_Name), To_String (Info.Name));
         Store.Set (Row, Glib.Gint (Col_Date), To_String (Info.Date));
         Store.Set
           (Row,
            Glib.Gint (Col_Snippet),
            Escape_Markup (To_String (Info.Snippet)));
         Store.Set (Row, Glib.Gint (Col_UUID), To_String (Info.UUID));

         --  Recurse: attach direct children under this row.
         for Child of Sessions loop
            if To_String (Child.Parent_Id) = To_String (Info.UUID) then
               Render_Session (Child, Row);
            end if;
         end loop;
      end Render_Session;

      --  Return True when the session's parent UUID appears in Sessions.
      function Parent_In_List
        (Info : Session_Lister.Session_Info) return Boolean
      is
         use Ada.Strings.Unbounded;
      begin
         if Length (Info.Parent_Id) = 0 then
            return False;
         end if;

         for Other of Sessions loop
            if To_String (Other.UUID) = To_String (Info.Parent_Id) then
               return True;
            end if;
         end loop;

         return False;
      end Parent_In_List;

   begin
      if Current_Frontend = null then
         return;
      end if;

      Sessions :=
        Session_Lister.List_Sessions (Ada.Directories.Current_Directory);

      --  Build the tree store (Relation, Name, Date, Snippet, UUID).
      Gtk.Tree_Store.Gtk_New
        (Store,
         (Col_Relation => Glib.GType_String,
          Col_Name     => Glib.GType_String,
          Col_Date     => Glib.GType_String,
          Col_Snippet  => Glib.GType_String,
          Col_UUID     => Glib.GType_String));

      --  Populate: render roots; children are added recursively.
      for S of Sessions loop
         if not Parent_In_List (S) then
            Render_Session (S, Null_Iter);
         end if;
      end loop;

      Gtk.Tree_View.Gtk_New (View, +Store);
      View.On_Row_Activated (On_List_Row_Activated'Access);
      View.Set_Tooltip_Column (Glib.Gint (Col_Snippet));
      Add_Text_Column ("Relation", Col_Relation);
      Add_Text_Column ("Name", Col_Name);
      Add_Text_Column ("Date", Col_Date);
      Add_Text_Column ("Snippet", Col_Snippet);
      View.Expand_All;
      Sel  := View.Get_Selection;
      Iter := Get_Iter_First (+Store);
      if Iter /= Null_Iter then
         Sel.Select_Iter (Iter);
      end if;

      Gtk.Scrolled_Window.Gtk_New (Scroll);
      Scroll.Set_Policy
        (Gtk.Enums.Policy_Automatic, Gtk.Enums.Policy_Automatic);
      Scroll.Add (View);

      Gtk.Dialog.Gtk_New (Dialog);
      Dialog.Set_Title ("coyote : Open Session");
      Dialog.Set_Default_Size (660, 440);
      Dialog.Set_Transient_For (Current_Frontend.Win);
      Btn := Dialog.Add_Button ("_Open", Gtk_Response_OK);
      Btn := Dialog.Add_Button ("_Cancel", Gtk_Response_Cancel);
      Dialog.Set_Default_Response (Gtk_Response_OK);
      Active_List_Dialog := Dialog;

      Content := Dialog.Get_Content_Area;
      Content.Pack_Start (Scroll, Expand => True, Fill => True, Padding => 4);
      Dialog.Show_All;
      View.Grab_Focus;

      Resp := Dialog.Run;
      if Resp = Gtk_Response_OK then
         Sel := View.Get_Selection;
         Sel.Get_Selected (Model, Iter);
         if Iter /= Null_Iter then
            Gtk.Tree_Model.Get_Value (Model, Iter, Glib.Gint (Col_UUID), Val);
            declare
               UUID : constant String := Glib.Values.Get_String (Val);
               Accepted : Boolean;
            begin
               Glib.Values.Unset (Val);
               if UUID'Length > 0
                 and then Confirm_Canvas_Discard (Current_Frontend.all)
               then
                  Current_Frontend.PQ.Enqueue
                    ((Switch_Session,
                      Target_Agent_Id => Current_Frontend.Root_Agent_Id,
                      Session_UUID    => To_Unbounded_String (UUID)), Accepted);
                  if not Accepted then
                     Current_Frontend.Canvas_Transition := False;
                     Coyote_GUI.Canvas.Suspend
                       (Current_Frontend.Canvas_Window, False);
                  end if;
               end if;
            end;
         end if;
      end if;
      Active_List_Dialog := null;
      Dialog.Destroy;
   end On_Open_Session_Activate;
   --  ── Open Session dialog ───────────────────────────────────────────────

   --  ── Change Model dialog ──────────────────────────────────────────────

   procedure On_Model_Refresh_Requested is
   begin
      if Current_Frontend /= null then
         Coyote_App.Frontend.GUI.Request_Model_Refresh
           (Current_Frontend.all);
      end if;
   end On_Model_Refresh_Requested;

   procedure On_Change_Model_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
      Models         : constant LLM.Model_Registry.Model_Info_Vectors.Vector :=
        LLM.Model_Registry.Available_Models;
      Settings_Value : constant LLM.Settings.Settings                        :=
        LLM.Settings.Load_Settings;
      Result         : Coyote_GUI.Model_Picker.Selection_Result;
   begin
      if Current_Frontend = null then
         return;
      end if;
      declare
         F : Instance renames Current_Frontend.all;
         Position : constant Agent_Status_Vectors.Extended_Index :=
           Agent_Status_Index (F, To_String (F.Root_Agent_Id));
         Snapshot : constant Coyote_GUI.Status_Snapshot :=
           (if Position = Agent_Status_Vectors.No_Index then (others => <>)
            else F.Agent_Statuses.Element (Position).Snapshot);
      begin
         Result :=
           Coyote_GUI.Model_Picker.Choose
             (Parent           => F.Win,
              Models           => Models,
              Price_Display    => Settings_Value.Price_Display,
              Initial_Spec     => To_String (Snapshot.Current_Model),
              Initial_Thinking => To_String (Snapshot.Thinking),
              Refresh          => On_Model_Refresh_Requested'Access);
         if Result.Status = Coyote_GUI.Model_Picker.Selected then
            declare
               Accepted : Boolean;
               Deferred : constant Boolean :=
                 F.Current_Mode /= Coyote_App.Frontend.Idle;
            begin
               F.PQ.Enqueue
                 ((Kind            => Set_Model,
                   Target_Agent_Id => F.Root_Agent_Id,
                   Model_Spec      => Result.Model_Spec,
                   Level           => LLM.Agent.Thinking_From_String
                     (To_String (Result.Thinking))),
                  Accepted);
               if not Accepted then
                  F.Append_Notice
                    (Coyote_App.Frontend.Warning,
                     "Model change was not queued because the input "
                     & "queue is full.");
               elsif Deferred then
                  F.Append_Notice
                    (Coyote_App.Frontend.Info,
                     "Model change queued; it applies after the current "
                     & "turn: " & To_String (Result.Model_Spec));
               end if;
            end;
         end if;
      end;
   end On_Change_Model_Activate;

   procedure On_Change_Subagent_Model_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
      Models         : constant LLM.Model_Registry.Model_Info_Vectors.Vector :=
        LLM.Model_Registry.Available_Models;
      Settings_Value : constant LLM.Settings.Settings                        :=
        LLM.Settings.Load_Settings;
      Result         : Coyote_GUI.Model_Picker.Selection_Result;
   begin
      if Current_Frontend = null then
         return;
      end if;
      --  Coordinator-wide policy: always targets the root agent, not
      --  the selected virtual child.
      Result :=
        Coyote_GUI.Model_Picker.Choose
          (Parent        => Current_Frontend.Win,
           Models        => Models,
           Price_Display => Settings_Value.Price_Display,
           Initial_Spec  => Coyote_App.Subagent_Model_Override_State.Current,
           Allow_Default => True,
           Refresh       => On_Model_Refresh_Requested'Access,
           Initial_Thinking =>
             Coyote_App.Subagent_Model_Override_State.Current_Thinking,
           Allow_Default_Thinking => True);
      if Result.Status /= Coyote_GUI.Model_Picker.Cancelled then
         Current_Frontend.PQ.Enqueue
           ((Kind              => Set_Subagent_Model,
             Target_Agent_Id   => Current_Frontend.Root_Agent_Id,
             Override_Spec     =>
               (if Result.Status = Coyote_GUI.Model_Picker.Selected
                then Result.Model_Spec else Null_Unbounded_String),
             Override_Thinking => Result.Thinking));
      end if;
   end On_Change_Subagent_Model_Activate;

   --  ── Sandbox Profile dialog ────────────────────────────────────────────

   procedure On_Sandbox_Profile_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
      use Gtk.Dialog;
      use Gtk.List_Store;
      use Gtk.Tree_Model;
      use Gtk.Tree_View;

      Profiles : constant LLM.Tools.Sandbox.String_Vectors.Vector :=
        LLM.Tools.Sandbox.Available_Profiles;
      Store    : Gtk_List_Store;
      View     : Gtk_Tree_View;
      Scroll   : Gtk.Scrolled_Window.Gtk_Scrolled_Window;
      Content  : Gtk.Box.Gtk_Box;
      Dialog   : Gtk_Dialog;
      Resp     : Gtk_Response_Type;
      Sel      : Gtk.Tree_Selection.Gtk_Tree_Selection;
      Tmodel   : Gtk_Tree_Model;
      Iter     : Gtk_Tree_Iter;
      Val      : Glib.Values.GValue;
      Dummy    : Glib.Gint;
      pragma Unreferenced (Dummy);
      Btn : Gtk.Widget.Gtk_Widget;
      pragma Unreferenced (Btn);
   begin
      if Current_Frontend = null then
         return;
      end if;

      Gtk.List_Store.Gtk_New (Store, (0 => Glib.GType_String));

      --  "None" row first.
      Store.Append (Iter);
      Store.Set (Iter, 0, "None (no sandbox)");

      for P of Profiles loop
         Store.Append (Iter);
         Store.Set (Iter, 0, P);
      end loop;

      Gtk.Tree_View.Gtk_New (View, +Store);
      View.On_Row_Activated (On_List_Row_Activated'Access);
      View.Set_Enable_Search (True);
      View.Set_Search_Column (0);
      declare
         Col      : Gtk.Tree_View_Column.Gtk_Tree_View_Column;
         Renderer : Gtk.Cell_Renderer_Text.Gtk_Cell_Renderer_Text;
      begin
         Gtk.Cell_Renderer_Text.Gtk_New (Renderer);
         Gtk.Tree_View_Column.Gtk_New (Col);
         Col.Set_Title ("Profile");
         Col.Pack_Start (Renderer, Expand => True);
         Col.Add_Attribute (Renderer, "text", 0);
         Dummy := View.Append_Column (Col);
      end;

      Gtk.Scrolled_Window.Gtk_New (Scroll);
      Scroll.Set_Policy
        (Gtk.Enums.Policy_Automatic, Gtk.Enums.Policy_Automatic);
      Scroll.Add (View);

      Gtk.Dialog.Gtk_New (Dialog);
      Dialog.Set_Title ("coyote : Select Sandbox Profile");
      Dialog.Set_Default_Size (400, 300);
      Dialog.Set_Transient_For (Current_Frontend.Win);
      Btn := Dialog.Add_Button ("_Select", Gtk_Response_OK);
      Btn := Dialog.Add_Button ("_Cancel", Gtk_Response_Cancel);
      Dialog.Set_Default_Response (Gtk_Response_OK);
      Active_List_Dialog := Dialog;
      Sel                := View.Get_Selection;
      Iter               := Get_Iter_First (+Store);
      if Iter /= Null_Iter then
         Sel.Select_Iter (Iter);
      end if;

      Content := Dialog.Get_Content_Area;
      Content.Pack_Start (Scroll, Expand => True, Fill => True, Padding => 4);
      Dialog.Show_All;
      View.Grab_Focus;

      Resp := Dialog.Run;
      if Resp = Gtk_Response_OK then
         Sel := View.Get_Selection;
         Sel.Get_Selected (Tmodel, Iter);
         if Iter /= Null_Iter then
            Gtk.Tree_Model.Get_Value (Tmodel, Iter, 0, Val);
            declare
               use Ada.Strings.Unbounded;
               Name : constant String := Glib.Values.Get_String (Val);
            begin
               Glib.Values.Unset (Val);
               Current_Frontend.PQ.Enqueue
                 ((Set_Sandbox,
                   Target_Agent_Id => Current_Frontend.Root_Agent_Id,
                   Profile_Name    =>
                     To_Unbounded_String
                       (if Name = "None (no sandbox)" then "" else Name)));
            end;
         end if;
      end if;
      Active_List_Dialog := null;
      Dialog.Destroy;
   end On_Sandbox_Profile_Activate;

   --  ── Preferences model picker callbacks ──────────────────────────────

   type Preferences_Model_State is record
      Dialog              : Gtk.Dialog.Gtk_Dialog                 := null;
      Models              : LLM.Model_Registry.Model_Info_Vectors.Vector;
      Price_Display_Combo : Gtk.Combo_Box_Text.Gtk_Combo_Box_Text := null;
      Primary_Spec        : Unbounded_String;
      Subagent_Spec       : Unbounded_String;
      Primary_Thinking    : Unbounded_String;
      Subagent_Thinking   : Unbounded_String;
      Primary_Button      : Gtk.Button.Gtk_Button                 := null;
      Subagent_Button     : Gtk.Button.Gtk_Button                 := null;
   end record;

   Preferences_Models : aliased Preferences_Model_State;

   function Model_Spec (Model : LLM.Model_Registry.Model_Info) return String is
   begin
      return To_String (Model.Provider) & "/" & To_String (Model.Model_Id);
   end Model_Spec;

   function Has_Model
     (Models : LLM.Model_Registry.Model_Info_Vectors.Vector;
      Spec   : String)
      return Boolean
   is
   begin
      for Model of Models loop
         if Model_Spec (Model) = Spec then
            return True;
         end if;
      end loop;
      return False;
   end Has_Model;

   function First_Model_Spec
     (Models : LLM.Model_Registry.Model_Info_Vectors.Vector)
      return Unbounded_String
   is
   begin
      if Models.Is_Empty then
         return Null_Unbounded_String;
      end if;
      return To_Unbounded_String (Model_Spec (Models.First_Element));
   end First_Model_Spec;

   function Model_Button_Text
     (Spec : Unbounded_String; Thinking : Unbounded_String;
      Allow_Default : Boolean := False) return String
   is
      Model_Text : constant String :=
        (if Length (Spec) > 0 then To_String (Spec)
         elsif Allow_Default then "Use default model"
         else "(no model available)");
      Level : constant String :=
        (if Allow_Default and then Length (Thinking) = 0 then "inherit"
         else LLM.Agent.Thinking_Image
           (LLM.Agent.Thinking_From_String (To_String (Thinking))));
   begin
      return Model_Text & " (thinking: " & Level & ")";
   end Model_Button_Text;

   procedure On_Models_Updated
     (Models : LLM.Model_Registry.Model_Info_Vectors.Vector)
   is
   begin
      --  Catalogue refresh is not a selection; keep both drafts intact.
      Preferences_Models.Models := Models;
   end On_Models_Updated;

   procedure On_Default_Model_Clicked
     (Button : access Gtk.Button.Gtk_Button_Record'Class)
   is
      Result : Coyote_GUI.Model_Picker.Selection_Result;
   begin
      if Preferences_Models.Dialog = null then
         return;
      end if;
      Result :=
        Coyote_GUI.Model_Picker.Choose
          (Parent        => Preferences_Models.Dialog,
           Models        => Preferences_Models.Models,
           Price_Display =>
             LLM.Settings.Price_Display_Mode'Val
               (Preferences_Models.Price_Display_Combo.Get_Active),
           Initial_Spec  => To_String (Preferences_Models.Primary_Spec),
           Refresh       => On_Model_Refresh_Requested'Access,
           Models_Updated => On_Models_Updated'Access,
           Initial_Thinking => To_String (Preferences_Models.Primary_Thinking));
      if Result.Status = Coyote_GUI.Model_Picker.Selected then
         Preferences_Models.Primary_Spec := Result.Model_Spec;
         Preferences_Models.Primary_Thinking := Result.Thinking;
         Button.Set_Label
           (Model_Button_Text
                 (Preferences_Models.Primary_Spec,
                  Preferences_Models.Primary_Thinking));
      end if;
   end On_Default_Model_Clicked;

   procedure On_Default_Subagent_Model_Clicked
     (Button : access Gtk.Button.Gtk_Button_Record'Class)
   is
      Result : Coyote_GUI.Model_Picker.Selection_Result;
   begin
      if Preferences_Models.Dialog = null then
         return;
      end if;
      Result :=
        Coyote_GUI.Model_Picker.Choose
          (Parent        => Preferences_Models.Dialog,
           Models        => Preferences_Models.Models,
           Price_Display =>
             LLM.Settings.Price_Display_Mode'Val
               (Preferences_Models.Price_Display_Combo.Get_Active),
           Initial_Spec  => To_String (Preferences_Models.Subagent_Spec),
           Allow_Default => True,
           Refresh       => On_Model_Refresh_Requested'Access,
           Models_Updated => On_Models_Updated'Access,
           Initial_Thinking => To_String (Preferences_Models.Subagent_Thinking),
           Allow_Default_Thinking => True);
      if Result.Status /= Coyote_GUI.Model_Picker.Cancelled then
         Preferences_Models.Subagent_Spec :=
           (if Result.Status = Coyote_GUI.Model_Picker.Selected
            then Result.Model_Spec else Null_Unbounded_String);
         Preferences_Models.Subagent_Thinking := Result.Thinking;
         Button.Set_Label
           (Model_Button_Text
              (Preferences_Models.Subagent_Spec,
               Preferences_Models.Subagent_Thinking,
               Allow_Default => True));
      end if;
   end On_Default_Subagent_Model_Clicked;

   --  ── Persistent GUI preferences ───────────────────────────────────────

   type Skill_Path_Editor_State is record
      List   : Gtk.List_Box.Gtk_List_Box := null;
      Paths  : LLM.Settings.String_Vectors.Vector;
      Dialog : Gtk.Dialog.Gtk_Dialog     := null;
      Up     : Gtk.Button.Gtk_Button     := null;
      Down   : Gtk.Button.Gtk_Button     := null;
      Remove : Gtk.Button.Gtk_Button     := null;
   end record;

   Skill_Editor : aliased Skill_Path_Editor_State;

   procedure Refresh_Skill_Path_List is
      use Gtk.List_Box;
      use Gtk.List_Box_Row;
      use Gtk.Label;
      Selected : Glib.Gint := -1;
   begin
      if Skill_Editor.List = null then
         return;
      end if;
      declare
         Row : constant Gtk_List_Box_Row := Skill_Editor.List.Get_Selected_Row;
      begin
         if Row /= null then
            Selected := Row.Get_Index;
         end if;
      end;

      declare
         Row : Gtk_List_Box_Row;
      begin
         loop
            Row := Skill_Editor.List.Get_Row_At_Index (0);
            exit when Row = null;
            Skill_Editor.List.Remove (Row);
         end loop;
      end;

      for Path of Skill_Editor.Paths loop
         declare
            Row : Gtk_List_Box_Row;
            Lbl : Gtk.Label.Gtk_Label;
         begin
            Gtk.List_Box_Row.Gtk_New (Row);
            Gtk.Label.Gtk_New (Lbl, Path);
            Lbl.Set_Halign (Gtk.Widget.Align_Start);
            Row.Add (Lbl);
            Skill_Editor.List.Add (Row);
            Row.Show_All;
         end;
      end loop;

      if Selected >= 0
        and then Selected < Glib.Gint (Skill_Editor.Paths.Length)
      then
         Skill_Editor.List.Select_Row
           (Skill_Editor.List.Get_Row_At_Index (Selected));
      end if;
   end Refresh_Skill_Path_List;

   procedure Update_Skill_Path_Button_State is
      Row   : Gtk.List_Box_Row.Gtk_List_Box_Row;
      Index : Integer := -1;
   begin
      if Skill_Editor.List = null then
         return;
      end if;
      Row := Skill_Editor.List.Get_Selected_Row;
      if Row /= null then
         Index := Integer (Row.Get_Index);
      end if;
      if Skill_Editor.Up /= null then
         Skill_Editor.Up.Set_Sensitive (Index > 0);
      end if;
      if Skill_Editor.Down /= null then
         Skill_Editor.Down.Set_Sensitive
           (Index >= 0
            and then Index < Integer (Skill_Editor.Paths.Length) - 1);
      end if;
      if Skill_Editor.Remove /= null then
         Skill_Editor.Remove.Set_Sensitive (Index >= 0);
      end if;
   end Update_Skill_Path_Button_State;

   procedure On_Skill_Path_Selected
     (List : access Gtk.List_Box.Gtk_List_Box_Record'Class;
      Row  : not null access Gtk.List_Box_Row.Gtk_List_Box_Row_Record'Class)
   is
      pragma Unreferenced (List, Row);
   begin
      Update_Skill_Path_Button_State;
   end On_Skill_Path_Selected;

   procedure On_Add_Skill_Path_Clicked
     (Button : access Gtk.Button.Gtk_Button_Record'Class)
   is
      pragma Unreferenced (Button);
      use Gtk.File_Chooser_Dialog;
      use Gtk.File_Chooser;
      Dialog   : Gtk_File_Chooser_Dialog;
      Response : Gtk.Dialog.Gtk_Response_Type;
      Dummy    : Gtk.Widget.Gtk_Widget;
      pragma Unreferenced (Dummy);
   begin
      Gtk.File_Chooser_Dialog.Gtk_New
        (Dialog,
         Title  => "Add Skill Directory",
         Parent => Skill_Editor.Dialog,
         Action => Gtk.File_Chooser.Action_Select_Folder);
      Dummy :=
        Gtk.Dialog.Gtk_Dialog (Dialog).Add_Button
          ("_Add", Gtk.Dialog.Gtk_Response_OK);
      Dummy :=
        Gtk.Dialog.Gtk_Dialog (Dialog).Add_Button
          ("_Cancel", Gtk.Dialog.Gtk_Response_Cancel);
      Dialog.Show_All;
      Response := Gtk.Dialog.Gtk_Dialog (Dialog).Run;
      if Response = Gtk.Dialog.Gtk_Response_OK then
         declare
            Path         : constant String := Dialog.Get_Filename;
            Is_Duplicate : Boolean         := False;
         begin
            for Existing of Skill_Editor.Paths loop
               if Existing = Path then
                  Is_Duplicate := True;
               end if;
            end loop;
            if Path'Length > 0 and then not Is_Duplicate then
               Skill_Editor.Paths.Append (Path);
               Refresh_Skill_Path_List;
               Skill_Editor.List.Select_Row
                 (Skill_Editor.List.Get_Row_At_Index
                    (Glib.Gint (Natural (Skill_Editor.Paths.Length) - 1)));
               Update_Skill_Path_Button_State;
            end if;
         end;
      end if;
      Dialog.Destroy;
   end On_Add_Skill_Path_Clicked;

   procedure On_Remove_Skill_Path_Clicked
     (Button : access Gtk.Button.Gtk_Button_Record'Class)
   is
      pragma Unreferenced (Button);
      Row   : Gtk.List_Box_Row.Gtk_List_Box_Row;
      Index : Integer;
   begin
      Row := Skill_Editor.List.Get_Selected_Row;
      if Row = null then
         return;
      end if;
      Index := Integer (Row.Get_Index);
      Skill_Editor.Paths.Delete (Positive (Index + 1));
      Refresh_Skill_Path_List;
      Update_Skill_Path_Button_State;
   end On_Remove_Skill_Path_Clicked;

   procedure Move_Skill_Path (Offset : Integer) is
      Row   : Gtk.List_Box_Row.Gtk_List_Box_Row;
      Index : Integer;
      Other : Unbounded_String;
   begin
      Row := Skill_Editor.List.Get_Selected_Row;
      if Row = null then
         return;
      end if;
      Index := Integer (Row.Get_Index);
      if Index + Offset < 0
        or else Index + Offset >= Integer (Skill_Editor.Paths.Length)
      then
         return;
      end if;
      Other :=
        To_Unbounded_String
          (Skill_Editor.Paths.Element (Positive (Index + Offset + 1)));
      Skill_Editor.Paths.Replace_Element
        (Positive (Index + Offset + 1),
         Skill_Editor.Paths.Element (Positive (Index + 1)));
      Skill_Editor.Paths.Replace_Element
        (Positive (Index + 1), To_String (Other));
      Refresh_Skill_Path_List;
      Skill_Editor.List.Select_Row
        (Skill_Editor.List.Get_Row_At_Index (Glib.Gint (Index + Offset)));
      Update_Skill_Path_Button_State;
   end Move_Skill_Path;

   procedure On_Move_Skill_Path_Up_Clicked
     (Button : access Gtk.Button.Gtk_Button_Record'Class)
   is
      pragma Unreferenced (Button);
   begin
      Move_Skill_Path (-1);
   end On_Move_Skill_Path_Up_Clicked;

   procedure On_Move_Skill_Path_Down_Clicked
     (Button : access Gtk.Button.Gtk_Button_Record'Class)
   is
      pragma Unreferenced (Button);
   begin
      Move_Skill_Path (1);
   end On_Move_Skill_Path_Down_Clicked;

   procedure On_Preferences_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
      Settings_Value        : constant LLM.Settings.Settings :=
        LLM.Settings.Load_Settings;
      Models : constant LLM.Model_Registry.Model_Info_Vectors.Vector :=
        LLM.Model_Registry.Available_Models;
      Profiles : constant LLM.Tools.Sandbox.String_Vectors.Vector      :=
        LLM.Tools.Sandbox.Available_Profiles;
      Dialog                : Gtk.Dialog.Gtk_Dialog := null;
      Content               : Gtk.Box.Gtk_Box;
      Form                  : Gtk.Box.Gtk_Box;
      Sandbox_C             : Gtk.Combo_Box_Text.Gtk_Combo_Box_Text;
      Price_Display_C       : Gtk.Combo_Box_Text.Gtk_Combo_Box_Text;
      Recursion_C           : Gtk.Spin_Button.Gtk_Spin_Button;
      Grace_C               : Gtk.Spin_Button.Gtk_Spin_Button;
      Low_Speed_Time_C      : Gtk.Spin_Button.Gtk_Spin_Button;
      Notification_C        : Gtk.Check_Button.Gtk_Check_Button;
      Auto_Compaction_C     : Gtk.Check_Button.Gtk_Check_Button;
      Compaction_Threshold_C : Gtk.Spin_Button.Gtk_Spin_Button;
      Skill_Paths_Scroll    : Gtk.Scrolled_Window.Gtk_Scrolled_Window;
      Resp                  : Gtk.Dialog.Gtk_Response_Type;
      Btn                   : Gtk.Widget.Gtk_Widget;
      Mnemonic_Context      : Coyote_GUI.Mnemonics.Registry;
      Sandbox_Index         : Glib.Gint := 0;
      Target_Model          : constant String :=
        To_String (Settings_Value.Default_Provider) & "/"
        & To_String (Settings_Value.Default_Model);
      Target_Subagent_Model : constant String :=
        (if
           Length (Settings_Value.Default_Subagent_Provider) > 0
           and then Length (Settings_Value.Default_Subagent_Model) > 0
         then
           To_String (Settings_Value.Default_Subagent_Provider) & "/"
           & To_String (Settings_Value.Default_Subagent_Model)
         else "");
      use type Gtk.Dialog.Gtk_Response_Type;

   begin
      if Current_Frontend = null then
         return;
      end if;
      Coyote_GUI.Mnemonics.Reserve (Mnemonic_Context, "_Save", "Preferences");
      Coyote_GUI.Mnemonics.Reserve
        (Mnemonic_Context, "_Cancel", "Preferences");
      Coyote_GUI.Mnemonics.Reserve
        (Mnemonic_Context, "_Default model:", "Preferences");
      Coyote_GUI.Mnemonics.Reserve
        (Mnemonic_Context, "Default subagent _model:", "Preferences");
      Coyote_GUI.Mnemonics.Reserve
        (Mnemonic_Context, "Default sandbo_x:", "Preferences");
      Coyote_GUI.Mnemonics.Reserve
        (Mnemonic_Context, "_Price display:", "Preferences");
      Coyote_GUI.Mnemonics.Reserve
        (Mnemonic_Context,
         "Maximum subagent _recursion depth:",
         "Preferences");
      Coyote_GUI.Mnemonics.Reserve
        (Mnemonic_Context, "Shutdown _grace period (seconds):", "Preferences");
      Coyote_GUI.Mnemonics.Reserve
        (Mnemonic_Context, "Additional ski_ll directories:", "Preferences");
      Coyote_GUI.Mnemonics.Reserve
        (Mnemonic_Context, "_Add Directory...", "Preferences");
      Coyote_GUI.Mnemonics.Reserve
        (Mnemonic_Context, "Remo_ve Selected", "Preferences");
      Coyote_GUI.Mnemonics.Reserve
        (Mnemonic_Context, "Move _Up", "Preferences");
      Coyote_GUI.Mnemonics.Reserve
        (Mnemonic_Context, "Move dow_n", "Preferences");
      Coyote_GUI.Mnemonics.Reserve
        (Mnemonic_Context,
         "Desktop noti_fications when agent completes",
         "Preferences");
      Coyote_GUI.Mnemonics.Reserve
        (Mnemonic_Context,
         "_Enable automatic context compaction",
         "Preferences");
      Coyote_GUI.Mnemonics.Reserve
        (Mnemonic_Context,
         "Compaction t_hreshold (percent):",
         "Preferences");
      Gtk.Dialog.Gtk_New (Dialog);
      Dialog.Set_Title ("coyote : Preferences");
      Dialog.Set_Default_Size (620, 500);
      Dialog.Set_Transient_For (Current_Frontend.Win);
      Btn := Dialog.Add_Button ("_Save", Gtk.Dialog.Gtk_Response_OK);
      Btn := Dialog.Add_Button ("_Cancel", Gtk.Dialog.Gtk_Response_Cancel);
      Dialog.Set_Default_Response (Gtk.Dialog.Gtk_Response_OK);
      Content := Dialog.Get_Content_Area;
      Gtk.Box.Gtk_New_Vbox (Form, Homogeneous => False, Spacing => 6);
      Form.Set_Border_Width (10);

      Preferences_Models.Primary_Thinking := Settings_Value.Default_Thinking;
      Preferences_Models.Subagent_Thinking := To_Unbounded_String
        (LLM.Agent.Canonical_Thinking
           (To_String (Settings_Value.Default_Subagent_Thinking)));
      Preferences_Models.Dialog        := Dialog;
      Preferences_Models.Models        := Models;
      Preferences_Models.Primary_Spec  :=
        (if
           Has_Model (Models, Target_Model)
         then
           To_Unbounded_String (Target_Model)
         else First_Model_Spec (Models));
      Preferences_Models.Subagent_Spec :=
        (if
           Has_Model (Models, Target_Subagent_Model)
         then
           To_Unbounded_String (Target_Subagent_Model)
         else Null_Unbounded_String);

      declare
         Row   : Gtk.Box.Gtk_Box;
         Label : Gtk.Label.Gtk_Label;
      begin
         Gtk.Box.Gtk_New_Hbox (Row, Homogeneous => False, Spacing => 8);
         Gtk.Label.Gtk_New_With_Mnemonic (Label, "_Default model:");
         Row.Pack_Start (Label, False, False, 0);
         Gtk.Button.Gtk_New
           (Preferences_Models.Primary_Button,
            Model_Button_Text
              (Preferences_Models.Primary_Spec,
               Preferences_Models.Primary_Thinking));
         Preferences_Models.Primary_Button.On_Clicked
           (On_Default_Model_Clicked'Access);
         Label.Set_Mnemonic_Widget (Preferences_Models.Primary_Button);
         Row.Pack_Start (Preferences_Models.Primary_Button, True, True, 0);
         Form.Pack_Start (Row, False, False, 0);
      end;

      declare
         Row   : Gtk.Box.Gtk_Box;
         Label : Gtk.Label.Gtk_Label;
      begin
         Gtk.Box.Gtk_New_Hbox (Row, Homogeneous => False, Spacing => 8);
         Gtk.Label.Gtk_New_With_Mnemonic (Label, "Default subagent _model:");
         Row.Pack_Start (Label, False, False, 0);
         Gtk.Button.Gtk_New
           (Preferences_Models.Subagent_Button,
            Model_Button_Text
              (Preferences_Models.Subagent_Spec,
               Preferences_Models.Subagent_Thinking,
               Allow_Default => True));
         Preferences_Models.Subagent_Button.On_Clicked
           (On_Default_Subagent_Model_Clicked'Access);
         Label.Set_Mnemonic_Widget (Preferences_Models.Subagent_Button);
         Row.Pack_Start (Preferences_Models.Subagent_Button, True, True, 0);
         Form.Pack_Start (Row, False, False, 0);
      end;

      declare
         Row   : Gtk.Box.Gtk_Box;
         Label : Gtk.Label.Gtk_Label;
      begin
         Gtk.Box.Gtk_New_Hbox (Row, Homogeneous => False, Spacing => 8);
         Gtk.Label.Gtk_New_With_Mnemonic (Label, "Default sandbo_x:");
         Row.Pack_Start (Label, False, False, 0);
         Gtk.Combo_Box_Text.Gtk_New (Sandbox_C);
         Label.Set_Mnemonic_Widget (Sandbox_C);
         Sandbox_C.Append_Text ("None (no sandbox)");
         for Profile of Profiles loop
            Sandbox_C.Append_Text (Profile);
         end loop;
         if Length (Settings_Value.Default_Sandbox) > 0 then
            for Index in Profiles.First_Index .. Profiles.Last_Index loop
               if Profiles.Element (Index)
                 = To_String (Settings_Value.Default_Sandbox)
               then
                  Sandbox_Index := Glib.Gint (Index);
               end if;
            end loop;
         end if;
         Sandbox_C.Set_Active (Sandbox_Index);
         Row.Pack_Start (Sandbox_C, True, True, 0);
         Form.Pack_Start (Row, False, False, 0);
      end;

      declare
         Row   : Gtk.Box.Gtk_Box;
         Label : Gtk.Label.Gtk_Label;
      begin
         Gtk.Box.Gtk_New_Hbox (Row, Homogeneous => False, Spacing => 8);
         Gtk.Label.Gtk_New_With_Mnemonic (Label, "_Price display:");
         Row.Pack_Start (Label, False, False, 0);
         Gtk.Combo_Box_Text.Gtk_New (Price_Display_C);
         Preferences_Models.Price_Display_Combo := Price_Display_C;
         Label.Set_Mnemonic_Widget (Price_Display_C);
         Price_Display_C.Append_Text ("SI prefixes ($/tok)");
         Price_Display_C.Append_Text ("dB ($/tok)");
         Price_Display_C.Set_Active
           (LLM.Settings.Price_Display_Mode'Pos
              (Settings_Value.Price_Display));
         Row.Pack_Start (Price_Display_C, True, True, 0);
         Form.Pack_Start (Row, False, False, 0);
      end;

      declare
         Row   : Gtk.Box.Gtk_Box;
         Label : Gtk.Label.Gtk_Label;
      begin
         Gtk.Box.Gtk_New_Hbox (Row, Homogeneous => False, Spacing => 8);
         Gtk.Label.Gtk_New_With_Mnemonic
           (Label, "Maximum subagent _recursion depth:");
         Row.Pack_Start (Label, False, False, 0);
         Gtk.Spin_Button.Gtk_New
           (Recursion_C, 0.0, Gdouble (Natural'Last), 1.0);
         Label.Set_Mnemonic_Widget (Recursion_C);
         Recursion_C.Set_Value (Gdouble (Settings_Value.Max_Recursion_Depth));
         Recursion_C.Set_Width_Chars (8);
         Row.Pack_Start (Recursion_C, False, False, 0);
         Form.Pack_Start (Row, False, False, 0);
      end;

      declare
         Row   : Gtk.Box.Gtk_Box;
         Label : Gtk.Label.Gtk_Label;
      begin
         Gtk.Box.Gtk_New_Hbox (Row, Homogeneous => False, Spacing => 8);
         Gtk.Label.Gtk_New_With_Mnemonic
           (Label, "Shutdown _grace period (seconds):");
         Row.Pack_Start (Label, False, False, 0);
         Gtk.Spin_Button.Gtk_New
           (Grace_C,
            0.0,
            Gdouble (LLM.Settings.Max_Termination_Grace_Seconds),
            1.0);
         Label.Set_Mnemonic_Widget (Grace_C);
         Grace_C.Set_Value
           (Gdouble (Settings_Value.Shell_Termination_Grace_Seconds));
         Grace_C.Set_Width_Chars (8);
         Row.Pack_Start (Grace_C, False, False, 0);
         Form.Pack_Start (Row, False, False, 0);
      end;

      declare
         Row   : Gtk.Box.Gtk_Box;
         Label : Gtk.Label.Gtk_Label;
      begin
         Gtk.Box.Gtk_New_Hbox (Row, Homogeneous => False, Spacing => 8);
         Gtk.Label.Gtk_New_With_Mnemonic
           (Label, "HTTP low-speed time_o ut (seconds):");
         Row.Pack_Start (Label, False, False, 0);
         Gtk.Spin_Button.Gtk_New
           (Low_Speed_Time_C,
            0.0,
            Gdouble (LLM.Settings.Max_Low_Speed_Time_Seconds),
            1.0);
         Label.Set_Mnemonic_Widget (Low_Speed_Time_C);
         Low_Speed_Time_C.Set_Value
           (Gdouble (Settings_Value.Low_Speed_Time_Seconds));
         Low_Speed_Time_C.Set_Width_Chars (8);
         Row.Pack_Start (Low_Speed_Time_C, False, False, 0);
         Form.Pack_Start (Row, False, False, 0);
      end;

      declare
         Label                         : Gtk.Label.Gtk_Label;
         Actions                       : Gtk.Box.Gtk_Box;
         Add_B, Remove_B, Up_B, Down_B : Gtk.Button.Gtk_Button;
      begin
         Gtk.Label.Gtk_New_With_Mnemonic
           (Label, "Additional ski_ll directories:");
         Label.Set_Halign (Gtk.Widget.Align_Start);
         Form.Pack_Start (Label, False, False, 0);

         Gtk.List_Box.Gtk_New (Skill_Editor.List);
         Label.Set_Mnemonic_Widget (Skill_Editor.List);
         Skill_Editor.List.Set_Selection_Mode (Gtk.Enums.Selection_Single);
         Skill_Editor.List.On_Row_Selected (On_Skill_Path_Selected'Access);
         Skill_Editor.Paths  := Settings_Value.Skill_Paths;
         Skill_Editor.Dialog := Dialog;
         Gtk.Scrolled_Window.Gtk_New (Skill_Paths_Scroll);
         Skill_Paths_Scroll.Set_Policy
           (Gtk.Enums.Policy_Never, Gtk.Enums.Policy_Automatic);
         Skill_Paths_Scroll.Set_Size_Request (-1, 110);
         Skill_Paths_Scroll.Add (Skill_Editor.List);
         Form.Pack_Start (Skill_Paths_Scroll, True, True, 0);
         Refresh_Skill_Path_List;

         Gtk.Box.Gtk_New_Hbox (Actions, Homogeneous => False, Spacing => 4);
         Gtk.Button.Gtk_New_With_Mnemonic (Add_B, "_Add Directory...");
         Gtk.Button.Gtk_New_With_Mnemonic (Remove_B, "Remo_ve Selected");
         Gtk.Button.Gtk_New_With_Mnemonic (Up_B, "Move _Up");
         Gtk.Button.Gtk_New_With_Mnemonic (Down_B, "Move dow_n");
         Add_B.On_Clicked (On_Add_Skill_Path_Clicked'Access);
         Remove_B.On_Clicked (On_Remove_Skill_Path_Clicked'Access);
         Up_B.On_Clicked (On_Move_Skill_Path_Up_Clicked'Access);
         Down_B.On_Clicked (On_Move_Skill_Path_Down_Clicked'Access);
         Actions.Pack_Start (Add_B, False, False, 0);
         Actions.Pack_Start (Remove_B, False, False, 0);
         Actions.Pack_Start (Up_B, False, False, 0);
         Actions.Pack_Start (Down_B, False, False, 0);
         Form.Pack_Start (Actions, False, False, 0);
         Skill_Editor.Up     := Up_B;
         Skill_Editor.Down   := Down_B;
         Skill_Editor.Remove := Remove_B;
         Update_Skill_Path_Button_State;
      end;

      declare
         Row : Gtk.Box.Gtk_Box;
      begin
         Gtk.Box.Gtk_New_Hbox (Row, Homogeneous => False, Spacing => 8);
         Gtk.Check_Button.Gtk_New_With_Mnemonic
           (Auto_Compaction_C, "_Enable automatic context compaction");
         Auto_Compaction_C.Set_Active (Settings_Value.Auto_Compaction);
         Row.Pack_Start (Auto_Compaction_C, True, True, 0);
         Form.Pack_Start (Row, False, False, 0);
      end;

      declare
         Row   : Gtk.Box.Gtk_Box;
         Label : Gtk.Label.Gtk_Label;
      begin
         Gtk.Box.Gtk_New_Hbox (Row, Homogeneous => False, Spacing => 8);
         Gtk.Label.Gtk_New_With_Mnemonic
           (Label, "Compaction t_hreshold (percent):");
         Row.Pack_Start (Label, False, False, 0);
         Gtk.Spin_Button.Gtk_New (Compaction_Threshold_C, 1.0, 100.0, 1.0);
         Label.Set_Mnemonic_Widget (Compaction_Threshold_C);
         Compaction_Threshold_C.Set_Value
           (Gdouble (Settings_Value.Compaction_Threshold_Percent));
         Compaction_Threshold_C.Set_Width_Chars (8);
         Row.Pack_Start (Compaction_Threshold_C, False, False, 0);
         Form.Pack_Start (Row, False, False, 0);
      end;

      declare
         Row : Gtk.Box.Gtk_Box;
      begin
         Gtk.Box.Gtk_New_Hbox (Row, Homogeneous => False, Spacing => 8);
         Gtk.Check_Button.Gtk_New_With_Mnemonic
           (Notification_C, "Desktop noti_fications when agent completes");
         Notification_C.Set_Active (Settings_Value.Completion_Notifications);
         Row.Pack_Start (Notification_C, True, True, 0);
         Form.Pack_Start (Row, False, False, 0);
      end;

      Content.Pack_Start (Form, True, True, 4);
      Dialog.Show_All;
      Preferences_Models.Primary_Button.Grab_Focus;
      Resp := Dialog.Run;
      if Resp = Gtk.Dialog.Gtk_Response_OK then
         declare
            Model             : constant String  :=
              To_String (Preferences_Models.Primary_Spec);
            Subagent_Model    : constant String  :=
              To_String (Preferences_Models.Subagent_Spec);
            Sand              : constant String  := Sandbox_C.Get_Active_Text;
            Slash : constant Natural := Ada.Strings.Fixed.Index (Model, "/");
            Subagent_Slash    : constant Natural :=
              Ada.Strings.Fixed.Index (Subagent_Model, "/");
            Provider          : Unbounded_String;
            Model_Id          : Unbounded_String;
            Subagent_Provider : Unbounded_String;
            Subagent_Id       : Unbounded_String;
         begin
            if Model'Length > 0 and then Slash > Model'First then
               Provider :=
                 To_Unbounded_String (Model (Model'First .. Slash - 1));
               Model_Id :=
                 To_Unbounded_String (Model (Slash + 1 .. Model'Last));
            end if;
            if Subagent_Slash > Subagent_Model'First then
               Subagent_Provider :=
                 To_Unbounded_String
                   (Subagent_Model
                      (Subagent_Model'First .. Subagent_Slash - 1));
               Subagent_Id       :=
                 To_Unbounded_String
                   (Subagent_Model
                      (Subagent_Slash + 1 .. Subagent_Model'Last));
            end if;
            Current_Frontend.PQ.Enqueue
              ((Kind            => Set_Preferences,
                Target_Agent_Id => Current_Frontend.Root_Agent_Id,
                Preferences     =>
                  (Provider                  => Provider,
                   Model_Id                  => Model_Id,
                   Thinking                  =>
                     LLM.Agent.Thinking_From_String
                       (To_String (Preferences_Models.Primary_Thinking)),
                   Subagent_Thinking         =>
                     Preferences_Models.Subagent_Thinking,
                   Sandbox                   =>
                     To_Unbounded_String
                       (if Sand = "None (no sandbox)" then "" else Sand),
                   Subagent_Provider         => Subagent_Provider,
                   Subagent_Model            => Subagent_Id,
                   Max_Recursion_Depth => Natural (Recursion_C.Get_Value),
                   Termination_Grace_Seconds => Natural (Grace_C.Get_Value),
                   Low_Speed_Time_Seconds => Natural (Low_Speed_Time_C.Get_Value),
                   Completion_Notifications  => Notification_C.Get_Active,
                   Auto_Compaction           => Auto_Compaction_C.Get_Active,
                   Compaction_Threshold_Percent =>
                     LLM.Compaction.Threshold_Percent_Range
                       (Natural (Compaction_Threshold_C.Get_Value)),
                   Price_Display             =>
                     LLM.Settings.Price_Display_Mode'Val
                       (Price_Display_C.Get_Active),
                   Skill_Paths               => Skill_Editor.Paths)));
         end;
      end if;
      Dialog.Destroy;
      Preferences_Models := (others => <>);
   exception
      when Occurrence : others =>
         begin
            if Dialog /= null then
               Dialog.Destroy;
            end if;
         exception
            when Cleanup_Error : others =>
               Ada.Text_IO.Put_Line
                 (Ada.Text_IO.Standard_Error,
                  "[!] Preferences dialog cleanup failed: "
                  & Ada.Exceptions.Exception_Information (Cleanup_Error));
         end;
         begin
            Preferences_Models := (others => <>);
         exception
            when Cleanup_Error : others =>
               Ada.Text_IO.Put_Line
                 (Ada.Text_IO.Standard_Error,
                  "[!] Preferences state cleanup failed: "
                  & Ada.Exceptions.Exception_Information (Cleanup_Error));
         end;
         Report_GUI_Exception ("Preferences dialog failed", Occurrence);
   end On_Preferences_Activate;

   --  ── Markdown rendering toggle ─────────────────────────────────────────

   procedure On_Render_Markdown_Toggled
     (Self : access Gtk.Check_Menu_Item.Gtk_Check_Menu_Item_Record'Class)
   is
   begin
      if Current_Frontend /= null then
         Current_Frontend.Stack.Set_Render_Markdown (Self.Get_Active);
      end if;
   end On_Render_Markdown_Toggled;

   --  Single control point for the auto-scroll preference: keeps the
   --  stack's follow mode, the mirror field and the View menu check in
   --  agreement regardless of which one the user changed.
   procedure Set_Auto_Scroll (F : in out Instance; Enabled : Boolean) is
   begin
      F.Auto_Scroll := Enabled;
      F.Stack.Set_Following (Enabled);
      if F.Auto_Scroll_Item.Get_Active /= Enabled then
         F.Auto_Scroll_Item.Set_Active (Enabled);
      end if;
   end Set_Auto_Scroll;

   procedure On_Auto_Scroll_Toggled
     (Self : access Gtk.Check_Menu_Item.Gtk_Check_Menu_Item_Record'Class)
   is
   begin
      if Current_Frontend /= null then
         Set_Auto_Scroll (Current_Frontend.all, Self.Get_Active);
      end if;
   end On_Auto_Scroll_Toggled;

   --  System font family and size, read from gtk-font-name at startup.
   System_Font_Family  : Ada.Strings.Unbounded.Unbounded_String;
   System_Font_Size_Pt : Integer := 11;  --  fallback default
   System_Font_Init    : Boolean := False;

   --  Init_System_Font — read the system default proportional font
   --  family and point size once from Gtk.Settings.
   procedure Init_System_Font is
      Settings : constant Gtk.Settings.Gtk_Settings :=
        Gtk.Settings.Get_Default;
      Font_Str : constant String                    :=
        Glib.Properties.Get_Property
          (Settings, Gtk.Settings.Gtk_Font_Name_Property);
      FD       : Pango.Font.Pango_Font_Description  :=
        Pango.Font.From_String (Font_Str);
   begin
      System_Font_Family  := To_Unbounded_String (Pango.Font.Get_Family (FD));
      System_Font_Size_Pt :=
        Integer (Pango.Font.Get_Size (FD)) / Pango.Enums.Pango_Scale;
      Pango.Font.Free (FD);
      System_Font_Init := True;
   end Init_System_Font;

   procedure Apply_Footer_Zoom (F : in out Instance; Points : Integer) is
      use Gtk.Css_Provider;
      use Gtk.Style_Provider;
      CSS : constant String :=
        "label, progressbar { font-size:" & Integer'Image (Points) & "pt; }"
        & " label.coyote-status-caption { font-weight: bold; }"
        & " progressbar trough, progressbar progress { min-height: 1.4em; }";
      Attach : constant Boolean := F.Footer_Zoom_Style = null;

      procedure Attach_Style
        (Widget : not null access Gtk.Widget.Gtk_Widget_Record'Class)
      is
      begin
         Gtk.Style_Context.Get_Style_Context (Widget).Add_Provider
           (Implements_Gtk_Style_Provider.To_Interface (F.Footer_Zoom_Style),
            Guint (Priority_Application));
      end Attach_Style;
   begin
      --  Unlike the deprecated Override_Font, this takes effect when a
      --  theme already supplies a font size. Keep the theme font family.
      if Attach then
         Gtk_New (F.Footer_Zoom_Style);
      end if;
      if not F.Footer_Zoom_Style.Load_From_Data (CSS, null) then
         if Attach then
            F.Footer_Zoom_Style.Unref;
            F.Footer_Zoom_Style := null;
         end if;
         return;
      end if;
      if Attach then
         Attach_Style (F.Context_Caption);
         Attach_Style (F.Context_Readout);
         Attach_Style (F.Context_Progress);
         Attach_Style (F.Cache_Reuse_Caption);
         Attach_Style (F.Cache_Reuse_Readout);
         Attach_Style (F.Cache_Reuse_Progress);
         for Id in Status_Field loop
            Attach_Style (F.Footer_Fields (Id));
            Attach_Style (F.Footer_Captions (Id));
         end loop;
         --  The attached style contexts own the provider from here on.
         F.Footer_Zoom_Style.Unref;
      end if;
   end Apply_Footer_Zoom;

   --  Apply_Zoom — recompute the font size for the conversation, prompt,
   --  and status footer.
   procedure Apply_Zoom (F : in out Instance) is
      use Pango.Font;
      use type Gtk.Text_View.Gtk_Text_View;
      use Ada.Strings.Unbounded;
      Base_Pt      : constant Integer       :=
        (if System_Font_Init then System_Font_Size_Pt else 11);
      Base_Clamped : constant Integer       :=
        Coyote_GUI.Zoom.Clamped_Base_Pt (Base_Pt);
      Family_Str   : constant String        :=
        (if System_Font_Init then To_String (System_Font_Family) else "sans");
      Clamped      : constant Integer       :=
        Coyote_GUI.Zoom.Effective_Size_Pt (F.Zoom_Level, Base_Pt);
      Font_Str     : constant String        :=
        Family_Str & " "
        & Integer'Image (Clamped) (2 .. Integer'Image (Clamped)'Last);
      FD           : Pango_Font_Description := From_String (Font_Str);
   begin
      F.Stack.Set_Font
        (FD, Math_Scale => Long_Float (Clamped) / Long_Float (Base_Clamped));
      if F.Prompt_View /= null then
         F.Prompt_View.Override_Font (FD);
         declare
            use Pango.Context;
            use Pango.Font_Metrics;
            Ctx      : constant Pango.Context.Pango_Context           :=
              F.Prompt_View.Get_Pango_Context;
            Metrics  : constant Pango.Font_Metrics.Pango_Font_Metrics :=
              Ctx.Get_Metrics (FD, Pango.Language.Null_Pango_Language);
            Line_H   : constant Gint := Metrics.Get_Height;
            --  Fall back to ascent + descent if height is 0.
            H        : constant Gint                                  :=
              (if Line_H > 0 then Line_H
               else Metrics.Get_Ascent + Metrics.Get_Descent);
            One_Line : constant Gint                                  :=
              (if H > 0 then H / Pango.Enums.Pango_Scale else 18);
         begin
            F.Prompt_View.Set_Size_Request (-1, One_Line);
            Metrics.Unref;
         end;
      end if;
      if F.Footer_Fields (Lifecycle_Status) /= null then
         Apply_Footer_Zoom (F, Clamped);
      end if;
      Free (FD);
   end Apply_Zoom;

   --  Current system-font baseline used by the zoom menu handlers and the
   --  Ctrl+wheel handler.
   function Current_Base_Pt return Integer is
   begin
      return (if System_Font_Init then System_Font_Size_Pt else 11);
   end Current_Base_Pt;

   procedure On_Zoom_In_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
      Changed : Boolean;
   begin
      if Current_Frontend /= null then
         Coyote_GUI.Zoom.Step_Zoom
           (Current_Frontend.Zoom_Level, 1, Current_Base_Pt, Changed);
         if Changed then
            Apply_Zoom (Current_Frontend.all);
         end if;
      end if;
   end On_Zoom_In_Activate;

   procedure On_Zoom_Out_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
      Changed : Boolean;
   begin
      if Current_Frontend /= null then
         Coyote_GUI.Zoom.Step_Zoom
           (Current_Frontend.Zoom_Level, -1, Current_Base_Pt, Changed);
         if Changed then
            Apply_Zoom (Current_Frontend.all);
         end if;
      end if;
   end On_Zoom_Out_Activate;

   procedure On_Zoom_Reset_Activate
     (Self : access Gtk.Menu_Item.Gtk_Menu_Item_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      if Current_Frontend /= null and then Current_Frontend.Zoom_Level /= 0
      then
         Current_Frontend.Zoom_Level := 0;
         Apply_Zoom (Current_Frontend.all);
      end if;
   end On_Zoom_Reset_Activate;

   --  Ctrl+mouse-wheel zoom.  Connected on the conversation layout; plain
   --  wheel events return False so the scrolled window scrolls normally.
   --  Smooth-scroll (touchpad) deltas are accumulated until they add up
   --  to at least one wheel notch.
   function On_Stack_Scroll
     (Self  : access Gtk.Widget.Gtk_Widget_Record'Class;
      Event : Gdk.Event.Gdk_Event_Scroll)
      return Boolean
   is
      pragma Unreferenced (Self);
      use type Gdk.Event.Gdk_Scroll_Direction;

      Notch   : constant Gdouble := 1.0;
      Changed : Boolean;
      Steps   : Integer          := 0;
   begin
      if Current_Frontend = null then
         return False;
      end if;
      if (Event.State and Gdk.Types.Control_Mask) = 0 then
         --  Plain wheel/touchpad scrolling reads the transcript.  Arm the
         --  follow-mode check so the resulting adjustment change either
         --  turns auto-scroll off (scrolled away from the bottom) or on
         --  (scrolled back to the bottom).
         Note_Viewport_Gesture (Current_Frontend.all);
         return False;
      end if;

      case Event.Direction is
         when Gdk.Event.Scroll_Up =>
            Steps := 1;
         when Gdk.Event.Scroll_Down =>
            Steps := -1;
         when Gdk.Event.Scroll_Smooth =>
            Current_Frontend.Smooth_Zoom_Accumulator :=
              Current_Frontend.Smooth_Zoom_Accumulator - Event.Delta_Y;
            if Current_Frontend.Smooth_Zoom_Accumulator >= Notch then
               Steps                                    :=
                 Integer
                   (Gdouble'Floor (Current_Frontend.Smooth_Zoom_Accumulator));
               Current_Frontend.Smooth_Zoom_Accumulator :=
                 Current_Frontend.Smooth_Zoom_Accumulator
                 - Gdouble (Steps) * Notch;
            elsif Current_Frontend.Smooth_Zoom_Accumulator <= -Notch then
               Steps                                    :=
                 Integer
                   (Gdouble'Ceiling
                      (Current_Frontend.Smooth_Zoom_Accumulator));
               Current_Frontend.Smooth_Zoom_Accumulator :=
                 Current_Frontend.Smooth_Zoom_Accumulator
                 - Gdouble (Steps) * Notch;
            end if;
         when others =>
            null;
      end case;

      if Steps = 0 then
         --  Swallow the event so Ctrl+wheel never scrolls the view.
         return True;
      end if;

      Coyote_GUI.Zoom.Step_Zoom
        (Current_Frontend.Zoom_Level, Steps, Current_Base_Pt, Changed);
      if Changed then
         Apply_Zoom (Current_Frontend.all);
      end if;
      return True;
   end On_Stack_Scroll;

   function On_Window_Key_Press
     (Self  : access Gtk.Widget.Gtk_Widget_Record'Class;
      Event : Gdk.Event.Gdk_Event_Key)
      return Boolean
   is
      pragma Unreferenced (Self);
      use type Gdk.Types.Gdk_Key_Type;
      use type Gdk.Types.Gdk_Modifier_Type;
      Mods  : constant Gdk.Types.Gdk_Modifier_Type := Event.State;
      Plain : constant Boolean                     :=
        (Mods
         and
         (Gdk.Types.Shift_Mask or Gdk.Types.Control_Mask
          or Gdk.Types.Mod1_Mask))
        = 0;
   begin
      if Current_Frontend = null then
         return False;
      end if;

      if Event.Keyval = Gdk.Types.Keysyms.GDK_Escape
        and then Current_Frontend.Help_Mode
      then
         Reset_Click_For_Help (Current_Frontend.all);
         return True;
      end if;

      if Current_Frontend.Stack.Has_Focus then
         if Plain and then Event.Keyval = Gdk.Types.Keysyms.GDK_LC_j then
            Note_Viewport_Gesture (Current_Frontend.all);
            Current_Frontend.Stack.Move_Viewport
              (Coyote_GUI.Navigation.Line_Down);
            return True;
         elsif Plain and then Event.Keyval = Gdk.Types.Keysyms.GDK_LC_k then
            Note_Viewport_Gesture (Current_Frontend.all);
            Current_Frontend.Stack.Move_Viewport
              (Coyote_GUI.Navigation.Line_Up);
            return True;
         elsif Plain and then Event.Keyval = Gdk.Types.Keysyms.GDK_LC_g then
            Note_Viewport_Gesture (Current_Frontend.all);
            Current_Frontend.Stack.Move_Viewport
              (Coyote_GUI.Navigation.To_Top);
            return True;
         elsif (Mods and (Gdk.Types.Control_Mask or Gdk.Types.Mod1_Mask)) = 0
           and then Event.Keyval = Gdk.Types.Keysyms.GDK_G
         then
            Note_Viewport_Gesture (Current_Frontend.all);
            Current_Frontend.Stack.Move_Viewport
              (Coyote_GUI.Navigation.To_Bottom);
            return True;
         elsif (Mods and (Gdk.Types.Shift_Mask or Gdk.Types.Mod1_Mask)) = 0
           and then Event.Keyval = Gdk.Types.Keysyms.GDK_LC_d
           and then (Mods and Gdk.Types.Control_Mask) /= 0
         then
            Note_Viewport_Gesture (Current_Frontend.all);
            Current_Frontend.Stack.Move_Viewport
              (Coyote_GUI.Navigation.Page_Down);
            return True;
         elsif (Mods and (Gdk.Types.Shift_Mask or Gdk.Types.Mod1_Mask)) = 0
           and then Event.Keyval = Gdk.Types.Keysyms.GDK_LC_u
           and then (Mods and Gdk.Types.Control_Mask) /= 0
         then
            Note_Viewport_Gesture (Current_Frontend.all);
            Current_Frontend.Stack.Move_Viewport
              (Coyote_GUI.Navigation.Page_Up);
            return True;
         end if;
      end if;

      return False;
   end On_Window_Key_Press;

   --  ── Menu construction helper ──────────────────────────────────────────

   function Make_Item
     (Label   :        String;
      Menu    :        Gtk.Menu.Gtk_Menu;
      Context : in out Coyote_GUI.Mnemonics.Registry)
      return Gtk.Menu_Item.Gtk_Menu_Item
   is
      Item : Gtk.Menu_Item.Gtk_Menu_Item;
   begin
      Coyote_GUI.Mnemonics.Reserve (Context, Label, "main menu");
      Gtk.Menu_Item.Gtk_New_With_Mnemonic (Item, Label);
      Item.Set_Name ("coyote-help-menu");
      Item.On_Button_Press_Event (On_Help_Event'Access);
      Gtk.Menu_Shell.Append (Gtk.Menu_Shell.Gtk_Menu_Shell (Menu), Item);
      return Item;
   end Make_Item;

   procedure Add_Sep (Menu : Gtk.Menu.Gtk_Menu) is
      Sep : Gtk.Separator_Menu_Item.Gtk_Separator_Menu_Item;
   begin
      Gtk.Separator_Menu_Item.Gtk_New (Sep);
      Gtk.Menu_Shell.Append (Gtk.Menu_Shell.Gtk_Menu_Shell (Menu), Sep);
   end Add_Sep;

   procedure Build_Agents_Tree (F : in out Instance) is
      use Gtk.Cell_Renderer_Text;
      use Gtk.Tree_Model;
      use Gtk.Tree_Store;
      use Gtk.Tree_View;
      use Gtk.Tree_View_Column;
      Store           : Gtk.Tree_Store.Gtk_Tree_Store;
      View            : Gtk.Tree_View.Gtk_Tree_View;
      Scroll          : Gtk.Scrolled_Window.Gtk_Scrolled_Window;
      Selection       : Gtk.Tree_Selection.Gtk_Tree_Selection;
      Row             : Gtk_Tree_Iter;
      Label_Col       : constant Glib.Guint := 0;
      Status_Col      : constant Glib.Guint := 1;
      Runtime_Col     : constant Glib.Guint := 2;
      Label_Renderer  : Gtk_Cell_Renderer_Text;
      Status_Renderer : Gtk_Cell_Renderer_Text;
      Label_Column    : Gtk_Tree_View_Column;
      Status_Column   : Gtk_Tree_View_Column;
      Registered      : Boolean;
      pragma Unreferenced (Registered);
   begin
      Gtk.Tree_Store.Gtk_New
        (Store,
         (Label_Col   => Glib.GType_String,
          Status_Col  => Glib.GType_String,
          Runtime_Col => Glib.GType_String));
      Store.Append (Row, Null_Iter);
      Store.Set (Row, Glib.Gint (Label_Col), "main");
      Store.Set (Row, Glib.Gint (Runtime_Col), "root");
      Store.Set (Row, Glib.Gint (Status_Col), "starting");
      Gtk.Tree_View.Gtk_New (View, +Store);
      Gtk.Cell_Renderer_Text.Gtk_New (Label_Renderer);
      Gtk.Tree_View_Column.Gtk_New (Label_Column);
      Label_Column.Set_Title ("Agent");
      Label_Column.Pack_Start (Label_Renderer, Expand => True);
      Label_Column.Add_Attribute
        (Label_Renderer, "text", Glib.Gint (Label_Col));
      declare
         Dummy : Glib.Gint;
      begin
         Dummy := Gtk.Tree_View.Append_Column (View, Label_Column);
      end;
      Gtk.Cell_Renderer_Text.Gtk_New (Status_Renderer);
      Gtk.Tree_View_Column.Gtk_New (Status_Column);
      Status_Column.Set_Title ("State");
      Status_Column.Pack_Start (Status_Renderer, Expand => True);
      Status_Column.Add_Attribute
        (Status_Renderer, "text", Glib.Gint (Status_Col));
      declare
         Dummy : Glib.Gint;
      begin
         Dummy := Gtk.Tree_View.Append_Column (View, Status_Column);
      end;
      View.Set_Name ("coyote-agents-tree");
      Gtk.Scrolled_Window.Gtk_New (Scroll);
      Scroll.Set_Policy
        (Gtk.Enums.Policy_Automatic, Gtk.Enums.Policy_Automatic);
      Scroll.Add (View);
      F.Agents_Store    := Store;
      F.Agents_View     := View;
      F.Agent_Root_Iter := Row;
      F.Root_Agent_Id   := To_Unbounded_String ("root");
      Registered        :=
        Coyote_App.Agent_Registry.Register_Agent
          (R                 => F.Agent_Registry,
           Runtime_Id => Coyote_App.Agent_Registry.Create_Agent_Id ("root"),
           Parent_Runtime_Id => Coyote_App.Agent_Registry.Create_Agent_Id (""),
           Endpoint          => Coyote_App.Agent_Registry.Local_Endpoint,
           Label             => "main");
      Gtk.Window.Gtk_New (F.Agents_Window, Gtk.Enums.Window_Toplevel);
      F.Agents_Window.Set_Title ("coyote : Agents");
      F.Agents_Window.Set_Role ("coyote-agents");
      F.Agents_Window.Set_Default_Size (360, 600);
      F.Agents_Window.Set_Size_Request (280, 320);
      F.Agents_Window.Set_Focus_On_Map (False);
      F.Agents_Window.On_Delete_Event (On_Agents_Window_Delete'Access);
      F.Agents_Window.On_Key_Press_Event (On_Agents_Window_Key_Press'Access);
      F.Agents_Window.Add (Scroll);
      Selection := View.Get_Selection;
      Selection.On_Changed (On_Agent_Selection_Changed'Access);
      View.On_Row_Activated (On_Agent_Row_Activated'Access);
      Selection.Select_Iter (Row);
   end Build_Agents_Tree;

   --  ── Create ────────────────────────────────────────────────────────────

   procedure Create
     (F                     : in out Instance;
      Win_Name              :        String;
      Pop_Under             :        Boolean := False;
      Notifications_Allowed :        Boolean := True;
      Notifications_Enabled :        Boolean := True;
      Canvas_Waits_For_Session :     Boolean := False)
   is
      use Gtk.Box;
      use Gtk.Button;
      use Gtk.Enums;
      use Gtk.Label;
      use Gtk.Menu;
      use Gtk.Menu_Bar;
      use Gtk.Menu_Item;
      use Gtk.Scrolled_Window;
      use Gtk.Text_Buffer;
      use Gtk.Text_View;
      use Gtk.Window;

      Prompt_Box              : Gtk.Box.Gtk_Box;
      Bottom_Box              : Gtk.Box.Gtk_Box;
      Status_Box              : Gtk.Box.Gtk_Box;
      Status_Help             : Gtk.Event_Box.Gtk_Event_Box;
      Conversation_Prompt_Sep : Gtk.Separator.Gtk_Separator;
      Prompt_Status_Sep       : Gtk.Separator.Gtk_Separator;
      Search_Label            : Gtk.Label.Gtk_Label;

      --  File menu
      File_Menu      : Gtk_Menu;
      File_Item      : Gtk_Menu_Item;
      File_Mnemonics : Coyote_GUI.Mnemonics.Registry;
      New_Win_Item   : Gtk_Menu_Item;
      New_Sess_Item  : Gtk_Menu_Item;
      Open_Sess_Item : Gtk_Menu_Item;
      Quit_Item      : Gtk_Menu_Item;
      Item           : Gtk_Menu_Item;
      Send_Item      : Gtk_Menu_Item;

      --  Edit menu
      Edit_Menu      : Gtk_Menu;
      Edit_Item      : Gtk_Menu_Item;
      Edit_Mnemonics : Coyote_GUI.Mnemonics.Registry;

      --  Agent menu
      Agent_Menu          : Gtk_Menu;
      Agent_Mnemonics     : Coyote_GUI.Mnemonics.Registry;
      Change_Model_Item   : Gtk_Menu_Item;
      Subagent_Model_Item : Gtk_Menu_Item;
      Compact_Item        : Gtk_Menu_Item;
      Agent_Item          : Gtk_Menu_Item;

      --  Options menu
      Options_Menu      : Gtk_Menu;
      Options_Item      : Gtk_Menu_Item;
      Options_Mnemonics : Coyote_GUI.Mnemonics.Registry;
      Preferences_Item  : Gtk_Menu_Item;

      --  Help menu
      Help_Menu      : Gtk_Menu;
      Help_Item      : Gtk_Menu_Item;
      Help_Mnemonics : Coyote_GUI.Mnemonics.Registry;

   begin
      Register_Icon_Search_Path;
      Init_System_Font;
      F.Win_Name              := To_Unbounded_String (Win_Name);
      F.Notifications_Allowed := Notifications_Allowed;
      F.Notifications_Enabled :=
        Notifications_Allowed and then Notifications_Enabled;
      Current_Frontend        := F'Unchecked_Access;

      --  Top-level window
      Gtk.Window.Gtk_New (F.Win, Window_Toplevel);
      F.Win.Set_Title (Win_Name);
      F.Win.Set_Default_Size (900, 700);
      F.Win.Set_Icon_Name ("coyote");
      F.Win.Set_Role ("coyote-main");
      F.Win.On_Delete_Event (On_Window_Delete'Access);
      F.Win.On_Destroy (On_Main_Destroy'Access);
      Coyote_GUI.Session_Stats_Window.Create
        (F.Stats_Window, F.Win.all'Access);
      F.Win.On_Key_Press_Event (On_Window_Key_Press'Access);
      F.Win.On_Button_Press_Event (On_Help_Event'Access);

      --  Accel group for menu keyboard shortcuts.
      Gtk.Accel_Group.Gtk_New (F.Accel_Group);
      F.Win.Add_Accel_Group (F.Accel_Group);

      --  Outer vertical box
      Gtk.Box.Gtk_New_Vbox (F.Outer_Box, Homogeneous => False, Spacing => 0);
      F.Win.Add (F.Outer_Box);

      --  ── Menu bar ──────────────────────────────────────────────────────

      Gtk.Menu_Bar.Gtk_New (F.Menu_Bar);
      F.Menu_Bar.Set_Name ("coyote-help-menu");
      F.Menu_Bar.On_Button_Press_Event (On_Help_Event'Access);
      F.Outer_Box.Pack_Start
        (F.Menu_Bar, Expand => False, Fill => False, Padding => 0);

      --  File menu
      Gtk.Menu.Gtk_New (File_Menu);
      Gtk.Menu_Item.Gtk_New_With_Mnemonic (File_Item, "_File");
      File_Item.Set_Name ("coyote-help-menu");
      File_Item.On_Button_Press_Event (On_Help_Event'Access);
      File_Item.Set_Submenu (File_Menu);
      Gtk.Menu_Shell.Append
        (Gtk.Menu_Shell.Gtk_Menu_Shell (F.Menu_Bar), File_Item);

      New_Win_Item := Make_Item ("_New Window", File_Menu, File_Mnemonics);
      New_Win_Item.On_Activate (On_New_Activate'Access);
      New_Win_Item.Add_Accelerator
        ("activate",
         F.Accel_Group,
         Gdk.Types.Keysyms.GDK_LC_n,
         Gdk.Types.Control_Mask,
         Gtk.Accel_Group.Accel_Visible);
      New_Sess_Item := Make_Item ("New _Session", File_Menu, File_Mnemonics);
      New_Sess_Item.On_Activate (On_New_Session_Activate'Access);
      New_Sess_Item.Add_Accelerator
        ("activate",
         F.Accel_Group,
         Gdk.Types.Keysyms.GDK_LC_n,
         Gdk.Types.Control_Mask or Gdk.Types.Shift_Mask,
         Gtk.Accel_Group.Accel_Visible);
      Open_Sess_Item :=
        Make_Item ("_Open Session...", File_Menu, File_Mnemonics);
      Open_Sess_Item.On_Activate (On_Open_Session_Activate'Access);
      Open_Sess_Item.Add_Accelerator
        ("activate",
         F.Accel_Group,
         Gdk.Types.Keysyms.GDK_LC_o,
         Gdk.Types.Control_Mask,
         Gtk.Accel_Group.Accel_Visible);
      Add_Sep (File_Menu);
      Quit_Item := Make_Item ("E_xit", File_Menu, File_Mnemonics);
      Quit_Item.On_Activate (On_Quit_Activate'Access);
      Quit_Item.Add_Accelerator
        ("activate",
         F.Accel_Group,
         Gdk.Types.Keysyms.GDK_LC_q,
         Gdk.Types.Control_Mask,
         Gtk.Accel_Group.Accel_Visible);

      --  Edit menu
      Gtk.Menu.Gtk_New (Edit_Menu);
      Gtk.Menu_Item.Gtk_New_With_Mnemonic (Edit_Item, "_Edit");
      Edit_Item.Set_Name ("coyote-help-menu");
      Edit_Item.On_Button_Press_Event (On_Help_Event'Access);
      Edit_Item.Set_Submenu (Edit_Menu);
      Gtk.Menu_Shell.Append
        (Gtk.Menu_Shell.Gtk_Menu_Shell (F.Menu_Bar), Edit_Item);
      Edit_Menu.On_Show (On_Edit_Menu_Show'Access);
      F.Find_Item := Make_Item ("_Find", Edit_Menu, Edit_Mnemonics);
      F.Find_Item.On_Activate (On_Find_Activate'Access);
      F.Find_Item.Add_Accelerator
        ("activate",
         F.Accel_Group,
         Gdk.Types.Keysyms.GDK_LC_f,
         Gdk.Types.Control_Mask,
         Gtk.Accel_Group.Accel_Visible);
      Add_Sep (Edit_Menu);
      F.Cut_Item := Make_Item ("Cu_t", Edit_Menu, Edit_Mnemonics);
      F.Cut_Item.On_Activate (On_Cut_Activate'Access);
      F.Cut_Item.Add_Accelerator
        ("activate",
         F.Accel_Group,
         Gdk.Types.Keysyms.GDK_LC_x,
         Gdk.Types.Control_Mask,
         Gtk.Accel_Group.Accel_Visible);
      F.Copy_Item := Make_Item ("_Copy", Edit_Menu, Edit_Mnemonics);
      F.Copy_Item.On_Activate (On_Copy_Activate'Access);
      F.Copy_Item.Add_Accelerator
        ("activate",
         F.Accel_Group,
         Gdk.Types.Keysyms.GDK_LC_c,
         Gdk.Types.Control_Mask,
         Gtk.Accel_Group.Accel_Visible);
      F.Paste_Item := Make_Item ("_Paste", Edit_Menu, Edit_Mnemonics);
      F.Paste_Item.On_Activate (On_Paste_Activate'Access);
      F.Paste_Item.Add_Accelerator
        ("activate",
         F.Accel_Group,
         Gdk.Types.Keysyms.GDK_LC_v,
         Gdk.Types.Control_Mask,
         Gtk.Accel_Group.Accel_Visible);
      Add_Sep (Edit_Menu);
      F.Select_All_Item :=
        Make_Item ("Select _All", Edit_Menu, Edit_Mnemonics);
      F.Select_All_Item.On_Activate (On_Select_All_Activate'Access);
      F.Select_All_Item.Add_Accelerator
        ("activate",
         F.Accel_Group,
         Gdk.Types.Keysyms.GDK_LC_a,
         Gdk.Types.Control_Mask,
         Gtk.Accel_Group.Accel_Visible);
      F.Deselect_Item :=
        Make_Item ("D_eselect All", Edit_Menu, Edit_Mnemonics);
      F.Deselect_Item.On_Activate (On_Deselect_Activate'Access);
      F.Deselect_Item.Add_Accelerator
        ("activate",
         F.Accel_Group,
         Gdk.Types.Keysyms.GDK_LC_d,
         Gdk.Types.Control_Mask or Gdk.Types.Shift_Mask,
         Gtk.Accel_Group.Accel_Visible);

      --  Options menu
      Gtk.Menu.Gtk_New (Options_Menu);
      Gtk.Menu_Item.Gtk_New_With_Mnemonic (Options_Item, "_Options");
      Options_Item.Set_Name ("coyote-help-menu");
      Options_Item.On_Button_Press_Event (On_Help_Event'Access);
      Options_Item.Set_Submenu (Options_Menu);
      Preferences_Item :=
        Make_Item ("_Preferences...", Options_Menu, Options_Mnemonics);
      Preferences_Item.On_Activate (On_Preferences_Activate'Access);
      Preferences_Item.Add_Accelerator
        ("activate",
         F.Accel_Group,
         Gdk.Types.Keysyms.GDK_comma,
         Gdk.Types.Control_Mask,
         Gtk.Accel_Group.Accel_Visible);
      F.Sandbox_Profiles_Item :=
        Make_Item ("_Sandbox Profiles...", Options_Menu, Options_Mnemonics);
      F.Sandbox_Profiles_Item.On_Activate
        (On_Sandbox_Profiles_Activate'Access);
      F.Providers_Item :=
        Make_Item ("Pro_viders...", Options_Menu, Options_Mnemonics);
      F.Providers_Item.On_Activate (On_Providers_Activate'Access);
      declare
         Item : constant Gtk_Menu_Item :=
           Make_Item ("_Dictation Model...", Options_Menu, Options_Mnemonics);
      begin
         Item.On_Activate (On_Dictation_Model'Access);
      end;

      --  Agent menu
      Gtk.Menu.Gtk_New (Agent_Menu);
      Gtk.Menu_Item.Gtk_New_With_Mnemonic (Agent_Item, "_Agent");
      Agent_Item.Set_Name ("coyote-help-menu");
      Agent_Item.On_Button_Press_Event (On_Help_Event'Access);
      Agent_Item.Set_Submenu (Agent_Menu);
      Send_Item := Make_Item ("_Send", Agent_Menu, Agent_Mnemonics);
      Send_Item.On_Activate (On_Send_Menu_Activate'Access);
      Send_Item.Add_Accelerator
        ("activate",
         F.Accel_Group,
         Gdk.Types.Keysyms.GDK_Return,
         Gdk.Types.Control_Mask,
         Gtk.Accel_Group.Accel_Visible);
      F.Clear_Item :=
        Make_Item ("C_lear Conversation", Agent_Menu, Agent_Mnemonics);
      F.Clear_Item.On_Activate (On_Clear_Activate'Access);
      F.Clear_Item.Add_Accelerator
        ("activate",
         F.Accel_Group,
         Gdk.Types.Keysyms.GDK_LC_l,
         Gdk.Types.Control_Mask,
         Gtk.Accel_Group.Accel_Visible);
      F.Stop_Item := Make_Item ("St_op", Agent_Menu, Agent_Mnemonics);
      F.Stop_Item.On_Activate (On_Stop_Activate'Access);
      F.Stop_Item.Add_Accelerator
        ("activate",
         F.Accel_Group,
         Gdk.Types.Keysyms.GDK_Escape,
         0,
         Gtk.Accel_Group.Accel_Visible);
      F.Abort_Tool_Item :=
        Make_Item ("Abort Selected Tool", Agent_Menu, Agent_Mnemonics);
      F.Abort_Tool_Item.On_Activate (On_Abort_Tool_Activate'Access);
      F.Abort_Tool_Message_Item :=
        Make_Item
          ("Abort Selected Tool With Message...", Agent_Menu, Agent_Mnemonics);
      F.Abort_Tool_Message_Item.On_Activate
        (On_Abort_Tool_Message_Activate'Access);
      F.Pause_Item := Make_Item ("_Pause", Agent_Menu, Agent_Mnemonics);
      F.Pause_Item.On_Activate (On_Pause_Activate'Access);
      F.Pause_Item.Add_Accelerator
        ("activate",
         F.Accel_Group,
         Gdk.Types.Keysyms.GDK_LC_p,
         Gdk.Types.Control_Mask or Gdk.Types.Shift_Mask,
         Gtk.Accel_Group.Accel_Visible);
      F.Resume_Item := Make_Item ("_Resume", Agent_Menu, Agent_Mnemonics);
      F.Resume_Item.On_Activate (On_Resume_Activate'Access);
      F.Resume_Item.Add_Accelerator
        ("activate",
         F.Accel_Group,
         Gdk.Types.Keysyms.GDK_LC_r,
         Gdk.Types.Control_Mask,
         Gtk.Accel_Group.Accel_Visible);
      Add_Sep (Agent_Menu);
      Change_Model_Item :=
        Make_Item ("_Models...", Agent_Menu, Agent_Mnemonics);
      Change_Model_Item.On_Activate (On_Change_Model_Activate'Access);

      --  Runtime-only override for subsequently launched subagents.
      Subagent_Model_Item :=
        Make_Item ("Subagent Mo_del...", Agent_Menu, Agent_Mnemonics);
      Subagent_Model_Item.On_Activate
        (On_Change_Subagent_Model_Activate'Access);
      Change_Model_Item.Add_Accelerator
        ("activate",
         F.Accel_Group,
         Gdk.Types.Keysyms.GDK_LC_m,
         Gdk.Types.Control_Mask,
         Gtk.Accel_Group.Accel_Visible);
      Item := Make_Item ("Sand_box Profile...", Agent_Menu, Agent_Mnemonics);
      Item.On_Activate (On_Sandbox_Profile_Activate'Access);
      Item.Add_Accelerator
        ("activate",
         F.Accel_Group,
         Gdk.Types.Keysyms.GDK_LC_s,
         Gdk.Types.Control_Mask or Gdk.Types.Shift_Mask,
         Gtk.Accel_Group.Accel_Visible);
      Add_Sep (Agent_Menu);
      Compact_Item :=
        Make_Item ("_Compact Context", Agent_Menu, Agent_Mnemonics);
      Compact_Item.On_Activate (On_Compact_Activate'Access);
      declare
         use type Gdk.Types.Gdk_Modifier_Type;
         Mods : constant Gdk.Types.Gdk_Modifier_Type :=
           Gdk.Types.Control_Mask or Gdk.Types.Shift_Mask;
      begin
         Compact_Item.Add_Accelerator
           ("activate",
            F.Accel_Group,
            Gdk.Types.Keysyms.GDK_LC_c,
            Mods,
            Gtk.Accel_Group.Accel_Visible);
      end;
      Add_Sep (Agent_Menu);
      Item := Make_Item ("Sess_ion Stats", Agent_Menu, Agent_Mnemonics);
      Item.On_Activate (On_Stats_Activate'Access);
      Item.Add_Accelerator
        ("activate",
         F.Accel_Group,
         Gdk.Types.Keysyms.GDK_LC_i,
         Gdk.Types.Control_Mask or Gdk.Types.Shift_Mask,
         Gtk.Accel_Group.Accel_Visible);
      Add_Sep (Agent_Menu);
      --  ── View menu ─────────────────────────────────────────────────────
      declare
         View_Menu      : Gtk.Menu.Gtk_Menu;
         View_Item      : Gtk.Menu_Item.Gtk_Menu_Item;
         View_Mnemonics : Coyote_GUI.Mnemonics.Registry;
      begin
         Gtk.Menu.Gtk_New (View_Menu);
         Coyote_GUI.Mnemonics.Reserve
           (View_Mnemonics, "_Render Markdown", "View menu");
         Coyote_GUI.Mnemonics.Reserve
           (View_Mnemonics, "_Auto-scroll", "View menu");
         Coyote_GUI.Mnemonics.Reserve
           (View_Mnemonics, "A_gents Window", "View menu");
         Gtk.Menu_Item.Gtk_New_With_Mnemonic (View_Item, "_View");
         View_Item.Set_Name ("coyote-help-menu");
         View_Item.On_Button_Press_Event (On_Help_Event'Access);
         View_Item.Set_Submenu (View_Menu);
         Gtk.Menu_Shell.Append
           (Gtk.Menu_Shell.Gtk_Menu_Shell (F.Menu_Bar), View_Item);
         Gtk.Check_Menu_Item.Gtk_New_With_Mnemonic
           (F.Render_Markdown_Item, "_Render Markdown");
         F.Render_Markdown_Item.Set_Active (True);
         F.Render_Markdown_Item.On_Toggled (On_Render_Markdown_Toggled'Access);
         F.Render_Markdown_Item.Add_Accelerator
           ("activate",
            F.Accel_Group,
            Gdk.Types.Keysyms.GDK_LC_m,
            Gdk.Types.Control_Mask or Gdk.Types.Shift_Mask,
            Gtk.Accel_Group.Accel_Visible);
         Gtk.Menu_Shell.Append
           (Gtk.Menu_Shell.Gtk_Menu_Shell (View_Menu), F.Render_Markdown_Item);
         Gtk.Check_Menu_Item.Gtk_New_With_Mnemonic
           (F.Auto_Scroll_Item, "_Auto-scroll");
         F.Auto_Scroll_Item.Set_Active (True);
         F.Auto_Scroll_Item.On_Toggled (On_Auto_Scroll_Toggled'Access);
         F.Auto_Scroll_Item.Add_Accelerator
           ("activate",
            F.Accel_Group,
            Gdk.Types.Keysyms.GDK_LC_a,
            Gdk.Types.Control_Mask or Gdk.Types.Shift_Mask,
            Gtk.Accel_Group.Accel_Visible);
         Gtk.Menu_Shell.Append
           (Gtk.Menu_Shell.Gtk_Menu_Shell (View_Menu), F.Auto_Scroll_Item);
         Gtk.Check_Menu_Item.Gtk_New_With_Mnemonic
           (F.Agents_Window_Item, "A_gents Window");
         F.Agents_Window_Item.Set_Active (True);
         F.Agents_Window_Item.On_Toggled (On_Agents_Window_Toggled'Access);
         Gtk.Menu_Shell.Append
           (Gtk.Menu_Shell.Gtk_Menu_Shell (View_Menu), F.Agents_Window_Item);
         Add_Sep (View_Menu);
         F.Canvas_Item := Make_Item ("_Canvas", View_Menu, View_Mnemonics);
         Coyote_GUI.Canvas.Suspend (F.Canvas_Window, Canvas_Waits_For_Session);
         F.Canvas_Item.Set_Sensitive (not Canvas_Waits_For_Session);
         F.Canvas_Item.On_Activate (On_Canvas_Activate'Access);
         Add_Sep (View_Menu);
         Item := Make_Item ("Zoom _In", View_Menu, View_Mnemonics);
         Item.On_Activate (On_Zoom_In_Activate'Access);
         Item.Add_Accelerator
           ("activate",
            F.Accel_Group,
            Gdk.Types.Keysyms.GDK_plus,
            Gdk.Types.Control_Mask,
            Gtk.Accel_Group.Accel_Visible);
         Item := Make_Item ("Zoom _Out", View_Menu, View_Mnemonics);
         Item.On_Activate (On_Zoom_Out_Activate'Access);
         Item.Add_Accelerator
           ("activate",
            F.Accel_Group,
            Gdk.Types.Keysyms.GDK_minus,
            Gdk.Types.Control_Mask,
            Gtk.Accel_Group.Accel_Visible);
         Item := Make_Item ("Reset _Zoom", View_Menu, View_Mnemonics);
         Item.On_Activate (On_Zoom_Reset_Activate'Access);
         Item.Add_Accelerator
           ("activate",
            F.Accel_Group,
            Gdk.Types.Keysyms.GDK_0,
            Gdk.Types.Control_Mask,
            Gtk.Accel_Group.Accel_Visible);
      end;

      --  Attach custom menus after View so the top-level order is
      --  File, Edit, View, Agent, Options, Help.
      Gtk.Menu_Shell.Append
        (Gtk.Menu_Shell.Gtk_Menu_Shell (F.Menu_Bar), Agent_Item);
      Gtk.Menu_Shell.Append
        (Gtk.Menu_Shell.Gtk_Menu_Shell (F.Menu_Bar), Options_Item);

      Gtk.Menu.Gtk_New (Help_Menu);
      Coyote_GUI.Mnemonics.Reserve
        (Help_Mnemonics, "_Send a Prompt", "Help menu");
      Coyote_GUI.Mnemonics.Reserve
        (Help_Mnemonics, "_Manage Sessions", "Help menu");
      Coyote_GUI.Mnemonics.Reserve
        (Help_Mnemonics, "_Agent Controls", "Help menu");
      Gtk.Menu_Item.Gtk_New_With_Mnemonic (Help_Item, "_Help");
      Help_Item.Set_Name ("coyote-help-menu");
      Help_Item.On_Button_Press_Event (On_Help_Event'Access);
      Help_Item.Set_Submenu (Help_Menu);
      Gtk.Menu_Shell.Append
        (Gtk.Menu_Shell.Gtk_Menu_Shell (F.Menu_Bar), Help_Item);

      Item := Make_Item ("_Click for Help", Help_Menu, Help_Mnemonics);
      Item.On_Activate (On_Click_For_Help_Activate'Access);
      Item.Add_Accelerator
        ("activate",
         F.Accel_Group,
         Gdk.Types.Keysyms.GDK_F1,
         Gdk.Types.Shift_Mask,
         Gtk.Accel_Group.Accel_Visible);
      Item := Make_Item ("_Overview", Help_Menu, Help_Mnemonics);
      Item.On_Activate (On_Overview_Activate'Access);
      Item.Add_Accelerator
        ("activate",
         F.Accel_Group,
         Gdk.Types.Keysyms.GDK_F1,
         0,
         Gtk.Accel_Group.Accel_Visible);
      Gtk.Menu_Item.Gtk_New_With_Mnemonic (Item, "_Send a Prompt");
      Item.Set_Name ("coyote-help-menu");
      Item.On_Button_Press_Event (On_Help_Event'Access);
      Gtk.Menu_Shell.Append (Gtk.Menu_Shell.Gtk_Menu_Shell (Help_Menu), Item);
      Item.On_Activate (On_Send_Help_Activate'Access);
      Gtk.Menu_Item.Gtk_New_With_Mnemonic (Item, "_Manage Sessions");
      Item.Set_Name ("coyote-help-menu");
      Item.On_Button_Press_Event (On_Help_Event'Access);
      Gtk.Menu_Shell.Append (Gtk.Menu_Shell.Gtk_Menu_Shell (Help_Menu), Item);
      Item.On_Activate (On_Session_Help_Activate'Access);
      Gtk.Menu_Item.Gtk_New_With_Mnemonic (Item, "_Agent Controls");
      Item.Set_Name ("coyote-help-menu");
      Item.On_Button_Press_Event (On_Help_Event'Access);
      Gtk.Menu_Shell.Append (Gtk.Menu_Shell.Gtk_Menu_Shell (Help_Menu), Item);
      Item.On_Activate (On_Controls_Help_Activate'Access);
      Item := Make_Item ("_Index", Help_Menu, Help_Mnemonics);
      Item.On_Activate (On_Index_Activate'Access);
      Item := Make_Item ("_Keys & Shortcuts", Help_Menu, Help_Mnemonics);
      Item.On_Activate (On_Keys_Activate'Access);
      Item := Make_Item ("_Product Information", Help_Menu, Help_Mnemonics);
      Item.On_Activate (On_Product_Information_Activate'Access);

      --  ── Conversation view ─────────────────────────────────────────────

      Build_Agents_Tree (F);
      declare
         Pid_Text : constant String :=
           Ada.Strings.Fixed.Trim
             (GNAT.OS_Lib.Pid_To_Integer (GNAT.OS_Lib.Current_Process_Id)'
                Image,
              Ada.Strings.Both);
         Path : constant String := "/tmp/coyote-agent-" & Pid_Text & ".sock";
      begin
         if Ada.Directories.Exists (Path) then
            Ada.Directories.Delete_File (Path);
         end if;
         Coyote_App.Agent_RPC.Service.Start
           (S => F.RPC_Service, Path => Path, Handler => On_RPC_Frame'Access);
         F.RPC_Endpoint := To_Unbounded_String (Path);
         F.RPC_Generation := Natural
           (Coyote_App.Agent_RPC.Service.Generation (F.RPC_Service));
         Ada.Environment_Variables.Set ("COYOTE_RPC_ENDPOINT", Path);
         Ada.Environment_Variables.Set ("COYOTE_RUNTIME_AGENT_ID", "root");
         Ada.Environment_Variables.Set ("COYOTE_PARENT_RUNTIME_AGENT_ID", "");
         Ada.Environment_Variables.Set ("COYOTE_AGENT_LABEL", "main");
      exception
         when others =>
            F.RPC_Endpoint := Null_Unbounded_String;
            Ada.Environment_Variables.Set ("COYOTE_RPC_ENDPOINT", "");
      end;
      Coyote_GUI.Conversation_Stack.Create (F.Stack, F.Win.all'Access);
      Advance_Canvas_Binding (F);
      F.Stack.Set_Response_Image_Handler (Add_Response_Image_To_Canvas'Access);
      F.Stack.Set_Response_Capture_Handler
        (Add_Rendered_Response_To_Canvas'Access);
      Coyote_GUI.Conversation_Stack.Set_Fork_Handler
        (F.Stack, On_Native_Fork'Access);
      Coyote_GUI.Conversation_Stack.Set_Tool_Action_Handler
        (F.Stack, On_Native_Tool_Action'Access);

      declare
         Adj : constant Gtk.Adjustment.Gtk_Adjustment :=
           F.Stack.Widget.Get_Vadjustment;
      begin
         Adj.On_Changed (On_Stack_Adj_Changed'Access);
         Adj.On_Value_Changed (On_Stack_Adj_Value_Changed'Access);
      end;

      F.Stack.Widget.On_Scroll_Event (On_Stack_Scroll'Access);
      F.Outer_Box.Pack_Start
        (F.Stack.Widget, Expand => True, Fill => True, Padding => 0);

      Gtk.Box.Gtk_New_Hbox
        (F.Search_Row, Homogeneous => False, Spacing => 4);
      F.Search_Row.Set_Border_Width (4);
      Gtk.Label.Gtk_New (Search_Label, "_Find:");
      Search_Label.Set_Use_Underline (True);
      Gtk.Label.Gtk_New (F.Search_Count, "");
      Gtk.Search_Entry.Gtk_New (F.Search_Entry);
      Search_Label.Set_Mnemonic_Widget
        (Gtk.Widget.Gtk_Widget (F.Search_Entry));
      F.Search_Entry.Set_Placeholder_Text ("Search conversation");
      F.Search_Entry.Set_Width_Chars (24);
      F.Search_Entry.On_Search_Changed (On_Search_Changed'Access);
      F.Search_Entry.On_Stop_Search (On_Search_Stop'Access);
      F.Search_Entry.On_Next_Match (On_Search_Next_Match'Access);
      F.Search_Entry.On_Previous_Match (On_Search_Previous_Match'Access);
      Gtk.Button.Gtk_New (F.Search_Previous_Button, "_Previous");
      F.Search_Previous_Button.Set_Use_Underline (True);
      F.Search_Previous_Button.On_Clicked (On_Search_Previous'Access);
      Gtk.Button.Gtk_New (F.Search_Next_Button, "_Next");
      F.Search_Next_Button.Set_Use_Underline (True);
      F.Search_Next_Button.On_Clicked (On_Search_Next'Access);
      Gtk.Button.Gtk_New (F.Search_Close_Button, "_Close");
      F.Search_Close_Button.Set_Use_Underline (True);
      F.Search_Close_Button.On_Clicked (On_Search_Close'Access);
      F.Search_Row.Pack_Start
        (Gtk.Widget.Gtk_Widget (Search_Label), False, False, 0);
      F.Search_Row.Pack_Start (F.Search_Entry, True, True, 0);
      F.Search_Row.Pack_Start (F.Search_Count, False, False, 0);
      F.Search_Row.Pack_Start (F.Search_Previous_Button, False, False, 0);
      F.Search_Row.Pack_Start (F.Search_Next_Button, False, False, 0);
      F.Search_Row.Pack_Start (F.Search_Close_Button, False, False, 0);
      F.Search_Row.Set_No_Show_All (True);
      F.Search_Row.Set_Visible (False);
      F.Outer_Box.Pack_Start
        (F.Search_Row, Expand => False, Fill => True, Padding => 0);

      --  ── Conversation / prompt boundary ───────────────────────────────

      Gtk.Separator.Gtk_New_Hseparator (Conversation_Prompt_Sep);
      F.Conversation_Prompt_Sep := Conversation_Prompt_Sep;
      F.Outer_Box.Pack_Start
        (Conversation_Prompt_Sep, Expand => False, Fill => True, Padding => 2);

      --  ── Prompt area ───────────────────────────────────────────────────

      Gtk.Box.Gtk_New_Vbox (Prompt_Box, Homogeneous => False, Spacing => 2);
      Prompt_Box.Set_Border_Width (4);
      F.Prompt_Box := Prompt_Box;
      declare
         Actions, Notice : Gtk.Box.Gtk_Box;
         use Gtk.Cell_Renderer.Cell_Renderer_List;
         Cells : Glist;

         procedure Add
           (Button : out Gtk.Button.Gtk_Button; Label, Name : String)
         is
         begin
            Gtk.Button.Gtk_New_With_Mnemonic (Button, Label);
            Button.Set_Name ("canvas-attachment-" & Name);
            Button.On_Clicked (On_Attachment_Button'Access);
         end Add;
      begin
         Gtk.Box.Gtk_New_Vbox (F.Attachment_Panel, False, 2);
         F.Attachment_Panel.Set_No_Show_All (True);
         Gtk.Box.Gtk_New_Hbox (Actions, False, 4);
         Gtk.Label.Gtk_New_With_Mnemonic (F.Attachment_Label, "_Attachments:");
         Gtk.Combo_Box_Text.Gtk_New (F.Attachment_Choice);
         F.Attachment_Choice.Set_Name ("canvas-attachment-choice");
         --  Set before inserting rows so the cell area measures them with
         --  a shrinkable minimum rather than the full revision label.
         Cells := F.Attachment_Choice.Get_Cells;
         Pango.Layout.Set_Property
           (Get_Data (Cells), Gtk.Cell_Renderer_Text.Ellipsize_Property,
            Pango.Layout.Ellipsize_End);
         Free (Cells);
         F.Attachment_Choice.Set_Popup_Fixed_Width (False);
         F.Attachment_Choice.On_Changed (On_Attachment_Changed'Access);
         F.Attachment_Label.Set_Mnemonic_Widget (F.Attachment_Choice);
         Actions.Pack_Start (F.Attachment_Label, False, False, 0);
         Actions.Pack_Start (F.Attachment_Choice, True, True, 0);
         Add (F.Attachment_Up, "Move _Up", "up");
         Add (F.Attachment_Down, "Move _Down", "down");
         Add (F.Attachment_Remove, "_Remove", "remove");
         Add (F.Attachment_Show, "Sho_w in Canvas", "show");
         Actions.Pack_Start (F.Attachment_Up, False, False, 0);
         Actions.Pack_Start (F.Attachment_Down, False, False, 0);
         Actions.Pack_Start (F.Attachment_Remove, False, False, 0);
         Actions.Pack_Start (F.Attachment_Show, False, False, 0);
         F.Attachment_Panel.Pack_Start (Actions, False, False, 0);
         Gtk.Box.Gtk_New_Hbox (Notice, False, 4);
         Gtk.Label.Gtk_New (F.Attachment_Note);
         F.Attachment_Note.Set_Xalign (0.0);
         F.Attachment_Note.Set_Line_Wrap (True);
         Notice.Pack_Start (F.Attachment_Note, True, True, 0);
         Add (F.Attachment_Restore, "Res_tore Draft", "restore");
         F.Attachment_Restore.Set_No_Show_All (True);
         Notice.Pack_End (F.Attachment_Restore, False, False, 0);
         F.Attachment_Panel.Pack_Start (Notice, False, False, 0);
         Actions.Show_All;
         Notice.Show_All;
         Prompt_Box.Pack_Start (F.Attachment_Panel, False, False, 0);
         Update_Attachments (F);
         Coyote_GUI.Canvas.Set_Attach_Handler (F.Canvas_Window, Stage_Attachments'Access);
         Coyote_GUI.Canvas.Set_Product_Handler
           (F.Canvas_Window, Show_Product_Information'Access);
      end;

      Gtk.Text_View.Gtk_New (F.Prompt_View);
      F.Prompt_View.Set_Name ("coyote-help-prompt");
      F.Prompt_View.On_Button_Press_Event (On_Help_Event'Access);
      F.Prompt_View.Set_Wrap_Mode (Wrap_Word_Char);
      F.Prompt_View.Set_Left_Margin (4);
      F.Prompt_View.Set_Right_Margin (4);
      F.Prompt_View.Set_Pixels_Above_Lines (2);
      F.Prompt_View.Set_Pixels_Below_Lines (2);
      F.Prompt_View.On_Key_Press_Event (On_Prompt_Key_Press'Access);
      F.Prompt_View.On_Button_Press_Event (On_Prompt_Button_Press'Access);
      Apply_Zoom (F);

      F.Prompt_Buf := F.Prompt_View.Get_Buffer;
      F.Prompt_Buf.On_Changed (On_Prompt_Changed'Access);

      Gtk.Box.Gtk_New_Hbox (Bottom_Box, Homogeneous => False, Spacing => 4);
      Bottom_Box.Set_Name ("coyote-help-controls");
      Bottom_Box.Pack_Start
        (F.Prompt_View, Expand => True, Fill => True, Padding => 2);

      Gtk.Button.Gtk_New_From_Icon_Name
        (F.Send_Btn, "mail-send", Gtk.Enums.Icon_Size_Button);
      F.Send_Btn.Set_Name ("coyote-help-controls");
      F.Send_Btn.On_Button_Press_Event (On_Help_Event'Access);
      F.Send_Btn.Set_Label ("_Send");
      F.Send_Btn.Set_Use_Underline (True);
      F.Send_Btn.Set_Always_Show_Image (True);
      F.Send_Btn.On_Clicked (On_Send_Clicked'Access);
      F.Send_Btn.Set_Tooltip_Text
        ("Send prompt (Enter; Shift+Enter for new line)");
      Bottom_Box.Pack_Start
        (F.Send_Btn, Expand => False, Fill => False, Padding => 2);

      Gtk.Button.Gtk_New_From_Icon_Name
        (F.Stop_Btn, "process-stop", Gtk.Enums.Icon_Size_Button);
      F.Stop_Btn.Set_Name ("coyote-help-controls");
      F.Stop_Btn.On_Button_Press_Event (On_Help_Event'Access);
      F.Stop_Btn.Set_Label ("St_op");
      F.Stop_Btn.Set_Use_Underline (True);
      F.Stop_Btn.Set_Always_Show_Image (True);
      F.Stop_Btn.On_Clicked (On_Stop_Btn_Clicked'Access);
      F.Stop_Btn.Set_Tooltip_Text ("Stop agent (Agent > Stop)");
      Apply_Agent_Menu_Sensitivity (F);
      Bottom_Box.Pack_Start
        (F.Stop_Btn, Expand => False, Fill => False, Padding => 2);

      Prompt_Box.Pack_Start
        (Bottom_Box, Expand => True, Fill => True, Padding => 0);
      declare
         Dictation_Row : Gtk.Box.Gtk_Box;
      begin
         Gtk.Box.Gtk_New_Hbox (Dictation_Row, False, 4);
         Gtk.Button.Gtk_New_From_Icon_Name
           (F.Dictate_Btn, "audio-input-microphone-symbolic",
            Gtk.Enums.Icon_Size_Button);
         F.Dictate_Btn.Set_Label ("Dictate");
         F.Dictate_Btn.Set_Always_Show_Image (True);

         Gtk.Button.Gtk_New_From_Icon_Name
           (F.Dictation_Stop, "document-edit-symbolic",
            Gtk.Enums.Icon_Size_Button);
         F.Dictation_Stop.Set_Label ("Stop & Transcribe");
         F.Dictation_Stop.Set_Always_Show_Image (True);

         Gtk.Button.Gtk_New_From_Icon_Name
           (F.Dictation_Save, "document-save-symbolic",
            Gtk.Enums.Icon_Size_Button);
         F.Dictation_Save.Set_Label ("Save WAV");
         F.Dictation_Save.Set_Always_Show_Image (True);
         --  Keep the two mutually exclusive actions in one visual slot.
         F.Dictation_Stop.Set_No_Show_All (True);
         F.Dictation_Save.Set_No_Show_All (True);

         Gtk.Button.Gtk_New_From_Icon_Name
           (F.Dictation_Cancel, "window-close-symbolic",
            Gtk.Enums.Icon_Size_Button);
         F.Dictation_Cancel.Set_Label ("Cancel Dictation");
         F.Dictation_Cancel.Set_Always_Show_Image (True);

         Gtk.Label.Gtk_New (F.Dictation_Label, "");
         F.Dictation_Label.Set_Xalign (0.0);
         F.Dictation_Label.Set_Line_Wrap (True);
         F.Dictation_Label.Set_Line_Wrap_Mode
           (Pango.Enums.Pango_Wrap_Word_Char);
         F.Dictate_Btn.On_Clicked (On_Dictate'Access);
         F.Dictation_Stop.On_Clicked (On_Dictation_Stop'Access);
         F.Dictation_Save.On_Clicked (On_Dictation_Save'Access);
         F.Dictation_Cancel.On_Clicked (On_Dictation_Cancel'Access);
         Dictation_Row.Pack_Start (F.Dictate_Btn, False, False, 0);
         Dictation_Row.Pack_Start (F.Dictation_Stop, False, False, 0);
         Dictation_Row.Pack_Start (F.Dictation_Save, False, False, 0);
         Dictation_Row.Pack_Start (F.Dictation_Cancel, False, False, 0);
         Prompt_Box.Pack_Start (Dictation_Row, False, True, 0);
         Prompt_Box.Pack_Start (F.Dictation_Label, False, True, 0);
         Dictation.Reset;
         F.Dictation_Model := To_Unbounded_String
           (Dictation_Settings.Load_Model);
         F.Dictation_Require_ZDR := Dictation_Settings.Load_Require_ZDR;
         Update_Dictation (F);
      end;
      F.Outer_Box.Pack_Start
        (Prompt_Box, Expand => False, Fill => False, Padding => 2);

      --  ── Prompt / status boundary ──────────────────────────────────────

      Gtk.Separator.Gtk_New_Hseparator (Prompt_Status_Sep);
      F.Prompt_Status_Sep := Prompt_Status_Sep;
      F.Outer_Box.Pack_Start
        (Prompt_Status_Sep, Expand => False, Fill => True, Padding => 2);

      --  ── Status bar ────────────────────────────────────────────────────

      declare
         use Gtk.Enums;
         Groups, Activity, Models, Session : Gtk.Flow_Box.Gtk_Flow_Box;
         Context_Box : Gtk.Box.Gtk_Box;
         Cache_Reuse_Box : Gtk.Box.Gtk_Box;
         use Coyote_GUI.Footer_Group;

         procedure Add_Group (Group : out Gtk.Flow_Box.Gtk_Flow_Box) is
         begin
            Coyote_GUI.Footer_Group.Gtk_New (Group);
            Group.Set_Column_Spacing (16);
            Group.Set_Row_Spacing (4);
            Add_Cell (Groups, Group);
         end Add_Group;



         procedure Add_Field
           (Group : Gtk.Flow_Box.Gtk_Flow_Box; Id : Status_Field;
            Caption : String)
         is
            Cell  : Gtk.Box.Gtk_Box;
            Field : Gtk.Label.Gtk_Label renames F.Footer_Fields (Id);
            Label : Gtk.Label.Gtk_Label renames F.Footer_Captions (Id);
         begin
            Coyote_GUI.Footer_Fields.New_Text
              (Cell, Label, Field, Caption, Selectable => True);
            Label.Set_Mnemonic_Widget (Field);
            Field.Set_Name ("coyote-help-status");
            Field.On_Button_Press_Event (On_Help_Event'Access);
            Set_Footer_Value (Field, "");
            Add_Cell (Group, Cell);
         end Add_Field;
      begin
         Gtk.Box.Gtk_New_Vbox (Status_Box, False, 0);
         Status_Box.Set_Border_Width (4);
         F.Status_Box := Status_Box;
         Gtk.Event_Box.Gtk_New (Status_Help);
         Status_Help.Set_Name ("coyote-help-status");
         Status_Help.Add_Events (Gdk.Event.Button_Press_Mask);
         Status_Help.On_Button_Press_Event (On_Help_Event'Access);
         Gtk.Box.Gtk_New_Vbox (F.Status_Content_Box, False, 0);
         Status_Help.Add (F.Status_Content_Box);
         Status_Box.Pack_Start (Status_Help, False, True, 0);

         Coyote_GUI.Footer_Group.Gtk_New (Groups);
         --  Space groups farther apart than the fields they contain.
         Groups.Set_Column_Spacing (24);
         Groups.Set_Row_Spacing (4);
         F.Status_Content_Box.Pack_Start
           (Groups, Expand => False, Fill => True, Padding => 0);

         Add_Group (Activity);
         Add_Field (Activity, Lifecycle_Status, "Status");
         Add_Field (Activity, Tool_Counts, "Tools");
         Coyote_GUI.Footer_Fields.New_Context
           (Context_Box, F.Context_Caption, F.Context_Progress,
            F.Context_Readout);
         F.Context_Caption.Set_Mnemonic_Widget (F.Context_Progress);
         Add_Cell (Activity, Context_Box);
         Coyote_GUI.Footer_Fields.New_Meter
           (Cache_Reuse_Box, F.Cache_Reuse_Caption, F.Cache_Reuse_Progress,
            F.Cache_Reuse_Readout, "Cache reuse rate");
         F.Cache_Reuse_Caption.Set_Mnemonic_Widget (F.Cache_Reuse_Progress);
         Add_Cell (Activity, Cache_Reuse_Box);

         Add_Group (Models);
         Add_Field (Models, Current_Model, "Current model");
         Add_Field (Models, Thinking_Level, "Thinking");
         Add_Field (Models, Subagent_Model, "Subagent model");
         Add_Field (Models, Subagent_Thinking, "Subagent thinking");
         Add_Field (Models, Sandbox_Profile, "Sandbox");
         Add_Group (Session);
         Add_Field (Session, Working_Directory, "Working directory");
         Add_Field (Session, Session_Identifier, "Session");

         F.Outer_Box.Pack_Start (Status_Box, False, True, 0);
         Show_Selected_Agent_Status (F);
         Apply_Zoom (F);
      end;

      --  ── Show and register idle drain ──────────────────────────────────

      F.Win.Set_Focus_On_Map (not Pop_Under);
      F.Win.Show_All;
      F.Agents_Window.Show_All;
      if not Pop_Under then
         F.Prompt_View.Grab_Focus;
      end if;

   end Create;

   --  ── Frontend.Instance overrides ───────────────────────────────────────

   overriding function Steering_Inbox (F : in out Instance)
      return access LLM.Steering.Inbox is
   begin
      return F.Root_Steering'Unchecked_Access;
   end Steering_Inbox;

   overriding procedure Report_Steering
     (F          : in out Instance;
      Request_Id : String;
      Status     : LLM.Steering.Delivery_Status;
      Reason     : String := "")
   is
      U : Coyote_GUI.Update;
   begin
      U.Kind := Coyote_GUI.Steering_Result;
      U.Text := To_Unbounded_String (Request_Id);
      U.Text2 := To_Unbounded_String
        ((case Status is
             when LLM.Steering.Applied  => "applied",
             when LLM.Steering.Rejected => "rejected"));
      U.Text3 := To_Unbounded_String (Reason);
      Enqueue_Update (F, U);
   end Report_Steering;

   overriding procedure Set_Source_Directory
     (F : in out Instance; Directory : String)
   is
      U : Coyote_GUI.Update;
   begin
      U.Kind := Coyote_GUI.Set_Source_Directory;
      U.Text := To_Unbounded_String (Directory);
      U.Runtime_Agent_Id := F.Root_Agent_Id;
      Enqueue_Update (F, U);
   end Set_Source_Directory;

   overriding procedure Set_Status (F : in out Instance; Text : String) is
      U : Coyote_GUI.Update;
   begin
      U.Kind := Coyote_GUI.Set_Status;
      U.Text := To_Unbounded_String (Text);
      U.Runtime_Agent_Id := F.Root_Agent_Id;
      Enqueue_Update (F, U);
   end Set_Status;

   overriding procedure Set_Status_Snapshot
     (F          : in out Instance;
      Text       :        String;
      Snapshot   :        Coyote_GUI.Status_Snapshot;
      Plain_Text :        String)
   is
      pragma Unreferenced (Plain_Text);
      U : Coyote_GUI.Update;
   begin
      U.Kind := Coyote_GUI.Set_Status_Snapshot;
      U.Text := To_Unbounded_String (Text);
      U.Snapshot := Snapshot;
      Enqueue_Update (F, U);
   end Set_Status_Snapshot;

   procedure Publish_Subagent_Settings
     (F                   : in out Instance;
      Spec                : String;
      Thinking            : String;
      Model_Overridden    : Boolean;
      Thinking_Overridden : Boolean)
   is
      function Readout (Value : String; Overridden : Boolean) return String is
        (Value & (if Overridden and then Value'Length > 0 then " (Override)"
                  else ""));
      U : Coyote_GUI.Update;
   begin
      U.Kind := Coyote_GUI.Set_Subagent_Settings_Readout;
      U.Text := To_Unbounded_String (Readout (Spec, Model_Overridden));
      U.Text2 := To_Unbounded_String (Readout (Thinking, Thinking_Overridden));
      Enqueue_Update (F, U);
   end Publish_Subagent_Settings;

   overriding procedure Set_Context_Progress
     (F              : in out Instance;
      Context_Tokens :        Natural;
      Context_Window :        Natural)
   is
      U : Coyote_GUI.Update;
   begin
      U.Kind           := Coyote_GUI.Set_Context_Progress;
      U.Context_Tokens := Context_Tokens;
      U.Context_Window := Context_Window;
      Enqueue_Update (F, U);
   end Set_Context_Progress;

   procedure Set_Mode (F : in out Instance; Mode : Run_Mode) is
      U : Coyote_GUI.Update;
   begin
      U.Kind := Coyote_GUI.Set_Mode;
      U.Mode := Coyote_GUI.Run_Mode'Val (Run_Mode'Pos (Mode));
      Enqueue_Update (F, U);
   end Set_Mode;

   overriding procedure Begin_Request
     (F    : in out Instance;
      Text :        String;
      Kind :    Coyote_App.Frontend.Request_Kind := Coyote_App.Frontend.Prompt)
   is
      U : Coyote_GUI.Update;
   begin
      U.Kind   := Coyote_GUI.Begin_Request;
      U.Text   := To_Unbounded_String (Text);
      U.R_Kind :=
        Coyote_GUI.Request_Kind'Val
          (Coyote_App.Frontend.Request_Kind'Pos (Kind));
      Enqueue_Update (F, U);
   end Begin_Request;

   overriding procedure Begin_Image_Request
     (F : in out Instance; Text : String;
      Images : LLM.Types.User_Images.Vector;
      Kind : Coyote_App.Frontend.Request_Kind := Coyote_App.Frontend.Prompt)
   is
      U : Coyote_GUI.Update;
   begin
      U.Kind := Coyote_GUI.Begin_Request;
      U.Text := To_Unbounded_String (Text);
      U.Images := Images;
      U.R_Kind :=
        Coyote_GUI.Request_Kind'Val
          (Coyote_App.Frontend.Request_Kind'Pos (Kind));
      Enqueue_Update (F, U);
   end Begin_Image_Request;

   procedure Canvas_Model (F : in out Instance; Supported : Boolean) is
      U : Coyote_GUI.Update;
   begin
      U.Kind := Coyote_GUI.Canvas_Model;
      U.Enabled := Supported;
      Enqueue_Update (F, U);
   end Canvas_Model;

   procedure Canvas_Prompt_Result
     (F : in out Instance; Session : String; Request_Id : Natural;
      Accepted : Boolean) is
      U : Coyote_GUI.Update;
   begin
      U.Kind := Coyote_GUI.Canvas_Prompt_Result;
      U.Text := To_Unbounded_String (Session);
      U.Request_Id := Request_Id;
      U.Enabled := Accepted;
      Enqueue_Update (F, U);
   end Canvas_Prompt_Result;

   overriding procedure Append_Text (F : in out Instance; Text : String) is
      U : Coyote_GUI.Update;
   begin
      U.Kind := Coyote_GUI.Append_Text;
      U.Text := To_Unbounded_String (Text);
      Enqueue_Update (F, U);
   end Append_Text;

   overriding procedure End_Text_Block (F : in out Instance) is
      U : Coyote_GUI.Update;
   begin
      U.Kind := Coyote_GUI.End_Text_Block;
      Enqueue_Update (F, U);
   end End_Text_Block;

   overriding procedure End_Response (F : in out Instance) is
      U : Coyote_GUI.Update;
   begin
      U.Kind := Coyote_GUI.End_Response;
      Enqueue_Update (F, U);
   end End_Response;

   overriding procedure End_Step (F : in out Instance) is
      U : Coyote_GUI.Update;
   begin
      U.Kind := Coyote_GUI.End_Step;
      Enqueue_Update (F, U);
   end End_Step;

   overriding procedure Begin_Thinking (F : in out Instance) is
      U : Coyote_GUI.Update;
   begin
      U.Kind := Coyote_GUI.Begin_Thinking;
      Enqueue_Update (F, U);
   end Begin_Thinking;

   overriding procedure Append_Thinking (F : in out Instance; Text : String) is
      U : Coyote_GUI.Update;
   begin
      U.Kind := Coyote_GUI.Append_Thinking;
      U.Text := To_Unbounded_String (Text);
      Enqueue_Update (F, U);
   end Append_Thinking;

   overriding procedure End_Thinking (F : in out Instance) is
      U : Coyote_GUI.Update;
   begin
      U.Kind := Coyote_GUI.End_Thinking;
      Enqueue_Update (F, U);
   end End_Thinking;

   overriding procedure Begin_Tool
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
      Initial_Status   :        Tool_Status := Running)
   is
      U : Coyote_GUI.Update;
   begin
      U.Kind      := Coyote_GUI.Begin_Tool;
      U.Text      := To_Unbounded_String (Name);
      U.Text2     := To_Unbounded_String (Args_Json);
      U.Text3     := To_Unbounded_String (Session_Id);
      U.Text4     := To_Unbounded_String (Tool_Id);
      U.Text5     := To_Unbounded_String (Model);
      U.Text6     := To_Unbounded_String (Source_Directory);
      U.Text7     := To_Unbounded_String (Session_Start);
      U.Tool_Turn := Turn_Index;
      U.Tool_Call := Call_In_Turn;
      U.T_Status  :=
        Coyote_GUI.Tool_Status'Val (Tool_Status'Pos (Initial_Status));
      Enqueue_Update (F, U);
   end Begin_Tool;

   overriding procedure Set_Tool_Status
     (F : in out Instance; Tool_Id : String; Status : Tool_Status)
   is
      U : Coyote_GUI.Update;
   begin
      U.Kind     := Coyote_GUI.Set_Tool_Status;
      U.Text     := To_Unbounded_String (Tool_Id);
      U.T_Status := Coyote_GUI.Tool_Status'Val (Tool_Status'Pos (Status));
      Enqueue_Update (F, U);
   end Set_Tool_Status;

   overriding procedure End_Tool
     (F           : in out Instance;
      Tool_Id     :        String;
      Status      :        Tool_End_Status;
      Result_Text :        String := "";
      Media_Type  :        String := "")
   is
      U : Coyote_GUI.Update;
   begin
      U.Kind     := Coyote_GUI.End_Tool;
      U.Text     := To_Unbounded_String (Tool_Id);
      U.Text2    := To_Unbounded_String (Result_Text);
      U.Text3    := To_Unbounded_String (Media_Type);
      U.T_Status :=
        Coyote_GUI.Tool_End_Status'Val (Tool_End_Status'Pos (Status));
      Enqueue_Update (F, U);
   end End_Tool;

   overriding procedure Append_Turn_Footer
     (F       : in out Instance;
      Text    :        String;
      Kind    :        Coyote_App.Frontend.Footer_Kind :=
        Coyote_App.Frontend.Final_Footer;
      Summary :        String                          := "";
      Data    :        Coyote_Turn_Summaries.Snapshot :=
        (others => <>))
   is
      U : Coyote_GUI.Update;
   begin
      U.Kind         := Coyote_GUI.Append_Turn_Footer;
      U.Text         := To_Unbounded_String (Text);
      U.Text2        := To_Unbounded_String (Summary);
      U.Turn_Summary := Data;
      U.F_Kind       :=
        Coyote_GUI.Footer_Kind'Val
          (Coyote_App.Frontend.Footer_Kind'Pos (Kind));
      Enqueue_Update (F, U);
   end Append_Turn_Footer;

   overriding procedure Complete_Request
     (F : in out Instance; Status : Coyote_App.Frontend.Completion_Status)
   is
      U : Coyote_GUI.Update;
   begin
      U.Kind     := Coyote_GUI.Complete_Request;
      U.C_Status :=
        Coyote_GUI.Completion_Status'Val
          (Coyote_App.Frontend.Completion_Status'Pos (Status));
      Enqueue_Update (F, U);
   end Complete_Request;

   overriding procedure Append_Fork_Action
     (F      : in out Instance;
      UUID   :        String;
      Turn_N :        Positive;
      Step_N :        Natural := 0)
   is
      U : Coyote_GUI.Update;
   begin
      U.Kind  := Coyote_GUI.Append_Action_Strip;
      --  Label: "Fork @ turn N" or "Fork @ turn N/S"
      U.Text  :=
        To_Unbounded_String
          ("  [Fork @ " & Natural_Image (Turn_N)
           & (if Step_N > 0 then "/" & Natural_Image (Step_N) else "") & "]");
      U.Text2 := To_Unbounded_String (UUID);
      U.Text3 := To_Unbounded_String (Natural_Image (Turn_N));
      U.Text4 := To_Unbounded_String (Natural_Image (Step_N));
      Enqueue_Update (F, U);
   end Append_Fork_Action;

   overriding procedure Append_Notice
     (F : in out Instance; Kind : Notice_Kind; Text : String)
   is
      U : Coyote_GUI.Update;
   begin
      U.Kind   := Coyote_GUI.Append_Notice;
      U.Text   := To_Unbounded_String (Text);
      U.N_Kind := Coyote_GUI.Notice_Kind'Val (Notice_Kind'Pos (Kind));
      Enqueue_Update (F, U);
   end Append_Notice;

   overriding procedure Show_Detail
     (F : in out Instance; Title : String; Content : String)
   is
      U : Coyote_GUI.Update;
   begin
      U.Kind  := Coyote_GUI.Show_Detail;
      U.Text  := To_Unbounded_String (Title);
      U.Text2 := To_Unbounded_String (Content);
      Enqueue_Update (F, U);
   end Show_Detail;

   function Read_Item (F : in out Instance) return Coyote_GUI.Prompt_Queue.Item
   is
      Result : Coyote_GUI.Prompt_Queue.Item;
   begin
      F.PQ.Dequeue (Result);
      return Result;
   end Read_Item;

   overriding function Read_Prompt (F : in out Instance) return String is
      It : constant Coyote_GUI.Prompt_Queue.Item := Read_Item (F);
   begin
      case It.Kind is
         when User_Prompt =>
            return Ada.Strings.Unbounded.To_String (It.Text);
         when Shutdown_Item =>
            return "";
         when others =>
            --  Commands are not representable as plain strings;
            --  callers in the GUI path should use Read_Item instead.
            return "";
      end case;
   end Read_Prompt;

   overriding procedure Shutdown (F : in out Instance) is
      U : Coyote_GUI.Update;
   begin
      Dictation.Shutdown;
      Stop_RPC_Service (F);
      F.PQ.Shutdown;
      U.Kind := Coyote_GUI.Shutdown;
      Enqueue_Update (F, U);
   end Shutdown;

   --  ── GUI-specific ──────────────────────────────────────────────────────

   procedure Set_Stats_Summary
     (F : in out Instance; Stats : Coyote_GUI.Session_Stats_Record)
   is
      U : Coyote_GUI.Update;
   begin
      U.Kind  := Coyote_GUI.Set_Stats;
      U.Stats := Stats;
      Enqueue_Update (F, U);
   end Set_Stats_Summary;

   procedure Register_Session
     (F : in out Instance; S : access LLM.Agent.Session)
   is
   begin
      F.Agent_Sess.Set (S);
   end Register_Session;

   procedure Request_Model_Refresh (F : in out Instance) is
   begin
      F.PQ.Enqueue
        ((Refresh_Models, Target_Agent_Id => F.Root_Agent_Id));
   end Request_Model_Refresh;

   procedure Publish_Model_Registry
     (F : in out Instance;
      Models : LLM.Model_Registry.Model_Info_Vectors.Vector)
   is
      U : Coyote_GUI.Update;
   begin
      U.Kind   := Coyote_GUI.Model_Registry_Refreshed;
      U.Models := Models;
      Enqueue_Update (F, U);
   end Publish_Model_Registry;

   procedure Set_Session_Identity
     (F : in out Instance; Session_Id : String; Canvas_Parent : String := "";
      Canvas_File : String := ""; Enable_Canvas_Import : Boolean := False) is
      U : Coyote_GUI.Update;
   begin
      U.Kind := Coyote_GUI.Set_Session_Identity;
      U.Text := To_Unbounded_String (Session_Id);
      U.Text2 := To_Unbounded_String (Canvas_Parent);
      U.Text3 := To_Unbounded_String (Canvas_File);
      U.Enabled := Enable_Canvas_Import;
      Enqueue_Update (F, U);
   end Set_Session_Identity;

   function Canvas_Target (F : Instance; Session_Id : String)
      return Coyote_Canvas.Import_Service.Endpoint is
     (F.Canvas_Publication.Get (Session_Id));

   procedure Await_Canvas_Target
     (F : in out Instance; Session_Id : String;
      Target : out Coyote_Canvas.Import_Service.Endpoint) is
   begin
      select
         F.Canvas_Publication.Await (Session_Id, Target);
      or
         delay 1.0;
         Target := (others => Null_Unbounded_String);
      end select;
   end Await_Canvas_Target;

   procedure Resume_Canvas (F : in out Instance) is
      U : Coyote_GUI.Update;
   begin
      U.Kind := Coyote_GUI.Resume_Canvas;
      Enqueue_Update (F, U);
   end Resume_Canvas;

   procedure Clear_Stats (F : in out Instance) is
      U : Coyote_GUI.Update;
   begin
      U.Kind := Coyote_GUI.Clear_Stats;
      Enqueue_Update (F, U);
   end Clear_Stats;

   procedure Show_Sandbox_Profiles (F : in out Instance) is
   begin
      if not Coyote_GUI.Sandbox_Profile_Window.Is_Created
          (F.Sandbox_Profile_Window)
      then
         Coyote_GUI.Sandbox_Profile_Window.Create
           (S               => F.Sandbox_Profile_Window,
            Main_Window     => F.Win.all'Access,
            Prompt_Queue    => F.PQ'Access,
            Target_Agent_Id => To_String (F.Selected_Agent_Id));
      end if;
      Coyote_GUI.Sandbox_Profile_Window.Set_Target_Agent
        (F.Sandbox_Profile_Window, To_String (F.Selected_Agent_Id));
      Coyote_GUI.Sandbox_Profile_Window.Set_Use_Profile_Handler
        (F.Sandbox_Profile_Window, On_Use_Sandbox_Profile'Access);
      Coyote_GUI.Sandbox_Profile_Window.Refresh (F.Sandbox_Profile_Window);
      Coyote_GUI.Sandbox_Profile_Window.Show (F.Sandbox_Profile_Window);
   end Show_Sandbox_Profiles;

   procedure Show_Providers (F : in out Instance) is
   begin
      if not Coyote_GUI.Providers_Window.Is_Created (F.Providers_Window)
      then
         Coyote_GUI.Providers_Window.Create
           (S            => F.Providers_Window,
            Main_Window  => F.Win.all'Access,
            Prompt_Queue => F.PQ'Access);
      end if;
      Coyote_GUI.Providers_Window.Refresh (F.Providers_Window);
      Coyote_GUI.Providers_Window.Show (F.Providers_Window);
   end Show_Providers;

   procedure Reset_Agents (F : in out Instance) is
      use Coyote_App.Agent_RPC.Service;
      U : Coyote_GUI.Update;
   begin
      if Is_Running (F.RPC_Service) then
         declare
            --  Never reuse an endpoint inherited by an earlier worker.
            Path : constant String := "/tmp/coyote-agent-"
              & Ada.Strings.Fixed.Trim
                  (GNAT.OS_Lib.Pid_To_Integer
                     (GNAT.OS_Lib.Current_Process_Id)'Image,
                   Ada.Strings.Both)
              & "-" & Natural_Image
                  (Natural (Generation (F.RPC_Service)) + 1) & ".sock";
         begin
            Rotate (F.RPC_Service, Path, On_RPC_Rotate'Access);
            F.RPC_Endpoint := To_Unbounded_String (Path);
            Ada.Environment_Variables.Set ("COYOTE_RPC_ENDPOINT", Path);
         exception
            when Ex : Service_Error =>
               --  The durable session is already loaded. Fail closed rather
               --  than leaving its old workers and presentation attached.
               Detach (F.RPC_Service, On_RPC_Rotate'Access);
               F.RPC_Endpoint := Null_Unbounded_String;
               Ada.Environment_Variables.Set ("COYOTE_RPC_ENDPOINT", "");
               F.Append_Notice
                 (Warning, "Worker RPC disabled for this session: "
                  & Ada.Exceptions.Exception_Message (Ex));
         end;
      else
         --  Even when RPC startup was unavailable, discard session history.
         U.Kind := Coyote_GUI.Reset_Agents;
         Enqueue_Update (F, U);
      end if;
   end Reset_Agents;

   procedure Clear_Conversation (F : in out Instance) is
      U : Coyote_GUI.Update;
   begin
      if F.Search_Row /= null and then F.Search_Row.Get_Visible then
         Hide_Search (F);
      end if;
      U.Kind := Coyote_GUI.Clear_Conversation;
      Enqueue_Update (F, U);
   end Clear_Conversation;

   procedure Set_Debug_Logging (F : in out Instance; Enabled : Boolean) is
   begin
      F.Stack.Set_Debug_Logging (Enabled);
   end Set_Debug_Logging;

   procedure Set_Completion_Notifications
     (F : in out Instance; Enabled : Boolean)
   is
      U : Coyote_GUI.Update;
   begin
      U.Kind    := Coyote_GUI.Set_Completion_Notifications;
      U.Enabled := Enabled;
      Enqueue_Update (F, U);
   end Set_Completion_Notifications;

   procedure Notify_Completion (F : in out Instance) is
      U : Coyote_GUI.Update;
   begin
      U.Kind := Coyote_GUI.Completion_Notification;
      Enqueue_Update (F, U);
   end Notify_Completion;

end Coyote_App.Frontend.GUI;
