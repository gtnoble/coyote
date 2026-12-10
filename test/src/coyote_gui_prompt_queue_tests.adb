with AUnit.Assertions;
with AUnit.Test_Caller;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Coyote_GUI.Prompt_Queue;
with LLM.Providers;
with LLM.Settings;
with Ada.Containers;
use type LLM.Providers.Thinking_Level;
use type Ada.Containers.Count_Type;

package body Coyote_GUI_Prompt_Queue_Tests is

   use AUnit.Assertions;
   use Coyote_GUI.Prompt_Queue;

   procedure Test_Set_Preferences_Round_Trips (T : in out Test) is
      pragma Unreferenced (T);
      Queue : Coyote_GUI.Prompt_Queue.Queue;
      Got   : Coyote_GUI.Prompt_Queue.Item;
   begin
      Queue.Enqueue
        ((Kind            => Set_Preferences,
          Target_Agent_Id => Null_Unbounded_String,
          Preferences     =>
            (Provider                  => To_Unbounded_String ("openrouter"),
             Model_Id                  => To_Unbounded_String ("test/model"),
             Thinking                  => LLM.Providers.High,
             Subagent_Thinking         => To_Unbounded_String ("off"),
             Sandbox                   => To_Unbounded_String ("restricted"),
             Subagent_Provider         => To_Unbounded_String ("openrouter"),
             Subagent_Model => To_Unbounded_String ("test/fast-model"),
             Max_Recursion_Depth       => 3,
             Termination_Grace_Seconds => 7,
             Low_Speed_Time_Seconds    => 45,
             Completion_Notifications  => False,
             Auto_Compaction           => False,
             Compaction_Threshold_Percent => 65,
             Price_Display             => LLM.Settings.Decibels,
             Skill_Paths => LLM.Settings.String_Vectors.Empty_Vector)));
      Queue.Dequeue (Got);

      Assert
        (Got.Kind = Set_Preferences,
         "preference item kind should survive queue transport");
      Assert
        (To_String (Got.Preferences.Provider) = "openrouter",
         "provider should survive queue transport");
      Assert
        (To_String (Got.Preferences.Model_Id) = "test/model",
         "model ID should survive queue transport");
      Assert
        (Got.Preferences.Thinking = LLM.Providers.High,
         "thinking level should survive queue transport");
      Assert
        (To_String (Got.Preferences.Sandbox) = "restricted",
         "sandbox profile should survive queue transport");
      Assert
        (To_String (Got.Preferences.Subagent_Provider) = "openrouter",
         "subagent provider should survive queue transport");
      Assert
        (To_String (Got.Preferences.Subagent_Model) = "test/fast-model",
         "subagent model should survive queue transport");
      Assert (To_String (Got.Preferences.Subagent_Thinking) = "off",
              "explicit Off should survive as a saved subagent default");
      Assert
        (Got.Preferences.Max_Recursion_Depth = 3,
         "recursion depth should survive queue transport");
      Assert
        (Got.Preferences.Termination_Grace_Seconds = 7,
         "termination grace should survive queue transport");
      Assert
        (Got.Preferences.Low_Speed_Time_Seconds = 45,
         "low-speed timeout should survive queue transport");
      Assert
        (not Got.Preferences.Completion_Notifications,
         "disabled completion preference should survive queue transport");
      Assert
        (not Got.Preferences.Auto_Compaction,
         "disabled auto-compaction preference should survive queue transport");
      Assert
        (Got.Preferences.Compaction_Threshold_Percent = 65,
         "compaction threshold should survive queue transport");
      declare
         Paths : LLM.Settings.String_Vectors.Vector;
      begin
         Paths.Append ("/one/skills");
         Paths.Append ("/two/skills");
         Queue.Enqueue
           ((Kind            => Set_Preferences,
             Target_Agent_Id => Null_Unbounded_String,
             Preferences     =>
               (Provider                  => Null_Unbounded_String,
                Model_Id                  => Null_Unbounded_String,
                Thinking                  => LLM.Providers.Off,
                Subagent_Thinking         => Null_Unbounded_String,
                Sandbox                   => Null_Unbounded_String,
                Subagent_Provider         => Null_Unbounded_String,
                Subagent_Model            => Null_Unbounded_String,
                Max_Recursion_Depth       => 1,
                Termination_Grace_Seconds => 2,
                Low_Speed_Time_Seconds    => 30,
                Completion_Notifications  => True,
                Auto_Compaction           => True,
                Compaction_Threshold_Percent => 80,
                Price_Display             => LLM.Settings.SI_Prefixes,
                Skill_Paths               => Paths)));
         Queue.Dequeue (Got);
         Assert
           (Got.Preferences.Skill_Paths.Length = 2,
            "skill paths should survive queue transport");
         Assert
           (Got.Preferences.Skill_Paths.Element (1) = "/one/skills",
            "first skill path should survive queue transport");
         Assert
           (Got.Preferences.Skill_Paths.Element (2) = "/two/skills",
            "second skill path should survive queue transport");
      end;

      Queue.Enqueue
        ((Kind            => Set_Preferences,
          Target_Agent_Id => Null_Unbounded_String,
          Preferences     =>
            (Provider                  => Null_Unbounded_String,
             Model_Id                  => Null_Unbounded_String,
             Thinking                  => LLM.Providers.Off,
             Subagent_Thinking         => Null_Unbounded_String,
             Sandbox                   => Null_Unbounded_String,
             Subagent_Provider         => Null_Unbounded_String,
             Subagent_Model            => Null_Unbounded_String,
             Max_Recursion_Depth       => 0,
             Termination_Grace_Seconds => 0,
             Low_Speed_Time_Seconds    => 0,
             Completion_Notifications  => True,
             Auto_Compaction           => True,
             Compaction_Threshold_Percent => 80,
             Price_Display             => LLM.Settings.SI_Prefixes,
             Skill_Paths => LLM.Settings.String_Vectors.Empty_Vector)));
      Queue.Dequeue (Got);
      Assert
        (Length (Got.Preferences.Provider) = 0,
         "empty provider should represent an explicit clear");
      Assert
        (Length (Got.Preferences.Model_Id) = 0,
         "empty model should represent an explicit clear");
      Assert
        (Length (Got.Preferences.Sandbox) = 0,
         "empty sandbox should represent an explicit clear");
      Assert
        (Length (Got.Preferences.Subagent_Provider) = 0,
         "empty subagent provider should represent an explicit clear");
      Assert
        (Length (Got.Preferences.Subagent_Model) = 0,
         "empty subagent model should represent an explicit clear");
      Assert
        (Got.Preferences.Max_Recursion_Depth = 0,
         "zero recursion depth should survive queue transport");
   end Test_Set_Preferences_Round_Trips;

   procedure Test_Refresh_Models_Round_Trips (T : in out Test) is
      pragma Unreferenced (T);
      Queue : Coyote_GUI.Prompt_Queue.Queue;
      Got   : Coyote_GUI.Prompt_Queue.Item;
   begin
      Queue.Enqueue
        ((Kind            => Refresh_Models,
          Target_Agent_Id => To_Unbounded_String ("root")));
      Queue.Dequeue (Got);
      Assert
        (Got.Kind = Refresh_Models,
         "model refresh command kind should survive queue transport");
      Assert
        (To_String (Got.Target_Agent_Id) = "root",
         "model refresh target should survive queue transport");
   end Test_Refresh_Models_Round_Trips;

   procedure Test_Enqueue_Reports_Acceptance (T : in out Test) is
      pragma Unreferenced (T);
      Queue    : Coyote_GUI.Prompt_Queue.Queue;
      Accepted : Boolean;
      Got      : Coyote_GUI.Prompt_Queue.Item;
   begin
      Queue.Enqueue
        ((Kind            => User_Prompt,
          Target_Agent_Id => Null_Unbounded_String,
          Text            => To_Unbounded_String ("hello")),
         Accepted);
      Assert (Accepted, "available queue should accept an item");
      Queue.Dequeue (Got);
      Assert
        (To_String (Got.Text) = "hello",
         "accepted prompt should be delivered");
   end Test_Enqueue_Reports_Acceptance;

   procedure Test_Set_Model_Queued_Before_Prompt (T : in out Test) is
      pragma Unreferenced (T);
      Queue    : Coyote_GUI.Prompt_Queue.Queue;
      Accepted : Boolean;
      Got      : Coyote_GUI.Prompt_Queue.Item;
   begin
      Queue.Enqueue
        ((Kind            => Set_Model,
          Target_Agent_Id => To_Unbounded_String ("root"),
          Model_Spec      => To_Unbounded_String ("ollama/ergo"),
          Level           => LLM.Providers.High),
         Accepted);
      Assert (Accepted, "the model change should be accepted");
      Queue.Enqueue
        ((Kind            => User_Prompt,
          Target_Agent_Id => To_Unbounded_String ("root"),
          Text            => To_Unbounded_String ("next prompt")),
         Accepted);
      Assert (Accepted, "the following prompt should be accepted");

      Queue.Dequeue (Got);
      Assert
        (Got.Kind = Set_Model,
         "the model change should be dequeued before the later prompt");
      Assert
        (To_String (Got.Model_Spec) = "ollama/ergo",
         "the queued model spec should survive transport");
      Assert
        (Got.Level = LLM.Providers.High,
         "the queued thinking level should survive transport");

      Queue.Dequeue (Got);
      Assert
        (Got.Kind = User_Prompt,
         "the prompt queued after the model change should be next");
      Assert
        (To_String (Got.Text) = "next prompt",
         "the later prompt should survive transport");
   end Test_Set_Model_Queued_Before_Prompt;

   procedure Test_Target_Agent_Id_Round_Trips (T : in out Test) is
      pragma Unreferenced (T);
      Queue : Coyote_GUI.Prompt_Queue.Queue;
      Got   : Coyote_GUI.Prompt_Queue.Item;
   begin
      Queue.Enqueue
        ((Kind            => User_Prompt,
          Target_Agent_Id => To_Unbounded_String ("agent-7"),
          Text            => To_Unbounded_String ("steer")));
      Queue.Dequeue (Got);
      Assert
        (Got.Kind = User_Prompt,
         "targeted item kind should survive queue transport");
      Assert
        (To_String (Got.Target_Agent_Id) = "agent-7",
         "target runtime identity must survive prompt transport");
      Assert
        (To_String (Got.Text) = "steer",
         "targeted prompt text must survive queue transport");
   end Test_Target_Agent_Id_Round_Trips;

   procedure Test_Fork_Session_Round_Trips (T : in out Test) is
      pragma Unreferenced (T);
      Queue : Coyote_GUI.Prompt_Queue.Queue;
      Got   : Coyote_GUI.Prompt_Queue.Item;
   begin
      Queue.Enqueue
        ((Kind            => Fork_Session,
          Target_Agent_Id => To_Unbounded_String ("root"),
          Source_UUID     => To_Unbounded_String ("source-session"),
          Fork_Turn       => 4,
          Fork_Step       => 2,
          Target_Cwd      => To_Unbounded_String ("/work/project")));
      Queue.Dequeue (Got);
      Assert
        (Got.Kind = Fork_Session,
         "fork command kind should survive queue transport");
      Assert
        (To_String (Got.Target_Agent_Id) = "root",
         "fork target should survive queue transport");
      Assert
        (To_String (Got.Source_UUID) = "source-session",
         "fork source UUID should survive queue transport");
      Assert
        (Got.Fork_Turn = 4 and then Got.Fork_Step = 2,
         "fork cut point should survive queue transport");
      Assert
        (To_String (Got.Target_Cwd) = "/work/project",
         "fork working directory should survive queue transport");
   end Test_Fork_Session_Round_Trips;

   procedure Test_Enqueue_Rejects_Overflow (T : in out Test) is
      pragma Unreferenced (T);
      Queue    : Coyote_GUI.Prompt_Queue.Queue;
      Accepted : Boolean;
   begin
      for I in 1 .. Max_Depth loop
         Queue.Enqueue
           ((Kind            => User_Prompt,
             Target_Agent_Id => Null_Unbounded_String,
             Text            => To_Unbounded_String ("prompt")),
            Accepted);
         Assert (Accepted, "queue should accept items through capacity");
      end loop;
      Queue.Enqueue
        ((Kind            => User_Prompt,
          Target_Agent_Id => Null_Unbounded_String,
          Text            => To_Unbounded_String ("lost")),
         Accepted);
      Assert (not Accepted, "full queue should reject an item");
   end Test_Enqueue_Rejects_Overflow;

   --  The Set_Subagent_Model command must carry its override spec
   --  through the protected queue intact, and an empty spec must
   --  represent the explicit clear of the ephemeral override.
   procedure Test_Set_Subagent_Model_Round_Trips (T : in out Test) is
      pragma Unreferenced (T);
      Queue : Coyote_GUI.Prompt_Queue.Queue;
      Got   : Coyote_GUI.Prompt_Queue.Item;
   begin
      Queue.Enqueue
        ((Kind            => Set_Subagent_Model,
          Target_Agent_Id => To_Unbounded_String ("root"),
          Override_Spec   =>
            To_Unbounded_String ("openrouter/anthropic/claude-haiku"),
          Override_Thinking => Null_Unbounded_String));
      Queue.Dequeue (Got);
      Assert
        (Got.Kind = Set_Subagent_Model,
         "override item kind should survive queue transport");
      Assert
        (To_String (Got.Target_Agent_Id) = "root",
         "override target should survive queue transport");
      Assert
        (To_String (Got.Override_Spec) = "openrouter/anthropic/claude-haiku",
         "override spec should survive queue transport");
      Assert (Length (Got.Override_Thinking) = 0,
              "the model override can inherit thinking");

      Queue.Enqueue
        ((Kind            => Set_Subagent_Model,
          Target_Agent_Id => Null_Unbounded_String,
          Override_Spec     => Null_Unbounded_String,
          Override_Thinking => To_Unbounded_String ("off")));
      Queue.Dequeue (Got);
      Assert
        (Got.Kind = Set_Subagent_Model,
         "clear item kind should survive queue transport");
      Assert
        (Length (Got.Override_Spec) = 0,
         "empty override spec should represent an explicit clear");
      Assert (To_String (Got.Override_Thinking) = "off",
              "explicit Off can override a fallback model");
   end Test_Set_Subagent_Model_Round_Trips;

   procedure Test_Shutdown_Releases_Dequeue (T : in out Test) is
      pragma Unreferenced (T);
      Queue : Coyote_GUI.Prompt_Queue.Queue;
      Got   : Coyote_GUI.Prompt_Queue.Item;
   begin
      Queue.Shutdown;
      Queue.Dequeue (Got);
      Assert
        (Got.Kind = Shutdown_Item,
         "shutdown should release dequeue with the shutdown item");
   end Test_Shutdown_Releases_Dequeue;

   package Coyote_GUI_Prompt_Queue_Caller is new AUnit.Test_Caller
     (Coyote_GUI_Prompt_Queue_Tests.Test);

   function Suite return AUnit.Test_Suites.Access_Test_Suite is
      Result : constant AUnit.Test_Suites.Access_Test_Suite :=
        AUnit.Test_Suites.New_Suite;
   begin
      Result.Add_Test
        (Coyote_GUI_Prompt_Queue_Caller.Create
           ("Coyote.GUI.Prompt_Queue Set_Preferences round trips",
            Coyote_GUI_Prompt_Queue_Tests.Test_Set_Preferences_Round_Trips'
              Access));
      Result.Add_Test
        (Coyote_GUI_Prompt_Queue_Caller.Create
           ("Coyote.GUI.Prompt_Queue refresh models round trips",
            Coyote_GUI_Prompt_Queue_Tests.Test_Refresh_Models_Round_Trips'
              Access));
      Result.Add_Test
        (Coyote_GUI_Prompt_Queue_Caller.Create
           ("Coyote.GUI.Prompt_Queue reports acceptance",
            Coyote_GUI_Prompt_Queue_Tests.Test_Enqueue_Reports_Acceptance'
              Access));
      Result.Add_Test
        (Coyote_GUI_Prompt_Queue_Caller.Create
           ("Coyote.GUI.Prompt_Queue applies model changes before prompts",
            Coyote_GUI_Prompt_Queue_Tests
              .Test_Set_Model_Queued_Before_Prompt'Access));
      Result.Add_Test
        (Coyote_GUI_Prompt_Queue_Caller.Create
           ("Coyote.GUI.Prompt_Queue preserves target identity",
            Coyote_GUI_Prompt_Queue_Tests.Test_Target_Agent_Id_Round_Trips'
              Access));
      Result.Add_Test
        (Coyote_GUI_Prompt_Queue_Caller.Create
           ("Coyote.GUI.Prompt_Queue fork payload round trips",
            Coyote_GUI_Prompt_Queue_Tests.Test_Fork_Session_Round_Trips'
              Access));
      Result.Add_Test
        (Coyote_GUI_Prompt_Queue_Caller.Create
           ("Coyote.GUI.Prompt_Queue rejects overflow",
            Coyote_GUI_Prompt_Queue_Tests.Test_Enqueue_Rejects_Overflow'
              Access));
      Result.Add_Test
        (Coyote_GUI_Prompt_Queue_Caller.Create
           ("Coyote.GUI.Prompt_Queue Set_Subagent_Model round trips",
            Coyote_GUI_Prompt_Queue_Tests.Test_Set_Subagent_Model_Round_Trips'
              Access));
      Result.Add_Test
        (Coyote_GUI_Prompt_Queue_Caller.Create
           ("Coyote.GUI.Prompt_Queue shutdown releases dequeue",
            Coyote_GUI_Prompt_Queue_Tests.Test_Shutdown_Releases_Dequeue'
              Access));

      return Result;
   end Suite;

end Coyote_GUI_Prompt_Queue_Tests;
