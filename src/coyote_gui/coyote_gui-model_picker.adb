--  Coyote_GUI.Model_Picker body.
--
--  The picker keeps callback state private to this package because GtkAda
--  signal callbacks cannot capture the caller's nested local variables.
--
--  Project: coyote

with Ada.Characters.Handling;
with Ada.Strings;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Coyote_App.Utils;
with Glib;
with Glib.Values;
with Gtk.Box;
with Gtk.Button;
with Gtk.Cell_Renderer_Text;
with Gtk.Combo_Box;
with Gtk.Combo_Box_Text;
with Gtk.Dialog;
with Gtk.Enums;
with Gtk.Label;
with Gtk.List_Store;
with Gtk.Scrolled_Window;
with Gtk.Search_Entry;
with Gtk.Tree_Model;
with Gtk.Tree_Model_Filter;
with Gtk.Tree_Model_Sort;
with Gtk.Tree_Selection;
with Gtk.Tree_View;
with Gtk.Tree_View_Column;
with Gtk.Widget;

package body Coyote_GUI.Model_Picker is

   use Coyote_App.Utils;
   use Gtk.Button;
   use Gtk.List_Store;
   use type Glib.Gint;
   use type Glib.Guint16;
   use type Gtk.Combo_Box_Text.Gtk_Combo_Box_Text;
   use type Gtk.Dialog.Gtk_Dialog;
   use type Gtk.Label.Gtk_Label;
   use type Gtk.Dialog.Gtk_Response_Type;
   use type LLM.Settings.Price_Display_Mode;
   use type Gtk.Tree_Model.Gtk_Tree_Iter;
   use type Gtk.Tree_Model_Filter.Gtk_Tree_Model_Filter;
   use type Gtk.Tree_Model_Sort.Gtk_Tree_Model_Sort;
   use type Gtk.Tree_View.Gtk_Tree_View;
   use type Gtk.Widget.Gtk_Widget;

   Default_Spec : constant String := "__coyote_use_default__";

   type Picker_State is record
      Store  : Gtk.List_Store.Gtk_List_Store                := null;
      Filter : Gtk.Tree_Model_Filter.Gtk_Tree_Model_Filter := null;
      Sort   : Gtk.Tree_Model_Sort.Gtk_Tree_Model_Sort     := null;
      View   : Gtk.Tree_View.Gtk_Tree_View                 := null;
      Search : Gtk.Search_Entry.Gtk_Search_Entry           := null;
      Count         : Gtk.Label.Gtk_Label                         := null;
      Refresh_Button : Gtk.Button.Gtk_Button                     := null;
      Select_Button : Gtk.Widget.Gtk_Widget                       := null;
      Thinking_Box  : Gtk.Combo_Box_Text.Gtk_Combo_Box_Text       := null;
      Thinking_Hint : Gtk.Label.Gtk_Label                         := null;
      Dialog        : Gtk.Dialog.Gtk_Dialog                       := null;
      Models        : LLM.Model_Registry.Model_Info_Vectors.Vector;
      Price_Display : LLM.Settings.Price_Display_Mode :=
        LLM.Settings.SI_Prefixes;
      Allow_Default : Boolean := False;
      Allow_Default_Thinking : Boolean := False;
      Refresh       : Refresh_Request_Handler := null;
      Models_Updated : Models_Updated_Handler := null;
      Query         : Unbounded_String := Null_Unbounded_String;
   end record;

   State : Picker_State;

   procedure Clear_State is
   begin
      State := (others => <>);
   end Clear_State;

   function Canonical_Thinking (Index : Natural) return String is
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
   end Canonical_Thinking;

   function Thinking_Display (Canonical : String) return String is
   begin
      if Canonical = "" then
         return "Inherit (current/default)";
      elsif Canonical = "off" then
         return "Off";
      elsif Canonical = "minimal" then
         return "Minimal";
      elsif Canonical = "low" then
         return "Low";
      elsif Canonical = "medium" then
         return "Medium";
      elsif Canonical = "high" then
         return "High";
      elsif Canonical = "xhigh" then
         return "X-High";
      else
         return "Off";
      end if;
   end Thinking_Display;

   function Normalize_Thinking
     (Text : String; Allow_Inherit : Boolean) return String
   is
      Value : constant String :=
        Ada.Characters.Handling.To_Lower
          (Ada.Strings.Fixed.Trim (Text, Ada.Strings.Both));
   begin
      if Value = "" or else Value = "inherit" or else Value = "default" then
         return (if Allow_Inherit then "" else "off");
      elsif Value = "xhigh" or else Value = "x_high"
        or else Value = "x-high"
      then
         return "xhigh";
      elsif Value = "off" or else Value = "minimal" or else Value = "low"
        or else Value = "medium" or else Value = "high"
      then
         return Value;
      else
         return "off";
      end if;
   end Normalize_Thinking;

   function Selected_Thinking return String is
      Active : Glib.Gint;
   begin
      if State.Thinking_Box = null then
         return (if State.Allow_Default_Thinking then "" else "off");
      end if;
      Active := State.Thinking_Box.Get_Active;
      if State.Allow_Default_Thinking and then Active = 0 then
         return "";
      elsif Active >= 0 then
         declare
            Offset : constant Glib.Gint :=
              (if State.Allow_Default_Thinking then 1 else 0);
            Index  : constant Glib.Gint := Active - Offset;
         begin
            if Index in 0 .. 5 then
               return Canonical_Thinking (Natural (Index));
            end if;
         end;
      end if;
      return "off";
   end Selected_Thinking;

   procedure Update_Thinking_Hint is
      Canonical : constant String := Selected_Thinking;
   begin
      if State.Thinking_Hint = null then
         return;
      end if;
      if Canonical = "" then
         State.Thinking_Hint.Set_Text
           ("Requested: inherit the current/default level.");
      else
         State.Thinking_Hint.Set_Text
           ("Requested: " & Thinking_Display (Canonical)
            & " (applied when supported).");
      end if;
   end Update_Thinking_Hint;

   function Has_Valid_Selection return Boolean is
      Selection : Gtk.Tree_Selection.Gtk_Tree_Selection;
      Model     : Gtk.Tree_Model.Gtk_Tree_Model;
      Iter      : Gtk.Tree_Model.Gtk_Tree_Iter;
   begin
      if State.View = null then
         return False;
      end if;
      Selection := State.View.Get_Selection;
      Selection.Get_Selected (Model, Iter);
      if Iter = Gtk.Tree_Model.Null_Iter then
         return False;
      end if;
      return Gtk.Tree_Model.Get_String (Model, Iter, 7)'Length > 0;
   end Has_Valid_Selection;

   procedure Update_Select_Sensitivity is
   begin
      if State.Select_Button /= null then
         State.Select_Button.Set_Sensitive (Has_Valid_Selection);
      end if;
   end Update_Select_Sensitivity;

   procedure On_Selection_Changed
     (Self : access Gtk.Tree_Selection.Gtk_Tree_Selection_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      Update_Select_Sensitivity;
   end On_Selection_Changed;

   procedure On_Thinking_Changed
     (Self : access Gtk.Combo_Box.Gtk_Combo_Box_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      Update_Thinking_Hint;
   end On_Thinking_Changed;

   function Price_Sort (Price : Long_Float) return Glib.Gint;

   function Price_Text
     (Price         : Long_Float;
      Price_Display : LLM.Settings.Price_Display_Mode)
      return String;

   function Initial_Iter
     (Model : Gtk.Tree_Model.Gtk_Tree_Model;
      Spec  : String)
      return Gtk.Tree_Model.Gtk_Tree_Iter;

   procedure Append_Model_Row
     (Store         : Gtk.List_Store.Gtk_List_Store;
      Model_Info    : LLM.Model_Registry.Model_Info;
      Price_Display : LLM.Settings.Price_Display_Mode);

   procedure Append_Default_Row (Store : Gtk.List_Store.Gtk_List_Store);

   procedure Append_Model_Row
     (Store         : Gtk.List_Store.Gtk_List_Store;
      Model_Info    : LLM.Model_Registry.Model_Info;
      Price_Display : LLM.Settings.Price_Display_Mode)
   is
      use Gtk.List_Store;
      Provider : constant String := To_String (Model_Info.Provider);
      Name     : constant String :=
        (if Length (Model_Info.Name) > 0 then To_String (Model_Info.Name)
         else To_String (Model_Info.Model_Id));
      Context  : constant String :=
        Format_SI_Count (Model_Info.Context_Window) & " ctx";
      Input_M  : constant String := To_String (Model_Info.Input_Modes);
      Input_P  : constant String :=
        Price_Text (Model_Info.Cost.Input, Price_Display);
      Output_P : constant String :=
        Price_Text (Model_Info.Cost.Output, Price_Display);
      Read_P   : constant String :=
        Price_Text (Model_Info.Cost.Cache_Read, Price_Display);
      Write_P  : constant String :=
        Price_Text (Model_Info.Cost.Cache_Write, Price_Display);
      Spec     : constant String :=
        Provider & "/" & To_String (Model_Info.Model_Id);
      Row      : Gtk.Tree_Model.Gtk_Tree_Iter;
   begin
      Store.Append (Row);
      Store.Set (Row, 0, Provider);
      Store.Set (Row, 1, Name);
      Store.Set (Row, 2, Context);
      Store.Set (Row, 3, Input_P);
      Store.Set (Row, 4, Output_P);
      Store.Set (Row, 5, Read_P);
      Store.Set (Row, 6, Write_P);
      Store.Set (Row, 7, Spec);
      Store.Set (Row, 13, Input_M);
      Store.Set (Row, 8, Glib.Gint (Model_Info.Context_Window));
      Store.Set (Row, 9, Price_Sort (Model_Info.Cost.Input));
      Store.Set (Row, 10, Price_Sort (Model_Info.Cost.Output));
      Store.Set (Row, 11, Price_Sort (Model_Info.Cost.Cache_Read));
      Store.Set (Row, 12, Price_Sort (Model_Info.Cost.Cache_Write));
   end Append_Model_Row;

   procedure Append_Default_Row (Store : Gtk.List_Store.Gtk_List_Store) is
      use Gtk.List_Store;
      Iter : Gtk.Tree_Model.Gtk_Tree_Iter;
   begin
      Store.Append (Iter);
      Store.Set (Iter, 0, "(default)");
      Store.Set (Iter, 1, "Use default model");
      Store.Set (Iter, 7, Default_Spec);
   end Append_Default_Row;

   function Row_Visible
     (Model : Gtk.Tree_Model.Gtk_Tree_Model;
      Iter  : Gtk.Tree_Model.Gtk_Tree_Iter)
      return Boolean
   is
      use Gtk.Tree_Model;
   begin
      if Iter = Null_Iter then
         return False;
      end if;
      return
        Model_Row_Matches
          (Provider => Get_String (Model, Iter, 0),
           Name     => Get_String (Model, Iter, 1),
           Spec     => Get_String (Model, Iter, 7),
           Query    => To_String (State.Query));
   end Row_Visible;

   procedure Update_Count is
      use Gtk.Tree_Model;
      use Gtk.Tree_Model_Filter;
      Needle  : constant String :=
        Ada.Strings.Fixed.Trim (To_String (State.Query), Ada.Strings.Both);
      Visible : Natural         := 0;
   begin
      if State.Filter = null or else State.Count = null then
         return;
      end if;
      Visible := Natural (N_Children (+State.Filter));
      State.Count.Set_Text
        (Format_Model_Picker_Count
           (Visible => Visible, Filtered => Needle'Length > 0));
   end Update_Count;

   procedure Ensure_Selection is
      use Gtk.Tree_Model;
      use Gtk.Tree_Model_Sort;
      Selection : Gtk.Tree_Selection.Gtk_Tree_Selection;
      Model     : Gtk_Tree_Model;
      Iter      : Gtk_Tree_Iter;
      Path      : Gtk_Tree_Path;
   begin
      if State.View = null then
         return;
      end if;
      Selection := State.View.Get_Selection;
      Selection.Get_Selected (Model, Iter);
      if Iter = Null_Iter then
         Iter := Get_Iter_First (+State.Sort);
         if Iter /= Null_Iter then
            Selection.Select_Iter (Iter);
            Path := Get_Path (+State.Sort, Iter);
            State.View.Scroll_To_Cell (Path, null, False, 0.0, 0.0);
            Path_Free (Path);
         end if;
      end if;
      Update_Select_Sensitivity;
   end Ensure_Selection;

   procedure Apply_Filter is
   begin
      if State.Filter = null then
         return;
      end if;
      State.Filter.Refilter;
      Update_Count;
      Ensure_Selection;
   end Apply_Filter;

   procedure On_Search_Changed
     (Self : access Gtk.Search_Entry.Gtk_Search_Entry_Record'Class)
   is
   begin
      State.Query := To_Unbounded_String (Self.Get_Text);
      Apply_Filter;
   end On_Search_Changed;

   procedure On_Refresh_Clicked
     (Self : access Gtk.Button.Gtk_Button_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      if State.Refresh /= null and then State.Refresh_Button /= null then
         State.Refresh_Button.Set_Sensitive (False);
         State.Refresh.all;
      end if;
   end On_Refresh_Clicked;

   procedure Update_Models
     (Models : LLM.Model_Registry.Model_Info_Vectors.Vector)
   is
      use Gtk.Tree_Model_Sort;
      Selection : Gtk.Tree_Selection.Gtk_Tree_Selection;
      Model     : Gtk.Tree_Model.Gtk_Tree_Model;
      Iter      : Gtk.Tree_Model.Gtk_Tree_Iter;
      Value     : Glib.Values.GValue;
      Selected  : Unbounded_String := Null_Unbounded_String;
   begin
      if State.Store = null then
         return;
      end if;
      Selection := State.View.Get_Selection;
      Selection.Get_Selected (Model, Iter);
      if Iter /= Gtk.Tree_Model.Null_Iter then
         Gtk.Tree_Model.Get_Value (Model, Iter, 7, Value);
         Selected := To_Unbounded_String (Glib.Values.Get_String (Value));
         Glib.Values.Unset (Value);
      end if;
      State.Models := Models;
      State.Store.Clear;
      if State.Allow_Default then
         Append_Default_Row (State.Store);
      end if;
      for Model_Info of Models loop
         Append_Model_Row (State.Store, Model_Info, State.Price_Display);
      end loop;
      State.Filter.Refilter;
      Update_Count;
      Iter := Initial_Iter (+State.Sort, To_String (Selected));
      if Iter /= Gtk.Tree_Model.Null_Iter then
         Selection.Select_Iter (Iter);
      end if;
      Update_Select_Sensitivity;
      if State.Refresh_Button /= null then
         State.Refresh_Button.Set_Sensitive (True);
      end if;
      if State.Models_Updated /= null then
         State.Models_Updated.all (Models);
      end if;
   end Update_Models;

   procedure On_Search_Stop
     (Self : access Gtk.Search_Entry.Gtk_Search_Entry_Record'Class)
   is
   begin
      if Self.Get_Text_Length > 0 then
         Self.Set_Text ("");
         State.Query := Null_Unbounded_String;
         Apply_Filter;
      elsif State.Dialog /= null then
         State.Dialog.Response (Gtk.Dialog.Gtk_Response_Cancel);
      end if;
   end On_Search_Stop;

   procedure Add_Text_Column
     (View     : not null access Gtk.Tree_View.Gtk_Tree_View_Record'Class;
      Title    : String;
      Col_Num  : Glib.Gint;
      Sort_Col : Glib.Gint := -1)
   is
      Column   : Gtk.Tree_View_Column.Gtk_Tree_View_Column;
      Renderer : Gtk.Cell_Renderer_Text.Gtk_Cell_Renderer_Text;
      Dummy    : Glib.Gint;
      pragma Unreferenced (Dummy);
   begin
      Gtk.Cell_Renderer_Text.Gtk_New (Renderer);
      Gtk.Tree_View_Column.Gtk_New (Column);
      Column.Set_Title (Title);
      Column.Pack_Start (Renderer, Expand => True);
      Column.Add_Attribute (Renderer, "text", Col_Num);
      Column.Set_Resizable (True);
      if Sort_Col >= 0 then
         Column.Set_Sort_Column_Id (Sort_Col);
      end if;
      Dummy := View.Append_Column (Column);
   end Add_Text_Column;

   function Price_Sort (Price : Long_Float) return Glib.Gint is
      Scale : constant Long_Float := 1.0E6;
      Limit : constant Long_Float := Long_Float (Glib.Gint'Last);
   begin
      if Price <= 0.0 then
         return 0;
      elsif Price * Scale >= Limit then
         return Glib.Gint'Last;
      else
         return Glib.Gint (Price * Scale);
      end if;
   end Price_Sort;

   function Price_Text
     (Price         : Long_Float;
      Price_Display : LLM.Settings.Price_Display_Mode)
      return String
   is
   begin
      if Price = 0.0 then
         return "free";
      elsif Price < 0.0 then
         return "";
      elsif Price_Display = LLM.Settings.Decibels then
         return Format_DB_Price (Price);
      else
         return Format_SI_Price (Price);
      end if;
   end Price_Text;

   function Initial_Iter
     (Model : Gtk.Tree_Model.Gtk_Tree_Model;
      Spec  : String)
      return Gtk.Tree_Model.Gtk_Tree_Iter
   is
      use Gtk.Tree_Model;
      Iter : Gtk_Tree_Iter := Get_Iter_First (Model);
   begin
      while Iter /= Null_Iter loop
         if Get_String (Model, Iter, 7) = Spec then
            return Iter;
         end if;
         Next (Model, Iter);
      end loop;
      return Null_Iter;
   end Initial_Iter;

   function Choose
     (Parent        : not null access Gtk.Window.Gtk_Window_Record'Class;
      Models        : LLM.Model_Registry.Model_Info_Vectors.Vector;
      Price_Display : LLM.Settings.Price_Display_Mode;
      Initial_Spec  : String  := "";
      Allow_Default : Boolean := False;
      Refresh       : Refresh_Request_Handler := null;
      Models_Updated : Models_Updated_Handler := null;
      Initial_Thinking       : String  := "off";
      Allow_Default_Thinking : Boolean := False)
      return Selection_Result
   is
      use Gtk.Dialog;
      use Gtk.List_Store;
      use Gtk.Tree_Model;
      use Gtk.Tree_Model_Filter;
      use Gtk.Tree_Model_Sort;
      use Gtk.Tree_View;
      Store      : Gtk_List_Store;
      View       : Gtk_Tree_View;
      Scroll     : Gtk.Scrolled_Window.Gtk_Scrolled_Window;
      Search_Row : Gtk.Box.Gtk_Box;
      Thinking_Row : Gtk.Box.Gtk_Box;
      Thinking_Label : Gtk.Label.Gtk_Label;
      Content    : Gtk.Box.Gtk_Box;
      Dialog     : Gtk_Dialog;
      Response   : Gtk_Response_Type;
      Selection  : Gtk.Tree_Selection.Gtk_Tree_Selection;
      Model      : Gtk_Tree_Model;
      Iter       : Gtk_Tree_Iter;
      Value      : Glib.Values.GValue;
      --  Unconstrained holder: a constrained String initialized from an
      --  empty Initial_Spec has null bounds (1..0) and cannot later hold
      --  Default_Spec, which raised Constraint_Error on the length check.
      Initial    : Unbounded_String := To_Unbounded_String (Initial_Spec);
      Thinking_Initial : constant String :=
        Normalize_Thinking (Initial_Thinking, Allow_Default_Thinking);
   begin
      Gtk.List_Store.Gtk_New
        (Store,
         (0  => Glib.GType_String,
          1  => Glib.GType_String,
          2  => Glib.GType_String,
          3  => Glib.GType_String,
          4  => Glib.GType_String,
          5  => Glib.GType_String,
          6  => Glib.GType_String,
          7  => Glib.GType_String,
          8  => Glib.GType_Int,
          9  => Glib.GType_Int,
          10 => Glib.GType_Int,
          11 => Glib.GType_Int,
          12 => Glib.GType_Int,
          13 => Glib.GType_String));

      if Allow_Default then
         Append_Default_Row (Store);
      end if;

      for Model_Info of Models loop
         Append_Model_Row (Store, Model_Info, Price_Display);
      end loop;

      Clear_State;
      State.Store         := Store;
      State.Models        := Models;
      State.Price_Display := Price_Display;
      State.Allow_Default := Allow_Default;
      State.Allow_Default_Thinking := Allow_Default_Thinking;
      State.Refresh       := Refresh;
      State.Models_Updated := Models_Updated;
      Gtk.Tree_Model_Filter.Gtk_New (State.Filter, +Store);
      State.Filter.Set_Visible_Func (Row_Visible'Access);
      Gtk.Tree_Model_Sort.Gtk_New_With_Model (State.Sort, +State.Filter);
      Gtk.Tree_View.Gtk_New (View, +State.Sort);
      View.Set_Enable_Search (False);
      View.Get_Selection.On_Changed (On_Selection_Changed'Access);
      Add_Text_Column (View, "Provider", 0, 0);
      Add_Text_Column (View, "Name", 1, 1);
      Add_Text_Column (View, "Context", 2, 8);
      Add_Text_Column
        (View,
         (if Price_Display = LLM.Settings.Decibels then "In dB ($/tok)"
          else "In $/MTok"),
         3,
         9);
      Add_Text_Column
        (View,
         (if Price_Display = LLM.Settings.Decibels then "Out dB ($/tok)"
          else "Out $/MTok"),
         4,
         10);
      Add_Text_Column
        (View,
         (if Price_Display = LLM.Settings.Decibels then "CR dB ($/tok)"
          else "CR $/MTok"),
         5,
         11);
      Add_Text_Column
        (View,
         (if Price_Display = LLM.Settings.Decibels then "CW dB ($/tok)"
          else "CW $/MTok"),
         6,
         12);
      Add_Text_Column (View, "Input Modes", 13, 13);

      Gtk.Scrolled_Window.Gtk_New (Scroll);
      Scroll.Set_Policy
        (Gtk.Enums.Policy_Automatic, Gtk.Enums.Policy_Automatic);
      Scroll.Add (View);
      Gtk.Dialog.Gtk_New (Dialog);
      Dialog.Set_Title ("coyote : Select Model");
      Dialog.Set_Default_Size (1_000, 520);
      Dialog.Set_Transient_For (Parent);
      declare
         Button : Gtk.Widget.Gtk_Widget;
         pragma Warnings (Off, Button);
      begin
         State.Select_Button := Dialog.Add_Button ("_Select", Gtk_Response_OK);
         Button := Dialog.Add_Button ("_Cancel", Gtk_Response_Cancel);
         Button.Set_Can_Default (False);
      end;
      --  Deliberately no default response: clicking Select (or its mnemonic)
      --  is the only confirmation, so a row activation or Enter cannot commit
      --  before the thinking level is chosen.
      State.Select_Button.Set_Can_Default (False);

      Gtk.Search_Entry.Gtk_New (State.Search);
      State.Search.Set_Placeholder_Text ("Filter models");
      State.Search.On_Search_Changed (On_Search_Changed'Access);
      State.Search.On_Stop_Search (On_Search_Stop'Access);
      Gtk.Label.Gtk_New (State.Count, "");
      State.Count.Set_Xalign (1.0);
      State.Count.Set_Width_Chars (12);
      Gtk.Button.Gtk_New_With_Mnemonic (State.Refresh_Button, "_Refresh");
      State.Refresh_Button.On_Clicked (On_Refresh_Clicked'Access);
      State.Refresh_Button.Set_Sensitive (Refresh /= null);
      Gtk.Box.Gtk_New_Hbox (Search_Row, Homogeneous => False, Spacing => 8);
      Search_Row.Set_Border_Width (4);
      Search_Row.Pack_Start (State.Search, True, True, 0);
      Search_Row.Pack_Start (State.Refresh_Button, False, False, 0);
      Search_Row.Pack_Start (State.Count, False, False, 0);

      --  Thinking is a requested level, not a per-model capability filter.
      --  The registry's Reasoning flag is too unreliable to hide levels, so
      --  every level stays visible; the hint makes the request explicit.
      Gtk.Combo_Box_Text.Gtk_New (State.Thinking_Box);
      if Allow_Default_Thinking then
         State.Thinking_Box.Append_Text (Thinking_Display (""));
      end if;
      for Index in 0 .. 5 loop
         State.Thinking_Box.Append_Text
           (Thinking_Display (Canonical_Thinking (Index)));
      end loop;
      Gtk.Combo_Box.On_Changed
        (Gtk.Combo_Box.Gtk_Combo_Box (State.Thinking_Box),
         On_Thinking_Changed'Access);
      declare
         Active : Glib.Gint := 0;
      begin
         if Thinking_Initial /= "" then
            for Index in 0 .. 5 loop
               if Canonical_Thinking (Index) = Thinking_Initial then
                  Active := Glib.Gint (Index);
                  exit;
               end if;
            end loop;
            if Allow_Default_Thinking then
               Active := Active + 1;
            end if;
         end if;
         State.Thinking_Box.Set_Active (Active);
      end;
      Gtk.Label.Gtk_New_With_Mnemonic (Thinking_Label, "_Thinking:");
      Thinking_Label.Set_Mnemonic_Widget
        (Gtk.Widget.Gtk_Widget (State.Thinking_Box));
      Gtk.Label.Gtk_New (State.Thinking_Hint, "");
      State.Thinking_Hint.Set_Xalign (0.0);
      Gtk.Box.Gtk_New_Hbox (Thinking_Row, Homogeneous => False, Spacing => 8);
      Thinking_Row.Set_Border_Width (4);
      Thinking_Row.Pack_Start (Thinking_Label, False, False, 0);
      Thinking_Row.Pack_Start (State.Thinking_Box, False, False, 0);
      Thinking_Row.Pack_Start (State.Thinking_Hint, False, False, 0);
      Update_Thinking_Hint;

      State.View   := View;
      State.Dialog := Dialog;
      State.Query  := Null_Unbounded_String;
      if Allow_Default and then Length (Initial) = 0 then
         Initial := To_Unbounded_String (Default_Spec);
      end if;
      Update_Count;
      if Length (Initial) > 0 then
         Selection := View.Get_Selection;
         Iter      := Initial_Iter (+State.Sort, To_String (Initial));
         if Iter /= Null_Iter then
            Selection.Select_Iter (Iter);
         end if;
      else
         Ensure_Selection;
      end if;
      Update_Select_Sensitivity;

      Content := Dialog.Get_Content_Area;
      Content.Pack_Start (Search_Row, False, True, 0);
      Content.Pack_Start (Thinking_Row, False, True, 0);
      Content.Pack_Start (Scroll, True, True, 4);
      Dialog.Show_All;
      State.Search.Grab_Focus;
      Response := Dialog.Run;
      if Response = Gtk_Response_OK then
         Selection := View.Get_Selection;
         Selection.Get_Selected (Model, Iter);
         if Iter /= Null_Iter then
            Gtk.Tree_Model.Get_Value (Model, Iter, 7, Value);
            declare
               Spec     : constant String :=
                 Glib.Values.Get_String (Value);
               Thinking : constant String := Selected_Thinking;
            begin
               Glib.Values.Unset (Value);
               if Spec = Default_Spec then
                  Clear_State;
                  Dialog.Destroy;
                  return
                    (Status   => Use_Default,
                     Thinking => To_Unbounded_String (Thinking));
               elsif Spec'Length > 0 then
                  Clear_State;
                  Dialog.Destroy;
                  return
                    (Status     => Selected,
                     Model_Spec => To_Unbounded_String (Spec),
                     Thinking   => To_Unbounded_String (Thinking));
               end if;
            end;
         end if;
      end if;
      Clear_State;
      Dialog.Destroy;
      return (Status => Cancelled, Thinking => Null_Unbounded_String);
   exception
      when others =>
         Clear_State;
         if Dialog /= null then
            Dialog.Destroy;
         end if;
         raise;
   end Choose;

end Coyote_GUI.Model_Picker;
