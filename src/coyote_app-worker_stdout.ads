--  Coyote_App.Worker_Stdout — JSON records written by worker processes.
--
--  A --subagent worker publishes two stdout records after its cleanup:
--  first a session identity record, then exactly one outcome record.  The
--  helper is shared by the common headless runner, the RPC wrapper, and the
--  GUI one-shot fallback so every frontend produces the same wire shape.
--  Ordinary --one-shot output is not written here and keeps its
--  single-record form.
--
--  Project: coyote
--  For revision history, see the project version-control log.

package Coyote_App.Worker_Stdout is

   --  Write {"type":"session","session_id":...,"session_path":...}.
   --  An empty Session_Id is emitted as JSON null.  Session_Path is
   --  verified here, after caller cleanup: it is emitted only when it
   --  still names an existing ordinary file, otherwise JSON null.
   procedure Write_Session_Record
     (Session_Id   : String;
      Session_Path : String);

   --  Write exactly one of {"output":...} or {"error":...}.  A non-empty
   --  Error_Text takes precedence; when both are empty the record reports
   --  the standard missing-response error.
   procedure Write_Outcome_Record
     (Output_Text : String;
      Error_Text  : String);

   --  Write the worker session record followed by the outcome record.
   --
   --  The two records are written at most once per process: a later call
   --  from an outer exception handler is ignored.  This lets the headless
   --  runner, the GUI fallback, and the RPC wrapper all offer the contract
   --  without risking a duplicate stdout report.
   procedure Write_Subagent_Report
     (Session_Id   : String;
      Session_Path : String;
      Output_Text  : String;
      Error_Text   : String);

   --  Write the worker report from an already-selected one-shot result
   --  object.  The outcome record carries the result's "error" field when
   --  present, otherwise its "output" field, otherwise
   --  Missing_Result_Error, and finally the writer's standard
   --  missing-response error.  This is the shared entry point for the GUI
   --  and headless paths, which each hold the stored result JSON.
   procedure Write_Result_Report
     (Session_Id           : String;
      Session_Path         : String;
      Result_Json          : String;
      Missing_Result_Error : String := "");

   --  Return Path when it names an existing regular file, and "" otherwise.
   --  Write_Session_Record applies this check itself; the function remains
   --  public for callers and tests that need the same decision.
   function Existing_Session_Path (Path : String) return String;

   --  Extract a string field from a stored one-shot result object.
   --  Return "" when the JSON is malformed, is not an object, or lacks the
   --  requested string field.  Used by Write_Result_Report and by callers
   --  that hold the selected result as JSON text.
   function Output_From_Result (Json : String) return String;
   function Error_From_Result (Json : String) return String;

end Coyote_App.Worker_Stdout;
