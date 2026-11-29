--  Coyote_GUI.Providers_Window.Testing -- test accessors.
--
--  Project: coyote

with Gtk.Button;
with Gtk.Label;
with Gtk.Tree_View;

package Coyote_GUI.Providers_Window.Testing is

   function Provider_View
     (S : Coyote_GUI.Providers_Window.Instance)
      return Gtk.Tree_View.Gtk_Tree_View;

   function Detail_Caption
     (S : Coyote_GUI.Providers_Window.Instance)
      return Gtk.Label.Gtk_Label;

   function Status_Field
     (S : Coyote_GUI.Providers_Window.Instance)
      return Gtk.Label.Gtk_Label;

   function Login_Button
     (S : Coyote_GUI.Providers_Window.Instance)
      return Gtk.Button.Gtk_Button;

   function Key_Button
     (S : Coyote_GUI.Providers_Window.Instance)
      return Gtk.Button.Gtk_Button;

   function Refresh_Button
     (S : Coyote_GUI.Providers_Window.Instance)
      return Gtk.Button.Gtk_Button;

   function Logout_Button
     (S : Coyote_GUI.Providers_Window.Instance)
      return Gtk.Button.Gtk_Button;

end Coyote_GUI.Providers_Window.Testing;
