with Session_Lister_Tests;
with Coyote_App_Agent_Registry_Tests;
with Coyote_App_Agent_RPC_Service_Tests;
with Coyote_App_Agent_RPC_Tests;
with Coyote_App_Agent_RPC_Transport_Tests;
with Coyote_App_Frontend_RPC_Tests;
with Coyote_App_Tests;
with Coyote_App_History_Tests;
with Coyote_Utils_Tests;
with Collapse_Utils_Tests;
with Model_Row_Match_Tests;
with LLM_Transcription_Tests;
with Api_Key_Label_Tests;
with Coyote_Cmark_Tests;
with Sandbox_Tests;
with Coyote_Help_Tests;
with Coyote_Math_Tests;
with Coyote_Image_Loader_Tests;
with Coyote_Image_Jobs_Tests;
with Coyote_Canvas_Tests;
with Coyote_Canvas_Revisions_Tests;
with Coyote_Canvas_Recovery_Tests;
with Coyote_Canvas_Raster_Tests;
with Coyote_Canvas_SVG_Tests;
with Coyote_Canvas_Composite_Tests;

package body Test_Core_Suite is

   function Suite return AUnit.Test_Suites.Access_Test_Suite is
      Result : constant AUnit.Test_Suites.Access_Test_Suite :=
        AUnit.Test_Suites.New_Suite;
   begin
      Result.Add_Test (Session_Lister_Tests.Suite);
      Result.Add_Test (Coyote_App_Agent_Registry_Tests.Suite);
      Result.Add_Test (Coyote_App_Agent_RPC_Service_Tests.Suite);
      Result.Add_Test (Coyote_App_Agent_RPC_Tests.Suite);
      Result.Add_Test (Coyote_App_Agent_RPC_Transport_Tests.Suite);
      Result.Add_Test (Coyote_App_Frontend_RPC_Tests.Suite);
      Result.Add_Test (Coyote_App_Tests.Suite);
      Result.Add_Test (Coyote_App_History_Tests.Suite);
      Result.Add_Test (Coyote_Utils_Tests.Suite);
      Result.Add_Test (Collapse_Utils_Tests.Suite);
      Result.Add_Test (Model_Row_Match_Tests.Suite);
      Result.Add_Test (LLM_Transcription_Tests.Suite);
      Result.Add_Test (Api_Key_Label_Tests.Suite);      Result.Add_Test (Coyote_Cmark_Tests.Suite);
      Result.Add_Test (Sandbox_Tests.Suite);
      Result.Add_Test (Coyote_Help_Tests.Suite);
      Result.Add_Test (Coyote_Math_Tests.Suite);
      Result.Add_Test (Coyote_Image_Loader_Tests.Suite);
      Result.Add_Test (Coyote_Image_Jobs_Tests.Suite);
      Result.Add_Test (Coyote_Canvas_Tests.Suite);
      Result.Add_Test (Coyote_Canvas_Revisions_Tests.Suite);
      Result.Add_Test (Coyote_Canvas_Recovery_Tests.Suite);
      Result.Add_Test (Coyote_Canvas_Raster_Tests.Suite);
      Result.Add_Test (Coyote_Canvas_SVG_Tests.Suite);
      Result.Add_Test (Coyote_Canvas_Composite_Tests.Suite);

      return Result;
   end Suite;

end Test_Core_Suite;
