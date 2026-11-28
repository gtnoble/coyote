--  Coyote_GUI.Transcript_Text_View body.
--  Project: coyote

with Glib; use Glib;
with Glib.Main;
with Glib.Object;
with Gtk.Widget;
with System;

package body Coyote_GUI.Transcript_Text_View is

   use type Glib.Main.G_Source_Id;

   type View_Record is new Gtk.Text_View.Gtk_Text_View_Record with record
      Last_Width : Gint := 0;
      Reflow     : Glib.Main.G_Source_Id := Glib.Main.No_Source_Id;
   end record;
   type View_Access is access all View_Record;

   package Reflow_Sources is new Glib.Main.Generic_Sources (View_Access);

   Class_Record : Glib.Object.Ada_GObject_Class :=
     Glib.Object.Uninitialized_Class;

   procedure Preferred_Width
     (Widget       : System.Address;
      Minimum_Size : out Gint;
      Natural_Size : out Gint)
   with Convention => C;

   procedure Preferred_Width
     (Widget       : System.Address;
      Minimum_Size : out Gint;
      Natural_Size : out Gint)
   is
      pragma Unreferenced (Widget);
   begin
      --  The previous wrap width is not a minimum for the next allocation.
      Minimum_Size := 1;
      Natural_Size := 1;
   end Preferred_Width;

   procedure Class_Init (Klass : Glib.Object.GObject_Class)
   with Convention => C;

   procedure Class_Init (Klass : Glib.Object.GObject_Class) is
   begin
      Gtk.Widget.Set_Default_Get_Preferred_Width_Handler
        (Klass, Preferred_Width'Access);
   end Class_Init;

   function Recheck_Height (View : View_Access) return Boolean is
   begin
      View.Reflow := Glib.Main.No_Source_Id;
      View.Queue_Resize;
      return False;
   end Recheck_Height;

   procedure On_Size_Allocate
     (Widget     : access Gtk.Widget.Gtk_Widget_Record'Class;
      Allocation : Gtk.Widget.Gtk_Allocation)
   is
      View : constant View_Access := View_Access (Widget);
   begin
      if Allocation.Width /= View.Last_Width then
         View.Last_Width := Allocation.Width;
         --  The parent text view wraps at the allocated width. Ask for the
         --  resulting height after this allocation, not from inside it.
         if View.Reflow = Glib.Main.No_Source_Id then
            View.Reflow := Reflow_Sources.Idle_Add
              (Recheck_Height'Access, View);
         end if;
      end if;
   end On_Size_Allocate;

   procedure On_Destroy
     (Widget : access Gtk.Widget.Gtk_Widget_Record'Class)
   is
      View : constant View_Access := View_Access (Widget);
   begin
      if View.Reflow /= Glib.Main.No_Source_Id then
         Glib.Main.Remove (View.Reflow);
         View.Reflow := Glib.Main.No_Source_Id;
      end if;
   end On_Destroy;

   procedure Gtk_New
     (View   : out Gtk.Text_View.Gtk_Text_View;
      Buffer : not null access Gtk.Text_Buffer.Gtk_Text_Buffer_Record'Class)
   is
      Self : constant View_Access := new View_Record;
   begin
      Glib.Object.Initialize_Class_Record
        (Ancestor     => Gtk.Text_View.Get_Type,
         Class_Record => Class_Record,
         Type_Name    => "CoyoteTranscriptTextView",
         Class_Init   => Class_Init'Access);
      Glib.Object.G_New (Self, Class_Record.The_Type);
      Self.Set_Buffer (Buffer);
      Self.On_Size_Allocate (On_Size_Allocate'Access, After => True);
      Self.On_Destroy (On_Destroy'Access);
      View := Gtk.Text_View.Gtk_Text_View (Self);
   end Gtk_New;

end Coyote_GUI.Transcript_Text_View;
