with AUnit.Test_Caller;
--  Unit tests for LLM.Tools.Sandbox — profile discovery, loading, and
--  bwrap argument construction.
--
--  Project: coyote
--  For revision history, see the project version-control log.

with Ada.Containers;
with Ada.Directories;
with Ada.Environment_Variables;
with Ada.Exceptions;
with Ada.Real_Time;
with Ada.Streams.Stream_IO;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Text_IO;
with AUnit.Assertions;
with GNATCOLL.JSON;
with LLM.Tools;
with LLM.Tools.Sandbox;
with LLM.Tools.Shell;

package body Sandbox_Tests is

   use AUnit.Assertions;
   use type Ada.Containers.Count_Type;
   use type GNATCOLL.JSON.JSON_Value_Type;

   function Contains (Text : String; Pattern : String) return Boolean is
   begin
      return Ada.Strings.Fixed.Index (Text, Pattern) > 0;
   end Contains;

   procedure Write_File (Path : String; Content : String) is
      F : Ada.Text_IO.File_Type;
   begin
      Ada.Text_IO.Create (F, Ada.Text_IO.Out_File, Path);
      Ada.Text_IO.Put (F, Content);
      Ada.Text_IO.Close (F);
   end Write_File;

   overriding procedure Set_Up (T : in out Test) is
      Home        : constant String :=
        Ada.Directories.Current_Directory & "/sandbox_test_home";
      Sandbox_Dir : constant String := Home & "/.coyote/sandbox";
   begin
      if not Ada.Directories.Exists (Sandbox_Dir) then
         Ada.Directories.Create_Path (Sandbox_Dir);
      end if;
      T.Temp_Home := To_Unbounded_String (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
   end Set_Up;

   overriding procedure Tear_Down (T : in out Test) is
      Home : constant String := To_String (T.Temp_Home);
   begin
      if Home'Length > 0 and then Ada.Directories.Exists (Home) then
         Ada.Directories.Delete_Tree (Home);
      end if;
   end Tear_Down;

   --  ── Profiles_Dir ─────────────────────────────────────────────────────

   procedure Test_Profiles_Dir_Returns_Path (T : in out Test) is
      pragma Unreferenced (T);
      Dir : constant String := LLM.Tools.Sandbox.Profiles_Dir;
   begin
      Assert
        (Contains (Dir, ".coyote/sandbox"),
         "Profiles_Dir should contain .coyote/sandbox, got: " & Dir);
   end Test_Profiles_Dir_Returns_Path;

   --  ── Available_Profiles ───────────────────────────────────────────────

   procedure Test_Available_Profiles_Empty (T : in out Test) is
      pragma Unreferenced (T);
      Profiles : constant LLM.Tools.Sandbox.String_Vectors.Vector :=
        LLM.Tools.Sandbox.Available_Profiles;
   begin
      Assert
        (Profiles.Is_Empty,
         "Available_Profiles should be empty when no profiles exist");
   end Test_Available_Profiles_Empty;

   procedure Test_Available_Profiles_Found (T : in out Test) is
      pragma Unreferenced (T);
      Dir  : constant String := LLM.Tools.Sandbox.Profiles_Dir;
      Path : constant String := Dir & "/test1.json";
   begin
      Write_File
        (Path,
         "{""allowWrite"":[]," & """denyWrite"":[]," & """denyRead"":[],"
         & """allowRead"":[]}");

      declare
         Profiles : constant LLM.Tools.Sandbox.String_Vectors.Vector :=
           LLM.Tools.Sandbox.Available_Profiles;
      begin
         Assert
           (not Profiles.Is_Empty,
            "Available_Profiles should find test1 profile");
         Assert
           (Profiles.First_Element = "test1",
            "First profile should be 'test1', got: " & Profiles.First_Element);
      end;
   end Test_Available_Profiles_Found;

   --  ── Load_Profile ─────────────────────────────────────────────────────

   procedure Test_Load_Profile_Found (T : in out Test) is
      pragma Unreferenced (T);
      Dir  : constant String := LLM.Tools.Sandbox.Profiles_Dir;
      Path : constant String := Dir & "/load_test.json";
   begin
      Write_File
        (Path,
         "{""allowWrite"":[""foo""],""denyWrite"":[],"
         & """denyRead"":[],""allowRead"":[]}");

      declare
         Profile : constant GNATCOLL.JSON.JSON_Value :=
           LLM.Tools.Sandbox.Load_Profile ("load_test");
      begin
         Assert
           (Profile.Kind = GNATCOLL.JSON.JSON_Object_Type,
            "Load_Profile should return an object for a valid profile");
         Assert
           (Profile.Has_Field ("allowWrite"),
            "Profile should have allowWrite field");
         Assert
           (GNATCOLL.JSON.Length (Profile.Get ("allowWrite").Get) = 1,
            "allowWrite array should have 1 element");
      end;
   end Test_Load_Profile_Found;

   procedure Test_Load_Profile_Not_Found (T : in out Test) is
      pragma Unreferenced (T);
      Profile : constant GNATCOLL.JSON.JSON_Value :=
        LLM.Tools.Sandbox.Load_Profile ("nosuchprofile");
   begin
      Assert
        (Profile.Kind = GNATCOLL.JSON.JSON_Null_Type,
         "Load_Profile should return JSON_Null for missing profile");
   end Test_Load_Profile_Not_Found;

   procedure Test_Load_Profile_Bad_Json (T : in out Test) is
      pragma Unreferenced (T);
      Dir  : constant String := LLM.Tools.Sandbox.Profiles_Dir;
      Path : constant String := Dir & "/bad_json.json";
   begin
      Write_File (Path, "not valid json");

      declare
         Profile : constant GNATCOLL.JSON.JSON_Value :=
           LLM.Tools.Sandbox.Load_Profile ("bad_json");
      begin
         Assert
           (Profile.Kind = GNATCOLL.JSON.JSON_Null_Type,
            "Load_Profile should return JSON_Null for bad JSON");
      end;
   end Test_Load_Profile_Bad_Json;

   procedure Test_Load_Profile_Already_Open (T : in out Test) is
      use LLM.Tools.Sandbox;
      package Stream_IO renames Ada.Streams.Stream_IO;
      Name : constant String := "already-open";
      Path : constant String := Profiles_Dir & "/" & Name & ".json";
      Home : constant String := To_String (T.Temp_Home);
      Held : Stream_IO.File_Type;
   begin
      Write_File (Path, "{""denyRead"": ["".""]}");

      --  A default GNAT open reserves the path until it closes. Hold it
      --  throughout both loads so the overlap is not scheduler-dependent.
      Stream_IO.Open (Held, Stream_IO.In_File, Path);
      Check_Readers :
      declare
         Args : constant String_Vectors.Vector :=
           Build_Bwrap_Args (Name, Home);
         Raw  : constant GNATCOLL.JSON.JSON_Value := Load_Profile (Name);
      begin
         Assert
           (Args.Contains ("--tmpfs") and then Args.Contains (Home),
            "overlapping read should retain the denyRead rule");
         Assert
           (Raw.Kind = GNATCOLL.JSON.JSON_Object_Type
            and then Raw.Has_Field ("denyRead"),
            "legacy loader should also read an already-open profile");
      end Check_Readers;
      Stream_IO.Close (Held);
   exception
      when others =>
         if Stream_IO.Is_Open (Held) then
            Stream_IO.Close (Held);
         end if;
         raise;
   end Test_Load_Profile_Already_Open;

   procedure Test_Shell_Rejects_Malformed_Profile (T : in out Test) is
      pragma Unreferenced (T);
      Name       : constant String := "broken-profile";
      Path       : constant String :=
        LLM.Tools.Sandbox.Profiles_Dir & "/" & Name & ".json";
      Result     : Unbounded_String;
      Media_Type : Unbounded_String;
      Is_Error   : Boolean;
   begin
      Write_File (Path, "{" & ASCII.LF & "  ""denyRead"": }");
      LLM.Tools.Shell.Execute
        (Args_Json       => "{""command"":""echo SHOULD_NOT_RUN""}",
         Result          => Result,
         Media_Type      => Media_Type,
         Is_Error        => Is_Error,
         Sandbox_Profile => Name);

      Assert (Is_Error, "a malformed profile should block the command");
      Assert
        (Contains (To_String (Result), "malformed sandbox profile '" & Name
                   & "'") and then Contains (To_String (Result), "2:"),
         "expected a profile name and JSON position, got: "
         & To_String (Result));
      Assert
        (not Contains (To_String (Result), "SHOULD_NOT_RUN"),
         "shell command must not execute with a malformed profile");
   end Test_Shell_Rejects_Malformed_Profile;

   --  ── Typed profile management ─────────────────────────────────────────

   procedure Test_Profile_Name_Validation (T : in out Test) is
      pragma Unreferenced (T);
   begin
      Assert
        (LLM.Tools.Sandbox.Is_Valid_Profile_Name ("profile_1-2.0"),
         "valid profile name should be accepted");
      Assert
        (not LLM.Tools.Sandbox.Is_Valid_Profile_Name (""),
         "empty profile name should be rejected");
      Assert
        (not LLM.Tools.Sandbox.Is_Valid_Profile_Name ("."),
         "dot profile name should be rejected");
      Assert
        (not LLM.Tools.Sandbox.Is_Valid_Profile_Name (".."),
         "dot-dot profile name should be rejected");
      Assert
        (not LLM.Tools.Sandbox.Is_Valid_Profile_Name ("a/b"),
         "slash in profile name should be rejected");
      Assert
        (not LLM.Tools.Sandbox.Is_Valid_Profile_Name ("a\\b"),
         "backslash in profile name should be rejected");
      Assert
        (not LLM.Tools.Sandbox.Is_Valid_Profile_Name (" profile"),
         "leading whitespace should be rejected");
      Assert
        (not LLM.Tools.Sandbox.Is_Valid_Profile_Name ("profile "),
         "trailing whitespace should be rejected");
      Assert
        (not LLM.Tools.Sandbox.Is_Valid_Profile_Name ("profile!"),
         "unsupported punctuation should be rejected");
      Assert
        (not LLM.Tools.Sandbox.Is_Valid_Profile_Name ("---"),
         "name without an alphanumeric should be rejected");
      Assert
        (not LLM.Tools.Sandbox.Is_Valid_Profile_Name ("profile" & ASCII.LF),
         "control character should be rejected");
   end Test_Profile_Name_Validation;

   procedure Test_Profile_Typed_Save_Load (T : in out Test) is
      Profile : LLM.Tools.Sandbox.Profile;
   begin
      Profile.Allow_Write.Append ("/tmp");
      Profile.Allow_Read.Append ("./relative");
      Profile.Deny_Read.Append ("/etc");
      Profile.Allow_Devices.Append ("/dev/kvm");
      LLM.Tools.Sandbox.Save_Profile ("typed-round-trip", Profile);

      declare
         Loaded : constant LLM.Tools.Sandbox.Profile :=
           LLM.Tools.Sandbox.Load_Profile_Typed ("typed-round-trip");
      begin
         Assert
           (Loaded.Allow_Write.Length = 1,
            "typed round trip should preserve allowWrite count");
         Assert
           (Loaded.Allow_Write.First_Element = "/tmp",
            "typed round trip should preserve allowWrite value");
         Assert
           (Loaded.Deny_Read.First_Element = "/etc",
            "typed round trip should preserve denyRead value");
         Assert
           (Loaded.Allow_Read.First_Element = "./relative",
            "typed round trip should preserve relative path spelling");
         Assert
           (Loaded.Deny_Write.Is_Empty,
            "typed round trip should preserve empty denyWrite");
         Assert
           (Loaded.Allow_Devices.Length = 1
            and then Loaded.Allow_Devices.First_Element = "/dev/kvm",
            "typed round trip should preserve allowDevices");
      end;
   end Test_Profile_Typed_Save_Load;

   procedure Test_Profile_Optional_Arrays_Default_Empty (T : in out Test) is
      Dir  : constant String := LLM.Tools.Sandbox.Profiles_Dir;
      Path : constant String := Dir & "/optional-arrays.json";
   begin
      Write_File (Path, "{""allowWrite"" : [""/tmp""]}");
      declare
         Loaded : constant LLM.Tools.Sandbox.Profile :=
           LLM.Tools.Sandbox.Load_Profile_Typed ("optional-arrays");
      begin
         Assert
           (Loaded.Allow_Write.Length = 1,
            "present optional array should load");
         Assert
           (Loaded.Deny_Write.Is_Empty,
            "omitted denyWrite should default empty");
         Assert
           (Loaded.Deny_Read.Is_Empty,
            "omitted denyRead should default empty");
         Assert
           (Loaded.Allow_Read.Is_Empty,
            "omitted allowRead should default empty");
         Assert
           (Loaded.Allow_Devices.Is_Empty,
            "omitted allowDevices should default empty");
      end;
   end Test_Profile_Optional_Arrays_Default_Empty;

   procedure Test_Device_Profile_Validation (T : in out Test) is
      pragma Unreferenced (T);
      use LLM.Tools.Sandbox;
      Path  : constant String := Profiles_Dir & "/devices.json";
      Value : Profile;

      procedure Reject_JSON (JSON : String) is
         Rejected : Boolean := False;
      begin
         Write_File (Path, JSON);
         begin
            Value := Load_Profile_Typed ("devices");
         exception
            when Ex : Sandbox_Error =>
               Rejected := Contains
                 (Ada.Exceptions.Exception_Message (Ex), "allowDevices");
         end;
         Assert (Rejected, "should reject invalid JSON profile: " & JSON);
      end Reject_JSON;
   begin
      Assert (Is_Valid_Device_Path ("/dev/kvm"), "accept exact device path");
      Assert
        (Is_Valid_Device_Path ("/dev/dri/renderD128"),
         "accept nested device path syntax");
      Assert
        (not Is_Valid_Device_Path ("/dev/null" & ASCII.NUL & "tail"),
         "reject embedded NUL");
      Assert
        (not Is_Valid_Device_Path ("/dev//null")
         and then not Is_Valid_Device_Path ("/dev/./null")
         and then not Is_Valid_Device_Path ("/dev/null/"),
         "reject noncanonical device paths");
      Reject_JSON ("{""allowDevices"": true}");
      Reject_JSON ("{""allowDevices"": [1]}");
      Reject_JSON ("{""allowDevices"": [""""]}");
      Reject_JSON ("{""allowDevices"": [""kvm""]}");
      Reject_JSON ("{""allowDevices"": [""/dev/../etc/passwd""]}");
      Reject_JSON ("{""allowDevices"": [""/dev/dri/*""]}");
      Value.Allow_Devices.Append ("/etc/passwd");
      declare
         Rejected : Boolean := False;
      begin
         begin
            Save_Profile ("bad-device", Value);
         exception
            when Sandbox_Error =>
               Rejected := True;
         end;
         Assert
           (Rejected and then not Ada.Directories.Exists
              (Profiles_Dir & "/bad-device.json"),
            "saving an invalid grant must not write a profile");
      end;
   end Test_Device_Profile_Validation;

   procedure Test_Device_Bwrap_Args (T : in out Test) is
      pragma Unreferenced (T);
      use LLM.Tools.Sandbox;
      Cwd   : constant String := Ada.Directories.Current_Directory;
      Value : Profile;

      procedure Reject_Path (Device : String; Conflict : String := "") is
         Rejected : Boolean := False;
      begin
         Value.Allow_Devices.Clear;
         Value.Allow_Devices.Append (Device);
         Value.Deny_Read.Clear;
         if Conflict /= "" then
            Value.Deny_Read.Append (Conflict);
         end if;
         Save_Profile ("devices", Value);
         begin
            declare
               Args : constant String_Vectors.Vector :=
                 Build_Bwrap_Args ("devices", Cwd);
               pragma Unreferenced (Args);
            begin
               null;
            end;
         exception
            when Ex : Sandbox_Error =>
               Rejected := Contains
                 (Ada.Exceptions.Exception_Message (Ex), "allowDevices");
         end;
         Assert (Rejected, "should reject: " & Device & " " & Conflict);
      end Reject_Path;
   begin
      Value.Allow_Write.Append ("/tmp");
      Value.Allow_Devices.Append ("/dev/null");
      Value.Allow_Devices.Append ("/dev/zero");
      Value.Allow_Devices.Append ("/dev/null");
      Save_Profile ("devices", Value);
      declare
         Args : constant String_Vectors.Vector :=
           Build_Bwrap_Args ("devices", Cwd);
      begin
         Assert
           (Args.Length = 9 and then Args.Element (1) = "--bind"
            and then Args.Element (4) = "--dev-bind"
            and then Args.Element (5) = "/dev/null"
            and then Args.Element (6) = "/dev/null"
            and then Args.Element (7) = "--dev-bind"
            and then Args.Element (8) = "/dev/zero"
            and then Args.Element (9) = "/dev/zero",
            "device binds must follow path rules and deduplicate grants");
      end;
      Reject_Path ("/dev/coyote-missing-device");
      Reject_Path ("/dev/shm");
      Reject_Path ("/dev/ptmx");
      if Ada.Directories.Exists ("/dev/coyote-test-regular") then
         Reject_Path ("/dev/coyote-test-regular");
      end if;
      Reject_Path ("/dev/null", "/dev");
      Reject_Path ("/dev/null", "/");
   end Test_Device_Bwrap_Args;

   procedure Test_Profile_Edit_Replaces (T : in out Test) is
      Original : LLM.Tools.Sandbox.Profile;
      Updated  : LLM.Tools.Sandbox.Profile;
   begin
      Original.Allow_Write.Append ("/tmp");
      Updated.Allow_Read.Append ("/dev");
      LLM.Tools.Sandbox.Create_Profile ("edit-profile", Original);
      LLM.Tools.Sandbox.Edit_Profile ("edit-profile", Updated);

      declare
         Loaded : constant LLM.Tools.Sandbox.Profile :=
           LLM.Tools.Sandbox.Load_Profile_Typed ("edit-profile");
      begin
         Assert
           (Loaded.Allow_Write.Is_Empty,
            "edit should replace the old allowWrite rules");
         Assert
           (Loaded.Allow_Read.First_Element = "/dev",
            "edit should write the replacement profile");
      end;
   end Test_Profile_Edit_Replaces;

   procedure Test_Profile_Copy_Independence_And_Collision (T : in out Test) is
      Source    : LLM.Tools.Sandbox.Profile;
      Changed   : LLM.Tools.Sandbox.Profile;
      Collision : Boolean := False;
   begin
      Source.Allow_Write.Append ("/tmp");
      LLM.Tools.Sandbox.Create_Profile ("copy-source", Source);
      LLM.Tools.Sandbox.Copy_Profile ("copy-source", "copy-target");

      Changed.Deny_Read.Append ("/etc");
      LLM.Tools.Sandbox.Edit_Profile ("copy-source", Changed);

      declare
         Copied : constant LLM.Tools.Sandbox.Profile :=
           LLM.Tools.Sandbox.Load_Profile_Typed ("copy-target");
      begin
         Assert
           (Copied.Allow_Write.First_Element = "/tmp",
            "copy should retain the source definition");
         Assert
           (Copied.Deny_Read.Is_Empty,
            "copy should be independent of later source edits");
      end;

      begin
         LLM.Tools.Sandbox.Copy_Profile ("copy-source", "copy-target");
      exception
         when LLM.Tools.Sandbox.Sandbox_Error =>
            Collision := True;
      end;
      Assert (Collision, "copy should reject a target collision");
   end Test_Profile_Copy_Independence_And_Collision;

   procedure Test_Profile_Rename_Retains_Old (T : in out Test) is
      Original  : LLM.Tools.Sandbox.Profile;
      Collision : Boolean := False;
   begin
      Original.Allow_Read.Append ("/usr");
      LLM.Tools.Sandbox.Create_Profile ("rename-old", Original);
      LLM.Tools.Sandbox.Rename_Profile ("rename-old", "rename-new");

      declare
         Old_Profile : constant LLM.Tools.Sandbox.Profile :=
           LLM.Tools.Sandbox.Load_Profile_Typed ("rename-old");
         New_Profile : constant LLM.Tools.Sandbox.Profile :=
           LLM.Tools.Sandbox.Load_Profile_Typed ("rename-new");
      begin
         Assert
           (Old_Profile.Allow_Read.First_Element = "/usr",
            "rename should retain the old profile definition");
         Assert
           (New_Profile.Allow_Read.First_Element = "/usr",
            "rename should create the new profile definition");
      end;

      begin
         LLM.Tools.Sandbox.Rename_Profile ("rename-old", "rename-new");
      exception
         when LLM.Tools.Sandbox.Sandbox_Error =>
            Collision := True;
      end;
      Assert (Collision, "rename should reject a target collision");
   end Test_Profile_Rename_Retains_Old;

   --  ── Build_Bwrap_Args ─────────────────────────────────────────────────

   procedure Test_Bbuild_Empty_Profile (T : in out Test) is
      pragma Unreferenced (T);
      Args : constant LLM.Tools.Sandbox.String_Vectors.Vector :=
        LLM.Tools.Sandbox.Build_Bwrap_Args ("", "/some/cwd");
   begin
      Assert
        (Args.Is_Empty,
         "Build_Bwrap_Args should return empty for empty profile name");
   end Test_Bbuild_Empty_Profile;

   procedure Test_Bbuild_Non_Existent_Profile (T : in out Test) is
      pragma Unreferenced (T);
      Failed : Boolean := False;
   begin
      begin
         declare
            Args : constant LLM.Tools.Sandbox.String_Vectors.Vector :=
              LLM.Tools.Sandbox.Build_Bwrap_Args ("no_such", "/some/cwd");
         begin
            pragma Unreferenced (Args);
         end;
      exception
         when LLM.Tools.Sandbox.Sandbox_Error =>
            Failed := True;
      end;

      Assert
        (Failed, "Build_Bwrap_Args should fail closed for a missing profile");
   end Test_Bbuild_Non_Existent_Profile;

   procedure Test_Bbuild_Allow_Write (T : in out Test) is
      Dir       : constant String := LLM.Tools.Sandbox.Profiles_Dir;
      Prof_Path : constant String := Dir & "/allow_write.json";
      Base      : constant String :=
        Ada.Directories.Current_Directory & "/sandbox_test_home";
      Tmp       : constant String := Base & "/scratch";
      Cwd       : constant String := To_String (T.Temp_Home);
   begin
      Ada.Directories.Create_Path (Tmp);

      Write_File
        (Prof_Path,
         "{""allowWrite"":[""" & Tmp & """],"
         & """denyWrite"":[],""denyRead"":[],""allowRead"":[]}");

      declare
         Args : constant LLM.Tools.Sandbox.String_Vectors.Vector :=
           LLM.Tools.Sandbox.Build_Bwrap_Args ("allow_write", Cwd);
      begin
         Assert
           (not Args.Is_Empty,
            "Args should not be empty for allowWrite with existing path");
         Assert
           (Args.First_Element = "--bind",
            "First arg should be --bind for allowWrite, got: "
            & Args.First_Element);
      end;
   end Test_Bbuild_Allow_Write;

   procedure Test_Bbuild_Deny_Write (T : in out Test) is
      Dir       : constant String := LLM.Tools.Sandbox.Profiles_Dir;
      Prof_Path : constant String := Dir & "/deny_write.json";
      Base      : constant String :=
        Ada.Directories.Current_Directory & "/sandbox_test_home";
      Tmp       : constant String := Base & "/scratch";
      Cwd       : constant String := To_String (T.Temp_Home);
   begin
      Ada.Directories.Create_Path (Tmp);

      Write_File
        (Prof_Path,
         "{""allowWrite"":[]," & """denyWrite"":[""" & Tmp & """],"
         & """denyRead"":[],""allowRead"":[]}");

      declare
         Args : constant LLM.Tools.Sandbox.String_Vectors.Vector :=
           LLM.Tools.Sandbox.Build_Bwrap_Args ("deny_write", Cwd);
      begin
         Assert
           (not Args.Is_Empty,
            "Args should not be empty for denyWrite with existing path");
         Assert
           (Args.First_Element = "--ro-bind",
            "First arg should be --ro-bind for denyWrite, got: "
            & Args.First_Element);
      end;
   end Test_Bbuild_Deny_Write;

   procedure Test_Bbuild_Allow_Read (T : in out Test) is
      Dir       : constant String := LLM.Tools.Sandbox.Profiles_Dir;
      Prof_Path : constant String := Dir & "/allow_read.json";
      Base      : constant String :=
        Ada.Directories.Current_Directory & "/sandbox_test_home";
      Tmp       : constant String := Base & "/scratch";
      Cwd       : constant String := To_String (T.Temp_Home);
   begin
      Ada.Directories.Create_Path (Tmp);

      Write_File
        (Prof_Path,
         "{""allowWrite"":[],""denyWrite"":[],""denyRead"":[],"
         & """allowRead"":[""" & Tmp & """]}");

      declare
         Args : constant LLM.Tools.Sandbox.String_Vectors.Vector :=
           LLM.Tools.Sandbox.Build_Bwrap_Args ("allow_read", Cwd);
      begin
         Assert
           (not Args.Is_Empty,
            "Args should not be empty for allowRead with existing path");
         Assert
           (Args.First_Element = "--ro-bind",
            "First arg should be --ro-bind for allowRead, got: "
            & Args.First_Element);
      end;
   end Test_Bbuild_Allow_Read;

   procedure Test_Bbuild_Deny_Read (T : in out Test) is
      Dir       : constant String := LLM.Tools.Sandbox.Profiles_Dir;
      Prof_Path : constant String := Dir & "/deny_read.json";
      Base      : constant String :=
        Ada.Directories.Current_Directory & "/sandbox_test_home";
      Tmp       : constant String := Base & "/scratch";
      Cwd       : constant String := To_String (T.Temp_Home);
   begin
      Ada.Directories.Create_Path (Tmp);

      Write_File
        (Prof_Path,
         "{""allowWrite"":[],""denyWrite"":[]," & """denyRead"":[""" & Tmp
         & """],""allowRead"":[]}");

      declare
         Args : constant LLM.Tools.Sandbox.String_Vectors.Vector :=
           LLM.Tools.Sandbox.Build_Bwrap_Args ("deny_read", Cwd);
      begin
         Assert
           (not Args.Is_Empty,
            "Args should not be empty for denyRead with existing path");
         Assert
           (Args.First_Element = "--tmpfs",
            "First arg should be --tmpfs for denyRead, got: "
            & Args.First_Element);
      end;
   end Test_Bbuild_Deny_Read;

   procedure Test_Bbuild_Missing_Path_Skipped (T : in out Test) is
      Dir       : constant String := LLM.Tools.Sandbox.Profiles_Dir;
      Prof_Path : constant String := Dir & "/missing_path.json";
      Cwd       : constant String := To_String (T.Temp_Home);
   begin
      Write_File
        (Prof_Path,
         "{""allowWrite"":[""/nonexistent/foo/bar/baz""],"
         & """denyWrite"":[],""denyRead"":[],""allowRead"":[]}");

      declare
         Args : constant LLM.Tools.Sandbox.String_Vectors.Vector :=
           LLM.Tools.Sandbox.Build_Bwrap_Args ("missing_path", Cwd);
      begin
         Assert
           (Args.Is_Empty,
            "Args should be empty when all paths in profile are missing");
      end;
   end Test_Bbuild_Missing_Path_Skipped;

   procedure Test_Bbuild_Multiple_Rule_Types (T : in out Test) is
      Dir       : constant String := LLM.Tools.Sandbox.Profiles_Dir;
      Prof_Path : constant String := Dir & "/multi_type.json";
      Base      : constant String :=
        Ada.Directories.Current_Directory & "/sandbox_test_home";
      Tmp_A     : constant String := Base & "/alpha";
      Tmp_B     : constant String := Base & "/beta";
      Cwd       : constant String := To_String (T.Temp_Home);
   begin
      Ada.Directories.Create_Path (Tmp_A);
      Ada.Directories.Create_Path (Tmp_B);

      Write_File
        (Prof_Path,
         "{""allowWrite"":[""" & Tmp_A & """]," & """denyWrite"":[],"
         & """denyRead"":[""" & Tmp_B & """]," & """allowRead"":[]}");

      declare
         Args       : constant LLM.Tools.Sandbox.String_Vectors.Vector :=
           LLM.Tools.Sandbox.Build_Bwrap_Args ("multi_type", Cwd);
         Seen_Bind  : Boolean := False;
         Seen_Tmpfs : Boolean := False;
      begin
         Assert
           (not Args.Is_Empty,
            "Args should not be empty with multiple rule types");
         Assert
           (Args.First_Element = "--bind",
            "First arg should be --bind (allowWrite comes first), got: "
            & Args.First_Element);

         for I in 1 .. Integer (Args.Length) loop
            declare
               Arg : constant String := Args.Element (Positive (I));
            begin
               if Arg = "--bind" then
                  Seen_Bind := True;
               elsif Arg = "--tmpfs" then
                  Seen_Tmpfs := True;
               end if;
            end;
         end loop;

         Assert (Seen_Bind, "Expected --bind in args");
         Assert (Seen_Tmpfs, "Expected --tmpfs in args");
      end;
   end Test_Bbuild_Multiple_Rule_Types;

   procedure Test_Bbuild_Depth_Sorted (T : in out Test) is
      Dir       : constant String := LLM.Tools.Sandbox.Profiles_Dir;
      Prof_Path : constant String := Dir & "/depth_sort.json";
      Base      : constant String :=
        Ada.Directories.Current_Directory & "/sandbox_test_home";
      Shallow   : constant String := Base & "/shallow";
      Deep      : constant String := Base & "/shallow/subdir/deep";
      Cwd       : constant String := To_String (T.Temp_Home);
   begin
      Ada.Directories.Create_Path (Deep);

      Write_File
        (Prof_Path,
         "{""allowWrite"":[""" & Deep & """],"
         & """denyWrite"":[],""denyRead"":[]," & """allowRead"":[""" & Shallow
         & """]}");

      declare
         Args : constant LLM.Tools.Sandbox.String_Vectors.Vector :=
           LLM.Tools.Sandbox.Build_Bwrap_Args ("depth_sort", Cwd);
      begin
         Assert
           (not Args.Is_Empty, "Args should not be empty for depth sort test");
         Assert
           (Args.First_Element = "--ro-bind",
            "First arg should be --ro-bind (shallower path), got: "
            & Args.First_Element);
      end;
   end Test_Bbuild_Depth_Sorted;

   --  ── Path resolution tests ────────────────────────────────────────────

   procedure Test_Resolve_Dot_To_Cwd (T : in out Test) is
      Dir       : constant String := LLM.Tools.Sandbox.Profiles_Dir;
      Prof_Path : constant String := Dir & "/resolve_dot.json";
      Cwd       : constant String := To_String (T.Temp_Home);
   begin
      Write_File
        (Prof_Path,
         "{""allowWrite"":["".""],"
         & """denyWrite"":[],""denyRead"":[],""allowRead"":[]}");

      declare
         Args : constant LLM.Tools.Sandbox.String_Vectors.Vector :=
           LLM.Tools.Sandbox.Build_Bwrap_Args ("resolve_dot", Cwd);
      begin
         Assert
           (not Args.Is_Empty,
            "Args should not be empty when '.' resolves to existing Cwd");
         Assert
           (Args.Contains (Cwd),
            "Resolved path should equal Cwd, looking for: " & Cwd);
      end;
   end Test_Resolve_Dot_To_Cwd;

   procedure Test_Resolve_Dot_Slash (T : in out Test) is
      Dir       : constant String := LLM.Tools.Sandbox.Profiles_Dir;
      Prof_Path : constant String := Dir & "/resolve_dot_slash.json";
      Cwd       : constant String := To_String (T.Temp_Home);
   begin
      Write_File
        (Prof_Path,
         "{""allowWrite"":[""./.coyote""],"
         & """denyWrite"":[],""denyRead"":[],""allowRead"":[]}");

      declare
         Args : constant LLM.Tools.Sandbox.String_Vectors.Vector :=
           LLM.Tools.Sandbox.Build_Bwrap_Args ("resolve_dot_slash", Cwd);
      begin
         Assert
           (not Args.Is_Empty,
            "Args should not be empty when './.coyote' resolves"
            & " to existing dir");
         Assert
           (Args.Contains (Cwd & "/.coyote"),
            "Resolved path should be Cwd/.coyote, looking for: " & Cwd
            & "/.coyote");
      end;
   end Test_Resolve_Dot_Slash;

   procedure Test_Resolve_Bare_Relative (T : in out Test) is
      Dir       : constant String := LLM.Tools.Sandbox.Profiles_Dir;
      Prof_Path : constant String := Dir & "/resolve_bare_relative.json";
      Cwd       : constant String := To_String (T.Temp_Home);
      Target    : constant String := Cwd & "/relative-target";
   begin
      Ada.Directories.Create_Path (Target);
      Write_File
        (Prof_Path,
         "{""allowWrite"": [""relative-target""],"
         & """denyWrite"":[],""denyRead"":[],""allowRead"":[]}");

      declare
         Args : constant LLM.Tools.Sandbox.String_Vectors.Vector :=
           LLM.Tools.Sandbox.Build_Bwrap_Args ("resolve_bare_relative", Cwd);
      begin
         Assert
           (Args.Contains (Target),
            "Bare relative path should resolve against Cwd, looking for: "
            & Target);
      end;
   end Test_Resolve_Bare_Relative;

   procedure Test_Resolve_Parent (T : in out Test) is
      Dir       : constant String := LLM.Tools.Sandbox.Profiles_Dir;
      Prof_Path : constant String := Dir & "/resolve_parent.json";
      Cwd       : constant String := To_String (T.Temp_Home) & "/child";
      Parent    : constant String := To_String (T.Temp_Home);
   begin
      Ada.Directories.Create_Path (Cwd);
      Write_File
        (Prof_Path,
         "{""allowWrite"": [""..""],"
         & """denyWrite"":[],""denyRead"":[],""allowRead"":[]}");

      declare
         Args : constant LLM.Tools.Sandbox.String_Vectors.Vector :=
           LLM.Tools.Sandbox.Build_Bwrap_Args ("resolve_parent", Cwd);
      begin
         Assert
           (Args.Contains (Parent),
            "Parent path should resolve against Cwd, looking for: " & Parent);
      end;
   end Test_Resolve_Parent;

   procedure Test_Resolve_Parent_Slash (T : in out Test) is
      Dir       : constant String := LLM.Tools.Sandbox.Profiles_Dir;
      Prof_Path : constant String := Dir & "/resolve_parent_slash.json";
      Cwd       : constant String := To_String (T.Temp_Home) & "/child";
      Parent    : constant String := To_String (T.Temp_Home) & "/.coyote";
   begin
      Ada.Directories.Create_Path (Cwd);
      Write_File
        (Prof_Path,
         "{""allowWrite"": [""../.coyote""],"
         & """denyWrite"":[],""denyRead"":[],""allowRead"":[]}");

      declare
         Args : constant LLM.Tools.Sandbox.String_Vectors.Vector :=
           LLM.Tools.Sandbox.Build_Bwrap_Args ("resolve_parent_slash", Cwd);
      begin
         Assert
           (Args.Contains (Parent),
            "Parent-relative path should resolve to: " & Parent);
      end;
   end Test_Resolve_Parent_Slash;

   procedure Test_Resolve_Mixed (T : in out Test) is
      Dir       : constant String := LLM.Tools.Sandbox.Profiles_Dir;
      Prof_Path : constant String := Dir & "/resolve_mixed.json";
      Cwd       : constant String := To_String (T.Temp_Home) & "/child";
      Target    : constant String := To_String (T.Temp_Home) & "/mixed-target";
   begin
      Ada.Directories.Create_Path (Cwd);
      Ada.Directories.Create_Path (Target);
      Write_File
        (Prof_Path,
         "{""allowWrite"": [""./../mixed-target""],"
         & """denyWrite"":[],""denyRead"":[],""allowRead"":[]}");

      declare
         Args : constant LLM.Tools.Sandbox.String_Vectors.Vector :=
           LLM.Tools.Sandbox.Build_Bwrap_Args ("resolve_mixed", Cwd);
      begin
         Assert
           (Args.Contains (Target),
            "Mixed dot and parent path should normalize to: " & Target);
      end;
   end Test_Resolve_Mixed;

   procedure Test_Resolve_Home (T : in out Test) is
      Dir       : constant String := LLM.Tools.Sandbox.Profiles_Dir;
      Prof_Path : constant String := Dir & "/resolve_home.json";
      Home      : constant String := To_String (T.Temp_Home);
   begin
      Write_File
        (Prof_Path,
         "{""allowWrite"": [""~""],"
         & """denyWrite"":[],""denyRead"":[],""allowRead"":[]}");

      declare
         Args : constant LLM.Tools.Sandbox.String_Vectors.Vector :=
           LLM.Tools.Sandbox.Build_Bwrap_Args ("resolve_home", Home);
      begin
         Assert
           (Args.Contains (Home),
            "Bare tilde should resolve to $HOME, looking for: " & Home);
      end;
   end Test_Resolve_Home;

   procedure Test_Resolve_Home_Prefix (T : in out Test) is
      Dir       : constant String := LLM.Tools.Sandbox.Profiles_Dir;
      Prof_Path : constant String := Dir & "/resolve_home.json";
      Home      : constant String := To_String (T.Temp_Home);
   begin
      Write_File
        (Prof_Path,
         "{""allowWrite"":[""~/.coyote""],"
         & """denyWrite"":[],""denyRead"":[],""allowRead"":[]}");

      declare
         Args : constant LLM.Tools.Sandbox.String_Vectors.Vector :=
           LLM.Tools.Sandbox.Build_Bwrap_Args ("resolve_home", Home);
      begin
         Assert
           (not Args.Is_Empty,
            "Args should not be empty when '~/.coyote' resolves");
         Assert
           (Args.Contains (Home & "/.coyote"),
            "Resolved path should be $HOME/.coyote, looking for: " & Home
            & "/.coyote");
      end;
   end Test_Resolve_Home_Prefix;

   procedure Test_Resolve_Absolute_Untouched (T : in out Test) is
      Dir       : constant String := LLM.Tools.Sandbox.Profiles_Dir;
      Prof_Path : constant String := Dir & "/resolve_abs.json";
      Cwd       : constant String := To_String (T.Temp_Home);
   begin
      Write_File
        (Prof_Path,
         "{""allowWrite"":[""/dev/null""],"
         & """denyWrite"":[],""denyRead"":[],""allowRead"":[]}");

      declare
         Args : constant LLM.Tools.Sandbox.String_Vectors.Vector :=
           LLM.Tools.Sandbox.Build_Bwrap_Args ("resolve_abs", Cwd);
      begin
         Assert
           (not Args.Is_Empty,
            "Args should not be empty when absolute path /dev/null exists");
         Assert
           (Args.Contains ("/dev/null"),
            "Absolute path /dev/null should appear unchanged in args");
      end;
   end Test_Resolve_Absolute_Untouched;

   --  ── Shell + sandbox integration tests ────────────────────────────────

   procedure Test_Shell_Sandbox_Allow_Write (T : in out Test) is
      pragma Unreferenced (T);
      Dir        : constant String := LLM.Tools.Sandbox.Profiles_Dir;
      Prof_Path  : constant String := Dir & "/shell_allow_write.json";
      Result     : Unbounded_String;
      Media_Type : Unbounded_String;
      Is_Error   : Boolean;
   begin
      Write_File
        (Prof_Path,
         "{""allowWrite"":[""/tmp""],"
         & """denyWrite"":[],""denyRead"":[],""allowRead"":[]}");

      LLM.Tools.Shell.Execute
        (Args_Json       =>
           "{""command"":""mktemp -p /tmp sandbox_test_XXXXXX "
           & "&& echo write_ok""}",
         Result          => Result,
         Media_Type      => Media_Type,
         Is_Error        => Is_Error,
         Sandbox_Profile => "shell_allow_write");

      declare
         Output : constant String := To_String (Result);
      begin
         Assert
           (not Is_Error,
            "Shell command under allowWrite sandbox should succeed, "
            & "got error: " & Output);
         Assert
           (Contains (Output, "write_ok"),
            "Output should contain 'write_ok', got: " & Output);
      end;
   end Test_Shell_Sandbox_Allow_Write;

   procedure Test_Shell_Sandbox_Device_Grant (T : in out Test) is
      pragma Unreferenced (T);
      use LLM.Tools.Sandbox;
      Fixture    : constant String := "/dev/coyote-test-device";
      Has_Fixture : constant Boolean := Ada.Directories.Exists (Fixture);
      Device     : constant String :=
        (if Has_Fixture then Fixture else "/dev/null");
      Value      : Profile;
      Result     : Unbounded_String;
      Media_Type : Unbounded_String;
      Is_Error   : Boolean;
   begin
      --  The optional staged node is not among bwrap's default devices.
      if Has_Fixture then
         Save_Profile ("no-devices", Value);
         LLM.Tools.Shell.Execute
           (Args_Json => "{""command"":""test ! -e " & Fixture & """}",
            Result => Result,
            Media_Type => Media_Type,
            Is_Error => Is_Error,
            Sandbox_Profile => "no-devices");
         Assert
           (not Is_Error, "non-default node must be hidden without a grant: "
            & To_String (Result));
      end if;
      Value.Allow_Devices.Append (Device);
      Save_Profile ("devices", Value);
      LLM.Tools.Shell.Execute
        (Args_Json       => "{""command"":""test -c " & Device & " && "
           & "printf ok > " & Device & " && echo command_ran""}",
         Result          => Result,
         Media_Type      => Media_Type,
         Is_Error        => Is_Error,
         Sandbox_Profile => "devices");
      Assert
        (not Is_Error and then Contains (To_String (Result), "command_ran"),
         "an explicit device bind must leave the device usable: "
         & To_String (Result));

      Value.Allow_Devices.Append ("/dev/coyote-missing-device");
      Save_Profile ("devices", Value);
      LLM.Tools.Shell.Execute
        (Args_Json       => "{""command"":""echo command_ran""}",
         Result          => Result,
         Media_Type      => Media_Type,
         Is_Error        => Is_Error,
         Sandbox_Profile => "devices");
      Assert
        (Is_Error and then Contains (To_String (Result), "allowDevices")
         and then Contains (To_String (Result), "/dev/coyote-missing-device")
         and then not Contains (To_String (Result), "command_ran"),
         "missing grant must prevent launch and name the device: "
         & To_String (Result));
   end Test_Shell_Sandbox_Device_Grant;

   procedure Test_Shell_Sandbox_Deny_Read (T : in out Test) is
      pragma Unreferenced (T);
      Dir        : constant String := LLM.Tools.Sandbox.Profiles_Dir;
      Prof_Path  : constant String := Dir & "/shell_deny_read.json";
      Result     : Unbounded_String;
      Media_Type : Unbounded_String;
      Is_Error   : Boolean;
   begin
      Write_File
        (Prof_Path,
         "{""allowWrite"":[""/tmp""]," & """denyWrite"":[],"
         & """denyRead"":[""/etc""]," & """allowRead"":[""/""]}");

      LLM.Tools.Shell.Execute
        (Args_Json       =>
           "{""command"":""cat /etc/passwd 2>/dev/null; "
           & "if [ $? -ne 0 ]; then echo blocked; "
           & "else echo read_ok; fi""}",
         Result          => Result,
         Media_Type      => Media_Type,
         Is_Error        => Is_Error,
         Sandbox_Profile => "shell_deny_read");

      declare
         Output : constant String := To_String (Result);
      begin
         Assert
           (Contains (Output, "blocked"),
            "Attempt to read /etc under denyRead sandbox"
            & " should be blocked, got: " & Output);
      end;
   end Test_Shell_Sandbox_Deny_Read;

   procedure Test_Shell_Sandbox_Empty_Profile (T : in out Test) is
      pragma Unreferenced (T);
      Result     : Unbounded_String;
      Media_Type : Unbounded_String;
      Is_Error   : Boolean;
   begin
      LLM.Tools.Shell.Execute
        (Args_Json       => "{""command"":""echo no_sandbox""}",
         Result          => Result,
         Media_Type      => Media_Type,
         Is_Error        => Is_Error,
         Sandbox_Profile => "");

      Assert (not Is_Error, "Shell with no sandbox profile should succeed");
      Assert
        (Contains (To_String (Result), "no_sandbox"),
         "Output should contain 'no_sandbox'");
   end Test_Shell_Sandbox_Empty_Profile;

   procedure Test_Shell_Sandbox_Timeout (T : in out Test) is
      pragma Unreferenced (T);
      Dir        : constant String := LLM.Tools.Sandbox.Profiles_Dir;
      Prof_Path  : constant String := Dir & "/shell_timeout.json";
      Result     : Unbounded_String;
      Media_Type : Unbounded_String;
      Is_Error   : Boolean;
   begin
      Write_File
        (Prof_Path,
         "{""allowWrite"":[],""denyWrite"":[],"
         & """denyRead"":[],""allowRead"":[]}");

      LLM.Tools.Shell.Execute
        (Args_Json       => "{""command"":""sleep 10"",""timeout"":1}",
         Result          => Result,
         Media_Type      => Media_Type,
         Is_Error        => Is_Error,
         Sandbox_Profile => "shell_timeout");

      Assert
        (Is_Error, "sandboxed command exceeding timeout should set Is_Error");
      Assert
        (Contains (To_String (Result), "timed out after 1 seconds"),
         "sandboxed timeout result should contain timeout notice, got: "
         & To_String (Result));
   end Test_Shell_Sandbox_Timeout;

   procedure Test_Shell_Sandbox_Abort (T : in out Test) is
      pragma Unreferenced (T);
      Dir        : constant String := LLM.Tools.Sandbox.Profiles_Dir;
      Prof_Path  : constant String := Dir & "/shell_abort.json";
      Flag       : aliased LLM.Tools.Abort_Flag;
      Result     : Unbounded_String;
      Media_Type : Unbounded_String;
      Is_Error   : Boolean;
   begin
      Write_File
        (Prof_Path,
         "{""allowWrite"":[],""denyWrite"":[],"
         & """denyRead"":[],""allowRead"":[]}");

      declare
         task Executor;

         task body Executor is
         begin
            LLM.Tools.Shell.Execute
              (Args_Json       =>
                 "{""command"":""echo sandbox_abort && sleep 10"","
                 & """timeout"":30}",
               Result          => Result,
               Media_Type      => Media_Type,
               Is_Error        => Is_Error,
               Abort_Flg       => Flag'Access,
               Sandbox_Profile => "shell_abort");
         end Executor;
      begin
         delay 0.20;
         Flag.Set;

         declare
            use Ada.Real_Time;
            Deadline : constant Time := Clock + Milliseconds (2_000);
         begin
            loop
               exit when Executor'Terminated;
               exit when Clock >= Deadline;
               delay 0.01;
            end loop;
         end;

         Assert
           (Executor'Terminated,
            "sandboxed abort should terminate the shell process group");
      end;

      Assert (Is_Error, "sandboxed aborted command should set Is_Error");
      Assert
        (Contains (To_String (Result), "sandbox_abort"),
         "sandboxed abort should preserve output before termination, got: "
         & To_String (Result));
      Assert
        (Contains (To_String (Result), "command was aborted"),
         "sandboxed abort result should contain abort notice, got: "
         & To_String (Result));
   end Test_Shell_Sandbox_Abort;

   package Sandbox_Caller is new AUnit.Test_Caller (Sandbox_Tests.Test);

   function Suite return AUnit.Test_Suites.Access_Test_Suite is
      Result : constant AUnit.Test_Suites.Access_Test_Suite :=
        AUnit.Test_Suites.New_Suite;
   begin
      Result.Add_Test
        (Sandbox_Caller.Create
           ("Sandbox allowDevices validates profile syntax",
            Sandbox_Tests.Test_Device_Profile_Validation'Access));
      Result.Add_Test
        (Sandbox_Caller.Create
           ("Sandbox allowDevices validates sources and builds device binds",
            Sandbox_Tests.Test_Device_Bwrap_Args'Access));
      Result.Add_Test
        (Sandbox_Caller.Create
           ("Sandbox allowDevices works through the shell executor",
            Sandbox_Tests.Test_Shell_Sandbox_Device_Grant'Access));
      Result.Add_Test
        (Sandbox_Caller.Create
           ("Sandbox Profiles_Dir returns path",
            Sandbox_Tests.Test_Profiles_Dir_Returns_Path'Access));
      Result.Add_Test
        (Sandbox_Caller.Create
           ("Sandbox Available_Profiles empty when none exist",
            Sandbox_Tests.Test_Available_Profiles_Empty'Access));
      Result.Add_Test
        (Sandbox_Caller.Create
           ("Sandbox Available_Profiles finds profile",
            Sandbox_Tests.Test_Available_Profiles_Found'Access));
      Result.Add_Test
        (Sandbox_Caller.Create
           ("Sandbox Load_Profile returns object for valid profile",
            Sandbox_Tests.Test_Load_Profile_Found'Access));
      Result.Add_Test
        (Sandbox_Caller.Create
           ("Sandbox Load_Profile returns JSON_Null for missing profile",
            Sandbox_Tests.Test_Load_Profile_Not_Found'Access));
      Result.Add_Test
        (Sandbox_Caller.Create
           ("Sandbox Load_Profile returns JSON_Null for bad JSON",
            Sandbox_Tests.Test_Load_Profile_Bad_Json'Access));
      Result.Add_Test
        (Sandbox_Caller.Create
           ("Sandbox overlapping profile reads retain rules",
            Sandbox_Tests.Test_Load_Profile_Already_Open'Access));
      Result.Add_Test
        (Sandbox_Caller.Create
           ("Sandbox malformed profile blocks shell launch",
            Sandbox_Tests.Test_Shell_Rejects_Malformed_Profile'Access));
      Result.Add_Test
        (Sandbox_Caller.Create
           ("Sandbox Build_Bwrap_Args returns empty for empty profile",
            Sandbox_Tests.Test_Bbuild_Empty_Profile'Access));
      Result.Add_Test
        (Sandbox_Caller.Create
           ("Sandbox Build_Bwrap_Args returns empty for non-existent profile",
            Sandbox_Tests.Test_Bbuild_Non_Existent_Profile'Access));
      Result.Add_Test
        (Sandbox_Caller.Create
           ("Sandbox Build_Bwrap_Args allowWrite uses --bind",
            Sandbox_Tests.Test_Bbuild_Allow_Write'Access));
      Result.Add_Test
        (Sandbox_Caller.Create
           ("Sandbox Build_Bwrap_Args denyWrite uses --ro-bind",
            Sandbox_Tests.Test_Bbuild_Deny_Write'Access));
      Result.Add_Test
        (Sandbox_Caller.Create
           ("Sandbox Build_Bwrap_Args allowRead uses --ro-bind",
            Sandbox_Tests.Test_Bbuild_Allow_Read'Access));
      Result.Add_Test
        (Sandbox_Caller.Create
           ("Sandbox Build_Bwrap_Args denyRead uses --tmpfs",
            Sandbox_Tests.Test_Bbuild_Deny_Read'Access));
      Result.Add_Test
        (Sandbox_Caller.Create
           ("Sandbox Build_Bwrap_Args skips missing paths",
            Sandbox_Tests.Test_Bbuild_Missing_Path_Skipped'Access));
      Result.Add_Test
        (Sandbox_Caller.Create
           ("Sandbox Build_Bwrap_Args handles multiple rule types",
            Sandbox_Tests.Test_Bbuild_Multiple_Rule_Types'Access));
      Result.Add_Test
        (Sandbox_Caller.Create
           ("Sandbox Build_Bwrap_Args sorts by path depth",
            Sandbox_Tests.Test_Bbuild_Depth_Sorted'Access));
      Result.Add_Test
        (Sandbox_Caller.Create
           ("Sandbox resolves '.' to Cwd",
            Sandbox_Tests.Test_Resolve_Dot_To_Cwd'Access));
      Result.Add_Test
        (Sandbox_Caller.Create
           ("Sandbox resolves './...' relative to Cwd",
            Sandbox_Tests.Test_Resolve_Dot_Slash'Access));
      Result.Add_Test
        (Sandbox_Caller.Create
           ("Sandbox resolves bare relative paths against Cwd",
            Sandbox_Tests.Test_Resolve_Bare_Relative'Access));
      Result.Add_Test
        (Sandbox_Caller.Create
           ("Sandbox resolves '..' against Cwd",
            Sandbox_Tests.Test_Resolve_Parent'Access));
      Result.Add_Test
        (Sandbox_Caller.Create
           ("Sandbox resolves '../...' against Cwd",
            Sandbox_Tests.Test_Resolve_Parent_Slash'Access));
      Result.Add_Test
        (Sandbox_Caller.Create
           ("Sandbox normalizes mixed dot and parent paths",
            Sandbox_Tests.Test_Resolve_Mixed'Access));
      Result.Add_Test
        (Sandbox_Caller.Create
           ("Sandbox resolves '~' to $HOME",
            Sandbox_Tests.Test_Resolve_Home'Access));
      Result.Add_Test
        (Sandbox_Caller.Create
           ("Sandbox resolves '~/' prefix to $HOME",
            Sandbox_Tests.Test_Resolve_Home_Prefix'Access));
      Result.Add_Test
        (Sandbox_Caller.Create
           ("Sandbox passes absolute paths through unchanged",
            Sandbox_Tests.Test_Resolve_Absolute_Untouched'Access));
      Result.Add_Test
        (Sandbox_Caller.Create
           ("Sandbox shell allowWrite succeeds",
            Sandbox_Tests.Test_Shell_Sandbox_Allow_Write'Access));
      Result.Add_Test
        (Sandbox_Caller.Create
           ("Sandbox shell denyRead blocks access",
            Sandbox_Tests.Test_Shell_Sandbox_Deny_Read'Access));
      Result.Add_Test
        (Sandbox_Caller.Create
           ("Sandbox shell empty profile runs unsandboxed",
            Sandbox_Tests.Test_Shell_Sandbox_Empty_Profile'Access));
      Result.Add_Test
        (Sandbox_Caller.Create
           ("Sandbox shell timeout terminates the process group",
            Sandbox_Tests.Test_Shell_Sandbox_Timeout'Access));
      Result.Add_Test
        (Sandbox_Caller.Create
           ("Sandbox shell abort terminates the process group",
            Sandbox_Tests.Test_Shell_Sandbox_Abort'Access));

      return Result;
   end Suite;

end Sandbox_Tests;
