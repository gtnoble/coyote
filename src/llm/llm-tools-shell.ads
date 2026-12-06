--  LLM.Tools.Shell — execute shell commands for the native harness.
--
--  Provides the built-in shell tool descriptor and its JSON-argument
--  executor.  Commands are run via the user's $SHELL (defaulting to
--  /bin/sh when the variable is unset).
--
--  Every execution keeps stdout and stderr on separate pipes.  The text
--  result combines them in arrival order; the capture overload also
--  records each stream independently in a tool-results archive.
--
--  Project: coyote
--  For revision history, see the project version-control log.

with Coyote_Canvas.Import_Service;
with Ada.Strings.Unbounded;
with LLM.Tool_Capture;

package LLM.Tools.Shell is

   --  Return the descriptor for the built-in shell tool.
   function Descriptor return Tool_Descriptor;

   --  Execute the shell tool with Args_Json.
   --
   --  Args_Json must provide a required string field "command" and may
   --  provide an optional string field "description" (ignored by the
   --  executor), an optional string field "stdin" whose value is written to
   --  the command's standard input while reading output, and an optional
   --  string field "media_type".
   --
   --  When "media_type" is non-empty the command's stdout is treated as raw
   --  binary image data.  Only supported image MIME types are accepted;
   --  stdout must have the matching image signature before the bytes are
   --  base64-encoded and returned in Result with Media_Type set.  Image
   --  stdout is retained up to the same 8 MiB source limit used by the
   --  image loader; larger stdout fails validation.  When "media_type" is
   --  absent or empty the tool behaves as plain text (the current default).
   --
   --  When "stdin" is absent or empty the command reads from /dev/null.
   --
   --  A positive "timeout" covers stdin delivery, output capture and child
   --  exit. At expiry the tool sends SIGTERM, waits the configured grace
   --  period if still active, then sends SIGKILL. Timeout and manual abort
   --  return the output captured so far with a termination notice, without
   --  requiring detached output writers to close the pipe. A timeout notice
   --  precedes captured output so it survives a bounded preview. A timeout
   --  of 0 or a missing / non-integer "timeout" field disables the timer
   --  (the default: no per-command time limit).
   --
   --  Result receives combined stdout/stderr text for plain-text commands.
   --  For image commands, Result contains base64-encoded stdout only after
   --  the MIME type and matching image signature have been validated.
   --  Media_Type receives the canonical image MIME type, or an empty
   --  Unbounded_String when absent or when image validation fails.
   type Execution_Status is
     (Completed,
      Failed,
      Timed_Out,
      Aborted);

   --  Is_Error is True when the arguments are invalid or the
   --  command exits non-zero.
   procedure Execute
     (Args_Json       :     String;
      Result          : out Ada.Strings.Unbounded.Unbounded_String;
      Media_Type      : out Ada.Strings.Unbounded.Unbounded_String;
      Is_Error        : out Boolean;
      Abort_Flg       :     access LLM.Tools.Abort_Flag := null;
      Sandbox_Profile :     String                      := "");

   --  Legacy structured executor.
   --
   --  This overload keeps the historical contract required by existing
   --  callers and standalone tests: Result is the combined stdout/stderr
   --  text with no caller-selected preview cap and no archive.  It routes
   --  all executions through the capture implementation with an empty
   --  Archive_Directory and Preview_Limit => Positive'Last.  The executor's
   --  internal 4 MiB absolute safety bound still applies so a runaway
   --  command cannot exhaust memory; that bound is far above the historical
   --  result-size tests.
   procedure Execute_With_Status
     (Args_Json       :     String;
      Result          : out Ada.Strings.Unbounded.Unbounded_String;
      Media_Type      : out Ada.Strings.Unbounded.Unbounded_String;
      Is_Error        : out Boolean;
      Status          : out Execution_Status;
      Abort_Flg       :     access LLM.Tools.Abort_Flag := null;
      Sandbox_Profile :     String := "";
      Canvas_Target   :     Coyote_Canvas.Import_Service.Endpoint :=
        (others => Ada.Strings.Unbounded.Null_Unbounded_String));

   --  Structured executor with bounded preview and stream capture.
   --
   --  Archive_Directory names an existing absolute tool-results directory
   --  for this invocation.  An empty value disables persistence; the
   --  preview is still produced and Capture reports Disabled stream
   --  statuses.  Capture is filled through LLM.Tool_Capture and records the
   --  exact observed bytes and artifact path for stdout and stderr.
   --
   --  Preview_Limit bounds the combined stdout/stderr text retained in
   --  Result.  Bytes beyond the limit continue to the archive but are not
   --  accumulated in memory.  When the preview is shortened, Result ends
   --  with a clearly marked truncation notice. Artifact paths are supplied
   --  separately in Capture. A timeout notice remains at the front.
   --
   --  When argument validation fails before the command is spawned,
   --  Capture is returned with default Disabled streams and zero bytes;
   --  no archive is opened and Result carries the validation error.
   --
   --  Stdout and stderr are always read on separate pipes.  True pipe EOF
   --  is distinguished from forced closure after timeout or abort; the
   --  latter is reported to Finish so partial artifacts are retained and
   --  marked Partial.  Result text still combines both streams in arrival
   --  order.
   --
   --  For image executions, binary stdout never enters the text preview.
   --  It is retained only under the existing 8 MiB image source bound and
   --  is archived byte-exact when persistence is enabled.  Stderr becomes
   --  bounded diagnostics (at most 8 KiB, further limited by
   --  Preview_Limit) and a non-empty diagnostics block appears only on
   --  failure; the successful result remains the base64 payload.
   procedure Execute_With_Status
     (Args_Json         :     String;
      Result            : out Ada.Strings.Unbounded.Unbounded_String;
      Media_Type        : out Ada.Strings.Unbounded.Unbounded_String;
      Is_Error          : out Boolean;
      Status            : out Execution_Status;
      Archive_Directory :     String;
      Preview_Limit     :     Positive;
      Capture           : out LLM.Tool_Capture.Capture_Result;
      Abort_Flg         :     access LLM.Tools.Abort_Flag := null;
      Sandbox_Profile   :     String := "";
      Canvas_Target     :     Coyote_Canvas.Import_Service.Endpoint :=
        (others => Ada.Strings.Unbounded.Null_Unbounded_String));

end LLM.Tools.Shell;
