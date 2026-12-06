--  Coyote_GUI.Footer_Group — content-sized status fields.
--  Project: coyote

with Gtk.Flow_Box;

package Coyote_GUI.Footer_Group is

   --  Create a GTK3 container for cells in reading order. A cell may
   --  contain a caption and shrinkable value, or another footer group.
   --  Pack cells at natural width, wrapping before a cell that would not
   --  fit. A cell wider than an entire row gets the full row width.
   --  Call on the GTK task.
   procedure Gtk_New (Group : out Gtk.Flow_Box.Gtk_Flow_Box);

end Coyote_GUI.Footer_Group;
