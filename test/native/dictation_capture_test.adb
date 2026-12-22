with Ada.Text_IO;
with Coyote_Dictation_Capture;
with Interfaces;
with Interfaces.C;

procedure Dictation_Capture_Test is
   use Coyote_Dictation_Capture;
   use type Interfaces.C.int;
   use type Interfaces.C.unsigned;

   procedure Reset (Mode : Interfaces.C.int)
   with Import, Convention => C, External_Name => "fake_reset";
   procedure Advance (Milliseconds : Interfaces.Unsigned_32)
   with Import, Convention => C, External_Name => "fake_advance";
   procedure Emit (Bytes : Interfaces.C.unsigned)
   with Import, Convention => C, External_Name => "fake_emit";
   procedure Disconnect
   with Import, Convention => C, External_Name => "fake_disconnect";
   function Closed return Interfaces.C.int
   with Import, Convention => C, External_Name => "fake_closed";

   procedure Reject_Start (R : in out Recorder);
   procedure Reject_Finish (R : in out Recorder);

   procedure Reject_Start (R : in out Recorder) is
   begin
      Start (R);
      raise Program_Error with "Start unexpectedly succeeded";
   exception
      when Capture_Error => null;
   end Reject_Start;

   procedure Reject_Finish (R : in out Recorder) is
   begin
      declare
         WAV : constant String := Finish (R);
         pragma Unreferenced (WAV);
      begin
         raise Program_Error with "Finish unexpectedly returned audio";
      end;
   exception
      when Capture_Error => null;
   end Reject_Finish;

   R, Other : Recorder;
   NUL : constant Character := Character'Val (0);
   Expected_Header : constant String :=
     "RIFF" & '(' & NUL & NUL & NUL & "WAVEfmt "
     & Character'Val (16) & NUL & NUL & NUL & Character'Val (1) & NUL
     & Character'Val (1) & NUL & Character'Val (16#80#) & '>' & NUL & NUL
     & NUL & '}' & NUL & NUL & Character'Val (2) & NUL
     & Character'Val (16) & NUL & "data" & Character'Val (4) & NUL & NUL
     & NUL;
begin
   pragma Assert (Status (R) = Inactive);
   Cancel (R);
   Reject_Finish (R);

   for Mode in Interfaces.C.int range 1 .. 7 loop
      Reset (Mode);
      Reject_Start (R);
      pragma Assert (Status (R) = Inactive);
      pragma Assert (Closed = (if Mode = 7 then 1 else 0));
   end loop;

   Reset (0);
   Start (R);
   pragma Assert (Status (R) = Waiting_For_Audio);
   Reject_Start (Other);
   Reject_Start (R);
   pragma Assert (Status (R) = Waiting_For_Audio);
   Emit (4);
   pragma Assert (Status (R) = Recording);
   pragma Assert
     (Finish (R) = Expected_Header & '4' & Character'Val (16#12#)
      & NUL & NUL);
   pragma Assert (Status (R) = Inactive and then Closed = 1);

   Reset (0);
   Start (R);
   Reject_Finish (R);
   pragma Assert (Closed = 1);

   Reset (0);
   Start (R);
   Emit (4);
   Cancel (R);
   Cancel (R);
   pragma Assert (Closed = 1 and then Status (R) = Inactive);
   Reject_Finish (R);

   Reset (0);
   Start (R);
   Advance (2_000);
   pragma Assert (Status (R) = Stalled);
   Emit (2);
   pragma Assert (Status (R) = Stalled);
   Reject_Finish (R);

   Reset (0);
   Start (R);
   Emit (2);
   Advance (1_000);
   Emit (2);
   pragma Assert (Status (R) = Stalled);
   Reject_Finish (R);

   Reset (0);
   Start (R);
   Emit (2);
   Advance (60_000);
   pragma Assert (Status (R) = Limit_Reached);
   Reject_Finish (R);

   Reset (0);
   Start (R);
   Emit (Max_PCM_Bytes - 2);
   pragma Assert (Status (R) = Recording);
   Emit (2);
   pragma Assert (Status (R) = Limit_Reached);
   Reject_Finish (R);

   Reset (0);
   Start (R);
   Emit (4);
   Emit (3);
   pragma Assert (Status (R) = Input_Lost);
   Reject_Finish (R);

   Reset (0);
   Start (R);
   Emit (4);
   Disconnect;
   pragma Assert (Status (R) = Input_Lost);
   Reject_Finish (R);
   pragma Assert (Closed = 1);

   Ada.Text_IO.Put_Line ("SDL2 capture and WAV checks passed (fake device).");
end Dictation_Capture_Test;
