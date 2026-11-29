--  LLM.Auth reads and updates provider credentials in auth.json.
--
--  Public saves serialize provider-specific updates with a store lock.
--  Codex refresh code that already owns its provider lock may call the
--  private unlocked save operation; it still acquires the store lock.
--  Invalid existing JSON is never overwritten. File operations are atomic.

with Ada.Strings.Unbounded;

package LLM.Auth is

   type Provider_Credentials is record
      Credential_Type : Ada.Strings.Unbounded.Unbounded_String :=
        Ada.Strings.Unbounded.Null_Unbounded_String;
      Refresh_Token   : Ada.Strings.Unbounded.Unbounded_String :=
        Ada.Strings.Unbounded.Null_Unbounded_String;
      Access_Token    : Ada.Strings.Unbounded.Unbounded_String :=
        Ada.Strings.Unbounded.Null_Unbounded_String;
      Expires_Ms      : Long_Long_Integer := 0;
      Account_Id      : Ada.Strings.Unbounded.Unbounded_String :=
        Ada.Strings.Unbounded.Null_Unbounded_String;
   end record;


   --  Read the lowercase provider entry. Missing/malformed JSON or an absent
   --  provider returns empty credentials. Atomic replacement allows readers
   --  to observe a complete old or new snapshot without acquiring a lock.
   function Load_Credentials (Provider : String) return Provider_Credentials;

   --  Merge a lowercase provider entry under the auth-store file lock.
   --  Codex additionally takes its refresh lock first (login/logout order).
   --  Refuses malformed existing JSON; writes mode-0600 unique staging files
   --  followed by atomic rename. Lock waits are bounded to 60 seconds.
   procedure Save_Credentials
     (Provider : String; Creds : Provider_Credentials);

   --  Read the stored API key ("apiKey" JSON field) from the lowercase
   --  provider entry. Missing or malformed JSON yields the empty string.
   --  Independent of the OAuth credential fields.
   function Load_Api_Key (Provider : String) return String;

   --  Set or clear the stored API key under the auth-store file lock. An
   --  empty Key removes the provider's "apiKey" field while preserving its
   --  other credential fields. Refuses malformed existing JSON; writes
   --  mode-0600 unique staging files followed by atomic rename. Codex
   --  writes additionally share the refresh lock, like other public saves.
   procedure Save_Api_Key (Provider : String; Key : String);


private

   --  Caller owns the Codex refresh lock when writing Codex credentials.
   --  Acquires only the short store lock. Deliberately not cancellable:
   --  successful refresh-token rotation must be persisted before aborting.
   procedure Save_Credentials_Unlocked
     (Provider : String; Creds : Provider_Credentials);

   --  Caller owns the Codex refresh lock when writing Codex keys.
   --  Acquires only the short store lock.
   procedure Save_Api_Key_Unlocked (Provider : String; Key : String);

end LLM.Auth;