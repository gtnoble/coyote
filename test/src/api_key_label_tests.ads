with AUnit;
with AUnit.Test_Fixtures;
with AUnit.Test_Suites;

package Api_Key_Label_Tests is
   type Test is new AUnit.Test_Fixtures.Test_Fixture with null record;

   procedure Test_Mask_Long_Key (T : in out Test);
   procedure Test_Mask_Short_Key (T : in out Test);
   procedure Test_Label_Absent_And_Unmasked (T : in out Test);
   procedure Test_Label_Masked_Quoted (T : in out Test);
   procedure Test_Key_Action_Label (T : in out Test);

   function Suite return AUnit.Test_Suites.Access_Test_Suite;

end Api_Key_Label_Tests;
