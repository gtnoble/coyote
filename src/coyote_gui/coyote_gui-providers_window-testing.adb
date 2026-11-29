--  Coyote_GUI.Providers_Window.Testing body.
--
--  Project: coyote

package body Coyote_GUI.Providers_Window.Testing is

   function Provider_View
     (S : Coyote_GUI.Providers_Window.Instance)
      return Gtk.Tree_View.Gtk_Tree_View
   is
   begin
      return S.Provider_View;
   end Provider_View;

   function Detail_Caption
     (S : Coyote_GUI.Providers_Window.Instance)
      return Gtk.Label.Gtk_Label
   is
   begin
      return S.Detail_Caption;
   end Detail_Caption;

   function Status_Field
     (S : Coyote_GUI.Providers_Window.Instance)
      return Gtk.Label.Gtk_Label
   is
   begin
      return S.Status_Field;
   end Status_Field;

   function Login_Button
     (S : Coyote_GUI.Providers_Window.Instance)
      return Gtk.Button.Gtk_Button
   is
   begin
      return S.Login_Button;
   end Login_Button;

   function Key_Button
     (S : Coyote_GUI.Providers_Window.Instance)
      return Gtk.Button.Gtk_Button
   is
   begin
      return S.Key_Button;
   end Key_Button;

   function Refresh_Button
     (S : Coyote_GUI.Providers_Window.Instance)
      return Gtk.Button.Gtk_Button
   is
   begin
      return S.Refresh_Button;
   end Refresh_Button;

   function Logout_Button
     (S : Coyote_GUI.Providers_Window.Instance)
      return Gtk.Button.Gtk_Button
   is
   begin
      return S.Logout_Button;
   end Logout_Button;

end Coyote_GUI.Providers_Window.Testing;
