with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Coyote_GUI;
with LLM.User_Images;

package body Coyote_App.Frontend is
   procedure Set_Status_Snapshot
     (F          : in out Instance;
      Text       :        String;
      Snapshot   :        Coyote_GUI.Status_Snapshot;
      Plain_Text :        String)
   is
      pragma Unreferenced (Text, Snapshot);
   begin
      --  The class-wide view forces a dispatching call to the concrete
      --  Set_Status; a static call to the abstract primitive is illegal.
      Set_Status (Instance'Class (F), Plain_Text);
   end Set_Status_Snapshot;

   procedure Begin_Image_Request
     (F : in out Instance; Text : String;
      Images : LLM.Types.User_Images.Vector;
      Kind : Request_Kind := Prompt)
   is
      Display : Unbounded_String := To_Unbounded_String (Text);
   begin
      for I in Images.First_Index .. Images.Last_Index loop
         if Length (Display) /= 0 then
            Append (Display, ASCII.LF);
         end if;
         Append (Display, LLM.User_Images.Marker (Images (I), I));
      end loop;
      Begin_Request (Instance'Class (F), To_String (Display), Kind);
   end Begin_Image_Request;

end Coyote_App.Frontend;
