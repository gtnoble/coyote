--  Coyote_GUI_Providers_Window_Tests body.
--
--  Project: coyote

with Ada.Environment_Variables;
with AUnit.Assertions;
with AUnit.Test_Caller;
with Coyote_GUI.Prompt_Queue;
with Coyote_GUI.Providers_Window;
with Coyote_GUI.Providers_Window.Testing;
with Coyote_App.Utils;
with Glib;
with Gtk.Enums;
with Gtk.List_Store;
with Gtk.Main;
with Gtk.Tree_Model;
with Gtk.Tree_View;
with Gtk.Tree_View_Column;
with Gtk.Window;

package body Coyote_GUI_Providers_Window_Tests is

   use AUnit.Assertions;
   use type Glib.Gint;
   use type Gtk.List_Store.Gtk_List_Store;
   use type Gtk.Tree_Model.Gtk_Tree_Model;
   use type Gtk.Tree_View.Gtk_Tree_View;
   use type Gtk.Tree_View_Column.Gtk_Tree_View_Column;
   use type Gtk.Window.Gtk_Window;

   function Display_Detected return Boolean is
   begin
      return
        Ada.Environment_Variables.Exists ("DISPLAY")
        or else Ada.Environment_Variables.Exists ("WAYLAND_DISPLAY");
   exception
      when others =>
         return False;
   end Display_Detected;

   overriding procedure Set_Up (T : in out Test) is
   begin
      if Display_Detected then
         Gtk.Main.Init;
         T.Display_Available := True;
      end if;
   end Set_Up;

   procedure Test_Create_Is_Idempotent (T : in out Test) is
      Parent : Gtk.Window.Gtk_Window;
      Queue  : aliased Coyote_GUI.Prompt_Queue.Queue;
      Window : aliased Coyote_GUI.Providers_Window.Instance;
   begin
      if not T.Display_Available then
         return;
      end if;
      Gtk.Window.Gtk_New (Parent, Gtk.Enums.Window_Toplevel);
      Coyote_GUI.Providers_Window.Create
        (S            => Window,
         Main_Window  => Parent.all'Access,
         Prompt_Queue => Queue'Access);
      Assert
        (Coyote_GUI.Providers_Window.Is_Created (Window),
         "create must construct the provider manager");
      Assert
        (Coyote_GUI.Providers_Window.Window_Title (Window)
         = "coyote : Providers",
         "the manager must use the required title");
      Coyote_GUI.Providers_Window.Create
        (S            => Window,
         Main_Window  => Parent.all'Access,
         Prompt_Queue => Queue'Access);
      Coyote_GUI.Providers_Window.Show (Window);
      Coyote_GUI.Providers_Window.Refresh (Window);
      Coyote_GUI.Providers_Window.Show (Window);
      Coyote_GUI.Providers_Window.Refresh (Window);
      Assert
        (Coyote_GUI.Providers_Window.Is_Created (Window),
         "repeated show and refresh must retain the window");
      Parent.Destroy;
   end Test_Create_Is_Idempotent;

   procedure Test_Providers_Listed_With_State_Columns (T : in out Test) is
      Parent : Gtk.Window.Gtk_Window;
      Queue  : aliased Coyote_GUI.Prompt_Queue.Queue;
      Window : aliased Coyote_GUI.Providers_Window.Instance;
      View   : Gtk.Tree_View.Gtk_Tree_View;
      Model  : Gtk.Tree_Model.Gtk_Tree_Model;
      First  : Gtk.Tree_View_Column.Gtk_Tree_View_Column;
      Second : Gtk.Tree_View_Column.Gtk_Tree_View_Column;
   begin
      if not T.Display_Available then
         return;
      end if;
      Gtk.Window.Gtk_New (Parent, Gtk.Enums.Window_Toplevel);
      Coyote_GUI.Providers_Window.Create
        (S            => Window,
         Main_Window  => Parent.all'Access,
         Prompt_Queue => Queue'Access);
      View  := Coyote_GUI.Providers_Window.Testing.Provider_View (Window);
      Model := View.Get_Model;
      Assert (View /= null, "the provider view must exist");
      Assert
        (Model /= Gtk.Tree_Model.Null_Gtk_Tree_Model,
         "the provider view must have a model");
      Assert
        (Gtk.Tree_Model.Get_N_Columns (Model) = 2,
         "the provider model must have name and state columns");
      First  := View.Get_Column (0);
      Second := View.Get_Column (1);
      Assert (First /= null, "the provider column must exist");
      Assert (Second /= null, "the state column must exist");
      Assert
        (First.Get_Title = "Provider",
         "the first column must identify the provider");
      Assert
        (Second.Get_Title = "State",
         "the second column must display credential state");
      Assert
        (Gtk.Tree_Model.N_Children (Model) = 7,
         "every implemented provider must be listed");
      Parent.Destroy;
   end Test_Providers_Listed_With_State_Columns;

   procedure Test_Key_Button_Label_Follows_Selection (T : in out Test) is
      pragma Unreferenced (T);
   begin
      Assert
        (Coyote_App.Utils.Key_Action_Label (False) = "Enter _Key...",
         "an unconfigured provider must invite key entry");
      Assert
        (Coyote_App.Utils.Key_Action_Label (True) = "Set _Key...",
         "a configured provider must offer key replacement");
   end Test_Key_Button_Label_Follows_Selection;

   package Providers_Window_Caller is new AUnit.Test_Caller
     (Coyote_GUI_Providers_Window_Tests.Test);

   function Suite return AUnit.Test_Suites.Access_Test_Suite is
      Result : constant AUnit.Test_Suites.Access_Test_Suite :=
        AUnit.Test_Suites.New_Suite;
   begin
      Result.Add_Test
        (Providers_Window_Caller.Create
           ("providers window create is idempotent",
            Coyote_GUI_Providers_Window_Tests.Test_Create_Is_Idempotent'
              Access));
      Result.Add_Test
        (Providers_Window_Caller.Create
           ("providers window lists every implemented provider",
            Coyote_GUI_Providers_Window_Tests
              .Test_Providers_Listed_With_State_Columns'
              Access));
      Result.Add_Test
        (Providers_Window_Caller.Create
           ("providers window key action labels track configuration",
            Coyote_GUI_Providers_Window_Tests
              .Test_Key_Button_Label_Follows_Selection'
              Access));
      return Result;
   end Suite;

end Coyote_GUI_Providers_Window_Tests;
