with AUnit.Assertions;
with Ada.Containers;
with Ada.Directories;
with Ada.Environment_Variables;
with Ada.Exceptions;
with Ada.Streams;
with Ada.Streams.Stream_IO;
with Ada.Strings.Fixed;
with AUnit.Test_Caller;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Text_IO;
with Coyote_Canvas.Composite;
with Coyote_Canvas.Document;
with Coyote_Canvas.Revisions.Recovery;
with Coyote_Canvas.Store.Workspaces;
with Coyote_Canvas.Tiles;
with Coyote_Session_Transactions;
with Coyote_Utils;
with GNATCOLL.Coders.Base64;
with GNATCOLL.JSON;
with GNAT.OS_Lib;
with Interfaces.C;
with LLM.Session_Store;
with LLM.Tool_Capture;
with LLM.Types;
with LLM.User_Images;
with LLM.Compaction;
with Session_Fixture;
with Session_Lister;

package body LLM_Session_Store_Tests is

   use AUnit.Assertions;
   use type Ada.Containers.Count_Type;
   use type GNATCOLL.JSON.JSON_Value_Type;
   use type LLM.Types.Content_Block_Kind;
   use type LLM.Types.Role;
   use type LLM.Types.Stop_Reason;
   use type LLM.Types.Tool_Result_Status;

   function Getpid return Integer;
   pragma Import (C, Getpid, "getpid");

   function PID_Image return String is
      Image : constant String := Integer'Image (Getpid);
   begin
      return Image (Image'First + 1 .. Image'Last);
   end PID_Image;

   Test_Root  : constant String := "/tmp/llm_session_test_" & PID_Image;
   Source_Cwd : constant String := "/tmp/llm_session_store_source";
   Target_Cwd : constant String := "/tmp/llm_session_store_target";

   procedure Restore_Env (Name : String; Was_Set : Boolean; Value : String) is
   begin
      if Was_Set then
         Ada.Environment_Variables.Set (Name, Value);
      else
         Ada.Environment_Variables.Clear (Name);
      end if;
   end Restore_Env;

   procedure Cleanup_Test_Root is
   begin
      if Ada.Directories.Exists (Test_Root) then
         Ada.Directories.Delete_Tree (Test_Root);
      end if;
   exception
      when others =>
         null;
   end Cleanup_Test_Root;

   procedure Prepare_Test_Home is
   begin
      Cleanup_Test_Root;
      Ada.Directories.Create_Path (Test_Root & "/.coyote");
      Ada.Environment_Variables.Set ("HOME", Test_Root);
   end Prepare_Test_Home;

   function Contains (Text : String; Pattern : String) return Boolean is
   begin
      return Ada.Strings.Fixed.Index (Text, Pattern) > 0;
   end Contains;

   function Read_First_Line (Path : String) return String is
      File : Ada.Text_IO.File_Type;
   begin
      Ada.Text_IO.Open (File, Ada.Text_IO.In_File, Path);
      declare
         Line : constant String := Ada.Text_IO.Get_Line (File);
      begin
         Ada.Text_IO.Close (File);
         return Line;
      end;
   exception
      when others =>
         if Ada.Text_IO.Is_Open (File) then
            Ada.Text_IO.Close (File);
         end if;
         raise;
   end Read_First_Line;

   function Read_File (Path : String) return String is
      File    : Ada.Text_IO.File_Type;
      Content : Unbounded_String;
   begin
      Ada.Text_IO.Open (File, Ada.Text_IO.In_File, Path);
      while not Ada.Text_IO.End_Of_File (File) loop
         Append (Content, Ada.Text_IO.Get_Line (File));
         Append (Content, ASCII.LF);
      end loop;
      Ada.Text_IO.Close (File);
      return To_String (Content);
   exception
      when others =>
         if Ada.Text_IO.Is_Open (File) then
            Ada.Text_IO.Close (File);
         end if;
         raise;
   end Read_File;

   function Get_String_Field
     (Value : GNATCOLL.JSON.JSON_Value; Field : String) return String
   is
   begin
      if Value.Kind = GNATCOLL.JSON.JSON_Object_Type
        and then Value.Has_Field (Field)
        and then Value.Get (Field).Kind = GNATCOLL.JSON.JSON_String_Type
      then
         return Value.Get (Field).Get;
      end if;
      return "";
   end Get_String_Field;

   function Get_Integer_Field
     (Value : GNATCOLL.JSON.JSON_Value; Field : String) return Long_Integer
   is
   begin
      if Value.Kind = GNATCOLL.JSON.JSON_Object_Type
        and then Value.Has_Field (Field)
        and then Value.Get (Field).Kind = GNATCOLL.JSON.JSON_Int_Type
      then
         return Value.Get (Field).Get;
      end if;
      return 0;
   end Get_Integer_Field;

   procedure Append_Raw_Line (Path : String; Line : String) is
      File : Ada.Text_IO.File_Type;
   begin
      Ada.Text_IO.Open (File, Ada.Text_IO.Append_File, Path);
      Ada.Text_IO.Put_Line (File, Line);
      Ada.Text_IO.Close (File);
   exception
      when others =>
         if Ada.Text_IO.Is_Open (File) then
            Ada.Text_IO.Close (File);
         end if;
         raise;
   end Append_Raw_Line;

   function Text_Block_JSON (Text : String) return GNATCOLL.JSON.JSON_Value is
      Block : constant GNATCOLL.JSON.JSON_Value := GNATCOLL.JSON.Create_Object;
   begin
      Block.Set_Field ("type", "text");
      Block.Set_Field ("text", Text);
      return Block;
   end Text_Block_JSON;

   function User_Message_JSON (Text : String) return String is
      Msg : constant GNATCOLL.JSON.JSON_Value := GNATCOLL.JSON.Create_Object;
      Content : GNATCOLL.JSON.JSON_Array          := GNATCOLL.JSON.Empty_Array;
   begin
      GNATCOLL.JSON.Append (Content, Text_Block_JSON (Text));
      Msg.Set_Field ("role", "user");
      Msg.Set_Field ("content", Content);
      Msg.Set_Field ("timestamp", Integer (1));
      return GNATCOLL.JSON.Write (Msg);
   end User_Message_JSON;

   function Compaction_Record_JSON
     (Summary          : String;
      First_Kept_Index : Natural;
      Tokens_Before    : Natural)
      return String
   is
      Record_Value : constant GNATCOLL.JSON.JSON_Value :=
        GNATCOLL.JSON.Create_Object;
      Details      : constant GNATCOLL.JSON.JSON_Value :=
        GNATCOLL.JSON.Create_Object;
   begin
      Details.Set_Field ("readFiles", GNATCOLL.JSON.Empty_Array);
      Details.Set_Field ("modifiedFiles", GNATCOLL.JSON.Empty_Array);

      Record_Value.Set_Field ("type", "compaction");
      Record_Value.Set_Field ("summary", Summary);
      Record_Value.Set_Field
        ("firstKeptMessageIndex", Integer (First_Kept_Index));
      Record_Value.Set_Field ("tokensBefore", Integer (Tokens_Before));
      Record_Value.Set_Field ("details", Details);

      return GNATCOLL.JSON.Write (Record_Value);
   end Compaction_Record_JSON;

   function Find_Compaction_Record
     (Path : String) return GNATCOLL.JSON.JSON_Value
   is
      File : Ada.Text_IO.File_Type;
   begin
      Ada.Text_IO.Open (File, Ada.Text_IO.In_File, Path);

      while not Ada.Text_IO.End_Of_File (File) loop
         declare
            Line   : constant String := Ada.Text_IO.Get_Line (File);
            Parsed : constant GNATCOLL.JSON.Read_Result :=
              GNATCOLL.JSON.Read (Line);
         begin
            if Parsed.Success
              and then Get_String_Field (Parsed.Value, "type") = "compaction"
            then
               Ada.Text_IO.Close (File);
               return Parsed.Value;
            end if;
         end;
      end loop;

      Ada.Text_IO.Close (File);
      return GNATCOLL.JSON.JSON_Null;
   exception
      when others =>
         if Ada.Text_IO.Is_Open (File) then
            Ada.Text_IO.Close (File);
         end if;
         raise;
   end Find_Compaction_Record;

   function Message_Text (Msg : LLM.Types.Message) return String is
   begin
      for Block of Msg.Content loop
         if Block.Kind = LLM.Types.Text_Block then
            return To_String (Block.Text);
         end if;
      end loop;

      return "";
   end Message_Text;

   function Make_Compaction_Summary_Message
     (Text : String) return LLM.Types.Message
   is
      Content : LLM.Types.Content_Block_Vectors.Vector;
   begin
      Content.Append
        ((Kind => LLM.Types.Text_Block,
          Text => To_Unbounded_String (Text)));

      return
        (Role      => LLM.Types.Compaction_Summary,
         Content   => Content,
         Tok_Usage =>
           (others => <>),
         Stop      => LLM.Types.Unknown_Stop,
         Timestamp => Null_Unbounded_String);
   end Make_Compaction_Summary_Message;

   function Make_User_Message (Text : String) return LLM.Types.Message is
      Content : LLM.Types.Content_Block_Vectors.Vector;
   begin
      Content.Append
        ((Kind => LLM.Types.Text_Block,
          Text => To_Unbounded_String (Text)));

      return
        (Role      => LLM.Types.User,
         Content   => Content,
         Tok_Usage =>
           (others => <>),
         Stop      => LLM.Types.Unknown_Stop,
         Timestamp => Null_Unbounded_String);
   end Make_User_Message;

   function Make_Assistant_Text (Text : String) return LLM.Types.Message is
      Content : LLM.Types.Content_Block_Vectors.Vector;
   begin
      Content.Append
        ((Kind => LLM.Types.Text_Block,
          Text => To_Unbounded_String (Text)));

      return
        (Role      => LLM.Types.Assistant,
         Content   => Content,
         Tok_Usage =>
           (Input       => 11,
            Output      => 7,
            Cache_Read     => 3,
            Cache_Read_Known => True,
            Cache_Write    => 2,
            Thinking       => 0,
            Context_Tokens => 16),
         Stop      => LLM.Types.Stop,
         Timestamp => Null_Unbounded_String);
   end Make_Assistant_Text;

   function Make_Assistant_With_Usage
     (Text  : String;
      Stop  : LLM.Types.Stop_Reason;
      Usage : LLM.Types.Usage)
      return LLM.Types.Message
   is
      Content : LLM.Types.Content_Block_Vectors.Vector;
   begin
      Content.Append
        ((Kind => LLM.Types.Text_Block,
          Text => To_Unbounded_String (Text)));

      return
        (Role      => LLM.Types.Assistant,
         Content   => Content,
         Tok_Usage => Usage,
         Stop      => Stop,
         Timestamp => Null_Unbounded_String);
   end Make_Assistant_With_Usage;

   function Make_Assistant_Tool_Call return LLM.Types.Message is
      Content : LLM.Types.Content_Block_Vectors.Vector;
   begin
      Content.Append
        ((Kind           => LLM.Types.Tool_Call_Block,
          Tool_Call_Id   => To_Unbounded_String ("call-1"),
          Tool_Name      => To_Unbounded_String ("read"),
          Arguments_Json => To_Unbounded_String ("{""path"":""demo.adb""}")));

      return
        (Role      => LLM.Types.Assistant,
         Content   => Content,
         Tok_Usage =>
           (Input       => 20,
            Output      => 5,
            Cache_Read     => 0,
            Cache_Read_Known => False,
            Cache_Write    => 0,
            Thinking       => 0,
            Context_Tokens => 20),
         Stop      => LLM.Types.Tool_Use,
         Timestamp => Null_Unbounded_String);
   end Make_Assistant_Tool_Call;

   function Make_Assistant_Thinking_Text return LLM.Types.Message is
      Content : LLM.Types.Content_Block_Vectors.Vector;
   begin
      Content.Append
        ((Kind            => LLM.Types.Thinking_Block,
          Thinking        => To_Unbounded_String ("trace this"),
          Signature       => To_Unbounded_String ("sig-abc"),
          Origin_Provider => To_Unbounded_String ("openrouter"),
          Origin_Model    => To_Unbounded_String ("test-model")));
      Content.Append
        ((Kind => LLM.Types.Text_Block,
         Text  => To_Unbounded_String ("Final answer")));

      return
        (Role      => LLM.Types.Assistant,
         Content   => Content,
         Tok_Usage =>
           (Input       => 6,
            Output      => 4,
            Cache_Read     => 1,
            Cache_Read_Known => True,
            Cache_Write    => 0,
            Thinking       => 0,
            Context_Tokens => 7),
         Stop      => LLM.Types.Stop,
         Timestamp => Null_Unbounded_String);
   end Make_Assistant_Thinking_Text;

   function Make_Tool_Result return LLM.Types.Message is
      Content : LLM.Types.Content_Block_Vectors.Vector;
   begin
      Content.Append
        ((Kind        => LLM.Types.Tool_Result_Block,
          Result_Id   => To_Unbounded_String ("call-1"),
          Result_Text => To_Unbounded_String ("file contents"),
          Media_Type  => Null_Unbounded_String,
          Is_Error    => False,
          Status      => LLM.Types.Result_Success,
          Capture     => (others => <>)));

      return
        (Role      => LLM.Types.Tool_Result,
         Content   => Content,
         Tok_Usage =>
           (others => <>),
         Stop      => LLM.Types.Unknown_Stop,
         Timestamp => Null_Unbounded_String);
   end Make_Tool_Result;

   procedure Test_New_UUID_Format (T : in out Test) is
      pragma Unreferenced (T);

      UUID : constant String := LLM.Session_Store.New_UUID;
   begin
      Assert (UUID'Length = 36, "UUID should be 36 chars long");
      Assert (UUID (UUID'First + 8) = '-', "UUID hyphen at position 9");
      Assert (UUID (UUID'First + 13) = '-', "UUID hyphen at position 14");
      Assert (UUID (UUID'First + 18) = '-', "UUID hyphen at position 19");
      Assert (UUID (UUID'First + 23) = '-', "UUID hyphen at position 24");
      Assert (UUID (UUID'First + 14) = '4', "UUID version nibble should be 4");
      Assert
        (UUID (UUID'First + 19) in '8' | '9' | 'a' | 'b',
         "UUID variant nibble should be RFC 4122 variant 1");

      for I in UUID'Range loop
         if I not in
             UUID'First + 8
             | UUID'First + 13
             | UUID'First + 18
             | UUID'First + 23
         then
            Assert
              (UUID (I) in '0' .. '9' | 'a' .. 'f',
               "UUID should contain only lowercase hex digits");
         end if;
      end loop;
   end Test_New_UUID_Format;

   procedure Test_New_UUID_Unique (T : in out Test) is
      pragma Unreferenced (T);

      Left  : constant String := LLM.Session_Store.New_UUID;
      Right : constant String := LLM.Session_Store.New_UUID;
   begin
      Assert (Left /= Right, "Two UUIDv4 values should differ");
   end Test_New_UUID_Unique;

   procedure Test_Create_Session_Header (T : in out Test) is
      pragma Unreferenced (T);

      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
   begin
      Prepare_Test_Home;
      declare
         Session_Id : constant String                      :=
           LLM.Session_Store.Create_Session (Source_Cwd);
         Path       : constant String                      :=
           LLM.Session_Store.Session_File_Path (Session_Id);
         Header     : constant String := Read_First_Line (Path);
         Parsed     : constant GNATCOLL.JSON.Read_Result   :=
           GNATCOLL.JSON.Read (Header);
         Info       : constant Session_Lister.Session_Info :=
           Session_Lister.Parse_Session_File (Path);
      begin
         Assert (Ada.Directories.Exists (Path), "Session file should exist");
         Assert (Parsed.Success, "Header line should be valid JSON");
         Assert
           (To_String (Info.UUID) = Session_Id,
            "Parse_Session_File should recover the new UUID");
         Assert
           (Get_Integer_Field (Parsed.Value, "version") = 3,
            "Header version should be 3");
         Assert
           (Get_String_Field (Parsed.Value, "id") = Session_Id,
            "Header id should match the returned UUID");
         Assert
           (Get_Integer_Field (Parsed.Value, "createdAt") > 0,
            "Header createdAt should be a Unix-millisecond integer");
         Assert
           (Get_String_Field (Parsed.Value, "workDir") = Source_Cwd,
            "Header workDir should match the requested Cwd");
      end;

      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Root;
   exception
      when others =>
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Root;
         raise;
   end Test_Create_Session_Header;

   procedure Test_User_Round_Trip (T : in out Test) is
      pragma Unreferenced (T);

      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
   begin
      Prepare_Test_Home;
      declare
         Session_Id : constant String :=
           LLM.Session_Store.Create_Session (Source_Cwd);
         Messages   : LLM.Types.Message_Vectors.Vector;
      begin
         LLM.Session_Store.Append_Message
           (Session_Id, Make_User_Message ("Hello from native store"));
         Messages := LLM.Session_Store.Load_Messages (Session_Id);

         Assert (Messages.Length = 1, "One user message should load back");
         Assert
           (Messages.Element (0).Role = LLM.Types.User,
            "Loaded role should be User");
         Assert
           (Messages.Element (0).Content.Length = 1,
            "Loaded user message should contain one block");
         Assert
           (Messages.Element (0).Content.Element (0).Kind
            = LLM.Types.Text_Block,
            "Loaded user block should be Text_Block");
         Assert
           (To_String (Messages.Element (0).Content.Element (0).Text)
            = "Hello from native store",
            "Loaded user text should round-trip");
      end;

      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Root;
   exception
      when others =>
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Root;
         raise;
   end Test_User_Round_Trip;

   procedure Test_Assistant_Tool_Call (T : in out Test) is
      pragma Unreferenced (T);

      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
   begin
      Prepare_Test_Home;
      declare
         Session_Id : constant String :=
           LLM.Session_Store.Create_Session (Source_Cwd);
         Messages   : LLM.Types.Message_Vectors.Vector;
      begin
         LLM.Session_Store.Append_Message
           (Session_Id, Make_Assistant_Tool_Call);
         Messages := LLM.Session_Store.Load_Messages (Session_Id);

         Assert (Messages.Length = 1, "One assistant message should load");
         Assert
           (Messages.Element (0).Role = LLM.Types.Assistant,
            "Loaded role should be Assistant");
         Assert
           (Messages.Element (0).Content.Length = 1,
            "Assistant tool-call message should have one block");
         Assert
           (Messages.Element (0).Content.Element (0).Kind
            = LLM.Types.Tool_Call_Block,
            "Assistant block should be Tool_Call_Block");
         Assert
           (To_String (Messages.Element (0).Content.Element (0).Tool_Call_Id)
            = "call-1",
            "Tool call id should round-trip");
         Assert
           (To_String (Messages.Element (0).Content.Element (0).Tool_Name)
            = "read",
            "Tool call name should round-trip");
         Assert
           (Contains
              (To_String
                 (Messages.Element (0).Content.Element (0).Arguments_Json),
               "demo.adb"),
            "Tool call arguments should round-trip as JSON text");
      end;

      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Root;
   exception
      when others =>
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Root;
         raise;
   end Test_Assistant_Tool_Call;

   procedure Test_Assistant_Thinking_Text_Round_Trip (T : in out Test) is
      pragma Unreferenced (T);

      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
   begin
      Prepare_Test_Home;
      declare
         Session_Id : constant String :=
           LLM.Session_Store.Create_Session (Source_Cwd);
         Messages   : LLM.Types.Message_Vectors.Vector;
      begin
         LLM.Session_Store.Append_Message
           (Session_Id, Make_Assistant_Thinking_Text);
         Messages := LLM.Session_Store.Load_Messages (Session_Id);

         Assert (Messages.Length = 1, "One assistant message should load");
         Assert
           (Messages.Element (0).Role = LLM.Types.Assistant,
            "Loaded role should be Assistant");
         Assert
           (Messages.Element (0).Content.Length = 2,
            "Assistant message should preserve both content blocks");
         Assert
           (Messages.Element (0).Content.Element (0).Kind
            = LLM.Types.Thinking_Block,
            "First block should round-trip as Thinking_Block");
         Assert
           (To_String (Messages.Element (0).Content.Element (0).Thinking)
            = "trace this",
            "Thinking block text should round-trip");
         Assert
           (To_String (Messages.Element (0).Content.Element (0).Signature)
            = "sig-abc",
            "Thinking block signature should round-trip");
         Assert
           (To_String
              (Messages.Element (0).Content.Element (0).Origin_Provider)
            = "openrouter",
            "Thinking block provider provenance should round-trip");
         Assert
           (To_String (Messages.Element (0).Content.Element (0).Origin_Model)
            = "test-model",
            "Thinking block model provenance should round-trip");
         Assert
           (Messages.Element (0).Content.Element (1).Kind
            = LLM.Types.Text_Block,
            "Second block should round-trip as Text_Block");
         Assert
           (To_String (Messages.Element (0).Content.Element (1).Text)
            = "Final answer",
            "Text block should round-trip after the thinking block");
      end;

      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Root;
   exception
      when others =>
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Root;
         raise;
   end Test_Assistant_Thinking_Text_Round_Trip;

   procedure Test_Legacy_Model_Change_Infers_Thinking_Origin (T : in out Test)
   is
      pragma Unreferenced (T);

      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
   begin
      Prepare_Test_Home;
      declare
         Session_Id : constant String :=
           LLM.Session_Store.Create_Session (Source_Cwd);
         Path       : constant String :=
           LLM.Session_Store.Session_File_Path (Session_Id);
         Messages   : LLM.Types.Message_Vectors.Vector;
      begin
         Append_Raw_Line
           (Path,
            "{""type"":""model_change"",""provider"":""openrouter"","
            & """modelId"":""x-ai/grok-4.6""}");
         Append_Raw_Line
           (Path,
            "{""role"":""assistant"",""content"":[{"
            & """type"":""thinking"",""thinking"":""legacy"","
            & """signature"":""legacy-ciphertext""}],"
            & """usage"":{},""stopReason"":""stop""}");

         Messages := LLM.Session_Store.Load_Messages (Session_Id);

         Assert (Messages.Length = 1, "legacy assistant should load");
         Assert
           (To_String
              (Messages.Element (0).Content.Element (0).Origin_Provider)
            = "openrouter",
            "preceding model_change should infer legacy provider provenance");
         Assert
           (To_String (Messages.Element (0).Content.Element (0).Origin_Model)
            = "x-ai/grok-4.6",
            "preceding model_change should infer legacy model provenance");
      end;

      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Root;
   exception
      when others =>
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Root;
         raise;
   end Test_Legacy_Model_Change_Infers_Thinking_Origin;

   procedure Test_Tool_Result_Round_Trip (T : in out Test) is
      pragma Unreferenced (T);

      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
   begin
      Prepare_Test_Home;
      declare
         Session_Id : constant String :=
           LLM.Session_Store.Create_Session (Source_Cwd);
         Messages   : LLM.Types.Message_Vectors.Vector;
      begin
         LLM.Session_Store.Append_Message (Session_Id, Make_Tool_Result);
         Messages := LLM.Session_Store.Load_Messages (Session_Id);

         Assert (Messages.Length = 1, "One tool result message should load");
         Assert
           (Messages.Element (0).Role = LLM.Types.Tool_Result,
            "Loaded role should be Tool_Result");
         Assert
           (Messages.Element (0).Content.Length = 1,
            "Tool result message should have one block");
         Assert
           (Messages.Element (0).Content.Element (0).Kind
            = LLM.Types.Tool_Result_Block,
            "Loaded block should be Tool_Result_Block");
         Assert
           (To_String (Messages.Element (0).Content.Element (0).Result_Id)
            = "call-1",
            "Tool result id should round-trip");
         Assert
           (To_String (Messages.Element (0).Content.Element (0).Result_Text)
            = "file contents",
            "Tool result text should round-trip");
         Assert
           (not Messages.Element (0).Content.Element (0).Is_Error,
            "Tool result error flag should round-trip");
         Assert
           (Messages.Element (0).Content.Element (0).Status
            = LLM.Types.Result_Success,
            "Tool result terminal status should round-trip");
      end;

      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Root;
   exception
      when others =>
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Root;
         raise;
   end Test_Tool_Result_Round_Trip;

   procedure Test_Fork_Session_Native_Source (T : in out Test) is
      pragma Unreferenced (T);

      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
   begin
      Prepare_Test_Home;
      declare
         Source_Id : constant String :=
           LLM.Session_Store.Create_Session (Source_Cwd);
         Legacy : Ada.Text_IO.File_Type;
      begin
         Ada.Text_IO.Open (Legacy, Ada.Text_IO.Out_File,
                           LLM.Session_Store.Session_File_Path (Source_Id));
         Ada.Text_IO.Put_Line (Legacy, "{""version"":1,""id"":""" & Source_Id &
           """,""createdAt"":1000,""workDir"":""" & Source_Cwd & """}");
         Ada.Text_IO.Close (Legacy);
         LLM.Session_Store.Append_Message
           (Source_Id, Make_User_Message ("Hello"));
         LLM.Session_Store.Append_Message
           (Source_Id, Make_Assistant_Text ("World"));
         LLM.Session_Store.Append_Message
           (Source_Id, Make_User_Message ("Foo"));
         LLM.Session_Store.Append_Message
           (Source_Id, Make_Assistant_Text ("Bar"));

         declare
            Fork_Id  : constant String                           :=
              Session_Lister.Fork_Session (Source_Id, 1, Target_Cwd);
            Path     : constant String                           :=
              LLM.Session_Store.Session_File_Path (Fork_Id);
            Content  : constant String := Read_File (Path);
            Messages : constant LLM.Types.Message_Vectors.Vector :=
              LLM.Session_Store.Load_Messages (Fork_Id);
         begin
            Assert (Fork_Id'Length > 0, "Fork_Session should succeed");
            Assert
              (Contains (Content, """role"":""session_info"""),
               "Native fork output should include a role=session_info line");
            Assert
              (Messages.Length = 2,
               "Fork after one complete turn should keep exactly"
               & " two messages");
            Assert
              (To_String (Messages.Element (0).Content.Element (0).Text)
               = "Hello",
               "Fork should retain the first user message");
            Assert
              (To_String (Messages.Element (1).Content.Element (0).Text)
               = "World",
               "Fork should retain the first assistant message");
         end;
      end;

      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Root;
   exception
      when others =>
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Root;
         raise;
   end Test_Fork_Session_Native_Source;

   procedure Test_Load_Legacy_Pi_Envelope_Lines (T : in out Test) is
      pragma Unreferenced (T);

      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
      Cwd_Slug     : constant String  := "--legacy-envelope-test--";
   begin
      Prepare_Test_Home;
      declare
         Session_Id : constant String :=
           Session_Fixture.Create_Native_Session
             (Home     => Test_Root,
              Cwd_Slug => Cwd_Slug,
              Name     => "legacy-envelope");
         Messages   : LLM.Types.Message_Vectors.Vector;
      begin
         Session_Fixture.Append_Legacy_User_Message
           (Home     => Test_Root,
            Cwd_Slug => Cwd_Slug,
            UUID     => Session_Id,
            Text     => "Legacy one");
         Session_Fixture.Append_Legacy_User_Message
           (Home     => Test_Root,
            Cwd_Slug => Cwd_Slug,
            UUID     => Session_Id,
            Text     => "Legacy two");
         Session_Fixture.Append_User_Message
           (Home     => Test_Root,
            Cwd_Slug => Cwd_Slug,
            UUID     => Session_Id,
            Text     => "Native three");

         Messages := LLM.Session_Store.Load_Messages (Session_Id);

         Assert (Messages.Length = 3, "Three user messages should load");
         Assert
           (Messages.Element (0).Role = LLM.Types.User,
            "First loaded role should be User");
         Assert
           (Messages.Element (1).Role = LLM.Types.User,
            "Second loaded role should be User");
         Assert
           (Messages.Element (2).Role = LLM.Types.User,
            "Third loaded role should be User");
         Assert
           (To_String (Messages.Element (0).Content.Element (0).Text)
            = "Legacy one",
            "First legacy envelope text should load");
         Assert
           (To_String (Messages.Element (1).Content.Element (0).Text)
            = "Legacy two",
            "Second legacy envelope text should load");
         Assert
           (To_String (Messages.Element (2).Content.Element (0).Text)
            = "Native three",
            "Native user line should load after legacy lines");
      end;

      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Root;
   exception
      when others =>
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Root;
         raise;
   end Test_Load_Legacy_Pi_Envelope_Lines;

   procedure Test_Load_Skips_Malformed_Lines (T : in out Test) is
      pragma Unreferenced (T);

      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
      Cwd_Slug     : constant String  := "--malformed-lines-test--";
   begin
      Prepare_Test_Home;
      declare
         Session_Id : constant String :=
           Session_Fixture.Create_Native_Session
             (Home     => Test_Root,
              Cwd_Slug => Cwd_Slug,
              Name     => "malformed-lines");
         Path       : constant String :=
           Session_Fixture.Session_File_Path (Test_Root, Cwd_Slug, Session_Id);
         Messages   : LLM.Types.Message_Vectors.Vector;
         File       : Ada.Text_IO.File_Type;
      begin
         Session_Fixture.Append_User_Message
           (Home     => Test_Root,
            Cwd_Slug => Cwd_Slug,
            UUID     => Session_Id,
            Text     => "Before bad json");

         Ada.Text_IO.Open (File, Ada.Text_IO.Append_File, Path);
         Ada.Text_IO.Put_Line (File, "not json");
         Ada.Text_IO.Close (File);

         Session_Fixture.Append_User_Message
           (Home     => Test_Root,
            Cwd_Slug => Cwd_Slug,
            UUID     => Session_Id,
            Text     => "After bad json");

         Messages := LLM.Session_Store.Load_Messages (Session_Id);

         Assert
           (Messages.Length = 2,
            "Malformed JSON lines should be skipped by Load_Messages");
         Assert
           (To_String (Messages.Element (0).Content.Element (0).Text)
            = "Before bad json",
            "First valid message should survive malformed input");
         Assert
           (To_String (Messages.Element (1).Content.Element (0).Text)
            = "After bad json",
            "Second valid message should survive malformed input");
      exception
         when others =>
            if Ada.Text_IO.Is_Open (File) then
               Ada.Text_IO.Close (File);
            end if;
            raise;
      end;

      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Root;
   exception
      when others =>
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Root;
         raise;
   end Test_Load_Skips_Malformed_Lines;

   procedure Test_Assistant_Usage_And_Stop_Reason_Persist (T : in out Test) is
      pragma Unreferenced (T);

      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
   begin
      Prepare_Test_Home;
      declare
         Session_Id : constant String :=
           LLM.Session_Store.Create_Session (Source_Cwd);
         Messages   : LLM.Types.Message_Vectors.Vector;
      begin
         LLM.Session_Store.Append_Message
           (Session_Id, Make_Assistant_With_Usage
              (Text  => "Usage persists",
               Stop  => LLM.Types.Stop,
               Usage =>
                 (Input            => 31,
                  Output           => 17,
                  Cache_Read       => 5,
                  Cache_Read_Known => True,
                  Cache_Write      => 2,
                  Thinking         => 0,
                  Context_Tokens   => 36)));

         Messages := LLM.Session_Store.Load_Messages (Session_Id);

         Assert (Messages.Length = 1, "One assistant message should load");
         Assert
           (Messages.Element (0).Role = LLM.Types.Assistant,
            "Loaded role should be Assistant");
         Assert
           (Messages.Element (0).Stop = LLM.Types.Stop,
            "Stop reason should persist as stop");
         Assert
           (Messages.Element (0).Tok_Usage.Output > 0,
            "Assistant output-token usage should persist");
         Assert
           (Messages.Element (0).Tok_Usage.Context_Tokens = 36,
            "Assistant context-token usage should persist");
         Assert
           (Messages.Element (0).Tok_Usage.Cache_Read_Known,
            "A persisted cache-read-known flag should round-trip");
      end;

      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Root;
   exception
      when others =>
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Root;
         raise;
   end Test_Assistant_Usage_And_Stop_Reason_Persist;

   procedure Test_Cache_Read_Known_Persist_And_Legacy_Inference
     (T : in out Test)
   is
      pragma Unreferenced (T);

      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
   begin
      Prepare_Test_Home;
      declare
         Session_Id : constant String :=
           LLM.Session_Store.Create_Session (Source_Cwd);
         Path       : constant String :=
           LLM.Session_Store.Session_File_Path (Session_Id);
         Messages   : LLM.Types.Message_Vectors.Vector;
         File       : Ada.Text_IO.File_Type;
      begin
         LLM.Session_Store.Append_Message
           (Session_Id, Make_Assistant_With_Usage
              (Text  => "explicit false",
               Stop  => LLM.Types.Stop,
               Usage =>
                 (Input            => 1,
                  Output           => 1,
                  Cache_Read       => 9,
                  Cache_Read_Known => False,
                  Cache_Write      => 0,
                  Thinking         => 0,
                  Context_Tokens   => 2)));
         LLM.Session_Store.Append_Message
           (Session_Id, Make_Assistant_With_Usage
              (Text  => "explicit true zero",
               Stop  => LLM.Types.Stop,
               Usage =>
                 (Input            => 1,
                  Output           => 1,
                  Cache_Read       => 0,
                  Cache_Read_Known => True,
                  Cache_Write      => 0,
                  Thinking         => 0,
                  Context_Tokens   => 2)));

         --  Legacy records carry no cacheReadKnown flag.  A positive count is
         --  provably known; a legacy zero is indistinguishable from absent
         --  and must remain unknown.
         Ada.Text_IO.Open (File, Ada.Text_IO.Append_File, Path);
         Ada.Text_IO.Put_Line
           (File,
            "{""role"":""assistant"",""content"":[{""type"":""text"""
            & ",""text"":""legacy positive""}],""usage"":{""input"":1"
            & ",""output"":1,""cacheRead"":4,""cacheWrite"":0}"
            & ",""stopReason"":""stop""}");
         Ada.Text_IO.Put_Line
           (File,
            "{""role"":""assistant"",""content"":[{""type"":""text"""
            & ",""text"":""legacy zero""}],""usage"":{""input"":1"
            & ",""output"":1,""cacheRead"":0,""cacheWrite"":0}"
            & ",""stopReason"":""stop""}");
         Ada.Text_IO.Put_Line
           (File, "{""role"":""assistant"",""usage"":{""cacheReadKnown"":true},"
            & """stopReason"":""stop""}");
         Ada.Text_IO.Put_Line
           (File, "{""role"":""assistant"",""usage"":{""cacheRead"":-1,"
            & """cacheReadKnown"":true},""stopReason"":""stop""}");
         Ada.Text_IO.Put_Line
           (File, "{""role"":""assistant"",""usage"":{""cacheRead"":5,"
            & """cacheReadKnown"":""true""},""stopReason"":""stop""}");
         Ada.Text_IO.Close (File);

         Messages := LLM.Session_Store.Load_Messages (Session_Id);
         Assert
           (Messages.Length = 7, "Seven assistant records should load");
         Assert
           (Messages.Element (0).Tok_Usage.Cache_Read = 9
            and then not Messages.Element (0).Tok_Usage.Cache_Read_Known,
            "An explicit false flag must override a positive legacy count");
         Assert
           (Messages.Element (1).Tok_Usage.Cache_Read = 0
            and then Messages.Element (1).Tok_Usage.Cache_Read_Known,
            "An explicit true flag must preserve a known zero");
         Assert
           (Messages.Element (2).Tok_Usage.Cache_Read = 4
            and then Messages.Element (2).Tok_Usage.Cache_Read_Known,
            "Legacy positive cacheRead should infer a known count");
         Assert
           (Messages.Element (3).Tok_Usage.Cache_Read = 0
            and then not Messages.Element (3).Tok_Usage.Cache_Read_Known,
            "Legacy zero cacheRead must not infer a known count");
         for I in 4 .. 6 loop
            Assert
              (not Messages.Element (I).Tok_Usage.Cache_Read_Known,
               "Missing or invalid cache telemetry must not become known");
         end loop;
         Assert
           (Contains (Read_File (Path), """cacheReadKnown"":false"),
            "New assistant JSON should persist cacheReadKnown as a boolean");
         Assert
           (Contains (Read_File (Path), """cacheReadKnown"":true"),
            "New assistant JSON should persist a true cacheReadKnown");
      exception
         when others =>
            if Ada.Text_IO.Is_Open (File) then
               Ada.Text_IO.Close (File);
            end if;
            raise;
      end;

      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Root;
   exception
      when others =>
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Root;
         raise;
   end Test_Cache_Read_Known_Persist_And_Legacy_Inference;

   procedure Test_New_Assistant_JSON_Omits_Legacy_Format_Metadata
     (T : in out Test)
   is
      pragma Unreferenced (T);

      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String :=
        Ada.Environment_Variables.Value ("HOME", "");
   begin
      Prepare_Test_Home;
      declare
         Session_Id : constant String :=
           LLM.Session_Store.Create_Session (Source_Cwd);
         Path       : constant String :=
           LLM.Session_Store.Session_File_Path (Session_Id);
      begin
         LLM.Session_Store.Append_Message
           (Session_Id, Make_Assistant_Text ("New assistant response"));
         declare
            Content : constant String := Read_File (Path);
         begin
            Assert
              (not Contains (Content, """format"""),
               "New assistant JSON must not contain a format field");
            Assert
              (not Contains (Content, """formatVersion"""),
               "New assistant JSON must not contain a formatVersion field");
         end;
      end;

      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Root;
   exception
      when others =>
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Root;
         raise;
   end Test_New_Assistant_JSON_Omits_Legacy_Format_Metadata;

   procedure Test_Unknown_Format_Metadata_Ignored (T : in out Test) is
      pragma Unreferenced (T);

      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String :=
        Ada.Environment_Variables.Value ("HOME", "");
      Loaded       : LLM.Types.Message_Vectors.Vector;
   begin
      Prepare_Test_Home;
      declare
         Session_Id : constant String :=
           LLM.Session_Store.Create_Session (Source_Cwd);
         Path       : constant String :=
           LLM.Session_Store.Session_File_Path (Session_Id);
         File       : Ada.Text_IO.File_Type;
      begin
         Ada.Text_IO.Open (File, Ada.Text_IO.Append_File, Path);
         Ada.Text_IO.Put_Line
           (File,
            "{""role"":""assistant"",""format"":""coyote-stream"""
            & ",""formatVersion"":99,""content"":[{""type"":""text"""
            & ",""text"":""legacy-csm""}],""usage"":{}"
            & ",""stopReason"":""stop""}");
         Ada.Text_IO.Put_Line
           (File,
            "{""role"":""assistant"",""format"":""future"",""content"""
            & ":[{""type"":""text"",""text"":""future""}]"
            & ",""usage"":{},""stopReason"":""stop""}");
         Ada.Text_IO.Close (File);
         Loaded := LLM.Session_Store.Load_Messages (Session_Id);
         Assert
           (Loaded.Length = 2,
            "unknown metadata records should remain readable");
         Assert
           (Loaded.Element (0).Content.Element (0).Text = "legacy-csm",
            "legacy format field must be ignored and content loaded");
         Assert
           (Loaded.Element (1).Content.Element (0).Text = "future",
            "unknown format field must be ignored and content loaded");
      end;
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Root;
   exception
      when others =>
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Root;
         raise;
   end Test_Unknown_Format_Metadata_Ignored;

   procedure Test_Append_Compaction_Writes_Entry (T : in out Test) is
      pragma Unreferenced (T);

      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
   begin
      Prepare_Test_Home;
      declare
         Session_Id : constant String :=
           LLM.Session_Store.Create_Session (Source_Cwd);
         Path       : constant String :=
           LLM.Session_Store.Session_File_Path (Session_Id);
      begin
         LLM.Session_Store.Append_Message
           (Session_Id, Make_User_Message ("Before one"));
         LLM.Session_Store.Append_Message
           (Session_Id, Make_User_Message ("Before two"));
         LLM.Session_Store.Append_Compaction
           (Session_Id       => Session_Id,
            Summary          => "## Goal" & ASCII.LF & "- Keep working",
            First_Kept_Index => 1,
            Tokens_Before    => 123);

         declare
            Record_Value : constant GNATCOLL.JSON.JSON_Value :=
              Find_Compaction_Record (Path);
         begin
            Assert
              (Record_Value.Kind = GNATCOLL.JSON.JSON_Object_Type,
               "A compaction record should be written to the JSONL file");
            Assert
              (Get_String_Field (Record_Value, "type") = "compaction",
               "The appended record should have type=compaction");
            Assert
              (Get_Integer_Field (Record_Value, "firstKeptMessageIndex") = 1,
               "firstKeptMessageIndex should be persisted");
            Assert
              (Get_Integer_Field (Record_Value, "tokensBefore") = 123,
               "tokensBefore should be persisted");
         end;
      end;

      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Root;
   exception
      when others =>
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Root;
         raise;
   end Test_Append_Compaction_Writes_Entry;

   procedure Test_Compaction_Summary_Not_Persisted (T : in out Test) is
      pragma Unreferenced (T);

      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
   begin
      Prepare_Test_Home;
      declare
         Session_Id    : constant String :=
           LLM.Session_Store.Create_Session (Source_Cwd);
         Raised        : Boolean         := False;
         Error_Message : Unbounded_String;
      begin
         begin
            LLM.Session_Store.Append_Message
              (Session_Id,
               Make_Compaction_Summary_Message ("already summarized"));
         exception
            when Error : LLM.Session_Store.Session_Error =>
               Raised        := True;
               Error_Message :=
                 To_Unbounded_String
                   (Ada.Exceptions.Exception_Message (Error));
         end;

         Assert
           (Raised,
            "Compaction_Summary messages should not be persisted directly");
         Assert
           (Contains
              (To_String (Error_Message), "must not be persisted directly"),
            "The raised Session_Error should explain the guard");
      end;

      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Root;
   exception
      when others =>
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Root;
         raise;
   end Test_Compaction_Summary_Not_Persisted;

   procedure Test_Load_With_Compaction_Entry (T : in out Test) is
      pragma Unreferenced (T);

      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
      Cwd_Slug     : constant String  := "--compaction-load-test--";
   begin
      Prepare_Test_Home;
      declare
         Session_Id : constant String :=
           Session_Fixture.Create_Native_Session
             (Home => Test_Root, Cwd_Slug => Cwd_Slug, Name => "");
         Path       : constant String :=
           Session_Fixture.Session_File_Path (Test_Root, Cwd_Slug, Session_Id);
         Messages   : LLM.Types.Message_Vectors.Vector;
      begin
         Append_Raw_Line (Path, User_Message_JSON ("First before"));
         Append_Raw_Line (Path, User_Message_JSON ("Second before"));
         Append_Raw_Line
           (Path,
            Compaction_Record_JSON
              (Summary          => "## Goal" & ASCII.LF & "Keep context",
               First_Kept_Index => 1,
               Tokens_Before    => 88));
         Append_Raw_Line (Path, User_Message_JSON ("After compaction"));

         Messages := LLM.Session_Store.Load_Messages (Session_Id);

         Assert
           (Messages.Length = 3,
            "Compaction load should return summary plus kept messages");
         Assert
           (Messages.Element (0).Role = LLM.Types.Compaction_Summary,
            "The first loaded message should be a synthetic summary");
         Assert
           (Contains (Message_Text (Messages.Element (0)), "Keep context"),
            "The summary text should be loaded into the synthetic message");
         Assert
           (Message_Text (Messages.Element (1)) = "Second before",
            "The second pre-compaction message should be retained");
         Assert
           (Message_Text (Messages.Element (2)) = "After compaction",
            "Messages after compaction should remain in order");
      end;

      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Root;
   exception
      when others =>
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Root;
         raise;
   end Test_Load_With_Compaction_Entry;

   procedure Test_Load_Without_Compaction_Unchanged (T : in out Test) is
      pragma Unreferenced (T);

      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
   begin
      Prepare_Test_Home;
      declare
         Session_Id : constant String :=
           LLM.Session_Store.Create_Session (Source_Cwd);
         Messages   : LLM.Types.Message_Vectors.Vector;
      begin
         LLM.Session_Store.Append_Message
           (Session_Id, Make_User_Message ("Alpha"));
         LLM.Session_Store.Append_Message
           (Session_Id, Make_Assistant_Text ("Beta"));
         LLM.Session_Store.Append_Message
           (Session_Id, Make_User_Message ("Gamma"));

         Messages := LLM.Session_Store.Load_Messages (Session_Id);

         Assert
           (Messages.Length = 3,
            "Sessions without compaction should load every message");
         Assert
           (Messages.Element (0).Role = LLM.Types.User,
            "First role should remain User");
         Assert
           (Messages.Element (1).Role = LLM.Types.Assistant,
            "Second role should remain Assistant");
         Assert
           (Messages.Element (2).Role = LLM.Types.User,
            "Third role should remain User");
         Assert
           (Message_Text (Messages.Element (0)) = "Alpha",
            "First message text should remain unchanged");
         Assert
           (Message_Text (Messages.Element (1)) = "Beta",
            "Second message text should remain unchanged");
         Assert
           (Message_Text (Messages.Element (2)) = "Gamma",
            "Third message text should remain unchanged");
      end;

      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Root;
   exception
      when others =>
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Root;
         raise;
   end Test_Load_Without_Compaction_Unchanged;

   procedure Test_Append_Then_Load_Round_Trip (T : in out Test) is
      pragma Unreferenced (T);

      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
   begin
      Prepare_Test_Home;
      declare
         Session_Id : constant String :=
           LLM.Session_Store.Create_Session (Source_Cwd);
         Messages   : LLM.Types.Message_Vectors.Vector;
      begin
         LLM.Session_Store.Append_Message
           (Session_Id, Make_User_Message ("Zero"));
         LLM.Session_Store.Append_Message
           (Session_Id, Make_User_Message ("One"));
         LLM.Session_Store.Append_Message
           (Session_Id, Make_User_Message ("Two"));
         LLM.Session_Store.Append_Message
           (Session_Id, Make_User_Message ("Three"));
         LLM.Session_Store.Append_Compaction
           (Session_Id       => Session_Id,
            Summary          => "## Progress" & ASCII.LF & "- checkpoint",
            First_Kept_Index => 2,
            Tokens_Before    => 200);
         LLM.Session_Store.Append_Message
           (Session_Id, Make_User_Message ("Four"));

         Messages := LLM.Session_Store.Load_Messages (Session_Id);

         Assert
           (Messages.Length = 4,
            "Round-trip load should return summary, kept messages, and post"
            & "-compaction messages");
         Assert
           (Messages.Element (0).Role = LLM.Types.Compaction_Summary,
            "Round-trip load should synthesize a compaction summary message");
         Assert
           (Contains (Message_Text (Messages.Element (0)), "checkpoint"),
            "The synthetic summary should contain the stored summary text");
         Assert
           (Message_Text (Messages.Element (1)) = "Two",
            "First kept message should be the third original message");
         Assert
           (Message_Text (Messages.Element (2)) = "Three",
            "Second kept message should be the fourth original message");
         Assert
           (Message_Text (Messages.Element (3)) = "Four",
            "Post-compaction messages should load after kept messages");
      end;

      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Root;
   exception
      when others =>
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Root;
         raise;
   end Test_Append_Then_Load_Round_Trip;

   procedure Test_Session_Work_Dir (T : in out Test) is
      pragma Unreferenced (T);

      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
   begin
      Prepare_Test_Home;

      --  Case 1: happy path — Session_Work_Dir returns the Cwd written by
      --  Create_Session.
      declare
         Session_Id : constant String :=
           LLM.Session_Store.Create_Session (Source_Cwd);
      begin
         Assert
           (LLM.Session_Store.Session_Work_Dir (Session_Id) = Source_Cwd,
            "Session_Work_Dir should return the Cwd passed to Create_Session");
      end;

      --  Case 2: unknown UUID — Session_Work_Dir returns "".
      Assert
        (LLM.Session_Store.Session_Work_Dir ("no-such-uuid") = "",
         "Session_Work_Dir should return empty string for an unknown UUID");

      --  Case 3: header present but missing workDir field — returns "".
      declare
         Session_Id : constant String :=
           LLM.Session_Store.Create_Session (Source_Cwd);
         Path       : constant String :=
           LLM.Session_Store.Session_File_Path (Session_Id);
         File       : Ada.Text_IO.File_Type;
      begin
         --  Overwrite the session file with a header that has no workDir.
         Ada.Text_IO.Create (File, Ada.Text_IO.Out_File, Path);
         Ada.Text_IO.Put_Line
           (File,
            "{""version"":1,""id"":""" & Session_Id & ""","
            & """createdAt"":1000000}");
         Ada.Text_IO.Close (File);

         Assert
           (LLM.Session_Store.Session_Work_Dir (Session_Id) = "",
            "Session_Work_Dir should return empty string when header has no "
            & "workDir field");
      end;

      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Root;
   exception
      when others =>
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Root;
         raise;
   end Test_Session_Work_Dir;

   procedure Test_Session_Created_At (T : in out Test) is
      pragma Unreferenced (T);
      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
   begin
      Prepare_Test_Home;
      declare
         Session_Id : constant String :=
           LLM.Session_Store.Create_Session (Source_Cwd);
         Created_At : constant String :=
           LLM.Session_Store.Session_Created_At (Session_Id);
      begin
         Assert
           (Created_At'Length = 19,
            "created-at accessor returns second-precision timestamp");
         Assert
           (Created_At (Created_At'First + 4) = '-',
            "created-at timestamp has year separator");
         Assert
           (Created_At (Created_At'First + 7) = '-',
            "created-at timestamp has month separator");
         Assert
           (Created_At (Created_At'First + 10) = ' ',
            "created-at timestamp separates date and time");
         Assert
           (Created_At (Created_At'First + 13) = ':',
            "created-at timestamp has hour separator");
         Assert
           (Created_At (Created_At'First + 16) = ':',
            "created-at timestamp has minute separator");
      end;
      Assert
        (LLM.Session_Store.Session_Created_At ("no-such-uuid") = "",
         "created-at accessor returns empty for unknown UUID");
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Root;
   exception
      when others =>
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Root;
         raise;
   end Test_Session_Created_At;

   procedure Test_Large_Tool_Result_Round_Trip (T : in out Test) is
      --  Regression test for a secondary-stack overflow in Write_Raw_Line.
      --  Before the fix, Append_Message raised Storage_Error (SIGSEGV) when
      --  the tool-result text was large enough that the temporary produced by
      --  "Line & ASCII.LF" overflowed the secondary stack alongside the
      --  String result of Message_To_Json.  512 KB is comfortably above any
      --  typical secondary-stack limit and well within heap limits.
      pragma Unreferenced (T);

      Large_Size   : constant := 512 * 1_024;  --  512 KB
      Large_Text   : constant String (1 .. Large_Size) := (others => 'x');
      Content      : LLM.Types.Content_Block_Vectors.Vector;
      Home_Was_Set : constant Boolean                  :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String                   :=
        Ada.Environment_Variables.Value ("HOME", "");
   begin
      Prepare_Test_Home;

      Content.Append
        ((Kind        => LLM.Types.Tool_Result_Block,
          Result_Id   => To_Unbounded_String ("call-large"),
          Result_Text => To_Unbounded_String (Large_Text),
          Media_Type  => Null_Unbounded_String,
          Is_Error    => False,
          Status      => LLM.Types.Result_Success,
          Capture     => (others => <>)));

      declare
         Msg : constant LLM.Types.Message :=
           (Role      => LLM.Types.Tool_Result,
            Content   => Content,
            Tok_Usage =>
              (others => <>),
            Stop      => LLM.Types.Unknown_Stop,
            Timestamp => Null_Unbounded_String);

         Session_Id : constant String :=
           LLM.Session_Store.Create_Session (Source_Cwd);
         Messages   : LLM.Types.Message_Vectors.Vector;
      begin
         --  This must not raise Storage_Error or any other exception.
         LLM.Session_Store.Append_Message (Session_Id, Msg);

         Messages := LLM.Session_Store.Load_Messages (Session_Id);

         Assert
           (Messages.Length = 1,
            "Large tool result: one message should round-trip");
         Assert
           (Messages.Element (0).Role = LLM.Types.Tool_Result,
            "Large tool result: role should round-trip");
         Assert
           (To_String (Messages.Element (0).Content.Element (0).Result_Text)
            = Large_Text,
            "Large tool result: full text should round-trip without "
            & "truncation or corruption");
      end;

      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Root;
   exception
      when others =>
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Root;
         raise;
   end Test_Large_Tool_Result_Round_Trip;

   procedure Test_Assistant_Tool_Call_Invalid_Args (T : in out Test) is
      pragma Unreferenced (T);

      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
   begin
      Prepare_Test_Home;
      declare
         Session_Id : constant String :=
           LLM.Session_Store.Create_Session (Source_Cwd);

         --  Tool call with invalid JSON arguments (unterminated string).
         --  The LLM sometimes generates malformed JSON arguments; the
         --  session store must persist them gracefully rather than crash.
         Content : LLM.Types.Content_Block_Vectors.Vector;
         Msg     : LLM.Types.Message;
         Loaded  : LLM.Types.Message_Vectors.Vector;
      begin
         --  Create an assistant message with invalid Args_Json
         Content.Append
           ((Kind           => LLM.Types.Tool_Call_Block,
             Tool_Call_Id   => To_Unbounded_String ("call-bad-args"),
             Tool_Name      => To_Unbounded_String ("shell"),
             Arguments_Json =>
               To_Unbounded_String ("{""command"":""echo 'unterminated)")));

         Msg :=
           (Role      => LLM.Types.Assistant,
            Content   => Content,
            Tok_Usage =>
              (others => <>),
            Stop      => LLM.Types.Tool_Use,
            Timestamp => Null_Unbounded_String);

         --  Persisting a message with invalid Arguments_Json must not
         --  raise Session_Error.
         LLM.Session_Store.Append_Message (Session_Id, Msg);

         --  Loading it back should recover the id, name, and raw args.
         Loaded := LLM.Session_Store.Load_Messages (Session_Id);

         Assert
           (Loaded.Length = 1,
            "One assistant message should load after invalid-args round-trip");
         Assert
           (Loaded.Element (0).Role = LLM.Types.Assistant,
            "Loaded role should be Assistant");
         Assert
           (Loaded.Element (0).Content.Length = 1,
            "Message should have one content block");
         Assert
           (Loaded.Element (0).Content.Element (0).Kind
            = LLM.Types.Tool_Call_Block,
            "Block should be Tool_Call_Block");
         Assert
           (To_String (Loaded.Element (0).Content.Element (0).Tool_Call_Id)
            = "call-bad-args",
            "Tool call id should round-trip with invalid args");
         Assert
           (To_String (Loaded.Element (0).Content.Element (0).Tool_Name)
            = "shell",
            "Tool call name should round-trip with invalid args");
         Assert
           (Contains
              (To_String
                 (Loaded.Element (0).Content.Element (0).Arguments_Json),
               "unterminated"),
            "Invalid arguments JSON should round-trip as raw text");
      end;

      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Root;
   exception
      when others =>
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Root;
         raise;
   end Test_Assistant_Tool_Call_Invalid_Args;

   --  ── Sandbox header field ─────────────────────────────────────────────

   procedure Test_Sandbox_Profile_Written_To_Header (T : in out Test) is
      pragma Unreferenced (T);

      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
      Sbx_Was_Set  : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_SANDBOX_PROFILE");
      Old_Sbx      : constant String  :=
        Ada.Environment_Variables.Value ("COYOTE_SANDBOX_PROFILE", "");
   begin
      Prepare_Test_Home;
      Ada.Environment_Variables.Set ("COYOTE_SANDBOX_PROFILE", "restricted");

      declare
         Session_Id : constant String                    :=
           LLM.Session_Store.Create_Session (Source_Cwd);
         Path       : constant String                    :=
           LLM.Session_Store.Session_File_Path (Session_Id);
         Header     : constant String := Read_First_Line (Path);
         Parsed     : constant GNATCOLL.JSON.Read_Result :=
           GNATCOLL.JSON.Read (Header);
      begin
         Assert (Parsed.Success, "Header should be valid JSON");
         Assert
           (Get_String_Field (Parsed.Value, "sandboxProfile") = "restricted",
            "sandboxProfile field should be ""restricted"" when "
            & "COYOTE_SANDBOX_PROFILE is set, got: "
            & Get_String_Field (Parsed.Value, "sandboxProfile"));
      end;

      Restore_Env ("COYOTE_SANDBOX_PROFILE", Sbx_Was_Set, Old_Sbx);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Root;
   exception
      when others =>
         Restore_Env ("COYOTE_SANDBOX_PROFILE", Sbx_Was_Set, Old_Sbx);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Root;
         raise;
   end Test_Sandbox_Profile_Written_To_Header;

   procedure Test_Sandbox_No_Profile_No_Header_Field (T : in out Test) is
      pragma Unreferenced (T);

      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
      Sbx_Was_Set  : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_SANDBOX_PROFILE");
      Old_Sbx      : constant String  :=
        Ada.Environment_Variables.Value ("COYOTE_SANDBOX_PROFILE", "");
   begin
      Prepare_Test_Home;
      Ada.Environment_Variables.Clear ("COYOTE_SANDBOX_PROFILE");

      declare
         Session_Id : constant String                    :=
           LLM.Session_Store.Create_Session (Source_Cwd);
         Path       : constant String                    :=
           LLM.Session_Store.Session_File_Path (Session_Id);
         Header     : constant String := Read_First_Line (Path);
         Parsed     : constant GNATCOLL.JSON.Read_Result :=
           GNATCOLL.JSON.Read (Header);
      begin
         Assert (Parsed.Success, "Header should be valid JSON");
         Assert
           (not Parsed.Value.Has_Field ("sandboxProfile"),
            "sandboxProfile field should be absent when "
            & "COYOTE_SANDBOX_PROFILE is unset");
      end;

      Restore_Env ("COYOTE_SANDBOX_PROFILE", Sbx_Was_Set, Old_Sbx);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Root;
   exception
      when others =>
         Restore_Env ("COYOTE_SANDBOX_PROFILE", Sbx_Was_Set, Old_Sbx);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Root;
         raise;
   end Test_Sandbox_No_Profile_No_Header_Field;

   procedure Test_Sandbox_Profile_Read_From_Header (T : in out Test) is
      pragma Unreferenced (T);

      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home     : constant String  :=
        Ada.Environment_Variables.Value ("HOME", "");
      Sbx_Was_Set  : constant Boolean :=
        Ada.Environment_Variables.Exists ("COYOTE_SANDBOX_PROFILE");
      Old_Sbx      : constant String  :=
        Ada.Environment_Variables.Value ("COYOTE_SANDBOX_PROFILE", "");
   begin
      Prepare_Test_Home;
      Ada.Environment_Variables.Set ("COYOTE_SANDBOX_PROFILE", "restricted");

      declare
         Session_Id : constant String :=
           LLM.Session_Store.Create_Session (Source_Cwd);
      begin
         Assert
           (LLM.Session_Store.Session_Sandbox_Profile (Session_Id)
            = "restricted",
            "Session_Sandbox_Profile should read the header profile");

         Ada.Environment_Variables.Clear ("COYOTE_SANDBOX_PROFILE");
         Assert
           (LLM.Session_Store.Session_Sandbox_Profile (Session_Id)
            = "restricted",
            "Session_Sandbox_Profile should not depend on the environment");
      end;

      Restore_Env ("COYOTE_SANDBOX_PROFILE", Sbx_Was_Set, Old_Sbx);
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Root;
   exception
      when others =>
         Restore_Env ("COYOTE_SANDBOX_PROFILE", Sbx_Was_Set, Old_Sbx);
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Root;
         raise;
   end Test_Sandbox_Profile_Read_From_Header;

   procedure Test_Shared_Session_Writer (T : in out Test) is
      pragma Unreferenced (T);
      package Tx renames Coyote_Session_Transactions;
      package Canvas renames Coyote_Canvas.Store;
      package Rev renames Coyote_Canvas.Revisions;
      use type Tx.Result;
      use type Canvas.Result;
      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home : constant String := Ada.Environment_Variables.Value ("HOME", "");
   begin
      Prepare_Test_Home;
      declare
         Id : constant String := LLM.Session_Store.Create_Session (Source_Cwd);
         Other : constant String := LLM.Session_Store.Create_Session (Source_Cwd);
         Path : constant String := LLM.Session_Store.Session_File_Path (Id);
         Parent : constant String := Ada.Directories.Containing_Directory (Path);
         Stamped : constant String := Parent & "/2000-01-01T00-00-00_"
           & Id & ".jsonl";
         W : Rev.Workspace;
         Assets : Canvas.Workspaces.Raster_Set;
         Guard : Tx.Guard;
         Locked : Tx.Result;
         Status : Canvas.Result;
         Before : Unbounded_String;
         Manifest : Unbounded_String;
         Rejected : Boolean := False;
      begin
         Ada.Directories.Rename (Path, Stamped);
         LLM.Session_Store.Append_Message (Id, Make_User_Message ("first"));
         LLM.Session_Store.Append_Message (Id, Make_Assistant_Text ("answer"));
         Before := To_Unbounded_String (Read_File (Stamped));
         Rev.New_Drawing (W, 10, 10);
         Tx.Try_Lock (Parent, Id, Guard, Locked);
         Assert (Locked = Tx.Acquired, "claim shared transaction guard");
         Canvas.Workspaces.Save (Parent, Id, W, Assets, Status);
         Assert (Status = Canvas.Busy, "Canvas commit observes JSONL guard");
         Canvas.Read (Parent, Id, Manifest, Status);
         Assert (Status = Canvas.Missing, "contending Canvas publishes nothing");
         LLM.Session_Store.Append_Message (Other, Make_User_Message ("other"));
         Assert (LLM.Session_Store.Load_Messages (Other).Length = 1,
                 "guard is scoped to one session");
         begin
            LLM.Session_Store.Append_Model_Change (Id, "test", "busy");
         exception
            when E : LLM.Session_Store.Session_Error =>
               Rejected := Contains (Ada.Exceptions.Exception_Message (E),
                                     "writer is busy");
         end;
         Assert (Rejected and then Read_File (Stamped) = To_String (Before),
                 "timestamped session refuses a competing JSONL mutation");
         Assert (Session_Lister.Fork_Session (Id, 1, Target_Cwd) = "",
                 "fork does not read a source with an active writer");
         Tx.Unlock (Guard);
         Canvas.Workspaces.Save (Parent, Id, W, Assets, Status);
         Assert (Status = Canvas.Ok, "Canvas can save after the guard is released");
         LLM.Session_Store.Append_Model_Change (Id, "test", "released");
         Assert (Contains (Read_File (Stamped), "released"),
                 "JSONL mutation can resume after Canvas save");
         LLM.Session_Store.Delete_Session (Id, Empty_Only => True);
         Assert (Ada.Directories.Exists (Stamped), "cleanup leaves Canvas session");
         LLM.Session_Store.Delete_Session (Other, Empty_Only => True);
         Assert (LLM.Session_Store.Session_File_Path (Other)'Length > 0,
                 "cleanup rechecks nonempty log under the guard");
         declare
            Fork_Id : constant String :=
              Session_Lister.Fork_Session (Id, 1, Target_Cwd);
         begin
            Assert (Fork_Id'Length > 0, "fork can resume after contention");
            Assert (LLM.Session_Store.Load_Messages (Fork_Id).Length = 2,
                    "published fork keeps its complete selected turn");
            Assert (not Ada.Directories.Exists
                      (Session_Lister.Sessions_Dir (Target_Cwd) & "/"
                       & Fork_Id & ".canvas"),
                    "a text-only fork never copies unsent Canvas drawings");
         end;
      end;
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Root;
   exception
      when others =>
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Root;
         raise;
   end Test_Shared_Session_Writer;

   procedure Test_Canvas_Fork_And_Delete (T : in out Test) is
      pragma Unreferenced (T);
      use Ada.Directories;
      use Ada.Streams;
      use type Interfaces.C.int;
      use type GNAT.OS_Lib.File_Descriptor;
      use type Interfaces.Unsigned_32;
      use type Coyote_Canvas.Tiles.Result;
      use type Coyote_Canvas.Tiles.Byte;
      package Store renames Coyote_Canvas.Store;
      package Disk renames Store.Workspaces;
      package Rev renames Coyote_Canvas.Revisions;
      package Composite renames Coyote_Canvas.Composite;
      package Recovery renames Rev.Recovery;
      use type Store.Result;
      use type Coyote_Canvas.Document.Rectangle;
      Home_Was_Set : constant Boolean := Ada.Environment_Variables.Exists ("HOME");
      Old_Home : constant String := Ada.Environment_Variables.Value ("HOME", "");
   begin
      Prepare_Test_Home;
      declare
         Id : constant String := LLM.Session_Store.Create_Session (Source_Cwd);
         Path : constant String := LLM.Session_Store.Session_File_Path (Id);
         Parent : constant String := Containing_Directory (Path);
         Sidecar : constant String := Parent & "/" & Id & ".canvas";
         Fork_Parent : constant String := Session_Lister.Sessions_Dir (Target_Cwd);
         W, Forked : Rev.Workspace;
         Assets, Fork_Assets : Disk.Raster_Set;
         Fork_Tiles : Disk.Tile_Set;
         Source_Image, Result_Image : Composite.Image;
         Ink : Rev.Samples.Vector;
         First : Rev.Revision_Id;
         Tile_FD : GNAT.OS_Lib.File_Descriptor := GNAT.OS_Lib.Invalid_FD;
         Tile_Digest : Store.Tile_Digest;
         Tile_Path : Unbounded_String;
         Tile_Bytes : Ada.Streams.Stream_Element_Array (1 .. 20);
         Tile_Buffer : Coyote_Canvas.Tiles.Tile_Buffer (1 .. 4);
         Tile_Status : Coyote_Canvas.Tiles.Result;
         Tile_Extent : Coyote_Canvas.Tiles.Dimensions;
         Read_FD : Interfaces.C.int := -1;
         Tile_Refs : Recovery.Tile_References;
         Status : Store.Result;
         Lease : Store.Writer_Lease;
         Log : Ada.Text_IO.File_Type;
         Pixels : constant String := (1 => 'Q', 2 .. 64 => ASCII.NUL);
         Before : Unbounded_String;
         First_Fork : Unbounded_String;
         Image_Line, Tile_Line : Unbounded_String;
         Manifest : Unbounded_String;
         Refs : Recovery.Asset_References;

         function Symlink (Target, Name : Interfaces.C.char_array)
           return Interfaces.C.int
           with Import, Convention => C, External_Name => "symlink";

         function Unlink (Path : Interfaces.C.char_array)
           return Interfaces.C.int
           with Import, Convention => C, External_Name => "unlink";

         function Bytes (Buffer : String) return Stream_Element_Array is
            Data : Stream_Element_Array (1 .. Buffer'Length);
         begin
            for I in Data'Range loop
               Data (I) := Stream_Element
                 (Character'Pos (Buffer (Buffer'First + Integer (I) - 1)));
            end loop;
            return Data;
         end Bytes;

         function Base64 (Data : String) return String is
            package Codec renames GNATCOLL.Coders.Base64;
            Encoder : Codec.Encoder_Type;
            Input : constant Stream_Element_Array := Bytes (Data);
            Output : Stream_Element_Array (1 .. 4 * ((Input'Length + 2) / 3));
            In_Last, Out_Last : Stream_Element_Offset;
         begin
            Codec.Initialize (Encoder);
            Codec.Transcode (Encoder, Input, In_Last, Output, Out_Last,
                             GNATCOLL.Coders.Finish);
            Assert (In_Last = Input'Last and then Out_Last = Output'Last,
                    "PNG encoded entirely");
            return Result : String (1 .. Integer (Out_Last)) do
               for I in Result'Range loop
                  Result (I) := Character'Val (Output (Stream_Element_Offset (I)));
               end loop;
            end return;
         end Base64;

         procedure Create_Tile_File is
            use Ada.Streams.Stream_IO;
            File : File_Type;
         begin
            Tile_Bytes (1 .. 8) :=
              (Character'Pos ('C'), Character'Pos ('Y'),
               Character'Pos ('T'), Character'Pos ('I'),
               Character'Pos ('L'), Character'Pos ('E'), 0, 1);
            Tile_Bytes (9 .. 12) := (0, 0, 0, 1);
            Tile_Bytes (13 .. 16) := (0, 0, 0, 1);
            Tile_Bytes (17 .. 20) := (16#11#, 16#22#, 16#33#, 16#44#);
            Tile_Path := To_Unbounded_String (Parent & "/" & Id & ".tile");
            Create (File, Out_File, To_String (Tile_Path));
            Write (File, Tile_Bytes);
            Close (File);
            Tile_FD := GNAT.OS_Lib.Open_Read_Write
              (To_String (Tile_Path), GNAT.OS_Lib.Binary);
            Assert (Tile_FD /= GNAT.OS_Lib.Invalid_FD,
                    "open raw tile source fixture");
         end Create_Tile_File;

         procedure Put (Line : String) is
         begin
            Ada.Text_IO.Put_Line (Log, Line);
         end Put;

         function User_Turn (Drawing, Revision, Data : String) return String is
         begin
            return "{""type"":""message"",""message"":{""role"":""user"",""content"":["
              & "{""type"":""image"",""media_type"":""image/png"",""width"":3,"
              & """height"":3,""drawingId"":""" & Drawing & """,""revisionId"":"""
              & Revision & """,""label"":""fixture"",""data"":""" & Data
              & """}]}}";
         end User_Turn;

         function Tile_Turn (Drawing, Revision, Data : String) return String is
         begin
            return "{""type"":""message"",""message"":{""role"":""user"",""content"":["
              & "{""type"":""image"",""media_type"":""image/png"",""width"":1,"
              & """height"":1,""drawingId"":""" & Drawing & """,""revisionId"":"""
              & Revision & """,""label"":""tile"",""data"":""" & Data
              & """}]}}";
         end Tile_Turn;

         Assistant : constant String :=
           "{""type"":""message"",""message"":{""role"":""assistant"",""content"":"
           & "[{""type"":""text"",""text"":""answer""}]}}";

         procedure Expect_Delete_Refusal (Reason : String) is
            Rejected : Boolean := False;
         begin
            begin
               LLM.Session_Store.Delete_Session (Id);
            exception
               when E : LLM.Session_Store.Session_Error =>
                  Rejected := Contains (Ada.Exceptions.Exception_Message (E), Reason);
            end;
            Assert (Rejected and then Read_File (Path) = To_String (Before)
                    and then Exists (Sidecar & "/canvas.json"),
                    "deletion refusal preserves log and manifest: " & Reason);
         end Expect_Delete_Refusal;
      begin
         Rev.New_Drawing (W, 10, 10);
         Ink.Append (Rev.Sample'(2.0, 2.0, 1.0, 1.0));
         Rev.Add_Stroke (W, Ink);
         Rev.Save (W);  --  unrelated Original + checkpoint + stroke
         Rev.Add_Originals
           (W, (1 => (4, 4), 2 => (1, 1), 3 => (1, 1)), First);
         Assert (First = 3, "fixture requires remapping Original index");
         Assets (3) := To_Unbounded_String (Pixels);
         Assets (4) := To_Unbounded_String ("RGBA");
         Create_Tile_File;
         Rev.Edit (W, 3);
         Rev.Add_Stroke (W, Ink);
         Rev.Save (W);  --  attachment's immediate parent
         Rev.Crop (W, (0, 0, 3, 3));
         Rev.Save (W);  --  attached revision
         Rev.Crop (W, (1, 1, 3, 3));  --  unsent draft
         Store.Write_Tile
           (Parent, Id, Interfaces.C.int (Tile_FD), Tile_Digest, Status);
         GNAT.OS_Lib.Close (Tile_FD);
         Tile_FD := GNAT.OS_Lib.Invalid_FD;
         Assert (Status = Store.Ok, "publish source tile asset");
         Delete_File (To_String (Tile_Path));
         Tile_Path := Null_Unbounded_String;
         declare
            Source_Tiles : Disk.Tile_Set;
         begin
            Source_Tiles.Parent := To_Unbounded_String (Parent);
            Source_Tiles.UUID := To_Unbounded_String (Id);
            Source_Tiles.References (5) := Tile_Digest;
            Disk.Save (Parent, Id, W, Assets, Source_Tiles, Status);
         end;
         Assert (Status = Store.Ok, "publish source Canvas");
         Store.Read (Parent, Id, Manifest, Status);
         Assert (Status = Store.Ok, "read source manifest");
         Recovery.Decode (To_String (Manifest), Forked, Refs, Tile_Refs);
         Assert (Tile_Refs (5) = Tile_Digest, "source manifest names its tile");
         Composite.Render (W, 7, Bytes (Pixels), 16, True, Source_Image);
         Image_Line := To_Unbounded_String
           (User_Turn (Rev.Drawing_Key (W, 7), Rev.Revision_Key (W, 7),
                       Base64 (To_String (Composite.Encode_PNG (Source_Image)))));
         declare
            Tile_Image : Composite.Image;
         begin
            Composite.Render (W, 5, Tile_Bytes (17 .. 20), 4, True,
                              Tile_Image);
            Tile_Line := To_Unbounded_String
              (Tile_Turn (Rev.Drawing_Key (W, 5), Rev.Revision_Key (W, 5),
                          Base64 (To_String
                            (Composite.Encode_PNG (Tile_Image)))));
         end;
         Ada.Text_IO.Open (Log, Ada.Text_IO.Out_File, Path);
         Put ("{""type"":""session"",""version"":3,""id"":""" & Id
              & """,""timestamp"":""2026-11-21T12:00:00Z""}");
         Put (To_String (Image_Line));
         Put (To_String (Tile_Line));
         Put (Assistant);
         Put (User_Turn (Rev.Drawing_Key (W, 4), Rev.Revision_Key (W, 4), "AQ=="));
         Put (Assistant);
         Ada.Text_IO.Close (Log);
         Before := To_Unbounded_String (Read_File (Path));

         Delete_File (Sidecar & "/" & Refs (3) & ".rgba");
         Assert (Session_Lister.Fork_Session (Id, 1, Target_Cwd) = "" and then
                   Session_Lister.List_Sessions (Target_Cwd).Is_Empty,
                 "missing required asset prevents fork publication");
         Store.Write_Asset (Parent, Id, Refs (3), Pixels, Status);
         Assert (Status = Store.Ok, "restore required asset");
         Delete_File (Sidecar & "/" & Refs (4) & ".rgba");

         Store.Claim (Parent, Id, Lease, Status);
         Assert (Status = Store.Ok, "open simulated Canvas editor");
         Expect_Delete_Refusal ("still open");
         First_Fork := To_Unbounded_String (Session_Lister.Fork_Session (Id, 1, Target_Cwd));
         Assert (Length (First_Fork) > 0, "fork can read the committed source while its editor is open");
         Store.Release (Lease);
         declare
            Fork_Id : constant String := To_String (First_Fork);
            Fork_Path : constant String := LLM.Session_Store.Session_File_Path (Fork_Id);
            Fork_Log : constant String := Read_File (Fork_Path);
            Unrelated : constant String := Sidecar & "/unrecognized";
            Alias_Path : constant String := Sidecar & "/.canvas.tmp";
         begin
            Assert (Contains (Fork_Log, To_String (Image_Line)) and then
                    not Contains (Fork_Log, Rev.Revision_Key (W, 4)) and then
                    Contains (Read_First_Line (Fork_Path), """version"":3"),
                    "fork preserves the selected v3 image record verbatim");
            Assert (Session_Lister.Fork_Session (Id, 2, Target_Cwd) = "",
                    "extending the cut requires the second attachment's asset");
            Assert (Symlink (Interfaces.C.To_C (Fork_Path),
                             Interfaces.C.To_C (Alias_Path)) = 0,
                    "install unsafe alias in the source sidecar");
            Expect_Delete_Refusal ("INVALID");
            Assert (Read_File (Fork_Path) = Fork_Log,
                    "unsafe sidecar entry does not affect its target");
            Assert (Unlink (Interfaces.C.To_C (Alias_Path)) = 0,
                    "remove the unsafe fixture without following it");
            Create_Directory (Unrelated);
            Expect_Delete_Refusal ("INVALID");
            Delete_Directory (Unrelated);
            LLM.Session_Store.Delete_Session (Id);
            Assert (not Exists (Path) and then not Exists (Sidecar),
                    "explicit deletion removes both log and private sidecar");
            Disk.Load
              (Fork_Parent, Fork_Id, Forked, Fork_Assets, Fork_Tiles, Status);
            Assert (Status = Store.Ok and then Rev.Count (Forked) = 4 and then
                    Rev.Parent (Forked, 4) = 3
                    and then Rev.Background (Forked, 4) = 1,
                    "fork retains both assets and remapped ancestors");
            Assert (Rev.Revision_Key (Forked, 4) = Rev.Revision_Key (W, 7) and then
                    Rev.Drawing_Key (Forked, 4) = Rev.Drawing_Key (W, 7) and then
                    not Rev.Changed (Forked) and then Rev.Base (Forked) = 4
                    and then Rev.Extent (Forked, 4) = Rev.Extent (W, 7),
                    "fork keeps stable keys and does not copy the dirty draft");
            Composite.Render (Forked, 4, Bytes (To_String (Fork_Assets (1))),
                              16, True, Result_Image);
            Assert (Fork_Assets (1) = To_Unbounded_String (Pixels) and then
                    Composite.Pixels (Result_Image) = Composite.Pixels (Source_Image),
                    "fork retains exact source and rendered pixels after source deletion");
            Assert
              (Fork_Tiles.References (2) = Tile_Digest,
               "fork retains an independently referenced tile");
            Store.Open_Tile
              (Fork_Parent, Fork_Id, Fork_Tiles.References (2), Read_FD,
               Status);
            Assert
              (Status = Store.Ok and then Read_FD >= 0,
               "fork tile remains independently openable after source deletion");
            Coyote_Canvas.Tiles.Read_Tile
              (Read_FD, 0, 0, Tile_Buffer, Tile_Status, Tile_Extent);
            Store.Close_Tile (Read_FD);
            Assert
              (Tile_Status = Coyote_Canvas.Tiles.Success
               and then Tile_Extent.Width = 1
               and then Tile_Extent.Height = 1
               and then Tile_Buffer (1) = 16#11#
               and then Tile_Buffer (2) = 16#22#
               and then Tile_Buffer (3) = 16#33#
               and then Tile_Buffer (4) = 16#44#,
               "forked tile preserves its pixel after source deletion");
         end;
      end;
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Root;
   exception
      when others =>
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Root;
         raise;
   end Test_Canvas_Fork_And_Delete;

   procedure Test_Typed_Canvas_Turn (T : in out Test) is
      pragma Unreferenced (T);
      use Ada.Directories;
      package Store renames LLM.Session_Store;
      package Rev renames Coyote_Canvas.Revisions;
      package Composite renames Coyote_Canvas.Composite;
      package Disk renames Coyote_Canvas.Store.Workspaces;
      use type Coyote_Canvas.Store.Result;
      Home_Was_Set : constant Boolean := Ada.Environment_Variables.Exists ("HOME");
      Old_Home : constant String := Ada.Environment_Variables.Value ("HOME", "");
      W : Rev.Workspace;
      Rendered : Composite.Image;
      Assets : Disk.Raster_Set;
      Status : Coyote_Canvas.Store.Result;
      Msg : LLM.Types.Message := Make_User_Message ("inspect");
      Image : LLM.Types.User_Image;
      File : Ada.Text_IO.File_Type;
   begin
      Prepare_Test_Home;
      declare
         Id : constant String := Store.Create_Session (Source_Cwd);
         Path : constant String := Store.Session_File_Path (Id);
         procedure Legacy (Bad : Boolean) is
         begin
            Ada.Text_IO.Open (File, Ada.Text_IO.Out_File, Path);
            Ada.Text_IO.Put_Line (File, "{""version"":1,""id"":""" & Id &
              """,""createdAt"":1000,""workDir"":""" & Source_Cwd & """}");
            if Bad then
               Ada.Text_IO.Put_Line (File, "invalid JSON");
            end if;
            Ada.Text_IO.Close (File);
         end Legacy;
      begin
         Rev.New_Drawing (W, 9, 7);
         Rev.Crop (W, (2, 2, 7, 5));
         Rev.Save (W);
         Disk.Save (Containing_Directory (Path), Id, W, Assets, Status);
         Assert (Status = Coyote_Canvas.Store.Ok, "save referenced revision");
         Composite.Render (W, 2, Rendered);
         Image := (PNG => Composite.Encode_PNG (Rendered),
                   Label => To_Unbounded_String ("cropped blank"),
                   Drawing_Id => To_Unbounded_String (Rev.Drawing_Key (W, 2)),
                   Revision_Id => To_Unbounded_String (Rev.Revision_Key (W, 2)),
                   Width => 5, Height => 3);
         Msg.Content.Append ((Kind => LLM.Types.User_Image_Block, Image => Image));
         Legacy (True);
         declare
            Before : constant String := Read_File (Path);
            Refused : Boolean := False;
         begin
            begin
               Store.Append_Message (Id, Msg);
            exception
               when Store.Session_Error => Refused := True;
            end;
            Assert (Refused and then Read_File (Path) = Before,
                    "failed migration leaves legacy bytes unchanged");
         end;
         Legacy (False);
         Store.Append_Message (Id, Make_User_Message ("legacy"));
         Store.Append_Message (Id, Make_Assistant_Text ("prior answer"));
         Store.Append_Message (Id, Msg);
         Store.Append_Message (Id, Make_Assistant_Text ("image answer"));
         Assert (Contains (Read_First_Line (Path), """version"":3"), "migrate to v3");
         declare
            Loaded : constant LLM.Types.Message_Vectors.Vector := Store.Load_Messages (Id);
            Summary : constant String := LLM.Compaction.Serialize_Conversation (Loaded);
         begin
            Assert (Loaded.Length = 4 and then Loaded (2).Content (1).Image.PNG = Image.PNG,
                    "v3 restores ordered original PNG bytes");
            Assert (Contains (Summary, "Image 1: cropped blank") and then
                    not Contains (Summary, LLM.User_Images.Base64 (Image)),
                    "summary receives numbered marker, not PNG base64");
         end;
         declare
            Fork : constant String := Session_Lister.Fork_Session (Id, 2, Target_Cwd);
            Loaded : constant LLM.Types.Message_Vectors.Vector := Store.Load_Messages (Fork);
         begin
            Assert (Fork /= "" and then Loaded.Length = 4 and then
                    Loaded (2).Content (1).Image.PNG = Image.PNG and then
                    Loaded (2).Content (1).Image.Revision_Id = Image.Revision_Id,
                    "fork retains exact typed snapshot and revision ID");
         end;
         Store.Append_Compaction (Id, "older conversation", 2, 512);
         declare
            Loaded : constant LLM.Types.Message_Vectors.Vector := Store.Load_Messages (Id);
         begin
            Assert (Loaded.Length = 3 and then Loaded (1).Content (1).Image.PNG = Image.PNG,
                    "compaction preserves typed images inside the retained tail");
         end;
         Store.Append_Compaction (Id, "second summary", 1, 256);
         declare
            Loaded : constant LLM.Types.Message_Vectors.Vector :=
              Store.Load_Messages (Id);
         begin
            Assert (Loaded.Length = 3 and then Loaded (1).Content (1).Image.PNG = Image.PNG,
                    "a second compaction retains the same image and reply");
         end;
         Append_Raw_Line (Path, "{""type"":""message"",""message"":{""role"":""user""," &
                               """content"":[{""type"":""image""}]}}");
         declare
            Refused : Boolean := False;
         begin
            begin
               declare
                  Dropped : constant LLM.Types.Message_Vectors.Vector := Store.Load_Messages (Id);
                  pragma Unreferenced (Dropped);
               begin
                  null;
               end;
            exception
               when Store.Session_Error => Refused := True;
            end;
            Assert (Refused, "corrupt stored images cannot silently become text prompts");
         end;
      end;
      Restore_Env ("HOME", Home_Was_Set, Old_Home);
      Cleanup_Test_Root;
   exception
      when others =>
         if Ada.Text_IO.Is_Open (File) then
            Ada.Text_IO.Close (File);
         end if;
         Restore_Env ("HOME", Home_Was_Set, Old_Home);
         Cleanup_Test_Root;
         raise;
   end Test_Typed_Canvas_Turn;

   procedure Test_Tool_Archive_Ownership (T : in out Test) is
      pragma Unreferenced (T);
      package Store renames LLM.Session_Store;
      package Capture renames LLM.Tool_Capture;
      use Ada.Directories;
      use type Capture.Capture_Result;
      Had_Home : constant Boolean := Ada.Environment_Variables.Exists ("HOME");
      Old_Home : constant String := Ada.Environment_Variables.Value ("HOME", "");
   begin
      Prepare_Test_Home;
      declare
         Path : Unbounded_String;
         Id : constant String := Store.Create_Session (Source_Cwd, Path);
         Log : constant String := To_String (Path);
         Root : constant String := Capture.Root (Log);
         Meta : Capture.Capture_Result;
         function Save (Data : String) return Capture.Capture_Result is
            A : Capture.Archive;
            Result : Capture.Capture_Result;
         begin
            Capture.Open (A, Capture.New_Directory (Root));
            Capture.Add (A, Capture.Stdout, Data);
            Capture.Add (A, Capture.Stderr, "diagnostic");
            Capture.Finish (A, True, True, Result);
            return Capture.Relative (Result);
         end Save;
         procedure Append_Turn (Data : String) is
            Msg : LLM.Types.Message := Make_Tool_Result;
         begin
            Meta := Save (Data);
            Msg.Content (0).Capture := Meta;
            Store.Append_Message (Id, Make_User_Message ("tool request"));
            Store.Append_Message (Id, Msg);
            Store.Append_Message (Id, Make_Assistant_Text ("done"));
         end Append_Turn;
      begin
         Append_Turn ("first" & ASCII.NUL);
         declare
            Kept : constant Capture.Capture_Result := Meta;
         begin
            Append_Turn ("not inherited");
            declare
               Fork : constant String :=
                 Session_Lister.Fork_Session (Id, 1, Target_Cwd);
            begin
               Assert (Fork /= "", "fork with captured tool data succeeds");
               declare
                  Fork_Root : constant String := Capture.Root
                    (Store.Session_File_Path (Fork));
                  Fork_History : constant LLM.Types.Message_Vectors.Vector :=
                    Store.Load_Messages (Fork);
                  Output : constant String := Fork_Root & "/" &
                    To_String (Kept.Output.Artifact);
               begin
                  Assert (Fork_History (1).Content (0).Capture = Kept,
                          "capture metadata round-trips through a fork");
                  Assert (not Exists (Fork_Root & "/" &
                            To_String (Meta.Output.Artifact)),
                          "fork excludes streams from later turns");
                  Store.Delete_Session (Id);
                  Assert (not Exists (Root), "deleting a session removes its sidecar");
                  Assert (Coyote_Utils.Read_Whole_File_Or_Raise (Output)
                            = "first" & ASCII.NUL,
                          "fork retains raw data after source deletion");
                  Store.Delete_Session (Fork);
                  Assert (not Exists (Fork_Root), "fork deletion removes its sidecar");
               end;
            end;
         end;
      end;
      Restore_Env ("HOME", Had_Home, Old_Home);
      Cleanup_Test_Root;
   exception
      when others =>
         Restore_Env ("HOME", Had_Home, Old_Home);
         Cleanup_Test_Root;
         raise;
   end Test_Tool_Archive_Ownership;

   package LLM_Session_Store_Caller is new AUnit.Test_Caller
     (LLM_Session_Store_Tests.Test);

   function Suite return AUnit.Test_Suites.Access_Test_Suite is
      Result : constant AUnit.Test_Suites.Access_Test_Suite :=
        AUnit.Test_Suites.New_Suite;
   begin
      Result.Add_Test
        (LLM_Session_Store_Caller.Create
           ("LLM.Session_Store tool archive forks and deletion",
            Test_Tool_Archive_Ownership'Access));
      Result.Add_Test
        (LLM_Session_Store_Caller.Create
           ("LLM.Session_Store typed Canvas migration and replay",
            Test_Typed_Canvas_Turn'Access));
      Result.Add_Test
        (LLM_Session_Store_Caller.Create
           ("LLM.Session_Store Canvas forks survive source deletion",
            Test_Canvas_Fork_And_Delete'Access));
      Result.Add_Test
        (LLM_Session_Store_Caller.Create
           ("LLM.Session_Store shares Canvas writer guard and protects forks",
            Test_Shared_Session_Writer'Access));
      Result.Add_Test
        (LLM_Session_Store_Caller.Create
           ("LLM.Session_Store New_UUID returns RFC 4122 v4 text",
            LLM_Session_Store_Tests.Test_New_UUID_Format'Access));
      Result.Add_Test
        (LLM_Session_Store_Caller.Create
           ("LLM.Session_Store New_UUID returns unique values",
            LLM_Session_Store_Tests.Test_New_UUID_Unique'Access));
      Result.Add_Test
        (LLM_Session_Store_Caller.Create
           ("LLM.Session_Store Create_Session writes a parseable header",
            LLM_Session_Store_Tests.Test_Create_Session_Header'Access));
      Result.Add_Test
        (LLM_Session_Store_Caller.Create
           ("LLM.Session_Store user messages round-trip through disk",
            LLM_Session_Store_Tests.Test_User_Round_Trip'Access));
      Result.Add_Test
        (LLM_Session_Store_Caller.Create
           ("LLM.Session_Store assistant tool calls round-trip through disk",
            LLM_Session_Store_Tests.Test_Assistant_Tool_Call'Access));
      Result.Add_Test
        (LLM_Session_Store_Caller.Create
           ("LLM.Session_Store assistant thinking+text round-trips",
            LLM_Session_Store_Tests.Test_Assistant_Thinking_Text_Round_Trip'
              Access));
      Result.Add_Test
        (LLM_Session_Store_Caller.Create
           ("LLM.Session_Store infers legacy thinking model provenance",
            LLM_Session_Store_Tests
              .Test_Legacy_Model_Change_Infers_Thinking_Origin'
              Access));
      Result.Add_Test
        (LLM_Session_Store_Caller.Create
           ("LLM.Session_Store tool results round-trip through disk",
            LLM_Session_Store_Tests.Test_Tool_Result_Round_Trip'Access));
      Result.Add_Test
        (LLM_Session_Store_Caller.Create
           ("LLM.Session_Store native sessions can be forked",
            LLM_Session_Store_Tests.Test_Fork_Session_Native_Source'Access));
      Result.Add_Test
        (LLM_Session_Store_Caller.Create
           ("LLM.Session_Store loads legacy envelope lines",
            LLM_Session_Store_Tests.Test_Load_Legacy_Pi_Envelope_Lines'
              Access));
      Result.Add_Test
        (LLM_Session_Store_Caller.Create
           ("LLM.Session_Store skips malformed JSONL lines",
            LLM_Session_Store_Tests.Test_Load_Skips_Malformed_Lines'Access));
      Result.Add_Test
        (LLM_Session_Store_Caller.Create
           ("LLM.Session_Store persists assistant usage and stop reason",
            LLM_Session_Store_Tests
              .Test_Assistant_Usage_And_Stop_Reason_Persist'
              Access));
      Result.Add_Test
        (LLM_Session_Store_Caller.Create
           ("LLM.Session_Store persists cacheReadKnown and infers legacy",
            LLM_Session_Store_Tests
              .Test_Cache_Read_Known_Persist_And_Legacy_Inference'
              Access));
      Result.Add_Test
        (LLM_Session_Store_Caller.Create
           ("LLM.Session_Store new assistant JSON omits old metadata",
            LLM_Session_Store_Tests
              .Test_New_Assistant_JSON_Omits_Legacy_Format_Metadata'Access));
      Result.Add_Test
        (LLM_Session_Store_Caller.Create
           ("LLM.Session_Store ignores legacy format metadata on load",
            LLM_Session_Store_Tests.Test_Unknown_Format_Metadata_Ignored'
              Access));
      Result.Add_Test
        (LLM_Session_Store_Caller.Create
           ("LLM.Session_Store appends compaction records to JSONL",
            LLM_Session_Store_Tests.Test_Append_Compaction_Writes_Entry'
              Access));
      Result.Add_Test
        (LLM_Session_Store_Caller.Create
           ("LLM.Session_Store rejects persisted compaction summary messages",
            LLM_Session_Store_Tests.Test_Compaction_Summary_Not_Persisted'
              Access));
      Result.Add_Test
        (LLM_Session_Store_Caller.Create
           ("LLM.Session_Store loads synthetic history around compaction",
            LLM_Session_Store_Tests.Test_Load_With_Compaction_Entry'Access));
      Result.Add_Test
        (LLM_Session_Store_Caller.Create
           ("LLM.Session_Store keeps legacy load behaviour without compaction",
            LLM_Session_Store_Tests.Test_Load_Without_Compaction_Unchanged'
              Access));
      Result.Add_Test
        (LLM_Session_Store_Caller.Create
           ("LLM.Session_Store append/load compaction round-trips",
            LLM_Session_Store_Tests.Test_Append_Then_Load_Round_Trip'Access));
      Result.Add_Test
        (LLM_Session_Store_Caller.Create
           ("LLM.Session_Store.Session_Work_Dir returns stored Cwd and empty "
            & "string for missing session or missing field",
            LLM_Session_Store_Tests.Test_Session_Work_Dir'Access));
      Result.Add_Test
        (LLM_Session_Store_Caller.Create
           ("LLM.Session_Store.Session_Created_At returns local timestamp",
            LLM_Session_Store_Tests.Test_Session_Created_At'Access));
      Result.Add_Test
        (LLM_Session_Store_Caller.Create
           ("LLM.Session_Store.Append_Message handles large tool result"
            & " without secondary-stack overflow",
            LLM_Session_Store_Tests.Test_Large_Tool_Result_Round_Trip'Access));
      Result.Add_Test
        (LLM_Session_Store_Caller.Create
           ("LLM.Session_Store tool call with invalid args round-trips",
            LLM_Session_Store_Tests.Test_Assistant_Tool_Call_Invalid_Args'
              Access));
      Result.Add_Test
        (LLM_Session_Store_Caller.Create
           ("LLM.Session_Store sandboxProfile written to header when set",
            LLM_Session_Store_Tests.Test_Sandbox_Profile_Written_To_Header'
              Access));
      Result.Add_Test
        (LLM_Session_Store_Caller.Create
           ("LLM.Session_Store sandboxProfile absent when env var unset",
            LLM_Session_Store_Tests.Test_Sandbox_No_Profile_No_Header_Field'
              Access));
      Result.Add_Test
        (LLM_Session_Store_Caller.Create
           ("LLM.Session_Store reads sandboxProfile from session header",
            LLM_Session_Store_Tests.Test_Sandbox_Profile_Read_From_Header'
              Access));

      return Result;
   end Suite;

end LLM_Session_Store_Tests;
