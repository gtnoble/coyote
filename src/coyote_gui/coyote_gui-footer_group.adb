--  Coyote_GUI.Footer_Group body.
--  Project: coyote

with Glib; use Glib;
with Glib.Object;
with Gtk.Enums;
with Gtk.Flow_Box_Child;
with Gtk.Widget;
with System;

package body Coyote_GUI.Footer_Group is

   use type Gtk.Enums.Gtk_Text_Direction;
   use type Gtk.Flow_Box_Child.Gtk_Flow_Box_Child;

   Class_Record : Glib.Object.Ada_GObject_Class :=
     Glib.Object.Uninitialized_Class;

   function As_Group
     (Widget : System.Address) return Gtk.Flow_Box.Gtk_Flow_Box is
   begin
      return Gtk.Flow_Box.Gtk_Flow_Box (Gtk.Widget.Convert (Widget));
   end As_Group;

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
      Group : constant Gtk.Flow_Box.Gtk_Flow_Box := As_Group (Widget);
      Gap   : constant Gint := Gint (Group.Get_Column_Spacing);
      Cell  : Gtk.Flow_Box_Child.Gtk_Flow_Box_Child;
      Index : Gint := 0;
      Min, Nat : Gint;
   begin
      Minimum_Size := 0;
      Natural_Size := 0;
      loop
         Cell := Group.Get_Child_At_Index (Index);
         exit when Cell = null;
         if Cell.Get_Visible then
            Cell.Get_Preferred_Width (Min, Nat);
            Minimum_Size := Gint'Max (Minimum_Size, Min);
            if Natural_Size > 0 then
               Natural_Size := Natural_Size + Gap;
            end if;
            Natural_Size := Natural_Size + Nat;
         end if;
         Index := Index + 1;
      end loop;
   end Preferred_Width;

   procedure Layout
     (Group    : Gtk.Flow_Box.Gtk_Flow_Box;
      Bounds   : Gtk.Widget.Gtk_Allocation;
      Allocate : Boolean;
      Height   : out Gint)
   is
      Column_Gap : constant Gint := Gint (Group.Get_Column_Spacing);
      Row_Gap    : constant Gint := Gint (Group.Get_Row_Spacing);
      RTL        : constant Boolean :=
        Group.Get_Direction = Gtk.Enums.Text_Dir_Rtl;
      Used       : Gint := 0;
      Row_Height : Gint := 0;
      X, Y       : Gint := 0;
      Index      : Gint := 0;
      Cell       : Gtk.Flow_Box_Child.Gtk_Flow_Box_Child;
      Min, Nat   : Gint;
      Width, Cell_Height : Gint;
      Area       : Gtk.Widget.Gtk_Allocation;
   begin
      loop
         Cell := Group.Get_Child_At_Index (Index);
         exit when Cell = null;
         if Cell.Get_Visible then
            Cell.Get_Preferred_Width (Min, Nat);
            Width := Gint'Min (Nat, Bounds.Width);
            X := (if Used = 0 then 0 else Used + Column_Gap);
            if Used > 0 and then X + Width > Bounds.Width then
               Y := Y + Row_Height + Row_Gap;
               X := 0;
               Row_Height := 0;
            end if;
            Cell.Get_Preferred_Height_For_Width (Width, Min, Cell_Height);
            Row_Height := Gint'Max (Row_Height, Cell_Height);
            if Allocate then
               Area :=
                 (X      => (if RTL then Bounds.Width - X - Width else X),
                  Y      => Y,
                  Width  => Width,
                  Height => Cell_Height);
               Cell.Size_Allocate (Area);
            end if;
            Used := X + Width;
         end if;
         Index := Index + 1;
      end loop;
      Height := Y + Row_Height;
   end Layout;

   procedure Preferred_Height_For_Width
     (Widget       : System.Address;
      Width        : Gint;
      Minimum_Size : out Gint;
      Natural_Size : out Gint)
   with Convention => C;

   procedure Preferred_Height_For_Width
     (Widget       : System.Address;
      Width        : Gint;
      Minimum_Size : out Gint;
      Natural_Size : out Gint)
   is
      Bounds : constant Gtk.Widget.Gtk_Allocation :=
        (X => 0, Y => 0, Width => Gint'Max (1, Width), Height => 0);
   begin
      Layout (As_Group (Widget), Bounds, False, Natural_Size);
      Minimum_Size := Natural_Size;
   end Preferred_Height_For_Width;

   procedure Preferred_Height
     (Widget       : System.Address;
      Minimum_Size : out Gint;
      Natural_Size : out Gint)
   with Convention => C;

   procedure Preferred_Height
     (Widget       : System.Address;
      Minimum_Size : out Gint;
      Natural_Size : out Gint)
   is
      Min, Nat : Gint;
   begin
      Preferred_Width (Widget, Min, Nat);
      Preferred_Height_For_Width (Widget, Min, Minimum_Size, Natural_Size);
   end Preferred_Height;

   procedure On_Size_Allocate
     (Widget     : access Gtk.Widget.Gtk_Widget_Record'Class;
      Allocation : Gtk.Widget.Gtk_Allocation)
   is
      Height : Gint;
   begin
      --  Keep the FlowBox window and drawing setup, but replace its
      --  stretched child allocations with the measured rows.
      Layout (Gtk.Flow_Box.Gtk_Flow_Box (Widget), Allocation, True, Height);
   end On_Size_Allocate;

   procedure Class_Init (Klass : Glib.Object.GObject_Class)
   with Convention => C;

   procedure Class_Init (Klass : Glib.Object.GObject_Class) is
   begin
      Gtk.Widget.Set_Default_Get_Preferred_Width_Handler
        (Klass, Preferred_Width'Access);
      Gtk.Widget.Set_Default_Get_Preferred_Height_Handler
        (Klass, Preferred_Height'Access);
      Gtk.Widget.Set_Default_Get_Preferred_Height_For_Width_Handler
        (Klass, Preferred_Height_For_Width'Access);
   end Class_Init;

   procedure Gtk_New (Group : out Gtk.Flow_Box.Gtk_Flow_Box) is
   begin
      Group := new Gtk.Flow_Box.Gtk_Flow_Box_Record;
      Glib.Object.Initialize_Class_Record
        (Ancestor     => Gtk.Flow_Box.Get_Type,
         Class_Record => Class_Record,
         Type_Name    => "CoyoteFooterGroup",
         Class_Init   => Class_Init'Access);
      Glib.Object.G_New (Group, Class_Record.The_Type);
      Group.Set_Selection_Mode (Gtk.Enums.Selection_None);
      Group.Set_Activate_On_Single_Click (False);
      Group.Set_Column_Spacing (8);
      Group.Set_Row_Spacing (2);
      Group.On_Size_Allocate (On_Size_Allocate'Access, After => True);
   end Gtk_New;

   procedure Add_Cell
     (Group : Gtk.Flow_Box.Gtk_Flow_Box;
      Cell  : not null access Gtk.Widget.Gtk_Widget_Record'Class)
   is
      Child : Gtk.Flow_Box_Child.Gtk_Flow_Box_Child;
   begin
      Gtk.Flow_Box_Child.Gtk_New (Child);
      Child.Set_Can_Focus (False);
      Child.Add (Cell);
      Group.Insert (Child, -1);
   end Add_Cell;

end Coyote_GUI.Footer_Group;
