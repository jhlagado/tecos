; The interpreter: everything that runs
; only while a program runs.

%include "BIND.INC"
%include "LAYOUT.INC"

  ORG RunOrg
%include "CONSOLE.ASM"
%include "RUNVARS.ASM"
%include "FLOATS.ASM"
%include "NUMBERS.ASM"
%include "STRINGS.ASM"
%include "ARRAYS.ASM"
%include "WORDS.ASM"
%include "BZEXEC.ASM"
%include "BZEXPR.ASM"
%include "BZINT.ASM"
%include "FRAMES.ASM"
%include "BZDATA.ASM"
%include "ERRORS.ASM"
%include "BZRST.ASM"
%include "SESSION.ASM"
%include "CHANNELS.ASM"
%include "BZMISC.ASM"
%include "BZFN.ASM"
%include "BZCALL.ASM"
RunEnd:
