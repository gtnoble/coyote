--  LLM.Types body.
--
--  Project: coyote
--  For revision history, see the project version-control log.

with Ada.Characters.Handling;
with Ada.Strings;
with Ada.Strings.Fixed;

package body LLM.Types is

   function "+" (Left : Usage; Right : Usage) return Usage is
   begin
      return
        (Input          => Left.Input + Right.Input,
         Output         => Left.Output + Right.Output,
         Cache_Read       => Left.Cache_Read + Right.Cache_Read,
         Cache_Read_Known =>
           Left.Cache_Read_Known and Right.Cache_Read_Known,
         Cache_Write    => Left.Cache_Write + Right.Cache_Write,
         Thinking       => Left.Thinking + Right.Thinking,
         Context_Tokens => Left.Context_Tokens + Right.Context_Tokens);
   end "+";

   function Canonical_Input_Modes (Modes : String) return String is
      use Ada.Strings.Unbounded;

      Max_Tokens : constant := 32;
      type Token_List is array (1 .. Max_Tokens) of Unbounded_String;

      Tokens : Token_List;
      Count  : Natural := 0;

      Has_Text   : Boolean := False;
      Has_Image  : Boolean := False;
      Has_Audio  : Boolean := False;
      Has_Video  : Boolean := False;
      Has_File   : Boolean := False;
      Result     : Unbounded_String := Null_Unbounded_String;
      Unknowns   : Unbounded_String := Null_Unbounded_String;

      function Class_Of (Token : String) return String is
         Lower : constant String :=
           Ada.Characters.Handling.To_Lower
             (Ada.Strings.Fixed.Trim (Token, Ada.Strings.Both));
      begin
         if Lower'Length = 0 then
            return "";
         elsif Lower = "text" or else Lower = "image"
           or else Lower = "audio" or else Lower = "video"
           or else Lower = "file"
         then
            return Lower;
         elsif Lower = "pdf" then
            return "file";
         elsif Lower'Length > 6
           and then Lower (Lower'First .. Lower'First + 5) = "image/"
         then
            return "image";
         elsif Lower'Length > 6
           and then Lower (Lower'First .. Lower'First + 5) = "audio/"
         then
            return "audio";
         elsif Lower'Length > 6
           and then Lower (Lower'First .. Lower'First + 5) = "video/"
         then
            return "video";
         elsif Ada.Strings.Fixed.Index (Lower, "/") > 0 then
            return "file";
         else
            return Lower;
         end if;
      end Class_Of;

      procedure Push_Token (Token : String) is
         Trimmed : constant String :=
           Ada.Strings.Fixed.Trim (Token, Ada.Strings.Both);
      begin
         if Trimmed'Length > 0 and then Count < Max_Tokens then
            Count          := Count + 1;
            Tokens (Count) := To_Unbounded_String (Trimmed);
         end if;
      end Push_Token;

      procedure Append_Item (Item : String) is
      begin
         if Length (Result) > 0 then
            Append (Result, ", ");
         end if;
         Append (Result, Item);
      end Append_Item;

      Start : Natural := Modes'First;

   begin
      for I in Modes'Range loop
         if Modes (I) = ',' then
            Push_Token (Modes (Start .. I - 1));
            Start := I + 1;
         end if;
      end loop;
      if Start <= Modes'Last then
         Push_Token (Modes (Start .. Modes'Last));
      end if;

      for I in 1 .. Count loop
         declare
            Class : constant String := Class_Of (To_String (Tokens (I)));
         begin
            if Class = "text" then
               Has_Text := True;
            elsif Class = "image" then
               Has_Image := True;
            elsif Class = "audio" then
               Has_Audio := True;
            elsif Class = "video" then
               Has_Video := True;
            elsif Class = "file" then
               Has_File := True;
            end if;
         end;
      end loop;

      if Has_Text then
         Append_Item ("text");
      end if;
      if Has_Image then
         Append_Item ("image");
      end if;
      if Has_Audio then
         Append_Item ("audio");
      end if;
      if Has_Video then
         Append_Item ("video");
      end if;
      if Has_File then
         Append_Item ("file");
      end if;

      for I in 1 .. Count loop
         declare
            Class : constant String := Class_Of (To_String (Tokens (I)));
         begin
            if Class'Length > 0
              and then Class /= "text"
              and then Class /= "image"
              and then Class /= "audio"
              and then Class /= "video"
              and then Class /= "file"
              and then
                Ada.Strings.Fixed.Index
                  (To_String (Unknowns), "[" & Class & "]") = 0
            then
               Append (Unknowns, "[" & Class & "]");
               Append_Item (Class);
            end if;
         end;
      end loop;

      return To_String (Result);
   end Canonical_Input_Modes;

end LLM.Types;
