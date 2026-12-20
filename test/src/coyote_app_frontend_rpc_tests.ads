--  Coyote_App_Frontend_RPC_Tests — RPC frontend reader tests.
--
--  Project: coyote

with AUnit;
with AUnit.Test_Fixtures;
with AUnit.Test_Suites;

package Coyote_App_Frontend_RPC_Tests is

   type Test is new AUnit.Test_Fixtures.Test_Fixture with null record;

   procedure Test_Reader_Demultiplexes_Prompts_And_Controls
     (T : in out Test);
   procedure Test_Source_Directory_Is_Forwarded (T : in out Test);
   --  A single inbound command must be delivered once; an idle reader
   --  timeout must not replay the previous frame into the steering inbox.
   procedure Test_Reader_Does_Not_Replay_Idle_Command (T : in out Test);
   --  Footer.metrics carries the optional cacheRead/cacheInputTokens pair
   --  for a step or final footer when both counts are known and the
   --  recorded input denominator is positive.  Legacy and incomplete
   --  payloads omit the pair.
   procedure Test_Turn_Footer_Metrics_Serialization (T : in out Test);

   function Suite return AUnit.Test_Suites.Access_Test_Suite;

end Coyote_App_Frontend_RPC_Tests;
