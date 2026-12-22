with Ada.Text_IO;
with Coyote_Dictation_Capture;
with Interfaces;
with Interfaces.C;

procedure Dictation_Capture_Test is
   use Coyote_Dictation_Capture;
   use type Interfaces.C.int;
   use type Interfaces.Unsigned_64;

   procedure Reset (Mode : Interfaces.C.int)
   with Import, Convention => C, External_Name => "fake_reset";
   procedure Advance (Milliseconds : Interfaces.Unsigned_32)
   with Import, Convention => C, External_Name => "fake_advance";
   procedure Emit (Bytes : Interfaces.C.unsigned)
   with Import, Convention => C, External_Name => "fake_emit";
   procedure Seed_Boundary
   with Import, Convention => C, External_Name => "fake_seed_boundary";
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
      Finish (R);
      raise Program_Error with "Finish unexpectedly returned audio";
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
   pragma Assert (Poll (R) = Inactive);
   Cancel (R);
   Reject_Finish (R);

   for Mode in Interfaces.C.int range 1 .. 7 loop
      Reset (Mode);
      Reject_Start (R);
      pragma Assert (Poll (R) = Inactive);
      pragma Assert (Closed = (if Mode = 7 then 1 else 0));
   end loop;

   Reset (0);
   Start (R);
   pragma Assert (Poll (R) = Waiting_For_Audio);
   Reject_Start (Other);
   Reject_Start (R);
   pragma Assert (Poll (R) = Waiting_For_Audio);
   Emit (4);
   pragma Assert (Poll (R) = Recording);
   Finish (R);
   pragma Assert (WAV_Size (R) = 48);
   pragma Assert
     (Read_WAV (R, 0, 48) = Expected_Header & '4' & Character'Val (16#12#)
      & NUL & NUL);
   pragma Assert (Poll (R) = Inactive and then Closed = 1);
   Cancel (R);

   Reset (0);
   Start (R);
   Reject_Finish (R);
   pragma Assert (Closed = 1);

   Reset (0);
   Start (R);
   Emit (4);
   Cancel (R);
   Cancel (R);
   pragma Assert (Closed = 1 and then Poll (R) = Inactive);
   Reject_Finish (R);

   Reset (0);
   Start (R);
   Advance (2_000);
   pragma Assert (Poll (R) = Stalled);
   Emit (2);
   pragma Assert (Poll (R) = Stalled);
   Reject_Finish (R);

   Reset (0);
   Start (R);
   Emit (2);
   Advance (1_000);
   Emit (2);
   pragma Assert (Poll (R) = Stalled);
   Reject_Finish (R);

   Reset (0);
   Start (R);
   for I in 1 .. 250 loop
      Emit (8_000);
      pragma Assert (Poll (R) = Recording);
      Advance (250);
   end loop;
   Finish (R);
   pragma Assert (WAV_Size (R) = 2_000_044);
   pragma Assert (Read_WAV (R, 44, 2) = '4' & Character'Val (16#12#));
   Cancel (R);

   Reset (0);
   Start (R);
   Seed_Boundary;
   Emit (4);  -- Only the first two bytes fit.
   pragma Assert (Poll (R) = Limit_Reached);
   Emit (3);  -- No late callback can invalidate a completed clip.
   Finish (R);
   pragma Assert (WAV_Size (R) = 4_294_967_302);
   pragma Assert (Read_WAV (R, 4, 4) = Character'Val (254)
                  & (1 .. 3 => Character'Val (255)));
   pragma Assert (Read_WAV (R, 40, 4) = Character'Val (218)
                  & (1 .. 3 => Character'Val (255)));
   pragma Assert (Read_WAV (R, WAV_Size (R) - 2, 2)
                  = '4' & Character'Val (16#12#));
   Cancel (R);

   Reset (0);
   Start (R);
   Emit (262_146);
   pragma Assert (Poll (R) = Overflow);
   Reject_Finish (R);

   Reset (0);
   Start (R);
   Emit (4);
   Emit (3);
   pragma Assert (Poll (R) = Input_Lost);
   Reject_Finish (R);

   Reset (0);
   Start (R);
   Emit (4);
   Disconnect;
   pragma Assert (Poll (R) = Input_Lost);
   Reject_Finish (R);
   pragma Assert (Closed = 1);

   Ada.Text_IO.Put_Line ("SDL2 capture and WAV checks passed (fake device).");
end Dictation_Capture_Test;
