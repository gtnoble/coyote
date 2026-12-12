--  Coyote_GUI.Conversation_Stack — native GTK conversation presentation.
--
--  Owns one outer scrolled window and one vertical exchange host.  All
--  operations are called from the GTK main-loop thread.
--
--  Project: coyote

with Ada.Containers.Indefinite_Hashed_Maps;
with Ada.Real_Time;
with Ada.Containers.Vectors;
with Ada.Strings.Hash;
with LLM.Types;
with Ada.Strings.Unbounded;
with Cairo;
with Coyote_GUI;
with Coyote_GUI.Math_Element;
with Coyote_GUI.Navigation;
with Coyote_GUI.Rich_Text;
with Coyote_GUI.Text_Safety;
with Coyote_GUI.Tool_Detail_Window;
with Coyote_Turn_Summaries;
with Glib;
with Glib.Main;
with Gtk.Box;
with Gtk.Css_Provider;
with Gtk.Frame;
with Gtk.Flow_Box;
with Gtk.Button;
with Gtk.Grid;
with Gtk.Image;
with Gtk.Label;
with Gtk.Scrolled_Window;
with Gtk.Separator;
with Gtk.Text_Buffer;
with Gtk.Text_Mark;
with Gtk.Text_Tag;
with Gtk.Text_View;
with Gtk.Window;
with Gtk.Widget;
with Pango.Font;

package Coyote_GUI.Conversation_Stack is

   use type Gtk.Box.Gtk_Box;
   use type Gtk.Frame.Gtk_Frame;
   use type Gtk.Grid.Gtk_Grid;
   use type Gtk.Label.Gtk_Label;
   use type Gtk.Text_View.Gtk_Text_View;
   use type Gtk.Text_Tag.Gtk_Text_Tag;
   use type Coyote_GUI.Math_Element.Instance_Access;
   type Instance is tagged limited private;

   procedure Create
     (C           : in out Instance;
      Main_Window :        not null access Gtk.Window.Gtk_Window_Record'Class);
   function Widget
     (C : Instance) return Gtk.Scrolled_Window.Gtk_Scrolled_Window;
   procedure Clear (C : in out Instance);

   --  Callback invoked by a native Fork button on the GTK main-loop thread.
   type Fork_Handler is
     access procedure (UUID : String; Turn_N : Positive; Step_N : Natural);

   --  Register the callback used by native fork buttons.
   procedure Set_Fork_Handler (C : in out Instance; Handler : Fork_Handler);

   --  Register the callback used by native tool actions.
   procedure Set_Tool_Image_Handler
     (C : in out Instance; Handler : Tool_Detail_Window.Image_Handler;
      Binding : Natural);
   procedure Set_Response_Image_Handler
     (C : in out Instance; Handler : Rich_Text.Image_Handler);
   --  Recording is borrowed for the duration of the callback. On failure,
   --  Recording is null and Error describes why nothing was captured.
   type Response_Capture_Handler is access procedure
     (Parent : Gtk.Window.Gtk_Window; Binding : Natural;
      Recording : Cairo.Cairo_Surface; Width, Height : Natural;
      Error : String);
   procedure Set_Response_Capture_Handler
     (C : in out Instance; Handler : Response_Capture_Handler);
   procedure Set_Tool_Action_Handler
     (C : in out Instance; Handler : Coyote_GUI.Tool_Action_Handler);

   function Selected_Tool_Id (C : Instance) return String;

   procedure Begin_Request
     (C : in out Instance; Text : String; Kind : Coyote_GUI.Request_Kind);

   procedure Append_Text (C : in out Instance; Text : String);
   procedure End_Text_Block (C : in out Instance);
   procedure End_Response (C : in out Instance);
   procedure End_Step (C : in out Instance);
   procedure Begin_Thinking (C : in out Instance);
   procedure Append_Thinking (C : in out Instance; Text : String);
   procedure End_Thinking (C : in out Instance);

   --  At_Time is a monotonic event time for elapsed-time accounting. Queued
   --  and terminal history cards do not accrue elapsed duration. Status and
   --  End events freeze the first terminal time; Refresh_Tool_Times accepts
   --  a monotonic timestamp and displays whole elapsed seconds.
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
      At_Time          :        Ada.Real_Time.Time := Ada.Real_Time.Clock);

   procedure Set_Tool_Status
     (C : in out Instance;
      Tool_Id : String;
      Status : Coyote_GUI.Tool_Status;
      At_Time : Ada.Real_Time.Time := Ada.Real_Time.Clock);

   procedure End_Tool
     (C          : in out Instance;
      Tool_Id    :        String;
      Status     :        Coyote_GUI.Tool_End_Status;
      Result     :        String;
      Media_Type :        String := "";
      At_Time    :        Ada.Real_Time.Time := Ada.Real_Time.Clock);

   procedure Append_Notice
     (C : in out Instance; Kind : Coyote_GUI.Notice_Kind; Text : String);

   --  Render snapshot metrics, or use Summary for a legacy text footer.
   procedure Append_Turn_Footer
     (C       : in out Instance;
      Text    :        String;
      Kind    :        Coyote_GUI.Footer_Kind;
      Summary :        String := "";
      Data    :        Coyote_Turn_Summaries.Snapshot := (others => <>));

   type Show_Revision_Handler is access procedure (Drawing_Id, Revision_Id : String);
   procedure Append_User_Image
     (C : in out Instance; Image : LLM.Types.User_Image; Number : Positive;
      Handler : Show_Revision_Handler);

   procedure Append_Fork_Action
     (C      : in out Instance;
      Label  :        String;
      UUID   :        String;
      Turn_N :        Positive;
      Step_N :        Natural);

   procedure Complete_Request
     (C        : in out Instance;
      Status   :        Coyote_GUI.Completion_Status;
      At_Time  :        Ada.Real_Time.Time := Ada.Real_Time.Clock);

   --  Refresh running tool labels from a monotonic timestamp. When omitted,
   --  the current monotonic clock is used; elapsed values are whole seconds.
   procedure Refresh_Tool_Times
     (C : in out Instance;
      At_Time : Ada.Real_Time.Time := Ada.Real_Time.Clock);

   --  Return the compact summary rendered for Tool_Id.
   function Tool_Summary (C : Instance; Tool_Id : String) return String;

   --  Return the complete detail payload for Tool_Id in the active request.
   function Tool_Detail
     (C : Instance; Tool_Id : String) return Coyote_GUI.Tool_Info;

   --  Follow mode: while enabled (the View > Auto-scroll preference),
   --  new content keeps the conversation view at the bottom.  Snapping is
   --  suppressed while an action-button press is in progress so content
   --  motion cannot destroy a click gesture (PCR-162), and while a search
   --  is active so match navigation keeps its position.
   procedure Set_Following (C : in out Instance; Enabled : Boolean);
   function Following (C : Instance) return Boolean;

   --  While a search is active the viewport is left to the search
   --  navigation; follow-mode snapping pauses and resumes on release.
   procedure Set_Searching (C : in out Instance; Active : Boolean);

   --  Snap to the bottom when follow mode, search and gesture state
   --  permit it.
   procedure Scroll_To_End (C : in out Instance);

   --  Move the outer conversation viewport without changing widget focus.
   procedure Move_Viewport
     (C : in out Instance; Move : Coyote_GUI.Navigation.Movement);

   --  Search user, assistant, and thinking text.
   --  Return the current match count.
   function Set_Search_Query (C : in out Instance; Query : String)
     return Natural;
   procedure Search_Next (C : in out Instance);
   procedure Search_Previous (C : in out Instance);
   procedure Clear_Search (C : in out Instance);
   function Search_Match_Count (C : Instance) return Natural;
   procedure Focus_Search_Result (C : in out Instance);

   --  Return whether focus belongs to a conversation text component.
   function Has_Focus (C : Instance) return Boolean;

   function Has_Selection (C : Instance) return Boolean;
   procedure Copy_Selection (C : in out Instance);
   procedure Select_All (C : in out Instance);
   procedure Clear_Selection (C : in out Instance);
   --  Enable or disable Markdown rendering for completed response blocks.
   procedure Set_Render_Markdown (C : in out Instance; Enabled : Boolean);
   function Get_Render_Markdown (C : Instance) return Boolean;

   procedure Set_Font
     (C          : in out Instance;
      Desc       :        Pango.Font.Pango_Font_Description;
      Math_Scale :        Long_Float := 1.0);
   procedure Set_Debug_Logging (C : in out Instance; Enabled : Boolean);

   --  Resolve local assistant images beneath this session's source directory.
   --  Empty disables image loading. Clear preserves this explicit context.
   procedure Set_Source_Directory (C : in out Instance; Directory : String);

private

   type Tool_Entry is record
      Summary_Text         : Ada.Strings.Unbounded.Unbounded_String;
      Status               : Gtk.Label.Gtk_Label;
      Elapsed              : Gtk.Label.Gtk_Label;
      Elapsed_Key          : Gtk.Label.Gtk_Label;
      Started_At           : Ada.Real_Time.Time := Ada.Real_Time.Time_First;
      Ended_At             : Ada.Real_Time.Time := Ada.Real_Time.Time_First;
      Result_Received      : Boolean := False;
      Last_Elapsed_Second  : Natural := Natural'Last;
      Details              : Gtk.Button.Gtk_Button;
      Abort_Button         : Gtk.Button.Gtk_Button;
      Abort_Message_Button : Gtk.Button.Gtk_Button;
      Action_Box           : Gtk.Box.Gtk_Box;
      Card_Box             : Gtk.Box.Gtk_Box;
      Thumbnail            : Gtk.Image.Gtk_Image;
      Detail_Index         : Positive;
      Canvas_Binding       : Natural;
   end record;

   package Tool_Detail_Vectors is new Ada.Containers.Vectors
     (Index_Type => Positive, Element_Type => Coyote_GUI.Tool_Info);

   package Tool_Maps is new Ada.Containers.Indefinite_Hashed_Maps
     (Key_Type        => String,
      Element_Type    => Tool_Entry,
      Hash            => Ada.Strings.Hash,
      Equivalent_Keys => "=");

   package Exchange_Vectors is new Ada.Containers.Vectors
     (Index_Type => Positive, Element_Type => Gtk.Box.Gtk_Box);

   package Frame_Vectors is new Ada.Containers.Vectors
     (Index_Type => Positive, Element_Type => Gtk.Frame.Gtk_Frame);

   package Text_View_Vectors is new Ada.Containers.Vectors
     (Index_Type => Positive, Element_Type => Gtk.Text_View.Gtk_Text_View);

   type Search_Match is record
      View       : Gtk.Text_View.Gtk_Text_View;
      Start_Char : Glib.Gint := 0;
      End_Char   : Glib.Gint := 0;
   end record;

   package Search_Match_Vectors is new Ada.Containers.Vectors
     (Index_Type => Positive, Element_Type => Search_Match);

   package Search_Tag_Vectors is new Ada.Containers.Vectors
     (Index_Type => Positive, Element_Type => Gtk.Text_Tag.Gtk_Text_Tag);

   package Math_Element_Vectors is new Ada.Containers.Vectors
     (Index_Type   => Positive,
      Element_Type => Coyote_GUI.Math_Element.Instance_Access);

   package Table_Grid_Vectors is new Ada.Containers.Vectors
     (Index_Type => Positive, Element_Type => Gtk.Grid.Gtk_Grid);

   package Table_Cell_Vectors is new Ada.Containers.Vectors
     (Index_Type => Positive, Element_Type => Gtk.Label.Gtk_Label);

   package Response_Widgets is new Ada.Containers.Vectors
     (Index_Type => Positive, Element_Type => Gtk.Widget.Gtk_Widget,
      "=" => Gtk.Widget."=");

   type Instance is tagged limited record
      Scroll              : Gtk.Scrolled_Window.Gtk_Scrolled_Window;
      Main_Window         : Gtk.Window.Gtk_Window;
      Host                : Gtk.Box.Gtk_Box;
      Exchange            : Gtk.Box.Gtk_Box;
      Exchanges           : Exchange_Vectors.Vector;
      Step_Frame          : Gtk.Frame.Gtk_Frame;
      Step_Box            : Gtk.Box.Gtk_Box;
      Tool_Flow           : Gtk.Flow_Box.Gtk_Flow_Box;
      Step_Frames         : Frame_Vectors.Vector;
      Active_Text         : Gtk.Text_Buffer.Gtk_Text_Buffer;
      Active_View         : Gtk.Text_View.Gtk_Text_View;
      Response_Section    : Gtk.Box.Gtk_Box;
      Response_Box        : Gtk.Box.Gtk_Box;
      First_Response_Section : Gtk.Box.Gtk_Box;
      Response_Blocks     : Response_Widgets.Vector;
      Response_Binding    : Natural := 0;
      On_Response_Capture : Response_Capture_Handler;
      Capture_Blocks      : Response_Widgets.Vector;
      Capture_Binding     : Natural := 0;
      Capture_Timer       : Glib.Main.G_Source_Id := 0;
      Capture_Deadline    : Ada.Real_Time.Time := Ada.Real_Time.Time_First;
      Capture_Ready       : Boolean := False;
      Stream_Mark         : Gtk.Text_Mark.Gtk_Text_Mark;
      Stream_Buf          : Ada.Strings.Unbounded.Unbounded_String;
      Response_Decoder    : Coyote_GUI.Text_Safety.Stream;
      Thinking_Decoder    : Coyote_GUI.Text_Safety.Stream;
      Response_Font       : Ada.Strings.Unbounded.Unbounded_String;
      Source_Directory    : Ada.Strings.Unbounded.Unbounded_String;
      Images_Remaining    : Natural := 16;
      Text_Views          : Text_View_Vectors.Vector;
      Search_Tags         : Search_Tag_Vectors.Vector;
      Search_Matches      : Search_Match_Vectors.Vector;
      Search_Query        : Ada.Strings.Unbounded.Unbounded_String;
      Search_Index        : Natural := 0;
      Math_Elements       : Math_Element_Vectors.Vector;
      Table_Grids         : Table_Grid_Vectors.Vector;
      Table_Cells         : Table_Cell_Vectors.Vector;
      Math_Scale          : Long_Float                   := 1.0;
      Thinking            : Gtk.Text_Buffer.Gtk_Text_Buffer;
      Thinking_View       : Gtk.Text_View.Gtk_Text_View;
      --  Events resolve tool IDs within the active request. The details
      --  vector is indexed by card and lasts as long as the transcript.
      Tools               : Tool_Maps.Map;
      Tool_Details        : Tool_Detail_Vectors.Vector;
      Timer_Id            : Glib.Main.G_Source_Id := 0;
      Tool_Action_Handler : Coyote_GUI.Tool_Action_Handler;
      Tool_Image_Handler  : Tool_Detail_Window.Image_Handler;
      Response_Image_Handler : Rich_Text.Image_Handler;
      Canvas_Image_Binding  : Natural := 0;
      Selected_Tool       : Ada.Strings.Unbounded.Unbounded_String;
      Has_Exchange        : Boolean                      := False;
      Step_Open           : Boolean                      := False;
      Footer_Pending      : Boolean                      := False;
      Step_Number         : Natural                      := 0;
      Text_Open           : Boolean                      := False;
      Thinking_Open       : Boolean                      := False;
      Completed           : Boolean                      := False;
      Last_Status : Coyote_GUI.Completion_Status := Coyote_GUI.Completed;
      Debug_Logging       : Boolean                      := False;
      Fork_Callback       : Fork_Handler;
      Render_Markdown     : Boolean                      := True;
      Footer_Separator    : Gtk.Separator.Gtk_Separator;
      Footer_Heading      : Gtk.Label.Gtk_Label;
      Footer_Label        : Gtk.Label.Gtk_Label;
      Footer_Fields       : Gtk.Flow_Box.Gtk_Flow_Box;
      Footer_Style        : Gtk.Css_Provider.Gtk_Css_Provider;
      --  Follow mode and click-gesture state; see Set_Following and
      --  Set_Searching.
      Following           : Boolean                      := True;
      Search_Active       : Boolean                      := False;
      --  Non-null while an action-button press is in progress.  Snapping
      --  is suppressed while it is set (PCR-162).
      Press_Button        : Gtk.Button.Gtk_Button;
      Press_Timer_Id      : Glib.Main.G_Source_Id         := 0;
   end record;
end Coyote_GUI.Conversation_Stack;
