--  Coyote_GUI.Prompt_Queue — type-safe protected prompt/command FIFO
--  (GTK thread → agent task).
--
--  Items are discriminated variant records; each command variant carries
--  exactly the payload it needs.  There is no string-encoding convention.
--
--  Project: coyote

with Ada.Strings.Unbounded;
with LLM.Compaction;
with LLM.Providers;
with LLM.Settings;
with LLM.Types;

package Coyote_GUI.Prompt_Queue is

   --  ── Item discriminant ─────────────────────────────────────────────────

   --  Persistent defaults selected in the Preferences dialog.  Empty
   --  strings explicitly clear the corresponding stored preference.
   type Preferences_Record is record
      Provider                  : Ada.Strings.Unbounded.Unbounded_String;
      Model_Id                  : Ada.Strings.Unbounded.Unbounded_String;
      Thinking : LLM.Providers.Thinking_Level    := LLM.Providers.Off;
      Sandbox                   : Ada.Strings.Unbounded.Unbounded_String;
      Subagent_Provider         : Ada.Strings.Unbounded.Unbounded_String;
      Subagent_Model            : Ada.Strings.Unbounded.Unbounded_String;
      Subagent_Thinking         : Ada.Strings.Unbounded.Unbounded_String;
      Max_Recursion_Depth       : Natural                         := 1;
      Termination_Grace_Seconds : Natural                         := 2;
      Low_Speed_Time_Seconds    : Natural                         :=
        LLM.Settings.Default_Low_Speed_Time_Seconds;
      Completion_Notifications  : Boolean                         := True;
      Auto_Compaction           : Boolean                         := True;
      Compaction_Threshold_Percent : LLM.Compaction.Threshold_Percent_Range :=
        LLM.Compaction.Default_Threshold_Percent;
      Price_Display             : LLM.Settings.Price_Display_Mode :=
        LLM.Settings.SI_Prefixes;
      Skill_Paths               : LLM.Settings.String_Vectors.Vector;
   end record;

   type Item_Kind is
     (User_Prompt,       --  text typed by the user; forward to LLM
      Canvas_Prompt,     --  local root only; frozen ordered images
      Stop,              --  abort the current response
      Pause,             --  pause after the current tool call
      Resume,            --  resume from pause
      Compact,           --  trigger manual context compaction
      Clear,             --  clear the displayed conversation
      New_Window,        --  spawn a fresh coyote GUI window
      New_Session,       --  replace session with a fresh one
      Set_Model,         --  change the active model and reasoning level
      Refresh_Models,    --  force a model catalogue refresh
      Set_Subagent_Model, --  runtime-only overrides for future subagents
      Set_Sandbox,       --  change the sandbox profile
      Switch_Session,    --  load a different session by UUID
      Fork_Session,      --  create a fork and load it in this window
      Set_Preferences,   --  persist all Preferences_Record fields
      Shutdown_Item);    --  queue is closing; agent task should exit

   --  ── Payload variant record ────────────────────────────────────────────
   --
   --  Variants without a payload (Stop, Pause, Resume, Compact, New_Window,
   --  New_Session, Refresh_Models, Shutdown_Item) use the others branch with
   --  no fields.

   type Item (Kind : Item_Kind := User_Prompt) is record
      --  Runtime destination; empty is the legacy single-agent value.
      Target_Agent_Id : Ada.Strings.Unbounded.Unbounded_String :=
        Ada.Strings.Unbounded.Null_Unbounded_String;
      case Kind is
         when User_Prompt =>
            Text : Ada.Strings.Unbounded.Unbounded_String;
         when Canvas_Prompt =>
            Canvas_Text, Canvas_Session : Ada.Strings.Unbounded.Unbounded_String;
            Request_Id : Natural;
            Images : LLM.Types.User_Images.Vector;
         when Set_Model =>
            Model_Spec : Ada.Strings.Unbounded.Unbounded_String;
            Level      : LLM.Providers.Thinking_Level;
         when Set_Subagent_Model =>
            --  Empty clears the corresponding override.
            Override_Spec     : Ada.Strings.Unbounded.Unbounded_String;
            Override_Thinking : Ada.Strings.Unbounded.Unbounded_String;
         when Set_Sandbox =>
            Profile_Name : Ada.Strings.Unbounded.Unbounded_String;
         when Switch_Session =>
            Session_UUID : Ada.Strings.Unbounded.Unbounded_String;
         when Fork_Session =>
            Source_UUID : Ada.Strings.Unbounded.Unbounded_String;
            Fork_Turn   : Positive;
            Fork_Step   : Natural;
            Target_Cwd  : Ada.Strings.Unbounded.Unbounded_String;
         when Set_Preferences =>
            Preferences : Preferences_Record;
         when others =>
            null;
      end case;
   end record;

   --  ── Queue ─────────────────────────────────────────────────────────────

   Max_Depth : constant Positive := 64;
   type Item_Array is
     array (1 .. Max_Depth)
     of Item;

   protected type Queue is
      --  Enqueue an item.  Does not block; Accepted is False when full.
      procedure Enqueue (I : Item; Accepted : out Boolean);
      --  Enqueue an item, retaining the historical fire-and-forget API.
      procedure Enqueue (I : Item);
      --  Block until an item is available or Shutdown has been called.
      --  Returns an Item with Kind = Shutdown_Item when the queue is closing.
      entry Dequeue (I : out Item);
      --  Signal shutdown: unblocks any waiting Dequeue.
      procedure Shutdown;
   private
      Items   : Item_Array;
      Head    : Natural := 1;
      Count   : Natural := 0;
      Stopped : Boolean := False;
      Image_Bytes : Natural := 0;
   end Queue;

end Coyote_GUI.Prompt_Queue;
