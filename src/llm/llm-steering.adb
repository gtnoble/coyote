with Ada.Strings.Fixed;

package body LLM.Steering is

   use Ada.Strings.Unbounded;

   function Rejection_Reason (Result : Submission) return String is
   begin
      return
        (case Result is
            when Queued   => "",
            when Inactive => "No active run on the selected agent.",
            when Full     => "The steering queue is full.",
            when Invalid  => "Steering needs text or valid images and a request ID.");
   end Rejection_Reason;

   protected body Inbox is
      procedure Open_Run is
      begin
         Active := True;
      end Open_Run;

      procedure Submit (Item : Message; Result : out Submission) is
         Image_Bytes : constant Natural :=
           LLM.User_Images.Byte_Count (Item.Images);
      begin
         if not Active then
            Result := Inactive;
         elsif Length (Item.Request_Id) = 0
           or else
             (Ada.Strings.Fixed.Trim
                (To_String (Item.Text), Ada.Strings.Both)'Length = 0
              and then Item.Images.Is_Empty)
         then
            Result := Invalid;
         elsif Natural (Item.Images.Length) > LLM.User_Images.Max_Count
           or else Image_Bytes > LLM.User_Images.Max_Turn
         then
            Result := Invalid;
         elsif Natural (Pending.Length) >= Max_Depth
           or else Image_Bytes >
             Max_Queued_Image_Bytes - Pending_Image_Bytes
         then
            Result := Full;
         else
            Pending.Append (Item);
            Pending_Image_Bytes := Pending_Image_Bytes + Image_Bytes;
            Result := Queued;
         end if;
      end Submit;

      procedure Drain
        (Items : out Message_List; Close_When_Empty : Boolean := False) is
      begin
         Items.Clear;
         Message_Vectors.Move (Items, Pending);
         Pending_Image_Bytes := 0;
         if Close_When_Empty and then Items.Is_Empty then
            Active := False;
         end if;
      end Drain;

      procedure Close_Run (Items : out Message_List) is
      begin
         Active := False;
         Drain (Items);
      end Close_Run;
   end Inbox;

end LLM.Steering;
