; The interpreter: everything that runs
; only while a program runs.

%include "BIND.INC"
%include "LAYOUT.INC"
%include "RUNWORK.INC"
%include "RUNVARS.ASM"

  ORG RunOrg
; The stamp, the words for the file code
; and the table of jumps, in the order of
; the names in token-parts, which the
; build compares with these.
          DS    4
          DW    FileFCB
          DW    FileFCB+9
          DW    Record
  jp runCall     ; ioCall
  jp getMore     ; getRead
  jp INREDO      ; getLong
  jp brStop      ; getBreak
  jp runStart    ; partGo
  jp fileErr     ; ioError

%include "CONSOLE.ASM"
%include "FLOATS.ASM"
%include "NUMBERS.ASM"
%include "STRINGS.ASM"
%include "ARRAYS.ASM"
%include "WORDS.ASM"
%include "MATHS.ASM"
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
%include "WATCH.ASM"
%include "SWAP.ASM"
RunEnd:
