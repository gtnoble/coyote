with AUnit.Assertions;
with Ada.Calendar;
with Ada.Calendar.Formatting;
with Ada.Environment_Variables;
with Ada.Strings.Fixed;
with LLM.System_Prompt;
with AUnit.Test_Caller;

package body LLM_System_Prompt_Tests is

   use AUnit.Assertions;

   Test_Cwd : constant String := "/tmp/test_cwd";

   function Today_String return String is
      Raw : constant String :=
        Ada.Calendar.Formatting.Image
          (Ada.Calendar.Clock, Include_Time_Fraction => False);
   begin
      if Raw'Length >= 10 then
         return Raw (Raw'First .. Raw'First + 9);
      else
         return Raw;
      end if;
   end Today_String;

   function Count_Substring (Source, Pattern : String) return Natural is
      Count : Natural  := 0;
      From  : Positive := 1;
      Match : Natural;
   begin
      if Pattern'Length = 0 then
         return 0;
      end if;

      while From <= Source'Length loop
         Match :=
           Ada.Strings.Fixed.Index
             (Source => Source, Pattern => Pattern, From => From);
         exit when Match = 0;
         Count := Count + 1;
         From  := Match + Pattern'Length;
      end loop;

      return Count;
   end Count_Substring;

   procedure Assert_Markdown_Media_Guidance (Prompt : String) is
      procedure Require (Text : String) is
      begin
         Assert
           (Ada.Strings.Fixed.Index (Prompt, Text) > 0,
            "response guidance must include: " & Text);
      end Require;
   begin
      Require ("## Supported Markdown");
      Require ("headings, paragraphs, bold, italics, nested");
      Require ("bulleted and numbered lists, blockquotes, code spans");
      Require ("fenced and indented");
      Require ("code blocks, and thematic breaks");
      Require ("GFM pipe tables with headers and column alignment");
      Require ("`~~strikethrough~~`");
      Require ("automatic web and email links");
      Require ("Links and images support both");
      Require ("inline destinations and reference-style definitions");
      Require ("restrictions below still apply");
      Require ("Table cell content is plain text");
      Require ("do not rely on inline formatting");
      Require
        ("clickable links, embedded images, or typeset math inside cells");
      Require ("table cells remain alt text");
      Require ("Raw HTML is not interpreted");
      Require ("Task-list checkbox semantics are not supported");
      Require ("Do not assume full CommonMark or GFM compliance");
      Assert
        (Count_Substring (Prompt, "## Supported Markdown") = 1,
         "supported Markdown guidance should appear exactly once");
      Assert
        (Count_Substring (Prompt, "table cells remain alt text") = 1,
         "table image restriction should appear exactly once");
      Require ("## Markdown Links");
      Require ("[label](https://example.com)");
      Require ("[report](file:///absolute/path/report.txt)");
      Require ("`http`, `https`, `mailto`, and `file`");
      Require ("assume `#L42` or `:42` navigates");
      Require ("## Inline Images");
      Require ("![descriptive alt text](images/plot.png)");
      Require ("![plot](images/plot.png ""Plot title"")");
      Require ("local PNG or JPEG");
      Require ("session source directory");
      Require ("without symlink components");
      Require ("percent-encode spaces");
      Require ("Verify the file exists");
      Require ("not inside a code span or fenced block");
      Require ("visible, selectable, and searchable");
      Require ("Remote URLs, `data:` images, SVG, GIF, and WebP");
      Require ("Plain and SQC presentations do not embed images");
      Require ("when the response block completes");
      Require ("8 MiB, 8192 pixels per side");
      Require ("16 images per response block");
      Require ("For a remote image, use an ordinary Markdown link");
   end Assert_Markdown_Media_Guidance;

   procedure Test_Default_Prompt_Contains_Preamble (T : in out Test) is
      pragma Unreferenced (T);

      P : constant String :=
        LLM.System_Prompt.Build_System_Prompt (Cwd => Test_Cwd);
   begin
      Assert
        (Ada.Strings.Fixed.Index (P, "expert coding assistant") > 0,
         "default prompt should contain the coding-assistant preamble");
   end Test_Default_Prompt_Contains_Preamble;

   procedure Test_Default_Prompt_Lists_Tools (T : in out Test) is
      pragma Unreferenced (T);

      P : constant String :=
        LLM.System_Prompt.Build_System_Prompt (Cwd => Test_Cwd);
   begin
      Assert
        (Ada.Strings.Fixed.Index (P, "shell") > 0,
         "default prompt should mention the shell tool");
   end Test_Default_Prompt_Lists_Tools;

   procedure Test_Prompt_Uses_Injected_Executable_Path (T : in out Test) is
      pragma Unreferenced (T);

      Path    : constant String := "/opt/coyote/bin/coyote";
      Prompt  : constant String :=
        LLM.System_Prompt.Build_System_Prompt
          (Cwd              => Test_Cwd,
           Executable_Path  => Path,
           Coordinator_Mode => True);
      Command : constant String := "'/opt/coyote/bin/coyote' --subagent";
   begin
      Assert
        (Ada.Strings.Fixed.Index (Prompt, Command) > 0,
         "prompt should use the injected executable path");
      Assert
        (Count_Substring (Prompt, Command) = 2,
         "prompt should repeat the same command in the example");
   end Test_Prompt_Uses_Injected_Executable_Path;

   procedure Test_Prompt_Quotes_Executable_Path (T : in out Test) is
      pragma Unreferenced (T);

      Prompt : constant String :=
        LLM.System_Prompt.Build_System_Prompt
          (Cwd              => Test_Cwd,
           Executable_Path  => "/tmp/coyote agent/bin/coyote",
           Coordinator_Mode => True);
   begin
      Assert
        (Ada.Strings.Fixed.Index
           (Prompt, "'/tmp/coyote agent/bin/coyote' --subagent")
         > 0,
         "prompt should shell-quote executable paths containing spaces");
   end Test_Prompt_Quotes_Executable_Path;

   procedure Test_Default_Prompt_Contains_Guidelines (T : in out Test) is
      pragma Unreferenced (T);

      P : constant String :=
        LLM.System_Prompt.Build_System_Prompt (Cwd => Test_Cwd);
   begin
      Assert
        (Ada.Strings.Fixed.Index (P, "aged, sed, or perl") > 0,
         "default prompt should include the editing guideline");
      Assert_Markdown_Media_Guidance (P);
   end Test_Default_Prompt_Contains_Guidelines;

   procedure Test_Default_Prompt_Contains_Display_Math_Guidance
     (T : in out Test)
   is
      pragma Unreferenced (T);

      P : constant String :=
        LLM.System_Prompt.Build_System_Prompt (Cwd => Test_Cwd);
   begin
      Assert
        (Ada.Strings.Fixed.Index (P, "# Display Math") > 0,
         "prompt includes display-math guidance");
      Assert
        (Ada.Strings.Fixed.Index (P, "standalone `$$` lines") > 0
         and then Ada.Strings.Fixed.Index (P, "`\[...\]`") > 0,
         "prompt documents both display delimiters");
      Assert
        (Ada.Strings.Fixed.Index (P, "# Inline Math") > 0
         and then Ada.Strings.Fixed.Index (P, "$x^2$") > 0
         and then Ada.Strings.Fixed.Index (P, "`\(x^2\)`") > 0,
         "prompt documents both inline delimiters");
      Assert
        (Ada.Strings.Fixed.Index (P, "## Native Math Capabilities") > 0,
         "prompt describes the native engine's supported profile");
      Assert
        (Ada.Strings.Fixed.Index (P, "`\dfrac`") > 0
         and then Ada.Strings.Fixed.Index (P, "`\sqrt[3]{x}`") > 0
         and then Ada.Strings.Fixed.Index (P, "`\mathbb`") > 0
         and then Ada.Strings.Fixed.Index (P, "`\limits`") > 0,
         "prompt advertises implemented layout and font capabilities");
      Assert
        (Ada.Strings.Fixed.Index (P, "`cases`") > 0
         and then Ada.Strings.Fixed.Index (P, "`aligned`") > 0
         and then Ada.Strings.Fixed.Index (P, "`Vmatrix`") > 0,
         "prompt advertises supported array environments");
      Assert
        (Ada.Strings.Fixed.Index (P, "Do not define macros") > 0
         and then Ada.Strings.Fixed.Index (P, "not full TeX") > 0
         and then Ada.Strings.Fixed.Index (P, "4096 source bytes") > 0,
         "prompt states dialect and processing limits");
      Assert
        (Ada.Strings.Fixed.Index (P, "Escape currency dollars") > 0
         and then Ada.Strings.Fixed.Index
           (P, "Keep multilingual prose outside math delimiters") > 0
         and then Ada.Strings.Fixed.Index
           (P, "Unsupported expressions remain visible") > 0,
         "prompt explains currency, text and source fallback");
      Assert
        (Ada.Strings.Fixed.Index (P, "Presentation MathML") = 0,
         "retired MathML instruction is absent");
   end Test_Default_Prompt_Contains_Display_Math_Guidance;

   procedure Test_Default_Prompt_Contains_Cwd (T : in out Test) is
      pragma Unreferenced (T);

      P : constant String :=
        LLM.System_Prompt.Build_System_Prompt (Cwd => Test_Cwd);
   begin
      Assert
        (Ada.Strings.Fixed.Index (P, Test_Cwd) > 0,
         "default prompt should include the current working directory");
   end Test_Default_Prompt_Contains_Cwd;

   procedure Test_Default_Prompt_Contains_Date (T : in out Test) is
      pragma Unreferenced (T);

      P        : constant String :=
        LLM.System_Prompt.Build_System_Prompt (Cwd => Test_Cwd);
      Date_Str : constant String := Today_String;
   begin
      Assert
        (Ada.Strings.Fixed.Index (P, Date_Str) > 0,
         "default prompt should include today's date");
   end Test_Default_Prompt_Contains_Date;

   procedure Test_Agent_Appended (T : in out Test) is
      pragma Unreferenced (T);

      P : constant String :=
        LLM.System_Prompt.Build_System_Prompt
          (Cwd => Test_Cwd, Agent => "AGENT_SENTINEL");
   begin
      Assert
        (Ada.Strings.Fixed.Index (P, "AGENT_SENTINEL") > 0,
         "agent text should be appended to the system prompt");
      Assert
        (Ada.Strings.Fixed.Index (P, "expert coding assistant") > 0,
         "default preamble should still be present");
   end Test_Agent_Appended;

   procedure Test_Agent_Prompt_Appears (T : in out Test) is
      pragma Unreferenced (T);

      P : constant String :=
        LLM.System_Prompt.Build_System_Prompt
          (Cwd => Test_Cwd, Agent => "CUSTOM_PROMPT_SENTINEL");
   begin
      Assert
        (Ada.Strings.Fixed.Index (P, "CUSTOM_PROMPT_SENTINEL") > 0,
         "agent prompt should be appended to the system prompt");
   end Test_Agent_Prompt_Appears;

   procedure Test_No_Tools_Suppresses_Tool_List (T : in out Test) is
      pragma Unreferenced (T);

      P : constant String :=
        LLM.System_Prompt.Build_System_Prompt
          (Cwd => Test_Cwd, No_Tools => True);
   begin
      Assert
        (Ada.Strings.Fixed.Index (P, "Available tools:") = 0,
         "No_Tools should suppress the tool heading");
      Assert
        (Ada.Strings.Fixed.Index (P, "- shell:") = 0,
         "No_Tools should suppress the tool list and guidelines");
   end Test_No_Tools_Suppresses_Tool_List;

   procedure Test_Context_Sections_Injected (T : in out Test) is
      pragma Unreferenced (T);

      P : constant String :=
        LLM.System_Prompt.Build_System_Prompt
          (Cwd => Test_Cwd, Context_Sections => "CTX_SENTINEL");
   begin
      Assert
        (Ada.Strings.Fixed.Index (P, "CTX_SENTINEL") > 0,
         "context sections should be injected when provided");
   end Test_Context_Sections_Injected;

   procedure Test_Skills_Section_Injected (T : in out Test) is
      pragma Unreferenced (T);

      P : constant String :=
        LLM.System_Prompt.Build_System_Prompt
          (Cwd => Test_Cwd, Skills_Section => "SKILL_SENTINEL");
   begin
      Assert
        (Ada.Strings.Fixed.Index (P, "SKILL_SENTINEL") > 0,
         "skills section should be injected when provided");
   end Test_Skills_Section_Injected;

   procedure Test_Empty_Context_Sections_Silent (T : in out Test) is
      pragma Unreferenced (T);

      P : constant String :=
        LLM.System_Prompt.Build_System_Prompt
          (Cwd => Test_Cwd, Context_Sections => "");
   begin
      Assert
        (Ada.Strings.Fixed.Index (P, "# Project Context") = 0,
         "empty context sections should not add a project-context header");
   end Test_Empty_Context_Sections_Silent;

   procedure Test_Default_Prompt_Contains_Shell (T : in out Test) is
      pragma Unreferenced (T);

      P          : constant String :=
        LLM.System_Prompt.Build_System_Prompt (Cwd => Test_Cwd);
      Shell_Path : constant String :=
        Ada.Environment_Variables.Value ("SHELL", "/bin/sh");
   begin
      Assert
        (Ada.Strings.Fixed.Index (P, "Current shell: " & Shell_Path) > 0,
         "default prompt should include the current shell path");
   end Test_Default_Prompt_Contains_Shell;

   procedure Test_Section_Order (T : in out Test) is
      pragma Unreferenced (T);

      P         : constant String  :=
        LLM.System_Prompt.Build_System_Prompt
          (Cwd              => Test_Cwd,
           Context_Sections => "=CTX_MARKER_5E3A2F=",
           Skills_Section   => "=SKILL_MARKER_8B1D4C=");
      Ctx_Pos   : constant Natural :=
        Ada.Strings.Fixed.Index (P, "=CTX_MARKER_5E3A2F=");
      Skill_Pos : constant Natural :=
        Ada.Strings.Fixed.Index (P, "=SKILL_MARKER_8B1D4C=");
      Date_Pos  : constant Natural :=
        Ada.Strings.Fixed.Index (P, "Current date");
   begin
      Assert (Ctx_Pos > 0, "context section should be present");
      Assert (Skill_Pos > 0, "skills section should be present");
      Assert (Date_Pos > 0, "date section should be present");
      Assert
        (Ctx_Pos < Skill_Pos,
         "context section should appear before skills section");
      Assert
        (Ctx_Pos < Date_Pos and then Skill_Pos < Date_Pos,
         "context and skills sections should appear before the date block");
   end Test_Section_Order;

   procedure Test_Memory_Block_Injected (T : in out Test) is
      pragma Unreferenced (T);

      P : constant String :=
        LLM.System_Prompt.Build_System_Prompt
          (Cwd => Test_Cwd, Memory_Block => "MEMORY_SENTINEL");
   begin
      Assert
        (Ada.Strings.Fixed.Index (P, "MEMORY_SENTINEL") > 0,
         "memory block should be injected when provided");
   end Test_Memory_Block_Injected;

   procedure Test_Memory_Block_Absent_When_Empty (T : in out Test) is
      pragma Unreferenced (T);

      P : constant String :=
        LLM.System_Prompt.Build_System_Prompt
          (Cwd => Test_Cwd, Memory_Block => "");
   begin
      Assert
        (Ada.Strings.Fixed.Index (P, "# Memory System") = 0,
         "empty memory block should not inject memory taxonomy");
   end Test_Memory_Block_Absent_When_Empty;

   procedure Test_Static_Template_Markers_Rendered (T : in out Test) is
      pragma Unreferenced (T);

      P : constant String :=
        LLM.System_Prompt.Build_System_Prompt
          (Cwd              => Test_Cwd,
           Executable_Path  => "/opt/coyote/bin/coyote",
           Coordinator_Mode => True);
   begin
      Assert
        (Ada.Strings.Fixed.Index (P, "{{") = 0,
         "rendered prompt should not contain template markers");
      Assert
        (Ada.Strings.Fixed.Index (P, "# Editing Discipline") > 0,
         "static template should retain its final section");
   end Test_Static_Template_Markers_Rendered;

   procedure Test_No_Tools_Removes_Template_Sections (T : in out Test) is
      pragma Unreferenced (T);

      P : constant String :=
        LLM.System_Prompt.Build_System_Prompt
          (Cwd => Test_Cwd, No_Tools => True);
   begin
      Assert
        (Ada.Strings.Fixed.Index (P, "Available tools:") = 0,
         "No_Tools should remove the resource tool section");
      Assert
        (Ada.Strings.Fixed.Index (P, "# Tool Use Policy") = 0,
         "No_Tools should remove the resource policy section");
      Assert
        (Ada.Strings.Fixed.Index (P, "# Coordinator Subagent Orchestration")
         = 0,
         "No_Tools should remove the coordinator section");
      Assert_Markdown_Media_Guidance (P);
   end Test_No_Tools_Removes_Template_Sections;

   procedure Test_Terminal_Tool_Policy_Rendered (T : in out Test) is
      pragma Unreferenced (T);

      P : constant String :=
        LLM.System_Prompt.Build_System_Prompt
          (Cwd               => Test_Cwd,
           No_Tools          => False,
           Has_Editing_Tools => False,
           Coordinator_Mode  => False);
   begin
      Assert
        (Ada.Strings.Fixed.Index (P, "Terminal tools are available") > 0,
         "terminal-only sessions should render the terminal policy");
      Assert
        (Ada.Strings.Fixed.Index (P, "Editing tools are available") = 0,
         "terminal-only sessions should omit the editing policy");
      Assert
        (Ada.Strings.Fixed.Index (P, "# Coordinator Subagent Orchestration")
         = 0,
         "disabled coordinator mode should omit its section");
   end Test_Terminal_Tool_Policy_Rendered;

   procedure Test_Coordinator_Section_Rendered (T : in out Test) is
      pragma Unreferenced (T);

      P : constant String :=
        LLM.System_Prompt.Build_System_Prompt
          (Cwd               => Test_Cwd,
           No_Tools          => False,
           Has_Editing_Tools => True,
           Executable_Path   => "/opt/coyote/bin/coyote",
           Coordinator_Mode  => True);
   begin
      Assert
        (Ada.Strings.Fixed.Index (P, "# Coordinator Subagent Orchestration")
         > 0,
         "coordinator mode should render its resource section");
      Assert
        (Ada.Strings.Fixed.Index (P, "Never delegate understanding") > 0,
         "coordinator section should retain synthesis guidance");
      Assert
        (Ada.Strings.Fixed.Index (P, "Use the configured subagent model") > 0
         and then Ada.Strings.Fixed.Index (P, "never pass `--model`") > 0
         and then Ada.Strings.Fixed.Index (P, "do not pick a replacement")
           > 0,
         "worker model selection belongs to configuration");
      Assert
        (Ada.Strings.Fixed.Index (P, "omit the `timeout` field") > 0,
         "coordinator section should anchor the subagent timeout rule");
      Assert
        (Ada.Strings.Fixed.Index (P, "`run_group`") > 0
         and then Ada.Strings.Fixed.Index (P, "`stdin`") > 0
         and then Ada.Strings.Fixed.Index (P, "`output`") > 0
         and then Ada.Strings.Fixed.Index (P, "`error`") > 0
         and then Ada.Strings.Fixed.Index (P, "`session_id`") > 0,
         "coordinator section should document invocation and result fields");
      Assert
        (Ada.Strings.Fixed.Index
           (P,
            "'/opt/coyote/bin/coyote' --subagent"
            & " --name scan-callers --prompt -")
         > 0,
         "coordinator section should render the example JSON command");
      Assert
        (Ada.Strings.Fixed.Index
           (P, "'/opt/coyote/bin/coyote' --subagent --prompt -") > 0,
         "coordinator section should render the launcher prose command");
      Assert
        (Ada.Strings.Fixed.Index (P, "--subagent --subagent") = 0,
         "rendered commands must not duplicate the subagent flag");
      Assert
        (Ada.Strings.Fixed.Index (P, "@~/") = 0,
         "skill examples must not use unexpanded home-relative paths");
   end Test_Coordinator_Section_Rendered;

   procedure Test_Coordinator_Launch_Guidance_Absent (T : in out Test) is
      pragma Unreferenced (T);

      Command : constant String := "'/opt/coyote/bin/coyote' --subagent";

      procedure Assert_Absent (Prompt, Case_Name : String) is
      begin
         Assert
           (Ada.Strings.Fixed.Index
              (Prompt, "# Coordinator Subagent Orchestration")
            = 0,
            Case_Name & ": coordinator block should be absent");
         Assert
           (Count_Substring (Prompt, Command) = 0,
            Case_Name & ": rendered subagent command should be absent");
      end Assert_Absent;

      --  Coordinator_Mode defaults to False: a default build must not
      --  render launch guidance.
      Default_Prompt : constant String :=
        LLM.System_Prompt.Build_System_Prompt
          (Cwd             => Test_Cwd,
           Executable_Path => "/opt/coyote/bin/coyote");

      --  No_Tools suppresses the block even with Coordinator_Mode set.
      No_Tools_Prompt : constant String :=
        LLM.System_Prompt.Build_System_Prompt
          (Cwd              => Test_Cwd,
           No_Tools         => True,
           Executable_Path  => "/opt/coyote/bin/coyote",
           Coordinator_Mode => True);
   begin
      Assert_Absent (Default_Prompt, "default Coordinator_Mode False");
      Assert_Absent (No_Tools_Prompt, "No_Tools True");
   end Test_Coordinator_Launch_Guidance_Absent;

   procedure Test_Coordinator_Block_Contains_All_Launch_Guidance
     (T : in out Test)
   is
      pragma Unreferenced (T);

      Command : constant String := "'/opt/coyote/bin/coyote' --subagent";
      P       : constant String :=
        LLM.System_Prompt.Build_System_Prompt
          (Cwd              => Test_Cwd,
           Executable_Path  => "/opt/coyote/bin/coyote",
           Coordinator_Mode => True);
      Head    : constant Natural :=
        Ada.Strings.Fixed.Index (P, "# Coordinator Subagent Orchestration");
      Stop    : constant Natural :=
        Ada.Strings.Fixed.Index (P, "# Editing Discipline");
   begin
      Assert
        (Count_Substring (P, "# Coordinator Subagent Orchestration") = 1,
         "launch guidance should live in one coordinator block");
      Assert
        (Head > 1 and then Stop > Head,
         "coordinator block should precede the editing-discipline section");
      declare
         Outside : constant String :=
           P (P'First .. Head - 1) & P (Stop .. P'Last);
      begin
         Assert
           (Count_Substring (Outside, "--subagent") = 0
            and then Count_Substring (Outside, "--prompt -") = 0
            and then Count_Substring (Outside, "scan-callers") = 0,
           "all launch guidance should stay inside the coordinator block");
      end;
      Assert
        (Count_Substring (P, Command) = 2,
         "both rendered commands should appear inside the block");
   end Test_Coordinator_Block_Contains_All_Launch_Guidance;

   package LLM_Sys_Prompt_Caller is new AUnit.Test_Caller
     (LLM_System_Prompt_Tests.Test);

   function Suite return AUnit.Test_Suites.Access_Test_Suite is
      Result : constant AUnit.Test_Suites.Access_Test_Suite :=
        AUnit.Test_Suites.New_Suite;
   begin
      Result.Add_Test
        (LLM_Sys_Prompt_Caller.Create
           ("LLM.System_Prompt default prompt contains preamble",
            LLM_System_Prompt_Tests.Test_Default_Prompt_Contains_Preamble'
              Access));
      Result.Add_Test
        (LLM_Sys_Prompt_Caller.Create
           ("LLM.System_Prompt default prompt lists built-in tools",
            LLM_System_Prompt_Tests.Test_Default_Prompt_Lists_Tools'Access));
      Result.Add_Test
        (LLM_Sys_Prompt_Caller.Create
           ("LLM.System_Prompt uses injected executable path",
            LLM_System_Prompt_Tests.Test_Prompt_Uses_Injected_Executable_Path'
              Access));
      Result.Add_Test
        (LLM_Sys_Prompt_Caller.Create
           ("LLM.System_Prompt quotes executable path",
            LLM_System_Prompt_Tests.Test_Prompt_Quotes_Executable_Path'
              Access));
      Result.Add_Test
        (LLM_Sys_Prompt_Caller.Create
           ("LLM.System_Prompt default prompt contains guidelines",
            LLM_System_Prompt_Tests.Test_Default_Prompt_Contains_Guidelines'
              Access));
      Result.Add_Test
        (LLM_Sys_Prompt_Caller.Create
           ("LLM.System_Prompt default prompt contains math guidance",
            LLM_System_Prompt_Tests
              .Test_Default_Prompt_Contains_Display_Math_Guidance'
              Access));
      Result.Add_Test
        (LLM_Sys_Prompt_Caller.Create
           ("LLM.System_Prompt default prompt contains cwd",
            LLM_System_Prompt_Tests.Test_Default_Prompt_Contains_Cwd'Access));
      Result.Add_Test
        (LLM_Sys_Prompt_Caller.Create
           ("LLM.System_Prompt default prompt contains date",
            LLM_System_Prompt_Tests.Test_Default_Prompt_Contains_Date'Access));
      Result.Add_Test
        (LLM_Sys_Prompt_Caller.Create
           ("LLM.System_Prompt agent appended to prompt",
            LLM_System_Prompt_Tests.Test_Agent_Appended'Access));
      Result.Add_Test
        (LLM_Sys_Prompt_Caller.Create
           ("LLM.System_Prompt agent prompt appears in built prompt",
            LLM_System_Prompt_Tests.Test_Agent_Prompt_Appears'Access));
      Result.Add_Test
        (LLM_Sys_Prompt_Caller.Create
           ("LLM.System_Prompt no-tools suppresses tool list",
            LLM_System_Prompt_Tests.Test_No_Tools_Suppresses_Tool_List'
              Access));
      Result.Add_Test
        (LLM_Sys_Prompt_Caller.Create
           ("LLM.System_Prompt injects context sections",
            LLM_System_Prompt_Tests.Test_Context_Sections_Injected'Access));
      Result.Add_Test
        (LLM_Sys_Prompt_Caller.Create
           ("LLM.System_Prompt injects skills section",
            LLM_System_Prompt_Tests.Test_Skills_Section_Injected'Access));
      Result.Add_Test
        (LLM_Sys_Prompt_Caller.Create
           ("LLM.System_Prompt empty context section is silent",
            LLM_System_Prompt_Tests.Test_Empty_Context_Sections_Silent'
              Access));
      Result.Add_Test
        (LLM_Sys_Prompt_Caller.Create
           ("LLM.System_Prompt default prompt contains current shell",
            LLM_System_Prompt_Tests.Test_Default_Prompt_Contains_Shell'
              Access));
      Result.Add_Test
        (LLM_Sys_Prompt_Caller.Create
           ("LLM.System_Prompt preserves section order",
            LLM_System_Prompt_Tests.Test_Section_Order'Access));
      Result.Add_Test
        (LLM_Sys_Prompt_Caller.Create
           ("LLM.System_Prompt memory block injected when provided",
            LLM_System_Prompt_Tests.Test_Memory_Block_Injected'Access));
      Result.Add_Test
        (LLM_Sys_Prompt_Caller.Create
           ("LLM.System_Prompt empty memory block absent from prompt",
            LLM_System_Prompt_Tests.Test_Memory_Block_Absent_When_Empty'
              Access));
      Result.Add_Test
        (LLM_Sys_Prompt_Caller.Create
           ("LLM.System_Prompt renders all template markers",
            LLM_System_Prompt_Tests.Test_Static_Template_Markers_Rendered'
              Access));
      Result.Add_Test
        (LLM_Sys_Prompt_Caller.Create
           ("LLM.System_Prompt removes template sections without tools",
            LLM_System_Prompt_Tests.Test_No_Tools_Removes_Template_Sections'
              Access));
      Result.Add_Test
        (LLM_Sys_Prompt_Caller.Create
           ("LLM.System_Prompt renders terminal tool policy",
            LLM_System_Prompt_Tests.Test_Terminal_Tool_Policy_Rendered'
              Access));
      Result.Add_Test
        (LLM_Sys_Prompt_Caller.Create
           ("LLM.System_Prompt renders coordinator section",
            LLM_System_Prompt_Tests.Test_Coordinator_Section_Rendered'Access));
      Result.Add_Test
        (LLM_Sys_Prompt_Caller.Create
           ("LLM.System_Prompt omits coordinator launch guidance when"
            & " disabled",
            LLM_System_Prompt_Tests.Test_Coordinator_Launch_Guidance_Absent'
              Access));
      Result.Add_Test
        (LLM_Sys_Prompt_Caller.Create
           ("LLM.System_Prompt keeps launch guidance in one coordinator"
            & " block",
            LLM_System_Prompt_Tests
              .Test_Coordinator_Block_Contains_All_Launch_Guidance'Access));

      return Result;
   end Suite;

end LLM_System_Prompt_Tests;
