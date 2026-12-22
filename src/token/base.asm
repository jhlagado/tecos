; BASE resident interpreter and editor.

  ORG $0100
  jp edMain      ; past the runtime

; The compiled runtime, bound for BAZ,
; from 0103h: see BAZRT.INC.

%include "BOUND.INC"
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

PEnd      EQU   RT_CTX+2
FirstD    EQU   RT_CTX+4

; The editor never needs its view
; during Run. Keep it above the cold
; entry and below the editor stack.

%include "EDITOR.ASM"
%include "FILES.ASM"

Win       EQU   LoadTop+2

LoadBase:
%include "BZTOKEN.ASM"
%include "BZKTAB.ASM"
%include "LEX.ASM"
%include "UPPER.ASM"
%include "KEYWORDS.INC"
LoadEnd:


TailBase:
%include "BZMISC.ASM"
%include "BZFN.ASM"
%include "BZCALL.ASM"
MfBase:

%include "MATHS.ASM"
; The cells: eight work values, then
; the constants in cell-number order,
; KONE to K64. KLN2HI, KP1 and KP2
; have short mantissas, so a product
; with a small whole number is exact.

MVBASE:   DS    32
          DB    $00,$00,$80,$3F
          DB    $00,$00,$00,$3F
          DB    $00,$00,$00,$40
          DB    $3B,$AA,$B8,$3F
          DB    $00,$80,$31,$3F
          DB    $83,$80,$5E,$B9
          DB    $F3,$04,$B5,$3F
          DB    $A3,$30,$89,$3E
          DB    $D7,$B3,$DD,$3F
          DB    $92,$0A,$06,$3F
          DB    $DB,$0F,$C9,$3F
          DB    $83,$F9,$22,$3F
          DB    $00,$00,$80,$3E
          DB    $00,$00,$80,$40
          DB    $17,$72,$B1,$42
          DB    $AA,$F1,$CF,$C2
          DB    $00,$00,$C9,$3F
          DB    $00,$B0,$FD,$39
          DB    $2E,$BD,$3B,$B3
          DB    $4C,$37,$49,$3F
          DB    $00,$00,$80,$42

%include "COMPILE.ASM"
PkOrg:
%include "BIND.INC"
ImageEnd:
Work      EQU   ImageEnd
BzStack   EQU   Work+134
BzStkTop  EQU   BzStack+2232
FileFCB   EQU   $5C
Record    EQU   $80
; Editing borrows the lower execution
; stack. Draft starts past cold boot.
; At least 512 bytes remain for calls.
PkState   EQU   BzStack+320
PkLine    EQU   PkState+57
PkSrc     EQU   PkLine+256
PkCanon   EQU   PkSrc+256
; The page: top row and row lengths,
; above the expander's 768 bytes. A row
; opened or closed moves 23 lengths from
; any row, up to PkLens+46.
PkTop     EQU   PkCanon+768
PkLens    EQU   PkTop+2
; Between LastNo and NStart. Include
; type state in scanner transactions.
PkTypes   EQU   LoadTop+41
EDSIZE    EQU   141
PkSP      EQU   CtA+0
PkBody    EQU   CtA+2
PkEndIn   EQU   CtA+4
PkStart   EQU   CtA+6
PkTail    EQU   CtA+8
PkAt      EQU   CtA+10
PkName    EQU   CtA+12
PkPrev    EQU   CtA+14
PkDest    EQU   CtA+15
PkNest    EQU   CtA+16
PkBack    EQU   CtA+17
PkSave    EQU   CtA+20
PkPass    EQU   CtA+77
PkIndexV  EQU   CtA+79
PkLimit   EQU   CtA+80
TextBase  EQU   BzStkTop

; Scratch is written before use. INPUT
; targets may evaluate maths functions,
; so their storage stays separate.

InPrm     EQU   Work+0
InList    EQU   Work+2
Incur     EQU   Work+4
INPROMP   EQU   Work+6
INRET     EQU   Work+8
INEXIT    EQU   Work+10
INSP      EQU   Work+12
INPTR     EQU   Work+14
INTEXT    EQU   Work+16
INDEST    EQU   Work+18
INPLEN    EQU   Work+20
INLEFT    EQU   Work+21
INLEN     EQU   Work+22
INKIND    EQU   Work+23
INTAKEN   EQU   Work+24
INKEY     EQU   Work+25
INRPEND   EQU   Work+26
INBUF     EQU   Work+27
MQ        EQU   Work+109
MREM      EQU   Work+115
MROOT     EQU   Work+119
MT        EQU   Work+122
MSQEX     EQU   Work+126
MN        EQU   Work+127
MFDST     EQU   Work+129
MSIGN     EQU   Work+131
MQSUM     EQU   Work+132
MPASS     EQU   Work+133

FnFloor   EQU   BzStack+FNROOM

; Cold start code occupies Work and
; the bottom of the unused stack.

%include "BOOT.ASM"
FileEnd:
