with AUnit.Assertions;
with AUnit.Test_Caller;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded;
with Coyote_App.Agent_RPC;
with Coyote_App.Agent_RPC.Service;
with Coyote_App.Frontend;
with Coyote_App.Frontend.RPC;
with Coyote_App.Utils;
with Coyote_Turn_Summaries;
with GNAT.OS_Lib;
with GNATCOLL.JSON;
with LLM.Steering;

package body Coyote_App_Frontend_RPC_Tests is

   use AUnit.Assertions;
   use Ada.Strings.Unbounded;
   use Coyote_App.Agent_RPC;
   use type Coyote_App.Frontend.Control_Command_Kind;
   use type GNATCOLL.JSON.JSON_Value_Type;

   protected Captured_Frame is
      procedure Store (Value : Frame);
      procedure Read (Value : out Frame; Available : out Boolean);
   private
      Item : Frame;
      Has_Item : Boolean := False;
   end Captured_Frame;

   protected body Captured_Frame is
      procedure Store (Value : Frame) is
      begin
         Item := Value;
         Has_Item := True;
      end Store;

      procedure Read (Value : out Frame; Available : out Boolean) is
      begin
         Value := Item;
         Available := Has_Item;
      end Read;
   end Captured_Frame;

   procedure On_Frame
     (Value : Frame; Generation : Coyote_App.Agent_RPC.Service.Generation_Id)
   is
      pragma Unreferenced (Generation);
   begin
      Captured_Frame.Store (Value);
   end On_Frame;

   function Test_Endpoint return String is
      Pid_Image : constant String :=
        Ada.Strings.Fixed.Trim
          (Integer'Image
             (GNAT.OS_Lib.Pid_To_Integer (GNAT.OS_Lib.Current_Process_Id)),
           Ada.Strings.Both);
   begin
      return "/tmp/coyote-rpc-frontend-" & Pid_Image & ".sock";
   end Test_Endpoint;

   procedure Remove_Path (Path : String) is
      Deleted : Boolean;
   begin
      GNAT.OS_Lib.Delete_File (Path, Deleted);
   end Remove_Path;

   procedure Test_Reader_Demultiplexes_Prompts_And_Controls
     (T : in out Test)
   is
      pragma Unreferenced (T);
      Service  : Coyote_App.Agent_RPC.Service.Service;
      Frontend : Coyote_App.Frontend.RPC.Instance;
      Path     : constant String := Test_Endpoint;
      Command  : Coyote_App.Frontend.Control_Command;
   begin
      Remove_Path (Path);
      Coyote_App.Agent_RPC.Service.Start (Service, Path, On_Frame'Access);
      Frontend.Create (Path, "worker", "root");
      delay 0.1;
      Coyote_App.Agent_RPC.Service.Send_Command
        (Service, "worker", "prompt-1", Prompt, "{""text"":""hello""}");
      Coyote_App.Agent_RPC.Service.Send_Command
        (Service, "worker", "abort-1", Abort_Tool,
         "{""toolId"":""call-1""}");
      delay 0.1;
      Assert
        (Frontend.Read_Prompt = "hello", "prompt must reach prompt reader");
      for Attempt in 1 .. 20 loop
         exit when Frontend.Read_Control (Command);
         delay 0.01;
      end loop;
      Assert (Command.Kind = Coyote_App.Frontend.Control_Abort_Tool,
              "abort command must reach control reader");
      Assert (To_String (Command.Tool_Id) = "call-1",
              "abort tool ID must survive demultiplexing");
      Frontend.Shutdown;
      Coyote_App.Agent_RPC.Service.Stop (Service);
   exception
      when others =>
         Frontend.Shutdown;
         Coyote_App.Agent_RPC.Service.Stop (Service);
         raise;
   end Test_Reader_Demultiplexes_Prompts_And_Controls;

   procedure Test_Source_Directory_Is_Forwarded (T : in out Test) is
      pragma Unreferenced (T);
      Service   : Coyote_App.Agent_RPC.Service.Service;
      Frontend  : Coyote_App.Frontend.RPC.Instance;
      Path      : constant String := Test_Endpoint;
      Value     : Frame;
      Available : Boolean := False;
   begin
      Remove_Path (Path);
      Coyote_App.Agent_RPC.Service.Start (Service, Path, On_Frame'Access);
      Frontend.Create (Path, "worker", "root");
      delay 0.1;
      Frontend.Set_Source_Directory ("/tmp/source-root");
      for Attempt in 1 .. 20 loop
         Captured_Frame.Read (Value, Available);
         exit when Available and then Value.Kind = Event;
         delay 0.01;
      end loop;
      Assert (Available, "source directory event must reach RPC service");
      Assert (Value.Event_Name = Source_Directory,
              "source directory must be forwarded as an event");
      Assert
        (To_String (Value.Payload_Json) =
           "{""directory"":""/tmp/source-root""}",
         "source directory payload must contain the directory");
      Frontend.Shutdown;
      Coyote_App.Agent_RPC.Service.Stop (Service);
   exception
      when others =>
         Frontend.Shutdown;
         Coyote_App.Agent_RPC.Service.Stop (Service);
         raise;
   end Test_Source_Directory_Is_Forwarded;

   procedure Test_Reader_Does_Not_Replay_Idle_Command
     (T : in out Test)
   is
      pragma Unreferenced (T);
      Service  : Coyote_App.Agent_RPC.Service.Service;
      Frontend : Coyote_App.Frontend.RPC.Instance;
      Path     : constant String := Test_Endpoint;
      Inbox    : access LLM.Steering.Inbox;
      Messages : LLM.Steering.Message_List;
   begin
      Remove_Path (Path);
      Coyote_App.Agent_RPC.Service.Start (Service, Path, On_Frame'Access);
      Frontend.Create (Path, "worker", "root");
      delay 0.1;
      Inbox := Frontend.Steering_Inbox;
      Assert (Inbox /= null, "the RPC frontend exposes its steering inbox");
      Inbox.Open_Run;
      Coyote_App.Agent_RPC.Service.Send_Command
        (Service, "worker", "steer-1", Steer,
         "{""text"":""look in private""}");
      --  Allow several idle reader timeouts after the single frame.
      delay 0.25;
      Inbox.Drain (Messages);
      Assert
        (Natural (Messages.Length) = 1,
         "an idle reader timeout must not replay the previous command");
      Assert
        (To_String (Messages.First_Element.Text) = "look in private",
         "the queued steering text must survive intact");
      Frontend.Shutdown;
      Coyote_App.Agent_RPC.Service.Stop (Service);
   exception
      when others =>
         Frontend.Shutdown;
         Coyote_App.Agent_RPC.Service.Stop (Service);
         raise;
   end Test_Reader_Does_Not_Replay_Idle_Command;

   procedure Test_Turn_Footer_Metrics_Serialization
     (T : in out Test)
   is
      pragma Unreferenced (T);
      Service   : Coyote_App.Agent_RPC.Service.Service;
      Frontend  : Coyote_App.Frontend.RPC.Instance;
      Path      : constant String := Test_Endpoint;
      Value     : Frame;
      Available : Boolean := False;

      Unknown : constant Coyote_Turn_Summaries.Count :=
        (Known => False, Value => 0);

      function Payload_Text (Item : Frame) return String is
         Parsed : constant GNATCOLL.JSON.Read_Result :=
           GNATCOLL.JSON.Read (To_String (Item.Payload_Json));
      begin
         if not Parsed.Success
           or else Parsed.Value.Kind /= GNATCOLL.JSON.JSON_Object_Type
         then
            return "";
         end if;
         return Coyote_App.Utils.Get_String (Parsed.Value, "text");
      end Payload_Text;

      procedure Wait_For_Footer (Text : String) is
      begin
         for Attempt in 1 .. 100 loop
            Captured_Frame.Read (Value, Available);
            exit when Available
              and then Value.Kind = Event
              and then Value.Event_Name = Footer
              and then Payload_Text (Value) = Text;
            delay 0.01;
         end loop;
      end Wait_For_Footer;

      function Payload return GNATCOLL.JSON.JSON_Value is
         Parsed : constant GNATCOLL.JSON.Read_Result :=
           GNATCOLL.JSON.Read (To_String (Value.Payload_Json));
      begin
         return Parsed.Value;
      end Payload;

      function Metrics_Object return GNATCOLL.JSON.JSON_Value is
         Parsed : constant GNATCOLL.JSON.Read_Result :=
           GNATCOLL.JSON.Read (To_String (Value.Payload_Json));
      begin
         return Parsed.Value.Get ("metrics");
      end Metrics_Object;

      procedure Send_Footer
        (Text    : String;
         Kind    : Coyote_App.Frontend.Footer_Kind;
         Data    : Coyote_Turn_Summaries.Snapshot;
         Summary : String := "typed summary")
      is
      begin
         Frontend.Append_Turn_Footer
           (Text    => Text,
            Kind    => Kind,
            Summary => Summary,
            Data    => Data);
         Wait_For_Footer (Text);
      end Send_Footer;

      function Footer_Data
        (Cache_Read, Cache_Input : Coyote_Turn_Summaries.Count)
        return Coyote_Turn_Summaries.Snapshot
      is
      begin
         return
           (Available          => True,
            Context_Tokens     => Coyote_Turn_Summaries.Measured (1_200),
            Context_Window     => Coyote_Turn_Summaries.Measured (200_000),
            Output_Tokens      => Unknown,
            Cache_Read         => Cache_Read,
            Cache_Input_Tokens => Cache_Input,
            Turn_Cost_Dmil     => Coyote_Turn_Summaries.Measured (0),
            Session_Cost_Dmil  => Coyote_Turn_Summaries.Measured (9),
            Model_Text         => To_Unbounded_String ("test/model"),
            Stop_Reason_Text   => To_Unbounded_String ("stop"));
      end Footer_Data;

      procedure Assert_Cache_Pair
        (Cached : Natural;
         Input  : Natural;
         Where  : String)
      is
         M : constant GNATCOLL.JSON.JSON_Value := Metrics_Object;
      begin
         Assert
           (Available
            and then Value.Kind = Event
            and then Value.Event_Name = Footer,
            Where & ": footer must reach the RPC service");
         Assert
           (M.Kind = GNATCOLL.JSON.JSON_Object_Type,
            Where & ": metrics must be a JSON object");
         Assert
           (M.Has_Field ("cacheRead")
            and then M.Get ("cacheRead").Kind
              = GNATCOLL.JSON.JSON_Int_Type
            and then
              Coyote_App.Utils.Get_Integer (M, "cacheRead") = Cached,
            Where & ": cacheRead must be the measured count");
         Assert
           (M.Has_Field ("cacheInputTokens")
            and then M.Get ("cacheInputTokens").Kind
              = GNATCOLL.JSON.JSON_Int_Type
            and then
              Coyote_App.Utils.Get_Integer (M, "cacheInputTokens") = Input,
            Where & ": cacheInputTokens must be the measured count");
      end Assert_Cache_Pair;

      procedure Assert_No_Cache_Pair (Where : String) is
         M : constant GNATCOLL.JSON.JSON_Value := Metrics_Object;
      begin
         Assert
           (Available
            and then Value.Kind = Event
            and then Value.Event_Name = Footer,
            Where & ": footer must reach the RPC service");
         Assert
           (M.Kind = GNATCOLL.JSON.JSON_Object_Type,
            Where & ": metrics must be a JSON object");
         Assert
           (not M.Has_Field ("cacheRead")
            and then not M.Has_Field ("cacheInputTokens"),
            Where & ": cache pair must be omitted");
      end Assert_No_Cache_Pair;

      function Has_Metrics (Item : Frame) return Boolean is
         Parsed : constant GNATCOLL.JSON.Read_Result :=
           GNATCOLL.JSON.Read (To_String (Item.Payload_Json));
      begin
         return Parsed.Success
           and then Parsed.Value.Kind = GNATCOLL.JSON.JSON_Object_Type
           and then Parsed.Value.Has_Field ("metrics");
      end Has_Metrics;
   begin
      Remove_Path (Path);
      Coyote_App.Agent_RPC.Service.Start (Service, Path, On_Frame'Access);
      Frontend.Create (Path, "worker", "root");
      delay 0.1;
      Frontend.Append_Turn_Footer
        (Text    => "formatted footer",
         Summary => "[ctx 0/200k]",
         Kind    => Coyote_App.Frontend.Step_Footer,
         Data    =>
           (Available         => True,
            Context_Tokens    => Coyote_Turn_Summaries.Measured (0),
            Context_Window    => Coyote_Turn_Summaries.Measured (200_000),
            Output_Tokens     => (Known => False, Value => 0),
            Cache_Read         => (Known => False, Value => 0),
            Cache_Input_Tokens => (Known => False, Value => 0),
            Turn_Cost_Dmil    => Coyote_Turn_Summaries.Measured (0),
            Session_Cost_Dmil => Coyote_Turn_Summaries.Measured (9),
            Model_Text        => To_Unbounded_String ("test/model"),
            Stop_Reason_Text  => To_Unbounded_String ("toolUse")));
      for Attempt in 1 .. 100 loop
         Captured_Frame.Read (Value, Available);
         exit when Available
           and then Value.Kind = Event
           and then Value.Event_Name = Footer
           and then Has_Metrics (Value);
         delay 0.01;
      end loop;
      Assert
        (Available
         and then Value.Kind = Event
         and then Value.Event_Name = Footer,
         "typed turn footer must reach the RPC service");
      declare
         Parsed  : constant GNATCOLL.JSON.Read_Result :=
           GNATCOLL.JSON.Read (To_String (Value.Payload_Json));
         Metrics : GNATCOLL.JSON.JSON_Value;
      begin
         Assert
           (Parsed.Success
            and then Parsed.Value.Kind = GNATCOLL.JSON.JSON_Object_Type,
            "footer payload must be a JSON object");
         Assert
           (Coyote_App.Utils.Get_String (Parsed.Value, "text")
            = "formatted footer",
            "legacy footer text must be unchanged");
         Assert
           (Coyote_App.Utils.Get_String (Parsed.Value, "summary")
            = "[ctx 0/200k]",
            "legacy footer summary must be unchanged");
         Assert
           (Coyote_App.Utils.Get_String (Parsed.Value, "kind") = "step",
            "legacy footer kind must be unchanged");
         Assert (Parsed.Value.Has_Field ("metrics"),
                 "typed footer must carry a metrics object");
         Metrics := Parsed.Value.Get ("metrics");
         Assert
           (Metrics.Kind = GNATCOLL.JSON.JSON_Object_Type,
            "metrics must be a JSON object");
         Assert
           (Metrics.Has_Field ("contextTokens")
            and then Metrics.Get ("contextTokens").Kind
              = GNATCOLL.JSON.JSON_Int_Type
            and then Coyote_App.Utils.Get_Integer (Metrics, "contextTokens")
              = 0,
            "a measured zero must be serialized explicitly");
         Assert
           (Metrics.Has_Field ("turnCostDmil")
            and then Metrics.Get ("turnCostDmil").Kind
              = GNATCOLL.JSON.JSON_Int_Type
            and then Coyote_App.Utils.Get_Integer (Metrics, "turnCostDmil")
              = 0,
            "a measured zero turn cost must be serialized explicitly");
         Assert
           (not Metrics.Has_Field ("outputTokens"),
            "an unknown count must be omitted from metrics");
         Assert
           (Metrics.Has_Field ("sessionCostDmil")
            and then Metrics.Get ("sessionCostDmil").Kind
              = GNATCOLL.JSON.JSON_Int_Type
            and then Coyote_App.Utils.Get_Integer (Metrics, "sessionCostDmil")
              = 9,
            "a measured non-zero count must be serialized");
         Assert
           (Coyote_App.Utils.Get_String (Metrics, "modelText")
            = "test/model",
            "model text must be serialized in metrics");
         Assert
           (Coyote_App.Utils.Get_String (Metrics, "stopReasonText")
            = "toolUse",
            "stop reason text must be serialized in metrics");
      end;

      --  The optional cache pair is emitted for a step or final footer
      --  when both counts are known and the recorded input denominator is
      --  positive.  A measured zero cache read remains representable.
      Send_Footer
        ("cache final nonzero", Coyote_App.Frontend.Final_Footer,
         Footer_Data (Coyote_Turn_Summaries.Measured (300),
                      Coyote_Turn_Summaries.Measured (1_200)));
      Assert_Cache_Pair (300, 1_200, "final nonzero cache pair");

      Send_Footer
        ("cache final zero read", Coyote_App.Frontend.Final_Footer,
         Footer_Data (Coyote_Turn_Summaries.Measured (0),
                      Coyote_Turn_Summaries.Measured (500)));
      Assert_Cache_Pair (0, 500, "measured zero cache pair");

      --  Step footers carry the same pair and non-cache metrics as final
      --  footers when both values are known.
      Send_Footer
        ("cache step", Coyote_App.Frontend.Step_Footer,
         Footer_Data (Coyote_Turn_Summaries.Measured (300),
                      Coyote_Turn_Summaries.Measured (1_200)));
      Assert_Cache_Pair (300, 1_200, "step cache pair");
      Assert
        (Coyote_App.Utils.Get_String (Payload, "kind") = "step",
         "step footer kind must be unchanged");
      Assert
        (Metrics_Object.Has_Field ("contextTokens")
         and then
           Coyote_App.Utils.Get_Integer (Metrics_Object, "contextTokens")
           = 1_200,
         "step footer must retain its non-cache metrics");

      --  A half-known pair and a zero denominator are both omitted.
      Send_Footer
        ("cache missing input", Coyote_App.Frontend.Final_Footer,
         Footer_Data (Coyote_Turn_Summaries.Measured (7), Unknown));
      Assert_No_Cache_Pair ("missing denominator");

      Send_Footer
        ("cache missing read", Coyote_App.Frontend.Final_Footer,
         Footer_Data (Unknown,
                      Coyote_Turn_Summaries.Measured (500)));
      Assert_No_Cache_Pair ("missing cache read");

      Send_Footer
        ("cache zero input", Coyote_App.Frontend.Final_Footer,
         Footer_Data (Coyote_Turn_Summaries.Measured (7),
                      Coyote_Turn_Summaries.Measured (0)));
      Assert_No_Cache_Pair ("zero denominator");

      --  Step footers apply the same omission rules as final footers.
      Send_Footer
        ("cache step missing input", Coyote_App.Frontend.Step_Footer,
         Footer_Data (Coyote_Turn_Summaries.Measured (7), Unknown));
      Assert_No_Cache_Pair ("step missing denominator");

      Send_Footer
        ("cache step missing read", Coyote_App.Frontend.Step_Footer,
         Footer_Data (Unknown,
                      Coyote_Turn_Summaries.Measured (500)));
      Assert_No_Cache_Pair ("step missing cache read");

      Send_Footer
        ("cache step zero input", Coyote_App.Frontend.Step_Footer,
         Footer_Data (Coyote_Turn_Summaries.Measured (7),
                      Coyote_Turn_Summaries.Measured (0)));
      Assert_No_Cache_Pair ("step zero denominator");

      --  Legacy producers omit the optional object; no metrics field may
      --  appear and the text/summary/kind payload stays unchanged.
      Frontend.Append_Turn_Footer
        (Text    => "legacy footer",
         Summary => "legacy summary",
         Kind    => Coyote_App.Frontend.Final_Footer);
      for Attempt in 1 .. 100 loop
         Captured_Frame.Read (Value, Available);
         exit when Available
           and then Value.Kind = Event
           and then Value.Event_Name = Footer
           and then not Has_Metrics (Value);
         delay 0.01;
      end loop;
      declare
         Parsed : constant GNATCOLL.JSON.Read_Result :=
           GNATCOLL.JSON.Read (To_String (Value.Payload_Json));
      begin
         Assert
           (Available
            and then Value.Kind = Event
            and then Value.Event_Name = Footer,
            "legacy turn footer must reach the RPC service");
         Assert
           (Coyote_App.Utils.Get_String (Parsed.Value, "text")
            = "legacy footer"
            and then Coyote_App.Utils.Get_String (Parsed.Value, "summary")
              = "legacy summary"
            and then Coyote_App.Utils.Get_String (Parsed.Value, "kind")
              = "final",
            "legacy footer fields must remain unchanged");
         Assert
           (not Parsed.Value.Has_Field ("metrics"),
            "legacy footer must omit the optional metrics object");
      end;

      Frontend.Shutdown;
      Coyote_App.Agent_RPC.Service.Stop (Service);
   exception
      when others =>
         Frontend.Shutdown;
         Coyote_App.Agent_RPC.Service.Stop (Service);
         raise;
   end Test_Turn_Footer_Metrics_Serialization;

   package Caller is new AUnit.Test_Caller (Test);

   function Suite return AUnit.Test_Suites.Access_Test_Suite is
      Result : constant AUnit.Test_Suites.Access_Test_Suite :=
        AUnit.Test_Suites.New_Suite;
   begin
      Result.Add_Test
        (Caller.Create
           ("RPC frontend demultiplexes prompt and abort commands",
            Test_Reader_Demultiplexes_Prompts_And_Controls'Access));
      Result.Add_Test
        (Caller.Create
           ("RPC frontend forwards source directory",
            Test_Source_Directory_Is_Forwarded'Access));
      Result.Add_Test
        (Caller.Create
           ("RPC frontend does not replay commands on idle timeout",
            Test_Reader_Does_Not_Replay_Idle_Command'Access));
      Result.Add_Test
        (Caller.Create
           ("RPC frontend serializes typed footer metrics and cache pair",
            Test_Turn_Footer_Metrics_Serialization'Access));
      return Result;
   end Suite;

end Coyote_App_Frontend_RPC_Tests;
