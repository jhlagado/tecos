; The shared core: what both the editor
; and a running program use.

%include "BIND.INC"

  ORG $0100
  jp edMain

%include "STATE.ASM"
%include "SHARED.ASM"
%include "GETLINE.ASM"
%include "FILEIO.ASM"
CoreEnd:

%include "LAYOUT.INC"
