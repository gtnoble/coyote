--  LLM.Steering — thread-safe input to an active agent run.

with Ada.Containers.Vectors;
with Ada.Strings.Unbounded;

package LLM.Steering is

   type Message is record
      Request_Id : Ada.Strings.Unbounded.Unbounded_String;
      Text       : Ada.Strings.Unbounded.Unbounded_String;
   end record;

   package Message_Vectors is new Ada.Containers.Vectors (Positive, Message);
   subtype Message_List is Message_Vectors.Vector;

   type Submission is (Queued, Inactive, Full, Invalid);
   type Delivery_Status is (Applied, Rejected);

   function Rejection_Reason (Result : Submission) return String;

   Max_Depth : constant := 64;

   protected type Inbox is
      procedure Open_Run;
      procedure Submit (Item : Message; Result : out Submission);
      --  At normal completion, drain or close atomically. A caller that
      --  gets messages keeps the run open and performs another model call.
      procedure Drain
        (Items : out Message_List; Close_When_Empty : Boolean := False);
      --  Abort or failure: stop intake and return the unsent messages.
      procedure Close_Run (Items : out Message_List);
   private
      Pending : Message_List;
      Active  : Boolean := False;
   end Inbox;

end LLM.Steering;
