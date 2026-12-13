with AUnit;
with AUnit.Test_Fixtures;
with AUnit.Test_Suites;

package LLM_Agent_Tests is

   type Test is new AUnit.Test_Fixtures.Test_Fixture with null record;

   procedure Test_Single_Turn_Prompt (T : in out Test);
   procedure Test_Tool_Call_Loop (T : in out Test);
   procedure Test_Two_Tool_Call_Loop (T : in out Test);
   procedure Test_Tool_Execution_Failure (T : in out Test);
   procedure Test_Switch_Session_Loads_History (T : in out Test);
   procedure Test_Abort_Request (T : in out Test);
   procedure Test_Abort_Batched_Tools_Keep_History_Valid (T : in out Test);
   procedure Test_Abort_During_Shell_With_Timeout (T : in out Test);
   procedure Test_Session_File_Written_Only_After_Turn_End (T : in out Test);
   procedure Test_Session_Resume (T : in out Test);
   procedure Test_OpenRouter_Session_Id_Inherited_By_Subagents
     (T : in out Test);
   procedure Test_Create_Without_Model_Spec_Uses_Settings_Default
     (T : in out Test);
   procedure Test_Thinking_Canonical_Images (T : in out Test);
   procedure Test_Effective_Subagent_Thinking_Resolution (T : in out Test);
   procedure Test_Create_Thinking_Resolution (T : in out Test);
   procedure Test_Create_Records_Resolved_Thinking_In_Header
     (T : in out Test);
   procedure Test_Request_Carries_Resolved_Thinking (T : in out Test);
   --  The ephemeral COYOTE_SUBAGENT_MODEL override outranks the
   --  persistent subagent default but not an explicit model; non-
   --  subagent sessions ignore it entirely.
   procedure Test_Subagent_Model_Env_Override (T : in out Test);
   procedure Test_Memory_Enabled_By_Env_Var (T : in out Test);
   procedure Test_Memory_Disabled_By_Default (T : in out Test);

   --  Coordinator guidance is gated on No_Tools and on the process
   --  COYOTE_RECURSION_DEPTH staying strictly below the settings
   --  maxRecursionDepth limit: an absent depth counts as 0 and malformed
   --  values, including an empty value, fail closed.
   procedure Test_Coordinator_Guidance_Top_Level_Default (T : in out Test);
   procedure Test_Coordinator_Guidance_Limit_Zero (T : in out Test);
   procedure Test_Coordinator_Guidance_Worker_At_Cap (T : in out Test);
   procedure Test_Coordinator_Guidance_Nested_Allowed (T : in out Test);
   procedure Test_Coordinator_Guidance_No_Tools (T : in out Test);
   procedure Test_Coordinator_Guidance_Malformed_Depth (T : in out Test);
   procedure Test_Multi_Turn_Same_Session_Carries_History (T : in out Test);
   procedure Test_Event_Sequence_Agent_Start_Through_Session_Stats
     (T : in out Test);
   --  A cache-heavy Anthropic turn bills the normalized uncached input
   --  (Context_Tokens minus cache traffic), not Input minus cache traffic.
   procedure Test_Anthropic_Cache_Heavy_Usage_Billing (T : in out Test);
   procedure Test_Unknown_Tool_Becomes_Error_And_Agent_Continues
     (T : in out Test);
   procedure Test_Auto_Retry_On_HTTP_500_Then_Success (T : in out Test);
   procedure Test_Auto_Retry_On_Transport_Error_Then_Success (T : in out Test);
   procedure Test_Create_Applies_HTTP_Low_Speed_Settings (T : in out Test);
   procedure Test_HTTP_Low_Speed_Timeout_Retry_Succeeds (T : in out Test);
   procedure Test_HTTP_Low_Speed_Timeout_Retry_Exhausts (T : in out Test);
   procedure Test_HTTP_Low_Speed_Timeout_Retry_Can_Be_Cancelled
     (T : in out Test);
   procedure Test_HTTP_Low_Speed_Active_Request_Can_Be_Cancelled
     (T : in out Test);
   procedure Test_Retry_Responses_Overload_Then_Success (T : in out Test);
   procedure Test_Retry_Responses_Overload_Then_Permanent
     (T : in out Test);
   procedure Test_Retry_Responses_Overload_Exhaustion_Rolls_Back
     (T : in out Test);
   procedure Test_Retry_Responses_Overload_Can_Be_Cancelled
     (T : in out Test);
   procedure Test_Responses_Permanent_Failure_Not_Retried
     (T : in out Test);
   procedure Test_Responses_Retry_Discards_Partial_Output_And_Tools
     (T : in out Test);
   procedure Test_Responses_Permanent_Partial_Failure_Cancelled_On_End
     (T : in out Test);
   procedure Test_Responses_Partial_Failure_Cancelled_On_End
     (T : in out Test);
   procedure Test_Responses_Partial_Failure_Cancelled_In_Backoff
     (T : in out Test);
   procedure Test_Responses_Permanent_Failure_Discards_Tool
     (T : in out Test);
   procedure Test_Compatible_History_Filters_Foreign_Thinking
     (T : in out Test);
   procedure Test_Non_Retryable_Error_Rolls_Back_Prompt (T : in out Test);
   procedure Test_Retry_Exhaustion_Rolls_Back_Prompt (T : in out Test);
   procedure Test_Is_Context_Overflow_Error_Detects_Known_Phrases
     (T : in out Test);
   procedure Test_Overflow_Triggers_Compact_And_Retry (T : in out Test);
   procedure Test_Overflow_Recovery_Not_Attempted_Twice (T : in out Test);
   procedure Test_Overflow_Will_Retry_Event_Emitted (T : in out Test);
   procedure Test_Compact_Produces_Summary_Message (T : in out Test);
   procedure Test_Compact_Emits_Start_And_End_Events (T : in out Test);
   procedure Test_Compact_Short_History_Aborts (T : in out Test);
   procedure Test_Compact_Persists_Entry (T : in out Test);
   procedure Test_Auto_Compact_Fires_At_Threshold (T : in out Test);
   procedure Test_Auto_Compact_Does_Not_Fire_Below_Threshold (T : in out Test);
   procedure Test_Auto_Compact_Session_Persisted_After_Threshold
     (T : in out Test);
   procedure Test_Set_Compact_Settings_Disabled (T : in out Test);
   procedure Test_Compact_Then_Resume (T : in out Test);
   procedure Test_Compact_Live_Summarises_Conversation (T : in out Test);
   procedure Test_Tool_Result_Has_Stats_Footer (T : in out Test);
   procedure Test_Stats_Footer_Only_On_Last_Tool_In_Batch (T : in out Test);

   procedure Test_Image_Tool_Result_No_Footer (T : in out Test);

   --  Pause fires at the turn boundary: Agent_Paused_Event is emitted,
   --  the loop blocks, Resume unblocks it, and Agent_Resumed_Event is
   --  emitted before the run completes normally.
   procedure Test_Pause_Fires_At_Turn_Boundary (T : in out Test);

   --  Request_Abort while the loop is paused unblocks it and sets
   --  Was_Aborted on the Agent_End_Event.
   procedure Test_Stop_While_Paused (T : in out Test);

   --  A Stop while the provider is still thinking closes the thinking
   --  block through the abort unwind, reports Was_Aborted, and does not
   --  persist a partial assistant record.
   procedure Test_Abort_During_Thinking (T : in out Test);

   --  ── Steering checkpoint ──────────────────────────────────────────────

   --  Steering submitted from a tool-execution callback stays queued until
   --  the whole batch is in history, then appears FIFO after every result
   --  in the next request exactly once with a single Agent_End.
   procedure Test_Steering_FIFO_After_Tool_Batch (T : in out Test);

   --  Steering submitted while paused at a turn boundary is applied to the
   --  next request FIFO and reported Applied exactly once.
   procedure Test_Steering_Applied_After_Pause (T : in out Test);

   --  Steering still queued when Stop arrives is rejected once with the
   --  stop reason and never enters history.
   procedure Test_Steering_Rejected_When_Stopped_While_Queued
     (T : in out Test);

   --  Image steering accepts image-only payloads and enforces its byte budget.
   procedure Test_Steering_Inbox_Images (T : in out Test);

   --  Image steering is appended to the next request after the current
   --  response and persisted with its steering marker and exact PNG.
   procedure Test_Steering_Image_After_Text (T : in out Test);

   --  ── Sandbox ──────────────────────────────────────────────────────────

   --  Set_Sandbox_Profile stores the profile; Current_Sandbox returns it.
   procedure Test_Sandbox_Set_And_Get (T : in out Test);

   --  COYOTE_SANDBOX_PROFILE environment variable is inherited by
   --  child subagent sessions on Create.
   procedure Test_Sandbox_Env_Var_Inherited (T : in out Test);

   --  Without COYOTE_SANDBOX_PROFILE the sandbox profile defaults to empty.
   procedure Test_Sandbox_Default_Empty (T : in out Test);

   --  A persistent sandbox default applies when no inherited profile exists.
   procedure Test_Sandbox_Default_From_Settings (T : in out Test);

   --  A resumed session takes its persisted profile rather than the
   --  current process environment.
   procedure Test_Sandbox_Profile_Restored_On_Resume (T : in out Test);

   --  Switching restores the target profile and clears it for an unprofiled
   --  target session.
   procedure Test_Sandbox_Profile_Restored_And_Cleared_On_Switch
     (T : in out Test);

   procedure Test_Canvas_Instructions_Are_Sent (T : in out Test);

   function Suite return AUnit.Test_Suites.Access_Test_Suite;

end LLM_Agent_Tests;
