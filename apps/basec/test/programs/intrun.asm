; Test program for the integer helpers
; in the runtime's
; src/runtime/f32/f32int.asm: F32FLO
; (INT, in place), F32I16 (f32 to a
; signed 16-bit integer) and I16F32
; (the reverse). Run by
; tools/qualify-integer.mjs, which
; supplies NCASES in ICOUNT.INC. At
; QINEXT the host fills QIVALUE, sets
; QIOP and points QISRC and QIDEST into
; it, at any offset and overlapping if
; it likes. At QISTORE it reads the
; status in A, 0 or 1 for an illegal
; quantity, and checks the eight bytes,
; which a trap must leave unchanged.

  ORG $0100
  jp QISTART
%include "F32INT.ASM"
%include "ICOUNT.INC"

; Run NCASES conversions, then warm
; boot. IX, IY and the alternates are
; seeded before each call so the host
; can check at QIRET that the helper
; kept them. Every register is scratch.

QISTART:
  ld hl,NCASES   ; conversions to run
  ld (QICOUNT),hl

QINEXT:
  ld sp,QITOP    ; drop a trap's frames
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
  ld a,(QIOP)    ; 0, 1 or 2

; The source, which may be unaligned,
; and the result, which may overlap it.

  ld hl,(QISRC)
  ld de,(QIDEST)
  or a           ; 0: INT in place
  jr z,QIFLOOR
  dec a          ; 1: to an integer
  jr z,QITOINT

QICALL:
  call I16F32    ; 2: to an f32
  jr QIRET

QIFLOOR:
  call F32FLO    ; at HL, DE unused
  jr QIRET

QITOINT:
  call F32I16    ; range checked

QIRET:
  xor a          ; status 0: success

QISTORE:
  ld hl,(QICOUNT)
  dec hl         ; one conversion done
  ld (QICOUNT),hl
  ld a,h
  or l           ; any left?
  jp nz,QINEXT
  ld c,26        ; BDOS set DMA, back
  ld de,$0080    ; to the default
  call 5
  jp 0           ; warm boot

; The illegal quantity hook. Status 1.
; It never returns, and the result must
; not have been written.

TRAP_IQ:
  ld a,1         ; illegal quantity
  jp QISTORE

QICOUNT:
  DW 0           ; conversions left
QIOP:
  DB 0           ; the operation
QIDEST:
  DW 0           ; the result address
QISRC:
  DW 0           ; the source address
QIVALUE:
  DS 8

; The host fills both guards and checks
; them: QIGUARD for writes past QIVALUE
; and QIPAD for the stack.

QIGUARD:
  DS 16
QIPAD:
  DS 16
QISTACK:
  DS 768
QITOP:

; Magic and the addresses the host
; reads, at the end of the image.

  DB "INTC"
  DW QINEXT,QICALL,QIFLOOR,QITOINT
  DW QIRET,QISTORE,QICOUNT,QIOP
  DW QIDEST,QISRC,QIVALUE,QISTACK
  DW QITOP
  DW QISTART,F32FLO,INTEND,TRAP_IQ
