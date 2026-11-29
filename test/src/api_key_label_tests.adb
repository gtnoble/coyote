with AUnit.Assertions;
with AUnit.Test_Caller;
with Coyote_App.Utils;

package body Api_Key_Label_Tests is

   procedure Test_Mask_Long_Key (T : in out Test) is
      pragma Unreferenced (T);
   begin
      AUnit.Assertions.Assert
        (Coyote_App.Utils.Mask_Api_Key ("sk-1234567890abcd") = "sk-1...abcd",
         "the mask must keep only the first and last four characters");
   end Test_Mask_Long_Key;

   procedure Test_Mask_Short_Key (T : in out Test) is
      pragma Unreferenced (T);
   begin
      AUnit.Assertions.Assert
        (Coyote_App.Utils.Mask_Api_Key ("") = "",
         "an absent key must mask to nothing");
      AUnit.Assertions.Assert
        (Coyote_App.Utils.Mask_Api_Key ("short") = "",
         "a short key must be masked entirely");
   end Test_Mask_Short_Key;

   procedure Test_Label_Absent_And_Unmasked (T : in out Test) is
      pragma Unreferenced (T);
   begin
      AUnit.Assertions.Assert
        (Coyote_App.Utils.Stored_Api_Key_Label ("") = "",
         "an absent key must produce an empty label");
      AUnit.Assertions.Assert
        (Coyote_App.Utils.Stored_Api_Key_Label ("tiny") = "(not echoed)",
         "an unmaskable key must not be echoed");
   end Test_Label_Absent_And_Unmasked;

   procedure Test_Label_Masked_Quoted (T : in out Test) is
      pragma Unreferenced (T);
   begin
      AUnit.Assertions.Assert
        (Coyote_App.Utils.Stored_Api_Key_Label ("sk-1234567890abcd")
         = '"' & "sk-1...abcd" & '"',
         "a maskable key must appear quoted and masked");
   end Test_Label_Masked_Quoted;

   procedure Test_Key_Action_Label (T : in out Test) is
      pragma Unreferenced (T);
   begin
      AUnit.Assertions.Assert
        (Coyote_App.Utils.Key_Action_Label (False) = "Enter _Key...",
         "an unconfigured provider must invite key entry");
      AUnit.Assertions.Assert
        (Coyote_App.Utils.Key_Action_Label (True) = "Set _Key...",
         "a configured provider must offer key replacement");
   end Test_Key_Action_Label;

   package Api_Key_Label_Caller is new AUnit.Test_Caller
     (Api_Key_Label_Tests.Test);

   function Suite return AUnit.Test_Suites.Access_Test_Suite is
      Result : constant AUnit.Test_Suites.Access_Test_Suite :=
        AUnit.Test_Suites.New_Suite;
   begin
      Result.Add_Test
        (Api_Key_Label_Caller.Create
           ("Coyote.App.Utils masks long API keys",
            Api_Key_Label_Tests.Test_Mask_Long_Key'Access));
      Result.Add_Test
        (Api_Key_Label_Caller.Create
           ("Coyote.App.Utils masks short API keys entirely",
            Api_Key_Label_Tests.Test_Mask_Short_Key'Access));
      Result.Add_Test
        (Api_Key_Label_Caller.Create
           ("Coyote.App.Utils labels absent and unmaskable keys",
            Api_Key_Label_Tests.Test_Label_Absent_And_Unmasked'Access));
      Result.Add_Test
        (Api_Key_Label_Caller.Create
           ("Coyote.App.Utils labels maskable keys quoted and masked",
            Api_Key_Label_Tests.Test_Label_Masked_Quoted'Access));
      Result.Add_Test
        (Api_Key_Label_Caller.Create
           ("Coyote.App.Utils key action labels track configuration",
            Api_Key_Label_Tests.Test_Key_Action_Label'Access));
      return Result;
   end Suite;

end Api_Key_Label_Tests;
