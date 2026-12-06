--  Coyote_GUI.Sandbox_Profile_Window.Testing body.
--
--  Project: coyote

package body Coyote_GUI.Sandbox_Profile_Window.Testing is

   function Path_View
     (S : Coyote_GUI.Sandbox_Profile_Window.Instance)
      return Gtk.Tree_View.Gtk_Tree_View
   is
   begin
      return S.Path_View;
   end Path_View;

   function Add_Path_Button
     (S : Coyote_GUI.Sandbox_Profile_Window.Instance)
      return Gtk.Button.Gtk_Button
   is
   begin
      return S.Add_Path_Button;
   end Add_Path_Button;

   function Edit_Path_Button
     (S : Coyote_GUI.Sandbox_Profile_Window.Instance)
      return Gtk.Button.Gtk_Button
   is
   begin
      return S.Edit_Path_Button;
   end Edit_Path_Button;

   function Remove_Path_Button
     (S : Coyote_GUI.Sandbox_Profile_Window.Instance)
      return Gtk.Button.Gtk_Button
   is
   begin
      return S.Remove_Path_Button;
   end Remove_Path_Button;

   function Path_Store (S : Instance) return Gtk.List_Store.Gtk_List_Store is
   begin
      return S.Path_Store;
   end Path_Store;

   function Manager_Window (S : Instance) return Gtk.Window.Gtk_Window is
   begin
      return S.Window;
   end Manager_Window;

end Coyote_GUI.Sandbox_Profile_Window.Testing;
