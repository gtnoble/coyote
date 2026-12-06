--  Coyote_Utils body.
--
--  Project: coyote
--  For revision history, see the project version-control log.

with Ada.Command_Line;
with Ada.Directories;
with Ada.Environment_Variables;
with Ada.Exceptions;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Streams.Stream_IO;
with GNAT.OS_Lib;

package body Coyote_Utils is

   function Sanitize_UTF8 (Text : String) return String is
      Result      : Unbounded_String;
      I           : Natural         := Text'First;
      Replacement : constant String :=
        Character'Val (16#EF#) & Character'Val (16#BF#)
        & Character'Val (16#BD#);  --  U+FFFD
   begin
      while I <= Text'Last loop
         declare
            C : constant Character := Text (I);
            B : constant Natural   := Character'Pos (C);
         begin
            --  ASCII (0x00..0x7F): single byte, always valid.
            if B <= 16#7F# then
               Append (Result, C);
               I := I + 1;

               --  2-byte sequence leader (0xC2..0xDF).
               --  0xC0 and 0xC1 are excluded — they can only encode overlong
               --  sequences (would represent ASCII in two bytes).
            elsif B >= 16#C2# and then B <= 16#DF# then
               if I + 1 <= Text'Last
                 and then Character'Pos (Text (I + 1)) >= 16#80#
                 and then Character'Pos (Text (I + 1)) <= 16#BF#
               then
                  Append (Result, C);
                  Append (Result, Text (I + 1));
                  I := I + 2;
               else
                  Append (Result, Replacement);
                  I := I + 1;
               end if;

               --  3-byte sequence leader (0xE0..0xEF).
            elsif B >= 16#E0# and then B <= 16#EF# then
               if I + 2 <= Text'Last
                 and then Character'Pos (Text (I + 1)) >= 16#80#
                 and then Character'Pos (Text (I + 1)) <= 16#BF#
                 and then Character'Pos (Text (I + 2)) >= 16#80#
                 and then Character'Pos (Text (I + 2)) <= 16#BF#
                 and then
                 (B /= 16#E0# or else Character'Pos (Text (I + 1)) >= 16#A0#)
                 and then
                 (B /= 16#ED# or else Character'Pos (Text (I + 1)) <= 16#9F#)
               then
                  Append (Result, C);
                  Append (Result, Text (I + 1));
                  Append (Result, Text (I + 2));
                  I := I + 3;
               else
                  Append (Result, Replacement);
                  I := I + 1;
               end if;

               --  4-byte sequence leader (0xF0..0xF4).
               --  0xF5..0xF7 would encode code points beyond U+10FFFF and are
               --  excluded; 0xF8..0xFF are original UTF-8 spec bytes that are
               --  never valid.
            elsif B >= 16#F0# and then B <= 16#F4# then
               if I + 3 <= Text'Last
                 and then Character'Pos (Text (I + 1)) >= 16#80#
                 and then Character'Pos (Text (I + 1)) <= 16#BF#
                 and then Character'Pos (Text (I + 2)) >= 16#80#
                 and then Character'Pos (Text (I + 2)) <= 16#BF#
                 and then Character'Pos (Text (I + 3)) >= 16#80#
                 and then Character'Pos (Text (I + 3)) <= 16#BF#
                 and then
                 (B /= 16#F0# or else Character'Pos (Text (I + 1)) >= 16#90#)
                 and then
                 (B /= 16#F4# or else Character'Pos (Text (I + 1)) <= 16#8F#)
               then
                  Append (Result, C);
                  Append (Result, Text (I + 1));
                  Append (Result, Text (I + 2));
                  Append (Result, Text (I + 3));
                  I := I + 4;
               else
                  Append (Result, Replacement);
                  I := I + 1;
               end if;

               --  Continuation byte without a leader (0x80..0xBF),
               --  overlong leaders (0xC0, 0xC1), out-of-range leaders
               --  (0xF5..0xFF): all invalid.
            else
               Append (Result, Replacement);
               I := I + 1;
            end if;
         end;
      end loop;
      return To_String (Result);
   end Sanitize_UTF8;

   function Current_Recursion_Depth return Natural is
      Text : constant String :=
        Ada.Environment_Variables.Value ("COYOTE_RECURSION_DEPTH", "0");
      Value : Natural := 0;
   begin
      if Text'Length = 0 then
         raise Constraint_Error with "empty recursion depth";
      end if;

      for Character_Value of Text loop
         declare
            Digit : Natural;
         begin
            if Character_Value not in '0' .. '9' then
               raise Constraint_Error
                 with "recursion depth is not a nonnegative integer";
            end if;
            Digit := Character'Pos (Character_Value) - Character'Pos ('0');
            if Value > (Natural'Last - Digit) / 10 then
               raise Constraint_Error with "recursion depth is too large";
            end if;
            Value := Value * 10 + Digit;
         end;
      end loop;

      return Value;
   exception
      when E : Constraint_Error =>
         raise Bad_Arg_Error
           with "invalid COYOTE_RECURSION_DEPTH: " & Text & " ("
           & Ada.Exceptions.Exception_Message (E) & ")";
   end Current_Recursion_Depth;

   --  Read the entire file at Path using Stream_IO chunk-based reading.
   --  Unlike Text_IO.Get_Line, this handles files with very long lines
   --  (including single-line JSON) without stack overflow.
   function Read_Whole_File_Or_Raise (Path : String) return String is
      package Stream_IO renames Ada.Streams.Stream_IO;
      Independent_Stream : constant String := "shared=no";
      File    : Stream_IO.File_Type;
      Content : Unbounded_String;
      Buffer  : Ada.Streams.Stream_Element_Array (1 .. 8_192);
      pragma Suppress_Initialization (Buffer);
      Last : Ada.Streams.Stream_Element_Offset;
      use type Ada.Streams.Stream_Element_Offset;
   begin
      --  GNAT's default rejects overlapping opens; shared=yes would use
      --  the same stream and offset. Give each reader an independent one.
      Stream_IO.Open (File, Stream_IO.In_File, Path,
                      Form => Independent_Stream);

      Read_Chunks :
      loop
         Stream_IO.Read (File, Buffer, Last);
         exit Read_Chunks when Last = 0;
         for I in 1 .. Last loop
            Append (Content, Character'Val (Buffer (I)));
         end loop;
      end loop Read_Chunks;

      Stream_IO.Close (File);
      return To_String (Content);
   exception
      when others =>
         if Stream_IO.Is_Open (File) then
            Stream_IO.Close (File);
         end if;
         raise;
   end Read_Whole_File_Or_Raise;

   function Read_Whole_File (Path : String) return String is
   begin
      return Read_Whole_File_Or_Raise (Path);
   exception
      when others =>
         return "";
   end Read_Whole_File;

   function Read_File_If_Exists (Path : String) return String is
   begin
      return Read_Whole_File (Path);
   end Read_File_If_Exists;

   function Resolve_Active_Executable_Path return String is
   begin
      if Ada.Directories.Exists ("/proc/self/exe") then
         declare
            Resolved : constant String :=
              GNAT.OS_Lib.Normalize_Pathname
                ("/proc/self/exe", Resolve_Links => True);
         begin
            if Resolved'Length > 0
              and then GNAT.OS_Lib.Is_Absolute_Path (Resolved)
            then
               return Resolved;
            end if;
         end;
      end if;

      declare
         Command : constant String := Ada.Command_Line.Command_Name;
         Resolved : constant String :=
           GNAT.OS_Lib.Normalize_Pathname
             (Command, Resolve_Links => True);
      begin
         if Resolved'Length > 0
           and then GNAT.OS_Lib.Is_Absolute_Path (Resolved)
         then
            return Resolved;
         end if;

         return Ada.Directories.Full_Name (Command);
      end;
   exception
      when others =>
         begin
            return Ada.Directories.Full_Name
              (Ada.Command_Line.Command_Name);
         exception
            when others =>
               return Ada.Command_Line.Command_Name;
         end;
   end Resolve_Active_Executable_Path;

   --  Package elaboration captures the image before a later atomic rebuild
   --  can detach /proc/self/exe from its original pathname.
   Cached_Executable_Path : constant String :=
     Resolve_Active_Executable_Path;

   function Active_Executable_Path return String is
   begin
      return Cached_Executable_Path;
   end Active_Executable_Path;

   function Available_Executable_Path return String is
      use type Ada.Directories.File_Kind;
   begin
      if not GNAT.OS_Lib.Is_Absolute_Path (Cached_Executable_Path)
        or else not GNAT.OS_Lib.Is_Executable_File (Cached_Executable_Path)
      then
         return "";
      end if;

      if Ada.Directories.Kind (Cached_Executable_Path)
        /= Ada.Directories.Ordinary_File
      then
         return "";
      end if;

      return Cached_Executable_Path;
   exception
      when others =>
         return "";
   end Available_Executable_Path;

   function Shell_Quote (Value : String) return String is
      Result : Unbounded_String;
   begin
      Append (Result, "'");
      for Character_Value of Value loop
         if Character_Value = ''' then
            Append (Result, "'\''");
         else
            Append (Result, Character_Value);
         end if;
      end loop;
      Append (Result, "'");
      return To_String (Result);
   end Shell_Quote;

   function Resolve_Text_Arg (Arg : String) return String is
   begin
      if Arg'Length = 0 then
         return "";
      end if;

      if Arg (Arg'First) /= '@' then
         return Arg;
      end if;

      declare
         Path : constant String := Arg (Arg'First + 1 .. Arg'Last);
      begin
         if Path'Length = 0 then
            raise Bad_Arg_Error with "missing file path after '@'";
         end if;

         if not Ada.Directories.Exists (Path) then
            raise Bad_Arg_Error with "file not found: " & Path;
         end if;

         declare
            Content : constant String := Read_File_If_Exists (Path);
         begin
            return Content;
         end;
      end;
   end Resolve_Text_Arg;

   function Strip_Session_Prefix (S : String) return String is
      Prefix : constant String := "coyote-session+";
   begin
      if S'Length > Prefix'Length
        and then S (S'First .. S'First + Prefix'Length - 1) = Prefix
      then
         return S (S'First + Prefix'Length .. S'Last);
      end if;
      return S;
   end Strip_Session_Prefix;

end Coyote_Utils;
