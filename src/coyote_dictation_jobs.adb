with Ada.Exceptions;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Coyote_Dictation_Capture;
with Interfaces;
with LLM.Tools;

package body Coyote_Dictation_Jobs is
   package Capture renames Coyote_Dictation_Capture;
   use type Capture.Capture_State;
   package Speech renames LLM.Transcription;
   Flag : aliased LLM.Tools.Abort_Flag;

   protected Job is
      procedure Begin_Job
        (Initial : Phase; Model : String; Require_ZDR : Boolean;
         Config : Speech.Client_Config; Accepted : out Boolean);
      entry Next
        (Initial : out Phase; Model : out Unbounded_String;
         Require_ZDR : out Boolean; Config : out Speech.Client_Config);
      function Current return Phase;
      procedure Advance (From, To : Phase);
      procedure Cancel;
      procedure Request_Save (Path : String);
      entry Await_Action (Action : out Phase; Path : out Unbounded_String);
      procedure Take_Error (Value : out Unbounded_String);
      procedure Commit (Allowed : out Boolean);
      procedure Shutdown;
      procedure Reset;
      procedure Catalog (Value : Speech.Refresh_Result);
      procedure Finish (Final : Phase; Value : Unbounded_String);
      procedure Take_Catalog (Value : out Speech.Refresh_Result);
      procedure Take (Final : Phase; Value : out Unbounded_String);
      procedure Test_Deliver (Value : Unbounded_String);
   private
      State : Phase := Idle;
      Pending : Boolean := False;
      Selected : Unbounded_String;
      Selected_ZDR : Boolean := True;
      Selected_Config : Speech.Client_Config := Speech.Default_Client_Config;
      Cached_Models : Speech.Refresh_Result;
      Message : Unbounded_String;
      Destination : Unbounded_String;
      Committed : Boolean := False;
      Closed : Boolean := False;
   end Job;

   protected body Job is
      procedure Begin_Job
        (Initial : Phase; Model : String; Require_ZDR : Boolean;
         Config : Speech.Client_Config; Accepted : out Boolean) is
      begin
         Accepted := State = Idle and then not Closed;
         if Accepted then
            Flag.Clear;
            Committed := False;
            Selected := To_Unbounded_String (Model);
            Selected_ZDR := Require_ZDR;
            Selected_Config := Config;
            State := Initial;
            Pending := True;
         end if;
      end Begin_Job;

      entry Next
        (Initial : out Phase; Model : out Unbounded_String;
         Require_ZDR : out Boolean; Config : out Speech.Client_Config)
        when Pending is
      begin
         Pending := False;
         Initial := State;
         Model := Selected;
         Require_ZDR := Selected_ZDR;
         Config := Selected_Config;
         Selected_Config := Speech.Default_Client_Config;
      end Next;

      function Current return Phase is (State);

      procedure Advance (From, To : Phase) is
      begin
         if State = From then
            State := To;
         end if;
      end Advance;

      procedure Cancel is
      begin
         case State is
            when Idle => null;
            when Catalog_Ready | Failed | Text_Ready | WAV_Saved =>
               State := Idle;
               Cached_Models := (others => <>);
               Message := Null_Unbounded_String;
            when others =>
               State := Canceling;
               Flag.Set;
         end case;
      end Cancel;

      procedure Request_Save (Path : String) is
      begin
         if State = WAV_Available and then not Closed then
            Destination := To_Unbounded_String (Path);
            State := Saving;
         end if;
      end Request_Save;

      entry Await_Action (Action : out Phase; Path : out Unbounded_String)
        when State not in Limit_Ready | WAV_Available is
      begin
         Action := State;
         Path := Destination;
         Destination := Null_Unbounded_String;
      end Await_Action;

      procedure Take_Error (Value : out Unbounded_String) is
      begin
         if State = WAV_Available then
            Value := Message;
            Message := Null_Unbounded_String;
         else
            Take (Failed, Value);
         end if;
      end Take_Error;

      procedure Commit (Allowed : out Boolean) is
      begin
         Allowed := State = Checking_Route and then not Closed;
         if Allowed then
            Committed := True;
            State := Uploading;
         end if;
      end Commit;

      procedure Shutdown is
      begin
         Closed := True;
         Cancel;
      end Shutdown;

      procedure Reset is
      begin
         if State = Idle then
            Closed := False;
         end if;
      end Reset;

      procedure Catalog (Value : Speech.Refresh_Result) is
      begin
         if State = Canceling then
            State := Idle;
         else
            Cached_Models := Value;
            State := Catalog_Ready;
         end if;
      end Catalog;

      procedure Finish (Final : Phase; Value : Unbounded_String) is
      begin
         if State = Canceling then
            Message := (if Committed and then not Closed
              then To_Unbounded_String
                ("Canceled; OpenRouter may already have received audio.")
              else Null_Unbounded_String);
            State := (if Committed and then not Closed then Failed else Idle);
         else
            Message := Value;
            State := Final;
         end if;
      end Finish;

      procedure Take_Catalog (Value : out Speech.Refresh_Result) is
      begin
         Value := (others => <>);
         if State = Catalog_Ready then
            Value := Cached_Models;
            Cached_Models := (others => <>);
            State := Idle;
         end if;
      end Take_Catalog;

      procedure Test_Deliver (Value : Unbounded_String) is
      begin
         if State = Idle and then not Closed then
            Message := Value;
            State := Text_Ready;
         end if;
      end Test_Deliver;

      procedure Take (Final : Phase; Value : out Unbounded_String) is
      begin
         Value := Null_Unbounded_String;
         if State = Final then
            Value := Message;
            Message := Null_Unbounded_String;
            State := Idle;
         end if;
      end Take;
   end Job;

   task Worker is
      entry Wake;
   end Worker;
   task body Worker is
      R : Capture.Recorder;
      Initial : Phase;
      Model : Unbounded_String;
      Require_ZDR : Boolean := True;
      Config : Speech.Client_Config;
      function Before_Upload return Boolean;
      function Before_Upload return Boolean is
         Allowed : Boolean;
      begin
         Job.Commit (Allowed);
         return Allowed;
      end Before_Upload;
      function Read_WAV (Offset : Interfaces.Unsigned_64; Count : Natural)
        return String is (Capture.Read_WAV (R, Offset, Count));

      function Canceled return Boolean is (Flag.Requested);

      procedure Record_And_Transcribe;
      procedure Record_And_Transcribe is
         Reply : Speech.Transcription_Result;
         Action : Phase;
         Path : Unbounded_String;
      begin
         Capture.Start (R);
         Capture_Loop :
         while Job.Current in Opening | Recording loop
            case Capture.Poll (R) is
               when Capture.Recording => Job.Advance (Opening, Recording);
               when Capture.Waiting_For_Audio => null;
               when Capture.Limit_Reached =>
                  Capture.Finish (R);
                  Job.Advance (Opening, Limit_Ready);
                  Job.Advance (Recording, Limit_Ready);
                  exit Capture_Loop;
               when Capture.Overflow =>
                  raise Capture.Capture_Error with
                    "Disk writing fell behind; no audio uploaded.";
               when others =>
                  raise Capture.Capture_Error with
                    "Microphone capture was interrupted; no audio uploaded.";
            end case;
            delay 0.025;
         end loop Capture_Loop;
         Job.Await_Action (Action, Path);
         if Action /= Closing then
            Capture.Cancel (R);
            Job.Finish (Idle, Null_Unbounded_String);
            return;
         end if;
         Capture.Finish (R);
         Job.Advance (Closing, Checking_Route);
         if Job.Current = Checking_Route then
            Speech.Transcribe
              (Capture.WAV_Size (R), Read_WAV'Access, To_String (Model),
               Reply, Flag'Access, Config => Config,
               Before_Upload => Before_Upload'Access,
               Require_ZDR => Require_ZDR);
            if Reply.Ok then
               Capture.Cancel (R);
               Job.Finish (Text_Ready, Reply.Text);
               return;
            end if;
            --  Publish the diagnostic before waiting for Save or Cancel.
            Job.Finish (WAV_Available, Reply.Error_Message);
            Save_Loop : loop
               Job.Await_Action (Action, Path);
               exit Save_Loop when Action /= Saving;
               begin
                  Capture.Export_WAV (R, To_String (Path), Canceled'Access);
                  Capture.Cancel (R);
                  Job.Finish (WAV_Saved, To_Unbounded_String ("WAV saved."));
                  return;
               exception
                  when E : Capture.Capture_Error =>
                     Job.Finish (WAV_Available, To_Unbounded_String
                       (Ada.Exceptions.Exception_Message (E)));
               end;
            end loop Save_Loop;
         end if;
         Capture.Cancel (R);
         if Job.Current = Canceling then
            Job.Finish (Idle, Null_Unbounded_String);
         end if;
      end Record_And_Transcribe;
   begin
      loop
         select
            accept Wake;
         or
            terminate;
         end select;
         Job.Next (Initial, Model, Require_ZDR, Config);
         begin
            case Initial is
               when Loading_Models =>
                  declare
                     Catalog : Speech.Refresh_Result;
                  begin
                     Speech.Discover (Catalog, Flag'Access);
                     Job.Catalog (Catalog);
                  end;
               when Opening => Record_And_Transcribe;
               when others => Job.Finish (Idle, Null_Unbounded_String);
            end case;
         exception
            when E : Capture.Capture_Error =>
               Capture.Cancel (R);
               Job.Finish (Failed, To_Unbounded_String
                 (Ada.Exceptions.Exception_Message (E)));
            when others =>
               Capture.Cancel (R);
               Job.Finish (Failed, To_Unbounded_String
                 ("Dictation could not complete."));
         end;
         Config := Speech.Default_Client_Config;
      end loop;
   end Worker;

   function Current return Phase is (Job.Current);

   procedure Load_Models (Accepted : out Boolean) is
   begin
      Job.Begin_Job
        (Loading_Models, "", True, Speech.Default_Client_Config, Accepted);
      if Accepted then
         Worker.Wake;
      end if;
   end Load_Models;

   procedure Start
     (Model : String;
      Require_ZDR : Boolean;
      Accepted : out Boolean;
      Config : Speech.Client_Config := Speech.Default_Client_Config)
   is
   begin
      Job.Begin_Job (Opening, Model, Require_ZDR, Config, Accepted);
      if Accepted then
         Worker.Wake;
      end if;
   end Start;

   procedure Stop is
   begin
      Job.Advance (Recording, Closing);
      Job.Advance (Limit_Ready, Closing);
   end Stop;

   procedure Cancel is
   begin
      Job.Cancel;
   end Cancel;

   procedure Shutdown is
   begin
      Job.Shutdown;
   end Shutdown;

   procedure Save_WAV (Path : String) is
   begin
      Job.Request_Save (Path);
   end Save_WAV;

   procedure Take_Saved (Message : out Unbounded_String) is
   begin
      Job.Take (WAV_Saved, Message);
   end Take_Saved;

   procedure Reset is
   begin
      Job.Reset;
   end Reset;

   procedure Take_Catalog (Result : out Speech.Refresh_Result) is
   begin
      Job.Take_Catalog (Result);
   end Take_Catalog;
   procedure Take_Text (Text : out Unbounded_String) is
   begin
      Job.Take (Text_Ready, Text);
   end Take_Text;
   procedure Deliver_For_Testing (Text : String) is
   begin
      Job.Test_Deliver (To_Unbounded_String (Text));
   end Deliver_For_Testing;

   procedure Take_Error (Text : out Unbounded_String) is
   begin
      Job.Take_Error (Text);
   end Take_Error;
end Coyote_Dictation_Jobs;
