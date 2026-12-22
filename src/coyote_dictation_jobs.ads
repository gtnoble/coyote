--  One background operation per GUI process. No GTK calls on the worker.
with Ada.Strings.Unbounded;
with LLM.Transcription;

package Coyote_Dictation_Jobs is
   type Phase is
     (Idle, Loading_Models, Catalog_Ready, Opening, Recording, Closing,
      Limit_Ready, Checking_Route, Uploading, Canceling, Text_Ready, Failed,
      WAV_Available, Saving, WAV_Saved);

   function Current return Phase;
   procedure Load_Models (Accepted : out Boolean);
   --  Config defaults to production; tests may supply explicit loopback.
   procedure Start
     (Model : String;
      Require_ZDR : Boolean;
      Accepted : out Boolean;
      Config : LLM.Transcription.Client_Config :=
        LLM.Transcription.Default_Client_Config);
   procedure Stop;
   procedure Cancel;
   procedure Save_WAV (Path : String);
   procedure Take_Saved (Message : out Ada.Strings.Unbounded.Unbounded_String);
   --  Thread-safe; reject new jobs, cancel work and discard pending results.
   procedure Shutdown;
   --  New frontend instance; only clears Closed while the worker is idle.
   procedure Reset;
   procedure Take_Catalog (Result : out LLM.Transcription.Refresh_Result);
   procedure Take_Text (Text : out Ada.Strings.Unbounded.Unbounded_String);
   procedure Take_Error (Text : out Ada.Strings.Unbounded.Unbounded_String);

   --  Deterministic result injection for GUI tests; no capture or network.
   procedure Deliver_For_Testing (Text : String);
end Coyote_Dictation_Jobs;
