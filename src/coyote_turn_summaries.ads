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
      Turn_Cost_Dmil    : Count;
      Session_Cost_Dmil : Count;
      Model_Text        : Ada.Strings.Unbounded.Unbounded_String;
      Stop_Reason_Text  : Ada.Strings.Unbounded.Unbounded_String;
   end record;

end Coyote_Turn_Summaries;
