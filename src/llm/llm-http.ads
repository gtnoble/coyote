--  LLM.HTTP — streaming HTTP helpers built on libcurl.
--
--  Provides simple GET and POST operations with a chunk callback suitable
--  for feeding streaming APIs such as SSE parsers.
--
--  Project: coyote
--  For revision history, see the project version-control log.

with Ada.Containers.Indefinite_Vectors;
with Ada.Strings.Unbounded;
with Interfaces;
with LLM.Tools;
with System;

package LLM.HTTP is

   --  A low-speed limit of one byte per second detects a stalled streaming
   --  connection without imposing a total request duration.
   Low_Speed_Limit_Bytes_Per_Second : constant Natural := 1;

   --  Configure the low-speed timeout used by subsequently started requests.
   --  Zero disables the low-speed timeout.  The setting is process-scoped and
   --  is safe to update while another request is in progress.
   procedure Configure (Low_Speed_Time_Seconds : Natural);

   --  Return the process-scoped policy for subsequently started requests.
   --  Requests already in progress retain their startup snapshot.
   function Configured_Low_Speed_Time_Seconds return Natural;

   type Header_List is limited private;

   --  Append a request header in "Name: Value" form.
   procedure Add_Header
     (H : in out Header_List; Name : String; Value : String);

   --  POST URL with a streaming response callback.
   --  On_Chunk is called for each chunk of response bytes received.
   --  Abort_Check identifies a protected abort flag polled by libcurl while
   --  the request is blocked. When it is set, the request terminates with
   --  Curl_Error.
   --  Status receives the HTTP response code.
   --  Positive timeout values bound connection setup and total request time;
   --  zero leaves those durations unbounded. Both default to zero.
   --  Raises Curl_Error on transport, TLS, timeout, or cancellation failures.
   procedure Post
     (URL                     :     String;
      Headers                 :     Header_List;
      Payload                 :     String;
      On_Chunk                :     not null access procedure (Data : String);
      Status                  : out Natural;
      Abort_Check             :     LLM.Tools.Abort_Flag_Access := null;
      Connect_Timeout_Seconds :     Natural := 0;
      Total_Timeout_Seconds   :     Natural := 0);

   --  POST a known-length request incrementally. Read fills up to Data'Length
   --  bytes and returns how many it supplied. Zero signals end of input.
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
      Connect_Timeout_Seconds : Natural := 0);

   --  POST URL with a streaming callback that also receives the HTTP status.
   --  The response status is queried before each chunk is delivered.
   --  Abort_Check identifies a protected abort flag polled by libcurl while
   --  the request is blocked. When it is set, the request terminates with
   --  Curl_Error.
   --  Status receives the final HTTP response code.
   --  Raises Curl_Error on transport, TLS, or cancellation failures.
   procedure Post_With_Status
     (URL         :     String;
      Headers     :     Header_List;
      Payload     :     String;
      On_Chunk    :     not null access procedure
        (Data : String; Status : Natural);
      Status      : out Natural;
      Abort_Check :     LLM.Tools.Abort_Flag_Access := null);

   --  GET URL with a streaming response callback.
   --  On_Chunk is called for each chunk of response bytes received.
   --  Abort_Check identifies a protected abort flag polled by libcurl while
   --  the request is blocked. When it is set, the request terminates with
   --  Curl_Error.
   --  Status receives the HTTP response code.
   --  Raises Curl_Error on transport, TLS, or cancellation failures.
   procedure Get
     (URL                     :     String;
      Headers                 :     Header_List;
      On_Chunk                :     not null access procedure (Data : String);
      Status                  : out Natural;
      Abort_Check             :     LLM.Tools.Abort_Flag_Access := null;
      Connect_Timeout_Seconds :     Natural := 0;
      Total_Timeout_Seconds   :     Natural := 0);

   Curl_Error : exception;

private

   package Header_Vectors is new Ada.Containers.Indefinite_Vectors
     (Index_Type => Positive, Element_Type => String);

   type Header_List is limited record
      Headers : Header_Vectors.Vector;
   end record;

   --  Passed as CURLOPT_WRITEDATA for the Ada streaming callback. The
   --  transfer callback receives the abort mirror address separately.
   type Write_Context is record
      On_Chunk_Address        : System.Address := System.Null_Address;
      On_Chunk_Status_Address : System.Address := System.Null_Address;
      Handle_Address          : System.Address := System.Null_Address;
      Exception_Occurred      : Boolean        := False;
      Exception_Message       : Ada.Strings.Unbounded.Unbounded_String :=
        Ada.Strings.Unbounded.Null_Unbounded_String;
   end record;

end LLM.HTTP;
