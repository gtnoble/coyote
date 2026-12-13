--  Coyote_App_History_Tests — replay format selection coverage.
--
--  Project: coyote

with AUnit;
with AUnit.Test_Fixtures;
with AUnit.Test_Suites;

package Coyote_App_History_Tests is

   type Test is new AUnit.Test_Fixtures.Test_Fixture with null record;

   procedure Test_Legacy_Format_Metadata_Ignored
     (T : in out Test);

   procedure Test_Tool_Replay_Status_And_Result
     (T : in out Test);

   procedure Test_Replay_Footer_Typed_Provenance
     (T : in out Test);

   --  Final footers freeze cache reuse from the last assistant call of the
   --  turn, while step footers report the current call's recorded counts.
   --  Replay must not inherit an earlier call's usage or reconstruct a
   --  missing denominator.
   procedure Test_Replay_Final_Cache_Provenance
     (T : in out Test);

   --  Replay restores Last_Call_Usage from the latest completed
   --  stop/length/tool-use assistant message, skipping aborted/error
   --  messages and preserving an explicitly reported zero cache-read.
   procedure Test_Replay_Last_Call_Usage
     (T : in out Test);

   function Suite return AUnit.Test_Suites.Access_Test_Suite;

end Coyote_App_History_Tests;
