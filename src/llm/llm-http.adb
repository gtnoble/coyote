--  LLM.HTTP body.
--
--  Project: coyote
--  For revision history, see the project version-control log.

with Interfaces.C;
with Interfaces.C.Strings;
with LLM.HTTP.Curl_Binding;
with System;

package body LLM.HTTP is

   protected Configuration is
      procedure Set_Low_Speed_Time (Value : Natural);
      function Low_Speed_Time return Natural;
   private
      Low_Speed_Time_Seconds : Natural := 0;
   end Configuration;

   protected body Configuration is
      procedure Set_Low_Speed_Time (Value : Natural) is
      begin
         Low_Speed_Time_Seconds := Value;
      end Set_Low_Speed_Time;

      function Low_Speed_Time return Natural is
      begin
         return Low_Speed_Time_Seconds;
      end Low_Speed_Time;
   end Configuration;

   procedure Configure (Low_Speed_Time_Seconds : Natural) is
   begin
      Configuration.Set_Low_Speed_Time (Low_Speed_Time_Seconds);
   end Configure;

   function Configured_Low_Speed_Time_Seconds return Natural is
   begin
      return Configuration.Low_Speed_Time;
   end Configured_Low_Speed_Time_Seconds;

   use type Curl_Binding.Code;
   use type Curl_Binding.Handle;
   use type Curl_Binding.Slist;
   use type Interfaces.C.long;
   use type LLM.Tools.Abort_Flag_Access;
   use type Interfaces.C.Strings.chars_ptr;

   function Curl_Message (Result : Curl_Binding.Code) return String is
      Ptr : constant Interfaces.C.Strings.chars_ptr :=
        Curl_Binding.Strerror (Result);
   begin
      if Ptr = Interfaces.C.Strings.Null_Ptr then
         return "unknown curl error";
      end if;

      return Interfaces.C.Strings.Value (Ptr);
   end Curl_Message;

   procedure Check (Result : Curl_Binding.Code; What : String) is
   begin
      if Result /= Curl_Binding.CURLE_OK then
         raise Curl_Error with
           What & " (curl code" & Curl_Binding.Code'Image (Result) & "): "
           & Curl_Message (Result);
      end if;
   end Check;

   procedure Initialize_Curl is
   begin
      Check
        (Curl_Binding.Global_Init (Curl_Binding.CURL_GLOBAL_DEFAULT),
         "curl_global_init");
   end Initialize_Curl;

   function Build_Slist (Headers : Header_List) return Curl_Binding.Slist is
      Result : Curl_Binding.Slist := Curl_Binding.NULL_SLIST;
   begin
      for Header of Headers.Headers loop
         declare
            Header_C : Interfaces.C.Strings.chars_ptr :=
              Interfaces.C.Strings.New_String (Header);
            Next     : constant Curl_Binding.Slist    :=
              Curl_Binding.Slist_Append (Result, Header_C);
         begin
            Interfaces.C.Strings.Free (Header_C);

            if Next = Curl_Binding.NULL_SLIST then
               if Result /= Curl_Binding.NULL_SLIST then
                  Curl_Binding.Slist_Free_All (Result);
               end if;
               raise Curl_Error with "curl_slist_append failed";
            end if;

            Result := Next;
         end;
      end loop;

      return Result;
   end Build_Slist;

   procedure Cleanup
     (H         : in out Curl_Binding.Handle;
      Headers   : in out Curl_Binding.Slist;
      URL_C     : in out Interfaces.C.Strings.chars_ptr;
      Payload_C : in out Interfaces.C.Strings.chars_ptr)
   is
   begin
      if Payload_C /= Interfaces.C.Strings.Null_Ptr then
         Interfaces.C.Strings.Free (Payload_C);
         Payload_C := Interfaces.C.Strings.Null_Ptr;
      end if;

      if URL_C /= Interfaces.C.Strings.Null_Ptr then
         Interfaces.C.Strings.Free (URL_C);
         URL_C := Interfaces.C.Strings.Null_Ptr;
      end if;

      if Headers /= Curl_Binding.NULL_SLIST then
         Curl_Binding.Slist_Free_All (Headers);
         Headers := Curl_Binding.NULL_SLIST;
      end if;

      if H /= Curl_Binding.NULL_HANDLE then
         Curl_Binding.Easy_Cleanup (H);
         H := Curl_Binding.NULL_HANDLE;
      end if;
   end Cleanup;

   function Read_Callback
     (Buffer : System.Address; Size, Count : Curl_Binding.Size_T;
      Context : System.Address) return Curl_Binding.Size_T
   with Convention => C;

   function Read_Callback
     (Buffer : System.Address; Size, Count : Curl_Binding.Size_T;
      Context : System.Address) return Curl_Binding.Size_T
   is
      use type Curl_Binding.Size_T;
      Reader : access function (Data : out String) return Natural;
      for Reader'Address use Context;
      pragma Import (Ada, Reader);
      Data : String (1 .. Natural (Size * Count));
      for Data'Address use Buffer;
      pragma Import (Ada, Data);
      N : constant Natural := Reader.all (Data);
   begin
      return (if N <= Data'Length then Curl_Binding.Size_T (N)
              else Curl_Binding.Abort_Read);
   exception
      when others => return Curl_Binding.Abort_Read;
   end Read_Callback;

   procedure Perform_Request
     (URL                     : String;
      Headers                 : Header_List;
      Use_Post                : Boolean;
      Payload                 : String;
      On_Chunk                : access procedure (Data : String);
      On_Chunk_With_Status    : access procedure
        (Data : String; Status : Natural);
      Status                  : out Natural;
      Abort_Check             : LLM.Tools.Abort_Flag_Access;
      Connect_Timeout_Seconds : Natural;
      Total_Timeout_Seconds   : Natural;
      Stream_Length           : Interfaces.Unsigned_64 := 0;
      Reader                  : access function
        (Data : out String) return Natural := null)
   is
      H         : Curl_Binding.Handle            := Curl_Binding.Easy_Init;
      Header_S  : Curl_Binding.Slist             := Curl_Binding.NULL_SLIST;
      URL_C : Interfaces.C.Strings.chars_ptr := Interfaces.C.Strings.Null_Ptr;
      Payload_C : Interfaces.C.Strings.chars_ptr :=
        Interfaces.C.Strings.Null_Ptr;
      Ctx       : aliased Write_Context;
      Response  : aliased Interfaces.C.long      := 0;
      Low_Speed_Time : constant Natural := Configuration.Low_Speed_Time;
   begin
      if On_Chunk /= null then
         Ctx.On_Chunk_Address := On_Chunk'Address;
      end if;
      if On_Chunk_With_Status /= null then
         Ctx.On_Chunk_Status_Address := On_Chunk_With_Status'Address;
      end if;
      Ctx.Handle_Address := H'Address;

      if H = Curl_Binding.NULL_HANDLE then
         raise Curl_Error with "curl_easy_init failed";
      end if;

      URL_C    := Interfaces.C.Strings.New_String (URL);
      Header_S := Build_Slist (Headers);

      Check
        (Curl_Binding.Set_No_Signal (H, 1),
         "curl_easy_setopt(CURLOPT_NOSIGNAL)");
      Check
        (Curl_Binding.Set_Low_Speed_Limit
           (H, Interfaces.C.long (Low_Speed_Limit_Bytes_Per_Second)),
         "curl_easy_setopt(CURLOPT_LOW_SPEED_LIMIT)");
      Check
        (Curl_Binding.Set_Low_Speed_Time
           (H, Interfaces.C.long (Low_Speed_Time)),
         "curl_easy_setopt(CURLOPT_LOW_SPEED_TIME)");

      if Connect_Timeout_Seconds > 0 then
         Check
           (Curl_Binding.Set_Connect_Timeout
              (H, Interfaces.C.long (Connect_Timeout_Seconds)),
            "curl_easy_setopt(CURLOPT_CONNECTTIMEOUT)");
      end if;

      if Total_Timeout_Seconds > 0 then
         Check
           (Curl_Binding.Set_Timeout
              (H, Interfaces.C.long (Total_Timeout_Seconds)),
            "curl_easy_setopt(CURLOPT_TIMEOUT)");
      end if;

      Check (Curl_Binding.Set_URL (H, URL_C), "curl_easy_setopt(CURLOPT_URL)");

      if Header_S /= Curl_Binding.NULL_SLIST then
         Check
           (Curl_Binding.Set_Http_Header (H, Header_S),
            "curl_easy_setopt(CURLOPT_HTTPHEADER)");
      end if;

      Check
        (Curl_Binding.Set_Write_Function
           (H, Curl_Binding.Ada_Write_Callback'Access),
         "curl_easy_setopt(CURLOPT_WRITEFUNCTION)");
      Check
        (Curl_Binding.Set_Write_Data (H, Ctx'Address),
         "curl_easy_setopt(CURLOPT_WRITEDATA)");

      if Abort_Check /= null then
         Check
           (Curl_Binding.Set_No_Progress (H, 0),
            "curl_easy_setopt(CURLOPT_NOPROGRESS)");
         Check
           (Curl_Binding.Set_Xfer_Info_Function
              (H, Curl_Binding.Coyote_Abort_Xfer_Info'Access),
            "curl_easy_setopt(CURLOPT_XFERINFOFUNCTION)");
         Check
           (Curl_Binding.Set_Xfer_Info_Data
              (H, Abort_Check.all.C_Flag_Address),
            "curl_easy_setopt(CURLOPT_XFERINFODATA)");
      end if;

      if Use_Post then
         Check
           (Curl_Binding.Set_Post (H, 1), "curl_easy_setopt(CURLOPT_POST)");
         if Reader /= null then
            Check
              (Curl_Binding.Set_Post_Stream
                 (H, Interfaces.C.unsigned_long_long (Stream_Length),
                  Read_Callback'Access, Reader'Address),
               "curl_easy_setopt(streaming POST)");
         else
            Payload_C := Interfaces.C.Strings.New_String (Payload);
            Check
              (Curl_Binding.Set_Post_Fields (H, Payload_C),
               "curl_easy_setopt(CURLOPT_POSTFIELDS)");
            Check
              (Curl_Binding.Set_Post_Size
                 (H, Interfaces.C.long (Payload'Length)),
               "curl_easy_setopt(CURLOPT_POSTFIELDSIZE)");
         end if;
      end if;

      declare
         Curl_Result : constant Curl_Binding.Code :=
           Curl_Binding.Easy_Perform (H);
      begin
         if Ctx.Exception_Occurred then
            raise Curl_Error
              with Ada.Strings.Unbounded.To_String (Ctx.Exception_Message);
         end if;

         --  A final HTTP refusal can arrive while the upload is in progress.
         --  Preserve 413 even if the peer then closes the sending socket.
         if Reader = null or else
           Curl_Binding.Get_Response_Code (H, Response'Access) /= 0
           or else Response /= 413
         then
            Check (Curl_Result, "curl_easy_perform");
         end if;
      end;

      Check
        (Curl_Binding.Get_Response_Code (H, Response'Access),
         "curl_easy_getinfo(CURLINFO_RESPONSE_CODE)");

      if Response < 0 then
         Status := 0;
      else
         Status := Natural (Response);
      end if;

      Cleanup (H, Header_S, URL_C, Payload_C);
   exception
      when others =>
         Cleanup (H, Header_S, URL_C, Payload_C);
         raise;
   end Perform_Request;

   procedure Add_Header (H : in out Header_List; Name : String; Value : String)
   is
   begin
      H.Headers.Append (Name & ": " & Value);
   end Add_Header;

   procedure Post
     (URL                     :     String;
      Headers                 :     Header_List;
      Payload                 :     String;
      On_Chunk                :     not null access procedure (Data : String);
      Status                  : out Natural;
      Abort_Check             :     LLM.Tools.Abort_Flag_Access := null;
      Connect_Timeout_Seconds :     Natural := 0;
      Total_Timeout_Seconds   :     Natural := 0)
   is
   begin
      Perform_Request
        (URL                    => URL,
         Headers                => Headers,
         Use_Post               => True,
         Payload                => Payload,
         On_Chunk               => On_Chunk,
         On_Chunk_With_Status   => null,
         Status                 => Status,
         Abort_Check            => Abort_Check,
         Connect_Timeout_Seconds => Connect_Timeout_Seconds,
         Total_Timeout_Seconds   => Total_Timeout_Seconds);
   end Post;

   procedure Post_Stream
     (URL                     : String;
      Headers                 : Header_List;
      Length                  : Interfaces.Unsigned_64;
      Read                    : not null access function
        (Data : out String) return Natural;
      On_Chunk                : not null access procedure
        (Data : String; Status : Natural);
      Status                  : out Natural;
      Abort_Check             : LLM.Tools.Abort_Flag_Access := null;
      Connect_Timeout_Seconds : Natural := 0)
   is
      use type Interfaces.Unsigned_64;
   begin
      if Length > Interfaces.Unsigned_64 (Interfaces.C.long_long'Last) then
         raise Curl_Error with "POST size does not fit curl_off_t";
      end if;
      Perform_Request
        (URL => URL, Headers => Headers, Use_Post => True, Payload => "",
         On_Chunk => null, On_Chunk_With_Status => On_Chunk,
         Status => Status, Abort_Check => Abort_Check,
         Connect_Timeout_Seconds => Connect_Timeout_Seconds,
         Total_Timeout_Seconds => 0, Stream_Length => Length, Reader => Read);
   end Post_Stream;

   procedure Post_With_Status
     (URL         :     String;
      Headers     :     Header_List;
      Payload     :     String;
      On_Chunk    :     not null access procedure
        (Data : String; Status : Natural);
      Status      : out Natural;
      Abort_Check :     LLM.Tools.Abort_Flag_Access := null)
   is
   begin
      Perform_Request
        (URL                  => URL,
         Headers              => Headers,
         Use_Post             => True,
         Payload              => Payload,
         On_Chunk             => null,
         On_Chunk_With_Status => On_Chunk,
         Status                  => Status,
         Abort_Check             => Abort_Check,
         Connect_Timeout_Seconds => 0,
         Total_Timeout_Seconds   => 0);
   end Post_With_Status;

   procedure Get
     (URL                     :     String;
      Headers                 :     Header_List;
      On_Chunk                :     not null access procedure (Data : String);
      Status                  : out Natural;
      Abort_Check             :     LLM.Tools.Abort_Flag_Access := null;
      Connect_Timeout_Seconds :     Natural := 0;
      Total_Timeout_Seconds   :     Natural := 0)
   is
   begin
      Perform_Request
        (URL                  => URL,
         Headers              => Headers,
         Use_Post             => False,
         Payload              => "",
         On_Chunk             => On_Chunk,
         On_Chunk_With_Status   => null,
         Status                 => Status,
         Abort_Check            => Abort_Check,
         Connect_Timeout_Seconds => Connect_Timeout_Seconds,
         Total_Timeout_Seconds   => Total_Timeout_Seconds);
   end Get;

begin
   Initialize_Curl;
end LLM.HTTP;
