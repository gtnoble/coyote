--  Coyote_GUI_Conversation_Stack_Tests — native GTK stack tests.
--
--  Widget tests require a display and skip when GTK cannot be initialised.
--
--  Project: coyote

with AUnit;
with AUnit.Test_Fixtures;
with AUnit.Test_Suites;
with Ada.Strings.Unbounded;
with Coyote_GUI.Conversation_Stack;
with Gtk.Window;

package Coyote_GUI_Conversation_Stack_Tests is

   type Stack_Access is access all Coyote_GUI.Conversation_Stack.Instance;

   type Test is new AUnit.Test_Fixtures.Test_Fixture with record
      Display_Available : Boolean := False;
      Stack_Destroyed   : Boolean := False;
      Parent            : Gtk.Window.Gtk_Window;
      Stack             : Stack_Access;
      Image_Root        : Ada.Strings.Unbounded.Unbounded_String;
   end record;

   procedure Test_Native_Footer_Uses_Status_Row_And_Fork_Button
     (T : in out Test);

   procedure Test_Typed_Footer_Renders_Context_Meter (T : in out Test);
   procedure Test_Typed_Footer_Counts_Without_Window (T : in out Test);
   procedure Test_Typed_Footer_Zero_Context (T : in out Test);
   procedure Test_Typed_Footer_Remains_Static_After_Completion
     (T : in out Test);
   procedure Test_Typed_Footer_Wraps_And_Zooms (T : in out Test);

   --  PCR-169 cache reuse meters in Step and final Turn summaries.
   procedure Test_Final_Footer_Renders_Cache_Meter (T : in out Test);
   procedure Test_Final_Footer_Cache_Meter_Without_Window
     (T : in out Test);
   procedure Test_Final_Footer_Cache_Meter_Measured_Zero
     (T : in out Test);
   procedure Test_Final_Footer_Cache_Meter_Omitted_Without_Input
     (T : in out Test);
   procedure Test_Final_Footer_Cache_Meter_Omitted_Without_Read
     (T : in out Test);
   procedure Test_Final_Footer_Cache_Meter_Omitted_For_Zero_Input
     (T : in out Test);
   procedure Test_Step_Footer_Renders_Cache_Meter (T : in out Test);
   procedure Test_Step_Footer_Cache_Meter_Omitted_Without_Input
     (T : in out Test);
   procedure Test_Step_Footer_Cache_Meter_Omitted_Without_Read
     (T : in out Test);
   procedure Test_Step_Footer_Cache_Meter_Omitted_For_Zero_Input
     (T : in out Test);
   procedure Test_Final_Footer_Cache_Meter_Stays_Frozen
     (T : in out Test);

   overriding procedure Set_Up (T : in out Test);
   overriding procedure Tear_Down (T : in out Test);

   procedure Test_Begin_Request_Finalizes_Open_Text_Block
     (T : in out Test);
   procedure Test_Clear_Removes_Active_Stream_Mark (T : in out Test);
   procedure Test_Set_Font_Applies_To_New_Response_Views (T : in out Test);
   procedure Test_Set_Font_Applies_To_New_Table_Labels (T : in out Test);
   procedure Test_Creates_Single_Outer_Host (T : in out Test);
   procedure Test_Request_And_Streaming_Are_Incremental (T : in out Test);
   procedure Test_Text_Safety_Task_Guard (T : in out Test);
   procedure Test_Text_Safety_Request (T : in out Test);
   procedure Test_Text_Safety_Response (T : in out Test);
   procedure Test_Text_Safety_Thinking (T : in out Test);
   procedure Test_Text_Safety_Lifecycle (T : in out Test);
   procedure Test_Markdown_Link_Destination_Policy (T : in out Test);
   procedure Test_Native_Markdown_Renders_After_Streaming (T : in out Test);
   procedure Test_Inline_Math_Line_Boundary_Hit_Test (T : in out Test);
   procedure Test_Inline_Math_Renders_And_Copies_Source (T : in out Test);
   procedure Test_Inline_Math_Invalid_Falls_Back_To_Source
     (T : in out Test);
   procedure Test_Native_Markdown_Toggle_Disables_Rendering (T : in out Test);
   procedure Test_Native_Table_Realizes_Grid (T : in out Test);
   procedure Test_Native_Table_Toggle_Disables_Rendering (T : in out Test);
   procedure Test_Native_Response_Table_Skips_Whitespace_Blocks
     (T : in out Test);
   procedure Test_Native_Response_Mixed_Blocks_Skip_Whitespace
     (T : in out Test);
   procedure Test_Native_Display_Math_Realizes_Element (T : in out Test);
   procedure Test_Native_Display_Math_Pending_Raster_Visible
     (T : in out Test);
   procedure Test_Native_Display_Math_Raster_Budget (T : in out Test);
   procedure Test_Native_Display_Math_Invalid_Falls_Back (T : in out Test);
   procedure Test_Native_Display_Math_Protects_Code (T : in out Test);
   procedure Test_Native_Display_Math_Zooms (T : in out Test);
   procedure Test_Native_Display_Math_Fleqn_Alignment
     (T : in out Test);
   procedure Test_Native_Display_Math_Core_Primitives
     (T : in out Test);
   procedure Test_Native_Display_Math_Clear_Pending (T : in out Test);
   procedure Test_Native_Math_Free_Disconnects_Expander
     (T : in out Test);
   procedure Test_Native_Math_Expansion_Tracks_Source
     (T : in out Test);
   procedure Test_Assistant_Content_Uses_Visible_Step_Frame (T : in out Test);
   procedure Test_Footer_Closes_Step_Before_Next_Step (T : in out Test);
   procedure Test_Cancelled_Tool_Closes_Step_Without_Footer
     (T : in out Test);
   procedure Test_New_Request_Resets_Step_Frames (T : in out Test);
   procedure Test_Tool_Updates_By_Stable_Id (T : in out Test);
   procedure Test_Tool_Status_Transitions (T : in out Test);
   procedure Test_Tool_Stopwatch (T : in out Test);
   procedure Test_Request_Completion_Closes_Active_Tools (T : in out Test);
   procedure Test_Tool_Abort_Controls_Follow_Status (T : in out Test);
   procedure Test_Tool_Action_Buttons_Use_Horizontal_Row (T : in out Test);
   procedure Test_Tool_Cards_Use_Responsive_Flow (T : in out Test);
   procedure Test_Tool_Card_Uses_Native_Labels (T : in out Test);
   procedure Test_Footer_Kind_And_Completion_Are_Explicit (T : in out Test);
   procedure Test_Clear_Removes_Exchange_State (T : in out Test);
   procedure Test_Search_Covers_Request_Thinking_And_Streaming
     (T : in out Test);
   procedure Test_Inline_Markdown_Images_And_Search (T : in out Test);
   procedure Test_Inline_Markdown_Image_Policy (T : in out Test);
   procedure Test_Clear_With_Queued_Inline_Image (T : in out Test);
   procedure Test_Destroy_With_Queued_Inline_Image (T : in out Test);

   --  PCR-162 follow-mode and click-gesture regressions.
   procedure Test_Follow_Mode_Guards_Snapping (T : in out Test);
   procedure Test_Action_Press_Holds_Snap (T : in out Test);
   procedure Test_Fork_Buttons_Are_Per_Strip (T : in out Test);

   function Suite return AUnit.Test_Suites.Access_Test_Suite;

end Coyote_GUI_Conversation_Stack_Tests;
