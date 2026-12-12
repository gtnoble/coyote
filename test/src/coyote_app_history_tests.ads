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

   function Suite return AUnit.Test_Suites.Access_Test_Suite;

end Coyote_App_History_Tests;
