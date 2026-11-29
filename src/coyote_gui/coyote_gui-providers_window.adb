--  Coyote_GUI.Providers_Window body.
--
--  Project: coyote
--  For revision history, see the project version-control log.

with Ada.Exceptions;
with Ada.Strings;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Text_IO;
with Ada.Unchecked_Deallocation;
with Coyote_App.Utils;
with Coyote_GUI.Mnemonics;
with Coyote_Spawn;
with Gdk.Event;
with Gdk.Types;
with Gdk.Types.Keysyms;
with Glib;
with Glib.Main;
with GNATCOLL.JSON;
with GNATCOLL.OS.Process;
with Gtk.Box;
with Gtk.Cell_Renderer_Text;
with Gtk.Dialog;
with Gtk.Enums;
with Gtk.Frame;
with Gtk.GEntry;
with Gtk.Scrolled_Window;
with Gtk.Tree_Model;
with Gtk.Tree_Selection;
with Gtk.Tree_View_Column;
with Gtk.Widget;
with LLM.Auth;
with LLM.Auth.Codex;
with LLM.Auth.Codex.Login;
with LLM.Settings;

package body Coyote_GUI.Providers_Window is

   use type Gtk.Label.Gtk_Label;
   use type Gtk.Button.Gtk_Button;
   use type Gtk.Window.Gtk_Window;
   use type Gdk.Types.Gdk_Modifier_Type;
   use type Gtk.Dialog.Gtk_Response_Type;
   use type Glib.Gint;
   use type GNATCOLL.JSON.JSON_Value_Type;
   use Gtk.List_Store;
   use Gtk.Tree_Model;
   use Gtk.Tree_View;

   Current_Instance : access Instance := null;

   --  ── Provider rows ────────────────────────────────────────────────────

   --  One row per implemented provider; the list order is fixed so the row
   --  index maps to the enum value.
   type Provider_State is
     (Codex_Subscription,
      GitHub_Copilot_Subscription,
      OpenAI_Key,
      Anthropic_Key,
      OpenRouter_Key,
      OpenCode_Go_Key,
      Ollama_Key);

   subtype Provider_Index is
     Natural range 0 .. Provider_State'Pos (Provider_State'Last);

   --  Credential shape: subscription providers hold OAuth tokens in
   --  auth.json; key providers hold a stored API key with manual
   --  models.json and environment fallbacks.
   type Provider_Kind is (Subscription, Api_Key);

   type Credential_Info is record
      Logged_In   : Boolean           := False;
      Configured  : Boolean           := False;
      Stored      : Boolean           := False;
      Key_Text    : Unbounded_String  := Null_Unbounded_String;
      Account     : Unbounded_String  := Null_Unbounded_String;
      Expires_Ms  : Long_Long_Integer := 0;
   end record;

   function Provider_Id (State : Provider_State) return String is
   begin
      case State is
         when Codex_Subscription =>
            return "codex";
         when GitHub_Copilot_Subscription =>
            return "github-copilot";
         when OpenAI_Key =>
            return "openai";
         when Anthropic_Key =>
            return "anthropic";
         when OpenRouter_Key =>
            return "openrouter";
         when OpenCode_Go_Key =>
            return "opencode-go";
         when Ollama_Key =>
            return "ollama";
      end case;
   end Provider_Id;

   function Provider_Name (State : Provider_State) return String is
   begin
      case State is
         when Codex_Subscription =>
            return "OpenAI Codex (ChatGPT Plus/Pro)";
         when GitHub_Copilot_Subscription =>
            return "GitHub Copilot";
         when OpenAI_Key =>
            return "OpenAI (Responses API)";
         when Anthropic_Key =>
            return "Anthropic Messages";
         when OpenRouter_Key =>
            return "OpenRouter";
         when OpenCode_Go_Key =>
            return "OpenCode Go";
         when Ollama_Key =>
            return "Ollama Cloud";
      end case;
   end Provider_Name;

   function Provider_Kind_For (State : Provider_State) return Provider_Kind is
   begin
      case State is
         when Codex_Subscription | GitHub_Copilot_Subscription =>
            return Subscription;
         when OpenAI_Key | Anthropic_Key | OpenRouter_Key | OpenCode_Go_Key
            | Ollama_Key =>
            return Api_Key;
      end case;
   end Provider_Kind_For;

   function Ollama_Configured return Boolean is
      Root : constant GNATCOLL.JSON.JSON_Value :=
        LLM.Settings.Load_Json_File (LLM.Settings.Models_Path);
      Prov : constant GNATCOLL.JSON.JSON_Value :=
        LLM.Settings.Find_Provider_Config (Root, "ollama");
   begin
      --  Ollama works with a key or with only a configured base URL.
      if LLM.Settings.Resolve_Api_Key ("ollama")'Length > 0 then
         return True;
      end if;
      return
        Prov.Kind = GNATCOLL.JSON.JSON_Object_Type
        and then Prov.Has_Field ("baseUrl");
   end Ollama_Configured;

   function Codex_Info return Credential_Info is
      Creds  : constant LLM.Auth.Provider_Credentials :=
        LLM.Auth.Load_Credentials ("codex");
      Result : Credential_Info;
   begin
      Result.Logged_In  :=
        Length (Creds.Refresh_Token) > 0
        or else Length (Creds.Access_Token) > 0;
      Result.Account    := Creds.Account_Id;
      Result.Expires_Ms := Creds.Expires_Ms;
      return Result;
   end Codex_Info;

   function Copilot_Info return Credential_Info is
      Creds  : constant LLM.Auth.Provider_Credentials :=
        LLM.Auth.Load_Credentials ("github-copilot");
      Result : Credential_Info;
   begin
      Result.Logged_In  :=
        Length (Creds.Refresh_Token) > 0
        or else Length (Creds.Access_Token) > 0;
      Result.Expires_Ms := Creds.Expires_Ms;
      return Result;
   end Copilot_Info;

   function Key_Info (Id : String) return Credential_Info is
      Key    : constant String := LLM.Auth.Load_Api_Key (Id);
      Result : Credential_Info;
   begin
      Result.Stored     := Key'Length > 0;
      Result.Configured :=
        (if Id = "ollama" then Ollama_Configured
         else LLM.Settings.Resolve_Api_Key (Id)'Length > 0);
      Result.Key_Text   :=
        To_Unbounded_String (Coyote_App.Utils.Stored_Api_Key_Label (Key));
      return Result;
   end Key_Info;

   function Info_For (State : Provider_State) return Credential_Info is
   begin
      case State is
         when Codex_Subscription =>
            return Codex_Info;
         when GitHub_Copilot_Subscription =>
            return Copilot_Info;
         when OpenAI_Key | Anthropic_Key | OpenRouter_Key | OpenCode_Go_Key
            | Ollama_Key =>
            return Key_Info (Provider_Id (State));
      end case;
   end Info_For;

   function State_Text (Info : Credential_Info) return String is
   begin
      if Info.Logged_In then
         return "Logged in";
      end if;
      if Info.Configured then
         return "Configured";
      end if;
      return "Not configured";
   end State_Text;

   --  Row index (0-based) of the currently selected provider.
   Selected_Row : Provider_Index := Provider_Index'First;

   --  ── Login outcome exchange between the login task and GTK idle ───────

   protected type Login_Outcome is
      procedure Clear;
      procedure Record_Success;
      procedure Record_Failure (Message : String);
      function Finished return Boolean;
      function Succeeded return Boolean;
      function Error_Text return String;
   private
      Done    : Boolean          := False;
      OK      : Boolean          := False;
      Err_Msg : Unbounded_String := Null_Unbounded_String;
   end Login_Outcome;

   protected body Login_Outcome is
      procedure Clear is
      begin
         Done    := False;
         OK      := False;
         Err_Msg := Null_Unbounded_String;
      end Clear;

      procedure Record_Success is
      begin
         Done := True;
         OK   := True;
      end Record_Success;

      procedure Record_Failure (Message : String) is
      begin
         Done    := True;
         OK      := False;
         Err_Msg := To_Unbounded_String (Message);
      end Record_Failure;

      function Finished return Boolean is
      begin
         return Done;
      end Finished;

      function Succeeded return Boolean is
      begin
         return OK;
      end Succeeded;

      function Error_Text return String is
      begin
         return To_String (Err_Msg);
      end Error_Text;
   end Login_Outcome;

   Outcome : Login_Outcome;

   task type Login_Task_Type;

   type Login_Task_Access is access Login_Task_Type;

   procedure Free_Login_Task is new Ada.Unchecked_Deallocation
     (Login_Task_Type, Login_Task_Access);

   --  Retained so the task object outlives the click handler; the task
   --  terminates when the browser flow completes and records the outcome.
   --  The previous handle is reaped before the next login is allocated.
   Login_Handle : Login_Task_Access := null;

   procedure Reap_Login_Task;
   --  Free the completed login task, if any.  A task that has not quite
   --  finished its final statement is kept; the next reap attempt collects
   --  it.

   procedure Open_In_Browser (Url : String);
   --  Launch the desktop browser for the authorize URL from the login task.

   procedure Reap_Login_Task is
   begin
      if Login_Handle = null then
         return;
      end if;
      Free_Login_Task (Login_Handle);
   exception
      when Program_Error =>
         --  Unchecked deallocation of an unfinished task raises before any
         --  storage is released; keep the handle and retry at the next
         --  opportunity.
         null;
   end Reap_Login_Task;

   procedure Open_In_Browser (Url : String) is
      use GNATCOLL.OS.Process;
      Args : Argument_List;
   begin
      Args.Append ("xdg-open");
      Args.Append (Url);
      if not Coyote_Spawn.Spawn_Detached (Args) then
         Ada.Text_IO.Put_Line
           (Ada.Text_IO.Standard_Error,
            "[!] Failed to launch browser; open this URL manually:" & " "
            & Url);
      end if;
   end Open_In_Browser;

   task body Login_Task_Type is
      Creds : LLM.Auth.Provider_Credentials;
   begin
      LLM.Auth.Codex.Login.Browser_Login
        (Open_Authorize_Url => Open_In_Browser'Access,
         On_Progress        => null,
         Creds              => Creds);
      Outcome.Record_Success;
   exception
      when E : LLM.Auth.Codex.Login.Login_Error =>
         Outcome.Record_Failure (Ada.Exceptions.Exception_Message (E));
      when E : others                           =>
         Outcome.Record_Failure (Ada.Exceptions.Exception_Message (E));
   end Login_Task_Type;

   --  ── Widget construction and callbacks ────────────────────────────────

   procedure Update_Detail_Fields;

   procedure Update_Button_Sensitivity is
      State : constant Provider_State  := Provider_State'Val (Selected_Row);
      Kind  : constant Provider_Kind   := Provider_Kind_For (State);
      Info  : constant Credential_Info := Info_For (State);
   begin
      if Current_Instance = null then
         return;
      end if;

      if Current_Instance.Login_Active then
         Current_Instance.Login_Button.Set_Sensitive (False);
         Current_Instance.Key_Button.Set_Sensitive (False);
         Current_Instance.Refresh_Button.Set_Sensitive (False);
         Current_Instance.Logout_Button.Set_Sensitive (False);
         return;
      end if;

      case Kind is
         when Subscription =>
            Current_Instance.Key_Button.Set_Sensitive (False);
            case State is
               when Codex_Subscription =>
                  Current_Instance.Login_Button.Set_Sensitive
                    (not Info.Logged_In);
                  Current_Instance.Refresh_Button.Set_Sensitive
                    (Info.Logged_In);
                  Current_Instance.Logout_Button.Set_Sensitive
                    (Info.Logged_In);
               when others =>
                  --  Copilot credential management stays in the CLI; the
                  --  window only reports state for it.
                  Current_Instance.Login_Button.Set_Sensitive (False);
                  Current_Instance.Refresh_Button.Set_Sensitive
                    (Info.Logged_In);
                  Current_Instance.Logout_Button.Set_Sensitive (False);
            end case;
         when Api_Key =>
            --  Enter/replace a key at any time; remove only what was
            --  stored through this window.
            Current_Instance.Login_Button.Set_Sensitive (False);
            Current_Instance.Key_Button.Set_Sensitive (True);
            Current_Instance.Refresh_Button.Set_Sensitive (Info.Configured);
            Current_Instance.Logout_Button.Set_Sensitive (Info.Stored);
      end case;

      Current_Instance.Key_Button.Set_Label
        (Coyote_App.Utils.Key_Action_Label
           (Info.Stored or else Info.Configured));
   end Update_Button_Sensitivity;

   procedure Update_Detail_Fields is
      State : constant Provider_State  := Provider_State'Val (Selected_Row);
      Kind  : constant Provider_Kind   := Provider_Kind_For (State);
      Info  : constant Credential_Info := Info_For (State);
   begin
      if Current_Instance = null then
         return;
      end if;

      Current_Instance.Status_Field.Set_Text (State_Text (Info));
      case Kind is
         when Subscription =>
            --  Detail_Caption labels the second detail row: the ChatGPT
            --  account id for subscription rows, the key preview for
            --  API-key rows.
            Current_Instance.Detail_Caption.Set_Text ("Account:");
            if Info.Logged_In and then Length (Info.Account) > 0 then
               Current_Instance.Account_Field.Set_Text
                 (To_String (Info.Account));
            elsif Info.Logged_In then
               Current_Instance.Account_Field.Set_Text ("(not reported)");
            else
               Current_Instance.Account_Field.Set_Text ("");
            end if;
         when Api_Key =>
            Current_Instance.Detail_Caption.Set_Text ("Key:");
            if Length (Info.Key_Text) > 0 then
               Current_Instance.Account_Field.Set_Text
                 (To_String (Info.Key_Text));
            elsif Info.Configured then
               Current_Instance.Account_Field.Set_Text
                 ("(configured outside this window)");
            else
               Current_Instance.Account_Field.Set_Text ("");
            end if;
      end case;

      Update_Button_Sensitivity;
   end Update_Detail_Fields;

   procedure Rebuild_Provider_List is
      Iter : Gtk_Tree_Iter;
   begin
      if Current_Instance = null or else Current_Instance.Provider_Store = null
      then
         return;
      end if;

      Current_Instance.Provider_Store.Clear;
      for P in Provider_State'Range loop
         Current_Instance.Provider_Store.Append (Iter);
         Current_Instance.Provider_Store.Set (Iter, 0, Provider_Name (P));
         Current_Instance.Provider_Store.Set
           (Iter, 1, State_Text (Info_For (P)));
      end loop;

      --  Keep the previous selection visible after refresh.  The walk
      --  target is always a valid row index of the rebuilt model.
      declare
         Selection : constant Gtk.Tree_Selection.Gtk_Tree_Selection :=
           Current_Instance.Provider_View.Get_Selection;
         Target    : Gtk.Tree_Model.Gtk_Tree_Iter;
         Walk_To   : constant Provider_Index := Selected_Row;
         Position  : Provider_Index := Provider_Index'First;
      begin
         Selection.Unselect_All;
         Target := Current_Instance.Provider_Store.Get_Iter_First;
         while Position < Walk_To loop
            Current_Instance.Provider_Store.Next (Target);
            Position := Provider_Index'Succ (Position);
         end loop;
         Selection.Select_Iter (Target);
      end;
   end Rebuild_Provider_List;

   --  ── Login poll idle ──────────────────────────────────────────────────

   function Login_Poll_Idle return Boolean;
   --  Runs on the GTK main loop while a login is active.  On completion
   --  refreshes credential state and resets the buttons.

   Poll_Source_Id : Glib.Main.G_Source_Id := 0;
   Poll_Active    : Boolean               := False;

   procedure Start_Poll is
   begin
      if Poll_Active then
         return;
      end if;
      Poll_Active    := True;
      Poll_Source_Id := Glib.Main.Timeout_Add (250, Login_Poll_Idle'Access);
   end Start_Poll;

   procedure Stop_Poll is
   begin
      if Poll_Active then
         Glib.Main.Remove (Poll_Source_Id);
         Poll_Active := False;
      end if;
   end Stop_Poll;

   function Login_Poll_Idle return Boolean is
   begin
      if Current_Instance = null then
         Poll_Active := False;
         return False;
      end if;

      if not Outcome.Finished then
         return True;
      end if;

      Poll_Active                   := False;
      Current_Instance.Login_Active := False;

      if Outcome.Succeeded then
         Current_Instance.Status.Set_Text ("OpenAI Codex login complete");
      else
         Current_Instance.Status.Set_Text
           ("Login failed: " & Outcome.Error_Text);
         Ada.Text_IO.Put_Line
           (Ada.Text_IO.Standard_Error,
            "[!] OpenAI Codex login failed: " & Outcome.Error_Text);
      end if;

      Rebuild_Provider_List;
      Update_Detail_Fields;
      return False;
   end Login_Poll_Idle;

   --  ── Modal API key entry ──────────────────────────────────────────────

   procedure Edit_Key
     (Parent   :     Gtk.Window.Gtk_Window;
      Name     :     String;
      Key      : out Unbounded_String;
      Accepted : out Boolean)
   is
      Dialog : Gtk.Dialog.Gtk_Dialog;
      Field  : Gtk.GEntry.Gtk_Entry;
      Label  : Gtk.Label.Gtk_Label;
      Dummy  : Gtk.Widget.Gtk_Widget;
      Result : Gtk.Dialog.Gtk_Response_Type;
   begin
      Key      := Null_Unbounded_String;
      Accepted := False;
      Gtk.Dialog.Gtk_New (Dialog);
      Dialog.Set_Title ("coyote : Enter API Key");
      Dialog.Set_Transient_For (Parent);
      Dialog.Set_Modal (True);
      Gtk.Label.Gtk_New (Label, Name & " API key:");
      Label.Set_Halign (Gtk.Widget.Align_Start);
      Dialog.Get_Content_Area.Pack_Start (Label, False, False, 8);
      Gtk.GEntry.Gtk_New (Field);
      Field.Set_Visibility (False);
      Field.Set_Width_Chars (48);
      Dialog.Get_Content_Area.Pack_Start (Field, False, False, 8);
      Dummy := Dialog.Add_Button ("_Store", Gtk.Dialog.Gtk_Response_OK);
      Dummy := Dialog.Add_Button ("_Cancel", Gtk.Dialog.Gtk_Response_Cancel);
      pragma Unreferenced (Dummy);
      Dialog.Set_Default_Response (Gtk.Dialog.Gtk_Response_OK);
      Dialog.Show_All;
      Field.Grab_Focus;
      Result   := Dialog.Run;
      Accepted := Result = Gtk.Dialog.Gtk_Response_OK;
      declare
         Value : constant String :=
           Ada.Strings.Fixed.Trim (Field.Get_Text, Ada.Strings.Both);
      begin
         Dialog.Destroy;
         --  An empty entry stores nothing; clearing is Logout's job.
         if Accepted and then Value'Length > 0 then
            Key := To_Unbounded_String (Value);
         else
            Accepted := False;
         end if;
      end;
   end Edit_Key;

   --  ── Button handlers ──────────────────────────────────────────────────

   procedure On_Login_Clicked
     (Self : access Gtk.Button.Gtk_Button_Record'Class)
   is
      pragma Unreferenced (Self);
   begin
      if Current_Instance = null or else Current_Instance.Login_Active then
         return;
      end if;

      Reap_Login_Task;
      Outcome.Clear;
      Current_Instance.Login_Active := True;
      Current_Instance.Status.Set_Text
        ("Waiting for browser authorization...");
      Update_Button_Sensitivity;

      Login_Handle := new Login_Task_Type;
      Start_Poll;
   end On_Login_Clicked;

   procedure On_Key_Clicked
     (Self : access Gtk.Button.Gtk_Button_Record'Class)
   is
      pragma Unreferenced (Self);
      State    : Provider_State;
      Key      : Unbounded_String;
      Accepted : Boolean;
   begin
      if Current_Instance = null or else Current_Instance.Login_Active then
         return;
      end if;

      State := Provider_State'Val (Selected_Row);
      Edit_Key
        (Parent   => Current_Instance.Window,
         Name     => Provider_Name (State),
         Key      => Key,
         Accepted => Accepted);
      if not Accepted then
         Current_Instance.Status.Set_Text ("API key unchanged");
         return;
      end if;

      begin
         LLM.Auth.Save_Api_Key (Provider_Id (State), To_String (Key));
      exception
         when E : others =>
            Ada.Text_IO.Put_Line
              (Ada.Text_IO.Standard_Error,
               "[!] API key save failed: "
               & Ada.Exceptions.Exception_Message (E));
            Current_Instance.Status.Set_Text
              ("Key save failed: " & Ada.Exceptions.Exception_Message (E));
            return;
      end;

      Rebuild_Provider_List;
      Update_Detail_Fields;
      Current_Instance.Status.Set_Text
        ("API key stored; refreshing model catalogue...");
      if Current_Instance.Queue /= null then
         Current_Instance.Queue.Enqueue
           ((Kind => Coyote_GUI.Prompt_Queue.Refresh_Models,
             Target_Agent_Id => Ada.Strings.Unbounded.Null_Unbounded_String));
      end if;
   end On_Key_Clicked;

   procedure On_Refresh_Clicked
     (Self : access Gtk.Button.Gtk_Button_Record'Class)
   is
      pragma Unreferenced (Self);
      State : Provider_State;
      Info  : Credential_Info;
   begin
      if Current_Instance = null then
         return;
      end if;

      State := Provider_State'Val (Selected_Row);
      Info  := Info_For (State);

      case State is
         when Codex_Subscription =>
            if Info.Logged_In then
               Current_Instance.Status.Set_Text ("Refreshing token...");
               begin
                  declare
                     Creds : LLM.Auth.Provider_Credentials :=
                       LLM.Auth.Load_Credentials ("codex");
                  begin
                     LLM.Auth.Codex.Ensure_Valid (Creds);
                     Current_Instance.Status.Set_Text ("Token refreshed");
                  end;
               exception
                  when E : LLM.Auth.Codex.Auth_Error =>
                     Ada.Text_IO.Put_Line
                       (Ada.Text_IO.Standard_Error,
                        "[!] OpenAI Codex token refresh failed: "
                        & Ada.Exceptions.Exception_Message (E));
                     Current_Instance.Status.Set_Text
                       ("Refresh failed: "
                        & Ada.Exceptions.Exception_Message (E));
               end;
               Rebuild_Provider_List;
               Update_Detail_Fields;
            end if;
         when GitHub_Copilot_Subscription =>
            Current_Instance.Status.Set_Text
              ("Copilot tokens refresh automatically on use");
         when OpenAI_Key | Anthropic_Key | OpenRouter_Key | OpenCode_Go_Key
            | Ollama_Key =>
            --  Catalogue work runs on the agent task; nothing to refresh
            --  locally beyond rebuilding the credential state.
            Rebuild_Provider_List;
            Update_Detail_Fields;
            Current_Instance.Status.Set_Text
              ("Refreshing model catalogue...");
            if Current_Instance.Queue /= null then
               Current_Instance.Queue.Enqueue
                 ((Kind => Coyote_GUI.Prompt_Queue.Refresh_Models,
                   Target_Agent_Id =>
                     Ada.Strings.Unbounded.Null_Unbounded_String));
            end if;
      end case;
   end On_Refresh_Clicked;

   procedure On_Logout_Clicked
     (Self : access Gtk.Button.Gtk_Button_Record'Class)
   is
      pragma Unreferenced (Self);
      State : Provider_State;
   begin
      if Current_Instance = null then
         return;
      end if;

      State := Provider_State'Val (Selected_Row);
      case Provider_Kind_For (State) is
         when Subscription =>
            if State = Codex_Subscription then
               LLM.Auth.Save_Credentials ("codex", (others => <>));
               Current_Instance.Status.Set_Text
                 ("OpenAI Codex subscription removed");
            end if;
         when Api_Key =>
            begin
               --  An empty key removes the stored "apiKey" field and keeps
               --  the provider's other credential data intact.
               LLM.Auth.Save_Api_Key (Provider_Id (State), "");
               Current_Instance.Status.Set_Text ("API key removed");
            exception
               when E : others =>
                  Ada.Text_IO.Put_Line
                    (Ada.Text_IO.Standard_Error,
                     "[!] API key removal failed: "
                     & Ada.Exceptions.Exception_Message (E));
                  Current_Instance.Status.Set_Text
                    ("Key removal failed: "
                     & Ada.Exceptions.Exception_Message (E));
            end;
      end case;

      Rebuild_Provider_List;
      Update_Detail_Fields;
   end On_Logout_Clicked;

   procedure On_Selection_Changed
     (Self : access Gtk.Tree_Selection.Gtk_Tree_Selection_Record'Class)
   is
      Model : Gtk.Tree_Model.Gtk_Tree_Model;
      Iter  : Gtk.Tree_Model.Gtk_Tree_Iter;
   begin
      if Current_Instance = null then
         return;
      end if;
      Self.Get_Selected (Model, Iter);
      if Iter = Gtk.Tree_Model.Null_Iter then
         return;
      end if;
      declare
         use Gtk.Tree_Model;
         Path    : constant Gtk_Tree_Path   := Get_Path (Model, Iter);
         Indices : constant Glib.Gint_Array := Get_Indices (Path);
      begin
         if Indices'Length > 0
           and then Indices (Indices'First) >= 0
           and then Indices (Indices'First) <= Glib.Gint (Provider_Index'Last)
         then
            Selected_Row := Provider_Index (Indices (Indices'First));
         end if;
         Gtk.Tree_Model.Path_Free (Path);
      end;
      Update_Detail_Fields;
   exception
      when others =>
         null;
   end On_Selection_Changed;

   function On_Window_Delete
     (Self  : access Gtk.Widget.Gtk_Widget_Record'Class;
      Event : Gdk.Event.Gdk_Event)
      return Boolean
   is
      pragma Unreferenced (Self, Event);
   begin
      --  A running login keeps going; the outcome lands when the window
      --  is reopened.  Hide rather than destroy so the instance stays
      --  reusable, matching the Sandbox Profiles manager.  Any poll left
      --  over without an active login is stopped here.
      if Current_Instance /= null and then Current_Instance.Window /= null then
         if not Current_Instance.Login_Active then
            Stop_Poll;
         end if;
         Current_Instance.Window.Hide;
      end if;
      return True;
   end On_Window_Delete;

   function On_Key_Press
     (Self  : access Gtk.Widget.Gtk_Widget_Record'Class;
      Event : Gdk.Event.Gdk_Event_Key)
      return Boolean
   is
      pragma Unreferenced (Self);
      use type Gdk.Types.Gdk_Key_Type;
   begin
      if Event.Keyval = Gdk.Types.Keysyms.GDK_LC_w
        and then (Event.State and Gdk.Types.Control_Mask) /= 0
      then
         if Current_Instance /= null and then Current_Instance.Window /= null
         then
            if not Current_Instance.Login_Active then
               Stop_Poll;
            end if;
            Current_Instance.Window.Hide;
         end if;
         return True;
      end if;
      return False;
   end On_Key_Press;

   --  ── Public operations ────────────────────────────────────────────────

   procedure Create
     (S            : aliased in out Instance;
      Main_Window  :     not null access Gtk.Window.Gtk_Window_Record'Class;
      Prompt_Queue :            not null access Coyote_GUI.Prompt_Queue.Queue)
   is
      Content    : Gtk.Box.Gtk_Box;
      Detail     : Gtk.Frame.Gtk_Frame;
      Detail_Box : Gtk.Box.Gtk_Box;
      Grid       : Gtk.Box.Gtk_Box;
      Row_Box    : Gtk.Box.Gtk_Box;
      Label      : Gtk.Label.Gtk_Label;
      Scroll     : Gtk.Scrolled_Window.Gtk_Scrolled_Window;
      Actions    : Gtk.Box.Gtk_Box;
      Mnemonics  : Coyote_GUI.Mnemonics.Registry;
      pragma Unreferenced (Mnemonics);
      Renderer : Gtk.Cell_Renderer_Text.Gtk_Cell_Renderer_Text;
      Column   : Gtk.Tree_View_Column.Gtk_Tree_View_Column;
   begin
      if S.Created then
         return;
      end if;

      S.Main_Window := Main_Window;
      S.Queue       := Prompt_Queue.all'Unchecked_Access;
      Gtk.Window.Gtk_New (S.Window, Gtk.Enums.Window_Toplevel);
      Current_Instance := S'Unchecked_Access;
      S.Window.Set_Title ("coyote : Providers");
      S.Window.Set_Transient_For (Main_Window);
      S.Window.Set_Default_Size (520, 380);
      S.Window.Set_Size_Request (440, 300);
      S.Window.On_Delete_Event (On_Window_Delete'Access);
      S.Window.On_Key_Press_Event (On_Key_Press'Access);

      Gtk.Box.Gtk_New_Vbox (Content, False, 4);
      Content.Set_Border_Width (8);
      S.Window.Add (Content);

      Gtk.Label.Gtk_New (Label, "Provider:");
      Label.Set_Halign (Gtk.Widget.Align_Start);
      Content.Pack_Start (Label, False, False, 0);

      Gtk.List_Store.Gtk_New
        (S.Provider_Store,
        (1  => Glib.GType_String,
          2 => Glib.GType_String));
      Gtk.Tree_View.Gtk_New (S.Provider_View, S.Provider_Store);
      Gtk.Cell_Renderer_Text.Gtk_New (Renderer);
      Gtk.Tree_View_Column.Gtk_New (Column);
      Column.Set_Title ("Provider");
      Column.Pack_Start (Renderer, True);
      Column.Add_Attribute (Renderer, "text", 0);
      declare
         Dummy : Glib.Gint;
         pragma Unreferenced (Dummy);
      begin
         Dummy := S.Provider_View.Append_Column (Column);
      end;
      Gtk.Tree_View_Column.Gtk_New (Column);
      Column.Set_Title ("State");
      Gtk.Cell_Renderer_Text.Gtk_New (Renderer);
      Column.Pack_Start (Renderer, True);
      Column.Add_Attribute (Renderer, "text", 1);
      declare
         Dummy : Glib.Gint;
         pragma Unreferenced (Dummy);
      begin
         Dummy := S.Provider_View.Append_Column (Column);
      end;
      S.Provider_View.Set_Headers_Visible (True);

      Gtk.Scrolled_Window.Gtk_New (Scroll);
      Scroll.Set_Policy (Gtk.Enums.Policy_Never, Gtk.Enums.Policy_Automatic);
      Scroll.Add (S.Provider_View);
      Scroll.Set_Size_Request (-1, 130);
      Content.Pack_Start (Scroll, False, False, 0);

      S.Provider_View.Get_Selection.On_Changed (On_Selection_Changed'Access);

      Gtk.Frame.Gtk_New (Detail);
      Detail.Set_Label ("Selected provider");
      Gtk.Box.Gtk_New_Vbox (Detail_Box, False, 3);
      Detail.Add (Detail_Box);
      Content.Pack_Start (Detail, False, False, 4);

      Gtk.Box.Gtk_New_Hbox (Grid, False, 8);
      Gtk.Label.Gtk_New (Label, "Status:");
      Grid.Pack_Start (Label, False, False, 0);
      Gtk.Label.Gtk_New (S.Status_Field, "Not configured");
      S.Status_Field.Set_Halign (Gtk.Widget.Align_Start);
      Grid.Pack_Start (S.Status_Field, False, False, 0);
      Detail_Box.Pack_Start (Grid, False, False, 0);

      Gtk.Box.Gtk_New_Hbox (Row_Box, False, 8);
      Gtk.Label.Gtk_New (S.Detail_Caption, "Account:");
      Row_Box.Pack_Start (S.Detail_Caption, False, False, 0);
      Gtk.Label.Gtk_New (S.Account_Field, "");
      S.Account_Field.Set_Halign (Gtk.Widget.Align_Start);
      Row_Box.Pack_Start (S.Account_Field, False, False, 0);
      Detail_Box.Pack_Start (Row_Box, False, False, 0);

      Gtk.Box.Gtk_New_Hbox (Actions, False, 4);
      Gtk.Button.Gtk_New_With_Mnemonic (S.Login_Button, "_Login...");
      Gtk.Button.Gtk_New_With_Mnemonic (S.Key_Button, "Enter _Key...");
      Gtk.Button.Gtk_New_With_Mnemonic (S.Refresh_Button, "_Refresh");
      Gtk.Button.Gtk_New_With_Mnemonic (S.Logout_Button, "_Logout");
      S.Login_Button.On_Clicked (On_Login_Clicked'Access);
      S.Key_Button.On_Clicked (On_Key_Clicked'Access);
      S.Refresh_Button.On_Clicked (On_Refresh_Clicked'Access);
      S.Logout_Button.On_Clicked (On_Logout_Clicked'Access);
      Actions.Pack_Start (S.Login_Button, False, False, 0);
      Actions.Pack_Start (S.Key_Button, False, False, 0);
      Actions.Pack_Start (S.Refresh_Button, False, False, 0);
      Actions.Pack_Start (S.Logout_Button, False, False, 0);
      Content.Pack_Start (Actions, False, False, 4);

      Gtk.Label.Gtk_New (S.Status, "Provider state loaded");
      S.Status.Set_Halign (Gtk.Widget.Align_Start);
      S.Status.Set_Line_Wrap (True);
      Content.Pack_End (S.Status, False, False, 0);

      S.Created := True;
      Rebuild_Provider_List;
      Update_Detail_Fields;
   end Create;

   function Is_Created (S : Instance) return Boolean is
   begin
      return S.Created;
   end Is_Created;

   function Window_Title (S : Instance) return String is
   begin
      if not S.Created then
         return "";
      end if;
      return S.Window.Get_Title;
   end Window_Title;

   procedure Show (S : in out Instance) is
   begin
      if S.Created then
         Refresh (S);
         S.Window.Show_All;
         S.Window.Present;
         S.Provider_View.Grab_Focus;
      end if;
   end Show;

   procedure Refresh (S : in out Instance) is
   begin
      if not S.Created then
         return;
      end if;
      Rebuild_Provider_List;
      Update_Detail_Fields;
   end Refresh;

   function Login_Running (S : Instance) return Boolean is
   begin
      return S.Login_Active;
   end Login_Running;

end Coyote_GUI.Providers_Window;
