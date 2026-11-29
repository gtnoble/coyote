--  Session_Lister — list coyote sessions for a working directory.
--
--  Reads JSONL files from ~/.coyote/sessions/<encoded-cwd>/
--  and extracts session metadata (UUID, name, date, first-message snippet).
--
--  Project: coyote
--  For revision history, see the project version-control log.

with Ada.Containers.Vectors;
with Ada.Strings.Unbounded;

package Session_Lister is

   SNIPPET_MAX : constant := 60;   --  max runes in the snippet

   type Session_Info is record
      UUID      : Ada.Strings.Unbounded.Unbounded_String;
      Name      : Ada.Strings.Unbounded.Unbounded_String;
      Date      : Ada.Strings.Unbounded.Unbounded_String;
      Snippet   : Ada.Strings.Unbounded.Unbounded_String;
      Parent_Id : Ada.Strings.Unbounded.Unbounded_String;  --  "" = top-level
      Is_Fork   : Boolean := False;  --  True = fork; False = subagent
   end record;

   package Session_Vectors is new Ada.Containers.Vectors
     (Index_Type => Natural, Element_Type => Session_Info);

   --  Encode a working-directory path as a session-directory slug.
   --  "/home/user/proj"  ->  "--home-user-proj--"
   function Encode_Cwd (Cwd : String) return String;

   --  Full path to the session directory for the given Cwd.
   --  Uses $HOME/.coyote/sessions/<Encode_Cwd(Cwd)>.
   function Sessions_Dir (Cwd : String) return String;

   --  Prepare and sync the hierarchy for a new log, returning the resolved
   --  project session directory. HOME must designate an existing directory.
   --  Raises Use_Error on preparation failure or frozen persistence.
   function Prepare_Sessions_Dir (Cwd : String) return String;

   --  Format an ISO-8601 timestamp into "YYYY-MM-DD HH:MM".
   --  Falls back to the raw string if it is too short.
   function Format_Timestamp (Ts : String) return String;

   --  Parse one JSONL session file.
   --  Returns a Session_Info with UUID = "" if parsing fails.
   function Parse_Session_File (Path : String) return Session_Info;

   --  Return all valid sessions for Cwd, newest first.
   function List_Sessions (Cwd : String) return Session_Vectors.Vector;

   --  Print the legacy UUID, name, date and snippet columns to stdout.
   procedure Print_TSV (Cwd : String);

   --  Search every subdirectory of ~/.coyote/sessions/ for a JSONL file
   --  whose filename contains UUID.  Returns the full filesystem path, or ""
   --  if no matching file is found.  Unlike Sessions_Dir / List_Sessions,
   --  this is not restricted to the current working directory, so it can
   --  locate sessions created in other directories.
   function Find_Session_File (UUID : String) return String;

   --  Invalidate the session-file lookup cache.  Call after session
   --  storage is mutated outside the Session_Lister / LLM.Session_Store
   --  write paths (creation, append and fork register their own paths).
   procedure Flush_Cache;

   --  Record a session file that was created or renamed outside
   --  Find_Session_File, so later lookups skip the directory scan.
   procedure Register_Session_File (UUID : String; Path : String);

   --  Test and observability hooks for the lookup cache.
   function Cache_Hits return Natural;
   function Cache_Scans return Natural;

   --  Create a new session JSONL file containing the conversation history
   --  from Source_UUID up to the specified cut point.
   --
   --  When After_Step = 0 (default): the cut point is after After_Turn
   --  complete turns, where a complete turn is one user message plus all
   --  subsequent assistant and tool-result messages up to (but not
   --  including) the next user message.  After_Turn = 1 forks after the
   --  first round-trip.
   --
   --  When After_Step > 0: the cut point is after the After_Step-th
   --  assistant message within turn After_Turn, including all tool results
   --  from that message's batch.  This captures an intermediate fork point
   --  within a multi-step turn.
   --
   --  The new file is written to Sessions_Dir(Target_Cwd) and is named
   --  <new-uuid>.jsonl.  Its header line carries the new UUID and the
   --  current timestamp; a session_info line names it
   --  "Fork of <original-name> @<After_Turn>[/<After_Step>]".
   --
   --  Copied user image records require their saved Canvas revisions. The
   --  fork owns a copy of those revisions, their ancestors, and required
   --  assets, published before the JSONL. Unsent drafts are never copied.
   --
   --  Returns the new UUID on durable publication, "" on failure before
   --  publication. If the new log is visible but its directory could not
   --  be synced, keep it and any Canvas and raise with the new UUID.
   Fork_Publication_Uncertain : exception;

   --  The caller should keep the current session on this exception and
   --  check session listing before retrying the fork.
   function Fork_Session
     (Source_UUID : String;
      After_Turn  : Positive;
      Target_Cwd  : String;
      After_Step  : Natural := 0)
      return String;

end Session_Lister;
