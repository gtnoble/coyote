--  Coyote_App.Frontend.RPC body.
--
--  The reader task owns inbound socket access.  Prompt and control frames are
--  separated before either consumer can observe them.
--
--  Project: coyote

with GNATCOLL.JSON;
with Coyote_App.Agent_RPC;
with Coyote_App.Agent_RPC.Transport;
with Coyote_App.Utils;
with Coyote_GUI;
with Coyote_Turn_Summaries;

package body Coyote_App.Frontend.RPC is

   use Ada.Strings.Unbounded;
   use GNATCOLL.JSON;
   use Coyote_App.Agent_RPC;
   use Coyote_App.Agent_RPC.Transport;

   protected body Channel_Lock is
      entry Acquire when not Busy is
      begin
         Busy := True;
      end Acquire;

      procedure Release is
      begin
         Busy := False;
      end Release;
   end Channel_Lock;

   protected body Prompt_Mailbox is
      procedure Put (Text : String) is
         Tail : Natural;
      begin
         if not Closed and then Count < Max_Inbound_Depth then
            Tail := (Head - 1 + Count) mod Max_Inbound_Depth + 1;
            Items (Tail) := To_Unbounded_String (Text);
            Count := Count + 1;
         end if;
      end Put;

      procedure Try_Get
        (Text : out Unbounded_String;
         Got  : out Boolean)
      is
      begin
         Got := Count > 0;
         if Got then
            Text := Items (Head);
            Head := Head mod Max_Inbound_Depth + 1;
            Count := Count - 1;
         else
            Text := Null_Unbounded_String;
         end if;
      end Try_Get;

      entry Get (Text : out Unbounded_String)
        when Count > 0 or else Closed
      is
         Got : Boolean;
      begin
         Try_Get (Text, Got);
         if not Got then
            Text := Null_Unbounded_String;
         end if;
      end Get;

      procedure Close is
      begin
         Closed := True;
      end Close;

      function Is_Open return Boolean is (not Closed);
   end Prompt_Mailbox;

   protected body Control_Mailbox is
      procedure Put (Command : Coyote_App.Frontend.Control_Command) is
         Tail : Natural;
      begin
         if not Closed and then Count < Max_Inbound_Depth then
            Tail := (Head - 1 + Count) mod Max_Inbound_Depth + 1;
            Items (Tail) := Command;
            Count := Count + 1;
         end if;
      end Put;

      procedure Try_Get
        (Command : out Coyote_App.Frontend.Control_Command;
         Got     : out Boolean)
      is
      begin
         Got := Count > 0;
         if Got then
            Command := Items (Head);
            Head := Head mod Max_Inbound_Depth + 1;
            Count := Count - 1;
         else
            Command := (others => <>);
         end if;
      end Try_Get;

      procedure Close is
      begin
         Closed := True;
      end Close;

      function Is_Open return Boolean is (not Closed);
   end Control_Mailbox;

   function Parse_Control
     (Value : Frame; Command : out Coyote_App.Frontend.Control_Command)
     return Boolean
   is
      Parsed : Read_Result;
   begin
      Command := (others => <>);
      case Value.Command_Name is
         when Stop =>
            Command.Kind := Coyote_App.Frontend.Control_Stop;
         when Pause =>
            Command.Kind := Coyote_App.Frontend.Control_Pause;
         when Resume =>
            Command.Kind := Coyote_App.Frontend.Control_Resume;
         when Abort_Tool =>
            Parsed := Read (To_String (Value.Payload_Json));
            if not Parsed.Success
              or else not Parsed.Value.Has_Field ("toolId")
              or else Parsed.Value.Get ("toolId").Kind /= JSON_String_Type
            then
               return False;
            end if;
            Command.Kind := Coyote_App.Frontend.Control_Abort_Tool;
            Command.Tool_Id :=
              To_Unbounded_String
                (Coyote_App.Utils.Get_String (Parsed.Value, "toolId"));
            if Parsed.Value.Has_Field ("message")
              and then Parsed.Value.Get ("message").Kind = JSON_String_Type
            then
               Command.Abort_Message :=
                 To_Unbounded_String
                   (Coyote_App.Utils.Get_String (Parsed.Value, "message"));
            end if;
         when Set_Sandbox =>
            Parsed := Read (To_String (Value.Payload_Json));
            if not Parsed.Success
              or else not Parsed.Value.Has_Field ("profile")
              or else Parsed.Value.Get ("profile").Kind /= JSON_String_Type
            then
               return False;
            end if;
            Command.Kind := Coyote_App.Frontend.Control_Set_Sandbox;
            Command.Sandbox_Profile :=
              To_Unbounded_String
                (Coyote_App.Utils.Get_String (Parsed.Value, "profile"));
         when Shutdown =>
            Command.Kind := Coyote_App.Frontend.Control_Shutdown;
         when Prompt | Steer =>
            return False;
      end case;
      return True;
   end Parse_Control;

   procedure Parse_Prompt (Value : Frame; State : Reader_State_Access) is
      Parsed : constant Read_Result := Read (To_String (Value.Payload_Json));
   begin
      if Parsed.Success and then Parsed.Value.Has_Field ("text")
        and then Parsed.Value.Get ("text").Kind = JSON_String_Type
      then
         State.all.Prompts.Put
           (Coyote_App.Utils.Get_String (Parsed.Value, "text"));
      end if;
   end Parse_Prompt;

   --  The caller holds Channel_Guard, which serializes event numbers and
   --  keeps the queued receipt ahead of an agent-task application receipt.
   procedure Emit_Locked
     (State : Reader_State_Access; Name : Event_Kind; Data : JSON_Value)
   is
   begin
      Send_Frame
        (State.Channel,
         Make_Event
           (Agent_Id     => To_String (State.Agent_Id),
            Sequence     => State.Next_Sequence,
            Event_Name   => Name,
            Payload_Json => Write (Data)));
      State.Next_Sequence := State.Next_Sequence + 1;
   end Emit_Locked;

   function Receipt (Request_Id, Status, Reason : String) return JSON_Value is
      Data : constant JSON_Value := Create_Object;
   begin
      Data.Set_Field ("requestId", Request_Id);
      Data.Set_Field ("status", Status);
      if Reason'Length > 0 then
         Data.Set_Field ("reason", Reason);
      end if;
      return Data;
   end Receipt;

   procedure Accept_Steering (Value : Frame; State : Reader_State_Access) is
      use type LLM.Steering.Submission;
      Parsed : constant Read_Result := Read (To_String (Value.Payload_Json));
      Result : LLM.Steering.Submission;
   begin
      if Value.Agent_Id /= State.Agent_Id or else not Parsed.Success then
         return;
      end if;
      State.Channel_Guard.Acquire;
      begin
         if Parsed.Value.Has_Field ("images") then
            Emit_Locked
              (State, Steer_Result,
               Receipt
                 (To_String (Value.Request_Id), "rejected",
                  "Image steering is not supported for virtual agents."));
         else
            State.Steering.Submit
              ((Request_Id => Value.Request_Id,
                Text => To_Unbounded_String
                  (Coyote_App.Utils.Get_String (Parsed.Value, "text")),
                Images => LLM.Types.User_Images.Empty_Vector), Result);
            Emit_Locked
              (State, Steer_Result,
               Receipt
                 (To_String (Value.Request_Id),
                  (if Result = LLM.Steering.Queued then "queued" else "rejected"),
                  LLM.Steering.Rejection_Reason (Result)));
         end if;
         State.Channel_Guard.Release;
      exception
         when others =>
            State.Channel_Guard.Release;
            raise;
      end;
   end Accept_Steering;

   task body Reader_Task is
      Value    : Frame;
      Status   : Receive_Status;
      Error    : Unbounded_String;
      Ready    : Boolean;
      Received : Boolean := False;
      Stop_Now : Boolean := False;
   begin
      accept Start;
      Reader_Loop :
      loop
         select
            accept Stop do
               Stop_Now := True;
            end Stop;
         or
            delay 0.01;
            exit Reader_Loop when Stop_Now;
            State.all.Channel_Guard.Acquire;
            begin
               Received := Receive_Frame
                 (State.all.Channel, Value, Status, Error,
                  Timeout => 0.01, Ready => Ready);
               State.all.Channel_Guard.Release;
            exception
               when others =>
                  State.all.Channel_Guard.Release;
                  exit Reader_Loop;
            end;
            if not Received then
               --  An idle timeout leaves Value unchanged; never dispatch the
               --  previous frame again.  Exit on peer close or receive error.
               exit Reader_Loop when Ready or else Length (Error) > 0;
            elsif Value.Kind = Command then
               if Value.Command_Name = Steer then
                  Accept_Steering (Value, State);
               elsif Value.Command_Name = Prompt then
                  Parse_Prompt (Value, State);
               else
                  declare
                     Command : Coyote_App.Frontend.Control_Command;
                  begin
                     if Parse_Control (Value, Command) then
                        if Command.Kind =
                          Coyote_App.Frontend.Control_Shutdown
                        then
                           State.all.Prompts.Close;
                        end if;
                        State.all.Controls.Put (Command);
                     end if;
                  end;
               end if;
            end if;
         end select;
      end loop Reader_Loop;
      State.all.Prompts.Close;
      State.all.Controls.Close;
   exception
      when others =>
         State.all.Prompts.Close;
         State.all.Controls.Close;
   end Reader_Task;

   procedure Emit (F : in out Instance; Name : Event_Kind; Data : JSON_Value)
   is
   begin
      if F.State = null then
         return;
      end if;
      F.State.all.Channel_Guard.Acquire;
      begin
         Emit_Locked (F.State, Name, Data);
         F.State.all.Channel_Guard.Release;
      exception
         when others =>
            F.State.all.Channel_Guard.Release;
            raise;
      end;
   end Emit;

   function Object return JSON_Value is
   begin
      return Create_Object;
   end Object;

   procedure Create
     (F               : in out Instance;
      Endpoint        :        String;
      Agent_Id        :        String;
      Parent_Agent_Id :        String := "";
      Label           :        String := "subagent")
   is
   begin
      F.State := new Reader_State;
      Connect (F.State.all.Channel, Endpoint);
      F.Agent_Id := To_Unbounded_String (Agent_Id);
      F.State.Agent_Id := F.Agent_Id;
      F.Is_Terminated := False;
      F.Terminal_State := Completed;
      F.State.all.Channel_Guard.Acquire;
      begin
         Send_Frame
           (F.State.all.Channel,
            Make_Handshake
              (Agent_Id => Agent_Id,
               Parent_Agent_Id => Parent_Agent_Id,
               Label => Label));
         F.State.all.Channel_Guard.Release;
      exception
         when others =>
            F.State.all.Channel_Guard.Release;
            raise;
      end;
      F.Reader := new Reader_Task (F.State);
      F.Reader.Start;
   end Create;

   overriding procedure Set_Source_Directory
     (F : in out Instance; Directory : String)
   is
      Data : constant JSON_Value := Object;
   begin
      Data.Set_Field ("directory", Directory);
      Emit (F, Source_Directory, Data);
   end Set_Source_Directory;

   overriding procedure Set_Status (F : in out Instance; Text : String) is
      Data : constant JSON_Value := Object;
   begin
      Data.Set_Field ("text", Text);
      Emit (F, Status, Data);
   end Set_Status;

   overriding procedure Set_Status_Snapshot
     (F          : in out Instance;
      Text       :        String;
      Snapshot   :        Coyote_GUI.Status_Snapshot;
      Plain_Text :        String)
   is
      pragma Unreferenced (Plain_Text);
      Data   : constant JSON_Value := Object;
      Nested : constant JSON_Value := Object;
   begin
      Nested.Set_Field ("currentModel", To_String (Snapshot.Current_Model));
      Nested.Set_Field ("thinking", To_String (Snapshot.Thinking));
      Nested.Set_Field ("sandbox", To_String (Snapshot.Sandbox));
      Nested.Set_Field
        ("workingDirectory", To_String (Snapshot.Working_Directory));
      Nested.Set_Field ("sessionId", To_String (Snapshot.Session_Id));
      Nested.Set_Field ("toolsRunning", Integer (Snapshot.Tools_Running));
      Nested.Set_Field ("toolsDone", Integer (Snapshot.Tools_Done));
      if Snapshot.Cache_Read.Known then
         Nested.Set_Field ("cacheRead", Integer (Snapshot.Cache_Read.Value));
         Nested.Set_Field ("lastCallInput", Integer (Snapshot.Last_Call_Input));
      end if;
      Data.Set_Field ("text", Text);
      Data.Set_Field ("snapshot", Nested);
      Emit (F, Status, Data);
   end Set_Status_Snapshot;

   overriding procedure Set_Context_Progress
     (F              : in out Instance;
      Context_Tokens :        Natural;
      Context_Window :        Natural)
   is
      Data : constant JSON_Value := Object;
   begin
      Data.Set_Field ("contextTokens", Integer (Context_Tokens));
      Data.Set_Field ("contextWindow", Integer (Context_Window));
      Emit (F, Context_Update, Data);
   end Set_Context_Progress;

   overriding procedure Set_Mode
     (F : in out Instance; Mode : Coyote_App.Frontend.Run_Mode)
   is
      Data : constant JSON_Value := Object;
   begin
      Data.Set_Field ("mode",
         (case Mode is
            when Coyote_App.Frontend.Idle => "idle",
            when Coyote_App.Frontend.Running => "running",
            when Coyote_App.Frontend.Armed => "armed",
            when Coyote_App.Frontend.Paused => "paused"));
      Emit (F, Coyote_App.Agent_RPC.Mode, Data);
   end Set_Mode;

   overriding procedure Begin_Request
     (F    : in out Instance;
      Text :        String;
      Kind :    Coyote_App.Frontend.Request_Kind := Coyote_App.Frontend.Prompt)
   is
      Data : constant JSON_Value := Object;
   begin
      Data.Set_Field ("text", Text);
      Data.Set_Field
        ("kind",
         (if Kind = Coyote_App.Frontend.Steer then "steer" else "prompt"));
      Emit (F, Request_Start, Data);
   end Begin_Request;

   overriding procedure Append_Text (F : in out Instance; Text : String) is
      Data : constant JSON_Value := Object;
   begin
      Data.Set_Field ("text", Text);
      Emit (F, Text_Delta, Data);
   end Append_Text;

   overriding procedure End_Text_Block (F : in out Instance) is
      Data : constant JSON_Value := Object;
   begin
      Emit (F, Text_End, Data);
   end End_Text_Block;

   overriding procedure End_Response (F : in out Instance) is
      Data : constant JSON_Value := Object;
   begin
      Emit (F, Coyote_App.Agent_RPC.End_Response, Data);
   end End_Response;

   overriding procedure End_Step (F : in out Instance) is
      Data : constant JSON_Value := Object;
   begin
      Emit (F, Coyote_App.Agent_RPC.End_Step, Data);
   end End_Step;

   overriding procedure Begin_Thinking (F : in out Instance) is
      Data : constant JSON_Value := Object;
   begin
      Emit (F, Thinking_Start, Data);
   end Begin_Thinking;

   overriding procedure Append_Thinking (F : in out Instance; Text : String) is
      Data : constant JSON_Value := Object;
   begin
      Data.Set_Field ("text", Text);
      Emit (F, Thinking_Delta, Data);
   end Append_Thinking;

   overriding procedure End_Thinking (F : in out Instance) is
      Data : constant JSON_Value := Object;
   begin
      Emit (F, Thinking_End, Data);
   end End_Thinking;

   overriding procedure Begin_Tool
     (F                : in out Instance;
      Name             :        String;
      Args_Json        :        String;
      Session_Id       :        String;
      Tool_Id          :        String;
      Model            :        String                          := "";
      Source_Directory :        String                          := "";
      Session_Start    :        String                          := "";
      Turn_Index       :        Positive                        := 1;
      Call_In_Turn     :        Positive                        := 1;
      Initial_Status   :        Coyote_App.Frontend.Tool_Status :=
        Coyote_App.Frontend.Running)
   is
      Data : constant JSON_Value := Object;
   begin
      Data.Set_Field ("name", Name);
      declare
         Parsed : constant Read_Result := Read (Args_Json);
      begin
         if not Parsed.Success or else Parsed.Value.Kind /= JSON_Object_Type
         then
            Data.Set_Field ("args", Args_Json);
         else
            Data.Set_Field ("args", Parsed.Value);
         end if;
      end;
      Data.Set_Field ("sessionId", Session_Id);
      Data.Set_Field ("toolId", Tool_Id);
      Data.Set_Field ("model", Model);
      Data.Set_Field ("sourceDirectory", Source_Directory);
      Data.Set_Field ("sessionStart", Session_Start);
      Data.Set_Field ("turn", Integer (Turn_Index));
      Data.Set_Field ("call", Integer (Call_In_Turn));
      Data.Set_Field ("status",
         (case Initial_Status is
            when Coyote_App.Frontend.Queued => "queued",
            when Coyote_App.Frontend.Running => "running",
            when Coyote_App.Frontend.Success => "success",
            when Coyote_App.Frontend.Error => "error",
            when Coyote_App.Frontend.Timed_Out => "timed_out",
            when Coyote_App.Frontend.Cancelled => "cancelled"));
      Emit (F, Tool_Start, Data);
   end Begin_Tool;

   overriding procedure Set_Tool_Status
     (F       : in out Instance;
      Tool_Id :        String;
      Status  :        Coyote_App.Frontend.Tool_Status)
   is
      Data : constant JSON_Value := Object;
   begin
      Data.Set_Field ("toolId", Tool_Id);
      Data.Set_Field ("status",
         (case Status is
            when Coyote_App.Frontend.Queued => "queued",
            when Coyote_App.Frontend.Running => "running",
            when Coyote_App.Frontend.Success => "success",
            when Coyote_App.Frontend.Error => "error",
            when Coyote_App.Frontend.Timed_Out => "timed_out",
            when Coyote_App.Frontend.Cancelled => "cancelled"));
      Emit (F, Coyote_App.Agent_RPC.Tool_Status, Data);
   end Set_Tool_Status;

   overriding procedure End_Tool
     (F           : in out Instance;
      Tool_Id     :        String;
      Status      :        Coyote_App.Frontend.Tool_End_Status;
      Result_Text :        String := "";
      Media_Type  :        String := "")
   is
      Data : constant JSON_Value := Object;
   begin
      Data.Set_Field ("toolId", Tool_Id);
      Data.Set_Field ("result", Result_Text);
      Data.Set_Field ("mediaType", Media_Type);
      Data.Set_Field ("status",
         (case Status is
            when Coyote_App.Frontend.Success => "success",
            when Coyote_App.Frontend.Error => "error",
            when Coyote_App.Frontend.Timed_Out => "timed_out",
            when Coyote_App.Frontend.Cancelled => "cancelled"));
      Emit (F, Tool_End, Data);
   end End_Tool;

   overriding procedure Append_Turn_Footer
     (F       : in out Instance;
      Text    :        String;
      Kind    :        Coyote_App.Frontend.Footer_Kind :=
        Coyote_App.Frontend.Final_Footer;
      Summary :        String                          := "";
      Data    :        Coyote_Turn_Summaries.Snapshot :=
        (others => <>))
   is
      Payload : constant JSON_Value := Object;
   begin
      Payload.Set_Field ("text", Text);
      Payload.Set_Field ("summary", Summary);
      Payload.Set_Field
        ("kind",
         (if Kind = Coyote_App.Frontend.Step_Footer then "step" else "final"));
      --  The metrics object is optional.  A known zero is emitted; an
      --  unknown count is omitted so receivers can distinguish the two.
      if Data.Available then
         declare
            Metrics : constant JSON_Value := Object;
         begin
            if Data.Context_Tokens.Known then
               Metrics.Set_Field
                 ("contextTokens", Long_Integer (Data.Context_Tokens.Value));
            end if;
            if Data.Context_Window.Known then
               Metrics.Set_Field
                 ("contextWindow", Long_Integer (Data.Context_Window.Value));
            end if;
            if Data.Output_Tokens.Known then
               Metrics.Set_Field
                 ("outputTokens", Long_Integer (Data.Output_Tokens.Value));
            end if;
            if Data.Turn_Cost_Dmil.Known then
               Metrics.Set_Field
                 ("turnCostDmil", Long_Integer (Data.Turn_Cost_Dmil.Value));
            end if;
            if Data.Session_Cost_Dmil.Known then
               Metrics.Set_Field
                 ("sessionCostDmil",
                  Long_Integer (Data.Session_Cost_Dmil.Value));
            end if;
            if Coyote_Turn_Summaries.Has_Cache_Reuse (Data) then
               Metrics.Set_Field
                 ("cacheRead", Long_Integer (Data.Cache_Read.Value));
               Metrics.Set_Field
                 ("cacheInputTokens",
                  Long_Integer (Data.Cache_Input_Tokens.Value));
            end if;
            Metrics.Set_Field ("modelText", To_String (Data.Model_Text));
            Metrics.Set_Field
              ("stopReasonText", To_String (Data.Stop_Reason_Text));
            Payload.Set_Field ("metrics", Metrics);
         end;
      end if;
      Emit (F, Footer, Payload);
   end Append_Turn_Footer;

   overriding procedure Complete_Request
     (F : in out Instance; Status : Coyote_App.Frontend.Completion_Status)
   is
      Data : constant JSON_Value := Object;
   begin
      Data.Set_Field ("status",
         (case Status is
            when Coyote_App.Frontend.Completed => "completed",
            when Coyote_App.Frontend.Aborted => "aborted",
            when Coyote_App.Frontend.Failed => "failed"));
      F.Terminal_State :=
        (case Status is
           when Coyote_App.Frontend.Completed => Completed,
           when Coyote_App.Frontend.Aborted => Aborted,
           when Coyote_App.Frontend.Failed => Failed);
      Emit (F, Request_End, Data);
   end Complete_Request;

   overriding procedure Append_Fork_Action
     (F      : in out Instance;
      UUID   :        String;
      Turn_N :        Positive;
      Step_N :        Natural := 0)
   is
      Data : constant JSON_Value := Object;
   begin
      Data.Set_Field ("uuid", UUID);
      Data.Set_Field ("turn", Integer (Turn_N));
      Data.Set_Field ("step", Integer (Step_N));
      Emit (F, Fork_Action, Data);
   end Append_Fork_Action;

   overriding procedure Append_Notice
     (F    : in out Instance;
      Kind :        Coyote_App.Frontend.Notice_Kind;
      Text :        String)
   is
      Data : constant JSON_Value := Object;
   begin
      Data.Set_Field ("text", Text);
      Data.Set_Field ("severity",
         (case Kind is
            when Coyote_App.Frontend.Info => "info",
            when Coyote_App.Frontend.Warning => "warning",
            when Coyote_App.Frontend.Error => "error"));
      Emit (F, Notice, Data);
   end Append_Notice;

   overriding procedure Show_Detail
     (F : in out Instance; Title : String; Content : String)
   is
      Data : constant JSON_Value := Object;
   begin
      Data.Set_Field ("title", Title);
      Data.Set_Field ("content", Content);
      Emit (F, Session_Info, Data);
   end Show_Detail;

   overriding function Has_Control_Channel (F : Instance) return Boolean is
   begin
      return F.State /= null and then F.State.Controls.Is_Open;
   end Has_Control_Channel;

   overriding function Read_Control
     (F : in out Instance;
      Command : out Coyote_App.Frontend.Control_Command)
      return Boolean
   is
      Got : Boolean;
   begin
      Command := (others => <>);
      if F.State = null then
         return False;
      end if;
      F.State.Controls.Try_Get (Command, Got);
      return Got;
   end Read_Control;

   overriding function Read_Prompt (F : in out Instance) return String is
      Text : Unbounded_String;
   begin
      if F.State = null then
         return "";
      end if;
      F.State.Prompts.Get (Text);
      return To_String (Text);
   end Read_Prompt;

   overriding function Steering_Inbox (F : in out Instance)
      return access LLM.Steering.Inbox is
   begin
      return (if F.State = null then null else F.State.Steering'Access);
   end Steering_Inbox;

   overriding procedure Report_Steering
     (F          : in out Instance;
      Request_Id : String;
      Status     : LLM.Steering.Delivery_Status;
      Reason     : String := "") is
   begin
      Emit
        (F, Steer_Result,
         Receipt
           (Request_Id,
            (case Status is
                when LLM.Steering.Applied  => "applied",
                when LLM.Steering.Rejected => "rejected"),
            Reason));
   end Report_Steering;

   overriding procedure Shutdown (F : in out Instance) is
   begin
      if F.Reader /= null then
         F.Reader.Stop;
      end if;
      if F.State /= null then
         F.State.all.Prompts.Close;
         F.State.all.Controls.Close;
         F.State.all.Channel_Guard.Acquire;
         begin
            if not F.Is_Terminated then
               Send_Frame
                 (F.State.all.Channel,
                  Make_Terminal
                    (Agent_Id => To_String (F.Agent_Id),
                     Status => F.Terminal_State,
                     Last_Sequence => F.State.Next_Sequence - 1));
               F.Is_Terminated := True;
            end if;
            Close (F.State.all.Channel);
            F.State.all.Channel_Guard.Release;
         exception
            when others =>
               Close (F.State.all.Channel);
               F.State.all.Channel_Guard.Release;
         end;
      end if;
   end Shutdown;

end Coyote_App.Frontend.RPC;
