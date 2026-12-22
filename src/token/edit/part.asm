; The editor: everything that runs only
; while no program does.

%include "BIND.INC"
%include "LAYOUT.INC"
%include "VARS.INC"

  ORG EditOrg
%include "EDITOR.ASM"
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
EditEnd:
