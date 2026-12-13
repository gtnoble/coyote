--  Completed turn/step metrics, independent of presentation and transport.

with Ada.Strings.Unbounded;

package Coyote_Turn_Summaries is

   type Count is record
      Known : Boolean := False;
      Value : Natural := 0;
   end record;

   function Measured (Value : Natural) return Count is
     (Known => True, Value => Value);

   type Snapshot is record
      --  False denotes a legacy event with formatted text only.
      Available         : Boolean := False;
      Context_Tokens    : Count;
      Context_Window    : Count;
      Output_Tokens     : Count;
      --  Same-call cache reads and normalized input for the final footer.
      --  The input count is independent of any context-window estimate.
      Cache_Read         : Count;
      Cache_Input_Tokens : Count;
      Turn_Cost_Dmil    : Count;
      Session_Cost_Dmil : Count;
      Model_Text        : Ada.Strings.Unbounded.Unbounded_String;
      Stop_Reason_Text  : Ada.Strings.Unbounded.Unbounded_String;
   end record;

   function Has_Cache_Reuse (Data : Snapshot) return Boolean is
     (Data.Available and then Data.Cache_Read.Known
      and then Data.Cache_Input_Tokens.Known
      and then Data.Cache_Input_Tokens.Value > 0);

end Coyote_Turn_Summaries;
