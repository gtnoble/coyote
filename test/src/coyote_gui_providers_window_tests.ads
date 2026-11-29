--  Coyote_GUI_Providers_Window_Tests spec.
--
--  Project: coyote

with AUnit;
with AUnit.Test_Fixtures;
with AUnit.Test_Suites;

package Coyote_GUI_Providers_Window_Tests is

   type Test is new AUnit.Test_Fixtures.Test_Fixture with record
      Display_Available : Boolean := False;
   end record;

   overriding procedure Set_Up (T : in out Test);

   procedure Test_Create_Is_Idempotent (T : in out Test);
   procedure Test_Providers_Listed_With_State_Columns (T : in out Test);
   procedure Test_Key_Button_Label_Follows_Selection (T : in out Test);

   function Suite return AUnit.Test_Suites.Access_Test_Suite;

end Coyote_GUI_Providers_Window_Tests;
