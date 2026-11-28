--  Coyote_GUI.Response_Table — width-aware native Markdown tables.
--  Project: coyote

with Gtk.Grid;
with Gtk.Label;
with Gtk.Scrolled_Window;
with Gtk.Widget;

private package Coyote_GUI.Response_Table is

   --  The grid distributes width between the cells' minimum and natural
   --  requisitions. Its local scroller never widens the transcript.
   procedure Gtk_New
     (Scroll : out Gtk.Scrolled_Window.Gtk_Scrolled_Window;
      Grid   : out Gtk.Grid.Gtk_Grid);

   --  Selectable GTK label whose natural width is its unwrapped text width.
   procedure Gtk_New_Cell (Cell : out Gtk.Label.Gtk_Label);

   --  For capture only: return the wrapper if some columns are scrolled out.
   function Overflowing_Wrapper
     (Grid : not null access Gtk.Grid.Gtk_Grid_Record'Class)
      return Gtk.Widget.Gtk_Widget;

end Coyote_GUI.Response_Table;
