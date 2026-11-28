--  Coyote_GUI.Transcript_Text_View — wrapped transcript sizing.
--  Project: coyote

with Gtk.Text_Buffer;
with Gtk.Text_View;

private package Coyote_GUI.Transcript_Text_View is

   --  GTK supplies the width; the wrapped contents determine the height.
   --  Call on the GTK task. Use only for wrapping, read-only views.
   procedure Gtk_New
     (View   : out Gtk.Text_View.Gtk_Text_View;
      Buffer : not null access Gtk.Text_Buffer.Gtk_Text_Buffer_Record'Class);

end Coyote_GUI.Transcript_Text_View;
