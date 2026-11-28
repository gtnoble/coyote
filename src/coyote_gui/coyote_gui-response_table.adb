--  Coyote_GUI.Response_Table body.
--  Project: coyote

with Glib; use Glib;
with Glib.Object;
with Gtk.Adjustment;
with Gtk.Enums;
with Pango.Context;
with Pango.Enums;
with Pango.Font;
with Pango.Layout;
with System;

package body Coyote_GUI.Response_Table is

   use type Gtk.Widget.Gtk_Widget;

   type Scroll_Record is
     new Gtk.Scrolled_Window.Gtk_Scrolled_Window_Record with record
      Grid : Gtk.Grid.Gtk_Grid;
   end record;
   type Scroll_Access is access all Scroll_Record;

   Cell_Class, Scroll_Class : Glib.Object.Ada_GObject_Class :=
     Glib.Object.Uninitialized_Class;

   function Em_Pixels (Layout : Pango.Layout.Pango_Layout) return Gdouble is
      function Resolution (Context : System.Address) return Gdouble
      with Import, Convention => C,
        External_Name => "pango_cairo_context_get_resolution";

      Context : constant Pango.Context.Pango_Context := Layout.Get_Context;
      Font    : constant Pango.Font.Pango_Font_Description :=
        Context.Get_Font_Description;
      Size    : constant Gdouble :=
        Gdouble (Pango.Font.Get_Size (Font)) /
        Gdouble (Pango.Enums.Pango_Scale);
      DPI     : constant Gdouble :=
        Resolution (Glib.Object.Get_Object (Context));
   begin
      if Pango.Font.Get_Size_Is_Absolute (Font) then
         return Size;
      else
         return Size * (if DPI > 0.0 then DPI else 96.0) / 72.0;
      end if;
   end Em_Pixels;

   procedure Cell_Width
     (Widget : System.Address; Minimum_Size, Natural_Size : out Gint)
   with Convention => C;

   procedure Cell_Width
     (Widget : System.Address; Minimum_Size, Natural_Size : out Gint)
   is
      Cell   : constant Gtk.Label.Gtk_Label :=
        Gtk.Label.Gtk_Label (Glib.Object.Get_User_Data_Or_Null (Widget));
      Layout : constant Pango.Layout.Pango_Layout := Cell.Get_Layout.Copy;
      Em_Min : constant Gint :=
        Gint (Gdouble'Ceiling (8.0 * Em_Pixels (Layout)));
      Unused, Cluster : Gint;
   begin
      Layout.Set_Width (-1);
      Layout.Get_Pixel_Size (Natural_Size, Unused);
      Minimum_Size := Gint'Min (Em_Min, Natural_Size);
      if Natural_Size > Minimum_Size then
         --  A one-unit line forces Pango to break at every permissible
         --  character boundary. Combining sequences and emoji stay intact.
         Layout.Set_Wrap (Pango.Enums.Pango_Wrap_Char);
         Layout.Set_Width (1);
         Layout.Get_Pixel_Size (Cluster, Unused);
         Minimum_Size := Gint'Min
           (Natural_Size, Gint'Max (Minimum_Size, Cluster));
      end if;
      Layout.Unref;
   end Cell_Width;

   procedure Scroll_Height_For_Width
     (Widget : System.Address; Width : Gint;
      Minimum_Size, Natural_Size : out Gint)
   with Convention => C;

   procedure Scroll_Height_For_Width
     (Widget : System.Address; Width : Gint;
      Minimum_Size, Natural_Size : out Gint)
   is
      Scroll : constant Scroll_Access :=
        Scroll_Access (Glib.Object.Get_User_Data_Or_Null (Widget));
      Grid_Min, Grid_Nat : Gint;
   begin
      Scroll.Grid.Get_Preferred_Width (Grid_Min, Grid_Nat);
      Scroll.Grid.Get_Preferred_Height_For_Width
        (Gint'Max (Width, Grid_Min), Minimum_Size, Natural_Size);
      if Width < Grid_Min then
         declare
            Bar_Min, Bar_Nat : Gint;
         begin
            Scroll.Get_Hscrollbar.Get_Preferred_Height (Bar_Min, Bar_Nat);
            Minimum_Size := Minimum_Size + Bar_Min;
            Natural_Size := Natural_Size + Bar_Nat;
         end;
      end if;
   end Scroll_Height_For_Width;

   procedure Scroll_Height
     (Widget : System.Address; Minimum_Size, Natural_Size : out Gint)
   with Convention => C;

   procedure Scroll_Height
     (Widget : System.Address; Minimum_Size, Natural_Size : out Gint)
   is
      Scroll : constant Scroll_Access :=
        Scroll_Access (Glib.Object.Get_User_Data_Or_Null (Widget));
      Width_Min, Width_Nat : Gint;
   begin
      Scroll.Get_Preferred_Width (Width_Min, Width_Nat);
      Scroll_Height_For_Width (Widget, Width_Min, Minimum_Size, Natural_Size);
   end Scroll_Height;

   procedure Cell_Init (Klass : Glib.Object.GObject_Class)
   with Convention => C;

   procedure Cell_Init (Klass : Glib.Object.GObject_Class) is
   begin
      Gtk.Widget.Set_Default_Get_Preferred_Width_Handler
        (Klass, Cell_Width'Access);
   end Cell_Init;

   procedure Scroll_Init (Klass : Glib.Object.GObject_Class)
   with Convention => C;

   procedure Scroll_Init (Klass : Glib.Object.GObject_Class) is
   begin
      Gtk.Widget.Set_Default_Get_Preferred_Height_Handler
        (Klass, Scroll_Height'Access);
      Gtk.Widget.Set_Default_Get_Preferred_Height_For_Width_Handler
        (Klass, Scroll_Height_For_Width'Access);
   end Scroll_Init;

   procedure Gtk_New
     (Scroll : out Gtk.Scrolled_Window.Gtk_Scrolled_Window;
      Grid   : out Gtk.Grid.Gtk_Grid)
   is
      Self : constant Scroll_Access := new Scroll_Record;
   begin
      Gtk.Grid.Gtk_New (Self.Grid);
      Self.Grid.Set_Column_Spacing (12);
      Self.Grid.Set_Row_Spacing (3);
      --  Without expanding cells, GtkGrid shares surplus equally between
      --  columns up to their natural widths, leaving further room unused.
      Glib.Object.Initialize_Class_Record
        (Ancestor     => Gtk.Scrolled_Window.Get_Type,
         Class_Record => Scroll_Class,
         Type_Name    => "CoyoteResponseTableScroll",
         Class_Init   => Scroll_Init'Access);
      Glib.Object.G_New (Self, Scroll_Class);
      Self.Set_Name ("coyote-response-table-scroll");
      Self.Set_Policy (Gtk.Enums.Policy_Automatic, Gtk.Enums.Policy_Never);
      Self.Set_Overlay_Scrolling (False);
      Self.Add (Self.Grid);
      Grid := Self.Grid;
      Scroll := Gtk.Scrolled_Window.Gtk_Scrolled_Window (Self);
   end Gtk_New;

   procedure Gtk_New_Cell (Cell : out Gtk.Label.Gtk_Label) is
   begin
      Cell := new Gtk.Label.Gtk_Label_Record;
      Glib.Object.Initialize_Class_Record
        (Ancestor     => Gtk.Label.Get_Type,
         Class_Record => Cell_Class,
         Type_Name    => "CoyoteResponseTableCell",
         Class_Init   => Cell_Init'Access);
      Glib.Object.G_New (Cell, Cell_Class);
      Cell.Set_Line_Wrap (True);
      Cell.Set_Line_Wrap_Mode (Pango.Enums.Pango_Wrap_Word_Char);
      Cell.Set_Selectable (True);
      Cell.Set_Halign (Gtk.Widget.Align_Fill);
   end Gtk_New_Cell;

   function Overflowing_Wrapper
     (Grid : not null access Gtk.Grid.Gtk_Grid_Record'Class)
      return Gtk.Widget.Gtk_Widget
   is
      Viewport : constant Gtk.Widget.Gtk_Widget := Grid.Get_Parent;
      Wrapper  : constant Gtk.Widget.Gtk_Widget := Viewport.Get_Parent;
      Scroll   : constant Scroll_Access := Scroll_Access (Wrapper);
      Adjust   : constant Gtk.Adjustment.Gtk_Adjustment :=
        Scroll.Get_Hadjustment;
   begin
      if Adjust.Get_Upper > Adjust.Get_Page_Size then
         return Wrapper;
      end if;
      return null;
   end Overflowing_Wrapper;

end Coyote_GUI.Response_Table;
