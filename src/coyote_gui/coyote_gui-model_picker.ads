--  Coyote_GUI.Model_Picker — reusable GTK model selection dialog.
--
--  The picker is modal and must be called on the GTK main-loop thread.  It
--  returns the user's choice without changing agent state or persisting data.
--
--  Project: coyote

with Ada.Strings.Unbounded;
with Gtk.Window;
with LLM.Model_Registry;
with LLM.Settings;

package Coyote_GUI.Model_Picker is

   type Selection_Status is
     (Cancelled,
      Selected,
      Use_Default);

   type Selection_Result (Status : Selection_Status := Cancelled) is record
      --  Canonical requested thinking level.  Populated for Selected and
      --  Use_Default: "off", "minimal", "low", "medium", "high", or
      --  "xhigh".  The empty string means inherit the current/default
      --  level and is distinct from an explicit "off".
      Thinking : Ada.Strings.Unbounded.Unbounded_String :=
        Ada.Strings.Unbounded.Null_Unbounded_String;
      case Status is
         when Selected =>
            Model_Spec : Ada.Strings.Unbounded.Unbounded_String;
         when Cancelled
            | Use_Default =>
            null;
      end case;
   end record;

   type Refresh_Request_Handler is access procedure;
   type Models_Updated_Handler is access procedure
     (Models : LLM.Model_Registry.Model_Info_Vectors.Vector);

   --  Replace the rows in the active picker.  Must be called on the GTK
   --  main-loop thread.
   procedure Update_Models
     (Models : LLM.Model_Registry.Model_Info_Vectors.Vector);

   --  Show the common searchable model picker and return its choice.  When
   --  Allow_Default is true, the picker includes an explicit fallback row.
   --  Initial_Spec selects a matching provider/model row when available.
   --
   --  Initial_Thinking selects the requested thinking level.  Accepted input
   --  is case-insensitive and empty input means inherit when
   --  Allow_Default_Thinking is true (otherwise it means off).  The result's
   --  Thinking is always canonical: "off", "minimal", "low", "medium",
   --  "high", or "xhigh", with "" reserved for inherit.  Initial_Thinking
   --  and Allow_Default_Thinking are appended so existing positional calls
   --  retain their meaning.
   --
   --  Every level is offered regardless of the registry's Reasoning flag,
   --  because the catalogue does not reliably describe per-model support.
   --  The dialog labels the level as requested; a provider may map or reject
   --  an unsupported request.  Row activation does not commit: Select (or its
   --  mnemonic) is the only confirmation, so a model and thinking level can
   --  be chosen together.
   function Choose
     (Parent        : not null access Gtk.Window.Gtk_Window_Record'Class;
      Models        : LLM.Model_Registry.Model_Info_Vectors.Vector;
      Price_Display : LLM.Settings.Price_Display_Mode;
      Initial_Spec  : String  := "";
      Allow_Default : Boolean := False;
      Refresh       : Refresh_Request_Handler := null;
      Models_Updated : Models_Updated_Handler := null;
      Initial_Thinking       : String  := "off";
      Allow_Default_Thinking : Boolean := False)
      return Selection_Result;

end Coyote_GUI.Model_Picker;
