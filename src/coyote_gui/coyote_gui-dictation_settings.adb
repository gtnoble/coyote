with Ada.Characters.Handling;
with Ada.Directories;
with Ada.Environment_Variables;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Text_IO;
with Coyote_App.Utils;
with Coyote_GUI.Text_Safety;
with GNAT.OS_Lib;
with Gtk.Box;
with Gtk.Check_Button;
with Gtk.Cell_Renderer_Text;
with Gtk.Dialog; use Gtk.Dialog;
with Gtk.Enums;
with Gtk.Label;
with Gtk.List_Store;
with Gtk.Toggle_Button;
with Gtk.Scrolled_Window;
with Gtk.Search_Entry;
with Gtk.Tree_Model;
with Gtk.Tree_Selection;
with Gtk.Tree_View;
with Gtk.Tree_View_Column;
with Gtk.Widget;
with Glib;
with Interfaces.C.Strings;
with LLM.Transcription;

package body Coyote_GUI.Dictation_Settings is
   use Gtk.List_Store;
   use type Glib.Gint;
   use type Gtk.Tree_Model.Gtk_Tree_Iter;
   use type LLM.Transcription.Pricing_Unit;
   use type Interfaces.C.Strings.chars_ptr;
   use type GNAT.OS_Lib.File_Descriptor;
   use type Ada.Directories.File_Size;

   Disabled : constant String := "!off";
   Recommended : constant String := "openai/whisper-large-v3-turbo";
   Max_Preference_Bytes : constant Ada.Directories.File_Size := 512;

   function Path return String;
   function Mkstemp (Name : Interfaces.C.Strings.chars_ptr)
      return GNAT.OS_Lib.File_Descriptor
   with Import, Convention => C, External_Name => "mkstemp";

   function Path return String is
      Home : constant String := Ada.Environment_Variables.Value ("HOME", "");
   begin
      return (if Home = "" then "" else Home & "/.coyote/dictation-model");
   end Path;

   function Load_Model return String is
      File : Ada.Text_IO.File_Type;
      Name : constant String := Path;
   begin
      if Name = "" or else not Ada.Directories.Exists (Name)
        or else Ada.Directories.Size (Name) > Max_Preference_Bytes
      then
         return "";
      end if;
      Ada.Text_IO.Open (File, Ada.Text_IO.In_File, Name);
      if Ada.Text_IO.End_Of_File (File) then
         Ada.Text_IO.Close (File);
         return "";
      end if;
      declare
         Line : String (1 .. 257);
         Last : Natural;
      begin
         Ada.Text_IO.Get_Line (File, Line, Last);
         Ada.Text_IO.Close (File);
         if Last = 0 then
            return "";
         elsif Last > 256 or else (for some Ch of Line (1 .. Last) =>
           Ch not in 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' |
                     '-' | '_' | '.' | '/' | ':')
         then
            return "";
         end if;
         return Line (1 .. Last);
      end;
   exception
      when others =>
         if Ada.Text_IO.Is_Open (File) then
            Ada.Text_IO.Close (File);
         end if;
         return "";
   end Load_Model;

   function Load_Require_ZDR return Boolean is
      File : Ada.Text_IO.File_Type;
      Name : constant String := Path;
   begin
      if Name = "" or else not Ada.Directories.Exists (Name)
        or else Ada.Directories.Size (Name) > Max_Preference_Bytes
      then
         return True;
      end if;
      Ada.Text_IO.Open (File, Ada.Text_IO.In_File, Name);
      if Ada.Text_IO.End_Of_File (File) then
         Ada.Text_IO.Close (File);
         return True;
      end if;
      declare
         Ignored : String (1 .. 257);
         Last : Natural;
      begin
         Ada.Text_IO.Get_Line (File, Ignored, Last);
         if Ada.Text_IO.End_Of_File (File) then
            Ada.Text_IO.Close (File);
            return True;
         end if;
         declare
            Line : String (1 .. 16);
            Line_Last : Natural;
         begin
            Ada.Text_IO.Get_Line (File, Line, Line_Last);
            Ada.Text_IO.Close (File);
            if Line_Last = 6 and then Line (1 .. 6) = "zdr=on" then
               return True;
            elsif Line_Last = 7 and then Line (1 .. 7) = "zdr=off" then
               return False;
            else
               return True;
            end if;
         end;
      end;
   exception
      when others =>
         if Ada.Text_IO.Is_Open (File) then
            Ada.Text_IO.Close (File);
         end if;
         return True;
   end Load_Require_ZDR;

   procedure Save_Preference (Model : String; Require_ZDR : Boolean) is
      use GNAT.OS_Lib;
      use Interfaces.C.Strings;
      Name : constant String := Path;
      Temp : chars_ptr := Null_Ptr;
      FD : File_Descriptor := Invalid_FD;
      Success : Boolean;
      Payload : constant String := Model & ASCII.LF
        & "zdr=" & (if Require_ZDR then "on" else "off") & ASCII.LF;
   begin
      if Name = "" then
         raise Ada.Text_IO.Use_Error;
      end if;
      Ada.Directories.Create_Path (Ada.Directories.Containing_Directory (Name));
      Temp := New_String (Name & ".XXXXXX");
      FD := Mkstemp (Temp);
      if FD = Invalid_FD then
         raise Ada.Text_IO.Use_Error;
      end if;
      if Write (FD, Payload'Address, Payload'Length) /= Payload'Length then
         raise Ada.Text_IO.Use_Error;
      end if;
      Close (FD, Success);
      FD := Invalid_FD;
      if not Success then
         raise Ada.Text_IO.Use_Error;
      end if;
      Rename_File (Value (Temp), Name, Success);
      if not Success then
         raise Ada.Text_IO.Use_Error;
      end if;
      Free (Temp);
   exception
      when others =>
         if FD /= Invalid_FD then
            Close (FD);
         end if;
         if Temp /= Null_Ptr then
            if FD /= Invalid_FD or else GNAT.OS_Lib.Is_Regular_File (Value (Temp))
            then
               Delete_File (Value (Temp), Success);
            end if;
            Free (Temp);
         end if;
         raise;
   end Save_Preference;

   function Format_Fixed (Value : Long_Float; Decimals : Natural) return String is
      Scale : Long_Float := 1.0;
      Scale_I : Long_Integer;
      Rounded, Whole, Fraction : Long_Integer;
   begin
      for I in 1 .. Decimals loop
         Scale := Scale * 10.0;
      end loop;
      if Value < 0.0 then
         return "";
      end if;
      Scale_I := Long_Integer (Scale);
      Rounded := Long_Integer (Long_Float'Rounding (Value * Scale));
      Whole := Rounded / Scale_I;
      Fraction := Rounded mod Scale_I;
      declare
         Whole_Image : constant String :=
           Ada.Strings.Fixed.Trim
             (Long_Integer'Image (Whole), Ada.Strings.Both);
         Frac_Text : String (1 .. Decimals);
         X : Long_Integer := Fraction;
      begin
         for I in reverse Frac_Text'Range loop
            Frac_Text (I) := Character'Val
              (Character'Pos ('0') + Natural (X mod 10));
            X := X / 10;
         end loop;
         if Decimals = 0 then
            return Whole_Image;
         else
            return Whole_Image & "." & Frac_Text;
         end if;
      end;
   end Format_Fixed;

   function Format_Route_Price (R : LLM.Transcription.Route_Info) return String is
      Prompt : constant Long_Float := R.Price_Prompt;
      Completion : constant Long_Float := R.Price_Completion;
   begin
      if not R.Has_Price or else Prompt < 0.0 then
         return "price unavailable";
      elsif R.Unit = LLM.Transcription.Unknown_Pricing then
         return "price unit unavailable";
      elsif Prompt = 0.0 and then Completion <= 0.0 then
         return "free";
      end if;
      case R.Unit is
         when LLM.Transcription.Per_Audio_Second =>
            return "$" & Format_Fixed (Prompt * 3_600.0, 4) & "/hr";
         when LLM.Transcription.Per_Audio_Hour =>
            return "$" & Format_Fixed (Prompt, 4) & "/hr";
         when LLM.Transcription.Per_Million_Tokens =>
            declare
               Input  : constant Long_Float := Prompt * 1_000_000.0;
               Output : constant Long_Float := Completion * 1_000_000.0;
            begin
               if Output > 0.0 then
                  return "$" & Format_Fixed (Input, 2) & "/M in, $"
                    & Format_Fixed (Output, 2) & "/M out";
               else
                  return "$" & Format_Fixed (Input, 2) & "/M tokens";
               end if;
            end;
         when LLM.Transcription.Unknown_Pricing =>
            return "price unit unavailable";
      end case;
   end Format_Route_Price;

   function Status_Text
     (Model : LLM.Transcription.Model_Info;
      Require_ZDR : Boolean;
      Zdr_Loaded : Boolean) return String
   is
      Eligible : constant Boolean :=
        LLM.Transcription.Eligible (Model, Require_ZDR);
   begin
      if Require_ZDR then
         if Eligible then
            return "Strict ZDR eligible";
         elsif not (for some R of Model.Routes => R.Json_Supported) then
            return "No JSON endpoint";
         elsif not Zdr_Loaded then
            return "ZDR metadata unavailable";
         else
            return "Not strict-ZDR eligible";
         end if;
      elsif Eligible then
         return "Standard routing";
      else
         return "No JSON endpoint";
      end if;
   end Status_Text;

   function Price_Summary
     (Model : LLM.Transcription.Model_Info;
      Require_ZDR : Boolean) return String
   is
      Result : Unbounded_String := Null_Unbounded_String;
      Eligible_Exists : constant Boolean :=
        LLM.Transcription.Eligible (Model, Require_ZDR);
      procedure Add (Text : String) is
         Delimited : constant String := "|" & To_String (Result) & "|";
      begin
         if Text'Length > 0
           and then Ada.Strings.Fixed.Index
             (Delimited, "|" & Text & "|") = 0
         then
            if Length (Result) > 0 then
               Append (Result, "; ");
            end if;
            Append (Result, Text);
         end if;
      end Add;
   begin
      for R of Model.Routes loop
         if R.Json_Supported
           and then (if not Require_ZDR or else not Eligible_Exists
                     then True else R.Strict_Eligible)
         then
            Add (Format_Route_Price (R));
         end if;
      end loop;
      if Length (Result) = 0 then
         return "price unavailable";
      end if;
      return To_String (Result);
   end Price_Summary;

   function Model_Details
     (Model : LLM.Transcription.Model_Info;
      Require_ZDR : Boolean;
      Zdr_Loaded : Boolean) return String
   is
      Result : Unbounded_String := Null_Unbounded_String;
      Has_Route : Boolean := False;
   begin
      Append (Result, To_String (Model.Name) & " (" & To_String (Model.Model_Id)
        & ")" & ASCII.LF);
      Append (Result, "Status: " & Status_Text (Model, Require_ZDR, Zdr_Loaded)
        & ASCII.LF);
      Append (Result, "Routes:" & ASCII.LF);
      for R of Model.Routes loop
         if R.Json_Supported then
            Has_Route := True;
            Append (Result, "  " & To_String (R.Provider_Name) & " ["
              & To_String (R.Tag) & "]: " & Format_Route_Price (R)
              & (if R.Strict_Eligible then " [strict ZDR]"
                 else " [standard only]") & ASCII.LF);
         end if;
      end loop;
      if not Has_Route then
         Append (Result, "  No JSON transcription routes." & ASCII.LF);
      end if;
      Append (Result, LLM.Transcription.Eligibility_Reason
        (Model, Require_ZDR, Zdr_Loaded));
      return To_String (Result);
   end Model_Details;

   procedure Choose
     (Parent : access Gtk.Window.Gtk_Window_Record'Class;
      Catalog : LLM.Transcription.Refresh_Result)
   is
      Dialog : Gtk_Dialog;
      Search : Gtk.Search_Entry.Gtk_Search_Entry;
      Zdr_Check : Gtk.Check_Button.Gtk_Check_Button;
      Store : Gtk.List_Store.Gtk_List_Store;
      View : Gtk.Tree_View.Gtk_Tree_View;
      Scroll : Gtk.Scrolled_Window.Gtk_Scrolled_Window;
      Note, Warning, Details, Count : Gtk.Label.Gtk_Label;
      Search_Row, Zdr_Row : Gtk.Box.Gtk_Box;
      Ignored : Gtk.Widget.Gtk_Widget;
      pragma Unreferenced (Ignored);
      Saved : constant String := Load_Model;
      Saved_ZDR : constant Boolean := Load_Require_ZDR;
      Require_ZDR : Boolean := Saved_ZDR;
      Choice : Gtk_Response_Type;

      Col_Model : constant Glib.Gint := 0;
      Col_Id : constant Glib.Gint := 1;
      Col_Providers : constant Glib.Gint := 2;
      Col_Price : constant Glib.Gint := 3;
      Col_Status : constant Glib.Gint := 4;
      Col_Search : constant Glib.Gint := 5;
      Col_Model_Id : constant Glib.Gint := 6;

      procedure Update_Warning;
      procedure Update_Selection;
      procedure Rebuild;
      procedure Select_Id (Id : String; Selected : out Boolean);
      procedure On_Search
        (Self : access Gtk.Search_Entry.Gtk_Search_Entry_Record'Class);
      procedure On_ZDR_Toggled
        (Self : access Gtk.Toggle_Button.Gtk_Toggle_Button_Record'Class);
      procedure On_Selection
        (Self : access Gtk.Tree_Selection.Gtk_Tree_Selection_Record'Class);

      function Selected_Id return String is
         Selection : constant Gtk.Tree_Selection.Gtk_Tree_Selection :=
           View.Get_Selection;
         Model : Gtk.Tree_Model.Gtk_Tree_Model;
         Iter : Gtk.Tree_Model.Gtk_Tree_Iter;
      begin
         Selection.Get_Selected (Model, Iter);
         if Iter = Gtk.Tree_Model.Null_Iter then
            return "";
         end if;
         return Gtk.Tree_Model.Get_String (Model, Iter, Col_Model_Id);
      end Selected_Id;

      procedure Select_Id (Id : String; Selected : out Boolean) is
         Iter : Gtk.Tree_Model.Gtk_Tree_Iter :=
           Gtk.Tree_Model.Get_Iter_First (+Store);
      begin
         Selected := False;
         while Iter /= Gtk.Tree_Model.Null_Iter loop
            if Gtk.Tree_Model.Get_String (+Store, Iter, Col_Model_Id) = Id then
               View.Get_Selection.Select_Iter (Iter);
               Selected := True;
               exit;
            end if;
            Gtk.Tree_Model.Next (+Store, Iter);
         end loop;
      end Select_Id;

      procedure Update_Warning is
      begin
         if Require_ZDR and then not Catalog.Zdr_Loaded then
            Warning.Set_Text
              ("Strict ZDR route metadata could not be loaded. Disable "
               & "Require ZDR to use standard routing, or reopen to retry.");
         elsif Require_ZDR then
            Warning.Set_Text
              ("Strict ZDR required: only publicly listed routes with explicit "
               & "non-Safety-Retention ZDR evidence are allowed. Verify that "
               & "your OpenRouter account or guardrail is set to ZDR only.");
         else
            Warning.Set_Text
              ("Standard OpenRouter routing: audio may be retained or used "
               & "for training by the upstream provider. Account or guardrail "
               & "settings still apply.");
         end if;
      end Update_Warning;

      procedure Update_Selection is
         Id : constant String := Selected_Id;
         Found : Boolean := False;
      begin
         Details.Set_Text ("");
         if Id = Disabled then
            Details.Set_Text ("Cloud dictation disabled.");
            Dialog.Set_Response_Sensitive (Gtk_Response_OK, True);
            return;
         end if;
         if Id = "" then
            Dialog.Set_Response_Sensitive (Gtk_Response_OK, False);
            return;
         end if;
         for M of Catalog.Models loop
            if To_String (M.Model_Id) = Id then
               Details.Set_Text
                 (Model_Details (M, Require_ZDR, Catalog.Zdr_Loaded));
               Dialog.Set_Response_Sensitive
                 (Gtk_Response_OK,
                  LLM.Transcription.Eligible (M, Require_ZDR));
               Found := True;
               exit;
            end if;
         end loop;
         if not Found then
            Dialog.Set_Response_Sensitive (Gtk_Response_OK, False);
         end if;
      end Update_Selection;

      procedure Rebuild is
         Keep : Unbounded_String := To_Unbounded_String (Selected_Id);
         Visible_Models : Natural := 0;
         Query : constant String :=
           Ada.Characters.Handling.To_Lower (Search.Get_Text);
         Row : Gtk.Tree_Model.Gtk_Tree_Iter;
         Selected : Boolean;
         function Has_Model (Id : String) return Boolean is
         begin
            for M of Catalog.Models loop
               if To_String (M.Model_Id) = Id then
                  return True;
               end if;
            end loop;
            return False;
         end Has_Model;
      begin
         if Keep = Null_Unbounded_String then
            if Saved /= "" and then Has_Model (Saved) then
               Keep := To_Unbounded_String (Saved);
            elsif Has_Model (Recommended) then
               Keep := To_Unbounded_String (Recommended);
            else
               Keep := To_Unbounded_String (Disabled);
            end if;
         end if;
         Store.Clear;
         Store.Append (Row);
         Store.Set (Row, Col_Model, "Disable cloud dictation");
         Store.Set (Row, Col_Id, "");
         Store.Set (Row, Col_Providers, "");
         Store.Set (Row, Col_Price, "");
         Store.Set (Row, Col_Status, "Off");
         Store.Set (Row, Col_Search, "disable cloud dictation off");
         Store.Set (Row, Col_Model_Id, Disabled);
         for M of Catalog.Models loop
            declare
               Id : constant String := To_String (M.Model_Id);
               Name : constant String := Coyote_GUI.Text_Safety.Clean
                 (To_String (M.Name));
               Providers : constant String :=
                 LLM.Transcription.Provider_Text (M, Require_ZDR);
               Price : constant String := Price_Summary (M, Require_ZDR);
               Status : constant String :=
                 Status_Text (M, Require_ZDR, Catalog.Zdr_Loaded);
               Search_Key : constant String := Ada.Characters.Handling.To_Lower
                 (Name & " " & Id & " " & Providers & " " & Status);
            begin
               if Query = "" or else Ada.Strings.Fixed.Index
                 (Search_Key, Query) /= 0
               then
                  Store.Append (Row);
                  Store.Set (Row, Col_Model, Name);
                  Store.Set (Row, Col_Id, Id);
                  Store.Set (Row, Col_Providers, Providers);
                  Store.Set (Row, Col_Price, Price);
                  Store.Set (Row, Col_Status, Status);
                  Store.Set (Row, Col_Search, Search_Key);
                  Store.Set (Row, Col_Model_Id, Id);
                  Visible_Models := Visible_Models + 1;
               end if;
            end;
         end loop;
         Count.Set_Text
           (Coyote_App.Utils.Format_Model_Picker_Count
              (Visible => Visible_Models, Filtered => Query'Length > 0));
         Select_Id (To_String (Keep), Selected);
         if not Selected then
            Select_Id (Disabled, Selected);
         end if;
         Update_Selection;
      end Rebuild;

      procedure On_Search
        (Self : access Gtk.Search_Entry.Gtk_Search_Entry_Record'Class)
      is
         pragma Unreferenced (Self);
      begin
         Rebuild;
      end On_Search;

      procedure On_ZDR_Toggled
        (Self : access Gtk.Toggle_Button.Gtk_Toggle_Button_Record'Class)
      is
         pragma Unreferenced (Self);
      begin
         Require_ZDR := Zdr_Check.Get_Active;
         Update_Warning;
         Rebuild;
      end On_ZDR_Toggled;

      procedure On_Selection
        (Self : access Gtk.Tree_Selection.Gtk_Tree_Selection_Record'Class)
      is
         pragma Unreferenced (Self);
      begin
         Update_Selection;
      end On_Selection;

      procedure Add_Column (Title : String; Col : Glib.Gint) is
         Column : Gtk.Tree_View_Column.Gtk_Tree_View_Column;
         Renderer : Gtk.Cell_Renderer_Text.Gtk_Cell_Renderer_Text;
         Dummy : Glib.Gint;
      begin
         Gtk.Cell_Renderer_Text.Gtk_New (Renderer);
         Gtk.Tree_View_Column.Gtk_New (Column);
         Column.Set_Title (Title);
         Column.Pack_Start (Renderer, Expand => True);
         Column.Add_Attribute (Renderer, "text", Col);
         Column.Set_Resizable (True);
         Dummy := View.Append_Column (Column);
      end Add_Column;
   begin
      Gtk.Dialog.Gtk_New (Dialog);
      Dialog.Set_Title ("Dictation Model");
      Dialog.Set_Transient_For (Parent);
      Dialog.Set_Modal (True);
      Dialog.Set_Destroy_With_Parent (True);
      Dialog.Set_Default_Size (920, 540);

      Gtk.Label.Gtk_New (Note,
        "Choosing a model enables cloud dictation. Stop & Transcribe "
        & "uploads microphone audio to OpenRouter and an upstream provider. "
        & "Charges may apply. Reopening refreshes models and endpoint pricing."
        & ASCII.LF & "Current: " & (if Saved = "" then "Disabled" else Saved)
        & (if Length (Catalog.Error_Message) > 0 then ASCII.LF &
            To_String (Catalog.Error_Message) else ""));
      Note.Set_Line_Wrap (True);
      Note.Set_Xalign (0.0);

      Gtk.Search_Entry.Gtk_New (Search);
      Search.Set_Placeholder_Text ("Search transcription models and providers");
      Search.On_Search_Changed (On_Search'Unrestricted_Access);
      Gtk.Label.Gtk_New (Count, "");
      Count.Set_Xalign (1.0);
      Count.Set_Width_Chars (12);
      Gtk.Box.Gtk_New_Hbox (Search_Row, Homogeneous => False, Spacing => 8);
      Search_Row.Set_Border_Width (4);
      Search_Row.Pack_Start (Search, True, True, 0);
      Search_Row.Pack_Start (Count, False, False, 0);

      Gtk.List_Store.Gtk_New
        (Store,
         (0 => Glib.GType_String,
          1 => Glib.GType_String,
          2 => Glib.GType_String,
          3 => Glib.GType_String,
          4 => Glib.GType_String,
          5 => Glib.GType_String,
          6 => Glib.GType_String));
      Gtk.Tree_View.Gtk_New (View, +Store);
      View.Set_Enable_Search (False);
      View.Get_Selection.On_Changed (On_Selection'Unrestricted_Access);
      Add_Column ("Model", Col_Model);
      Add_Column ("ID", Col_Id);
      Add_Column ("Providers", Col_Providers);
      Add_Column ("Price", Col_Price);
      Add_Column ("Status", Col_Status);
      Gtk.Scrolled_Window.Gtk_New (Scroll);
      Scroll.Set_Policy
        (Gtk.Enums.Policy_Automatic, Gtk.Enums.Policy_Automatic);
      Scroll.Add (View);

      Gtk.Check_Button.Gtk_New_With_Mnemonic
        (Zdr_Check, "_Require strict ZDR routes");
      Zdr_Check.Set_Active (Require_ZDR);
      Zdr_Check.On_Toggled (On_ZDR_Toggled'Unrestricted_Access);
      Gtk.Box.Gtk_New_Hbox (Zdr_Row, Homogeneous => False, Spacing => 8);
      Zdr_Row.Set_Border_Width (4);
      Zdr_Row.Pack_Start (Zdr_Check, False, False, 0);

      Gtk.Label.Gtk_New (Warning, "");
      Warning.Set_Line_Wrap (True);
      Warning.Set_Xalign (0.0);
      Gtk.Label.Gtk_New (Details, "");
      Details.Set_Line_Wrap (True);
      Details.Set_Xalign (0.0);
      Details.Set_Selectable (True);
      Ignored := Dialog.Add_Button ("_Cancel", Gtk_Response_Cancel);
      Ignored := Dialog.Add_Button ("_Apply", Gtk_Response_OK);

      Dialog.Get_Content_Area.Pack_Start (Note, False, True, 8);
      Dialog.Get_Content_Area.Pack_Start (Search_Row, False, True, 0);
      Dialog.Get_Content_Area.Pack_Start (Scroll, True, True, 4);
      Dialog.Get_Content_Area.Pack_Start (Zdr_Row, False, True, 0);
      Dialog.Get_Content_Area.Pack_Start (Warning, False, True, 4);
      Dialog.Get_Content_Area.Pack_Start (Details, False, True, 8);
      Update_Warning;
      Rebuild;
      Dialog.Show_All;
      loop
         Choice := Dialog.Run;
         exit when Choice /= Gtk_Response_OK;
         declare
            Id : constant String := Selected_Id;
         begin
            if Id = Disabled then
               Save_Preference ("", Require_ZDR);
               exit;
            elsif (for some M of Catalog.Models =>
                      To_String (M.Model_Id) = Id
                      and then LLM.Transcription.Eligible (M, Require_ZDR))
            then
               Save_Preference (Id, Require_ZDR);
               exit;
            else
               Details.Set_Text
                 ("Select an eligible model for the active routing policy.");
               Dialog.Set_Response_Sensitive (Gtk_Response_OK, False);
            end if;
         exception
            when others =>
               Details.Set_Text ("Could not save the dictation preference.");
         end;
      end loop;
      Dialog.Destroy;
   end Choose;
end Coyote_GUI.Dictation_Settings;
