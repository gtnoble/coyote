--  LLM_Parallel_Tools_Tests — AUnit tests for run_group tool-call execution.
--
--  These tests verify execution ordering: ungrouped and mixed batches run
--  sequentially in call order, grouped tools overlap within a group, groups
--  run in ascending group-number order with a barrier between groups, and
--  abort/cancellation leaves session history in a valid state.
--
--  Project: coyote

with AUnit;
with AUnit.Test_Fixtures;
with AUnit.Test_Suites;

package LLM_Parallel_Tools_Tests is

   type Test is new AUnit.Test_Fixtures.Test_Fixture with null record;

   --  A slow and fast grouped tool run concurrently; both start before either
   --  finishes, the fast tool's end event is emitted first, and persisted
   --  results retain call order.  Also checks that run_group remains visible
   --  in start-event arguments while the worker strips it before execution.
   procedure Test_Parallel_Tools_Run_Concurrently (T : in out Test);

   --  Abort is requested while two grouped tools are running; the agent ends
   --  with Was_Aborted = True and persists user, assistant, and tool results.
   procedure Test_Parallel_Abort_During_Batch (T : in out Test);

   --  Two tools without run_group execute sequentially in call order; each
   --  tool's running event precedes its end event and the next tool starts
   --  only after the previous tool ends.
   procedure Test_Tools_Run_Sequentially_By_Default (T : in out Test);

   --  Calls in groups 2, 5, and 7 (listed out of order) run in ascending
   --  group order: both group-2 calls overlap, group 5 starts only after both
   --  group-2 calls end, and group 7 starts only after group 5 ends.
   procedure Test_Tools_Run_In_Group_Order (T : in out Test);

   --  A mixed batch (some calls grouped, some lacking or carrying invalid
   --  run_group values) falls back to sequential execution in call order.
   procedure Test_Mixed_Group_And_Ungrouped_Run_Sequentially
     (T : in out Test);

   --  Two calls in the same group rendezvous through marker files; neither
   --  can succeed unless both execute concurrently.
   procedure Test_Grouped_Tools_Overlap_With_Rendezvous (T : in out Test);

   --  Aborting during the first ungrouped call must skip later calls in the
   --  batch rather than executing them.
   procedure Test_Sequential_Abort_Skips_Remaining_Tools (T : in out Test);

   --  A batch larger than the former 64-entry limit can cancel its final
   --  queued tool, preserve the note, and release the ID for a later batch.
   procedure Test_Large_Batch_Cancels_High_Index_Tool (T : in out Test);

   function Suite return AUnit.Test_Suites.Access_Test_Suite;

end LLM_Parallel_Tools_Tests;
