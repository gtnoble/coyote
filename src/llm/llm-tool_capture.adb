--  LLM.Tool_Capture body.
--
--  Project: coyote
--  For revision history, see the project version-control log.

with Ada.Directories;
with Coyote_Session_Transactions;
with Interfaces.C;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with GNATCOLL.OS.FS;        use GNATCOLL.OS.FS;

package body LLM.Tool_Capture is

   use type Ada.Directories.File_Kind;
   use type Interfaces.C.int;
   package Tx renames Coyote_Session_Transactions;

   function Root (Session_Path : String) return String is
     (if Session_Path = "" then ""
      else Ada.Directories.Containing_Directory (Session_Path) & "/"
        & Tx.Identity (Session_Path) & ".tool-results");

   function Private_Directory (Path : String) return Boolean is
      function Prepare (Path : Interfaces.C.char_array) return Interfaces.C.int
        with Import, Convention => C,
             External_Name => "coyote_shell_private_directory";
   begin
      return Prepare (Interfaces.C.To_C (Path)) = 0;
   end Private_Directory;

   function New_Directory (Root_Path : String) return String is
   begin
      if Root_Path = "" then
         return "";
      end if;
      declare
         Target : constant String := Root_Path & "/" & Tx.New_UUID;
      begin
         if Private_Directory (Root_Path) and then Private_Directory (Target)
         then
            return Target;
         end if;
         return Target & "/unavailable";
      end;
   exception
      when others => return Root_Path & "/unavailable";
   end New_Directory;

   function Copy_Artifact
     (Source_Log, Target_Log, Name : String) return Boolean
   is
      use Interfaces.C;
      function Copy_File (Source, Target, Id, Leaf : char_array) return int
        with Import, Convention => C,
             External_Name => "coyote_tool_archive_copy";
      Target : constant String := Root (Target_Log);
   begin
      return Is_Artifact (Name) and then Private_Directory (Target)
        and then Copy_File
          (To_C (Root (Source_Log)), To_C (Target),
           To_C (Name (Name'First .. Name'First + 35)),
           To_C (Name (Name'First + 37 .. Name'Last))) = 0;
   end Copy_Artifact;

   function Remove (Session_Path : String) return Boolean is
      function Remove_Directory
        (Path : Interfaces.C.char_array) return Interfaces.C.int
        with Import, Convention => C,
             External_Name => "coyote_tool_archive_remove";
   begin
      return Session_Path /= "" and then
        Remove_Directory (Interfaces.C.To_C (Root (Session_Path))) = 0;
   end Remove;

   function Is_Artifact (Name : String) return Boolean is
     (Name'Length = 47
      and then Tx.Canonical_UUID (Name (Name'First .. Name'First + 35))
      and then Name (Name'First + 36 .. Name'Last) in
        "/stdout.txt" | "/stderr.txt");

   function Relative (Capture : Capture_Result) return Capture_Result is
      Result : Capture_Result := Capture;
      procedure Strip (Stream : in out Stream_Result) is
         Path : constant String := To_String (Stream.Artifact);
      begin
         if Path'Length >= 47
           and then Is_Artifact (Path (Path'Last - 46 .. Path'Last))
         then
            Stream.Artifact := To_Unbounded_String
              (Path (Path'Last - 46 .. Path'Last));
         else
            Stream.Artifact := Null_Unbounded_String;
         end if;
      end Strip;
   begin
      Strip (Result.Output);
      Strip (Result.Error_Output);
      return Result;
   end Relative;

   function With_Root
     (Capture : Capture_Result; Root_Path : String) return Capture_Result
   is
      Result : Capture_Result := Capture;
      procedure Expand (Stream : in out Stream_Result) is
      begin
         if Is_Artifact (To_String (Stream.Artifact)) then
            Stream.Artifact := Root_Path & "/" & Stream.Artifact;
         end if;
      end Expand;
   begin
      Expand (Result.Output);
      Expand (Result.Error_Output);
      return Result;
   end With_Root;

   function To_JSON (Capture : Capture_Result) return GNATCOLL.JSON.JSON_Value
   is
      use GNATCOLL.JSON;
      Result : constant JSON_Value := Create_Object;
      function Encode (Stream : Stream_Result) return JSON_Value is
         Obj : constant JSON_Value := Create_Object;
      begin
         Obj.Set_Field ("status", (case Stream.Status is
            when Disabled => "disabled", when Complete => "complete",
            when Partial => "partial", when Unavailable => "unavailable"));
         Obj.Set_Field ("bytes", Create (Stream.Bytes));
         if Length (Stream.Artifact) > 0 then
            Obj.Set_Field ("artifact", To_String (Stream.Artifact));
            Obj.Set_Field ("encoding", "raw");
         end if;
         return Obj;
      end Encode;
   begin
      if Capture = Capture_Result'(others => <>) then
         return JSON_Null;
      end if;
      Result.Set_Field ("stdout", Encode (Capture.Output));
      Result.Set_Field ("stderr", Encode (Capture.Error_Output));
      Result.Set_Field ("previewTruncated", Capture.Preview_Truncated);
      return Result;
   end To_JSON;

   function From_JSON (Value : GNATCOLL.JSON.JSON_Value) return Capture_Result
   is
      use GNATCOLL.JSON;
      Result : Capture_Result;
      function Decode (Obj : JSON_Value) return Stream_Result is
         Stream : Stream_Result;
      begin
         if Obj.Kind = JSON_Object_Type then
            if Obj.Get ("status").Kind = JSON_String_Type then
               declare
                  Status : constant String := Obj.Get ("status").Get;
               begin
                  Stream.Status :=
                    (if Status = "complete" then Complete
                     elsif Status = "partial" then Partial
                     elsif Status = "unavailable" then Unavailable
                     else Disabled);
               end;
            end if;
            if Obj.Get ("bytes").Kind = JSON_Int_Type then
               Stream.Bytes := Long_Long_Integer'Max (0, Obj.Get ("bytes").Get);
            end if;
            if Obj.Get ("artifact").Kind = JSON_String_Type then
               declare
                  Name : constant String := Obj.Get ("artifact").Get;
               begin
                  if Is_Artifact (Name) then
                     Stream.Artifact := To_Unbounded_String (Name);
                  end if;
               end;
            end if;
         end if;
         return Stream;
      end Decode;
   begin
      if Value.Kind = JSON_Object_Type then
         Result.Output := Decode (Value.Get ("stdout"));
         Result.Error_Output := Decode (Value.Get ("stderr"));
         if Value.Get ("previewTruncated").Kind = JSON_Boolean_Type then
            Result.Preview_Truncated := Value.Get ("previewTruncated").Get;
         end if;
      end if;
      return Result;
   end From_JSON;

   function Header (Capture : Capture_Result) return String is
      use GNATCOLL.JSON;
      Obj : constant JSON_Value := To_JSON (Capture);
   begin
      if Obj.Kind = JSON_Null_Type then
         return "";
      end if;
      return "[Coyote tool capture: " & Write (Obj) & "]" & ASCII.LF;
   end Header;

   --  Artifact names are fixed so consumers can locate a stream without
   --  parsing the Capture_Result.  Stdout may contain binary image data when
   --  the caller requested image output.
   function File_Name (Stream : Stream_Kind) return String is
     (if Stream = Stdout then "stdout.txt" else "stderr.txt");

   procedure Close_Stream (State : in out Stream_State) is
      function Native_Close (FD : File_Descriptor) return Interfaces.C.int
        with Import, Convention => C, External_Name => "close";
   begin
      if State.Descriptor /= Invalid_FD then
         if Native_Close (State.Descriptor) /= 0 then
            State.Failed := True;
         end if;
         State.Descriptor := Invalid_FD;
      end if;
   end Close_Stream;
   procedure Close_All (Target : in out Archive) is
   begin
      for Stream in Stream_Kind loop
         Close_Stream (Target.Streams (Stream));
      end loop;
   end Close_All;

   --  Remove a partially written artifact; ignore failures.
   procedure Delete_Partial (State : in out Stream_State) is
   begin
      if Length (State.Stage) > 0 then
         begin
            Ada.Directories.Delete_File (To_String (State.Stage));
         exception
            when others =>
               null;
         end;
      end if;
      State.Stage := Null_Unbounded_String;
      State.Path := Null_Unbounded_String;
   end Delete_Partial;

   --  Join Directory and Name with exactly one separator.  The caller passes
   --  an absolute tool-results directory, which may or may not already end
   --  in a separator.
   function Join_Path (Directory : String; Name : String) return String is
     (if Directory'Length = 0 then Name
      elsif Directory (Directory'Last) = '/' then Directory & Name
      else Directory & "/" & Name);

   --  Return True when Path names an existing directory.  Never raises.
   function Usable_Directory (Path : String) return Boolean is
   begin
      if Path'Length = 0 then
         return False;
      end if;
      begin
         return Ada.Directories.Exists (Path)
           and then Ada.Directories.Kind (Path)
             = Ada.Directories.Directory;
      exception
         when others =>
            return False;
      end;
   end Usable_Directory;

   procedure Open (Target : in out Archive; Directory : String) is
   begin
      Close_All (Target);
      for Stream in Stream_Kind loop
         Delete_Partial (Target.Streams (Stream));
      end loop;

      Target.Directory := To_Unbounded_String (Directory);
      Target.Enabled   := Directory'Length > 0;
      Target.Usable    := Usable_Directory (Directory);

      for Stream in Stream_Kind loop
         Target.Streams (Stream) :=
           (Descriptor => Invalid_FD,
            Path       => Null_Unbounded_String,
            Stage      => Null_Unbounded_String,
            Bytes      => 0,
            Failed     => False);
      end loop;
   end Open;

   procedure Add
     (Target : in out Archive;
      Stream : Stream_Kind;
      Bytes  : String)
   is
      State : Stream_State renames Target.Streams (Stream);
   begin
      State.Bytes := State.Bytes + Long_Long_Integer (Bytes'Length);

      --  Nothing needs writing when persistence is disabled or already
      --  unusable.  Observed bytes remain accounted for.
      if not Target.Enabled or else not Target.Usable or else State.Failed
      then
         return;
      end if;

      if Bytes'Length = 0 then
         return;
      end if;

      if State.Descriptor = Invalid_FD then
         begin
            State.Path :=
              To_Unbounded_String
                (Join_Path
                   (To_String (Target.Directory), File_Name (Stream)));
            State.Stage := To_Unbounded_String
              (Tx.Create_Stage (To_String (State.Path)));
            if Length (State.Stage) > 0 then
               State.Descriptor := Open (To_String (State.Stage), Write_Mode);
            end if;
         exception
            when others =>
               State.Descriptor := Invalid_FD;
         end;

         if State.Descriptor = Invalid_FD then
            State.Failed := True;
            Delete_Partial (State);
            return;
         end if;
      end if;

      begin
         Write (State.Descriptor, Bytes);
      exception
         when others =>
            --  Do not leave a short or corrupt artifact behind.
            Close_Stream (State);
            State.Failed := True;
            Delete_Partial (State);
      end;
   end Add;

   procedure Finish
     (Target          : in out Archive;
      Stdout_Complete : Boolean;
      Stderr_Complete : Boolean;
      Result          : out Capture_Result)
   is
      Computed : Capture_Result := (others => <>);
   begin
      Close_All (Target);

      for Stream in Stream_Kind loop
         declare
            State : Stream_State renames Target.Streams (Stream);
            Eof   : constant Boolean :=
              (if Stream = Stdout then Stdout_Complete
               else Stderr_Complete);
            Entry_Result : Stream_Result := (others => <>);
         begin
            Entry_Result.Bytes := State.Bytes;

            if not Target.Enabled then
               Entry_Result.Status := Disabled;
            elsif not Target.Usable or else State.Failed then
               Entry_Result.Status := Unavailable;
               Delete_Partial (State);
            elsif State.Bytes = 0 then
               --  No artifact is created for a stream that produced no
               --  bytes, but its termination cause remains observable.
               Entry_Result.Status :=
                 (if Eof then Complete else Partial);
            else
               Entry_Result.Status :=
                 (if Eof then Complete else Partial);
               Entry_Result.Artifact := State.Path;
               begin
                  declare
                     use type Tx.Publication_Result;
                     Publication : Tx.Publication_Result;
                  begin
                     Tx.Publish (To_String (State.Stage),
                                 To_String (State.Path), Publication);
                     if Publication /= Tx.Durable then
                        Entry_Result.Status := Unavailable;
                        Entry_Result.Artifact := Null_Unbounded_String;
                        Delete_Partial (State);
                     else
                        State.Stage := Null_Unbounded_String;
                     end if;
                  end;
               exception
                  when others =>
                     Entry_Result.Status   := Unavailable;
                     Entry_Result.Artifact := Null_Unbounded_String;
                     Delete_Partial (State);
               end;
            end if;

            if Stream = Stdout then
               Computed.Output := Entry_Result;
            else
               Computed.Error_Output := Entry_Result;
            end if;
         end;
      end loop;

      Result := Computed;
   exception
      when others =>
         --  Defensive: Finish must not propagate filesystem failures.  Keep
         --  the observed byte counts even when reporting cannot finish.
         Result :=
           (Output            =>
              (Artifact => Null_Unbounded_String,
               Bytes    => Target.Streams (Stdout).Bytes,
               Status   =>
                 (if Target.Enabled then Unavailable else Disabled)),
            Error_Output      =>
              (Artifact => Null_Unbounded_String,
               Bytes    => Target.Streams (Stderr).Bytes,
               Status   =>
                 (if Target.Enabled then Unavailable else Disabled)),
            Preview_Truncated => False);
   end Finish;

end LLM.Tool_Capture;
