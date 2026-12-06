--  Coyote_Utils — small utility functions shared across coyote entry points.
--
--  Project: coyote
--  For revision history, see the project version-control log.

package Coyote_Utils is

   function Sanitize_UTF8 (Text : String) return String;

   --  If Path names an existing regular file, read its entire contents and
   --  return them as a String.  Returns "" when Path is empty, does not
   --  exist, or cannot be read.
   function Read_File_If_Exists (Path : String) return String;

   --  Read the entire contents using an independent stream and no line
   --  length limit. Propagates I/O exceptions (including for missing files).
   function Read_Whole_File_Or_Raise (Path : String) return String;

   --  Read the entire contents, or return "" if the file cannot be read.
   function Read_Whole_File (Path : String) return String;

   --  Return the absolute path of the executable image running this process.
   --  The path is resolved once at package elaboration. On Linux, prefer
   --  /proc/self/exe; fall back to the command name when unavailable.
   function Active_Executable_Path return String;

   --  Return the cached executable path only while it names an existing
   --  regular executable file. Never searches PATH at request time.
   function Available_Executable_Path return String;

   --  Quote a value for use as one POSIX shell word.
   function Shell_Quote (Value : String) return String;

   --  Raised for invalid command-line arguments or process environment.
   Bad_Arg_Error : exception;

   --  Read COYOTE_RECURSION_DEPTH as a decimal Natural (absent means 0).
   --  Raise Bad_Arg_Error for an empty, malformed, or out-of-range value.
   function Current_Recursion_Depth return Natural;

   --  Resolve a CLI text argument that may be either a file reference or
   --  inline text.
   --
   --  When Arg begins with '@' the '@' is stripped and the remainder is
   --  treated as a file path; the file contents are read and returned.
   --  Raises Bad_Arg_Error when the path portion is empty, the file does
   --  not exist, or the file cannot be read.
   --
   --  When Arg does not begin with '@' it is returned unchanged as inline
   --  text.
   function Resolve_Text_Arg (Arg : String) return String;

   --  Strip the "coyote-session+" prefix from S if present.
   --  Returns the UUID portion; returns S unchanged if the prefix
   --  is absent.
   --
   --  Examples:
   --    "coyote-session+abc-123" -> "abc-123"
   --    "abc-123"                -> "abc-123"
   --    ""                       -> ""
   function Strip_Session_Prefix (S : String) return String;

end Coyote_Utils;
