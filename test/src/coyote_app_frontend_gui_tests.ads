--  Coyote_App_Frontend_GUI_Tests — native GTK top-level layout tests.
--
--  The construction test requires a GTK display and is skipped otherwise.
--
--  Project: coyote

with AUnit;
with AUnit.Test_Fixtures;
with AUnit.Test_Suites;
with Coyote_App.Frontend.GUI;

package Coyote_App_Frontend_GUI_Tests is

   type Test is new AUnit.Test_Fixtures.Test_Fixture with record
      Display_Available : Boolean := False;
   end record;

   overriding procedure Set_Up (T : in out Test);
   overriding procedure Tear_Down (T : in out Test);

   procedure Test_Layout_And_Shutdown_Lifecycle (T : in out Test);

   procedure Test_Agent_Tree_Expands_New_Subagents (T : in out Test);

   procedure Test_RPC_Tool_Lifecycle_Status (T : in out Test);

   procedure Test_RPC_Tool_Stopwatch_Replay (T : in out Test);

   procedure Test_RPC_Tool_Stopwatch_Terminal (T : in out Test);

   procedure Test_Selected_Agent_Status (T : in out Test);

   --  The activity view retains every status message newest first, rejects
   --  user edits, and keeps the typed groups visible.
   procedure Test_Compact_Status_Footer (T : in out Test);

   procedure Test_Reset_Agents_Rejects_Old_Generation
     (T : in out Test);

   procedure Test_Reset_Agents_Rotation_Failure_Recovers
     (T : in out Test);

   procedure Test_Clear_Conversation_Preserves_Agents
     (T : in out Test);

   procedure Test_History_Merges_Streaming_Fragments (T : in out Test);

   --  Stop during a thinking stream closes the visible section at once,
   --  suppresses trailing queued stream fragments, and lets the real
   --  turn-end updates restore normal delivery.
   procedure Test_Stop_During_Thinking_Ends_Stream (T : in out Test);

   --  PCR-162: the auto-scroll preference follows user viewport gestures
   --  and stays authoritative through the View menu check.
   procedure Test_Auto_Scroll_Adopts_User_Gestures (T : in out Test);

   --  Busy Send stages text and images into the root steering inbox; applied
   --  receipts clear the draft and rejected receipts retain/unlock images.
   procedure Test_Send_Image_Steering (T : in out Test);

   --  A live subagent connected through the real GUI RPC service receives
   --  steering with a unique request id; queued/applied receipts govern the
   --  draft, terminal keeps the pending draft, and root's inbox stays empty.
   procedure Test_Live_Subagent_Steering (T : in out Test);

   procedure Test_Product_Information_Icon (T : in out Test);

   procedure Test_Sandbox_Profiles_Menu (T : in out Test);

   procedure Test_Canvas_Brush_Guide (T : in out Test);
   procedure Test_Dictation_Insert_Only (T : in out Test);
   procedure Test_Dictation_Cancel_Preserves_Draft
     (T : in out Test);
   procedure Test_Dictation_Preference_Persistence (T : in out Test);
   procedure Test_Dictation_Picker_Opens (T : in out Test);

   function Suite return AUnit.Test_Suites.Access_Test_Suite;

end Coyote_App_Frontend_GUI_Tests;
