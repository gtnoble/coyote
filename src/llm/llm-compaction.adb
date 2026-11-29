--  LLM.Compaction body.
--
--  Project: coyote
--  For revision history, see the project version-control log.

with Ada.Strings.Fixed;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with GNATCOLL.JSON;

with LLM.User_Images;

package body LLM.Compaction is

   use type GNATCOLL.JSON.JSON_Value_Type;
   use type LLM.Types.Content_Block_Kind;
   use type LLM.Types.Role;

   function Prompt_Context_Tokens (Usage : LLM.Types.Usage) return Natural is
   begin
      if Usage.Context_Tokens > 0 then
         return Usage.Context_Tokens;
      end if;

      if Usage.Input > 0 then
         return Usage.Input + Usage.Cache_Read + Usage.Cache_Write;
      end if;

      return 0;
   end Prompt_Context_Tokens;

   function Ceil_Quarter (Chars : Natural) return Natural is
   begin
      if Chars = 0 then
         return 0;
      elsif Chars mod 4 = 0 then
         return Chars / 4;
      else
         return (Chars / 4) + 1;
      end if;
   end Ceil_Quarter;

   --  ── Image-token accounting for tool results ──────────────────────────
   --
   --  Tool-result images are stored as base64 text.  Charging that payload at
   --  four characters per token billed a 1024x768 screenshot as 33,820
   --  tokens, which for one long screenshot-browsing history produced an
   --  estimate 88x the provider's reported count.  That inflated figure is
   --  what drove the textual context percentage past Natural'Last / 100 and
   --  aborted prompt handling with a Constraint_Error.  Images are now
   --  charged by geometry using the same tile schedule as user images.

   --  Conservative charge for a container whose geometry cannot be read from
   --  its header: three 512-pixel tiles per axis.
   Unknown_Image_Tokens : constant Natural := 85 + 170 * 3 * 3;

   function Tile_Tokens (Width, Height : Natural) return Natural is
     (85 + 170 * ((Width + 511) / 512) * ((Height + 511) / 512));

   function Base64_Value (C : Character) return Integer is
   begin
      case C is
         when 'A' .. 'Z' =>
            return Character'Pos (C) - Character'Pos ('A');
         when 'a' .. 'z' =>
            return Character'Pos (C) - Character'Pos ('a') + 26;
         when '0' .. '9' =>
            return Character'Pos (C) - Character'Pos ('0') + 52;
         when '+' =>
            return 62;
         when '/' =>
            return 63;
         when others =>
            return -1;
      end case;
   end Base64_Value;

   --  Decode at most Max_Bytes of a base64 payload.  Stops at padding or at
   --  the first non-alphabet character and returns the bytes decoded so far.
   function Base64_Prefix
     (Data : String; Max_Bytes : Positive) return String
   is
      Result : String (1 .. Max_Bytes);
      Last   : Natural := 0;
      Acc    : Natural := 0;
      Bits   : Natural := 0;
   begin
      for C of Data loop
         declare
            Value : constant Integer := Base64_Value (C);
         begin
            exit when Value < 0;
            Acc  := Acc * 64 + Natural (Value);
            Bits := Bits + 6;
            if Bits >= 8 then
               Bits   := Bits - 8;
               Last   := Last + 1;
               Result (Last) := Character'Val ((Acc / (2 ** Bits)) mod 256);
               Acc    := Acc mod (2 ** Bits);
               exit when Last = Max_Bytes;
            end if;
         end;
      end loop;
      return Result (1 .. Last);
   end Base64_Prefix;

   --  Read image geometry from the container header.  Only PNG, GIF, and JPEG
   --  are recognised; everything else falls back to the conservative charge.
   function Image_Size
     (Media_Type : String; Header : String; Width, Height : out Natural)
      return Boolean
   is
      --  PNG IHDR dimensions are four-byte big-endian values.
      function Big_Endian (Index : Positive) return Natural is
        (Natural (Character'Pos (Header (Index))) * 16_777_216
         + Natural (Character'Pos (Header (Index + 1))) * 65_536
         + Natural (Character'Pos (Header (Index + 2))) * 256
         + Natural (Character'Pos (Header (Index + 3))));

      function Little_Endian (Index : Positive) return Natural is
        (Natural (Character'Pos (Header (Index)))
         + Natural (Character'Pos (Header (Index + 1))) * 256);
   begin
      Width  := 0;
      Height := 0;

      if Media_Type = "image/png"
        and then Header'Length >= 24
        and then Header (Header'First + 1 .. Header'First + 3) = "PNG"
        and then Header (Header'First + 12 .. Header'First + 15) = "IHDR"
      then
         Width  := Big_Endian (Header'First + 16);
         Height := Big_Endian (Header'First + 20);
         return Width > 0 and then Height > 0;

      elsif Media_Type = "image/gif"
        and then Header'Length >= 10
        and then
        (Header (Header'First .. Header'First + 5) = "GIF87a"
         or else Header (Header'First .. Header'First + 5) = "GIF89a")
      then
         Width  := Little_Endian (Header'First + 6);
         Height := Little_Endian (Header'First + 8);
         return Width > 0 and then Height > 0;

      elsif Media_Type = "image/jpeg"
        and then Header'Length >= 3
        and then Character'Pos (Header (Header'First)) = 16#FF#
        and then Character'Pos (Header (Header'First + 1)) = 16#D8#
      then
         --  Walk the segment chain to the first start-of-frame marker, which
         --  carries the frame dimensions.
         declare
            I : Positive := Header'First + 2;
         begin
            while I + 8 <= Header'Last loop
               exit when Character'Pos (Header (I)) /= 16#FF#;
               declare
                  Marker : constant Natural :=
                    Character'Pos (Header (I + 1));
               begin
                  if Marker in 16#C0# .. 16#CF#
                    and then Marker not in 16#C4# | 16#C8# | 16#CC#
                  then
                     Height := Little_Endian (I + 4);
                     Width  := Little_Endian (I + 6);
                     return Width > 0 and then Height > 0;
                  end if;
                  I := I + 2 + Little_Endian (I + 2);
               end;
            end loop;
         end;
      end if;

      return False;
   end Image_Size;

   function Tool_Result_Image_Tokens
     (Media_Type : String; Data : String) return Natural
   is
      Header : constant String := Base64_Prefix (Data, 64);
      Width  : Natural;
      Height : Natural;
   begin
      if Image_Size (Media_Type, Header, Width, Height) then
         return Tile_Tokens (Width, Height);
      end if;
      return Unknown_Image_Tokens;
   end Tool_Result_Image_Tokens;

   procedure Append_With_Separator
     (Target : in out Unbounded_String; Fragment : String; Separator : String)
   is
   begin
      if Fragment'Length = 0 then
         return;
      end if;

      if Length (Target) > 0 then
         Append (Target, Separator);
      end if;

      Append (Target, Fragment);
   end Append_With_Separator;

   procedure Append_Line (Target : in out Unbounded_String; Line : String) is
   begin
      Append_With_Separator
        (Target => Target, Fragment => Line, Separator => "" & ASCII.LF);
   end Append_Line;

   function Scalar_Image (Value : GNATCOLL.JSON.JSON_Value) return String is
   begin
      if Value.Kind = GNATCOLL.JSON.JSON_String_Type then
         return Value.Get;
      end if;

      return GNATCOLL.JSON.Write (Value);
   end Scalar_Image;

   function Render_Tool_Call (Block : LLM.Types.Content_Block) return String is
      Tool_Name : constant String := To_String (Block.Tool_Name);
      Raw_Args  : constant String := To_String (Block.Arguments_Json);
      Parsed    : constant GNATCOLL.JSON.Read_Result :=
        GNATCOLL.JSON.Read (Raw_Args);
      Fields    : Unbounded_String;
      First     : Boolean                            := True;

      procedure Collect_Field
        (Name : GNATCOLL.JSON.UTF8_String; Value : GNATCOLL.JSON.JSON_Value)
      is
      begin
         if not First then
            Append (Fields, ", ");
         end if;

         First := False;
         Append (Fields, Name);
         Append (Fields, "=");
         Append (Fields, Scalar_Image (Value));
      end Collect_Field;
   begin
      if Parsed.Success
        and then Parsed.Value.Kind = GNATCOLL.JSON.JSON_Object_Type
      then
         Parsed.Value.Map_JSON_Object (Collect_Field'Access);
         return Tool_Name & "(" & To_String (Fields) & ")";
      elsif Raw_Args'Length > 0 then
         return Tool_Name & "(" & Raw_Args & ")";
      else
         return Tool_Name & "()";
      end if;
   end Render_Tool_Call;

   --  Forward declarations.
   function Trim_Left (S : String) return String;
   function Trim_Right (S : String) return String;

   function Truncate (Text : String; Max_Length : Natural) return String is
   begin
      if Text'Length <= Max_Length then
         return Text;
      elsif Max_Length = 0 then
         return "";
      else
         return Text (Text'First .. Text'First + Max_Length - 1);
      end if;
   end Truncate;

   --  Strip the <analysis>...</analysis> block from a compaction
   --  summary (REQ-CORE-066).
   function Strip_Analysis_Block (Summary : String) return String is
      Open_Pos  : constant Natural :=
        Ada.Strings.Fixed.Index (Summary, "<analysis>");
      Close_Pos : Natural          := 0;
   begin
      if Open_Pos = 0 then
         return Summary;
      end if;

      Close_Pos :=
        Ada.Strings.Fixed.Index
          (Summary (Open_Pos .. Summary'Last), "</analysis>");

      if Close_Pos = 0 then
         --  Malformed: opening tag without closing tag;
         --  strip from the opening tag to end.
         return Summary (Summary'First .. Open_Pos - 1);
      end if;

      declare
         Before : constant String := Summary (Summary'First .. Open_Pos - 1);
         After  : constant String :=
           Summary (Open_Pos + Close_Pos + 11 .. Summary'Last);
         Result : Unbounded_String;
      begin
         --  Trim trailing whitespace from Before.
         declare
            Trimmed_Before : constant String := Trim_Right (Before);
         begin
            Append (Result, Trimmed_Before);
         end;

         --  Trim leading whitespace from After.
         declare
            Trimmed_After : constant String := Trim_Left (After);
         begin
            if Trimmed_After'Length > 0 then
               if Trimmed_After (Trimmed_After'First) /= ASCII.LF then
                  Append (Result, "" & ASCII.LF);
               end if;
               Append (Result, Trimmed_After);
            end if;
         end;

         return To_String (Result);
      end;
   end Strip_Analysis_Block;

   --  Trim leading whitespace (LF, CR, space, HT).
   function Trim_Left (S : String) return String is
      First : Positive := S'First;
   begin
      while First <= S'Last
        and then
        (S (First) = ' ' or else S (First) = ASCII.LF
         or else S (First) = ASCII.CR or else S (First) = ASCII.HT)
      loop
         First := First + 1;
      end loop;

      if First > S'Last then
         return "";
      end if;

      return S (First .. S'Last);
   end Trim_Left;

   --  Trim trailing whitespace (LF, CR, space, HT).
   function Trim_Right (S : String) return String is
      Last : Integer := S'Last;
   begin
      while Last >= S'First
        and then
        (S (Last) = ' ' or else S (Last) = ASCII.LF or else S (Last) = ASCII.CR
         or else S (Last) = ASCII.HT)
      loop
         Last := Last - 1;
      end loop;

      if Last < S'First then
         return "";
      end if;

      return S (S'First .. Last);
   end Trim_Right;

   function Build_Compact_Prompt
     (Conversation     : String;
      Previous_Summary : String  := "";
      Is_Partial       : Boolean := False)
      return String
   is
      Result : Unbounded_String;
   begin
      if Is_Partial then
         Append
           (Result,
            "The conversation below represents the earlier portion of a"
            & " longer session.  Summarise it as a continuation preamble."
            & "  The continuation agent will receive this summary"
            & " prefixed with ""This session is being continued from a"
            & " previous conversation that ran out of context.""" & ASCII.LF
            & ASCII.LF);
      end if;

      Append (Result, "<conversation>" & ASCII.LF);
      Append (Result, Conversation);
      Append (Result, ASCII.LF & "</conversation>" & ASCII.LF & ASCII.LF);

      if Previous_Summary'Length > 0 then
         Append (Result, "<previous-summary>" & ASCII.LF);
         Append (Result, Previous_Summary);
         Append
           (Result, ASCII.LF & "</previous-summary>" & ASCII.LF & ASCII.LF);
         Append (Result, Update_Summarization_Prompt);
      else
         Append (Result, Summarization_Prompt);
      end if;

      return To_String (Result);
   end Build_Compact_Prompt;

   function Estimate_Tokens (Msg : LLM.Types.Message) return Natural is
      Characters : Natural := 0;
      Image_Tokens : Natural := 0;
   begin
      for Block of Msg.Content loop
         case Block.Kind is
            when LLM.Types.Text_Block =>
               Characters := Characters + Length (Block.Text);
            when LLM.Types.User_Image_Block =>
               Image_Tokens :=
                 Image_Tokens
                 + Tile_Tokens (Block.Image.Width, Block.Image.Height);
            when LLM.Types.Thinking_Block =>
               Characters := Characters + Length (Block.Thinking);
            when LLM.Types.Tool_Call_Block =>
               Characters := Characters + Length (Block.Arguments_Json);
            when LLM.Types.Tool_Result_Block =>
               if Length (Block.Media_Type) > 0 then
                  Image_Tokens :=
                    Image_Tokens
                    + Tool_Result_Image_Tokens
                        (To_String (Block.Media_Type),
                         To_String (Block.Result_Text));
               else
                  Characters := Characters + Length (Block.Result_Text);
               end if;
         end case;
      end loop;

      return Image_Tokens + Ceil_Quarter (Characters);
   end Estimate_Tokens;

   function Estimate_Context_Tokens
     (History : LLM.Types.Message_Vectors.Vector) return Natural
   is
      Sum : Natural := 0;
   begin
      if not History.Is_Empty then
         for I in reverse History.First_Index .. History.Last_Index loop
            if History.Element (I).Role = LLM.Types.Assistant then
               declare
                  Actual_Used : constant Natural :=
                    Prompt_Context_Tokens (History.Element (I).Tok_Usage);
               begin
                  if Actual_Used > 0 then
                     Sum := Actual_Used;
                     if I < History.Last_Index then
                        for J in I + 1 .. History.Last_Index loop
                           Sum := Sum + Estimate_Tokens (History.Element (J));
                        end loop;
                     end if;
                     return Sum;
                  end if;
               end;
               --  Keep scanning: an aborted or empty assistant reply can omit
               --  usage, and an older measured request is still a far better
               --  anchor than summing the entire history from scratch.
            end if;
         end loop;
      end if;

      for Msg of History loop
         Sum := Sum + Estimate_Tokens (Msg);
      end loop;

      return Sum;
   end Estimate_Context_Tokens;

   function Should_Compact
     (Context_Tokens : Natural;
      Context_Window : Natural;
      Settings       : Compact_Settings)
      return Boolean
   is
      Threshold : constant Natural :=
        Natural
          ((Long_Long_Integer (Context_Window)
            * Long_Long_Integer (Settings.Threshold_Percent))
           / 100);
   begin
      return
        Settings.Enabled and then not Settings.Tripped
        and then Context_Tokens >= Threshold;
   end Should_Compact;

   function Find_Cut_Point
     (History  : LLM.Types.Message_Vectors.Vector;
      Settings : Compact_Settings)
      return Natural
   is
      Accumulated     : Natural := 0;
      Threshold_Index : Natural := 0;
      Found_Threshold : Boolean := False;
   begin
      if History.Is_Empty then
         return 0;
      end if;

      --  Walk backward from newest to find where Keep_Recent_Tokens
      --  tokens are covered.
      for I in reverse History.First_Index .. History.Last_Index loop
         Accumulated := Accumulated + Estimate_Tokens (History.Element (I));
         if Accumulated >= Natural (Settings.Keep_Recent_Tokens) then
            Threshold_Index := I;
            Found_Threshold := True;
            exit;
         end if;
      end loop;

      if not Found_Threshold then
         return 0;
      end if;

      --  Move cut forward to the nearest user-message boundary so that
      --  whole turns are preserved (the cut is the index of the FIRST
      --  message to keep).
      for I in reverse History.First_Index .. Threshold_Index loop
         if History.Element (I).Role = LLM.Types.User then
            if I = History.First_Index then
               return 0;
            else
               return I;
            end if;
         end if;
      end loop;

      return 0;
   end Find_Cut_Point;

   function Serialize_Conversation
     (Messages : LLM.Types.Message_Vectors.Vector) return String
   is
      Result : Unbounded_String;
   begin
      for Msg of Messages loop
         declare
            Serialized : Unbounded_String;
         begin
            if Msg.Role = LLM.Types.User then
               declare
                  Text : Unbounded_String;
                  Number : Natural := 0;
               begin
                  for Block of Msg.Content loop
                     if Block.Kind = LLM.Types.Text_Block then
                        Append_With_Separator
                          (Text, To_String (Block.Text), "" & ASCII.LF);
                     elsif Block.Kind = LLM.Types.User_Image_Block then
                        Number := Number + 1;
                        Append_With_Separator
                          (Text, LLM.User_Images.Marker (Block.Image, Number),
                           "" & ASCII.LF);
                     end if;
                  end loop;
                  Append_Line (Serialized, "[User]: " & To_String (Text));
               end;
            elsif Msg.Role = LLM.Types.Assistant then
               declare
                  Assistant_Text     : Unbounded_String;
                  Assistant_Thinking : Unbounded_String;
                  Tool_Calls         : Unbounded_String;
               begin
                  for Block of Msg.Content loop
                     case Block.Kind is
                        when LLM.Types.Text_Block =>
                           Append_With_Separator
                             (Target    => Assistant_Text,
                              Fragment  => To_String (Block.Text),
                              Separator => "" & ASCII.LF);
                        when LLM.Types.Thinking_Block =>
                           Append_With_Separator
                             (Target    => Assistant_Thinking,
                              Fragment  => To_String (Block.Thinking),
                              Separator => "" & ASCII.LF);
                        when LLM.Types.Tool_Call_Block =>
                           Append_With_Separator
                             (Target    => Tool_Calls,
                              Fragment  => Render_Tool_Call (Block),
                              Separator => "; ");
                        when others =>
                           null;
                     end case;
                  end loop;

                  if Length (Assistant_Text) > 0 then
                     Append_Line
                       (Serialized,
                        "[Assistant]: " & To_String (Assistant_Text));
                  end if;

                  if Length (Assistant_Thinking) > 0 then
                     Append_Line
                       (Serialized,
                        "[Assistant thinking]: "
                        & To_String (Assistant_Thinking));
                  end if;

                  if Length (Tool_Calls) > 0 then
                     Append_Line
                       (Serialized,
                        "[Assistant tool calls]: " & To_String (Tool_Calls));
                  end if;
               end;
            elsif LLM.Types.Role'Image (Msg.Role) = "COMPACTION_SUMMARY" then
               declare
                  Text : Unbounded_String;
               begin
                  for Block of Msg.Content loop
                     if Block.Kind = LLM.Types.Text_Block then
                        Append_With_Separator
                          (Target    => Text,
                           Fragment  => To_String (Block.Text),
                           Separator => "" & ASCII.LF);
                     end if;
                  end loop;

                  Append_Line (Serialized, "[Summary]: " & To_String (Text));
               end;
            else
               declare
                  Tool_Result : Unbounded_String;
               begin
                  for Block of Msg.Content loop
                     case Block.Kind is
                        when LLM.Types.Tool_Result_Block =>
                           Append_With_Separator
                             (Target    => Tool_Result,
                              Fragment  => To_String (Block.Result_Text),
                              Separator => "" & ASCII.LF);
                        when LLM.Types.Text_Block =>
                           Append_With_Separator
                             (Target    => Tool_Result,
                              Fragment  => To_String (Block.Text),
                              Separator => "" & ASCII.LF);
                        when others =>
                           null;
                     end case;
                  end loop;

                  Append_Line
                    (Serialized,
                     "[Tool result]: "
                     & Truncate (To_String (Tool_Result), 2_000));
               end;
            end if;

            Append_With_Separator
              (Target    => Result,
               Fragment  => To_String (Serialized),
               Separator => ASCII.LF & ASCII.LF);
         end;
      end loop;

      return To_String (Result);
   end Serialize_Conversation;

end LLM.Compaction;
