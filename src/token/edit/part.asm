; The editor: everything that runs only
; while no program does.

%include "BIND.INC"
%include "LAYOUT.INC"
%include "VARS.INC"

  ORG EditOrg
; The stamp, then the table of jumps, in
; the order of the names in token-parts.
          DS    4
  jp edFile
  jp 5
  jp edKey
  jp pLong
  jp edShow
  jp edBack
  jp edNoRun

%include "EDITOR.ASM"
%include "RETURN.ASM"
%include "WDEC.ASM"
%include "DOCS.ASM"
%include "BZTOKEN.ASM"
%include "BZKTAB.ASM"
%include "LEX.ASM"
%include "KEYWORDS.INC"
%include "COMPILE.ASM"
%include "CODEC.ASM"
%include "SPELL.ASM"
%include "RESOLVE.ASM"
%include "SCREEN.ASM"
%include "ROWS.ASM"
%include "STORAGE.ASM"
%include "ACTIONS.ASM"
%include "KEYS.ASM"
