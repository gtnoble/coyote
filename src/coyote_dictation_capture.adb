with Interfaces.C;
with Interfaces.C.Strings;

package body Coyote_Dictation_Capture is

   use type Interfaces.C.int;
   use type Interfaces.C.unsigned;
   use type Interfaces.C.Strings.chars_ptr;
   use type Interfaces.Unsigned_32;
   use type Interfaces.Unsigned_64;
   use type System.Address;

   subtype Device_Id is Interfaces.Unsigned_32;
   subtype C_Count is Interfaces.C.unsigned;
   WAV_Header_Size : constant := 44;

   type Audio_Status is (Stopped, Playing, Paused);
   pragma Convention (C, Audio_Status);

   function Audio_Init (Driver : Interfaces.C.char_array)
      return Interfaces.C.int
   with Import, Convention => C, External_Name => "SDL_AudioInit";

   function Current_Driver return Interfaces.C.Strings.chars_ptr
   with Import, Convention => C,
     External_Name => "SDL_GetCurrentAudioDriver";

   procedure Audio_Quit
   with Import, Convention => C, External_Name => "SDL_AudioQuit";

   procedure Pause_Device (Device : Device_Id; Pause : Interfaces.C.int)
   with Import, Convention => C,
     External_Name => "SDL_PauseAudioDevice";

   function Device_Status (Device : Device_Id) return Audio_Status
   with Import, Convention => C,
     External_Name => "SDL_GetAudioDeviceStatus";

   procedure Lock_Device (Device : Device_Id)
   with Import, Convention => C,
     External_Name => "SDL_LockAudioDevice";

   procedure Unlock_Device (Device : Device_Id)
   with Import, Convention => C,
     External_Name => "SDL_UnlockAudioDevice";

   procedure Stop_Device (R : in out Recorder);
   procedure Release_Device (R : in out Recorder);
   function Status (R : Recorder) return Capture_State;
   function Little_Endian
     (Value : Interfaces.Unsigned_64; Bytes : Positive) return String;

   procedure Close_Device (Device : Device_Id)
   with Import, Convention => C,
     External_Name => "SDL_CloseAudioDevice";

   function New_Buffer return System.Address
   with Import, Convention => C, External_Name => "coyote_capture_new";

   procedure Free_Buffer (Buffer : System.Address)
   with Import, Convention => C, External_Name => "coyote_capture_free";

   function Open_Device
     (Buffer : System.Address; Device : access Device_Id)
      return Interfaces.C.int
   with Import, Convention => C, External_Name => "coyote_capture_open";

   procedure Arm (Buffer : System.Address)
   with Import, Convention => C, External_Name => "coyote_capture_arm";

   procedure Disarm (Buffer : System.Address)
   with Import, Convention => C, External_Name => "coyote_capture_disarm";

   function Buffer_State (Buffer : System.Address) return C_Count
   with Import, Convention => C, External_Name => "coyote_capture_state";

   function Buffer_Length (Buffer : System.Address)
      return Interfaces.Unsigned_64
   with Import, Convention => C, External_Name => "coyote_capture_length";

   function Drain (Buffer : System.Address) return Interfaces.C.int
   with Import, Convention => C, External_Name => "coyote_capture_drain";

   function Write_Header (Buffer, Header : System.Address)
      return Interfaces.C.int
   with Import, Convention => C, External_Name => "coyote_capture_header";

   function Read_Bytes
     (Buffer, Target : System.Address; Offset : Interfaces.Unsigned_64;
      Count : C_Count) return Interfaces.C.int
   with Import, Convention => C, External_Name => "coyote_capture_read";

   type Cancel_Callback is access function (Context : System.Address)
     return Interfaces.C.int with Convention => C;

   function Is_Canceled (Context : System.Address) return Interfaces.C.int
   with Convention => C;

   function Export_File
     (Buffer : System.Address; Path : Interfaces.C.char_array;
      Check : Cancel_Callback; Context : System.Address) return Interfaces.C.int
   with Import, Convention => C, External_Name => "coyote_capture_export";

   function Is_Canceled (Context : System.Address) return Interfaces.C.int is
      Check : access function return Boolean;
      for Check'Address use Context;
      pragma Import (Ada, Check);
   begin
      return (if Check.all then 1 else 0);
   exception
      when others => return 1;
   end Is_Canceled;

   --  SDL audio driver initialization is process-global. Do not hold this
   --  protected object across an SDL call or wait for a second recorder.
   protected Owner is
      procedure Claim (Acquired : out Boolean);
      procedure Release;
   private
      Busy : Boolean := False;
   end Owner;

   protected body Owner is
      procedure Claim (Acquired : out Boolean) is
      begin
         Acquired := not Busy;
         Busy := True;
      end Claim;

      procedure Release is
      begin
         Busy := False;
      end Release;
   end Owner;

   procedure Stop_Device (R : in out Recorder) is
   begin
      if R.Device /= 0 then
         Close_Device (R.Device);
         R.Device := 0;
      end if;
   end Stop_Device;

   procedure Release_Device (R : in out Recorder) is
   begin
      Stop_Device (R);
      if R.Audio then
         Audio_Quit;
         R.Audio := False;
      end if;
      if R.Claimed then
         R.Claimed := False;
         Owner.Release;
      end if;
   end Release_Device;

   procedure Cancel (R : in out Recorder) is
   begin
      if R.Buffer /= System.Null_Address then
         Disarm (R.Buffer);
      end if;
      Release_Device (R);
      if R.Buffer /= System.Null_Address then
         Free_Buffer (R.Buffer);
         R.Buffer := System.Null_Address;
      end if;
      R.Size := 0;
   end Cancel;

   procedure Start (R : in out Recorder) is
      Device : aliased Device_Id := 0;
      Code   : Interfaces.C.int;
   begin
      if R.Buffer /= System.Null_Address then
         raise Capture_Error with "A recording is already active.";
      end if;
      Owner.Claim (R.Claimed);
      if not R.Claimed then
         raise Capture_Error with "Another recording is already active.";
      end if;
      begin
         if Current_Driver /= Interfaces.C.Strings.Null_Ptr then
            raise Capture_Error with "SDL audio is already in use.";
         end if;
         if Audio_Init (Interfaces.C.To_C ("pulseaudio")) /= 0 then
            raise Capture_Error with "Cannot connect to PulseAudio. "
              & "Check your sound server or PipeWire PulseAudio service.";
         end if;
         R.Audio := True;
         R.Buffer := New_Buffer;
         if R.Buffer = System.Null_Address then
            raise Capture_Error with "Cannot create the temporary dictation recording.";
         end if;
         Code := Open_Device (Buffer => R.Buffer, Device => Device'Access);
         R.Device := Device;
         case Code is
            when 0 =>
               Arm (R.Buffer);
               Pause_Device (Device => R.Device, Pause => 0);
            when 1 =>
               raise Capture_Error with
                 "Select a non-monitor microphone as your default input.";
            when 2 =>
               raise Capture_Error with
                 "More than one audio input has the default input's name.";
            when others =>
               raise Capture_Error with
                 "Cannot open the default input in the required format.";
         end case;
      exception
         when others =>
            Cancel (R);
            raise;
      end;
   end Start;

   function Status (R : Recorder) return Capture_State is
   begin
      if R.Device = 0 then
         return Inactive;
      elsif Device_Status (R.Device) /= Playing then
         return Input_Lost;
      end if;
      case Buffer_State (R.Buffer) is
         when 0      => return Waiting_For_Audio;
         when 1      => return Recording;
         when 2      => return Stalled;
         when 3      => return Limit_Reached;
         when 5      => return Overflow;
         when others => return Input_Lost;
      end case;
   end Status;

   function Poll (R : in out Recorder) return Capture_State is
      State : constant Capture_State := Status (R);
   begin
      if State in Recording | Limit_Reached and then Drain (R.Buffer) /= 0 then
         raise Capture_Error with "Cannot write the temporary dictation WAV.";
      end if;
      return State;
   end Poll;

   function Little_Endian
     (Value : Interfaces.Unsigned_64; Bytes : Positive)
      return String
   is
      Result : String (1 .. Bytes);
      Rest   : Interfaces.Unsigned_64 := Value;
   begin
      for Byte of Result loop
         Byte := Character'Val (Rest mod 256);
         Rest := Rest / 256;
      end loop;
      return Result;
   end Little_Endian;

   function WAV_Header (Size : Interfaces.Unsigned_64) return String is
     ("RIFF" & Little_Endian (Size + 36, 4) & "WAVEfmt "
      & Little_Endian (16, 4) & Little_Endian (1, 2)
      & Little_Endian (1, 2) & Little_Endian (16_000, 4)
      & Little_Endian (32_000, 4) & Little_Endian (2, 2)
      & Little_Endian (16, 2) & "data" & Little_Endian (Size, 4));

   procedure Finish (R : in out Recorder) is
      State : Capture_State;
   begin
      if R.Size /= 0 then
         return;
      elsif R.Device = 0 then
         raise Capture_Error with "No recording is active.";
      end if;
      Disarm (R.Buffer);
      --  A callback already inside the audio lock may still publish data.
      Lock_Device (R.Device);
      begin
         State := Status (R);
      exception
         when others =>
            Unlock_Device (R.Device);
            raise;
      end;
      Unlock_Device (R.Device);
      Release_Device (R);
      case State is
         when Recording | Limit_Reached => null;
         when Waiting_For_Audio =>
            raise Capture_Error with "No microphone audio was captured.";
         when Overflow =>
            raise Capture_Error with "Disk writing fell behind audio capture.";
         when others =>
            raise Capture_Error with "Microphone capture was interrupted.";
      end case;
      if Drain (R.Buffer) /= 0 then
         raise Capture_Error with "Cannot write the temporary dictation WAV.";
      end if;
      declare
         Count : constant Interfaces.Unsigned_64 := Buffer_Length (R.Buffer);
      begin
         if Count = 0 or else Count > Max_PCM_Bytes or else Count mod 2 /= 0
         then
            raise Capture_Error with "No valid microphone audio captured.";
         end if;
         declare
            Header : constant String := WAV_Header (Count);
         begin
            if Write_Header (R.Buffer, Header'Address) /= 0 then
               raise Capture_Error with "Cannot finalize the dictation WAV.";
            end if;
         end;
         R.Size := WAV_Header_Size + Count;
      end;
   exception
      when others =>
         Cancel (R);
         raise;
   end Finish;

   function WAV_Size (R : Recorder) return Interfaces.Unsigned_64 is (R.Size);

   function Read_WAV
     (R : Recorder; Offset : Interfaces.Unsigned_64; Count : Natural)
      return String is
   begin
      if R.Size = 0 or else Offset > R.Size
        or else Interfaces.Unsigned_64 (Count) > R.Size - Offset
      then
         raise Capture_Error with "Invalid dictation WAV read.";
      end if;
      return Result : String (1 .. Count) do
         if Read_Bytes (R.Buffer, Result'Address, Offset, C_Count (Count)) /= 0
         then
            raise Capture_Error with "Cannot read the temporary dictation WAV.";
         end if;
      end return;
   end Read_WAV;

   procedure Export_WAV
     (R : Recorder; Path : String;
      Canceled : not null access function return Boolean) is
   begin
      if R.Size = 0 or else Path = "" or else
        (for some C of Path => C = ASCII.NUL)
        or else Export_File (R.Buffer, Interfaces.C.To_C (Path),
                            Is_Canceled'Access, Canceled'Address) /= 0
      then
         raise Capture_Error with
           "Cannot save WAV. Choose a new file in a writable folder.";
      end if;
   end Export_WAV;

end Coyote_Dictation_Capture;
