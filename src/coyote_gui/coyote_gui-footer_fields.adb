--  Coyote_GUI.Footer_Fields body.

with Coyote_App.Utils; use Coyote_App.Utils;
with Glib; use Glib;
with Gtk.Overlay;
with Gtk.Size_Group;
with Gtk.Style_Context;
with Gtk.Widget;
with Pango.Layout;

package body Coyote_GUI.Footer_Fields is

   procedure New_Cell
     (Cell    : out Gtk.Box.Gtk_Box;
      Caption : out Gtk.Label.Gtk_Label;
      Name    :     String)
   is
   begin
      Gtk.Box.Gtk_New_Hbox (Cell, False, 4);
      Gtk.Label.Gtk_New (Caption, Name & ":");
      Gtk.Style_Context.Get_Style_Context (Caption).Add_Class
        ("coyote-status-caption");
      Cell.Pack_Start (Caption, False, False, 0);
   end New_Cell;

   procedure New_Text
     (Cell       : out Gtk.Box.Gtk_Box;
      Caption    : out Gtk.Label.Gtk_Label;
      Value      : out Gtk.Label.Gtk_Label;
      Name       :     String;
      Selectable :     Boolean := False)
   is
   begin
      New_Cell (Cell, Caption, Name);
      Gtk.Label.Gtk_New (Value);
      Value.Set_Selectable (Selectable);
      Value.Set_Single_Line_Mode (True);
      Value.Set_Xalign (0.0);
      Value.Set_Valign (Gtk.Widget.Align_Center);
      Value.Set_Ellipsize (Pango.Layout.Ellipsize_Middle);
      Cell.Pack_Start (Value, True, True, 0);
   end New_Text;

   procedure New_Meter
     (Cell    : out Gtk.Box.Gtk_Box;
      Caption : out Gtk.Label.Gtk_Label;
      Meter   : out Gtk.Progress_Bar.Gtk_Progress_Bar;
      Readout : out Gtk.Label.Gtk_Label;
      Name    :     String)
   is
      Overlay : Gtk.Overlay.Gtk_Overlay;
      Sizing  : Gtk.Size_Group.Gtk_Size_Group;
   begin
      New_Cell (Cell, Caption, Name);
      Gtk.Overlay.Gtk_New (Overlay);
      Gtk.Progress_Bar.Gtk_New (Meter);
      Meter.Set_Show_Text (False);
      Meter.Set_Valign (Gtk.Widget.Align_Center);
      Overlay.Add (Meter);
      Gtk.Label.Gtk_New (Readout);
      Readout.Set_Valign (Gtk.Widget.Align_Center);
      Readout.Set_Margin_Start (4);
      Readout.Set_Margin_End (4);
      Readout.Set_Ellipsize (Pango.Layout.Ellipsize_End);
      Overlay.Add_Overlay (Readout);
      Overlay.Set_Overlay_Pass_Through (Readout, True);
      --  GTK3 overlays do not contribute to their parent's size request.
      Gtk.Size_Group.Gtk_New (Sizing, Gtk.Size_Group.Both);
      Sizing.Add_Widget (Meter);
      Sizing.Add_Widget (Readout);
      Sizing.Unref;
      Cell.Pack_Start (Overlay, True, True, 0);
   end New_Meter;

   procedure New_Context
     (Cell    : out Gtk.Box.Gtk_Box;
      Caption : out Gtk.Label.Gtk_Label;
      Meter   : out Gtk.Progress_Bar.Gtk_Progress_Bar;
      Readout : out Gtk.Label.Gtk_Label) is
   begin
      New_Meter (Cell, Caption, Meter, Readout, "Context used");
   end New_Context;

   procedure Set_Context
     (Meter   : Gtk.Progress_Bar.Gtk_Progress_Bar;
      Readout : Gtk.Label.Gtk_Label;
      Tokens  : Natural;
      Window  : Natural)
   is
   begin
      if Window = 0 then
         Meter.Set_Fraction (0.0);
         Readout.Set_Text ("Unavailable");
         Meter.Set_Tooltip_Text ("Context limit unavailable");
      else
         Meter.Set_Fraction
           (Gdouble (Natural'Min (Tokens, Window)) / Gdouble (Window));
         Readout.Set_Text
           (Format_SI_Count (Tokens) & " of " & Format_SI_Count (Window)
            & " tokens (" & Natural_Image (Context_Percentage (Tokens, Window))
            & "%)");
         Meter.Set_Tooltip_Text
           ("Context used: " & Natural_Image (Tokens) & " of "
            & Natural_Image (Window) & " tokens");
      end if;
   end Set_Context;

   procedure Set_Cache_Reuse
     (Meter   : Gtk.Progress_Bar.Gtk_Progress_Bar;
      Readout : Gtk.Label.Gtk_Label;
      Cached  : Natural;
      Input   : Natural;
      Known   : Boolean;
      Call_Description : String := "the last model call")
   is
      Bounded : constant Natural := Natural'Min (Cached, Input);
   begin
      if not Known or else Input = 0 then
         Meter.Set_Fraction (0.0);
         Readout.Set_Text ("Unavailable");
         Meter.Set_Tooltip_Text ("Cache reuse data unavailable");
      else
         Meter.Set_Fraction (Gdouble (Bounded) / Gdouble (Input));
         Readout.Set_Text
           (Format_SI_Count (Cached) & " of " & Format_SI_Count (Input)
            & " input tokens ("
            & Natural_Image (Context_Percentage (Cached, Input)) & "%)");
         Meter.Set_Tooltip_Text
           ("Cache reuse rate: " & Natural_Image (Cached) & " of "
            & Natural_Image (Input) & " input tokens in " & Call_Description);
      end if;
   end Set_Cache_Reuse;

end Coyote_GUI.Footer_Fields;
