--  Coyote_App.History body.
--
--  Project: coyote
--  For revision history, see the project version-control log.

with Ada.Containers.Hashed_Maps;
with Ada.Containers.Vectors;
with Ada.Exceptions;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Strings.Unbounded.Hash;
with Ada.Text_IO;
with GNATCOLL.JSON;         use GNATCOLL.JSON;
with Coyote_App.Utils;      use Coyote_App.Utils;
with Coyote_Turn_Summaries;
with LLM.Compaction;
with LLM.Session_Store;
with LLM.Types;
with LLM.User_Images;
with Session_Lister;        use Session_Lister;

package body Coyote_App.History is

   use type LLM.Types.Tool_Result_Status;
   use type LLM.Types.Role;
   use type GNATCOLL.JSON.JSON_Value_Type;

   --  ── Session history replay types ──────────────────────────────────────
   --
   --  Used by Render_Session_History to map tool-call IDs to their results
   --  during the first (collection) pass over a session JSONL file.

   type Tool_Result_Entry is record
      Id         : Unbounded_String;
      Text       : Unbounded_String;
      Media_Type : Unbounded_String;
      Is_Err     : Boolean                      := False;
      Status     : LLM.Types.Tool_Result_Status := LLM.Types.Result_Success;
   end record;
   --  Keyed by tool-call id so toolCall replay is O(1) per call instead of
   --  a linear scan over every recorded tool result.
   package TR_Maps is new Ada.Containers.Hashed_Maps
     (Key_Type        => Unbounded_String,
      Element_Type    => Tool_Result_Entry,
      Hash            => Ada.Strings.Unbounded.Hash,
      Equivalent_Keys => "=");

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

   --  ── Render_Session_History ────────────────────────────────────────────
   --
   --  Read the JSONL file for UUID and replay the full conversation history
   --  through Frontend.  Two passes are made over the file:
   --
   --    Pass 1 — collect toolResult entries (id, text, isError) so that
   --             each toolCall block can display its outcome inline.
   --
   --    Pass 2 — render all events in order: model_change, compaction,
   --             user messages, assistant messages (thinking, text, tools).
   --
   --  On return, State.Turn_Count and State.Turn_Tokens are updated from
   --  the replayed history so subsequent live turns are numbered correctly.

   procedure Render_Session_History
     (UUID     :        String;
      Frontend : in out Coyote_App.Frontend.Instance'Class;
      State    : in out App_State;
      Messages :        LLM.Types.Message_Vectors.Vector :=
        LLM.Types.Message_Vectors.Empty_Vector)
   is
      Path           : constant String  := Find_Session_File (UUID);
      Tool_Results   : TR_Maps.Map;
      Last_Input     : Natural          := 0;
      Last_Context    : Natural          := 0;
      Last_Output     : Natural          := 0;
      Turn_Context    : Natural          := 0;
      Turn_Output    : Natural          := 0;
      Turn_Context_Known : Boolean       := False;
      Turn_Output_Known  : Boolean       := False;
      Call_In_Turn   : Natural          := 0;
      Turn_Step      : Natural          := 0;
      Cur_Model      : Unbounded_String :=
        To_Unbounded_String (State.Current_Model);
      Turns_Rendered : Natural          := 0;
      In_Turn        : Boolean          := False;
      Saw_Asst_Text  : Boolean          := False;
      Turn_Stop      : Unbounded_String := Null_Unbounded_String;
      --  Cache provenance from the assistant call currently being replayed.
      --  Step and final footers share these captured values, while every new
      --  call replaces them so absent usage cannot inherit earlier records.
      Call_Cache_Read  : Coyote_Turn_Summaries.Count :=
        (Known => False, Value => 0);
      Call_Cache_Input : Coyote_Turn_Summaries.Count :=
        (Known => False, Value => 0);

      --  Return the Tool_Result_Entry whose Id matches, or a blank entry.
      function Find_TR (Id : String) return Tool_Result_Entry is
         Position : constant TR_Maps.Cursor :=
           Tool_Results.Find (To_Unbounded_String (Id));
      begin
         if TR_Maps.Has_Element (Position) then
            return TR_Maps.Element (Position);
         end if;
         return
           (Id         => Null_Unbounded_String,
            Text       => Null_Unbounded_String,
            Media_Type => Null_Unbounded_String,
            Is_Err     => False,
            Status     => LLM.Types.Result_Success);
      end Find_TR;

      --  Report a replayed counter only when the session actually recorded
      --  it.  A recorded zero stays measurable, while an absent field is
      --  reported as unknown rather than implied to be zero.
      function Recorded_Count
        (Known : Boolean;
         Value : Natural) return Coyote_Turn_Summaries.Count is
      begin
         if Known then
            return Coyote_Turn_Summaries.Measured (Value);
         end if;
         return (Known => False, Value => 0);
      end Recorded_Count;

      --  Typed snapshot for the turn currently being replayed.  Sessions
      --  record usage counters but no per-turn cost or context-window value,
      --  so those counts stay unknown instead of borrowing live State values.
      function Replay_Data
        (Cache_Read         : Coyote_Turn_Summaries.Count :=
           (Known => False, Value => 0);
         Cache_Input_Tokens : Coyote_Turn_Summaries.Count :=
           (Known => False, Value => 0))
        return Coyote_Turn_Summaries.Snapshot
      is
      begin
         return
           (Available          => True,
            Context_Tokens     =>
              Recorded_Count (Turn_Context_Known, Turn_Context),
            Output_Tokens      =>
              Recorded_Count (Turn_Output_Known, Turn_Output),
            Cache_Read         => Cache_Read,
            Cache_Input_Tokens => Cache_Input_Tokens,
            Model_Text         => To_Unbounded_String (To_String (Cur_Model)),
            Stop_Reason_Text   => To_Unbounded_String (To_String (Turn_Stop)),
            others             => <>);
      end Replay_Data;

      --  Final footers freeze cache reuse from the last assistant call of the
      --  turn.  Matching live output requires a completed stop/length call;
      --  aborted, error, and unknown stops report both counts as unavailable.
      --  Step footers bypass this qualification and pass the current call's
      --  captured values straight to Replay_Data.
      function Final_Replay_Data return Coyote_Turn_Summaries.Snapshot is
         No_Count  : constant Coyote_Turn_Summaries.Count :=
           (Known => False, Value => 0);
         Qualifies : constant Boolean :=
           To_String (Turn_Stop) = "stop"
           or else To_String (Turn_Stop) = "length";
      begin
         return Replay_Data
           (Cache_Read         =>
              (if Qualifies then Call_Cache_Read else No_Count),
            Cache_Input_Tokens =>
              (if Qualifies then Call_Cache_Input else No_Count));
      end Final_Replay_Data;

      --  Return the direct message object for either supported session
      --  format, or JSON_Null for non-message lines.
      function Message_Object (Value : JSON_Value) return JSON_Value is
         Role : constant String := Get_String (Value, "role");
      begin
         if Role = "user" or else Role = "assistant"
           or else Role = "toolResult"
         then
            return Value;
         end if;

         if Get_String (Value, "type") = "message" then
            return Get_Object (Value, "message");
         end if;

         return JSON_Null;
      end Message_Object;

      --  Header-derived values are constant per session: read them once
      --  instead of once per tool call.
      Work_Dir       : constant String :=
        (if Path'Length > 0
         then LLM.Session_Store.Session_Work_Dir (UUID)
         else "");
      Session_Start  : constant String :=
        (if Path'Length > 0
         then LLM.Session_Store.Session_Created_At (UUID)
         else "");

   begin
      --  Clear any preceding agent context before replaying this session.
      State.Set_Last_Call_Usage ((others => <>));
      Frontend.Set_Source_Directory (Work_Dir);

      if Path'Length = 0 then
         Frontend.Append_Notice
           (Coyote_App.Frontend.Error, "session file not found for " & UUID);
         return;
      end if;

      --  ── Pass 1: collect tool results ──────────────────────────────────
      declare
         File : Ada.Text_IO.File_Type;
      begin
         Ada.Text_IO.Open (File, Ada.Text_IO.In_File, Path);
         while not Ada.Text_IO.End_Of_File (File) loop
            declare
               Line  : constant String      := To_String (Read_Line (File));
               Parse : constant Read_Result := Read (Line);
            begin
               if Parse.Success then
                  declare
                     Ev   : constant JSON_Value := Parse.Value;
                     Msg  : constant JSON_Value := Message_Object (Ev);
                     Role : constant String     :=
                       (if
                          Msg.Kind = JSON_Object_Type
                        then
                          Get_String (Msg, "role")
                        else "");
                  begin
                     if Msg.Kind = JSON_Object_Type
                       and then Role = "toolResult"
                     then
                        declare
                           Tid         : constant String :=
                             Get_String (Msg, "toolCallId");
                           Is_Err      : constant Boolean :=
                             Get_Boolean (Msg, "isError");
                           Status_Text : constant String :=
                             Get_String (Msg, "status");
                           Status : constant LLM.Types.Tool_Result_Status :=
                             (if
                                Status_Text = "timed_out"
                              then
                                LLM.Types.Result_Timed_Out
                              elsif
                                Status_Text = "cancelled"
                              then
                                LLM.Types.Result_Cancelled
                              elsif
                                Status_Text = "error" or else Is_Err
                              then
                                LLM.Types.Result_Error
                              else LLM.Types.Result_Success);
                           Parts       : Unbounded_String;
                           Media_Type  : Unbounded_String;
                        begin
                           if Msg.Has_Field ("content")
                             and then Msg.Get ("content").Kind
                               = JSON_Array_Type
                           then
                              declare
                                 Content : constant JSON_Array :=
                                   Msg.Get ("content");
                              begin
                                 for I in 1 .. Length (Content) loop
                                    declare
                                       Block : constant JSON_Value :=
                                         Get (Content, I);
                                    begin
                                       if Block.Kind = JSON_Object_Type
                                         and then Get_String (Block, "type")
                                           = "text"
                                       then
                                          if Length (Parts) > 0 then
                                             Append (Parts, ASCII.LF);
                                          end if;
                                          Append
                                            (Parts,
                                             Get_String (Block, "text"));
                                       elsif Block.Kind = JSON_Object_Type
                                         and then Get_String (Block, "type")
                                           = "image"
                                       then
                                          Parts      :=
                                            To_Unbounded_String
                                              (Get_String (Block, "data"));
                                          Media_Type :=
                                            To_Unbounded_String
                                              (Get_String
                                                 (Block, "media_type"));
                                       end if;
                                    end;
                                 end loop;
                              end;
                           end if;
                           if Tid'Length > 0 then
                              Tool_Results.Include
                                (To_Unbounded_String (Tid),
                                 (Id         => To_Unbounded_String (Tid),
                                  Text       => Parts,
                                  Media_Type => Media_Type,
                                  Is_Err     => Is_Err,
                                  Status     => Status));
                           end if;
                        end;
                     end if;
                  end;
               end if;
            end;
         end loop;
         Ada.Text_IO.Close (File);
      exception
         when Ex : others =>
            if Ada.Text_IO.Is_Open (File) then
               Ada.Text_IO.Close (File);
            end if;
            Ada.Text_IO.Put_Line
              (Ada.Text_IO.Standard_Error,
               "[!] could not read session file: "
               & Ada.Exceptions.Exception_Message (Ex));
            Frontend.Append_Notice
              (Coyote_App.Frontend.Error,
               "could not read session file: "
               & Ada.Exceptions.Exception_Message (Ex));
            return;
      end;

      --  ── Pass 2: render conversation history ───────────────────────────
      declare
         File : Ada.Text_IO.File_Type;
      begin
         Ada.Text_IO.Open (File, Ada.Text_IO.In_File, Path);
         while not Ada.Text_IO.End_Of_File (File) loop
            declare
               Line  : constant String      := To_String (Read_Line (File));
               Parse : constant Read_Result := Read (Line);
            begin
               if Parse.Success then
                  declare
                     Ev   : constant JSON_Value := Parse.Value;
                     Kind : constant String     := Get_String (Ev, "type");
                     Msg  : constant JSON_Value := Message_Object (Ev);
                     Role : constant String     :=
                       (if
                          Msg.Kind = JSON_Object_Type
                        then
                          Get_String (Msg, "role")
                        else "");
                  begin

                     --  ── model_change ──────────────────────────────────
                     if Kind = "model_change" then
                        declare
                           Provider : constant String :=
                             Get_String (Ev, "provider");
                           Model_Id : constant String :=
                             Get_String (Ev, "modelId");
                        begin
                           if Provider'Length > 0 and then Model_Id'Length > 0
                           then
                              declare
                                 New_Model : constant String :=
                                   Provider & "/" & Model_Id;
                              begin
                                 if New_Model /= To_String (Cur_Model) then
                                    Cur_Model :=
                                      To_Unbounded_String (New_Model);
                                    Frontend.Append_Notice
                                      (Coyote_App.Frontend.Info,
                                       ASCII.LF & "[Model " & UC_TRI_R & " "
                                       & New_Model & "]" & ASCII.LF);
                                 end if;
                              end;
                           end if;
                        end;

                        --  ── compaction ────────────────────────────────────
                     elsif Kind = "compaction" then
                        declare
                           Summary     : constant String :=
                             Get_String (Ev, "summary");
                           Start       : Natural         := Summary'First;
                           Compact_Buf : Unbounded_String;
                        begin
                           if Summary'Length > 0 then
                              Append
                                (Compact_Buf,
                                 ASCII.LF & UC_HORIZ & UC_HORIZ & " Compacted "
                                 & Str_Repeat (UC_HORIZ, 47) & ASCII.LF);
                              for I in Summary'Range loop
                                 if Summary (I) = ASCII.LF then
                                    Append
                                      (Compact_Buf,
                                       UC_BOX_V & " "
                                       & Summary (Start .. I - 1) & ASCII.LF);
                                    Start := I + 1;
                                 end if;
                              end loop;
                              if Start <= Summary'Last then
                                 Append
                                   (Compact_Buf,
                                    UC_BOX_V & " "
                                    & Summary (Start .. Summary'Last)
                                    & ASCII.LF);
                              end if;
                              Append
                                (Compact_Buf,
                                 UC_HORIZ & UC_HORIZ & " "
                                 & Str_Repeat (UC_HORIZ, 57) & ASCII.LF);
                              Frontend.Append_Notice
                                (Coyote_App.Frontend.Info,
                                 To_String (Compact_Buf));
                           end if;
                        end;

                        --  ── message ───────────────────────────────────────
                     elsif Msg.Kind = JSON_Object_Type then

                        --  User turn
                        if Role = "user" then
                           if not Get_Boolean (Msg, "steering") then
                              --  If the previous turn was complete, emit its
                              --  footer before this user message.
                              if In_Turn and then Saw_Asst_Text
                                and then To_String (Turn_Stop) /= "toolUse"
                              then
                                 Turns_Rendered := Turns_Rendered + 1;
                                 Frontend.Append_Turn_Footer
                                   (Format_Turn_Footer_Display
                                      (Context_Tokens   => Turn_Context,
                                       Output_Tokens    => Turn_Output,
                                       Ctx_Window       => State.Context_Window,
                                       Model_Text       => To_String (Cur_Model),
                                       Stop_Reason_Text => To_String (Turn_Stop)),
                                    Kind    => Coyote_App.Frontend.Final_Footer,
                                    Summary =>
                                      Format_Turn_Summary
                                        (Context_Tokens   => Turn_Context,
                                         Output_Tokens    => Turn_Output,
                                         Ctx_Window       => State.Context_Window,
                                         Model_Text => To_String (Cur_Model),
                                         Stop_Reason_Text =>
                                           To_String (Turn_Stop)),
                                    Data    => Final_Replay_Data);
                                 Frontend.Append_Fork_Action
                                   (UUID   => UUID,
                                    Turn_N => Turns_Rendered,
                                    Step_N => 0);
                              end if;
                              In_Turn       := True;
                              Saw_Asst_Text := False;
                              Turn_Context := 0;
                              Turn_Output  := 0;
                              Turn_Context_Known := False;
                              Turn_Output_Known  := False;
                              Call_Cache_Read  :=
                                (Known => False, Value => 0);
                              Call_Cache_Input :=
                                (Known => False, Value => 0);
                              Call_In_Turn  := 0;
                              Turn_Step     := 0;
                              Turn_Stop     := Null_Unbounded_String;
                           end if;
                           declare
                              Text : Unbounded_String;
                              Images : LLM.Types.User_Images.Vector;
                              Total : Natural := 0;
                           begin
                              if Msg.Has_Field ("content") and then
                                Msg.Get ("content").Kind = JSON_Array_Type
                              then
                                 declare
                                    Content : constant JSON_Array := Msg.Get ("content");
                                 begin
                                    for I in 1 .. Length (Content) loop
                                       declare
                                          Block : constant JSON_Value := Get (Content, I);
                                          Kind : constant String := Get_String (Block, "type");
                                       begin
                                          if Kind = "text" then
                                             if Length (Text) /= 0 then
                                                Append (Text, ASCII.LF);
                                             end if;
                                             Append (Text, Get_String (Block, "text"));
                                          elsif Kind = "image" then
                                             if Natural (Images.Length) >= LLM.User_Images.Max_Count then
                                                raise LLM.User_Images.Invalid_Image;
                                             end if;
                                             declare
                                                Image : constant LLM.Types.User_Image :=
                                                  LLM.User_Images.From_JSON (Block);
                                             begin
                                                Total := Total + Length (Image.PNG);
                                                if Total > LLM.User_Images.Max_Turn then
                                                   raise LLM.User_Images.Invalid_Image;
                                                end if;
                                                Images.Append (Image);
                                             end;
                                          end if;
                                       end;
                                    end loop;
                                 end;
                              end if;
                              declare
                                 Trimmed : constant String := Ada.Strings.Fixed.Trim
                                   (To_String (Text), Ada.Strings.Both);
                              begin
                                 if not Images.Is_Empty then
                                    Frontend.Begin_Image_Request
                                      (Trimmed, Images,
                                       (if Get_Boolean (Msg, "steering")
                                        then Coyote_App.Frontend.Steer
                                        else Coyote_App.Frontend.Prompt));
                                 elsif Trimmed /= "" then
                                    Frontend.Begin_Request
                                      (Trimmed,
                                       (if Get_Boolean (Msg, "steering")
                                        then Coyote_App.Frontend.Steer
                                        else Coyote_App.Frontend.Prompt));
                                 end if;
                              end;
                           exception
                              when LLM.User_Images.Invalid_Image =>
                                 Frontend.Begin_Request ("[Stored Canvas prompt is invalid]");
                           end;

                           --  Assistant turn
                        elsif Role = "assistant" then
                           declare
                              Provider : constant String     :=
                                Get_String (Msg, "provider");
                              Model_Id : constant String     :=
                                Get_String (Msg, "model");
                              Usage    : constant JSON_Value :=
                                Get_Object (Msg, "usage");
                           begin
                              if Provider'Length > 0
                                and then Model_Id'Length > 0
                              then
                                 Cur_Model :=
                                   To_Unbounded_String
                                     (Provider & "/" & Model_Id);
                              end if;
                              --  Every assistant call replaces the shared
                              --  cache provenance; absent usage must not
                              --  inherit an earlier step's records.
                              Call_Cache_Read  :=
                                (Known => False, Value => 0);
                              Call_Cache_Input :=
                                (Known => False, Value => 0);
                              --  Capture token usage for context restore.
                              if Usage.Kind /= JSON_Null_Type then
                                 declare
                                    Recorded : constant LLM.Types.Usage :=
                                      LLM.Session_Store.Parse_Usage (Usage);
                                    Input_Count   : constant Natural :=
                                      Recorded.Input
                                      + (if Provider = "openai" then 0
                                         else Recorded.Cache_Read)
                                      + (if Provider = "openai" then 0
                                         else Recorded.Cache_Write);
                                    Context_Count : constant Natural :=
                                      Recorded.Context_Tokens;
                                    Output_Count  : constant Natural :=
                                      Recorded.Output;
                                    --  Context falls back to input plus cache
                                    --  counters.  A value is recorded only when
                                    --  the session supplied every field that
                                    --  fallback sums, so absent cache counts
                                    --  are never folded in as zeroes.
                                    Input_Recorded   : constant Boolean :=
                                      Usage.Has_Field ("input");
                                    Cache_Recorded   : constant Boolean :=
                                      Usage.Has_Field ("cacheRead")
                                      and then
                                        Usage.Has_Field ("cacheWrite");
                                    Context_Recorded : constant Boolean :=
                                      Usage.Has_Field ("contextTokens")
                                      or else
                                        (Input_Recorded
                                         and then
                                           (Provider = "openai"
                                            or else Cache_Recorded));
                                    Output_Recorded  : constant Boolean :=
                                      Usage.Has_Field ("output");
                                 begin
                                    Call_Cache_Read  := Recorded_Count
                                      (Recorded.Cache_Read_Known,
                                       Recorded.Cache_Read);
                                    --  Only the normalized contextTokens
                                    --  value feeds cache-input provenance;
                                    --  never the turn-context fallback.
                                    Call_Cache_Input := Recorded_Count
                                      (Context_Count > 0, Context_Count);
                                    Turn_Context :=
                                      (if Context_Count > 0 then Context_Count
                                       else Input_Count);
                                    Turn_Output := Output_Count;
                                    Turn_Context_Known := Context_Recorded;
                                    Turn_Output_Known  := Output_Recorded;
                                    if Input_Count > 0 or else Output_Count > 0
                                    then
                                       Last_Context := Turn_Context;
                                       Last_Input   := Input_Count;
                                       Last_Output  := Output_Count;
                                    end if;
                                 end;
                              end if;
                           end;
                           --  Capture stop reason for footer.
                           Turn_Stop :=
                             To_Unbounded_String
                               (Get_String (Msg, "stopReason"));
                           --  Render content blocks.
                           if Msg.Has_Field ("content")
                             and then Msg.Get ("content").Kind
                               = JSON_Array_Type
                           then
                              declare
                                 Content : constant JSON_Array :=
                                   Msg.Get ("content");
                              begin
                                 for I in 1 .. Length (Content) loop
                                    declare
                                       Block : constant JSON_Value :=
                                         Get (Content, I);
                                       BType : constant String     :=
                                         Get_String (Block, "type");
                                    begin
                                       --  thinking block — render individually
                                       if BType = "thinking" then
                                          Frontend.Begin_Thinking;
                                          Frontend.Append_Thinking
                                            (Get_String (Block, "thinking"));
                                          Frontend.End_Thinking;

                                          --  text block
                                       elsif BType = "text" then
                                          declare
                                             Text : constant String :=
                                               Get_String (Block, "text");
                                          begin
                                             if Text'Length > 0 then
                                                Frontend.Append_Text (Text);
                                                Frontend.End_Text_Block;
                                                Saw_Asst_Text := True;
                                             end if;
                                          end;

                                          --  toolCall block
                                       elsif BType = "toolCall" then
                                          declare
                                             Tool_Id   : constant String :=
                                               Get_String (Block, "id");
                                             Tool_Name : constant String :=
                                               Get_String (Block, "name");
                                             Args      : constant JSON_Value :=
                                               Get_Object (Block, "arguments");
                                             TR : constant Tool_Result_Entry :=
                                               Find_TR (Tool_Id);
                                             Args_Json : constant String :=
                                               (if
                                                  Args.Kind = JSON_Object_Type
                                                then
                                                  Write (Args)
                                                else "{}");
                                             Status    :
                                               Coyote_App.Frontend
                                                 .Tool_End_Status :=
                                               Coyote_App.Frontend.Success;
                                          begin
                                             Call_In_Turn := Call_In_Turn + 1;
                                             if To_String (TR.Id) = "" then
                                                Status :=
                                                  Coyote_App.Frontend
                                                    .Cancelled;
                                             elsif TR.Status
                                               = LLM.Types.Result_Timed_Out
                                             then
                                                Status :=
                                                  Coyote_App.Frontend
                                                    .Timed_Out;
                                             elsif TR.Status
                                               = LLM.Types.Result_Cancelled
                                             then
                                                Status :=
                                                  Coyote_App.Frontend
                                                    .Cancelled;
                                             elsif TR.Is_Err then
                                                Status :=
                                                  Coyote_App.Frontend.Error;
                                             end if;
                                             Frontend.Append_Text
                                               ("" & ASCII.LF);
                                             Frontend.Begin_Tool
                                               (Name             => Tool_Name,
                                                Args_Json        => Args_Json,
                                                Session_Id       => UUID,
                                                Tool_Id          => Tool_Id,
                                                Model => To_String (Cur_Model),
                                                Source_Directory => Work_Dir,
                                                Session_Start =>
                                                  Session_Start,
                                                Turn_Index       =>
                                                  Turns_Rendered + 1,
                                                Call_In_Turn => Call_In_Turn,
                                                Initial_Status => Status);
                                             Frontend.End_Tool
                                               (Tool_Id     => Tool_Id,
                                                Status      => Status,
                                                Result_Text =>
                                                  To_String (TR.Text),
                                                Media_Type  =>
                                                  To_String (TR.Media_Type));
                                          end;
                                       end if;
                                    end;
                                 end loop;

                              end;
                           end if;
                           Frontend.End_Response;
                           if To_String (Turn_Stop) = "toolUse" then
                              Turn_Step := Turn_Step + 1;
                              Frontend.Append_Turn_Footer
                                (Format_Turn_Footer_Display
                                   (Context_Tokens   => Turn_Context,
                                    Output_Tokens    => Turn_Output,
                                    Ctx_Window       => State.Context_Window,
                                    Model_Text       => To_String (Cur_Model),
                                    Stop_Reason_Text => To_String (Turn_Stop),
                                    Is_Step          => True),
                                 Kind    => Coyote_App.Frontend.Step_Footer,
                                 Summary =>
                                   Format_Turn_Summary
                                     (Context_Tokens   => Turn_Context,
                                      Output_Tokens    => Turn_Output,
                                      Ctx_Window       => State.Context_Window,
                                      Model_Text => To_String (Cur_Model),
                                      Stop_Reason_Text =>
                                        To_String (Turn_Stop)),
                                 Data    =>
                                   Replay_Data
                                     (Cache_Read         => Call_Cache_Read,
                                      Cache_Input_Tokens => Call_Cache_Input));
                              Frontend.Append_Fork_Action
                                (UUID   => UUID,
                                 Turn_N => Turns_Rendered + 1,
                                 Step_N => Turn_Step);
                           end if;
                        end if;
                        --  toolResult role: skip (consumed in pass 1).
                     end if;
                  end;
               end if;
            end;
         end loop;
         Ada.Text_IO.Close (File);
      exception
         when Ex : others =>
            if Ada.Text_IO.Is_Open (File) then
               Ada.Text_IO.Close (File);
            end if;
            Ada.Text_IO.Put_Line
              (Ada.Text_IO.Standard_Error,
               "[!] error rendering session history: "
               & Ada.Exceptions.Exception_Message (Ex));
            Frontend.Append_Notice
              (Coyote_App.Frontend.Error,
               "error rendering session history: "
               & Ada.Exceptions.Exception_Message (Ex));
            return;
      end;

      --  Emit footer for the final rendered turn (if any).
      if In_Turn and then Saw_Asst_Text
        and then To_String (Turn_Stop) /= "toolUse"
      then
         Turns_Rendered := Turns_Rendered + 1;
         Frontend.Append_Turn_Footer
           (Format_Turn_Footer_Display
              (Context_Tokens   => Turn_Context,
               Output_Tokens    => Turn_Output,
               Ctx_Window       => State.Context_Window,
               Model_Text       => To_String (Cur_Model),
               Stop_Reason_Text => To_String (Turn_Stop)),
            Summary =>
              Format_Turn_Summary
                (Context_Tokens   => Turn_Context,
                 Output_Tokens    => Turn_Output,
                 Ctx_Window       => State.Context_Window,
                 Model_Text       => To_String (Cur_Model),
                 Stop_Reason_Text => To_String (Turn_Stop)),
            Data    => Final_Replay_Data);
         Frontend.Append_Fork_Action
           (UUID => UUID, Turn_N => Turns_Rendered, Step_N => 0);
         Frontend.Complete_Request (Coyote_App.Frontend.Completed);
      end if;
      --  Restore turn count so subsequent live turns are numbered correctly.
      State.Set_Turn_Count (Turns_Rendered);
      if Last_Input > 0 or else Last_Output > 0 then
         State.Set_Turn_Context_Tokens (Last_Context);
         State.Set_Turn_Tokens (Last_Input, Last_Output);
      end if;
      declare
         Saved_Messages : constant LLM.Types.Message_Vectors.Vector :=
           (if Messages.Is_Empty then LLM.Session_Store.Load_Messages (UUID)
            else Messages);
      begin
         for Msg of reverse Saved_Messages loop
            if Msg.Role = LLM.Types.Assistant
              and then Msg.Stop in LLM.Types.Stop | LLM.Types.Length
                                   | LLM.Types.Tool_Use
            then
               State.Set_Last_Call_Usage (Msg.Tok_Usage);
               exit;
            end if;
         end loop;
         State.Set_Context_Tokens
           (LLM.Compaction.Estimate_Context_Tokens (Saved_Messages));
      end;
      Frontend.Set_Context_Progress
        (Context_Tokens => State.Context_Tokens,
         Context_Window => State.Context_Window);
   end Render_Session_History;

end Coyote_App.History;
