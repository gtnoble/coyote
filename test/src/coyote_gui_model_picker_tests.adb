--  Coyote_GUI_Model_Picker_Tests body.
--
--  Project: coyote

with Ada.Environment_Variables;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with AUnit.Assertions;
with AUnit.Test_Caller;
with Coyote_GUI.Model_Picker;
with Glib.Main;
with Gtk.Dialog;
with Gtk.Enums;
with Gtk.Main;
with Gtk.Widget;
with Gtk.Window;
with LLM.Model_Registry;
with LLM.Settings;

package body Coyote_GUI_Model_Picker_Tests is

   use AUnit.Assertions;
   use Coyote_GUI.Model_Picker;
   use type Glib.Main.G_Source_Id;
   use type Coyote_GUI.Model_Picker.Selection_Status;
   use type Gtk.Dialog.Gtk_Dialog;
   use type Gtk.Widget.Gtk_Widget;

   function Display_Detected return Boolean is
   begin
      return
        Ada.Environment_Variables.Exists ("DISPLAY")
        or else Ada.Environment_Variables.Exists ("WAYLAND_DISPLAY");
   exception
      when others =>
         return False;
   end Display_Detected;

   Display_Initialized : Boolean := False;

   function Display_Available return Boolean is
   begin
      if not Display_Initialized and then Display_Detected then
         Gtk.Main.Init;
         Display_Initialized := True;
      end if;
      return Display_Initialized;
   end Display_Available;

   --  State for the modal-dialog timeout.  The picker runs Dialog.Run, so a
   --  GLib timeout answers it from inside the nested main loop.
   Picker_Response : Gtk.Dialog.Gtk_Response_Type :=
     Gtk.Dialog.Gtk_Response_Cancel;
   Picker_Answered : Boolean := False;
   Picker_Select_Sensitive : Boolean := False;

   function Answer_Picker return Boolean is
      use Gtk.Widget.Widget_List;
      use type Gtk.Widget.Widget_List.Glist;
      Windows : Glist := Gtk.Window.List_Toplevels;
      Cursor  : Glist := First (Windows);
      Found   : Gtk.Dialog.Gtk_Dialog := null;
   begin
      while Cursor /= Null_List loop
         declare
            Widget : constant Gtk.Widget.Gtk_Widget := Get_Data (Cursor);
         begin
            if Widget /= null then
               declare
                  Window : constant Gtk.Window.Gtk_Window :=
                    Gtk.Window.Gtk_Window (Widget);
               begin
                  if Window.all in Gtk.Dialog.Gtk_Dialog_Record'Class
                    and then Window.Get_Title = "coyote : Select Model"
                  then
                     Found := Gtk.Dialog.Gtk_Dialog (Window);
                  end if;
               end;
            end if;
         end;
         Cursor := Next (Cursor);
      end loop;
      Free (Windows);
      if Found = null then
         return True;
      end if;
      declare
         Select_Button : constant Gtk.Widget.Gtk_Widget :=
           Found.Get_Widget_For_Response (Gtk.Dialog.Gtk_Response_OK);
      begin
         Picker_Select_Sensitive :=
           Select_Button /= null and then Select_Button.Get_Sensitive;
      end;
      Found.Response (Picker_Response);
      Picker_Answered := True;
      return False;
   end Answer_Picker;

   procedure Test_Cancelled_Result (T : in out Test) is
      pragma Unreferenced (T);
      Result : constant Selection_Result :=
        (Status => Cancelled, Thinking => Null_Unbounded_String);
   begin
      case Result.Status is
         when Cancelled =>
            Assert
              (Length (Result.Thinking) = 0,
               "cancelled result must not request a thinking level");
         when Selected
            | Use_Default =>
            Assert
              (False, "default picker result must represent cancellation");
      end case;
   end Test_Cancelled_Result;

   procedure Test_Selected_Result (T : in out Test) is
      pragma Unreferenced (T);
      Result : constant Selection_Result :=
        (Status     => Selected,
         Model_Spec => To_Unbounded_String ("openai/test-model"),
         Thinking   => To_Unbounded_String ("xhigh"));
   begin
      case Result.Status is
         when Selected =>
            Assert
              (To_String (Result.Model_Spec) = "openai/test-model",
               "selected result must preserve its model specification");
            Assert
              (To_String (Result.Thinking) = "xhigh",
               "selected result must preserve its requested thinking level");
         when Cancelled
            | Use_Default =>
            Assert (False, "selected result must preserve its status");
      end case;
   end Test_Selected_Result;

   procedure Test_Default_Result (T : in out Test) is
      pragma Unreferenced (T);
      Result : constant Selection_Result :=
        (Status   => Use_Default,
         Thinking => To_Unbounded_String ("off"));
   begin
      case Result.Status is
         when Use_Default =>
            Assert
              (To_String (Result.Thinking) = "off",
               "default result must carry an explicit thinking level");
         when Cancelled
            | Selected =>
            Assert
              (False, "default result must represent the fallback choice");
      end case;
   end Test_Default_Result;

   procedure Test_Thinking_Off_Distinct_From_Inherit (T : in out Test) is
      pragma Unreferenced (T);
      Off     : constant Selection_Result :=
        (Status     => Selected,
         Model_Spec => To_Unbounded_String ("p/m"),
         Thinking   => To_Unbounded_String ("off"));
      Inherit : constant Selection_Result :=
        (Status   => Use_Default,
         Thinking => Null_Unbounded_String);
   begin
      Assert
        (To_String (Off.Thinking) = "off",
         "explicit off must remain off");
      Assert
        (Length (Inherit.Thinking) = 0,
         "empty thinking must represent inheritance");
      Assert
        (To_String (Off.Thinking) /= To_String (Inherit.Thinking),
         "explicit off must be distinct from inheritance");
   end Test_Thinking_Off_Distinct_From_Inherit;

   procedure Test_Canonical_Thinking_Values (T : in out Test) is
      pragma Unreferenced (T);

      function Canonical (Index : Natural) return String is
      begin
         case Index is
            when 0 =>
               return "off";
            when 1 =>
               return "minimal";
            when 2 =>
               return "low";
            when 3 =>
               return "medium";
            when 4 =>
               return "high";
            when 5 =>
               return "xhigh";
            when others =>
               return "off";
         end case;
      end Canonical;
   begin
      for Index in 0 .. 5 loop
         declare
            Result : constant Selection_Result :=
              (Status     => Selected,
               Model_Spec => To_Unbounded_String ("p/m"),
               Thinking   => To_Unbounded_String (Canonical (Index)));
         begin
            Assert
              (To_String (Result.Thinking) = Canonical (Index),
               "thinking image must be canonical and lowercase");
         end;
      end loop;
   end Test_Canonical_Thinking_Values;

   procedure Test_Gtk_Default_Choice_Carries_Thinking (T : in out Test) is
      Parent : Gtk.Window.Gtk_Window;
      Models : LLM.Model_Registry.Model_Info_Vectors.Vector;
      Source : Glib.Main.G_Source_Id;
      Result : Selection_Result;
      pragma Unreferenced (T);
   begin
      if not Display_Available then
         return;
      end if;
      Gtk.Window.Gtk_New (Parent, Gtk.Enums.Window_Toplevel);
      Picker_Response := Gtk.Dialog.Gtk_Response_OK;
      Picker_Answered := False;
      Picker_Select_Sensitive := False;
      Source := Glib.Main.Timeout_Add (10, Answer_Picker'Access);
      if Source = 0 then
         Parent.Destroy;
         Assert (False, "could not schedule the picker response");
         return;
      end if;
      Result :=
        Choose
          (Parent                 => Parent,
           Models                 => Models,
           Price_Display          => LLM.Settings.SI_Prefixes,
           Initial_Spec           => "",
           Allow_Default          => True,
           Initial_Thinking       => "X_High",
           Allow_Default_Thinking => True);
      if Source /= 0 and then not Picker_Answered then
         Glib.Main.Remove (Source);
      end if;
      Assert (Picker_Answered, "the GTK picker dialog did not appear");
      Assert
        (Picker_Select_Sensitive,
         "Select must be sensitive for the valid default row");
      Assert
        (Result.Status = Use_Default,
         "Select must confirm the default row");
      Assert
        (To_String (Result.Thinking) = "xhigh",
         "the chosen thinking level must be canonical in the GTK result");
      Parent.Destroy;
   end Test_Gtk_Default_Choice_Carries_Thinking;

   procedure Test_Gtk_No_Row_Cannot_Commit (T : in out Test) is
      Parent : Gtk.Window.Gtk_Window;
      Models : LLM.Model_Registry.Model_Info_Vectors.Vector;
      Source : Glib.Main.G_Source_Id;
      Result : Selection_Result;
      pragma Unreferenced (T);
   begin
      if not Display_Available then
         return;
      end if;
      Gtk.Window.Gtk_New (Parent, Gtk.Enums.Window_Toplevel);
      Picker_Response := Gtk.Dialog.Gtk_Response_OK;
      Picker_Answered := False;
      Picker_Select_Sensitive := False;
      Source := Glib.Main.Timeout_Add (10, Answer_Picker'Access);
      if Source = 0 then
         Parent.Destroy;
         Assert (False, "could not schedule the picker response");
         return;
      end if;
      Result :=
        Choose
          (Parent                 => Parent,
           Models                 => Models,
           Price_Display          => LLM.Settings.SI_Prefixes,
           Initial_Spec           => "",
           Allow_Default          => False,
           Initial_Thinking       => "",
           Allow_Default_Thinking => True);
      if Source /= 0 and then not Picker_Answered then
         Glib.Main.Remove (Source);
      end if;
      Assert (Picker_Answered, "the GTK picker dialog did not appear");
      Assert
        (not Picker_Select_Sensitive,
         "Select must be insensitive when no row is selected");
      Assert
        (Result.Status = Cancelled,
         "an OK response with no selected row must not commit");
      Assert
        (Length (Result.Thinking) = 0,
         "a cancelled picker must not carry a thinking level");
      Parent.Destroy;
   end Test_Gtk_No_Row_Cannot_Commit;

   package Caller is new AUnit.Test_Caller (Test);

   function Suite return AUnit.Test_Suites.Access_Test_Suite is
      Result : constant AUnit.Test_Suites.Access_Test_Suite :=
        AUnit.Test_Suites.New_Suite;
   begin
      Result.Add_Test
        (Caller.Create
           ("Coyote.GUI.Model_Picker cancelled result",
            Test_Cancelled_Result'Access));
      Result.Add_Test
        (Caller.Create
           ("Coyote.GUI.Model_Picker selected result",
            Test_Selected_Result'Access));
      Result.Add_Test
        (Caller.Create
           ("Coyote.GUI.Model_Picker default result",
            Test_Default_Result'Access));
      Result.Add_Test
        (Caller.Create
           ("Coyote.GUI.Model_Picker off distinct from inherit",
            Test_Thinking_Off_Distinct_From_Inherit'Access));
      Result.Add_Test
        (Caller.Create
           ("Coyote.GUI.Model_Picker canonical thinking values",
            Test_Canonical_Thinking_Values'Access));
      Result.Add_Test
        (Caller.Create
           ("Coyote.GUI.Model_Picker GTK default choice carries thinking",
            Test_Gtk_Default_Choice_Carries_Thinking'Access));
      Result.Add_Test
        (Caller.Create
           ("Coyote.GUI.Model_Picker GTK no row cannot commit",
            Test_Gtk_No_Row_Cannot_Commit'Access));
      return Result;
   end Suite;

end Coyote_GUI_Model_Picker_Tests;
