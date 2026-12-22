--  Dictation_Worker_Test — exercise the real worker with fake SDL capture.
--  Project: coyote

with Ada.Command_Line;
with Ada.Directories;
with Ada.Real_Time; use Ada.Real_Time;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Coyote_Dictation_Jobs;
with LLM.Transcription;

procedure Dictation_Worker_Test is
   package Jobs renames Coyote_Dictation_Jobs;
   use type Jobs.Phase;

   procedure Wait_For (Expected : Jobs.Phase);

   procedure Wait_For (Expected : Jobs.Phase) is
      Deadline : constant Time := Clock + Seconds (10);
      Message  : Unbounded_String;
   begin
      while Jobs.Current /= Expected loop
         if Jobs.Current = Jobs.Failed then
            Jobs.Take_Error (Message);
            raise Program_Error with To_String (Message);
         elsif Clock >= Deadline then
            raise Program_Error with "Waiting for " & Expected'Image
              & "; worker is " & Jobs.Current'Image;
         end if;
         delay 0.01;
      end loop;
   end Wait_For;

   Config   : LLM.Transcription.Client_Config;
   Accepted : Boolean;
   Text     : Unbounded_String;
   Scenario : constant String := Ada.Command_Line.Argument (2);
   Deadline : constant Time := Clock + Seconds (12);
begin
   --  The harness supplies only a port and a fixture credential. The
   --  subprocess cannot be pointed at a live transcription endpoint.
   Config.Base_Url := To_Unbounded_String
     ("http://127.0.0.1:" & Ada.Command_Line.Argument (1));
   Config.Api_Key := To_Unbounded_String ("fixture-key");
   Jobs.Start (Model       => "safe/model",
               Require_ZDR => True,
               Accepted    => Accepted,
               Config      => Config);
   if not Accepted then
      raise Program_Error with "Worker rejected the test recording";
   end if;
   Wait_For (Jobs.Recording);
   while not Ada.Directories.Exists ("recording-fed") loop
      if Clock >= Deadline then
         raise Program_Error with "Fake device did not feed the WAV";
      end if;
      delay 0.01;
   end loop;
   if Scenario = "cancel" then
      Jobs.Cancel;
      Wait_For (Jobs.Idle);
   else
      Jobs.Stop;
      if Scenario = "refuse" then
         Wait_For (Jobs.WAV_Available);
         Jobs.Take_Error (Text);
         if Ada.Strings.Fixed.Index (To_String (Text), "too large") = 0 then
            raise Program_Error with To_String (Text);
         end if;
         Jobs.Save_WAV ("existing.wav");
         Wait_For (Jobs.WAV_Available);
         Jobs.Take_Error (Text);
         if Length (Text) = 0 then
            raise Program_Error with "Existing output was not rejected";
         end if;
         Jobs.Save_WAV ("saved.wav");
         Wait_For (Jobs.WAV_Saved);
         Jobs.Take_Saved (Text);
      else
         Wait_For (Jobs.Text_Ready);
         Jobs.Take_Text (Text);
         if To_String (Text) /= "fixture transcript" then
            raise Program_Error with "Unexpected transcription result";
         end if;
      end if;
   end if;
   Jobs.Shutdown;
exception
   when others =>
      Jobs.Shutdown;
      raise;
end Dictation_Worker_Test;
