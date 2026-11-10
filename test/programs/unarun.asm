; Test program for F32UNA, the unary
; minus, ABS and SGN helper in the
; runtime's src/runtime/f32/f32una.asm.
; Run by tools/qualify-unary.mjs, which
; supplies NCASES in UCOUNT.INC. At
; QUNEXT the host fills QUVALUE, puts
; the operand at an offset in it and
; sets QUOP and QUSRC. At QUSTORE it
; reads the status in A, 0 or 1 for an
; illegal quantity, and checks the
; eight bytes, which a trap must leave
; unchanged. Operations 3 and above are
; refused before the operand is read.

  ORG $0100
  jp QUSTART
%include "F32UNA.ASM"
%include "F32LOAD.ASM"
%include "UCOUNT.INC"

; Run NCASES operations, then warm
; boot. IX, IY and the alternates are
; seeded before each call so the host
; can check at QURET that F32UNA kept
; them. Every register is scratch.

QUSTART:
  ld hl,NCASES   ; operations to run
  ld (QUCOUNT),hl

QUNEXT:
  ld sp,QUTOP    ; drop a trap's frames
  exx            ; values to be kept
  ld bc,$2345
  ld de,$6789
  ld hl,$ABCD
  exx
  ld hl,$A5D7    ; and AF' too
  push hl
  pop af         ; via the stack
  ex af,af'
  ld ix,$1357    ; and IX and IY
  ld iy,$2468
  ld a,(QUOP)    ; 0 -, 1 ABS, 2 SGN
  ld hl,(QUSRC)  ; maybe unaligned

QUCALL:
  call F32UNA    ; in place at HL

QURET:
  xor a          ; status 0: success

QUSTORE:
  ld hl,(QUCOUNT)
  dec hl         ; one operation done
  ld (QUCOUNT),hl
  ld a,h
  or l           ; any left?
  jp nz,QUNEXT
  ld c,26        ; BDOS set DMA, back
  ld de,$0080    ; to the default
  call 5
  jp 0           ; warm boot

; The illegal quantity hook, for an
; invalid value or operation. Status 1.
; It never returns, and the operand
; must not have been written.

TRAP_IQ:
  ld a,1         ; illegal quantity
  jp QUSTORE

QUCOUNT:
  DW 0           ; operations left
QUOP:
  DB 0           ; the operation
QUSRC:
  DW 0           ; the operand address
QUVALUE:
  DS 8

; The host fills both guards and checks
; them: QUGUARD for writes past QUVALUE
; and QUPAD for the stack.

QUGUARD:
  DS 16
QUPAD:
  DS 16
QUSTACK:
  DS 768
QUTOP:

; Magic and the addresses the host
; reads, at the end of the image.

  DB "UNAC"
  DW QUNEXT,QUCALL,QURET,QUSTORE
  DW QUCOUNT,QUOP,QUSRC,QUVALUE
  DW QUSTACK,QUTOP,QUSTART,F32UNA
  DW UNAEND,F32LOAD,F32LEND,TRAP_IQ
