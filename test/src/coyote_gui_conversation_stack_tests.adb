with AUnit.Test_Caller;
--  Coyote_GUI_Conversation_Stack_Tests body.
--
--  Project: coyote

with Ada.Calendar;
with Ada.Real_Time;
with Ada.Directories;
with Ada.Environment_Variables;
with Ada.Streams;
with Ada.Streams.Stream_IO;
with Ada.Text_IO;
with Interfaces.C;
with Interfaces.C.Strings;
with System;
with Coyote_Temp_Files;
with Gdk.Event;
with Gdk.Device;
with Gdk.Display;
with Gdk.Seat;
with Gdk.Rectangle;
with Gdk.Window;
with Gdk.Cursor;
with Gtk.Text_Iter;
with Gtk.Clipboard;
with Coyote_GUI.Rich_Text;
with Coyote_GUI.Text_Safety;
with Coyote_Renderer.Markup;
with Gtk.Text_Child_Anchor;
with GNAT.OS_Lib;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded;
with Glib;
with Glib.Object;
with Ada.Unchecked_Deallocation;
with AUnit.Assertions;
with Cairo;
with Gtk.Adjustment;
with Gtk.Box;
with Gtk.Button;
with Gtk.Container;
with Gtk.Widget;
with Coyote_App.Utils;
with Coyote_GUI;
with Coyote_GUI.Conversation_Stack.Testing;
with Coyote_GUI.Markdown_Links;
with Coyote_GUI.Math_Element;
with Coyote_Math_Jobs;
with Coyote_Turn_Summaries;
with Gtk.Enums;
with Glib.Properties;
with Gtk.Flow_Box;
with Gtk.Flow_Box_Child;
with Gtk.Frame;
with Gtk.Grid;
with Gtk.Label;
with Gtk.Progress_Bar;
with Gtk.Image;
with Gdk.Pixbuf;
with Gtk.Main;
with Gtk.Scrolled_Window;
with Gtk.Separator;
with Gtk.Expander;
with Gtk.Bin;
with Gtk.Tree_Model;
with Gtk.Tree_Store;
with Gtk.Tree_View;
with Glib.Values;
with Gtk.Text_Buffer;
with Gtk.Tooltip;
with Gtk.Text_Tag;
with Gtk.Text_Tag_Table;
with Gtk.Text_View;
with Gtk.Style_Context;
with Gdk.RGBA;
with Pango.Context;
with Pango.Font;
with Pango.Layout;

package body Coyote_GUI_Conversation_Stack_Tests is

   use type Glib.Gfloat;
   use type Glib.Gdouble;
   use type System.Address;
   use type Ada.Calendar.Time;
   use type Ada.Real_Time.Time;
   use type Ada.Real_Time.Time_Span;
   use type Gdk.Pixbuf.Gdk_Pixbuf;
   use type Gdk.Event.Gdk_Event_Type;
   use type Coyote_GUI.Math_Element.Instance_Access;
   use type Ada.Directories.File_Size;
   use type GNAT.OS_Lib.File_Descriptor;
   use type Glib.Gint;
   use type Glib.Guint;
   use type Interfaces.C.int;
   use type Gdk.Cursor.Gdk_Cursor_Type;
   use type Gtk.Box.Gtk_Box;
   use type Gtk.Image.Gtk_Image;
   use type Gtk.Image.Gtk_Image_Type;
   use type Gtk.Enums.Gtk_Orientation;
   use type Gtk.Flow_Box.Gtk_Flow_Box;
   use type Gtk.Flow_Box_Child.Gtk_Flow_Box_Child;
   use type Gtk.Frame.Gtk_Frame;
   use type Gtk.Grid.Gtk_Grid;
   use type Gtk.Label.Gtk_Label;
   use type Gtk.Progress_Bar.Gtk_Progress_Bar;
   use type Gtk.Scrolled_Window.Gtk_Scrolled_Window;
   use type Gtk.Text_View.Gtk_Text_View;
   use type Gtk.Text_Tag.Gtk_Text_Tag;
   use type Gtk.Text_Tag.Text_Tag_List.GSlist;
   use type Gtk.Window.Gtk_Window;
   use type Gtk.Separator.Gtk_Separator;
   use type Gtk.Button.Gtk_Button;
   use Ada.Strings.Fixed;
   use Ada.Strings.Unbounded;
   use type Gtk.Widget.Widget_List.Glist;
   use type Gtk.Expander.Gtk_Expander;
   use type Gtk.Widget.Gtk_Widget;
   use type Gtk.Image.Gtk_Image;

   Inline_View_Destroyed : Boolean := False;

   procedure On_Inline_View_Destroy
     (Widget : access Gtk.Widget.Gtk_Widget_Record'Class)
   is
      pragma Unreferenced (Widget);
   begin
      Inline_View_Destroyed := True;
   end On_Inline_View_Destroy;

   Fork_Called : Boolean  := False;
   Fork_Calls  : Natural  := 0;
   Fork_UUID   : Unbounded_String;
   Fork_Turn   : Positive := 1;
   Fork_Step   : Natural  := 0;

   procedure Capture_Fork (UUID : String; Turn_N : Positive; Step_N : Natural)
   is
   begin
      Fork_Called := True;
      Fork_Calls  := Fork_Calls + 1;
      Fork_UUID   := To_Unbounded_String (UUID);
      Fork_Turn   := Turn_N;
      Fork_Step   := Step_N;
   end Capture_Fork;
   use AUnit.Assertions;
   use Coyote_GUI;
   use Coyote_GUI.Conversation_Stack;
   use Coyote_GUI.Conversation_Stack.Testing;

   Image_Data : constant String :=
     "iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAFElEQVR4nGP4"
     & "z8DAAMIg4j8QMAAAM94G+lX/f/AAAAAASUVORK5CYII=";

   function Decode_PNG return String is
      function Value_Of (C : Character) return Integer is
      begin
         case C is
            when 'A' .. 'Z' =>
               return Character'Pos (C) - Character'Pos ('A');
            when 'a' .. 'z' =>
               return 26 + Character'Pos (C) - Character'Pos ('a');
            when '0' .. '9' =>
               return 52 + Character'Pos (C) - Character'Pos ('0');
            when '+' =>
               return 62;
            when '/' =>
               return 63;
            when others =>
               return -1;
         end case;
      end Value_Of;
      Output : String (1 .. (Image_Data'Length * 3) / 4);
      Count  : Natural := 0;
      Pos    : Natural := Image_Data'First;
      A      : Integer;
      B      : Integer;
      C      : Integer;
      D      : Integer;
   begin
      while Pos + 3 <= Image_Data'Last loop
         A := Value_Of (Image_Data (Pos));
         B := Value_Of (Image_Data (Pos + 1));
         C := Value_Of (Image_Data (Pos + 2));
         D := Value_Of (Image_Data (Pos + 3));
         Count := Count + 1;
         Output (Count) := Character'Val (A * 4 + B / 16);
         if Image_Data (Pos + 2) /= '=' then
            Count := Count + 1;
            Output (Count) := Character'Val ((B mod 16) * 16 + C / 4);
         end if;
         if Image_Data (Pos + 3) /= '=' then
            Count := Count + 1;
            Output (Count) := Character'Val ((C mod 4) * 64 + D);
         end if;
         Pos := Pos + 4;
      end loop;
      return Output (1 .. Count);
   end Decode_PNG;

   procedure Write_PNG (Path : String) is
      use Ada.Streams;
      use Ada.Streams.Stream_IO;
      File : File_Type;
      Bytes : constant String := Decode_PNG;
      Data : Stream_Element_Array (1 .. Stream_Element_Offset (Bytes'Length));
   begin
      for Index in Bytes'Range loop
         Data (Stream_Element_Offset (Index)) :=
           Stream_Element (Character'Pos (Bytes (Index)));
      end loop;
      Create (File, Out_File, Path);
      Write (File, Data);
      Close (File);
   end Write_PNG;

   function Find_Image_Count
     (Root : Gtk.Widget.Gtk_Widget) return Natural
   is
      Children : Gtk.Widget.Widget_List.Glist;
      Node     : Gtk.Widget.Widget_List.Glist;
      Count    : Natural := 0;
      Child    : Gtk.Widget.Gtk_Widget;
   begin
      if Root = null then
         return 0;
      end if;
      if Root.Get_Name = "coyote-response-image"
        and then Root.all in Gtk.Image.Gtk_Image_Record'Class
      then
         declare
            Image : constant Gtk.Image.Gtk_Image :=
              Gtk.Image.Gtk_Image (Root);
         begin
            if Gtk.Image.Get_Storage_Type (Image) = Gtk.Image.Image_Pixbuf then
               declare
                  Pixbuf : constant Gdk.Pixbuf.Gdk_Pixbuf :=
                    Gtk.Image.Get (Image);
               begin
                  if Pixbuf /= null then
                     Count := 1;
                  end if;
               end;
            end if;
         end;
      end if;
      if Root.all not in Gtk.Container.Gtk_Container_Record'Class then
         return Count;
      end if;
      Children := Gtk.Container.Get_Children
        (Gtk.Container.Gtk_Container (Root));
      Node := Gtk.Widget.Widget_List.First (Children);
      while Node /= Gtk.Widget.Widget_List.Null_List loop
         Child := Gtk.Widget.Widget_List.Get_Data (Node);
         Count := Count + Find_Image_Count (Child);
         Node := Gtk.Widget.Widget_List.Next (Node);
      end loop;
      Gtk.Widget.Widget_List.Free (Children);
      return Count;
   end Find_Image_Count;

   procedure Pump_Until_Images (T : Test; Expected : Natural) is
      Deadline : constant Ada.Real_Time.Time :=
        Ada.Real_Time.Clock + Ada.Real_Time.Seconds (2);
      Quit : Boolean;
      pragma Unreferenced (Quit);
   begin
      while Ada.Real_Time.Clock < Deadline
        and then Find_Image_Count
          (Gtk.Widget.Gtk_Widget (Widget (T.Stack.all))) < Expected
      loop
         if Gtk.Main.Events_Pending then
            Quit := Gtk.Main.Main_Iteration_Do (False);
         else
            delay 0.01;
         end if;
      end loop;
      Assert
        (Find_Image_Count (Gtk.Widget.Gtk_Widget (Widget (T.Stack.all)))
           >= Expected,
         "inline images commit before the two-second test deadline");
   end Pump_Until_Images;

   function Child_Anchor_At
     (Iter : System.Address) return System.Address;
   pragma Import
     (C, Child_Anchor_At, "gtk_text_iter_get_child_anchor");

   procedure Assert_Image_Anchor_At
     (T : Test; Offset : Glib.Gint; Message : String)
   is
      View   : constant Gtk.Text_View.Gtk_Text_View :=
        Active_Text_View (T.Stack.all);
      Buffer : constant Gtk.Text_Buffer.Gtk_Text_Buffer :=
        Gtk.Text_View.Get_Buffer (View);
      Iter   : Gtk.Text_Iter.Gtk_Text_Iter;
   begin
      Gtk.Text_Buffer.Get_Iter_At_Offset (Buffer, Iter, Offset);
      Assert
        (Child_Anchor_At (Iter'Address) /= System.Null_Address, Message);
   end Assert_Image_Anchor_At;

   procedure Drain_Gtk_Events is
      Quit : Boolean;
      pragma Unreferenced (Quit);
   begin
      for Attempt in 1 .. 300 loop
         if Gtk.Main.Events_Pending then
            Quit := Gtk.Main.Main_Iteration_Do (False);
         else
            delay 0.01;
         end if;
      end loop;
   end Drain_Gtk_Events;

   procedure Pump_Until_Math_Complete (LaTeX : String) is
      Deadline : constant Ada.Calendar.Time := Ada.Calendar.Clock + 3.0;
      Quit : Boolean;
      pragma Unreferenced (Quit);
      Element : Coyote_GUI.Math_Element.Instance_Access :=
        Coyote_GUI.Math_Element.New_Element (LaTeX, LaTeX);
   begin
      Assert (Element /= null, "math element is created for completion probe");
      while Ada.Calendar.Clock < Deadline
        and then Coyote_GUI.Math_Element.Is_Pending (Element.all)
      loop
         if Gtk.Main.Events_Pending then
            Quit := Gtk.Main.Main_Iteration_Do (False);
         else
            delay 0.01;
         end if;
      end loop;
      Assert
        (not Coyote_GUI.Math_Element.Is_Pending (Element.all),
         "math worker completes before the test deadline");
      Coyote_GUI.Math_Element.Free (Element);
   end Pump_Until_Math_Complete;

   procedure Pump_Until_Inline_Pixbufs
     (View : Gtk.Text_View.Gtk_Text_View; Expected : Natural)
   is
      Deadline : constant Ada.Real_Time.Time :=
        Ada.Real_Time.Clock + Ada.Real_Time.Seconds (2);
      Buffer : constant Gtk.Text_Buffer.Gtk_Text_Buffer :=
        Gtk.Text_View.Get_Buffer (View);
      Start_Iter : Gtk.Text_Iter.Gtk_Text_Iter;
      Count : Natural;
      Quit : Boolean;
      pragma Unreferenced (Quit);
   begin
      loop
         Count := 0;
         Buffer.Get_Start_Iter (Start_Iter);
         while not Gtk.Text_Iter.Is_End (Start_Iter) loop
            if Gtk.Text_Iter.Get_Pixbuf (Start_Iter) /= null then
               Count := Count + 1;
            end if;
            declare
               Moved : Boolean;
            begin
               Gtk.Text_Iter.Forward_Char (Start_Iter, Moved);
               exit when not Moved;
            end;
         end loop;
         exit when Count >= Expected
           or else Ada.Real_Time.Clock >= Deadline;
         Quit := Gtk.Main.Main_Iteration_Do (False);
         delay 0.01;
      end loop;
      Assert
        (Count >= Expected,
         "inline math pixbufs commit before the two-second test deadline");
   end Pump_Until_Inline_Pixbufs;

   function Display_Available return Boolean is
   begin
      return
        Ada.Environment_Variables.Exists ("DISPLAY")
        or else Ada.Environment_Variables.Exists ("WAYLAND_DISPLAY");
   exception
      when others =>
         return False;
   end Display_Available;

   overriding procedure Set_Up (T : in out Test) is
      FD   : GNAT.OS_Lib.File_Descriptor := GNAT.OS_Lib.Invalid_FD;
      Path : Unbounded_String;
   begin
      if Display_Available then
         Coyote_Temp_Files.Create (FD, Path);
         Assert (FD /= GNAT.OS_Lib.Invalid_FD,
                 "temporary image root is created");
         GNAT.OS_Lib.Close (FD);
         Ada.Directories.Delete_File (To_String (Path));
         Ada.Directories.Create_Directory (To_String (Path));
         T.Image_Root := Path;
         Gtk.Main.Init;
         T.Display_Available := True;
         Gtk.Window.Gtk_New (T.Parent, Gtk.Enums.Window_Toplevel);
         T.Stack := new Coyote_GUI.Conversation_Stack.Instance;
         Create (T.Stack.all, T.Parent.all'Access);
         T.Parent.Add (Widget (T.Stack.all));
         Set_Render_Markdown (T.Stack.all, True);
      end if;
   end Set_Up;

   overriding procedure Tear_Down (T : in out Test) is
   begin
      if T.Display_Available then
         if not T.Stack_Destroyed then
            Clear (T.Stack.all);
         end if;
         Coyote_Math_Jobs.Shutdown;
         if T.Parent /= null then
            T.Parent.Destroy;
            T.Parent := null;
         end if;
         Free_Stack : declare
            procedure Free is new Ada.Unchecked_Deallocation
              (Coyote_GUI.Conversation_Stack.Instance, Stack_Access);
         begin
            Free (T.Stack);
         end Free_Stack;
      end if;
      if Length (T.Image_Root) > 0 then
         begin
            Ada.Directories.Delete_Tree (To_String (T.Image_Root));
         exception
            when others =>
               null;
         end;
         T.Image_Root := Null_Unbounded_String;
      end if;
   end Tear_Down;

   procedure Test_Begin_Request_Finalizes_Open_Text_Block
     (T : in out Test)
   is
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, "partial");
      Assert (Text_Block_Open (T.Stack.all),
              "streaming opens the response text block");
      Assert (Response_Stream_Present (T.Stack.all),
              "streaming realizes the response text view");
      Begin_Request (T.Stack.all, "next request", Prompt);
      Assert (not Text_Block_Open (T.Stack.all),
              "a new request finalizes the open text block");
      Assert (Active_Text (T.Stack.all) = "next request",
              "a new request leaves no active response text");
   end Test_Begin_Request_Finalizes_Open_Text_Block;

   procedure Test_Clear_Removes_Active_Stream_Mark (T : in out Test) is
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, "partial");
      Assert (Text_Block_Open (T.Stack.all),
              "streaming opens the response text block");
      Clear (T.Stack.all);
      Assert (not Has_Focus (T.Stack.all),
              "clear removes focus before removing conversation widgets");
      Assert (not Text_Block_Open (T.Stack.all),
              "clear closes the active text block");
      Assert (Active_Text (T.Stack.all) = "",
              "clear removes the active response text");
      Begin_Request (T.Stack.all, "after clear", Prompt);
      Append_Text (T.Stack.all, "partial again");
      Assert (Text_Block_Open (T.Stack.all),
              "streaming reopens a text block after clear");
      End_Text_Block (T.Stack.all);
      Assert (Index (Active_Text (T.Stack.all), "partial again") > 0,
              "text after clear streams into a fresh view");
   end Test_Clear_Removes_Active_Stream_Mark;

   procedure Test_Set_Font_Applies_To_New_Response_Views (T : in out Test) is
      Font : Pango.Font.Pango_Font_Description :=
        Pango.Font.From_String ("sans 18");
   begin
      if not T.Display_Available then
         Pango.Font.Free (Font);
         return;
      end if;
      Set_Font (T.Stack.all, Font, Math_Scale => 1.0);
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, "styled");
      End_Text_Block (T.Stack.all);
      Assert (Active_Text_View (T.Stack.all) /= null,
              "font set before streaming leaves a response view");
      declare
         use type Pango.Context.Pango_Context;
         Context : constant Pango.Context.Pango_Context :=
           Active_Text_View (T.Stack.all).Get_Pango_Context;
      begin
         Assert
           (Pango.Font.To_String
              (Pango.Context.Get_Font_Description (Context)) = "sans 18",
            "new streamed response views inherit the configured font");
      end;
      Pango.Font.Free (Font);
   end Test_Set_Font_Applies_To_New_Response_Views;

   procedure Test_Set_Font_Applies_To_New_Table_Labels (T : in out Test) is
      Font   : Pango.Font.Pango_Font_Description :=
        Pango.Font.From_String ("sans 18");
      Source : constant String :=
        "| Name | Value |" & ASCII.LF & "| --- | --- |" & ASCII.LF
        & "| alpha | 42 |";
   begin
      if not T.Display_Available then
         Pango.Font.Free (Font);
         return;
      end if;
      Set_Font (T.Stack.all, Font, Math_Scale => 1.0);
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, Source);
      End_Text_Block (T.Stack.all);
      declare
         use type Pango.Context.Pango_Context;
         Context : constant Pango.Context.Pango_Context :=
           Table_Cell (T.Stack.all, 1, 1, 1).Get_Pango_Context;
      begin
         Assert
           (Pango.Font.To_String
              (Pango.Context.Get_Font_Description (Context)) = "sans 18",
            "new native table labels inherit the configured font");
      end;
      Pango.Font.Free (Font);
   end Test_Set_Font_Applies_To_New_Table_Labels;

   procedure Test_Native_Footer_Uses_Status_Row_And_Fork_Button
     (T : in out Test)
   is
      Summary : constant String := "[ctx 24k/400k (6%) | ^537 out | stop]";
   begin
      if not T.Display_Available then
         return;
      end if;
      Fork_Called := False;
      Fork_UUID   := Null_Unbounded_String;
      Fork_Turn   := 1;
      Fork_Step   := 0;
      Set_Fork_Handler (T.Stack.all, Capture_Fork'Access);
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, "response");
      End_Text_Block (T.Stack.all);
      Append_Turn_Footer
        (C       => T.Stack.all,
         Text    => "formatted footer" & ASCII.LF & Coyote_App.Utils.UC_HORIZ,
         Kind    => Final_Footer,
         Summary => Summary);
      Append_Fork_Action (T.Stack.all, "legacy label", "session-42", 3, 2);

      Assert
        (Footer_Separator (T.Stack.all) /= null,
         "footer uses a native GTK separator widget");
      Assert
        (Footer_Heading (T.Stack.all) = "Turn summary",
         "final footer uses a semantic summary heading");
      Assert
        (Footer_Summary (T.Stack.all) = Summary,
         "footer summary is rendered as a native label");
      Assert
        (not Footer_Summary_Selectable (T.Stack.all),
         "footer status label is not a selectable text control");
      Assert
        (Index (Footer_Summary (T.Stack.all), Coyote_App.Utils.UC_HORIZ) = 0,
         "footer summary does not contain a terminal separator");
      Assert
        (Fork_Button (T.Stack.all) /= null,
         "footer provides a native Fork button");
      Assert
        (Fork_Button (T.Stack.all).Get_Label = "Fork",
         "fork action uses a stable active-verb label");
      Assert
        (Fork_Button (T.Stack.all).Get_Can_Focus,
         "fork action is keyboard focusable");

      Fork_Button (T.Stack.all).Clicked;
      Assert (Fork_Called, "Fork button invokes the registered callback");
      Assert
        (To_String (Fork_UUID) = "session-42",
         "Fork callback receives the session UUID");
      Assert
        (Fork_Turn = 3 and then Fork_Step = 2,
         "Fork callback receives the turn and step");
   end Test_Native_Footer_Uses_Status_Row_And_Fork_Button;

   procedure Test_Typed_Footer_Renders_Context_Meter (T : in out Test) is
      Data : constant Coyote_Turn_Summaries.Snapshot :=
        (Available         => True,
         Context_Tokens    => Coyote_Turn_Summaries.Measured (24_000),
         Context_Window    => Coyote_Turn_Summaries.Measured (200_000),
         Output_Tokens     => Coyote_Turn_Summaries.Measured (537),
         Turn_Cost_Dmil    => Coyote_Turn_Summaries.Measured (17_000),
         Session_Cost_Dmil => Coyote_Turn_Summaries.Measured (124_000),
         Model_Text        => To_Unbounded_String ("test/model"),
         Stop_Reason_Text  => To_Unbounded_String ("end_turn"),
         others            => <>);
      Meter : Gtk.Progress_Bar.Gtk_Progress_Bar;
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, "response");
      End_Text_Block (T.Stack.all);
      Append_Turn_Footer
        (C       => T.Stack.all,
         Text    => "legacy footer",
         Kind    => Final_Footer,
         Summary => "[legacy summary]",
         Data    => Data);
      Assert
        (Footer_Fields (T.Stack.all) /= null,
         "typed footer creates a native field group");
      Assert
        (Footer_Field_Count (T.Stack.all) = 6,
         "typed footer renders every known metric");
      Assert
        (Footer_Field_Caption (T.Stack.all, 1) = "Context used:",
         "context field leads the typed footer");
      Meter := Footer_Context_Meter (T.Stack.all);
      Assert
        (Meter /= null,
         "known context window renders a native progress bar");
      Assert
        (Footer_Context_Readout (T.Stack.all) /= null,
         "context meter includes a native readout");
      Assert
        (Footer_Context_Readout (T.Stack.all).Get_Text =
           "24k of 200k tokens (12%)",
         "context readout reports used and window tokens");
      Assert
        (Meter.Get_Fraction > 0.11 and then Meter.Get_Fraction < 0.13,
         "context meter fraction tracks token usage");
      Assert
        (Footer_Field_Value (T.Stack.all, "Output") = "537 tokens",
         "typed footer renders output tokens");
      Assert
        (Footer_Field_Value (T.Stack.all, "Turn cost") = "$1.7000",
         "typed footer renders turn cost");
      Assert
        (Footer_Field_Value (T.Stack.all, "Session cost") = "$12.4000",
         "typed footer renders session cost");
      Assert
        (Footer_Field_Value (T.Stack.all, "Model") = "test/model",
         "typed footer renders the model");
      Assert
        (Footer_Field_Value (T.Stack.all, "Stop reason") = "end_turn",
         "typed footer renders the stop reason");
      Assert
        (Footer_Summary (T.Stack.all) = "",
         "typed metrics replace the legacy summary label");
   end Test_Typed_Footer_Renders_Context_Meter;

   procedure Test_Typed_Footer_Counts_Without_Window (T : in out Test) is
      Data : constant Coyote_Turn_Summaries.Snapshot :=
        (Available      => True,
         Context_Tokens => Coyote_Turn_Summaries.Measured (24_000),
         others         => <>);
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, "response");
      End_Text_Block (T.Stack.all);
      Append_Turn_Footer
        (C    => T.Stack.all,
         Text => "legacy footer",
         Kind => Final_Footer,
         Data => Data);
      Assert
        (Footer_Field_Count (T.Stack.all) = 1,
         "missing context window renders a single count field");
      Assert
        (Footer_Field_Caption (T.Stack.all, 1) = "Context used:",
         "count-only fallback keeps the context caption");
      Assert
        (Footer_Field_Value (T.Stack.all, "Context used") = "24k tokens",
         "count-only fallback reports used tokens without a window");
      Assert
        (Footer_Context_Meter (T.Stack.all) = null,
         "missing context window omits the progress bar");
      Assert
        (Footer_Context_Readout (T.Stack.all) = null,
         "missing context window omits the meter readout");
      Assert
        (Footer_Progress_Bar_Count (T.Stack.all) = 0,
         "count-only fallback contains no native bar");
   end Test_Typed_Footer_Counts_Without_Window;

   procedure Test_Typed_Footer_Zero_Context (T : in out Test) is
      Data : constant Coyote_Turn_Summaries.Snapshot :=
        (Available      => True,
         Context_Tokens => Coyote_Turn_Summaries.Measured (0),
         Context_Window => Coyote_Turn_Summaries.Measured (200_000),
         others         => <>);
      Meter : Gtk.Progress_Bar.Gtk_Progress_Bar;
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, "response");
      End_Text_Block (T.Stack.all);
      Append_Turn_Footer
        (C    => T.Stack.all,
         Text => "legacy footer",
         Kind => Final_Footer,
         Data => Data);
      Meter := Footer_Context_Meter (T.Stack.all);
      Assert
        (Meter /= null,
         "known zero context still renders a native bar");
      Assert
        (Meter.Get_Fraction = 0.0,
         "known zero context leaves the bar empty");
      Assert
        (Footer_Context_Readout (T.Stack.all).Get_Text =
           "0 of 200k tokens (0%)",
         "known zero context reports zero of the window");
      Assert
        (Footer_Field_Count (T.Stack.all) = 1,
         "known zero context adds no unrelated fields");
   end Test_Typed_Footer_Zero_Context;

   procedure Test_Typed_Footer_Remains_Static_After_Completion
     (T : in out Test)
   is
      Data : constant Coyote_Turn_Summaries.Snapshot :=
        (Available      => True,
         Context_Tokens => Coyote_Turn_Summaries.Measured (24_000),
         Context_Window => Coyote_Turn_Summaries.Measured (200_000),
         Output_Tokens  => Coyote_Turn_Summaries.Measured (537),
         others         => <>);
      Readout  : Gtk.Label.Gtk_Label;
      Fraction : Glib.Gdouble;
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, "response");
      End_Text_Block (T.Stack.all);
      Append_Turn_Footer
        (C    => T.Stack.all,
         Text => "legacy footer",
         Kind => Final_Footer,
         Data => Data);
      Readout := Footer_Context_Readout (T.Stack.all);
      Assert
        (Readout /= null,
         "typed footer readout exists before completion");
      Fraction := Footer_Context_Meter (T.Stack.all).Get_Fraction;
      Complete_Request (T.Stack.all, Completed);
      Drain_Gtk_Events;
      Assert
        (Is_Completed (T.Stack.all),
         "typed footer follows an explicitly completed exchange");
      Assert
        (Last_Status (T.Stack.all) = Completed,
         "completion status is retained beside the typed footer");
      Assert
        (Footer_Heading (T.Stack.all) = "Turn summary",
         "completed footer keeps its semantic heading");
      Assert
        (Footer_Field_Count (T.Stack.all) = 2,
         "completed footer keeps its typed fields");
      Assert
        (Footer_Context_Readout (T.Stack.all) = Readout,
         "completion does not replace the typed footer readout");
      Assert
        (Readout.Get_Text = "24k of 200k tokens (12%)",
         "completed footer readout remains static");
      Assert
        (Footer_Context_Meter (T.Stack.all).Get_Fraction = Fraction,
         "completed footer meter remains static");
   end Test_Typed_Footer_Remains_Static_After_Completion;

   procedure Test_Typed_Footer_Wraps_And_Zooms (T : in out Test) is
      Wide   : constant Glib.Gint := 1_200;
      Narrow : constant Glib.Gint := 640;
      Font   : Pango.Font.Pango_Font_Description :=
        Pango.Font.From_String ("sans 24");
      Data : constant Coyote_Turn_Summaries.Snapshot :=
        (Available      => True,
         Context_Tokens => Coyote_Turn_Summaries.Measured (24_000),
         Context_Window => Coyote_Turn_Summaries.Measured (200_000),
         Output_Tokens  => Coyote_Turn_Summaries.Measured (537),
         Turn_Cost_Dmil => Coyote_Turn_Summaries.Measured (17_000),
         Model_Text     => To_Unbounded_String
           ("provider/vision-model-with-a-long-identifier-for-wrapping"),
         others         => <>);
      Before_Zoom : Glib.Gint;
      After_Zoom  : Glib.Gint;
   begin
      if not T.Display_Available then
         Pango.Font.Free (Font);
         return;
      end if;
      T.Parent.Set_Default_Size (Wide, 600);
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, "response");
      End_Text_Block (T.Stack.all);
      Append_Turn_Footer
        (C    => T.Stack.all,
         Text => "legacy footer",
         Kind => Final_Footer,
         Data => Data);
      T.Parent.Show_All;
      Drain_Gtk_Events;
      Assert
        (Footer_Field_Count (T.Stack.all) = 4,
         "wrap fixture renders the expected footer fields");
      Assert
        (Footer_Row_Count (T.Stack.all) = 1,
         "wide transcript keeps footer fields on one row");
      for Index in 1 .. Footer_Field_Count (T.Stack.all) loop
         Assert
           (not Footer_Field_Focusable (T.Stack.all, Index),
            "footer cells do not add keyboard focus stops");
      end loop;
      T.Parent.Resize (Narrow, 600);
      Drain_Gtk_Events;
      Assert
        (Footer_Row_Count (T.Stack.all) > 1,
         "narrow transcript wraps footer fields onto new rows");
      T.Parent.Resize (Wide, 600);
      Drain_Gtk_Events;
      Assert
        (Footer_Row_Count (T.Stack.all) = 1,
         "widening the transcript restores a single footer row");
      Before_Zoom := Footer_Heading_Font_Size (T.Stack.all);
      Set_Font (T.Stack.all, Font, Math_Scale => 1.0);
      Drain_Gtk_Events;
      After_Zoom := Footer_Heading_Font_Size (T.Stack.all);
      Assert
        (After_Zoom > Before_Zoom,
         "transcript zoom enlarges footer text");
      Pango.Font.Free (Font);
   end Test_Typed_Footer_Wraps_And_Zooms;

   procedure Test_Final_Footer_Renders_Cache_Meter (T : in out Test) is
      Data : constant Coyote_Turn_Summaries.Snapshot :=
        (Available          => True,
         Context_Tokens     => Coyote_Turn_Summaries.Measured (24_000),
         Context_Window     => Coyote_Turn_Summaries.Measured (200_000),
         Cache_Read         => Coyote_Turn_Summaries.Measured (300),
         Cache_Input_Tokens => Coyote_Turn_Summaries.Measured (500),
         others             => <>);
      Cache : Gtk.Progress_Bar.Gtk_Progress_Bar;
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, "response");
      End_Text_Block (T.Stack.all);
      Append_Turn_Footer
        (C    => T.Stack.all,
         Text => "legacy footer",
         Kind => Final_Footer,
         Data => Data);
      Assert
        (Footer_Field_Count (T.Stack.all) = 2,
         "final footer shows context then cache reuse");
      Assert
        (Footer_Field_Caption (T.Stack.all, 1) = "Context used:",
         "context used remains the leading final footer field");
      Assert
        (Footer_Field_Caption (T.Stack.all, 2) = "Cache reuse rate:",
         "cache reuse follows context used");
      Assert
        (Footer_Context_Meter (T.Stack.all) /= null,
         "the context meter still renders beside the cache meter");
      Cache := Footer_Cache_Meter (T.Stack.all);
      Assert
        (Cache /= null,
         "the final footer renders a native cache reuse meter");
      Assert
        (Footer_Cache_Readout (T.Stack.all) /= null,
         "the cache meter includes a native readout");
      Assert
        (Footer_Cache_Readout (T.Stack.all).Get_Text =
           "300 of 500 input tokens (60%)",
         "the cache readout reports exact counts and truncated percent");
      Assert
        (abs (Cache.Get_Fraction - 0.6) < 1.0e-9,
         "the cache meter fraction is cached reads over input tokens");
      Assert
        (Cache.Get_Tooltip_Text =
           "Cache reuse rate: 300 of 500 input tokens in the final "
           & "model call of this turn",
         "the cache tooltip names the final model call of this turn");
      Assert
        (Footer_Field_Value (T.Stack.all, "Cache reuse rate") =
           "300 of 500 input tokens (60%)",
         "the cache field value exposes the overlaid readout");
      Assert
        (Footer_Progress_Bar_Count (T.Stack.all) = 2,
         "context and cache use independent native meters");
   end Test_Final_Footer_Renders_Cache_Meter;

   procedure Test_Final_Footer_Cache_Meter_Without_Window
     (T : in out Test)
   is
      Data : constant Coyote_Turn_Summaries.Snapshot :=
        (Available          => True,
         Context_Tokens     => Coyote_Turn_Summaries.Measured (24_000),
         Cache_Read         => Coyote_Turn_Summaries.Measured (300),
         Cache_Input_Tokens => Coyote_Turn_Summaries.Measured (500),
         others             => <>);
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, "response");
      End_Text_Block (T.Stack.all);
      Append_Turn_Footer
        (C    => T.Stack.all,
         Text => "legacy footer",
         Kind => Final_Footer,
         Data => Data);
      Assert
        (Footer_Field_Count (T.Stack.all) = 2,
         "cache reuse does not depend on a context window");
      Assert
        (Footer_Field_Caption (T.Stack.all, 1) = "Context used:",
         "context used becomes a count-only field without a window");
      Assert
        (Footer_Field_Value (T.Stack.all, "Context used") = "24k tokens",
         "the context count remains visible without a window");
      Assert
        (Footer_Context_Meter (T.Stack.all) = null,
         "the context field has no meter without a window");
      Assert
        (Footer_Context_Readout (T.Stack.all) = null,
         "the context field has no readout without a window");
      Assert
        (Footer_Field_Caption (T.Stack.all, 2) = "Cache reuse rate:",
         "the cache meter still follows context used");
      Assert
        (Footer_Cache_Meter (T.Stack.all) /= null,
         "cache reuse needs only its recorded input total");
      Assert
        (Footer_Cache_Readout (T.Stack.all).Get_Text =
           "300 of 500 input tokens (60%)",
         "the windowless cache readout keeps exact counts");
      Assert
        (Footer_Progress_Bar_Count (T.Stack.all) = 1,
         "only the cache field renders a native bar without a window");
   end Test_Final_Footer_Cache_Meter_Without_Window;

   procedure Test_Final_Footer_Cache_Meter_Measured_Zero
     (T : in out Test)
   is
      Data : constant Coyote_Turn_Summaries.Snapshot :=
        (Available          => True,
         Context_Tokens     => Coyote_Turn_Summaries.Measured (24_000),
         Context_Window     => Coyote_Turn_Summaries.Measured (200_000),
         Cache_Read         => Coyote_Turn_Summaries.Measured (0),
         Cache_Input_Tokens => Coyote_Turn_Summaries.Measured (500),
         others             => <>);
      Cache : Gtk.Progress_Bar.Gtk_Progress_Bar;
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, "response");
      End_Text_Block (T.Stack.all);
      Append_Turn_Footer
        (C    => T.Stack.all,
         Text => "legacy footer",
         Kind => Final_Footer,
         Data => Data);
      Cache := Footer_Cache_Meter (T.Stack.all);
      Assert
        (Cache /= null,
         "a measured zero cached-read count remains a real rate");
      Assert
        (Cache.Get_Fraction = 0.0,
         "a measured zero leaves the cache bar empty");
      Assert
        (Footer_Cache_Readout (T.Stack.all).Get_Text =
           "0 of 500 input tokens (0%)",
         "a measured zero reports zero of the recorded input");
      Assert
        (Cache.Get_Tooltip_Text =
           "Cache reuse rate: 0 of 500 input tokens in the final "
           & "model call of this turn",
         "the measured zero tooltip keeps exact counts");
      Assert
        (Footer_Field_Value (T.Stack.all, "Cache reuse rate") =
           "0 of 500 input tokens (0%)",
         "the measured zero field exposes the overlaid readout");
   end Test_Final_Footer_Cache_Meter_Measured_Zero;

   procedure Test_Final_Footer_Cache_Meter_Omitted_Without_Input
     (T : in out Test)
   is
      Data : constant Coyote_Turn_Summaries.Snapshot :=
        (Available      => True,
         Context_Tokens => Coyote_Turn_Summaries.Measured (24_000),
         Context_Window => Coyote_Turn_Summaries.Measured (200_000),
         Cache_Read     => Coyote_Turn_Summaries.Measured (300),
         others         => <>);
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, "response");
      End_Text_Block (T.Stack.all);
      Append_Turn_Footer
        (C    => T.Stack.all,
         Text => "legacy footer",
         Kind => Final_Footer,
         Data => Data);
      Assert
        (Footer_Field_Count (T.Stack.all) = 1,
         "a missing input total omits the cache field");
      Assert
        (Footer_Field_Caption (T.Stack.all, 1) = "Context used:",
         "omitting cache leaves the context field in place");
      Assert
        (Footer_Cache_Meter (T.Stack.all) = null,
         "a missing input total renders no cache meter");
      Assert
        (Footer_Cache_Readout (T.Stack.all) = null,
         "a missing input total renders no cache readout");
      Assert
        (Footer_Field_Value (T.Stack.all, "Cache reuse rate") = "",
         "a missing input total leaves no cache field value");
      Assert
        (Footer_Progress_Bar_Count (T.Stack.all) = 1,
         "only the context meter remains when cache input is unknown");
   end Test_Final_Footer_Cache_Meter_Omitted_Without_Input;

   procedure Test_Final_Footer_Cache_Meter_Omitted_Without_Read
     (T : in out Test)
   is
      Data : constant Coyote_Turn_Summaries.Snapshot :=
        (Available          => True,
         Context_Tokens     => Coyote_Turn_Summaries.Measured (24_000),
         Context_Window     => Coyote_Turn_Summaries.Measured (200_000),
         Cache_Input_Tokens => Coyote_Turn_Summaries.Measured (500),
         others             => <>);
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, "response");
      End_Text_Block (T.Stack.all);
      Append_Turn_Footer
        (C    => T.Stack.all,
         Text => "legacy footer",
         Kind => Final_Footer,
         Data => Data);
      Assert
        (Footer_Field_Count (T.Stack.all) = 1,
         "a missing cached-read count omits the cache field");
      Assert
        (Footer_Cache_Meter (T.Stack.all) = null,
         "a missing cached-read count renders no cache meter");
      Assert
        (Footer_Cache_Readout (T.Stack.all) = null,
         "a missing cached-read count renders no cache readout");
      Assert
        (Footer_Field_Value (T.Stack.all, "Cache reuse rate") = "",
         "a missing cached-read count leaves no cache field value");
      Assert
        (Footer_Progress_Bar_Count (T.Stack.all) = 1,
         "only the context meter remains when cache reads are unknown");
   end Test_Final_Footer_Cache_Meter_Omitted_Without_Read;

   procedure Test_Final_Footer_Cache_Meter_Omitted_For_Zero_Input
     (T : in out Test)
   is
      Data : constant Coyote_Turn_Summaries.Snapshot :=
        (Available          => True,
         Context_Tokens     => Coyote_Turn_Summaries.Measured (24_000),
         Context_Window     => Coyote_Turn_Summaries.Measured (200_000),
         Cache_Read         => Coyote_Turn_Summaries.Measured (300),
         Cache_Input_Tokens => Coyote_Turn_Summaries.Measured (0),
         others             => <>);
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, "response");
      End_Text_Block (T.Stack.all);
      Append_Turn_Footer
        (C    => T.Stack.all,
         Text => "legacy footer",
         Kind => Final_Footer,
         Data => Data);
      Assert
        (Footer_Field_Count (T.Stack.all) = 1,
         "a zero input total cannot define a cache rate");
      Assert
        (Footer_Cache_Meter (T.Stack.all) = null,
         "a zero input total renders no cache meter");
      Assert
        (Footer_Cache_Readout (T.Stack.all) = null,
         "a zero input total renders no cache readout");
      Assert
        (Footer_Field_Value (T.Stack.all, "Cache reuse rate") = "",
         "a zero input total leaves no cache field value");
      Assert
        (Footer_Progress_Bar_Count (T.Stack.all) = 1,
         "only the context meter remains for zero cache input");
   end Test_Final_Footer_Cache_Meter_Omitted_For_Zero_Input;

   procedure Test_Step_Footer_Renders_Cache_Meter (T : in out Test) is
      Data : constant Coyote_Turn_Summaries.Snapshot :=
        (Available          => True,
         Context_Tokens     => Coyote_Turn_Summaries.Measured (24_000),
         Context_Window     => Coyote_Turn_Summaries.Measured (200_000),
         Cache_Read         => Coyote_Turn_Summaries.Measured (300),
         Cache_Input_Tokens => Coyote_Turn_Summaries.Measured (500),
         others             => <>);
      Cache : Gtk.Progress_Bar.Gtk_Progress_Bar;
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, "response");
      End_Text_Block (T.Stack.all);
      Append_Turn_Footer
        (C    => T.Stack.all,
         Text => "legacy footer",
         Kind => Step_Footer,
         Data => Data);
      Assert
        (Ada.Strings.Fixed.Index
           (Footer_Heading (T.Stack.all), "Step ") = 1,
         "the cache step fixture renders a Step summary");
      Assert
        (Footer_Field_Count (T.Stack.all) = 2,
         "a Step summary shows context then cache reuse");
      Assert
        (Footer_Field_Caption (T.Stack.all, 1) = "Context used:",
         "context used remains the leading Step field");
      Assert
        (Footer_Field_Caption (T.Stack.all, 2) = "Cache reuse rate:",
         "Step cache reuse follows context used");
      Assert
        (Footer_Context_Meter (T.Stack.all) /= null,
         "the Step context meter still renders beside the cache meter");
      Cache := Footer_Cache_Meter (T.Stack.all);
      Assert
        (Cache /= null,
         "a Step summary renders a native cache reuse meter");
      Assert
        (Footer_Cache_Readout (T.Stack.all) /= null,
         "the Step cache meter includes a native readout");
      Assert
        (Footer_Cache_Readout (T.Stack.all).Get_Text =
           "300 of 500 input tokens (60%)",
         "the Step cache readout reports exact counts and percent");
      Assert
        (abs (Cache.Get_Fraction - 0.6) < 1.0e-9,
         "the Step cache fraction is cached reads over input tokens");
      Assert
        (Cache.Get_Tooltip_Text =
           "Cache reuse rate: 300 of 500 input tokens in the model call "
           & "for this step",
         "the Step cache tooltip names the model call for this step");
      Assert
        (Footer_Field_Value (T.Stack.all, "Cache reuse rate") =
           "300 of 500 input tokens (60%)",
         "the Step cache field exposes the overlaid readout");
      Assert
        (Footer_Progress_Bar_Count (T.Stack.all) = 2,
         "the Step summary uses the same native meters as the final one");
   end Test_Step_Footer_Renders_Cache_Meter;

   procedure Test_Step_Footer_Cache_Meter_Omitted_Without_Input
     (T : in out Test)
   is
      Data : constant Coyote_Turn_Summaries.Snapshot :=
        (Available      => True,
         Context_Tokens => Coyote_Turn_Summaries.Measured (24_000),
         Context_Window => Coyote_Turn_Summaries.Measured (200_000),
         Cache_Read     => Coyote_Turn_Summaries.Measured (300),
         others         => <>);
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, "response");
      End_Text_Block (T.Stack.all);
      Append_Turn_Footer
        (C    => T.Stack.all,
         Text => "legacy footer",
         Kind => Step_Footer,
         Data => Data);
      Assert
        (Footer_Field_Count (T.Stack.all) = 1,
         "a missing input total omits the Step cache field");
      Assert
        (Footer_Cache_Meter (T.Stack.all) = null,
         "a missing input total renders no Step cache meter");
      Assert
        (Footer_Cache_Readout (T.Stack.all) = null,
         "a missing input total renders no Step cache readout");
      Assert
        (Footer_Field_Value (T.Stack.all, "Cache reuse rate") = "",
         "a missing input total leaves no Step cache field value");
      Assert
        (Footer_Progress_Bar_Count (T.Stack.all) = 1,
         "only the Step context meter remains without cache input");
   end Test_Step_Footer_Cache_Meter_Omitted_Without_Input;

   procedure Test_Step_Footer_Cache_Meter_Omitted_Without_Read
     (T : in out Test)
   is
      Data : constant Coyote_Turn_Summaries.Snapshot :=
        (Available          => True,
         Context_Tokens     => Coyote_Turn_Summaries.Measured (24_000),
         Context_Window     => Coyote_Turn_Summaries.Measured (200_000),
         Cache_Input_Tokens => Coyote_Turn_Summaries.Measured (500),
         others             => <>);
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, "response");
      End_Text_Block (T.Stack.all);
      Append_Turn_Footer
        (C    => T.Stack.all,
         Text => "legacy footer",
         Kind => Step_Footer,
         Data => Data);
      Assert
        (Footer_Field_Count (T.Stack.all) = 1,
         "a missing cached-read count omits the Step cache field");
      Assert
        (Footer_Cache_Meter (T.Stack.all) = null,
         "a missing cached-read count renders no Step cache meter");
      Assert
        (Footer_Cache_Readout (T.Stack.all) = null,
         "a missing cached-read count renders no Step cache readout");
      Assert
        (Footer_Field_Value (T.Stack.all, "Cache reuse rate") = "",
         "a missing cached-read count leaves no Step cache field value");
      Assert
        (Footer_Progress_Bar_Count (T.Stack.all) = 1,
         "only the Step context meter remains without cache reads");
   end Test_Step_Footer_Cache_Meter_Omitted_Without_Read;

   procedure Test_Step_Footer_Cache_Meter_Omitted_For_Zero_Input
     (T : in out Test)
   is
      Data : constant Coyote_Turn_Summaries.Snapshot :=
        (Available          => True,
         Context_Tokens     => Coyote_Turn_Summaries.Measured (24_000),
         Context_Window     => Coyote_Turn_Summaries.Measured (200_000),
         Cache_Read         => Coyote_Turn_Summaries.Measured (300),
         Cache_Input_Tokens => Coyote_Turn_Summaries.Measured (0),
         others             => <>);
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, "response");
      End_Text_Block (T.Stack.all);
      Append_Turn_Footer
        (C    => T.Stack.all,
         Text => "legacy footer",
         Kind => Step_Footer,
         Data => Data);
      Assert
        (Footer_Field_Count (T.Stack.all) = 1,
         "a zero input total cannot define a Step cache rate");
      Assert
        (Footer_Cache_Meter (T.Stack.all) = null,
         "a zero input total renders no Step cache meter");
      Assert
        (Footer_Cache_Readout (T.Stack.all) = null,
         "a zero input total renders no Step cache readout");
      Assert
        (Footer_Field_Value (T.Stack.all, "Cache reuse rate") = "",
         "a zero input total leaves no Step cache field value");
      Assert
        (Footer_Progress_Bar_Count (T.Stack.all) = 1,
         "only the Step context meter remains for zero cache input");
   end Test_Step_Footer_Cache_Meter_Omitted_For_Zero_Input;

   procedure Test_Final_Footer_Cache_Meter_Stays_Frozen
     (T : in out Test)
   is
      Data : Coyote_Turn_Summaries.Snapshot :=
        (Available          => True,
         Context_Tokens     => Coyote_Turn_Summaries.Measured (24_000),
         Context_Window     => Coyote_Turn_Summaries.Measured (200_000),
         Cache_Read         => Coyote_Turn_Summaries.Measured (300),
         Cache_Input_Tokens => Coyote_Turn_Summaries.Measured (500),
         others             => <>);
      Cache    : Gtk.Progress_Bar.Gtk_Progress_Bar;
      Readout  : Gtk.Label.Gtk_Label;
      Fraction : Glib.Gdouble;
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, "response");
      End_Text_Block (T.Stack.all);
      Append_Turn_Footer
        (C    => T.Stack.all,
         Text => "legacy footer",
         Kind => Final_Footer,
         Data => Data);
      Cache := Footer_Cache_Meter (T.Stack.all);
      Readout := Footer_Cache_Readout (T.Stack.all);
      Assert
        (Cache /= null and then Readout /= null,
         "the frozen cache fixture starts with live widgets");
      Fraction := Cache.Get_Fraction;
      Data.Cache_Read := Coyote_Turn_Summaries.Measured (900);
      Data.Cache_Input_Tokens := Coyote_Turn_Summaries.Measured (1_000);
      Data.Context_Tokens := Coyote_Turn_Summaries.Measured (1);
      Data.Context_Window := Coyote_Turn_Summaries.Measured (1);
      Complete_Request (T.Stack.all, Completed);
      Drain_Gtk_Events;
      Assert
        (Is_Completed (T.Stack.all),
         "the frozen cache fixture follows explicit completion");
      Assert
        (Footer_Cache_Meter (T.Stack.all) = Cache,
         "completion does not replace the cache meter");
      Assert
        (Footer_Cache_Readout (T.Stack.all) = Readout,
         "completion does not replace the cache readout");
      Assert
        (Readout.Get_Text = "300 of 500 input tokens (60%)",
         "the cache readout keeps the frozen counts");
      Assert
        (Cache.Get_Fraction = Fraction,
         "the cache meter keeps the frozen fraction");
      Assert
        (Cache.Get_Tooltip_Text =
           "Cache reuse rate: 300 of 500 input tokens in the final "
           & "model call of this turn",
         "the cache tooltip keeps the frozen final-call counts");
      Assert
        (Footer_Field_Count (T.Stack.all) = 2,
         "completion does not add or remove cache fields");
      Assert
        (Footer_Context_Readout (T.Stack.all).Get_Text =
           "24k of 200k tokens (12%)",
         "the context readout keeps its frozen counts");
   end Test_Final_Footer_Cache_Meter_Stays_Frozen;

   procedure Ignore_Response_Capture
     (Parent : Gtk.Window.Gtk_Window; Binding : Natural;
      Recording : Cairo.Cairo_Surface; Width, Height : Natural;
      Error : String)
   is
      pragma Unreferenced (Parent, Binding, Recording, Width, Height, Error);
   begin
      null;
   end Ignore_Response_Capture;

   function Ignore_Tool_Import
     (Parent : Gtk.Window.Gtk_Window; Binding : Natural;
      Data : Unbounded_String; Media_Type : String) return Boolean
   is
      pragma Unreferenced (Parent, Binding, Data, Media_Type);
   begin
      return True;
   end Ignore_Tool_Import;

   procedure Test_Actions_Fit_Narrow_Transcript (T : in out Test) is
      Width : constant Glib.Gint := 636;
      Long_Value : constant String (1 .. 80) := (others => 'W');

      procedure Check_Button (Button : Gtk.Widget.Gtk_Widget) is
         X, Y, Minimum, Natural_Width : Glib.Gint;
         Translated : Boolean;
      begin
         Assert (Button /= null, "transcript action exists");
         Button.Translate_Coordinates (T.Parent, 0, 0, X, Y, Translated);
         Button.Get_Preferred_Width (Minimum, Natural_Width);
         Assert
           (Translated and then Button.Get_Mapped and then X >= 0
            and then Button.Get_Allocated_Width >= Natural_Width
            and then X + Button.Get_Allocated_Width <= Width,
            "transcript action fits at" & Width'Image & ": "
            & Gtk.Button.Gtk_Button (Button).Get_Label);
      end Check_Button;
      function Child_Named (Box : Gtk.Box.Gtk_Box; Name : String)
        return Gtk.Widget.Gtk_Widget
      is
         use Gtk.Widget.Widget_List;
         Children : Glist := Box.Get_Children;
         Node     : Glist := First (Children);
         Found    : Gtk.Widget.Gtk_Widget;
      begin
         Search : while Node /= Null_List loop
            Found := Get_Data (Node);
            exit Search when Found.Get_Name = Name;
            Found := null;
            Node := Next (Node);
         end loop Search;
         Free (Children);
         return Found;
      end Child_Named;
   begin
      if not T.Display_Available then
         return;
      end if;
      T.Parent.Set_Default_Size (Width, 520);
      Set_Tool_Image_Handler (T.Stack.all, Ignore_Tool_Import'Access, 0);
      Set_Response_Capture_Handler
        (T.Stack.all, Ignore_Response_Capture'Access);
      Begin_Request (T.Stack.all, "request", Prompt);
      Begin_Tool
        (C          => T.Stack.all,
         Name       => "shell",
         Args       => "{""command"":""" & Long_Value & """}",
         Session_Id => "session",
         Tool_Id    => "wide-tool");
      End_Tool (T.Stack.all, "wide-tool", Error, Long_Value);
      Begin_Tool
        (C          => T.Stack.all,
         Name       => "shell",
         Args       => "{""command"":""" & Long_Value & """}",
         Session_Id => "session",
         Tool_Id    => "image-tool");
      End_Tool
        (T.Stack.all, "image-tool", Success,
         "iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAFElEQVR4nGP4"
         & "z8DAAMIg4j8QMAAAM94G+lX/f/AAAAAASUVORK5CYII=", "image/png");
      Append_Text (T.Stack.all, "response");
      declare
         Section : constant Gtk.Box.Gtk_Box := Gtk.Box.Gtk_Box
           (Active_Text_View (T.Stack.all).Get_Parent);
         Card : constant Gtk.Box.Gtk_Box := Gtk.Box.Gtk_Box
           (Tool_Action_Box (T.Stack.all, "image-tool").Get_Parent);
      begin
         End_Response (T.Stack.all);
         Append_Turn_Footer (T.Stack.all, "step", Step_Footer);
         Append_Fork_Action (T.Stack.all, "", "session", 15, 5);
         T.Parent.Show_All;
         Drain_Gtk_Events;

         Check_Button (Child_Named (Section, "coyote-response-add-to-canvas"));
         Check_Button (Gtk.Widget.Gtk_Widget (Fork_Button (T.Stack.all)));
         Check_Button (Child_Named (Card, "coyote-tool-add-to-canvas"));
      end;
   end Test_Actions_Fit_Narrow_Transcript;

   procedure Test_Reflows_Transcript_On_Resize (T : in out Test) is
      WIDE_WIDTH   : constant Glib.Gint := 1_200;
      NARROW_WIDTH : constant Glib.Gint := 636;
      View         : Gtk.Text_View.Gtk_Text_View;
      Viewport     : Gtk.Widget.Gtk_Widget;
      Response     : Gtk.Widget.Gtk_Widget;
      Fork         : Gtk.Widget.Gtk_Widget;
      Wide_Height  : Glib.Gint;
      Text         : Unbounded_String;

      procedure Check_Button (Button : Gtk.Widget.Gtk_Widget) is
         X, Y, Minimum, Natural_Width : Glib.Gint;
         Translated : Boolean;
      begin
         Button.Translate_Coordinates (Viewport, 0, 0, X, Y, Translated);
         Button.Get_Preferred_Width (Minimum, Natural_Width);
         Assert
           (Translated and then Button.Get_Mapped and then X >= 0
            and then Button.Get_Allocated_Width >= Natural_Width
            and then X + Button.Get_Allocated_Width <=
              Viewport.Get_Allocated_Width,
            "clipped transcript action: "
            & Gtk.Button.Gtk_Button (Button).Get_Label);
      end Check_Button;

      procedure Check_Layout (Width : Glib.Gint) is
         Last : Gtk.Text_Iter.Gtk_Text_Iter;
         Y, Height : Glib.Gint;
      begin
         Drain_Gtk_Events;
         Assert
           (Viewport.Get_Allocated_Width = Width,
            "expected viewport width" & Width'Image & "; got"
            & Viewport.Get_Allocated_Width'Image);
         Check_Button (Response);
         Check_Button (Fork);
         View.Get_Buffer.Get_End_Iter (Last);
         View.Get_Line_Yrange (Last, Y, Height);
         Assert
           (Height > 0 and then Y + Height <= View.Get_Allocated_Height,
            "end of wrapped text fits at" & Width'Image
            & "; view height" & View.Get_Allocated_Height'Image
            & ", text ends at" & Glib.Gint'Image (Y + Height));
      end Check_Layout;
   begin
      if not T.Display_Available then
         return;
      end if;
      T.Parent.Set_Default_Size (WIDE_WIDTH, 600);
      Set_Render_Markdown (T.Stack.all, False);
      Set_Response_Capture_Handler
        (T.Stack.all, Ignore_Response_Capture'Access);
      Begin_Request (T.Stack.all, "request", Prompt);
      for I in 1 .. 65 loop
         Append (Text, "Plain wrapped transcript text. ");
      end loop;
      Append (Text, "Last line.");
      Append_Text (T.Stack.all, To_String (Text));
      View := Active_Text_View (T.Stack.all);
      End_Response (T.Stack.all);
      Append_Turn_Footer (T.Stack.all, "step", Step_Footer);
      Append_Fork_Action (T.Stack.all, "", "session", 15, 5);
      Fork := Gtk.Widget.Gtk_Widget (Fork_Button (T.Stack.all));
      Viewport := Widget (T.Stack.all).Get_Child;
      Find_Response : declare
         use Gtk.Widget.Widget_List;
         Section : constant Gtk.Box.Gtk_Box :=
           Gtk.Box.Gtk_Box (View.Get_Parent);
         Children : Glist := Section.Get_Children;
         Node : Glist := First (Children);
      begin
         Search : while Node /= Null_List loop
            Response := Get_Data (Node);
            exit Search when Response.Get_Name =
              "coyote-response-add-to-canvas";
            Response := null;
            Node := Next (Node);
         end loop Search;
         Free (Children);
      end Find_Response;
      Assert (Response /= null and then Fork /= null,
              "both transcript actions were created");

      T.Parent.Show_All;
      Check_Layout (WIDE_WIDTH);
      Wide_Height := View.Get_Allocated_Height;
      T.Parent.Resize (NARROW_WIDTH, 600);
      Check_Layout (NARROW_WIDTH);
      Assert (View.Get_Allocated_Height > Wide_Height,
              "wrapped text grows when the window shrinks");
      T.Parent.Resize (WIDE_WIDTH, 600);
      Check_Layout (WIDE_WIDTH);
      Assert (View.Get_Allocated_Height = Wide_Height,
              "the original text height returns when the window grows");
   end Test_Reflows_Transcript_On_Resize;

   procedure Test_Creates_Single_Outer_Host (T : in out Test) is
   begin
      if not T.Display_Available then
         return;
      end if;
      Assert
        (Host_Widget (T.Stack.all) /= null,
         "stack creates one outer scrolled window");
   end Test_Creates_Single_Outer_Host;

   procedure Test_Request_And_Streaming_Are_Incremental (T : in out Test) is
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, "first");
      Append_Text (T.Stack.all, " second");
      End_Text_Block (T.Stack.all);
      Assert (Has_Exchange (T.Stack.all), "request creates an exchange");
      Assert
        (Active_Text_View (T.Stack.all) /= null
         and then Active_Text_View (T.Stack.all).Get_Visible,
         "dynamically-created native text is visible");
   end Test_Request_And_Streaming_Are_Incremental;

   procedure Test_Text_Safety_Task_Guard (T : in out Test) is
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "owner", Prompt);
      declare
         Buffer : constant Gtk.Text_Buffer.Gtk_Text_Buffer :=
           Active_Text_View (T.Stack.all).Get_Buffer;
         Rejected : Boolean := False;
      begin
         declare
            task Other_Task;
            task body Other_Task is
            begin
               Coyote_GUI.Text_Safety.Append (Buffer, "wrong task");
            exception
               when Program_Error =>
                  Rejected := True;
            end Other_Task;
         begin
            null;
         end;
         Assert (Rejected, "off-task boundary call raises Program_Error");
      end;
      --  The dependent task has terminated before this buffer is inspected.
      Assert (Active_Text (T.Stack.all) = "owner",
              "off-task append cannot mutate GTK text");
   end Test_Text_Safety_Task_Guard;

   procedure Test_Text_Safety_Request (T : in out Test) is
      Replacement : constant String :=
        Character'Val (16#EF#) & Character'Val (16#BF#)
        & Character'Val (16#BD#);
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request
        (T.Stack.all, "a" & ASCII.NUL & Character'Val (16#FF#) & "z", Prompt);
      Assert
        (Active_Text (T.Stack.all) = "a" & Replacement & Replacement & "z",
         "request text replaces NUL/invalid bytes without truncating suffix");
      Assert
        (Set_Search_Query (T.Stack.all, "" & ASCII.NUL) = 2,
         "search uses the same NUL-safe presentation boundary");
   end Test_Text_Safety_Request;

   procedure Test_Text_Safety_Response (T : in out Test) is
      Replacement : constant String :=
        Character'Val (16#EF#) & Character'Val (16#BF#)
        & Character'Val (16#BD#);
      Glyphs : constant String :=
        Character'Val (16#C3#) & Character'Val (16#A9#)
        & Coyote_App.Utils.UC_CHECK
        & Character'Val (16#F0#) & Character'Val (16#9F#)
        & Character'Val (16#99#) & Character'Val (16#82#);
   begin
      if not T.Display_Available then
         return;
      end if;
      for Markdown in Boolean loop
         Clear (T.Stack.all);
         Set_Render_Markdown (T.Stack.all, Markdown);
         Begin_Request (T.Stack.all, "request", Prompt);
         for I in Glyphs'Range loop
            Append_Text (T.Stack.all, Glyphs (I .. I));
            declare
               Text : constant String := Active_Text (T.Stack.all);
            begin
               Assert
                 (Text = Coyote_App.Utils.Sanitize_UTF8 (Text),
                  "each partial chunk leaves only complete UTF-8 in GTK");
            end;
         end loop;
         Assert (Active_Text (T.Stack.all) = Glyphs,
                 "two/three/four-byte glyphs survive bytewise streaming");
         Append_Text (T.Stack.all, ASCII.NUL & "tail");
         Append_Text (T.Stack.all, "" & Character'Val (16#FF#));
         Append_Text (T.Stack.all, "" & Character'Val (16#E2#));
         Assert
           (Active_Text (T.Stack.all) = Glyphs & Replacement & "tail"
              & Replacement,
            "NUL and malformed bytes are replaced before GTK insertion");
         End_Text_Block (T.Stack.all);
         Assert
           (Index (Active_Text (T.Stack.all),
                   Glyphs & Replacement & "tail"
                     & Replacement & Replacement) = 1,
            "finalization flushes incomplete UTF-8 in raw and Markdown modes");
         End_Text_Block (T.Stack.all);
      end loop;
   end Test_Text_Safety_Response;

   procedure Test_Text_Safety_Thinking (T : in out Test) is
      Glyph : constant String := Coyote_App.Utils.UC_CHECK;
      Replacement : constant String :=
        Character'Val (16#EF#) & Character'Val (16#BF#)
        & Character'Val (16#BD#);
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Thinking (T.Stack.all, Glyph (1 .. 1));
      Assert (Text_View_Text (T.Stack.all, 2) = "",
              "thinking retains an incomplete character outside GTK");
      Append_Thinking (T.Stack.all, Glyph (2 .. 3) & ASCII.NUL & "tail");
      Append_Thinking (T.Stack.all, "" & Character'Val (16#F0#));
      End_Thinking (T.Stack.all);
      Assert
        (Text_View_Text (T.Stack.all, 2) = Glyph & Replacement & "tail"
           & Replacement & ASCII.LF & ASCII.LF,
         "thinking reassembles glyphs and flushes a NUL-safe terminal tail");
      End_Thinking (T.Stack.all);
      Append_Thinking (T.Stack.all, "fresh");
      End_Step (T.Stack.all);
      Assert (Text_View_Text (T.Stack.all, 3) =
                "fresh" & ASCII.LF & ASCII.LF,
              "new thinking block does not inherit decoder suffix");
   end Test_Text_Safety_Thinking;

   procedure Test_Text_Safety_Lifecycle (T : in out Test) is
      Replacement : constant String :=
        Character'Val (16#EF#) & Character'Val (16#BF#)
        & Character'Val (16#BD#);
   begin
      if not T.Display_Available then
         return;
      end if;
      for Transition in 1 .. 3 loop
         Clear (T.Stack.all);
         Begin_Request (T.Stack.all, "request", Prompt);
         Append_Thinking (T.Stack.all, "t" & Character'Val (16#E2#));
         Append_Text (T.Stack.all, "r" & Character'Val (16#F0#));
         case Transition is
            when 1 =>
               Begin_Request (T.Stack.all, "next", Prompt);
            when 2 =>
               Complete_Request (T.Stack.all, Aborted);
            when 3 =>
               End_Step (T.Stack.all);
            when others =>
               null;
         end case;
         Assert
           (Text_View_Text (T.Stack.all, 2) =
              "t" & Replacement & ASCII.LF & ASCII.LF,
            "implicit lifecycle closure flushes thinking decoder");
         Assert
           (Index (Text_View_Text (T.Stack.all, 3), "r" & Replacement) = 1,
            "implicit lifecycle closure flushes response decoder");
      end loop;
      Clear (T.Stack.all);
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Thinking (T.Stack.all, "" & Character'Val (16#E2#));
      Append_Text (T.Stack.all, "" & Character'Val (16#F0#));
      Clear (T.Stack.all);
      Begin_Request (T.Stack.all, "fresh", Prompt);
      Append_Thinking (T.Stack.all, "thought");
      Append_Text (T.Stack.all, "answer");
      Assert (Text_View_Text (T.Stack.all, 2) = "thought"
                and then Active_Text (T.Stack.all) = "answer",
              "clear discards both pending decoder suffixes");
   end Test_Text_Safety_Lifecycle;

   procedure Test_Markdown_Link_Destination_Policy (T : in out Test) is
      pragma Unreferenced (T);
   begin
      Assert
        (Coyote_GUI.Markdown_Links.Is_Safe_Destination
           ("https://example.invalid/path"),
         "HTTPS destinations are accepted");
      Assert
        (Coyote_GUI.Markdown_Links.Is_Safe_Destination ("./README.md"),
         "relative file paths are accepted");
      Assert
        (Coyote_GUI.Markdown_Links.Is_Safe_Destination ("mailto:a@b.test"),
         "mailto destinations are accepted");
      Assert
        (not Coyote_GUI.Markdown_Links.Is_Safe_Destination
           ("javascript:alert(1)"),
         "unsupported schemes are rejected");
      Assert
        (not Coyote_GUI.Markdown_Links.Is_Safe_Destination
           ("https://host/" & ASCII.LF & "evil"),
         "control characters are rejected");
   end Test_Markdown_Link_Destination_Policy;

   procedure Test_Native_Markdown_Link_Click_Dispatches
     (T : in out Test)
   is
      Destination : constant String :=
        "https://example.invalid/path?query=one#section-2";
      Capture_FD : GNAT.OS_Lib.File_Descriptor := GNAT.OS_Lib.Invalid_FD;
      Script_FD : GNAT.OS_Lib.File_Descriptor := GNAT.OS_Lib.Invalid_FD;
      Capture_Path : Unbounded_String;
      Script_Path : Unbounded_String;
      Directory_Path : Unbounded_String;
      Old_Path : constant String :=
        Ada.Environment_Variables.Value ("PATH", "");
      Path_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("PATH");
      View : Gtk.Text_View.Gtk_Text_View;
      Buffer : Gtk.Text_Buffer.Gtk_Text_Buffer;

      procedure Restore_Path is
      begin
         if Path_Was_Set then
            Ada.Environment_Variables.Set ("PATH", Old_Path);
         else
            Ada.Environment_Variables.Clear ("PATH");
         end if;
      end Restore_Path;

      procedure Cleanup is
      begin
         Restore_Path;
         if Capture_FD /= GNAT.OS_Lib.Invalid_FD then
            GNAT.OS_Lib.Close (Capture_FD);
            Capture_FD := GNAT.OS_Lib.Invalid_FD;
         end if;
         if Script_FD /= GNAT.OS_Lib.Invalid_FD then
            GNAT.OS_Lib.Close (Script_FD);
            Script_FD := GNAT.OS_Lib.Invalid_FD;
         end if;
         Coyote_Temp_Files.Delete (To_String (Capture_Path));
         Coyote_Temp_Files.Delete (To_String (Script_Path));
         if To_String (Directory_Path)'Length > 0
           and then Ada.Directories.Exists (To_String (Directory_Path))
         then
            Ada.Directories.Delete_Directory
              (To_String (Directory_Path));
         end if;
      end Cleanup;

      procedure Dispatch_Motion (Offset : Glib.Gint) is
         Iter     : Gtk.Text_Iter.Gtk_Text_Iter;
         Location : Gdk.Rectangle.Gdk_Rectangle;
         Window_X : Glib.Gint;
         Window_Y : Glib.Gint;
         Event    : Gdk.Event.Gdk_Event;
         Pointer  : constant Gdk.Device.Gdk_Device :=
           Gdk.Seat.Get_Pointer
             (Gdk.Seat.Convert
                (Glib.Object.Convert
                   (Gdk.Display.Get_Default_Seat (Gdk.Display.Get_Default))));
      begin
         Buffer.Get_Iter_At_Offset (Iter, Offset);
         View.Get_Iter_Location (Iter, Location);
         View.Buffer_To_Window_Coords
           (Gtk.Enums.Text_Window_Text,
            Location.X + Location.Width / 2,
            Location.Y + Location.Height / 2,
            Window_X, Window_Y);
         Event := Gdk.Event.Gdk_Event_New (Gdk.Event.Motion_Notify);
         Event.Motion.Window := View.Get_Window (Gtk.Enums.Text_Window_Text);
         Gdk.Window.Ref (Event.Motion.Window);
         Event.Motion.Send_Event := 1;
         Event.Motion.Time := 1;
         Event.Motion.X := Glib.Gdouble (Window_X);
         Event.Motion.Y := Glib.Gdouble (Window_Y);
         Event.Motion.X_Root := Glib.Gdouble (Window_X);
         Event.Motion.Y_Root := Glib.Gdouble (Window_Y);
         Gdk.Device.Set_Device (Event, Pointer);
         Gtk.Main.Main_Do_Event (Event);
         Gdk.Event.Free (Event);
      end Dispatch_Motion;

      procedure Dispatch_Button
        (Button : Glib.Guint; Offset : Glib.Gint)
      is
         Iter : Gtk.Text_Iter.Gtk_Text_Iter;
         Location : Gdk.Rectangle.Gdk_Rectangle;
         Window_X : Glib.Gint;
         Window_Y : Glib.Gint;
         Press_Event : Gdk.Event.Gdk_Event;
         Release_Event : Gdk.Event.Gdk_Event;
         Pointer_Device : constant Gdk.Device.Gdk_Device :=
           Gdk.Seat.Get_Pointer
             (Gdk.Seat.Convert
                (Glib.Object.Convert
                   (Gdk.Display.Get_Default_Seat (Gdk.Display.Get_Default))));
      begin
         Buffer.Get_Iter_At_Offset (Iter, Offset);
         View.Get_Iter_Location (Iter, Location);
         View.Buffer_To_Window_Coords
           (Gtk.Enums.Text_Window_Text,
            Location.X + Location.Width / 2,
            Location.Y + Location.Height / 2,
            Window_X, Window_Y);
         Press_Event :=
           Gdk.Event.Gdk_Event_New (Gdk.Event.Button_Press);
         Press_Event.Button.Window :=
           View.Get_Window (Gtk.Enums.Text_Window_Text);
         Gdk.Window.Ref (Press_Event.Button.Window);
         Press_Event.Button.Send_Event := 1;
         Press_Event.Button.Time := 1;
         Press_Event.Button.X := Glib.Gdouble (Window_X);
         Press_Event.Button.Y := Glib.Gdouble (Window_Y);
         Press_Event.Button.Button := Button;
         Press_Event.Button.X_Root := Glib.Gdouble (Window_X);
         Press_Event.Button.Y_Root := Glib.Gdouble (Window_Y);
         Release_Event :=
           Gdk.Event.Gdk_Event_New (Gdk.Event.Button_Release);
         Release_Event.Button := Press_Event.Button;
         Gdk.Window.Ref (Release_Event.Button.Window);
         Release_Event.Button.The_Type := Gdk.Event.Button_Release;
         Gdk.Device.Set_Device (Press_Event, Pointer_Device);
         Gdk.Device.Set_Device (Release_Event, Pointer_Device);
         Gtk.Main.Main_Do_Event (Press_Event);
         Gtk.Main.Main_Do_Event (Release_Event);
         Gdk.Event.Free (Press_Event);
         Gdk.Event.Free (Release_Event);
         while Gtk.Main.Events_Pending loop
            declare
               Continue : constant Boolean := Gtk.Main.Main_Iteration;
               pragma Unreferenced (Continue);
            begin
               null;
            end;
         end loop;
      end Dispatch_Button;
   begin
      if not T.Display_Available then
         return;
      end if;
      Coyote_Temp_Files.Create (Capture_FD, Capture_Path);
      GNAT.OS_Lib.Close (Capture_FD);
      Capture_FD := GNAT.OS_Lib.Invalid_FD;
      Coyote_Temp_Files.Create (Script_FD, Script_Path);
      GNAT.OS_Lib.Close (Script_FD);
      Script_FD := GNAT.OS_Lib.Invalid_FD;
      Coyote_Temp_Files.Delete (To_String (Script_Path));
      Directory_Path := Script_Path;
      Ada.Directories.Create_Directory (To_String (Directory_Path));
      Script_Path := Directory_Path & "/xdg-open";
      declare
         Path_Name : constant String := To_String (Script_Path);
         File : Ada.Text_IO.File_Type;
      begin
         Ada.Text_IO.Create (File, Ada.Text_IO.Out_File, Path_Name);
         Ada.Text_IO.Put_Line (File, "#!/bin/sh");
         Ada.Text_IO.Put_Line
           (File, "printf '%s\n' ""$@"" >> '" &
            To_String (Capture_Path) & "'");
         Ada.Text_IO.Close (File);
         GNAT.OS_Lib.Set_Executable (Path_Name);
      end;
      Ada.Environment_Variables.Set
        ("PATH", To_String (Directory_Path) & ":" & Old_Path);

      T.Parent.Set_Default_Size (640, 220);
      T.Parent.Show_All;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text
        (T.Stack.all,
         "outside [open link](" & Destination & ") after");
      End_Text_Block (T.Stack.all);
      while Gtk.Main.Events_Pending loop
         declare
            Continue : constant Boolean := Gtk.Main.Main_Iteration;
            pragma Unreferenced (Continue);
         begin
            null;
         end;
      end loop;
      View := Active_Text_View (T.Stack.all);
      Buffer := View.Get_Buffer;
      Dispatch_Motion (9);
      Assert
        (Ada.Directories.Size (To_String (Capture_Path)) = 0,
         "hovering a rendered link must not launch a destination");
      Dispatch_Button (2, 10);
      Assert
        (Ada.Directories.Size (To_String (Capture_Path)) = 0,
         "non-left clicks must not launch a destination");
      Dispatch_Button (1, 0);
      Assert
        (Ada.Directories.Size (To_String (Capture_Path)) = 0,
         "left clicks on untagged text must not launch a destination");
      Dispatch_Button (1, 9);
      for Attempt in 1 .. 100 loop
         exit when Ada.Directories.Size (To_String (Capture_Path)) > 0;
         delay 0.01;
      end loop;
      Assert
        (Ada.Directories.Size (To_String (Capture_Path)) > 0,
         "left-click on a rendered link launches xdg-open");
      declare
         File : Ada.Text_IO.File_Type;
         Command : String (1 .. 1_024);
         Last : Natural;
      begin
         Ada.Text_IO.Open
           (File, Ada.Text_IO.In_File, To_String (Capture_Path));
         Ada.Text_IO.Get_Line (File, Command, Last);
         Assert
           (Command (1 .. Last) = Destination,
            "left-click launches exact destination including query/fragment");
         Assert
           (Ada.Text_IO.End_Of_File (File),
            "fake xdg-open receives only one destination argument");
         Ada.Text_IO.Close (File);
      exception
         when others =>
            if Ada.Text_IO.Is_Open (File) then
               Ada.Text_IO.Close (File);
            end if;
            raise;
      end;
      Cleanup;
   exception
      when others =>
         Cleanup;
         raise;
   end Test_Native_Markdown_Link_Click_Dispatches;

   procedure Test_Native_Markdown_Link_Hover_Cursor (T : in out Test) is
      Destination : constant String := "https://example.invalid/path";
      View        : Gtk.Text_View.Gtk_Text_View;
      Buffer      : Gtk.Text_Buffer.Gtk_Text_Buffer;
      Tooltip     : constant Gtk.Tooltip.Gtk_Tooltip :=
        new Gtk.Tooltip.Gtk_Tooltip_Record;

      procedure Emit_Query_Tooltip
        (Instance      : System.Address;
         Signal_Name   : Interfaces.C.Strings.chars_ptr;
         X, Y          : Interfaces.C.int;
         Keyboard_Mode : Interfaces.C.int;
         Tooltip_Obj   : System.Address;
         Return_Value  : System.Address);
      pragma Import (C, Emit_Query_Tooltip, "g_signal_emit_by_name");

      function Query_Tooltip
        (Offset        : Glib.Gint;
         Keyboard_Mode : Boolean) return Boolean
      is
         Iter        : Gtk.Text_Iter.Gtk_Text_Iter;
         Location    : Gdk.Rectangle.Gdk_Rectangle;
         Widget_X    : Glib.Gint;
         Widget_Y    : Glib.Gint;
         Handled     : aliased Interfaces.C.int := 0;
         Mode        : constant Interfaces.C.int :=
           (if Keyboard_Mode then 1 else 0);
         Signal_Name : Interfaces.C.Strings.chars_ptr :=
           Interfaces.C.Strings.New_String ("query-tooltip");
      begin
         Buffer.Get_Iter_At_Offset (Iter, Offset);
         View.Get_Iter_Location (Iter, Location);
         View.Buffer_To_Window_Coords
           (Gtk.Enums.Text_Window_Widget,
            Location.X + Location.Width / 2,
            Location.Y + Location.Height / 2,
            Widget_X, Widget_Y);
         Emit_Query_Tooltip
           (Glib.Object.Get_Object (Gtk.Widget.Gtk_Widget (View)),
            Signal_Name,
            Interfaces.C.int (Widget_X), Interfaces.C.int (Widget_Y), Mode,
            Glib.Object.Get_Object (Tooltip), Handled'Address);
         Interfaces.C.Strings.Free (Signal_Name);
         return Handled /= 0;
      exception
         when others =>
            Interfaces.C.Strings.Free (Signal_Name);
            raise;
      end Query_Tooltip;

      procedure Dispatch_Motion (Offset : Glib.Gint) is
         Iter     : Gtk.Text_Iter.Gtk_Text_Iter;
         Location : Gdk.Rectangle.Gdk_Rectangle;
         Window_X : Glib.Gint;
         Window_Y : Glib.Gint;
         Event    : Gdk.Event.Gdk_Event;
         Pointer  : constant Gdk.Device.Gdk_Device :=
           Gdk.Seat.Get_Pointer
             (Gdk.Seat.Convert
                (Glib.Object.Convert
                   (Gdk.Display.Get_Default_Seat (Gdk.Display.Get_Default))));
      begin
         Buffer.Get_Iter_At_Offset (Iter, Offset);
         View.Get_Iter_Location (Iter, Location);
         View.Buffer_To_Window_Coords
           (Gtk.Enums.Text_Window_Text,
            Location.X + Location.Width / 2,
            Location.Y + Location.Height / 2,
            Window_X, Window_Y);
         Event := Gdk.Event.Gdk_Event_New (Gdk.Event.Motion_Notify);
         Event.Motion.Window := View.Get_Window (Gtk.Enums.Text_Window_Text);
         Gdk.Window.Ref (Event.Motion.Window);
         Event.Motion.Send_Event := 1;
         Event.Motion.Time := 1;
         Event.Motion.X := Glib.Gdouble (Window_X);
         Event.Motion.Y := Glib.Gdouble (Window_Y);
         Event.Motion.X_Root := Glib.Gdouble (Window_X);
         Event.Motion.Y_Root := Glib.Gdouble (Window_Y);
         Gdk.Device.Set_Device (Event, Pointer);
         Gtk.Main.Main_Do_Event (Event);
         Gdk.Event.Free (Event);
      end Dispatch_Motion;

      function Cursor_Type return Gdk.Cursor.Gdk_Cursor_Type is
         Cursor : constant Gdk.Gdk_Cursor :=
           Gdk.Window.Get_Cursor
             (View.Get_Window (Gtk.Enums.Text_Window_Text));
      begin
         return Gdk.Cursor.Get_Cursor_Type (Cursor);
      end Cursor_Type;
   begin
      if not T.Display_Available then
         return;
      end if;
      T.Parent.Set_Default_Size (640, 220);
      T.Parent.Show_All;
      Glib.Object.G_New (Tooltip, Gtk.Tooltip.Get_Type);
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text
        (T.Stack.all,
         "outside [open link](" & Destination
         & ") and [unsafe](javascript:alert(1)) after");
      End_Text_Block (T.Stack.all);
      while Gtk.Main.Events_Pending loop
         declare
            Continue : constant Boolean := Gtk.Main.Main_Iteration;
            pragma Unreferenced (Continue);
         begin
            null;
         end;
      end loop;
      View := Active_Text_View (T.Stack.all);
      Buffer := View.Get_Buffer;

      Dispatch_Motion (9);
      Assert
        (Cursor_Type = Gdk.Cursor.Hand2,
         "motion over a Markdown link uses the hand cursor");
      Assert
        (Query_Tooltip (9, Keyboard_Mode => False),
         "query-tooltip handles a safe rendered link");
      Assert
        (not Query_Tooltip (0, Keyboard_Mode => False),
         "query-tooltip declines ordinary text");
      Assert
        (not Query_Tooltip (22, Keyboard_Mode => False),
         "query-tooltip declines an unsafe rendered link");
      Assert
        (not Query_Tooltip (9, Keyboard_Mode => True),
         "query-tooltip declines keyboard-mode queries");
      Dispatch_Motion (22);
      Assert
        (Cursor_Type = Gdk.Cursor.Xterm,
         "unsafe rendered links do not advertise activation");
      Dispatch_Motion (0);
      Assert
        (Cursor_Type = Gdk.Cursor.Xterm,
         "motion over ordinary text restores the text cursor");

      Dispatch_Motion (9);
      declare
         Event   : Gdk.Event.Gdk_Event;
         Pointer : constant Gdk.Device.Gdk_Device :=
           Gdk.Seat.Get_Pointer
             (Gdk.Seat.Convert
                (Glib.Object.Convert
                   (Gdk.Display.Get_Default_Seat (Gdk.Display.Get_Default))));
      begin
         Event := Gdk.Event.Gdk_Event_New (Gdk.Event.Leave_Notify);
         Event.Crossing.Window := View.Get_Window (Gtk.Enums.Text_Window_Text);
         Gdk.Window.Ref (Event.Crossing.Window);
         Event.Crossing.Send_Event := 1;
         Event.Crossing.Time := 1;
         Gdk.Device.Set_Device (Event, Pointer);
         Gtk.Main.Main_Do_Event (Event);
         Gdk.Event.Free (Event);
      end;
      Assert
        (Cursor_Type = Gdk.Cursor.Xterm,
         "leaving the text view restores the text cursor");
      Tooltip.Unref;
   end Test_Native_Markdown_Link_Hover_Cursor;

   procedure Test_Native_Markdown_Renders_After_Streaming (T : in out Test) is
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text
        (T.Stack.all,
         "**bold** and [link](https://example.invalid/path) and `code`");
      End_Text_Block (T.Stack.all);
      declare
         Text : constant String := Active_Text (T.Stack.all);
      begin
         Assert
           (Index (Text, "bold and link and code") > 0,
            "native Markdown renders visible text after streaming");
         Assert
           (Index (Text, "**") = 0,
            "native Markdown removes strong delimiters");
         Assert
           (Index (Text, "`") = 0, "native Markdown removes code delimiters");
         declare
            Buffer : constant Gtk.Text_Buffer.Gtk_Text_Buffer :=
              Active_Text_View (T.Stack.all).Get_Buffer;
            Link_Tag : constant Gtk.Text_Tag.Gtk_Text_Tag :=
              Gtk.Text_Tag_Table.Lookup
                (Buffer.Get_Tag_Table,
                 "coyote-link:https://example.invalid/path");
         begin
            Assert (Link_Tag /= null, "rendered Markdown creates a link tag");
         end;
      end;
   end Test_Native_Markdown_Renders_After_Streaming;

   procedure Test_Inline_Math_Line_Boundary_Hit_Test (T : in out Test) is
      Rendered : Coyote_Renderer.Markup.Render_Result;
      View : Gtk.Text_View.Gtk_Text_View;
      Images_Remaining : Natural := 0;
      Iter : aliased Gtk.Text_Iter.Gtk_Text_Iter;
      Trailing : aliased Glib.Gint := 0;
      Inside : Boolean;
      pragma Unreferenced (Inside);
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, "placeholder");
      View := Active_Text_View (T.Stack.all);
      --  Keep a short second line: GTK's erroneous raw-to-visible conversion
      --  can silently land inside a longer following line instead of aborting.
      Rendered.Markup := To_Unbounded_String
        ("before $x$ after" & ASCII.LF & "next line" & ASCII.LF);
      Rendered.Maths.Append
        ((Source => To_Unbounded_String ("$x$"),
          LaTeX => To_Unbounded_String ("x"),
          Start_Char => 7,
          End_Char => 10));
      Coyote_GUI.Rich_Text.Insert
        (View, Rendered, "", Images_Remaining, Clear => True);
      T.Parent.Set_Default_Size (640, 300);
      T.Parent.Show_All;
      Pump_Until_Inline_Pixbufs (View, 1);
      Drain_Gtk_Events;
      Assert
        (Index (Active_Text (T.Stack.all), "$x$") = 0,
         "hit-test fixture contains hidden source and a committed pixbuf");
      for Pass in 1 .. 2 loop
         for Line in Glib.Gint range 0 .. 1 loop
            declare
               Rect : Gdk.Rectangle.Gdk_Rectangle;
            begin
               View.Get_Buffer.Get_Iter_At_Line (Iter, Line);
               View.Get_Iter_Location (Iter, Rect);
               Inside := View.Get_Iter_At_Position
                 (Iter'Access, Trailing'Access,
                  Rect.X, Rect.Y + Rect.Height / 2);
               Assert
                 (Gtk.Text_Iter.Get_Line (Iter) = Line,
                  "line-center hit testing preserves the logical line");
            end;
         end loop;
         for Y in 0 .. View.Get_Allocated_Height loop
            for X of Glib.Gint_Array'(0, 8, 100, 300) loop
               Inside := View.Get_Iter_At_Position
                 (Iter'Access, Trailing'Access, X, Y);
               Assert
                 (Gtk.Text_Iter.Get_Offset (Iter) >= 0
                    and then Gtk.Text_Iter.Get_Offset (Iter) <=
                      View.Get_Buffer.Get_Char_Count,
                  "line-boundary hit testing returns an in-buffer iterator");
            end loop;
         end loop;
         Coyote_GUI.Rich_Text.Reflow (View, 1.0);
         Drain_Gtk_Events;
      end loop;
      Assert
        (View.Get_Pixels_Above_Lines = 2
           and then View.Get_Pixels_Below_Lines = 0,
         "retain above-line padding without unsafe below-line hit region");
   end Test_Inline_Math_Line_Boundary_Hit_Test;

   procedure Test_Inline_Math_Renders_And_Copies_Source
     (T : in out Test)
   is
      Rendered : Coyote_Renderer.Markup.Render_Result;
      Buffer : Gtk.Text_Buffer.Gtk_Text_Buffer;
      Images_Remaining : Natural := 0;
      Start_Iter : Gtk.Text_Iter.Gtk_Text_Iter;
      End_Iter : Gtk.Text_Iter.Gtk_Text_Iter;
      Pixbuf_Found : Boolean := False;
      Pixbuf_Count : Natural := 0;
      Budget_Baseline : Natural := 0;
      Failure_Baseline : Natural := 0;
      Failure_Pixbuf : Gdk.Pixbuf.Gdk_Pixbuf := null;
      Failure_Baseline_Value : Natural := 0;
      pragma Unreferenced (Failure_Baseline_Value);
      Pixbuf : Gdk.Pixbuf.Gdk_Pixbuf := null;
      Initial_Rect : Gdk.Rectangle.Gdk_Rectangle;
      Tags : Gtk.Text_Tag.Text_Tag_List.GSlist;
      Tag_Cursor : Gtk.Text_Tag.Text_Tag_List.GSlist;
      Rise_Matched : Boolean := True;
      Rise_Count : Natural := 0;
      Font_Size : Glib.Gint;
      Expected_Rise : Glib.Gint;
      Expected_Baseline : Natural;
      Expected_Pixbuf : Gdk.Pixbuf.Gdk_Pixbuf := null;
      Color : Gdk.RGBA.Gdk_RGBA;
      Small_Font : Pango.Font.Pango_Font_Description :=
        Pango.Font.From_String ("sans 8");
      Large_Font : Pango.Font.Pango_Font_Description :=
        Pango.Font.From_String ("sans 18");
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, "placeholder");
      Buffer := Active_Text_View (T.Stack.all).Get_Buffer;
      Budget_Baseline :=
        Coyote_GUI.Math_Element.Retained_Raster_Bytes;
      Failure_Baseline := Coyote_GUI.Math_Element.Retained_Raster_Bytes;
      Coyote_GUI.Math_Element.Raster_Testing.Fail_Next_Inline_Weak_Ref;
      Failure_Pixbuf := Coyote_GUI.Math_Element.Render_Inline
        ("x", Failure_Baseline_Value);
      Assert
        (Failure_Pixbuf = null,
         "injected weak-ref failure returns no pixbuf");
      Assert
        (Coyote_GUI.Math_Element.Retained_Raster_Bytes = Failure_Baseline,
         "pre-registration failure releases pixbuf and lease charge");
      Rendered.Markup := To_Unbounded_String
        ("$x$ middle $y$ tail $\unknowncommand$");
      Rendered.Maths.Append
        ((Source => To_Unbounded_String ("$x$"),
          LaTeX => To_Unbounded_String ("x"),
          Start_Char => 0,
          End_Char => 3));
      Rendered.Maths.Append
        ((Source => To_Unbounded_String ("$y$"),
          LaTeX => To_Unbounded_String ("y"),
          Start_Char => 11,
          End_Char => 14));
      Rendered.Maths.Append
        ((Source => To_Unbounded_String ("$\unknowncommand$"),
          LaTeX => To_Unbounded_String ("\unknowncommand"),
          Start_Char => 20,
          End_Char => 37));
      Coyote_GUI.Rich_Text.Insert
        (Active_Text_View (T.Stack.all), Rendered, "", Images_Remaining,
         Clear => True);
      Assert
        (Index (Active_Text (T.Stack.all), "middle") > 0
           and then Index (Active_Text (T.Stack.all), "tail") > 0,
         "text around formulas remains visible");
      Assert
        (Index (Active_Text (T.Stack.all), "$x$") > 0
         and then Index (Active_Text (T.Stack.all), "$y$") > 0,
         "valid inline math remains visible while worker render is pending");
      Buffer.Get_Start_Iter (Start_Iter);
      Buffer.Get_End_Iter (End_Iter);
      Buffer.Select_Range (Start_Iter, End_Iter);
      Coyote_GUI.Rich_Text.Copy_Selection
        (Active_Text_View (T.Stack.all));
      Assert
        (Gtk.Clipboard.Wait_For_Text (Gtk.Clipboard.Get) =
           "$x$ middle $y$ tail $\unknowncommand$",
         "copy preserves source while inline render is pending");
      Buffer.Get_Iter_At_Offset (Start_Iter, 0);
      Buffer.Get_Iter_At_Offset (End_Iter, 1);
      Buffer.Select_Range (Start_Iter, End_Iter);
      Coyote_GUI.Rich_Text.Copy_Selection
        (Active_Text_View (T.Stack.all));
      Assert
        (Gtk.Clipboard.Wait_For_Text (Gtk.Clipboard.Get) = "$x$",
         "partial copy preserves pending inline math source");
      Pump_Until_Inline_Pixbufs
        (Active_Text_View (T.Stack.all), 2);
      Assert
        (Index (Active_Text (T.Stack.all), "$x$") = 0
           and then Index (Active_Text (T.Stack.all), "$y$") = 0
           and then Index
             (Active_Text (T.Stack.all), "\unknowncommand") > 0,
         "committed formulas hide source and invalid source remains visible");
      Buffer.Get_Start_Iter (Start_Iter);
      while not Gtk.Text_Iter.Is_End (Start_Iter) loop
         if Gtk.Text_Iter.Get_Pixbuf (Start_Iter) /= null then
            Pixbuf_Count := Pixbuf_Count + 1;
            Pixbuf_Found := True;
            Pixbuf := Gtk.Text_Iter.Get_Pixbuf (Start_Iter);
            Active_Text_View (T.Stack.all).Get_Iter_Location
              (Start_Iter, Initial_Rect);
            Font_Size := Pango.Font.Get_Size
              (Pango.Context.Get_Font_Description
                 (Active_Text_View (T.Stack.all).Get_Pango_Context));
            Gtk.Style_Context.Get_Style_Context
              (Active_Text_View (T.Stack.all)).Get_Color
                (Gtk.Enums.Gtk_State_Flag_Normal, Color);
            Expected_Pixbuf := Coyote_GUI.Math_Element.Render_Inline
              ((if Pixbuf_Count = 1 then "x" else "y"),
               Expected_Baseline, 1.0,
               Long_Float (Font_Size) / 1_024.0 / 0.75, Color);
            Expected_Rise :=
              -(Glib.Gint (Gdk.Pixbuf.Get_Height (Expected_Pixbuf)
                - Glib.Gint (Expected_Baseline)) * 1_024);
            Tags := Gtk.Text_Iter.Get_Tags (Start_Iter);
            Tag_Cursor := Tags;
            while Tag_Cursor /= Gtk.Text_Tag.Text_Tag_List.Null_List loop
               declare
                  Tag : constant Gtk.Text_Tag.Gtk_Text_Tag :=
                    Gtk.Text_Tag.Convert
                      (Gtk.Text_Tag.Text_Tag_List.Get_Data_Address
                         (Tag_Cursor));
                  Rise : constant Glib.Gint := Glib.Properties.Get_Property
                    (Tag, Gtk.Text_Tag.Rise_Property);
                  Rise_Set : constant Boolean := Glib.Properties.Get_Property
                    (Tag, Gtk.Text_Tag.Rise_Set_Property);
               begin
                  if Rise_Set then
                     Rise_Count := Rise_Count + 1;
                     Rise_Matched := Rise_Matched and then
                       Rise = Expected_Rise;
                  end if;
               end;
               Tag_Cursor := Gtk.Text_Tag.Text_Tag_List.Next (Tag_Cursor);
            end loop;
            Gtk.Text_Tag.Text_Tag_List.Free (Tags);
         end if;
         declare
            Moved : Boolean;
         begin
            Gtk.Text_Iter.Forward_Char (Start_Iter, Moved);
            exit when not Moved;
         end;
      end loop;
      Assert
        (Pixbuf_Found and then Pixbuf_Count = 2,
         "two valid formulas each render as one pixbuf");
      Assert
        (Coyote_GUI.Math_Element.Retained_Raster_Bytes > Budget_Baseline,
         "inline pixbuf storage remains charged while text buffer owns it");
      Assert
        (Rise_Matched and then Rise_Count = 2,
         "both inline pixbuf rises equal negative descent in Pango units");
      if Expected_Pixbuf /= null then
         Glib.Object.Unref (Glib.Object.GObject (Expected_Pixbuf));
      end if;
      Assert
        (Pixbuf /= null
         and then Gdk.Pixbuf.Get_Width (Pixbuf) > 0
         and then Gdk.Pixbuf.Get_Height (Pixbuf) > 0
         and then Initial_Rect.Height > 0
         and then Initial_Rect.Height >= Gdk.Pixbuf.Get_Height (Pixbuf),
         "rendered pixbuf aligns within its text line geometry");
      Set_Font (T.Stack.all, Small_Font, Math_Scale => 0.5);
      Buffer.Get_Start_Iter (Start_Iter);
      while not Gtk.Text_Iter.Is_End (Start_Iter) loop
         if Gtk.Text_Iter.Get_Pixbuf (Start_Iter) /= null then
            Pixbuf := Gtk.Text_Iter.Get_Pixbuf (Start_Iter);
            Active_Text_View (T.Stack.all).Get_Iter_Location
              (Start_Iter, Initial_Rect);
         end if;
         declare
            Moved : Boolean;
         begin
            Gtk.Text_Iter.Forward_Char (Start_Iter, Moved);
            exit when not Moved;
         end;
      end loop;
      Set_Font (T.Stack.all, Large_Font, Math_Scale => 2.0);
      for Reflow_Index in 1 .. 4 loop
         Coyote_GUI.Rich_Text.Reflow
           (Active_Text_View (T.Stack.all), 2.0);
      end loop;
      Pump_Until_Inline_Pixbufs
        (Active_Text_View (T.Stack.all), 2);
      Buffer.Get_Start_Iter (Start_Iter);
      while not Gtk.Text_Iter.Is_End (Start_Iter) loop
         if Gtk.Text_Iter.Get_Pixbuf (Start_Iter) /= null then
            Pixbuf := Gtk.Text_Iter.Get_Pixbuf (Start_Iter);
            exit;
         end if;
         declare
            Moved : Boolean;
         begin
            Gtk.Text_Iter.Forward_Char (Start_Iter, Moved);
            exit when not Moved;
         end;
      end loop;
      Buffer.Get_Start_Iter (Start_Iter);
      Buffer.Get_End_Iter (End_Iter);
      Assert
        (Index (Buffer.Get_Text
           (Start_Iter, End_Iter, Include_Hidden_Chars => True),
           "$x$ middle $y$ tail $\unknowncommand$") > 0
         and then Initial_Rect.Height > 0,
         "inline math source survives repeated font reflow");
      Pango.Font.Free (Small_Font);
      Pango.Font.Free (Large_Font);
      Buffer.Get_Start_Iter (Start_Iter);
      Buffer.Get_End_Iter (End_Iter);
      Buffer.Select_Range (Start_Iter, End_Iter);
      Coyote_GUI.Rich_Text.Copy_Selection
        (Active_Text_View (T.Stack.all));
      Assert
        (Gtk.Clipboard.Wait_For_Text (Gtk.Clipboard.Get) =
           "$x$ middle $y$ tail $\unknowncommand$",
         "copy preserves the complete source in original order");
      Buffer.Get_Start_Iter (Start_Iter);
      while not Gtk.Text_Iter.Is_End (Start_Iter) loop
         exit when Gtk.Text_Iter.Get_Pixbuf (Start_Iter) /= null;
         declare
            Moved : Boolean;
         begin
            Gtk.Text_Iter.Forward_Char (Start_Iter, Moved);
            exit when not Moved;
         end;
      end loop;
      End_Iter := Start_Iter;
      declare
         Moved : Boolean;
      begin
         Gtk.Text_Iter.Forward_Char (End_Iter, Moved);
         Assert (Moved, "first inline pixbuf has a selectable range");
      end;
      Buffer.Select_Range (Start_Iter, End_Iter);
      Coyote_GUI.Rich_Text.Copy_Selection
        (Active_Text_View (T.Stack.all));
      Assert
        (Gtk.Clipboard.Wait_For_Text (Gtk.Clipboard.Get) = "$x$",
         "selecting an inline pixbuf copies its hidden source");
      Buffer.Get_Iter_At_Offset (Start_Iter, 3);
      Buffer.Get_Iter_At_Offset (End_Iter, 13);
      Buffer.Select_Range (Start_Iter, End_Iter);
      Coyote_GUI.Rich_Text.Copy_Selection
        (Active_Text_View (T.Stack.all));
      Assert
        (Gtk.Clipboard.Wait_For_Text (Gtk.Clipboard.Get) =
           "$x$ middle $y$",
         "mixed text and pixbuf selection copies source once in order");
      Rendered.Markup := To_Unbounded_String (" + $z$");
      Rendered.Maths.Clear;
      Rendered.Maths.Append
        ((Source => To_Unbounded_String ("$z$"),
          LaTeX => To_Unbounded_String ("z"),
          Start_Char => 3,
          End_Char => 6));
      Coyote_GUI.Rich_Text.Insert
        (Active_Text_View (T.Stack.all), Rendered, "", Images_Remaining);
      Assert
        (Index (Active_Text (T.Stack.all), "$z$") > 0,
         "appended inline math source remains visible while pending");
      Buffer.Get_Start_Iter (Start_Iter);
      Buffer.Get_End_Iter (End_Iter);
      Buffer.Select_Range (Start_Iter, End_Iter);
      Coyote_GUI.Rich_Text.Copy_Selection
        (Active_Text_View (T.Stack.all));
      Assert
        (Gtk.Clipboard.Wait_For_Text (Gtk.Clipboard.Get) =
           "$x$ middle $y$ tail $\unknowncommand$ + $z$",
         "copy preserves appended source while inline render is pending");
      Pump_Until_Inline_Pixbufs
        (Active_Text_View (T.Stack.all), 3);
      Assert
        (Index (Active_Text (T.Stack.all), "$z$") = 0,
         "committed appended formula hides its source");
      Pixbuf_Count := 0;
      Buffer.Get_Start_Iter (Start_Iter);
      while not Gtk.Text_Iter.Is_End (Start_Iter) loop
         if Gtk.Text_Iter.Get_Pixbuf (Start_Iter) /= null then
            Pixbuf_Count := Pixbuf_Count + 1;
         end if;
         declare
            Moved : Boolean;
         begin
            Gtk.Text_Iter.Forward_Char (Start_Iter, Moved);
            exit when not Moved;
         end;
      end loop;
      Assert
        (Pixbuf_Count = 3, "append renders exactly one new formula");
      Coyote_GUI.Rich_Text.Reflow
        (Active_Text_View (T.Stack.all), 1.5);
      Pump_Until_Inline_Pixbufs
        (Active_Text_View (T.Stack.all), 3);
      Pixbuf_Count := 0;
      Buffer.Get_Start_Iter (Start_Iter);
      while not Gtk.Text_Iter.Is_End (Start_Iter) loop
         if Gtk.Text_Iter.Get_Pixbuf (Start_Iter) /= null then
            Pixbuf_Count := Pixbuf_Count + 1;
         end if;
         declare
            Moved : Boolean;
         begin
            Gtk.Text_Iter.Forward_Char (Start_Iter, Moved);
            exit when not Moved;
         end;
      end loop;
      Assert
        (Pixbuf_Count = 3,
         "reflow tracks formulas across appended text segments");
      Rendered.Markup := To_Unbounded_String ("$q$");
      Rendered.Maths.Clear;
      Rendered.Maths.Append
        ((Source => To_Unbounded_String ("$q$"),
          LaTeX => To_Unbounded_String ("q"),
          Start_Char => 0,
          End_Char => 3));
      Coyote_GUI.Rich_Text.Insert
        (Active_Text_View (T.Stack.all), Rendered, "", Images_Remaining,
         Clear => True);
      Pump_Until_Inline_Pixbufs
        (Active_Text_View (T.Stack.all), 1);
      Pixbuf_Count := 0;
      Buffer.Get_Start_Iter (Start_Iter);
      while not Gtk.Text_Iter.Is_End (Start_Iter) loop
         if Gtk.Text_Iter.Get_Pixbuf (Start_Iter) /= null then
            Pixbuf_Count := Pixbuf_Count + 1;
         end if;
         declare
            Moved : Boolean;
         begin
            Gtk.Text_Iter.Forward_Char (Start_Iter, Moved);
            exit when not Moved;
         end;
      end loop;
      Assert
        (Pixbuf_Count = 1,
         "clear and reuse leaves exactly one formula pixbuf");
   end Test_Inline_Math_Renders_And_Copies_Source;

   procedure Test_Inline_Math_Invalid_Falls_Back_To_Source
     (T : in out Test)
   is
      Rendered : Coyote_Renderer.Markup.Render_Result;
      Buffer : Gtk.Text_Buffer.Gtk_Text_Buffer;
      Images_Remaining : Natural := 0;
      Start_Iter : Gtk.Text_Iter.Gtk_Text_Iter;
      End_Iter : Gtk.Text_Iter.Gtk_Text_Iter;
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, "placeholder");
      Buffer := Active_Text_View (T.Stack.all).Get_Buffer;
      Rendered.Markup := To_Unbounded_String ("\unknowncommand after");
      Rendered.Maths.Append
        ((Source => To_Unbounded_String ("$\unknowncommand$"),
          LaTeX => To_Unbounded_String ("\unknowncommand"),
          Start_Char => 0,
          End_Char => 18));
      Coyote_GUI.Rich_Text.Insert
        (Active_Text_View (T.Stack.all), Rendered, "", Images_Remaining,
         Clear => True);
      Buffer.Get_Start_Iter (Start_Iter);
      Buffer.Get_End_Iter (End_Iter);
      Assert
        (Index (Buffer.Get_Text
           (Start_Iter, End_Iter, Include_Hidden_Chars => True),
           "\unknowncommand") > 0,
         "failed inline math keeps original source visible and copyable");
   end Test_Inline_Math_Invalid_Falls_Back_To_Source;

   procedure Test_Native_Markdown_Toggle_Disables_Rendering (T : in out Test)
   is
   begin
      if not T.Display_Available then
         return;
      end if;
      Set_Render_Markdown (T.Stack.all, False);
      Assert
        (not Get_Render_Markdown (T.Stack.all),
         "native Markdown rendering can be disabled");
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, "**bold**");
      End_Text_Block (T.Stack.all);
      declare
         Text : constant String := Active_Text (T.Stack.all);
      begin
         Assert
           (Index (Text, "**bold**") > 0,
            "disabled native Markdown preserves source text");
      end;
   end Test_Native_Markdown_Toggle_Disables_Rendering;

   procedure Test_Native_Table_Realizes_Grid (T : in out Test) is
      Source : constant String :=
        "| Name | Count | Ratio |" & ASCII.LF & "| :--- | :---: | ---: |"
        & ASCII.LF & "| alpha | 42 | 0.5 |";
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, Source);
      End_Text_Block (T.Stack.all);
      Assert
        (Table_Count (T.Stack.all) = 1,
         "completed table should create one native grid");
      Assert
        (Table_Grid (T.Stack.all, 1) /= null,
         "native table grid should be retained");
      Assert
        (Table_Cell (T.Stack.all, 1, 1, 1) /= null,
         "native table header cell should exist");
      Assert
        (Table_Cell (T.Stack.all, 1, 2, 3) /= null,
         "native table body cell should exist");
      Assert
        (Table_Cell (T.Stack.all, 1, 2, 3).Get_Text = "0.5",
         "native table cell should retain copied text");
      Assert
        (Table_Cell (T.Stack.all, 1, 1, 1).Get_Use_Markup,
         "native table header should use Pango markup");
      Assert
        (Table_Cell (T.Stack.all, 1, 1, 1).Get_Text = "Name",
         "native table header should retain visible text");
      Assert
        (Table_Cell (T.Stack.all, 1, 2, 1).Get_Xalign = 0.0,
         "left-aligned table column should use left alignment");
      Assert
        (Table_Cell (T.Stack.all, 1, 2, 2).Get_Xalign = 0.5,
         "center-aligned table column should use center alignment");
      Assert
        (Table_Cell (T.Stack.all, 1, 2, 3).Get_Xalign = 1.0,
         "right-aligned table column should use right alignment");
      Assert
        (not Response_Stream_Present (T.Stack.all),
         "native table replacement removes the raw stream view");
   end Test_Native_Table_Realizes_Grid;

   procedure Test_Native_Table_Adapts_To_Viewport (T : in out Test) is
      Wide_Width   : constant Glib.Gint := 1_200;
      Mid_Width    : constant Glib.Gint := 600;
      Narrow_Width : constant Glib.Gint := 420;
      Token        : constant String := (1 .. 48 => 'M');
      Source       : constant String :=
        "| Item | Notes | Details | State | Key |" & ASCII.LF
        & "| --- | --- | --- | --- | --- |" & ASCII.LF
        & "| Unicode | " & Coyote_App.Utils.UC_HORIZ & Token
        & " | " & Token & " | a fairly long state | a fairly long key |";
      Grid         : Gtk.Grid.Gtk_Grid;
      Scroll       : Gtk.Scrolled_Window.Gtk_Scrolled_Window;
      Cell         : Gtk.Label.Gtk_Label;
      Other_Cell   : Gtk.Label.Gtk_Label;
      Second_Prose : Gtk.Label.Gtk_Label;
      Horizontal   : Gtk.Adjustment.Gtk_Adjustment;
      Vertical     : Gtk.Adjustment.Gtk_Adjustment;
      Wide_Cell    : Glib.Gint;
      Wide_Height  : Glib.Gint;
      Minimum_A, Minimum_B, Natural_Width, Layout_Height : Glib.Gint;
      Font : Pango.Font.Pango_Font_Description;

      procedure Find_Scroll
        (Widget : Gtk.Widget.Gtk_Widget)
      is
         Parent : Gtk.Widget.Gtk_Widget;
      begin
         Parent := Widget.Get_Parent;
         while Parent /= null loop
            if Parent.Get_Name = "coyote-response-table-scroll" then
               Assert
                 (Parent.all in
                    Gtk.Scrolled_Window.Gtk_Scrolled_Window_Record'Class,
                  "native table wrapper is a scrolled window");
               Scroll := Gtk.Scrolled_Window.Gtk_Scrolled_Window (Parent);
               return;
            end if;
            Parent := Parent.Get_Parent;
         end loop;
      end Find_Scroll;

      procedure Check_Cell_Fits (Label : Gtk.Label.Gtk_Label) is
         Minimum, Natural_Width : Glib.Gint;
      begin
         Label.Get_Preferred_Width (Minimum, Natural_Width);
         Assert
           (Label.Get_Mapped and then Label.Get_Allocated_Width > 0
            and then Label.Get_Allocated_Width <= Natural_Width + 2,
            "native table cell " & Label.Get_Text & " allocated"
            & Label.Get_Allocated_Width'Image & "; natural"
            & Natural_Width'Image);
      end Check_Cell_Fits;
   begin
      if not T.Display_Available then
         return;
      end if;
      T.Parent.Set_Default_Size (Wide_Width, 600);
      Font := Pango.Font.From_String ("DejaVu Sans Mono 10");
      Set_Font (T.Stack.all, Font);
      Pango.Font.Free (Font);
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, Source);
      End_Text_Block (T.Stack.all);
      Grid := Table_Grid (T.Stack.all, 1);
      Cell := Table_Cell (T.Stack.all, 1, 2, 1);
      Other_Cell := Table_Cell (T.Stack.all, 1, 2, 2);
      Second_Prose := Table_Cell (T.Stack.all, 1, 2, 3);
      Assert
        (Grid /= null and then Cell /= null and then Other_Cell /= null
         and then Second_Prose /= null,
         "adaptive table retains its grid and cell hooks");
      Find_Scroll (Gtk.Widget.Gtk_Widget (Grid));
      Assert (Scroll /= null, "table grid is inside its local scroll wrapper");
      Horizontal := Scroll.Get_Hadjustment;
      Vertical := Scroll.Get_Vadjustment;
      T.Parent.Show_All;
      Drain_Gtk_Events;
      Assert (Grid.Get_Mapped and then Scroll.Get_Mapped,
              "native table and local scroller are mapped");
      Check_Cell_Fits (Cell);
      Check_Cell_Fits (Other_Cell);
      Wide_Cell := Cell.Get_Allocated_Width;
      Wide_Height := Grid.Get_Allocated_Height;
      Assert
        (Other_Cell.Get_Layout.Get_Line_Count = 1
         and then Second_Prose.Get_Layout.Get_Line_Count = 1,
         "long cells do not wrap when their unwrapped widths fit");
      Assert
        (Horizontal.Get_Upper <= Horizontal.Get_Page_Size + 1.0,
         "table does not scroll horizontally when its natural width fits");
      Assert
        (Vertical.Get_Upper <= Vertical.Get_Page_Size + 1.0,
         "table wrapper does not add vertical scrolling");
      T.Parent.Resize (Mid_Width, 600);
      Drain_Gtk_Events;
      Other_Cell.Get_Preferred_Width (Minimum_A, Natural_Width);
      Second_Prose.Get_Preferred_Width (Minimum_B, Natural_Width);
      Assert
        (Other_Cell.Get_Allocated_Width > Minimum_A
         and then Second_Prose.Get_Allocated_Width > Minimum_B
         and then abs ((Other_Cell.Get_Allocated_Width - Minimum_A)
                       - (Second_Prose.Get_Allocated_Width - Minimum_B)) <= 1,
         "prose columns receive equal shares of surplus width");
      Assert
        (Cell.Get_Allocated_Width = Wide_Cell
         and then Other_Cell.Get_Layout.Get_Line_Count > 1
         and then Horizontal.Get_Upper <= Horizontal.Get_Page_Size + 1.0,
         "prose wraps without enlarging short columns or scrolling");
      T.Parent.Resize (Narrow_Width, 600);
      Drain_Gtk_Events;
      Check_Cell_Fits (Cell);
      Check_Cell_Fits (Other_Cell);
      Assert
        (Scroll.Get_Allocated_Width < Wide_Width
         and then Horizontal.Get_Upper > Horizontal.Get_Page_Size + 1.0,
         "narrow table scrolls horizontally within its local wrapper");
      Other_Cell.Get_Layout.Get_Pixel_Size (Natural_Width, Layout_Height);
      Assert
        (Grid.Get_Allocated_Height > Wide_Height
         and then Other_Cell.Get_Allocated_Height >= Layout_Height
         and then Vertical.Get_Upper <= Vertical.Get_Page_Size + 1.0,
         "horizontal overflow preserves complete wrapped rows");
      T.Parent.Resize (Wide_Width, 600);
      Drain_Gtk_Events;
      Assert
        (Horizontal.Get_Upper <= Horizontal.Get_Page_Size + 1.0
         and then abs (Glib.Gdouble (Cell.Get_Allocated_Width - Wide_Cell))
           <= 2.0,
         "restoring width recomputes un-stretched natural cell widths");
      declare
         Small_Font : Pango.Font.Pango_Font_Description :=
           Pango.Font.From_String ("sans 8");
         Large_Font : Pango.Font.Pango_Font_Description :=
           Pango.Font.From_String ("sans 18");
      begin
         Set_Font (T.Stack.all, Small_Font, Math_Scale => 1.0);
         Set_Font (T.Stack.all, Large_Font, Math_Scale => 2.0);
         Drain_Gtk_Events;
         Assert
           (Cell.Get_Allocated_Width > Wide_Cell,
            "table cells recompute natural widths after zoom");
         Pango.Font.Free (Small_Font);
         Pango.Font.Free (Large_Font);
      end;
   end Test_Native_Table_Adapts_To_Viewport;

   procedure Test_Native_Table_Toggle_Disables_Rendering (T : in out Test) is
      Source : constant String :=
        "| Name | Value |" & ASCII.LF & "| --- | --- |" & ASCII.LF
        & "| alpha | 42 |";
   begin
      if not T.Display_Available then
         return;
      end if;
      Set_Render_Markdown (T.Stack.all, False);
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, Source);
      End_Text_Block (T.Stack.all);
      Assert
        (Table_Count (T.Stack.all) = 0,
         "disabled Markdown should not create a native table");
      Assert
        (Index (Active_Text (T.Stack.all), "| Name | Value |") > 0,
         "disabled Markdown should preserve table source");
   end Test_Native_Table_Toggle_Disables_Rendering;

   procedure Test_Native_Response_Table_Skips_Whitespace_Blocks
     (T : in out Test)
   is
      Source   : constant String :=
        "| Name | Value |" & ASCII.LF & "| --- | --- |" & ASCII.LF
        & "| alpha | 42 |";
      Children : Gtk.Widget.Widget_List.Glist;
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, Source);
      End_Text_Block (T.Stack.all);
      Children :=
        Gtk.Container.Get_Children
          (Gtk.Container.Gtk_Container (Response_Box (T.Stack.all)));
      Assert
        (Gtk.Widget.Widget_List.Length (Children) = 1,
         "table-only response should not create whitespace text blocks");
   end Test_Native_Response_Table_Skips_Whitespace_Blocks;

   procedure Test_Native_Response_Mixed_Blocks_Skip_Whitespace
     (T : in out Test)
   is
      Source   : constant String :=
        "before" & ASCII.LF & ASCII.LF & "| Name | Value |" & ASCII.LF
        & "| --- | --- |" & ASCII.LF & "| alpha | 42 |" & ASCII.LF & ASCII.LF
        & "after";
      Children : Gtk.Widget.Widget_List.Glist;
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, Source);
      End_Text_Block (T.Stack.all);
      Children :=
        Gtk.Container.Get_Children
          (Gtk.Container.Gtk_Container (Response_Box (T.Stack.all)));
      Assert
        (Gtk.Widget.Widget_List.Length (Children) = 3,
         "mixed response should contain only text-table-text blocks");
   end Test_Native_Response_Mixed_Blocks_Skip_Whitespace;

   procedure Test_Assistant_Content_Uses_Visible_Step_Frame (T : in out Test)
   is
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Begin_Thinking (T.Stack.all);
      Append_Thinking (T.Stack.all, "thinking");
      End_Thinking (T.Stack.all);
      Append_Text (T.Stack.all, "response");
      End_Text_Block (T.Stack.all);
      Assert
        (Step_Frame_Count (T.Stack.all) = 1,
         "assistant content creates one step frame");
      Assert
        (Active_Step_Frame (T.Stack.all) /= null
         and then Active_Step_Frame (T.Stack.all).Get_Visible,
         "step frame is visible while streaming");
   end Test_Assistant_Content_Uses_Visible_Step_Frame;

   procedure Test_Footer_Closes_Step_Before_Next_Step (T : in out Test) is
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, "first response");
      End_Text_Block (T.Stack.all);
      Append_Turn_Footer (T.Stack.all, "step", Step_Footer);
      Assert
        (Footer_Heading (T.Stack.all) = "Step 1 summary",
         "step footer uses a numbered semantic summary heading");
      Append_Fork_Action (T.Stack.all, "fork step", "session", 1, 1);
      Assert
        (Step_Frame_Count (T.Stack.all) = 1,
         "step footer and fork remain in the first frame");
      Assert
        (Active_Step_Frame (T.Stack.all) = null,
         "completed step is no longer the active target");
      Append_Text (T.Stack.all, "final response");
      End_Text_Block (T.Stack.all);
      Assert
        (Step_Frame_Count (T.Stack.all) = 2,
         "next assistant response creates a second step frame");
      Append_Turn_Footer (T.Stack.all, "final", Final_Footer);
      Append_Fork_Action (T.Stack.all, "fork turn", "session", 1, 0);
      Complete_Request (T.Stack.all, Completed);
      Assert
        (Is_Completed (T.Stack.all),
         "final completion closes the exchange after its step");
   end Test_Footer_Closes_Step_Before_Next_Step;

   procedure Test_Cancelled_Tool_Closes_Step_Without_Footer
     (T : in out Test)
   is
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, "tool preamble");
      End_Text_Block (T.Stack.all);
      Begin_Tool
        (C              => T.Stack.all,
         Name           => "shell",
         Args           => "{}",
         Session_Id     => "session",
         Tool_Id        => "cancelled-step",
         Initial_Status => Running);
      End_Tool
        (C       => T.Stack.all,
         Tool_Id => "cancelled-step",
         Status  => Cancelled,
         Result  => "aborted");
      End_Step (T.Stack.all);
      Assert
        (Step_Frame_Count (T.Stack.all) = 1,
         "cancelled step boundary does not add a frame or footer");
      Assert
        (Active_Step_Frame (T.Stack.all) = null,
         "cancelled step boundary finalizes the active frame");
      Assert
        (not Is_Completed (T.Stack.all),
         "cancelled step boundary leaves the exchange active");
      Append_Text (T.Stack.all, "response after cancellation");
      End_Text_Block (T.Stack.all);
      Assert
        (Step_Frame_Count (T.Stack.all) = 2,
         "assistant output after cancellation gets a new step frame");
      Assert
        (Footer_Heading (T.Stack.all) = "",
         "cancelled tool does not create a summary footer");
   end Test_Cancelled_Tool_Closes_Step_Without_Footer;

   procedure Test_New_Request_Resets_Step_Frames (T : in out Test) is
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "first request", Prompt);
      Append_Text (T.Stack.all, "first response");
      End_Text_Block (T.Stack.all);
      Assert
        (Step_Frame_Count (T.Stack.all) = 1,
         "first request creates one step frame");

      Begin_Request (T.Stack.all, "second request", Prompt);
      Assert
        (Step_Frame_Count (T.Stack.all) = 0,
         "new request clears prior step-frame bookkeeping");
      Append_Text (T.Stack.all, "second response");
      End_Text_Block (T.Stack.all);
      Assert
        (Step_Frame_Count (T.Stack.all) = 1,
         "second request creates a fresh step frame");
   end Test_New_Request_Resets_Step_Frames;

   procedure Test_Tool_Updates_By_Stable_Id (T : in out Test) is
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Begin_Tool
        (C          => T.Stack.all,
         Name       => "shell",
         Args       => "{""command"":""true""}",
         Session_Id => "session",
         Tool_Id    => "tool-1");
      Begin_Tool
        (C          => T.Stack.all,
         Name       => "shell",
         Args       => "{}",
         Session_Id => "session",
         Tool_Id    => "tool-2");
      End_Tool (T.Stack.all, "tool-1", Success, "one");
      Assert
        (Tool_Count (T.Stack.all) = 2,
         "tool starts are retained by stable tool ID");
      End_Tool (T.Stack.all, "tool-2", Error, "two");
      Assert
        (Tool_Count (T.Stack.all) = 2,
         "tool completion updates existing card by ID");
   end Test_Tool_Updates_By_Stable_Id;

   procedure Test_Tool_Status_Transitions (T : in out Test) is
      Info           : Coyote_GUI.Tool_Info;
      Summary        : String (1 .. 1_024);
      Summary_Length : Natural;
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Begin_Tool
        (C              => T.Stack.all,
         Name           => "shell",
         Args           => "{""command"":""sleep 2""}",
         Session_Id     => "session",
         Tool_Id        => "tool-status",
         Initial_Status => Queued);
      Info :=
        Coyote_GUI.Conversation_Stack.Testing.Tool_Detail
          (T.Stack.all, "tool-status");
      Assert
        (Info.Result_Status = Queued and then not Info.Completed,
         "new card retains queued status");
      Summary_Length                :=
        Coyote_GUI.Conversation_Stack.Testing.Tool_Summary
          (T.Stack.all, "tool-status")'
          Length;
      Summary (1 .. Summary_Length) :=
        Coyote_GUI.Conversation_Stack.Testing.Tool_Summary
          (T.Stack.all, "tool-status");
      Assert
        (Index (Summary (1 .. Summary_Length), "Status: Queued") > 0,
         "queued status is visible in the compact card");
      Assert
        (Tool_Status_Label (T.Stack.all, "tool-status") = "Queued",
         "queued status is visible in the native status label");

      Set_Tool_Status (T.Stack.all, "tool-status", Running);
      Info :=
        Coyote_GUI.Conversation_Stack.Testing.Tool_Detail
          (T.Stack.all, "tool-status");
      Assert
        (Info.Result_Status = Running and then not Info.Completed,
         "running transition retains an active card");
      Assert
        (Index
           (Coyote_GUI.Conversation_Stack.Testing.Tool_Summary
              (T.Stack.all, "tool-status"),
            "Status: Running")
         > 0,
         "running status is visible in the compact card");

      End_Tool
        (C       => T.Stack.all,
         Tool_Id => "tool-status",
         Status  => Timed_Out,
         Result  => "[command timed out after 2 seconds]");
      Info :=
        Coyote_GUI.Conversation_Stack.Testing.Tool_Detail
          (T.Stack.all, "tool-status");
      Assert
        (Info.Result_Status = Timed_Out and then Info.Completed,
         "timed-out transition closes the card");
      Assert
        (Index
           (Coyote_GUI.Conversation_Stack.Testing.Tool_Summary
              (T.Stack.all, "tool-status"),
            "Status: Timed out")
         > 0,
         "timed-out status is visible in the compact card");
   end Test_Tool_Status_Transitions;

   procedure Test_Tool_Stopwatch (T : in out Test) is
      Start_Time : constant Ada.Real_Time.Time := Ada.Real_Time.Time_First
        + Ada.Real_Time.Seconds (10_000);
      End_Time   : constant Ada.Real_Time.Time :=
        Start_Time + Ada.Real_Time.Seconds (59)
        + Ada.Real_Time.Milliseconds (999);
      Image_Data : constant String :=
        "iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAFElEQVR4nGP4"
        & "z8DAAMIg4j8QMAAAM94G+lX/f/AAAAAASUVORK5CYII=";
      Info : Coyote_GUI.Tool_Info;
      Card_Children : Natural;
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Begin_Tool
        (C => T.Stack.all, Name => "queued", Args => "{}",
         Session_Id => "session", Tool_Id => "queued",
         Initial_Status => Queued,
         At_Time => Start_Time);
      Assert (not Timer_Active (T.Stack.all),
              "queued card does not start an elapsed timer");
      Refresh_Tool_Times
        (T.Stack.all, Start_Time + Ada.Real_Time.Seconds (90));
      Assert (Tool_Elapsed_Label (T.Stack.all, "queued") = "-",
              "queued wait is excluded from elapsed time");
      Set_Tool_Status
        (T.Stack.all, "queued", Cancelled,
         Start_Time + Ada.Real_Time.Seconds (1));
      Assert (not Timer_Active (T.Stack.all),
              "cancelled queued tool never starts a running timer");
      Assert (not Tool_Elapsed_Visible (T.Stack.all, "queued"),
              "cancelled queued tool keeps duration hidden");

      Begin_Tool
        (C => T.Stack.all, Name => "fractional", Args => "{}",
         Session_Id => "session", Tool_Id => "fractional",
         At_Time => Start_Time);
      Refresh_Tool_Times (T.Stack.all, End_Time);
      Assert
        (Tool_Elapsed_Label (T.Stack.all, "fractional") = "00:59",
         "fractional elapsed duration floors 59.999 seconds");
      Refresh_Tool_Times (T.Stack.all, Start_Time - Ada.Real_Time.Seconds (1));
      Assert
        (Tool_Elapsed_Label (T.Stack.all, "fractional") = "00:00",
         "backwards refresh timestamp clamps to the start time");
      End_Tool
        (C => T.Stack.all, Tool_Id => "fractional", Status => Success,
         Result => "ok", At_Time => End_Time);
      Assert
        (Tool_Elapsed_Label (T.Stack.all, "fractional") = "00:59",
         "success freezes a floored elapsed duration");

      Begin_Tool
        (C => T.Stack.all, Name => "error", Args => "{}",
         Session_Id => "session", Tool_Id => "error", At_Time => Start_Time);
      Set_Tool_Status
        (T.Stack.all, "error", Error, Start_Time + Ada.Real_Time.Seconds (15));
      Refresh_Tool_Times
        (T.Stack.all, Start_Time + Ada.Real_Time.Seconds (90));
      Assert (Tool_Elapsed_Label (T.Stack.all, "error") = "00:15",
              "error status freezes elapsed time");
      Begin_Tool
        (C => T.Stack.all, Name => "timeout", Args => "{}",
         Session_Id => "session", Tool_Id => "timeout", At_Time => Start_Time);
      Set_Tool_Status
        (T.Stack.all, "timeout", Timed_Out,
         Start_Time + Ada.Real_Time.Seconds (16));
      Assert (Tool_Elapsed_Label (T.Stack.all, "timeout") = "00:16",
              "timeout status freezes elapsed time");
      Begin_Tool
        (C => T.Stack.all, Name => "cancel", Args => "{}",
         Session_Id => "session", Tool_Id => "cancel", At_Time => Start_Time);
      Set_Tool_Status
        (T.Stack.all, "cancel", Cancelled,
         Start_Time + Ada.Real_Time.Seconds (17));
      Assert (Tool_Elapsed_Label (T.Stack.all, "cancel") = "00:17",
              "cancelled running status freezes elapsed time");

      Begin_Tool
        (C => T.Stack.all, Name => "history", Args => "{}",
         Session_Id => "session", Tool_Id => "history",
         Initial_Status => Success,
         At_Time => Start_Time);
      End_Tool
        (C => T.Stack.all, Tool_Id => "history", Status => Success,
         Result => Image_Data, Media_Type => "image/png",
         At_Time => Start_Time + Ada.Real_Time.Seconds (30));
      Info := Coyote_GUI.Conversation_Stack.Testing.Tool_Detail
        (T.Stack.all, "history");
      Assert (To_String (Info.Result_Text) = Image_Data,
              "terminal history accepts its first result");
      Assert (To_String (Info.Media_Type) = "image/png",
              "terminal history retains media type");
      Assert (Tool_Thumbnail (T.Stack.all, "history") /= null,
              "terminal history result creates its image thumbnail");
      Card_Children := Tool_Card_Child_Count (T.Stack.all, "history");
      End_Tool
        (C => T.Stack.all, Tool_Id => "history", Status => Error,
         Result => "duplicate", Media_Type => "text/plain",
         At_Time => Start_Time + Ada.Real_Time.Seconds (40));
      Info := Coyote_GUI.Conversation_Stack.Testing.Tool_Detail
        (T.Stack.all, "history");
      Assert (To_String (Info.Result_Text) = Image_Data,
              "duplicate End_Tool preserves the first result");
      Assert (To_String (Info.Media_Type) = "image/png",
              "duplicate End_Tool preserves the first media type");
      Assert (Tool_Card_Child_Count (T.Stack.all, "history") = Card_Children,
              "duplicate End_Tool does not append an image twice");

      Begin_Tool
        (C => T.Stack.all, Name => "status-terminal", Args => "{}",
         Session_Id => "session", Tool_Id => "status-terminal",
         At_Time => Start_Time);
      Set_Tool_Status
        (T.Stack.all, "status-terminal", Error,
         Start_Time + Ada.Real_Time.Seconds (15));
      End_Tool
        (C          => T.Stack.all,
         Tool_Id    => "status-terminal",
         Status     => Success,
         Result     => "history payload",
         At_Time    => Start_Time + Ada.Real_Time.Seconds (20));
      Refresh_Tool_Times
        (T.Stack.all, Start_Time + Ada.Real_Time.Seconds (90));
      Assert
        (Tool_Elapsed_Label (T.Stack.all, "status-terminal")
         = "00:15",
         "End_Tool retains the first terminal timestamp");
      Info := Coyote_GUI.Conversation_Stack.Testing.Tool_Detail
        (T.Stack.all, "status-terminal");
      Assert (To_String (Info.Result_Text) = "history payload",
              "status-terminal card accepts the first End_Tool result");

      Begin_Tool
        (C => T.Stack.all, Name => "first-run", Args => "{}",
         Session_Id => "session", Tool_Id => "first-run",
         Initial_Status => Error, At_Time => Start_Time);
      End_Tool
        (C => T.Stack.all, Tool_Id => "first-run", Status => Success,
         Result => "retained",
         At_Time => Start_Time + Ada.Real_Time.Seconds (2));
      Info := Coyote_GUI.Conversation_Stack.Testing.Tool_Detail
        (T.Stack.all, "first-run");
      Assert (To_String (Info.Result_Text) = "retained",
              "initially terminal history accepts result"
              & " without inventing time");
      Assert (not Tool_Elapsed_Visible (T.Stack.all, "first-run"),
              "initially terminal duration remains hidden");

      Begin_Tool
        (C => T.Stack.all, Name => "queued-only", Args => "{}",
         Session_Id => "session", Tool_Id => "queued-only",
         Initial_Status => Queued, At_Time => Start_Time);
      Begin_Tool
        (C => T.Stack.all, Name => "active", Args => "{}",
         Session_Id => "session", Tool_Id => "active", At_Time => Start_Time);
      End_Tool
        (C => T.Stack.all, Tool_Id => "active", Status => Success,
         Result => "ok", At_Time => Start_Time + Ada.Real_Time.Seconds (3));
      Assert (not Timer_Active (T.Stack.all),
              "idle source stops even when a queued card remains");
      Assert (not Timer_Source_Exists (T.Stack.all),
              "idle timer source has been removed from GLib");

      Begin_Tool
        (C => T.Stack.all, Name => "independent-a", Args => "{}",
         Session_Id => "session", Tool_Id => "independent-a",
         At_Time => Start_Time);
      Begin_Tool
        (C => T.Stack.all, Name => "independent-b", Args => "{}",
         Session_Id => "session", Tool_Id => "independent-b",
         At_Time => Start_Time + Ada.Real_Time.Seconds (10));
      End_Tool
        (C => T.Stack.all, Tool_Id => "independent-a", Status => Success,
         Result => "ok", At_Time => Start_Time + Ada.Real_Time.Seconds (20));
      Refresh_Tool_Times (T.Stack.all,
         Start_Time + Ada.Real_Time.Seconds (30));
      Assert (Tool_Elapsed_Label (T.Stack.all,
         "independent-a") = "00:20",
              "first concurrent tool freezes independently");
      Assert (Tool_Elapsed_Label (T.Stack.all,
         "independent-b") = "00:20",
              "second concurrent tool keeps its independent duration");
      Assert (Timer_Active (T.Stack.all),
              "timer remains while another tool is running");
      Begin_Tool
        (C => T.Stack.all, Name => "long", Args => "{}",
         Session_Id => "session", Tool_Id => "long", At_Time => Start_Time);
      Refresh_Tool_Times
        (T.Stack.all, Start_Time + Ada.Real_Time.Seconds (60));
      Assert (Tool_Elapsed_Label (T.Stack.all, "long") = "01:00",
              "elapsed format crosses the minute boundary");
      End_Tool
        (C => T.Stack.all, Tool_Id => "long", Status => Timed_Out,
         Result => "timeout",
         At_Time => Start_Time + Ada.Real_Time.Seconds (3_601));
      Assert (Tool_Elapsed_Label (T.Stack.all, "long") = "1:00:01",
              "elapsed format expands at the hour boundary");
      Complete_Request
        (T.Stack.all, Failed, Start_Time + Ada.Real_Time.Seconds (40));
      Assert
        (Tool_Elapsed_Label (T.Stack.all, "independent-b") = "00:30",
         "request failure freezes an unfinished timer at completion time");
      Begin_Tool
        (C => T.Stack.all, Name => "reset", Args => "{}",
         Session_Id => "session", Tool_Id => "reset", At_Time => Start_Time);
      Begin_Request (T.Stack.all, "next request", Prompt);
      Assert (not Timer_Active (T.Stack.all),
              "beginning a request removes the previous timer source");

      Begin_Tool
        (C => T.Stack.all, Name => "callback", Args => "{}",
         Session_Id => "session", Tool_Id => "callback",
         At_Time => Ada.Real_Time.Clock);
      delay 1.1;
      while Gtk.Main.Events_Pending loop
         declare
            Continue : constant Boolean := Gtk.Main.Main_Iteration;
            pragma Unreferenced (Continue);
         begin
            null;
         end;
      end loop;
      Assert (Tool_Elapsed_Label (T.Stack.all, "callback") /= "00:00",
              "GTK main iteration invokes timer callback and refreshes label");

      Begin_Tool
        (C => T.Stack.all, Name => "teardown", Args => "{}",
         Session_Id => "session", Tool_Id => "teardown",
         At_Time => Start_Time);
      Clear (T.Stack.all);
      Assert (not Timer_Source_Exists (T.Stack.all),
              "clear removes the registered timeout source");
      Begin_Request (T.Stack.all, "destroy test", Prompt);
      Begin_Tool
        (C => T.Stack.all, Name => "destroy", Args => "{}",
         Session_Id => "session", Tool_Id => "destroy",
         At_Time => Ada.Real_Time.Clock);
      T.Stack_Destroyed := True;
      Host_Widget (T.Stack.all).Destroy;
      Assert (not Timer_Source_Exists (T.Stack.all),
              "destroying stack widget removes the GLib timeout");
   end Test_Tool_Stopwatch;

   procedure Test_Request_Completion_Closes_Active_Tools (T : in out Test) is
      Info : Coyote_GUI.Tool_Info;
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Begin_Tool
        (C              => T.Stack.all,
         Name           => "shell",
         Args           => "{""command"":""sleep 2""}",
         Session_Id     => "session",
         Tool_Id        => "unfinished",
         Initial_Status => Running);
      Complete_Request (T.Stack.all, Failed);
      Info := Coyote_GUI.Conversation_Stack.Testing.Tool_Detail
        (T.Stack.all, "unfinished");
      Assert
        (Info.Result_Status = Cancelled and then Info.Completed,
         "request completion closes an unfinished tool");
      Assert
        (Tool_Status_Label (T.Stack.all, "unfinished") = "Cancelled",
         "request completion updates the unfinished tool label");
   end Test_Request_Completion_Closes_Active_Tools;

   procedure Test_Tool_Abort_Controls_Follow_Status (T : in out Test) is
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Begin_Tool
        (C              => T.Stack.all,
         Name           => "shell",
         Args           => "{""command"":""sleep 10""}",
         Session_Id     => "session",
         Tool_Id        => "abort-controls",
         Initial_Status => Queued);
      Assert
        (Abort_Enabled (T.Stack.all, "abort-controls"),
         "Abort is enabled for queued tools");
      Assert
        (Abort_Message_Enabled (T.Stack.all, "abort-controls"),
         "Abort With Message is enabled for queued tools");
      Set_Tool_Status (T.Stack.all, "abort-controls", Running);
      Assert
        (Abort_Enabled (T.Stack.all, "abort-controls"),
         "Abort remains enabled while running");
      End_Tool
        (C       => T.Stack.all,
         Tool_Id => "abort-controls",
         Status  => Cancelled,
         Result  => "cancelled by test");
      Assert
        (not Abort_Enabled (T.Stack.all, "abort-controls"),
         "Abort is disabled after cancellation");
      Assert
        (not Abort_Message_Enabled (T.Stack.all, "abort-controls"),
         "Abort With Message is disabled after cancellation");
      Assert
        (Details_Enabled (T.Stack.all, "abort-controls"),
         "View Details remains enabled after cancellation");
   end Test_Tool_Abort_Controls_Follow_Status;

   procedure Test_Tool_Action_Buttons_Use_Horizontal_Row (T : in out Test) is
      Action_Box : Gtk.Box.Gtk_Box;
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Begin_Tool
        (C          => T.Stack.all,
         Name       => "shell",
         Args       => "{""command"":""true""}",
         Session_Id => "session",
         Tool_Id    => "action-row");

      Action_Box := Tool_Action_Box (T.Stack.all, "action-row");
      Assert (Action_Box /= null, "tool card creates an action row");
      Assert
        (Action_Box.Get_Orientation = Gtk.Enums.Orientation_Horizontal,
         "tool card action row is horizontal");
      Assert
        (Gtk.Widget.Widget_List.Length
           (Gtk.Container.Get_Children
              (Gtk.Container.Gtk_Container (Action_Box))) = 3,
         "tool card action row contains three buttons");
      Assert
        (Gtk.Button.Gtk_Button (Action_Box.Get_Child (0)).Get_Label
           = "View Details",
         "action row starts with View Details");
      Assert
        (Gtk.Button.Gtk_Button (Action_Box.Get_Child (1)).Get_Label = "Abort",
         "action row places Abort beside View Details");
      Assert
        (Gtk.Button.Gtk_Button (Action_Box.Get_Child (2)).Get_Label
           = "Abort With Message...",
         "action row places message abort beside View Details");
   end Test_Tool_Action_Buttons_Use_Horizontal_Row;

   procedure Test_Tool_Cards_Use_Responsive_Flow (T : in out Test) is
      Flow         : Gtk.Flow_Box.Gtk_Flow_Box;
      First_Child  : Gtk.Flow_Box_Child.Gtk_Flow_Box_Child;
      Second_Child : Gtk.Flow_Box_Child.Gtk_Flow_Box_Child;
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Begin_Tool
        (C          => T.Stack.all,
         Name       => "shell",
         Args       => "{""command"":""one""}",
         Session_Id => "session",
         Tool_Id    => "tool-flow-1");
      Begin_Tool
        (C          => T.Stack.all,
         Name       => "shell",
         Args       => "{""command"":""two""}",
         Session_Id => "session",
         Tool_Id    => "tool-flow-2");

      Flow := Tool_Flow (T.Stack.all);
      Assert (Flow /= null, "tool cards create a native flow host");
      Assert
        (not Flow.Get_Homogeneous, "tool flow preserves natural card widths");
      Assert
        (Flow.Get_Row_Spacing = 4, "tool flow uses four pixels between rows");
      Assert
        (Flow.Get_Column_Spacing = 4,
         "tool flow uses four pixels between columns");
      Assert
        (Flow.Get_Child_At_Index (0) /= null
         and then Flow.Get_Child_At_Index (1) /= null,
         "two tool cards are inserted into the same flow host");
      First_Child  := Flow.Get_Child_At_Index (0);
      Second_Child := Flow.Get_Child_At_Index (1);
      Assert
        (First_Child.Get_Index = 0 and then Second_Child.Get_Index = 1,
         "tool cards retain insertion order in the flow host");
   end Test_Tool_Cards_Use_Responsive_Flow;

   procedure Test_Tool_Card_Fields (T : in out Test) is
      use Gtk.Widget.Widget_List;
      Card     : Gtk.Box.Gtk_Box;
      Fields   : Gtk.Grid.Gtk_Grid;
      Children : Glist;

      function Cell (Column, Row : Glib.Gint) return Gtk.Label.Gtk_Label is
         Widget : constant Gtk.Widget.Gtk_Widget :=
           Fields.Get_Child_At (Column, Row);
      begin
         Assert
           (Widget /= null
            and then Widget.all in Gtk.Label.Gtk_Label_Record'Class,
            "tool field cell is a native label");
         return Gtk.Label.Gtk_Label (Widget);
      end Cell;

      procedure Check_Row (Row : Glib.Gint; Key, Value : String) is
      begin
         Assert (Cell (0, Row).Get_Label = "<b>" & Key & "</b>",
                 "tool field key is bold: " & Key);
         Assert (Cell (1, Row).Get_Text = Value,
                 "tool field value is in the second column: " & Key);
      end Check_Row;

      function Value_X (Row : Glib.Gint) return Glib.Gint is
         X, Y       : Glib.Gint;
         Translated : Boolean;
         Value      : constant Gtk.Label.Gtk_Label := Cell (1, Row);
      begin
         Value.Translate_Coordinates (Fields, 0, 0, X, Y, Translated);
         Assert (Translated and then Value.Get_Mapped,
                 "tool field has a mapped value");
         return X;
      end Value_X;
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Begin_Tool
        (C => T.Stack.all, Name => "shell",
         Args => "{""run_group"":0,""description<&"":""preview <&"","
           & """timeout"":12}",
         Session_Id => "session", Tool_Id => "tool-header",
         Initial_Status => Queued);
      Card := Gtk.Box.Gtk_Box
        (Tool_Action_Box (T.Stack.all, "tool-header").Get_Parent);
      Children := Card.Get_Children;
      declare
         First_Widget : constant Gtk.Widget.Gtk_Widget :=
           Get_Data (First (Children));
      begin
         Free (Children);
         Assert
           (First_Widget.all in Gtk.Grid.Gtk_Grid_Record'Class,
            "tool card starts with a native field grid");
         Fields := Gtk.Grid.Gtk_Grid (First_Widget);
      end;
      Check_Row (0, "Tool", "shell");
      Check_Row (1, "Status", "Queued");
      Check_Row (2, "Elapsed", "-");
      Check_Row (3, "description&lt;&amp;", "preview <&");
      Check_Row (4, "timeout", "12");
      Assert (Cell (0, 3).Get_Text = "description<&",
              "argument names are styled but rendered as literal text");
      Assert (Cell (1, 3).Get_Line_Wrap and then Cell (1, 3).Get_Selectable,
              "argument previews still wrap and can be selected");
      Assert
        (Cell (0, 3).Get_Margin_Top > Cell (0, 4).Get_Margin_Top
         and then Cell (0, 3).Get_Margin_Top = Cell (1, 3).Get_Margin_Top,
         "only the first visible argument has space above both cells");
      T.Parent.Show_All;
      Drain_Gtk_Events;
      Assert (Value_X (0) = Value_X (1) and then Value_X (0) = Value_X (3)
              and then Value_X (0) = Value_X (4),
              "metadata and arguments share one on-screen value column");
      Assert (Cell (1, 1).Get_Line_Wrap, "long status text can wrap");
      Assert (Cell (0, 2).Get_Visible and then Cell (1, 2).Get_Visible,
              "queued cards show the elapsed placeholder row");
      End_Tool (T.Stack.all, "tool-header", Cancelled, "");
      Card.Show_All;
      Check_Row (1, "Status", "Cancelled");
      Assert (not Cell (0, 2).Get_Visible and then not Cell (1, 2).Get_Visible,
              "cancellation before running hides the whole elapsed row");
      Assert (Cell (0, 3).Get_Visible and then Cell (1, 3).Get_Visible,
              "arguments remain visible when elapsed time is hidden");
   end Test_Tool_Card_Fields;

   procedure Test_Tool_Card_Uses_Native_Labels (T : in out Test) is
      Summary        : String (1 .. 4_096);
      Summary_Length : Natural;
      Info           : Coyote_GUI.Tool_Info;
      Tool_Args      : constant String :=
        "{""command"":""printf hello"",""timeout"":5,"
        & """run_group"":0,""stdin"":"""",""media_type"":null}";
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Begin_Tool
        (C                => T.Stack.all,
         Name             => "shell",
         Args             => Tool_Args,
         Session_Id       => "session-1",
         Tool_Id          => "tool-summary",
         Model            => "provider/model",
         Source_Directory => "/tmp/project",
         Session_Start    => "2026-08-24 12:00:00",
         Turn_Index       => 3,
         Call_In_Turn     => 2);
      Assert
        (Details_Enabled (T.Stack.all, "tool-summary"),
         "View Details is enabled while the tool is running");
      Assert
        (Details_Label (T.Stack.all, "tool-summary") = "View Details",
         "tool action uses an active verb");
      Info :=
        Coyote_GUI.Conversation_Stack.Testing.Tool_Detail
          (T.Stack.all, "tool-summary");
      Assert
        (not Info.Completed, "active retained details are marked incomplete");
      Assert
        (To_String (Info.Tool_Id) = "tool-summary",
         "active retained details preserve the tool ID");
      Assert
        (To_String (Info.Session_Id) = "session-1",
         "active retained details preserve the session ID");
      declare
         Summary_Text : constant String :=
           Coyote_GUI.Conversation_Stack.Testing.Tool_Summary
             (T.Stack.all, "tool-summary");
      begin
         Summary_Length                := Summary_Text'Length;
         Summary (1 .. Summary_Length) := Summary_Text;
      end;
      Assert
        (Index (Summary (1 .. Summary_Length), "Status: Running") > 0,
         "summary exposes running status text");
      Assert
        (Index (Summary (1 .. Summary_Length), "shell") > 0,
         "summary contains the tool name");
      Assert
        (Index (Summary (1 .. Summary_Length), "command: printf hello") > 0,
         "summary contains compact argument fields");
      Assert
        (Index (Summary (1 .. Summary_Length), "timeout: 5") > 0,
         "summary contains each visible top-level argument field");
      Assert
        (Index (Summary (1 .. Summary_Length), "run_group: 0") = 0,
         "summary hides the default run group");
      Assert
        (Index (Summary (1 .. Summary_Length), "stdin:") = 0,
         "summary hides empty stdin");
      Assert
        (Index (Summary (1 .. Summary_Length), "media_type:") = 0,
         "summary hides null media type");
      Assert
        (Index (Summary (1 .. Summary_Length), "printf hello") > 0,
         "summary contains argument value");
      Assert
        (Index (Summary (1 .. Summary_Length), "full-result-sentinel") = 0,
         "summary does not contain the full result");
      Assert
        (Index (Summary (1 .. Summary_Length), "{""command""") = 0,
         "summary does not contain raw argument JSON");
      Assert
        (Index (Summary (1 .. Summary_Length), Coyote_App.Utils.UC_BOX_TL) = 0,
         "summary does not use top box-drawing decoration");
      Assert
        (Index (Summary (1 .. Summary_Length), Coyote_App.Utils.UC_BOX_BL) = 0,
         "summary does not use bottom box-drawing decoration");

      End_Tool
        (C          => T.Stack.all,
         Tool_Id    => "tool-summary",
         Status     => Success,
         Result     => "full-result-sentinel",
         Media_Type => "image/png");
      Assert
        (Details_Enabled (T.Stack.all, "tool-summary"),
         "Details remains enabled after tool completion");
      Info :=
        Coyote_GUI.Conversation_Stack.Testing.Tool_Detail
          (T.Stack.all, "tool-summary");
      Assert
        (Info.Completed, "completed retained details are marked complete");
      Assert
        (To_String (Info.Tool_Id) = "tool-summary",
         "completed retained details preserve the tool ID");
      Assert
        (To_String (Info.Session_Id) = "session-1",
         "completed retained details preserve the session ID");
      Assert
        (To_String (Info.Name) = "shell",
         "retained details preserve the tool name");
      Assert
        (To_String (Info.Args) = Tool_Args,
         "retained details preserve raw arguments including hidden fields");
      Assert
        (To_String (Info.Result_Text) = "full-result-sentinel",
         "retained details preserve the full result");
      Assert
        (To_String (Info.Media_Type) = "image/png",
         "retained details preserve result media type");
      Assert
        (To_String (Info.Model) = "provider/model",
         "retained details preserve model metadata");
      Assert
        (To_String (Info.Source_Directory) = "/tmp/project",
         "retained details preserve source metadata");
      Assert
        (To_String (Info.Session_Start) = "2026-08-24 12:00:00",
         "retained details preserve session metadata");
      Assert
        (Info.Turn_Index = 3 and then Info.Call_In_Turn = 2,
         "retained details preserve call position");
   end Test_Tool_Card_Uses_Native_Labels;

   procedure Test_Tool_Image_Thumbnail (T : in out Test) is
      Image_Data : constant String :=
        "iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAFElEQVR4nGP4"
        & "z8DAAMIg4j8QMAAAM94G+lX/f/AAAAAASUVORK5CYII=";
      Thumbnail : Gtk.Image.Gtk_Image;
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Begin_Tool
        (C => T.Stack.all, Name => "screenshot", Args => "{}",
         Session_Id => "session", Tool_Id => "image-tool");
      End_Tool
        (C => T.Stack.all, Tool_Id => "image-tool", Status => Success,
         Result => Image_Data, Media_Type => "image/png");
      Thumbnail := Tool_Thumbnail (T.Stack.all, "image-tool");
      Assert
        (Thumbnail /= null, "valid image creates a thumbnail widget");
      Assert
        (Gtk.Image.Get_Storage_Type (Thumbnail) = Gtk.Image.Image_Pixbuf,
         "thumbnail displays a decoded pixbuf");
      declare
         Pixbuf : constant Gdk.Pixbuf.Gdk_Pixbuf :=
           Gtk.Image.Get (Thumbnail);
      begin
         Assert
           (Gdk.Pixbuf.Get_Width (Pixbuf) <= 320
              and then Gdk.Pixbuf.Get_Height (Pixbuf) <= 320,
            "thumbnail dimensions stay within the image bound");
      end;
      Assert
        (Index
           (Tool_Status_Label (T.Stack.all, "image-tool"), Image_Data) = 0,
         "image base64 is not exposed in the status label");
      declare
         Info : constant Coyote_GUI.Tool_Info :=
           Coyote_GUI.Conversation_Stack.Testing.Tool_Detail
             (T.Stack.all, "image-tool");
      begin
         Assert
           (To_String (Info.Result_Text) = Image_Data,
            "full base64 payload remains captured for Details");
      end;

      Begin_Tool
        (C => T.Stack.all, Name => "screenshot", Args => "{}",
         Session_Id => "session", Tool_Id => "invalid-image");
      End_Tool
        (C => T.Stack.all, Tool_Id => "invalid-image", Status => Success,
         Result => "not-base64", Media_Type => "image/png");
      Assert
        (Tool_Thumbnail (T.Stack.all, "invalid-image") = null,
         "invalid image data does not add a thumbnail");
      Assert
        (Tool_Image_Fallback_Visible (T.Stack.all, "invalid-image"),
         "invalid image data shows a fallback label");
      Assert
        (Index
           (Tool_Status_Label (T.Stack.all, "invalid-image"),
            "not-base64") = 0,
         "invalid image payload is not shown as status text");
   end Test_Tool_Image_Thumbnail;

   procedure Test_Footer_Kind_And_Completion_Are_Explicit (T : in out Test) is
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Turn_Footer (T.Stack.all, "step", Step_Footer);
      Assert
        (not Is_Completed (T.Stack.all),
         "step footer does not complete exchange");
      Append_Turn_Footer (T.Stack.all, "final", Final_Footer);
      Complete_Request (T.Stack.all, Failed);
      Assert
        (Is_Completed (T.Stack.all),
         "explicit completion closes exchange");
      Assert
        (Last_Status (T.Stack.all) = Failed,
         "completion status is retained structurally");
   end Test_Footer_Kind_And_Completion_Are_Explicit;

   procedure Test_Clear_Removes_Exchange_State (T : in out Test) is
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, "content");
      Complete_Request (T.Stack.all, Aborted);
      Clear (T.Stack.all);
      Assert
        (not Has_Exchange (T.Stack.all), "clear removes exchange state");
      Assert
        (not Is_Completed (T.Stack.all), "clear removes terminal state");
   end Test_Clear_Removes_Exchange_State;

   procedure Test_Native_Display_Math_Realizes_Element (T : in out Test) is
      Source : constant String :=
        "before" & ASCII.LF & "$$" & ASCII.LF
        & "\frac{1}{2}" & ASCII.LF & "$$"
        & ASCII.LF & "after";
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, Source);
      End_Text_Block (T.Stack.all);
      Assert
        (Math_Element_Count (T.Stack.all) = 1,
         "valid display math creates one native element");
      Pump_Until_Math_Complete ("\frac{1}{2}");
      Assert
        (Math_Is_Valid (T.Stack.all, 1),
         "valid display math is measured successfully");
      Assert
        (Math_Width (T.Stack.all, 1) > 0
         and then Math_Height (T.Stack.all, 1) > 0,
         "native math element has non-zero dimensions");
      Assert
        (Index (Math_Source (T.Stack.all, 1), "$$") > 0,
         "native math element retains delimiter-wrapped source");
      Assert
        (not Response_Stream_Present (T.Stack.all),
         "native LaTeX replacement removes the raw stream view");
      Assert
        (Active_Text_View (T.Stack.all) /= null,
         "rendered response text remains the active text component");
      Assert
        (Response_Text_Has_Style (T.Stack.all),
         "rendered response text uses the response style");
      Assert
        (Math_Area_Visible (T.Stack.all, 1),
         "valid LaTeX shows the rendered area");
      Assert
        (not Math_Fallback_Visible (T.Stack.all, 1),
         "valid LaTeX hides the source fallback");
      Assert
        (Math_Has_Response_Style (T.Stack.all, 1),
         "rendered LaTeX uses the response style");
      Host_Widget (T.Stack.all).Show_All;
      Assert
        (not Math_Fallback_Visible (T.Stack.all, 1),
         "parent Show_All does not reveal valid LaTeX source");
   end Test_Native_Display_Math_Realizes_Element;

   procedure Test_Native_Display_Math_Pending_Raster_Visible
     (T : in out Test)
   is
      Source : constant String :=
        "$$" & ASCII.LF &
        "\begin{matrix}" & ASCII.LF &
        "a\\b\\c\\d\\e\\f\\g\\h\\i\\j"
        & ASCII.LF & "\end{matrix}" & ASCII.LF & "$$";
      Deadline : constant Ada.Real_Time.Time :=
        Ada.Real_Time.Clock + Ada.Real_Time.Seconds (2);
      Quit : Boolean;
      pragma Unreferenced (Quit);
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, Source);
      End_Text_Block (T.Stack.all);
      Assert
        (Math_Element_Count (T.Stack.all) = 1,
         "multiline display math creates one native element");
      while Ada.Real_Time.Clock < Deadline
        and then Math_Width (T.Stack.all, 1) = 0
        and then Math_Is_Pending (T.Stack.all, 1)
      loop
         if Gtk.Main.Events_Pending then
            Quit := Gtk.Main.Main_Iteration_Do (False);
         else
            delay 0.005;
         end if;
      end loop;
      Assert
        (Math_Width (T.Stack.all, 1) > 0,
         "worker result arrives before the two-second deadline");
      Assert
        (Math_Is_Pending (T.Stack.all, 1),
         "raster adoption remains pending after worker result arrival");
      Assert
        (not Math_Is_Valid (T.Stack.all, 1),
         "math remains invalid for display until the raster is complete");
      Assert
        (not Math_Area_Visible (T.Stack.all, 1),
         "rendered area stays hidden while raster adoption is pending");
      Assert
        (Math_Fallback_Visible (T.Stack.all, 1),
         "source fallback stays visible while raster adoption is pending");
      while Ada.Real_Time.Clock < Deadline
        and then Math_Is_Pending (T.Stack.all, 1)
      loop
         if Gtk.Main.Events_Pending then
            Quit := Gtk.Main.Main_Iteration_Do (False);
         else
            delay 0.005;
         end if;
      end loop;
      Assert
        (not Math_Is_Pending (T.Stack.all, 1),
         "raster adoption finishes before the two-second deadline");
      Assert
        (Math_Is_Valid (T.Stack.all, 1),
         "completed raster makes measured math valid for display");
      Assert
        (Math_Area_Visible (T.Stack.all, 1),
         "completed raster shows the rendered area");
      Assert
        (not Math_Fallback_Visible (T.Stack.all, 1),
         "completed raster hides the source fallback");
   end Test_Native_Display_Math_Pending_Raster_Visible;

   procedure Test_Native_Display_Math_Raster_Budget (T : in out Test) is
      Matrix : constant String :=
        "\begin{matrix}" & ASCII.LF
        & "a&b&c&d&e&f&g&h&i&j\\" & ASCII.LF
        & "a&b&c&d&e&f&g&h&i&j\\" & ASCII.LF
        & "a&b&c&d&e&f&g&h&i&j\\" & ASCII.LF
        & "a&b&c&d&e&f&g&h&i&j\\" & ASCII.LF
        & "a&b&c&d&e&f&g&h&i&j\\" & ASCII.LF
        & "a&b&c&d&e&f&g&h&i&j\\" & ASCII.LF
        & "a&b&c&d&e&f&g&h&i&j\\" & ASCII.LF
        & "a&b&c&d&e&f&g&h&i&j\\" & ASCII.LF
        & "a&b&c&d&e&f&g&h&i&j\\" & ASCII.LF
        & "a&b&c&d&e&f&g&h&i&j" & ASCII.LF
        & "\end{matrix}";
      Formula : constant String := "$$" & ASCII.LF & Matrix
        & ASCII.LF & "$$";
      Source : constant String := Formula & ASCII.LF & Formula
        & ASCII.LF & Formula & ASCII.LF & Formula;
      Baseline : constant Natural :=
        Coyote_GUI.Math_Element.Retained_Raster_Bytes;
      Deadline : Ada.Real_Time.Time;
      Quit : Boolean;
      pragma Unreferenced (Quit);
   begin
      if not T.Display_Available then
         return;
      end if;

      T.Parent.Show_All;
      Begin_Request (T.Stack.all, "raster budget", Prompt);
      Append_Text (T.Stack.all, Source);
      End_Text_Block (T.Stack.all);
      Assert
        (Math_Element_Count (T.Stack.all) = 4,
         "bounded fixture creates four native raster elements");

      Deadline := Ada.Real_Time.Clock + Ada.Real_Time.Seconds (5);
      loop
         exit when Ada.Real_Time.Clock >= Deadline;
         exit when Math_Is_Valid (T.Stack.all, 1)
           and then Math_Is_Valid (T.Stack.all, 2)
           and then Math_Is_Valid (T.Stack.all, 3)
           and then Math_Is_Valid (T.Stack.all, 4);
         if Gtk.Main.Events_Pending then
            Quit := Gtk.Main.Main_Iteration_Do (False);
         else
            delay 0.005;
         end if;
      end loop;
      Assert
        (Math_Is_Valid (T.Stack.all, 1)
         and then Math_Is_Valid (T.Stack.all, 2)
         and then Math_Is_Valid (T.Stack.all, 3)
         and then Math_Is_Valid (T.Stack.all, 4),
         "all four asynchronous raster adoptions complete in five seconds");
      Assert
        (Coyote_GUI.Math_Element.Retained_Raster_Bytes > Baseline,
         "main-loop raster adoption retains a nonzero byte count");
      Assert
        (Coyote_GUI.Math_Element.Retained_Raster_Bytes <= 64 * 1024 * 1024,
         "aggregate retained raster accounting respects the 64 MiB cap");
      Assert
        (Coyote_GUI.Math_Element.Max_Raster_Callback_Milliseconds <= 50.0,
         "bounded raster fixture callback maximum meets the 50 ms target");

      Clear (T.Stack.all);
      Assert
        (Coyote_GUI.Math_Element.Retained_Raster_Bytes = Baseline,
         "clearing adopted rasters returns the ledger to its baseline");

      Begin_Request (T.Stack.all, "replacement raster", Prompt);
      Append_Text (T.Stack.all, Formula);
      End_Text_Block (T.Stack.all);
      Deadline := Ada.Real_Time.Clock + Ada.Real_Time.Seconds (5);
      loop
         exit when Ada.Real_Time.Clock >= Deadline;
         exit when Math_Is_Valid (T.Stack.all, 1);
         if Gtk.Main.Events_Pending then
            Quit := Gtk.Main.Main_Iteration_Do (False);
         else
            delay 0.005;
         end if;
      end loop;
      Assert
        (Math_Is_Valid (T.Stack.all, 1),
         "replacement display math adopts its asynchronous raster");
      Assert
        (Coyote_GUI.Math_Element.Retained_Raster_Bytes > Baseline,
         "replacement retains raster bytes after adoption");
      Clear (T.Stack.all);
      Assert
        (Coyote_GUI.Math_Element.Retained_Raster_Bytes = Baseline,
         "freeing replacement math returns the ledger to its baseline");
   end Test_Native_Display_Math_Raster_Budget;

   procedure Test_Native_Display_Math_Invalid_Falls_Back (T : in out Test) is
      Source : constant String :=
        "$$" & ASCII.LF & "\unknowncommand" & ASCII.LF & "$$";
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, Source);
      End_Text_Block (T.Stack.all);
      Assert
        (Math_Element_Count (T.Stack.all) = 1,
         "invalid display math retains a native fallback element");
      Pump_Until_Math_Complete ("\unknowncommand");
      Assert
        (not Math_Is_Valid (T.Stack.all, 1),
         "invalid display math is marked invalid");
      Assert
        (Index (Math_Source (T.Stack.all, 1), "unknowncommand") > 0,
         "invalid display math retains readable source");
      Assert
        (not Math_Area_Visible (T.Stack.all, 1),
         "invalid LaTeX hides the rendered area");
      Assert
        (Math_Fallback_Visible (T.Stack.all, 1),
         "invalid LaTeX shows the source fallback");
   end Test_Native_Display_Math_Invalid_Falls_Back;

   procedure Test_Native_Display_Math_Clear_Pending (T : in out Test) is
      Source : constant String :=
        "$$" & ASCII.LF & "\frac{1}{2}" & ASCII.LF & "$$";
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, Source);
      End_Text_Block (T.Stack.all);
      Assert
        (Math_Element_Count (T.Stack.all) = 1,
         "pending display math creates one element");
      Clear (T.Stack.all);
      Drain_Gtk_Events;
      Assert
        (Math_Element_Count (T.Stack.all) = 0,
         "clearing pending math removes the element safely");
   end Test_Native_Display_Math_Clear_Pending;

   procedure Test_Native_Math_Free_Disconnects_Expander
     (T : in out Test)
   is
      Element : Coyote_GUI.Math_Element.Instance_Access :=
        Coyote_GUI.Math_Element.New_Element ("x", "x");
      Root : Gtk.Box.Gtk_Box;
      Children : Gtk.Widget.Widget_List.Glist;
      Node : Gtk.Widget.Widget_List.Glist;
      Expander : Gtk.Expander.Gtk_Expander;
   begin
      if not T.Display_Available then
         Coyote_GUI.Math_Element.Free (Element);
         return;
      end if;
      Root := Coyote_GUI.Math_Element.Widget (Element.all);
      Children := Gtk.Container.Get_Children
        (Gtk.Container.Gtk_Container (Root));
      Node := Gtk.Widget.Widget_List.First (Children);
      for Index in 1 .. 3 loop
         exit when Node = Gtk.Widget.Widget_List.Null_List;
         if Index = 3 then
            Expander := Gtk.Expander.Gtk_Expander
              (Gtk.Widget.Widget_List.Get_Data (Node));
         end if;
         Node := Gtk.Widget.Widget_List.Next (Node);
      end loop;
      Gtk.Widget.Widget_List.Free (Children);
      Glib.Object.Ref (Glib.Object.GObject (Expander));
      Coyote_GUI.Math_Element.Free (Element);
      Expander.Set_Expanded (True);
      Expander.Set_Expanded (False);
      Glib.Object.Unref (Glib.Object.GObject (Expander));
   end Test_Native_Math_Free_Disconnects_Expander;

   procedure Test_Native_Math_Expansion_Tracks_Source
     (T : in out Test)
   is
      Element : Coyote_GUI.Math_Element.Instance_Access :=
        Coyote_GUI.Math_Element.New_Element ("x", "old source");
      Root : Gtk.Box.Gtk_Box;
      Children : Gtk.Widget.Widget_List.Glist;
      Node : Gtk.Widget.Widget_List.Glist;
      Expander : Gtk.Expander.Gtk_Expander;
      Scroll : Gtk.Widget.Gtk_Widget;
      Tree : Gtk.Widget.Gtk_Widget;
      Model : Gtk.Tree_Model.Gtk_Tree_Model;
      Iter : Gtk.Tree_Model.Gtk_Tree_Iter;
      Value : Glib.Values.GValue;
      Deadline : Ada.Real_Time.Time;
      Quit : Boolean;
      pragma Unreferenced (Quit);
   begin
      if not T.Display_Available then
         Coyote_GUI.Math_Element.Free (Element);
         return;
      end if;
      Root := Coyote_GUI.Math_Element.Widget (Element.all);
      Children := Gtk.Container.Get_Children
        (Gtk.Container.Gtk_Container (Root));
      Node := Gtk.Widget.Widget_List.First (Children);
      for Index in 1 .. 3 loop
         exit when Node = Gtk.Widget.Widget_List.Null_List;
         if Index = 3 then
            Expander := Gtk.Expander.Gtk_Expander
              (Gtk.Widget.Widget_List.Get_Data (Node));
         end if;
         Node := Gtk.Widget.Widget_List.Next (Node);
      end loop;
      Gtk.Widget.Widget_List.Free (Children);
      Expander.Set_Expanded (True);
      Assert
        (Gtk.Bin.Get_Child (Gtk.Bin.Gtk_Bin (Expander)) = null,
         "pending math expansion creates no invalid semantic tree");
      Deadline := Ada.Real_Time.Clock + Ada.Real_Time.Seconds (3);
      while Ada.Real_Time.Clock < Deadline
        and then Coyote_GUI.Math_Element.Is_Pending (Element.all)
      loop
         Quit := Gtk.Main.Main_Iteration_Do (False);
         delay 0.01;
      end loop;
      Assert
        (not Coyote_GUI.Math_Element.Is_Pending (Element.all),
         "initial semantic result completes");
      Scroll := Gtk.Bin.Get_Child (Gtk.Bin.Gtk_Bin (Expander));
      Assert (Scroll /= null, "valid expansion creates semantic child");
      Coyote_GUI.Math_Element.Set_LaTeX
        (Element.all, "y", "new source");
      Assert
        (Gtk.Bin.Get_Child (Gtk.Bin.Gtk_Bin (Expander)) = null,
         "source replacement removes old semantic child immediately");
      Deadline := Ada.Real_Time.Clock + Ada.Real_Time.Seconds (3);
      while Ada.Real_Time.Clock < Deadline
        and then Coyote_GUI.Math_Element.Is_Pending (Element.all)
      loop
         Quit := Gtk.Main.Main_Iteration_Do (False);
         delay 0.01;
      end loop;
      Assert
        (not Coyote_GUI.Math_Element.Is_Pending (Element.all),
         "replacement semantic result completes");
      Scroll := Gtk.Bin.Get_Child (Gtk.Bin.Gtk_Bin (Expander));
      Tree := Gtk.Bin.Get_Child (Gtk.Bin.Gtk_Bin (Scroll));
      Assert
        (Tree /= null and then Gtk.Widget.Get_Name (Tree) =
           "coyote-math-semantics",
         "expanded replacement contains the current semantic tree");
      Model := Gtk.Tree_View.Get_Model (Gtk.Tree_View.Gtk_Tree_View (Tree));
      Iter := Gtk.Tree_Model.Get_Iter_First (Model);
      Gtk.Tree_Model.Get_Value (Model, Iter, 1, Value);
      Assert
        (Glib.Values.Get_String (Value) = "y",
         "replacement semantic tree is rooted in the new source");
      Glib.Values.Unset (Value);
      Coyote_GUI.Math_Element.Free (Element);
   end Test_Native_Math_Expansion_Tracks_Source;

   procedure Test_Native_Display_Math_Protects_Code (T : in out Test) is
      Source : constant String :=
        "```" & ASCII.LF & "$$" & ASCII.LF & "x"
        & ASCII.LF & "$$" & ASCII.LF & "```";
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, Source);
      End_Text_Block (T.Stack.all);
      Assert
        (Math_Element_Count (T.Stack.all) = 0,
         "display math inside fenced code is not realized");
      Assert
        (Index (Active_Text (T.Stack.all), "$$") > 0,
         "fenced code retains dollar delimiters");
   end Test_Native_Display_Math_Protects_Code;

   procedure Test_Native_Display_Math_Zooms (T : in out Test) is
      Source        : constant String                   :=
        "$$" & ASCII.LF & "x" & ASCII.LF & "$$";
      Small_Font    : Pango.Font.Pango_Font_Description :=
        Pango.Font.From_String ("sans 8");
      Large_Font    : Pango.Font.Pango_Font_Description :=
        Pango.Font.From_String ("sans 18");
      Initial_Scale : Long_Float;
   begin
      if not T.Display_Available then
         Pango.Font.Free (Small_Font);
         Pango.Font.Free (Large_Font);
         return;
      end if;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, Source);
      End_Text_Block (T.Stack.all);
      Initial_Scale := Math_Scale (T.Stack.all, 1);
      Set_Font (T.Stack.all, Small_Font, Math_Scale => 1.0);
      Set_Font (T.Stack.all, Large_Font, Math_Scale => 2.0);
      Assert
        (Math_Scale (T.Stack.all, 1) > Initial_Scale,
         "native LaTeX scale changes during zoom");
      Assert
        (Math_Height (T.Stack.all, 1) > 0,
         "native LaTeX remains measured after zoom");
      Pango.Font.Free (Small_Font);
      Pango.Font.Free (Large_Font);
   end Test_Native_Display_Math_Zooms;

   procedure Test_Native_Display_Math_Core_Primitives
     (T : in out Test)
   is
      Formula : constant String :=
        "\verb@a%{b}#^_@ + \verb*|a b| + " &
        "\vcenter{\frac{a}{b}}+\pmb{g}";
      Source : constant String := "$$" & Formula & "$$";
      Element : Coyote_GUI.Math_Element.Instance_Access :=
        Coyote_GUI.Math_Element.New_Element
          (Formula, Source, Fleqn => True);
      Root : Gtk.Box.Gtk_Box;
      Parent_Window : Gtk.Window.Gtk_Window;
      Children : Gtk.Widget.Widget_List.Glist;
      Node : Gtk.Widget.Widget_List.Glist;
      Area : Gtk.Widget.Gtk_Widget;
      Expander : Gtk.Expander.Gtk_Expander;
      Scroll : Gtk.Widget.Gtk_Widget;
      Tree : Gtk.Widget.Gtk_Widget;
      Store : Gtk.Tree_Store.Gtk_Tree_Store;
      Value : Glib.Values.GValue;
      Label : Unbounded_String;
      Deadline : Ada.Real_Time.Time;
      Quit : Boolean;
      Requested_Width : Glib.Gint;
      Requested_Height : Glib.Gint;
      pragma Unreferenced (Quit);

      procedure Append_Tree
        (Model : Gtk.Tree_Store.Gtk_Tree_Store;
         Parent : Gtk.Tree_Model.Gtk_Tree_Iter)
      is
      begin
         for Row in 0 .. Gtk.Tree_Store.N_Children (Model, Parent) - 1 loop
            declare
               Current : Gtk.Tree_Model.Gtk_Tree_Iter :=
                 Gtk.Tree_Store.Nth_Child (Model, Parent, Row);
            begin
               Gtk.Tree_Store.Get_Value (Model, Current, 0, Value);
               Append (Label, Glib.Values.Get_String (Value));
               Glib.Values.Unset (Value);
               Append_Tree (Model, Current);
            end;
         end loop;
      end Append_Tree;
   begin
      if not T.Display_Available then
         Coyote_GUI.Math_Element.Free (Element);
         return;
      end if;
      Root := Coyote_GUI.Math_Element.Widget (Element.all);
      Children := Gtk.Container.Get_Children
        (Gtk.Container.Gtk_Container (Root));
      Node := Gtk.Widget.Widget_List.First (Children);
      Area := Gtk.Widget.Widget_List.Get_Data (Node);
      Node := Gtk.Widget.Widget_List.Next (Node);
      Node := Gtk.Widget.Widget_List.Next (Node);
      Expander := Gtk.Expander.Gtk_Expander
        (Gtk.Widget.Widget_List.Get_Data (Node));
      Gtk.Widget.Widget_List.Free (Children);
      Children := Gtk.Widget.Widget_List.Null_List;
      Gtk.Window.Gtk_New (Parent_Window, Gtk.Enums.Window_Toplevel);
      Parent_Window.Add (Root);
      Parent_Window.Show_All;
      Deadline := Ada.Real_Time.Clock + Ada.Real_Time.Seconds (5);
      while Ada.Real_Time.Clock < Deadline
        and then Coyote_GUI.Math_Element.Is_Pending (Element.all)
      loop
         if Gtk.Main.Events_Pending then
            Quit := Gtk.Main.Main_Iteration_Do (False);
         else
            delay 0.01;
         end if;
      end loop;
      Assert
        (not Coyote_GUI.Math_Element.Is_Pending (Element.all)
         and then Coyote_GUI.Math_Element.Is_Valid (Element.all),
         "core primitive display raster is adopted and valid");
      Assert
        (Coyote_GUI.Math_Element.Source (Element.all) = Source,
         "display source round-trips byte-for-byte unchanged");
      Assert
        (Coyote_GUI.Math_Element.Width (Element.all) > 0
         and then Coyote_GUI.Math_Element.Height (Element.all) > 0,
         "display dimensions remain non-empty after raster adoption");
      Area.Get_Size_Request (Requested_Width, Requested_Height);
      Assert
        (Requested_Width > 0 and then Requested_Height > 0
         and then Area.Get_Allocated_Width > 0
         and then Area.Get_Allocated_Height > 0,
         "display area allocation and request are non-empty");
      Assert
        (Requested_Width =
           Glib.Gint (Coyote_GUI.Math_Element.Width (Element.all))
         and then Requested_Height =
           Glib.Gint (Coyote_GUI.Math_Element.Height (Element.all)),
         "display area adopts measured raster bounds with padding");
      Expander.Set_Expanded (True);
      Deadline := Ada.Real_Time.Clock + Ada.Real_Time.Seconds (3);
      while Ada.Real_Time.Clock < Deadline
        and then Gtk.Bin.Get_Child (Gtk.Bin.Gtk_Bin (Expander)) = null
      loop
         if Gtk.Main.Events_Pending then
            Quit := Gtk.Main.Main_Iteration_Do (False);
         else
            delay 0.01;
         end if;
      end loop;
      Scroll := Gtk.Bin.Get_Child (Gtk.Bin.Gtk_Bin (Expander));
      Assert (Scroll /= null, "valid display creates its semantic tree");
      Tree := Gtk.Bin.Get_Child (Gtk.Bin.Gtk_Bin (Scroll));
      Assert
        (Tree /= null and then Gtk.Widget.Get_Name (Tree) =
           "coyote-math-semantics",
         "display semantics use the native math accessibility tree");
      Store := Gtk.Tree_Store."-"
        (Gtk.Tree_View.Get_Model (Gtk.Tree_View.Gtk_Tree_View (Tree)));
      Append_Tree (Store, Gtk.Tree_Model.Null_Iter);
      Assert
        (Index (To_String (Label), "VERBATIM_NODE") > 0
         and then Index (To_String (Label), "raw verbatim: a%{b}#^_") > 0
         and then Index (To_String (Label), "a b - starred") > 0
         and then Index (To_String (Label), "VCENTER_NODE") > 0
         and then Index (To_String (Label), "POOR_BOLD_NODE") > 0
         and then Index (To_String (Label), "VCENTER_CONTENT") > 0
         and then Index (To_String (Label), "POOR_BOLD_CONTENT") > 0,
         "semantic tree preserves core roles: " & To_String (Label));
      Coyote_GUI.Math_Element.Free (Element);
      Parent_Window.Destroy;
   exception
      when others =>
         if Children /= Gtk.Widget.Widget_List.Null_List then
            Gtk.Widget.Widget_List.Free (Children);
         end if;
         Coyote_GUI.Math_Element.Free (Element);
         if Parent_Window /= null then
            Parent_Window.Destroy;
         end if;
         raise;
   end Test_Native_Display_Math_Core_Primitives;

   procedure Test_Native_Display_Math_Fleqn_Alignment
     (T : in out Test)
   is
      Fleqn_Element : Coyote_GUI.Math_Element.Instance_Access :=
        Coyote_GUI.Math_Element.New_Element
          ("x+y", "$$x+y$$", Fleqn => True);
      Center_Element : Coyote_GUI.Math_Element.Instance_Access :=
        Coyote_GUI.Math_Element.New_Element ("x+y", "$$x+y$$");
      Fleqn_Root : Gtk.Box.Gtk_Box;
      Center_Root : Gtk.Box.Gtk_Box;
      Fleqn_Children : Gtk.Widget.Widget_List.Glist;
      Center_Children : Gtk.Widget.Widget_List.Glist;
      Fleqn_Area : Gtk.Widget.Gtk_Widget;
      Fleqn_Fallback : Gtk.Widget.Gtk_Widget;
      Center_Area : Gtk.Widget.Gtk_Widget;
      Center_Fallback : Gtk.Widget.Gtk_Widget;
      Fleqn_Node : Gtk.Widget.Widget_List.Glist;
      Center_Node : Gtk.Widget.Widget_List.Glist;
      Width : Natural;
      Deadline : Ada.Calendar.Time;
      Quit : Boolean;
      pragma Unreferenced (Quit);
   begin
      if not T.Display_Available then
         Coyote_GUI.Math_Element.Free (Fleqn_Element);
         Coyote_GUI.Math_Element.Free (Center_Element);
         return;
      end if;
      Fleqn_Root := Coyote_GUI.Math_Element.Widget (Fleqn_Element.all);
      Center_Root := Coyote_GUI.Math_Element.Widget (Center_Element.all);
      Fleqn_Children := Gtk.Container.Get_Children
        (Gtk.Container.Gtk_Container (Fleqn_Root));
      Center_Children := Gtk.Container.Get_Children
        (Gtk.Container.Gtk_Container (Center_Root));
      Fleqn_Node := Gtk.Widget.Widget_List.First (Fleqn_Children);
      Center_Node := Gtk.Widget.Widget_List.First (Center_Children);
      Fleqn_Area := Gtk.Widget.Widget_List.Get_Data (Fleqn_Node);
      Center_Area := Gtk.Widget.Widget_List.Get_Data (Center_Node);
      Fleqn_Node := Gtk.Widget.Widget_List.Next (Fleqn_Node);
      Center_Node := Gtk.Widget.Widget_List.Next (Center_Node);
      Fleqn_Fallback := Gtk.Widget.Widget_List.Get_Data (Fleqn_Node);
      Center_Fallback := Gtk.Widget.Widget_List.Get_Data (Center_Node);
      Gtk.Widget.Widget_List.Free (Fleqn_Children);
      Fleqn_Children := Gtk.Widget.Widget_List.Null_List;
      Gtk.Widget.Widget_List.Free (Center_Children);
      Center_Children := Gtk.Widget.Widget_List.Null_List;

      Assert
        (Fleqn_Area.Get_Margin_Start = 48
         and then Fleqn_Fallback.Get_Margin_Start = 48,
         "pending fleqn math indents area and fallback by two em");
      Assert
        (Center_Area.Get_Margin_Start = 0
         and then Center_Fallback.Get_Margin_Start = 0,
         "centered math has no display indent");
      Deadline := Ada.Calendar.Clock + 3.0;
      while Ada.Calendar.Clock < Deadline
        and then (Coyote_GUI.Math_Element.Is_Pending (Fleqn_Element.all)
          or else Coyote_GUI.Math_Element.Is_Pending (Center_Element.all))
      loop
         if Gtk.Main.Events_Pending then
            Quit := Gtk.Main.Main_Iteration_Do (False);
         else
            delay 0.01;
         end if;
      end loop;
      Assert
        (not Coyote_GUI.Math_Element.Is_Pending (Fleqn_Element.all)
         and then not Coyote_GUI.Math_Element.Is_Pending (Center_Element.all),
         "fleqn and centered layouts complete");
      Assert
        (Coyote_GUI.Math_Element.Is_Valid (Fleqn_Element.all)
         and then Coyote_GUI.Math_Element.Is_Valid (Center_Element.all),
         "both fleqn and centered formulas have valid layouts");
      Width := Coyote_GUI.Math_Element.Width (Center_Element.all);
      Assert
        (Width > 0
         and then Coyote_GUI.Math_Element.Width (Fleqn_Element.all) = Width,
         "fleqn indentation does not inflate formula width");
      Assert
        (Fleqn_Area.Get_Margin_Start = 48,
         "left-aligned layout retains its two-em widget margin");

      Coyote_GUI.Math_Element.Set_Scale (Fleqn_Element.all, 2.0);
      Assert
        (Fleqn_Area.Get_Margin_Start = 96
         and then Fleqn_Fallback.Get_Margin_Start = 96,
         "fleqn margin follows scale changes");
      Coyote_GUI.Math_Element.Set_LaTeX
        (Fleqn_Element.all, "\unknowncommand", "invalid source");
      Assert
        (Fleqn_Area.Get_Margin_Start = 96
         and then Fleqn_Fallback.Get_Margin_Start = 96,
         "fleqn fallback retains scale-aware margin while pending");
      Deadline := Ada.Calendar.Clock + 3.0;
      while Ada.Calendar.Clock < Deadline
        and then Coyote_GUI.Math_Element.Is_Pending (Fleqn_Element.all)
      loop
         if Gtk.Main.Events_Pending then
            Quit := Gtk.Main.Main_Iteration_Do (False);
         else
            delay 0.01;
         end if;
      end loop;
      Assert
        (not Coyote_GUI.Math_Element.Is_Pending (Fleqn_Element.all),
         "invalid fleqn layout completes before the test deadline");
      Assert
        (Fleqn_Area.Get_Margin_Start = 96
         and then Fleqn_Fallback.Get_Margin_Start = 96,
         "invalid fleqn layout keeps the fallback indent");
      Coyote_GUI.Math_Element.Free (Fleqn_Element);
      Coyote_GUI.Math_Element.Free (Center_Element);
   exception
      when others =>
         if Fleqn_Children /= Gtk.Widget.Widget_List.Null_List then
            Gtk.Widget.Widget_List.Free (Fleqn_Children);
         end if;
         if Center_Children /= Gtk.Widget.Widget_List.Null_List then
            Gtk.Widget.Widget_List.Free (Center_Children);
         end if;
         Coyote_GUI.Math_Element.Free (Fleqn_Element);
         Coyote_GUI.Math_Element.Free (Center_Element);
         raise;
   end Test_Native_Display_Math_Fleqn_Alignment;

   procedure Test_Search_Covers_Request_Thinking_And_Streaming
     (T : in out Test)
   is
      Count : Natural;
   begin
      if not T.Display_Available then
         return;
      end if;
      Begin_Request (T.Stack.all, "Needle in request", Prompt);
      Begin_Thinking (T.Stack.all);
      Append_Thinking (T.Stack.all, "needle in reasoning");
      End_Thinking (T.Stack.all);
      Append_Text (T.Stack.all, "needle in answer");
      Count := Set_Search_Query (T.Stack.all, "needle");
      Assert (Count = 3, "search covers request, thinking, and response");
      Search_Next (T.Stack.all);
      Assert (Search_Match_Count (T.Stack.all) = 3,
              "next navigation retains all matches");
      Search_Previous (T.Stack.all);
      Assert (Search_Match_Count (T.Stack.all) = 3,
              "previous navigation wraps through matches");
      Append_Text (T.Stack.all, " plus needle");
      Assert (Search_Match_Count (T.Stack.all) = 4,
              "search refreshes when streaming text changes");
      Clear_Search (T.Stack.all);
      Assert (Search_Match_Count (T.Stack.all) = 0,
              "clearing search removes the result index");
   end Test_Search_Covers_Request_Thinking_And_Streaming;

   procedure Test_Inline_Markdown_Images_And_Search (T : in out Test) is
      Snow : constant String := Coyote_App.Utils.UC_CHECK;
      Source : constant String :=
        Coyote_App.Utils.UC_MICRO & " before !["
        & Snow & "](images/valid.png) after !["
        & Snow & "](images/valid.png) ";
      Expected_Visible : constant String :=
        Coyote_App.Utils.UC_MICRO & " before " & Snow & " after " & Snow
        & ASCII.LF & ASCII.LF & ASCII.LF & ASCII.LF;
      Root : constant String := To_String (T.Image_Root);
   begin
      if not T.Display_Available then
         return;
      end if;
      Ada.Directories.Create_Directory (Root & "/images");
      Write_PNG (Root & "/images/valid.png");
      Set_Source_Directory (T.Stack.all, Root);
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, Source);
      End_Text_Block (T.Stack.all);
      Pump_Until_Images (T, 2);
      Assert
        (Find_Image_Count
           (Gtk.Widget.Gtk_Widget (Active_Text_View (T.Stack.all))) = 2,
         "each valid inline image creates its anchored image widget");
      Assert_Image_Anchor_At
        (T, 9,
         "first image anchor follows the multibyte UTF-8 prefix");
      Assert_Image_Anchor_At
        (T, 18,
         "second image anchor follows its preceding UTF-8 text");
      Assert
        (Active_Text (T.Stack.all) = Expected_Visible,
         "image alt text remains visible in original UTF-8 order: actual="
         & Active_Text (T.Stack.all) & " length="
         & Natural'Image (Active_Text (T.Stack.all)'Length)
         & " expected=" & Natural'Image (Expected_Visible'Length));
      Assert
        (Set_Search_Query (T.Stack.all, Snow) = 2,
         "search matches each image description");
      Assert
        (Active_Text (T.Stack.all) = Expected_Visible,
         "searching image descriptions does not alter visible text");
   end Test_Inline_Markdown_Images_And_Search;

   procedure Test_Inline_Markdown_Image_Policy (T : in out Test) is
      Root : constant String := To_String (T.Image_Root);
      Source : constant String :=
        "![local](ok.png) ![remote](https://example.invalid/a.png) "
        & "![outside](../outside.png) ![invalid](bad.png)";
      Math_Source : constant String :=
        "before ![first](ok.png)" & ASCII.LF & ASCII.LF
        & "$$" & ASCII.LF
        & "\frac{1}{1}" & ASCII.LF & "$$" & ASCII.LF & ASCII.LF
        & "| A | B |" & ASCII.LF & "| --- | --- |" & ASCII.LF
        & "| x | y |" & ASCII.LF & ASCII.LF & "after ![last](ok.png)";
      Image_Run : constant String := "![cap](ok.png) ";
      Native_Split : constant String :=
        ASCII.LF & "$$" & ASCII.LF
        & "\frac{1}{1}" & ASCII.LF & "$$" & ASCII.LF & ASCII.LF
        & "| A | B |" & ASCII.LF & "| --- | --- |" & ASCII.LF
        & "| x | y |" & ASCII.LF & ASCII.LF;
   begin
      if not T.Display_Available then
         return;
      end if;
      Write_PNG (Root & "/ok.png");
      Set_Source_Directory (T.Stack.all, Root);
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, Source);
      End_Text_Block (T.Stack.all);
      Assert
        (Find_Image_Count
           (Gtk.Widget.Gtk_Widget (Widget (T.Stack.all))) = 0,
         "valid inline images begin without a committed pixbuf");
      Assert
        (Index (Active_Text (T.Stack.all), "local") > 0,
         "inline image description is visible while load is pending");
      Pump_Until_Images (T, 1);
      Assert
        (Find_Image_Count
           (Gtk.Widget.Gtk_Widget (Widget (T.Stack.all))) = 1,
         "only the in-root valid image loads successfully");
      Assert
        (Index (Active_Text (T.Stack.all), "local") > 0
         and then Index (Active_Text (T.Stack.all), "remote") > 0
         and then Index (Active_Text (T.Stack.all), "outside") > 0
         and then Index (Active_Text (T.Stack.all), "invalid") > 0,
         "all accepted and rejected descriptions remain readable");
      Drain_Gtk_Events;
      Clear (T.Stack.all);
      Begin_Request (T.Stack.all, "mixed request", Prompt);
      Append_Text (T.Stack.all, Math_Source);
      End_Text_Block (T.Stack.all);
      Pump_Until_Images (T, 2);
      Assert
        (Math_Element_Count (T.Stack.all) = 1
         and then Table_Count (T.Stack.all) = 1,
         "image anchors survive display-math and native-table splits");
      Assert
        (Find_Image_Count
           (Gtk.Widget.Gtk_Widget (Widget (T.Stack.all))) = 2,
         "images on both sides of native segments are retained");
      Assert
        (Set_Search_Query (T.Stack.all, "first") = 1
         and then Set_Search_Query (T.Stack.all, "last") = 1,
         "image alt text remains searchable across native splits");
      Clear (T.Stack.all);
      for Image_Index in 1 .. 17 loop
         if Image_Index = 1 then
            Begin_Request (T.Stack.all, "image cap", Prompt);
         end if;
         if Image_Index = 9 then
            Append_Text (T.Stack.all, Native_Split);
         end if;
         Append_Text (T.Stack.all, Image_Run);
      end loop;
      End_Text_Block (T.Stack.all);
      Pump_Until_Images (T, 16);
      Assert
        (Find_Image_Count
           (Gtk.Widget.Gtk_Widget (Widget (T.Stack.all))) = 16,
         "one response is capped at 16 images across native segments");
      Clear (T.Stack.all);
      Set_Render_Markdown (T.Stack.all, False);
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, "![disabled](ok.png)");
      End_Text_Block (T.Stack.all);
      Assert
        (Find_Image_Count
           (Gtk.Widget.Gtk_Widget (Widget (T.Stack.all))) = 0,
         "disabled Markdown rendering creates no inline image widget");
      Assert
        (Index (Active_Text (T.Stack.all), "![disabled](ok.png)") > 0,
         "disabled Markdown rendering retains the source description");
   end Test_Inline_Markdown_Image_Policy;

   procedure Test_Clear_With_Queued_Inline_Image (T : in out Test) is
      View : Gtk.Text_View.Gtk_Text_View;
      Root : constant String := To_String (T.Image_Root);
   begin
      if not T.Display_Available then
         return;
      end if;
      Write_PNG (Root & "/queued.png");
      Set_Source_Directory (T.Stack.all, Root);
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, "![queued](queued.png)");
      End_Text_Block (T.Stack.all);
      Assert
        (Find_Image_Count
           (Gtk.Widget.Gtk_Widget (Widget (T.Stack.all))) = 0,
         "queued image has not committed when clear cancels its view");
      Assert
        (Index (Active_Text (T.Stack.all), "queued") > 0,
         "queued image source remains visible before clear");
      View := Active_Text_View (T.Stack.all);
      Inline_View_Destroyed := False;
      View.On_Destroy (On_Inline_View_Destroy'Access);
      Clear (T.Stack.all);
      Assert (Inline_View_Destroyed,
              "clear explicitly destroys the image-owning text view");
      Drain_Gtk_Events;
      Assert
        (Find_Image_Count
           (Gtk.Widget.Gtk_Widget (Active_Text_View (T.Stack.all))) = 0,
         "late image completions do not restore widgets after clear");
      Assert (Active_Text (T.Stack.all) = "",
              "clearing queued image work leaves no stale response text");
      Begin_Request (T.Stack.all, "after clear", Prompt);
      Append_Text (T.Stack.all, "![retained](queued.png)");
      End_Text_Block (T.Stack.all);
      Pump_Until_Images (T, 1);
      Assert
        (Find_Image_Count
           (Gtk.Widget.Gtk_Widget (Active_Text_View (T.Stack.all))) = 1,
         "clear preserves the configured root for later local images");
      Assert
        (Index (Active_Text (T.Stack.all), "retained") > 0,
         "post-clear image alt text remains searchable");
   end Test_Clear_With_Queued_Inline_Image;

   procedure Test_Destroy_With_Queued_Inline_Image (T : in out Test) is
      Root : constant String := To_String (T.Image_Root);
   begin
      if not T.Display_Available then
         return;
      end if;
      Write_PNG (Root & "/destroyed.png");
      Set_Source_Directory (T.Stack.all, Root);
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, "![destroyed](destroyed.png)");
      End_Text_Block (T.Stack.all);
      Assert
        (Find_Image_Count
           (Gtk.Widget.Gtk_Widget (Widget (T.Stack.all))) = 0,
         "image view is destroyed while its load is pending");
      Inline_View_Destroyed := False;
      Active_Text_View (T.Stack.all).On_Destroy
        (On_Inline_View_Destroy'Access);
      T.Stack_Destroyed := True;
      Host_Widget (T.Stack.all).Destroy;
      Drain_Gtk_Events;
      Assert
        (Inline_View_Destroyed,
         "destroying the host destroys its pending image-owning view");
   end Test_Destroy_With_Queued_Inline_Image;

   package Coyote_GUI_Conversation_Stack_Caller is new AUnit.Test_Caller
     (Coyote_GUI_Conversation_Stack_Tests.Test);

   --  PCR-162: follow mode snaps only when it is engaged, no search is
   --  navigating, and no action-button press is in progress.
   procedure Test_Follow_Mode_Guards_Snapping (T : in out Test) is
      Adj    : Gtk.Adjustment.Gtk_Adjustment;
      Bottom : Glib.Gdouble;

      function At_Bottom return Boolean is
      begin
         return abs (Adj.Get_Value - Bottom) < 0.5;
      end At_Bottom;
   begin
      if not T.Display_Available then
         return;
      end if;
      T.Parent.Set_Default_Size (640, 240);
      T.Parent.Show_All;
      Begin_Request (T.Stack.all, "request", Prompt);
      for Line in 1 .. 30 loop
         Append_Text
           (T.Stack.all,
            "Filler conversation line for scrolling with enough words "
            & "to wrap at narrow widths and push the fold below the "
            & "viewport for the gesture assertions. ");
      end loop;
      End_Text_Block (T.Stack.all);
      Drain_Gtk_Events;
      Adj := Viewport_Adjustment (T.Stack.all);
      Assert
        (Adj.Get_Upper - Adj.Get_Page_Size > 0.0,
         "fixture content extends below the conversation fold");
      Bottom := Adj.Get_Upper - Adj.Get_Page_Size;
      if Bottom < 0.0 then
         Bottom := 0.0;
      end if;

      Set_Following (T.Stack.all, True);
      Assert (Following (T.Stack.all), "follow mode engages on request");
      Adj.Set_Value (0.0);
      Scroll_To_End (T.Stack.all);
      Assert (At_Bottom, "follow mode snaps to the bottom when permitted");

      Set_Following (T.Stack.all, False);
      Adj.Set_Value (0.0);
      Scroll_To_End (T.Stack.all);
      Assert
        (Adj.Get_Value = 0.0,
         "detached follow mode leaves the viewport alone");

      Set_Following (T.Stack.all, True);
      Set_Searching (T.Stack.all, True);
      Adj.Set_Value (0.0);
      Scroll_To_End (T.Stack.all);
      Assert (Adj.Get_Value = 0.0, "an active search holds the viewport");
      Set_Searching (T.Stack.all, False);
      Scroll_To_End (T.Stack.all);
      Assert (At_Bottom, "closing the search restores snapping");
   end Test_Follow_Mode_Guards_Snapping;

   --  PCR-162: an action-button press freezes the fold so a click gesture
   --  cannot be destroyed by content motion; drag-off still cancels.
   procedure Test_Action_Press_Holds_Snap (T : in out Test) is
      Button        : Gtk.Button.Gtk_Button;
      Target        : Gtk.Widget.Gtk_Widget;
      Adj           : Gtk.Adjustment.Gtk_Adjustment;
      Bottom        : Glib.Gdouble;
      Pressed_Inside : Boolean := False;

      procedure Emit (Kind : Gdk.Event.Gdk_Event_Type) is
         Handled : Boolean;
         pragma Unreferenced (Handled);
      begin
         --  gtk_widget_event routes to the button's connected handlers but
         --  does not run GtkButton's class handler, which is what completes
         --  a real click.  The harness therefore completes the gesture the
         --  way the class handler does: activation on a release that never
         --  left the button, silent unpress after a leave (drag-off
         --  cancel), and nothing after a broken grab.
         case Kind is
            when Gdk.Event.Button_Press =>
               Pressed_Inside := True;
               declare
                  Event : aliased Gdk.Event.Gdk_Event_Button :=
                    (The_Type => Kind, Window => Button.Get_Window,
                     Send_Event => 1, Time => 1,
                     X => 4.0, Y => 4.0, Axes => null,
                     State => 0, Button => 1,
                     Device => System.Null_Address,
                     X_Root => 4.0, Y_Root => 4.0);
               begin
                  Handled := Target.Event (Gdk.Event.To_Event (Event'Access));
               end;

            when Gdk.Event.Button_Release =>
               declare
                  Event : aliased Gdk.Event.Gdk_Event_Button :=
                    (The_Type => Kind, Window => Button.Get_Window,
                     Send_Event => 1, Time => 1,
                     X => 4.0, Y => 4.0, Axes => null,
                     State => 0, Button => 1,
                     Device => System.Null_Address,
                     X_Root => 4.0, Y_Root => 4.0);
               begin
                  Handled := Target.Event (Gdk.Event.To_Event (Event'Access));
               end;
               if Pressed_Inside then
                  Button.Clicked;
               end if;
               Pressed_Inside := False;

            when Gdk.Event.Leave_Notify | Gdk.Event.Enter_Notify =>
               declare
                  Event : aliased Gdk.Event.Gdk_Event_Crossing :=
                    (The_Type => Kind, Window => Button.Get_Window,
                     Send_Event => 1, Subwindow => null, Time => 1,
                     X => 4.0, Y => 4.0, X_Root => 4.0, Y_Root => 4.0,
                     Mode => Gdk.Event.Crossing_Normal,
                     Detail => Gdk.Event.Notify_Nonlinear,
                     Focus => False, State => 0);
               begin
                  Handled :=
                    Target.Event (Gdk.Event.From_Address (Event'Address));
               end;
               if Kind = Gdk.Event.Leave_Notify then
                  Pressed_Inside := False;
               end if;

            when others =>
               declare
                  Event : aliased Gdk.Event.Gdk_Event_Grab_Broken :=
                    (The_Type => Gdk.Event.Grab_Broken,
                     Window => Button.Get_Window,
                     Send_Event => 1,
                     Keyboard => False, Implicit => False,
                     Grab_Window => null);
               begin
                  Handled :=
                    Target.Event (Gdk.Event.From_Address (Event'Address));
               end;
               Pressed_Inside := False;
         end case;
      end Emit;

      function At_Bottom return Boolean is
      begin
         return abs (Adj.Get_Value - Bottom) < 0.5;
      end At_Bottom;
   begin
      if not T.Display_Available then
         return;
      end if;
      Fork_Calls := 0;
      Set_Fork_Handler (T.Stack.all, Capture_Fork'Access);
      T.Parent.Set_Default_Size (640, 240);
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, "response above the fork action");
      End_Text_Block (T.Stack.all);
      Append_Turn_Footer (T.Stack.all, "footer", Final_Footer);
      Append_Fork_Action (T.Stack.all, "", "session-162", 2, 1);
      for Line in 1 .. 30 loop
         Append_Text
           (T.Stack.all,
            "Filler conversation line for scrolling with enough words "
            & "to wrap at narrow widths and push the fold below the "
            & "viewport for the gesture assertions. ");
      end loop;
      End_Text_Block (T.Stack.all);
      T.Parent.Show_All;
      Drain_Gtk_Events;
      Button := Fork_Button (T.Stack.all);
      Assert (Button /= null, "the fork strip provides its Fork button");
      Target := Gtk.Widget.Gtk_Widget (Button);
      Adj    := Viewport_Adjustment (T.Stack.all);
      Assert
        (Adj.Get_Upper - Adj.Get_Page_Size > 0.0,
         "fixture content extends below the conversation fold");
      Bottom := Adj.Get_Upper - Adj.Get_Page_Size;
      if Bottom < 0.0 then
         Bottom := 0.0;
      end if;

      Set_Following (T.Stack.all, True);
      Emit (Gdk.Event.Button_Press);
      Assert (Snap_Held (T.Stack.all), "press registers the snap hold");
      Adj.Set_Value (0.0);
      Scroll_To_End (T.Stack.all);
      Assert
        (Adj.Get_Value = 0.0,
         "follow mode holds still while a button press is in progress");

      --  A release that never left the button completes the activation and
      --  re-enables snapping for the next layout pass.
      Emit (Gdk.Event.Button_Release);
      Assert (Fork_Calls = 1, "the completed gesture activates the Fork");
      Scroll_To_End (T.Stack.all);
      Assert (At_Bottom, "release restores snapping");

      --  Drag-off cancels the activation but must not hold the fold.
      Emit (Gdk.Event.Button_Press);
      Adj.Set_Value (0.0);
      Emit (Gdk.Event.Leave_Notify);
      Emit (Gdk.Event.Button_Release);
      Assert (Fork_Calls = 1, "a release outside the button cancels cleanly");
      Scroll_To_End (T.Stack.all);
      Assert (At_Bottom, "a cancelled gesture restores snapping");

      --  A lost grab releases the hold instead of blocking snaps forever.
      Emit (Gdk.Event.Button_Press);
      Adj.Set_Value (0.0);
      Emit (Gdk.Event.Grab_Broken);
      Scroll_To_End (T.Stack.all);
      Assert (At_Bottom, "a broken grab restores snapping");
   end Test_Action_Press_Holds_Snap;

   --  PCR-162: every fork strip owns its own button and payload.
   procedure Test_Fork_Buttons_Are_Per_Strip (T : in out Test) is
   begin
      if not T.Display_Available then
         return;
      end if;
      Fork_Calls := 0;
      Set_Fork_Handler (T.Stack.all, Capture_Fork'Access);
      T.Parent.Set_Default_Size (640, 480);
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, "first response");
      End_Text_Block (T.Stack.all);
      Append_Turn_Footer (T.Stack.all, "step", Step_Footer);
      Append_Fork_Action (T.Stack.all, "", "session-strips", 2, 1);
      Append_Text (T.Stack.all, "second response");
      End_Text_Block (T.Stack.all);
      Append_Turn_Footer (T.Stack.all, "final", Final_Footer);
      Append_Fork_Action (T.Stack.all, "", "session-strips", 3, 0);
      T.Parent.Show_All;
      Drain_Gtk_Events;

      Assert
        (Fork_Button_Count (T.Stack.all) = 2,
         "each fork strip contributes its own Fork button");
      Assert
        (Fork_Button (T.Stack.all, 1) /= Fork_Button (T.Stack.all, 2),
         "fork strips keep distinct button instances");

      Fork_Button (T.Stack.all, 1).Clicked;
      Assert (Fork_Calls = 1, "the first strip button activates once");
      Assert (To_String (Fork_UUID) = "session-strips",
              "the first strip carries its fork session");
      Assert (Fork_Turn = 2 and then Fork_Step = 1,
              "the first strip carries its turn and step");

      Fork_Button (T.Stack.all, 2).Clicked;
      Assert (Fork_Calls = 2, "the second strip button activates once");
      Assert (Fork_Turn = 3 and then Fork_Step = 0,
              "the second strip carries its own turn and step");
   end Test_Fork_Buttons_Are_Per_Strip;

   --  Append sites show only the new subtree (no whole-transcript Show_All);
   --  late card content must appear without any later recursive show pass.
   procedure Test_Appends_Show_Only_New_Subtrees (T : in out Test) is
      Image_Data : constant String :=
        "iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAFElEQVR4nGP4"
        & "z8DAAMIg4j8QMAAAM94G+lX/f/AAAAAASUVORK5CYII=";
   begin
      if not T.Display_Available then
         return;
      end if;
      --  Mirror startup, where the window Show_All runs before any content:
      --  outer hosts are visible and every later append must make its own
      --  new widgets visible and mapped without a further recursive pass.
      T.Parent.Show_All;
      Begin_Request (T.Stack.all, "request", Prompt);
      Append_Text (T.Stack.all, "response");
      End_Text_Block (T.Stack.all);
      Append_Turn_Footer (T.Stack.all, "footer", Final_Footer);
      Append_Notice (T.Stack.all, Kind => Coyote_GUI.Info, Text => "notice");
      Append_Fork_Action (T.Stack.all, "", "session-visibility", 1, 1);
      Begin_Tool
        (C => T.Stack.all, Name => "shell", Args => "{}",
         Session_Id => "session", Tool_Id => "late");
      End_Tool
        (C => T.Stack.all, Tool_Id => "late", Status => Success,
         Result => Image_Data, Media_Type => "image/png");
      Begin_Tool
        (C => T.Stack.all, Name => "shell", Args => "{}",
         Session_Id => "session", Tool_Id => "broken");
      End_Tool
        (C => T.Stack.all, Tool_Id => "broken", Status => Success,
         Result => "not-base64", Media_Type => "image/png");
      Drain_Gtk_Events;
      declare
         View     : constant Gtk.Text_View.Gtk_Text_View :=
           Active_Text_View (T.Stack.all);
         Exchange : Gtk.Widget.Gtk_Widget :=
           (if View = null then null else View.Get_Parent);
      begin
         --  Walk Section -> Step_Box -> Step_Frame -> Exchange: every level
         --  must carry its own visibility from the targeted show calls.
         for Level in 1 .. 3 loop
            exit when Exchange = null;
            Exchange := Exchange.Get_Parent;
         end loop;
         Assert
           (View /= null and then View.Get_Visible and then View.Get_Mapped,
            "appended text sections are visible and mapped");
         Assert
           (Exchange /= null
              and then Exchange.Get_Visible and then Exchange.Get_Mapped,
            "appended exchanges are shown through their new subtree");
      end;
      Assert
        (Active_Step_Frame (T.Stack.all) /= null
         and then Active_Step_Frame (T.Stack.all).Get_Visible,
         "new step frames are visible");
      Assert
        (Fork_Button (T.Stack.all) /= null
         and then Fork_Button (T.Stack.all).Get_Visible,
         "new fork strips are visible");
      Assert
        (Tool_Thumbnail (T.Stack.all, "late") /= null
         and then Tool_Thumbnail (T.Stack.all, "late").Get_Visible
         and then Tool_Thumbnail (T.Stack.all, "late").Get_Mapped,
         "late tool thumbnails appear without a transcript show pass");
      Assert
        (Tool_Image_Fallback_Visible (T.Stack.all, "broken"),
         "tool image fallbacks appear without a transcript show pass");
   end Test_Appends_Show_Only_New_Subtrees;

   function Suite return AUnit.Test_Suites.Access_Test_Suite is
      Result : constant AUnit.Test_Suites.Access_Test_Suite :=
        AUnit.Test_Suites.New_Suite;
   begin
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack creates single outer host",
            Coyote_GUI_Conversation_Stack_Tests.Test_Creates_Single_Outer_Host'
              Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack text safety task guard",
            Test_Text_Safety_Task_Guard'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack text safety request",
            Test_Text_Safety_Request'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack text safety response",
            Test_Text_Safety_Response'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack text safety thinking",
            Test_Text_Safety_Thinking'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack text safety lifecycle",
            Test_Text_Safety_Lifecycle'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack streams incrementally",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Request_And_Streaming_Are_Incremental'
              Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack finalizes an open text block "
            & "for a new request",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Begin_Request_Finalizes_Open_Text_Block'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack removes the active stream mark "
            & "on clear",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Clear_Removes_Active_Stream_Mark'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack applies the configured font "
            & "to new response views",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Set_Font_Applies_To_New_Response_Views'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack applies the configured font "
            & "to new table labels",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Set_Font_Applies_To_New_Table_Labels'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack validates Markdown link targets",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Markdown_Link_Destination_Policy'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack launches Markdown link clicks",
            Test_Native_Markdown_Link_Click_Dispatches'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack updates Markdown link cursor",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Native_Markdown_Link_Hover_Cursor'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack renders Markdown",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Native_Markdown_Renders_After_Streaming'
              Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack hit-tests inline math line "
            & "boundaries",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Inline_Math_Line_Boundary_Hit_Test'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack renders and copies inline LaTeX",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Inline_Math_Renders_And_Copies_Source'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack keeps invalid inline LaTeX source",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Inline_Math_Invalid_Falls_Back_To_Source'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack toggles Markdown rendering",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Native_Markdown_Toggle_Disables_Rendering'
              Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack realizes native tables",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Native_Table_Realizes_Grid'
              Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack adapts native tables",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Native_Table_Adapts_To_Viewport'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack toggles native tables",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Native_Table_Toggle_Disables_Rendering'
              Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack skips table whitespace blocks",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Native_Response_Table_Skips_Whitespace_Blocks'
              Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack skips mixed whitespace blocks",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Native_Response_Mixed_Blocks_Skip_Whitespace'
              Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack realizes display LaTeX",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Native_Display_Math_Realizes_Element'
              Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack keeps source during rasterization",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Native_Display_Math_Pending_Raster_Visible'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack bounds retained display rasters",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Native_Display_Math_Raster_Budget'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack falls back for invalid LaTeX",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Native_Display_Math_Invalid_Falls_Back'
              Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack clears pending display LaTeX",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Native_Display_Math_Clear_Pending'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack disconnects freed math expanders",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Native_Math_Free_Disconnects_Expander'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack replaces expanded math semantics",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Native_Math_Expansion_Tracks_Source'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack protects code LaTeX",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Native_Display_Math_Protects_Code'
              Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack zooms display LaTeX",
            Coyote_GUI_Conversation_Stack_Tests.Test_Native_Display_Math_Zooms'
              Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack aligns fleqn display LaTeX",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Native_Display_Math_Fleqn_Alignment'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack renders display core primitives",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Native_Display_Math_Core_Primitives'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack uses visible step frames",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Assistant_Content_Uses_Visible_Step_Frame'
              Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack separates assistant steps",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Footer_Closes_Step_Before_Next_Step'
              Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack separates cancelled steps",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Cancelled_Tool_Closes_Step_Without_Footer'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack resets step frames for new "
            & "requests",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_New_Request_Resets_Step_Frames'
              Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack updates tools by stable ID",
            Coyote_GUI_Conversation_Stack_Tests.Test_Tool_Updates_By_Stable_Id'
              Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack tracks tool status transitions",
            Coyote_GUI_Conversation_Stack_Tests.Test_Tool_Status_Transitions'
              Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack tracks tool stopwatches",
            Coyote_GUI_Conversation_Stack_Tests.Test_Tool_Stopwatch'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack closes tools at request completion",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Request_Completion_Closes_Active_Tools'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack tracks abort controls by status",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Tool_Abort_Controls_Follow_Status'
              Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack uses horizontal tool actions",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Tool_Action_Buttons_Use_Horizontal_Row'
              Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack uses responsive tool flow",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Tool_Cards_Use_Responsive_Flow'
              Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack aligns tool field rows",
            Test_Tool_Card_Fields'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack uses native labels and "
            & "View Details action",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Tool_Card_Uses_Native_Labels'
              Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack renders tool image thumbnails",
            Coyote_GUI_Conversation_Stack_Tests.Test_Tool_Image_Thumbnail'
              Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack keeps footer kind explicit",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Footer_Kind_And_Completion_Are_Explicit'
              Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack uses native footer status row",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Native_Footer_Uses_Status_Row_And_Fork_Button'
              Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack renders typed footer meters",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Typed_Footer_Renders_Context_Meter'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack counts context without a window",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Typed_Footer_Counts_Without_Window'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack shows known zero context",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Typed_Footer_Zero_Context'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack keeps typed footers static",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Typed_Footer_Remains_Static_After_Completion'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack wraps and zooms typed footers",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Typed_Footer_Wraps_And_Zooms'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack renders the final cache meter",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Final_Footer_Renders_Cache_Meter'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack caches reuse without a window",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Final_Footer_Cache_Meter_Without_Window'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack shows a measured zero cache rate",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Final_Footer_Cache_Meter_Measured_Zero'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack omits cache without input",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Final_Footer_Cache_Meter_Omitted_Without_Input'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack omits cache without a read",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Final_Footer_Cache_Meter_Omitted_Without_Read'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack omits cache for zero input",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Final_Footer_Cache_Meter_Omitted_For_Zero_Input'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack renders cache in step footers",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Step_Footer_Renders_Cache_Meter'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack omits step cache without input",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Step_Footer_Cache_Meter_Omitted_Without_Input'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack omits step cache without a read",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Step_Footer_Cache_Meter_Omitted_Without_Read'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack omits step cache for zero input",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Step_Footer_Cache_Meter_Omitted_For_Zero_Input'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack freezes the final cache meter",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Final_Footer_Cache_Meter_Stays_Frozen'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack keeps actions inside the window",
            Test_Actions_Fit_Narrow_Transcript'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack reflows after a window resize",
            Test_Reflows_Transcript_On_Resize'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack clears exchange state",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Clear_Removes_Exchange_State'
              Access));

      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack searches request, thinking, and "
            & "streaming response text",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Search_Covers_Request_Thinking_And_Streaming'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack preserves and searches "
            & "image alt text",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Inline_Markdown_Images_And_Search'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack applies inline image policy",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Inline_Markdown_Image_Policy'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack destroys pending image views",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Destroy_With_Queued_Inline_Image'Access));

      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack clears queued image work",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Clear_With_Queued_Inline_Image'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack gates follow-mode snapping",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Follow_Mode_Guards_Snapping'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack holds snaps for click gestures",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Action_Press_Holds_Snap'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack keeps fork buttons per strip",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Fork_Buttons_Are_Per_Strip'Access));
      Result.Add_Test
        (Coyote_GUI_Conversation_Stack_Caller.Create
           ("Coyote.GUI.Conversation_Stack appends show only new subtrees",
            Coyote_GUI_Conversation_Stack_Tests
              .Test_Appends_Show_Only_New_Subtrees'Access));
      return Result;
   end Suite;

end Coyote_GUI_Conversation_Stack_Tests;
