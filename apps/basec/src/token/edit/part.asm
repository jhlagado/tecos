; The editor: everything that runs only
; while no program does.

%include "BIND.INC"
%include "LAYOUT.INC"
%include "DEFAULT.INC"
%include "VARS.INC"

  ORG EditOrg
; The stamp, the words for the file code
; and the table of jumps, in the order of
; the names in token-parts, which the
; build compares with these.
          DS    4
          DW    FileFCB
          DW    FileFCB+9
          DW    Record
  jp 5           ; ioCall
  jp edKey       ; getRead
  jp pLong       ; getLong
  jp edShow      ; getBreak
  jp edBack      ; partGo
  jp edIoErr     ; ioError
  jp edNoRun     ; noRun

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
