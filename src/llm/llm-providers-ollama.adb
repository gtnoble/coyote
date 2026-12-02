--  LLM.Providers.Ollama body — shared Ollama endpoint normalization.
--
--  Project: coyote
--  For revision history, see the project version-control log.

with Ada.Strings;
with Ada.Strings.Fixed;

package body LLM.Providers.Ollama is

   function Api_Root (Base_Url : String) return String is
      Trimmed : constant String :=
        Ada.Strings.Fixed.Trim (Base_Url, Ada.Strings.Both);
   begin
      if Trimmed'Length = 0 then
         return "";
      end if;

      declare
         No_Slash : constant String :=
           (if Trimmed (Trimmed'Last) = '/'
            then Trimmed (Trimmed'First .. Trimmed'Last - 1)
            else Trimmed);
      begin
         if No_Slash'Length > 3
           and then No_Slash (No_Slash'Last - 2 .. No_Slash'Last) = "/v1"
         then
            return No_Slash (No_Slash'First .. No_Slash'Last - 3);
         end if;
         return No_Slash;
      end;
   end Api_Root;

end LLM.Providers.Ollama;
