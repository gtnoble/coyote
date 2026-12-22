with AUnit.Test_Fixtures;
with AUnit.Test_Suites;

package LLM_Transcription_Tests is
   type Test is new AUnit.Test_Fixtures.Test_Fixture with null record;
   procedure Test_Strict_Transcription (T : in out Test);
   procedure Test_Ineligible_Model (T : in out Test);
   procedure Test_Upload_Veto (T : in out Test);
   procedure Test_HTTP_Error_Is_Sanitized (T : in out Test);
   procedure Test_Prefix_Guard (T : in out Test);
   procedure Test_Preset_Cancel (T : in out Test);
   function Suite return AUnit.Test_Suites.Access_Test_Suite;
end LLM_Transcription_Tests;
