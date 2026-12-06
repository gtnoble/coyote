--  Session_Lister body.
--
--  Project: coyote
--  For revision history, see the project version-control log.

with Ada.Calendar;
with Ada.Calendar.Formatting;
with Ada.Characters.Handling;
with Ada.Containers.Generic_Array_Sort;
with Ada.Containers.Hashed_Maps;
with Ada.Directories;
with Ada.Environment_Variables;
with Ada.Exceptions;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Strings.Unbounded.Hash;
with Ada.Streams.Stream_IO;
with Ada.Strings.Fixed;
with Ada.Text_IO;
with Coyote_App.Utils;
with Coyote_Canvas.Revisions.Recovery;
with Coyote_Canvas.Store.Workspaces;
with Coyote_Process_Control;
with Coyote_Session_Transactions;
with LLM.Tool_Capture;
with GNATCOLL.JSON;         use GNATCOLL.JSON;

package body Session_Lister is

   --  ── Encode_Cwd ────────────────────────────────────────────────────────

   function Encode_Cwd (Cwd : String) return String is
      Result : Unbounded_String := To_Unbounded_String ("--");
      Start  : constant Natural :=
        (if Cwd'Length > 0 and then Cwd (Cwd'First) = '/' then Cwd'First + 1
         else Cwd'First);
   begin
      for I in Start .. Cwd'Last loop
         Append (Result, (if Cwd (I) = '/' then '-' else Cwd (I)));
      end loop;
      Append (Result, "--");
      return To_String (Result);
   end Encode_Cwd;

   --  ── Sessions_Dir ──────────────────────────────────────────────────────

   function Sessions_Dir (Cwd : String) return String is
      use Ada.Environment_Variables;
      Home : constant String :=
        (if Exists ("HOME") then Value ("HOME") else "");
   begin
      return Home & "/.coyote/sessions/" & Encode_Cwd (Cwd);
   end Sessions_Dir;

   function Prepare_Sessions_Dir (Cwd : String) return String is
      package Tx renames Coyote_Session_Transactions;
      use Coyote_Process_Control;
      Home : constant String := Ada.Environment_Variables.Value ("HOME", "");
      Root : constant String := Tx.Resolve (Home);
      Project : constant String := Encode_Cwd (Cwd);
      Accepted : Boolean := False;
   begin
      Begin_Persistence_Write (Accepted);
      if not Accepted then
         raise Ada.Text_IO.Use_Error with "Session persistence is frozen";
      end if;
      if not Tx.Prepare_Directory (Root, Project) then
         raise Ada.Text_IO.Use_Error with
           "Cannot prepare or sync the session hierarchy under HOME";
      end if;
      declare
         Parent : constant String := Tx.Resolve
           (Root & "/.coyote/sessions/" & Project);
      begin
         if Parent'Length = 0 then
            raise Ada.Text_IO.Use_Error with "Cannot resolve session path";
         end if;
         End_Persistence_Write;
         Accepted := False;
         return Parent;
      end;
   exception
      when others =>
         if Accepted then
            End_Persistence_Write;
         end if;
         raise;
   end Prepare_Sessions_Dir;

   --  ── Format_Timestamp ─────────────────────────────────────────────────

   function Format_Timestamp (Ts : String) return String is
   begin
      if Ts'Length < 16 then
         return Ts;
      end if;
      declare
         Result : String := Ts (Ts'First .. Ts'First + 15);
      begin
         for I in Result'Range loop
            if Result (I) = 'T' then
               Result (I) := ' ';
            end if;
         end loop;
         return Result;
      end;
   end Format_Timestamp;

   --  ── JSON helpers ─────────────────────────────────────────────────────

   --  Safely read a string field; return "" if absent or wrong type.
   function Get_String (Val : JSON_Value; Field : UTF8_String) return String is
   begin
      if Val.Has_Field (Field) and then Val.Get (Field).Kind = JSON_String_Type
      then
         return Val.Get (Field).Get;
      end if;
      return "";
   end Get_String;

   --  Safely read an integer field; return 0 if absent or wrong type.
   function Get_Integer
     (Val : JSON_Value; Field : UTF8_String) return Long_Integer
   is
   begin
      if Val.Has_Field (Field) and then Val.Get (Field).Kind = JSON_Int_Type
      then
         return Val.Get (Field).Get;
      end if;
      return 0;
   end Get_Integer;

   --  Safely read an object field; return JSON_Null if absent or wrong type.
   function Get_Object
     (Val : JSON_Value; Field : UTF8_String) return JSON_Value
   is
   begin
      if Val.Has_Field (Field) and then Val.Get (Field).Kind = JSON_Object_Type
      then
         return Val.Get (Field);
      end if;
      return JSON_Null;
   end Get_Object;

   --  Format a Unix-millisecond timestamp into "YYYY-MM-DD HH:MM".
   function Format_Unix_Milliseconds (Ms : Long_Integer) return String is
      use Ada.Calendar;
      use Ada.Calendar.Formatting;

      Epoch     : constant Time         :=
        Ada.Calendar.Time_Of
          (Year => 1_970, Month => 1, Day => 1, Seconds => 0.0);
      Seconds   : constant Long_Integer := Ms / 1_000;
      Remainder : constant Long_Integer := Ms mod 1_000;
      Raw       : constant String       :=
        Image
          (Epoch + Duration (Seconds) + Duration (Remainder) / 1_000.0,
           Include_Time_Fraction => False);
   begin
      if Raw'Length >= 16 then
         return Raw (Raw'First .. Raw'First + 15);
      end if;
      return Raw;
   exception
      when others =>
         return
           Ada.Strings.Fixed.Trim (Long_Integer'Image (Ms), Ada.Strings.Both);
   end Format_Unix_Milliseconds;

   --  Return the direct message object for either supported session format.
   function Message_Object (Val : JSON_Value) return JSON_Value is
      Role : constant String := Get_String (Val, "role");
   begin
      if Role = "user" or else Role = "assistant" or else Role = "toolResult"
      then
         return Val;
      end if;

      if Get_String (Val, "type") = "message" then
         return Get_Object (Val, "message");
      end if;

      return JSON_Null;
   end Message_Object;

   --  Extract the text of the first direct user-message content block.
   function First_User_Text (Msg : JSON_Value) return String is
   begin
      if Get_String (Msg, "role") /= "user" then
         return "";
      end if;
      if not Msg.Has_Field ("content")
        or else Msg.Get ("content").Kind /= JSON_Array_Type
      then
         return "";
      end if;
      declare
         Content : constant JSON_Array := Msg.Get ("content");
      begin
         for I in 1 .. Length (Content) loop
            declare
               Block : constant JSON_Value := Get (Content, I);
            begin
               if Block.Kind = JSON_Object_Type
                 and then Get_String (Block, "type") = "text"
               then
                  declare
                     Text : constant String := Get_String (Block, "text");
                  begin
                     if Text'Length > 0 then
                        --  Collapse whitespace runs to a single space.
                        declare
                           Result   : Unbounded_String;
                           In_Space : Boolean := False;
                        begin
                           for C of Text loop
                              if Ada.Characters.Handling.Is_Space (C) then
                                 if not In_Space then
                                    Append (Result, ' ');
                                    In_Space := True;
                                 end if;
                              else
                                 Append (Result, C);
                                 In_Space := False;
                              end if;
                           end loop;
                           declare
                              Trimmed : constant String :=
                                To_String
                                  (Ada.Strings.Unbounded.Trim
                                     (Result, Ada.Strings.Both));
                           begin
                              if Trimmed'Length <= SNIPPET_MAX then
                                 return Trimmed;
                              end if;
                              return
                                Trimmed
                                  (Trimmed'First ..
                                       Trimmed'First + SNIPPET_MAX - 1)
                                & "...";
                           end;
                        end;
                     end if;
                  end;
               end if;
            end;
         end loop;
      end;
      return "";
   end First_User_Text;

   --  ── Read_Line ─────────────────────────────────────────────────────────
   --
   --  Read one complete line from File into an Unbounded_String.
   --  Unlike the Ada.Text_IO.Get_Line function form, this never overflows
   --  the stack on very long lines: it uses the fixed-buffer procedure form
   --  in a loop and simply appends each chunk to the result.

   function Read_Line (File : Ada.Text_IO.File_Type) return Unbounded_String is
      Chunk  : String (1 .. 65_536);   --  64 KiB per iteration
      Last   : Natural;
      Result : Unbounded_String;
   begin
      loop
         Ada.Text_IO.Get_Line (File, Chunk, Last);
         Append (Result, Chunk (1 .. Last));
         exit when Last < Chunk'Last;
      end loop;
      return Result;
   end Read_Line;

   --  ── Parse_Session_File ────────────────────────────────────────────────

   function Parse_Session_File (Path : String) return Session_Info is
      File   : Ada.Text_IO.File_Type;
      Result : Session_Info;
      Line_N : Natural := 0;
   begin
      Ada.Text_IO.Open (File, Ada.Text_IO.In_File, Path);
      while not Ada.Text_IO.End_Of_File (File) loop
         declare
            Line : constant String := To_String (Read_Line (File));
         begin
            if Line'Length > 0 then
               Line_N := Line_N + 1;
               declare
                  Parse_Result : constant Read_Result := Read (Line);
               begin
                  if Parse_Result.Success then
                     declare
                        Obj     : constant JSON_Value := Parse_Result.Value;
                        Kind    : constant String := Get_String (Obj, "type");
                        Role    : constant String := Get_String (Obj, "role");
                        Message : constant JSON_Value := Message_Object (Obj);
                     begin
                        if Line_N = 1 then
                           if Kind = "session" then
                              Result.UUID :=
                                To_Unbounded_String (Get_String (Obj, "id"));
                              Result.Date :=
                                To_Unbounded_String
                                  (Format_Timestamp
                                     (Get_String (Obj, "timestamp")));
                           elsif Obj.Kind = JSON_Object_Type
                             and then Get_String (Obj, "id")'Length > 0
                             and then Obj.Has_Field ("createdAt")
                           then
                              Result.UUID :=
                                To_Unbounded_String (Get_String (Obj, "id"));
                              Result.Date :=
                                To_Unbounded_String
                                  (Format_Unix_Milliseconds
                                     (Get_Integer (Obj, "createdAt")));
                           end if;
                           declare
                              Parent : constant String :=
                                Get_String (Obj, "parentSession");
                           begin
                              if Parent'Length > 0 then
                                 Result.Parent_Id :=
                                   To_Unbounded_String (Parent);
                              end if;
                           end;
                           declare
                              Relation : constant String :=
                                Get_String (Obj, "parentRelation");
                           begin
                              Result.Is_Fork := Relation = "fork";
                           end;

                        elsif Kind = "session_info"
                          or else Role = "session_info"
                        then
                           declare
                              Session_Name : constant String :=
                                Get_String (Obj, "name");
                           begin
                              if Session_Name'Length > 0 then
                                 Result.Name :=
                                   To_Unbounded_String (Session_Name);
                              end if;
                           end;

                        elsif Message.Kind = JSON_Object_Type
                          and then Length (Result.Snippet) = 0
                        then
                           declare
                              Snippet : constant String :=
                                First_User_Text (Message);
                           begin
                              if Snippet'Length > 0 then
                                 Result.Snippet :=
                                   To_Unbounded_String (Snippet);
                              end if;
                           end;
                        end if;
                     end;
                  end if;
               end;
            end if;
         end;
         --  Stop once UUID and snippet are collected.  Name is
         --  optional — session_info may be absent (Create_Session
         --  does not write it; only Fork_Session does).
         exit when Length (Result.UUID) > 0
           and then Length (Result.Snippet) > 0;
      end loop;
      Ada.Text_IO.Close (File);
      return Result;
   exception
      when Ex : others =>
         Ada.Text_IO.Put_Line
           (Ada.Text_IO.Standard_Error,
            "Parse_Session_File failed for " & Path & ": "
            & Ada.Exceptions.Exception_Information (Ex));
         if Ada.Text_IO.Is_Open (File) then
            Ada.Text_IO.Close (File);
         end if;
         return Result;
   end Parse_Session_File;

   --  ── List_Sessions ─────────────────────────────────────────────────────

   function List_Sessions (Cwd : String) return Session_Vectors.Vector is
      use Ada.Directories;
      Dir    : constant String := Sessions_Dir (Cwd);
      Result : Session_Vectors.Vector;
   begin
      if not Exists (Dir) then
         return Result;
      end if;

      declare
         Search    : Search_Type;
         Dir_Entry : Directory_Entry_Type;
      begin
         Start_Search
           (Search,
            Dir,
            "*.jsonl",
            (Ordinary_File => True,
             others        => False));
         while More_Entries (Search) loop
            Get_Next_Entry (Search, Dir_Entry);
            declare
               Info : constant Session_Info :=
                 Parse_Session_File (Full_Name (Dir_Entry));
            begin
               if Length (Info.UUID) > 0 then
                  Result.Append (Info);
               end if;
            end;
         end loop;
         End_Search (Search);
      end;

      --  Sort newest first by Date (ISO strings sort lexicographically).
      declare
         function Newer (A, B : Session_Info) return Boolean is
         begin
            return To_String (A.Date) > To_String (B.Date);
         end Newer;

         type Info_Array is
           array (Natural range <>)
           of Session_Info;

         procedure Sort_Array is new Ada.Containers.Generic_Array_Sort
           (Index_Type   => Natural,
            Element_Type => Session_Info,
            Array_Type   => Info_Array,
            "<"          => Newer);

         Arr : Info_Array (0 .. Natural (Result.Length) - 1);
      begin
         for I in Arr'Range loop
            Arr (I) := Result (I);
         end loop;
         Sort_Array (Arr);
         Result.Clear;
         for Element of Arr loop
            Result.Append (Element);
         end loop;
      end;

      return Result;
   end List_Sessions;

   procedure Print_TSV (Cwd : String) is
      Sessions : constant Session_Vectors.Vector := List_Sessions (Cwd);
   begin
      for Item of Sessions loop
         Ada.Text_IO.Put_Line
           (To_String (Item.UUID) & ASCII.HT & To_String (Item.Name)
            & ASCII.HT & To_String (Item.Date) & ASCII.HT
            & To_String (Item.Snippet));
      end loop;
   end Print_TSV;

   --  ── Session-file lookup cache ─────────────────────────────────────────
   --
   --  Find_Session_File is invoked O(1 + tool calls) times per session load
   --  and a full directory scan per call dominated the load cost.  Positive
   --  results are memoised per process and revalidated with a single file
   --  existence check so external deletions still fall back to a rescan.
   --  Session creation and fork register their new paths directly.

   package Path_Maps is new Ada.Containers.Hashed_Maps
     (Key_Type        => Unbounded_String,
      Element_Type    => Unbounded_String,
      Hash            => Ada.Strings.Unbounded.Hash,
      Equivalent_Keys => "=");

   protected Lookup_Cache is
      procedure Flush;
      procedure Forget (UUID : String);
      procedure Remember (UUID : String; Path : String);
      procedure Lookup
        (UUID : String;
         Path  : out Unbounded_String;
         Found : out Boolean);
      procedure Count_Scan;
      function Hits return Natural;
      function Scans return Natural;
   private
      Map        : Path_Maps.Map;
      Hit_Count  : Natural := 0;
      Scan_Count : Natural := 0;
   end Lookup_Cache;

   protected body Lookup_Cache is

      procedure Flush is
      begin
         Map.Clear;
      end Flush;

      procedure Forget (UUID : String) is
      begin
         Map.Delete (To_Unbounded_String (UUID));
      end Forget;

      procedure Remember (UUID : String; Path : String) is
      begin
         Map.Include
           (To_Unbounded_String (UUID), To_Unbounded_String (Path));
      end Remember;

      procedure Lookup
        (UUID : String;
         Path  : out Unbounded_String;
         Found : out Boolean)
      is
         Position : constant Path_Maps.Cursor :=
           Map.Find (To_Unbounded_String (UUID));
      begin
         if Path_Maps.Has_Element (Position) then
            Path  := Path_Maps.Element (Position);
            Found := True;
            Hit_Count := Hit_Count + 1;
         else
            Path  := Null_Unbounded_String;
            Found := False;
         end if;
      end Lookup;

      procedure Count_Scan is
      begin
         Scan_Count := Scan_Count + 1;
      end Count_Scan;

      function Hits return Natural is (Hit_Count);

      function Scans return Natural is (Scan_Count);

   end Lookup_Cache;

   procedure Flush_Cache is
   begin
      Lookup_Cache.Flush;
   end Flush_Cache;

   function Cache_Hits return Natural is (Lookup_Cache.Hits);

   function Cache_Scans return Natural is (Lookup_Cache.Scans);

   --  ── Find_Session_File ─────────────────────────────────────────────────

   function Find_Session_File (UUID : String) return String is
      use Ada.Directories;

      Home    : constant String :=
        (if
           Ada.Environment_Variables.Exists ("HOME")
         then
           Ada.Environment_Variables.Value ("HOME")
         else "");
      Root    : constant String := Home & "/.coyote/sessions";
      Pattern : constant String := "*" & UUID & "*.jsonl";
      Result  : Unbounded_String;

      --  One full directory scan.  Per-entry guards keep a single oversized
      --  or unreadable project directory from aborting the whole search.
      function Scan_All return String is
         Dir_Search : Search_Type;
         Dir_Entry  : Directory_Entry_Type;
         Found      : Unbounded_String;
      begin
         Lookup_Cache.Count_Scan;
         Start_Search
           (Dir_Search,
            Root,
            "*",
            (Directory => True,
             others    => False));
         Outer_Loop :
         while More_Entries (Dir_Search) loop
            Get_Next_Entry (Dir_Search, Dir_Entry);
            declare
               Base : constant String := Simple_Name (Dir_Entry);
            begin
               if Base /= "." and then Base /= ".." then
                  declare
                     Sub_Dir    : constant String := Full_Name (Dir_Entry);
                     Sub_Search : Search_Type;
                     Sub_Entry  : Directory_Entry_Type;
                     Started    : Boolean := False;
                  begin
                     begin
                        Start_Search
                          (Sub_Search,
                           Sub_Dir,
                           Pattern,
                           (Ordinary_File => True,
                            others        => False));
                        Started := True;
                        if More_Entries (Sub_Search) then
                           Get_Next_Entry (Sub_Search, Sub_Entry);
                           Found := To_Unbounded_String (Full_Name (Sub_Entry));
                        end if;
                     exception
                        --  One unreadable or oversized project directory
                        --  must not abort the search of the remaining ones.
                        when others => null;
                     end;
                     if Started then
                        begin
                           End_Search (Sub_Search);
                        exception
                           when others => null;
                        end;
                     end if;
                  end;
               end if;
            end;
            exit Outer_Loop when Length (Found) > 0;
         end loop Outer_Loop;
         End_Search (Dir_Search);
         return To_String (Found);
      exception
         when others =>
            return "";
      end Scan_All;

   begin
      if UUID'Length = 0 or else not Ada.Directories.Exists (Root) then
         return "";
      end if;

      --  Memoised positive result, revalidated with one stat call.
      declare
         Cached : Unbounded_String;
         Found  : Boolean;
      begin
         Lookup_Cache.Lookup (UUID, Cached, Found);
         if Found then
            if Length (Cached) > 0
              and then Ada.Directories.Exists (To_String (Cached))
            then
               return To_String (Cached);
            end if;
            Lookup_Cache.Forget (UUID);
         end if;
      end;

      Result := To_Unbounded_String (Scan_All);
      if Length (Result) > 0 then
         Lookup_Cache.Remember (UUID, To_String (Result));
      end if;
      return To_String (Result);
   exception
      when others =>
         return "";
   end Find_Session_File;

   procedure Register_Session_File (UUID : String; Path : String) is
   begin
      if UUID'Length > 0 and then Path'Length > 0 then
         Lookup_Cache.Remember (UUID, Path);
      end if;
   end Register_Session_File;

   --  ── Fork_Session ──────────────────────────────────────────────────────

   function Fork_Session
     (Source_UUID : String;
      After_Turn  : Positive;
      Target_Cwd  : String;
      After_Step  : Natural := 0)
      return String
   is
      type Session_Format is
        (Legacy_Format,
         Native_Format);

      --  ── ISO-8601 timestamp helper ─────────────────────────────────────

      function Now_Timestamp return String is
         use Ada.Calendar.Formatting;
         Raw : String :=
           Image (Ada.Calendar.Clock, Include_Time_Fraction => True);
      begin
         for I in Raw'Range loop
            if Raw (I) = ' ' then
               Raw (I) := 'T';
               exit;
            end if;
         end loop;
         return Raw;
      end Now_Timestamp;

      function Now_Unix_Milliseconds return Long_Integer is
         use Ada.Calendar;

         Epoch : constant Time :=
           Time_Of (Year => 1_970, Month => 1, Day => 1, Seconds => 0.0);
      begin
         return Long_Integer ((Clock - Epoch) * 1_000.0);
      end Now_Unix_Milliseconds;

      function Detect_Format (Line : String) return Session_Format is
         Parse_Result : constant Read_Result := Read (Line);
      begin
         if Parse_Result.Success
           and then Get_String (Parse_Result.Value, "type") = "session"
         then
            return Legacy_Format;
         end if;
         return Native_Format;
      end Detect_Format;

      package Rev renames Coyote_Canvas.Revisions;
      package Recovery renames Rev.Recovery;
      package Store renames Coyote_Canvas.Store;
      package Disk renames Store.Workspaces;
      use type Store.Result;

      package Tx renames Coyote_Session_Transactions;
      use type Tx.Result;
      Source_Path : constant String := Tx.Resolve (Find_Session_File (Source_UUID));
      New_UUID    : constant String := Tx.New_UUID;
      Orig_Name   : Unbounded_String;

      package String_Vectors is new Ada.Containers.Vectors
        (Index_Type => Natural, Element_Type => Unbounded_String);
      Source_Lines : String_Vectors.Vector;
      Source_Lock  : Tx.Guard;
      Fork_Canvas  : Rev.Workspace;
      Fork_Assets  : Disk.Raster_Set;
      Fork_Tiles   : Disk.Tile_Set;

      procedure Read_Canvas_References
        (Last : Natural; Refs : out Recovery.References; Count : out Natural)
      is
         procedure Include (Drawing, Revision : String) is
         begin
            if Drawing'Length /= Rev.Stable_Id'Length or else
              Revision'Length /= Rev.Stable_Id'Length
            then
               raise Recovery.Invalid_Snapshot with "Invalid user image IDs";
            end if;
            for I in 1 .. Count loop
               if Refs (I).Revision = Revision then
                  if Refs (I).Drawing /= Drawing then
                     raise Recovery.Invalid_Snapshot with "Conflicting drawing IDs";
                  end if;
                  return;
               end if;
            end loop;
            if Count = Refs'Length then
               raise Recovery.Invalid_Snapshot with "Too many forked revisions";
            end if;
            Count := Count + 1;
            Refs (Count) := (Drawing, Revision);
         end Include;
      begin
         Count := 0;
         for I in Source_Lines.First_Index + 1 .. Last loop
            declare
               Parsed : constant Read_Result := Read (To_String (Source_Lines (I)));
            begin
               if Parsed.Success then
                  declare
                     Msg : constant JSON_Value := Message_Object (Parsed.Value);
                  begin
                     if Msg.Kind = JSON_Object_Type and then
                       Get_String (Msg, "role") = "user" and then
                       Msg.Get ("content").Kind = JSON_Array_Type
                     then
                        declare
                           Content : constant JSON_Array := Msg.Get ("content");
                        begin
                           for J in 1 .. Length (Content) loop
                              declare
                                 Block : constant JSON_Value := Get (Content, J);
                              begin
                                 if Block.Kind = JSON_Object_Type and then
                                   Get_String (Block, "type") = "image"
                                 then
                                    Include (Get_String (Block, "drawingId"),
                                             Get_String (Block, "revisionId"));
                                 end if;
                              end;
                           end loop;
                        end;
                     end if;
                  end;
               end if;
            end;
         end loop;
      end Read_Canvas_References;

   begin
      if Source_Path'Length = 0 then
         return "";
      end if;

      --  ── Pass 1: read all source lines into memory ─────────────────────

      declare
         File : Ada.Text_IO.File_Type;
         Status : Tx.Result;
      begin
         Tx.Wait_For_Lock (Source_Path, Source_Lock, Status);
         if Status /= Tx.Acquired then
            return "";
         end if;
         Ada.Text_IO.Open (File, Ada.Text_IO.In_File, Source_Path);
         while not Ada.Text_IO.End_Of_File (File) loop
            Source_Lines.Append (Read_Line (File));
         end loop;
         Ada.Text_IO.Close (File);
      exception
         when Ex : others =>
            if Ada.Text_IO.Is_Open (File) then
               Ada.Text_IO.Close (File);
            end if;
            Ada.Text_IO.Put_Line
              (Ada.Text_IO.Standard_Error,
               "Fork_Session: cannot read source: "
               & Ada.Exceptions.Exception_Message (Ex));
            return "";
      end;

      if Source_Lines.Is_Empty then
         return "";
      end if;

      --  ── Pass 2: find cut point and collect original session name ──────

      declare
         Source_Format   : constant Session_Format :=
           Detect_Format (To_String (Source_Lines (Source_Lines.First_Index)));
         Turns_Complete  : Natural                 := 0;
         Asst_In_Turn    : Natural                 := 0;
         Saw_Assistant   : Boolean                 := False;
         In_Turn         : Boolean                 := False;
         Cut_Index       : Integer                 := -1;
         Step_Triggered  : Boolean := False;  --  target step hit, waiting
         Step_Turns_Done : Natural := 0;       --  turns complete at trigger
      begin
         for I in Source_Lines.First_Index .. Source_Lines.Last_Index loop
            declare
               Line  : constant String      := To_String (Source_Lines (I));
               Parse : constant Read_Result := Read (Line);
            begin
               if Parse.Success then
                  declare
                     Obj  : constant JSON_Value := Parse.Value;
                     Kind : constant String     := Get_String (Obj, "type");
                     Role : constant String     := Get_String (Obj, "role");
                     Msg  : constant JSON_Value := Message_Object (Obj);
                  begin
                     if Kind = "session_info" or else Role = "session_info"
                     then
                        declare
                           N : constant String := Get_String (Obj, "name");
                        begin
                           if N'Length > 0 then
                              Orig_Name := To_Unbounded_String (N);
                           end if;
                        end;

                     elsif Msg.Kind = JSON_Object_Type then
                        declare
                           Msg_Role : constant String :=
                             Get_String (Msg, "role");
                        begin
                           if Msg_Role = "user" and then
                             Coyote_App.Utils.Get_Boolean (Msg, "steering")
                           then
                              --  Keep steering within its enclosing turn.
                              --  A step fork still ends before the next input.
                              if Step_Triggered
                                and then Step_Turns_Done = Turns_Complete
                              then
                                 Cut_Index := I - 1;
                                 exit;
                              end if;
                           elsif Msg_Role = "user" then
                              --  When Step_Triggered is active, a new user
                              --  message means we've passed our target step
                              --  without a matching assistant; exit.
                              if Step_Triggered
                                and then Step_Turns_Done = Turns_Complete
                              then
                                 Cut_Index := I - 1;
                                 exit;
                              end if;

                              if In_Turn and then Saw_Assistant then
                                 Turns_Complete := Turns_Complete + 1;
                                 if After_Step = 0
                                   and then Turns_Complete = After_Turn
                                 then
                                    Cut_Index := I - 1;
                                    exit;
                                 end if;
                              end if;
                              In_Turn       := True;
                              Saw_Assistant := False;
                              Asst_In_Turn  := 0;

                           elsif Msg_Role = "assistant"
                             and then Msg.Has_Field ("content")
                             and then Msg.Get ("content").Kind
                               = JSON_Array_Type
                           then
                              if In_Turn then
                                 --  When Step_Triggered is active and we hit
                                 --  the next assistant (or user above), cut
                                 --  right before it.
                                 if Step_Triggered
                                   and then Step_Turns_Done = Turns_Complete
                                 then
                                    Cut_Index := I - 1;
                                    exit;
                                 end if;

                                 if Get_String (Msg, "stopReason")
                                   not in "stop" | "length"
                                 then
                                    Asst_In_Turn := Asst_In_Turn + 1;
                                 end if;

                                 --  Check for step-level cut.
                                 if After_Step > 0
                                   and then Get_String (Msg, "stopReason")
                                     not in "stop" | "length"
                                   and then Turns_Complete + 1 = After_Turn
                                   and then Asst_In_Turn = After_Step
                                 then
                                    Step_Triggered  := True;
                                    Step_Turns_Done := Turns_Complete;
                                 end if;

                                 declare
                                    Content  : constant JSON_Array :=
                                      Msg.Get ("content");
                                    Has_Text : Boolean             := False;
                                 begin
                                    for J in 1 .. Length (Content) loop
                                       if Get_String (Get (Content, J), "type")
                                         = "text"
                                       then
                                          Has_Text := True;
                                          exit;
                                       end if;
                                    end loop;
                                    if Has_Text then
                                       Saw_Assistant := True;
                                    end if;
                                 end;
                              end if;

                           elsif Msg_Role = "toolResult" then
                              --  toolResult lines are included in the
                              --  captured range when Step_Triggered is
                              --  active; just keep walking.
                              null;
                           end if;
                        end;
                     end if;
                  end;
               end if;
            end;
         end loop;

         if Cut_Index = -1 then
            if Step_Triggered then
               --  Target step was hit and no more messages followed;
               --  cut at end of file.
               Cut_Index := Source_Lines.Last_Index;
            elsif In_Turn and then Saw_Assistant then
               Turns_Complete := Turns_Complete + 1;
            end if;
            if After_Step = 0 and then Turns_Complete >= After_Turn then
               Cut_Index := Source_Lines.Last_Index;
            end if;
         end if;

         if Cut_Index < 0 then
            return "";
         end if;

         declare
            Refs : Recovery.References (1 .. Rev.MAX_REVISIONS);
            Count : Natural;
            Status : Store.Result;
         begin
            Read_Canvas_References (Natural (Cut_Index), Refs, Count);
            if Count /= 0 then
               if Tx.Identity (Source_Path) /= Source_UUID then
                  raise Recovery.Invalid_Snapshot with "Source has no Canvas binding";
               end if;
               Disk.Load_Selection
                 (Ada.Directories.Containing_Directory (Source_Path),
                  Source_UUID, Refs (1 .. Count), Fork_Canvas, Fork_Assets,
                  Fork_Tiles, Status);
               if Status /= Store.Ok then
                  raise Recovery.Invalid_Snapshot with
                    "Cannot recover required Canvas revisions: " & Status'Image;
               end if;
            end if;
         exception
            when Ex : Recovery.Invalid_Snapshot =>
               Ada.Text_IO.Put_Line
                 (Ada.Text_IO.Standard_Error,
                  "Fork_Session: " & Ada.Exceptions.Exception_Message (Ex));
               return "";
         end;
         --  Keep the source guard through copying its referenced sidecars.
         --  Publish sidecars before making the new JSONL visible.

         declare
            Fork_Name  : constant String :=
              "Fork of "
              &
              (if Length (Orig_Name) > 0 then To_String (Orig_Name)
               else Source_UUID
                   (Source_UUID'First ..
                        (if Source_UUID'Length >= 8 then Source_UUID'First + 7
                         else Source_UUID'Last))
                 & "...")
              & " @"
              & Positive'Image (After_Turn)
                (2 .. Positive'Image (After_Turn)'Last)
              &
              (if After_Step > 0 then
                 "/"
                 & Natural'Image (After_Step)
                   (2 .. Natural'Image (After_Step)'Last)
               else "");
            Out_Str    : Ada.Streams.Stream_IO.File_Type;
            Out_S      : Ada.Streams.Stream_IO.Stream_Access;
            Lock       : Tx.Guard;
            Status     : Tx.Result;
            Stage      : Unbounded_String;
            Target     : Unbounded_String;
            Accepted   : Boolean := False;
            Reserved   : Boolean := False;
            Archive_Touched : Boolean := False;
            Canvas_Status : Store.Result;

            procedure Write_Raw_Line (Line : String) is
            begin
               --  Avoid a record-sized temporary on the agent task stack.
               String'Write (Out_S, Line);
               Character'Write (Out_S, ASCII.LF);
            end Write_Raw_Line;

         begin
            declare
               Parent : constant String := Prepare_Sessions_Dir (Target_Cwd);
            begin
               Target := To_Unbounded_String (Parent & "/" & New_UUID & ".jsonl");
               Tx.Wait_For_Lock (To_String (Target), Lock, Status);
               if Status /= Tx.Acquired then
                  return "";
               end if;
               Coyote_Process_Control.Begin_Persistence_Write (Accepted);
               if not Accepted then
                  return "";
               end if;
               Stage := To_Unbounded_String (Tx.Create_Stage (To_String (Target)));
            end;
            if Length (Stage) = 0 then
               raise Ada.Text_IO.Use_Error with "Cannot stage fork";
            end if;
            Ada.Streams.Stream_IO.Open
              (Out_Str, Ada.Streams.Stream_IO.Out_File, To_String (Stage));
            Out_S := Ada.Streams.Stream_IO.Stream (Out_Str);

            if Source_Format = Native_Format then
               declare
                  Header : constant JSON_Value := Create_Object;
                  Info   : constant JSON_Value := Create_Object;
               begin
                  Header.Set_Field ("version", Integer (1));
                  Header.Set_Field ("id", New_UUID);
                  Header.Set_Field ("createdAt", Now_Unix_Milliseconds);
                  Header.Set_Field ("workDir", Target_Cwd);
                  Header.Set_Field ("parentSession", Source_UUID);
                  Header.Set_Field ("parentRelation", "fork");
                  Write_Raw_Line (Write (Header));

                  Info.Set_Field ("role", "session_info");
                  Info.Set_Field ("name", Fork_Name);
                  Info.Set_Field ("timestamp", Now_Unix_Milliseconds);
                  Write_Raw_Line (Write (Info));
               end;
            else
               declare
                  Session_Obj : constant JSON_Value := Create_Object;
                  Info_Obj    : constant JSON_Value := Create_Object;
               begin
                  Session_Obj.Set_Field ("type", "session");
                  Session_Obj.Set_Field ("id", New_UUID);
                  Session_Obj.Set_Field ("timestamp", Now_Timestamp);
                  Session_Obj.Set_Field ("parentSession", Source_UUID);
                  Session_Obj.Set_Field ("parentRelation", "fork");
                  declare
                     Original : constant Read_Result := Read
                       (To_String (Source_Lines (Source_Lines.First_Index)));
                  begin
                     if Original.Success and then
                       Original.Value.Get ("version").Kind = JSON_Int_Type
                     then
                        declare
                           Version : constant JSON_Value :=
                             Original.Value.Get ("version");
                        begin
                           Session_Obj.Set_Field ("version", Version);
                        end;
                        Session_Obj.Set_Field ("cwd", Target_Cwd);
                     end if;
                  end;
                  Write_Raw_Line (Write (Session_Obj));

                  Info_Obj.Set_Field ("type", "session_info");
                  Info_Obj.Set_Field ("name", Fork_Name);
                  Write_Raw_Line (Write (Info_Obj));
               end;
            end if;

            if Cut_Index >= Integer (Source_Lines.First_Index + 1) then
               for I in Source_Lines.First_Index + 1 .. Natural (Cut_Index)
               loop
                  declare
                     Line  : constant String := To_String (Source_Lines (I));
                     Parse : constant Read_Result := Read (Line);
                  begin
                     if Parse.Success then
                        declare
                           Kind : constant String :=
                             Get_String (Parse.Value, "type");
                           Role : constant String :=
                             Get_String (Parse.Value, "role");
                        begin
                           if Kind /= "session_info"
                             and then Role /= "session_info"
                           then
                              declare
                                 Msg : constant JSON_Value :=
                                   Message_Object (Parse.Value);
                                 Capture : constant LLM.Tool_Capture
                                   .Capture_Result := LLM.Tool_Capture.From_JSON
                                     (if Msg.Kind = JSON_Object_Type
                                      and then Get_String (Msg, "role") =
                                        "toolResult"
                                      then Get_Object (Msg, "toolCapture")
                                      else JSON_Null);
                                 procedure Copy (Name : Unbounded_String) is
                                 begin
                                    if Length (Name) /= 0 then
                                       Archive_Touched := True;
                                       if not LLM.Tool_Capture.Copy_Artifact
                                         (Source_Path, To_String (Target),
                                          To_String (Name))
                                       then
                                          raise Ada.Text_IO.Use_Error with
                                            "Cannot copy fork tool artifact";
                                       end if;
                                    end if;
                                 end Copy;
                              begin
                                 Copy (Capture.Output.Artifact);
                                 Copy (Capture.Error_Output.Artifact);
                              end;
                              Write_Raw_Line (Line);
                           end if;
                        end;
                     end if;
                  end;
               end loop;
            end if;

            Ada.Streams.Stream_IO.Close (Out_Str);
            if Rev.Count (Fork_Canvas) /= 0 then
               declare
                  Parent : constant String := Ada.Directories.Containing_Directory
                    (To_String (Target));
               begin
                  Store.Reserve_Fork (Parent, New_UUID, Canvas_Status);
                  if Canvas_Status /= Store.Ok then
                     raise Ada.Text_IO.Use_Error with
                       "Cannot reserve fork Canvas: " & Canvas_Status'Image;
                  end if;
                  Reserved := True;
                  Disk.Save_Locked
                    (Parent, New_UUID, Fork_Canvas, Fork_Assets, Fork_Tiles,
                     Canvas_Status);
                  if Canvas_Status /= Store.Ok then
                     raise Ada.Text_IO.Use_Error with
                       "Cannot save fork Canvas: " & Canvas_Status'Image;
                  end if;
               end;
            end if;
            declare
               use type Tx.Publication_Result;
               Publication : Tx.Publication_Result;
            begin
               Tx.Unlock (Source_Lock);
               Tx.Publish (To_String (Stage), To_String (Target), Publication);
               if Publication = Tx.Not_Published then
                  raise Ada.Text_IO.Use_Error with "Cannot publish fork";
               end if;
               Lookup_Cache.Remember (New_UUID, To_String (Target));
               --  Rename consumed the stage. Do not roll back Canvas.
               Reserved := False;
               Stage := Null_Unbounded_String;
               Coyote_Process_Control.End_Persistence_Write;
               Accepted := False;
               if Publication = Tx.Uncertain then
                  raise Fork_Publication_Uncertain with
                    "Fork " & New_UUID & " is visible; durability uncertain. "
                    & "Check the session list before retrying.";
               end if;
               return New_UUID;
            end;
         exception
            when Fork_Publication_Uncertain => raise;
            when Ex : others =>
               begin
                  if Ada.Streams.Stream_IO.Is_Open (Out_Str) then
                     Ada.Streams.Stream_IO.Close (Out_Str);
                  end if;
                  if Length (Stage) /= 0 then
                     Ada.Directories.Delete_File (To_String (Stage));
                  end if;
               exception
                  when others => null;
               end;
               if Archive_Touched then
                  declare
                     Removed : constant Boolean :=
                       LLM.Tool_Capture.Remove (To_String (Target));
                  begin
                     if not Removed then
                        Ada.Text_IO.Put_Line
                          (Ada.Text_IO.Standard_Error,
                           "Fork_Session: archive cleanup failed");
                     end if;
                  end;
               end if;
               if Reserved then
                  begin
                     Store.Remove_Session
                       (Ada.Directories.Containing_Directory (To_String (Target)),
                        New_UUID, "", Canvas_Status);
                  exception
                     when others => null;
                  end;
               end if;
               if Accepted then
                  Coyote_Process_Control.End_Persistence_Write;
               end if;
               Ada.Text_IO.Put_Line
                 (Ada.Text_IO.Standard_Error,
                  "Fork_Session: cannot write target: "
                  & Ada.Exceptions.Exception_Message (Ex));
               return "";
         end;
      end;
   end Fork_Session;

end Session_Lister;
