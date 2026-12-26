; The body's variables. They follow the
; code and are not part of the image the
; loader moves: they hold nothing until
; the body sets them, so the loader
; clears them.

; Buffers at the arena's top, directly
; below the body: they hold nothing
; between commands, so they take arena
; bytes and no resident ones.

; 56 of the 88 bytes above the last
; name cache record. Entry scratch
; is dead by openLive. F2 takes it
; back only after debugger I/O ends.

ArHigh    EQU   Hdr-ARTOP

; The names record labels keep, after
; the record buffer.

NBuf      EQU   RefBuf+2

; The program's drive and name.

NameFcb   EQU   ArHigh

WorkFcb   EQU   NameFcb+12

; tDecode's record: the length, the
; flow class, the
; condition (or the register of JP (rr):
; 0 HL, 1 IX, 2 IY), then the kind and
; the value of the operand that is a
; word or names one: nn, (nn), a
; relative target or a restart address.

DecRec    EQU   WorkFcb+36
DecLen    EQU   DecRec
DecFlow   EQU   DecRec+1
DecCond   EQU   DecRec+2
DecKind   EQU   DecRec+3
DecVal    EQU   DecRec+4

; The statement's address, while Code
; draws its rows.

LsAt      EQU   DecRec+6

; The first variable.

VarBase:

; Each of Esc's entries keeps the HSIZE
; bytes starting at LcdView, set by
; HSIZE. HsN, then the current view,
; then HsBuf's older ones: a push shifts
; them all down one entry.

HsN       EQU   rawCom
LcdView   EQU   HsN+1
LcdOff    EQU   LcdView+1
CdTop     EQU   LcdOff+2
CdSel     EQU   CdTop+2
CdFree    EQU   CdSel+1
RegSel    EQU   CdFree+1
StkSel    EQU   RegSel+1
MmCur     EQU   StkSel+1
MmSet     EQU   MmCur+2
CdHoff    EQU   MmSet+1
HsBuf     EQU   CdHoff+1
HsEnd     EQU   HsBuf+HSIZE*HDEPTH
CdRows    EQU   SESSION+487

; lcdSnap first runs after the
; header decides a Debugger start.
; offer and its reload helpers stay
; intact until the panel is restored.

GuestLcd  EQU   startIO
GuestAt   EQU   GuestLcd+80

; The inactive loader tail holds
; display and stop state. Clear it
; before taking the first snapshot.

CdLine    EQU   GuestAt+1
CdCnt     EQU   CdLine+1
LcdSkip   EQU   CdCnt+1
LcdClip   EQU   LcdSkip+1
SymIds    EQU   LcdClip+1
SymSel    EQU   SymIds+8
SymCnt    EQU   SymSel+1
SyOk      EQU   SymCnt+1
CgOwned   EQU   SyOk+1
WordType  EQU   CgOwned+1
MmEdit    EQU   WordType+1
MmPend    EQU   MmEdit+1
TrN       EQU   MmPend+1
TtlLeft   EQU   TrN+2
Why       EQU   TtlLeft+2
ComEnd    EQU   SvcEnd
ActN      EQU   Why+1
OwAt      EQU   ActN+1
BpTab     EQU   OwAt+2
BpDirty   EQU   BpTab+NBP*2

; The source cursor and map start
; empty, including on a raw launch.

MapOk     EQU   BpDirty+1
SrcLine   EQU   MapOk+1
RunEnd    EQU   SrcLine+2
RunSize   EQU   RunEnd-CdLine
Want      EQU   SESSION+19
AskN      EQU   SESSION+22
AskBuf    EQU   SESSION+479
OvSP      EQU   SESSION+23
OvX       EQU   SESSION+25

; Names and Code share these bytes.
; LIVE keeps only the marked name's
; value. Fixed builds keep four.

SymRows   EQU   CdRows

; cdPrev's target and candidate, while
; no label is looked up and nothing
; steps.

CdWant    EQU   Want
CdP       EQU   OvX
MsgUp:    DS    1
KeyNow    EQU   SESSION+17
KeyMods   EQU   SESSION+18

; A valid tool route ends at 118.
; Pair state ends at 135. While this
; tool owns its stack, the supervisor
; return frame remains above 215.

LcdMem    EQU   SESSION+136

; A step draws nothing between finding
; its successors and the stop that takes
; its breakpoints out, and it returns
; the program's CGRAM first, so the row
; buffer holds both lists meanwhile.

; A run's breakpoints: address and saved
; byte each.

ActList   EQU   LcdMem

; tSucc's record.

SucRec    EQU   ActList+NACT*3
LcdOwn:   DS    1   ; The running
                    ; program owns the
                    ; physical display.
LcdOut:   DS    2
MsgN:     DS    1   ; The message row's
                    ; characters so far.

; The Editor lends its inactive LCD
; backup to Debug after restoring it.

MsgBuf    EQU   SESSION+459

; Swap uses SESSION+7..54 only on
; entry and after all vectors are
; back in place.

RealBd    EQU   FiltTo
OVector   EQU   SESSION+9
OWboot    EQU   SESSION+12

; Where it is: the word in 0001h.

; The program's registers: RegImg to
; RegIFF are cleared together.

; F A C B E D L H IX IY SP PC.

RegImg    EQU   SRegs

; F, A.

RegAF     EQU   RegImg+4

; C, B.

RegBC     EQU   RegImg+6

; E, D.

RegDE     EQU   RegImg+8

; L, H.

RegHL     EQU   RegImg+10

; IX.

RegIX     EQU   RegImg+12

; IY.

RegIY     EQU   RegImg+14

; SP.

RegSP     EQU   RegImg+2

; PC.

RegPC     EQU   RegImg

RegAF2    EQU   RegImg+16
RegBC2    EQU   RegImg+18
RegDE2    EQU   RegImg+20
RegHL2    EQU   RegImg+22
RegI      EQU   RegImg+24

; The bytes a load clears.

RCLEAR    EQU   RegI-RegImg+1

; Why it stopped.

ErrMode:  DS    1

; The debug file. The header's words, as
; the file has them: origin, end, sum,
; the globals' first record, then the
; count, the first of those

; Validate on the caller's stack.
; Every successful path jumps away
; before liveInit installs TdbStk.
; A new visit loads a fresh service.

checkRun:
  push ix        ; session from LIVE
  pop hl
  ld de,SESSION
  or a
  sbc hl,de
  jr nz,badLive
  ld hl,(SESSION)
  inc d          ; protected limit
  inc d          ; two pages higher
  sbc hl,de
  jr nz,badLive
  ld hl,(SESSION+100)
  ld a,h
  or l
  jr z,.start    ; cold launch
  ld de,$0101    ; at least one byte
  call cpHD
  jr c,badLive

; last legal end + 1

  ld de,SESSION-255
  call cpHD
  jr nc,badLive
  ld (SvcEnd),hl
  ld a,(StopTag)
  or a
  jr z,.start
  cp 'R'
  jr nz,badLive
  call stopTest
  jr c,badLive

; Preserve the supervisor stack and
; initialise the shared BDOS jump.
; Page zero stays intact until the
; load succeeds and tdbBody runs.

.start:
  ld (LiveSp),sp
  ld hl,(BDOSV+1)
  ld (FiltTo),hl
  ld hl,($0001)  ; BIOS warm boot
  ld (WbAt),hl
  ld de,OWboot
  call copy3
  ld c,25        ; launch drive
  jp liveInit

badLive:
  xor a          ; failed entry
  ret

  DS 96-($-checkRun)

; Its top.

TdbStk:

; The body's end.

VarEnd:
