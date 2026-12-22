with Gtk.Window;
with LLM.Transcription;

package Coyote_GUI.Dictation_Settings is
   --  Empty means that cloud dictation has not been enabled.
   function Load_Model return String;

   --  Missing or legacy preference files require strict ZDR.
   function Load_Require_ZDR return Boolean;

   --  Atomically persist the model and routing policy.  Model may be empty
   --  to disable cloud dictation while preserving the selected policy.
   procedure Save_Preference (Model : String; Require_ZDR : Boolean);

   --  GTK task only. Uses a worker-provided catalog; no audio or network.
   procedure Choose
     (Parent : access Gtk.Window.Gtk_Window_Record'Class;
      Catalog : LLM.Transcription.Refresh_Result);
end Coyote_GUI.Dictation_Settings;
