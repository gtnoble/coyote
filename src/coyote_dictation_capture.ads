--  Worker-owned SDL2 microphone capture; no GTK or network activity.
--  Project: coyote

private with Interfaces;
private with System;

package Coyote_Dictation_Capture is

   Max_PCM_Bytes : constant := 1_920_000;

   type Recorder is limited private;
   type Capture_State is
     (Inactive, Waiting_For_Audio, Recording, Input_Lost, Stalled,
      Limit_Reached);

   Capture_Error : exception;

   --  A single worker owns a Recorder and calls all operations, including
   --  Cancel on abandonment. Start and teardown can block; never call them
   --  from GTK or a signal handler. Only one recorder may own SDL audio.
   procedure Start (R : in out Recorder);
   function Status (R : Recorder) return Capture_State;

   --  Disarm and close capture before returning an in-memory WAV. Raise
   --  Capture_Error and close without a WAV on empty or invalid capture.
   function Finish (R : in out Recorder) return String;
   procedure Cancel (R : in out Recorder);

private

   type Recorder is limited record
      Device  : Interfaces.Unsigned_32 := 0;
      Buffer  : System.Address := System.Null_Address;
      Claimed : Boolean := False;
      Audio   : Boolean := False;
   end record;

end Coyote_Dictation_Capture;
