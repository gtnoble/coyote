--  LLM.Tool_Capture — per-stream tool-output archives and capture results.
--
--  A shell (or other tool) invocation may retain its stdout and stderr as
--  exact byte artifacts under a caller-supplied tool-results directory.
--  The caller feeds observed bytes with Add as they arrive and calls Finish
--  once the execution stops, stating independently whether each stream
--  reached true pipe EOF or was forcibly closed after a timeout or abort.
--
--  Files are created lazily on the first Add for a stream.  Their names are
--  "stdout.txt" and "stderr.txt"; the content is the exact observed byte
--  sequence, which may be binary when the caller requested image output on
--  stdout.  Finish reports Complete, Partial (forced close with retained
--  bytes), Unavailable (persistence failed) or Disabled (no directory).
--
--  Add and Finish never propagate filesystem failures.  Open treats an empty
--  Directory as no persistence; capture still counts observed bytes.  A
--  failed write deletes that stream's partial file so no silently corrupt
--  artifact remains.  Partial files from a forced close are retained and
--  reported as Partial because their bytes were observed exactly.
--
--  Project: coyote
--  For revision history, see the project version-control log.

with Ada.Strings.Unbounded;
with GNATCOLL.OS.FS;
with GNATCOLL.JSON;

package LLM.Tool_Capture is

   type Stream_Kind is (Stdout, Stderr);

   type Capture_Status is
     (Disabled,
      Complete,
      Partial,
      Unavailable);

   type Stream_Result is record
      Artifact : Ada.Strings.Unbounded.Unbounded_String :=
        Ada.Strings.Unbounded.Null_Unbounded_String;
      --  Absolute path of the retained artifact, or empty when no file was
      --  written (Disabled, Unavailable, or zero observed bytes).
      Bytes    : Long_Long_Integer := 0;
      --  Number of bytes observed on the stream, independent of whether
      --  they could be persisted.
      Status   : Capture_Status := Disabled;
   end record;

   type Capture_Result is record
      Output            : Stream_Result;
      Error_Output      : Stream_Result;
      Preview_Truncated : Boolean := False;
   end record;
   --  The shell executor sets Preview_Truncated after Finish when its
   --  bounded combined text preview omitted captured bytes.

   --  Session sidecar and unique private subdirectory for a single call.
   function Root (Session_Path : String) return String;
   function New_Directory (Root_Path : String) return String;
   function Relative (Capture : Capture_Result) return Capture_Result;
   function Is_Artifact (Name : String) return Boolean;
   function To_JSON (Capture : Capture_Result) return GNATCOLL.JSON.JSON_Value;
   function From_JSON (Value : GNATCOLL.JSON.JSON_Value) return Capture_Result;
   function Header (Capture : Capture_Result) return String;
   function With_Root
     (Capture : Capture_Result; Root_Path : String) return Capture_Result;

   --  Called under the owning session's transaction guard.
   function Copy_Artifact
     (Source_Log, Target_Log, Name : String) return Boolean;
   function Remove (Session_Path : String) return Boolean;

   type Archive is limited private;

   --  Begin a capture under Directory.
   --
   --  An empty Directory disables persistence.  A non-empty directory is
   --  used as supplied; it is not created.  Any streams left open in Target
   --  are closed first.  This procedure never raises for filesystem errors.
   procedure Open (Target : in out Archive; Directory : String);

   --  Record Bytes observed on Stream.
   --
   --  The bytes are written verbatim to the stream artifact when persistence
   --  is enabled and usable.  Filesystem failures are recorded and cause
   --  later Finish to report Unavailable for that stream; they never
   --  propagate.  The observed byte count is updated regardless.
   procedure Add
     (Target : in out Archive;
      Stream : Stream_Kind;
      Bytes  : String);

   --  Close the archive and report each stream.
   --
   --  Stdout_Complete and Stderr_Complete are True only when that stream
   --  reached true pipe EOF.  False means the executor closed the pipe after
   --  a forced termination; any observed bytes already written are retained
   --  and reported as Partial.  Zero-byte streams report Complete or Partial
   --  with an empty Artifact and are not given an empty file.  This procedure
   --  never raises for filesystem errors.
   procedure Finish
     (Target          : in out Archive;
      Stdout_Complete : Boolean;
      Stderr_Complete : Boolean;
      Result          : out Capture_Result);

private

   type Stream_State is record
      Descriptor : GNATCOLL.OS.FS.File_Descriptor :=
        GNATCOLL.OS.FS.Invalid_FD;
      Path       : Ada.Strings.Unbounded.Unbounded_String :=
        Ada.Strings.Unbounded.Null_Unbounded_String;
      Stage      : Ada.Strings.Unbounded.Unbounded_String;
      Bytes      : Long_Long_Integer := 0;
      Failed     : Boolean := False;
   end record;

   type Stream_State_Array is array (Stream_Kind) of Stream_State;

   type Archive is limited record
      Directory : Ada.Strings.Unbounded.Unbounded_String :=
        Ada.Strings.Unbounded.Null_Unbounded_String;
      Enabled   : Boolean := False;
      Usable    : Boolean := False;
      Streams   : Stream_State_Array;
   end record;

end LLM.Tool_Capture;
