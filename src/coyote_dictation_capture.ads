--  Worker-owned SDL2 microphone capture; no GTK or network activity.
--  Project: coyote

with Interfaces;
private with System;

package Coyote_Dictation_Capture is

   Max_PCM_Bytes : constant := 4_294_967_258;

   type Recorder is limited private;
   type Capture_State is
     (Inactive, Waiting_For_Audio, Recording, Input_Lost, Stalled,
      Limit_Reached, Overflow);

   Capture_Error : exception;

   --  A single worker owns a Recorder and calls all operations, including
   --  Cancel on abandonment. Start and teardown can block; never call them
   --  from GTK or a signal handler. Only one recorder may own SDL audio.
   procedure Start (R : in out Recorder);
   function Poll (R : in out Recorder) return Capture_State;

   --  Close the microphone, drain, and finalize the retained temporary WAV.
   --  Raises Capture_Error and discards empty or interrupted recordings.
   procedure Finish (R : in out Recorder);
   function WAV_Size (R : Recorder) return Interfaces.Unsigned_64;
   function Read_WAV
     (R : Recorder; Offset : Interfaces.Unsigned_64; Count : Natural)
      return String;
   --  Publish a complete WAV at a new destination without overwriting.
   procedure Export_WAV
     (R : Recorder; Path : String;
      Canceled : not null access function return Boolean);
   procedure Cancel (R : in out Recorder);

private

   type Recorder is limited record
      Device  : Interfaces.Unsigned_32 := 0;
      Buffer  : System.Address := System.Null_Address;
      Size    : Interfaces.Unsigned_64 := 0;
      Claimed : Boolean := False;
      Audio   : Boolean := False;
   end record;

end Coyote_Dictation_Capture;
