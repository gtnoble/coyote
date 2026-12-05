--  Coyote_App.Dispatch — live LLM event dispatch and window rendering.
--
--  Dispatch_Event maps incoming native LLM events to frontend mutations
--  through the abstract Coyote_App.Frontend.Instance'Class interface.
--  Format_Status builds the legacy status string; Publish_Status carries
--  that text together with a typed Coyote_GUI.Status_Snapshot.
--
--  Project: coyote
--  For revision history, see the project version-control log.

with Coyote_App.Frontend;
with LLM.Events;

package Coyote_App.Dispatch is

   --  Build the status string for the current application state.  The
   --  ephemeral subagent model override (Coyote_App
   --  .Subagent_Model_Override_State) is read from this package's parent
   --  unit and appended when non-empty.
   function Format_Status
     (State : App_State; Extra : String := "ready") return String;

   --  Publish a frontend status update.  Extra is the lifecycle word shown
   --  in the one-line status text ("ready", "running", "paused", and so
   --  on); the same text is supplied to GUI/RPC consumers that prefer it.
   --  The typed snapshot carries the current model, thinking level,
   --  sandbox, working directory, session identity, and tool counters.
   --  Context-window occupancy is not part of the snapshot and continues to
   --  travel through Set_Context_Progress.
   procedure Publish_Status
     (Frontend : in out Coyote_App.Frontend.Instance'Class;
      State    : App_State;
      Extra    : String := "ready");

   --  Append the live end-of-turn footer using the current values in State,
   --  and increment State.Turn_Count.
   procedure Append_Live_Turn_Footer
     (Frontend : in out Coyote_App.Frontend.Instance'Class;
      State    : in out App_State);

   --  Append a step-level turn footer for an intermediate assistant
   --  message (stop = toolUse) within a turn.  Does not increment
   --  Turn_Count.
   procedure Append_Step_Footer
     (Frontend : in out Coyote_App.Frontend.Instance'Class;
      State    : in out App_State);

   --  Dispatch one native agent event to the appropriate frontend mutation.
   --  Section tracks the current streaming content kind and is updated
   --  in place.
   procedure Dispatch_Event
     (Event    :        LLM.Events.Agent_Event'Class;
      Frontend : in out Coyote_App.Frontend.Instance'Class;
      State    : in out App_State;
      Section  : in out Section_Kind);

end Coyote_App.Dispatch;
