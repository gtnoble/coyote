--  Coyote_GUI.Footer_Group — content-sized status fields.
--  Project: coyote

with Gtk.Flow_Box;

package Coyote_GUI.Footer_Group is

   --  Create a GTK3 container for whole caption/value cells. Insert cells
   --  in reading order. Each cell should have a shrinkable value widget.
   --  Rows pack at natural width, except for a cell wider than the row.
   --  Call on the GTK task.
   procedure Gtk_New (Group : out Gtk.Flow_Box.Gtk_Flow_Box);

end Coyote_GUI.Footer_Group;
