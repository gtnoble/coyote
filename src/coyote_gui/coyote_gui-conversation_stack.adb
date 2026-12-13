--  Coyote_GUI.Conversation_Stack body.
--
--  Project: coyote

with Ada.Strings.Fixed;
with Ada.Real_Time;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Text_IO;
with Coyote_Temp_Files;
with GNAT.OS_Lib;
with Gdk.Device;
with Gdk.Display;
with Gdk.Event;
with Gdk.Pixbuf;
with Gdk.Seat;
with Cairo.Surface;
with Coyote_Canvas.Tiles;
with Gdk.RGBA;
with Glib.Object;
with Gtk.Image;
with Coyote_App.Utils;      use Coyote_App.Utils;
with Coyote_GUI;
with Coyote_GUI.Tool_Detail_Window;
with Coyote_GUI.Footer_Fields;
with Coyote_GUI.Footer_Group;
with Coyote_GUI.Math_Element;
with Coyote_GUI.Markdown_Links;
with Coyote_GUI.Rich_Text;
with Coyote_GUI.Navigation;
with Coyote_GUI.Response_Table;
with Coyote_GUI.Text_Safety;
with Coyote_GUI.Transcript_Text_View;
with Coyote_Renderer.Math;
with Coyote_Renderer.Markup;
with Coyote_Renderer.Tables;
with Glib;                  use Glib;
with Glib.Main;
with Glib.Values;
with Glib.Convert;
with Glib.Error;
with Gtk.Adjustment;
with Gtk.Handlers;
with GNATCOLL.JSON;
with Gtk.Box;
with Gtk.Button;
with Gtk.Clipboard;
with Gtk.Container;
with Gtk.Enums;
with Gtk.Flow_Box;
with Gtk.Flow_Box_Child; use type Gtk.Flow_Box_Child.Gtk_Flow_Box_Child;
with Gtk.Frame;
with Gtk.Grid;
with Gtk.Label;
with Gtk.Progress_Bar;
with Gtk.Scrolled_Window;
with Gtk.Separator;
with Gtk.Text_Buffer;
with Gtk.Text_Iter;
with Gtk.Text_View;
with Gtk.Text_Tag;
with Gtk.Widget;
with Gtk.Css_Provider;
with Glib.Properties; use Glib.Properties;
with Gtk.Style_Context;
with Gtk.Style_Provider;
with Pango.Font;
with Pango.Enums;

with LLM.User_Images;
with Coyote_Image_Decoder;
with Coyote_Canvas.Rasters;
with Ada.Strings.Unbounded.Aux;

package body Coyote_GUI.Conversation_Stack is

   use type Gtk.Adjustment.Gtk_Adjustment;
   use type Gtk.Box.Gtk_Box;
   use type Gtk.Flow_Box.Gtk_Flow_Box;
   use type Gtk.Scrolled_Window.Gtk_Scrolled_Window;
   use type Gtk.Text_Buffer.Gtk_Text_Buffer;
   use type Gtk.Text_Mark.Gtk_Text_Mark;
   use type Gtk.Text_View.Gtk_Text_View;
   use type Gtk.Widget.Gtk_Widget;
   use type Gtk.Button.Gtk_Button;
   use type Gdk.Event.Gdk_Event;
   use type Gdk.Event.Gdk_Event_Type;
   use type Ada.Containers.Count_Type;
   use type Gdk.Pixbuf.Gdk_Pixbuf;
   use type GNAT.OS_Lib.File_Descriptor;
   use type Coyote_GUI.Math_Element.Instance_Access;
   use type Tool_Detail_Window.Image_Handler;
   use type Gtk.Window.Gtk_Window;
   use type Ada.Real_Time.Time;
   use type Ada.Real_Time.Time_Span;
   use type Glib.Main.G_Source_Id;
   use type Glib.Main.G_Source;
   use type Cairo.Cairo_Surface;
   use type Cairo.Cairo_Context;
   use type Cairo.Cairo_Status;
   use type Gtk.Css_Provider.Gtk_Css_Provider;
   use type Glib.Error.GError;

   type Instance_Access is access all Instance;

   package Tool_Time_Sources is new Glib.Main.Generic_Sources
     (Instance_Access);

   --  ── Action-button click protection ──────────────────────────────────
   --
   --  Transcript action buttons (Fork, Canvas and abort actions) can sit
   --  near the moving fold while content streams or session history is
   --  replayed.  Follow-mode snapping teleports the content under the
   --  pointer between press and release, and GTK then cancels the click
   --  activation: the press reaches the button but no "clicked" is emitted
   --  (PCR-162).  Every action button therefore reports its gesture here,
   --  and Scroll_To_End refuses to snap while a press is in progress, so
   --  the content holds still for the whole gesture.  Button activation
   --  itself is left to GTK; drag-off-to-cancel semantics are preserved.

   Press_Watchdog_Ms : constant := 5_000;

   --  The single conversation stack this widget tree belongs to.  Typed
   --  GTK event callbacks carry no user data, so gesture state is resolved
   --  through this back-pointer (set in Create, cleared on destroy).
   Current_Stack : Instance_Access := null;

   procedure End_Press (C : in out Instance) is
   begin
      C.Press_Button := null;
      if C.Press_Timer_Id /= 0 then
         if Glib.Main.Find_Source_By_Id (C.Press_Timer_Id) /= null then
            Glib.Main.Remove (C.Press_Timer_Id);
         end if;
         C.Press_Timer_Id := 0;
      end if;
   end End_Press;

   function On_Press_Watchdog (C : Instance_Access) return Boolean is
   begin
      --  A press whose release was lost (destroyed widget, broken grab)
      --  must not suppress snapping forever.
      if C /= null then
         C.Press_Timer_Id := 0;
         End_Press (C.all);
      end if;
      return False;
   exception
      when others =>
         return False;
   end On_Press_Watchdog;

   function On_Action_Button_Event
     (Widget : access Gtk.Widget.Gtk_Widget_Record'Class;
      Event  : Gdk.Event.Gdk_Event_Button) return Boolean
   is
      C : constant Instance_Access := Current_Stack;
   begin
      if C = null then
         return False;
      end if;
      case Event.The_Type is
         when Gdk.Event.Button_Press =>
            if Event.Button /= 1 then
               return False;
            end if;
            End_Press (C.all);
            C.Press_Button := Gtk.Button.Gtk_Button (Widget);
            C.Press_Timer_Id := Tool_Time_Sources.Timeout_Add
              (Press_Watchdog_Ms, On_Press_Watchdog'Access, C);

         when Gdk.Event.Button_Release =>
            if Event.Button /= 1
              or else Gtk.Button.Gtk_Button (Widget) /= C.Press_Button
            then
               return False;
            end if;
            --  The class handler completes and cleans up the gesture after
            --  us (clicking, or drag-off cancelling); clearing the press
            --  here re-enables follow-mode snapping for the next layout
            --  pass without disturbing the activation.
            End_Press (C.all);

         when others =>
            null;
      end case;
      return False;
   exception
      when others =>
         if Current_Stack /= null then
            End_Press (Current_Stack.all);
         end if;
         return False;
   end On_Action_Button_Event;

   function On_Action_Grab_Broken
     (Widget : access Gtk.Widget.Gtk_Widget_Record'Class;
      Event  : Gdk.Event.Gdk_Event_Grab_Broken) return Boolean
   is
      pragma Unreferenced (Event);
      C : constant Instance_Access := Current_Stack;
   begin
      if C /= null
        and then Gtk.Button.Gtk_Button (Widget) = C.Press_Button
      then
         End_Press (C.all);
      end if;
      return False;
   exception
      when others =>
         return False;
   end On_Action_Grab_Broken;

   procedure Protect_Action_Button
     (Button : Gtk.Button.Gtk_Button)
   is
   begin
      Button.On_Button_Press_Event (On_Action_Button_Event'Access);
      Button.On_Button_Release_Event (On_Action_Button_Event'Access);
      Button.On_Grab_Broken_Event (On_Action_Grab_Broken'Access);
   end Protect_Action_Button;

   procedure Cancel_Capture (C : in out Instance) is
   begin
      if C.Capture_Timer /= 0 then
         Glib.Main.Remove (C.Capture_Timer);
         C.Capture_Timer := 0;
      end if;
      C.Capture_Blocks.Clear;
   end Cancel_Capture;

   function On_Tool_Time_Tick (C : Instance_Access) return Boolean;

   package Tool_Destroy_Callback is new Gtk.Handlers.User_Callback
     (Gtk.Widget.Gtk_Widget_Record, Instance_Access);

   procedure On_Stack_Widget_Destroy
     (Widget : access Gtk.Widget.Gtk_Widget_Record'Class;
      C : Instance_Access);

   function Elapsed_Text (Seconds : Natural) return String is
      Hours   : constant Natural := Seconds / 3_600;
      Minutes : constant Natural := (Seconds / 60) mod 60;
      Remainder : constant Natural := Seconds mod 60;
      function Two_Digits (Value : Natural) return String is
      begin
         return (if Value < 10 then "0" else "")
           & Ada.Strings.Fixed.Trim (Value'Image, Ada.Strings.Left);
      end Two_Digits;
   begin
      if Hours > 0 then
         return Ada.Strings.Fixed.Trim (Hours'Image, Ada.Strings.Left)
           & ":" & Two_Digits (Minutes) & ":" & Two_Digits (Remainder);
      end if;
      return Two_Digits (Seconds / 60) & ":" & Two_Digits (Remainder);
   end Elapsed_Text;

   procedure Set_Elapsed_Row_Visible
     (Key, Value : not null access Gtk.Label.Gtk_Label_Record'Class;
      Visible    : Boolean) is
   begin
      Key.Set_No_Show_All (not Visible);
      Value.Set_No_Show_All (not Visible);
      Key.Set_Visible (Visible);
      Value.Set_Visible (Visible);
   end Set_Elapsed_Row_Visible;

   procedure Show_Elapsed
     (Tool_Value : in out Tool_Entry; At_Time : Ada.Real_Time.Time) is
      Duration_Seconds : Natural;
   begin
      if Tool_Value.Started_At = Ada.Real_Time.Time_First then
         return;
      end if;
      Duration_Seconds := Natural
        (((if Tool_Value.Ended_At /= Ada.Real_Time.Time_First
           then Tool_Value.Ended_At
           else (if At_Time < Tool_Value.Started_At
                 then Tool_Value.Started_At else At_Time))
          - Tool_Value.Started_At) / Ada.Real_Time.Seconds (1));
      if Tool_Value.Last_Elapsed_Second /= Duration_Seconds then
         Tool_Value.Elapsed.Set_Text (Elapsed_Text (Duration_Seconds));
         Tool_Value.Last_Elapsed_Second := Duration_Seconds;
      end if;
   end Show_Elapsed;

   procedure Start_Tool_Timer (C : in out Instance) is
   begin
      if C.Timer_Id = 0 then
         C.Timer_Id := Tool_Time_Sources.Timeout_Add
           (1_000, On_Tool_Time_Tick'Access, C'Unchecked_Access);
      end if;
   end Start_Tool_Timer;

   procedure Stop_Tool_Timer (C : in out Instance);

   procedure Stop_Timer_If_Idle (C : in out Instance) is
   begin
      for Cursor in C.Tools.Iterate loop
         if Tool_Maps.Element (Cursor).Started_At /= Ada.Real_Time.Time_First
           and then Tool_Maps.Element (Cursor).Ended_At
             = Ada.Real_Time.Time_First
         then
            return;
         end if;
      end loop;
      Stop_Tool_Timer (C);
   end Stop_Timer_If_Idle;

   procedure Stop_Tool_Timer (C : in out Instance) is
   begin
      if C.Timer_Id /= 0 then
         if Glib.Main.Find_Source_By_Id (C.Timer_Id) /= null then
            Glib.Main.Remove (C.Timer_Id);
         end if;
         C.Timer_Id := 0;
      end if;
   end Stop_Tool_Timer;

   Response_Box_Spacing   : constant Gint  := 2;
   Response_Block_Padding : constant Guint := 4;

   function Decode_Base64 (Input : String) return String is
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
      Max_Length : constant Natural := (Input'Length * 3) / 4 + 4;
      Output : String (1 .. Max_Length);
      Count : Natural := 0;
      Pos : Natural := Input'First;
      A, B, D, E : Integer;
   begin
      if Input'Length > 8_000_000 then
         return "";
      end if;
      while Pos + 3 <= Input'Last loop
         A := Value_Of (Input (Pos));
         B := Value_Of (Input (Pos + 1));
         D := Value_Of (Input (Pos + 2));
         E := Value_Of (Input (Pos + 3));
         if A < 0 or else B < 0 then
            return "";
         end if;
         Count := Count + 1;
         Output (Count) := Character'Val (A * 4 + B / 16);
         if Input (Pos + 2) /= '=' then
            if D < 0 then
               return "";
            end if;
            Count := Count + 1;
            Output (Count) := Character'Val ((B mod 16) * 16 + D / 4);
         end if;
         if Input (Pos + 3) /= '=' then
            if E < 0 or else D < 0 then
               return "";
            end if;
            Count := Count + 1;
            Output (Count) := Character'Val ((D mod 4) * 64 + E);
         end if;
         Pos := Pos + 4;
      end loop;
      if Pos <= Input'Last then
         return "";
      end if;
      return Output (1 .. Count);
   end Decode_Base64;

   procedure Add_Tool_Thumbnail
     (Card : not null access Gtk.Box.Gtk_Box_Record'Class;
      Data : String;
      Thumbnail : out Gtk.Image.Gtk_Image)
   is
      use type Glib.Gint;
      Bytes : constant String := Decode_Base64 (Data);
      FD : GNAT.OS_Lib.File_Descriptor := GNAT.OS_Lib.Invalid_FD;
      Path : Unbounded_String;
      Written : Integer;
      pragma Unreferenced (Written);
      Pixbuf : Gdk.Pixbuf.Gdk_Pixbuf;
      Scaled : Gdk.Pixbuf.Gdk_Pixbuf;
      Error : Glib.Error.GError;
      Image : Gtk.Image.Gtk_Image;
      Fallback : Gtk.Label.Gtk_Label;
      Max_Size : constant Glib.Gint := 320;
      procedure Show_Fallback is
      begin
         Gtk.Label.Gtk_New (Fallback, "[ image unavailable ]");
         Fallback.Set_Xalign (0.0);
         Fallback.Set_Name ("coyote-tool-image-fallback");
         Card.Pack_Start (Fallback, False, False, 0);
         Fallback.Show;
      end Show_Fallback;
   begin
      if Bytes'Length = 0 then
         Show_Fallback;
         return;
      end if;
      Coyote_Temp_Files.Create (FD, Path);
      if FD = GNAT.OS_Lib.Invalid_FD or else Length (Path) = 0 then
         Show_Fallback;
         return;
      end if;
      Written := GNAT.OS_Lib.Write (FD, Bytes'Address, Bytes'Length);
      GNAT.OS_Lib.Close (FD);
      FD := GNAT.OS_Lib.Invalid_FD;
      Gdk.Pixbuf.Gdk_New_From_File (Pixbuf, To_String (Path), Error);
      Coyote_Temp_Files.Delete (To_String (Path));
      if Pixbuf = Gdk.Pixbuf.Null_Pixbuf then
         Show_Fallback;
         return;
      end if;
      declare
         Width : constant Glib.Gint := Gdk.Pixbuf.Get_Width (Pixbuf);
         Height : constant Glib.Gint := Gdk.Pixbuf.Get_Height (Pixbuf);
         Scale : constant Long_Float :=
           Long_Float'Min (1.0, Long_Float (Max_Size) /
             Long_Float (Glib.Gint'Max (Width, Height)));
      begin
         Scaled := Gdk.Pixbuf.Scale_Simple
           (Pixbuf,
            Glib.Gint'Max (1, Glib.Gint (Long_Float (Width) * Scale)),
            Glib.Gint'Max (1, Glib.Gint (Long_Float (Height) * Scale)),
            Gdk.Pixbuf.Interp_Bilinear);
      end;
      Glib.Object.Unref (Glib.Object.GObject (Pixbuf));
      if Scaled = Gdk.Pixbuf.Null_Pixbuf then
         Show_Fallback;
         return;
      end if;
      Gtk.Image.Gtk_New (Image, Scaled);
      Glib.Object.Unref (Glib.Object.GObject (Scaled));
      Image.Set_Halign (Gtk.Widget.Align_Start);
      Card.Pack_Start (Image, False, False, 0);
      Image.Show;
      Thumbnail := Image;
   exception
      when others =>
         if FD /= GNAT.OS_Lib.Invalid_FD then
            GNAT.OS_Lib.Close (FD);
         end if;
         Coyote_Temp_Files.Delete (To_String (Path));
         Show_Fallback;
   end Add_Tool_Thumbnail;

   procedure Pack_Response_Block
     (Parent : not null access Gtk.Box.Gtk_Box_Record'Class;
      Child  : not null access Gtk.Widget.Gtk_Widget_Record'Class)
   is
   begin
      Parent.Pack_Start
        (Child,
         Expand  => False,
         Fill    => True,
         Padding => Response_Block_Padding);
   end Pack_Response_Block;

   function Has_Non_Whitespace (Text : String) return Boolean is
   begin
      for Character_Value of Text loop
         case Character_Value is
            when ' '
               | ASCII.HT
               | ASCII.LF
               | ASCII.CR
               | ASCII.FF =>
               null;
            when others =>
               return True;
         end case;
      end loop;
      return False;
   end Has_Non_Whitespace;

   type Detail_Context is record
      Stack        : Instance_Access;
      Detail_Index : Positive;
      Binding      : Natural;
   end record;

   package Detail_Callback is new Gtk.Handlers.User_Callback
     (Gtk.Button.Gtk_Button_Record, Detail_Context);

   type Fork_Context is record
      Handler : Coyote_GUI.Conversation_Stack.Fork_Handler;
      UUID    : Unbounded_String;
      Turn_N  : Positive;
      Step_N  : Natural;
   end record;

   package Fork_Callback is new Gtk.Handlers.User_Callback
     (Gtk.Button.Gtk_Button_Record, Fork_Context);

   procedure On_Detail_Clicked
     (Button : access Gtk.Button.Gtk_Button_Record'Class;
      Data   : Detail_Context);

   type Tool_Action_Context is record
      Stack   : Instance_Access;
      Tool_Id : Unbounded_String;
   end record;

   package Tool_Action_Callback is new Gtk.Handlers.User_Callback
     (Gtk.Button.Gtk_Button_Record, Tool_Action_Context);

   procedure On_Tool_Abort_Clicked
     (Button : access Gtk.Button.Gtk_Button_Record'Class;
      Data   : Tool_Action_Context);

   procedure On_Tool_Abort_Message_Clicked
     (Button : access Gtk.Button.Gtk_Button_Record'Class;
      Data   : Tool_Action_Context);

   procedure On_Fork_Clicked
     (Button : access Gtk.Button.Gtk_Button_Record'Class; Data : Fork_Context);

   procedure Refresh_Search (C : in out Instance);

   procedure On_Fork_Clicked
     (Button : access Gtk.Button.Gtk_Button_Record'Class; Data : Fork_Context)
   is
      pragma Unreferenced (Button);
   begin
      if Data.Handler /= null then
         Data.Handler.all (To_String (Data.UUID), Data.Turn_N, Data.Step_N);
      end if;
   end On_Fork_Clicked;

   procedure Log (C : Instance; Text : String) is
   begin
      if C.Debug_Logging then
         Ada.Text_IO.Put_Line
           (Ada.Text_IO.Standard_Error, "[conversation-stack] " & Text);
      end if;
   end Log;

   procedure Append_Buffer
     (Buffer : not null access Gtk.Text_Buffer.Gtk_Text_Buffer_Record'Class;
      Text   : String)
   renames Coyote_GUI.Text_Safety.Append;

   function Finish_Stream
     (Decoder : in out Coyote_GUI.Text_Safety.Stream) return String
   is
      Tail : Unbounded_String;
   begin
      Coyote_GUI.Text_Safety.Flush (Decoder, Tail);
      return To_String (Tail);
   end Finish_Stream;

   procedure Add_Text_Element
     (C              : in out Instance;
      Parent         :        not null access Gtk.Box.Gtk_Box_Record'Class;
      Caption        :        String;
      Text           :        String;
      Buffer         :    out Gtk.Text_Buffer.Gtk_Text_Buffer;
      View           :    out Gtk.Text_View.Gtk_Text_View;
      Response_Block :        Boolean := False);

   procedure Add_Response_Table
     (C      : in out Instance;
      Parent :        not null access Gtk.Box.Gtk_Box_Record'Class;
      Table  :        Coyote_Renderer.Tables.Table_Block);

   procedure Apply_Response_Style
     (Widget : not null access Gtk.Widget.Gtk_Widget_Record'Class)
   is
      use Gtk.Css_Provider;
      use Gtk.Style_Context;
      use Gtk.Style_Provider;
      CSS       : constant String :=
        ".coyote-response-content { background-color: @theme_base_color; "
        & "color: @theme_text_color; }";
      Provider  : Gtk_Css_Provider;
      CSS_Error : aliased Glib.Error.GError;
      Ignored   : Boolean;
      pragma Unreferenced (Ignored);
   begin
      Gtk_New (Provider);
      Ignored := Provider.Load_From_Data (CSS, CSS_Error'Access);
      Get_Style_Context (Widget).Add_Class ("coyote-response-content");
      Get_Style_Context (Widget).Add_Provider
        (Implements_Gtk_Style_Provider.To_Interface (Provider),
         Guint (Priority_Application));
   end Apply_Response_Style;

   procedure Add_Response_Text
     (C      : in out Instance;
      Parent :        not null access Gtk.Box.Gtk_Box_Record'Class;
      Text   :        String)
   is
      Buffer : Gtk.Text_Buffer.Gtk_Text_Buffer;
      View   : Gtk.Text_View.Gtk_Text_View;
      Rendered : constant Coyote_Renderer.Markup.Render_Result :=
        Coyote_Renderer.Markup.Render (Text);
   begin
      if Text'Length = 0 then
         return;
      end if;
      Add_Text_Element
        (C, Parent, "", Text, Buffer, View, Response_Block => True);
      Apply_Response_Style (View);
      if C.Render_Markdown then
         Coyote_GUI.Rich_Text.Insert
           (View, Rendered, To_String (C.Source_Directory),
            C.Images_Remaining, Clear => True, Math_Scale => C.Math_Scale,
            On_Add_Image => C.Response_Image_Handler,
            Binding => C.Canvas_Image_Binding);
      end if;
      C.Active_Text := Buffer;
      C.Active_View := View;
   end Add_Response_Text;

   procedure Add_Response_Table
     (C      : in out Instance;
      Parent :        not null access Gtk.Box.Gtk_Box_Record'Class;
      Table  :        Coyote_Renderer.Tables.Table_Block)
   is
      Grid   : Gtk.Grid.Gtk_Grid;
      Scroll : Gtk.Scrolled_Window.Gtk_Scrolled_Window;
   begin
      Response_Table.Gtk_New (Scroll, Grid);
      Apply_Response_Style (Grid);

      if not Table.Rows.Is_Empty then
         for Row_Index in Table.Rows.First_Index .. Table.Rows.Last_Index loop
            declare
               Row : constant Coyote_Renderer.Tables.Table_Row :=
                 Table.Rows (Row_Index);
            begin
               if not Row.Cells.Is_Empty then
                  for Column_Index in
                    Row.Cells.First_Index .. Row.Cells.Last_Index
                  loop
                     declare
                        Cell      : Gtk.Label.Gtk_Label;
                        Text      : constant String :=
                          To_String (Row.Cells (Column_Index).Text);
                        Alignment :
                          constant Coyote_Renderer.Tables.Table_Alignment :=
                          (if
                             Column_Index <= Natural (Table.Alignments.Length)
                           then
                             Table.Alignments (Column_Index)
                           else Coyote_Renderer.Tables.Unspecified);
                     begin
                        Response_Table.Gtk_New_Cell (Cell);
                        if Length (C.Response_Font) > 0 then
                           declare
                              Font_Description :
                                Pango.Font.Pango_Font_Description :=
                                Pango.Font.From_String
                                  (To_String (C.Response_Font));
                           begin
                              Cell.Modify_Font (Font_Description);
                              Pango.Font.Free (Font_Description);
                           end;
                        end if;
                        if Row.Is_Header then
                           Cell.Set_Markup
                             ("<b>" & Coyote_Renderer.Markup.Xml_Escape (Text)
                              & "</b>");
                        else
                           Cell.Set_Text (Text);
                        end if;
                        case Alignment is
                           when Coyote_Renderer.Tables.Left
                              | Coyote_Renderer.Tables.Unspecified =>
                              Cell.Set_Xalign (0.0);
                           when Coyote_Renderer.Tables.Center =>
                              Cell.Set_Xalign (0.5);
                           when Coyote_Renderer.Tables.Right =>
                              Cell.Set_Xalign (1.0);
                        end case;
                        Grid.Attach
                          (Cell,
                           Glib.Gint (Column_Index - 1),
                           Glib.Gint (Row_Index - 1));
                        C.Table_Cells.Append (Cell);
                     end;
                  end loop;
               end if;
            end;
         end loop;
      end if;
      Pack_Response_Block (Parent, Scroll);
      C.Table_Grids.Append (Grid);
   end Add_Response_Table;

   procedure Add_Response_Math
     (C      : in out Instance;
      Parent :        not null access Gtk.Box.Gtk_Box_Record'Class;
      Block  :        Coyote_Renderer.Math.Display_Math_Block)
   is
      Element : constant Coyote_GUI.Math_Element.Instance_Access :=
        Coyote_GUI.Math_Element.New_Element
          (To_String (Block.LaTeX), To_String (Block.Source), C.Math_Scale);
   begin
      if Element = null then
         Add_Response_Text (C, Parent, To_String (Block.Source));
         return;
      end if;
      Pack_Response_Block
        (Parent, Coyote_GUI.Math_Element.Widget (Element.all));
      C.Math_Elements.Append (Element);
   end Add_Response_Math;
   procedure Build_Response_Elements (C : in out Instance; Full_Text : String)
   is
      Table_Extraction : constant Coyote_Renderer.Tables.Extraction_Result :=
        Coyote_Renderer.Tables.Extract_Tables (Full_Text);
      Math_Extraction  : constant Coyote_Renderer.Math.Extraction_Result :=
        Coyote_Renderer.Math.Extract_Display_Math
          (To_String (Table_Extraction.Masked_Text));
      Masked : constant String := To_String (Math_Extraction.Masked_Text);
      Cursor : Positive := (if Masked'Length > 0 then Masked'First else 1);
      Table_Index      : Natural := 1;
      Math_Index       : Natural := 1;
      Table_Token      : Unbounded_String;
      Math_Token       : Unbounded_String;
      Table_Position   : Natural := 0;
      Math_Position    : Natural := 0;

      procedure Add_Response_Text_If_Content (Text : String) is
      begin
         if Has_Non_Whitespace (Text) then
            Add_Response_Text (C, C.Response_Box, Text);
         end if;
      end Add_Response_Text_If_Content;
   begin
      if
        (Table_Extraction.Blocks.Is_Empty
         and then Math_Extraction.Blocks.Is_Empty)
        or else C.Response_Section = null
      then
         return;
      end if;

      Gtk.Box.Gtk_New_Vbox
        (C.Response_Box,
         Homogeneous => False,
         Spacing     => Response_Box_Spacing);
      C.Response_Box.Set_Name ("coyote-response-rendered");
      C.Response_Section.Pack_Start
        (C.Response_Box, Expand => False, Fill => True, Padding => 2);

      while Table_Index <= Natural (Table_Extraction.Blocks.Length)
        or else Math_Index <= Natural (Math_Extraction.Blocks.Length)
      loop
         Table_Token := Null_Unbounded_String;
         Math_Token  := Null_Unbounded_String;
         if Table_Index <= Natural (Table_Extraction.Blocks.Length) then
            Table_Token := Table_Extraction.Blocks (Table_Index).Placeholder;
            Table_Position :=
              Ada.Strings.Fixed.Index
                (Masked, To_String (Table_Token), Cursor);
         else
            Table_Position := 0;
         end if;
         if Math_Index <= Natural (Math_Extraction.Blocks.Length) then
            Math_Token :=
              Math_Extraction.Blocks (Math_Index).Placeholder;
            Math_Position :=
              Ada.Strings.Fixed.Index (Masked, To_String (Math_Token), Cursor);
         else
            Math_Position := 0;
         end if;

         exit when Table_Position = 0 and then Math_Position = 0;
         if Math_Position = 0
           or else (Table_Position > 0 and then Table_Position < Math_Position)
         then
            if Table_Position > Cursor then
               Add_Response_Text_If_Content
                 (Masked (Cursor .. Table_Position - 1));
            end if;
            Add_Response_Table
              (C, C.Response_Box, Table_Extraction.Blocks (Table_Index));
            Cursor      := Table_Position + Length (Table_Token);
            Table_Index := Table_Index + 1;
         else
            if Math_Position > Cursor then
               Add_Response_Text_If_Content
                 (Masked (Cursor .. Math_Position - 1));
            end if;
            Add_Response_Math
              (C, C.Response_Box, Math_Extraction.Blocks (Math_Index));
            Cursor     := Math_Position + Length (Math_Token);
            Math_Index := Math_Index + 1;
         end if;
      end loop;

      if Masked'Length > 0 and then Cursor <= Masked'Last then
         Add_Response_Text_If_Content (Masked (Cursor .. Masked'Last));
      end if;
      C.Response_Box.Show_All;
   end Build_Response_Elements;

   procedure Replace_Streamed_Text
     (C : in out Instance; Full_Text : String; Has_Display_Math : out Boolean)
   is
      Start_Iter : Gtk.Text_Iter.Gtk_Text_Iter;
      End_Iter   : Gtk.Text_Iter.Gtk_Text_Iter;
      Rendered   : Coyote_Renderer.Markup.Render_Result;
   begin
      Has_Display_Math := False;
      if C.Active_Text = null or else C.Stream_Mark = null then
         return;
      end if;
      declare
         Table_Extraction :
           constant Coyote_Renderer.Tables.Extraction_Result :=
           Coyote_Renderer.Tables.Extract_Tables (Full_Text);
      begin
         if not Table_Extraction.Blocks.Is_Empty then
            return;
         end if;
      end;
      declare
         Extraction : constant Coyote_Renderer.Math.Extraction_Result :=
           Coyote_Renderer.Math.Extract_Display_Math (Full_Text);
      begin
         if not Extraction.Blocks.Is_Empty then
            Has_Display_Math := True;
            return;
         end if;
      end;
      Rendered := Coyote_Renderer.Markup.Render (Full_Text);
      C.Active_Text.Get_Iter_At_Mark (Start_Iter, C.Stream_Mark);
      C.Active_Text.Get_End_Iter (End_Iter);
      C.Active_Text.Delete (Start_Iter, End_Iter);
      C.Active_Text.Get_Iter_At_Mark (Start_Iter, C.Stream_Mark);
      Coyote_GUI.Rich_Text.Insert
        (C.Active_View, Rendered, To_String (C.Source_Directory),
         C.Images_Remaining, Math_Scale => C.Math_Scale,
         On_Add_Image => C.Response_Image_Handler,
         Binding => C.Canvas_Image_Binding);
   end Replace_Streamed_Text;

   procedure Configure_Text_View
     (View : not null access Gtk.Text_View.Gtk_Text_View_Record'Class)
   renames Coyote_GUI.Text_Safety.Configure;

   --  Append sites show only the subtree they build (Show_All on the new
   --  widgets, which honors no-show-all children and preserves the PCR-091
   --  visibility contract). A recursive Show_All of the whole conversation
   --  per append made long sessions and replays quadratic in widget count.

   function Tool_Status_Text
     (Status  : Coyote_GUI.Tool_Status;
      Result  : String;
      Running : Boolean)
      return String
   is
      Detail : constant String :=
        Sanitize_UTF8
          ((if
              Result'Length > 80
            then
              Result (Result'First .. Result'First + 79)
            else Result));
      Text   : Unbounded_String;
   begin
      if Running or else Status = Coyote_GUI.Running then
         return "Running";
      elsif Status = Coyote_GUI.Queued then
         return "Queued";
      end if;
      case Status is
         when Coyote_GUI.Queued
            | Coyote_GUI.Running =>
            return "Running";
         when Coyote_GUI.Success =>
            return "Completed";
         when Coyote_GUI.Error =>
            Text := To_Unbounded_String ("Error");
            if Detail'Length > 0 then
               Append (Text, " - " & Detail);
            end if;
            return To_String (Text);
         when Coyote_GUI.Timed_Out =>
            Text := To_Unbounded_String ("Timed out");
            if Detail'Length > 0 then
               Append (Text, " - " & Detail);
            end if;
            return To_String (Text);
         when Coyote_GUI.Cancelled =>
            return "Cancelled";
      end case;
   end Tool_Status_Text;

   function Compact_Tool_Value (Value : String) return String is
   begin
      if Value'Length > 80 then
         return
           Sanitize_UTF8 (Value (Value'First .. Value'First + 76) & UC_ELLIP);
      end if;
      return Sanitize_UTF8 (Value);
   end Compact_Tool_Value;

   function Format_Tool_Summary
     (Name    : String;
      Args    : String;
      Status  : Coyote_GUI.Tool_Status;
      Result  : String;
      Running : Boolean)
      return String
   is
      use type GNATCOLL.JSON.JSON_Value_Type;
      Parsed : constant GNATCOLL.JSON.Read_Result := GNATCOLL.JSON.Read (Args);
      Args_Val : constant GNATCOLL.JSON.JSON_Value  :=
        (if Parsed.Success then Parsed.Value else GNATCOLL.JSON.JSON_Null);
      Summary  : Unbounded_String;
   begin
      Append (Summary, Name);
      if Args_Val.Kind = GNATCOLL.JSON.JSON_Object_Type then
         declare
            procedure Add_Argument
              (Field_Name  : GNATCOLL.JSON.UTF8_String;
               Field_Value : GNATCOLL.JSON.JSON_Value)
            is
            begin
               if not Is_Hidden_Tool_Argument (Field_Name, Field_Value) then
                  Append
                    (Summary,
                     ASCII.LF & String (Field_Name) & ": "
                     & Compact_Tool_Value (JSON_Scalar_Image (Field_Value)));
               end if;
            end Add_Argument;
         begin
            Args_Val.Map_JSON_Object (Add_Argument'Access);
         end;
      end if;
      Append
        (Summary,
         ASCII.LF & "Status: " & Tool_Status_Text (Status, Result, Running));
      return To_String (Summary);
   end Format_Tool_Summary;

   procedure Finalize_Active_Step (C : in out Instance) is
   begin
      End_Thinking (C);
      C.Step_Frame     := null;
      C.Step_Box       := null;
      C.Tool_Flow      := null;
      C.Step_Open      := False;
      C.Footer_Pending := False;
      pragma Assert (not C.Text_Open);
      C.Thinking_Open  := False;
   end Finalize_Active_Step;

   procedure Ensure_Active_Step (C : in out Instance) is
   begin
      if C.Footer_Pending then
         Finalize_Active_Step (C);
      end if;
      if not C.Step_Open then
         C.Step_Number := C.Step_Number + 1;
         Gtk.Frame.Gtk_New
           (C.Step_Frame, "Step " & Natural_Image (C.Step_Number));
         C.Step_Frame.Set_Shadow_Type (Gtk.Enums.Shadow_In);
         Gtk.Box.Gtk_New_Vbox (C.Step_Box, Homogeneous => False, Spacing => 3);
         C.Step_Box.Set_Border_Width (6);
         C.Step_Frame.Add (C.Step_Box);
         C.Exchange.Pack_Start
           (C.Step_Frame, Expand => False, Fill => True, Padding => 4);
         C.Step_Frames.Append (C.Step_Frame);
         C.Step_Open := True;
         C.Step_Frame.Show_All;
         Log (C, "began step frame");
      end if;
   end Ensure_Active_Step;

   procedure Add_Text_Element
     (C              : in out Instance;
      Parent         :        not null access Gtk.Box.Gtk_Box_Record'Class;
      Caption        :        String;
      Text           :        String;
      Buffer         :    out Gtk.Text_Buffer.Gtk_Text_Buffer;
      View           :    out Gtk.Text_View.Gtk_Text_View;
      Response_Block :        Boolean := False)
   is
      Section : Gtk.Box.Gtk_Box;
      Label   : Gtk.Label.Gtk_Label;
   begin
      Gtk.Box.Gtk_New_Vbox (Section, Homogeneous => False, Spacing => 2);
      Gtk.Label.Gtk_New (Label, Caption);
      Label.Set_Xalign (0.0);
      Label.Set_Selectable (True);
      Section.Pack_Start (Label, Expand => False, Fill => False, Padding => 2);
      Gtk.Text_Buffer.Gtk_New (Buffer);
      Coyote_GUI.Transcript_Text_View.Gtk_New (View, Buffer);
      Configure_Text_View (View);
      Coyote_GUI.Markdown_Links.Connect (View);
      if Length (C.Response_Font) > 0 then
         declare
            Font_Description : Pango.Font.Pango_Font_Description :=
              Pango.Font.From_String (To_String (C.Response_Font));
         begin
            View.Modify_Font (Font_Description);
            Pango.Font.Free (Font_Description);
         end;
      end if;
      if Caption = "Response" then
         View.Set_Name ("coyote-response-stream");
      end if;
      if Text'Length > 0 then
         Coyote_GUI.Text_Safety.Set_Text (Buffer, Text);
      end if;
      Section.Pack_Start (View, Expand => False, Fill => True, Padding => 2);
      if Response_Block then
         Pack_Response_Block (Parent, Section);
      else
         Parent.Pack_Start
           (Section, Expand => False, Fill => True, Padding => 4);
      end if;
      if Caption = "Response" then
         C.Response_Section := Section;
         Apply_Response_Style (View);
      end if;
      C.Text_Views.Append (View);
      declare
         Search_Tag : constant Gtk.Text_Tag.Gtk_Text_Tag :=
           Buffer.Create_Tag;
      begin
         Set_Property
           (Search_Tag,
            Gtk.Text_Tag.Background_Property,
            "#fff2a8");
         Set_Property
           (Search_Tag,
            Gtk.Text_Tag.Background_Full_Height_Property,
            True);
         C.Search_Tags.Append (Search_Tag);
      end;
      Section.Show_All;
   end Add_Text_Element;

   procedure Create
     (C           : in out Instance;
      Main_Window :        not null access Gtk.Window.Gtk_Window_Record'Class)
   is
   begin
      if C.Scroll /= null then
         return;
      end if;
      Current_Stack := C'Unchecked_Access;
      C.Main_Window := Gtk.Window.Gtk_Window (Main_Window);
      Gtk.Scrolled_Window.Gtk_New (C.Scroll);
      C.Scroll.Set_Policy (Gtk.Enums.Policy_Never, Gtk.Enums.Policy_Automatic);
      Gtk.Box.Gtk_New_Vbox (C.Host, Homogeneous => False, Spacing => 6);
      C.Scroll.Add (C.Host);
      Tool_Destroy_Callback.Connect
        (C.Scroll, Gtk.Widget.Signal_Destroy, On_Stack_Widget_Destroy'Access,
         C'Unchecked_Access);
      Log (C, "created outer scroll host");
   end Create;

   procedure On_Detail_Clicked
     (Button : access Gtk.Button.Gtk_Button_Record'Class;
      Data   : Detail_Context)
   is
      pragma Unreferenced (Button);
   begin
      if Data.Stack /= null and then Data.Stack.Main_Window /= null
        and then Data.Detail_Index <= Data.Stack.Tool_Details.Last_Index
      then
         Coyote_GUI.Tool_Detail_Window.Show
           (Data.Stack.Tool_Details.Element (Data.Detail_Index),
            Data.Stack.Main_Window.all'Access,
            Data.Stack.Tool_Image_Handler, Data.Binding);
      end if;
   end On_Detail_Clicked;

   type Tool_Image_Context is record
      Detail   : Detail_Context;
      Feedback : Gtk.Label.Gtk_Label;
   end record;

   package Tool_Image_Callback is new Gtk.Handlers.User_Callback
     (Gtk.Button.Gtk_Button_Record, Tool_Image_Context);

   procedure On_Tool_Image_Clicked
     (Button : access Gtk.Button.Gtk_Button_Record'Class;
      Data   : Tool_Image_Context)
   is
      pragma Unreferenced (Button);
      C : constant Instance_Access := Data.Detail.Stack;
   begin
      if C = null or else C.Main_Window = null
        or else C.Tool_Image_Handler = null
        or else Data.Detail.Detail_Index > C.Tool_Details.Last_Index
      then
         return;
      end if;
      declare
         Info : constant Tool_Detail_Vectors.Constant_Reference_Type :=
           C.Tool_Details.Constant_Reference (Data.Detail.Detail_Index);
      begin
         if C.Tool_Image_Handler.all
           (C.Main_Window, Data.Detail.Binding, Info.Result_Text,
            To_String (Info.Media_Type))
         then
            Data.Feedback.Hide;
         else
            Data.Feedback.Set_Text
              ("This result cannot be added to the current Canvas.");
            Data.Feedback.Show;
         end if;
      end;
   exception
      when others =>
         Data.Feedback.Set_Text ("Could not add the result to Canvas.");
         Data.Feedback.Show;
   end On_Tool_Image_Clicked;

   procedure Add_Tool_Image_Action
     (C : in out Instance; Tool_Value : Tool_Entry)
   is
      Button   : Gtk.Button.Gtk_Button;
      Feedback : Gtk.Label.Gtk_Label;
   begin
      Gtk.Button.Gtk_New (Button, "Add to Canvas");
      Button.Set_Name ("coyote-tool-add-to-canvas");
      Button.Set_Halign (Gtk.Widget.Align_Start);
      Button.Set_Tooltip_Text ("Add the full-size image as a Canvas Original");
      Gtk.Label.Gtk_New (Feedback, "");
      Feedback.Set_Name ("coyote-tool-canvas-feedback");
      Feedback.Set_Xalign (0.0);
      Feedback.Set_Line_Wrap (True);
      Feedback.Set_Line_Wrap_Mode (Pango.Enums.Pango_Wrap_Word_Char);
      Feedback.Set_No_Show_All (True);
      Tool_Image_Callback.Connect
        (Button, Gtk.Button.Signal_Clicked, On_Tool_Image_Clicked'Access,
         (Detail => (Stack        => C'Unchecked_Access,
                     Detail_Index => Tool_Value.Detail_Index,
                     Binding      => Tool_Value.Canvas_Binding),
          Feedback => Feedback));
      Tool_Value.Card_Box.Pack_Start (Button, False, False, 0);
      Tool_Value.Card_Box.Pack_Start (Feedback, False, False, 0);
      Protect_Action_Button (Button);
      Button.Show;
   end Add_Tool_Image_Action;

   procedure On_Tool_Abort_Clicked
     (Button : access Gtk.Button.Gtk_Button_Record'Class;
      Data   : Tool_Action_Context)
   is
      pragma Unreferenced (Button);
   begin
      if Data.Stack /= null and then Data.Stack.Tool_Action_Handler /= null
      then
         Data.Stack.Selected_Tool := Data.Tool_Id;
         Data.Stack.Tool_Action_Handler.all
           (To_String (Data.Tool_Id), Coyote_GUI.Abort_Tool, "");
      end if;
   end On_Tool_Abort_Clicked;

   procedure On_Tool_Abort_Message_Clicked
     (Button : access Gtk.Button.Gtk_Button_Record'Class;
      Data   : Tool_Action_Context)
   is
      pragma Unreferenced (Button);
   begin
      if Data.Stack /= null and then Data.Stack.Tool_Action_Handler /= null
      then
         Data.Stack.Selected_Tool := Data.Tool_Id;
         Data.Stack.Tool_Action_Handler.all
           (To_String (Data.Tool_Id),
            Coyote_GUI.Abort_With_Message,
            "__PROMPT__");
      end if;
   end On_Tool_Abort_Message_Clicked;

   function Widget
     (C : Instance) return Gtk.Scrolled_Window.Gtk_Scrolled_Window
   is
   begin
      return C.Scroll;
   end Widget;

   procedure Set_Fork_Handler (C : in out Instance; Handler : Fork_Handler) is
   begin
      C.Fork_Callback := Handler;
   end Set_Fork_Handler;

   procedure Set_Tool_Image_Handler
     (C : in out Instance; Handler : Tool_Detail_Window.Image_Handler;
      Binding : Natural) is
   begin
      C.Tool_Image_Handler := Handler;
      C.Canvas_Image_Binding := Binding;
   end Set_Tool_Image_Handler;

   procedure Set_Response_Image_Handler
     (C : in out Instance; Handler : Rich_Text.Image_Handler) is
   begin
      C.Response_Image_Handler := Handler;
   end Set_Response_Image_Handler;

   procedure Set_Response_Capture_Handler
     (C : in out Instance; Handler : Response_Capture_Handler) is
   begin
      C.On_Response_Capture := Handler;
   end Set_Response_Capture_Handler;

   procedure Set_Tool_Action_Handler
     (C : in out Instance; Handler : Coyote_GUI.Tool_Action_Handler)
   is
   begin
      C.Tool_Action_Handler := Handler;
   end Set_Tool_Action_Handler;

   function Selected_Tool_Id (C : Instance) return String is
   begin
      return To_String (C.Selected_Tool);
   end Selected_Tool_Id;

   --  Delete Stream_Mark from Active_Text when both are live and clear its
   --  reference otherwise.
   procedure Delete_Stream_Mark (C : in out Instance);

   procedure On_Stack_Widget_Destroy
     (Widget : access Gtk.Widget.Gtk_Widget_Record'Class;
      C : Instance_Access)
   is
      pragma Unreferenced (Widget);
   begin
      if C /= null then
         End_Press (C.all);
         Cancel_Capture (C.all);
         Stop_Tool_Timer (C.all);
         if C.Footer_Style /= null then
            C.Footer_Style.Unref;
            C.Footer_Style := null;
         end if;
      end if;
      if Current_Stack = C then
         Current_Stack := null;
      end if;
   exception
      when others =>
         null;
   end On_Stack_Widget_Destroy;

   procedure Clear (C : in out Instance) is
   begin
      End_Press (C);
      Cancel_Capture (C);
      C.Response_Blocks.Clear;
      C.First_Response_Section := null;
      Stop_Tool_Timer (C);
      if C.Main_Window /= null then
         C.Main_Window.Set_Focus (null);
      end if;
      C.Selected_Tool := Null_Unbounded_String;
      Delete_Stream_Mark (C);
      if not C.Math_Elements.Is_Empty then
         for Math_Index in
           C.Math_Elements.First_Index .. C.Math_Elements.Last_Index
         loop
            Coyote_GUI.Math_Element.Detach (C.Math_Elements (Math_Index).all);
         end loop;
      end if;
      if not C.Text_Views.Is_Empty then
         for View_Index in C.Text_Views.First_Index .. C.Text_Views.Last_Index
         loop
            C.Text_Views.Element (View_Index).Destroy;
         end loop;
      end if;
      if not C.Exchanges.Is_Empty then
         for Exchange_Index in reverse
           C.Exchanges.First_Index .. C.Exchanges.Last_Index
         loop
            C.Host.Remove (C.Exchanges (Exchange_Index));
         end loop;
      end if;
      C.Exchanges.Clear;
      C.Step_Frames.Clear;
      C.Tools.Clear;
      C.Tool_Details.Clear;
      if not C.Math_Elements.Is_Empty then
         for Math_Index in
           C.Math_Elements.First_Index .. C.Math_Elements.Last_Index
         loop
            Coyote_GUI.Math_Element.Free (C.Math_Elements (Math_Index));
         end loop;
      end if;
      C.Math_Elements.Clear;
      C.Table_Grids.Clear;
      C.Table_Cells.Clear;
      C.Text_Views.Clear;
      C.Search_Tags.Clear;
      C.Search_Matches.Clear;
      C.Search_Query     := Null_Unbounded_String;
      C.Search_Index     := 0;
      C.Exchange         := null;
      C.Step_Frame       := null;
      C.Step_Box         := null;
      C.Tool_Flow        := null;
      C.Active_Text      := null;
      C.Active_View      := null;
      C.Response_Section := null;
      C.Response_Box     := null;
      C.Math_Scale       := 1.0;
      C.Stream_Buf       := Null_Unbounded_String;
      Coyote_GUI.Text_Safety.Reset (C.Response_Decoder);
      Coyote_GUI.Text_Safety.Reset (C.Thinking_Decoder);
      C.Thinking         := null;
      C.Thinking_View    := null;
      C.Has_Exchange     := False;
      C.Step_Open        := False;
      C.Footer_Pending   := False;
      C.Step_Number      := 0;
      C.Text_Open        := False;
      C.Thinking_Open    := False;
      C.Completed        := False;
      C.Last_Status      := Coyote_GUI.Completed;
      C.Footer_Separator := null;
      C.Footer_Heading   := null;
      C.Footer_Label     := null;
      C.Footer_Fields    := null;
      Log (C, "cleared stack and invalidated callbacks");
   end Clear;

   procedure Begin_Request
     (C : in out Instance; Text : String; Kind : Coyote_GUI.Request_Kind)
   is
      Caption : constant String :=
        (if Kind = Coyote_GUI.Steer then "Steer" else "Request");
   begin
      Stop_Tool_Timer (C);
      Create (C, C.Main_Window.all'Access);
      End_Thinking (C);
      End_Response (C);
      Gtk.Box.Gtk_New_Vbox (C.Exchange, Homogeneous => False, Spacing => 3);
      C.Host.Pack_Start
        (C.Exchange, Expand => False, Fill => True, Padding => 4);
      C.Exchanges.Append (C.Exchange);
      C.Exchange.Show;
      C.Step_Frames.Clear;
      C.Tools.Clear;
      C.Response_Box := null;
      Add_Text_Element
        (C, C.Exchange, Caption, Text, C.Active_Text, C.Active_View);
      C.Has_Exchange   := True;
      C.Step_Open      := False;
      C.Footer_Pending := False;
      C.Step_Number    := 0;
      C.Text_Open      := False;
      C.Thinking_Open  := False;
      C.Completed      := False;
      C.Last_Status    := Coyote_GUI.Completed;
      Log (C, "began exchange");
   end Begin_Request;

   procedure Append_Text (C : in out Instance; Text : String) is
      Decoded : Unbounded_String;
   begin
      if not C.Has_Exchange then
         Begin_Request (C, "", Coyote_GUI.Prompt);
      end if;
      Ensure_Active_Step (C);
      if not C.Text_Open then
         Add_Text_Element
           (C, C.Step_Box, "Response", "", C.Active_Text, C.Active_View);
         if C.First_Response_Section = null then
            C.First_Response_Section := C.Response_Section;
            C.Response_Binding := C.Canvas_Image_Binding;
         end if;
         C.Text_Open  := True;
         C.Stream_Buf := Null_Unbounded_String;
         Coyote_GUI.Text_Safety.Reset (C.Response_Decoder);
         declare
            Iter : Gtk.Text_Iter.Gtk_Text_Iter;
         begin
            C.Active_Text.Get_End_Iter (Iter);
            C.Stream_Mark :=
              C.Active_Text.Create_Mark ("", Iter, Left_Gravity => True);
         end;
      end if;
      Coyote_GUI.Text_Safety.Feed (C.Response_Decoder, Text, Decoded);
      Append (C.Stream_Buf, Decoded);
      Append_Buffer (C.Active_Text, To_String (Decoded));
      if Length (C.Search_Query) > 0 then
         Refresh_Search (C);
      end if;
   end Append_Text;

   --  Delete Stream_Mark from Active_Text when both are live and clear its
   --  reference otherwise.
   procedure Delete_Stream_Mark (C : in out Instance) is
   begin
      if C.Stream_Mark /= null then
         if C.Active_Text /= null then
            C.Active_Text.Delete_Mark (C.Stream_Mark);
         end if;
         C.Stream_Mark := null;
      end if;
   end Delete_Stream_Mark;

   procedure End_Text_Block (C : in out Instance) is
      Tail : constant String := Finish_Stream (C.Response_Decoder);
      Full_Text : constant String := To_String (C.Stream_Buf) & Tail;
      Has_Display_Math  : Boolean         := False;
      Has_Native_Blocks : Boolean         := False;
   begin
      if C.Text_Open then
         Append_Buffer (C.Active_Text, Tail);
         C.Response_Box := null;
         C.Images_Remaining := 16;
         if C.Render_Markdown then
            Replace_Streamed_Text (C, Full_Text, Has_Display_Math);
            Has_Native_Blocks :=
              Has_Display_Math
              or else not Coyote_Renderer.Tables.Extract_Tables (Full_Text)
                .Blocks
                .Is_Empty;
         end if;
         Append_Buffer (C.Active_Text, ASCII.LF & ASCII.LF);
         Delete_Stream_Mark (C);
         C.Stream_Buf  := Null_Unbounded_String;
         C.Text_Open   := False;
         if Has_Native_Blocks and then C.Response_Section /= null then
            Delete_Stream_Mark (C);
            declare
               Old_View  : constant Gtk.Text_View.Gtk_Text_View :=
                 C.Active_View;
               Old_Index : Text_View_Vectors.Extended_Index     :=
                 Text_View_Vectors.No_Index;
            begin
               if Old_View /= null then
                  Old_Index := C.Text_Views.Find_Index (Old_View);
                  if Old_Index /= Text_View_Vectors.No_Index then
                     C.Text_Views.Delete (Old_Index);
                     C.Search_Tags.Delete (Old_Index);
                  end if;
                  C.Response_Section.Remove (Old_View);
               end if;
               C.Active_Text := null;
               C.Active_View := null;
               Build_Response_Elements (C, Full_Text);
            end;
         end if;
         if C.On_Response_Capture /= null and then Has_Non_Whitespace (Full_Text)
         then
            C.Response_Blocks.Append
              (if C.Response_Box /= null then Gtk.Widget.Gtk_Widget (C.Response_Box)
               else Gtk.Widget.Gtk_Widget (C.Active_View));
         end if;
         if Length (C.Search_Query) > 0 then
            Refresh_Search (C);
         end if;
      end if;
   end End_Text_Block;

   type Capture_Action is record
      Stack   : Instance_Access;
      Binding : Natural;
      Blocks  : Response_Widgets.Vector;
   end record;

   package Capture_Callback is new Gtk.Handlers.User_Callback
     (Gtk.Button.Gtk_Button_Record, Capture_Action);

   function Descendant_Of
     (Child : Gtk.Widget.Gtk_Widget; Blocks : Response_Widgets.Vector)
      return Boolean is
     (for some Block of Blocks => Child = Block or else Child.Is_Ancestor (Block));

   function Pending_Inside (Widget : Gtk.Widget.Gtk_Widget) return Boolean is
      use Gtk.Widget.Widget_List;
      Children, Node : Glist;
      Pending : Boolean := False;
   begin
      if Widget.all in Gtk.Image.Gtk_Image_Record'Class then
         return Rich_Text.Is_Pending (Gtk.Image.Gtk_Image (Widget));
      end if;
      if Widget.all in Gtk.Text_View.Gtk_Text_View_Record'Class and then
        Rich_Text.Is_Pending (Gtk.Text_View.Gtk_Text_View (Widget))
      then
         return True;
      end if;
      if Widget.all in Gtk.Container.Gtk_Container_Record'Class then
         Children := Gtk.Container.Gtk_Container (Widget).Get_Children;
         Node := First (Children);
         while Node /= Null_List and then not Pending loop
            Pending := Pending_Inside (Get_Data (Node));
            Node := Next (Node);
         end loop;
         Free (Children);
      end if;
      return Pending;
   end Pending_Inside;

   function Record_Response (C : Instance_Access) return Boolean is
      function Create_Recording
        (Content : Cairo.Cairo_Content; Bounds : access Cairo.Cairo_Rectangle)
         return Cairo.Cairo_Surface
        with Import, Convention => C,
          External_Name => "cairo_recording_surface_create";
      Handler : constant Response_Capture_Handler := C.On_Response_Capture;
      Surface : Cairo.Cairo_Surface := Cairo.Null_Surface;
      Context : Cairo.Cairo_Context := Cairo.Null_Context;
      Bounds  : aliased Cairo.Cairo_Rectangle;
      Width, Height, Y, Scale : Gint := 0;
      Background : Gdk.RGBA.Gdk_RGBA;
      Found : Boolean;
      Hide_Selection : Gtk.Css_Provider.Gtk_Css_Provider;
      CSS_Error : aliased Glib.Error.GError;
      CSS_OK : Boolean;
      Provider : Gtk.Style_Provider.Gtk_Style_Provider;
      Styled : Response_Widgets.Vector;
      Restore_Tags : array (1 .. Natural (C.Search_Tags.Length)) of Boolean :=
        (others => False);
      Gap : constant := 4;
      Error : Unbounded_String;
      Overflowing_Grids : Table_Grid_Vectors.Vector;

      procedure Draw_At
        (Widget : not null access Gtk.Widget.Gtk_Widget_Record'Class;
         X, Top : Gint)
      is
      begin
         Cairo.Save (Context);
         Cairo.Translate (Context, Gdouble (X), Gdouble (Top));
         Cairo.Rectangle
           (Context, 0.0, 0.0, Gdouble (Widget.Get_Allocated_Width),
            Gdouble (Widget.Get_Allocated_Height));
         Cairo.Clip (Context);
         Widget.Draw (Context);
         Cairo.Restore (Context);
      end Draw_At;

      procedure Draw_Block (Block : Gtk.Widget.Gtk_Widget) is
         use Gtk.Widget.Widget_List;
         Children, Node : Glist;
      begin
         if not (for some Grid of Overflowing_Grids =>
                   Grid.Is_Ancestor (Block))
         then
            Draw_At (Block, 0, Y);
            return;
         end if;

         --  Draw children of the response box individually. Substituting the
         --  grid for its scroller avoids viewport clipping and scroll offset.
         Children := Gtk.Container.Gtk_Container (Block).Get_Children;
         Node := Children;
         while Node /= Null_List loop
            declare
               Child : constant Gtk.Widget.Gtk_Widget := Get_Data (Node);
               Paint : Gtk.Widget.Gtk_Widget := Child;
               X, Top : Gint;
               Located : Boolean;
            begin
               for Grid of Overflowing_Grids loop
                  if Response_Table.Overflowing_Wrapper (Grid) = Child then
                     Paint := Gtk.Widget.Gtk_Widget (Grid);
                     exit;
                  end if;
               end loop;
               Child.Translate_Coordinates (Block, 0, 0, X, Top, Located);
               if Located then
                  Draw_At (Paint, X, Y + Top);
               end if;
            end;
            Node := Next (Node);
         end loop;
         Free (Children);
      end Draw_Block;

      procedure Restore is
      begin
         for Widget of Styled loop
            Gtk.Style_Context.Get_Style_Context (Widget).Remove_Provider (Provider);
         end loop;
         Styled.Clear;
         for I in Restore_Tags'Range loop
            if Restore_Tags (I) then
               Set_Property
                 (C.Search_Tags (I), Gtk.Text_Tag.Background_Set_Property, True);
               Restore_Tags (I) := False;
            end if;
         end loop;
      end Restore;

      procedure Cleanup is
      begin
         Restore;
         if Context /= Cairo.Null_Context then
            Cairo.Destroy (Context);
            Context := Cairo.Null_Context;
         end if;
         if Surface /= Cairo.Null_Surface then
            Cairo.Surface.Destroy (Surface);
            Surface := Cairo.Null_Surface;
         end if;
         if Hide_Selection /= null then
            Hide_Selection.Unref;
            Hide_Selection := null;
         end if;
         C.Capture_Blocks.Clear;
         C.Capture_Timer := 0;
      end Cleanup;
   begin
      if Handler = null or else C.Capture_Binding /= C.Canvas_Image_Binding
        or else C.Capture_Blocks.Is_Empty
      then
         Cleanup;
         return False;
      elsif Ada.Real_Time.Clock >= C.Capture_Deadline then
         Error := To_Unbounded_String
           ("Response is still rendering. Try adding it again.");
      elsif (for some Block of C.Capture_Blocks => Pending_Inside (Block))
        or else (for some Element of C.Math_Elements =>
          Descendant_Of (Gtk.Widget.Gtk_Widget
                           (Coyote_GUI.Math_Element.Widget (Element.all)),
                         C.Capture_Blocks)
          and then Coyote_GUI.Math_Element.Is_Pending (Element.all))
      then
         C.Capture_Ready := False;
         return True;
      elsif not C.Capture_Ready then
         --  Let pending GTK allocation/validation finish after asset adoption.
         C.Capture_Ready := True;
         return True;
      else
         Scale := C.Main_Window.Get_Scale_Factor;
         for Block of C.Capture_Blocks loop
            if not Block.Get_Mapped or else Block.Get_Allocated_Width <= 0
              or else Block.Get_Allocated_Height <= 0
            then
               Error := To_Unbounded_String ("Response layout is unavailable.");
               exit;
            elsif Block.Get_Allocated_Height > Coyote_Canvas.Tiles.Max_Side - Height
            then
               Error := To_Unbounded_String ("Response exceeds Canvas image limits.");
               exit;
            end if;
            Width := Gint'Max (Width, Block.Get_Allocated_Width);
            Height := Height + Block.Get_Allocated_Height + Gap;
         end loop;
         Height := Height - Gap;
         if Length (Error) = 0 then
            for Grid of C.Table_Grids loop
               declare
                  Wrapper : constant Gtk.Widget.Gtk_Widget :=
                    Response_Table.Overflowing_Wrapper (Grid);
               begin
                  if Wrapper /= null
                    and then Descendant_Of (Wrapper, C.Capture_Blocks)
                  then
                     Overflowing_Grids.Append (Grid);
                     Width := Gint'Max (Width, Grid.Get_Allocated_Width);
                  end if;
               end;
            end loop;
         end if;
         if Length (Error) = 0 and then
           (Scale <= 0 or else Width > Coyote_Canvas.Tiles.Max_Side / Scale
            or else Height > Coyote_Canvas.Tiles.Max_Side / Scale
            or else Long_Long_Integer (Width) * Long_Long_Integer (Height) *
              Long_Long_Integer (Scale) ** 2 * 4 + 16 > 2 * 1_024 ** 3)
         then
            Error := To_Unbounded_String ("Response exceeds Canvas image limits.");
         end if;
      end if;

      if Length (Error) = 0 then
         Bounds := (0.0, 0.0, Gdouble (Width * Scale), Gdouble (Height * Scale));
         Surface := Create_Recording (Cairo.Cairo_Content_Color, Bounds'Access);
         Context := Cairo.Create (Surface);
         Gtk.Style_Context.Get_Style_Context
           (C.Capture_Blocks.First_Element).Lookup_Color
           ("theme_base_color", Background, Found);
         if Found then
            Cairo.Set_Source_Rgb (Context, Background.Red, Background.Green,
                                  Background.Blue);
         else
            Cairo.Set_Source_Rgb (Context, 1.0, 1.0, 1.0);
         end if;
         Cairo.Paint (Context);
         Cairo.Scale (Context, Gdouble (Scale), Gdouble (Scale));

         --  Change only painting, not the selection, clipboard, or search.
         Gtk.Css_Provider.Gtk_New (Hide_Selection);
         CSS_OK := Hide_Selection.Load_From_Data
           ("selection { background: transparent; color: inherit; " &
            "text-shadow: none; }", CSS_Error'Access);
         if not CSS_OK then
            if CSS_Error /= null then
               Glib.Error.Error_Free (CSS_Error);
            end if;
            raise Program_Error with "cannot suppress selection styling";
         end if;
         Provider := Gtk.Css_Provider.Implements_Gtk_Style_Provider.To_Interface
           (Hide_Selection);
         for I in C.Text_Views.First_Index .. C.Text_Views.Last_Index loop
            declare
               View : constant Gtk.Widget.Gtk_Widget :=
                 Gtk.Widget.Gtk_Widget (C.Text_Views.Element (I));
            begin
               if Descendant_Of (View, C.Capture_Blocks) then
                  if Get_Property (C.Search_Tags (I),
                                   Gtk.Text_Tag.Background_Set_Property)
                  then
                     Restore_Tags (I) := True;
                     Set_Property (C.Search_Tags (I),
                                   Gtk.Text_Tag.Background_Set_Property, False);
                  end if;
                  Styled.Append (View);
                  Gtk.Style_Context.Get_Style_Context (View).Add_Provider
                    (Provider, Guint (Gtk.Style_Provider.Priority_User + 1));
               end if;
            end;
         end loop;
         for Cell of C.Table_Cells loop
            declare
               Widget : constant Gtk.Widget.Gtk_Widget := Gtk.Widget.Gtk_Widget (Cell);
            begin
               if Descendant_Of (Widget, C.Capture_Blocks) then
                  Styled.Append (Widget);
                  Gtk.Style_Context.Get_Style_Context (Widget).Add_Provider
                    (Provider, Guint (Gtk.Style_Provider.Priority_User + 1));
               end if;
            end;
         end loop;
         for Block of C.Capture_Blocks loop
            Draw_Block (Block);
            Y := Y + Block.Get_Allocated_Height + Gap;
         end loop;
         Restore;
         if Cairo.Status (Context) /= Cairo.Cairo_Status_Success
           or else Cairo.Surface.Status (Surface) /= Cairo.Cairo_Status_Success
         then
            Error := To_Unbounded_String ("Could not record the rendered response.");
         else
            Cairo.Destroy (Context);
            Context := Cairo.Null_Context;
         end if;
      end if;
      Handler.all
        (C.Main_Window, C.Capture_Binding,
         (if Length (Error) = 0 then Surface else Cairo.Null_Surface),
         Natural'Max (0, Integer (Width) * Integer (Scale)),
         Natural'Max (0, Integer (Height) * Integer (Scale)), To_String (Error));
      Cleanup;
      return False;
   exception
      when others =>
         Cleanup;
         if Handler /= null then
            Handler.all (C.Main_Window, C.Capture_Binding, Cairo.Null_Surface,
                         0, 0, "Could not capture the rendered response.");
         end if;
         return False;
   end Record_Response;

   procedure On_Capture_Clicked
     (Button : access Gtk.Button.Gtk_Button_Record'Class;
      Action : Capture_Action)
   is
      pragma Unreferenced (Button);
      C : constant Instance_Access := Action.Stack;
   begin
      if C = null or else C.On_Response_Capture = null then
         return;
      elsif C.Capture_Timer /= 0 then
         C.On_Response_Capture.all
           (C.Main_Window, Action.Binding, Cairo.Null_Surface, 0, 0,
            "A response capture is already pending.");
      else
         C.Capture_Blocks := Action.Blocks;
         C.Capture_Binding := Action.Binding;
         C.Capture_Ready := False;
         C.Capture_Deadline := Ada.Real_Time.Clock + Ada.Real_Time.Seconds (15);
         C.Capture_Timer := Tool_Time_Sources.Timeout_Add
           (25, Record_Response'Access, C, Priority => Glib.Main.Priority_Default_Idle);
         if C.Capture_Timer = 0 then
            raise Program_Error with "cannot schedule response capture";
         end if;
      end if;
   exception
      when others =>
         Cancel_Capture (C.all);
         C.On_Response_Capture.all
           (C.Main_Window, Action.Binding, Cairo.Null_Surface, 0, 0,
            "Could not schedule response capture.");
   end On_Capture_Clicked;

   procedure End_Response (C : in out Instance) is
      Button : Gtk.Button.Gtk_Button;
   begin
      End_Text_Block (C);
      if C.First_Response_Section /= null and then not C.Response_Blocks.Is_Empty
        and then C.On_Response_Capture /= null
      then
         Gtk.Button.Gtk_New (Button, "Add Response to Canvas");
         Button.Set_Name ("coyote-response-add-to-canvas");
         Button.Set_Halign (Gtk.Widget.Align_End);
         Button.Set_Tooltip_Text ("Add the whole rendered reply as a Canvas Original");
         C.First_Response_Section.Pack_Start (Button, False, False, 2);
         C.First_Response_Section.Reorder_Child (Button, 1);
         Capture_Callback.Connect
           (Button, "clicked", On_Capture_Clicked'Access,
            (C'Unchecked_Access, C.Response_Binding, C.Response_Blocks));
         Protect_Action_Button (Button);
         Button.Show;
      end if;
      C.First_Response_Section := null;
      C.Response_Blocks.Clear;
   end End_Response;

   procedure End_Step (C : in out Instance) is
   begin
      End_Response (C);
      Finalize_Active_Step (C);
   end End_Step;

   procedure Begin_Thinking (C : in out Instance) is
   begin
      if not C.Has_Exchange then
         Begin_Request (C, "", Coyote_GUI.Prompt);
      end if;
      Ensure_Active_Step (C);
      if not C.Thinking_Open then
         Add_Text_Element
           (C, C.Step_Box, "Thinking", "", C.Thinking, C.Thinking_View);
         Coyote_GUI.Text_Safety.Reset (C.Thinking_Decoder);
         C.Thinking_Open := True;
      end if;
   end Begin_Thinking;

   procedure Append_Thinking (C : in out Instance; Text : String) is
      Decoded : Unbounded_String;
   begin
      if not C.Thinking_Open then
         Begin_Thinking (C);
      end if;
      Coyote_GUI.Text_Safety.Feed (C.Thinking_Decoder, Text, Decoded);
      Append_Buffer (C.Thinking, To_String (Decoded));
      if Length (C.Search_Query) > 0 then
         Refresh_Search (C);
      end if;
   end Append_Thinking;

   procedure End_Thinking (C : in out Instance) is
   begin
      if C.Thinking_Open then
         Append_Buffer
           (C.Thinking, Finish_Stream (C.Thinking_Decoder)
            & ASCII.LF & ASCII.LF);
         if Length (C.Search_Query) > 0 then
            Refresh_Search (C);
         end if;
         C.Thinking_Open := False;
      end if;
   end End_Thinking;

   procedure Ensure_Tool_Flow (C : in out Instance) is
   begin
      if C.Tool_Flow = null then
         Gtk.Flow_Box.Gtk_New (C.Tool_Flow);
         C.Tool_Flow.Set_Homogeneous (False);
         C.Tool_Flow.Set_Row_Spacing (4);
         C.Tool_Flow.Set_Column_Spacing (4);
         C.Tool_Flow.Set_Selection_Mode (Gtk.Enums.Selection_None);
         C.Tool_Flow.Set_Orientation (Gtk.Enums.Orientation_Horizontal);
         C.Tool_Flow.Set_Hexpand (True);
         C.Tool_Flow.Set_Halign (Gtk.Widget.Align_Fill);
         C.Step_Box.Pack_Start
           (C.Tool_Flow, Expand => False, Fill => True, Padding => 0);
         C.Tool_Flow.Show;
      end if;
   end Ensure_Tool_Flow;

   procedure Begin_Tool
     (C                : in out Instance;
      Name             :        String;
      Args             :        String;
      Session_Id       :        String;
      Tool_Id          :        String;
      Model            :        String                 := "";
      Source_Directory :        String                 := "";
      Session_Start    :        String                 := "";
      Turn_Index       :        Positive               := 1;
      Call_In_Turn     :        Positive               := 1;
      Initial_Status   :        Coyote_GUI.Tool_Status := Coyote_GUI.Running;
      At_Time          :        Ada.Real_Time.Time := Ada.Real_Time.Clock)
   is
      Frame                : Gtk.Frame.Gtk_Frame;
      Box                  : Gtk.Box.Gtk_Box;
      Fields               : Gtk.Grid.Gtk_Grid;
      Tool_Name            : Gtk.Label.Gtk_Label;
      Key_Label            : Gtk.Label.Gtk_Label;
      Status               : Gtk.Label.Gtk_Label;
      Elapsed              : Gtk.Label.Gtk_Label;
      Elapsed_Key          : Gtk.Label.Gtk_Label;
      Details              : Gtk.Button.Gtk_Button;
      Abort_Button         : Gtk.Button.Gtk_Button;
      Abort_Message_Button : Gtk.Button.Gtk_Button;
      Action_Box           : Gtk.Box.Gtk_Box;
      Info                 : Coyote_GUI.Tool_Info;
      Summary_Text         : constant String :=
        Format_Tool_Summary (Name, Args, Initial_Status, "", Running => False);

      FIRST_ARGUMENT_ROW : constant Glib.Gint := 3;
      ARGUMENT_GAP       : constant Glib.Gint := 4;

      procedure Add_Field_Row
        (Row        : Glib.Gint;
         Key, Text  : String;
         Key_Widget : out Gtk.Label.Gtk_Label;
         Value      : out Gtk.Label.Gtk_Label) is
      begin
         Gtk.Label.Gtk_New (Key_Widget);
         Key_Widget.Set_Markup
           ("<b>" & Glib.Convert.Escape_Text (Key) & "</b>");
         Key_Widget.Set_Xalign (0.0);
         Key_Widget.Set_Valign (Gtk.Widget.Align_Start);
         Fields.Attach (Key_Widget, 0, Row);

         Gtk.Label.Gtk_New (Value, Text);
         Value.Set_Xalign (0.0);
         Value.Set_Valign (Gtk.Widget.Align_Start);
         Value.Set_Line_Wrap (True);
         Value.Set_Line_Wrap_Mode (Pango.Enums.Pango_Wrap_Word_Char);
         Fields.Attach (Value, 1, Row);
      end Add_Field_Row;
   begin
      if not C.Has_Exchange then
         Begin_Request (C, "", Coyote_GUI.Prompt);
      end if;
      Ensure_Active_Step (C);
      Ensure_Tool_Flow (C);
      if C.Tools.Contains (Tool_Id) then
         return;
      end if;

      Info.Tool_Id          := To_Unbounded_String (Tool_Id);
      Info.Session_Id       := To_Unbounded_String (Session_Id);
      Info.Name             := To_Unbounded_String (Name);
      Info.Args             := To_Unbounded_String (Args);
      Info.Model            := To_Unbounded_String (Model);
      Info.Source_Directory := To_Unbounded_String (Source_Directory);
      Info.Session_Start    := To_Unbounded_String (Session_Start);
      Info.Turn_Index       := Turn_Index;
      Info.Call_In_Turn     := Call_In_Turn;
      Info.Result_Status    := Initial_Status;
      Info.Completed        :=
        Initial_Status in Coyote_GUI.Success .. Coyote_GUI.Cancelled;

      Gtk.Frame.Gtk_New (Frame, "Tool call");
      Gtk.Box.Gtk_New_Vbox (Box, Homogeneous => False, Spacing => 4);
      Box.Set_Border_Width (6);
      Frame.Add (Box);

      Gtk.Grid.Gtk_New (Fields);
      Fields.Set_Name ("tool-card-fields");
      Fields.Set_Column_Spacing (12);
      Fields.Set_Row_Spacing (2);
      Add_Field_Row (0, "Tool", Name, Key_Label, Tool_Name);
      Add_Field_Row
        (1, "Status", Tool_Status_Text (Initial_Status, "", Running => False),
         Key_Label, Status);
      Add_Field_Row
        (2, "Elapsed", (case Initial_Status is
                           when Coyote_GUI.Queued  => "-",
                           when Coyote_GUI.Running => "00:00",
                           when others             => ""),
         Elapsed_Key, Elapsed);
      Set_Elapsed_Row_Visible
        (Elapsed_Key, Elapsed,
         Visible => Initial_Status in Coyote_GUI.Queued .. Coyote_GUI.Running);

      declare
         use type GNATCOLL.JSON.JSON_Value_Type;
         Parsed   : constant GNATCOLL.JSON.Read_Result :=
           GNATCOLL.JSON.Read (Args);
         Args_Val : constant GNATCOLL.JSON.JSON_Value :=
           (if Parsed.Success then Parsed.Value else GNATCOLL.JSON.JSON_Null);
         Row      : Glib.Gint := FIRST_ARGUMENT_ROW;

         procedure Add_Argument
           (Field_Name  : GNATCOLL.JSON.UTF8_String;
            Field_Value : GNATCOLL.JSON.JSON_Value)
         is
            Key, Value : Gtk.Label.Gtk_Label;
         begin
            if not Is_Hidden_Tool_Argument (Field_Name, Field_Value) then
               Add_Field_Row
                 (Row, String (Field_Name),
                  Compact_Tool_Value (JSON_Scalar_Image (Field_Value)),
                  Key, Value);
               Value.Set_Max_Width_Chars (80);
               Value.Set_Selectable (True);
               if Row = FIRST_ARGUMENT_ROW then
                  Key.Set_Margin_Top (ARGUMENT_GAP);
                  Value.Set_Margin_Top (ARGUMENT_GAP);
               end if;
               Row := Row + 1;
            end if;
         end Add_Argument;
      begin
         if Args_Val.Kind = GNATCOLL.JSON.JSON_Object_Type then
            Args_Val.Map_JSON_Object (Add_Argument'Access);
         end if;
      end;
      Box.Pack_Start (Fields, Expand => False, Fill => True, Padding => 0);

      Gtk.Button.Gtk_New_From_Icon_Name
        (Details, "document-properties", Gtk.Enums.Icon_Size_Button);
      Details.Set_Label ("View Details");
      Details.Set_Name ("coyote-tool-details");
      Details.Set_Always_Show_Image (True);
      Details.Set_Can_Focus (True);
      Details.Set_Sensitive (True);
      Details.Set_Tooltip_Text
        ("View captured tool call details and current status");
      Gtk.Box.Gtk_New_Hbox (Action_Box, Homogeneous => False, Spacing => 4);
      Box.Pack_Start
        (Action_Box, Expand => False, Fill => False, Padding => 0);
      Action_Box.Pack_Start
        (Details, Expand => False, Fill => False, Padding => 0);

      Gtk.Button.Gtk_New_From_Icon_Name
        (Abort_Button, "process-stop", Gtk.Enums.Icon_Size_Button);
      Abort_Button.Set_Label ("Abort");
      Abort_Button.Set_Always_Show_Image (True);
      Abort_Button.Set_Can_Focus (True);
      Abort_Button.Set_Sensitive
        (Initial_Status in Coyote_GUI.Queued .. Coyote_GUI.Running);
      Abort_Button.Set_Tooltip_Text ("Abort this tool call");
      Tool_Action_Callback.Connect
        (Abort_Button,
         Gtk.Button.Signal_Clicked,
         On_Tool_Abort_Clicked'Access,
        (Stack   => C'Unchecked_Access,
         Tool_Id => To_Unbounded_String (Tool_Id)));
      Action_Box.Pack_Start
        (Abort_Button, Expand => False, Fill => False, Padding => 0);
      Gtk.Button.Gtk_New_From_Icon_Name
        (Abort_Message_Button,
         "mail-message-new",
         Gtk.Enums.Icon_Size_Button);
      Abort_Message_Button.Set_Label ("Abort With Message...");
      Abort_Message_Button.Set_Always_Show_Image (True);
      Abort_Message_Button.Set_Can_Focus (True);
      Abort_Message_Button.Set_Sensitive
        (Initial_Status in Coyote_GUI.Queued .. Coyote_GUI.Running);
      Abort_Message_Button.Set_Tooltip_Text
        ("Abort this tool call with a message");
      Tool_Action_Callback.Connect
        (Abort_Message_Button,
         Gtk.Button.Signal_Clicked,
         On_Tool_Abort_Message_Clicked'Access,
        (Stack   => C'Unchecked_Access,
         Tool_Id => To_Unbounded_String (Tool_Id)));
      Action_Box.Pack_Start
        (Abort_Message_Button, Expand => False, Fill => False, Padding => 0);
      Protect_Action_Button (Details);
      Protect_Action_Button (Abort_Button);
      Protect_Action_Button (Abort_Message_Button);
      C.Tool_Details.Append (Info);
      Detail_Callback.Connect
        (Details,
         Gtk.Button.Signal_Clicked,
         On_Detail_Clicked'Access,
         (Stack        => C'Unchecked_Access,
          Detail_Index => C.Tool_Details.Last_Index,
          Binding      => C.Canvas_Image_Binding));
      C.Tools.Insert
        (Tool_Id,
        (Summary_Text          => To_Unbounded_String (Summary_Text),
          Status               => Status,
          Elapsed              => Elapsed,
          Elapsed_Key          => Elapsed_Key,
          Started_At           => (if Initial_Status = Coyote_GUI.Running
                                   then At_Time
                                   else Ada.Real_Time.Time_First),
          Ended_At             => Ada.Real_Time.Time_First,
          Result_Received      => False,
          Last_Elapsed_Second  => Natural'Last,
          Details              => Details,
          Abort_Button         => Abort_Button,
          Abort_Message_Button => Abort_Message_Button,
          Action_Box           => Action_Box,
          Card_Box             => Box,
          Thumbnail            => null,
          Detail_Index         => C.Tool_Details.Last_Index,
          Canvas_Binding       => C.Canvas_Image_Binding));
      C.Tool_Flow.Insert (Frame, -1);
      Frame.Show_All;
      declare
         --  GtkFlowBox wraps each card in an internal child; show the
         --  wrapper with the card instead of a whole-transcript Show_All.
         Wrapper : constant Gtk.Widget.Gtk_Widget := Frame.Get_Parent;
      begin
         if Wrapper /= null then
            Wrapper.Show;
         end if;
      end;
      if Initial_Status = Coyote_GUI.Running then
         Start_Tool_Timer (C);
      end if;
   end Begin_Tool;

   procedure Set_Tool_Status
     (C : in out Instance;
      Tool_Id : String;
      Status : Coyote_GUI.Tool_Status;
      At_Time : Ada.Real_Time.Time := Ada.Real_Time.Clock)
   is
      Tool_Value : Tool_Entry;
      Info       : Coyote_GUI.Tool_Info;
   begin
      if not C.Tools.Contains (Tool_Id) then
         return;
      end if;
      Tool_Value := C.Tools.Element (Tool_Id);
      Info := C.Tool_Details.Element (Tool_Value.Detail_Index);
      if Tool_Value.Result_Received or else Info.Completed then
         return;
      end if;
      if Status = Coyote_GUI.Running
        and then Tool_Value.Started_At = Ada.Real_Time.Time_First
      then
         Tool_Value.Started_At := At_Time;
         Tool_Value.Elapsed.Set_Text ("00:00");
         Set_Elapsed_Row_Visible
           (Tool_Value.Elapsed_Key, Tool_Value.Elapsed, Visible => True);
         Tool_Value.Last_Elapsed_Second := 0;
         Start_Tool_Timer (C);
      elsif Status in Coyote_GUI.Success .. Coyote_GUI.Cancelled then
         if Tool_Value.Started_At /= Ada.Real_Time.Time_First then
            if Tool_Value.Ended_At = Ada.Real_Time.Time_First then
               Tool_Value.Ended_At :=
                 (if At_Time < Tool_Value.Started_At
                  then Tool_Value.Started_At else At_Time);
            end if;
            Show_Elapsed (Tool_Value, At_Time);
         else
            Set_Elapsed_Row_Visible
              (Tool_Value.Elapsed_Key, Tool_Value.Elapsed, Visible => False);
         end if;
      end if;
      Info.Result_Status := Status;
      Info.Completed     :=
        Status in Coyote_GUI.Success .. Coyote_GUI.Cancelled;
      Tool_Value.Summary_Text       :=
        To_Unbounded_String
          (Format_Tool_Summary
             (To_String (Info.Name),
              To_String (Info.Args),
              Status,
              To_String (Info.Result_Text),
              Running => Status = Coyote_GUI.Running));
      Tool_Value.Status.Set_Text
        (Tool_Status_Text
           (Status, To_String (Info.Result_Text),
            Running => Status = Coyote_GUI.Running));
      Tool_Value.Abort_Button.Set_Sensitive
        (Status in Coyote_GUI.Queued .. Coyote_GUI.Running);
      Tool_Value.Abort_Message_Button.Set_Sensitive
        (Status in Coyote_GUI.Queued .. Coyote_GUI.Running);
      C.Tool_Details.Replace_Element (Tool_Value.Detail_Index, Info);
      C.Tools.Replace (Tool_Id, Tool_Value);
      Stop_Timer_If_Idle (C);
   end Set_Tool_Status;

   procedure End_Tool
     (C          : in out Instance;
      Tool_Id    :        String;
      Status     :        Coyote_GUI.Tool_End_Status;
      Result     :        String;
      Media_Type :        String := "";
      At_Time    :        Ada.Real_Time.Time := Ada.Real_Time.Clock)
   is
      Tool_Value : Tool_Entry;
      Info       : Coyote_GUI.Tool_Info;
   begin
      if not C.Tools.Contains (Tool_Id) then
         return;
      end if;
      Tool_Value := C.Tools.Element (Tool_Id);
      if Tool_Value.Result_Received then
         return;
      end if;
      Info := C.Tool_Details.Element (Tool_Value.Detail_Index);
      if Tool_Value.Started_At /= Ada.Real_Time.Time_First then
         if Tool_Value.Ended_At = Ada.Real_Time.Time_First then
            Tool_Value.Ended_At :=
              (if At_Time < Tool_Value.Started_At
               then Tool_Value.Started_At else At_Time);
         end if;
         Show_Elapsed (Tool_Value, At_Time);
      else
         Set_Elapsed_Row_Visible
           (Tool_Value.Elapsed_Key, Tool_Value.Elapsed, Visible => False);
      end if;
      Tool_Value.Result_Received := True;
      Info.Result_Text   := To_Unbounded_String (Result);
      Info.Media_Type    := To_Unbounded_String (Media_Type);
      Info.Result_Status := Status;
      Info.Completed     := True;
      Tool_Value.Summary_Text       :=
        To_Unbounded_String
          (Format_Tool_Summary
             (To_String (Info.Name),
              To_String (Info.Args),
              Status,
              (if Media_Type'Length > 0 then "" else Result),
              Running => False));
      Tool_Value.Status.Set_Text
        (Tool_Status_Text
           (Status, (if Media_Type'Length > 0 then "" else Result),
            Running => False));
      C.Tool_Details.Replace_Element (Tool_Value.Detail_Index, Info);
      if C.Tool_Image_Handler /= null
        and then Tool_Detail_Window.Can_Add_Image (Info)
      then
         Add_Tool_Image_Action (C, Tool_Value);
      end if;
      if Media_Type'Length >= 6
        and then Media_Type (Media_Type'First .. Media_Type'First + 5)
          = "image/"
      then
         Add_Tool_Thumbnail
           (Tool_Value.Card_Box, Result, Tool_Value.Thumbnail);
      end if;
      Tool_Value.Abort_Button.Set_Sensitive (False);
      Tool_Value.Abort_Message_Button.Set_Sensitive (False);
      Tool_Value.Details.Set_Sensitive (True);
      C.Tools.Replace (Tool_Id, Tool_Value);
      Stop_Timer_If_Idle (C);
   end End_Tool;

   procedure Append_Notice
     (C : in out Instance; Kind : Coyote_GUI.Notice_Kind; Text : String)
   is
      Label  : Gtk.Label.Gtk_Label;
      Prefix : constant String :=
        (case Kind is
           when Coyote_GUI.Info => "Info: ",
           when Coyote_GUI.Warning => "Warning: ",
           when Coyote_GUI.Error => "Error: ");
   begin
      if not C.Has_Exchange then
         Begin_Request (C, "", Coyote_GUI.Prompt);
      end if;
      Gtk.Label.Gtk_New (Label, Prefix & Text);
      Label.Set_Xalign (0.0);
      Label.Set_Line_Wrap (True);
      Label.Set_Selectable (True);
      C.Exchange.Pack_Start
        (Label, Expand => False, Fill => True, Padding => 2);
      Label.Show;
   end Append_Notice;

   procedure Update_Footer_Style
     (C : in out Instance; Font_Size : String := "")
   is
      CSS : constant String :=
        "label.coyote-status-caption { font-weight: bold; }"
        & " progressbar trough, progressbar progress { min-height: 1.4em; }"
        & (if Font_Size = "" then ""
           else " label, progressbar { font-size:" & Font_Size & "; }");
   begin
      if C.Footer_Style = null then
         Gtk.Css_Provider.Gtk_New (C.Footer_Style);
      end if;
      if not C.Footer_Style.Load_From_Data (CSS, null) then
         Log (C, "could not load summary footer style");
      end if;
   end Update_Footer_Style;

   procedure Append_Turn_Footer
     (C       : in out Instance;
      Text    :        String;
      Kind    :        Coyote_GUI.Footer_Kind;
      Summary :        String := "";
      Data    :        Coyote_Turn_Summaries.Snapshot := (others => <>))
   is
      pragma Unreferenced (Text);
      Footer_Box : Gtk.Box.Gtk_Box;
      Heading    : constant String :=
        (if
           Kind = Coyote_GUI.Step_Footer
         then
           "Step " & Natural_Image (C.Step_Number) & " summary"
         else "Turn summary");

      procedure Apply_Style
        (Widget : not null access Gtk.Widget.Gtk_Widget_Record'Class)
      is
         use Gtk.Css_Provider;
      begin
         Gtk.Style_Context.Get_Style_Context (Widget).Add_Provider
           (Implements_Gtk_Style_Provider.To_Interface (C.Footer_Style),
            Guint (Gtk.Style_Provider.Priority_Application));
      end Apply_Style;

      procedure Add_Field (Name, Value : String) is
         Cell    : Gtk.Box.Gtk_Box;
         Caption : Gtk.Label.Gtk_Label;
         Label   : Gtk.Label.Gtk_Label;
      begin
         if Value /= "" then
            Coyote_GUI.Footer_Fields.New_Text (Cell, Caption, Label, Name);
            Label.Set_Text (Value);
            Label.Set_Tooltip_Text (Value);
            Apply_Style (Caption);
            Apply_Style (Label);
            Coyote_GUI.Footer_Group.Add_Cell (C.Footer_Fields, Cell);
         end if;
      end Add_Field;

      procedure Add_Context_Meter is
         Cell    : Gtk.Box.Gtk_Box;
         Caption : Gtk.Label.Gtk_Label;
         Readout : Gtk.Label.Gtk_Label;
         Meter   : Gtk.Progress_Bar.Gtk_Progress_Bar;
      begin
         Coyote_GUI.Footer_Fields.New_Context (Cell, Caption, Meter, Readout);
         Coyote_GUI.Footer_Fields.Set_Context
           (Meter, Readout,
            Data.Context_Tokens.Value, Data.Context_Window.Value);
         Apply_Style (Caption);
         Apply_Style (Meter);
         Apply_Style (Readout);
         Coyote_GUI.Footer_Group.Add_Cell (C.Footer_Fields, Cell);
      end Add_Context_Meter;

      procedure Add_Cache_Meter is
         Cell    : Gtk.Box.Gtk_Box;
         Caption : Gtk.Label.Gtk_Label;
         Readout : Gtk.Label.Gtk_Label;
         Meter   : Gtk.Progress_Bar.Gtk_Progress_Bar;
      begin
         Coyote_GUI.Footer_Fields.New_Meter
           (Cell, Caption, Meter, Readout, "Cache reuse rate");
         Coyote_GUI.Footer_Fields.Set_Cache_Reuse
           (Meter, Readout, Data.Cache_Read.Value,
            Data.Cache_Input_Tokens.Value, Known => True,
            Call_Description =>
              (if Kind = Coyote_GUI.Step_Footer
               then "the model call for this step"
               else "the final model call of this turn"));
         Apply_Style (Caption);
         Apply_Style (Meter);
         Apply_Style (Readout);
         Coyote_GUI.Footer_Group.Add_Cell (C.Footer_Fields, Cell);
      end Add_Cache_Meter;
   begin
      if not C.Has_Exchange then
         return;
      end if;
      if C.Text_Open then
         End_Text_Block (C);
      end if;
      Ensure_Active_Step (C);

      Gtk.Box.Gtk_New_Vbox (Footer_Box, Homogeneous => False, Spacing => 2);
      Gtk.Separator.Gtk_New_Hseparator (C.Footer_Separator);
      Footer_Box.Pack_Start
        (C.Footer_Separator, Expand => False, Fill => True, Padding => 0);

      Gtk.Label.Gtk_New (C.Footer_Heading, Heading);
      C.Footer_Heading.Set_Xalign (0.0);
      C.Footer_Heading.Set_Selectable (False);
      Footer_Box.Pack_Start
        (C.Footer_Heading, Expand => False, Fill => True, Padding => 0);

      C.Footer_Label := null;
      C.Footer_Fields := null;
      if C.Footer_Style = null then
         Update_Footer_Style (C);
      end if;
      Apply_Style (C.Footer_Heading);

      if Data.Available then
         Coyote_GUI.Footer_Group.Gtk_New (C.Footer_Fields);
         C.Footer_Fields.Set_Column_Spacing (16);
         C.Footer_Fields.Set_Row_Spacing (4);
         if Data.Context_Tokens.Known then
            if Data.Context_Window.Known and then Data.Context_Window.Value > 0
            then
               Add_Context_Meter;
            else
               Add_Field
                 ("Context used",
                  Format_SI_Count (Data.Context_Tokens.Value) & " tokens");
            end if;
         end if;
         if Coyote_Turn_Summaries.Has_Cache_Reuse (Data) then
            Add_Cache_Meter;
         end if;
         if Data.Output_Tokens.Known then
            Add_Field
              ("Output",
               Format_SI_Count (Data.Output_Tokens.Value) & " tokens");
         end if;
         if Data.Turn_Cost_Dmil.Known then
            Add_Field ("Turn cost", Format_Cost (Data.Turn_Cost_Dmil.Value));
         end if;
         if Data.Session_Cost_Dmil.Known then
            Add_Field
              ("Session cost", Format_Cost (Data.Session_Cost_Dmil.Value));
         end if;
         Add_Field ("Model", To_String (Data.Model_Text));
         Add_Field ("Stop reason", To_String (Data.Stop_Reason_Text));
         if C.Footer_Fields.Get_Child_At_Index (0) = null then
            C.Footer_Fields.Destroy;
            C.Footer_Fields := null;
         else
            Footer_Box.Pack_Start (C.Footer_Fields, False, True, 0);
         end if;
      elsif Summary'Length > 0 then
         Gtk.Label.Gtk_New (C.Footer_Label, Summary);
         Apply_Style (C.Footer_Label);
         C.Footer_Label.Set_Xalign (0.0);
         C.Footer_Label.Set_Line_Wrap (True);
         C.Footer_Label.Set_Selectable (False);
         C.Footer_Label.Set_Tooltip_Text
           ("Token, context, cost, and completion information for " & Heading);
         Footer_Box.Pack_Start
           (C.Footer_Label, Expand => False, Fill => True, Padding => 0);
      end if;
      C.Step_Box.Pack_Start
        (Footer_Box, Expand => False, Fill => True, Padding => 1);
      Footer_Box.Show_All;
      C.Footer_Pending := True;
   end Append_Turn_Footer;

   type Revision_Action is record
      Drawing_Id, Revision_Id : Unbounded_String;
      Handler : Show_Revision_Handler;
   end record;
   package Revision_Buttons is new Gtk.Handlers.User_Callback
     (Gtk.Button.Gtk_Button_Record, Revision_Action);

   procedure Show_Revision
     (Button : access Gtk.Button.Gtk_Button_Record'Class; Action : Revision_Action) is
      pragma Unreferenced (Button);
   begin
      Action.Handler (To_String (Action.Drawing_Id), To_String (Action.Revision_Id));
   end Show_Revision;

   procedure Add_User_Thumbnail (Row : Gtk.Box.Gtk_Box;
                                 Image : LLM.Types.User_Image) is
      use Coyote_Image_Decoder;
      Raw : Pixbuf_Handle := Null_Pixbuf;
      Source, Scaled : Gdk.Pixbuf.Gdk_Pixbuf;
      Error : Unbounded_String;
      Bytes : Ada.Strings.Unbounded.Aux.Big_String_Access;
      N, W, H : Natural;
      Widget : Gtk.Image.Gtk_Image;
   begin
      Ada.Strings.Unbounded.Aux.Get_String (Image.PNG, Bytes, N);
      Coyote_Canvas.Rasters.Decode
        (Bytes (1 .. N), Coyote_Canvas.Rasters.PNG, Raw, W, H, Error);
      if not Is_Null (Raw) then
         Source := Adopt (Raw);
         declare
            Larger : constant Positive := Natural'Max (W, H);
         begin
            if Larger > 320 then
               Scaled := Gdk.Pixbuf.Scale_Simple
                 (Source, Gint (Natural'Max (1, W * 320 / Larger)),
                  Gint (Natural'Max (1, H * 320 / Larger)),
                  Gdk.Pixbuf.Interp_Bilinear);
            else
               Scaled := Source;
               Scaled.Ref;
            end if;
         end;
         Source.Unref;
         Source := null;
         if Scaled /= null then
            Gtk.Image.Gtk_New (Widget, Scaled);
            Widget.Set_Name ("coyote-user-image-thumbnail");
            Row.Pack_Start (Widget, False, False, 0);
            Scaled.Unref;
         end if;
      end if;
   exception
      when others =>
         Release (Raw);
         if Source /= null then
            Source.Unref;
         end if;
         if Scaled /= null then
            Scaled.Unref;
         end if;
   end Add_User_Thumbnail;

   procedure Append_User_Image
     (C : in out Instance; Image : LLM.Types.User_Image; Number : Positive;
      Handler : Show_Revision_Handler) is
      Row : Gtk.Box.Gtk_Box;
      Label : Gtk.Label.Gtk_Label;
      Button : Gtk.Button.Gtk_Button;
   begin
      Gtk.Box.Gtk_New_Hbox (Row, False, 4);
      Add_User_Thumbnail (Row, Image);
      Gtk.Label.Gtk_New (Label, LLM.User_Images.Marker (Image, Number));
      Label.Set_Xalign (0.0);
      Row.Pack_Start (Label, False, False, 0);
      Gtk.Button.Gtk_New_With_Mnemonic (Button, "Show in _Canvas");
      Button.Set_Name ("coyote-user-image-show");
      Revision_Buttons.Connect (Button, "clicked", Show_Revision'Access,
        (Image.Drawing_Id, Image.Revision_Id, Handler));
      Protect_Action_Button (Button);
      Row.Pack_Start (Button, False, False, 0);
      C.Exchange.Pack_Start (Row, False, False, 2);
      Row.Show_All;
   end Append_User_Image;

   procedure Append_Fork_Action
     (C      : in out Instance;
      Label  :        String;
      UUID   :        String;
      Turn_N :        Positive;
      Step_N :        Natural)
   is
      pragma Unreferenced (Label);
      Action_Box  : Gtk.Box.Gtk_Box;
      Point       : Gtk.Label.Gtk_Label;
      Fork_Button : Gtk.Button.Gtk_Button;
   begin
      if not C.Has_Exchange or else not C.Step_Open then
         return;
      end if;
      Gtk.Box.Gtk_New_Hbox (Action_Box, Homogeneous => False, Spacing => 6);
      Gtk.Label.Gtk_New
        (Point,
         "Fork point: turn " & Natural_Image (Turn_N)
         & (if Step_N > 0 then ", step " & Natural_Image (Step_N) else ""));
      Point.Set_Xalign (0.0);
      Action_Box.Pack_Start
        (Point, Expand => True, Fill => True, Padding => 0);
      --  Each fork strip owns its button (PCR-162): the callback payload
      --  carries the fork point, so every strip is independently clickable
      --  and no stale single-button reference is kept.
      Gtk.Button.Gtk_New (Fork_Button, "Fork");
      Fork_Button.Set_Can_Focus (True);
      Fork_Button.Set_Tooltip_Text
        ("Create a new session from turn " & Natural_Image (Turn_N)
         & (if Step_N > 0 then ", step " & Natural_Image (Step_N) else ""));
      Fork_Callback.Connect
        (Fork_Button,
         Gtk.Button.Signal_Clicked,
         On_Fork_Clicked'Access,
        (Handler => C.Fork_Callback,
          UUID   => To_Unbounded_String (UUID),
          Turn_N => Turn_N,
          Step_N => Step_N));
      Protect_Action_Button (Fork_Button);
      Action_Box.Pack_End
        (Fork_Button, Expand => False, Fill => False, Padding => 0);
      C.Step_Box.Pack_Start
        (Action_Box, Expand => False, Fill => True, Padding => 0);
      Action_Box.Show_All;
      if C.Footer_Pending then
         Finalize_Active_Step (C);
      end if;
   end Append_Fork_Action;

   procedure Complete_Request
     (C : in out Instance;
      Status : Coyote_GUI.Completion_Status;
      At_Time : Ada.Real_Time.Time := Ada.Real_Time.Clock)
   is
   begin
      if not C.Has_Exchange or else C.Completed then
         return;
      end if;
      C.Last_Status := Status;
      End_Response (C);
      loop
         declare
            Tool_Id : Unbounded_String;
            Found   : Boolean := False;
         begin
            for Cursor in C.Tools.Iterate loop
               if not C.Tool_Details
                 (Tool_Maps.Element (Cursor).Detail_Index).Completed
               then
                  Tool_Id :=
                    To_Unbounded_String (Tool_Maps.Key (Cursor));
                  Found := True;
                  exit;
               end if;
            end loop;
            exit when not Found;
            End_Tool
              (C          => C,
               Tool_Id    => To_String (Tool_Id),
               Status     => Coyote_GUI.Cancelled,
               Result     => "[request ended before tool completed]",
               At_Time    => At_Time);
         end;
      end loop;
      C.Completed := True;
      Finalize_Active_Step (C);
   end Complete_Request;

   procedure Refresh_Tool_Times
     (C : in out Instance; At_Time : Ada.Real_Time.Time := Ada.Real_Time.Clock)
   is
   begin
      for Cursor in C.Tools.Iterate loop
         declare
            Tool_Value : Tool_Entry := Tool_Maps.Element (Cursor);
         begin
            if Tool_Value.Started_At /= Ada.Real_Time.Time_First
              and then Tool_Value.Ended_At = Ada.Real_Time.Time_First
            then
               Show_Elapsed (Tool_Value, At_Time);
               C.Tools.Replace (Tool_Maps.Key (Cursor), Tool_Value);
            end if;
         end;
      end loop;
   end Refresh_Tool_Times;

   function On_Tool_Time_Tick (C : Instance_Access) return Boolean is
   begin
      if C = null or else C.Scroll = null then
         return False;
      end if;
      Refresh_Tool_Times (C.all, Ada.Real_Time.Clock);
      if C.Timer_Id = 0 then
         return False;
      end if;
      for Cursor in C.Tools.Iterate loop
         if Tool_Maps.Element (Cursor).Started_At
             /= Ada.Real_Time.Time_First
           and then Tool_Maps.Element (Cursor).Ended_At
             = Ada.Real_Time.Time_First
         then
            return True;
         end if;
      end loop;
      C.Timer_Id := 0;
      return False;
   exception
      when others =>
         if C /= null then
            C.Timer_Id := 0;
         end if;
         return False;
   end On_Tool_Time_Tick;

   function Tool_Summary (C : Instance; Tool_Id : String) return String is
      Tool_Value : Tool_Entry;
   begin
      if not C.Tools.Contains (Tool_Id) then
         return "";
      end if;
      Tool_Value := C.Tools.Element (Tool_Id);
      return To_String (Tool_Value.Summary_Text);
   end Tool_Summary;

   function Tool_Detail
     (C : Instance; Tool_Id : String) return Coyote_GUI.Tool_Info
   is
   begin
      if C.Tools.Contains (Tool_Id) then
         return C.Tool_Details.Element
           (C.Tools.Element (Tool_Id).Detail_Index);
      end if;
      return (others => <>);
   end Tool_Detail;

   function Selection_View (C : Instance) return Gtk.Text_View.Gtk_Text_View is
      Focus : Gtk.Widget.Gtk_Widget;
   begin
      if C.Main_Window /= null then
         Focus := C.Main_Window.Get_Focus;
         if Focus /= null then
            for View of C.Text_Views loop
               if Focus = Gtk.Widget.Gtk_Widget (View) then
                  return View;
               end if;
            end loop;
         end if;
      end if;
      for View of C.Text_Views loop
         if View.Get_Buffer.Get_Has_Selection then
            return View;
         end if;
      end loop;
      return C.Active_View;
   end Selection_View;

   procedure Clear_Search (C : in out Instance) is
      Start_Iter : Gtk.Text_Iter.Gtk_Text_Iter;
      End_Iter   : Gtk.Text_Iter.Gtk_Text_Iter;
   begin
      if C.Search_Tags.Length = C.Text_Views.Length then
         for View_Index in C.Text_Views.First_Index .. C.Text_Views.Last_Index
         loop
            declare
               Buffer : constant Gtk.Text_Buffer.Gtk_Text_Buffer :=
                 C.Text_Views (View_Index).Get_Buffer;
            begin
               Buffer.Get_Start_Iter (Start_Iter);
               Buffer.Get_End_Iter (End_Iter);
               Buffer.Remove_Tag
                 (C.Search_Tags (View_Index), Start_Iter, End_Iter);
            end;
         end loop;
      end if;
      C.Search_Query := Null_Unbounded_String;
      C.Search_Matches.Clear;
      C.Search_Index := 0;
   end Clear_Search;

   function Search_Match_Count (C : Instance) return Natural is
   begin
      return Natural (C.Search_Matches.Length);
   end Search_Match_Count;

   procedure Show_Search_Match
     (C : in out Instance; Match_Index : Positive)
   is
      Match       : constant Search_Match := C.Search_Matches (Match_Index);
      Buffer      : constant Gtk.Text_Buffer.Gtk_Text_Buffer :=
        Match.View.Get_Buffer;
      Start_Iter  : Gtk.Text_Iter.Gtk_Text_Iter;
      End_Iter    : Gtk.Text_Iter.Gtk_Text_Iter;
   begin
      Buffer.Get_Iter_At_Offset (Start_Iter, Match.Start_Char);
      Buffer.Get_Iter_At_Offset (End_Iter, Match.End_Char);
      Buffer.Apply_Tag
        (C.Search_Tags (C.Text_Views.Find_Index (Match.View)),
         Start_Iter, End_Iter);
      declare
         Scrolled : constant Boolean :=
           Gtk.Text_View.Scroll_To_Iter
             (Match.View, Start_Iter, 0.1, False, 0.0, 0.5);
         pragma Unreferenced (Scrolled);
      begin
         null;
      end;
   end Show_Search_Match;

   procedure Refresh_Search (C : in out Instance) is
      Query : constant String := To_String (C.Search_Query);
   begin
      if C.Search_Tags.Length = C.Text_Views.Length then
         for View_Index in C.Text_Views.First_Index .. C.Text_Views.Last_Index
         loop
            declare
               Buffer : constant Gtk.Text_Buffer.Gtk_Text_Buffer :=
                 C.Text_Views (View_Index).Get_Buffer;
               Start_Iter : Gtk.Text_Iter.Gtk_Text_Iter;
               End_Iter   : Gtk.Text_Iter.Gtk_Text_Iter;
            begin
               Buffer.Get_Start_Iter (Start_Iter);
               Buffer.Get_End_Iter (End_Iter);
               Buffer.Remove_Tag
                 (C.Search_Tags (View_Index), Start_Iter, End_Iter);
            end;
         end loop;
      end if;
      C.Search_Matches.Clear;
      C.Search_Index := 0;
      if Query'Length = 0
        or else C.Text_Views.Is_Empty
        or else C.Search_Tags.Length /= C.Text_Views.Length
      then
         return;
      end if;
      for View_Index in C.Text_Views.First_Index .. C.Text_Views.Last_Index
      loop
         declare
            Buffer : constant Gtk.Text_Buffer.Gtk_Text_Buffer :=
              C.Text_Views (View_Index).Get_Buffer;
            Cursor    : Gtk.Text_Iter.Gtk_Text_Iter;
            First     : Gtk.Text_Iter.Gtk_Text_Iter;
            Last      : Gtk.Text_Iter.Gtk_Text_Iter;
            Found     : Boolean;
         begin
            Buffer.Get_Start_Iter (Cursor);
            loop
               Gtk.Text_Iter.Forward_Search
                 (Cursor, Query, Gtk.Text_Iter.Case_Insensitive,
                  First, Last, Result => Found);
               exit when not Found;
               C.Search_Matches.Append
                 ((View       => C.Text_Views (View_Index),
                   Start_Char => Gtk.Text_Iter.Get_Offset (First),
                   End_Char   => Gtk.Text_Iter.Get_Offset (Last)));
               Buffer.Apply_Tag (C.Search_Tags (View_Index), First, Last);
               Cursor := Last;
            end loop;
         end;
      end loop;
      if not C.Search_Matches.Is_Empty then
         C.Search_Index := 1;
         Show_Search_Match (C, 1);
      end if;
   end Refresh_Search;

   function Set_Search_Query
     (C : in out Instance; Query : String) return Natural
   is
   begin
      if To_String (C.Search_Query) /= Query then
         C.Search_Query :=
           To_Unbounded_String (Coyote_GUI.Text_Safety.Clean (Query));
         Refresh_Search (C);
      end if;
      return Search_Match_Count (C);
   end Set_Search_Query;

   procedure Search_Next (C : in out Instance) is
   begin
      if C.Search_Matches.Is_Empty then
         return;
      end if;
      if C.Search_Index >= Natural (C.Search_Matches.Length) then
         C.Search_Index := 1;
      else
         C.Search_Index := C.Search_Index + 1;
      end if;
      Show_Search_Match (C, Positive (C.Search_Index));
   end Search_Next;

   procedure Search_Previous (C : in out Instance) is
   begin
      if C.Search_Matches.Is_Empty then
         return;
      end if;
      if C.Search_Index <= 1 then
         C.Search_Index := Natural (C.Search_Matches.Length);
      else
         C.Search_Index := C.Search_Index - 1;
      end if;
      Show_Search_Match (C, Positive (C.Search_Index));
   end Search_Previous;

   procedure Focus_Search_Result (C : in out Instance) is
   begin
      if not C.Search_Matches.Is_Empty and then C.Search_Index > 0 then
         C.Search_Matches (Positive (C.Search_Index)).View.Grab_Focus;
      end if;
   end Focus_Search_Result;

   procedure Set_Following (C : in out Instance; Enabled : Boolean) is
   begin
      C.Following := Enabled;
   end Set_Following;

   function Following (C : Instance) return Boolean is
   begin
      return C.Following;
   end Following;

   procedure Set_Searching (C : in out Instance; Active : Boolean) is
   begin
      C.Search_Active := Active;
   end Set_Searching;

   procedure Scroll_To_End (C : in out Instance) is
   begin
      if C.Scroll = null
        or else not C.Following
        or else C.Search_Active
        or else C.Press_Button /= null
      then
         --  Follow mode off (user reading or menu off), a search
         --  navigating, or an action-button press in progress: leave the
         --  viewport alone so nothing moves under the pointer (PCR-162).
         return;
      end if;
      declare
         Adjustment : constant Gtk.Adjustment.Gtk_Adjustment :=
           C.Scroll.Get_Vadjustment;
      begin
         Adjustment.Set_Value
           (Gdouble'Max
              (Adjustment.Get_Upper - Adjustment.Get_Page_Size, 0.0));
      end;
   end Scroll_To_End;

   procedure Move_Viewport
     (C : in out Instance; Move : Coyote_GUI.Navigation.Movement)
   is
      Adjustment : constant Gtk.Adjustment.Gtk_Adjustment :=
        (if C.Scroll = null then null else C.Scroll.Get_Vadjustment);
      Line_Size  : constant Gdouble                       := 18.0;
   begin
      if Adjustment = null then
         return;
      end if;
      Adjustment.Set_Value
        (Coyote_GUI.Navigation.Target_Value
           (Current   => Adjustment.Get_Value,
            Lower     => Adjustment.Get_Lower,
            Upper     => Adjustment.Get_Upper,
            Page_Size => Adjustment.Get_Page_Size,
            Line_Size => Line_Size,
            Move      => Move));
   end Move_Viewport;

   function Has_Focus (C : Instance) return Boolean is
      Focus : Gtk.Widget.Gtk_Widget;
   begin
      if C.Main_Window = null then
         return False;
      end if;
      Focus := C.Main_Window.Get_Focus;
      if Focus = null then
         return False;
      end if;
      for View of C.Text_Views loop
         if Focus = Gtk.Widget.Gtk_Widget (View) then
            return True;
         end if;
      end loop;
      return False;
   end Has_Focus;

   function Has_Selection (C : Instance) return Boolean is
      View : constant Gtk.Text_View.Gtk_Text_View := Selection_View (C);
   begin
      return View /= null and then View.Get_Buffer.Get_Has_Selection;
   end Has_Selection;

   procedure Copy_Selection (C : in out Instance) is
      View : constant Gtk.Text_View.Gtk_Text_View := Selection_View (C);
   begin
      if View /= null and then View.Get_Buffer.Get_Has_Selection then
         Coyote_GUI.Rich_Text.Copy_Selection (View);
      end if;
   end Copy_Selection;

   procedure Select_All (C : in out Instance) is
      View       : constant Gtk.Text_View.Gtk_Text_View := Selection_View (C);
      Start_Iter : Gtk.Text_Iter.Gtk_Text_Iter;
      End_Iter   : Gtk.Text_Iter.Gtk_Text_Iter;
   begin
      if View = null then
         return;
      end if;
      View.Get_Buffer.Get_Start_Iter (Start_Iter);
      View.Get_Buffer.Get_End_Iter (End_Iter);
      View.Get_Buffer.Select_Range (Start_Iter, End_Iter);
   end Select_All;

   procedure Clear_Selection (C : in out Instance) is
      View        : constant Gtk.Text_View.Gtk_Text_View := Selection_View (C);
      Insert_Iter : Gtk.Text_Iter.Gtk_Text_Iter;
   begin
      if View = null then
         return;
      end if;
      View.Get_Buffer.Get_Iter_At_Mark
        (Insert_Iter, View.Get_Buffer.Get_Insert);
      View.Get_Buffer.Place_Cursor (Insert_Iter);
   end Clear_Selection;

   procedure Set_Source_Directory (C : in out Instance; Directory : String) is
   begin
      C.Source_Directory := To_Unbounded_String (Directory);
   end Set_Source_Directory;

   procedure Set_Render_Markdown (C : in out Instance; Enabled : Boolean) is
   begin
      C.Render_Markdown := Enabled;
   end Set_Render_Markdown;

   function Get_Render_Markdown (C : Instance) return Boolean is
   begin
      return C.Render_Markdown;
   end Get_Render_Markdown;

   procedure Set_Font
     (C          : in out Instance;
      Desc       :        Pango.Font.Pango_Font_Description;
      Math_Scale :        Long_Float := 1.0)
   is
   begin
      C.Response_Font := To_Unbounded_String (Pango.Font.To_String (Desc));
      if Pango.Font.Get_Size (Desc) > 0 then
         Update_Footer_Style
           (C,
            Natural_Image (Natural (Pango.Font.Get_Size (Desc)) / 1024)
            & (if Pango.Font.Get_Size_Is_Absolute (Desc) then "px" else "pt"));
      else
         Update_Footer_Style (C);
      end if;
      if C.Active_View /= null then
         C.Active_View.Modify_Font (Desc);
      end if;
      if not C.Text_Views.Is_Empty then
         for Text_Index in C.Text_Views.First_Index .. C.Text_Views.Last_Index
         loop
            C.Text_Views (Text_Index).Modify_Font (Desc);
         end loop;
      end if;
      if C.Thinking_View /= null then
         C.Thinking_View.Modify_Font (Desc);
      end if;
      if not C.Table_Cells.Is_Empty then
         for Cell_Index in
           C.Table_Cells.First_Index .. C.Table_Cells.Last_Index
         loop
            C.Table_Cells (Cell_Index).Modify_Font (Desc);
         end loop;
      end if;
      C.Math_Scale := Long_Float'Max (Math_Scale, 0.01);
      if not C.Text_Views.Is_Empty then
         for Text_Index in C.Text_Views.First_Index .. C.Text_Views.Last_Index
         loop
            Coyote_GUI.Rich_Text.Reflow
              (C.Text_Views (Text_Index), C.Math_Scale);
         end loop;
      end if;
      if not C.Math_Elements.Is_Empty then
         for Math_Index in
           C.Math_Elements.First_Index .. C.Math_Elements.Last_Index
         loop
            Coyote_GUI.Math_Element.Set_Scale
              (C.Math_Elements (Math_Index).all, C.Math_Scale);
         end loop;
      end if;
   end Set_Font;

   procedure Set_Debug_Logging (C : in out Instance; Enabled : Boolean) is
   begin
      C.Debug_Logging := Enabled;
   end Set_Debug_Logging;

end Coyote_GUI.Conversation_Stack;
