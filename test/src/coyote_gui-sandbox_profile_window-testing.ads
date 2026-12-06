--  Coyote_GUI.Sandbox_Profile_Window.Testing — test accessors.
--
--  Project: coyote

with Gtk.Button;
with Gtk.List_Store;
with Gtk.Window;
with Gtk.Tree_View;

package Coyote_GUI.Sandbox_Profile_Window.Testing is

   function Path_View
     (S : Coyote_GUI.Sandbox_Profile_Window.Instance)
      return Gtk.Tree_View.Gtk_Tree_View;

   function Add_Path_Button
     (S : Coyote_GUI.Sandbox_Profile_Window.Instance)
      return Gtk.Button.Gtk_Button;

   function Edit_Path_Button
     (S : Coyote_GUI.Sandbox_Profile_Window.Instance)
      return Gtk.Button.Gtk_Button;

   function Remove_Path_Button
     (S : Coyote_GUI.Sandbox_Profile_Window.Instance)
      return Gtk.Button.Gtk_Button;

   function Path_Store (S : Instance) return Gtk.List_Store.Gtk_List_Store;

   function Manager_Window (S : Instance) return Gtk.Window.Gtk_Window;

end Coyote_GUI.Sandbox_Profile_Window.Testing;
