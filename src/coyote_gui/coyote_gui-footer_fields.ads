--  Native field cells shared by the status bar and transcript summaries.

with Gtk.Box;
with Gtk.Label;
with Gtk.Progress_Bar;

package Coyote_GUI.Footer_Fields is

   --  Cells contain a caption and either a shrinkable label or a meter.
   --  Call on the GTK task; the caller owns placement and focus policy.
   procedure New_Text
     (Cell       : out Gtk.Box.Gtk_Box;
      Caption    : out Gtk.Label.Gtk_Label;
      Value      : out Gtk.Label.Gtk_Label;
      Name       :     String;
      Selectable :     Boolean := False);

   procedure New_Meter
     (Cell    : out Gtk.Box.Gtk_Box;
      Caption : out Gtk.Label.Gtk_Label;
      Meter   : out Gtk.Progress_Bar.Gtk_Progress_Bar;
      Readout : out Gtk.Label.Gtk_Label;
      Name    :     String);

   procedure New_Context
     (Cell    : out Gtk.Box.Gtk_Box;
      Caption : out Gtk.Label.Gtk_Label;
      Meter   : out Gtk.Progress_Bar.Gtk_Progress_Bar;
      Readout : out Gtk.Label.Gtk_Label);

   procedure Set_Context
     (Meter   : Gtk.Progress_Bar.Gtk_Progress_Bar;
      Readout : Gtk.Label.Gtk_Label;
      Tokens  : Natural;
      Window  : Natural);

   --  The input and cache-read counts come from the same completed call.
   procedure Set_Cache_Reuse
     (Meter   : Gtk.Progress_Bar.Gtk_Progress_Bar;
      Readout : Gtk.Label.Gtk_Label;
      Cached  : Natural;
      Input   : Natural;
      Known   : Boolean;
      Call_Description : String := "the last model call");

end Coyote_GUI.Footer_Fields;
