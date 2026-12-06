with AUnit.Assertions;
with Ada.Directories;
with Ada.Environment_Variables;
with Ada.Strings;
with Ada.Strings.Fixed;
with AUnit.Test_Caller;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Text_IO;
with GNATCOLL.JSON;         use GNATCOLL.JSON;
with GNATCOLL.OS.FS;
with GNATCOLL.OS.Process;   use GNATCOLL.OS.Process;

package body Subagent_Integration_Tests is

   use AUnit.Assertions;
   use type GNATCOLL.JSON.JSON_Value_Type;

   --  ── Helpers ──────────────────────────────────────────────────────────

   function Is_Guarded (Name : String) return Boolean is
   begin
      return Ada.Environment_Variables.Value (Name, "0") = "1";
   exception
      when others =>
         return False;
   end Is_Guarded;

   --  Locate the coyote binary under test.  Checks ../bin/coyote
   --  relative to the test working directory first, then the COYOTE_BIN
   --  environment variable.  Returns "" when the binary cannot be found.
   function Find_Coyote return String is
      Candidate : constant String := "../bin/coyote";
   begin
      if Ada.Directories.Exists (Candidate) then
         return Candidate;
      end if;
      declare
         Env_Bin : constant String :=
           Ada.Environment_Variables.Value ("COYOTE_BIN", "");
      begin
         if Env_Bin'Length > 0 and then Ada.Directories.Exists (Env_Bin) then
            return Env_Bin;
         end if;
      end;
      return "";
   end Find_Coyote;

   --  Return everything before the first newline in S, or S itself when
   --  no newline is present.
   function First_Line (S : String) return String is
   begin
      for I in S'Range loop
         if S (I) = ASCII.LF then
            return S (S'First .. I - 1);
         end if;
      end loop;
      return S;
   end First_Line;

   --  Return the current process ID as a decimal string with no leading
   --  space.
   function PID_Image return String is
      function Getpid return Integer;
      pragma Import (C, Getpid, "getpid");
      Image : constant String := Integer'Image (Getpid);
   begin
      return Image (Image'First + 1 .. Image'Last);
   end PID_Image;

   --  Extract a string field from a JSON object value.  Returns "" on
   --  any type mismatch or missing field rather than raising an exception,
   --  so callers can assert on the result instead of catching errors.
   function Json_Str (V : JSON_Value; F : UTF8_String) return String is
   begin
      if V.Kind /= JSON_Object_Type then
         return "";
      end if;
      if V.Has_Field (F) and then V.Get (F).Kind = JSON_String_Type then
         return V.Get (F).Get;
      end if;
      return "";
   end Json_Str;

   --  True when the JSON object V carries field F as an explicit null.
   function Json_Is_Null (V : JSON_Value; F : UTF8_String) return Boolean is
   begin
      return V.Kind = JSON_Object_Type
        and then V.Has_Field (F)
        and then V.Get (F).Kind = JSON_Null_Type;
   end Json_Is_Null;

   --  Count non-empty lines in S.  Worker stdout records are one JSON object
   --  per line, so this is the record count the wire contract constrains.
   function Line_Count (S : String) return Natural is
      Count   : Natural := 0;
      In_Line : Boolean := False;
   begin
      for Ch of S loop
         if Ch = ASCII.LF then
            if In_Line then
               Count := Count + 1;
            end if;
            In_Line := False;
         elsif Ch /= ASCII.CR and then Ch /= ' ' and then Ch /= ASCII.HT then
            In_Line := True;
         end if;
      end loop;
      if In_Line then
         Count := Count + 1;
      end if;
      return Count;
   end Line_Count;

   --  Return the Index-th non-empty line of S (1-based), or "" when absent.
   function Nth_Line (S : String; Index : Positive) return String is
      Count : Natural := 0;
      Start : Natural := S'First;
   begin
      for I in S'Range loop
         if S (I) = ASCII.LF then
            declare
               Candidate : constant String :=
                 Ada.Strings.Fixed.Trim
                   (S (Start .. I - 1), Ada.Strings.Both);
            begin
               if Candidate'Length > 0 then
                  Count := Count + 1;
                  if Count = Index then
                     return Candidate;
                  end if;
               end if;
            end;
            Start := I + 1;
         end if;
      end loop;
      declare
         Candidate : constant String :=
           Ada.Strings.Fixed.Trim (S (Start .. S'Last), Ada.Strings.Both);
      begin
         if Candidate'Length > 0 then
            Count := Count + 1;
            if Count = Index then
               return Candidate;
            end if;
         end if;
      end;
      return "";
   end Nth_Line;

   --  Copy one test prerequisite file into the subprocess HOME when it
   --  exists in the real HOME.
   procedure Copy_If_Exists (Source : String; Target : String) is
   begin
      if Ada.Directories.Exists (Source) then
         Ada.Directories.Copy_File (Source, Target);
      end if;
   end Copy_If_Exists;

   --  Prepare an isolated HOME for a spawned one-shot coyote subprocess.
   --
   --  The live model catalogue refresh can fail transiently, in which case
   --  coyote falls back to its cached catalogue under ~/.coyote/.  The
   --  subagent tests run the child with a temporary HOME, so copy the
   --  relevant cache files as well as auth/settings to preserve the same
   --  model-resolution behaviour as the parent environment.
   procedure Populate_Test_Home (Test_Home : String; Real_Home : String) is
      Real_Agent_Dir : constant String := Real_Home & "/.coyote";
      Test_Agent_Dir : constant String := Test_Home & "/.coyote";
   begin
      Ada.Directories.Create_Path (Test_Agent_Dir & "/sessions");
      Copy_If_Exists
        (Real_Agent_Dir & "/auth.json", Test_Agent_Dir & "/auth.json");
      Copy_If_Exists
        (Real_Agent_Dir & "/settings.json", Test_Agent_Dir & "/settings.json");
      Copy_If_Exists
        (Real_Agent_Dir & "/models.json", Test_Agent_Dir & "/models.json");
      Copy_If_Exists
        (Real_Agent_Dir & "/github_copilot_models_cache.json",
         Test_Agent_Dir & "/github_copilot_models_cache.json");
      Copy_If_Exists
        (Real_Agent_Dir & "/openrouter_models_cache.json",
         Test_Agent_Dir & "/openrouter_models_cache.json");
   end Populate_Test_Home;

   --  Synchronisation flag: the Runner task signals this once the
   --  subprocess has exited and its output has been captured.  The main
   --  task uses select/or delay to impose a wall-clock timeout.
   protected type Done_Flag is
      procedure Signal;
      entry Wait;
   private
      Complete : Boolean := False;
   end Done_Flag;

   protected body Done_Flag is
      procedure Signal is
      begin
         Complete := True;
      end Signal;

      entry Wait when Complete is
      begin
         null;
      end Wait;
   end Done_Flag;

   --  ── Test_One_Shot_Returns_Json ────────────────────────────────────────
   --
   --  Verifies the complete happy path: coyote --one-shot prints one JSON
   --  line whose "output" field contains "PONG" and whose "session_id" is
   --  a 36-character UUID.

   procedure Test_One_Shot_Returns_Json (T : in out Test) is
      pragma Unreferenced (T);

      Coyote     : constant String := Find_Coyote;
      Stdout_Out : Unbounded_String;
      Got_Result : Boolean         := False;
      Flag       : Done_Flag;

      task type Runner_Task;
      task body Runner_Task is
         use GNATCOLL.OS.FS;
         Stdout_R, Stdout_W : File_Descriptor;
         Null_In            : File_Descriptor;
         Null_Err           : File_Descriptor;
         Args               : Argument_List;
         Env_Override       : Environment_Dict;
         Handle             : Process_Handle;
         Exit_Code          : Integer;
         pragma Unreferenced (Exit_Code);
         Test_Home : constant String :=
           "/tmp/coyote_subagent_test_" & PID_Image;
         Real_Home : constant String :=
           Ada.Environment_Variables.Value ("HOME", "");
      begin
         --  Create a writable temp HOME so coyote can write session
         --  files and refresh its auth token without touching the real
         --  user's HOME directory.
         if Ada.Directories.Exists (Test_Home) then
            Ada.Directories.Delete_Tree (Test_Home);
         end if;
         Populate_Test_Home (Test_Home, Real_Home);
         Env_Override.Include ("HOME", Test_Home);

         Open_Pipe (Stdout_R, Stdout_W);
         Null_In  := Open (Null_File, Read_Mode);
         Null_Err := Open (Null_File, Write_Mode);
         Args.Append (Coyote);
         Args.Append ("--one-shot");
         Args.Append ("--prompt");
         Args.Append ("Reply with only the word PONG and nothing else.");
         Handle :=
           Start
             (Args        => Args,
              Env         => Env_Override,
              Stdin       => Null_In,
              Stdout      => Stdout_W,
              Stderr      => Null_Err,
              Cwd         => Ada.Directories.Current_Directory,
              Inherit_Env => True);
         Close (Null_In);
         Close (Null_Err);
         Close (Stdout_W);
         Stdout_Out := GNATCOLL.OS.FS.Read (Stdout_R);
         Close (Stdout_R);
         Exit_Code := Wait (Handle);
         --  Clean up temp HOME now that coyote has exited.
         if Ada.Directories.Exists (Test_Home) then
            Ada.Directories.Delete_Tree (Test_Home);
         end if;
         Got_Result := True;
         Flag.Signal;
      exception
         when others =>
            if Ada.Directories.Exists (Test_Home) then
               Ada.Directories.Delete_Tree (Test_Home);
            end if;
            Flag.Signal;
      end Runner_Task;

   begin
      if not Is_Guarded ("COYOTE_TEST_SUBAGENT") then
         return;
      end if;
      if Coyote'Length = 0 then
         Assert (False, "coyote binary not found at ../bin/coyote");
         return;
      end if;

      declare
         Runner : Runner_Task;
      begin
         select
            Flag.Wait;
         or
            delay 60.0;
         end select;

         Assert (Got_Result, "One-shot subprocess must complete within 60 s");
         declare
            Raw : constant String :=
              First_Line (To_String (Stdout_Out));
            R   : constant Read_Result := Read (Raw);
         begin
            Assert (R.Success, "stdout must be valid JSON, got: " & Raw);
            declare
               Output_Text : constant String :=
                 Json_Str (R.Value, "output");
               Session_Id  : constant String :=
                 Json_Str (R.Value, "session_id");
            begin
               Assert
                 (Output_Text'Length > 0,
                  "JSON must have a non-empty ""output"" field");
               Assert
                 (Ada.Strings.Fixed.Index (Output_Text, "PONG") > 0,
                  "output should contain ""PONG"", got: " & Output_Text);
               Assert
                 (Session_Id'Length = 36,
                  "session_id must be a 36-character UUID, got: "
                  & Session_Id);
               Assert
                 (Line_Count (To_String (Stdout_Out)) = 1,
                  "ordinary --one-shot must print exactly one JSON record, "
                  & "got: " & To_String (Stdout_Out));
               Assert
                 (not R.Value.Has_Field ("session_path"),
                  "ordinary --one-shot must not emit a session_path: "
                  & Raw);
            end;
         end;
      end;
   end Test_One_Shot_Returns_Json;

   --  ── Test_One_Shot_Fresh_Session_Each_Run ─────────────────────────────
   --
   --  Verifies that --one-shot implies --no-session: two consecutive
   --  invocations each start a fresh coyote session, so the returned
   --  session_id values must differ.

   procedure Test_One_Shot_Fresh_Session_Each_Run (T : in out Test) is
      pragma Unreferenced (T);

      Coyote : constant String := Find_Coyote;
      Out_1  : Unbounded_String;
      Out_2  : Unbounded_String;
      Done_1 : Boolean         := False;
      Done_2 : Boolean         := False;
      Flag   : Done_Flag;

      --  Invoke coyote --one-shot once and store stdout in Result.
      --  Sets Done to True on successful completion.  Creates a fresh
      --  writable temp HOME for the subprocess so it can write session
      --  files and refresh auth tokens without touching the real HOME.
      procedure Run_One_Shot
        (Result : out Unbounded_String; Done : out Boolean)
      is
         use GNATCOLL.OS.FS;
         Stdout_R, Stdout_W : File_Descriptor;
         Null_In            : File_Descriptor;
         Null_Err           : File_Descriptor;
         Args               : Argument_List;
         Env_Override       : Environment_Dict;
         Handle             : Process_Handle;
         Exit_Code          : Integer;
         pragma Unreferenced (Exit_Code);
         Test_Home : constant String :=
           "/tmp/coyote_subagent_test_" & PID_Image;
         Real_Home : constant String :=
           Ada.Environment_Variables.Value ("HOME", "");
      begin
         --  Recreate the temp HOME fresh for each invocation.
         if Ada.Directories.Exists (Test_Home) then
            Ada.Directories.Delete_Tree (Test_Home);
         end if;
         Populate_Test_Home (Test_Home, Real_Home);
         Env_Override.Include ("HOME", Test_Home);

         Open_Pipe (Stdout_R, Stdout_W);
         Null_In  := Open (Null_File, Read_Mode);
         Null_Err := Open (Null_File, Write_Mode);
         Args.Append (Coyote);
         Args.Append ("--one-shot");
         Args.Append ("--prompt");
         Args.Append ("Reply with the single word PONG.");
         Handle :=
           Start
             (Args        => Args,
              Env         => Env_Override,
              Stdin       => Null_In,
              Stdout      => Stdout_W,
              Stderr      => Null_Err,
              Cwd         => Ada.Directories.Current_Directory,
              Inherit_Env => True);
         Close (Null_In);
         Close (Null_Err);
         Close (Stdout_W);
         Result := GNATCOLL.OS.FS.Read (Stdout_R);
         Close (Stdout_R);
         Exit_Code := Wait (Handle);
         --  Clean up temp HOME now that coyote has exited.
         if Ada.Directories.Exists (Test_Home) then
            Ada.Directories.Delete_Tree (Test_Home);
         end if;
         Done := True;
      exception
         when others =>
            if Ada.Directories.Exists (Test_Home) then
               Ada.Directories.Delete_Tree (Test_Home);
            end if;
            raise;
      end Run_One_Shot;

      task type Runner_Task;
      task body Runner_Task is
      begin
         Run_One_Shot (Out_1, Done_1);
         Run_One_Shot (Out_2, Done_2);
         Flag.Signal;
      exception
         when others =>
            Flag.Signal;
      end Runner_Task;

   begin
      if not Is_Guarded ("COYOTE_TEST_SUBAGENT") then
         return;
      end if;
      if Coyote'Length = 0 then
         Assert (False, "coyote binary not found at ../bin/coyote");
         return;
      end if;

      declare
         Runner : Runner_Task;
      begin
         select
            Flag.Wait;
         or
            delay 90.0;
         end select;

         Assert (Done_1, "First one-shot run must complete within 90 s");
         Assert (Done_2, "Second one-shot run must complete within 90 s");

         --  Extract both session IDs and verify they differ.
         declare
            --  Parse the session_id from a raw one-shot stdout string.
            function Extract_Session_Id (Raw : String) return String is
               Line : constant String      := First_Line (Raw);
               R    : constant Read_Result := Read (Line);
            begin
               if not R.Success then
                  return "";
               end if;
               return Json_Str (R.Value, "session_id");
            end Extract_Session_Id;

            Sess_1 : constant String := Extract_Session_Id (To_String (Out_1));
            Sess_2 : constant String := Extract_Session_Id (To_String (Out_2));
         begin
            Assert
              (Sess_1'Length = 36,
               "First run must return a UUID session_id, got: " & Sess_1);
            Assert
              (Sess_2'Length = 36,
               "Second run must return a UUID session_id, got: " & Sess_2);
            Assert
              (Sess_1 /= Sess_2,
               "Two --one-shot runs must use distinct sessions; "
               & "both returned: " & Sess_1);
            Assert
              (Line_Count (To_String (Out_1)) = 1
               and then Line_Count (To_String (Out_2)) = 1,
               "ordinary --one-shot stdout must stay a single record; got: "
               & To_String (Out_1) & " / " & To_String (Out_2));
         end;
      end;
   end Test_One_Shot_Fresh_Session_Each_Run;

   --  ── Test_One_Shot_Prompt_Failure_Has_Session_Id ──────────────────────
   --
   --  Verifies that when Run_Prompt raises an exception (triggered here by
   --  supplying an invalid OpenRouter API key so the provider gets an
   --  HTTP 401), the one-shot result JSON still carries both an "error"
   --  field and a well-formed "session_id" UUID.
   --
   --  The OpenRouter model catalogue is restored from the cache copied by
   --  Populate_Test_Home, so Agent.Create succeeds without any live
   --  network calls.  Only Run_Prompt touches the API and fails.

   procedure Test_One_Shot_Prompt_Failure_Has_Session_Id (T : in out Test) is
      pragma Unreferenced (T);

      Coyote     : constant String := Find_Coyote;
      Stdout_Out : Unbounded_String;
      Got_Result : Boolean         := False;
      Flag       : Done_Flag;

      task type Runner_Task;
      task body Runner_Task is
         use GNATCOLL.OS.FS;
         Stdout_R, Stdout_W : File_Descriptor;
         Null_In            : File_Descriptor;
         Null_Err           : File_Descriptor;
         Args               : Argument_List;
         Env_Override       : Environment_Dict;
         Handle             : Process_Handle;
         Exit_Code          : Integer;
         pragma Unreferenced (Exit_Code);
         Test_Home : constant String :=
           "/tmp/coyote_subagent_fail_test_" & PID_Image;
         Real_Home : constant String :=
           Ada.Environment_Variables.Value ("HOME", "");
      begin
         if Ada.Directories.Exists (Test_Home) then
            Ada.Directories.Delete_Tree (Test_Home);
         end if;
         --  Populate with real settings and model caches so that
         --  Agent.Create can resolve the openrouter provider without
         --  any live network calls.
         Populate_Test_Home (Test_Home, Real_Home);

         --  Override OPENROUTER_API_KEY to an invalid value.  Agent.Create
         --  succeeds (catalogue loaded from cache), but Run_Prompt gets an
         --  HTTP 401 and raises Constraint_Error, which exercises the
         --  Run_Queued_Prompt exception handler.
         Env_Override.Include ("HOME", Test_Home);
         Env_Override.Include ("OPENROUTER_API_KEY", "invalid_token_for_test");

         Open_Pipe (Stdout_R, Stdout_W);
         Null_In  := Open (Null_File, Read_Mode);
         Null_Err := Open (Null_File, Write_Mode);
         Args.Append (Coyote);
         Args.Append ("--one-shot");
         Args.Append ("--model");
         Args.Append ("openrouter/openai/gpt-4o-mini");
         Args.Append ("--prompt");
         Args.Append ("Hello.");
         Handle :=
           Start
             (Args        => Args,
              Env         => Env_Override,
              Stdin       => Null_In,
              Stdout      => Stdout_W,
              Stderr      => Null_Err,
              Cwd         => Ada.Directories.Current_Directory,
              Inherit_Env => True);
         Close (Null_In);
         Close (Null_Err);
         Close (Stdout_W);
         Stdout_Out := GNATCOLL.OS.FS.Read (Stdout_R);
         Close (Stdout_R);
         Exit_Code := Wait (Handle);
         if Ada.Directories.Exists (Test_Home) then
            Ada.Directories.Delete_Tree (Test_Home);
         end if;
         Got_Result := True;
         Flag.Signal;
      exception
         when others =>
            if Ada.Directories.Exists (Test_Home) then
               Ada.Directories.Delete_Tree (Test_Home);
            end if;
            Flag.Signal;
      end Runner_Task;

   begin
      if not Is_Guarded ("COYOTE_TEST_SUBAGENT") then
         return;
      end if;
      if Coyote'Length = 0 then
         Assert (False, "coyote binary not found at ../bin/coyote");
         return;
      end if;

      declare
         Runner : Runner_Task;
      begin
         select
            Flag.Wait;
         or
            delay 30.0;
         end select;

         Assert
           (Got_Result,
            "Prompt-failure one-shot must complete within 30 s");
         declare
            Raw : constant String :=
              First_Line (To_String (Stdout_Out));
            R   : constant Read_Result := Read (Raw);
         begin
            Assert
              (R.Success,
               "stdout must be valid JSON on prompt failure, got: " & Raw);
            declare
               Error_Text : constant String := Json_Str (R.Value, "error");
               Session_Id : constant String :=
                 Json_Str (R.Value, "session_id");
            begin
               Assert
                 (Error_Text'Length > 0,
                  "JSON must have a non-empty ""error"" field"
                  & " on prompt failure");
               Assert
                 (Session_Id'Length = 36,
                  "JSON must have a 36-char ""session_id"""
                  & " even on prompt failure," & " got: " & Session_Id);
               Assert
                 (Line_Count (To_String (Stdout_Out)) = 1,
                  "failed ordinary --one-shot must print exactly one record, "
                  & "got: " & To_String (Stdout_Out));
               Assert
                 (not R.Value.Has_Field ("session_path"),
                  "failed ordinary --one-shot must not emit a session_path");
            end;
         end;
      end;
   end Test_One_Shot_Prompt_Failure_Has_Session_Id;

   --  ── Test_Subagent_Plain_Stdout_Contract ──────────────────────────────
   --
   --  A --subagent worker forced onto the Plain frontend must emit the clean
   --  break stdout contract even when it never runs a prompt: first the
   --  session record, then exactly one outcome record.  The header-only
   --  session is deleted by cleanup, so the record must report a null
   --  session_path while retaining the UUID.  No live provider call occurs
   --  because the catalogue refresh is disabled and the prompt is absent.

   procedure Test_Subagent_Plain_Stdout_Contract (T : in out Test) is
      pragma Unreferenced (T);

      Coyote     : constant String := Find_Coyote;
      Stdout_Out : Unbounded_String;
      Got_Result : Boolean         := False;
      Flag       : Done_Flag;

      task type Runner_Task;
      task body Runner_Task is
         use GNATCOLL.OS.FS;
         Stdout_R, Stdout_W : File_Descriptor;
         Null_In            : File_Descriptor;
         Null_Err           : File_Descriptor;
         Args               : Argument_List;
         Env_Override       : Environment_Dict;
         Handle             : Process_Handle;
         Exit_Code          : Integer;
         pragma Unreferenced (Exit_Code);
         Test_Home : constant String :=
           "/tmp/coyote_subagent_stdout_test_" & PID_Image;
         Real_Home : constant String :=
           Ada.Environment_Variables.Value ("HOME", "");
         Settings_Path : constant String :=
           Test_Home & "/.coyote/settings.json";
         Models_Path   : constant String :=
           Test_Home & "/.coyote/models.json";
         Settings_File : Ada.Text_IO.File_Type;
         Models_File   : Ada.Text_IO.File_Type;
      begin
         if Ada.Directories.Exists (Test_Home) then
            Ada.Directories.Delete_Tree (Test_Home);
         end if;
         Populate_Test_Home (Test_Home, Real_Home);
         Ada.Text_IO.Create
           (Settings_File, Ada.Text_IO.Out_File, Settings_Path);
         Ada.Text_IO.Put
           (Settings_File,
            "{""defaultProvider"":""openrouter"","
            & """defaultModel"":""openai/gpt-4o-mini"","
            & """httpLowSpeedTimeSeconds"":0,"
            & """maxRecursionDepth"":1}");
         Ada.Text_IO.Close (Settings_File);
         Ada.Text_IO.Create
           (Models_File, Ada.Text_IO.Out_File, Models_Path);
         Ada.Text_IO.Put
           (Models_File,
            "{""providers"":{""openrouter"":"
            & "{""apiKey"":""offline-fake-key""}}}");
         Ada.Text_IO.Close (Models_File);

         Env_Override.Include ("HOME", Test_Home);
         Env_Override.Include ("COYOTE_TEST_NO_CATALOGUE_REFRESH", "1");
         Env_Override.Include ("COYOTE_RECURSION_DEPTH", "0");
         Env_Override.Include ("COYOTE_SANDBOX_PROFILE", "");
         Env_Override.Include ("COYOTE_ENABLE_MEMORY", "0");

         Open_Pipe (Stdout_R, Stdout_W);
         Null_In  := Open (Null_File, Read_Mode);
         Null_Err := Open (Null_File, Write_Mode);
         Args.Append (Coyote);
         Args.Append ("--subagent");
         Args.Append ("--frontend");
         Args.Append ("plain");
         Args.Append ("--model");
         Args.Append ("openrouter/openai/gpt-4o-mini");
         Handle :=
           Start
             (Args        => Args,
              Env         => Env_Override,
              Stdin       => Null_In,
              Stdout      => Stdout_W,
              Stderr      => Null_Err,
              Cwd         => Ada.Directories.Current_Directory,
              Inherit_Env => True);
         Close (Null_In);
         Close (Null_Err);
         Close (Stdout_W);
         Stdout_Out := GNATCOLL.OS.FS.Read (Stdout_R);
         Close (Stdout_R);
         Exit_Code := Wait (Handle);
         if Ada.Directories.Exists (Test_Home) then
            Ada.Directories.Delete_Tree (Test_Home);
         end if;
         Got_Result := True;
         Flag.Signal;
      exception
         when others =>
            if Ada.Text_IO.Is_Open (Settings_File) then
               Ada.Text_IO.Close (Settings_File);
            end if;
            if Ada.Text_IO.Is_Open (Models_File) then
               Ada.Text_IO.Close (Models_File);
            end if;
            if Ada.Directories.Exists (Test_Home) then
               Ada.Directories.Delete_Tree (Test_Home);
            end if;
            Flag.Signal;
      end Runner_Task;

   begin
      if not Is_Guarded ("COYOTE_TEST_SUBAGENT") then
         return;
      end if;
      if Coyote'Length = 0 then
         Assert (False, "coyote binary not found at ../bin/coyote");
         return;
      end if;

      declare
         Runner : Runner_Task;
      begin
         select
            Flag.Wait;
         or
            delay 60.0;
         end select;

         Assert
           (Got_Result,
            "subagent stdout contract subprocess must complete within 60 s");
         Assert
           (Line_Count (To_String (Stdout_Out)) = 2,
            "--subagent stdout must hold exactly two records, got: "
            & To_String (Stdout_Out));
         declare
            Session_Line : constant String :=
              Nth_Line (To_String (Stdout_Out), 1);
            Outcome_Line : constant String :=
              Nth_Line (To_String (Stdout_Out), 2);
            Session_R    : constant Read_Result := Read (Session_Line);
            Outcome_R    : constant Read_Result := Read (Outcome_Line);
         begin
            Assert
              (Session_R.Success,
               "first stdout record must be valid JSON, got: " & Session_Line);
            Assert
              (Outcome_R.Success,
               "second stdout record must be valid JSON, got: "
               & Outcome_Line);
            Assert
              (Json_Str (Session_R.Value, "type") = "session",
               "first stdout record must carry type=session: " & Session_Line);
            Assert
              (Json_Str (Session_R.Value, "session_id")'Length = 36,
               "session record must carry a 36-character session_id: "
               & Session_Line);
            Assert
              (Json_Is_Null (Session_R.Value, "session_path"),
               "deleted header-only session must report a null session_path: "
               & Session_Line);
            Assert
              (Json_Str (Outcome_R.Value, "error")'Length > 0,
               "missing-prompt subagent must report an error record: "
               & Outcome_Line);
            Assert
              (not Outcome_R.Value.Has_Field ("output"),
               "outcome record must not carry both output and error: "
               & Outcome_Line);
         end;
      end;
   end Test_Subagent_Plain_Stdout_Contract;

   procedure Test_Subagent_Recursion_Limit (T : in out Test) is
      pragma Unreferenced (T);
      Coyote         : constant String  := Find_Coyote;
      Stdout_Out     : Unbounded_String;
      Stderr_Out     : Unbounded_String;
      Exit_Code      : Integer          := 0;
      Home : constant String := "/tmp/coyote_subagent_depth_test_" & PID_Image;
      Home_Was_Set   : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home       : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
      Depth_Was_Set  : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_RECURSION_DEPTH");
      Old_Depth      : constant String  :=
        Ada.Environment_Variables.Value ("COYOTE_RECURSION_DEPTH", "");
      Max_Depth_Path : constant String  := Home & "/.coyote/settings.json";
      File           : Ada.Text_IO.File_Type;
   begin
      if not Is_Guarded ("COYOTE_TEST_SUBAGENT") then
         return;
      end if;
      if Coyote'Length = 0 then
         Assert (False, "coyote binary not found at ../bin/coyote");
         return;
      end if;

      Ada.Directories.Create_Path (Home & "/.coyote");
      Ada.Text_IO.Create (File, Ada.Text_IO.Out_File, Max_Depth_Path);
      Ada.Text_IO.Put (File, "{""maxRecursionDepth"":1}");
      Ada.Text_IO.Close (File);
      Ada.Environment_Variables.Set ("HOME", Home);
      Ada.Environment_Variables.Set ("COYOTE_RECURSION_DEPTH", "1");

      declare
         use GNATCOLL.OS.FS;
         Args         : Argument_List;
         Env          : Environment_Dict;
         Null_In      : File_Descriptor;
         Out_R, Out_W : File_Descriptor;
         Err_R, Err_W : File_Descriptor;
         Handle       : Process_Handle;
      begin
         Open_Pipe (Out_R, Out_W);
         Open_Pipe (Err_R, Err_W);
         Null_In := Open (Null_File, Read_Mode);
         Args.Append (Coyote);
         Args.Append ("--subagent");
         Args.Append ("--frontend");
         Args.Append ("invalid");
         Handle :=
           Start
             (Args        => Args,
              Env         => Env,
              Stdin       => Null_In,
              Stdout      => Out_W,
              Stderr      => Err_W,
              Cwd         => Ada.Directories.Current_Directory,
              Inherit_Env => True);
         Close (Null_In);
         Close (Out_W);
         Close (Err_W);
         Stdout_Out := Read (Out_R);
         Stderr_Out := Read (Err_R);
         Close (Out_R);
         Close (Err_R);
         Exit_Code := Wait (Handle);
      end;

      Assert (Exit_Code /= 0, "subagent at the configured depth must fail");
      Assert
        (Ada.Strings.Fixed.Index
           (To_String (Stderr_Out),
            "maximum subagent recursion depth exceeded")
         > 0,
         "recursion-limit error should be reported on stderr");
      Assert
        (To_String (Stdout_Out)'Length > 0,
         "rejected subagent must still emit the worker stdout contract");
      declare
         Session_Line : constant String :=
           Nth_Line (To_String (Stdout_Out), 1);
         Outcome_Line : constant String :=
           Nth_Line (To_String (Stdout_Out), 2);
         Session_R    : constant Read_Result := Read (Session_Line);
         Outcome_R    : constant Read_Result := Read (Outcome_Line);
      begin
         Assert
           (Line_Count (To_String (Stdout_Out)) = 2,
            "rejected subagent must emit exactly two records, got: "
            & To_String (Stdout_Out));
         Assert
           (Session_R.Success
            and then Json_Str (Session_R.Value, "type") = "session",
            "rejected subagent session record is invalid: " & Session_Line);
         Assert
           (Json_Is_Null (Session_R.Value, "session_id"),
            "a subagent rejected before session creation must report a "
            & "null session_id: " & Session_Line);
         Assert
           (Json_Is_Null (Session_R.Value, "session_path"),
            "a rejected subagent must report a null session_path: "
            & Session_Line);
         Assert
           (Outcome_R.Success
            and then Ada.Strings.Fixed.Index
                       (Json_Str (Outcome_R.Value, "error"),
                        "maximum subagent recursion depth exceeded") > 0,
            "rejected subagent must report its error record: "
            & Outcome_Line);
      end;

      Ada.Environment_Variables.Set ("COYOTE_RECURSION_DEPTH", "bad");
      declare
         use GNATCOLL.OS.FS;
         Args         : Argument_List;
         Env          : Environment_Dict;
         Null_In      : File_Descriptor;
         Out_R, Out_W : File_Descriptor;
         Err_R, Err_W : File_Descriptor;
         Handle       : Process_Handle;
      begin
         Open_Pipe (Out_R, Out_W);
         Open_Pipe (Err_R, Err_W);
         Null_In := Open (Null_File, Read_Mode);
         Args.Append (Coyote);
         Args.Append ("--subagent");
         Args.Append ("--frontend");
         Args.Append ("invalid");
         Handle :=
           Start
             (Args        => Args,
              Env         => Env,
              Stdin       => Null_In,
              Stdout      => Out_W,
              Stderr      => Err_W,
              Cwd         => Ada.Directories.Current_Directory,
              Inherit_Env => True);
         Close (Null_In);
         Close (Out_W);
         Close (Err_W);
         Stdout_Out := Read (Out_R);
         Stderr_Out := Read (Err_R);
         Close (Out_R);
         Close (Err_R);
         Exit_Code := Wait (Handle);
      end;

      Assert (Exit_Code /= 0, "malformed inherited depth must fail");
      Assert
        (Ada.Strings.Fixed.Index
           (To_String (Stderr_Out), "invalid COYOTE_RECURSION_DEPTH")
         > 0,
         "malformed depth error should be reported on stderr");
      declare
         Session_Line : constant String :=
           Nth_Line (To_String (Stdout_Out), 1);
         Outcome_Line : constant String :=
           Nth_Line (To_String (Stdout_Out), 2);
         Session_R    : constant Read_Result := Read (Session_Line);
         Outcome_R    : constant Read_Result := Read (Outcome_Line);
      begin
         Assert
           (Line_Count (To_String (Stdout_Out)) = 2,
            "malformed-depth subagent must emit exactly two records, got: "
            & To_String (Stdout_Out));
         Assert
           (Session_R.Success
            and then Json_Str (Session_R.Value, "type") = "session"
            and then Json_Is_Null (Session_R.Value, "session_id")
            and then Json_Is_Null (Session_R.Value, "session_path"),
            "malformed-depth subagent session record is invalid: "
            & Session_Line);
         Assert
           (Outcome_R.Success
            and then Ada.Strings.Fixed.Index
                       (Json_Str (Outcome_R.Value, "error"),
                        "invalid COYOTE_RECURSION_DEPTH") > 0,
            "malformed-depth subagent must report its error record: "
            & Outcome_Line);
      end;

      Ada.Environment_Variables.Set ("HOME", Old_Home);
      if not Home_Was_Set then
         Ada.Environment_Variables.Clear ("HOME");
      end if;
      if Depth_Was_Set then
         Ada.Environment_Variables.Set ("COYOTE_RECURSION_DEPTH", Old_Depth);
      else
         Ada.Environment_Variables.Clear ("COYOTE_RECURSION_DEPTH");
      end if;
      if Ada.Directories.Exists (Home) then
         Ada.Directories.Delete_Tree (Home);
      end if;
   exception
      when others =>
         if Ada.Text_IO.Is_Open (File) then
            Ada.Text_IO.Close (File);
         end if;
         Ada.Environment_Variables.Set ("HOME", Old_Home);
         if not Home_Was_Set then
            Ada.Environment_Variables.Clear ("HOME");
         end if;
         if Depth_Was_Set then
            Ada.Environment_Variables.Set
              ("COYOTE_RECURSION_DEPTH", Old_Depth);
         else
            Ada.Environment_Variables.Clear ("COYOTE_RECURSION_DEPTH");
         end if;
         if Ada.Directories.Exists (Home) then
            Ada.Directories.Delete_Tree (Home);
         end if;
         raise;
   end Test_Subagent_Recursion_Limit;

   package Subagent_Int_Caller is new AUnit.Test_Caller
     (Subagent_Integration_Tests.Test);

   function Suite return AUnit.Test_Suites.Access_Test_Suite is
      Result : constant AUnit.Test_Suites.Access_Test_Suite :=
        AUnit.Test_Suites.New_Suite;
   begin
      Result.Add_Test
        (Subagent_Int_Caller.Create
           ("[subagent] One-shot returns JSON with output and session_id",
            Subagent_Integration_Tests.Test_One_Shot_Returns_Json'Access));
      Result.Add_Test
        (Subagent_Int_Caller.Create
           ("[subagent] Two --one-shot runs use distinct sessions",
            Subagent_Integration_Tests.Test_One_Shot_Fresh_Session_Each_Run'
              Access));
      Result.Add_Test
        (Subagent_Int_Caller.Create
           ("[subagent] Prompt-failure one-shot still returns session_id",
            Subagent_Integration_Tests
              .Test_One_Shot_Prompt_Failure_Has_Session_Id'
              Access));
      Result.Add_Test
        (Subagent_Int_Caller.Create
           ("[subagent] Plain stdout emits session and outcome records",
            Subagent_Integration_Tests.Test_Subagent_Plain_Stdout_Contract'
              Access));
      Result.Add_Test
        (Subagent_Int_Caller.Create
           ("[subagent] Recursion limit rejects nested invocation",
            Subagent_Integration_Tests.Test_Subagent_Recursion_Limit'Access));

      return Result;
   end Suite;

end Subagent_Integration_Tests;
