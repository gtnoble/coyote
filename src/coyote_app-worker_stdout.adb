--  Coyote_App.Worker_Stdout body.
--
--  Project: coyote
--  For revision history, see the project version-control log.

with Ada.Directories;
with Ada.Text_IO;
with GNATCOLL.JSON; use GNATCOLL.JSON;

package body Coyote_App.Worker_Stdout is

   use type Ada.Directories.File_Kind;
   use type GNATCOLL.JSON.JSON_Value_Type;

   --  ── Private helpers ──────────────────────────────────────────────────

   protected Emission is
      procedure Claim (Claimed : out Boolean);
   private
      Emitted : Boolean := False;
   end Emission;

   protected body Emission is
      procedure Claim (Claimed : out Boolean) is
      begin
         Claimed := not Emitted;
         Emitted := True;
      end Claim;
   end Emission;

   function Live_Session_Path (Path : String) return String is
   begin
      if Path'Length = 0 then
         return "";
      end if;
      if Ada.Directories.Exists (Path)
        and then Ada.Directories.Kind (Path) = Ada.Directories.Ordinary_File
      then
         return Path;
      end if;
      return "";
   exception
      when others =>
         return "";
   end Live_Session_Path;

   function Field_From_Result (Json : String; Field_Name : String)
      return String
   is
   begin
      if Json'Length = 0 then
         return "";
      end if;
      declare
         Parsed : constant Read_Result := Read (Json);
      begin
         if not Parsed.Success
           or else Parsed.Value.Kind /= JSON_Object_Type
         then
            return "";
         end if;
         if Parsed.Value.Has_Field (Field_Name)
           and then Parsed.Value.Get (Field_Name).Kind = JSON_String_Type
         then
            return Parsed.Value.Get (Field_Name).Get;
         end if;
         return "";
      end;
   exception
      when others =>
         return "";
   end Field_From_Result;

   --  ── Write_Session_Record ─────────────────────────────────────────────

   procedure Write_Session_Record
     (Session_Id   : String;
      Session_Path : String)
   is
      Record_Value : constant JSON_Value := Create_Object;
      Live_Path    : constant String := Live_Session_Path (Session_Path);
   begin
      Record_Value.Set_Field ("type", "session");
      if Session_Id'Length > 0 then
         Record_Value.Set_Field ("session_id", Create (Session_Id));
      else
         Record_Value.Set_Field ("session_id", JSON_Null);
      end if;
      --  The path is verified here because callers may delete an empty
      --  session during cleanup after capturing its creation path.
      if Live_Path'Length > 0 then
         Record_Value.Set_Field ("session_path", Create (Live_Path));
      else
         Record_Value.Set_Field ("session_path", JSON_Null);
      end if;
      Ada.Text_IO.Put_Line (Write (Record_Value));
   end Write_Session_Record;

   --  ── Write_Outcome_Record ─────────────────────────────────────────────

   procedure Write_Outcome_Record
     (Output_Text : String;
      Error_Text  : String)
   is
      Record_Value : constant JSON_Value := Create_Object;
   begin
      if Error_Text'Length > 0 then
         Record_Value.Set_Field ("error", Create (Error_Text));
      elsif Output_Text'Length > 0 then
         Record_Value.Set_Field ("output", Create (Output_Text));
      else
         Record_Value.Set_Field ("error", Create ("No response from agent"));
      end if;
      Ada.Text_IO.Put_Line (Write (Record_Value));
   end Write_Outcome_Record;

   --  ── Write_Subagent_Report ────────────────────────────────────────────

   procedure Write_Subagent_Report
     (Session_Id   : String;
      Session_Path : String;
      Output_Text  : String;
      Error_Text   : String)
   is
      Claimed : Boolean;
   begin
      Emission.Claim (Claimed);
      if not Claimed then
         return;
      end if;
      Write_Session_Record (Session_Id, Session_Path);
      Ada.Text_IO.Flush;
      Write_Outcome_Record (Output_Text, Error_Text);
   end Write_Subagent_Report;

   --  ── Existing_Session_Path ────────────────────────────────────────────

   function Existing_Session_Path (Path : String) return String is
   begin
      return Live_Session_Path (Path);
   end Existing_Session_Path;

   --  ── Result extraction ────────────────────────────────────────────────

   function Output_From_Result (Json : String) return String is
   begin
      return Field_From_Result (Json, "output");
   end Output_From_Result;

   function Error_From_Result (Json : String) return String is
   begin
      return Field_From_Result (Json, "error");
   end Error_From_Result;

   --  ── Write_Result_Report ──────────────────────────────────────────────

   procedure Write_Result_Report
     (Session_Id           : String;
      Session_Path         : String;
      Result_Json          : String;
      Missing_Result_Error : String := "")
   is
      Output : constant String := Output_From_Result (Result_Json);
      Error  : constant String := Error_From_Result (Result_Json);
   begin
      Write_Subagent_Report
        (Session_Id   => Session_Id,
         Session_Path => Session_Path,
         Output_Text  => Output,
         Error_Text   =>
           (if Error'Length > 0 then Error
            elsif Output'Length > 0 then ""
            else Missing_Result_Error));
   end Write_Result_Report;

end Coyote_App.Worker_Stdout;
