--  Coyote_GUI.Conversation_Stack.Testing body.
--
--  Project: coyote

with Coyote_GUI.Math_Element.Testing;
with Glib;
with Gtk.Bin;
with Gtk.Container;
with Gtk.Flow_Box_Child;
with Gtk.Progress_Bar;
with Gtk.Style_Context;
with Gtk.Text_Buffer;
with Gtk.Text_Iter;
with Gtk.Widget;
with Pango.Context;
with Pango.Font;

package body Coyote_GUI.Conversation_Stack.Testing is

   use type Gtk.Text_Buffer.Gtk_Text_Buffer;
   use type Gtk.Widget.Gtk_Widget;
   use type Gtk.Widget.Widget_List.Glist;
   use type Gtk.Scrolled_Window.Gtk_Scrolled_Window;
   use type Gtk.Button.Gtk_Button;
   use type Gtk.Flow_Box.Gtk_Flow_Box;
   use type Gtk.Flow_Box_Child.Gtk_Flow_Box_Child;
   use type Gtk.Label.Gtk_Label;
   use type Gtk.Progress_Bar.Gtk_Progress_Bar;
   use type Glib.Main.G_Source_Id;
   use type Glib.Main.G_Source;

   function Math_Element_At
     (C : Coyote_GUI.Conversation_Stack.Instance; Index : Positive)
      return Coyote_GUI.Math_Element.Instance_Access
   is
   begin
      if Index <= Natural (C.Math_Elements.Length) then
         return C.Math_Elements (Index);
      end if;
      return null;
   end Math_Element_At;

   function Image_Source_Directory
     (C : Coyote_GUI.Conversation_Stack.Instance) return String
   is
   begin
      return Ada.Strings.Unbounded.To_String (C.Source_Directory);
   end Image_Source_Directory;

   function Has_Exchange
     (C : Coyote_GUI.Conversation_Stack.Instance) return Boolean
   is
   begin
      return C.Has_Exchange;
   end Has_Exchange;

   function Is_Completed
     (C : Coyote_GUI.Conversation_Stack.Instance) return Boolean
   is
   begin
      return C.Completed;
   end Is_Completed;

   function Last_Status
     (C : Coyote_GUI.Conversation_Stack.Instance)
      return Coyote_GUI.Completion_Status
   is
   begin
      return C.Last_Status;
   end Last_Status;

   function Tool_Count
     (C : Coyote_GUI.Conversation_Stack.Instance) return Natural
   is
   begin
      return Natural (C.Tools.Length);
   end Tool_Count;

   function Host_Widget
     (C : Coyote_GUI.Conversation_Stack.Instance)
      return Gtk.Scrolled_Window.Gtk_Scrolled_Window
   is
   begin
      return C.Scroll;
   end Host_Widget;

   function Active_Text_View
     (C : Coyote_GUI.Conversation_Stack.Instance)
      return Gtk.Text_View.Gtk_Text_View
   is
   begin
      return C.Active_View;
   end Active_Text_View;

   function Active_Text
     (C : Coyote_GUI.Conversation_Stack.Instance) return String
   is
      Start_Iter : Gtk.Text_Iter.Gtk_Text_Iter;
      End_Iter   : Gtk.Text_Iter.Gtk_Text_Iter;
   begin
      if C.Active_Text = null then
         return "";
      end if;
      C.Active_Text.Get_Start_Iter (Start_Iter);
      C.Active_Text.Get_End_Iter (End_Iter);
      return C.Active_Text.Get_Text (Start_Iter, End_Iter);
   end Active_Text;

   function Thinking_Text
     (C : Coyote_GUI.Conversation_Stack.Instance) return String
   is
      Start_Iter : Gtk.Text_Iter.Gtk_Text_Iter;
      End_Iter   : Gtk.Text_Iter.Gtk_Text_Iter;
   begin
      if C.Thinking = null then
         return "";
      end if;
      C.Thinking.Get_Start_Iter (Start_Iter);
      C.Thinking.Get_End_Iter (End_Iter);
      return C.Thinking.Get_Text (Start_Iter, End_Iter);
   end Thinking_Text;

   function Response_Box
     (C : Coyote_GUI.Conversation_Stack.Instance) return Gtk.Box.Gtk_Box
   is
   begin
      return C.Response_Box;
   end Response_Box;

   function Response_Stream_Present
     (C : Coyote_GUI.Conversation_Stack.Instance) return Boolean
   is
      Children : Gtk.Widget.Widget_List.Glist;
      Child    : Gtk.Widget.Gtk_Widget;
   begin
      if C.Response_Section = null then
         return False;
      end if;
      Children :=
        Gtk.Container.Get_Children
          (Gtk.Container.Gtk_Container (C.Response_Section));
      Children := Gtk.Widget.Widget_List.First (Children);
      while Children /= Gtk.Widget.Widget_List.Null_List loop
         Child := Gtk.Widget.Widget_List.Get_Data (Children);
         if Child /= null and then Child.Get_Name = "coyote-response-stream"
         then
            return True;
         end if;
         Children := Gtk.Widget.Widget_List.Next (Children);
      end loop;
      return False;
   end Response_Stream_Present;

   function Text_Block_Open
     (C : Coyote_GUI.Conversation_Stack.Instance) return Boolean
   is
   begin
      return C.Text_Open;
   end Text_Block_Open;

   function Response_Text_Has_Style
     (C : Coyote_GUI.Conversation_Stack.Instance) return Boolean
   is
   begin
      return
        C.Active_View /= null
        and then Gtk.Style_Context.Get_Style_Context (C.Active_View).Has_Class
          ("coyote-response-content");
   end Response_Text_Has_Style;

   function Active_Step_Child_Count
     (C : Coyote_GUI.Conversation_Stack.Instance) return Natural
   is
   begin
      if C.Step_Box = null then
         return 0;
      end if;
      return
        Natural
          (Gtk.Widget.Widget_List.Length
             (Gtk.Container.Get_Children
                (Gtk.Container.Gtk_Container (C.Step_Box))));
   end Active_Step_Child_Count;

   function Active_Step_Child_Name
     (C : Coyote_GUI.Conversation_Stack.Instance; Index : Positive)
      return String
   is
      Children : Gtk.Widget.Widget_List.Glist;
      Child    : Gtk.Widget.Gtk_Widget;
   begin
      if C.Step_Box = null then
         return "";
      end if;
      Children :=
        Gtk.Container.Get_Children (Gtk.Container.Gtk_Container (C.Step_Box));
      Children := Gtk.Widget.Widget_List.First (Children);
      for Position in 1 .. Index loop
         exit when Children = Gtk.Widget.Widget_List.Null_List;
         Child := Gtk.Widget.Widget_List.Get_Data (Children);
         if Position = Index and then Child /= null then
            return Child.Get_Name;
         end if;
         Children := Gtk.Widget.Widget_List.Next (Children);
      end loop;
      return "";
   end Active_Step_Child_Name;

   function Active_Step_Child_Text
     (C : Coyote_GUI.Conversation_Stack.Instance; Index : Positive)
      return String
   is
      Children : Gtk.Widget.Widget_List.Glist;
      Child    : Gtk.Widget.Gtk_Widget;
   begin
      if C.Step_Box = null then
         return "";
      end if;
      Children :=
        Gtk.Widget.Widget_List.First
          (Gtk.Container.Get_Children
             (Gtk.Container.Gtk_Container (C.Step_Box)));
      for Position in 1 .. Index loop
         exit when Children = Gtk.Widget.Widget_List.Null_List;
         Child := Gtk.Widget.Widget_List.Get_Data (Children);
         if Position = Index and then Child /= null then
            if Child.Get_Name = "GtkLabel" then
               return Gtk.Label.Gtk_Label (Child).Get_Text;
            end if;
            return "";
         end if;
         Children := Gtk.Widget.Widget_List.Next (Children);
      end loop;
      return "";
   end Active_Step_Child_Text;

   function Text_View_Count
     (C : Coyote_GUI.Conversation_Stack.Instance) return Natural
   is
   begin
      return Natural (C.Text_Views.Length);
   end Text_View_Count;

   function Text_View_Text
     (C : Coyote_GUI.Conversation_Stack.Instance; Index : Positive)
      return String
   is
      Start_Iter : Gtk.Text_Iter.Gtk_Text_Iter;
      End_Iter   : Gtk.Text_Iter.Gtk_Text_Iter;
      View       : Gtk.Text_View.Gtk_Text_View;
      Buffer     : Gtk.Text_Buffer.Gtk_Text_Buffer;
   begin
      if Index <= Natural (C.Text_Views.Length) then
         View := C.Text_Views (Index);
      end if;
      if View = null then
         return "";
      end if;
      Buffer := View.Get_Buffer;
      if Buffer = null then
         return "";
      end if;
      Buffer.Get_Start_Iter (Start_Iter);
      Buffer.Get_End_Iter (End_Iter);
      return Buffer.Get_Text (Start_Iter, End_Iter);
   end Text_View_Text;

   function Table_Count
     (C : Coyote_GUI.Conversation_Stack.Instance) return Natural
   is
   begin
      return Natural (C.Table_Grids.Length);
   end Table_Count;

   function Table_Grid
     (C : Coyote_GUI.Conversation_Stack.Instance; Index : Positive)
      return Gtk.Grid.Gtk_Grid
   is
   begin
      if Index <= Natural (C.Table_Grids.Length) then
         return C.Table_Grids (Index);
      end if;
      return null;
   end Table_Grid;

   function Table_Cell
     (C   : Coyote_GUI.Conversation_Stack.Instance; Table : Positive;
      Row : Positive; Column : Positive) return Gtk.Label.Gtk_Label
   is
      Grid  : constant Gtk.Grid.Gtk_Grid := Table_Grid (C, Table);
      Child : Gtk.Widget.Gtk_Widget;
   begin
      if Grid = null then
         return null;
      end if;
      Child := Grid.Get_Child_At (Glib.Gint (Column - 1), Glib.Gint (Row - 1));
      if Child = null then
         return null;
      end if;
      return Gtk.Label.Gtk_Label (Child);
   end Table_Cell;

   function Math_Area_Visible
     (C : Coyote_GUI.Conversation_Stack.Instance; Index : Positive)
      return Boolean
   is
      Element : constant Coyote_GUI.Math_Element.Instance_Access :=
        Math_Element_At (C, Index);
   begin
      return
        Element /= null
        and then Coyote_GUI.Math_Element.Testing.Area_Visible (Element.all);
   end Math_Area_Visible;

   function Math_Fallback_Visible
     (C : Coyote_GUI.Conversation_Stack.Instance; Index : Positive)
      return Boolean
   is
      Element : constant Coyote_GUI.Math_Element.Instance_Access :=
        Math_Element_At (C, Index);
   begin
      return
        Element /= null
        and then Coyote_GUI.Math_Element.Testing.Fallback_Visible
          (Element.all);
   end Math_Fallback_Visible;

   function Math_Has_Response_Style
     (C : Coyote_GUI.Conversation_Stack.Instance; Index : Positive)
      return Boolean
   is
      Element : constant Coyote_GUI.Math_Element.Instance_Access :=
        Math_Element_At (C, Index);
   begin
      return
        Element /= null
        and then Coyote_GUI.Math_Element.Testing.Has_Response_Style
          (Element.all);
   end Math_Has_Response_Style;

   function Math_Element_Count
     (C : Coyote_GUI.Conversation_Stack.Instance) return Natural
   is
   begin
      return Natural (C.Math_Elements.Length);
   end Math_Element_Count;

   function Math_Source
     (C : Coyote_GUI.Conversation_Stack.Instance; Index : Positive)
      return String
   is
      Element : constant Coyote_GUI.Math_Element.Instance_Access :=
        Math_Element_At (C, Index);
   begin
      if Element = null then
         return "";
      end if;
      return Coyote_GUI.Math_Element.Source (Element.all);
   end Math_Source;

   function Math_Is_Valid
     (C : Coyote_GUI.Conversation_Stack.Instance; Index : Positive)
      return Boolean
   is
      Element : constant Coyote_GUI.Math_Element.Instance_Access :=
        Math_Element_At (C, Index);
   begin
      return
        Element /= null
        and then Coyote_GUI.Math_Element.Is_Valid (Element.all);
   end Math_Is_Valid;

   function Math_Is_Pending
     (C : Coyote_GUI.Conversation_Stack.Instance; Index : Positive)
      return Boolean
   is
      Element : constant Coyote_GUI.Math_Element.Instance_Access :=
        Math_Element_At (C, Index);
   begin
      return
        Element /= null
        and then Coyote_GUI.Math_Element.Is_Pending (Element.all);
   end Math_Is_Pending;

   function Math_Width
     (C : Coyote_GUI.Conversation_Stack.Instance; Index : Positive)
      return Natural
   is
      Element : constant Coyote_GUI.Math_Element.Instance_Access :=
        Math_Element_At (C, Index);
   begin
      if Element = null then
         return 0;
      end if;
      return Coyote_GUI.Math_Element.Width (Element.all);
   end Math_Width;

   function Math_Height
     (C : Coyote_GUI.Conversation_Stack.Instance; Index : Positive)
      return Natural
   is
      Element : constant Coyote_GUI.Math_Element.Instance_Access :=
        Math_Element_At (C, Index);
   begin
      if Element = null then
         return 0;
      end if;
      return Coyote_GUI.Math_Element.Height (Element.all);
   end Math_Height;

   function Math_Scale
     (C : Coyote_GUI.Conversation_Stack.Instance; Index : Positive)
      return Long_Float
   is
      Element : constant Coyote_GUI.Math_Element.Instance_Access :=
        Math_Element_At (C, Index);
   begin
      if Element = null then
         return 0.0;
      end if;
      return Coyote_GUI.Math_Element.Scale (Element.all);
   end Math_Scale;

   function Step_Frame_Count
     (C : Coyote_GUI.Conversation_Stack.Instance) return Natural
   is
   begin
      return Natural (C.Step_Frames.Length);
   end Step_Frame_Count;

   function Active_Step_Frame
     (C : Coyote_GUI.Conversation_Stack.Instance) return Gtk.Frame.Gtk_Frame
   is
   begin
      return C.Step_Frame;
   end Active_Step_Frame;

   function Tool_Flow
     (C : Coyote_GUI.Conversation_Stack.Instance)
      return Gtk.Flow_Box.Gtk_Flow_Box
   is
   begin
      return C.Tool_Flow;
   end Tool_Flow;

   function Tool_Summary
     (C : Coyote_GUI.Conversation_Stack.Instance; Tool_Id : String)
      return String
   is
   begin
      return C.Tool_Summary (Tool_Id);
   end Tool_Summary;

   function Tool_Elapsed_Visible
     (C : Coyote_GUI.Conversation_Stack.Instance; Tool_Id : String)
      return Boolean
   is
   begin
      return C.Tools.Contains (Tool_Id)
        and then C.Tools.Element (Tool_Id).Elapsed.Get_Visible;
   end Tool_Elapsed_Visible;

   function Timer_Active
     (C : Coyote_GUI.Conversation_Stack.Instance) return Boolean
   is
   begin
      return C.Timer_Id /= 0;
   end Timer_Active;

   function Timer_Source_Exists
     (C : Coyote_GUI.Conversation_Stack.Instance) return Boolean
   is
   begin
      return C.Timer_Id /= 0
        and then Glib.Main.Find_Source_By_Id (C.Timer_Id) /= null;
   end Timer_Source_Exists;

   function Tool_Result_Received
     (C : Coyote_GUI.Conversation_Stack.Instance; Tool_Id : String)
      return Boolean
   is
   begin
      return C.Tools.Contains (Tool_Id)
        and then C.Tools.Element (Tool_Id).Result_Received;
   end Tool_Result_Received;

   function Tool_Card_Child_Count
     (C : Coyote_GUI.Conversation_Stack.Instance; Tool_Id : String)
      return Natural
   is
      Children : Gtk.Widget.Widget_List.Glist;
      Count    : Natural := 0;
   begin
      if not C.Tools.Contains (Tool_Id) then
         return 0;
      end if;
      Children := Gtk.Container.Get_Children
        (Gtk.Container.Gtk_Container (C.Tools.Element (Tool_Id).Card_Box));
      Children := Gtk.Widget.Widget_List.First (Children);
      while Children /= Gtk.Widget.Widget_List.Null_List loop
         Count := Count + 1;
         Children := Gtk.Widget.Widget_List.Next (Children);
      end loop;
      return Count;
   end Tool_Card_Child_Count;

   function Tool_Elapsed_Label
     (C : Coyote_GUI.Conversation_Stack.Instance; Tool_Id : String)
      return String
   is
   begin
      if C.Tools.Contains (Tool_Id) then
         return C.Tools.Element (Tool_Id).Elapsed.Get_Text;
      end if;
      return "";
   end Tool_Elapsed_Label;

   function Tool_Status_Label
     (C : Coyote_GUI.Conversation_Stack.Instance; Tool_Id : String)
      return String
   is
   begin
      if C.Tools.Contains (Tool_Id) then
         return C.Tools.Element (Tool_Id).Status.Get_Text;
      end if;
      return "";
   end Tool_Status_Label;

   function Tool_Detail
     (C : Coyote_GUI.Conversation_Stack.Instance; Tool_Id : String)
      return Coyote_GUI.Tool_Info
   is
   begin
      return C.Tool_Detail (Tool_Id);
   end Tool_Detail;

   function Tool_Thumbnail
     (C : Coyote_GUI.Conversation_Stack.Instance; Tool_Id : String)
      return Gtk.Image.Gtk_Image
   is
   begin
      if C.Tools.Contains (Tool_Id) then
         return C.Tools.Element (Tool_Id).Thumbnail;
      end if;
      return null;
   end Tool_Thumbnail;

   function Tool_Image_Fallback_Visible
     (C : Coyote_GUI.Conversation_Stack.Instance; Tool_Id : String)
      return Boolean
   is
      Children : Gtk.Widget.Widget_List.Glist;
      Child    : Gtk.Widget.Gtk_Widget;
   begin
      if not C.Tools.Contains (Tool_Id) then
         return False;
      end if;
      Children := Gtk.Container.Get_Children
        (Gtk.Container.Gtk_Container (C.Tools.Element (Tool_Id).Card_Box));
      Children := Gtk.Widget.Widget_List.First (Children);
      while Children /= Gtk.Widget.Widget_List.Null_List loop
         Child := Gtk.Widget.Widget_List.Get_Data (Children);
         if Child /= null
           and then Child.Get_Name = "coyote-tool-image-fallback"
         then
            return True;
         end if;
         Children := Gtk.Widget.Widget_List.Next (Children);
      end loop;
      return False;
   end Tool_Image_Fallback_Visible;

   function Details_Label
     (C : Coyote_GUI.Conversation_Stack.Instance; Tool_Id : String)
      return String
   is
   begin
      if C.Tools.Contains (Tool_Id) then
         return C.Tools.Element (Tool_Id).Details.Get_Label;
      end if;
      return "";
   end Details_Label;

   function Details_Enabled
     (C : Coyote_GUI.Conversation_Stack.Instance; Tool_Id : String)
      return Boolean
   is
   begin
      if C.Tools.Contains (Tool_Id) then
         return C.Tools.Element (Tool_Id).Details.Get_Sensitive;
      end if;
      return False;
   end Details_Enabled;

   function Abort_Enabled
     (C : Coyote_GUI.Conversation_Stack.Instance; Tool_Id : String)
      return Boolean
   is
   begin
      if C.Tools.Contains (Tool_Id) then
         return C.Tools.Element (Tool_Id).Abort_Button.Get_Sensitive;
      end if;
      return False;
   end Abort_Enabled;

   function Abort_Message_Enabled
     (C : Coyote_GUI.Conversation_Stack.Instance; Tool_Id : String)
      return Boolean
   is
   begin
      if C.Tools.Contains (Tool_Id) then
         return C.Tools.Element (Tool_Id).Abort_Message_Button.Get_Sensitive;
      end if;
      return False;
   end Abort_Message_Enabled;

   function Tool_Action_Box
     (C : Coyote_GUI.Conversation_Stack.Instance; Tool_Id : String)
      return Gtk.Box.Gtk_Box
   is
   begin
      if C.Tools.Contains (Tool_Id) then
         return C.Tools.Element (Tool_Id).Action_Box;
      end if;
      return null;
   end Tool_Action_Box;

   function Footer_Separator
     (C : Coyote_GUI.Conversation_Stack.Instance)
      return Gtk.Separator.Gtk_Separator
   is
   begin
      return C.Footer_Separator;
   end Footer_Separator;

   function Footer_Heading
     (C : Coyote_GUI.Conversation_Stack.Instance) return String
   is
   begin
      if C.Footer_Heading = null then
         return "";
      end if;
      return C.Footer_Heading.Get_Text;
   end Footer_Heading;

   function Footer_Summary
     (C : Coyote_GUI.Conversation_Stack.Instance) return String
   is
   begin
      if C.Footer_Label = null then
         return "";
      end if;
      return C.Footer_Label.Get_Text;
   end Footer_Summary;

   function Footer_Summary_Selectable
     (C : Coyote_GUI.Conversation_Stack.Instance) return Boolean
   is
   begin
      if C.Footer_Label = null then
         return False;
      end if;
      return C.Footer_Label.Get_Selectable;
   end Footer_Summary_Selectable;

   function Field_Cell
     (C : Coyote_GUI.Conversation_Stack.Instance; Index : Positive)
      return Gtk.Widget.Gtk_Widget
   is
      Wrapper : Gtk.Flow_Box_Child.Gtk_Flow_Box_Child;
   begin
      if C.Footer_Fields = null then
         return null;
      end if;
      Wrapper :=
        C.Footer_Fields.Get_Child_At_Index (Glib.Gint (Index - 1));
      if Wrapper = null then
         return null;
      end if;
      return Wrapper.Get_Child;
   end Field_Cell;

   function First_Label
     (Root : Gtk.Widget.Gtk_Widget) return Gtk.Label.Gtk_Label
   is
      use Gtk.Widget.Widget_List;
      Children : Glist;
      Node     : Glist;
      Found    : Gtk.Label.Gtk_Label;
   begin
      if Root = null then
         return null;
      end if;
      if Root.all in Gtk.Label.Gtk_Label_Record'Class then
         return Gtk.Label.Gtk_Label (Root);
      end if;
      if Root.all in Gtk.Container.Gtk_Container_Record'Class then
         Children := Gtk.Container.Gtk_Container (Root).Get_Children;
         Node := First (Children);
         while Node /= Null_List loop
            Found := First_Label (Get_Data (Node));
            if Found /= null then
               Free (Children);
               return Found;
            end if;
            Node := Next (Node);
         end loop;
         Free (Children);
      end if;
      return null;
   end First_Label;

   function First_Label_Except
     (Root : Gtk.Widget.Gtk_Widget;
      Skip : Gtk.Label.Gtk_Label) return Gtk.Label.Gtk_Label
   is
      use Gtk.Widget.Widget_List;
      Children : Glist;
      Node     : Glist;
      Found    : Gtk.Label.Gtk_Label;
   begin
      if Root = null then
         return null;
      end if;
      if Root.all in Gtk.Label.Gtk_Label_Record'Class
        and then Gtk.Label.Gtk_Label (Root) /= Skip
      then
         return Gtk.Label.Gtk_Label (Root);
      end if;
      if Root.all in Gtk.Container.Gtk_Container_Record'Class then
         Children := Gtk.Container.Gtk_Container (Root).Get_Children;
         Node := First (Children);
         while Node /= Null_List loop
            Found := First_Label_Except (Get_Data (Node), Skip);
            if Found /= null then
               Free (Children);
               return Found;
            end if;
            Node := Next (Node);
         end loop;
         Free (Children);
      end if;
      return null;
   end First_Label_Except;

   procedure Count_Progress_Bars
     (Root : Gtk.Widget.Gtk_Widget; Count : in out Natural)
   is
      use Gtk.Widget.Widget_List;
      Children : Glist;
      Node     : Glist;
   begin
      if Root = null then
         return;
      end if;
      if Root.all in Gtk.Progress_Bar.Gtk_Progress_Bar_Record'Class then
         Count := Count + 1;
      end if;
      if Root.all in Gtk.Container.Gtk_Container_Record'Class then
         Children := Gtk.Container.Gtk_Container (Root).Get_Children;
         Node := First (Children);
         while Node /= Null_List loop
            Count_Progress_Bars (Get_Data (Node), Count);
            Node := Next (Node);
         end loop;
         Free (Children);
      end if;
   end Count_Progress_Bars;

   function Find_Progress_Bar
     (Root : Gtk.Widget.Gtk_Widget)
      return Gtk.Progress_Bar.Gtk_Progress_Bar
   is
      use Gtk.Widget.Widget_List;
      Children : Glist;
      Node     : Glist;
      Found    : Gtk.Progress_Bar.Gtk_Progress_Bar;
   begin
      if Root = null then
         return null;
      end if;
      if Root.all in Gtk.Progress_Bar.Gtk_Progress_Bar_Record'Class then
         return Gtk.Progress_Bar.Gtk_Progress_Bar (Root);
      end if;
      if Root.all in Gtk.Container.Gtk_Container_Record'Class then
         Children := Gtk.Container.Gtk_Container (Root).Get_Children;
         Node := First (Children);
         while Node /= Null_List loop
            Found := Find_Progress_Bar (Get_Data (Node));
            if Found /= null then
               Free (Children);
               return Found;
            end if;
            Node := Next (Node);
         end loop;
         Free (Children);
      end if;
      return null;
   end Find_Progress_Bar;

   function Footer_Fields
     (C : Coyote_GUI.Conversation_Stack.Instance)
      return Gtk.Flow_Box.Gtk_Flow_Box
   is
   begin
      return C.Footer_Fields;
   end Footer_Fields;

   function Footer_Field_Count
     (C : Coyote_GUI.Conversation_Stack.Instance) return Natural
   is
      Count : Natural := 0;
   begin
      while Field_Cell (C, Count + 1) /= null loop
         Count := Count + 1;
      end loop;
      return Count;
   end Footer_Field_Count;

   function Footer_Field_Caption
     (C     : Coyote_GUI.Conversation_Stack.Instance;
      Index : Positive) return String
   is
      Cell  : constant Gtk.Widget.Gtk_Widget := Field_Cell (C, Index);
      Label : constant Gtk.Label.Gtk_Label := First_Label (Cell);
   begin
      if Label = null then
         return "";
      end if;
      return Label.Get_Text;
   end Footer_Field_Caption;

   function Footer_Field_Value
     (C       : Coyote_GUI.Conversation_Stack.Instance;
      Caption : String) return String
   is
   begin
      for Index in 1 .. Footer_Field_Count (C) loop
         if Footer_Field_Caption (C, Index) = Caption & ":" then
            declare
               Cell  : constant Gtk.Widget.Gtk_Widget := Field_Cell (C, Index);
               Skip  : constant Gtk.Label.Gtk_Label := First_Label (Cell);
               Value : constant Gtk.Label.Gtk_Label :=
                 First_Label_Except (Cell, Skip);
            begin
               if Value /= null then
                  return Value.Get_Text;
               end if;
            end;
         end if;
      end loop;
      return "";
   end Footer_Field_Value;

   --  Locate the meter belonging to the footer field with the given caption.
   --  Caption lookup keeps the context and cache meters distinct when only
   --  one of them is present.
   function Footer_Meter_With_Caption
     (C       : Coyote_GUI.Conversation_Stack.Instance;
      Caption : String) return Gtk.Progress_Bar.Gtk_Progress_Bar
   is
      Cell : Gtk.Widget.Gtk_Widget;
   begin
      if C.Footer_Fields = null then
         return null;
      end if;
      for Index in 1 .. Footer_Field_Count (C) loop
         if Footer_Field_Caption (C, Index) = Caption & ":" then
            Cell := Field_Cell (C, Index);
            return Find_Progress_Bar (Cell);
         end if;
      end loop;
      return null;
   end Footer_Meter_With_Caption;

   function Footer_Context_Meter
     (C : Coyote_GUI.Conversation_Stack.Instance)
      return Gtk.Progress_Bar.Gtk_Progress_Bar is
   begin
      return Footer_Meter_With_Caption (C, "Context used");
   end Footer_Context_Meter;

   function Footer_Context_Readout
     (C : Coyote_GUI.Conversation_Stack.Instance)
      return Gtk.Label.Gtk_Label
   is
      Meter : constant Gtk.Progress_Bar.Gtk_Progress_Bar :=
        Footer_Context_Meter (C);
   begin
      if Meter = null then
         return null;
      end if;
      return First_Label (Meter.Get_Parent);
   end Footer_Context_Readout;

   function Footer_Cache_Meter
     (C : Coyote_GUI.Conversation_Stack.Instance)
      return Gtk.Progress_Bar.Gtk_Progress_Bar is
   begin
      return Footer_Meter_With_Caption (C, "Cache reuse rate");
   end Footer_Cache_Meter;

   function Footer_Cache_Readout
     (C : Coyote_GUI.Conversation_Stack.Instance)
      return Gtk.Label.Gtk_Label
   is
      Meter : constant Gtk.Progress_Bar.Gtk_Progress_Bar :=
        Footer_Cache_Meter (C);
   begin
      if Meter = null then
         return null;
      end if;
      return First_Label (Meter.Get_Parent);
   end Footer_Cache_Readout;

   function Footer_Progress_Bar_Count
     (C : Coyote_GUI.Conversation_Stack.Instance) return Natural
   is
      Count : Natural := 0;
   begin
      if C.Footer_Fields /= null then
         Count_Progress_Bars
           (Gtk.Widget.Gtk_Widget (C.Footer_Fields), Count);
      end if;
      return Count;
   end Footer_Progress_Bar_Count;

   function Footer_Field_Row
     (C     : Coyote_GUI.Conversation_Stack.Instance;
      Index : Positive) return Glib.Gint
   is
      Wrapper    : Gtk.Flow_Box_Child.Gtk_Flow_Box_Child;
      Allocation : Gtk.Widget.Gtk_Allocation;
   begin
      if C.Footer_Fields = null then
         return 0;
      end if;
      Wrapper :=
        C.Footer_Fields.Get_Child_At_Index (Glib.Gint (Index - 1));
      if Wrapper = null then
         return 0;
      end if;
      Wrapper.Get_Allocation (Allocation);
      return Allocation.Y;
   end Footer_Field_Row;

   function Footer_Row_Count
     (C : Coyote_GUI.Conversation_Stack.Instance) return Natural
   is
      use type Glib.Gint;
      Rows : Natural := 0;
   begin
      for Index in 1 .. Footer_Field_Count (C) loop
         declare
            Seen : Boolean := False;
         begin
            for Previous in 1 .. Index - 1 loop
               if Footer_Field_Row (C, Index) =
                 Footer_Field_Row (C, Previous)
               then
                  Seen := True;
               end if;
            end loop;
            if not Seen then
               Rows := Rows + 1;
            end if;
         end;
      end loop;
      return Rows;
   end Footer_Row_Count;

   function Footer_Field_Focusable
     (C     : Coyote_GUI.Conversation_Stack.Instance;
      Index : Positive) return Boolean
   is
      Wrapper : Gtk.Flow_Box_Child.Gtk_Flow_Box_Child;
   begin
      if C.Footer_Fields = null then
         return False;
      end if;
      Wrapper :=
        C.Footer_Fields.Get_Child_At_Index (Glib.Gint (Index - 1));
      if Wrapper = null then
         return False;
      end if;
      return Wrapper.Get_Can_Focus;
   end Footer_Field_Focusable;

   function Footer_Heading_Font_Size
     (C : Coyote_GUI.Conversation_Stack.Instance) return Glib.Gint
   is
   begin
      if C.Footer_Heading = null then
         return 0;
      end if;
      declare
         Context : constant Pango.Context.Pango_Context :=
           C.Footer_Heading.Get_Pango_Context;
      begin
         return Pango.Font.Get_Size
           (Pango.Context.Get_Font_Description (Context));
      end;
   end Footer_Heading_Font_Size;

   --  Collect every Fork-labelled button in the transcript widget tree in
   --  display order (container children are kept in packing order).
   procedure Collect_Fork_Buttons
     (Root    : Gtk.Widget.Gtk_Widget;
      Buttons : in out Gtk.Widget.Widget_List.Glist)
   is
      use Gtk.Widget.Widget_List;
      Children : Glist;
      Node     : Glist;
   begin
      if Root = null then
         return;
      end if;
      if Root.all in Gtk.Button.Gtk_Button_Record'Class then
         if Gtk.Button.Gtk_Button (Root).Get_Label = "Fork" then
            Append (Buttons, Root);
         end if;
      end if;
      if Root.all in Gtk.Container.Gtk_Container_Record'Class then
         Children := Gtk.Container.Gtk_Container (Root).Get_Children;
         Node     := First (Children);
         while Node /= Null_List loop
            Collect_Fork_Buttons (Get_Data (Node), Buttons);
            Node := Next (Node);
         end loop;
         Free (Children);
      end if;
   end Collect_Fork_Buttons;

   function Fork_Button_Count
     (C : Coyote_GUI.Conversation_Stack.Instance) return Natural
   is
      use Gtk.Widget.Widget_List;
      Buttons : Glist  := Null_List;
      Count   : Natural := 0;
      Node    : Glist;
   begin
      if C.Host = null then
         return 0;
      end if;
      Collect_Fork_Buttons (Gtk.Widget.Gtk_Widget (C.Host), Buttons);
      Node := First (Buttons);
      while Node /= Null_List loop
         Count := Count + 1;
         Node  := Next (Node);
      end loop;
      Free (Buttons);
      return Count;
   end Fork_Button_Count;

   function Fork_Button
     (C     : Coyote_GUI.Conversation_Stack.Instance;
      Index : Positive := 1) return Gtk.Button.Gtk_Button
   is
      use Gtk.Widget.Widget_List;
      Buttons : Glist  := Null_List;
      Node    : Glist;
      Count   : Natural := 0;
      Found   : Gtk.Button.Gtk_Button := null;
   begin
      if C.Host = null then
         return null;
      end if;
      Collect_Fork_Buttons (Gtk.Widget.Gtk_Widget (C.Host), Buttons);
      Node := First (Buttons);
      while Node /= Null_List loop
         Count := Count + 1;
         if Count = Index then
            Found := Gtk.Button.Gtk_Button (Get_Data (Node));
            exit;
         end if;
         Node := Next (Node);
      end loop;
      Free (Buttons);
      return Found;
   end Fork_Button;

   function Viewport_Adjustment
     (C : Coyote_GUI.Conversation_Stack.Instance)
      return Gtk.Adjustment.Gtk_Adjustment
   is
   begin
      if C.Scroll = null then
         return null;
      end if;
      return C.Scroll.Get_Vadjustment;
   end Viewport_Adjustment;

   function Snap_Held
     (C : Coyote_GUI.Conversation_Stack.Instance) return Boolean is
   begin
      return C.Press_Button /= null;
   end Snap_Held;

   function Step_Open
     (C : Coyote_GUI.Conversation_Stack.Instance) return Boolean
   is
   begin
      return C.Step_Open;
   end Step_Open;

end Coyote_GUI.Conversation_Stack.Testing;
