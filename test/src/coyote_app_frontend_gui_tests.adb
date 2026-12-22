with Gtk.Message_Dialog;
with Glib.Properties;
with AUnit.Test_Caller;
--  Coyote_App_Frontend_GUI_Tests body.
--
--  Project: coyote

with Ada.Directories;
with Ada.Environment_Variables;
with Ada.Real_Time;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded;
with Ada.Text_IO;
with AUnit.Assertions;
with Coyote_App.Agent_RPC;
with Coyote_App.Utils;
with Coyote_App.History;
with Session_Fixture;
with Coyote_Canvas.Store;
with Coyote_Canvas.Store.Workspaces;
with Coyote_Canvas.Tiles;
with Coyote_Canvas.Revisions;
with Coyote_Canvas.Revisions.Recovery;
with Coyote_Canvas.Document;
with Coyote_Canvas.Import_Service;
with Coyote_Utils;
with GNATCOLL.JSON;
with LLM.Steering;
with LLM.Transcription;
with LLM.Tools.Shell;
with LLM.Types;
with Coyote_App.Agent_RPC.Transport;
with Coyote_App.Frontend.GUI.Testing;
with Coyote_Dictation_Jobs;
with Coyote_GUI;
with Coyote_GUI.Dictation_Settings;
with Coyote_GUI.Prompt_Queue;
with Coyote_GUI.Canvas_Import_Jobs;
with Coyote_Image_Jobs;
with Glib.Error;
with Glib.Main;
with Gtk.File_Chooser_Dialog;
with Coyote_Process_Control;
with GNAT.OS_Lib;
with GNAT.Strings;
with Glib;
with Glib.Values;
with Glib.Object;
with Cairo;
with Cairo.Image_Surface;
with Gdk.Device;
with Gdk.Display;
with Gdk.Event;
with Gdk.Seat;
with Gdk.Window;
with Gdk.Types.Keysyms;
with Gdk.Pixbuf;
with Gdk.Property;
with Gdk.RGBA;
with Gtk.Box;
with Gtk.Accel_Group;
with Gtk.Adjustment;
with Gtk.Bin;
with Gtk.Button;
with Gtk.Color_Button;
with Gtk.Spin_Button;
with Gtk.Handlers;
with Gtk.Drawing_Area;
with Gtk.Radio_Button;
with Gtkada.Types;
with Gtk.Combo_Box_Text;
with LLM.User_Images;
with Gtk.Check_Menu_Item;
with Gtk.Clipboard;
with Gtk.GEntry;
with Gtk.Tree_Selection;
with System;
with Interfaces;
with Interfaces.C;
with Interfaces.C.Strings;
with Gtk.Container;
with Gtk.Dialog;
with Gtk.Enums;
with Gtk.Event_Box;
with Gtk.Flow_Box;
with Gtk.Flow_Box_Child;
with Gtk.Image;
with Gtk.Icon_Theme;
with Gtk.Main;
with Gtk.Label;
with Gtk.Menu;
with Gtk.Menu_Item;
with Gtk.Progress_Bar;
with Gtk.Scrolled_Window;
with Gtk.Separator;
with Gtk.Text_Buffer;
with Gtk.Text_Iter;
with Gtk.Text_View;
with Gtk.Tree_Model;
with Gtk.Tree_View;
with Gtk.Widget;
with Gtk.Window;
with Pango.Context;
with Pango.Enums;
with Pango.Font;
with Pango.Layout;

package body Coyote_App_Frontend_GUI_Tests is

   use AUnit.Assertions;
   use type Glib.Gint;
   use type Glib.Guint;
   use type Glib.Gdouble;
   use type Glib.Object.GObject;
   use type Gtk.Enums.Gtk_Orientation;
   use type Gtk.Box.Gtk_Box;
   use type Gtk.GEntry.Gtk_Entry;
   use type Gtk.Dialog.Gtk_Dialog;
   use type Glib.Main.G_Source_Id;
   use type Gtk.Image.Gtk_Image;
   use type Gtk.Image.Gtk_Image_Type;
   use type Gtk.Icon_Theme.Gtk_Icon_Info;
   use type Gtk.Menu_Item.Gtk_Menu_Item;
   use type Gtk.Progress_Bar.Gtk_Progress_Bar;
   use type GNAT.Strings.String_Access;
   use type Gtk.Separator.Gtk_Separator;
   use type Gtk.Flow_Box.Gtk_Flow_Box;
   use type Gtk.Flow_Box_Child.Gtk_Flow_Box_Child;
   use type Gtk.Scrolled_Window.Gtk_Scrolled_Window;
   use type Gtk.Label.Gtk_Label;
   use type Pango.Layout.Pango_Ellipsize_Mode;
   use type Gtk.Text_View.Gtk_Text_View;
   use type Gtk.Tree_View.Gtk_Tree_View;
   use type Gtk.Tree_Model.Gtk_Tree_Model;
   use type Gtk.Window.Gtk_Window;
   use type Gtk.Widget.Gtk_Widget;
   use type Coyote_GUI.Prompt_Queue.Item_Kind;
   use type Coyote_GUI.Tool_Status;

   procedure Drain_Events is
      Quit : Boolean;
      pragma Unreferenced (Quit);
   begin
      while Gtk.Main.Events_Pending loop
         Quit := Gtk.Main.Main_Iteration;
      end loop;
   end Drain_Events;

   --  Count the direct Gtk.Flow_Box_Child frames in a footer group.  The
   --  production footer no longer relies on configured maximum columns.
   function Flow_Child_Count
     (Group : Gtk.Flow_Box.Gtk_Flow_Box) return Natural
   is
      Count : Natural := 0;
   begin
      loop
         exit when Group.Get_Child_At_Index (Glib.Gint (Count)) = null;
         Count := Count + 1;
      end loop;
      return Count;
   end Flow_Child_Count;

   function Flow_Child
     (Group : Gtk.Flow_Box.Gtk_Flow_Box;
      Index : Natural) return Gtk.Flow_Box_Child.Gtk_Flow_Box_Child is
     (Group.Get_Child_At_Index (Glib.Gint (Index)));

   --  Natural width of one unwrapped footer row.  Gtk.Flow_Box itself reports
   --  only its widest child as its preferred width.
   function Flow_Row_Width
     (Group : Gtk.Flow_Box.Gtk_Flow_Box) return Glib.Gint
   is
      Count : constant Natural := Flow_Child_Count (Group);
      Total : Glib.Gint := 0;
      Minimum, Natural_Width : Glib.Gint;
      Cell : Gtk.Flow_Box_Child.Gtk_Flow_Box_Child;
   begin
      if Count = 0 then
         return 0;
      end if;
      Total := Glib.Gint (Count - 1) * Glib.Gint (Group.Get_Column_Spacing);
      for Index in 0 .. Count - 1 loop
         Cell := Flow_Child (Group, Index);
         Cell.Get_Preferred_Width (Minimum, Natural_Width);
         Total := Total + Glib.Gint'Max (Natural_Width, Minimum);
      end loop;
      return Total;
   end Flow_Row_Width;

   function Display_Available return Boolean is
   begin
      return
        Ada.Environment_Variables.Exists ("DISPLAY")
        or else Ada.Environment_Variables.Exists ("WAYLAND_DISPLAY");
   exception
      when others =>
         return False;
   end Display_Available;

   overriding procedure Set_Up (T : in out Test) is
   begin
      if Display_Available then
         Gtk.Main.Init;
         T.Display_Available := True;
      end if;
   end Set_Up;

   overriding procedure Tear_Down (T : in out Test) is
      pragma Unreferenced (T);
   begin
      null;
   end Tear_Down;

   procedure Test_Layout_And_Shutdown_Lifecycle (T : in out Test) is
      use Coyote_App.Frontend.GUI.Testing;
      use type Pango.Enums.Weight;

      function Font_Weight (Widget : Gtk.Widget.Gtk_Widget)
        return Pango.Enums.Weight
      is
        (Pango.Font.Get_Weight
           (Pango.Context.Get_Font_Description (Widget.Get_Pango_Context)));
      Frontend             : Coyote_App.Frontend.GUI.Instance;
      Outer                : Gtk.Box.Gtk_Box;
      Prompt               : Gtk.Box.Gtk_Box;
      Status               : Gtk.Box.Gtk_Box;
      Status_Content       : Gtk.Box.Gtk_Box;
      Status_Help          : Gtk.Event_Box.Gtk_Event_Box;
      Footer               : Gtk.Flow_Box.Gtk_Flow_Box;
      Activity             : Gtk.Flow_Box.Gtk_Flow_Box;
      Models               : Gtk.Flow_Box.Gtk_Flow_Box;
      Session_Group        : Gtk.Flow_Box.Gtk_Flow_Box;
      Groups               : array (1 .. 3) of Gtk.Flow_Box.Gtk_Flow_Box;
      Progress             : Gtk.Progress_Bar.Gtk_Progress_Bar;
      Conv_Prompt          : Gtk.Separator.Gtk_Separator;
      Prompt_Status        : Gtk.Separator.Gtk_Separator;
      Agents_Window_Widget : Gtk.Window.Gtk_Window;
      Agents_Tree          : Gtk.Tree_View.Gtk_Tree_View;
      Agents_Model         : Gtk.Tree_Model.Gtk_Tree_Model;
   begin
      if not T.Display_Available then
         return;
      end if;
      Coyote_App.Frontend.GUI.Create
        (Frontend, "coyote layout test", Pop_Under => True);
      Outer                := Outer_Box (Frontend);
      Prompt               := Prompt_Box (Frontend);
      Status               := Status_Box (Frontend);
      Status_Content       := Status_Content_Box (Frontend);
      Status_Help          := Status_Event_Box (Frontend);
      Footer               := Status_Footer_Group (Frontend);
      Activity             := Status_Activity_Group (Frontend);
      Models               := Status_Models_Group (Frontend);
      Session_Group        := Status_Session_Group (Frontend);
      Groups               := (Activity, Models, Session_Group);
      Progress             := Context_Progress (Frontend);
      Conv_Prompt          := Conversation_Prompt_Separator (Frontend);
      Prompt_Status        := Prompt_Status_Separator (Frontend);
      Agents_Window_Widget := Agents_Window (Frontend);
      Agents_Tree          := Agents_View (Frontend);
      if Agents_Tree /= null then
         Agents_Model := Gtk.Tree_View.Get_Model (Agents_Tree);
      end if;

      Assert (Outer /= null, "GUI creates an outer layout box");
      Assert
        (Agents_Window_Widget /= null,
         "GUI creates the agents support window");
      Assert
        (Agents_Window_Widget.Get_Title = "coyote : Agents",
         "agents support window uses the IRIX function title");
      Assert
        (Agents_Window_Widget.Get_Transient_For = null,
         "agents window remains an independent top-level client");
      Assert
        (Gtk.Widget.Get_Visible (Gtk.Widget.Gtk_Widget (Agents_Window_Widget)),
         "agents support window is visible by default");
      Assert (Agents_Tree /= null, "GUI creates the agents tree view");
      Assert
        (Agents_Model /= Gtk.Tree_Model.Null_Gtk_Tree_Model
         and then Gtk.Tree_Model.N_Children (Agents_Model) = 1,
         "agents tree starts with one main-agent root row");
      Agents_Window_Widget.Hide;
      Assert
        (not Gtk.Widget.Get_Visible
           (Gtk.Widget.Gtk_Widget (Agents_Window_Widget)),
         "closing the agents support window hides it");
      Agents_Window_Widget.Show_All;
      Assert
        (Gtk.Widget.Get_Visible (Gtk.Widget.Gtk_Widget (Agents_Window_Widget)),
         "agents support window can be reopened");

      Assert
        (Conv_Prompt /= null, "GUI creates a conversation/prompt separator");
      Assert (Prompt_Status /= null, "GUI creates a prompt/status separator");
      Assert
        (Prompt /= null
         and then
           Gtk.Container.Get_Border_Width
             (Gtk.Container.Gtk_Container (Prompt))
           = 4,
         "prompt area has a four-pixel breathing-room border");
      Assert
        (Status /= null
         and then
           Gtk.Container.Get_Border_Width
             (Gtk.Container.Gtk_Container (Status))
           = 4,
         "status area has a four-pixel breathing-room border");
      Assert (Status_Content /= null, "status area creates an inner box");
      Assert (Progress /= null, "status area creates a context progress bar");
      Assert
        (Status.Get_Orientation = Gtk.Enums.Orientation_Vertical,
         "status area stacks the help EventBox vertically");
      Assert
        (Status.Get_Child (0) = Gtk.Widget.Gtk_Widget (Status_Help),
         "status area's sole child is the help EventBox");
      Assert
        (Gtk.Bin.Get_Child (Gtk.Bin.Gtk_Bin (Status_Help))
           = Gtk.Widget.Gtk_Widget (Status_Content),
         "the help EventBox wraps the status content box");
      Assert
        (Status_Content.Get_Orientation = Gtk.Enums.Orientation_Vertical,
         "status content box hosts its single footer vertically");
      Assert (Footer /= null, "status content creates an outer footer flow");
      Assert
        (Status_Content.Get_Child (0) = Gtk.Widget.Gtk_Widget (Footer),
         "the outer footer group is the content box's sole child");
      Assert
        (Status_Content.Get_Child (1) = null,
         "no separator divides the width-adaptive footer groups");
      Assert
        (Footer.Get_Column_Spacing = 24
         and then Footer.Get_Row_Spacing = 4,
         "the outer footer uses wide column gaps and tight row gaps");
      Assert
        (Flow_Child_Count (Footer) = 3,
         "the outer footer frames all three field groups");
      Assert
        (Gtk.Bin.Get_Child (Gtk.Bin.Gtk_Bin (Flow_Child (Footer, 0)))
           = Gtk.Widget.Gtk_Widget (Activity),
         "activity group is the first framed footer child");
      Assert
        (Gtk.Bin.Get_Child (Gtk.Bin.Gtk_Bin (Flow_Child (Footer, 1)))
           = Gtk.Widget.Gtk_Widget (Models),
         "model group is the second framed footer child");
      Assert
        (Gtk.Bin.Get_Child (Gtk.Bin.Gtk_Bin (Flow_Child (Footer, 2)))
           = Gtk.Widget.Gtk_Widget (Session_Group),
         "session group is the last framed footer child");
      for Group of Groups loop
         Assert (Group /= null, "each status group is a flow box");
         Assert
           (Group.Get_Column_Spacing = 16 and then Group.Get_Row_Spacing = 4,
            "footer fields have room between columns and wrapped rows");
         for Index in 0 .. Flow_Child_Count (Group) - 1 loop
            declare
               Cell : constant Gtk.Box.Gtk_Box := Gtk.Box.Gtk_Box
                 (Gtk.Bin.Get_Child (Gtk.Bin.Gtk_Bin
                    (Flow_Child (Group, Index))));
               Caption : constant Gtk.Widget.Gtk_Widget := Cell.Get_Child (0);
            begin
               Assert
                 (Font_Weight (Caption) = Pango.Enums.Pango_Weight_Bold,
                  "every status caption is bold, including the meter");
            end;
         end loop;
      end loop;
      Assert
        (Font_Weight (Gtk.Widget.Gtk_Widget (Status_Value (Frontend)))
           < Pango.Enums.Pango_Weight_Bold,
         "status values do not receive the caption weight");
      Assert
        (Activity /= null
         and then Gtk.Widget.Is_Ancestor
           (Gtk.Widget.Gtk_Widget (Progress),
            Gtk.Widget.Gtk_Widget (Activity)),
         "the context meter sits in the activity group");
      Assert
        (Status_Value (Frontend) /= null
         and then Gtk.Widget.Is_Ancestor
           (Gtk.Widget.Gtk_Widget (Status_Value (Frontend)),
            Gtk.Widget.Gtk_Widget (Activity)),
         "the activity group presents Status as a selectable label");
      Assert
        (Gtk.Box.Get_Child
           (Gtk.Box.Gtk_Box
              (Gtk.Bin.Get_Child (Gtk.Bin.Gtk_Bin (Flow_Child (Activity, 0)))),
            1) = Gtk.Widget.Gtk_Widget (Status_Value (Frontend)),
         "the status value sits beside its caption without a frame");
      Assert
        (Status_Value (Frontend).Get_Selectable
         and then Status_Value (Frontend).Get_Single_Line_Mode
         and then Status_Value (Frontend).Get_Ellipsize
           = Pango.Layout.Ellipsize_Middle,
         "the Status value is a selectable single-line ellipsizing label");
      Assert
        (Flow_Child_Count (Activity) = 4
         and then Flow_Child_Count (Models) = 5
         and then Flow_Child_Count (Session_Group) = 2,
         "each status group packs one direct cell per field");
      Assert
        (Progress.Get_Fraction = 0.0
         and then Context_Text (Frontend) = "Unavailable"
         and then Progress.Get_Tooltip_Text = "Context limit unavailable",
         "context meter starts empty and reports an unavailable limit");
      Assert
        (Cache_Reuse_Caption (Frontend).Get_Text = "Cache reuse rate:"
         and then Cache_Reuse_Text (Frontend) = "Unavailable"
         and then Cache_Reuse_Tooltip_Text (Frontend)
           = "Cache reuse data unavailable"
         and then Cache_Reuse_Progress (Frontend).Get_Fraction = 0.0
         and then Cache_Reuse_Caption (Frontend).Get_Visible
         and then Cache_Reuse_Readout (Frontend).Get_Visible
         and then Cache_Reuse_Progress (Frontend).Get_Visible,
         "the cache reuse meter starts unavailable without a measurement");
      Assert
        (Gtk.Widget.Is_Ancestor
           (Gtk.Widget.Gtk_Widget (Cache_Reuse_Progress (Frontend)),
            Gtk.Widget.Gtk_Widget (Activity))
         and then Gtk.Widget.Is_Ancestor
           (Gtk.Widget.Gtk_Widget (Cache_Reuse_Caption (Frontend)),
            Gtk.Widget.Gtk_Widget (Activity))
         and then Gtk.Widget.Is_Ancestor
           (Gtk.Widget.Gtk_Widget (Cache_Reuse_Readout (Frontend)),
            Gtk.Widget.Gtk_Widget (Activity)),
         "the cache reuse meter is the fourth activity field");

      Assert
        (Outer.Get_Child (3) = Gtk.Widget.Gtk_Widget (Conv_Prompt),
         "conversation is followed by the prompt separator");
      Assert
        (Outer.Get_Child (4) = Gtk.Widget.Gtk_Widget (Prompt),
         "prompt area follows the conversation separator");
      Assert
        (Outer.Get_Child (5) = Gtk.Widget.Gtk_Widget (Prompt_Status),
         "prompt area is followed by the status separator");
      Assert
        (Outer.Get_Child (6) = Gtk.Widget.Gtk_Widget (Status),
         "status area follows the prompt separator");

      declare
         task Reader is
            entry Complete;
         end Reader;

         Item : Coyote_GUI.Prompt_Queue.Item;

         task body Reader is
         begin
            Item := Frontend.Read_Item;
            accept Complete;
         end Reader;
      begin
         Frontend.Request_Shutdown;
         Reader.Complete;
         Assert
           (Item.Kind = Coyote_GUI.Prompt_Queue.Shutdown_Item,
            "application shutdown should release a blocked prompt reader");
      end;

      Assert
        (Coyote_Process_Control.Monitor_Should_Stop,
         "application shutdown should stop the process-control monitor");
      if Main_Window (Frontend) /= null then
         Main_Window (Frontend).Destroy;
      end if;
   exception
      when others =>
         --  Stop the RPC task before unwinding to AUnit.
         Frontend.Request_Shutdown;
         if Main_Window (Frontend) /= null then
            Main_Window (Frontend).Destroy;
         end if;
         raise;
   end Test_Layout_And_Shutdown_Lifecycle;

   procedure Test_Agent_Tree_Expands_New_Subagents (T : in out Test) is
      use Coyote_App.Frontend.GUI.Testing;
      Frontend   : Coyote_App.Frontend.GUI.Instance;
      Model      : Gtk.Tree_Model.Gtk_Tree_Model;
      Root       : Gtk.Tree_Model.Gtk_Tree_Iter;
      Child      : Gtk.Tree_Model.Gtk_Tree_Iter;
      Root_Path  : Gtk.Tree_Model.Gtk_Tree_Path;
      Child_Path : Gtk.Tree_Model.Gtk_Tree_Path;
      Value      : Glib.Values.GValue;
   begin
      if not T.Display_Available then
         return;
      end if;

      Coyote_App.Frontend.GUI.Create
        (Frontend, "coyote agent tree expansion test", Pop_Under => True);
      Apply_Handshake (Frontend, "worker", "root", "worker");

      Model     := Gtk.Tree_View.Get_Model (Agents_View (Frontend));
      Root      := Gtk.Tree_Model.Get_Iter_From_String (Model, "0");
      Root_Path := Gtk.Tree_Model.Get_Path (Model, Root);
      Assert
        (Gtk.Tree_Model.N_Children (Model, Root) = 1,
         "new subagent should be inserted under the root row");
      Gtk.Tree_Model.Get_Value (Model, Root, 0, Value);
      Assert
        (Glib.Values.Get_String (Value) = "main",
         "root row label should remain main");
      Glib.Values.Unset (Value);
      Assert
        (Gtk.Tree_View.Row_Expanded (Agents_View (Frontend), Root_Path),
         "adding a subagent should expand the root row");
      Gtk.Tree_Model.Path_Free (Root_Path);

      Apply_Handshake (Frontend, "worker-child", "worker", "worker child");
      Child      := Gtk.Tree_Model.Get_Iter_From_String (Model, "0:0");
      Child_Path := Gtk.Tree_Model.Get_Path (Model, Child);
      Assert
        (Gtk.Tree_Model.N_Children (Model, Child) = 1,
         "nested subagent should be inserted under its parent row");
      Gtk.Tree_Model.Get_Value (Model, Child, 0, Value);
      Assert
        (Glib.Values.Get_String (Value) = "worker",
         "parent row label should identify the worker");
      Glib.Values.Unset (Value);
      Assert
        (Gtk.Tree_View.Row_Expanded (Agents_View (Frontend), Child_Path),
         "adding a nested subagent should expand its parent row");
      Gtk.Tree_Model.Path_Free (Child_Path);

      Frontend.Request_Shutdown;
      if Main_Window (Frontend) /= null then
         Main_Window (Frontend).Destroy;
      end if;
   end Test_Agent_Tree_Expands_New_Subagents;

   procedure Test_RPC_Tool_Lifecycle_Status (T : in out Test) is
      use Coyote_App.Agent_RPC;
      use Coyote_App.Frontend.GUI.Testing;
      Frontend : Coyote_App.Frontend.GUI.Instance;
      Info     : Coyote_GUI.Tool_Info;
   begin
      if not T.Display_Available then
         return;
      end if;
      Coyote_App.Frontend.GUI.Create
        (Frontend, "coyote RPC tool lifecycle test", Pop_Under => True);
      Apply_Event
        (Frontend, "root", 1, Coyote_App.Agent_RPC.Request_Start,
         "{""text"":""request"",""kind"":""prompt""}");
      Apply_Event
        (Frontend, "root", 2, Coyote_App.Agent_RPC.Tool_Start,
         "{""name"":""shell"",""args"":{""command"":""sleep 2""},"
         & """sessionId"":""session"",""toolId"":""rpc-tool"","
         & """turn"":1,""call"":1,""status"":""queued""}");
      Assert
        (Tool_Status_Label (Frontend, "rpc-tool") = "Queued",
         "RPC tool start preserves queued status");
      Apply_Event
        (Frontend, "root", 3, Coyote_App.Agent_RPC.Tool_Status,
         "{""toolId"":""rpc-tool"",""status"":""running""}");
      Assert
        (Tool_Status_Label (Frontend, "rpc-tool") = "Running",
         "RPC tool status transitions to running");
      Apply_Event
        (Frontend, "root", 4, Coyote_App.Agent_RPC.Tool_End,
         "{""toolId"":""rpc-tool"",""result"":""timeout"","
         & """status"":""timed_out""}");
      Info := Tool_Detail (Frontend, "rpc-tool");
      Assert
        (Info.Result_Status = Coyote_GUI.Timed_Out and then Info.Completed,
         "RPC timed-out tool reaches a terminal state");
      Assert
        (Tool_Status_Label (Frontend, "rpc-tool")
         = "Timed out - timeout",
         "RPC timed-out status is visible");
      Frontend.Request_Shutdown;
      Main_Window (Frontend).Destroy;
   end Test_RPC_Tool_Lifecycle_Status;

   procedure Test_RPC_Tool_Stopwatch_Replay (T : in out Test) is
      use Coyote_App.Agent_RPC;
      use Coyote_App.Frontend.GUI.Testing;
      use Ada.Real_Time;
      Frontend : Coyote_App.Frontend.GUI.Instance;
      T0       : constant Time := Clock - Seconds (100);
   begin
      if not T.Display_Available then
         return;
      end if;

      Coyote_App.Frontend.GUI.Create
        (Frontend, "coyote tool stopwatch replay test", Pop_Under => True);
      Apply_Handshake (Frontend, "worker", "root", "worker");
      Apply_Event
        (Frontend, "worker", 1, Request_Start,
         "{""text"":""tool request"",""kind"":""prompt""}", T0);
      Apply_Event
        (Frontend, "worker", 2, Tool_Start,
         "{""name"":""shell"",""args"":{},""toolId"":""watch"","
         & """turn"":1,""call"":1,""status"":""queued""}", T0);
      Apply_Event
        (Frontend, "worker", 3, Tool_Status,
         "{""toolId"":""watch"",""status"":""running""}",
         T0 + Seconds (10));
      Select_Agent (Frontend, "worker");
      Refresh_Tool_Times (Frontend, T0 + Seconds (15));
      Assert
        (Tool_Elapsed_Label (Frontend, "watch") = "00:05",
         "running tool elapsed time starts at the running event timestamp");

      Select_Agent (Frontend, "root");
      Refresh_Tool_Times (Frontend, T0 + Seconds (15));
      Select_Agent (Frontend, "worker");
      Refresh_Tool_Times (Frontend, T0 + Seconds (15));
      Assert
        (Tool_Elapsed_Label (Frontend, "watch") = "00:05",
         "replaying a running tool preserves its original start timestamp");

      Apply_Event
        (Frontend, "worker", 4, Tool_End,
         "{""toolId"":""watch"",""result"":""ok"","
         & """status"":""success""}", T0 + Seconds (30));
      Refresh_Tool_Times (Frontend, T0 + Seconds (40));
      Assert
        (Tool_Elapsed_Label (Frontend, "watch") = "00:20",
         "tool end freezes elapsed time at its event timestamp");
      Select_Agent (Frontend, "root");
      Refresh_Tool_Times (Frontend, T0 + Seconds (50));
      Select_Agent (Frontend, "worker");
      Refresh_Tool_Times (Frontend, T0 + Seconds (50));
      Assert
        (Tool_Elapsed_Label (Frontend, "watch") = "00:20",
         "replay of a completed tool retains its frozen duration");
      Apply_Event
        (Frontend, "worker", 5, Request_End,
         "{""status"":""completed""}", T0 + Seconds (60));
      Apply_Terminal
        (Frontend, RPC_Generation (Frontend), "worker", Completed,
         T0 + Seconds (70));
      Refresh_Tool_Times (Frontend, T0 + Seconds (80));
      Assert
        (Tool_Elapsed_Label (Frontend, "watch") = "00:20",
         "terminal completion after a normal request cannot alter "
         & "frozen time");

      Frontend.Request_Shutdown;
      Main_Window (Frontend).Destroy;
   end Test_RPC_Tool_Stopwatch_Replay;

   procedure Test_RPC_Tool_Stopwatch_Terminal (T : in out Test) is
      use Coyote_App.Agent_RPC;
      use Coyote_App.Frontend.GUI.Testing;
      use Ada.Real_Time;
      Frontend : Coyote_App.Frontend.GUI.Instance;
      T0       : constant Time := Clock - Seconds (100);
      Terminal_States : constant array (1 .. 4) of Terminal_Status :=
        (Disconnected, Failed, Aborted, Completed);
      Id : String (1 .. 1);
   begin
      if not T.Display_Available then
         return;
      end if;

      Coyote_App.Frontend.GUI.Create
        (Frontend, "coyote tool stopwatch terminal test", Pop_Under => True);
      for Index in Terminal_States'Range loop
         Id (1) := Character'Val (Character'Pos ('a') + Index - 1);
         Apply_Handshake (Frontend, Id, "root", Id);
         Apply_Event
           (Frontend, Id, 1, Request_Start,
            "{""text"":""tool request"",""kind"":""prompt""}", T0);
         Apply_Event
           (Frontend, Id, 2, Tool_Start,
            "{""name"":""shell"",""args"":{},""toolId"":""tool-"
            & Id & """,""turn"":1,""call"":1,""status"":""queued""}",
            T0);
         Apply_Event
           (Frontend, Id, 3, Tool_Status,
            "{""toolId"":""tool-" & Id
            & """,""status"":""running""}", T0 + Seconds (10));
         Apply_Terminal
           (Frontend, RPC_Generation (Frontend), Id, Terminal_States (Index),
            T0 + Seconds (30));
         Select_Agent (Frontend, Id);
         Refresh_Tool_Times (Frontend, T0 + Seconds (50));
         Assert
           (Tool_Elapsed_Label (Frontend, "tool-" & Id) = "00:20",
            "terminal status freezes unfinished tool at original "
            & "terminal time");
         Apply_Event
           (Frontend, Id, 4, Tool_Status,
            "{""toolId"":""tool-" & Id
            & """,""status"":""running""}", T0 + Seconds (60));
         Apply_Event
           (Frontend, Id, 5, Tool_End,
            "{""toolId"":""tool-" & Id & """,""result"":""late""}",
            T0 + Seconds (70));
         Refresh_Tool_Times (Frontend, T0 + Seconds (80));
         Assert
           (Tool_Elapsed_Label (Frontend, "tool-" & Id) = "00:20",
            "late running and end frames cannot restart a terminal "
            & "tool clock");
      end loop;

      Frontend.Request_Shutdown;
      Main_Window (Frontend).Destroy;
   end Test_RPC_Tool_Stopwatch_Terminal;

   procedure Test_Selected_Agent_Status (T : in out Test) is
      use Coyote_App.Agent_RPC;
      use Coyote_App.Frontend.GUI.Testing;
      Frontend : Coyote_App.Frontend.GUI.Instance;
   begin
      if not T.Display_Available then
         return;
      end if;

      Coyote_App.Frontend.GUI.Create
        (Frontend, "coyote selected agent status test", Pop_Under => True);

      --  Construction selects the root and publishes no typed snapshot, so
      --  only the lifecycle word and unavailable readouts are visible.
      Assert (Status_Text (Frontend) = "starting",
              "a freshly created root shows its lifecycle status");
      Assert
        (Current_Model_Text (Frontend) = "Unavailable"
         and then Thinking_Level_Text (Frontend) = "Unavailable"
         and then Sandbox_Profile_Text (Frontend) = "Unavailable",
         "model readouts start unavailable without a snapshot");
      Assert
        (Context_Text (Frontend) = "Unavailable"
         and then Context_Tooltip_Text (Frontend)
           = "Context limit unavailable",
         "the context meter starts unavailable");
      Assert
        (Cache_Reuse_Text (Frontend) = "Unavailable"
         and then Cache_Reuse_Tooltip_Text (Frontend)
           = "Cache reuse data unavailable"
         and then Cache_Reuse_Progress (Frontend).Get_Fraction = 0.0,
         "the cache reuse meter starts unavailable");
      Assert (Subagent_Model_Text (Frontend) = "Unavailable",
              "the subagent model readout starts unavailable");

      --  A typed Status event carries the nested snapshot object.
      Apply_Event
        (Frontend, "root", 1, Status,
         "{""text"":""root status"","
         & """snapshot"":{"
         & """currentModel"":""test/model-a"","
         & """thinking"":""high"","
         & """sandbox"":""workspace"","
         & """workingDirectory"":""/work/root"","
         & """sessionId"":""sess-root-1"","
         & """toolsRunning"":2,"
         & """toolsDone"":7,"
         & """cacheRead"":300,"
         & """lastCallInput"":500}}");
      Apply_Event
        (Frontend, "root", 2, Context_Update,
         "{""contextTokens"":1000,""contextWindow"":100000}");

      Assert (Status_Text (Frontend) = "root status",
              "a root status event replaces the lifecycle word");
      Assert (Current_Model_Text (Frontend) = "test/model-a",
              "the typed current model reaches the footer");
      Assert (Thinking_Level_Text (Frontend) = "high",
              "the typed thinking level reaches the footer");
      Assert (Sandbox_Profile_Text (Frontend) = "workspace",
              "the typed sandbox profile reaches the footer");
      Assert (Working_Directory_Text (Frontend) = "/work/root",
              "the typed working directory reaches the footer");
      Assert (Session_Identifier_Text (Frontend) = "sess-root-1",
              "the typed session identifier reaches the footer");
      Assert (Tool_Counts_Text (Frontend) = "7 completed, 2 running",
              "the typed tool counters reach the footer");
      Assert (Context_Text (Frontend) = "1k of 100k tokens (1%)",
              "the typed context usage reaches the meter");
      Assert
        (Context_Tooltip_Text (Frontend)
           = "Context used: 1000 of 100000 tokens",
         "the context meter tooltip carries the exact counts");
      Assert
        (Cache_Reuse_Text (Frontend) = "300 of 500 input tokens (60%)"
         and then Cache_Reuse_Tooltip_Text (Frontend)
           = "Cache reuse rate: 300 of 500 input tokens in the last "
           & "model call"
         and then abs (Cache_Reuse_Progress (Frontend).Get_Fraction - 0.6)
           < 1.0e-9,
         "a measured last-call cache rate reaches the meter exactly");
      Assert
        (Cache_Reuse_Text (Frontend) = "300 of 500 input tokens (60%)",
         "the independent context update leaves the cache rate intact");

      --  A later status without a snapshot keeps the typed readout.
      Apply_Event (Frontend, "root", 3, Status, "{""text"":""updated root""}");
      Assert (Status_Text (Frontend) = "updated root",
              "a snapshot-less status still updates the lifecycle text");
      Assert (Current_Model_Text (Frontend) = "test/model-a"
              and then Context_Text (Frontend) = "1k of 100k tokens (1%)"
              and then Cache_Reuse_Text (Frontend)
                = "300 of 500 input tokens (60%)",
              "the previous snapshot, context, and cache rate survive a "
              & "text-only status");

      --  A newly registered worker has no status and no context of its own.
      Apply_Handshake (Frontend, "worker", "root", "worker");
      Select_Agent (Frontend, "worker");
      Assert (Status_Text (Frontend) = "starting",
              "a new worker starts from its lifecycle fallback");
      Assert
        (Current_Model_Text (Frontend) = "Unavailable"
         and then Thinking_Level_Text (Frontend) = "Unavailable"
         and then Sandbox_Profile_Text (Frontend) = "Unavailable"
         and then Working_Directory_Text (Frontend) = "Unavailable"
         and then Session_Identifier_Text (Frontend) = "Unavailable"
         and then Tool_Counts_Text (Frontend) = "Unavailable"
         and then Context_Text (Frontend) = "Unavailable"
         and then Cache_Reuse_Text (Frontend) = "Unavailable",
         "a worker without a snapshot renders unavailable readouts");
      Assert (Status_Value (Frontend).Get_Text = "Starting",
              "the Status field starts from the worker fallback");
      Assert (Status_Fields_Visible (Frontend),
              "the model and session groups stay visible for any agent");

      Select_Agent (Frontend, "root");
      Apply_Event
        (Frontend, "worker", 1, Status,
         "{""text"":""worker status"","
         & """snapshot"":{"
         & """currentModel"":""test/model-b"","
         & """thinking"":""low"","
         & """sandbox"":""read-only"","
         & """workingDirectory"":""/work/worker"","
         & """sessionId"":""sess-worker-1"","
         & """toolsRunning"":1,"
         & """toolsDone"":3,"
         & """cacheRead"":150,"
         & """lastCallInput"":1000}}");
      Apply_Event
        (Frontend, "worker", 2, Context_Update,
         "{""contextTokens"":5000,""contextWindow"":200000}");
      Assert (Status_Text (Frontend) = "updated root",
              "background worker status does not replace selected root");
      Assert (Current_Model_Text (Frontend) = "test/model-a"
              and then Context_Text (Frontend) = "1k of 100k tokens (1%)"
              and then Cache_Reuse_Text (Frontend)
                = "300 of 500 input tokens (60%)",
              "background worker readouts do not leak into the root view");

      Select_Agent (Frontend, "worker");
      Assert (Status_Text (Frontend) = "worker status",
              "selecting the worker displays its latest status");
      Assert (Status_Value (Frontend).Get_Text = "Worker status",
              "the Status field shows the selected worker message");
      Assert (Current_Model_Text (Frontend) = "test/model-b"
              and then Thinking_Level_Text (Frontend) = "low"
              and then Sandbox_Profile_Text (Frontend) = "read-only"
              and then Working_Directory_Text (Frontend) = "/work/worker"
              and then Session_Identifier_Text (Frontend) = "sess-worker-1"
              and then Tool_Counts_Text (Frontend) = "3 completed, 1 running",
              "the worker typed snapshot is shown while it is selected");
      Assert (Context_Text (Frontend) = "5k of 200k tokens (2%)",
              "the worker context usage is isolated from the root");
      Assert
        (Cache_Reuse_Text (Frontend) = "150 of 1k input tokens (15%)"
         and then Cache_Reuse_Tooltip_Text (Frontend)
           = "Cache reuse rate: 150 of 1000 input tokens in the last "
           & "model call",
         "the worker cache rate is isolated from the root");
      Assert (Status_Fields_Read_Only (Frontend),
              "footer values are selectable, read-only labels");

      Apply_Event
        (Frontend, "root", 4, Status, "{""text"":""another root""}");
      Assert (Status_Text (Frontend) = "worker status",
              "background root status does not replace selected worker");

      Select_Agent (Frontend, "root");
      Assert (Status_Text (Frontend) = "another root",
              "selecting root restores its latest status");
      Assert (Current_Model_Text (Frontend) = "test/model-a"
              and then Context_Text (Frontend) = "1k of 100k tokens (1%)"
              and then Cache_Reuse_Text (Frontend)
                = "300 of 500 input tokens (60%)",
              "selecting root restores its typed snapshot, context, and "
              & "cache rate");
      Assert
        (Status_Value (Frontend).Get_Text = "Another root",
         "selecting root restores only its latest status message");

      --  A measured zero is a real rate, distinct from unavailable.  The
      --  RPC nested payload carries both counts as nonnegative integers.
      Apply_Event
        (Frontend, "root", 5, Status,
         "{""text"":""measured zero"",""snapshot"":{"
         & """currentModel"":""test/model-a"","
         & """cacheRead"":0,"
         & """lastCallInput"":500}}");
      Assert
        (Cache_Reuse_Text (Frontend) = "0 of 500 input tokens (0%)"
         and then Cache_Reuse_Tooltip_Text (Frontend)
           = "Cache reuse rate: 0 of 500 input tokens in the last "
           & "model call"
         and then Cache_Reuse_Progress (Frontend).Get_Fraction = 0.0
         and then Context_Text (Frontend) = "1k of 100k tokens (1%)",
         "a measured zero cache rate stays available and exact, while the "
         & "context meter remains independent");

      --  Omitting cacheRead means the RPC peer cannot report a measurement.
      Apply_Event
        (Frontend, "root", 6, Status,
         "{""text"":""no cache data"",""snapshot"":{"
         & """currentModel"":""test/model-a"","
         & """lastCallInput"":500}}");
      Assert
        (Cache_Reuse_Text (Frontend) = "Unavailable"
         and then Cache_Reuse_Tooltip_Text (Frontend)
           = "Cache reuse data unavailable"
         and then Cache_Reuse_Progress (Frontend).Get_Fraction = 0.0,
         "a snapshot without cacheRead reports an unavailable cache rate");

      --  Negative or non-integer counts are not measurements.
      Apply_Event
        (Frontend, "root", 7, Status,
         "{""text"":""negative cache"",""snapshot"":{"
         & """currentModel"":""test/model-a"","
         & """cacheRead"":-1,"
         & """lastCallInput"":500}}");
      Assert
        (Cache_Reuse_Text (Frontend) = "Unavailable"
         and then Cache_Reuse_Tooltip_Text (Frontend)
           = "Cache reuse data unavailable",
         "a negative cacheRead is not treated as a measurement");
      Apply_Event
        (Frontend, "root", 8, Status,
         "{""text"":""text cache"",""snapshot"":{"
         & """currentModel"":""test/model-a"","
         & """cacheRead"":""300"","
         & """lastCallInput"":500}}");
      Assert
        (Cache_Reuse_Text (Frontend) = "Unavailable"
         and then Cache_Reuse_Tooltip_Text (Frontend)
           = "Cache reuse data unavailable",
         "a non-integer cacheRead is not treated as a measurement");

      --  A zero input count cannot define a rate even for a known count.
      Apply_Event
        (Frontend, "root", 9, Status,
         "{""text"":""no input"",""snapshot"":{"
         & """currentModel"":""test/model-a"","
         & """cacheRead"":0,"
         & """lastCallInput"":0}}");
      Assert
        (Cache_Reuse_Text (Frontend) = "Unavailable"
         and then Cache_Reuse_Tooltip_Text (Frontend)
           = "Cache reuse data unavailable",
         "zero last-call input reports an unavailable cache rate");

      --  A present cacheRead without lastCallInput cannot define a rate.
      Apply_Event
        (Frontend, "root", 10, Status,
         "{""text"":""no input field"",""snapshot"":{"
         & """currentModel"":""test/model-a"","
         & """cacheRead"":300}}");
      Assert
        (Cache_Reuse_Text (Frontend) = "Unavailable"
         and then Cache_Reuse_Tooltip_Text (Frontend)
           = "Cache reuse data unavailable",
         "a snapshot without lastCallInput reports an unavailable "
         & "cache rate");

      --  Inconsistent upstream counts remain visible, but cannot overfill.
      Apply_Event
        (Frontend, "root", 11, Status,
         "{""text"":""overreported cache"",""snapshot"":{"
         & """cacheRead"":900,""lastCallInput"":500}}");
      Assert
        (Cache_Reuse_Text (Frontend) = "900 of 500 input tokens (180%)"
         and then Cache_Reuse_Progress (Frontend).Get_Fraction = 1.0,
         "the readout matches the reported counts while the fill clamps");

      --  The coordinator's subagent default is a global readout: an
      --  override is marked, a plain default is not, and clearing it
      --  returns the field to unavailable regardless of selection.
      Coyote_App.Frontend.GUI.Publish_Subagent_Settings
        (Frontend, "test/subagent", "medium", False, False);
      Drain_Events;
      Assert (Subagent_Model_Text (Frontend) = "test/subagent",
              "the default subagent model is rendered without a marker");
      Assert (Subagent_Thinking_Text (Frontend) = "medium",
              "the default subagent thinking has no marker");
      Coyote_App.Frontend.GUI.Publish_Subagent_Settings
        (Frontend, "test/subagent", "medium", True, False);
      Drain_Events;
      Assert (Subagent_Model_Text (Frontend) = "test/subagent (Override)",
              "an overridden subagent model is marked");
      Assert (Subagent_Thinking_Text (Frontend) = "medium",
              "the model override does not mark the thinking field");
      Select_Agent (Frontend, "worker");
      Coyote_App.Frontend.GUI.Publish_Subagent_Settings
        (Frontend, "", "off", False, True);
      Drain_Events;
      Assert (Subagent_Model_Text (Frontend) = "Unavailable",
              "clearing the subagent default renders unavailable for any "
              & "selected agent");
      Assert (Subagent_Thinking_Text (Frontend) = "off (Override)",
              "the thinking override is marked independently of the model");

      Apply_Terminal
        (Frontend, RPC_Generation (Frontend), "worker", Completed);
      Assert (Status_Text (Frontend) = "completed"
              and then Tool_Counts_Text (Frontend) = "3 completed, 0 running"
              and then Context_Text (Frontend) = "5k of 200k tokens (2%)"
              and then Cache_Reuse_Text (Frontend)
                = "150 of 1k input tokens (15%)",
              "terminal status stops showing live tools but keeps readouts");

      Apply_Event
        (Frontend, "root", 12, Status,
         "{""text"":""root before reset"",""snapshot"":{"
         & """currentModel"":""test/model-a"","
         & """cacheRead"":300,"
         & """lastCallInput"":500}}");
      Select_Agent (Frontend, "root");
      Assert
        (Cache_Reuse_Text (Frontend) = "300 of 500 input tokens (60%)",
         "the selected root exposes its measured cache rate before reset");
      Reset_Agents_From_Task (Frontend);
      Drain_Events;
      Assert (Status_Text (Frontend) = "ready",
              "reset clears cached status and shows root lifecycle fallback");
      Assert (Status_Value (Frontend).Get_Text = "Ready"
              and then Selected_Agent (Frontend) = "root"
              and then Registry_Count (Frontend) = 1,
              "reset clears the Status field and reselects the root");
      Assert (Current_Model_Text (Frontend) = "Unavailable"
              and then Context_Text (Frontend) = "Unavailable"
              and then Cache_Reuse_Text (Frontend) = "Unavailable"
              and then Cache_Reuse_Tooltip_Text (Frontend)
                = "Cache reuse data unavailable"
              and then Cache_Reuse_Progress (Frontend).Get_Fraction = 0.0,
              "reset clears the typed snapshot, context, and cache readouts");

      Frontend.Request_Shutdown;
      Main_Window (Frontend).Destroy;
   end Test_Selected_Agent_Status;

   procedure Test_Compact_Status_Footer (T : in out Test) is
      use Coyote_App.Agent_RPC;
      use Coyote_App.Frontend.GUI.Testing;
      use Ada.Real_Time;
      Frontend : Coyote_App.Frontend.GUI.Instance;
   begin
      if not T.Display_Available then
         return;
      end if;

      Coyote_App.Frontend.GUI.Create
        (Frontend, "coyote compact status footer test", Pop_Under => True);
      Apply_Event (Frontend, "root", 1, Status, "{""text"":""one""}");
      Apply_Event (Frontend, "root", 2, Status,
                   "{""text"":""two\nthree""}");
      Apply_Event
        (Frontend, "root", 3, Context_Update,
         "{""contextTokens"":1000,""contextWindow"":100000}");

      declare
         Win : constant Gtk.Window.Gtk_Window := Main_Window (Frontend);
         Value : constant Gtk.Label.Gtk_Label := Status_Value (Frontend);
         Content : constant Gtk.Box.Gtk_Box :=
           Status_Content_Box (Frontend);
         Footer : constant Gtk.Flow_Box.Gtk_Flow_Box :=
           Status_Footer_Group (Frontend);
         Activity : constant Gtk.Flow_Box.Gtk_Flow_Box :=
           Status_Activity_Group (Frontend);
         Models : constant Gtk.Flow_Box.Gtk_Flow_Box :=
           Status_Models_Group (Frontend);
         Session_Group : constant Gtk.Flow_Box.Gtk_Flow_Box :=
           Status_Session_Group (Frontend);
         Bar : constant Gtk.Progress_Bar.Gtk_Progress_Bar :=
           Context_Progress (Frontend);
         Readout : constant Gtk.Label.Gtk_Label := Context_Readout (Frontend);
         Copy_Item : constant Gtk.Menu_Item.Gtk_Menu_Item :=
           Copy_Menu_Item (Frontend);
         Wide_Width : Glib.Gint := 800;
         One_Line_Width : Glib.Gint := 800;
         Narrow_Width : Glib.Gint := 480;
         Two_Line_Width : Glib.Gint;
         Footer_Natural : Glib.Gint;
         First_Two_Natural : Glib.Gint;
         Label_X, Label_Y : Glib.Gint;
         Inside_Bar : Boolean;
         Meter_Min, Meter_Nat : Glib.Gint;
         Readout_Min, Readout_Nat : Glib.Gint;
         pragma Unreferenced (Readout_Min);
         Minimum, Full_Natural : Glib.Gint;
         Status_Cell_Width : Glib.Gint := 0;

         procedure Resize_And_Wait (Width : Glib.Gint) is
            Deadline : constant Time := Clock + Seconds (2);
         begin
            Win.Resize (Width, 700);
            Wait_For_Layout : loop
               Drain_Events;
               exit Wait_For_Layout
                 when Win.Get_Allocated_Width = Width
                 and then Footer.Get_Allocated_Width > 0
                 and then Width - Footer.Get_Allocated_Width in 0 .. 64;
               exit Wait_For_Layout when Clock >= Deadline;
               delay 0.01;
            end loop Wait_For_Layout;
         end Resize_And_Wait;

         function Child_Position
           (Cell  : Gtk.Flow_Box_Child.Gtk_Flow_Box_Child;
            Group : Gtk.Flow_Box.Gtk_Flow_Box;
            X, Y  : out Glib.Gint) return Boolean
         is
            Result : Boolean;
         begin
            Cell.Translate_Coordinates
              (Gtk.Widget.Gtk_Widget (Group), 0, 0, X, Y, Result);
            return Result;
         end Child_Position;

         function Cell_Natural (Index : Natural) return Glib.Gint is
            Minimum, Natural_Width : Glib.Gint;
         begin
            Flow_Child (Footer, Index).Get_Preferred_Width
              (Minimum, Natural_Width);
            return Glib.Gint'Max (Minimum, Natural_Width);
         end Cell_Natural;

         --  Follow the footer's whole-field wrapping for the current
         --  allocation, then verify the actual rows and cell sizes against
         --  the natural requests.  This does not rely on a window manager.
         procedure Check_Footer_Flow
           (Expected_Rows : Natural; Name : String)
         is
            Available : constant Glib.Gint := Footer.Get_Allocated_Width;
            Expected_X, Expected_Y : array (0 .. 2) of Glib.Gint;
            Expected_W, Expected_H : array (0 .. 2) of Glib.Gint;
            Used, X, Y, Row_Height, Width : Glib.Gint := 0;
            Minimum_Width, Natural_Width : Glib.Gint;
            Minimum_Height, Natural_Height : Glib.Gint;
            Rows : Natural := 0;
            Cell : Gtk.Flow_Box_Child.Gtk_Flow_Box_Child;
            Actual_X, Actual_Y : Glib.Gint;
            Ok : Boolean;
         begin
            Assert
              (Available > 0, Name & " has a positive footer allocation");
            for Index in 0 .. 2 loop
               Cell := Flow_Child (Footer, Index);
               Cell.Get_Preferred_Width (Minimum_Width, Natural_Width);
               Assert
                 (Natural_Width >= Minimum_Width,
                  Name & " cell width covers its minimum request");
               Width := Glib.Gint'Min (Natural_Width, Available);
               if Index = 0 then
                  Rows := 1;
                  X := 0;
               else
                  X := Used + Glib.Gint (Footer.Get_Column_Spacing);
                  if X + Width > Available then
                     Y := Y + Row_Height
                       + Glib.Gint (Footer.Get_Row_Spacing);
                     X := 0;
                     Row_Height := 0;
                     Rows := Rows + 1;
                  end if;
               end if;
               Cell.Get_Preferred_Height_For_Width
                 (Width, Minimum_Height, Natural_Height);
               Assert
                 (Natural_Height >= Minimum_Height,
                  Name & " cell height covers its minimum request");
               Row_Height := Glib.Gint'Max (Row_Height, Natural_Height);
               Expected_X (Index) := X;
               Expected_Y (Index) := Y;
               Expected_W (Index) := Width;
               Expected_H (Index) := Natural_Height;
               Used := X + Width;
            end loop;
            Assert
              (Rows = Expected_Rows,
               Name & " natural requests produce" & Natural'Image (Rows)
               & " rows, not" & Natural'Image (Expected_Rows));
            Assert
              (abs (Footer.Get_Allocated_Height - (Y + Row_Height)) <= 2,
               Name & " height follows its wrapped rows");
            for Index in 0 .. 2 loop
               Cell := Flow_Child (Footer, Index);
               Ok := Child_Position (Cell, Footer, Actual_X, Actual_Y);
               Assert
                 (Ok
                  and then Actual_X = Expected_X (Index)
                  and then Actual_Y = Expected_Y (Index),
                  Name & " cell" & Integer'Image (Index)
                  & " allocation follows natural requests");
               Assert
                 (Cell.Get_Allocated_Width = Expected_W (Index)
                  and then Cell.Get_Allocated_Height = Expected_H (Index),
                  Name & " cell" & Integer'Image (Index)
                  & " uses its requested size");
            end loop;
         end Check_Footer_Flow;

         procedure Check_Left_Packing
           (Group : Gtk.Flow_Box.Gtk_Flow_Box; Name : String)
         is
            Count : constant Natural := Flow_Child_Count (Group);
            Cell : Gtk.Flow_Box_Child.Gtk_Flow_Box_Child;
            Minimum, Natural_Width : Glib.Gint;
            First_Allowance, Allowance : Glib.Gint := 0;
            Previous_X, Previous_Y, Previous_Width : Glib.Gint := 0;
            X, Y : Glib.Gint;
            Ok : Boolean;
         begin
            Assert (Count > 0, Name & " group contains framed cells");
            for Index in 0 .. Count - 1 loop
               Cell := Flow_Child (Group, Index);
               Cell.Get_Preferred_Width (Minimum, Natural_Width);
               Allowance := Cell.Get_Allocated_Width - Natural_Width;
               Assert
                 (Cell.Get_Allocated_Width > 0
                  and then Natural_Width >= Minimum
                  and then Allowance >= 0,
                  Name & " cell keeps at least its natural width");
               if Index = 0 then
                  First_Allowance := Allowance;
               else
                  Assert
                    (abs (Allowance - First_Allowance) <= 2,
                     Name & " cells receive no extra fill width");
               end if;
               Ok := Child_Position (Cell, Group, X, Y);
               Assert (Ok, Name & " cell coordinates translate");
               if Index = 0 then
                  Assert (X = 0, Name & " starts at the left edge");
               else
                  Assert (Y = Previous_Y,
                          Name & " cells share the wide row");
                  Assert
                    (abs (X - Previous_X - Previous_Width
                       - Glib.Gint (Group.Get_Column_Spacing)) <= 1,
                     Name & " adjacent cells use only column spacing");
               end if;
               Previous_X := X;
               Previous_Y := Y;
               Previous_Width := Cell.Get_Allocated_Width;
            end loop;
            Assert
              (Previous_X + Previous_Width <= Group.Get_Allocated_Width,
               Name & " does not overflow its group");
         end Check_Left_Packing;
      begin
         Assert
           (Value.Get_Selectable
            and then Value.Get_Single_Line_Mode
            and then Value.Get_Ellipsize = Pango.Layout.Ellipsize_Middle
            and then Value.Get_Text = "Two three"
            and then Value.Get_Tooltip_Text = "Two three",
            "Status is a selectable single-line label with the latest "
            & "message");

         Assert (Footer /= null, "the status content box has an outer footer");
         Assert
           (Content.Get_Child (0) = Gtk.Widget.Gtk_Widget (Footer)
            and then Content.Get_Child (1) = null,
            "the outer footer is the content box's sole child");
         Assert
           (Flow_Child_Count (Footer) = 3,
            "the outer footer frames the three field groups");
         Assert
           (Gtk.Bin.Get_Child (Gtk.Bin.Gtk_Bin (Flow_Child (Footer, 0)))
              = Gtk.Widget.Gtk_Widget (Activity)
            and then
              Gtk.Bin.Get_Child (Gtk.Bin.Gtk_Bin (Flow_Child (Footer, 1)))
              = Gtk.Widget.Gtk_Widget (Models)
            and then
              Gtk.Bin.Get_Child (Gtk.Bin.Gtk_Bin (Flow_Child (Footer, 2)))
              = Gtk.Widget.Gtk_Widget (Session_Group),
            "the outer footer preserves Activity, Models, Session order");
         Assert
           (Flow_Row_Width (Activity) > 0
            and then Flow_Row_Width (Models) > 0
            and then Flow_Row_Width (Session_Group) > 0,
            "each inner footer group measures a natural row");

         First_Two_Natural :=
           Cell_Natural (0) + Glib.Gint (Footer.Get_Column_Spacing)
           + Cell_Natural (1);
         Footer.Get_Preferred_Width (Minimum, Footer_Natural);
         Assert
           (Footer_Natural = First_Two_Natural
              + Glib.Gint (Footer.Get_Column_Spacing) + Cell_Natural (2),
            "the outer footer natural width sums three whole fields");
         Wide_Width := Glib.Gint'Max (Footer_Natural, 560) + 128;
         One_Line_Width := Wide_Width;
         Resize_And_Wait (Wide_Width);
         Assert
           (Win.Get_Allocated_Width = Wide_Width,
            "readouts do not force a wide minimum window size");
         Assert
           (Footer.Get_Allocated_Width >= Footer_Natural,
            "wide allocation fits three natural field widths and gaps");
         Check_Footer_Flow (1, "wide footer");
         Check_Left_Packing (Activity, "activity");
         Check_Left_Packing (Models, "model");
         Check_Left_Packing (Session_Group, "session");

         Two_Line_Width := First_Two_Natural
           + (Footer_Natural - First_Two_Natural) / 2 + 32;
         Two_Line_Width := Glib.Gint'Min
           (Two_Line_Width, Footer_Natural - 1);
         Assert
           (Two_Line_Width > First_Two_Natural,
            "the intermediate width can hold two whole fields");
         Resize_And_Wait (Two_Line_Width);
         Assert
           (Win.Get_Allocated_Width = Two_Line_Width,
            "an intermediate footer width is not forced wider");
         Assert
           (Footer.Get_Allocated_Width > First_Two_Natural
            and then Footer.Get_Allocated_Width < Footer_Natural,
            "the intermediate allocation fits two fields but not three");
         Check_Footer_Flow (2, "two-line footer");

         Bar.Get_Preferred_Width (Meter_Min, Meter_Nat);
         Readout.Get_Preferred_Width (Readout_Min, Readout_Nat);
         Readout.Translate_Coordinates
           (Bar, 0, 0, Label_X, Label_Y, Inside_Bar);
         Assert
           (not Bar.Get_Show_Text
            and then Readout.Get_Mapped
            and then Context_Text (Frontend) = "1k of 100k tokens (1%)"
            and then Bar.Get_Fraction = 0.01
            and then Bar.Get_Allocated_Width >= Meter_Min
            and then Bar.Get_Allocated_Width <= Meter_Nat
            and then Bar.Get_Allocated_Width >= Readout_Nat
            and then Readout.Get_Allocated_Width
              + Readout.Get_Margin_Start + Readout.Get_Margin_End
              <= Bar.Get_Allocated_Width
            and then Inside_Bar
            and then Label_X >= 0
            and then Label_Y >= 0
            and then Label_X + Readout.Get_Allocated_Width
              <= Bar.Get_Allocated_Width
            and then Label_Y + Readout.Get_Allocated_Height
              <= Bar.Get_Allocated_Height,
            "the meter allocation accommodates and contains its readout");

         declare
            Long_Body : constant String (1 .. 80) := (others => 'x');
            Long_Status : constant String :=
              "Long status " & Long_Body & " END-OF-STATUS";
            Status_Cell : Gtk.Flow_Box_Child.Gtk_Flow_Box_Child;
            Next_Cell : Gtk.Flow_Box_Child.Gtk_Flow_Box_Child;
            Status_X, Status_Y, Next_X, Next_Y : Glib.Gint;
            Ok : Boolean;
            Reset_Deadline : Time;
         begin
            Apply_Event
              (Frontend, "root", 4, Status,
               "{""text"":""" & Long_Status & """}");
            Drain_Events;
            Status_Cell := Flow_Child (Activity, 0);
            Next_Cell := Flow_Child (Activity, 1);
            Value.Get_Preferred_Width (Minimum, Full_Natural);
            Assert (Full_Natural >= Minimum,
                    "Status natural width covers its minimum width");
            if Cell_Natural (0) + 128 > Wide_Width then
               Wide_Width := Cell_Natural (0) + 128;
               Resize_And_Wait (Wide_Width);
            end if;
            Reset_Deadline := Clock + Seconds (2);
            Wait_For_Wide : loop
               Drain_Events;
               exit Wait_For_Wide
                 when not Value.Get_Layout.Is_Ellipsized;
               exit Wait_For_Wide when Clock >= Reset_Deadline;
               delay 0.01;
            end loop Wait_For_Wide;
            Assert
              (not Value.Get_Layout.Is_Ellipsized,
               "wide Status label displays the complete text");

            Narrow_Width := Glib.Gint'Min
              (480, Glib.Gint'Min
                 (Cell_Natural (0), Cell_Natural (1)) - 1);
            Narrow_Width := Glib.Gint'Max (Narrow_Width, 1);
            Resize_And_Wait (Narrow_Width);
            Assert
              (Win.Get_Allocated_Width = Narrow_Width,
               "an ellipsized Status does not force a wide minimum window");
            Assert
              (Value.Get_Text = Long_Status,
               "ellipsized Status retains its complete text");
            Assert
              (Value.Get_Layout.Is_Ellipsized,
               "narrow Status ellipsizes the oversized value");
            Assert
              (Value.Get_Layout.Get_Line_Count = 1,
               "ellipsized Status remains on one line");
            Ok := Child_Position (Status_Cell, Activity, Status_X, Status_Y);
            Assert (Ok, "Status cell coordinates translate");
            Ok := Child_Position (Next_Cell, Activity, Next_X, Next_Y);
            Assert
              (Ok
               and then Status_X = 0
               and then Next_X = 0
               and then Next_Y > Status_Y,
               "long Status occupies its own row at narrow width");
            Status_Cell_Width := Status_Cell.Get_Allocated_Width;
            Assert
              (Footer.Get_Allocated_Width < Cell_Natural (0)
               and then Footer.Get_Allocated_Width < Cell_Natural (1),
               "narrow footer allocation cannot fit a whole field group");
            Check_Footer_Flow (3, "narrow whole-field footer");

            Assert (Copy_Item /= null, "Edit Copy menu item exists");
            Value.Grab_Focus;
            Drain_Events;
            Value.Select_Region (0, -1);
            Assert
              (Win.Get_Focus = Gtk.Widget.Gtk_Widget (Value),
               "the window assigns focus to Status for menu copy");
            Copy_Item.Activate;
            Assert
              (Gtk.Clipboard.Get.Wait_For_Text = Long_Status,
               "Edit Copy copies the complete focused Status text");

            Apply_Event (Frontend, "root", 5, Status, "{""text"":""two""}");
            Assert (Value.Get_Text = "Two",
                    "reset restores the short Status message");
            Reset_Deadline := Clock + Seconds (2);
            Wait_For_Reset : loop
               Drain_Events;
               exit Wait_For_Reset
                 when Status_Cell.Get_Allocated_Width < Status_Cell_Width;
               exit Wait_For_Reset when Clock >= Reset_Deadline;
               delay 0.01;
            end loop Wait_For_Reset;
            Value.Get_Preferred_Width (Minimum, Full_Natural);
            Assert
              (Status_Cell.Get_Allocated_Width < Status_Cell_Width
               and then not Value.Get_Layout.Is_Ellipsized
               and then Value.Get_Allocated_Width
                 + Value.Get_Margin_Start + Value.Get_Margin_End
                 = Full_Natural,
               "reset shrinks the Status cell back to its natural width");
            Assert (Status_Fields_Visible (Frontend),
                    "all footer fields remain visible at narrow widths");

            Footer.Get_Preferred_Width (Minimum, Footer_Natural);
            Wide_Width := Glib.Gint'Max
              (One_Line_Width, Footer_Natural + 128);
            Resize_And_Wait (Wide_Width);
            Assert
              (Win.Get_Allocated_Width = Wide_Width,
               "resizing back to wide is not constrained by the footer");
            Assert
              (Footer.Get_Allocated_Width >= Footer_Natural,
               "wide allocation again fits the three short fields");
            Check_Footer_Flow (1, "restored wide footer");

            declare
               Before_Zoom, After_Zoom : Glib.Gint;
               Zoom_Deadline : constant Time := Clock + Seconds (2);
            begin
               Value.Get_Preferred_Width (Minimum, Before_Zoom);
               Assert
                 (Gtk.Accel_Group.Accel_Groups_Activate
                    (Win, Gdk.Types.Keysyms.GDK_plus, Gdk.Types.Control_Mask),
                  "the main window handles the Zoom In accelerator");
               Wait_For_Zoom : loop
                  Drain_Events;
                  Value.Get_Preferred_Width (Minimum, After_Zoom);
                  exit Wait_For_Zoom when After_Zoom > Before_Zoom;
                  exit Wait_For_Zoom when Clock >= Zoom_Deadline;
                  delay 0.01;
               end loop Wait_For_Zoom;
               Assert
                 (After_Zoom > Before_Zoom,
                  "Status measures the text at the new application zoom");
            end;
         end;
      end;

      Frontend.Request_Shutdown;
      Main_Window (Frontend).Destroy;
   exception
      when others =>
         Frontend.Request_Shutdown;
         if Main_Window (Frontend) /= null then
            Main_Window (Frontend).Destroy;
         end if;
         raise;
   end Test_Compact_Status_Footer;

   procedure Test_Reset_Agents_Rejects_Old_Generation
     (T : in out Test)
   is
      use Coyote_App.Agent_RPC;
      use Coyote_App.Frontend.GUI.Testing;
      Frontend : Coyote_App.Frontend.GUI.Instance;
      Model    : Gtk.Tree_Model.Gtk_Tree_Model;
      Old_Generation : Natural;
   begin
      if not T.Display_Available then
         return;
      end if;

      Coyote_App.Frontend.GUI.Create
        (Frontend, "coyote agent reset test", Pop_Under => True);
      Old_Generation := RPC_Generation (Frontend);
      Apply_Handshake (Frontend, "worker", "root", "worker");
      Apply_Handshake (Frontend, "nested", "worker", "nested");
      Apply_Event
        (Frontend, "root", 1, Request_Start,
         "{""text"":""before reset"",""kind"":""prompt""}");
      Apply_Event
        (Frontend, "root", 2, Text_Delta,
         "{""text"":""old root response""}");
      Apply_Event
        (Frontend, "worker", 1, Request_Start,
         "{""text"":""worker request"",""kind"":""prompt""}");
      Apply_Event
        (Frontend, "worker", 2, Text_Delta,
         "{""text"":""old worker response""}");
      Assert (Registry_Count (Frontend) = 3,
              "root and nested workers register before reset");
      Assert (History_Entry_Count (Frontend) > 0,
              "RPC activity retains history before reset");
      Model := Gtk.Tree_View.Get_Model (Agents_View (Frontend));
      Assert
        (Gtk.Tree_Model.N_Children (Model,
           Gtk.Tree_Model.Get_Iter_From_String (Model, "0")) = 1,
         "nested worker is visible before reset");
      Select_Agent (Frontend, "worker");
      Assert (GTK_Selected_Agent (Frontend) = "worker"
              and then Selected_Agent (Frontend) = "worker",
              "test selects worker through GTK tree before reset");

      Reset_Agents_From_Task (Frontend);
      Drain_Events;

      Assert (RPC_Generation (Frontend) /= Old_Generation,
              "reset advances the RPC generation");
      Assert (Gtk.Tree_Model.N_Children (Model) = 1,
              "reset removes nested rows and recreates only the root");
      Assert (Registry_Count (Frontend) = 1,
              "reset keeps only the root in the registry");
      Assert (Selected_Agent (Frontend) = "root"
              and then GTK_Selected_Agent (Frontend) = "root",
              "reset selects the recreated root in registry and GTK tree");
      Assert (Root_Ready (Frontend), "reset returns root lifecycle to Ready");
      Assert (History_Entry_Count (Frontend) = 0
              and then History_Update_Count (Frontend) = 0,
              "reset clears every agent history, including root");
      Assert (not Conversation_Has_Exchange (Frontend)
              and then Conversation_Active_Text (Frontend)'Length = 0,
              "reset clears the visible root conversation");

      Apply_Handshake
        (F               => Frontend,
         RPC_Generation  => Old_Generation,
         Agent_Id        => "stale-worker",
         Parent_Agent_Id => "root",
         Label           => "stale");
      Apply_Event
        (F              => Frontend,
         RPC_Generation => Old_Generation,
         Agent_Id       => "root",
         Sequence       => 3,
         Event_Name     => Text_Delta,
         Payload        => "{""text"":""stale response""}");
      Apply_Terminal
        (F              => Frontend,
         RPC_Generation => Old_Generation,
         Agent_Id       => "root",
         Status         => Failed);
      Assert (Registry_Count (Frontend) = 1,
              "old-generation handshake cannot register an agent");
      Assert (History_Entry_Count (Frontend) = 0,
              "reset update and stale frames are absent from history");
      Assert (Root_Ready (Frontend),
              "old-generation terminal cannot change root lifecycle");
      Assert (not Conversation_Has_Exchange (Frontend),
              "old-generation root events cannot restore the old exchange");

      Apply_Event
        (Frontend, "root", 1, Request_Start,
         "{""text"":""new session"",""kind"":""prompt""}");
      Apply_Event
        (Frontend, "root", 2, Text_Delta,
         "{""text"":""fresh root response""}");
      Assert (Conversation_Active_Text (Frontend) = "fresh root response",
              "new root output is visible after reset");
      Apply_Handshake (Frontend, "fresh-worker", "root", "fresh worker");
      Apply_Event
        (Frontend, "fresh-worker", 1, Request_Start,
         "{""text"":""fresh request"",""kind"":""prompt""}");
      Apply_Event
        (Frontend, "fresh-worker", 2, Text_Delta,
         "{""text"":""fresh response""}");
      Assert (Registry_Count (Frontend) = 2,
              "fresh worker registers after reset");
      Assert (Gtk.Tree_Model.N_Children
                (Model,
                 Gtk.Tree_Model.Get_Iter_From_String (Model, "0")) = 1,
              "fresh worker is visible below the recreated root");
      Assert (History_Entry_Count (Frontend) = 2,
              "fresh root and worker activity each create fresh history");
      Assert (Conversation_Has_Exchange (Frontend)
              and then Conversation_Active_Text (Frontend)
                = "fresh root response",
              "fresh worker traffic leaves visible root exchange unchanged");

      Apply_Event
        (Frontend, "root", 1, Request_Start,
         "{""text"":""next session"",""kind"":""prompt""}");
      Apply_Event
        (Frontend, "root", 2, Text_Delta,
         "{""text"":""next-session response""}");
      Reset_Agents_From_Task (Frontend);
      Drain_Events;
      Assert (Gtk.Tree_Model.N_Children (Model) = 1
              and then Registry_Count (Frontend) = 1,
              "a second reset removes the fresh worker tree row");
      Assert (History_Entry_Count (Frontend) = 0
              and then History_Update_Count (Frontend) = 0,
              "a second reset discards intervening root and worker history");

      Coyote_App.Frontend.GUI.Request_Shutdown (Frontend);
      Main_Window (Frontend).Destroy;
   end Test_Reset_Agents_Rejects_Old_Generation;

   procedure Test_Reset_Agents_Rotation_Failure_Recovers
     (T : in out Test)
   is
      use Coyote_App.Agent_RPC;
      use Coyote_App.Agent_RPC.Transport;
      use Coyote_App.Frontend.GUI.Testing;
      Frontend             : Coyote_App.Frontend.GUI.Instance;
      Occupant             : Listener;
      Fresh_Worker         : Channel;
      Old_Probe            : Channel;
      Model                : Gtk.Tree_Model.Gtk_Tree_Model;
      Old_Endpoint_Refused : Boolean := False;
      Old_Endpoint         : Ada.Strings.Unbounded.Unbounded_String :=
        Ada.Strings.Unbounded.Null_Unbounded_String;
      First_Generation     : Natural := 0;
      Second_Generation    : Natural := 0;
      Created              : Boolean := False;
      Connected            : Boolean := False;
      Occupant_Created     : Boolean := False;
   begin
      if not T.Display_Available then
         return;
      end if;

      begin
         Coyote_App.Frontend.GUI.Create
           (Frontend, "coyote agent reset recovery test",
            Pop_Under => True);
         Created := True;
         Old_Endpoint := Ada.Strings.Unbounded.To_Unbounded_String
           (Ada.Environment_Variables.Value ("COYOTE_RPC_ENDPOINT", ""));
         Model := Gtk.Tree_View.Get_Model (Agents_View (Frontend));
         Apply_Handshake (Frontend, "worker", "root", "worker");
         Apply_Event
           (Frontend, "worker", 1, Request_Start,
            "{""text"":""worker request"",""kind"":""prompt""}");
         Apply_Event
           (Frontend, "worker", 2, Text_Delta,
            "{""text"":""worker response""}");
         Select_Agent (Frontend, "worker");
         Assert (Registry_Count (Frontend) = 2,
                 "worker registers before failed rotation");
         Assert (Non_Root_History_Count (Frontend) > 0,
                 "worker history exists before failed rotation");

         First_Generation := RPC_Generation (Frontend);
         Create_Listener (Occupant, Next_RPC_Endpoint (Frontend));
         Occupant_Created := True;
         Reset_Agents_From_Task (Frontend);
         Drain_Events;

         Assert (Registry_Count (Frontend) = 1,
                 "failed rotation leaves only the root registered");
         Assert (Gtk.Tree_Model.N_Children (Model) = 1,
                 "failed rotation leaves only the root tree row");
         Assert (Selected_Agent (Frontend) = "root"
                   and then GTK_Selected_Agent (Frontend) = "root",
                 "failed rotation selects the root in registry and tree");
         Assert (RPC_Generation (Frontend) > First_Generation,
                 "failed rotation advances the applied generation");
         Assert (Non_Root_History_Count (Frontend) = 0,
                 "failed rotation clears every worker history");
         Assert
           (Ada.Environment_Variables.Value ("COYOTE_RPC_ENDPOINT", "") = "",
            "failed rotation clears the inherited RPC endpoint");
         Assert
           (RPC_Service_Running (Frontend),
            "failed rotation leaves the detached RPC service running");
         Assert
           (RPC_Service_Endpoint (Frontend) = "",
            "failed rotation detaches the listener endpoint");

         Close (Occupant);
         Occupant_Created := False;
         Reset_Agents_From_Task (Frontend);
         Drain_Events;
         Second_Generation := RPC_Generation (Frontend);
         Assert (Second_Generation > First_Generation,
                 "retry advances generation after detachment");
         Assert
           (Ada.Environment_Variables.Value
              ("COYOTE_RPC_ENDPOINT", "")'Length > 0,
            "successful retry republishes the RPC endpoint");
         Assert
           (RPC_Service_Running (Frontend),
            "successful retry keeps the service running");
         Assert
           (RPC_Service_Endpoint (Frontend)
              = Ada.Environment_Variables.Value
                  ("COYOTE_RPC_ENDPOINT", ""),
            "successful retry endpoint matches service listener");

         Connect
           (Fresh_Worker,
            Ada.Environment_Variables.Value ("COYOTE_RPC_ENDPOINT", ""));
         Connected := True;
         Send_Frame
           (Fresh_Worker, Make_Handshake (Agent_Id => "fresh-worker"));
         for Attempt in 1 .. 100 loop
            exit when Registry_Count (Frontend) = 2;
            delay 0.01;
            Drain_Events;
         end loop;
         Assert (Registry_Count (Frontend) = 2,
                 "fresh endpoint handshake registers a worker");
         Assert
           (Gtk.Tree_Model.N_Children
              (Model, Gtk.Tree_Model.Get_Iter_From_String (Model, "0")) = 1,
            "fresh endpoint handshake appears beneath the root");

         if Ada.Strings.Unbounded.Length (Old_Endpoint) > 0 then
            begin
               Connect
                 (Old_Probe,
                  Ada.Strings.Unbounded.To_String (Old_Endpoint));
               Close (Old_Probe);
            exception
               when Transport_Error =>
                  Old_Endpoint_Refused := True;
            end;
            Assert (Old_Endpoint_Refused,
                    "the original worker endpoint is no longer available");
         end if;

         Coyote_App.Frontend.GUI.Set_Session_Identity
           (Frontend, "recovery-session");
         Drain_Events;
         Assert
           (Root_Session_Identity (Frontend) = "recovery-session",
            "session identity updates the reset root after recovery");
      exception
         when others =>
            if Connected then
               Close (Fresh_Worker);
            end if;
            if Occupant_Created then
               Close (Occupant);
            end if;
            if Created then
               Coyote_App.Frontend.GUI.Request_Shutdown (Frontend);
               if Main_Window (Frontend) /= null then
                  Main_Window (Frontend).Destroy;
               end if;
            end if;
            raise;
      end;

      if Connected then
         Close (Fresh_Worker);
      end if;
      if Occupant_Created then
         Close (Occupant);
      end if;
      if Created then
         Coyote_App.Frontend.GUI.Request_Shutdown (Frontend);
         if Main_Window (Frontend) /= null then
            Main_Window (Frontend).Destroy;
         end if;
      end if;
   end Test_Reset_Agents_Rotation_Failure_Recovers;

   procedure Test_Clear_Conversation_Preserves_Agents
     (T : in out Test)
   is
      use Coyote_App.Frontend.GUI.Testing;
      Frontend : Coyote_App.Frontend.GUI.Instance;
      Model    : Gtk.Tree_Model.Gtk_Tree_Model;
      Root     : Gtk.Tree_Model.Gtk_Tree_Iter;
   begin
      if not T.Display_Available then
         return;
      end if;

      Coyote_App.Frontend.GUI.Create
        (Frontend, "coyote clear conversation test", Pop_Under => True);
      Coyote_App.Frontend.GUI.Set_Source_Directory (Frontend, "/tmp/images");
      Drain_Events;
      Apply_Handshake (Frontend, "worker", "root", "worker");
      Apply_Event
        (Frontend, "root", 1, Coyote_App.Agent_RPC.Request_Start,
         "{""text"":""root request"",""kind"":""prompt""}");
      Apply_Event
        (Frontend, "root", 2, Coyote_App.Agent_RPC.Text_Delta,
         "{""text"":""response to clear""}");
      Model := Gtk.Tree_View.Get_Model (Agents_View (Frontend));
      Root  := Gtk.Tree_Model.Get_Iter_From_String (Model, "0");
      Assert (Gtk.Tree_Model.N_Children (Model, Root) = 1,
              "worker row exists before ordinary conversation clear");
      Assert (History_Entry_Count (Frontend) > 0,
              "root history exists before ordinary conversation clear");

      Coyote_App.Frontend.GUI.Clear_Conversation (Frontend);
      Drain_Events;

      Assert (Gtk.Tree_Model.N_Children (Model) = 1
              and then Gtk.Tree_Model.N_Children (Model, Root) = 1,
              "ordinary clear preserves root and worker tree rows");
      Assert (Registry_Count (Frontend) = 2,
              "ordinary clear preserves runtime agent registrations");
      Assert (History_Entry_Count (Frontend) > 0,
              "ordinary clear is not a session reset and keeps histories");
      Assert (not Conversation_Has_Exchange (Frontend),
              "ordinary clear still clears the visible conversation");
      Assert (Image_Source_Directory (Frontend) = "/tmp/images",
              "ordinary clear preserves the active image source directory");

      Coyote_App.Frontend.GUI.Request_Shutdown (Frontend);
      Main_Window (Frontend).Destroy;
   end Test_Clear_Conversation_Preserves_Agents;

   procedure Test_History_Merges_Streaming_Fragments (T : in out Test) is
      use Coyote_App.Frontend.GUI.Testing;
      Frontend : Coyote_App.Frontend.GUI.Instance;
   begin
      if not T.Display_Available then
         return;
      end if;

      Coyote_App.Frontend.GUI.Create
        (Frontend, "coyote history streaming merge test", Pop_Under => True);
      Apply_Event
        (Frontend, "root", 1, Coyote_App.Agent_RPC.Request_Start,
         "{""text"":""prompt"",""kind"":""prompt""}");
      Apply_Event (Frontend, "root", 2, Coyote_App.Agent_RPC.Thinking_Start,
                   "{}");
      Apply_Event (Frontend, "root", 3, Coyote_App.Agent_RPC.Thinking_Delta,
                   "{""text"":""think""}");
      Apply_Event (Frontend, "root", 4, Coyote_App.Agent_RPC.Thinking_Delta,
                   "{""text"":""ing""}");
      Apply_Event (Frontend, "root", 5, Coyote_App.Agent_RPC.Text_Delta,
                   "{""text"":""hel""}");
      Apply_Event (Frontend, "root", 6, Coyote_App.Agent_RPC.Text_Delta,
                   "{""text"":""lo""}");
      Assert (History_Update_Count (Frontend) = 4,
              "consecutive text and thinking fragments merge into runs");
      Assert (History_Update_Text (Frontend, "root", 3) = "thinking",
              "merged thinking run keeps fragment order");
      Assert (History_Update_Text (Frontend, "root", 4) = "hello",
              "text run starts a new record after the thinking run");
      Assert (Conversation_Active_Text (Frontend) = "hello",
              "visible streamed text is unchanged by history merging");
      Assert
        (Ada.Strings.Fixed.Index
           (Conversation_Thinking_Text (Frontend), "thinking") > 0,
         "visible thinking text is unchanged by history merging");

      Select_Agent (Frontend, "root");
      Assert
        (Conversation_Active_Text (Frontend) = "hello"
         and then Ada.Strings.Fixed.Index
           (Conversation_Thinking_Text (Frontend), "thinking") > 0,
         "replay of merged runs reproduces streamed text");
      Assert (History_Update_Count (Frontend) = 4,
              "replay does not modify retained history");

      Apply_Event (Frontend, "root", 7, Coyote_App.Agent_RPC.Thinking_Start,
                   "{}");
      Apply_Event (Frontend, "root", 8, Coyote_App.Agent_RPC.Thinking_Delta,
                   "{""text"":""more""}");
      Assert (History_Update_Count (Frontend) = 6,
              "a new thinking run after text is retained separately");
      Assert (History_Update_Text (Frontend, "root", 3) = "thinking"
              and then History_Update_Text (Frontend, "root", 6) = "more",
              "earlier merged runs stay intact across later runs");

      Frontend.Request_Shutdown;
      Main_Window (Frontend).Destroy;
   end Test_History_Merges_Streaming_Fragments;

   procedure Test_Stop_During_Thinking_Ends_Stream (T : in out Test) is
      use Coyote_App.Frontend.GUI.Testing;
      Frontend : Coyote_App.Frontend.GUI.Instance;
   begin
      if not T.Display_Available then
         return;
      end if;

      Coyote_App.Frontend.GUI.Create
        (Frontend, "coyote stop during thinking test", Pop_Under => True);
      Apply_Event
        (Frontend, "root", 1, Coyote_App.Agent_RPC.Request_Start,
         "{""text"":""prompt"",""kind"":""prompt""}");
      Apply_Event (Frontend, "root", 2, Coyote_App.Agent_RPC.Thinking_Start,
                   "{}");
      Apply_Event (Frontend, "root", 3, Coyote_App.Agent_RPC.Thinking_Delta,
                   "{""text"":""think""}");

      Request_Stop (Frontend);
      Assert (Stop_Pending (Frontend),
              "Stop marks the local stream pending suppression");
      Assert (Root_Status_Text (Frontend) = "stopping",
              "Stop reports the stopping state at once");
      Assert
        (not Conversation_Step_Open (Frontend),
         "Stop closes the open thinking section and step at once");

      --  Trailing stream traffic after the click is not applied visibly.
      Apply_Event (Frontend, "root", 4, Coyote_App.Agent_RPC.Thinking_Delta,
                   "{""text"":""ing""}");
      Apply_Event (Frontend, "root", 5, Coyote_App.Agent_RPC.Thinking_End,
                   "{}");
      Assert
        (Ada.Strings.Fixed.Index
           (Conversation_Thinking_Text (Frontend), "thinking") = 0,
         "thinking deltas queued behind the Stop click are not shown");
      Assert (not Conversation_Step_Open (Frontend),
              "suppressed finalizers cannot reopen the step");

      --  The real turn end arrives through the retained stream and the
      --  status/mode/notice updates, and restores normal delivery.
      Apply_Event (Frontend, "root", 6, Coyote_App.Agent_RPC.Request_End,
                   "{""text"":""stopped"",""kind"":""prompt""}");
      Apply_Event (Frontend, "root", 7, Coyote_App.Agent_RPC.Mode,
                   "{""mode"":""idle""}");
      Apply_Event (Frontend, "root", 8, Coyote_App.Agent_RPC.Status,
                   "{""text"":""ready""}");
      Assert (not Stop_Pending (Frontend),
              "the end of the turn clears Stop_Pending");
      Assert (Root_Status_Text (Frontend) = "ready",
              "the real turn-end status reaches the status bar");
      Assert (Conversation_Completed (Frontend),
              "the stopped exchange completes");

      Frontend.Request_Shutdown;
      Main_Window (Frontend).Destroy;
   end Test_Stop_During_Thinking_Ends_Stream;

   --  Poll the GTK idle queue briefly so steering and draft updates
   --  that arrive through the update queue can settle before draining.
   procedure Settle_GUI is
   begin
      delay 0.05;
      Drain_Events;
   end Settle_GUI;

   --  Collect the first steering request for an open root run.  Send
   --  enqueues its inbox submission inside the GTK callback, so the
   --  drain waits for the asynchronously delivered message.
   procedure Await_Steering
     (Run      : access LLM.Steering.Inbox;
      Messages : out LLM.Steering.Message_List;
      Timeout  :        Duration := 1.0)
   is
      use type Ada.Real_Time.Time;
      Deadline : constant Ada.Real_Time.Time :=
        Ada.Real_Time.Clock + Ada.Real_Time.To_Time_Span (Timeout);
   begin
      loop
         Drain_Events;
         Run.Drain (Messages);
         exit when not Messages.Is_Empty
           or else Ada.Real_Time.Clock >= Deadline;
         delay 0.01;
      end loop;
   end Await_Steering;

   --  Wait until the prompt draft holds the expected text.
   procedure Await_Draft
     (F       : in out Coyote_App.Frontend.GUI.Instance;
      Text    :        String;
      Timeout :        Duration := 1.0)
   is
      use Coyote_App.Frontend.GUI.Testing;
      use type Ada.Real_Time.Time;
      Deadline : constant Ada.Real_Time.Time :=
        Ada.Real_Time.Clock + Ada.Real_Time.To_Time_Span (Timeout);
   begin
      loop
         Drain_Events;
         exit when Prompt_Text (F) = Text
           or else Ada.Real_Time.Clock >= Deadline;
         delay 0.01;
      end loop;
   end Await_Draft;

   --  Read one ordinary prompt-queue item on a short-lived reader
   --  task; Read_Item blocks on the protected queue, so the call is
   --  bounded by a select timeout and always released.
   procedure Next_Prompt_Item
     (F        : in out Coyote_App.Frontend.GUI.Instance;
      Item     :    out Coyote_GUI.Prompt_Queue.Item;
      Received :    out Boolean;
      Timeout  :        Duration := 1.0)
   is
      task Reader is
         entry Report (Result : out Coyote_GUI.Prompt_Queue.Item);
      end Reader;

      task body Reader is
         Value : Coyote_GUI.Prompt_Queue.Item;
      begin
         Value := F.Read_Item;
         accept Report (Result : out Coyote_GUI.Prompt_Queue.Item) do
            Result := Value;
         end Report;
      end Reader;
   begin
      select
         Reader.Report (Item);
         Received := True;
      or
         delay Timeout;
         Received := False;
         F.Request_Shutdown;
         Reader.Report (Item);
      end select;
   end Next_Prompt_Item;

   procedure Test_Send_Root_Steering (T : in out Test) is
      use Ada.Strings.Unbounded;
      use Coyote_App.Frontend.GUI.Testing;
      use type LLM.Steering.Submission;
      Frontend : Coyote_App.Frontend.GUI.Instance;
      Root_Run : access LLM.Steering.Inbox;
      Messages : LLM.Steering.Message_List;
      Status   : LLM.Steering.Submission;
      It       : Coyote_GUI.Prompt_Queue.Item;
      Received : Boolean;
   begin
      if not T.Display_Available then
         return;
      end if;

      Coyote_App.Frontend.GUI.Create
        (Frontend, "coyote root steering test", Pop_Under => True);
      Root_Run := Frontend.Steering_Inbox;
      Assert (Root_Run /= null, "the GUI exposes the root steering inbox");

      --  Before any run opens, steering submissions are inactive and a
      --  click with root selected keeps using the ordinary prompt queue.
      Set_Prompt (Frontend, "early steer");
      Click_Send (Frontend);
      Assert (Prompt_Text (Frontend) = "",
              "an inactive inbox leaves the accepted draft cleared");
      Root_Run.Submit
        ((Request_Id => To_Unbounded_String ("req-early"),
          Text       => To_Unbounded_String ("early steer"),
          Images     => LLM.Types.User_Images.Empty_Vector),
         Status);
      Assert (Status = LLM.Steering.Inactive,
              "steering without an open run is inactive");
      Root_Run.Drain (Messages);
      Assert (Messages.Is_Empty,
              "an inactive submission never reaches the inbox");
      Next_Prompt_Item (Frontend, It, Received, 0.25);
      Assert (Received
              and then It.Kind = Coyote_GUI.Prompt_Queue.User_Prompt,
              "an idle root click reaches the ordinary prompt queue");
      Assert (To_String (It.Text) = "early steer"
              and then To_String (It.Target_Agent_Id) = "root",
              "the idle root prompt is unchanged by steering");

      --  Open the root inbox to simulate an active root run and confirm
      --  that submissions queue while it is active.
      Root_Run.Open_Run;
      Root_Run.Submit
        ((Request_Id => To_Unbounded_String ("req-open"),
          Text       => To_Unbounded_String ("open probe"),
          Images     => LLM.Types.User_Images.Empty_Vector),
         Status);
      Assert (Status = LLM.Steering.Queued,
              "steering submissions queue while the run is open");
      Root_Run.Drain (Messages);
      Assert (Natural (Messages.Length) = 1,
              "the open run receives queued steering messages");

      --  Send again: the click parks the draft and posts one steering
      --  request.
      Set_Prompt (Frontend, "steer draft");
      Click_Send (Frontend);
      Assert (Prompt_Text (Frontend) = "steer draft",
              "a queued steering click retains the draft");
      Await_Steering (Root_Run, Messages);
      Assert (Natural (Messages.Length) = 1,
              "the first steer request goes to the steering inbox");
      Assert (To_String (Messages.First_Element.Text) = "steer draft",
              "the steering request carries the prompt text");
      declare
         Request_Id : constant String :=
           To_String (Messages.First_Element.Request_Id);
      begin
         Assert (Request_Id /= "",
                 "the steering request carries a request id");
         Assert (Prompt_Text (Frontend) = "steer draft",
                 "the draft stays parked while the request is pending");

         Set_Prompt (Frontend, "newer steer");
         Click_Send (Frontend);
         Click_Send (Frontend);  --  Unedited pending input is not duplicated.
         Await_Steering (Root_Run, Messages);
         Assert (Natural (Messages.Length) = 1
                 and then To_String (Messages.First_Element.Text) = "newer steer",
                 "the user can send a second draft while the first is pending");
         Frontend.Report_Steering (Request_Id, LLM.Steering.Applied);
         Settle_GUI;
         Assert (Prompt_Text (Frontend) = "newer steer",
                 "the earlier receipt must not clear the newer draft");
         Frontend.Report_Steering
           (To_String (Messages.First_Element.Request_Id), LLM.Steering.Applied);
         Await_Draft (Frontend, "");
         Assert (Prompt_Text (Frontend) = "",
                 "an applied steering delivery clears the parked draft");

         --  Nothing escaped to the ordinary prompt queue while the
         --  steering request was outstanding.  This probe runs last
         --  because its bounded reader releases itself by shutting the
         --  queue down on timeout.
         Next_Prompt_Item (Frontend, It, Received, 0.25);
         Assert (not Received,
                 "a queued steer never reaches the ordinary prompt queue");
         Assert (It.Kind = Coyote_GUI.Prompt_Queue.Shutdown_Item,
                 "the released reader sees the shutdown item");
      end;
      Settle_GUI;

      Frontend.Request_Shutdown;
      Main_Window (Frontend).Destroy;
   exception
      when others =>
         if Main_Window (Frontend) /= null then
            Frontend.Request_Shutdown;
            Main_Window (Frontend).Destroy;
         end if;
         raise;
   end Test_Send_Root_Steering;

   procedure Test_Reject_Steering_To_Completed_Subagent
     (T : in out Test)
   is
      use Coyote_App.Agent_RPC;
      use Coyote_App.Frontend.GUI.Testing;
      Frontend : Coyote_App.Frontend.GUI.Instance;
      Root_Run : access LLM.Steering.Inbox;
      Messages : LLM.Steering.Message_List;
      It       : Coyote_GUI.Prompt_Queue.Item;
      Received : Boolean;
   begin
      if not T.Display_Available then
         return;
      end if;

      Coyote_App.Frontend.GUI.Create
        (Frontend, "coyote completed subagent steering test",
         Pop_Under => True);
      Root_Run := Frontend.Steering_Inbox;
      Assert (Root_Run /= null, "the GUI exposes the root steering inbox");
      Root_Run.Open_Run;

      Apply_Handshake (Frontend, "worker", "root", "worker");
      Apply_Event
        (Frontend, "worker", 1, Request_Start,
         "{""text"":""worker request"",""kind"":""prompt""}");
      Apply_Event
        (Frontend, "worker", 2, Text_Delta,
         "{""text"":""worker response""}");
      Apply_Terminal
        (Frontend, RPC_Generation (Frontend), "worker", Completed);
      Select_Agent (Frontend, "worker");

      --  Steering at a completed subagent is rejected: the draft stays
      --  exactly as typed and nothing is sent to the root inbox.
      Set_Prompt (Frontend, "worker steer");
      Click_Send (Frontend);
      Assert (Prompt_Text (Frontend) = "worker steer",
              "a rejected steering click leaves the draft unchanged");
      Settle_GUI;
      Root_Run.Drain (Messages);
      Assert (Messages.Is_Empty,
              "a completed subagent never receives steering messages");

      --  The rejection report records the failed delivery without
      --  touching the user's draft, even once the asynchronous GUI
      --  drain has run.
      Frontend.Report_Steering
        ("req-rejected", LLM.Steering.Rejected, "run unavailable");
      Settle_GUI;
      Assert (Prompt_Text (Frontend) = "worker steer",
              "an asynchronous GUI drain keeps the rejected draft");

      --  Nothing reached root through the ordinary prompt queue.  This
      --  probe runs last because its bounded reader releases itself by
      --  shutting the queue down on timeout.
      Next_Prompt_Item (Frontend, It, Received, 0.25);
      Assert (not Received,
              "a rejected steering click sends nothing to root");
      Assert (It.Kind = Coyote_GUI.Prompt_Queue.Shutdown_Item,
              "the released reader sees the shutdown item");

      Frontend.Request_Shutdown;
      Main_Window (Frontend).Destroy;
   exception
      when others =>
         if Main_Window (Frontend) /= null then
            Frontend.Request_Shutdown;
            Main_Window (Frontend).Destroy;
         end if;
         raise;
   end Test_Reject_Steering_To_Completed_Subagent;

   procedure Test_Live_Subagent_Steering (T : in out Test) is
      use Coyote_App.Agent_RPC;
      use Coyote_App.Agent_RPC.Transport;
      use Coyote_App.Frontend.GUI.Testing;
      use Ada.Strings.Unbounded;
      use type Ada.Real_Time.Time;
      Frontend    : Coyote_App.Frontend.GUI.Instance;
      Worker      : Channel;
      Root_Run    : access LLM.Steering.Inbox;
      Messages    : LLM.Steering.Message_List;
      First_Cmd   : Frame;
      Second_Cmd  : Frame;
      Status      : Receive_Status;
      Error       : Unbounded_String;
      Ready       : Boolean;
      First_Id    : Unbounded_String;
      Second_Id   : Unbounded_String;
      Connected   : Boolean := False;
      Created     : Boolean := False;

      procedure Await_Registered is
         Deadline : constant Ada.Real_Time.Time :=
           Ada.Real_Time.Clock + Ada.Real_Time.To_Time_Span (2.0);
      begin
         loop
            Drain_Events;
            exit when Registry_Count (Frontend) = 2;
            Assert (Ada.Real_Time.Clock < Deadline,
                    "live handshake must register the subagent");
            delay 0.01;
         end loop;
      end Await_Registered;

      procedure Await_Command (Kind : Command_Kind; Found : out Frame) is
         Deadline : constant Ada.Real_Time.Time :=
           Ada.Real_Time.Clock + Ada.Real_Time.To_Time_Span (2.0);
      begin
         loop
            if Receive_Frame
                (Worker, Found, Status, Error, Timeout => 0.02,
                 Ready => Ready)
              and then Ready
            then
               Assert (Found.Kind = Command,
                       "live subagent must receive a command frame");
               Assert (Found.Command_Name = Kind,
                       "live subagent must receive a Steer command");
               return;
            end if;
            Assert (Ada.Real_Time.Clock < Deadline,
                    "timed out waiting for a live Steer command");
            delay 0.01;
         end loop;
      end Await_Command;

      procedure Await_Running is
         Deadline : constant Ada.Real_Time.Time :=
           Ada.Real_Time.Clock + Ada.Real_Time.To_Time_Span (2.0);
      begin
         loop
            Drain_Events;
            exit when Status_Text (Frontend) = "running";
            Assert (Ada.Real_Time.Clock < Deadline,
                    "the live subagent must reach running status");
            delay 0.01;
         end loop;
      end Await_Running;

      procedure Await_Completed is
         Deadline : constant Ada.Real_Time.Time :=
           Ada.Real_Time.Clock + Ada.Real_Time.To_Time_Span (2.0);
      begin
         loop
            Drain_Events;
            exit when Status_Text (Frontend) = "completed";
            Assert (Ada.Real_Time.Clock < Deadline,
                    "live terminal must reach the selected subagent");
            delay 0.01;
         end loop;
      end Await_Completed;

      function Command_Request_Id (Item : Frame) return String is
      begin
         if Item.Kind = Command then
            return To_String (Item.Request_Id);
         end if;
         return "";
      end Command_Request_Id;

      function Receipt (Request_Id, Receipt_Status : String) return String is
         Data : constant GNATCOLL.JSON.JSON_Value :=
           GNATCOLL.JSON.Create_Object;
      begin
         Data.Set_Field ("requestId", Request_Id);
         Data.Set_Field ("status", Receipt_Status);
         return GNATCOLL.JSON.Write (Data);
      end Receipt;

      function Payload_Text (Item : Frame) return String is
         use type GNATCOLL.JSON.JSON_Value_Type;
         Parsed : constant GNATCOLL.JSON.Read_Result :=
           GNATCOLL.JSON.Read (To_String (Item.Payload_Json));
      begin
         if Parsed.Success
           and then Parsed.Value.Kind = GNATCOLL.JSON.JSON_Object_Type
         then
            return Coyote_App.Utils.Get_String (Parsed.Value, "text");
         end if;
         return "";
      end Payload_Text;
   begin
      if not T.Display_Available then
         return;
      end if;

      Coyote_App.Frontend.GUI.Create
        (Frontend, "coyote live subagent steering test", Pop_Under => True);
      Created := True;
      Assert (Registry_Count (Frontend) = 1,
              "the live service starts with only the local root agent");
      Assert (RPC_Service_Running (Frontend),
              "the GUI owns a live RPC service for subagent steering");
      Assert
        (Ada.Environment_Variables.Value
           ("COYOTE_RPC_ENDPOINT", "")'Length > 0,
         "the live RPC endpoint is published to child processes");

      Connect
        (Worker,
         Ada.Environment_Variables.Value ("COYOTE_RPC_ENDPOINT", ""));
      Connected := True;
      Send_Frame
        (Worker,
         Make_Handshake
           (Agent_Id => "worker", Parent_Agent_Id => "root",
            Label => "worker"));
      Send_Frame
        (Worker,
         Make_Event
           (Agent_Id => "worker", Sequence => 1, Event_Name => Request_Start,
            Payload_Json =>
              "{""text"":""worker request"",""kind"":""prompt""}"));
      Await_Registered;
      Assert (Registry_Count (Frontend) = 2,
              "the real handshake registers the live subagent");

      Select_Agent (Frontend, "worker");
      Assert (Selected_Agent (Frontend) = "worker"
              and then GTK_Selected_Agent (Frontend) = "worker",
              "the live subagent can be selected as the steering target");
      Await_Running;

      Root_Run := Frontend.Steering_Inbox;
      Assert (Root_Run /= null, "the GUI exposes the root steering inbox");
      Root_Run.Drain (Messages);
      Assert (Messages.Is_Empty,
              "the root inbox is empty before live subagent steering");
      Root_Run.Open_Run;

      --  A pending live steer retains the draft until a receipt applies.
      Set_Prompt (Frontend, "live steer");
      Click_Send (Frontend);
      Assert (Prompt_Text (Frontend) = "live steer",
              "a pending live subagent steer retains the draft");
      Await_Command (Steer, First_Cmd);
      First_Id := To_Unbounded_String (Command_Request_Id (First_Cmd));
      Assert (Length (First_Id) > 0,
              "the live steer carries a request id");
      Assert (Payload_Text (First_Cmd) = "live steer",
              "the live steer carries the prompt text");

      Send_Frame
        (Worker,
         Make_Event
           (Agent_Id => "worker", Sequence => 2, Event_Name => Steer_Result,
            Payload_Json => Receipt (To_String (First_Id), "queued")));
      Settle_GUI;
      Assert (Prompt_Text (Frontend) = "live steer",
              "a queued receipt keeps the pending draft retained");

      Send_Frame
        (Worker,
         Make_Event
           (Agent_Id => "worker", Sequence => 3, Event_Name => Steer_Result,
            Payload_Json => Receipt (To_String (First_Id), "applied")));
      Await_Draft (Frontend, "");
      Assert (Prompt_Text (Frontend) = "",
              "an applied receipt clears the live steer draft");
      Root_Run.Drain (Messages);
      Assert (Messages.Is_Empty,
              "live subagent steering never reaches the root inbox");

      --  A terminal while a second steer is pending retains its draft.
      Set_Prompt (Frontend, "second steer");
      Click_Send (Frontend);
      Assert (Prompt_Text (Frontend) = "second steer",
              "a second pending live steer retains the draft");
      Await_Command (Steer, Second_Cmd);
      Second_Id :=
        To_Unbounded_String (Command_Request_Id (Second_Cmd));
      Assert (Length (Second_Id) > 0
              and then To_String (Second_Id) /= To_String (First_Id),
              "each live steer carries a unique request id");
      Assert (Payload_Text (Second_Cmd) = "second steer",
              "the second live steer carries its own text");

      Send_Frame
        (Worker,
         Make_Terminal
           (Agent_Id => "worker", Status => Completed, Last_Sequence => 3));
      Await_Completed;
      Assert (Prompt_Text (Frontend) = "second steer",
              "a terminal while a steer is pending retains the draft");
      Root_Run.Drain (Messages);
      Assert (Messages.Is_Empty,
              "a terminal rejection never reaches the root inbox");

      Close (Worker);
      Connected := False;
      Frontend.Request_Shutdown;
      Main_Window (Frontend).Destroy;
   exception
      when others =>
         if Connected then
            Close (Worker);
         end if;
         if Created and then Main_Window (Frontend) /= null then
            Frontend.Request_Shutdown;
            Main_Window (Frontend).Destroy;
         end if;
         raise;
   end Test_Live_Subagent_Steering;

   procedure Test_Product_Information_Icon (T : in out Test) is
      use Coyote_App.Frontend.GUI.Testing;
      Frontend : Coyote_App.Frontend.GUI.Instance;
      Dialog   : Gtk.Dialog.Gtk_Dialog;
      Image    : Gtk.Image.Gtk_Image;
   begin
      if not T.Display_Available then
         return;
      end if;
      Coyote_App.Frontend.GUI.Create
        (Frontend, "coyote product information test", Pop_Under => True);

      Build_Product_Information (Frontend, Dialog, Image);
      Assert (Dialog /= null, "Product Information creates a dialog");
      Assert
        (Dialog.Get_Title = "coyote : Product Information",
         "Product Information uses the application title");
      Assert
        (Image /= null, "Product Information includes the application icon");
      Assert
        (Gtk.Image.Get_Storage_Type (Image) = Gtk.Image.Image_Icon_Name,
         "Product Information uses the themed icon representation");
      Assert
        (Gtk.Image.Get_Pixel_Size (Image) = 96,
         "Product Information icon uses the prominent pixel size");
      declare
         Icon_Name : GNAT.Strings.String_Access := null;
         Icon_Size : Gtk.Enums.Gtk_Icon_Size;
      begin
         Gtk.Image.Get_Icon_Name (Image, Icon_Name, Icon_Size);
         Assert
           (Icon_Name /= null and then Icon_Name.all = "coyote",
            "Product Information uses the coyote icon name");
         GNAT.OS_Lib.Free (Icon_Name);
      exception
         when others =>
            if Icon_Name /= null then
               GNAT.OS_Lib.Free (Icon_Name);
            end if;
            raise;
      end;
      Assert
        (Gtk.Widget.Is_Visible (Gtk.Widget.Gtk_Widget (Image)),
         "Product Information icon is visible");
      declare
         Icon_Info : constant Gtk.Icon_Theme.Gtk_Icon_Info :=
           Gtk.Icon_Theme.Get_Default.Lookup_Icon
             ("coyote", 96, Gtk.Icon_Theme.Icon_Lookup_Force_Svg);
      begin
         Assert
           (Icon_Info /= null,
            "GTK resolves the coyote icon to an installed asset");
         if Icon_Info /= null then
            Assert
              (Gtk.Icon_Theme.Get_Filename (Icon_Info)'Length > 0,
               "GTK resolves the coyote icon to a source file");
         end if;
      end;
      Frontend.Request_Shutdown;
      Dialog.Destroy;
      Main_Window (Frontend).Destroy;
   end Test_Product_Information_Icon;

   procedure Test_Sandbox_Profiles_Menu (T : in out Test) is
      use Coyote_App.Frontend.GUI.Testing;
      Frontend : Coyote_App.Frontend.GUI.Instance;
      Item     : Gtk.Menu_Item.Gtk_Menu_Item;
   begin
      if not T.Display_Available then
         return;
      end if;
      Coyote_App.Frontend.GUI.Create
        (Frontend, "coyote sandbox profiles menu test", Pop_Under => True);
      Item := Sandbox_Profiles_Item (Frontend);
      Assert (Item /= null, "Options creates Sandbox Profiles item");
      Assert
        (not Sandbox_Profiles_Created (Frontend),
         "Sandbox Profiles manager is created lazily");

      Coyote_App.Frontend.GUI.Show_Sandbox_Profiles (Frontend);
      Assert
        (Sandbox_Profiles_Created (Frontend),
         "Sandbox Profiles item opens the manager");
      Assert
        (Sandbox_Profiles_Title (Frontend) = "coyote : Sandbox Profiles",
         "Sandbox Profiles manager uses the documented title");

      Coyote_App.Frontend.GUI.Show_Sandbox_Profiles (Frontend);
      Assert
        (Sandbox_Profiles_Created (Frontend),
         "reopening Sandbox Profiles reuses the manager");
      Assert
        (Sandbox_Profiles_Title (Frontend) = "coyote : Sandbox Profiles",
         "reused manager retains its title");

      Frontend.Request_Shutdown;
      Main_Window (Frontend).Destroy;
   end Test_Sandbox_Profiles_Menu;

   function Find_Canvas_Widget
     (Root : Gtk.Widget.Gtk_Widget; Name : String)
      return Gtk.Widget.Gtk_Widget
   is
      use Gtk.Widget.Widget_List;
      use type Gtk.Widget.Widget_List.Glist;
      Children, Node : Glist;
      Found : Gtk.Widget.Gtk_Widget;
   begin
      if Root = null or else Root.Get_Name = Name then
         return Root;
      end if;
      if Root.all in Gtk.Menu_Item.Gtk_Menu_Item_Record'Class then
         Found := Find_Canvas_Widget
           (Gtk.Menu_Item.Gtk_Menu_Item (Root).Get_Submenu, Name);
         if Found /= null then
            return Found;
         end if;
      end if;
      if Root.all not in Gtk.Container.Gtk_Container_Record'Class then
         return null;
      end if;
      Children := Gtk.Container.Gtk_Container (Root).Get_Children;
      Node := First (Children);
      Walk : while Node /= Null_List loop
         Found := Find_Canvas_Widget (Get_Data (Node), Name);
         exit Walk when Found /= null;
         Node := Next (Node);
      end loop Walk;
      Free (Children);
      return Found;
   end Find_Canvas_Widget;

   package Color_Signals is new Gtk.Handlers.Callback
     (Gtk.Color_Button.Gtk_Color_Button_Record);

   procedure Choose_Pencil_Color
     (Swatch : Gtk.Color_Button.Gtk_Color_Button;
      Color  : Gdk.RGBA.Gdk_RGBA)
   is
   begin
      Swatch.Set_Rgba (Color);
      Color_Signals.Emit_By_Name (Swatch, "color-set");
   end Choose_Pencil_Color;

   procedure Test_Canvas_Workspace (T : in out Test) is
      use Coyote_App.Frontend.GUI.Testing;
      use Gtk.Tree_Model;
      use type Gtk.Tree_Model.Gtk_Tree_Iter;
      use type Gdk.Pixbuf.Rgb_Record;
      Frontend : Coyote_App.Frontend.GUI.Instance;
      Canvas : Gtk.Window.Gtk_Window;
      Tree : Gtk.Tree_View.Gtk_Tree_View;
      Area : Gtk.Widget.Gtk_Widget;
      Model : Gtk_Tree_Model;
      Swatch : Gtk.Color_Button.Gtk_Color_Button;
      Pencil_Size : Gtk.Spin_Button.Gtk_Spin_Button;
      Eraser_Size : Gtk.Spin_Button.Gtk_Spin_Button;
      W, H : Glib.Gint;

      function Control (Name : String) return Gtk.Widget.Gtk_Widget is
         Item : constant Gtk.Widget.Gtk_Widget :=
           Find_Canvas_Widget (Gtk.Widget.Gtk_Widget (Canvas), Name);
      begin
         Assert (Item /= null, "Missing Canvas control: " & Name);
         return Item;
      end Control;

      procedure Activate (Name : String) is
      begin
         Gtk.Menu_Item.Gtk_Menu_Item (Control ("canvas-" & Name)).Activate;
      end Activate;

      function Tool_Button
        (Name : String) return Gtk.Radio_Button.Gtk_Radio_Button
      is (Gtk.Radio_Button.Gtk_Radio_Button (Control ("canvas-tool-" & Name)));

      function Brush_Size
        (Name : String) return Gtk.Spin_Button.Gtk_Spin_Button is
        (Gtk.Spin_Button.Gtk_Spin_Button
           (Control ("canvas-" & Name & "-size")));

      procedure Check_Brush_Controls (Enabled : Boolean) is
      begin
         Assert (Pencil_Size.Get_Sensitive = Enabled and then
                   Eraser_Size.Get_Sensitive = Enabled,
                 "Brush sizes follow Canvas editing sensitivity");
      end Check_Brush_Controls;

      procedure Check_Icon (Name, Title : String) is
         use Interfaces.C.Strings;
         use type System.Address;
         Button : constant Gtk.Radio_Button.Gtk_Radio_Button :=
           Tool_Button (Name);
         Child : constant Gtk.Widget.Gtk_Widget :=
           Gtk.Bin.Get_Child (Gtk.Bin.Gtk_Bin (Button));
         function Accessible (Widget : System.Address) return System.Address
           with Import, Convention => C,
             External_Name => "gtk_widget_get_accessible";
         function Accessible_Name (Object : System.Address) return chars_ptr
           with Import, Convention => C, External_Name => "atk_object_get_name";
         Object : constant System.Address := Accessible (Button.Get_Object);
         Label  : chars_ptr;
      begin
         Assert (Child /= null and then Child.Get_Visible and then
                   Child.all in Gtk.Drawing_Area.Gtk_Drawing_Area_Record'Class,
                 "Toolbar displays an icon, not a text label: " & Title);
         Assert (Button.Get_Tooltip_Text = Title, "Tool tooltip: " & Title);
         Assert (Object /= System.Null_Address, "Accessible tool: " & Title);
         Label := Accessible_Name (Object);
         Assert (Label /= Null_Ptr and then Value (Label) = Title,
                 "Screen-reader tool name: " & Title);
      end Check_Icon;

      procedure Check_Tool (Expected : String; Enabled : Boolean := True) is
         procedure Check (Name : String) is
            Item : constant Gtk.Check_Menu_Item.Gtk_Check_Menu_Item :=
              Gtk.Check_Menu_Item.Gtk_Check_Menu_Item
                (Control ("canvas-" & Name));
         begin
            Assert
              (Tool_Button (Name).Get_Active = (Name = Expected) and then
               Item.Get_Active = (Name = Expected),
               "Toolbar and Edit show only " & Expected & " active: " & Name);
            Assert
              (Tool_Button (Name).Get_Sensitive = Enabled and then
               Item.Get_Sensitive = Enabled,
               "Tool sensitivity matches in toolbar and Edit: " & Name);
         end Check;
      begin
         Check ("pencil");
         Check ("eraser");
         Check ("crop");
      end Check_Tool;

      procedure Press_Escape is
         Event : aliased Gdk.Event.Gdk_Event_Key :=
           (The_Type => Gdk.Event.Key_Press, Window => Canvas.Get_Window,
            Send_Event => 1, Time => 0, State => 0,
            Keyval => Gdk.Types.Keysyms.GDK_Escape, Length => 0,
            String => Gtkada.Types.Null_Ptr, Hardware_Keycode => 0,
            Group => 0, Is_Modifier => 0);
      begin
         Assert (Canvas.Event (Gdk.Event.To_Event (Event'Access)),
                 "Escape leaves the active zoom tool or pending crop");
      end Press_Escape;

      procedure Press_Crop_Enter
        (Key : Gdk.Types.Gdk_Key_Type := Gdk.Types.Keysyms.GDK_Return;
         Applied : Boolean := True)
      is
         Seat : constant Gdk.Seat.Gdk_Seat := Gdk.Seat.Gdk_Seat
           (Canvas.Get_Display.Get_Default_Seat);
         Apply_Button : constant Gtk.Widget.Gtk_Widget :=
           Control ("canvas-apply-button");
         function New_Event (Kind : Gdk.Event.Gdk_Event_Type)
           return Gdk.Event.Gdk_Event
           with Import, Convention => C, External_Name => "gdk_event_new";
         Event : constant Gdk.Event.Gdk_Event := New_Event (Gdk.Event.Key_Press);
         Raw : Gdk.Event.Gdk_Event_Key
           with Import, Address => Gdk.Event.To_Address (Event);
         function Display_Keymap (Display : System.Address)
           return System.Address
           with Import, Convention => C,
             External_Name => "gdk_keymap_get_for_display";
         function Keymap_Entries
           (Keymap : System.Address; Keyval : Gdk.Types.Gdk_Key_Type;
            Keys : out System.Address; Count : out Glib.Gint)
            return Glib.Gboolean
           with Import, Convention => C,
             External_Name => "gdk_keymap_get_entries_for_keyval";
         procedure Free_Entries (Keys : System.Address)
           with Import, Convention => C, External_Name => "g_free";
         type Keymap_Entry is record
            Keycode : Glib.Guint;
            Group   : Glib.Gint;
            Level   : Glib.Gint;
         end record with Convention => C;
         Keys : System.Address;
         Count : Glib.Gint;
         Handled : Boolean;
         use type Glib.Gboolean;
      begin
         Assert (Keymap_Entries
                   (Display_Keymap (Canvas.Get_Display.Get_Object),
                    Key, Keys, Count) /= 0 and then Count > 0,
                 "Enter is mapped by the display keyboard");
         Key_Event : declare
            Mapping : Keymap_Entry with Import, Address => Keys;
         begin
            Gdk.Window.Ref (Canvas.Get_Window);
            Raw := (The_Type => Gdk.Event.Key_Press,
                    Window => Canvas.Get_Window, Send_Event => 1, Time => 0,
                    State => 0, Keyval => Key, Length => 0,
                    String => Gtkada.Types.Null_Ptr,
                    Hardware_Keycode => Glib.Guint16 (Mapping.Keycode),
                    Group => Glib.Guint8 (Mapping.Group), Is_Modifier => 0);
         end Key_Event;
         Free_Entries (Keys);
         Gdk.Device.Set_Device (Event, Seat.Get_Keyboard);
         Handled := Canvas.Event (Event);
         Gdk.Event.Free (Event);
         if Applied then
            Assert (Handled, "Canvas handles Enter to apply a valid crop");
            Wait_For_Apply : for Attempt in 1 .. 100 loop
               Drain_Events;
               exit Wait_For_Apply when not Apply_Button.Is_Visible;
               delay 0.01;
            end loop Wait_For_Apply;
            Assert (not Apply_Button.Is_Visible, "Enter applies the crop");
            Assert (Canvas.Get_Default_Widget = null,
                    "Apply Crop stops being the default outside crop mode");
         else
            Assert (Apply_Button.Is_Visible and then
                      not Apply_Button.Is_Sensitive,
                    "Enter leaves the unfinished or invalid crop pending");
         end if;
      end Press_Crop_Enter;

      procedure Field (Name, Value : String) is
      begin
         Gtk.GEntry.Gtk_Entry
           (Control ("coyote-canvas-crop-" & Name)).Set_Text (Value);
      end Field;

      procedure Size (Width, Height : Glib.Gint) is
      begin
         Area.Get_Size_Request (W, H);
         Assert (W = Width and then H = Height, "Wrong displayed extent");
      end Size;

      procedure Check_Fit (Pan_First : Boolean := False) is
         Scroll : constant Gtk.Scrolled_Window.Gtk_Scrolled_Window :=
           Gtk.Scrolled_Window.Gtk_Scrolled_Window
             (Control ("coyote-canvas-viewport"));
         X : constant Gtk.Adjustment.Gtk_Adjustment := Scroll.Get_Hadjustment;
         Y : constant Gtk.Adjustment.Gtk_Adjustment := Scroll.Get_Vadjustment;
      begin
         --  A crop panel can change the layout before the user opens View.
         Canvas.Check_Resize;
         Drain_Events;
         if Pan_First then
            Scroll.Set_Overlay_Scrolling (False);
            Activate ("zoom-in");
            Activate ("zoom-in");
            Canvas.Check_Resize;
            Drain_Events;
            X.Set_Value (X.Get_Upper);
            Y.Set_Value (Y.Get_Upper);
            Assert (X.Get_Value > X.Get_Lower and then
                      Y.Get_Value > Y.Get_Lower, "Pan before fitting");
         end if;
         Assert (Control ("canvas-fit").Get_Sensitive, "Can fit the drawing");
         Activate ("fit");
         Canvas.Check_Resize;
         Drain_Events;
         Area.Get_Size_Request (W, H);
         Assert (W <= Scroll.Get_Allocated_Width and then
                   H <= Scroll.Get_Allocated_Height and then
                   (W = Scroll.Get_Allocated_Width or else
                    H = Scroll.Get_Allocated_Height),
                 "Fit uses the full viewport and leaves no clipping:"
                 & W'Image & H'Image & " in"
                 & Scroll.Get_Allocated_Width'Image
                 & Scroll.Get_Allocated_Height'Image);
         Assert (abs (3 * W - 4 * H) <= 4,
                 "Fit preserves the 800 by 600 aspect ratio");
         Assert (X.Get_Value = X.Get_Lower and then Y.Get_Value = Y.Get_Lower
                   and then X.Get_Page_Size = X.Get_Upper
                   and then Y.Get_Page_Size = Y.Get_Upper,
                 "Fit returns to the origin and clears both scroll ranges");
      end Check_Fit;

      procedure Check_Pixel
        (Expected : Gdk.Pixbuf.Rgb_Record;
         X : Glib.Gint := 30;
         Y : Glib.Gint := 30;
         Tolerance : Natural := 0)
      is
         Surface : constant Cairo.Cairo_Surface := Cairo.Image_Surface.Create
           (Cairo.Image_Surface.Cairo_Format_RGB24, 64, 64);
         Context : constant Cairo.Cairo_Context := Cairo.Create (Surface);
         Sample  : Gdk.Pixbuf.Gdk_Pixbuf;
         Actual  : Gdk.Pixbuf.Rgb_Record;
      begin
         Canvas.Check_Resize;
         Drain_Events;
         Area.Draw (Context);
         Cairo.Destroy (Context);
         Sample := Gdk.Pixbuf.Get_From_Surface (Surface, X, Y, 1, 1);
         Actual := Gdk.Pixbuf.Get_Pixels (Sample) (0);
         Sample.Unref;
         Cairo.Surface_Destroy (Surface);
         Assert (abs (Integer (Actual.Red) - Integer (Expected.Red)) <=
                   Tolerance and then
                 abs (Integer (Actual.Green) - Integer (Expected.Green)) <=
                   Tolerance and then
                 abs (Integer (Actual.Blue) - Integer (Expected.Blue)) <=
                   Tolerance,
                 "Canvas pixel at" & X'Image & Y'Image & ": expected RGB"
                 & Expected.Red'Image & Expected.Green'Image
                 & Expected.Blue'Image & ", got RGB" & Actual.Red'Image
                 & Actual.Green'Image & Actual.Blue'Image);
      end Check_Pixel;

      procedure Pointer
        (Kind : Gdk.Event.Gdk_Event_Type; X, Y : Glib.Gdouble) is
         Raw : aliased Gdk.Event.Gdk_Event_Button :=
           (The_Type => Kind, Window => Area.Get_Window,
            Send_Event => 1, Time => 0, X => X, Y => Y, Axes => null,
            State => 0, Button => 1, Device => System.Null_Address,
            X_Root => X, Y_Root => Y);
      begin
         Assert (Area.Event (Gdk.Event.To_Event (Raw'Access)),
                 "Canvas did not handle pointer event");
      end Pointer;
      procedure Motion (X, Y : Glib.Gdouble) is
         Raw : aliased Gdk.Event.Gdk_Event_Motion :=
           (The_Type => Gdk.Event.Motion_Notify, Window => Area.Get_Window,
            Send_Event => 1, Time => 0, X => X, Y => Y, Axes => null,
            State => Gdk.Types.Button1_Mask, Is_Hint => 0,
            Device => System.Null_Address, X_Root => X, Y_Root => Y);
      begin
         Assert (Area.Event (Gdk.Event.From_Address (Raw'Address)),
                 "Canvas did not handle pointer motion");
      end Motion;

      procedure Tap_Zoom (X, Y : Glib.Gdouble) is
         Raw : aliased Gdk.Event.Gdk_Event_Button :=
           (The_Type => Gdk.Event.Button_Release, Window => Area.Get_Window,
            Send_Event => 1, Time => 0, X => X, Y => Y, Axes => null,
            State => 0, Button => 1, Device => System.Null_Address,
            X_Root => X, Y_Root => Y);
      begin
         Pointer (Gdk.Event.Button_Press, X, Y);
         Assert (not Area.Event (Gdk.Event.To_Event (Raw'Access)),
                 "Zoom does not start a stroke or crop drag");
         Canvas.Check_Resize;
         Drain_Events;
      end Tap_Zoom;

      procedure Check_Zoom_Clicks is
         Scroll : constant Gtk.Scrolled_Window.Gtk_Scrolled_Window :=
           Gtk.Scrolled_Window.Gtk_Scrolled_Window
             (Control ("coyote-canvas-viewport"));
         X : constant Gtk.Adjustment.Gtk_Adjustment := Scroll.Get_Hadjustment;
         Y : constant Gtk.Adjustment.Gtk_Adjustment := Scroll.Get_Vadjustment;
      begin
         Scroll.Set_Overlay_Scrolling (False);
         Activate ("zoom-in");
         Activate ("zoom-in");
         Canvas.Check_Resize;
         Drain_Events;
         Size (1250, 938);
         X.Set_Value (100.0);
         Y.Set_Value (120.0);
         Tool_Button ("zoom-in").Clicked;
         Assert (Tool_Button ("zoom-in").Get_Active and then
                   not Tool_Button ("pencil").Get_Active,
                 "The magnifier is the only active toolbar tool");
         Size (1250, 938);
         Tap_Zoom (300.0, 320.0);
         Size (1563, 1172);
         Assert (abs (X.Get_Value - 175.0) < 1.0 and then
                   abs (Y.Get_Value - 200.0) < 1.0,
                 "Zoom In retains the tapped point in a scrolled view: "
                 & X.Get_Value'Image & Y.Get_Value'Image);
         Tool_Button ("zoom-in").Grab_Focus;
         Assert (Tool_Button ("zoom-in").Child_Focus (Gtk.Enums.Dir_Right)
                   and then Tool_Button ("zoom-out").Get_Active,
                 "Arrow navigation reaches the Zoom Out magnifier");
         Tap_Zoom (375.0, 400.0);
         Size (1250, 938);
         Assert (abs (X.Get_Value - 100.0) < 1.0 and then
                   abs (Y.Get_Value - 120.0) < 1.0,
                 "Zoom Out retains the same tapped point");
         Press_Escape;
         Check_Tool ("pencil");
         Size (1250, 938);
         Activate ("fit");
         Canvas.Check_Resize;
         Drain_Events;
         Activate ("actual");
         Size (800, 600);
      end Check_Zoom_Clicks;

      procedure Check_Crop_Pan is
         Scroll : constant Gtk.Scrolled_Window.Gtk_Scrolled_Window :=
           Gtk.Scrolled_Window.Gtk_Scrolled_Window
             (Control ("coyote-canvas-viewport"));
         X : constant Gtk.Adjustment.Gtk_Adjustment := Scroll.Get_Hadjustment;
         Y : constant Gtk.Adjustment.Gtk_Adjustment := Scroll.Get_Vadjustment;
         PAN_X : constant Glib.Gdouble := 100.0;
         PAN_Y : constant Glib.Gdouble := 120.0;

         function Crop_Value (Name : String) return String is
           (Gtk.GEntry.Gtk_Entry
              (Control ("coyote-canvas-crop-" & Name)).Get_Text);
      begin
         Activate ("zoom-in");
         Activate ("zoom-in");
         Canvas.Check_Resize;
         Drain_Events;
         X.Set_Value (PAN_X);
         Y.Set_Value (PAN_Y);
         Activate ("crop");
         Canvas.Check_Resize;
         Drain_Events;
         Assert (Canvas.Get_Focus = Control ("coyote-canvas-crop-x"),
                 "The Edit menu initially focuses the crop X field");
         Assert (X.Get_Value = PAN_X and then Y.Get_Value = PAN_Y,
                 "Selecting Crop preserves the panned view");

         Pointer (Gdk.Event.Button_Press, X.Get_Value + 50.0,
                  Y.Get_Value + 55.0);
         Assert (Canvas.Get_Focus = Area, "Crop drag focuses the drawing");
         Assert (X.Get_Value = PAN_X and then Y.Get_Value = PAN_Y,
                 "Focusing the drawing must not reset pan on crop press");
         Pointer (Gdk.Event.Button_Release, X.Get_Value + 150.0,
                  Y.Get_Value + 180.0);
         Assert (Crop_Value ("x") = "96" and then Crop_Value ("y") = "112"
                 and then Crop_Value ("width") = "64"
                 and then Crop_Value ("height") = "80",
                 "Crop bounds account for pan and zoom");
         Press_Escape;
         Check_Tool ("pencil");
         Activate ("fit");
         Canvas.Check_Resize;
         Drain_Events;
         Activate ("actual");
         Size (800, 600);
      end Check_Crop_Pan;

      procedure Check_Stylus_Input is
         use Interfaces.C.Strings;
         use type System.Address;
         Scroll : constant Gtk.Scrolled_Window.Gtk_Scrolled_Window :=
           Gtk.Scrolled_Window.Gtk_Scrolled_Window
             (Control ("coyote-canvas-viewport"));
         X : constant Gtk.Adjustment.Gtk_Adjustment := Scroll.Get_Hadjustment;
         Y : constant Gtk.Adjustment.Gtk_Adjustment := Scroll.Get_Vadjustment;
         Display : constant Gdk.Display.Gdk_Display := Area.Get_Display;
         Seat : constant Gdk.Seat.Gdk_Seat := Gdk.Seat.Gdk_Seat
           (Display.Get_Default_Seat);
         Mouse : constant Gdk.Device.Gdk_Device :=
           Gdk.Device.Gdk_Device (Seat.Get_Pointer);
         Focus : Gtk.Widget.Gtk_Widget;
         Pen : System.Address := System.Null_Address;
         Pad : System.Address := System.Null_Address;
         Tip_Eraser : System.Address := System.Null_Address;
         Saved_Axis : constant Gdk.Types.Gdk_Axis_Use := Mouse.Get_Axis_Use (0);

         function New_Device
           (Typ : Glib.GType; Count : Glib.Guint; Names, Values : System.Address)
            return System.Address
           with Import, Convention => C,
             External_Name => "g_object_new_with_properties";
         function Source_Type return Glib.GType
           with Import, Convention => C,
             External_Name => "gdk_input_source_get_type";
         procedure Unref_Device (Device : System.Address)
           with Import, Convention => C, External_Name => "g_object_unref";

         function Test_Device
           (Source : Glib.Gint; Name : String := "Canvas test pen";
            Vendor, Product : String := "")
           return System.Address
         is
            type Property_Names is array (1 .. 6) of chars_ptr;
            Names : Property_Names :=
              (New_String ("display"), New_String ("name"),
               New_String ("input-source"), New_String ("vendor-id"),
               New_String ("product-id"), New_String ("type"));
            Values : Glib.Values.GValue_Array (1 .. 6);
            Result : System.Address;
            function Device_Role_Type return Glib.GType
              with Import, Convention => C,
                External_Name => "gdk_device_type_get_type";
         begin
            --  Construct a separate device of the backend's concrete type.
            Glib.Values.Init (Values (1), Gdk.Display.Get_Type);
            Glib.Values.Set_Object (Values (1), Display);
            Glib.Values.Init_Set_String (Values (2), Name);
            Glib.Values.Init (Values (3), Source_Type);
            Glib.Values.Set_Enum (Values (3), Source);
            Glib.Values.Init_Set_String (Values (4), Vendor);
            Glib.Values.Init_Set_String (Values (5), Product);
            Glib.Values.Init
              (Values (6), Device_Role_Type);
            Glib.Values.Set_Enum
              (Values (6), Gdk.Device.Gdk_Device_Type'Pos
                 (Gdk.Device.Gdk_Device_Type_Slave));
            Result := New_Device
              (Glib.Object.Get_Type (Glib.Object.GObject (Mouse)),
               6, Names'Address, Values'Address);
            for Value of Values loop
               Glib.Values.Unset (Value);
            end loop;
            for Name of Names loop
               Free (Name);
            end loop;
            return Result;
         end Test_Device;

         procedure Send_Button
           (Kind : Gdk.Event.Gdk_Event_Type; Button : Glib.Guint;
            At_X, At_Y : Glib.Gdouble; Source : System.Address;
            Pressure : Glib.Gdouble := -1.0; Expected : Boolean := True)
         is
            function New_Event (Event_Kind : Gdk.Event.Gdk_Event_Type)
              return Gdk.Event.Gdk_Event
              with Import, Convention => C, External_Name => "gdk_event_new";
            procedure Set_Source
              (Event : Gdk.Event.Gdk_Event; Device : System.Address)
              with Import, Convention => C,
                External_Name => "gdk_event_set_source_device";
            Event : constant Gdk.Event.Gdk_Event := New_Event (Kind);
            Raw : Gdk.Event.Gdk_Event_Button
              with Import, Address => Gdk.Event.To_Address (Event);
            Axes : array (0 .. Mouse.Get_N_Axes - 1) of aliased Glib.Gdouble :=
              (0 => Pressure, others => 0.0);
            Handled : Boolean;
         begin
            Gdk.Window.Ref (Area.Get_Window);
            Raw := (The_Type => Kind, Window => Area.Get_Window,
                    Send_Event => 1, Time => 0, X => At_X, Y => At_Y,
                    Axes => null, State => 0, Button => Button,
                    Device => Mouse.Get_Object, X_Root => At_X, Y_Root => At_Y);
            Gdk.Device.Set_Device (Event, Mouse);
            Set_Source (Event, Source);
            if Pressure >= 0.0 then
               --  GDK reads the supplied axes using the event device's
               --  local axis mapping; the X server is not changed.
               Mouse.Set_Axis_Use (0, Gdk.Types.Axis_Pressure);
               Raw.Axes := Axes (0)'Unchecked_Access;
            end if;
            Handled := Area.Event (Event);
            Mouse.Set_Axis_Use (0, Saved_Axis);
            Raw.Axes := null;
            Gdk.Event.Free (Event);
            Assert (Handled = Expected, "Canvas input " & Kind'Image
                    & Button'Image & " handled=" & Handled'Image);
         exception
            when others =>
               Mouse.Set_Axis_Use (0, Saved_Axis);
               raise;
         end Send_Button;

         procedure Side_Button
           (Kind : Gdk.Event.Gdk_Event_Type; Button : Glib.Guint;
            At_X, At_Y : Glib.Gdouble; Use_Pen : Boolean := True)
         is
         begin
            Send_Button (Kind, Button, At_X, At_Y,
                         (if Use_Pen then Pen else Mouse.Get_Object),
                         Expected => Use_Pen);
         end Side_Button;

         procedure Send_Key
           (Kind : Gdk.Event.Gdk_Event_Type;
            Key : Gdk.Types.Gdk_Key_Type;
            Expected : Boolean := True)
         is
            Event : aliased Gdk.Event.Gdk_Event_Key :=
              (The_Type => Kind, Window => Canvas.Get_Window,
               Send_Event => 1, Time => 0, State => 0, Keyval => Key,
               Length => 0, String => Gtkada.Types.Null_Ptr,
               Hardware_Keycode => 0, Group => 0, Is_Modifier => 0);
         begin
            Assert (Canvas.Event (Gdk.Event.To_Event (Event'Access)) = Expected,
                    "Canvas handles the expected key event");
         end Send_Key;

         procedure Send_Stylus_Motion
           (At_X, At_Y, Root_X, Root_Y : Glib.Gdouble;
            Expected : Boolean := True)
         is
            function New_Event (Event_Kind : Gdk.Event.Gdk_Event_Type)
              return Gdk.Event.Gdk_Event
              with Import, Convention => C, External_Name => "gdk_event_new";
            procedure Set_Source
              (Event : Gdk.Event.Gdk_Event; Device : System.Address)
              with Import, Convention => C,
                External_Name => "gdk_event_set_source_device";
            Event : constant Gdk.Event.Gdk_Event :=
              New_Event (Gdk.Event.Motion_Notify);
            Raw : Gdk.Event.Gdk_Event_Motion
              with Import, Address => Gdk.Event.To_Address (Event);
         begin
            Gdk.Window.Ref (Area.Get_Window);
            Raw := (The_Type => Gdk.Event.Motion_Notify,
                    Window => Area.Get_Window, Send_Event => 1, Time => 0,
                    X => At_X, Y => At_Y, Axes => null,
                    State => Gdk.Types.Button1_Mask, Is_Hint => 0,
                    Device => Mouse.Get_Object, X_Root => Root_X,
                    Y_Root => Root_Y);
            Gdk.Device.Set_Device (Event, Mouse);
            Set_Source (Event, Pen);
            declare
               Handled : constant Boolean := Area.Event (Event);
            begin
               Gdk.Event.Free (Event);
               Assert (Handled = Expected, "Synthetic pen motion routing");
            end;
         end Send_Stylus_Motion;

         procedure Check_Stylus_Pan is
            Start_X, Start_Y : Glib.Gdouble;
            F8 : constant Gdk.Types.Gdk_Key_Type := Gdk.Types.Keysyms.GDK_F8;

            procedure Pad_Button (Kind : Gdk.Event.Gdk_Event_Type) is
            begin
               Send_Button (Kind, 8, 300.0, 320.0, Pad);
            end Pad_Button;

            procedure Check_Offset (Expected_X, Expected_Y : Glib.Gdouble;
                                    Why : String) is
            begin
               Assert (abs (X.Get_Value - Expected_X) < 1.0 and then
                         abs (Y.Get_Value - Expected_Y) < 1.0,
                       Why & ":" & X.Get_Value'Image & Y.Get_Value'Image);
            end Check_Offset;
         begin
            Activate ("actual");
            Tool_Button ("crop").Clicked;
            Pointer (Gdk.Event.Button_Press, 40.0, 50.0);
            Pointer (Gdk.Event.Button_Release, 100.0, 130.0);
            Activate ("zoom-in");
            Activate ("zoom-in");
            Canvas.Check_Resize;
            Drain_Events;
            X.Set_Value (100.0);
            Y.Set_Value (120.0);

            Side_Button (Gdk.Event.Button_Press, 8, 300.0, 320.0,
                         Use_Pen => False);
            Side_Button (Gdk.Event.Button_Release, 8, 300.0, 320.0,
                         Use_Pen => False);
            Pad_Button (Gdk.Event.Button_Press);
            Side_Button (Gdk.Event.Button_Press, 1, 300.0, 320.0);
            Send_Stylus_Motion (270.0, 280.0, 305.0, 315.0);
            Check_Offset (95.0, 125.0, "Pan follows root deltas on both axes");
            Side_Button (Gdk.Event.Button_Release, 1, 305.0, 315.0);

            --  Tip lift keeps the pad armed for another contact.
            Side_Button (Gdk.Event.Button_Press, 1, 300.0, 320.0);
            Send_Stylus_Motion (265.0, 275.0, 310.0, 325.0);
            Check_Offset (85.0, 120.0, "The same pad hold pans a second time");
            Pad_Button (Gdk.Event.Button_Release);
            Send_Stylus_Motion (240.0, 250.0, 330.0, 345.0);
            Check_Offset (85.0, 120.0, "Pad release stops pan before tip lift");
            Side_Button (Gdk.Event.Button_Release, 1, 330.0, 345.0);

            Send_Key (Gdk.Event.Key_Press, F8);
            Side_Button (Gdk.Event.Button_Press, 1, 300.0, 320.0);
            Send_Stylus_Motion (280.0, 290.0, 310.0, 330.0);
            Check_Offset (75.0, 110.0, "F8 works as a pad mapping fallback");
            Press_Escape;
            Send_Stylus_Motion (250.0, 260.0, 320.0, 350.0);
            Check_Offset (75.0, 110.0, "Escape stops pan before tip lift");
            Side_Button (Gdk.Event.Button_Release, 1, 320.0, 350.0);
            Send_Key (Gdk.Event.Key_Release, F8);

            Send_Key (Gdk.Event.Key_Press, F8);
            Side_Button (Gdk.Event.Button_Press, 1, 300.0, 320.0);
            Send_Key (Gdk.Event.Key_Release, F8);
            Send_Stylus_Motion (250.0, 260.0, 320.0, 350.0);
            Check_Offset (75.0, 110.0, "F8 release stops pan before tip lift");
            Side_Button (Gdk.Event.Button_Release, 1, 320.0, 350.0);

            Pad_Button (Gdk.Event.Button_Press);
            Side_Button (Gdk.Event.Button_Press, 1, 300.0, 320.0);
            declare
               Event : constant Gdk.Event.Gdk_Event :=
                 Gdk.Event.Gdk_Event_New (Gdk.Event.Focus_Change);
               Raw : Gdk.Event.Gdk_Event_Focus
                 with Import, Address => Gdk.Event.To_Address (Event);
               Handled : Boolean;
            begin
               Gdk.Window.Ref (Canvas.Get_Window);
               Raw := (Gdk.Event.Focus_Change, Canvas.Get_Window, 1, 0);
               Handled := Canvas.Event (Event);
               Gdk.Event.Free (Event);
               Assert (not Handled, "Focus loss still propagates to GTK");
            end;
            Send_Stylus_Motion
              (250.0, 260.0, 320.0, 350.0, Expected => False);
            Check_Offset (75.0, 110.0, "Focus loss clears the active pan");
            Send_Button (Gdk.Event.Button_Release, 1, 320.0, 350.0, Pen,
                         Expected => False);
            Pad_Button (Gdk.Event.Button_Release);

            Check_Tool ("crop");
            Assert (Gtk.GEntry.Gtk_Entry
                      (Control ("coyote-canvas-crop-width")).Get_Text = "60"
                    and then Gtk.GEntry.Gtk_Entry
                      (Control ("coyote-canvas-crop-height")).Get_Text = "80"
                    and then Control ("canvas-apply").Get_Sensitive,
                    "Pans leave the pending crop unchanged");
            Press_Escape;
            Check_Tool ("pencil");
            Assert (Control ("canvas-undo").Get_Sensitive
                    and then Get_Iter_From_String (Model, "0:0") = Null_Iter,
                    "Panning leaves the existing unsaved drawing in place");
            declare
               Markup : constant Gtk.Check_Menu_Item.Gtk_Check_Menu_Item :=
                 Gtk.Check_Menu_Item.Gtk_Check_Menu_Item
                   (Control ("canvas-markup"));
            begin
               Markup.Set_Active (False);
               Assert (not Tool_Button ("pencil").Get_Sensitive,
                       "Hidden markup disables editing, not panning");
               Pad_Button (Gdk.Event.Button_Press);
               Side_Button (Gdk.Event.Button_Press, 1, 300.0, 320.0);
               Send_Stylus_Motion (700.0, 740.0, 700.0, 740.0);
               Check_Offset (0.0, 0.0, "Pan stops at the near scroll bounds");
               Send_Stylus_Motion (10.0, 10.0, -2000.0, -2000.0);
               Check_Offset (X.Get_Upper - X.Get_Page_Size,
                             Y.Get_Upper - Y.Get_Page_Size,
                             "Pan stops at the far scroll bounds");
               Pad_Button (Gdk.Event.Button_Release);
               Side_Button (Gdk.Event.Button_Release, 1, 10.0, 10.0);
               Markup.Set_Active (True);
            end;
            Activate ("actual");
            Canvas.Check_Resize;
            Drain_Events;
            X.Set_Value (0.0);
            Y.Set_Value (0.0);
            Check_Pixel ((255, 255, 255), 48, 48);

            --  Without an armed pan, a new contact still edits normally,
            --  and holding F8 after tip-down must not take over that stroke.
            Start_X := X.Get_Value;
            Start_Y := Y.Get_Value;
            Send_Button (Gdk.Event.Button_Press, 1, 48.0, 48.0, Pen);
            Send_Key (Gdk.Event.Key_Press, F8);
            Send_Stylus_Motion (54.0, 48.0, 54.0, 48.0);
            Check_Offset (Start_X, Start_Y, "F8 cannot take over a stroke");
            Send_Key (Gdk.Event.Key_Release, F8);
            Send_Button (Gdk.Event.Button_Release, 1, 54.0, 48.0, Pen);
            Check_Pixel ((13, 13, 13), 50, 48);
            Activate ("undo");
            Check_Pixel ((255, 255, 255), 50, 48);
         end Check_Stylus_Pan;
      begin
         Pen := Test_Device (Gdk.Types.Gdk_Input_Source'Pos
                               (Gdk.Types.Source_Pen));
         --  GTK 3's table has GDK_SOURCE_TABLET_PAD at 8; the Ada enum
         --  predates that value. Match the connected Bluetooth Intuos IDs.
         Pad := Test_Device (8, "Wacom Intuos BT S Pad pad", "056a", "03c6");
         Assert (Pen /= System.Null_Address and then Pad /= System.Null_Address,
                 "Created test pen and pad sources");
         Check_Stylus_Pan;
         Focus := Canvas.Get_Focus;
         Activate ("zoom-in");
         Activate ("zoom-in");
         Canvas.Check_Resize;
         Drain_Events;
         X.Set_Value (100.0);
         Y.Set_Value (120.0);
         Side_Button (Gdk.Event.Button_Press, 2, 300.0, 320.0,
                      Use_Pen => False);
         Side_Button (Gdk.Event.Button_Press, 3, 300.0, 320.0,
                      Use_Pen => False);
         Side_Button (Gdk.Event.Button_Press, 2, -1.0, 320.0);
         Size (1250, 938);
         Side_Button (Gdk.Event.Button_Press, 2, 300.0, 320.0);
         Side_Button (Gdk.Event.Double_Button_Press, 2, 300.0, 320.0);
         Side_Button (Gdk.Event.Button_Release, 2, 300.0, 320.0);
         Canvas.Check_Resize;
         Drain_Events;
         Size (1563, 1172);
         Assert (abs (X.Get_Value - 175.0) < 1.0 and then
                 abs (Y.Get_Value - 200.0) < 1.0,
                 "Pen zoom-in preserves the panned anchor in one step");
         Side_Button (Gdk.Event.Button_Press, 3, 375.0, 400.0);
         Side_Button (Gdk.Event.Button_Release, 3, 300.0, 320.0);
         Canvas.Check_Resize;
         Drain_Events;
         Size (1250, 938);
         Assert (abs (X.Get_Value - 100.0) < 1.0 and then
                 abs (Y.Get_Value - 120.0) < 1.0 and then
                 Canvas.Get_Focus = Focus,
                 "Pen zoom-out preserves the anchor and keyboard focus");
         Check_Tool ("pencil");
         Activate ("actual");
         Canvas.Check_Resize;
         Drain_Events;
         Pointer (Gdk.Event.Button_Press, 30.0, 30.0);
         Side_Button (Gdk.Event.Button_Press, 2, 30.0, 30.0);
         Side_Button (Gdk.Event.Button_Release, 2, 30.0, 30.0);
         Size (800, 600);
         Assert (not Control ("canvas-fit").Get_Sensitive,
                 "Side buttons do not end an active stroke");
         Press_Escape;
         Activate ("crop");
         Pointer (Gdk.Event.Button_Press, 40.0, 50.0);
         Side_Button (Gdk.Event.Button_Press, 2, 40.0, 50.0);
         Side_Button (Gdk.Event.Button_Release, 2, 40.0, 50.0);
         Size (800, 600);
         Pointer (Gdk.Event.Button_Release, 100.0, 130.0);
         Side_Button (Gdk.Event.Button_Press, 2, 40.0, 50.0);
         Side_Button (Gdk.Event.Button_Release, 2, 40.0, 50.0);
         Canvas.Check_Resize;
         Drain_Events;
         Size (1000, 750);
         Check_Tool ("crop");
         Assert (Control ("canvas-apply").Get_Sensitive and then
                 Gtk.GEntry.Gtk_Entry
                   (Control ("coyote-canvas-crop-width")).Get_Text = "60" and then
                 Gtk.GEntry.Gtk_Entry
                   (Control ("coyote-canvas-crop-height")).Get_Text = "80",
                 "Pen zoom leaves the pending crop in source coordinates");
         Press_Escape;
         Activate ("actual");
         Size (800, 600);

         Pencil_Size.Set_Value (9.0);
         Send_Button (Gdk.Event.Button_Press, 1, 48.0, 48.0, Pen, 0.0);
         Check_Pixel ((255, 255, 255), 48, 48);
         Send_Button (Gdk.Event.Button_Release, 1, 48.0, 48.0, Pen);
         Send_Button (Gdk.Event.Button_Press, 1, 48.0, 48.0, Pen, 0.5);
         Check_Pixel ((134, 134, 134), 50, 48, Tolerance => 1);
         Send_Button (Gdk.Event.Button_Release, 1, 48.0, 48.0, Pen);
         Check_Pixel ((134, 134, 134), 51, 48, Tolerance => 1);
         Activate ("undo");
         Check_Pixel ((255, 255, 255), 51, 48);
         Send_Button (Gdk.Event.Button_Press, 1, 48.0, 48.0, Pen, 1.0);
         Check_Pixel ((13, 13, 13), 50, 48);
         Press_Escape;
         Send_Button (Gdk.Event.Button_Press, 1, 48.0, 48.0, Pen);
         Check_Pixel ((13, 13, 13), 50, 48);
         Press_Escape;
         Pencil_Size.Set_Value (3.0);

         Tip_Eraser := Test_Device (Gdk.Types.Gdk_Input_Source'Pos
                                      (Gdk.Types.Source_Eraser));
         Eraser_Size.Set_Value (40.0);
         Send_Button (Gdk.Event.Button_Press, 1, 47.0, 30.0, Tip_Eraser);
         Check_Pixel ((255, 255, 255));
         Send_Button (Gdk.Event.Button_Release, 1, 47.0, 30.0, Tip_Eraser);
         Check_Pixel ((255, 255, 255));
         Check_Tool ("pencil");
         Activate ("undo");
         Check_Pixel ((13, 13, 13));
         Eraser_Size.Set_Value (16.0);
         Unref_Device (Tip_Eraser);
         Unref_Device (Pen);
         Unref_Device (Pad);
      exception
         when others =>
            if Tip_Eraser /= System.Null_Address then
               Unref_Device (Tip_Eraser);
            end if;
            if Pad /= System.Null_Address then
               Unref_Device (Pad);
            end if;
            if Pen /= System.Null_Address then
               Unref_Device (Pen);
            end if;
            raise;
      end Check_Stylus_Input;
   begin
      if not T.Display_Available then
         return;
      end if;
      Coyote_App.Frontend.GUI.Create
        (Frontend, "Canvas workspace test", Pop_Under => True);
      Assert (Canvas_Window (Frontend) = null, "Canvas is lazy");
      Canvas_Item (Frontend).Activate;
      Canvas := Canvas_Window (Frontend);
      Assert (Canvas /= null and then Canvas.Get_Visible,
              "View > Canvas opens the workspace");
      Assert (Canvas.Get_Title = "coyote : Canvas" and not Canvas.Get_Modal,
              "Canvas is modeless and has the documented title");
      Tree := Gtk.Tree_View.Gtk_Tree_View (Control ("coyote-canvas-drawings"));
      Model := Tree.Get_Model;
      Area := Control ("coyote-canvas-drawing-area");
      Assert (Control ("coyote-canvas-toolbar").Get_Visible,
              "Canvas displays a tool strip");
      Check_Icon ("pencil", "Pencil");
      Check_Icon ("eraser", "Eraser");
      Check_Icon ("crop", "Crop");
      Check_Icon ("zoom-in", "Zoom In");
      Check_Icon ("zoom-out", "Zoom Out");
      Swatch := Gtk.Color_Button.Gtk_Color_Button
        (Control ("canvas-pencil-color"));
      Pencil_Size := Brush_Size ("pencil");
      Eraser_Size := Brush_Size ("eraser");
      Assert (Pencil_Size.Get_Value_As_Int = 3 and then
                Eraser_Size.Get_Value_As_Int = 16,
              "Pencil and Eraser have independent default sizes");
      Check_Brush_Controls (Enabled => False);
      Assert (not Swatch.Get_Sensitive and then not Swatch.Get_Use_Alpha
              and then Swatch.Get_Tooltip_Text = "Pencil color",
              "Opaque Pencil color is unavailable on an empty Canvas");
      Assert (not Tool_Button ("zoom-in").Get_Sensitive and then
                not Tool_Button ("zoom-out").Get_Sensitive,
              "Magnifiers are disabled without a drawing");
      Assert (not Control ("canvas-fit").Get_Sensitive,
              "Fit is disabled without a drawing");
      Check_Tool ("pencil", Enabled => False);
      Activate ("new");
      Drain_Events;
      Check_Tool ("pencil");
      Check_Brush_Controls (Enabled => True);
      Assert
        (Control ("coyote-canvas-toolbar").Child_Focus
           (Gtk.Enums.Dir_Tab_Forward) and then
         Canvas.Get_Focus = Gtk.Widget.Gtk_Widget (Tool_Button ("pencil")),
         "Tab enters the tool group at the selected tool");
      Assert (Tool_Button ("pencil").Child_Focus (Gtk.Enums.Dir_Right),
              "Right arrow navigates the tool group");
      Check_Tool ("eraser");
      Assert (Tool_Button ("eraser").Child_Focus (Gtk.Enums.Dir_Left),
              "Left arrow returns to Pencil");
      Check_Tool ("pencil");
      Assert (Control ("coyote-canvas-toolbar").Child_Focus
                (Gtk.Enums.Dir_Tab_Forward) and then
                Canvas.Get_Focus = Gtk.Widget.Gtk_Widget (Swatch),
              "Tab from the tool group reaches the color swatch");
      Assert (Swatch.Get_Sensitive, "Pencil color is available on a drawing");
      Assert (Control ("coyote-canvas-toolbar").Child_Focus
                (Gtk.Enums.Dir_Tab_Forward) and then
                Canvas.Get_Focus = Gtk.Widget.Gtk_Widget (Pencil_Size),
              "Tab from the color swatch reaches Pencil size");
      Assert (Control ("coyote-canvas-toolbar").Child_Focus
                (Gtk.Enums.Dir_Tab_Forward) and then
                Canvas.Get_Focus = Gtk.Widget.Gtk_Widget (Eraser_Size),
              "Tab from Pencil size reaches Eraser size");
      Choose_Pencil_Color (Swatch, (1.0, 0.0, 0.0, 1.0));
      Check_Tool ("pencil");
      Pencil_Size.Set_Value (9.0);
      Eraser_Size.Set_Value (24.0);
      Assert (Pencil_Size.Get_Value_As_Int = 9 and then
                Eraser_Size.Get_Value_As_Int = 24,
              "Pencil and Eraser size changes remain independent");
      Pencil_Size.Set_Value (3.0);
      Eraser_Size.Set_Value (16.0);
      Assert (not Control ("canvas-save").Get_Sensitive
              and then not Control ("canvas-undo").Get_Sensitive,
              "Choosing a color is not a drawing edit");
      Size (800, 600);
      Assert (Get_Iter_From_String (Model, "0") /= Null_Iter,
              "New creates an Original");
      Check_Pixel ((255, 255, 255));
      Pencil_Size.Set_Value (9.0);
      Pointer (Gdk.Event.Button_Press, 30.0, 30.0);
      Assert (not Control ("canvas-fit").Get_Sensitive and then
                not Tool_Button ("zoom-in").Get_Sensitive and then
                not Control ("canvas-zoom-out").Get_Sensitive,
              "No zoom control can interrupt an ink gesture");
      Assert (not Swatch.Get_Sensitive,
              "Pencil color cannot change during a stroke");
      Check_Brush_Controls (Enabled => False);
      Activate ("fit");
      Size (800, 600);
      Check_Pixel ((255, 0, 0), 32, 30);
      Choose_Pencil_Color (Swatch, (0.0, 0.0, 1.0, 1.0));
      Pointer (Gdk.Event.Button_Release, 30.0, 30.0);
      Check_Pixel ((255, 0, 0));
      Check_Brush_Controls (Enabled => True);
      Choose_Pencil_Color
        (Swatch, (13.0 / 255.0, 13.0 / 255.0, 13.0 / 255.0, 1.0));
      Check_Pixel ((255, 0, 0));
      Activate ("undo");
      Check_Pixel ((255, 255, 255));
      Activate ("redo");
      Check_Pixel ((255, 0, 0));
      Activate ("undo");
      Pencil_Size.Set_Value (9.0);
      Pointer (Gdk.Event.Button_Press, 30.0, 30.0);
      Assert (not Pencil_Size.Get_Sensitive and then
                Pencil_Size.Get_Value_As_Int = 9,
              "Active stroke retains its snapshotted Pencil width");
      Check_Pixel ((13, 13, 13), 32, 30);
      Pointer (Gdk.Event.Button_Release, 30.0, 30.0);
      Check_Pixel ((13, 13, 13), 33, 30);
      Activate ("undo");
      Check_Pixel ((255, 255, 255), 33, 30);
      Activate ("redo");
      Check_Pixel ((13, 13, 13), 33, 30);
      Activate ("undo");
      Pencil_Size.Set_Value (3.0);
      Pointer (Gdk.Event.Button_Press, 30.0, 30.0);
      Assert (not Pencil_Size.Get_Sensitive and then
                Pencil_Size.Get_Value_As_Int = 3,
              "Next Pencil stroke snapshots the updated width");
      Press_Escape;
      Assert (Pencil_Size.Get_Sensitive,
              "Canceling a stroke unlocks its brush-size control");
      Pointer (Gdk.Event.Button_Press, 30.0, 30.0);
      Pointer (Gdk.Event.Button_Release, 30.0, 30.0);
      Check_Pixel ((13, 13, 13));
      Gtk.Check_Menu_Item.Gtk_Check_Menu_Item
        (Control ("canvas-markup")).Set_Active (False);
      Check_Tool ("pencil", Enabled => False);
      Check_Pixel ((255, 255, 255));
      Gtk.Check_Menu_Item.Gtk_Check_Menu_Item
        (Control ("canvas-markup")).Set_Active (True);
      Check_Pixel ((13, 13, 13));
      Tool_Button ("eraser").Clicked;
      Check_Tool ("eraser");
      Assert (Gtk.Label.Get_Text (Gtk.Label.Gtk_Label
                (Control ("coyote-canvas-tool"))) = "Tool: Eraser",
              "eraser mode is indicated in text");
      Pointer (Gdk.Event.Button_Press, 15.0, 30.0);
      Assert (not Control ("canvas-attach-button").Get_Sensitive and then
                not Control ("canvas-attach").Get_Sensitive and then
                not Control ("canvas-save").Get_Sensitive,
              "Save and Attach stay unavailable during an erase gesture");
      Check_Brush_Controls (Enabled => False);
      Motion (30.0, 30.0);
      Check_Pixel ((255, 255, 255));
      Motion (40.0, 30.0);
      Check_Pixel ((255, 255, 255));
      Assert (Get_Iter_From_String (Model, "0:0") = Null_Iter,
              "Live erasure is not published as a revision");
      Pointer (Gdk.Event.Button_Release, 45.0, 30.0);
      Check_Pixel ((255, 255, 255));
      Check_Brush_Controls (Enabled => True);
      Activate ("undo");
      Check_Pixel ((13, 13, 13));
      Activate ("redo");
      Check_Pixel ((255, 255, 255));
      Activate ("undo");
      Activate ("pencil");
      Check_Tool ("pencil");
      Check_Pixel ((13, 13, 13));
      Check_Zoom_Clicks;
      Check_Crop_Pan;
      Check_Stylus_Input;
      Check_Pixel ((13, 13, 13));
      Check_Fit (Pan_First => True);
      Activate ("actual");
      Size (800, 600);
      Check_Pixel ((13, 13, 13));
      Activate ("save");
      Assert (Get_Iter_From_String (Model, "0:0") /= Null_Iter,
              "Pointer stroke saves as a child of Original");

      Activate ("eraser");
      Pointer (Gdk.Event.Button_Press, 15.0, 30.0);
      Motion (30.0, 30.0);
      Check_Pixel ((255, 255, 255));
      Press_Escape;
      Check_Pixel ((13, 13, 13));
      Assert (Get_Iter_From_String (Model, "0:0:0") = Null_Iter,
              "Canceled erasure restores ink without saving a revision");

      Activate ("eraser");
      Check_Tool ("eraser");
      Tool_Button ("crop").Clicked;
      Check_Tool ("crop");
      Pointer (Gdk.Event.Button_Press, 40.0, 50.0);
      Assert (not Control ("canvas-fit").Get_Sensitive and then
                not Tool_Button ("zoom-out").Get_Sensitive,
              "No zoom control can interrupt a crop drag");
      Press_Crop_Enter (Applied => False);
      Size (800, 600);
      Check_Brush_Controls (Enabled => False);
      Pointer (Gdk.Event.Button_Release, 100.0, 130.0);
      Tool_Button ("zoom-in").Clicked;
      Tap_Zoom (60.0, 70.0);
      Activate ("crop");
      Check_Tool ("crop");
      Assert (Control ("canvas-apply").Get_Sensitive and then
                not Control ("canvas-attach").Get_Sensitive,
              "Returning to Crop through Edit preserves its pending bounds");
      Check_Fit;
      Check_Tool ("crop");
      Assert (Control ("canvas-apply").Get_Sensitive,
              "Fit preserves the pending crop and Apply eligibility");
      Assert (Canvas.Get_Focus = Area, "Drawing retains crop focus");
      Press_Crop_Enter;
      Check_Tool ("eraser");
      Activate ("actual");
      Size (60, 80);
      Activate ("undo");
      Size (800, 600);
      Activate ("redo");
      Size (60, 80);
      Activate ("crop");
      Field ("x", "-3");
      Field ("y", "4");
      Field ("width", "16");
      Field ("height", "20");
      Assert (not Control ("canvas-apply").Get_Sensitive,
              "Negative origin disables Apply");
      Press_Crop_Enter (Applied => False);
      Size (60, 80);
      Field ("x", "3");
      Assert (Control ("canvas-apply").Get_Sensitive,
              "Valid fields enable Apply");
      Activate ("save");
      Size (60, 80);
      Tool_Button ("pencil").Clicked;
      Check_Tool ("pencil");
      Assert (not Control ("canvas-apply-button").Is_Visible,
              "Switching tools closes the pending crop controls");
      Size (60, 80);

      Activate ("eraser");
      Activate ("crop");
      Check_Tool ("crop");
      Assert (not Control ("canvas-apply").Get_Sensitive,
              "Crop starts with fresh bounds after switching tools");
      Pointer (Gdk.Event.Button_Press, 4.0, 7.0);
      Pointer (Gdk.Event.Button_Release, 19.0, 29.0);
      Press_Escape;
      Check_Tool ("eraser");
      Size (60, 80);
      Activate ("crop");
      Activate ("cancel");
      Check_Tool ("eraser");
      Size (60, 80);
      Activate ("save");
      Assert (Get_Iter_From_String (Model, "0:0:0") /= Null_Iter,
              "Only the applied crop was checkpointed");

      Activate ("crop");
      Field ("x", "3");
      Field ("y", "4");
      Field ("width", "16");
      Field ("height", "20");
      Assert (Canvas.Get_Focus = Control ("coyote-canvas-crop-x"),
              "Crop entry has keyboard focus");
      Press_Crop_Enter (Gdk.Types.Keysyms.GDK_KP_Enter);
      Size (16, 20);
      Activate ("crop");
      Tree.Get_Selection.Select_Iter (Get_Iter_From_String (Model, "0"));
      Check_Tool ("eraser");
      Assert (not Control ("canvas-apply-button").Is_Visible,
              "Selecting a revision cancels the previous pending crop");
      Gtk.Check_Menu_Item.Gtk_Check_Menu_Item
        (Control ("canvas-markup")).Set_Active (False);
      Check_Tool ("eraser", Enabled => False);
      Check_Brush_Controls (Enabled => False);
      Canvas.Set_Focus (null);
      Assert (Control ("coyote-canvas-toolbar").Child_Focus
                (Gtk.Enums.Dir_Tab_Forward) and then
                Canvas.Get_Focus = Gtk.Widget.Gtk_Widget
                  (Tool_Button ("zoom-in")) and then
                not Tool_Button ("zoom-in").Get_Active,
              "Tab reaches an enabled magnifier without selecting it");
      Tool_Button ("zoom-in").Clicked;
      Tap_Zoom (50.0, 75.0);
      Size (1000, 750);
      Gtk.Check_Menu_Item.Gtk_Check_Menu_Item
        (Control ("canvas-markup")).Set_Active (False);
      Tool_Button ("zoom-out").Clicked;
      Tap_Zoom (62.5, 93.75);
      Size (800, 600);
      Gtk.Check_Menu_Item.Gtk_Check_Menu_Item
        (Control ("canvas-markup")).Set_Active (True);
      Press_Escape;
      Check_Brush_Controls (Enabled => True);
      Check_Fit;
      Check_Tool ("eraser");
      Activate ("actual");
      Size (800, 600);
      Check_Pixel ((255, 255, 255));
      Activate ("pencil");
      Pointer (Gdk.Event.Button_Press, 30.0, 30.0);
      Press_Escape;
      Check_Pixel ((255, 255, 255));
      Assert (Get_Iter_From_String (Model, "0:0:0:0") = Null_Iter,
              "Browsing, zoom and canceled ink don't checkpoint a draft");
      Activate ("draft");
      Size (16, 20);
      Tree.Get_Selection.Unselect_All;
      Tree.Get_Selection.Select_Iter (Get_Iter_From_String (Model, "0"));
      Pointer (Gdk.Event.Button_Press, 30.0, 30.0);
      Pointer (Gdk.Event.Button_Release, 30.0, 30.0);
      Check_Pixel ((13, 13, 13));
      Assert (Get_Iter_From_String (Model, "0:0:0:0") /= Null_Iter and then
                Get_Iter_From_String (Model, "0:1") = Null_Iter,
              "Direct ink checkpoints only the previous dirty draft");
      Activate ("undo");
      Check_Pixel ((255, 255, 255));
      Activate ("redo");
      Check_Pixel ((13, 13, 13));
      Activate ("save");
      Activate ("save");
      Assert (Get_Iter_From_String (Model, "0:1") /= Null_Iter and then
                Get_Iter_From_String (Model, "0:1:0") = Null_Iter,
              "Save creates exactly one child of the selected Original");
      Tree.Get_Selection.Unselect_All;
      Tree.Get_Selection.Select_Iter (Get_Iter_From_String (Model, "0"));
      Check_Pixel ((255, 255, 255));
      Activate ("new");
      Assert (Get_Iter_From_String (Model, "1") /= Null_Iter,
              "New retains the first drawing and its revisions");
      Activate ("close");
      Assert (not Canvas.Get_Visible, "Close hides without losing the tree");
      Canvas_Item (Frontend).Activate;
      Assert (Canvas_Window (Frontend) = Canvas and then Canvas.Get_Visible,
              "Reopening reuses the workspace");
      Assert (Get_Iter_From_String (Model, "0:0:0") /= Null_Iter,
              "Close preserves the first drawing history");
      Tree.Get_Selection.Select_Iter (Get_Iter_From_String (Model, "0"));
      Size (800, 600);

      Reset_Agents_From_Task (Frontend);
      Drain_Events;
      Assert (not Canvas.Get_Visible and then Get_Iter_First (Model) = Null_Iter,
              "Session reset clears and hides the workspace");
      Check_Tool ("pencil", Enabled => False);
      Check_Brush_Controls (Enabled => False);
      Frontend.Request_Shutdown;
      Main_Window (Frontend).Destroy;
      Assert (Canvas_Window (Frontend) = null,
              "Destroying the conversation tears down its Canvas");
   exception
      when others =>
         if Main_Window (Frontend) /= null then
            Frontend.Request_Shutdown;
            Main_Window (Frontend).Destroy;
         end if;
         raise;
   end Test_Canvas_Workspace;

   function Canvas_Toplevel (Name : String) return Gtk.Window.Gtk_Window is
      use Gtk.Widget.Widget_List;
      use type Gtk.Widget.Widget_List.Glist;
      Windows : Glist := Gtk.Window.List_Toplevels;
      Cursor  : Glist := First (Windows);
      Result  : Gtk.Window.Gtk_Window := null;
   begin
      Scan : while Cursor /= Null_List loop
         if Get_Data (Cursor).Get_Name = Name then
            Result := Gtk.Window.Gtk_Window (Get_Data (Cursor));
            exit Scan;
         end if;
         Cursor := Next (Cursor);
      end loop Scan;
      Free (Windows);
      return Result;
   end Canvas_Toplevel;

   procedure Finish_Canvas_Jobs (Timeout : Natural := 3) is
      use Ada.Real_Time;
      Deadline : constant Time := Clock + Seconds (Integer (Timeout));
   begin
      Poll : loop
         Drain_Events;
         exit Poll when Coyote_GUI.Canvas_Import_Jobs.Pending_Count = 0;
         Assert (Clock < Deadline, "Canvas worker did not complete");
         delay 0.01;
      end loop Poll;
   end Finish_Canvas_Jobs;

   procedure Test_Canvas_Response_Image (T : in out Test) is
      use Ada.Real_Time;
      use Ada.Strings.Unbounded;
      use Coyote_App.Frontend.GUI.Testing;
      use Gtk.Tree_Model;
      use Gtk.Widget.Widget_List;
      use type Coyote_Canvas.Store.Result;
      use type Coyote_Canvas.Document.Rectangle;
      use type Gdk.Pixbuf.Gdk_Pixbuf;
      use type Glib.Error.GError;
      use type System.Address;
      use type Gdk.Gdk_Window;
      package Disk renames Coyote_Canvas.Store.Workspaces;
      package Rev renames Coyote_Canvas.Revisions;
      package Store renames Coyote_Canvas.Store;
      Pattern : String := "/tmp/coyote-response-image-XXXXXX" & ASCII.NUL;
      ID : constant String := "12345678-0123-4567-89ab-0123456789ab";
      Root, Path, Session_File : Unbounded_String;
      F : Coyote_App.Frontend.GUI.Instance;
      Canvas, Win : Gtk.Window.Gtk_Window;
      Picture, Actions, Failed : Gtk.Widget.Gtk_Widget;
      Popup : Gtk.Menu.Gtk_Menu;
      Menu_Item : Gtk.Menu_Item.Gtk_Menu_Item;
      Tree : Gtk.Tree_View.Gtk_Tree_View;
      Model : Gtk_Tree_Model;
      Saved : Rev.Workspace;
      Assets : Disk.Raster_Set;
      Status : Store.Result;
      function Make_Temp_Dir (Path : System.Address) return System.Address
        with Import, Convention => C, External_Name => "mkdtemp";

      procedure Write_Image (Color : Glib.Guint32) is
         Pixbuf : constant Gdk.Pixbuf.Gdk_Pixbuf :=
           Gdk.Pixbuf.Gdk_New (Has_Alpha => True, Width => 720, Height => 20);
         Error : Glib.Error.GError;
      begin
         Gdk.Pixbuf.Fill (Pixbuf, Color);
         Gdk.Pixbuf.Save (Pixbuf, To_String (Path), Gdk.Pixbuf.PNG, Error);
         Pixbuf.Unref;
         Assert (Error = null, "Write original response PNG");
      end Write_Image;

      procedure Wait_For_Import is
         Deadline : constant Time := Clock + Seconds (5);
      begin
         loop
            Drain_Events;
            exit when N_Children (Model) = 1;
            Assert (Clock < Deadline, "Response image was not adopted");
            delay 0.01;
         end loop;
      end Wait_For_Import;

      procedure Right_Click is
         Seat : constant Gdk.Seat.Gdk_Seat := Gdk.Seat.Gdk_Seat
           (Actions.Get_Display.Get_Default_Seat);
         Pointer : constant Gdk.Device.Gdk_Device := Seat.Get_Pointer;
         function New_Event (Kind : Gdk.Event.Gdk_Event_Type)
           return Gdk.Event.Gdk_Event
           with Import, Convention => C, External_Name => "gdk_event_new";
         Event : constant Gdk.Event.Gdk_Event := New_Event (Gdk.Event.Button_Press);
         Raw : Gdk.Event.Gdk_Event_Button
           with Import, Address => Gdk.Event.To_Address (Event);
         use Gdk.Window.Gdk_Window_List;
         Children : Gdk.Window.Gdk_Window_List.Glist :=
           Gdk.Window.Get_Children (Actions.Get_Window);
         Node : Gdk.Window.Gdk_Window_List.Glist := First (Children);
         Target : Gdk.Gdk_Window := null;
         X, Y : Glib.Gint;
      begin
         Find_Event_Window : while Node /= Gdk.Window.Gdk_Window_List.Null_List loop
            if Gdk.Window.Get_User_Data (Get_Data (Node)) =
              Glib.Object.GObject (Actions)
            then
               Target := Get_Data (Node);
               exit Find_Event_Window;
            end if;
            Node := Next (Node);
         end loop Find_Event_Window;
         Free (Children);
         Assert (Target /= null, "Image has a native input window");
         Gdk.Window.Get_Origin (Target, X, Y);
         Gdk.Window.Ref (Target);
         Raw := (The_Type => Gdk.Event.Button_Press,
                 Window => Target, Send_Event => 1, Time => 0,
                 X => 2.0, Y => 2.0,
                 X_Root => Glib.Gdouble (X) + 2.0,
                 Y_Root => Glib.Gdouble (Y) + 2.0,
                 Axes => null, State => 0, Button => 3,
                 Device => Pointer.Get_Object);
         Gdk.Device.Set_Device (Event, Pointer);
         Gtk.Main.Main_Do_Event (Event);
         Gdk.Event.Free (Event);
         Assert (Popup.Get_Mapped,
                 "GTK routes right click to the image context menu");
      end Right_Click;

      procedure Keyboard_Menu is
         Seat : constant Gdk.Seat.Gdk_Seat := Gdk.Seat.Gdk_Seat
           (Actions.Get_Display.Get_Default_Seat);
         function New_Event (Kind : Gdk.Event.Gdk_Event_Type)
           return Gdk.Event.Gdk_Event
           with Import, Convention => C, External_Name => "gdk_event_new";
         Event : constant Gdk.Event.Gdk_Event := New_Event (Gdk.Event.Key_Press);
         Raw : Gdk.Event.Gdk_Event_Key
           with Import, Address => Gdk.Event.To_Address (Event);
      begin
         Actions.Grab_Focus;
         Assert (Win.Get_Focus = Actions, "Image can take keyboard focus");
         Gdk.Window.Ref (Win.Get_Window);
         Raw := (The_Type => Gdk.Event.Key_Press, Window => Win.Get_Window,
                 Send_Event => 1, Time => 0, State => 0,
                 Keyval => Gdk.Types.Keysyms.GDK_Menu,
                 Length => 0, String => Gtkada.Types.Null_Ptr,
                 Hardware_Keycode => 0, Group => 0, Is_Modifier => 0);
         Gdk.Device.Set_Device (Event, Seat.Get_Keyboard);
         Gtk.Main.Main_Do_Event (Event);
         Gdk.Event.Free (Event);
         Assert (Popup.Get_Mapped, "Menu key opens the image context menu");
         Popup.Popdown;
      end Keyboard_Menu;
   begin
      if not T.Display_Available then
         return;
      end if;
      Assert (Make_Temp_Dir (Pattern'Address) /= System.Null_Address,
              "Create isolated session directory");
      Root := To_Unbounded_String (Pattern (1 .. Pattern'Last - 1));
      Path := Root & "/a picture.png";
      Session_File := Root & "/" & ID & ".jsonl";
      declare
         File : Ada.Text_IO.File_Type;
      begin
         Ada.Text_IO.Create (File, Ada.Text_IO.Out_File, To_String (Session_File));
         Ada.Text_IO.Close (File);
      end;
      Write_Image (16#2468ACFF#);
      F.Create ("Canvas response image test", Pop_Under => True);
      Win := Main_Window (F);
      Win.Show;
      F.Set_Session_Identity (ID, To_String (Root), To_String (Session_File));
      F.Set_Source_Directory (To_String (Root));
      F.Begin_Request ("Show a picture");
      F.Append_Text ("![Preview](a%20picture.png)");
      F.End_Text_Block;
      declare
         Deadline : constant Time := Clock + Seconds (5);
      begin
         loop
            Drain_Events;
            Picture := Find_Canvas_Widget
              (Gtk.Widget.Gtk_Widget (Win), "coyote-response-image");
            exit when Picture /= null and then Coyote_Image_Jobs.Pending_Count = 0;
            Assert (Clock < Deadline, "Inline image did not load");
            delay 0.01;
         end loop;
      end;
      declare
         Preview : constant Gdk.Pixbuf.Gdk_Pixbuf :=
           Gtk.Image.Get (Gtk.Image.Gtk_Image (Picture));
      begin
         Assert (Preview /= null and then Gdk.Pixbuf.Get_Width (Preview) < 720,
                 "Inline thumbnail is smaller than the source");
      end;
      Actions := Picture.Get_Parent;
      Assert (Actions.Get_Name = "coyote-response-image-actions"
              and then Actions.Get_Can_Focus,
              "Loaded image has keyboard-accessible actions");
      Popup := Gtk.Menu.Gtk_Menu
        (Get_Data (First (Gtk.Menu.Get_For_Attach_Widget (Actions))));
      Menu_Item := Gtk.Menu_Item.Gtk_Menu_Item (Find_Canvas_Widget
        (Gtk.Widget.Gtk_Widget (Popup), "response-image-add-to-canvas"));
      Keyboard_Menu;
      Right_Click;
      Menu_Item.Activate;
      Popup.Popdown;
      Canvas := Canvas_Window (F);
      Assert (Canvas /= null and then Canvas.Get_Visible, "Import opens Canvas");
      Tree := Gtk.Tree_View.Gtk_Tree_View (Find_Canvas_Widget
        (Gtk.Widget.Gtk_Widget (Canvas), "coyote-canvas-drawings"));
      Model := Tree.Get_Model;
      Wait_For_Import;
      Disk.Load (To_String (Root), ID, Saved, Assets, Status);
      Assert (Status = Store.Ok and then Rev.Count (Saved) = 1
              and then Rev.Extent (Saved, 1) = (0, 0, 720, 20)
              and then Rev.Original_Label (Saved, 1) = "Response Image 1",
              "Canvas publishes a native-size Original");
      Assert (Length (Assets (1)) = 720 * 20 * 4 and then
              Slice (Assets (1), 1, 4) = Character'Val (16#24#) & Character'Val (16#68#) &
                Character'Val (16#AC#) & Character'Val (255),
              "Saved Original keeps the exact source pixel");
      Assert (Tree.Get_Selection.Count_Selected_Rows = 0
              and then Attachment_Count (F) = 0,
              "Import neither selects nor attaches the result");
      Write_Image (16#CCAAEEFF#);
      Menu_Item.Activate;
      Finish_Canvas_Jobs;
      Failed := Gtk.Widget.Gtk_Widget
        (Canvas_Toplevel ("coyote-canvas-import-error"));
      Assert (Failed /= null and then N_Children (Model) = 1,
              "Replaced source is rejected with feedback");
      Gtk.Dialog.Gtk_Dialog (Failed).Response (Gtk.Dialog.Gtk_Response_Close);
      Ada.Directories.Delete_File (To_String (Path));
      Menu_Item.Activate;
      Finish_Canvas_Jobs;
      Assert (Canvas_Toplevel ("coyote-canvas-import-error") /= null
              and then N_Children (Model) = 1,
              "Deleted source is rejected without replacing the stored image");
      Gtk.Dialog.Gtk_Dialog
        (Canvas_Toplevel ("coyote-canvas-import-error")).Response
          (Gtk.Dialog.Gtk_Response_Close);
      Write_Image (16#2468ACFF#);
      Menu_Item.Activate;
      Reset_Agents_From_Task (F);
      F.Set_Session_Identity ("12345678-0123-4567-89ab-0123456789ac");
      Finish_Canvas_Jobs;
      Assert (N_Children (Model) = 0
              and then Find_Canvas_Widget
                (Gtk.Widget.Gtk_Widget (Win), "coyote-response-image") = null,
              "Reset removes the image menu and cancels pending adoption");
      Ada.Directories.Delete_File (To_String (Path));
      F.Request_Shutdown;
      Win.Destroy;
      Disk.Load (To_String (Root), ID, Saved, Assets, Status);
      Assert (Status = Store.Ok and then Rev.Count (Saved) = 1
              and then Length (Assets (1)) = 720 * 20 * 4,
              "Original remains readable without the source file");
      Ada.Directories.Delete_Tree (To_String (Root));
   exception
      when others =>
         if Main_Window (F) /= null then
            F.Request_Shutdown;
            Main_Window (F).Destroy;
         end if;
         if Length (Root) > 0 then
            Ada.Directories.Delete_Tree (To_String (Root));
         end if;
         raise;
   end Test_Canvas_Response_Image;

   procedure Test_Canvas_Response_Import (T : in out Test) is
      use type Gtk.Scrolled_Window.Gtk_Scrolled_Window;
      use type Glib.Error.GError;
      use type Gtk.Button.Gtk_Button;
      use Ada.Real_Time;
      use Ada.Strings.Unbounded;
      use Coyote_App.Frontend.GUI.Testing;
      use Gtk.Tree_Model;
      use type Coyote_Canvas.Store.Result;
      use type Coyote_Canvas.Document.Rectangle;
      use type Coyote_Canvas.Tiles.Result;
      use type Coyote_Canvas.Tiles.Byte;
      use type Interfaces.C.int;
      use type Interfaces.Unsigned_32;
      use type System.Address;
      package Disk renames Coyote_Canvas.Store.Workspaces;
      package Rev renames Coyote_Canvas.Revisions;
      package Tiles renames Coyote_Canvas.Tiles;
      Pattern : String := "/tmp/coyote-response-canvas-XXXXXX" & ASCII.NUL;
      ID : constant String := "22345678-0123-4567-89ab-0123456789ab";
      Root, Session_File : Unbounded_String;
      Old_Home : constant String := Ada.Environment_Variables.Value ("HOME", "");
      F : Coyote_App.Frontend.GUI.Instance;
      Win, Canvas : Gtk.Window.Gtk_Window;
      Button : Gtk.Button.Gtk_Button;
      Selected_Text : Gtk.Text_Buffer.Gtk_Text_Buffer;
      Tree : Gtk.Tree_View.Gtk_Tree_View;
      Model : Gtk_Tree_Model;
      Saved : Rev.Workspace;
      Assets : Disk.Raster_Set;
      Tile_Info : Disk.Tile_Set;
      Status : Coyote_Canvas.Store.Result;
      function Make_Temp_Dir (Path : System.Address) return System.Address
        with Import, Convention => C, External_Name => "mkdtemp";

      procedure Restore_Home is
      begin
         if Old_Home = "" then
            Ada.Environment_Variables.Clear ("HOME");
         else
            Ada.Environment_Variables.Set ("HOME", Old_Home);
         end if;
      end Restore_Home;

      function Tall_Text return String is
         Text : Unbounded_String := To_Unbounded_String ("```" & ASCII.LF);
      begin
         for Line in 1 .. 700 loop
            Append (Text, "A" & ASCII.LF);
         end loop;
         return To_String (Text) & "```";
      end Tall_Text;

      function Wide_Table return String is
         Text : Unbounded_String := To_Unbounded_String (ASCII.LF & ASCII.LF);
      begin
         for Row in 1 .. 3 loop
            Append (Text, "|");
            for Column in 1 .. 16 loop
               Append
                 (Text,
                  (if Row = 1 then " column " & Column'Image
                   elsif Row = 2 then " --- "
                   elsif Column = 16 then " RIGHTEDGE "
                   else " column-content " & Column'Image) & "|");
            end loop;
            Append (Text, ASCII.LF);
         end loop;
         return To_String (Text);
      end Wide_Table;

      Wide_Scroll : Gtk.Scrolled_Window.Gtk_Scrolled_Window;
      Wide_Horizontal : Gtk.Adjustment.Gtk_Adjustment;
      Wide_Pan : Glib.Gdouble;
      Wide_Edge_Found : Boolean := False;

      procedure Wait_For_Image is
         Deadline : constant Time := Clock + Seconds (5);
      begin
         loop
            Drain_Events;
            exit when Find_Canvas_Widget
              (Gtk.Widget.Gtk_Widget (Win), "coyote-response-image") /= null
              and then Coyote_Image_Jobs.Pending_Count = 0;
            Assert (Clock < Deadline, "Tail inline image did not load");
            delay 0.01;
         end loop;
      end Wait_For_Image;

      procedure Wait_For_Import is
         Deadline : constant Time := Clock + Seconds (10);
      begin
         loop
            Drain_Events;
            exit when N_Children (Model) = 1
              and then Coyote_GUI.Canvas_Import_Jobs.Pending_Count = 0;
            Assert (Clock < Deadline, "Whole-response import did not publish");
            delay 0.01;
         end loop;
      end Wait_For_Import;
   begin
      if not T.Display_Available then
         return;
      end if;
      Assert (Make_Temp_Dir (Pattern'Address) /= System.Null_Address,
              "Create isolated response session directory");
      Root := To_Unbounded_String (Pattern (1 .. Pattern'Last - 1));
      Session_File := Root & "/" & ID & ".jsonl";
      declare
         File : Ada.Text_IO.File_Type;
      begin
         Ada.Text_IO.Create (File, Ada.Text_IO.Out_File,
                             To_String (Session_File));
         Ada.Text_IO.Close (File);
      end;
      declare
         Image : constant Gdk.Pixbuf.Gdk_Pixbuf :=
           Gdk.Pixbuf.Gdk_New
             (Has_Alpha => True, Width => 32, Height => 24);
         Error : Glib.Error.GError;
      begin
         Gdk.Pixbuf.Fill (Image, 16#19B7D3FF#);
         Gdk.Pixbuf.Save
           (Image, To_String (Root) & "/tail.png", Gdk.Pixbuf.PNG, Error);
         Image.Unref;
         Assert (Error = null, "Write tail image fixture");
         if Error /= null then
            Glib.Error.Error_Free (Error);
         end if;
      end;
      declare
         Image : constant Gdk.Pixbuf.Gdk_Pixbuf :=
           Gdk.Pixbuf.Gdk_New (Has_Alpha => True, Width => 16, Height => 16);
         Error : Glib.Error.GError;
      begin
         Gdk.Pixbuf.Fill (Image, 16#F3872AFF#);
         Gdk.Pixbuf.Save
           (Image, To_String (Root) & "/other.png", Gdk.Pixbuf.PNG, Error);
         Image.Unref;
         Assert (Error = null, "Write unrelated response image");
      end;
      F.Create ("Canvas whole response test", Pop_Under => True);
      Win := Main_Window (F);
      Win.Show;
      Win.Resize (760, 600);
      F.Set_Session_Identity (ID, To_String (Root), To_String (Session_File));
      F.Set_Source_Directory (To_String (Root));
      F.Begin_Request ("Render a multi-block response");
      F.Append_Text (Tall_Text);
      F.End_Text_Block;
      F.Append_Text (Wide_Table);
      F.End_Text_Block;
      Drain_Events;
      Wide_Scroll := Gtk.Scrolled_Window.Gtk_Scrolled_Window
        (Find_Canvas_Widget
           (Gtk.Widget.Gtk_Widget (Win), "coyote-response-table-scroll"));
      Assert (Wide_Scroll /= null, "Wide response table has its local scroller");
      Wide_Horizontal := Wide_Scroll.Get_Hadjustment;
      declare
         Deadline : constant Time := Clock + Seconds (2);
      begin
         loop
            Drain_Events;
            exit when Win.Get_Allocated_Width = 760
              and then Wide_Horizontal.Get_Page_Size > 1.0
              and then Wide_Horizontal.Get_Upper >
                Wide_Horizontal.Get_Page_Size + 1.0;
            Assert
              (Clock < Deadline, "Table overflow at 760 px; window"
               & Win.Get_Allocated_Width'Image & "; adjustment upper"
               & Wide_Horizontal.Get_Upper'Image & "; page"
               & Wide_Horizontal.Get_Page_Size'Image);
            delay 0.01;
         end loop;
      end;
      Wide_Pan :=
        (Wide_Horizontal.Get_Upper - Wide_Horizontal.Get_Page_Size) / 2.0;
      Wide_Horizontal.Set_Value (Wide_Pan);
      Assert (Find_Canvas_Widget
        (Gtk.Widget.Gtk_Widget (Win), "coyote-response-add-to-canvas") = null,
        "An individual text block is not a completed response");
      Selected_Text := Gtk.Text_View.Gtk_Text_View (Find_Canvas_Widget
        (Gtk.Widget.Gtk_Widget (Win), "coyote-response-stream")).Get_Buffer;
      declare
         First, Last : Gtk.Text_Iter.Gtk_Text_Iter;
      begin
         Selected_Text.Get_Start_Iter (First);
         Selected_Text.Get_Iter_At_Offset (Last, 30);
         Selected_Text.Select_Range (Last, First);
      end;
      F.Append_Text ("Tail block before the fixture image.");
      F.Append_Text (ASCII.LF & ASCII.LF & "![tail](tail.png)");
      F.End_Text_Block;
      F.End_Response;
      Drain_Events;
      Wait_For_Image;
      Button := Gtk.Button.Gtk_Button (Find_Canvas_Widget
        (Gtk.Widget.Gtk_Widget (Win), "coyote-response-add-to-canvas"));
      Assert (Button /= null, "Assistant response exposes Add to Canvas");
      F.Append_Text ("This response must not be imported." & ASCII.LF &
                     ASCII.LF & "![other](other.png)");
      F.End_Text_Block;
      F.End_Response;

      Wait_For_Image;
      Assert
        (Wide_Horizontal.Get_Upper > Wide_Horizontal.Get_Page_Size + 1.0
         and then Wide_Pan > 0.0
         and then Wide_Horizontal.Get_Value = Wide_Pan,
         "Capture is requested while the table is scrolled horizontally");
      Button.Clicked;
      declare
         Deadline : constant Time := Clock + Seconds (5);
      begin
         loop
            Drain_Events;
            Canvas := Canvas_Window (F);
            exit when Canvas /= null and then Canvas.Get_Visible;
            Assert (Clock < Deadline, "Response button opens Canvas import");
            delay 0.01;
         end loop;
      end;
      Tree := Gtk.Tree_View.Gtk_Tree_View (Find_Canvas_Widget
        (Gtk.Widget.Gtk_Widget (Canvas), "coyote-canvas-drawings"));
      Model := Tree.Get_Model;
      Wait_For_Import;
      Disk.Load (To_String (Root), ID, Saved, Assets, Tile_Info, Status);
      Assert (Status = Coyote_Canvas.Store.Ok
              and then Rev.Count (Saved) = 1
              and then Rev.Extent (Saved, 1).Right > 0
              and then Rev.Extent (Saved, 1).Bottom > 8_192
              and then Rev.Original_Label (Saved, 1) = "Assistant Response 1",
              "Saved response is one tiled Original with full extent");
      Assert
        (Rev.Extent (Saved, 1).Right >
           Natural (Wide_Scroll.Get_Allocated_Width),
         "Captured width includes columns scrolled out of the table viewport");
      Assert (Wide_Horizontal.Get_Value = Wide_Pan,
              "Capture does not move the table scrollbar");
      Assert (Tile_Info.References (1) /=
                Coyote_Canvas.Revisions.Recovery.NO_ASSET
              and then Length (Assets (1)) = 0,
              "Tall response is saved in tiled, not flat, storage");
      declare
         FD : Interfaces.C.int;
         Tile_Status : Coyote_Canvas.Store.Result;
         Tile_Result : Tiles.Result;
         Dimensions : Tiles.Dimensions;
         Buffer : Tiles.Tile_Buffer (1 .. Tiles.Tile_Side * Tiles.Tile_Side * 4);
         Tile_Extent : Tiles.Dimensions;
         Found : Boolean := False;
      begin
         Coyote_Canvas.Store.Open_Validated_Tile
           (To_String (Tile_Info.Parent), To_String (Tile_Info.UUID),
            Tile_Info.References (1), FD, Tile_Status);
         Assert (Tile_Status = Coyote_Canvas.Store.Ok,
                 "Open persisted response tile");
         Tiles.Inspect (FD, Tile_Result, Dimensions);
         Assert (Tile_Result = Tiles.Success
                 and then Dimensions.Width > 0
                 and then Dimensions.Height > 8_192
                 and then Dimensions.Width = Interfaces.Unsigned_32
                   (Rev.Extent (Saved, 1).Right),
                 "Tile metadata retains complete response dimensions");
         for Tile_Y in 0 .. (Dimensions.Height - 1) / Tiles.Tile_Side loop
            for Tile_X in 0 .. (Dimensions.Width - 1) / Tiles.Tile_Side loop
               Tiles.Read_Tile
                 (FD, Tile_X, Tile_Y, Buffer, Tile_Result, Tile_Extent);
               Assert (Tile_Result = Tiles.Success,
                       "Read a response tile for fixture pixel inspection");
               for Index in 1 .. Natural
                 (Tile_Extent.Width * Tile_Extent.Height)
               loop
                  declare
                     Offset : constant Natural := (Index - 1) * 4;
                  begin
                     if Buffer (Offset + 1) = 16#19#
                       and then Buffer (Offset + 2) = 16#B7#
                       and then Buffer (Offset + 3) = 16#D3#
                     then
                        Found := True;
                     end if;
                     if Tile_X * Tiles.Tile_Side
                       + Interfaces.Unsigned_32
                           ((Index - 1) mod Natural (Tile_Extent.Width))
                       + 80 >= Dimensions.Width
                       and then Buffer (Offset + 1) < 220
                       and then Buffer (Offset + 2) < 220
                       and then Buffer (Offset + 3) < 220
                     then
                        Wide_Edge_Found := True;
                     end if;
                     if Buffer (Offset + 1) = 16#F3#
                       and then Buffer (Offset + 2) = 16#87#
                       and then Buffer (Offset + 3) = 16#2A#
                     then
                        Assert (False, "Next response leaked into capture");
                     end if;
                  end;
               end loop;
            end loop;
         end loop;
         Coyote_Canvas.Store.Close_Tile (FD);
         Assert (Found, "Saved response contains its inline-image pixels");
         Assert
           (Wide_Edge_Found,
            "Captured rightmost table columns contain rendered glyph pixels");
      end;
      Assert (N_Children (Model) = 1
              and then Tree.Get_Selection.Count_Selected_Rows = 0
              and then Attachment_Count (F) = 0,
              "Import adds only one root without selection or attachments");
      Assert (Selected_Text.Get_Has_Selection,
              "Capture leaves the existing conversation selection intact");
      Button.Clicked;
      Reset_Agents_From_Task (F);
      F.Set_Session_Identity ("22345678-0123-4567-89ab-0123456789ac");
      Finish_Canvas_Jobs;
      Assert (N_Children (Model) = 0 and then not Canvas.Get_Visible,
              "Session reset cancels queued capture and hides Canvas");
      Ada.Directories.Delete_File (To_String (Root) & "/tail.png");
      Disk.Load (To_String (Root), ID, Saved, Assets, Tile_Info, Status);
      Assert (Status = Coyote_Canvas.Store.Ok and then Rev.Count (Saved) = 1,
              "Captured Original survives deletion of its inline source");
      F.Begin_Request ("Memory-only capture");
      F.Append_Text ("A short **rendered** reply.");
      F.End_Response;
      Drain_Events;
      Button := Gtk.Button.Gtk_Button (Find_Canvas_Widget
        (Gtk.Widget.Gtk_Widget (Win), "coyote-response-add-to-canvas"));
      Assert (Button /= null, "Memory-only response has the capture action");
      Button.Clicked;
      Wait_For_Import;
      Assert (Canvas.Get_Visible and then Attachment_Count (F) = 0,
              "Short response imports into a memory-only Canvas");
      Reset_Agents_From_Task (F);
      declare
         Home : constant String := To_String (Root);
         Slug : constant String := "capture-replay";
         Replay_ID : constant String :=
           Session_Fixture.Create_Native_Session (Home, Slug, "");
         File : constant String :=
           Session_Fixture.Session_File_Path (Home, Slug, Replay_ID);
         Dir : constant String := Ada.Directories.Containing_Directory (File);
         State : Coyote_App.App_State;
      begin
         Session_Fixture.Append_User_Message (Home, Slug, Replay_ID, "Replay");
         Session_Fixture.Append_Assistant_Text
           (Home, Slug, Replay_ID, "**First**", Second_Text => Tall_Text);
         Ada.Environment_Variables.Set ("HOME", Home);
         Coyote_App.History.Render_Session_History (Replay_ID, F, State);
         Restore_Home;
         F.Set_Session_Identity (Replay_ID, Dir, File);
         Drain_Events;
         Button := Gtk.Button.Gtk_Button (Find_Canvas_Widget
           (Gtk.Widget.Gtk_Widget (Win), "coyote-response-add-to-canvas"));
         Assert (Button /= null, "Replayed response has the capture action");
         Button.Clicked;
         Wait_For_Import;
         Disk.Load (Dir, Replay_ID, Saved, Assets, Tile_Info, Status);
         Assert (Status = Coyote_Canvas.Store.Ok and then Rev.Count (Saved) = 1
                 and then Rev.Extent (Saved, 1).Bottom > 8_192,
                 "Replay groups both text blocks into its first capture action");
      end;
      F.Request_Shutdown;
      Win.Destroy;
      Ada.Directories.Delete_Tree (To_String (Root));
   exception
      when others =>
         Restore_Home;
         if Main_Window (F) /= null then
            F.Request_Shutdown;
            Main_Window (F).Destroy;
         end if;
         if Length (Root) > 0 then
            Ada.Directories.Delete_Tree (To_String (Root));
         end if;
         raise;
   end Test_Canvas_Response_Import;

   procedure Test_Tool_Details_Across_Requests (T : in out Test) is
      use Ada.Strings.Fixed;
      use Coyote_App.Frontend;
      use Coyote_App.Frontend.GUI.Testing;
      PNG : constant String :=
        "iVBORw0KGgoAAAANSUhEUgAAAYAAAAANCAYAAACgnrkNAAAAbUlEQVR4nO3O"
        & "sQ3AQBAEoeu/6XcZs5IJyLl39+CvBgrQ6QfQGShApx9AZ6AAnX4AnYEC"
        & "dPoBdAYK0OkH0BkoQKcfQGegAJ1+AJ2BAnT6AXQGCtDpB9AZKECnH0Bn"
        & "oACdfgCdgQJ0+gF0BgqQ+QA8zNs794TAkQAAAABJRU5ErkJggg==";
      F         : Coyote_App.Frontend.GUI.Instance;
      Win       : Gtk.Window.Gtk_Window;
      Details   : Gtk.Widget.Gtk_Widget;
      Inspector : Gtk.Window.Gtk_Window;
      Preview   : Gtk.Widget.Gtk_Widget;

      function Control (Name : String) return Gtk.Widget.Gtk_Widget is
        (Find_Canvas_Widget (Gtk.Widget.Gtk_Widget (Inspector), Name));

      function Label_Text (Name : String) return String is
        (Gtk.Label.Gtk_Label (Control (Name)).Get_Text);

      procedure Open_Details is
      begin
         Details := Find_Canvas_Widget
           (Gtk.Widget.Gtk_Widget (Win), "coyote-tool-details");
         Assert (Details /= null, "Earlier card still offers View Details");
         Gtk.Button.Gtk_Button (Details).Clicked;
         Inspector := Canvas_Toplevel ("tool-detail-window");
         Assert (Inspector /= null, "View Details opens the inspector");
      end Open_Details;

      procedure Check_Image_Details is
         Args        : Gtk.Text_Buffer.Gtk_Text_Buffer;
         First, Last : Gtk.Text_Iter.Gtk_Text_Iter;
      begin
         Assert (Label_Text ("tool-detail-Tool") = "shell",
                 "Inspector identifies the earlier shell call");
         Assert (Index (Label_Text ("tool-detail-Status"), "success") > 0,
                 "Inspector shows the tool completed successfully");
         Assert (Label_Text ("tool-detail-Position") = "Turn  24, call  2",
                 "Inspector preserves the original call position");
         Args := Gtk.Text_View.Gtk_Text_View
           (Control ("tool-detail-arguments")).Get_Buffer;
         Args.Get_Bounds (First, Last);
         Assert (Index (Args.Get_Text (First, Last), "cat fixture.png") > 0,
                 "Inspector shows the original command argument");
         Preview := Control ("tool-detail-result-image");
         Assert (Preview /= null,
                 "Inspector renders the completed PNG result");
      end Check_Image_Details;
   begin
      if not T.Display_Available then
         return;
      end if;
      F.Create ("Tool details history test", Pop_Under => True);
      Win := Main_Window (F);
      F.Begin_Request ("Show the image");
      F.Begin_Tool
        (Name => "shell", Args_Json => "{""command"":""cat fixture.png""}",
         Session_Id => "tool-details-test", Tool_Id => "reused-id",
         Turn_Index => 24, Call_In_Turn => 2);
      F.End_Tool ("reused-id", Success, PNG, "image/png");
      F.Complete_Request (Completed);
      F.Begin_Request ("Follow up");
      Drain_Events;
      Open_Details;
      Check_Image_Details;
      Inspector.Destroy;

      F.Begin_Tool ("read", "{}", "tool-details-test", "reused-id");
      F.End_Tool ("reused-id", Success, "new result");
      Drain_Events;
      Assert
        (Ada.Strings.Unbounded.To_String
           (Tool_Detail (F, "reused-id").Result_Text) = "new result",
         "Completion by reused ID updates the current request only");
      Open_Details;
      Check_Image_Details;
      Inspector.Destroy;

      F.Request_Shutdown;
      Win.Destroy;
   exception
      when others =>
         if Win /= null then
            F.Request_Shutdown;
            Win.Destroy;
         end if;
         raise;
   end Test_Tool_Details_Across_Requests;

   procedure Test_Canvas_Tool_Image (T : in out Test) is
      use Ada.Real_Time;
      use Ada.Strings.Unbounded;
      use Coyote_App.Frontend.GUI.Testing;
      use Gtk.Tree_Model;
      use type Coyote_Canvas.Store.Result;
      use type Coyote_Canvas.Document.Rectangle;
      use type System.Address;
      package Disk renames Coyote_Canvas.Store.Workspaces;
      package Rev renames Coyote_Canvas.Revisions;

      --  384 x 13: red on the left, blue on the right. Wider than the
      --  conversation thumbnail, so that preview cannot pass this test.
      PNG : constant String :=
        "iVBORw0KGgoAAAANSUhEUgAAAYAAAAANCAYAAACgnrkNAAAAbUlEQVR4nO3O"
        & "sQ3AQBAEoeu/6XcZs5IJyLl39+CvBgrQ6QfQGShApx9AZ6AAnX4AnYEC"
        & "dPoBdAYK0OkH0BkoQKcfQGegAJ1+AJ2BAnT6AXQGCtDpB9AZKECnH0Bn"
        & "oACdfgCdgQJ0+gF0BgqQ+QA8zNs794TAkQAAAABJRU5ErkJggg==";
      JPEG : constant String :=
        "/9j/4AAQSkZJRgABAQAAAAAAAAD/2wBDAAIBAQEBAQIBAQECAgICAgQDAgIC"
        & "AgUEBAMEBgUGBgYFBgYGBwkIBgcJBwYGCAsICQoKCgoKBggLDAsKDAkKCgr/"
        & "2wBDAQICAgICAgUDAwUKBwYHCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoK"
        & "CgoKCgoKCgoKCgoKCgoKCgoKCgoKCgr/wAARCAAHAAsDAREAAhEBAxEB/8QA"
        & "FQABAQAAAAAAAAAAAAAAAAAAAAj/xAAUEAEAAAAAAAAAAAAAAAAAAAAA/8QA"
        & "FgEBAQEAAAAAAAAAAAAAAAAAAAgJ/8QAFBEBAAAAAAAAAAAAAAAAAAAAAP/a"
        & "AAwDAQACEQMRAD8Ai9KbfwB//9k=";
      Slug : constant String := "--tmp--";
      Had_Home : constant Boolean := Ada.Environment_Variables.Exists ("HOME");
      Old_Home : constant String := Ada.Environment_Variables.Value ("HOME", "");
      A, Session_Path, Session_Dir : Unbounded_String;
      B : constant String := "55be8400-e29b-41d4-a716-446655449011";
      Pattern : String := "/tmp/coyote-canvas-tool-XXXXXX" & ASCII.NUL;
      Root : Unbounded_String;
      F : Coyote_App.Frontend.GUI.Instance;
      Canvas, Inspector : Gtk.Window.Gtk_Window;
      Tree : Gtk.Tree_View.Gtk_Tree_View;
      Model : Gtk_Tree_Model;
      Add_Button      : Gtk.Widget.Gtk_Widget;
      Card_Add_Button : Gtk.Widget.Gtk_Widget;
      Saved           : Rev.Workspace;
      Assets : Disk.Raster_Set;
      Status : Coyote_Canvas.Store.Result;

      function Make_Temp_Directory (P : System.Address) return System.Address
        with Import, Convention => C, External_Name => "mkdtemp";

      function Control (Name : String) return Gtk.Widget.Gtk_Widget is
        (Find_Canvas_Widget (Gtk.Widget.Gtk_Widget (Canvas), Name));

      procedure Show_Details is
         Details : Gtk.Widget.Gtk_Widget;
      begin
         Drain_Events;
         Details := Find_Canvas_Widget
           (Gtk.Widget.Gtk_Widget (Main_Window (F)), "coyote-tool-details");
         Assert (Details /= null, "Tool card provides View Details");
         Card_Add_Button := Find_Canvas_Widget
           (Gtk.Widget.Gtk_Widget (Main_Window (F)),
            "coyote-tool-add-to-canvas");
         Gtk.Button.Gtk_Button (Details).Clicked;
         Inspector := Canvas_Toplevel ("tool-detail-window");
         Assert (Inspector /= null, "Tool Call Details opens");
         Add_Button := Find_Canvas_Widget
           (Gtk.Widget.Gtk_Widget (Inspector), "tool-detail-add-to-canvas");
      end Show_Details;

      procedure Open_Inspector
        (Session, Payload, MIME : String;
         Result : Coyote_App.Frontend.Tool_End_Status :=
           Coyote_App.Frontend.Success)
      is
      begin
         if Inspector /= null then
            Inspector.Destroy;
         end if;
         F.Clear_Conversation;
         F.Begin_Request ("tool image fixture");
         F.Begin_Tool ("shell", "{}", Session, "tool-image-test");
         F.End_Tool ("tool-image-test", Result, Payload, MIME);
         Show_Details;
      end Open_Inspector;

      procedure Restore_Home is
      begin
         if Had_Home then
            Ada.Environment_Variables.Set ("HOME", Old_Home);
         else
            Ada.Environment_Variables.Clear ("HOME");
         end if;
      end Restore_Home;

      procedure Click_Add is
      begin
         Assert (Add_Button /= null and then Add_Button.Get_Sensitive,
                 "Completed typed image provides Add to Canvas");
         Gtk.Button.Gtk_Button (Add_Button).Clicked;
      end Click_Add;

      procedure Wait_Roots (Count : Glib.Gint) is
         Deadline : constant Time := Clock + Seconds (5);
      begin
         Await_Roots : loop
            Drain_Events;
            exit Await_Roots when N_Children (Model) = Count;
            Assert (Clock < Deadline, "Canvas root count did not reach" &
                    Count'Image & ": " & N_Children (Model)'Image);
            delay 0.01;
         end loop Await_Roots;
      end Wait_Roots;

      procedure Read_Tree is
      begin
         Canvas := Canvas_Window (F);
         Assert (Canvas /= null and then Canvas.Get_Visible,
                 "Add to Canvas opens the workspace");
         Tree := Gtk.Tree_View.Gtk_Tree_View (Control ("coyote-canvas-drawings"));
         Model := Tree.Get_Model;
      end Read_Tree;
   begin
      if not T.Display_Available then
         return;
      end if;
      Assert (Make_Temp_Directory (Pattern'Address) /= System.Null_Address,
              "Create isolated session directory");
      Root := To_Unbounded_String (Pattern (1 .. Pattern'Last - 1));
      A := To_Unbounded_String
        (Session_Fixture.Create_Native_Session (To_String (Root), Slug, ""));
      Session_Path := To_Unbounded_String (Session_Fixture.Session_File_Path
        (To_String (Root), Slug, To_String (A)));
      Session_Dir := To_Unbounded_String
        (Ada.Directories.Containing_Directory (To_String (Session_Path)));
      Session_Fixture.Append_User_Message
        (To_String (Root), Slug, To_String (A), "Show an image");
      Session_Fixture.Append_Assistant_Tool_Call
        (To_String (Root), Slug, To_String (A), "saved-image", "shell", "{}");
      Session_Fixture.Append_Tool_Result
        (To_String (Root), Slug, To_String (A), "saved-image", PNG,
         Media_Type => "image/png");
      Session_Fixture.Append_User_Message
        (To_String (Root), Slug, To_String (A), "Follow up on the image");
      F.Create ("Canvas tool result test", Pop_Under => True,
                Canvas_Waits_For_Session => True);
      declare
         State : Coyote_App.App_State;
      begin
         Ada.Environment_Variables.Set ("HOME", To_String (Root));
         Coyote_App.History.Render_Session_History (To_String (A), F, State);
         Restore_Home;
      end;
      F.Set_Session_Identity
        (To_String (A), To_String (Session_Dir), To_String (Session_Path));
      F.Begin_Request ("Reuse the tool ID in a new request");
      F.Begin_Tool ("shell", "{}", To_String (A), "saved-image");
      F.End_Tool ("saved-image", Coyote_App.Frontend.Success, JPEG, "image/jpeg");
      Show_Details;
      Assert (Card_Add_Button /= null
              and then Card_Add_Button.Get_Sensitive
              and then Gtk.Button.Gtk_Button (Card_Add_Button).Get_Label =
                "Add to Canvas",
              "Eligible replayed card offers Add to Canvas");
      Assert (Canvas_Window (F) = null, "Inspecting alone does not open Canvas");
      Gtk.Button.Gtk_Button (Card_Add_Button).Clicked;
      Read_Tree;
      Assert (N_Children (Model) = 0, "Lazy load and import do not block GTK");
      Wait_Roots (1);
      Assert (Tree.Get_Selection.Count_Selected_Rows = 0
              and then Attachment_Count (F) = 0,
              "Import neither selects nor attaches the result");
      Disk.Load (To_String (Session_Dir), To_String (A), Saved, Assets, Status);
      Assert (Status = Coyote_Canvas.Store.Ok and then Rev.Count (Saved) = 1
              and then Rev.Extent (Saved, 1) = (0, 0, 384, 13)
              and then Rev.Original_Label (Saved, 1) = "Tool Image 1",
              "Published Original has the captured native dimensions and label");
      Assert (Length (Assets (1)) = 384 * 13 * 4
              and then Slice (Assets (1), 1, 4) =
                Character'Val (255) & ASCII.NUL & ASCII.NUL & Character'Val (255)
              and then Slice (Assets (1), 769, 772) =
                ASCII.NUL & ASCII.NUL & Character'Val (255) & Character'Val (255),
              "Durable asset retains both source colors");

      declare
         Temp : constant String := To_String (Session_Dir) & "/"
           & To_String (A) & ".canvas/.canvas.tmp";
         Deadline : constant Time := Clock + Seconds (5);
         use Ada.Strings.Fixed;
      begin
         Ada.Directories.Create_Directory (Temp);
         Click_Add;
         Await_Failure : loop
            Drain_Events;
            exit Await_Failure when Index
              (Gtk.Label.Gtk_Label
                 (Control ("coyote-canvas-status")).Get_Text,
               "Canvas import could not be saved:") = 1;
            Assert (Clock < Deadline, "Tool import did not report save failure");
            delay 0.01;
         end loop Await_Failure;
         Ada.Directories.Delete_Directory (Temp);
         Disk.Load
           (To_String (Session_Dir), To_String (A), Saved, Assets, Status);
         Assert (N_Children (Model) = 1 and then Rev.Count (Saved) = 1
                 and then Status = Coyote_Canvas.Store.Ok,
                 "Failed publication adds no Original on screen or disk");
      end;

      Reset_Agents_From_Task (F);
      F.Set_Session_Identity (B);
      Drain_Events;
      Click_Add;
      declare
         Feedback : constant Gtk.Widget.Gtk_Widget := Find_Canvas_Widget
           (Gtk.Widget.Gtk_Widget (Inspector), "tool-detail-canvas-feedback");
      begin
         Assert (Feedback /= null and then Feedback.Get_Visible
                 and then not Canvas.Get_Visible,
                 "Old inspector cannot open or modify the replacement Canvas");
      end;
      Open_Inspector (B, "/tmp/no-such-image.png", "");
      Assert (Add_Button = null, "A path in tool text is not an image result");
      Assert (Card_Add_Button = null,
              "Text-only tool card has no Add to Canvas action");
      Open_Inspector (B, PNG, "image/webp");
      Assert (Add_Button = null, "Unsupported image formats do not offer Add");
      Assert (Card_Add_Button = null,
              "Unsupported image card has no Add to Canvas action");
      Open_Inspector (B, PNG, "image/png", Coyote_App.Frontend.Error);
      Assert (Add_Button = null, "Failed calls do not offer Add");
      Assert (Card_Add_Button = null,
              "Failed tool card has no Add to Canvas action");
      Open_Inspector (B, "", "image/png");
      Assert (Add_Button = null,
              "Successful empty results do not offer Add");
      Assert (Card_Add_Button = null,
              "Empty image card has no Add to Canvas action");
      Open_Inspector (B, PNG, "image/jpeg");
      Click_Add;
      Read_Tree;
      Finish_Canvas_Jobs;
      Assert (N_Children (Model) = 0 and then
              Canvas_Toplevel ("coyote-canvas-import-error") /= null,
              "MIME/signature mismatch reports an error without creating a root");
      Gtk.Dialog.Gtk_Dialog
        (Canvas_Toplevel ("coyote-canvas-import-error")).Response
          (Gtk.Dialog.Gtk_Response_Close);
      Open_Inspector (B, PNG (1 .. PNG'Last - 3) & "h==", "image/png");
      Click_Add;
      Finish_Canvas_Jobs;
      Assert (N_Children (Model) = 0 and then
              Canvas_Toplevel ("coyote-canvas-import-error") /= null,
              "Noncanonical base64 padding bits are rejected");
      Gtk.Dialog.Gtk_Dialog
        (Canvas_Toplevel ("coyote-canvas-import-error")).Response
          (Gtk.Dialog.Gtk_Response_Close);

      Gtk.Menu_Item.Gtk_Menu_Item (Control ("canvas-new")).Activate;
      Tree.Get_Selection.Select_Iter (Get_Iter_First (Model));
      Open_Inspector (B, JPEG, "image/jpeg");
      Assert (Card_Add_Button /= null
              and then Card_Add_Button.Get_Sensitive
              and then Gtk.Button.Gtk_Button (Card_Add_Button).Get_Label =
                "Add to Canvas",
              "Eligible live card offers Add to Canvas");
      Gtk.Button.Gtk_Button (Card_Add_Button).Clicked;
      Wait_Roots (2);
      Assert (Tree.Get_Selection.Iter_Is_Selected (Get_Iter_First (Model))
              and then Attachment_Count (F) = 0,
              "Memory-only import preserves the existing selection");
      Tree.Get_Selection.Unselect_All;
      Tree.Get_Selection.Select_Iter (Get_Iter_From_String (Model, "1"));
      declare
         W, H : Glib.Gint;
      begin
         Control ("coyote-canvas-drawing-area").Get_Size_Request (W, H);
         Assert (W = 11 and then H = 7, "JPEG retains its original geometry");
      end;
      Canvas.Hide;
      F.Set_Session_Identity (To_String (A));
      Drain_Events;
      Gtk.Button.Gtk_Button (Card_Add_Button).Clicked;
      declare
         Feedback : constant Gtk.Widget.Gtk_Widget := Find_Canvas_Widget
           (Card_Add_Button.Get_Parent, "coyote-tool-canvas-feedback");
      begin
         Assert (Feedback /= null and then Feedback.Get_Visible
                 and then not Canvas.Get_Visible,
                 "A retained card cannot open the replacement Canvas");
      end;
      F.Request_Shutdown;
      Main_Window (F).Destroy;
      Ada.Directories.Delete_Tree (To_String (Root));
   exception
      when others =>
         Restore_Home;
         if Main_Window (F) /= null then
            F.Request_Shutdown;
            Main_Window (F).Destroy;
         end if;
         if Length (Root) /= 0 then
            Ada.Directories.Delete_Tree (To_String (Root));
         end if;
         raise;
   end Test_Canvas_Tool_Image;

   procedure Test_Canvas_Clipboard_Import (T : in out Test) is
      use Coyote_App.Frontend.GUI.Testing;
      use Gtk.Tree_Model;
      use Ada.Real_Time;
      use type Gdk.Pixbuf.Rgb_Record;
      Frontend  : Coyote_App.Frontend.GUI.Instance;
      Canvas    : Gtk.Window.Gtk_Window;
      Tree      : Gtk.Tree_View.Gtk_Tree_View;
      Area      : Gtk.Widget.Gtk_Widget;
      Model     : Gtk_Tree_Model;
      Width     : Glib.Gint;
      Height    : Glib.Gint;
      Clipboard : Gtk.Clipboard.Gtk_Clipboard;
      Pixbuf    : Gdk.Pixbuf.Gdk_Pixbuf;
      Failure   : Gtk.Window.Gtk_Window;
      Row       : Gtk_Tree_Iter;
      Value     : Glib.Values.GValue;
      Started   : Time;
      Imported  : Boolean := False;
      Owns_Clipboard : Boolean := False;

      function Control (Name : String) return Gtk.Widget.Gtk_Widget is
         Item : constant Gtk.Widget.Gtk_Widget :=
           Find_Canvas_Widget (Gtk.Widget.Gtk_Widget (Canvas), Name);
      begin
         Assert (Item /= null, "Missing Canvas control: " & Name);
         return Item;
      end Control;
   begin
      if not T.Display_Available then
         return;
      end if;

      Coyote_App.Frontend.GUI.Create
        (Frontend, "Canvas clipboard import test", Pop_Under => True);
      Canvas_Item (Frontend).Activate;
      Canvas := Canvas_Window (Frontend);
      Assert (Canvas /= null and then Canvas.Get_Visible,
              "Canvas opens for clipboard import");
      Tree := Gtk.Tree_View.Gtk_Tree_View
        (Control ("coyote-canvas-drawings"));
      Model := Tree.Get_Model;
      Area := Control ("coyote-canvas-drawing-area");
      Clipboard := Gtk.Clipboard.Get;
      --  Do not replace any selection advertised by an existing owner.
      if Gtk.Clipboard.Get_Owner (Clipboard) /= null
        or else Gtk.Clipboard.Wait_Is_Target_Available
          (Clipboard, Gdk.Property.Atom_Intern ("TARGETS", False))
      then
         Frontend.Request_Shutdown;
         Main_Window (Frontend).Destroy;
         return;
      end if;

      Pixbuf := Gdk.Pixbuf.Gdk_New (Width => 37, Height => 23);
      Gdk.Pixbuf.Fill (Pixbuf, 16#FF0000FF#);
      declare
         Right_Half : constant Gdk.Pixbuf.Gdk_Pixbuf :=
           Gdk.Pixbuf.Gdk_New_Subpixbuf (Pixbuf, 20, 0, 17, 23);
      begin
         Gdk.Pixbuf.Fill (Right_Half, 16#0000FFFF#);
         Right_Half.Unref;
      end;
      Gtk.Clipboard.Set_Image (Clipboard, Pixbuf);
      Owns_Clipboard := True;
      Pixbuf.Unref;
      Gtk.Menu_Item.Gtk_Menu_Item (Control ("canvas-paste")).Activate;
      Gtk.Menu_Item.Gtk_Menu_Item (Control ("canvas-close")).Activate;
      Canvas_Item (Frontend).Activate;
      Finish_Canvas_Jobs;
      Assert (N_Children (Model) = 0, "Close invalidates pending paste");

      Gtk.Menu_Item.Gtk_Menu_Item (Control ("canvas-new")).Activate;
      Gtk.Menu_Item.Gtk_Menu_Item (Control ("canvas-paste")).Activate;
      Gtk.Menu_Item.Gtk_Menu_Item (Control ("canvas-paste")).Activate;

      Started := Clock;
      Poll_Import : loop
         Drain_Events;
         if N_Children (Model) > 1 then
            Row := Get_Iter_From_String (Model, "1");
            Get_Value (Model, Row, 0, Value);
            declare
               Label : constant String := Glib.Values.Get_String (Value);
            begin
               Imported := Label'Length >= 15
                 and then Label (1 .. 15) = "Clipboard Image";
            end;
            Glib.Values.Unset (Value);
            exit Poll_Import when Imported;
         end if;
         exit Poll_Import when Clock - Started >= Seconds (2);
         delay 0.01;
      end loop Poll_Import;

      Assert (Imported,
              "Clipboard paste adds a root named Clipboard Image");
      Finish_Canvas_Jobs;
      Assert (N_Children (Model) = 2,
              "Superseded paste did not publish a duplicate");
      Area.Get_Size_Request (Width, Height);
      Assert (Width = 800 and then Height = 600,
              "Paste does not replace the displayed working copy");
      Assert (Tree.Get_Selection.Count_Selected_Rows = 0,
              "Paste does not change the selection");
      Assert (N_Children (Model, Row) = 0,
              "Imported clipboard image has an immutable Original");
      Gtk.Tree_View.Get_Selection (Tree).Select_Iter (Row);
      Drain_Events;
      Area.Get_Size_Request (Width, Height);
      Assert (Width = 37 and then Height = 23,
              "Selecting clipboard image shows native dimensions");
      Gtk.Menu_Item.Gtk_Menu_Item (Control ("canvas-crop")).Activate;
      Gtk.GEntry.Gtk_Entry (Control ("coyote-canvas-crop-x")).Set_Text ("21");
      Gtk.GEntry.Gtk_Entry (Control ("coyote-canvas-crop-width")).Set_Text ("8");
      Gtk.GEntry.Gtk_Entry (Control ("coyote-canvas-crop-height")).Set_Text ("6");
      Gtk.Menu_Item.Gtk_Menu_Item (Control ("canvas-apply")).Activate;
      Area.Get_Size_Request (Width, Height);
      Assert (Width = 8 and then Height = 6, "Crop has exact native bounds");
      Crop_Pixel : declare
         Surface : constant Cairo.Cairo_Surface := Cairo.Image_Surface.Create
           (Cairo.Image_Surface.Cairo_Format_RGB24, Width, Height);
         Context : constant Cairo.Cairo_Context := Cairo.Create (Surface);
         Sample : Gdk.Pixbuf.Gdk_Pixbuf;
         RGB : Gdk.Pixbuf.Rgb_Record;
      begin
         --  Process the pending resize before drawing to the test surface.
         Canvas.Check_Resize;
         Drain_Events;
         Area.Draw (Context);
         Cairo.Destroy (Context);
         Sample := Gdk.Pixbuf.Get_From_Surface (Surface, 0, 0, 1, 1);
         RGB := Gdk.Pixbuf.Get_Pixels (Sample) (0);
         Sample.Unref;
         Cairo.Surface_Destroy (Surface);
         Assert (RGB = (0, 0, 255), "Crop displays the retained source pixel");
      end Crop_Pixel;
      Gtk.Menu_Item.Gtk_Menu_Item (Control ("canvas-undo")).Activate;
      Area.Get_Size_Request (Width, Height);
      Assert (Width = 37 and then Height = 23, "Undo restores image extent");
      Canvas.Set_Focus (Area);
      Gtk.Clipboard.Set_Text (Clipboard, "/tmp/a-file-not-an-image-offer");
      Gtk.Menu_Item.Gtk_Menu_Item (Control ("canvas-paste")).Activate;
      Drain_Events;
      Failure := Canvas_Toplevel ("coyote-canvas-import-error");
      Assert (Failure /= null and then N_Children (Model) = 2,
              "Text-only clipboard offers explain failure and add no root");
      Gtk.Dialog.Gtk_Dialog (Failure).Response (Gtk.Dialog.Gtk_Response_Close);
      Frontend.Request_Shutdown;
      Main_Window (Frontend).Destroy;
      if Owns_Clipboard then
         Gtk.Clipboard.Clear (Clipboard);
      end if;
   exception
      when others =>
         if Owns_Clipboard then
            Gtk.Clipboard.Clear (Clipboard);
         end if;
         if Main_Window (Frontend) /= null then
            Frontend.Request_Shutdown;
            Main_Window (Frontend).Destroy;
         end if;
         raise;
   end Test_Canvas_Clipboard_Import;

   procedure Test_Canvas_File_Import (T : in out Test) is
      use Ada.Strings.Unbounded;
      use Ada.Real_Time;
      use Coyote_App.Frontend.GUI.Testing;
      use Gtk.Tree_Model;
      use Gtk.Enums.String_SList;
      use type Glib.Error.GError;
      Frontend : Coyote_App.Frontend.GUI.Instance;
      Canvas   : Gtk.Window.Gtk_Window;
      Tree     : Gtk.Tree_View.Gtk_Tree_View;
      Model    : Gtk_Tree_Model;
      Area     : Gtk.Widget.Gtk_Widget;
      Folder   : Unbounded_String;
      Paths    : array (1 .. 3) of Unbounded_String;

      function Make_Temp_Directory
        (Template : System.Address) return System.Address
        with Import, Convention => C, External_Name => "mkdtemp";
      W, H     : Glib.Gint;
      Selected_Count : Glib.Gint;
      Draft_Sensitive : Boolean;

      function Control (Name : String) return Gtk.Widget.Gtk_Widget is
        (Find_Canvas_Widget (Gtk.Widget.Gtk_Widget (Canvas), Name));

      procedure Write_Fixture (Index : Positive; Content : String) is
         File : Ada.Text_IO.File_Type;
      begin
         Ada.Text_IO.Create
           (File, Ada.Text_IO.Out_File, To_String (Paths (Index)));
         Ada.Text_IO.Put (File, Content);
         Ada.Text_IO.Close (File);
      end Write_Fixture;

      procedure Choose (First_Path : String; File_Count : Positive) is
         Top      : Gtk.Window.Gtk_Window;
         Chooser  : Gtk.File_Chooser_Dialog.Gtk_File_Chooser_Dialog;
         Deadline : constant Time := Clock + Seconds (3);
      begin
         Gtk.Menu_Item.Gtk_Menu_Item (Control ("canvas-import")).Activate;
         Top := Canvas_Toplevel ("coyote-canvas-file-selection");
         Assert (Top /= null and then not Top.Get_Modal,
                 "Import opens a modeless File Selection");
         Chooser := Gtk.File_Chooser_Dialog.Gtk_File_Chooser_Dialog (Top);
         Assert (Chooser.Get_Select_Multiple,
                 "File Selection permits multiple files");
         Assert (Chooser.Select_Filename (First_Path),
                 "GTK selects the first fixture");
         Await_First : loop
            Drain_Events;
            exit Await_First when Chooser.Get_Filename = First_Path;
            Assert (Clock < Deadline, "First file did not resolve");
            delay 0.01;
         end loop Await_First;
         if File_Count > 1 then
            Chooser.Select_All;
         end if;
         declare
            Files : GSlist := Chooser.Get_Filenames;
            Selected : constant Glib.Guint := Length (Files);
         begin
            Gtk.Enums.Free_String_List (Files);
            Assert (Selected = Glib.Guint (File_Count),
                    "All fixture files selected");
         end;
         Gtk.Dialog.Gtk_Dialog (Chooser).Response (Gtk.Dialog.Gtk_Response_OK);
      end Choose;

      procedure Check_Original (Index : Positive; Width, Height : Glib.Gint) is
         Iter  : constant Gtk_Tree_Iter :=
           Nth_Child (Model, Null_Iter, Glib.Gint (Index - 1));
         Label : Glib.Values.GValue;
      begin
         Assert (Iter /= Null_Iter, "Missing imported Original row");
         Get_Value (Model, Iter, 0, Label);
         declare
            Value : constant String := Glib.Values.Get_String (Label);
         begin
            Glib.Values.Unset (Label);
            Assert
              (Value'Length >= 14 and then Value (1 .. 14) = "Imported Image",
               "Batch row is an imported Original");
         end;
         Tree.Get_Selection.Unselect_All;
         Tree.Get_Selection.Select_Iter (Iter);
         Area.Get_Size_Request (W, H);
         Assert (W = Width and then H = Height,
                 "Imported Original retains its native dimensions");
      end Check_Original;

      procedure Write_Large_PNG (Path : String) is
         use type Interfaces.Unsigned_32;
         use type Ada.Directories.File_Size;
         Side : constant := 1_800;
         Image : constant Gdk.Pixbuf.Gdk_Pixbuf :=
           Gdk.Pixbuf.Gdk_New (Has_Alpha => False, Width => Side,
                               Height => Side);
         Pixels : constant Gdk.Pixbuf.Rgb_Buffer_Access :=
           Gdk.Pixbuf.Get_Pixels (Image);
         State : Interfaces.Unsigned_32 := 16#C022_2F15#;
         Error : Glib.Error.GError;
      begin
         --  The RGB rows have no padding at this width.
         for I in Glib.Guint range 0 .. Side * Side - 1 loop
            State := State xor Interfaces.Shift_Left (State, 13);
            State := State xor Interfaces.Shift_Right (State, 17);
            State := State xor Interfaces.Shift_Left (State, 5);
            Pixels (I) :=
              (Red => Glib.Guchar (State and 255),
               Green => Glib.Guchar (Interfaces.Shift_Right (State, 8)
                                     and 255),
               Blue => Glib.Guchar (Interfaces.Shift_Right (State, 16)
                                    and 255));
         end loop;
         Gdk.Pixbuf.Save (Image, Path, Gdk.Pixbuf.PNG, Error);
         Image.Unref;
         Assert (Error = null, "Generated high-entropy PNG fixture");
         Assert (Ada.Directories.Size (Path) > 8 * 1_024 * 1_024,
                 "PNG exceeds the previous encoded-byte cap");
      end Write_Large_PNG;

      procedure Read_Import_Error is
         Dialog   : Gtk.Window.Gtk_Window := null;
         Deadline : constant Time := Clock + Seconds (3);
      begin
         Poll : loop
            Drain_Events;
            Dialog := Canvas_Toplevel ("coyote-canvas-import-error");
            exit Poll when Dialog /= null;
            Assert (Clock < Deadline, "Invalid batch did not report an error");
            delay 0.01;
         end loop Poll;
         Gtk.Dialog.Gtk_Dialog (Dialog).Response (Gtk.Dialog.Gtk_Response_Close);
      end Read_Import_Error;
   begin
      if not T.Display_Available then
         return;
      end if;
      declare
         use type System.Address;
         Template : String := "/tmp/coyote-canvas-batch-XXXXXX" & ASCII.NUL;
         Found : constant System.Address := Make_Temp_Directory (Template'Address);
      begin
         Assert (Found /= System.Null_Address, "Made private fixture folder");
         Folder := To_Unbounded_String (Template (1 .. Template'Last - 1));
      end;
      Paths (1) := Folder & "/a.svg";
      Paths (2) := Folder & "/b.jpeg";
      Paths (3) := Folder & "/z-invalid";
      Write_Fixture
        (1, "<svg xmlns=""http://www.w3.org/2000/svg"" "
         & "width=""31"" height=""17"" viewBox=""0 0 31 17"">"
         & "<rect width=""31"" height=""17"" fill=""red""/>"
         & "</svg>");
      declare
         Image : constant Gdk.Pixbuf.Gdk_Pixbuf :=
           Gdk.Pixbuf.Gdk_New (Width => 675, Height => 44);
         Error : Glib.Error.GError;
      begin
         Gdk.Pixbuf.Fill (Image, 16#336699FF#);
         Gdk.Pixbuf.Save (Image, To_String (Paths (2)), Gdk.Pixbuf.JPEG, Error);
         Image.Unref;
         Assert (Error = null, "Generated JPEG fixture");
      end;

      Coyote_App.Frontend.GUI.Create
        (Frontend, "Canvas file import test", Pop_Under => True);
      Canvas_Item (Frontend).Activate;
      Canvas := Canvas_Window (Frontend);
      Area := Control ("coyote-canvas-drawing-area");
      Tree := Gtk.Tree_View.Gtk_Tree_View (Control ("coyote-canvas-drawings"));
      Model := Tree.Get_Model;
      Gtk.Menu_Item.Gtk_Menu_Item (Control ("canvas-new")).Activate;
      Selected_Count := Tree.Get_Selection.Count_Selected_Rows;
      Draft_Sensitive := Control ("canvas-draft").Get_Sensitive;

      Choose (To_String (Paths (1)), 2);
      Finish_Canvas_Jobs;
      Assert (N_Children (Model) = 3,
              "Batch import adds two Originals beside the working copy");
      Assert
        (Tree.Get_Selection.Count_Selected_Rows = Selected_Count
         and then Control ("canvas-draft").Get_Sensitive = Draft_Sensitive,
         "Batch import leaves draft and selection unchanged");
      Area.Get_Size_Request (W, H);
      Assert (W = 800 and then H = 600, "Batch leaves the displayed draft");
      Check_Original (2, 31, 17);
      Check_Original (3, 675, 44);

      Tree.Get_Selection.Unselect_All;
      Selected_Count := Tree.Get_Selection.Count_Selected_Rows;
      Draft_Sensitive := Control ("canvas-draft").Get_Sensitive;
      Write_Fixture (3, "not an image");
      Choose (To_String (Paths (1)), 3);
      Finish_Canvas_Jobs;
      Read_Import_Error;
      Assert (N_Children (Model) = 3,
              "Failed batch adds no partial Original");
      Assert
        (Tree.Get_Selection.Count_Selected_Rows = Selected_Count
         and then Control ("canvas-draft").Get_Sensitive = Draft_Sensitive,
         "Failed batch leaves draft and selection unchanged");

      declare
         Large_Path : constant String := To_String (Folder) & "/large.png";
      begin
         Write_Large_PNG (Large_Path);
         Choose (Large_Path, 1);
         Finish_Canvas_Jobs;
         Assert (N_Children (Model) = 4,
                 "File chooser imports PNG above the old cap");
         Check_Original (4, 1_800, 1_800);
      end;

      Choose (To_String (Paths (1)), 1);
      Assert (Coyote_GUI.Canvas_Import_Jobs.Pending_Count > 0,
              "File import is pending before session reset");
      Reset_Agents_From_Task (Frontend);
      Finish_Canvas_Jobs;
      Assert (N_Children (Model) = 0, "Session reset drops pending imports");
      Frontend.Request_Shutdown;
      Main_Window (Frontend).Destroy;
      Ada.Directories.Delete_Tree (To_String (Folder));
   exception
      when others =>
         if Main_Window (Frontend) /= null then
            Frontend.Request_Shutdown;
            Main_Window (Frontend).Destroy;
         end if;
         if Length (Folder) > 0 then
            Ada.Directories.Delete_Tree (To_String (Folder));
         end if;
         raise;
   end Test_Canvas_File_Import;

   procedure Test_Canvas_Tiled_PNG_Import (T : in out Test) is
      use Ada.Strings.Unbounded;
      use Ada.Real_Time;
      use Coyote_App.Frontend.GUI.Testing;
      use Gtk.Tree_Model;
      use type System.Address;
      use type Coyote_Canvas.Store.Result;
      use type Glib.Error.GError;
      use type Gdk.Pixbuf.Rgb_Record;
      use type Coyote_Canvas.Document.Rectangle;
      package Disk renames Coyote_Canvas.Store.Workspaces;
      package Rev renames Coyote_Canvas.Revisions;

      External_PNG : constant String := Ada.Environment_Variables.Value
        ("COYOTE_TEST_LARGE_TILE_PNG", "");
      Stress : constant Boolean := External_PNG /= "";
      Width : constant Glib.Gint := (if Stress then 20_000 else 9_000);
      Height : constant Glib.Gint := (if Stress then 20_000 else 260);
      Pan : constant Glib.Gdouble := (if Stress then 15_000.0 else 6_000.0);
      Wait_Seconds : constant Integer := (if Stress then 60 else 5);
      A : constant String := "65be8400-e29b-41d4-a716-446655440000";
      Frontend : Coyote_App.Frontend.GUI.Instance;
      Canvas   : Gtk.Window.Gtk_Window;
      Tree     : Gtk.Tree_View.Gtk_Tree_View;
      Model    : Gtk_Tree_Model;
      Root     : Unbounded_String;
      Saved    : Rev.Workspace;
      Assets   : Disk.Raster_Set;
      Tiles    : Disk.Tile_Set;
      Status   : Coyote_Canvas.Store.Result;
      Pattern  : String := "/tmp/coyote-canvas-tiled-XXXXXX" & ASCII.NUL;
      Big_Red  : constant Gdk.Pixbuf.Rgb_Record := (224, 64, 32);
      Far_Blue : constant Gdk.Pixbuf.Rgb_Record := (16, 48, 224);

      function Make_Temp_Directory (P : System.Address) return System.Address
        with Import, Convention => C, External_Name => "mkdtemp";

      function Control (Name : String) return Gtk.Widget.Gtk_Widget is
        (Find_Canvas_Widget (Gtk.Widget.Gtk_Widget (Canvas), Name));

      procedure Activate (Name : String) is
      begin
         Gtk.Menu_Item.Gtk_Menu_Item (Control ("canvas-" & Name)).Activate;
      end Activate;

      procedure Wait_Rows (Count : Natural) is
         By : constant Time := Clock + Seconds (Wait_Seconds);
      begin
         Wait_Loop : loop
            Drain_Events;
            exit Wait_Loop when N_Children (Model) = Glib.Gint (Count);
            declare
               Failure : constant Gtk.Window.Gtk_Window :=
                 Canvas_Toplevel ("coyote-canvas-import-error");
            begin
               if Failure /= null then
                  Assert (False, Glib.Properties.Get_Property
                    (Gtk.Message_Dialog.Gtk_Message_Dialog (Failure),
                     Gtk.Message_Dialog.Text_Property));
               end if;
            end;
            Assert (Clock < By, "Canvas Original publication timed out: " &
              Gtk.Label.Gtk_Label
                (Control ("coyote-canvas-status")).Get_Text);
            delay 0.01;
         end loop Wait_Loop;
      end Wait_Rows;

      procedure Import_File (Name : String) is
         Dialog : Gtk.Window.Gtk_Window;
         Chooser : Gtk.File_Chooser_Dialog.Gtk_File_Chooser_Dialog;
         File : constant String := To_String (Root) & "/" & Name;
         By : Time;
      begin
         Activate ("import");
         Dialog := Canvas_Toplevel ("coyote-canvas-file-selection");
         Chooser := Gtk.File_Chooser_Dialog.Gtk_File_Chooser_Dialog (Dialog);
         Assert (Chooser.Select_Filename (File), "select PNG fixture: " & Name);
         By := Clock + Seconds (3);
         Wait_File : loop
            Drain_Events;
            exit Wait_File when Chooser.Get_Filename = File;
            Assert (Clock < By, "PNG file selection timed out");
            delay 0.01;
         end loop Wait_File;
         Gtk.Dialog.Gtk_Dialog (Dialog).Response (Gtk.Dialog.Gtk_Response_OK);
         Finish_Canvas_Jobs (Timeout => 60);
      end Import_File;

      procedure Check_Pixel
        (Expected : Gdk.Pixbuf.Rgb_Record;
         X : Glib.Gint := 30; Y : Glib.Gint := 30;
         Offset : Glib.Gdouble := 0.0;
         Offset_Y : Glib.Gdouble := 0.0;
         Tolerance : Natural := 0) is
         Area : constant Gtk.Widget.Gtk_Widget :=
           Control ("coyote-canvas-drawing-area");
         Surface : constant Cairo.Cairo_Surface :=
           Cairo.Image_Surface.Create
             (Cairo.Image_Surface.Cairo_Format_RGB24, 64, 64);
         Context : constant Cairo.Cairo_Context := Cairo.Create (Surface);
         Sample : Gdk.Pixbuf.Gdk_Pixbuf;
         Actual : Gdk.Pixbuf.Rgb_Record;
         By : constant Time := Clock + Seconds (Wait_Seconds);
      begin
         Canvas.Check_Resize;
         Cairo.Translate (Context, -Offset, -Offset_Y);
         loop
            Drain_Events;
            Area.Draw (Context);
            Sample := Gdk.Pixbuf.Get_From_Surface (Surface, X, Y, 1, 1);
            Actual := Gdk.Pixbuf.Get_Pixels (Sample) (0);
            Sample.Unref;
            exit when
              (abs (Integer (Actual.Red) - Integer (Expected.Red)) <= Tolerance
                 and then
               abs (Integer (Actual.Green) - Integer (Expected.Green)) <= Tolerance
                 and then
               abs (Integer (Actual.Blue) - Integer (Expected.Blue)) <= Tolerance)
              or else Clock >= By;
            delay 0.01;
         end loop;
         Cairo.Destroy (Context);
         Cairo.Surface_Destroy (Surface);
         Assert
           (abs (Integer (Actual.Red) - Integer (Expected.Red)) <= Tolerance
              and then
            abs (Integer (Actual.Green) - Integer (Expected.Green)) <= Tolerance
              and then
            abs (Integer (Actual.Blue) - Integer (Expected.Blue)) <= Tolerance,
            "tiled Original pixel expected " & Expected.Red'Image & ","
            & Expected.Green'Image & "," & Expected.Blue'Image & " got "
            & Actual.Red'Image & "," & Actual.Green'Image & ","
            & Actual.Blue'Image);
      end Check_Pixel;

      procedure Wait_Status (Expected : String) is
         By : constant Time := Clock + Seconds (Wait_Seconds);
      begin
         Wait_Loop : loop
            Drain_Events;
            exit Wait_Loop when Gtk.Label.Gtk_Label
              (Control ("coyote-canvas-storage-status")).Get_Text = Expected;
            Assert (Clock < By, "Canvas status did not reach: " & Expected);
            delay 0.01;
         end loop Wait_Loop;
      end Wait_Status;

      procedure Open is
      begin
         Frontend.Set_Session_Identity
           (A, To_String (Root), To_String (Root) & "/" & A & ".jsonl");
         Drain_Events;
         Canvas_Item (Frontend).Activate;
         Canvas := Canvas_Window (Frontend);
         Tree := Gtk.Tree_View.Gtk_Tree_View (Control ("coyote-canvas-drawings"));
         Model := Tree.Get_Model;
      end Open;
   begin
      if not T.Display_Available then
         return;
      end if;
      Assert (Make_Temp_Directory (Pattern'Address) /= System.Null_Address,
              "create isolated durable session directory");
      Root := To_Unbounded_String (Pattern (1 .. Pattern'Last - 1));
      declare
         File : Ada.Text_IO.File_Type;
      begin
         Ada.Text_IO.Create (File, Ada.Text_IO.Out_File,
                             To_String (Root) & "/65be8400-e29b-41d4-a716-446655440000.jsonl");
         Ada.Text_IO.Close (File);
      end;
      if Stress then
         Ada.Directories.Copy_File
           (External_PNG, To_String (Root) & "/large.png");
      else
         declare
            Image : constant Gdk.Pixbuf.Gdk_Pixbuf :=
              Gdk.Pixbuf.Gdk_New
                (Has_Alpha => False, Width => 9_000, Height => 260);
            Error : Glib.Error.GError;
         begin
            Gdk.Pixbuf.Fill (Image, 16#E04020FF#);
            declare
               Patch : constant Gdk.Pixbuf.Gdk_Pixbuf :=
                 Gdk.Pixbuf.Gdk_New_Subpixbuf (Image, 64, 0, 192, 260);
               X : Glib.Gint := 0;
            begin
               while X < 192 loop
                  declare
                     Stripe : constant Gdk.Pixbuf.Gdk_Pixbuf :=
                       Gdk.Pixbuf.Gdk_New_Subpixbuf (Patch, X, 0, 16, 260);
                  begin
                     Gdk.Pixbuf.Fill
                       (Stripe,
                        (if (X / 16) mod 2 = 0 then 16#E04020FF#
                         else 16#20C030FF#));
                     Stripe.Unref;
                  end;
                  X := X + 16;
               end loop;
               Patch.Unref;
            end;
            declare
               Far : constant Gdk.Pixbuf.Gdk_Pixbuf :=
                 Gdk.Pixbuf.Gdk_New_Subpixbuf (Image, 4_500, 0, 4_500, 260);
            begin
               Gdk.Pixbuf.Fill (Far, 16#1030E0FF#);
               Far.Unref;
            end;
            Gdk.Pixbuf.Save
              (Image, To_String (Root) & "/large.png", Gdk.Pixbuf.PNG, Error);
            Image.Unref;
            Assert (Error = null, "generate compact 9,000 by 260 PNG");
         end;
      end if;
      declare
         Image : constant Gdk.Pixbuf.Gdk_Pixbuf :=
           Gdk.Pixbuf.Gdk_New
             (Has_Alpha => False, Width => 20, Height => 20);
         Error : Glib.Error.GError;
      begin
         Gdk.Pixbuf.Fill (Image, 16#1030E0FF#);
         Gdk.Pixbuf.Save
           (Image, To_String (Root) & "/small.png", Gdk.Pixbuf.PNG, Error);
         Image.Unref;
         Assert (Error = null, "generate small raster-backed PNG");
      end;
      Coyote_App.Frontend.GUI.Create
        (Frontend, "Canvas tiled import test", Pop_Under => True);
      Open;
      Wait_Status ("Canvas autosave enabled.");
      Import_File ("large.png");
      Wait_Rows (1);
      Tree.Get_Selection.Select_Iter (Get_Iter_First (Model));
      declare
         W, H : Glib.Gint;
      begin
         Control ("coyote-canvas-drawing-area").Get_Size_Request (W, H);
         Assert (W = Width and then H = Height,
                 "published tiled Original keeps native extent beyond 8192");
      end;
      Check_Pixel (Big_Red);
      declare
         Scroll : constant Gtk.Scrolled_Window.Gtk_Scrolled_Window :=
           Gtk.Scrolled_Window.Gtk_Scrolled_Window
             (Control ("coyote-canvas-viewport"));
         Horizontal : constant Gtk.Adjustment.Gtk_Adjustment :=
           Scroll.Get_Hadjustment;
      begin
         Horizontal.Set_Value (Pan);
         Check_Pixel (Far_Blue, Offset => Pan);
         Activate ("fit");
         Canvas.Check_Resize;
         Drain_Events;
         Check_Pixel (Big_Red, X => 30, Y => 3);
         declare
            Zoom_In : constant Gtk.Radio_Button.Gtk_Radio_Button :=
              Gtk.Radio_Button.Gtk_Radio_Button
                (Control ("canvas-tool-zoom-in"));
            Zoom_Out : constant Gtk.Radio_Button.Gtk_Radio_Button :=
              Gtk.Radio_Button.Gtk_Radio_Button
                (Control ("canvas-tool-zoom-out"));
            Area : constant Gtk.Widget.Gtk_Widget :=
              Control ("coyote-canvas-drawing-area");
            Scroll : constant Gtk.Scrolled_Window.Gtk_Scrolled_Window :=
              Gtk.Scrolled_Window.Gtk_Scrolled_Window
                (Control ("coyote-canvas-viewport"));
            Horizontal : constant Gtk.Adjustment.Gtk_Adjustment :=
              Scroll.Get_Hadjustment;
            Vertical : constant Gtk.Adjustment.Gtk_Adjustment :=
              Scroll.Get_Vadjustment;
            Before_W, Before_H, After_W, After_H : Glib.Gint;
            Scale, Previous_Scale : Long_Float;
            Fit_W, Fit_H : Glib.Gint;
            Clicks : Natural := 0;
            Raw : aliased Gdk.Event.Gdk_Event_Button :=
              (The_Type => Gdk.Event.Button_Release,
               Window => Area.Get_Window, Send_Event => 1, Time => 0,
               X => 5.0, Y => 3.0, Axes => null, State => 0,
               Button => 1, Device => System.Null_Address,
               X_Root => 5.0, Y_Root => 3.0);
            Press : aliased Gdk.Event.Gdk_Event_Button :=
              (The_Type => Gdk.Event.Button_Press,
               Window => Area.Get_Window, Send_Event => 1, Time => 0,
               X => 5.0, Y => 3.0, Axes => null, State => 0,
               Button => 1, Device => System.Null_Address,
               X_Root => 5.0, Y_Root => 3.0);

            procedure Tap (Increase : Boolean) is
               Old_X : constant Glib.Gdouble := Horizontal.Get_Value;
               Old_Y : constant Glib.Gdouble := Vertical.Get_Value;
            begin
               Press.X := Old_X + 1.0;
               Press.Y := Old_Y + 1.0;
               Raw.X := Press.X;
               Raw.Y := Press.Y;
               Previous_Scale := Scale;
               Assert (Area.Event (Gdk.Event.To_Event (Press'Access)),
                       "fixed-anchor zoom press is handled");
               Assert (not Area.Event (Gdk.Event.To_Event (Raw'Access)),
                       "fixed-anchor zoom release is consumed");
               Canvas.Check_Resize;
               Drain_Events;
               Area.Get_Size_Request (After_W, After_H);
               Scale := Long_Float (After_W) / Long_Float (Width);
               Assert
                 ((if Increase then Scale > Previous_Scale
                   else Scale < Previous_Scale),
                  "fixed-anchor zoom changes requested scale:"
                  & Previous_Scale'Image & " to" & Scale'Image);
               if Horizontal.Get_Upper - Horizontal.Get_Page_Size > 32.0 then
                  Assert
                    (abs (Long_Float (Horizontal.Get_Value - Old_X) -
                         Long_Float (Press.X) * (Scale / Previous_Scale - 1.0)) < 2.0,
                     "unclamped horizontal anchor remains at x=1:"
                     & Horizontal.Get_Value'Image);
               end if;
               if Vertical.Get_Upper - Vertical.Get_Page_Size > 32.0 then
                  Assert
                    (abs (Long_Float (Vertical.Get_Value - Old_Y) -
                         Long_Float (Press.Y) * (Scale / Previous_Scale - 1.0)) < 2.0,
                     "unclamped vertical anchor remains at y=1:"
                     & Vertical.Get_Value'Image);
               end if;
            end Tap;

            procedure Check_Detail is
               Red_X : constant Glib.Gint := Glib.Gint
                 (72.0 * Scale - Long_Float (Horizontal.Get_Value) - 0.5);
               Green_X : constant Glib.Gint := Glib.Gint
                 (88.0 * Scale - Long_Float (Horizontal.Get_Value) - 0.5);
               Screen_Y : constant Glib.Gint := Glib.Gint
                 (100.0 * Scale - Long_Float (Vertical.Get_Value) - 0.5);
            begin
               Assert (Red_X in 0 .. 63 and then Green_X in 0 .. 63
                       and then Screen_Y in 0 .. 63,
                       "detail samples stay within the capture");
               Check_Pixel
                 ((224, 64, 32), Red_X, Screen_Y,
                  Offset => Horizontal.Get_Value,
                  Offset_Y => Vertical.Get_Value, Tolerance => 48);
               Check_Pixel
                 ((32, 192, 48), Green_X, Screen_Y,
                  Offset => Horizontal.Get_Value,
                  Offset_Y => Vertical.Get_Value, Tolerance => 48);
            end Check_Detail;
         begin
            Area.Get_Size_Request (Before_W, Before_H);
            Fit_W := Before_W;
            Fit_H := Before_H;
            Scale := Long_Float (Before_W) / Long_Float (Width);
            Assert (Scale > 0.0 and then Scale < 0.12,
                    "Fit starts below the detail target range:"
                    & Scale'Image);
            Zoom_In.Clicked;
            Assert (Zoom_In.Get_Active,
                    "Zoom In toolbar tool is active after Fit");
            while Scale < 0.12 loop
               Tap (Increase => True);
               Clicks := Clicks + 1;
               Assert (Clicks < 40, "fit zoom reaches the detail target range");
            end loop;
            Assert
              (Scale >= 0.12 and then Scale <= 0.18,
               "visible detail is checked at 12-18% before 25%:"
               & Scale'Image);
            Check_Detail;

            Zoom_Out.Clicked;
            Assert (Zoom_Out.Get_Active,
                    "Zoom Out toolbar tool is active at detail scale");
            Before_W := After_W;
            Before_H := After_H;
            Tap (Increase => False);
            Area.Get_Size_Request (After_W, After_H);
            Assert
              (After_W < Before_W and then After_H < Before_H,
               "Zoom Out reverses one Fit step below 25%:"
               & Before_W'Image & Before_H'Image & " to"
               & After_W'Image & After_H'Image);
            Assert (Scale < 0.25,
                    "reversed Fit step remains below 25%:" & Scale'Image);
            Check_Detail;
            for Step in 1 .. Clicks loop
               Activate ("zoom-out");
               Canvas.Check_Resize;
               Drain_Events;
            end loop;
            Area.Get_Size_Request (After_W, After_H);
            Assert (After_W = Fit_W and then After_H = Fit_H,
                    "repeated Zoom Out stops at the original Fit scale");

         end;
         Activate ("actual");
         Horizontal.Set_Value (0.0);
      end;
      Activate ("attach");
      Assert (Attachment_Count (Frontend) = 0,
              "large tiled revision exceeds unchanged attachment limits");
      Ada.Directories.Delete_File (To_String (Root) & "/large.png");
      Import_File ("small.png");
      Wait_Rows (2);
      Tree.Get_Selection.Select_Iter (Get_Iter_First (Model));
      Activate ("crop");
      Gtk.GEntry.Gtk_Entry (Control ("coyote-canvas-crop-x")).Set_Text ("255");
      Gtk.GEntry.Gtk_Entry (Control ("coyote-canvas-crop-y")).Set_Text ("1");
      Gtk.GEntry.Gtk_Entry (Control ("coyote-canvas-crop-width")).Set_Text ("4");
      Gtk.GEntry.Gtk_Entry (Control ("coyote-canvas-crop-height")).Set_Text ("3");
      Activate ("apply");
      Activate ("save");
      Tree.Get_Selection.Unselect_All;
      Tree.Get_Selection.Select_Iter
        (Nth_Child (Model, Get_Iter_First (Model), 0));
      Activate ("attach");
      Assert (Attachment_Count (Frontend) = 1,
              "tiled crop attachment: " & Gtk.Label.Gtk_Label
                (Control ("coyote-canvas-status")).Get_Text);
      Activate ("close");
      Wait_Status ("Canvas recovery saved.");
      Disk.Load (To_String (Root), A, Saved, Assets, Tiles, Status);
      Assert (Status = Coyote_Canvas.Store.Ok and then Rev.Count (Saved) = 3
              and then Rev.Extent (Saved, 3) = (255, 1, 259, 4),
              "checkpointed crop crosses 256-pixel tile boundary");
      Assert (Tiles.References (1) /=
                Coyote_Canvas.Revisions.Recovery.NO_ASSET
              and then Length (Assets (1)) = 0
              and then Tiles.References (2) =
                Coyote_Canvas.Revisions.Recovery.NO_ASSET
              and then Length (Assets (2)) = 20 * 20 * 4,
              "session persists tiled and raster-backed Originals together");
      Assets (2) := Null_Unbounded_String;
      Reset_Agents_From_Task (Frontend);
      Open;
      Wait_Status ("Session Canvas restored.");
      Wait_Rows (2);
      Assert (N_Children (Model, Get_Iter_First (Model)) = 1,
              "recovered crop remains a child of the tiled Original");
      Tree.Get_Selection.Select_Iter (Get_Iter_First (Model));
      Check_Pixel (Big_Red);
      Frontend.Request_Shutdown;
      Main_Window (Frontend).Destroy;
      Ada.Directories.Delete_Tree (To_String (Root));
   exception
      when others =>
         if Main_Window (Frontend) /= null then
            Frontend.Request_Shutdown;
            Main_Window (Frontend).Destroy;
         end if;
         if Length (Root) > 0 then
            Ada.Directories.Delete_Tree (To_String (Root));
         end if;
         raise;
   end Test_Canvas_Tiled_PNG_Import;

   procedure Test_Canvas_Session_Recovery (T : in out Test) is
      use Ada.Strings.Unbounded;
      use Ada.Real_Time;
      use Coyote_App.Frontend.GUI.Testing;
      use Gtk.Tree_Model;
      use type System.Address;
      use type Coyote_Canvas.Store.Result;
      use type Coyote_Canvas.Document.Rectangle;
      use type Glib.Error.GError;
      package Disk renames Coyote_Canvas.Store.Workspaces;
      package Rev renames Coyote_Canvas.Revisions;


      A : constant String := "55be8400-e29b-41d4-a716-446655440000";
      B : constant String := "55be8400-e29b-41d4-a716-446655440001";
      Frontend : Coyote_App.Frontend.GUI.Instance;
      Canvas   : Gtk.Window.Gtk_Window;
      Model    : Gtk_Tree_Model;
      Tree     : Gtk.Tree_View.Gtk_Tree_View;
      Root     : Unbounded_String;
      W, H     : Glib.Gint;
      Status   : Coyote_Canvas.Store.Result;
      Other    : Coyote_Canvas.Store.Writer_Lease;
      Saved    : Rev.Workspace;
      Pixels   : Disk.Raster_Set;
      Key      : Rev.Stable_Id;
      Pattern  : String := "/tmp/coyote-canvas-live-XXXXXX" & ASCII.NUL;

      function Make_Temp_Directory (P : System.Address) return System.Address
        with Import, Convention => C, External_Name => "mkdtemp";

      function Control (Name : String) return Gtk.Widget.Gtk_Widget is
        (Find_Canvas_Widget (Gtk.Widget.Gtk_Widget (Canvas), Name));

      procedure Activate (Name : String) is
      begin
         Gtk.Menu_Item.Gtk_Menu_Item (Control ("canvas-" & Name)).Activate;
      end Activate;

      procedure Wait_Status (Expected : String) is
         By : constant Time := Clock + Seconds (5);
      begin
         Wait_Loop : loop
            Drain_Events;
            exit Wait_Loop when Gtk.Label.Gtk_Label
              (Control ("coyote-canvas-storage-status")).Get_Text = Expected;
            Assert (Clock < By, "Canvas status did not reach: " & Expected);
            delay 0.01;
         end loop Wait_Loop;
      end Wait_Status;

      procedure Open (UUID : String; Parent : String) is
      begin
         Frontend.Set_Session_Identity
           (UUID, Parent, (if Parent = "" then "" else Parent & "/" & UUID & ".jsonl"));
         Drain_Events;
         Canvas_Item (Frontend).Activate;
         Canvas := Canvas_Window (Frontend);
         Tree := Gtk.Tree_View.Gtk_Tree_View (Control ("coyote-canvas-drawings"));
         Model := Tree.Get_Model;
      end Open;

      procedure Field (Name, Value : String) is
      begin
         Gtk.GEntry.Gtk_Entry
           (Control ("coyote-canvas-crop-" & Name)).Set_Text (Value);
      end Field;
   begin
      if not T.Display_Available then
         return;
      end if;
      Assert (Make_Temp_Directory (Pattern'Address) /= System.Null_Address,
              "create isolated session directory");
      Root := To_Unbounded_String (Pattern (1 .. Pattern'Last - 1));
      declare
         File : Ada.Text_IO.File_Type;
      begin
         Ada.Text_IO.Create (File, Ada.Text_IO.Out_File,
                             To_String (Root) & "/" & A & ".jsonl");
         Ada.Text_IO.Close (File);
      end;
      declare
         Image : constant Gdk.Pixbuf.Gdk_Pixbuf :=
           Gdk.Pixbuf.Gdk_New
             (Has_Alpha => False, Width => 7_680, Height => 4_320);
         Error : Glib.Error.GError;
      begin
         Gdk.Pixbuf.Fill (Image, 16#0000FFFF#);
         Gdk.Pixbuf.Save
           (Image, To_String (Root) & "/blue.png", Gdk.Pixbuf.PNG, Error);
         Image.Unref;
         Assert (Error = null, "Generated full-size blue PNG fixture");
      end;
      Coyote_App.Frontend.GUI.Create
        (Frontend, "Canvas recovery test", Pop_Under => True);
      Open (A, To_String (Root));
      Wait_Status ("Canvas autosave enabled.");
      Coyote_Canvas.Store.Claim (To_String (Root), A, Other, Status);
      Assert (Status = Coyote_Canvas.Store.Busy, "live GTK Canvas owns lease");
      Activate ("import");
      declare
         Dialog : constant Gtk.Window.Gtk_Window :=
           Canvas_Toplevel ("coyote-canvas-file-selection");
         Chooser : constant Gtk.File_Chooser_Dialog.Gtk_File_Chooser_Dialog :=
           Gtk.File_Chooser_Dialog.Gtk_File_Chooser_Dialog (Dialog);
         File : constant String := To_String (Root) & "/blue.png";
         By : constant Time := Clock + Seconds (3);
      begin
         Assert (Chooser.Select_Filename (File), "select PNG recovery fixture");
         Wait_File : loop
            Drain_Events;
            exit Wait_File when Chooser.Get_Filename = File;
            Assert (Clock < By, "file selection timed out");
            delay 0.01;
         end loop Wait_File;
         Gtk.Dialog.Gtk_Dialog (Dialog).Response (Gtk.Dialog.Gtk_Response_OK);
      end;
      Finish_Canvas_Jobs (Timeout => 20);
      Assert (N_Children (Model) = 1, "one imported Original");
      Tree.Get_Selection.Select_Iter (Get_Iter_First (Model));
      Control ("coyote-canvas-drawing-area").Get_Size_Request (W, H);
      Assert (W = 7_680 and then H = 4_320,
              "imported Original retains its full native dimensions");
      Assert (Control ("canvas-attach").Get_Sensitive,
              "selected Original enables Attach");
      Activate ("attach");
      Assert (Gtk.Label.Gtk_Label
                (Control ("coyote-canvas-status")).Get_Text =
                  "Image is too large to attach. Crop it and try again."
                and then Attachment_Count (Frontend) = 0,
              "8K Original stays local and suggests cropping to attach");
      Activate ("crop");
      Field ("x", "1");
      Field ("y", "2");
      Field ("width", "4");
      Field ("height", "3");
      Activate ("apply");
      Activate ("close");
      Wait_Status ("Canvas recovery saved.");
      Disk.Load (To_String (Root), A, Saved, Pixels, Status);
      Assert (Status = Coyote_Canvas.Store.Ok and then Rev.Changed (Saved)
              and then Rev.Count (Saved) = 1
              and then Rev.Extent (Saved) = (1, 2, 5, 5),
              "autosave preserves dirty crop without creating a revision");
      Assert (Length (Pixels (1)) = 7_680 * 4_320 * 4
              and then Slice (Pixels (1), 1, 4) =
                (ASCII.NUL & ASCII.NUL & Character'Val (255) & Character'Val (255)),
              "autosave preserves the full-size blue source pixels");
      Pixels (1) := Null_Unbounded_String;
      Key := Rev.Revision_Key (Saved, 1);
      Reset_Agents_From_Task (Frontend);
      Open (B, "");
      Assert (N_Children (Model) = 0, "no stale rows after session change");
      Activate ("new");
      Assert (N_Children (Model) = 1 and then not Ada.Directories.Exists
                (To_String (Root) & "/" & B & ".canvas"),
              "memory-only binding does not create a sidecar");
      Reset_Agents_From_Task (Frontend);
      Coyote_Canvas.Store.Claim (To_String (Root), A, Other, Status);
      Assert (Status = Coyote_Canvas.Store.Ok, "switch releases Canvas lease");
      Open (A, To_String (Root));
      Wait_Status ("Read-only: another window owns this Canvas.");
      Assert (N_Children (Model) = 1 and then not Control ("canvas-new").Get_Sensitive,
              "competing Canvas restores but cannot edit");
      Tree.Get_Selection.Select_Iter (Get_Iter_First (Model));
      Assert (not Control ("canvas-pencil").Get_Sensitive and then
                not Control ("canvas-crop").Get_Sensitive,
              "A selected revision cannot bypass the Canvas writer lease");
      Coyote_Canvas.Store.Release (Other);
      Reset_Agents_From_Task (Frontend);
      Open (A, To_String (Root));
      Wait_Status ("Session Canvas restored.");
      Control ("coyote-canvas-drawing-area").Get_Size_Request (W, H);
      Assert (W = 4 and then H = 3 and then N_Children (Model) = 1,
              "reopened GTK Canvas shows recovered dirty crop");
      declare
         --  A directory cannot be removed as an abandoned temporary file.
         Temp : constant String := To_String (Root) & "/" & A
           & ".canvas/.canvas.tmp";
      begin
         Ada.Directories.Create_Directory (Temp);
         Activate ("save");
         Wait_Status ("Canvas autosave failed. Changes are still in memory.");
         Disk.Load (To_String (Root), A, Saved, Pixels, Status);
         Assert (Status = Coyote_Canvas.Store.Ok and then Rev.Count (Saved) = 1
                 and then Control ("canvas-save").Get_Sensitive,
                 "failed commit retains manifest and enables retry");
         Ada.Directories.Delete_Directory (Temp);
         Activate ("save");
         Wait_Status ("Canvas recovery saved.");
      end;
      Disk.Load (To_String (Root), A, Saved, Pixels, Status);
      Assert (Status = Coyote_Canvas.Store.Ok and then Rev.Count (Saved) = 2
              and then Rev.Revision_Key (Saved, 1) = Key
              and then Rev.Drawing_Key (Saved, 2) = Key,
              "checkpoint after reopen preserves original identity");
      Reset_Agents_From_Task (Frontend);
      Open (B, To_String (Root));
      Wait_Status ("Canvas recovery unavailable; editing is disabled.");
      Assert (not Control ("canvas-new").Get_Sensitive and then
                not Ada.Directories.Exists (To_String (Root) & "/" & B & ".canvas"),
              "a session removed before Canvas opens cannot get a sidecar");
      Frontend.Request_Shutdown;
      Main_Window (Frontend).Destroy;
      Ada.Directories.Delete_Tree (To_String (Root));
   exception
      when others =>
         if Main_Window (Frontend) /= null then
            Frontend.Request_Shutdown;
            Main_Window (Frontend).Destroy;
         end if;
         if Length (Root) > 0 then
            Ada.Directories.Delete_Tree (To_String (Root));
         end if;
         raise;
   end Test_Canvas_Session_Recovery;

   package Coyote_App_Frontend_GUI_Caller is new AUnit.Test_Caller
     (Coyote_App_Frontend_GUI_Tests.Test);

   procedure Test_Canvas_Agent_Import (T : in out Test) is
      use Ada.Directories;
      use Ada.Real_Time;
      use Ada.Strings.Unbounded;
      use Coyote_App.Frontend.GUI.Testing;
      use type System.Address;
      use type Coyote_Canvas.Store.Result;
      use type LLM.Tools.Shell.Execution_Status;
      package Importer renames Coyote_Canvas.Import_Service;
      package Disk renames Coyote_Canvas.Store.Workspaces;
      package Rev renames Coyote_Canvas.Revisions;

      A : constant String := "55be8400-e29b-41d4-a716-446655440000";
      B : constant String := "55be8400-e29b-41d4-a716-446655440001";
      Frontend : Coyote_App.Frontend.GUI.Instance;
      Target : Importer.Endpoint;
      W : Rev.Workspace;
      Pixels : Disk.Raster_Set;
      Status : Coyote_Canvas.Store.Result;
      Root : Unbounded_String;
      Pattern : String := "/tmp/coyote-canvas-agent-XXXXXX" & ASCII.NUL;
      Runtime_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("XDG_RUNTIME_DIR");
      Old_Runtime : constant String :=
        Ada.Environment_Variables.Value ("XDG_RUNTIME_DIR", "");
      CLI : constant String := GNAT.OS_Lib.Normalize_Pathname
        (Containing_Directory (Coyote_Utils.Active_Executable_Path)
         & "/../../bin/coyote");

      function Make_Directory (P : System.Address) return System.Address
        with Import, Convention => C, External_Name => "mkdtemp";

      procedure Put_File (Name, Text : String) is
         File : Ada.Text_IO.File_Type;
      begin
         Ada.Text_IO.Create (File, Ada.Text_IO.Out_File,
                             To_String (Root) & "/" & Name);
         Ada.Text_IO.Put_Line (File, Text);
         Ada.Text_IO.Close (File);
      end Put_File;

      function Invoke (Target : Importer.Endpoint; Operands : String;
                       Success : Boolean) return String is
         Args : constant GNATCOLL.JSON.JSON_Value := GNATCOLL.JSON.Create_Object;
         Output, Media : Unbounded_String;
         Failed : Boolean := True;
         Outcome : LLM.Tools.Shell.Execution_Status;
         task Run is
            entry Start;
         end Run;
         task body Run is
         begin
            accept Start do
               null;
            end Start;
            LLM.Tools.Shell.Execute_With_Status
              (GNATCOLL.JSON.Write (Args), Output, Media, Failed, Outcome,
               Canvas_Target => Target);
         end Run;
         Deadline : constant Time := Clock + Seconds (15);
      begin
         Args.Set_Field ("command", "cd " & Coyote_Utils.Shell_Quote
           (To_String (Root)) & " && " & Coyote_Utils.Shell_Quote (CLI)
           & " canvas add -- " & Operands);
         Args.Set_Field ("timeout", Integer (12));
         Run.Start;
         Await_Exit : while not Run'Terminated loop
            Drain_Events;
            Assert (Clock < Deadline, "shell import test deadline");
            delay 0.01;
         end loop Await_Exit;
         Assert ((not Failed and then Outcome = LLM.Tools.Shell.Completed) =
                 Success, "unexpected shell result: " & To_String (Output));
         return To_String (Output);
      end Invoke;

      procedure Cleanup is
      begin
         if Main_Window (Frontend) /= null then
            Frontend.Request_Shutdown;
            Main_Window (Frontend).Destroy;
         end if;
         if Runtime_Was_Set then
            Ada.Environment_Variables.Set ("XDG_RUNTIME_DIR", Old_Runtime);
         else
            Ada.Environment_Variables.Clear ("XDG_RUNTIME_DIR");
         end if;
         if Length (Root) /= 0 then
            Delete_Tree (To_String (Root));
         end if;
      end Cleanup;
   begin
      if not T.Display_Available then
         return;
      end if;
      Assert (Exists (CLI), "build the development CLI before running this test");
      Assert (Make_Directory (Pattern'Address) /= System.Null_Address,
              "create private fixture runtime directory");
      Root := To_Unbounded_String (Pattern (1 .. Pattern'Last - 1));
      Ada.Environment_Variables.Set ("XDG_RUNTIME_DIR", To_String (Root));
      Put_File (A & ".jsonl", "{}");
      Put_File ("first.svg", "<svg xmlns='http://www.w3.org/2000/svg'"
                & " width='9' height='7'><rect width='9' height='7'"
                & " fill='blue'/></svg>");
      Put_File ("-second.svg", "<svg xmlns='http://www.w3.org/2000/svg'"
                & " width='4' height='3'><rect width='4' height='3'"
                & " fill='red'/></svg>");
      Put_File ("bad.svg", "not an image");
      Frontend.Create ("Canvas shell import test", Pop_Under => True);
      Frontend.Set_Session_Identity
        (A, To_String (Root), To_String (Root) & "/" & A & ".jsonl",
         Enable_Canvas_Import => True);
      Drain_Events;
      Target := Frontend.Canvas_Target (A);
      Assert (Length (Target.Capability) = 64 and then
              Length (Frontend.Canvas_Target (B).Path) = 0,
              "authority bound to the current root UUID");
      declare
         Reply : constant String := Invoke (Target, "first.svg -second.svg", True);
      begin
         Disk.Load (To_String (Root), A, W, Pixels, Status);
         Assert (Status = Coyote_Canvas.Store.Ok and then Rev.Count (W) = 2,
                 "successful shell exit requires a committed Canvas batch");
         Assert (Reply = "first.svg" & ASCII.HT & Rev.Drawing_Key (W, 1)
                 & ASCII.HT & Rev.Revision_Key (W, 1) & ASCII.LF
                 & "-second.svg" & ASCII.HT & Rev.Drawing_Key (W, 2)
                 & ASCII.HT & Rev.Revision_Key (W, 2) & ASCII.LF,
                 "ordered labels and stable IDs match the manifest: " & Reply);
         Assert (Rev.Original_Label (W, 1) = "first.svg" and then
                 Rev.Original_Label (W, 2) = "-second.svg" and then
                 Length (Pixels (1)) = 9 * 7 * 4 and then
                 Length (Pixels (2)) = 4 * 3 * 4 and then Rev.Base (W) = 0,
                 "native-sized Originals do not start or change the draft");
         Assert (Canvas_Window (Frontend) = null, "import does not open Canvas");
      end;
      declare
         Reply : constant String := Invoke (Target, "first.svg bad.svg", False);
      begin
         Assert (Reply'Length > 0, "failed decode reports an error");
      end;
      declare
         Temp : constant String := To_String (Root) & "/" & A
           & ".canvas/.canvas.tmp";
      begin
         Create_Directory (Temp);
         declare
            Reply : constant String := Invoke (Target, "first.svg", False);
         begin
            Assert (Reply'Length > 0, "failed persistence reports an error");
         end;
         Delete_Directory (Temp);
      end;
      Canvas_Item (Frontend).Activate;
      Drain_Events;
      declare
         Tree : constant Gtk.Tree_View.Gtk_Tree_View := Gtk.Tree_View.Gtk_Tree_View
           (Find_Canvas_Widget (Gtk.Widget.Gtk_Widget (Canvas_Window (Frontend)),
                                "coyote-canvas-drawings"));
      begin
         Assert (Gtk.Tree_Model.N_Children (Tree.Get_Model) = 2,
                 "decode and persistence failures add no live rows");
         Assert (Gtk.Tree_Selection.Count_Selected_Rows (Tree.Get_Selection) = 0,
                 "background import does not select a drawing");
      end;
      Reset_Agents_From_Task (Frontend);
      Frontend.Set_Session_Identity (B, Enable_Canvas_Import => True);
      Drain_Events;
      declare
         Reply : constant String := Invoke (Target, "first.svg", False);
      begin
         Assert (Reply'Length > 0 and then not Exists (To_String (Target.Path)),
                 "previous endpoint disappears on reset");
      end;
      declare
         Reply : constant String :=
           Invoke (Frontend.Canvas_Target (B), "first.svg", True);
      begin
         Assert (Reply'Length > 0 and then
                 not Exists (To_String (Root) & "/" & B & ".canvas"),
                 "memory-only import has no durable side effects");
      end;
      Cleanup;
   exception
      when others =>
         Cleanup;
         raise;
   end Test_Canvas_Agent_Import;

   procedure Test_Canvas_Help (T : in out Test) is
      use Ada.Real_Time;
      use Coyote_App.Frontend.GUI.Testing;
      package Env renames Ada.Environment_Variables;
      Frontend : Coyote_App.Frontend.GUI.Instance;
      Canvas : Gtk.Window.Gtk_Window;
      Template : aliased String := "/tmp/coyote-canvas-help-XXXXXX" & ASCII.NUL;
      Root : String renames Template (1 .. Template'Last - 1);
      File : Ada.Text_IO.File_Type;
      Had_Path : constant Boolean := Env.Exists ("PATH");
      Old_Path : constant String := Env.Value ("PATH", "");
      Have_Root, Have_Window : Boolean := False;
      use type System.Address;
      use type Interfaces.C.int;

      function Make_Temp_Directory (Name : System.Address) return System.Address
        with Import, Convention => C, External_Name => "mkdtemp";
      function Chmod (Name : Interfaces.C.char_array; Mode : Interfaces.C.unsigned)
        return Interfaces.C.int
        with Import, Convention => C, External_Name => "chmod";

      function Control (Name : String) return Gtk.Widget.Gtk_Widget is
        (Find_Canvas_Widget (Gtk.Widget.Gtk_Widget (Canvas), Name));

      procedure Activate (Name : String) is
         Item : constant Gtk.Widget.Gtk_Widget := Control ("canvas-" & Name);
      begin
         Assert (Item /= null, "missing Canvas Help action " & Name);
         Gtk.Menu_Item.Gtk_Menu_Item (Item).Activate;
      end Activate;

      procedure Check_Target (Topic : String) is
         By : constant Time := Clock + Seconds (3);
      begin
         while not Ada.Directories.Exists (Root & "/topic") loop
            Assert (Clock < By, "Yelp was not launched for " & Topic);
            delay 0.01;
         end loop;
         Ada.Text_IO.Open (File, Ada.Text_IO.In_File, Root & "/topic");
         Assert (Ada.Text_IO.Get_Line (File) = Topic, "Yelp URI: " & Topic);
         Ada.Text_IO.Close (File);
         Ada.Directories.Delete_File (Root & "/topic");
      end Check_Target;

      procedure Cleanup is
      begin
         if Ada.Text_IO.Is_Open (File) then
            Ada.Text_IO.Close (File);
         end if;
         if Had_Path then
            Env.Set ("PATH", Old_Path);
         else
            Env.Clear ("PATH");
         end if;
         if Have_Window then
            Frontend.Request_Shutdown;
            Main_Window (Frontend).Destroy;
         end if;
         if Have_Root then
            Ada.Directories.Delete_Tree (Root);
         end if;
      end Cleanup;
   begin
      if not T.Display_Available then
         return;
      end if;
      Have_Root := Make_Temp_Directory (Template'Address) /= System.Null_Address;
      Assert (Have_Root, "create private Yelp fixture");
      Ada.Text_IO.Create (File, Ada.Text_IO.Out_File, Root & "/yelp");
      Ada.Text_IO.Put_Line (File, "#!/bin/sh");
      Ada.Text_IO.Put_Line (File, "printf '%s\n' ""$1"" > '" & Root & "/pending'");
      Ada.Text_IO.Put_Line (File, "/bin/mv '" & Root & "/pending' '" & Root & "/topic'");
      Ada.Text_IO.Close (File);
      Assert (Chmod (Interfaces.C.To_C (Root & "/yelp"), 8#700#) = 0,
              "make isolated Yelp fixture executable");
      Env.Set ("PATH", Root);
      Coyote_App.Frontend.GUI.Create (Frontend, "Canvas Help", Pop_Under => True);
      Have_Window := True;
      Canvas_Item (Frontend).Activate;
      Canvas := Canvas_Window (Frontend);
      Activate ("help");
      Check_Target ("help:coyote/canvas");
      Activate ("help-keys");
      Check_Target ("help:coyote/keyboard-shortcuts#canvas");
      Activate ("help-index");
      Check_Target ("help:coyote");
      Activate ("new");
      Gtk.Radio_Button.Gtk_Radio_Button (Control ("canvas-tool-zoom-in"))
        .Clicked;
      Activate ("help-click");
      declare
         Area : constant Gtk.Widget.Gtk_Widget :=
           Control ("coyote-canvas-drawing-area");
         Raw : aliased Gdk.Event.Gdk_Event_Button :=
           (The_Type => Gdk.Event.Button_Press, Window => Area.Get_Window,
            Send_Event => 1, Time => 0, X => 20.0, Y => 20.0, Axes => null,
            State => 0, Button => 1, Device => System.Null_Address,
            X_Root => 20.0, Y_Root => 20.0);
      begin
         Assert (Area.Event (Gdk.Event.To_Event (Raw'Access)),
                 "Click for Help consumes a drawing press");
         Check_Target ("help:coyote/canvas-editing");
         Raw.The_Type := Gdk.Event.Button_Release;
         Assert (not Area.Event (Gdk.Event.To_Event (Raw'Access)) and then
                   not Control ("canvas-undo").Get_Sensitive,
                 "the Help click did not start an ink gesture");
         declare
            W, H : Glib.Gint;
         begin
            Area.Get_Size_Request (W, H);
            Assert (W = 800 and then H = 600 and then
                      Gtk.Radio_Button.Gtk_Radio_Button
                        (Control ("canvas-tool-zoom-in")).Get_Active,
                    "Click for Help preserves the scale and magnifier");
         end;
      end;
      Activate ("help-click");
      declare
         Eraser : constant Gtk.Radio_Button.Gtk_Radio_Button :=
           Gtk.Radio_Button.Gtk_Radio_Button (Control ("canvas-tool-eraser"));
         Raw : aliased Gdk.Event.Gdk_Event_Button :=
           (The_Type => Gdk.Event.Button_Press, Window => Eraser.Get_Window,
            Send_Event => 1, Time => 0, X => 5.0, Y => 5.0, Axes => null,
            State => 0, Button => 1, Device => System.Null_Address,
            X_Root => 5.0, Y_Root => 5.0);
      begin
         Assert (Eraser.Event (Gdk.Event.To_Event (Raw'Access)),
                 "Click for Help consumes a toolbar press");
         Check_Target ("help:coyote/canvas-editing");
         Raw.The_Type := Gdk.Event.Button_Release;
         declare
            Handled : constant Boolean :=
              Eraser.Event (Gdk.Event.To_Event (Raw'Access));
            pragma Unreferenced (Handled);
         begin
            Assert (not Eraser.Get_Active,
                    "Help does not select a different tool");
         end;
      end;
      Env.Set ("PATH", "/dev/null");
      Activate ("help-revisions");
      Assert (Gtk.Label.Get_Text (Gtk.Label.Gtk_Label
                (Control ("coyote-canvas-status"))) =
                  "Unable to open Help: Yelp is not available.",
              "Canvas reports missing Yelp locally");
      Cleanup;
   exception
      when others =>
         Cleanup;
         raise;
   end Test_Canvas_Help;

   procedure Test_Canvas_Attachments (T : in out Test) is
      use Ada.Strings.Unbounded;
      use Coyote_App.Frontend.GUI.Testing;
      use Gtk.Tree_Model;
      use Coyote_GUI.Prompt_Queue;
      Id : constant String := "55be8400-e29b-41d4-a716-446655440000";
      F : Coyote_App.Frontend.GUI.Instance;
      Canvas : Gtk.Window.Gtk_Window;
      Tree : Gtk.Tree_View.Gtk_Tree_View;
      Model : Gtk_Tree_Model;
      It : Item;
      PNG : Unbounded_String;
      Attach : Gtk.Button.Gtk_Button;
      Choice : Gtk.Combo_Box_Text.Gtk_Combo_Box_Text;
      Narrow_Width : constant Glib.Gint := 640;

      function Widget (Name : String; In_Canvas : Boolean := True)
        return Gtk.Widget.Gtk_Widget is
        (Find_Canvas_Widget
           (Gtk.Widget.Gtk_Widget ((if In_Canvas then Canvas else Main_Window (F))),
            Name));

      procedure Activate (Name : String) is
      begin
         Gtk.Menu_Item.Gtk_Menu_Item (Widget ("canvas-" & Name)).Activate;
      end Activate;

      procedure Field (Name, Value : String) is
      begin
         Gtk.GEntry.Gtk_Entry (Widget ("coyote-canvas-crop-" & Name)).Set_Text (Value);
      end Field;

      procedure Click (Name : String) is
      begin
         Gtk.Button.Gtk_Button (Widget (Name, False)).Clicked;
         Drain_Events;
      end Click;

      procedure Check_Actions
        (Width : Glib.Gint; Rejected : Boolean := False)
      is
         use type Ada.Real_Time.Time;
         Win : constant Gtk.Window.Gtk_Window := Main_Window (F);
         Deadline : constant Ada.Real_Time.Time :=
           Ada.Real_Time.Clock + Ada.Real_Time.Seconds (1);

         procedure Check_Button (Name : String) is
            Button : constant Gtk.Widget.Gtk_Widget :=
              Widget ("canvas-attachment-" & Name, False);
            X, Y, Minimum, Natural_Width : Glib.Gint;
            Translated : Boolean;
         begin
            Button.Translate_Coordinates (Win, 0, 0, X, Y, Translated);
            Button.Get_Preferred_Width (Minimum, Natural_Width);
            Assert (Translated and then Button.Is_Visible
                    and then Button.Get_Allocated_Width >= Natural_Width
                    and then X >= 0 and then Y >= 0
                    and then X + Button.Get_Allocated_Width <= Width
                    and then Y + Button.Get_Allocated_Height <=
                      Win.Get_Allocated_Height,
                    "Attachment button fits at" & Width'Image & ": " & Name);
         end Check_Button;
      begin
         Win.Resize (Width, 700);
         loop
            Drain_Events;
            exit when Win.Get_Allocated_Width = Width
              or else Ada.Real_Time.Clock >= Deadline;
            delay 0.01;
         end loop;
         Win.Check_Resize;
         Assert (Win.Get_Allocated_Width = Width,
                 "Attachment row permits width" & Width'Image & "; got" &
                   Win.Get_Allocated_Width'Image);
         Check_Button ("up");
         Check_Button ("down");
         Check_Button ("remove");
         Check_Button ("show");
         if Rejected then
            Check_Button ("restore");
         else
            Assert (not Widget ("canvas-attachment-restore", False).Get_Visible,
                    "Restore Draft does not take space in the normal row");
         end if;
      end Check_Actions;
   begin
      if not T.Display_Available then
         return;
      end if;
      F.Create ("Canvas attachment test", Pop_Under => True);
      F.Set_Session_Identity (Id);
      Drain_Events;
      Canvas_Item (F).Activate;
      Canvas := Canvas_Window (F);
      Tree := Gtk.Tree_View.Gtk_Tree_View (Widget ("coyote-canvas-drawings"));
      Model := Tree.Get_Model;
      Assert (Widget ("canvas-attach-button") /= null,
              "Canvas has a footer Attach button");
      Attach := Gtk.Button.Gtk_Button (Widget ("canvas-attach-button"));
      Drain_Events;
      Check_Footer : declare
         X, Y : Glib.Gint;
         Translated : Boolean;
      begin
         Attach.Translate_Coordinates (Canvas, 0, 0, X, Y, Translated);
         Assert (Translated and then Attach.Get_Visible
                 and then Attach.Get_Label = "Attach"
                 and then Canvas.Get_Allocated_Width - X -
                   Attach.Get_Allocated_Width in 0 .. 16
                 and then Canvas.Get_Allocated_Height - Y -
                   Attach.Get_Allocated_Height in 0 .. 16,
                 "Attach is visible in the bottom-right corner");
      end Check_Footer;
      Assert (not Attach.Get_Sensitive, "Empty workspace dims Attach");
      Activate ("new");
      Assert (Attach.Get_Sensitive, "A new drawing enables Attach");
      Gtk.Check_Menu_Item.Gtk_Check_Menu_Item
        (Widget ("canvas-markup")).Set_Active (False);
      Assert (not Attach.Get_Sensitive, "Hidden markup dims Attach");
      Gtk.Check_Menu_Item.Gtk_Check_Menu_Item
        (Widget ("canvas-markup")).Set_Active (True);
      Activate ("crop");
      Assert (not Attach.Get_Sensitive
              and then not Widget ("canvas-attach").Get_Sensitive,
              "Pending crop dims both Attach controls");
      Field ("x", "3");
      Field ("y", "4");
      Field ("width", "7");
      Field ("height", "5");
      Activate ("apply");
      Activate ("attach");
      Assert (Attachment_Count (F) = 1, "working copy is checkpointed and staged");
      Choice := Gtk.Combo_Box_Text.Gtk_Combo_Box_Text
        (Widget ("canvas-attachment-choice", False));
      Check_Long_Label : declare
         Long_Label : constant String := "[Image 2: " & (1 .. 240 => 'W')
           & ", 800 x 600]  9b291635-2110-4e57-a6db-380fba522ca5";
         Narrow_Choice, Wide_Choice : Glib.Gint;
      begin
         Choice.Append_Text (Long_Label);
         Choice.Set_Active (1);
         Check_Actions (Narrow_Width);
         Narrow_Choice := Choice.Get_Allocated_Width;
         Assert (Choice.Get_Active_Text = Long_Label
                 and then Choice.Get_Tooltip_Text = Long_Label,
                 "The picker retains and exposes the full name and revision");
         Check_Actions (1_100);
         Wide_Choice := Choice.Get_Allocated_Width;
         Assert (Wide_Choice > Narrow_Choice,
                 "Extra width goes to the attachment picker");
         Choice.Remove (1);
         Choice.Set_Active (0);
         Assert (Choice.Get_Tooltip_Text = Choice.Get_Active_Text,
                 "The tooltip follows the attachment selection");
         Check_Actions (Narrow_Width);
      end Check_Long_Label;
      Activate ("fit");
      declare
         Area : constant Gtk.Widget.Gtk_Widget :=
           Widget ("coyote-canvas-drawing-area");
         Button : constant Gtk.Radio_Button.Gtk_Radio_Button :=
           Gtk.Radio_Button.Gtk_Radio_Button (Widget ("canvas-tool-zoom-out"));
         Raw : aliased Gdk.Event.Gdk_Event_Button :=
           (The_Type => Gdk.Event.Button_Press, Window => Area.Get_Window,
            Send_Event => 1, Time => 0, X => 4.0, Y => 4.0, Axes => null,
            State => 0, Button => 1, Device => System.Null_Address,
            X_Root => 4.0, Y_Root => 4.0);
      begin
         Button.Clicked;
         Assert (Button.Get_Active and then
                   Area.Event (Gdk.Event.To_Event (Raw'Access)),
                 "Zoom an attachable revision with the toolbar");
         Canvas.Check_Resize;
         Drain_Events;
      end;
      Tree.Get_Selection.Select_Iter (Get_Iter_From_String (Model, "0"));
      Activate ("draft");
      Widget ("coyote-canvas-drawing-area").Grab_Focus;
      Attach.Grab_Focus;
      Assert (Canvas.Get_Focus = Gtk.Widget.Gtk_Widget (Attach)
              and then Gtk.Widget.Activate (Gtk.Widget.Gtk_Widget (Attach)),
              "Attach is keyboard-focusable and activatable");
      Wait_For_Draft : declare
         use type Ada.Real_Time.Time;
         Deadline : constant Ada.Real_Time.Time :=
           Ada.Real_Time.Clock + Ada.Real_Time.Seconds (1);
      begin
         while Attachment_Count (F) /= 2
           and then Ada.Real_Time.Clock < Deadline
         loop
            delay 0.01;
            Drain_Events;
         end loop;
      end Wait_For_Draft;
      Assert (Attachment_Count (F) = 2,
              "Activating Attach from the drawing stages the draft");
      Activate ("undo");
      Activate ("new");
      Tree.Get_Selection.Select_Iter (Get_Iter_From_String (Model, "1"));
      Tree.Get_Selection.Select_Iter (Get_Iter_From_String (Model, "0"));
      Tree.Grab_Focus;
      Attach.Clicked;
      Assert (Attachment_Count (F) = 4,
              "Clicking Attach stages selected revisions in one batch");
      Choice.Set_Active (2);
      Click ("canvas-attachment-up");
      Click ("canvas-attachment-up");
      Click_Send (F);
      Drain_Events;
      Assert (Attachment_Count (F) = 4, "unsupported model retains draft");
      F.Canvas_Model (True);
      Drain_Events;
      Click_Send (F);
      It := F.Read_Item;
      Assert (It.Kind = Canvas_Prompt and then Length (It.Canvas_Text) = 0
             and then Natural (It.Images.Length) = 4 and then It.Canvas_Session = Id,
              "image-only Send hands off a complete, session-scoped prompt");
      Assert (It.Images (1).Width = 800 and then It.Images (2).Width = 7
              and then It.Images (2).Height = 5 and then It.Images (4).Width = 800
              and then It.Images (1).Drawing_Id = It.Images (2).Drawing_Id
              and then It.Images (4).Drawing_Id /= It.Images (1).Drawing_Id,
              "tree order, manual reorder and frozen pre-undo crop are preserved");
      Assert (It.Images (3).Width = 7 and then It.Images (3).Height = 5
                and then It.Images (2).Revision_Id = It.Images (3).Revision_Id
                and then It.Images (2).PNG = It.Images (3).PNG,
              "Button and menu stage the draft, not the selected Original");
      PNG := It.Images (2).PNG;
      F.Canvas_Prompt_Result (Id, It.Request_Id, False);
      Drain_Events;
      Check_Actions (Narrow_Width, Rejected => True);
      Click ("canvas-attachment-restore");
      Click_Send (F);
      It := F.Read_Item;
      Assert (It.Images (2).PNG = PNG, "rejected prompt restores exact PNG bytes");
      F.Begin_Image_Request ("", It.Images);
      F.Canvas_Prompt_Result (Id, It.Request_Id, True);
      Drain_Events;
      Assert (Attachment_Count (F) = 0 and then
              Widget ("coyote-user-image-show", False) /= null,
              "successful send clears staging and presents a revision action");
      Click ("coyote-user-image-show");
      Assert (Canvas.Get_Visible, "recorded revision can be opened in Canvas");
      Assert (Widget ("canvas-crop").Get_Sensitive and then
                not Widget ("canvas-save").Get_Sensitive,
              "A revealed revision can be edited but is not yet dirty");
      Activate ("crop");
      Field ("x", "10");
      Field ("width", "12");
      Field ("height", "13");
      Activate ("apply");
      Activate ("save");
      Assert (Get_Iter_From_String (Model, "0:1") /= Null_Iter and then
                Attachment_Count (F) = 0,
              "Direct crop of the revealed Original saves a new branch");
      F.Request_Shutdown;
      Main_Window (F).Destroy;
   exception
      when others =>
         if Main_Window (F) /= null then
            F.Request_Shutdown;
            Main_Window (F).Destroy;
         end if;
         raise;
   end Test_Canvas_Attachments;

   procedure Test_Send_Image_Steering (T : in out Test) is
      use Ada.Strings.Unbounded;
      use Coyote_App.Frontend.GUI.Testing;
      Id : constant String := "55be8400-e29b-41d4-a716-446655440001";
      F : Coyote_App.Frontend.GUI.Instance;
      Canvas : Gtk.Window.Gtk_Window;
      Attach : Gtk.Button.Gtk_Button;
      Root_Run : access LLM.Steering.Inbox;
      Messages : LLM.Steering.Message_List;
      Request_Id : Unbounded_String;

      function Widget (Name : String; In_Canvas : Boolean := True)
        return Gtk.Widget.Gtk_Widget is
        (Find_Canvas_Widget
           (Gtk.Widget.Gtk_Widget
              ((if In_Canvas then Canvas else Main_Window (F))),
            Name));

      procedure Wait_For_Attachments (Count : Natural) is
         use type Ada.Real_Time.Time;
         Deadline : constant Ada.Real_Time.Time :=
           Ada.Real_Time.Clock + Ada.Real_Time.Seconds (1);
      begin
         while Attachment_Count (F) /= Count
           and then Ada.Real_Time.Clock < Deadline
         loop
            delay 0.01;
            Drain_Events;
         end loop;
      end Wait_For_Attachments;
   begin
      if not T.Display_Available then
         return;
      end if;
      F.Create ("image steering test", Pop_Under => True);
      F.Set_Session_Identity (Id);
      F.Canvas_Model (True);
      Drain_Events;
      Canvas_Item (F).Activate;
      Canvas := Canvas_Window (F);
      Gtk.Menu_Item.Gtk_Menu_Item
        (Widget ("canvas-new")).Activate;
      Drain_Events;
      Attach := Gtk.Button.Gtk_Button (Widget ("canvas-attach-button"));
      Assert (Attach.Get_Sensitive, "a new drawing is attachable");
      Attach.Clicked;
      Wait_For_Attachments (1);
      Assert (Attachment_Count (F) = 1, "the drawing is staged");

      Root_Run := F.Steering_Inbox;
      Root_Run.Open_Run;
      Set_Prompt (F, "look at this");
      Click_Send (F);
      Await_Steering (Root_Run, Messages);
      Assert (Natural (Messages.Length) = 1
              and then To_String (Messages.First_Element.Text) =
                "look at this"
              and then Natural (Messages.First_Element.Images.Length) = 1,
              "busy Send carries text and images into the steering inbox");
      Request_Id := Messages.First_Element.Request_Id;
      F.Report_Steering (To_String (Request_Id), LLM.Steering.Applied);
      Drain_Events;
      Assert (Attachment_Count (F) = 0 and then Prompt_Text (F) = "",
              "an applied image steer clears the submitted draft");

      Attach.Clicked;
      Wait_For_Attachments (1);
      Root_Run.Open_Run;
      Set_Prompt (F, "reject this");
      Click_Send (F);
      Await_Steering (Root_Run, Messages);
      Assert (Natural (Messages.Length) = 1
              and then Natural (Messages.First_Element.Images.Length) = 1,
              "the second busy Send also steers");
      Request_Id := Messages.First_Element.Request_Id;
      F.Report_Steering
        (To_String (Request_Id), LLM.Steering.Rejected, "test rejection");
      Drain_Events;
      Assert (Attachment_Count (F) = 1,
              "a rejected image steer retains its attachments");
      Attach.Clicked;
      Wait_For_Attachments (2);
      Assert (Attachment_Count (F) = 2,
              "rejected image steering unlocks attachment editing");
      F.Request_Shutdown;
      Main_Window (F).Destroy;
   exception
      when others =>
         if Main_Window (F) /= null then
            F.Request_Shutdown;
            Main_Window (F).Destroy;
         end if;
         raise;
   end Test_Send_Image_Steering;

   procedure Test_Canvas_Finger_Drawing (T : in out Test) is
      use Coyote_App.Frontend.GUI.Testing;
      use Gtk.Tree_Model;
      use type Gdk.Pixbuf.Rgb_Record;
      Frontend : Coyote_App.Frontend.GUI.Instance;
      Canvas : Gtk.Window.Gtk_Window;
      Area : Gtk.Widget.Gtk_Widget;
      Tree : Gtk.Tree_View.Gtk_Tree_View;
      Scroll : Gtk.Scrolled_Window.Gtk_Scrolled_Window;
      Toggle : Gtk.Check_Menu_Item.Gtk_Check_Menu_Item;
      Blue_Ink : constant Gdk.Pixbuf.Rgb_Record := (0, 0, 255);
      First_Contact, Second_Contact : aliased Integer := 0;

      function Control (Name : String) return Gtk.Widget.Gtk_Widget is
         Item : constant Gtk.Widget.Gtk_Widget :=
           Find_Canvas_Widget (Gtk.Widget.Gtk_Widget (Canvas), Name);
      begin
         Assert (Item /= null, "Missing Canvas control: " & Name);
         return Item;
      end Control;

      procedure Activate (Name : String) is
      begin
         Gtk.Menu_Item.Gtk_Menu_Item (Control ("canvas-" & Name)).Activate;
      end Activate;

      procedure Touch
        (Kind : Gdk.Event.Gdk_Event_Type; X, Y : Glib.Gdouble;
         Contact : System.Address)
      is
         Seat : constant Gdk.Seat.Gdk_Seat := Gdk.Seat.Gdk_Seat
           (Area.Get_Display.Get_Default_Seat);
         function New_Event (Kind : Gdk.Event.Gdk_Event_Type)
           return Gdk.Event.Gdk_Event
           with Import, Convention => C, External_Name => "gdk_event_new";
         procedure Set_Device (Event : Gdk.Event.Gdk_Event;
                               Device : System.Address)
           with Import, Convention => C, External_Name => "gdk_event_set_device";
         procedure Set_Source_Device (Event : Gdk.Event.Gdk_Event;
                                      Device : System.Address)
           with Import, Convention => C,
             External_Name => "gdk_event_set_source_device";
         Event : constant Gdk.Event.Gdk_Event := New_Event (Kind);
         Raw : Gdk.Event.Gdk_Event_Touch
           with Import, Address => Gdk.Event.To_Address (Event);
         Device : constant System.Address := Seat.Get_Pointer.Get_Object;
         Actual : Boolean;
      begin
         Gdk.Window.Ref (Area.Get_Window);
         Raw := (The_Type => Kind, Window => Area.Get_Window,
            Send_Event => 1, Time => 0, X => X, Y => Y, Axes => null,
            State => 0, Sequence => Gdk.Event.Gdk_Event_Sequence
              (Glib.C_Proxy'(Glib.To_Proxy (Contact))),
            Emulating_Pointer => False, Device => Device,
            X_Root => X, Y_Root => Y);
         Set_Device (Event, Device);
         Set_Source_Device (Event, Device);
         Actual := Area.Event (Event);
         Gdk.Event.Free (Event);
         Assert (Actual, "Canvas consumes touch event: " & Kind'Image);
      end Touch;

      procedure Foreign_Release is
         Raw : aliased Gdk.Event.Gdk_Event_Button :=
           (The_Type => Gdk.Event.Button_Release, Window => Area.Get_Window,
            Send_Event => 1, Time => 0, X => 80.0, Y => 80.0, Axes => null,
            State => 0, Button => 1, Device => System.Null_Address,
            X_Root => 80.0, Y_Root => 80.0);
      begin
         Assert (not Area.Event (Gdk.Event.To_Event (Raw'Access)),
                 "A pointer release cannot finish a finger stroke");
      end Foreign_Release;

      procedure Check_Pixel
        (X, Y : Glib.Gint; Expected : Gdk.Pixbuf.Rgb_Record)
      is
         Surface : constant Cairo.Cairo_Surface := Cairo.Image_Surface.Create
           (Cairo.Image_Surface.Cairo_Format_RGB24, 96, 96);
         Context : constant Cairo.Cairo_Context := Cairo.Create (Surface);
         Sample : Gdk.Pixbuf.Gdk_Pixbuf;
         Actual : Gdk.Pixbuf.Rgb_Record;
      begin
         Canvas.Check_Resize;
         Drain_Events;
         Area.Draw (Context);
         Cairo.Destroy (Context);
         Sample := Gdk.Pixbuf.Get_From_Surface (Surface, X, Y, 1, 1);
         Actual := Gdk.Pixbuf.Get_Pixels (Sample) (0);
         Sample.Unref;
         Cairo.Surface_Destroy (Surface);
         Assert (Actual = Expected, "Finger ink pixel:" & X'Image & Y'Image);
      end Check_Pixel;
   begin
      if not T.Display_Available then
         return;
      end if;
      Frontend.Create ("Canvas finger drawing", Pop_Under => True);
      Canvas_Item (Frontend).Activate;
      Canvas := Canvas_Window (Frontend);
      Area := Control ("coyote-canvas-drawing-area");
      Scroll := Gtk.Scrolled_Window.Gtk_Scrolled_Window
        (Control ("coyote-canvas-viewport"));
      Toggle := Gtk.Check_Menu_Item.Gtk_Check_Menu_Item
        (Control ("canvas-edit-with-finger"));
      Assert
        (Gtk.Menu_Item.Gtk_Menu_Item (Toggle).Get_Label = "Edit with _Finger",
         "The shared finger-edit toggle has the expected mnemonic label");
      Tree := Gtk.Tree_View.Gtk_Tree_View (Control ("coyote-canvas-drawings"));
      Activate ("new");
      Tree.Get_Selection.Select_Iter (Get_Iter_First (Tree.Get_Model));
      Drain_Events;
      Assert (not Toggle.Get_Active and then Scroll.Get_Kinetic_Scrolling,
              "Finger mode defaults off with touch scrolling available");
      Touch (Gdk.Event.Touch_Begin, 30.0, 30.5, First_Contact'Address);
      Touch (Gdk.Event.Touch_End, 60.0, 30.5, First_Contact'Address);
      Assert (not Control ("canvas-undo").Get_Sensitive,
              "An opted-out touch doesn't add ink");

      Choose_Pencil_Color
        (Gtk.Color_Button.Gtk_Color_Button (Control ("canvas-pencil-color")),
         (0.0, 0.0, 1.0, 1.0));
      Toggle.Set_Active (True);
      Assert (not Scroll.Get_Kinetic_Scrolling,
              "Finger Pencil suppresses scroller gesture capture");
      Touch (Gdk.Event.Touch_Begin, 30.0, 30.5, First_Contact'Address);
      Touch (Gdk.Event.Touch_Update, 45.0, 30.5, First_Contact'Address);
      Touch (Gdk.Event.Touch_Begin, 20.0, 65.5, Second_Contact'Address);
      Touch (Gdk.Event.Touch_Update, 50.0, 65.5, Second_Contact'Address);
      Foreign_Release;
      Assert (not Control ("canvas-save").Get_Sensitive and then
                not Control ("canvas-undo").Get_Sensitive and then
                not Control ("canvas-fit").Get_Sensitive,
              "Live finger ink is only a view overlay");
      Check_Pixel (40, 30, Blue_Ink);
      Touch (Gdk.Event.Touch_End, 60.0, 30.5, First_Contact'Address);
      Touch (Gdk.Event.Touch_Update, 55.0, 65.5, Second_Contact'Address);
      Touch (Gdk.Event.Touch_End, 65.0, 65.5, Second_Contact'Address);
      Check_Pixel (55, 30, Blue_Ink);
      Check_Pixel (55, 29, Blue_Ink);
      Check_Pixel (55, 31, Blue_Ink);
      Check_Pixel (55, 28, (255, 255, 255));
      Check_Pixel (55, 32, (255, 255, 255));
      Check_Pixel (45, 65, (255, 255, 255));
      Activate ("undo");
      Assert (not Control ("canvas-undo").Get_Sensitive,
              "One touch stroke is one undo operation");
      Check_Pixel (55, 30, (255, 255, 255));
      Activate ("redo");
      Check_Pixel (55, 30, Blue_Ink);

      Activate ("zoom-in");
      Canvas.Check_Resize;
      Drain_Events;
      Touch (Gdk.Event.Touch_Begin, 37.5, 63.125, First_Contact'Address);
      Touch (Gdk.Event.Touch_End, 75.0, 63.125, First_Contact'Address);
      Activate ("actual");
      Check_Pixel (55, 50, Blue_Ink);
      Check_Pixel (55, 49, Blue_Ink);
      Check_Pixel (55, 48, (255, 255, 255));

      Touch (Gdk.Event.Touch_Begin, 30.0, 70.5, First_Contact'Address);
      Touch (Gdk.Event.Touch_Update, 60.0, 70.5, First_Contact'Address);
      Touch (Gdk.Event.Touch_Cancel, 60.0, 70.5, First_Contact'Address);
      Touch (Gdk.Event.Touch_End, 60.0, 70.5, First_Contact'Address);
      Check_Pixel (55, 70, (255, 255, 255));
      Touch (Gdk.Event.Touch_Begin, 55.0, 70.5, First_Contact'Address);
      Toggle.Set_Active (False);
      Toggle.Set_Active (True);
      Touch (Gdk.Event.Touch_End, 60.0, 70.5, First_Contact'Address);
      Check_Pixel (55, 70, (255, 255, 255));
      Activate ("eraser");
      Assert (not Scroll.Get_Kinetic_Scrolling,
              "Enabled finger eraser suppresses kinetic scrolling");
      Touch (Gdk.Event.Touch_Begin, 55.0, 30.5, First_Contact'Address);
      Touch (Gdk.Event.Touch_End, 55.0, 30.5, First_Contact'Address);
      Check_Pixel (55, 30, (255, 255, 255));
      Activate ("undo");
      Check_Pixel (55, 30, Blue_Ink);
      Activate ("pencil");
      Gtk.Check_Menu_Item.Gtk_Check_Menu_Item
        (Control ("canvas-markup")).Set_Active (False);
      Assert (Scroll.Get_Kinetic_Scrolling, "Hidden markup doesn't draw");
      Gtk.Check_Menu_Item.Gtk_Check_Menu_Item
        (Control ("canvas-markup")).Set_Active (True);
      Activate ("eraser");
      Toggle.Set_Active (False);
      Assert (Scroll.Get_Kinetic_Scrolling,
              "Disabled finger eraser preserves touch scrolling");
      Touch (Gdk.Event.Touch_Begin, 55.0, 30.5, First_Contact'Address);
      Touch (Gdk.Event.Touch_End, 55.0, 30.5, First_Contact'Address);
      Check_Pixel (55, 30, Blue_Ink);
      Toggle.Set_Active (True);
      Assert (not Scroll.Get_Kinetic_Scrolling,
              "Finger eraser suppresses kinetic scrolling");
      Touch (Gdk.Event.Touch_Begin, 45.0, 30.5, First_Contact'Address);
      Touch (Gdk.Event.Touch_Update, 55.0, 30.5, First_Contact'Address);
      Assert (not Control ("canvas-save").Get_Sensitive and then
                not Control ("canvas-attach").Get_Sensitive and then
                Get_Iter_From_String (Tree.Get_Model, "0:0:0") = Null_Iter,
              "Live finger erasure cannot save, attach, or create a revision");
      Check_Pixel (55, 30, (255, 255, 255));
      Touch (Gdk.Event.Touch_Cancel, 55.0, 30.5, First_Contact'Address);
      Check_Pixel (55, 30, Blue_Ink);

      Activate ("zoom-in");
      Canvas.Check_Resize;
      Drain_Events;
      Touch (Gdk.Event.Touch_Begin, 56.25, 38.125, First_Contact'Address);
      Touch (Gdk.Event.Touch_Update, 68.75, 38.125, First_Contact'Address);
      Touch (Gdk.Event.Touch_Begin, 68.75, 63.125, Second_Contact'Address);
      Foreign_Release;
      Touch (Gdk.Event.Touch_End, 68.75, 38.125, First_Contact'Address);
      Touch (Gdk.Event.Touch_Update, 70.0, 63.125, Second_Contact'Address);
      Touch (Gdk.Event.Touch_End, 71.25, 63.125, Second_Contact'Address);
      Activate ("actual");
      Check_Pixel (55, 50, Blue_Ink);
      Check_Pixel (55, 30, (255, 255, 255));
      Check_Pixel (38, 30, (255, 255, 255));
      Check_Pixel (36, 30, Blue_Ink);
      Check_Pixel (30, 30, Blue_Ink);
      Activate ("undo");
      Check_Pixel (55, 30, Blue_Ink);
      Check_Pixel (38, 30, Blue_Ink);
      Check_Pixel (55, 50, Blue_Ink);
      Check_Pixel (30, 30, Blue_Ink);
      Activate ("redo");
      Assert (not Control ("canvas-redo").Get_Sensitive,
              "One redo restores the finger erase gesture");
      Check_Pixel (55, 30, (255, 255, 255));
      Touch (Gdk.Event.Touch_Begin, 30.0, 30.5, First_Contact'Address);
      Touch (Gdk.Event.Touch_Update, 35.0, 30.5, First_Contact'Address);
      Touch (Gdk.Event.Touch_Cancel, 35.0, 30.5, First_Contact'Address);
      Touch (Gdk.Event.Touch_End, 35.0, 30.5, First_Contact'Address);
      Check_Pixel (30, 30, Blue_Ink);
      Touch (Gdk.Event.Touch_Begin, 30.0, 30.5, First_Contact'Address);
      Toggle.Set_Active (False);
      Touch (Gdk.Event.Touch_End, 35.0, 30.5, First_Contact'Address);
      Check_Pixel (30, 30, Blue_Ink);
      Assert (Scroll.Get_Kinetic_Scrolling,
              "Disabling finger editing restores touch scrolling");
      Toggle.Set_Active (True);
      Activate ("pencil");
      Touch (Gdk.Event.Touch_Begin, 55.0, 70.5, First_Contact'Address);
      Activate ("close");
      Canvas_Item (Frontend).Activate;
      Assert (Toggle.Get_Active, "Hiding Canvas keeps the session setting");
      Touch (Gdk.Event.Touch_End, 60.0, 70.5, First_Contact'Address);
      Check_Pixel (55, 70, (255, 255, 255));
      Activate ("save");
      Assert (Get_Iter_From_String (Tree.Get_Model, "0:0") /= Null_Iter,
              "Direct finger drawing on the Original saves a child");
      Tree.Get_Selection.Select_Iter
        (Get_Iter_From_String (Tree.Get_Model, "0:0"));
      Check_Pixel (30, 30, Blue_Ink);
      Activate ("eraser");
      Touch (Gdk.Event.Touch_Begin, 25.0, 30.5, First_Contact'Address);
      Touch (Gdk.Event.Touch_Update, 35.0, 30.5, First_Contact'Address);
      Check_Pixel (30, 30, (255, 255, 255));
      Touch (Gdk.Event.Touch_Cancel, 35.0, 30.5, First_Contact'Address);
      Check_Pixel (30, 30, Blue_Ink);
      Assert
        (Get_Iter_From_String (Tree.Get_Model, "0:0:0") = Null_Iter
         and then Tree.Get_Selection.Iter_Is_Selected
           (Get_Iter_From_String (Tree.Get_Model, "0:0")),
         "Canceled erase restores the selected revision without a branch");
      Activate ("eraser");
      Touch (Gdk.Event.Touch_Begin, 30.0, 30.5, First_Contact'Address);
      Touch (Gdk.Event.Touch_End, 30.0, 30.5, First_Contact'Address);
      Check_Pixel (30, 30, (255, 255, 255));
      Activate ("save");
      Assert (Get_Iter_From_String (Tree.Get_Model, "0:0:0") /= Null_Iter,
              "Finger erasing saves a child of the selected revision");
      Tree.Get_Selection.Unselect_All;
      Tree.Get_Selection.Select_Iter
        (Get_Iter_From_String (Tree.Get_Model, "0:0"));
      Check_Pixel (30, 30, Blue_Ink);
      Reset_Agents_From_Task (Frontend);
      Drain_Events;
      Assert (not Toggle.Get_Active and then Scroll.Get_Kinetic_Scrolling,
              "Session reset clears the opt-in");
      Frontend.Request_Shutdown;
      Main_Window (Frontend).Destroy;
   exception
      when others =>
         if Main_Window (Frontend) /= null then
            Frontend.Request_Shutdown;
            Main_Window (Frontend).Destroy;
         end if;
         raise;
   end Test_Canvas_Finger_Drawing;

   procedure Test_Canvas_Pad_Undo (T : in out Test) is
      use Coyote_App.Frontend.GUI.Testing;
      use Interfaces.C.Strings;
      use type System.Address;
      use type Gdk.Pixbuf.Rgb_Record;
      Frontend : Coyote_App.Frontend.GUI.Instance;
      Canvas : Gtk.Window.Gtk_Window;
      Area : Gtk.Widget.Gtk_Widget;
      Swatch : Gtk.Color_Button.Gtk_Color_Button;
      Have_Window : Boolean := False;
      White : constant Gdk.Pixbuf.Rgb_Record := (255, 255, 255);
      Ink   : constant Gdk.Pixbuf.Rgb_Record := (13, 13, 13);
      Pen, Pad, Foreign : System.Address := System.Null_Address;

      function New_Device
        (Typ : Glib.GType; Count : Glib.Guint; Names, Values : System.Address)
         return System.Address
        with Import, Convention => C,
          External_Name => "g_object_new_with_properties";
      function Source_Type return Glib.GType
        with Import, Convention => C,
          External_Name => "gdk_input_source_get_type";
      procedure Unref_Device (Device : System.Address)
        with Import, Convention => C, External_Name => "g_object_unref";

      function Control (Name : String) return Gtk.Widget.Gtk_Widget is
      begin
         return Find_Canvas_Widget (Gtk.Widget.Gtk_Widget (Canvas), Name);
      end Control;

      procedure Activate (Name : String) is
      begin
         Gtk.Menu_Item.Gtk_Menu_Item (Control ("canvas-" & Name)).Activate;
      end Activate;

      procedure Check_Pixel
        (Expected : Gdk.Pixbuf.Rgb_Record; At_X, At_Y : Glib.Gint)
      is
         Surface : constant Cairo.Cairo_Surface := Cairo.Image_Surface.Create
           (Cairo.Image_Surface.Cairo_Format_RGB24, 64, 64);
         Context : constant Cairo.Cairo_Context := Cairo.Create (Surface);
         Sample : Gdk.Pixbuf.Gdk_Pixbuf;
         Actual : Gdk.Pixbuf.Rgb_Record;
      begin
         Canvas.Check_Resize;
         Drain_Events;
         Area.Draw (Context);
         Cairo.Destroy (Context);
         Sample := Gdk.Pixbuf.Get_From_Surface (Surface, At_X, At_Y, 1, 1);
         Actual := Gdk.Pixbuf.Get_Pixels (Sample) (0);
         Sample.Unref;
         Cairo.Surface_Destroy (Surface);
         Assert (Actual = Expected,
                 "Canvas pixel at" & At_X'Image & At_Y'Image
                 & ": expected" & Expected.Red'Image
                 & ", got" & Actual.Red'Image);
      end Check_Pixel;

      procedure Pointer
        (Kind : Gdk.Event.Gdk_Event_Type; X, Y : Glib.Gdouble) is
         Raw : aliased Gdk.Event.Gdk_Event_Button :=
           (The_Type => Kind, Window => Area.Get_Window,
            Send_Event => 1, Time => 0, X => X, Y => Y, Axes => null,
            State => 0, Button => 1, Device => System.Null_Address,
            X_Root => X, Y_Root => Y);
      begin
         Assert (Area.Event (Gdk.Event.To_Event (Raw'Access)),
                 "Canvas did not handle pointer event");
      end Pointer;

      procedure Pad_Click
        (Kind : Gdk.Event.Gdk_Event_Type; Button : Glib.Guint;
         Source : System.Address; Expected : Boolean := True)
      is
         function New_Event (Event_Kind : Gdk.Event.Gdk_Event_Type)
           return Gdk.Event.Gdk_Event
           with Import, Convention => C, External_Name => "gdk_event_new";
         procedure Set_Source
           (Event : Gdk.Event.Gdk_Event; Device : System.Address)
           with Import, Convention => C,
             External_Name => "gdk_event_set_source_device";
         Event : constant Gdk.Event.Gdk_Event := New_Event (Kind);
         Raw : Gdk.Event.Gdk_Event_Button
           with Import, Address => Gdk.Event.To_Address (Event);
         Handled : Boolean;
      begin
         Gdk.Window.Ref (Area.Get_Window);
         Raw := (The_Type => Kind, Window => Area.Get_Window,
                 Send_Event => 1, Time => 0, X => 30.0, Y => 30.0,
                 Axes => null, State => 0, Button => Button,
                 Device => System.Null_Address, X_Root => 30.0,
                 Y_Root => 30.0);
         Set_Source (Event, Source);
         Handled := Area.Event (Event);
         Gdk.Event.Free (Event);
         Assert (Handled = Expected,
                 "Pad undo routing for" & Kind'Image & Button'Image);
      end Pad_Click;

      procedure Pad_Press
        (Button : Glib.Guint; Source : System.Address;
         Expected : Boolean := True) is
      begin
         Pad_Click (Gdk.Event.Button_Press, Button, Source, Expected);
         Pad_Click (Gdk.Event.Button_Release, Button, Source, Expected);
      end Pad_Press;

      function Test_Device
        (Source : Glib.Gint; Name : String := "Canvas test pen";
         Vendor, Product : String := "")
        return System.Address
      is
         type Property_Names is array (1 .. 6) of chars_ptr;
         Names : Property_Names :=
           (New_String ("display"), New_String ("name"),
            New_String ("input-source"), New_String ("vendor-id"),
            New_String ("product-id"), New_String ("type"));
         Values : Glib.Values.GValue_Array (1 .. 6);
         Result : System.Address;
         function Device_Role_Type return Glib.GType
           with Import, Convention => C,
             External_Name => "gdk_device_type_get_type";
         Seat : constant Gdk.Seat.Gdk_Seat := Gdk.Seat.Gdk_Seat
           (Area.Get_Display.Get_Default_Seat);
         Mouse : constant Gdk.Device.Gdk_Device :=
           Gdk.Device.Gdk_Device (Seat.Get_Pointer);
      begin
         Glib.Values.Init (Values (1), Gdk.Display.Get_Type);
         Glib.Values.Set_Object (Values (1), Area.Get_Display);
         Glib.Values.Init_Set_String (Values (2), Name);
         Glib.Values.Init (Values (3), Source_Type);
         Glib.Values.Set_Enum (Values (3), Source);
         Glib.Values.Init_Set_String (Values (4), Vendor);
         Glib.Values.Init_Set_String (Values (5), Product);
         Glib.Values.Init (Values (6), Device_Role_Type);
         Glib.Values.Set_Enum
           (Values (6), Gdk.Device.Gdk_Device_Type'Pos
              (Gdk.Device.Gdk_Device_Type_Slave));
         Result := New_Device
           (Glib.Object.Get_Type (Glib.Object.GObject (Mouse)),
            6, Names'Address, Values'Address);
         for Value of Values loop
            Glib.Values.Unset (Value);
         end loop;
         for Name of Names loop
            Free (Name);
         end loop;
         return Result;
      end Test_Device;
   begin
      if not T.Display_Available then
         return;
      end if;
      begin
         Coyote_App.Frontend.GUI.Create
           (Frontend, "Canvas pad undo test", Pop_Under => True);
         Have_Window := True;
         Canvas_Item (Frontend).Activate;
         Canvas := Canvas_Window (Frontend);
         Area := Control ("coyote-canvas-drawing-area");
         Swatch := Gtk.Color_Button.Gtk_Color_Button
           (Control ("canvas-pencil-color"));
         --  GTK 3's table has GDK_SOURCE_TABLET_PAD at 8; the Ada enum
         --  predates that value. The standard CTL-4100WL mapping reports
         --  the second-from-right ExpressKey as pad button 3.
         Pen := Test_Device (Gdk.Types.Gdk_Input_Source'Pos
                               (Gdk.Types.Source_Pen));
         Pad := Test_Device (8, "Wacom Intuos BT S Pad pad", "056a", "03c6");
         Foreign := Test_Device (8, "Other tablet pad", "1234", "5678");
         Assert (Pen /= System.Null_Address and then Pad /= System.Null_Address
                   and then Foreign /= System.Null_Address,
                 "Created test pen and pad sources");
         Activate ("new");
         Drain_Events;
         Choose_Pencil_Color (Swatch, (13.0 / 255.0, 13.0 / 255.0,
                                       13.0 / 255.0, 1.0));

         --  One press of the recognized pad button undoes one edit and
         --  takes no focus.
         Pointer (Gdk.Event.Button_Press, 30.0, 30.0);
         Pointer (Gdk.Event.Button_Release, 30.0, 30.0);
         Check_Pixel (Ink, 30, 30);
         Assert (Control ("canvas-undo").Get_Sensitive,
                 "a pointer stroke is undoable");
         declare
            Focus : constant Gtk.Widget.Gtk_Widget := Canvas.Get_Focus;
         begin
            Pad_Press (3, Pad);
            Check_Pixel (White, 30, 30);
            Assert (not Control ("canvas-undo").Get_Sensitive
                    and then Control ("canvas-redo").Get_Sensitive,
                    "one pad press undoes the stroke");
            Assert (Canvas.Get_Focus = Focus,
                    "pad undo does not move keyboard focus");
         end;

         --  A press with nothing to undo changes nothing.
         Pad_Press (3, Pad);
         Check_Pixel (White, 30, 30);
         Assert (not Control ("canvas-undo").Get_Sensitive
                 and then Control ("canvas-redo").Get_Sensitive,
                 "pad undo with an empty stack is a no-op");
         Activate ("redo");
         Check_Pixel (Ink, 30, 30);

         --  Click echoes cannot repeat the undo.
         Pointer (Gdk.Event.Button_Press, 35.0, 30.0);
         Pointer (Gdk.Event.Button_Release, 35.0, 30.0);
         Check_Pixel (Ink, 35, 30);
         Pad_Click (Gdk.Event.Button_Press, 3, Pad);
         Pad_Click (Gdk.Event.Double_Button_Press, 3, Pad);
         Pad_Click (Gdk.Event.Button_Release, 3, Pad);
         Check_Pixel (White, 35, 30);
         Check_Pixel (Ink, 30, 30);
         Assert (Control ("canvas-undo").Get_Sensitive,
                 "echo presses undo exactly one edit");

         --  The control is inert during a live stroke and does not
         --  disturb its commit.
         Pointer (Gdk.Event.Button_Press, 40.0, 40.0);
         Pad_Press (3, Pad);
         Pointer (Gdk.Event.Button_Release, 40.0, 40.0);
         Check_Pixel (Ink, 40, 40);
         Check_Pixel (Ink, 30, 30);
         Pad_Press (3, Pad);
         Check_Pixel (White, 40, 40);
         Check_Pixel (Ink, 30, 30);

         --  Only the matching Wacom pad is recognized.
         Pad_Press (3, Foreign, Expected => False);
         Check_Pixel (Ink, 30, 30);
         declare
            Seat : constant Gdk.Seat.Gdk_Seat := Gdk.Seat.Gdk_Seat
              (Area.Get_Display.Get_Default_Seat);
            Mouse : constant Gdk.Device.Gdk_Device :=
              Gdk.Device.Gdk_Device (Seat.Get_Pointer);
         begin
            Pad_Press (3, Mouse.Get_Object, Expected => False);
         end;
         Check_Pixel (Ink, 30, 30);

         --  The refactored pad recognizer still arms and disarms pan.
         Pad_Press (8, Pad);

         --  Pad undo is inert with a pending crop and while Crop is the
         --  selected tool, and the edit survives for later.
         Activate ("crop");
         Pointer (Gdk.Event.Button_Press, 40.0, 50.0);
         Pointer (Gdk.Event.Button_Release, 100.0, 130.0);
         declare
            Undoable : constant Boolean :=
              Control ("canvas-undo").Get_Sensitive;
         begin
            Pad_Press (3, Pad);
            Assert (Control ("canvas-undo").Get_Sensitive = Undoable
                    and then Gtk.GEntry.Gtk_Entry
                      (Control ("coyote-canvas-crop-width")).Get_Text = "60"
                    and then Gtk.GEntry.Gtk_Entry
                      (Control ("coyote-canvas-crop-height")).Get_Text = "80",
                    "pad undo leaves the pending crop and its edit alone");
         end;
         Activate ("cancel");
         Pad_Press (3, Pad);
         Check_Pixel (White, 30, 30);
         Assert (not Control ("canvas-undo").Get_Sensitive,
                 "the surviving edit undoes after leaving Crop");

         Unref_Device (Foreign);
         Unref_Device (Pad);
         Unref_Device (Pen);
         Frontend.Request_Shutdown;
         Main_Window (Frontend).Destroy;
      exception
         when others =>
            if Foreign /= System.Null_Address then
               Unref_Device (Foreign);
            end if;
            if Pad /= System.Null_Address then
               Unref_Device (Pad);
            end if;
            if Pen /= System.Null_Address then
               Unref_Device (Pen);
            end if;
            if Have_Window then
               Frontend.Request_Shutdown;
               Main_Window (Frontend).Destroy;
            end if;
            raise;
      end;
   end Test_Canvas_Pad_Undo;

   procedure Test_Canvas_Brush_Guide (T : in out Test) is
      use Coyote_App.Frontend.GUI.Testing;
      use Gtk.Tree_Model;
      use Interfaces.C.Strings;
      use type System.Address;
      use type Gdk.Pixbuf.Rgb_Record;
      Frontend : Coyote_App.Frontend.GUI.Instance;
      Canvas : Gtk.Window.Gtk_Window;
      Area : Gtk.Widget.Gtk_Widget;
      Tree : Gtk.Tree_View.Gtk_Tree_View;
      Have_Window : Boolean := False;
      White : constant Gdk.Pixbuf.Rgb_Record := (255, 255, 255);

      function Control (Name : String) return Gtk.Widget.Gtk_Widget is
      begin
         return Find_Canvas_Widget (Gtk.Widget.Gtk_Widget (Canvas), Name);
      end Control;

      procedure Activate (Name : String) is
      begin
         Gtk.Menu_Item.Gtk_Menu_Item (Control ("canvas-" & Name)).Activate;
      end Activate;

      procedure Set_Size (Name : String; Value : Glib.Gdouble) is
      begin
         Gtk.Spin_Button.Gtk_Spin_Button
           (Control ("canvas-" & Name & "-size")).Set_Value (Value);
      end Set_Size;

      function Pixel_At (X, Y : Glib.Gint) return Gdk.Pixbuf.Rgb_Record is
         Surface : constant Cairo.Cairo_Surface := Cairo.Image_Surface.Create
           (Cairo.Image_Surface.Cairo_Format_RGB24, 64, 64);
         Context : constant Cairo.Cairo_Context := Cairo.Create (Surface);
         Sample : Gdk.Pixbuf.Gdk_Pixbuf;
         Result : Gdk.Pixbuf.Rgb_Record;
      begin
         Canvas.Check_Resize;
         Drain_Events;
         Area.Draw (Context);
         Cairo.Destroy (Context);
         Sample := Gdk.Pixbuf.Get_From_Surface (Surface, X, Y, 1, 1);
         Result := Gdk.Pixbuf.Get_Pixels (Sample) (0);
         Sample.Unref;
         Cairo.Surface_Destroy (Surface);
         return Result;
      end Pixel_At;

      function Is_Guide (Pixel : Gdk.Pixbuf.Rgb_Record) return Boolean is
        (Integer (Pixel.Blue) >= Integer (Pixel.Red) + 24
         and then Integer (Pixel.Blue) >= Integer (Pixel.Green) + 24);

      procedure Pointer
        (Kind : Gdk.Event.Gdk_Event_Type; X, Y : Glib.Gdouble) is
         Raw : aliased Gdk.Event.Gdk_Event_Button :=
           (The_Type => Kind, Window => Area.Get_Window,
            Send_Event => 1, Time => 0, X => X, Y => Y, Axes => null,
            State => 0, Button => 1, Device => System.Null_Address,
            X_Root => X, Y_Root => Y);
      begin
         Assert (Area.Event (Gdk.Event.To_Event (Raw'Access)),
                 "Canvas did not handle pointer event");
      end Pointer;

      procedure Hover (X, Y : Glib.Gdouble; Leaving : Boolean := False) is
         Raw : aliased Gdk.Event.Gdk_Event_Motion :=
           (The_Type => Gdk.Event.Motion_Notify, Window => Area.Get_Window,
            Send_Event => 1, Time => 0, X => X, Y => Y, Axes => null,
            State => 0, Is_Hint => 0,
            Device => System.Null_Address, X_Root => X, Y_Root => Y);
         Gone : aliased Gdk.Event.Gdk_Event_Crossing :=
           (The_Type => Gdk.Event.Leave_Notify, Window => Area.Get_Window,
            Send_Event => 1, Subwindow => null, Time => 0,
            X => X, Y => Y, X_Root => X, Y_Root => Y,
            Mode => Gdk.Event.Crossing_Normal,
            Detail => Gdk.Event.Notify_Virtual,
            Focus => False, State => 0);
      begin
         Assert (not Area.Event (Gdk.Event.From_Address (Raw'Address)),
                 "Hover motion still propagates to GTK");
         if Leaving then
            Assert (not Area.Event (Gdk.Event.From_Address (Gone'Address)),
                    "Pointer leave still propagates to GTK");
         end if;
      end Hover;

      procedure Check_Eraser_Tip_Hover is
         Seat : constant Gdk.Seat.Gdk_Seat := Gdk.Seat.Gdk_Seat
           (Area.Get_Display.Get_Default_Seat);
         Mouse : constant Gdk.Device.Gdk_Device :=
           Gdk.Device.Gdk_Device (Seat.Get_Pointer);
         function New_Device
           (Typ : Glib.GType; Count : Glib.Guint;
            Names, Values : System.Address) return System.Address
           with Import, Convention => C,
             External_Name => "g_object_new_with_properties";
         function Source_Type return Glib.GType
           with Import, Convention => C,
             External_Name => "gdk_input_source_get_type";
         function Device_Role_Type return Glib.GType
           with Import, Convention => C,
             External_Name => "gdk_device_type_get_type";
         procedure Unref_Device (Device : System.Address)
           with Import, Convention => C,
             External_Name => "g_object_unref";
         procedure Set_Source
           (Event : Gdk.Event.Gdk_Event; Device : System.Address)
           with Import, Convention => C,
             External_Name => "gdk_event_set_source_device";
         function New_Event (Event_Kind : Gdk.Event.Gdk_Event_Type)
           return Gdk.Event.Gdk_Event
           with Import, Convention => C, External_Name => "gdk_event_new";
         type Property_Names is array (1 .. 4) of chars_ptr;
         Names : Property_Names :=
           (New_String ("display"), New_String ("name"),
            New_String ("input-source"), New_String ("type"));
         Values : Glib.Values.GValue_Array (1 .. 4);
         Tip : System.Address;
      begin
         Glib.Values.Init (Values (1), Gdk.Display.Get_Type);
         Glib.Values.Set_Object (Values (1), Area.Get_Display);
         Glib.Values.Init_Set_String (Values (2), "Canvas test eraser");
         Glib.Values.Init (Values (3), Source_Type);
         Glib.Values.Set_Enum
           (Values (3), Gdk.Types.Gdk_Input_Source'Pos
              (Gdk.Types.Source_Eraser));
         Glib.Values.Init (Values (4), Device_Role_Type);
         Glib.Values.Set_Enum
           (Values (4), Gdk.Device.Gdk_Device_Type'Pos
              (Gdk.Device.Gdk_Device_Type_Slave));
         Tip := New_Device
           (Glib.Object.Get_Type (Glib.Object.GObject (Mouse)),
            4, Names'Address, Values'Address);
         for Value of Values loop
            Glib.Values.Unset (Value);
         end loop;
         for Name of Names loop
            Free (Name);
         end loop;
         Assert (Tip /= System.Null_Address, "Created a test eraser tip");
         declare
            Event : constant Gdk.Event.Gdk_Event :=
              New_Event (Gdk.Event.Motion_Notify);
            Raw : Gdk.Event.Gdk_Event_Motion
              with Import, Address => Gdk.Event.To_Address (Event);
            Handled : Boolean;
         begin
            Gdk.Window.Ref (Area.Get_Window);
            Raw := (The_Type => Gdk.Event.Motion_Notify,
                    Window => Area.Get_Window, Send_Event => 1, Time => 0,
                    X => 50.0, Y => 50.0, Axes => null,
                    State => 0, Is_Hint => 0,
                    Device => Mouse.Get_Object, X_Root => 50.0,
                    Y_Root => 50.0);
            Gdk.Device.Set_Device (Event, Mouse);
            Set_Source (Event, Tip);
            Handled := Area.Event (Event);
            Gdk.Event.Free (Event);
            Assert (not Handled, "Eraser-tip hover still propagates");
         end;
         Unref_Device (Tip);
      end Check_Eraser_Tip_Hover;
   begin
      if not T.Display_Available then
         return;
      end if;
      Frontend.Create ("Canvas brush guide", Pop_Under => True);
      Canvas_Item (Frontend).Activate;
      Canvas := Canvas_Window (Frontend);
      Have_Window := True;
      Area := Control ("coyote-canvas-drawing-area");
      Tree := Gtk.Tree_View.Gtk_Tree_View (Control ("coyote-canvas-drawings"));
      Activate ("new");
      Tree.Get_Selection.Select_Iter (Get_Iter_First (Tree.Get_Model));
      Drain_Events;

      --  The Pencil guide follows the pointer on hover and covers
      --  exactly the captured brush.
      Set_Size ("pencil", 4.0);
      Hover (30.0, 30.0);
      Assert (Is_Guide (Pixel_At (32, 30)),
              "Pencil hover shows the brush guide");
      Assert (not Is_Guide (Pixel_At (33, 30)) and then
              not Is_Guide (Pixel_At (30, 30)),
              "The pencil guide matches its captured size");

      --  The same guide marks the tip during a pencil stroke, over the
      --  live ink, and clears on lift.
      Pointer (Gdk.Event.Button_Press, 30.0, 40.0);
      Assert (Is_Guide (Pixel_At (32, 40)),
              "Pencil drag shows the guide over the live ink");
      Pointer (Gdk.Event.Button_Release, 30.0, 40.0);
      Assert (not Is_Guide (Pixel_At (32, 40)), "Lift clears the pencil guide");

      --  Hover tracks the size control; a stroke captures its size at
      --  start and keeps it through the gesture.
      Set_Size ("pencil", 16.0);
      Hover (40.0, 40.0);
      Assert (Is_Guide (Pixel_At (48, 40)),
              "The hover guide tracks the Pencil size control");
      Pointer (Gdk.Event.Button_Press, 40.0, 40.0);
      Set_Size ("pencil", 4.0);
      Assert (Is_Guide (Pixel_At (48, 40)),
              "A captured size stays fixed through the stroke");
      Pointer (Gdk.Event.Button_Release, 40.0, 40.0);
      Assert (not Is_Guide (Pixel_At (48, 40)), "Lift clears the captured guide");

      --  Leaving the drawing clears the guide.
      Hover (30.0, 30.0);
      Assert (Is_Guide (Pixel_At (32, 30)), "Hover returns after a stroke");
      Hover (30.0, 30.0, Leaving => True);
      Assert (not Is_Guide (Pixel_At (32, 30)),
              "Leaving the drawing clears the guide");

      --  The Eraser uses the same guide at its own captured size, both
      --  hovering and at the drag tip.
      Set_Size ("eraser", 16.0);
      Activate ("eraser");
      Hover (50.0, 50.0);
      Assert (Is_Guide (Pixel_At (58, 50)),
              "Eraser hover shows the shared guide at the Eraser size");
      Assert (not Is_Guide (Pixel_At (59, 50)) and then
              not Is_Guide (Pixel_At (52, 50)),
              "The eraser guide matches its captured size");
      Pointer (Gdk.Event.Button_Press, 30.0, 40.0);
      Assert (Is_Guide (Pixel_At (38, 40)),
              "Eraser drag shows the guide at the drag tip");
      Pointer (Gdk.Event.Button_Release, 30.0, 40.0);
      Assert (Pixel_At (30, 40) = White, "The committed erase removed the ink");
      Assert (not Is_Guide (Pixel_At (38, 40)), "Lift clears the eraser guide");

      --  A recognized eraser tip hovers with the Eraser guide size even
      --  while the Pencil is the selected tool.
      Activate ("pencil");
      Check_Eraser_Tip_Hover;
      Assert (Is_Guide (Pixel_At (58, 50)),
              "An eraser tip hovers with the Eraser guide size");
      Assert (not Is_Guide (Pixel_At (52, 50)),
              "An eraser tip does not use the Pencil guide size");

      --  Crop mode and hidden markup suppress the guide.
      Activate ("crop");
      Hover (50.0, 50.0);
      Assert (not Is_Guide (Pixel_At (58, 50)), "Crop mode has no brush guide");
      Activate ("pencil");
      Gtk.Check_Menu_Item.Gtk_Check_Menu_Item
        (Control ("canvas-markup")).Set_Active (False);
      Hover (50.0, 50.0);
      Assert (not Is_Guide (Pixel_At (58, 50)),
              "Hidden markup suppresses the brush guide");
      Gtk.Check_Menu_Item.Gtk_Check_Menu_Item
        (Control ("canvas-markup")).Set_Active (True);

      Frontend.Request_Shutdown;
      Main_Window (Frontend).Destroy;
   exception
      when others =>
         if Have_Window then
            Frontend.Request_Shutdown;
            Main_Window (Frontend).Destroy;
         end if;
         raise;
   end Test_Canvas_Brush_Guide;

   --  PCR-162: user viewport gestures drive the auto-scroll preference,
   --  un-commanded motion can only disengage it, and the View menu check
   --  stays mirrored in both directions.
   procedure Test_Auto_Scroll_Adopts_User_Gestures (T : in out Test) is
      use Coyote_App.Frontend.GUI.Testing;
      Frontend : Coyote_App.Frontend.GUI.Instance;
      Adj      : Gtk.Adjustment.Gtk_Adjustment;
   begin
      if not T.Display_Available then
         return;
      end if;
      Coyote_App.Frontend.GUI.Create
        (Frontend, "coyote auto-scroll test", Pop_Under => True);
      Adj := Conversation_Vadjustment (Frontend);

      Assert (Auto_Scroll (Frontend),
              "auto-scroll engages by default");
      Assert (Auto_Scroll_Item (Frontend).Get_Active,
              "the View check starts checked");
      Assert (Conversation_Following (Frontend),
              "the stack starts in follow mode");

      --  A scrollable range with the viewport resting at the bottom.
      Adj.Configure
        (Value => 300.0, Lower => 0.0, Upper => 500.0,
         Step_Increment => 10.0, Page_Increment => 100.0,
         Page_Size => 200.0);

      --  A user gesture away from the bottom disengages auto-scroll.
      Coyote_App.Frontend.GUI.Note_Viewport_Gesture (Frontend);
      Adj.Set_Value (100.0);
      Assert (not Auto_Scroll (Frontend),
              "scrolling away from the bottom detaches auto-scroll");
      Assert (not Auto_Scroll_Item (Frontend).Get_Active,
              "the View check mirrors the detachment");
      Assert (not Conversation_Following (Frontend),
              "the stack leaves follow mode with the preference");

      --  A user gesture back to the bottom re-engages it.
      Coyote_App.Frontend.GUI.Note_Viewport_Gesture (Frontend);
      Adj.Set_Value (300.0);
      Assert (Auto_Scroll (Frontend),
              "returning to the bottom re-engages auto-scroll");
      Assert (Auto_Scroll_Item (Frontend).Get_Active,
              "the View check mirrors the re-engagement");
      Assert (Conversation_Following (Frontend),
              "the stack resumes follow mode with the preference");

      --  Un-commanded motion away (for example a scrollbar drag) also
      --  disengages so the fold cannot move under a reader or a click.
      Adj.Set_Value (50.0);
      Assert (not Auto_Scroll (Frontend),
              "un-commanded motion away detaches auto-scroll");

      --  Un-commanded motion that ends at the bottom leaves the choice
      --  alone; only a gesture or the menu may re-engage.
      Adj.Set_Value (300.0);
      Assert (not Auto_Scroll (Frontend),
              "passive motion never re-engages the preference");

      --  The View menu check remains an authoritative control.
      Auto_Scroll_Item (Frontend).Set_Active (True);
      Assert (Auto_Scroll (Frontend),
              "the View check re-engages auto-scroll");
      Assert (Conversation_Following (Frontend),
              "the View check drives the stack follow mode");

      Frontend.Request_Shutdown;
      Main_Window (Frontend).Destroy;
   end Test_Auto_Scroll_Adopts_User_Gestures;

   procedure Test_Dictation_Insert_Only (T : in out Test) is
      use Ada.Strings.Unbounded;
      use Coyote_App.Frontend.GUI.Testing;
      Frontend : Coyote_App.Frontend.GUI.Instance;
      It : Coyote_GUI.Prompt_Queue.Item;
      Received : Boolean;
   begin
      if not T.Display_Available then
         return;
      end if;
      Coyote_App.Frontend.GUI.Create
        (Frontend, "coyote dictation insert test", Pop_Under => True);
      Set_Prompt (Frontend, "draft: ");
      Set_Prompt_Caret (Frontend, 7);
      Deliver_Dictation_Result (Frontend, "hello world");
      for Attempt in 1 .. 30 loop
         Drain_Events;
         exit when Prompt_Text (Frontend) = "draft: hello world";
         delay 0.02;
      end loop;
      Assert (Prompt_Text (Frontend) = "draft: hello world",
              "dictation inserts text at the caret without replacing the draft");
      Next_Prompt_Item (Frontend, It, Received, 0.2);
      Assert (not Received,
              "inserting dictation must not automatically send the prompt");
   end Test_Dictation_Insert_Only;

   procedure Test_Dictation_Cancel_Preserves_Draft (T : in out Test) is
      use Coyote_App.Frontend.GUI.Testing;
      Frontend : Coyote_App.Frontend.GUI.Instance;
   begin
      if not T.Display_Available then
         return;
      end if;
      Coyote_App.Frontend.GUI.Create
        (Frontend, "coyote dictation cancel test", Pop_Under => True);
      Set_Prompt (Frontend, "keep this draft");
      Deliver_Dictation_Result (Frontend, "must not appear");
      Coyote_Dictation_Jobs.Cancel;
      for Attempt in 1 .. 5 loop
         Drain_Events;
         delay 0.03;
      end loop;
      Assert (Prompt_Text (Frontend) = "keep this draft",
              "cancelled dictation leaves the draft unchanged");
      Coyote_App.Frontend.GUI.Request_Shutdown (Frontend);
   end Test_Dictation_Cancel_Preserves_Draft;

   procedure Test_Dictation_Preference_Persistence (T : in out Test) is
      pragma Unreferenced (T);
      Home : constant String := "/tmp/coyote_dictation_pref_test";
      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home : constant String :=
        Ada.Environment_Variables.Value ("HOME", "");
      File : Ada.Text_IO.File_Type;
      Path : constant String := Home & "/.coyote/dictation-model";
   begin
      if Ada.Directories.Exists (Home) then
         Ada.Directories.Delete_Tree (Home);
      end if;
      Ada.Directories.Create_Path (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Assert (Coyote_GUI.Dictation_Settings.Load_Model = "",
              "new HOME has no saved model");
      Assert (Coyote_GUI.Dictation_Settings.Load_Require_ZDR,
              "missing preference defaults to strict ZDR");
      Coyote_GUI.Dictation_Settings.Save_Preference ("safe/model", False);
      Assert (Coyote_GUI.Dictation_Settings.Load_Model = "safe/model",
              "model preference persists");
      Assert (not Coyote_GUI.Dictation_Settings.Load_Require_ZDR,
              "ZDR policy persists");
      --  Legacy one-line preferences remain valid and require ZDR.
      Ada.Directories.Create_Path (Home & "/.coyote");
      Ada.Text_IO.Create (File, Ada.Text_IO.Out_File, Path);
      Ada.Text_IO.Put_Line (File, "legacy/model");
      Ada.Text_IO.Close (File);
      Assert (Coyote_GUI.Dictation_Settings.Load_Model = "legacy/model",
              "legacy model line loads");
      Assert (Coyote_GUI.Dictation_Settings.Load_Require_ZDR,
              "legacy preference defaults to strict ZDR");
      if Home_Was_Set then
         Ada.Environment_Variables.Set ("HOME", Old_Home);
      else
         Ada.Environment_Variables.Clear ("HOME");
      end if;
      Ada.Directories.Delete_Tree (Home);
   exception
      when others =>
         if Home_Was_Set then
            Ada.Environment_Variables.Set ("HOME", Old_Home);
         else
            Ada.Environment_Variables.Clear ("HOME");
         end if;
         if Ada.Directories.Exists (Home) then
            Ada.Directories.Delete_Tree (Home);
         end if;
         raise;
   end Test_Dictation_Preference_Persistence;

   Dictation_Picker_Answered : Boolean := False;
   Dictation_Picker_Select_Sensitive : Boolean := False;

   function Close_Dictation_Picker return Boolean is
      use Gtk.Widget.Widget_List;
      use type Gtk.Widget.Widget_List.Glist;
      Windows : Glist := Gtk.Window.List_Toplevels;
      Cursor : Glist := First (Windows);
      Found : Gtk.Dialog.Gtk_Dialog := null;
   begin
      while Cursor /= Null_List loop
         declare
            Widget : constant Gtk.Widget.Gtk_Widget := Get_Data (Cursor);
         begin
            if Widget /= null then
               declare
                  Window : constant Gtk.Window.Gtk_Window :=
                    Gtk.Window.Gtk_Window (Widget);
               begin
                  if Window.all in Gtk.Dialog.Gtk_Dialog_Record'Class
                    and then Window.Get_Title = "Dictation Model"
                  then
                     Found := Gtk.Dialog.Gtk_Dialog (Window);
                  end if;
               end;
            end if;
         end;
         Cursor := Next (Cursor);
      end loop;
      Free (Windows);
      if Found = null then
         return True;
      end if;
      declare
         Ok_Button : constant Gtk.Widget.Gtk_Widget :=
           Found.Get_Widget_For_Response (Gtk.Dialog.Gtk_Response_OK);
      begin
         Dictation_Picker_Select_Sensitive :=
           Ok_Button /= null and then Ok_Button.Get_Sensitive;
      end;
      Found.Response (Gtk.Dialog.Gtk_Response_Cancel);
      Dictation_Picker_Answered := True;
      return False;
   end Close_Dictation_Picker;

   procedure Test_Dictation_Picker_Opens (T : in out Test) is
      use Ada.Strings.Unbounded;
      Home : constant String := "/tmp/coyote_dictation_picker_test";
      Home_Was_Set : constant Boolean :=
        Ada.Environment_Variables.Exists ("HOME");
      Old_Home : constant String :=
        Ada.Environment_Variables.Value ("HOME", "");
      Parent : Gtk.Window.Gtk_Window;
      Source : Glib.Main.G_Source_Id;
      Catalog : LLM.Transcription.Refresh_Result;
      Model : LLM.Transcription.Model_Info;
      Route : LLM.Transcription.Route_Info;
   begin
      if not T.Display_Available then
         return;
      end if;
      if Ada.Directories.Exists (Home) then
         Ada.Directories.Delete_Tree (Home);
      end if;
      Ada.Directories.Create_Path (Home);
      Ada.Environment_Variables.Set ("HOME", Home);
      Route.Provider_Slug := To_Unbounded_String ("fixture");
      Route.Tag := To_Unbounded_String ("fixture");
      Route.Provider_Name := To_Unbounded_String ("Fixture Provider");
      Route.Json_Supported := True;
      Route.Strict_Eligible := True;
      Route.Has_Price := True;
      Route.Price_Prompt := 0.00000333;
      Route.Unit := LLM.Transcription.Per_Audio_Second;
      Model.Model_Id := To_Unbounded_String ("openai/whisper-large-v3-turbo");
      Model.Name := To_Unbounded_String ("Whisper");
      Model.Routes.Append (Route);
      Catalog.Models.Append (Model);
      Catalog.Success := True;
      Catalog.Zdr_Loaded := True;
      Gtk.Window.Gtk_New (Parent, Gtk.Enums.Window_Toplevel);
      Dictation_Picker_Answered := False;
      Dictation_Picker_Select_Sensitive := False;
      Source := Glib.Main.Timeout_Add (10, Close_Dictation_Picker'Access);
      Assert (Source /= 0, "could not schedule the dictation picker response");
      Coyote_GUI.Dictation_Settings.Choose (Parent, Catalog);
      if Source /= 0 and then not Dictation_Picker_Answered then
         Glib.Main.Remove (Source);
      end if;
      Assert (Dictation_Picker_Answered,
              "the dictation model dialog did not appear");
      Assert (Dictation_Picker_Select_Sensitive,
              "Apply must be sensitive for the eligible default model");
      Parent.Destroy;
      if Home_Was_Set then
         Ada.Environment_Variables.Set ("HOME", Old_Home);
      else
         Ada.Environment_Variables.Clear ("HOME");
      end if;
      Ada.Directories.Delete_Tree (Home);
   exception
      when others =>
         if Home_Was_Set then
            Ada.Environment_Variables.Set ("HOME", Old_Home);
         else
            Ada.Environment_Variables.Clear ("HOME");
         end if;
         if Ada.Directories.Exists (Home) then
            Ada.Directories.Delete_Tree (Home);
         end if;
         raise;
   end Test_Dictation_Picker_Opens;

   function Suite return AUnit.Test_Suites.Access_Test_Suite is
      Result : constant AUnit.Test_Suites.Access_Test_Suite :=
        AUnit.Test_Suites.New_Suite;
   begin
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI Product Information displays application icon",
            Coyote_App_Frontend_GUI_Tests.Test_Product_Information_Icon'
              Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI Sandbox Profiles menu opens manager",
            Coyote_App_Frontend_GUI_Tests.Test_Sandbox_Profiles_Menu'Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI layout and shutdown lifecycle",
            Coyote_App_Frontend_GUI_Tests.Test_Layout_And_Shutdown_Lifecycle'
              Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI agent tree expands new subagents",
            Coyote_App_Frontend_GUI_Tests
              .Test_Agent_Tree_Expands_New_Subagents'
              Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI RPC tool lifecycle status",
            Coyote_App_Frontend_GUI_Tests
              .Test_RPC_Tool_Lifecycle_Status'Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI RPC tool stopwatch replay",
            Coyote_App_Frontend_GUI_Tests
              .Test_RPC_Tool_Stopwatch_Replay'Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI RPC tool stopwatch terminal cleanup",
            Coyote_App_Frontend_GUI_Tests
              .Test_RPC_Tool_Stopwatch_Terminal'Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI selected agent status and typed snapshot",
            Coyote_App_Frontend_GUI_Tests
              .Test_Selected_Agent_Status'Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI compact status footer",
            Coyote_App_Frontend_GUI_Tests
              .Test_Compact_Status_Footer'Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI agent reset rejects old RPC generation",
            Coyote_App_Frontend_GUI_Tests
              .Test_Reset_Agents_Rejects_Old_Generation'Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI reset rotation failure recovers",
            Coyote_App_Frontend_GUI_Tests
              .Test_Reset_Agents_Rotation_Failure_Recovers'Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI history merges streaming fragments",
            Coyote_App_Frontend_GUI_Tests
              .Test_History_Merges_Streaming_Fragments'Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI stop during thinking ends the stream at once",
            Coyote_App_Frontend_GUI_Tests
              .Test_Stop_During_Thinking_Ends_Stream'Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI clear conversation preserves agents",
            Coyote_App_Frontend_GUI_Tests
              .Test_Clear_Conversation_Preserves_Agents'Access));

      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI Canvas brush guide",
            Coyote_App_Frontend_GUI_Tests.Test_Canvas_Brush_Guide'Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI Canvas workspace lifecycle and crop",
            Test_Canvas_Workspace'Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI Canvas finger drawing",
            Test_Canvas_Finger_Drawing'Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI Canvas response image import",
            Test_Canvas_Response_Image'Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI Canvas whole response import",
            Test_Canvas_Response_Import'Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI Canvas pad undo", Test_Canvas_Pad_Undo'Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI tool details across requests",
            Test_Tool_Details_Across_Requests'Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI Canvas tool image import",
            Test_Canvas_Tool_Image'Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI Canvas clipboard image import",
            Test_Canvas_Clipboard_Import'Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI Canvas file import and session reset",
            Test_Canvas_File_Import'Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI Canvas tiled PNG import and persistence",
            Test_Canvas_Tiled_PNG_Import'Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI Canvas session recovery and writer lease",
            Test_Canvas_Session_Recovery'Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI Canvas authorized shell import",
            Test_Canvas_Agent_Import'Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI Canvas typed attachments",
            Test_Canvas_Attachments'Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI Help Canvas topics and contextual click",
            Test_Canvas_Help'Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI auto-scroll adopts user viewport gestures",
            Test_Auto_Scroll_Adopts_User_Gestures'Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI send root steering during an active run",
            Test_Send_Root_Steering'Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI Send steers images while the root run is busy",
            Test_Send_Image_Steering'Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI steering at a completed subagent is rejected",
            Test_Reject_Steering_To_Completed_Subagent'Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI sends steering to a live subagent",
            Test_Live_Subagent_Steering'Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI dictation inserts at caret without sending",
            Test_Dictation_Insert_Only'Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI cancelling dictation preserves draft",
            Test_Dictation_Cancel_Preserves_Draft'Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI dictation preference persists ZDR policy",
            Test_Dictation_Preference_Persistence'Access));
      Result.Add_Test
        (Coyote_App_Frontend_GUI_Caller.Create
           ("Coyote.GUI dictation model picker opens",
            Test_Dictation_Picker_Opens'Access));
      return Result;
   end Suite;

end Coyote_App_Frontend_GUI_Tests;
