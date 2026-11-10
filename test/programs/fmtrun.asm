; Test program for F32FMT, the number
; formatter in the runtime's
; src/runtime/f32/f32fmt.asm, which
; gives seven significant digits. Run
; by tools/qualify-formatter.mjs, which
; supplies NCASES in FCOUNT.INC. At
; QFNEXT the host writes the f32 bits
; to QFVALUE and fills FWORK, FTEXT and
; the guards. It reads HL and B, the
; text and its length, at QFRET, and
; the status in A at QFSTORE: 0 for
; text, 1 for NaN or infinity with
; FTEXT unchanged. It compares the text
; with exact rational formatting.

  ORG $0100
  jp QFSTART

; The formatter's 128 bytes of
; workspace, above the program's stack.

FWORK     EQU   $6000
%include "DECWIDE.ASM"
%include "FMTSTATE.ASM"
%include "F32FMT.ASM"
%include "FCOUNT.INC"

; Format NCASES values, then warm boot.
; IX, IY and the alternates are seeded
; before each call so the host can
; check at QFRET that F32FMT kept them.
; Every register is scratch.

QFSTART:
  ld hl,NCASES   ; values to format
  ld (QFCOUNT),hl

QFNEXT:
  ld sp,QFTOP    ; drop a trap's frames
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
  ld hl,QFVALUE  ; the f32 to format

QFCALL:
  call F32FMT

QFRET:
  xor a          ; status 0: text

QFSTORE:
  ld hl,(QFCOUNT)
  dec hl         ; one value done
  ld (QFCOUNT),hl
  ld a,h
  or l           ; any left?
  jp nz,QFNEXT
  ld c,26        ; BDOS set DMA, back
  ld de,$0080    ; to the default
  call 5
  jp 0           ; warm boot

; The illegal quantity hook, reached
; for NaN or infinity. Status 1. It
; never returns, and FTEXT must still
; hold what the host put there.

TRAP_IQ:
  ld a,1         ; no text
  jp QFSTORE

QFCOUNT:
  DW 0           ; values left
QFVALUE:
  DS 4

; The host fills QFGUARD and checks it,
; to catch an overflow of the stack.

QFGUARD:
  DS 16
QFSTACK:
  DS 768
QFTOP:

; Magic and the addresses the host
; reads, at the end of the image.

  DB "FMTC"
  DW QFNEXT,QFCALL,QFRET,QFSTORE
  DW QFCOUNT,QFVALUE,QFSTACK,QFTOP
  DW QFSTART,F32FMT,FTABLE,FMTEND
  DW FWORK,FTEXT,TRAP_IQ
