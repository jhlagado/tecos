; The interpreter: everything that runs
; only while a program runs.

%include "BIND.INC"
%include "LAYOUT.INC"
%include "RUNWORK.INC"

  ORG RunOrg
; The stamp, then the table of jumps, in
; the order of the names in token-parts.
          DS    4
  jp runFile
  jp runCall
  jp getMore
  jp INREDO
  jp brStop
  jp runStart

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
