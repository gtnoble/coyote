--  Coyote_GUI.Conversation_Stack.Testing — test accessors.
--
--  Project: coyote

with Glib;
with Gtk.Adjustment;
with Gtk.Button;
with Gtk.Box;
with Gtk.Flow_Box;
with Gtk.Frame;
with Gtk.Grid;
with Gtk.Label;
with Gtk.Image;
with Gtk.Progress_Bar;
with Gtk.Scrolled_Window;
with Gtk.Separator;
with Gtk.Text_View;

package Coyote_GUI.Conversation_Stack.Testing is

   function Image_Source_Directory
     (C : Coyote_GUI.Conversation_Stack.Instance) return String;

   function Has_Exchange
     (C : Coyote_GUI.Conversation_Stack.Instance) return Boolean;

   function Is_Completed
     (C : Coyote_GUI.Conversation_Stack.Instance) return Boolean;

   function Last_Status
     (C : Coyote_GUI.Conversation_Stack.Instance)
      return Coyote_GUI.Completion_Status;

   function Tool_Count
     (C : Coyote_GUI.Conversation_Stack.Instance) return Natural;

   function Host_Widget
     (C : Coyote_GUI.Conversation_Stack.Instance)
      return Gtk.Scrolled_Window.Gtk_Scrolled_Window;

   function Active_Text_View
     (C : Coyote_GUI.Conversation_Stack.Instance)
      return Gtk.Text_View.Gtk_Text_View;

   function Active_Text
     (C : Coyote_GUI.Conversation_Stack.Instance) return String;

   function Thinking_Text
     (C : Coyote_GUI.Conversation_Stack.Instance) return String;

   function Response_Stream_Present
     (C : Coyote_GUI.Conversation_Stack.Instance) return Boolean;

   function Text_Block_Open
     (C : Coyote_GUI.Conversation_Stack.Instance) return Boolean;

   function Response_Box
     (C : Coyote_GUI.Conversation_Stack.Instance) return Gtk.Box.Gtk_Box;

   function Response_Text_Has_Style
     (C : Coyote_GUI.Conversation_Stack.Instance) return Boolean;

   function Active_Step_Child_Count
     (C : Coyote_GUI.Conversation_Stack.Instance) return Natural;

   function Active_Step_Child_Name
     (C     : Coyote_GUI.Conversation_Stack.Instance;
      Index : Positive) return String;

   function Active_Step_Child_Text
     (C     : Coyote_GUI.Conversation_Stack.Instance;
      Index : Positive) return String;

   function Text_View_Count
     (C : Coyote_GUI.Conversation_Stack.Instance) return Natural;

   function Text_View_Text
     (C     : Coyote_GUI.Conversation_Stack.Instance;
      Index : Positive) return String;

   function Table_Count
     (C : Coyote_GUI.Conversation_Stack.Instance) return Natural;

   function Table_Grid
     (C     : Coyote_GUI.Conversation_Stack.Instance;
      Index : Positive)
      return Gtk.Grid.Gtk_Grid;

   function Table_Cell
     (C      : Coyote_GUI.Conversation_Stack.Instance;
      Table  : Positive;
      Row    : Positive;
      Column : Positive)
      return Gtk.Label.Gtk_Label;

   function Math_Area_Visible
     (C     : Coyote_GUI.Conversation_Stack.Instance;
      Index : Positive)
      return Boolean;

   function Math_Fallback_Visible
     (C     : Coyote_GUI.Conversation_Stack.Instance;
      Index : Positive)
      return Boolean;

   function Math_Has_Response_Style
     (C     : Coyote_GUI.Conversation_Stack.Instance;
      Index : Positive)
      return Boolean;

   function Math_Element_Count
     (C : Coyote_GUI.Conversation_Stack.Instance) return Natural;

   function Math_Source
     (C     : Coyote_GUI.Conversation_Stack.Instance;
      Index : Positive)
      return String;

   function Math_Is_Valid
     (C     : Coyote_GUI.Conversation_Stack.Instance;
      Index : Positive)
      return Boolean;

   function Math_Is_Pending
     (C     : Coyote_GUI.Conversation_Stack.Instance;
      Index : Positive)
      return Boolean;

   function Math_Width
     (C     : Coyote_GUI.Conversation_Stack.Instance;
      Index : Positive)
      return Natural;

   function Math_Height
     (C     : Coyote_GUI.Conversation_Stack.Instance;
      Index : Positive)
      return Natural;

   function Math_Scale
     (C     : Coyote_GUI.Conversation_Stack.Instance;
      Index : Positive)
      return Long_Float;

   function Step_Frame_Count
     (C : Coyote_GUI.Conversation_Stack.Instance) return Natural;

   function Active_Step_Frame
     (C : Coyote_GUI.Conversation_Stack.Instance) return Gtk.Frame.Gtk_Frame;

   function Tool_Flow
     (C : Coyote_GUI.Conversation_Stack.Instance)
      return Gtk.Flow_Box.Gtk_Flow_Box;

   function Tool_Summary
     (C       : Coyote_GUI.Conversation_Stack.Instance;
      Tool_Id : String)
      return String;

   function Tool_Elapsed_Visible
     (C : Coyote_GUI.Conversation_Stack.Instance;
      Tool_Id : String) return Boolean;

   function Timer_Active
     (C : Coyote_GUI.Conversation_Stack.Instance) return Boolean;

   function Timer_Source_Exists
     (C : Coyote_GUI.Conversation_Stack.Instance) return Boolean;

   function Tool_Result_Received
     (C : Coyote_GUI.Conversation_Stack.Instance; Tool_Id : String)
      return Boolean;

   function Tool_Card_Child_Count
     (C : Coyote_GUI.Conversation_Stack.Instance; Tool_Id : String)
      return Natural;

   function Tool_Elapsed_Label
     (C : Coyote_GUI.Conversation_Stack.Instance;
      Tool_Id : String) return String;

   function Tool_Status_Label
     (C       : Coyote_GUI.Conversation_Stack.Instance;
      Tool_Id : String)
      return String;

   function Tool_Detail
     (C       : Coyote_GUI.Conversation_Stack.Instance;
      Tool_Id : String)
      return Coyote_GUI.Tool_Info;

   function Tool_Thumbnail
     (C       : Coyote_GUI.Conversation_Stack.Instance;
      Tool_Id : String)
      return Gtk.Image.Gtk_Image;

   function Tool_Image_Fallback_Visible
     (C       : Coyote_GUI.Conversation_Stack.Instance;
      Tool_Id : String)
      return Boolean;

   function Details_Label
     (C       : Coyote_GUI.Conversation_Stack.Instance;
      Tool_Id : String)
      return String;

   function Details_Enabled
     (C       : Coyote_GUI.Conversation_Stack.Instance;
      Tool_Id : String)
      return Boolean;

   function Abort_Enabled
     (C       : Coyote_GUI.Conversation_Stack.Instance;
      Tool_Id : String)
      return Boolean;

   function Abort_Message_Enabled
     (C       : Coyote_GUI.Conversation_Stack.Instance;
      Tool_Id : String)
      return Boolean;

   function Tool_Action_Box
     (C       : Coyote_GUI.Conversation_Stack.Instance;
      Tool_Id : String)
      return Gtk.Box.Gtk_Box;

   function Footer_Separator
     (C : Coyote_GUI.Conversation_Stack.Instance)
      return Gtk.Separator.Gtk_Separator;

   function Footer_Heading
     (C : Coyote_GUI.Conversation_Stack.Instance) return String;

   function Footer_Summary
     (C : Coyote_GUI.Conversation_Stack.Instance) return String;

   function Footer_Summary_Selectable
     (C : Coyote_GUI.Conversation_Stack.Instance) return Boolean;

   --  Latest structured transcript footer (Append_Turn_Footer Data), if any.
   --  A legacy text footer leaves this null.
   function Footer_Fields
     (C : Coyote_GUI.Conversation_Stack.Instance)
      return Gtk.Flow_Box.Gtk_Flow_Box;

   function Footer_Field_Count
     (C : Coyote_GUI.Conversation_Stack.Instance) return Natural;

   function Footer_Field_Caption
     (C     : Coyote_GUI.Conversation_Stack.Instance;
      Index : Positive) return String;

   --  Return the value text for the field named Caption (without its colon).
   function Footer_Field_Value
     (C       : Coyote_GUI.Conversation_Stack.Instance;
      Caption : String) return String;

   function Footer_Context_Meter
     (C : Coyote_GUI.Conversation_Stack.Instance)
      return Gtk.Progress_Bar.Gtk_Progress_Bar;

   function Footer_Context_Readout
     (C : Coyote_GUI.Conversation_Stack.Instance)
      return Gtk.Label.Gtk_Label;

   --  Final Turn summary cache reuse meter and its overlaid readout.  Null
   --  when the footer omitted the field (Step summary, missing pair, or a
   --  zero normalized input total).
   function Footer_Cache_Meter
     (C : Coyote_GUI.Conversation_Stack.Instance)
      return Gtk.Progress_Bar.Gtk_Progress_Bar;

   function Footer_Cache_Readout
     (C : Coyote_GUI.Conversation_Stack.Instance)
      return Gtk.Label.Gtk_Label;

   function Footer_Progress_Bar_Count
     (C : Coyote_GUI.Conversation_Stack.Instance) return Natural;

   --  Allocation row of a footer cell. Distinct rows indicate wrapping.
   function Footer_Field_Row
     (C     : Coyote_GUI.Conversation_Stack.Instance;
      Index : Positive) return Glib.Gint;

   function Footer_Row_Count
     (C : Coyote_GUI.Conversation_Stack.Instance) return Natural;

   function Footer_Field_Focusable
     (C     : Coyote_GUI.Conversation_Stack.Instance;
      Index : Positive) return Boolean;

   --  Footer heading font size in Pango units; zero when no heading exists.
   function Footer_Heading_Font_Size
     (C : Coyote_GUI.Conversation_Stack.Instance) return Glib.Gint;

   --  Return the number of Fork buttons in the transcript.  Each fork
   --  strip owns its own button (PCR-162); Index counts them in display
   --  order, top to bottom.
   function Fork_Button_Count
     (C : Coyote_GUI.Conversation_Stack.Instance) return Natural;

   --  Return the Index'th Fork button in display order (default: first).
   function Fork_Button
     (C     : Coyote_GUI.Conversation_Stack.Instance;
      Index : Positive := 1) return Gtk.Button.Gtk_Button;

   --  Return the adjustment of the outer conversation viewport.
   function Viewport_Adjustment
     (C : Coyote_GUI.Conversation_Stack.Instance)
      return Gtk.Adjustment.Gtk_Adjustment;

   --  True while an action-button press holds snapping (PCR-162).
   function Snap_Held
     (C : Coyote_GUI.Conversation_Stack.Instance) return Boolean;

   function Step_Open
     (C : Coyote_GUI.Conversation_Stack.Instance) return Boolean;

end Coyote_GUI.Conversation_Stack.Testing;
