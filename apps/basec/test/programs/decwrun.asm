; Test program for the 1024-bit decimal
; work helpers in the runtime's
; src/runtime/f32/decwide.asm. Run by
; tools/qualify-decimal-wide.mjs, which
; supplies NCASES in DCOUNT.INC. At
; DNEXT the host writes the operation
; to DOP, its parameter to DPARAM and
; two numbers to DLEFT and DRIGHT, each
; 128 little-endian bytes. At DRETURN
; it compares both buffers, the carry,
; Z and BC with a model, and checks
; that IX, IY and the alternates were
; kept (IX may change for the multiply
; helpers, which say so).

  ORG $0100
  jp DSTART
%include "DECWIDE.ASM"
%include "DCOUNT.INC"

; Run NCASES operations through DDISP,
; then warm boot. IX, IY and the
; alternates are seeded before each
; call for the host to check. Every
; register is scratch.

DSTART:
  ld sp,DSTKTOP  ; our own stack
  ld hl,NCASES   ; operations to run
  ld (DREMAIN),hl

DNEXT:
  exx            ; values to be kept
  ld bc,$1234
  ld de,$5678
  ld hl,$9ABC
  exx
  ld hl,$A5D7    ; and AF' too
  push hl
  pop af         ; via the stack
  ex af,af'
  ld ix,$4321    ; DM128 may change IX
  ld iy,$8765
  ld hl,DLEFT    ; the number worked on
  ld de,DRIGHT   ; the second operand
  ld a,(DOP)     ; which helper

DCALL:
  call DDISP

DRETURN:
  ld hl,(DREMAIN)
  dec hl         ; one operation done
  ld (DREMAIN),hl
  ld a,h
  or l           ; any left?
  jp nz,DNEXT
  ld c,26        ; BDOS set DMA, back
  ld de,$0080    ; to the default
  call 5
  jp 0           ; warm boot

; Jump to the helper that DOP selects,
; 0 to 16, with HL at DLEFT and DE at
; DRIGHT. The count, span or digit the
; helper takes comes from DPARAM or is
; fixed here. Results are the helper's
; own: the buffers, the carry, Z and BC.

DDISP:
  or a           ; 0: zero DLEFT
  jp z,DZ128
  dec a          ; 1: copy to DRIGHT
  jp z,DC128
  dec a          ; 2: times 10 + digit
  jr z,DDMUL
  dec a          ; 3: shift left
  jr z,DDSHIFT
  dec a          ; 4: shift right one
  jp z,DR128
  dec a          ; 5: compare
  jp z,DG128
  dec a          ; 6: subtract
  jp z,DS128
  dec a          ; 7: bit length
  jp z,DB128

; 8 to 16 work on a span of the low
; DPARAM bytes only.

  dec a          ; 8: shift right one
  jr z,DDRSPAN
  dec a          ; 9: compare
  jr z,DDGSPAN
  dec a          ; 10: subtract
  jr z,DDSSPAN
  dec a          ; 11: shift left 7
  jr z,DDLSPAN
  dec a          ; 12: shift left 0
  jr z,DDLZERO
  dec a          ; 13: shift left 149
  jr z,DDL149
  dec a          ; 14: times 10 plus 9
  jr z,DDM9
  dec a          ; 15: times 10
  jr z,DDM0
  ld a,1         ; 16: times 10 plus 1
  jr DDMCOUNT

DDMUL:
  ld a,(DPARAM)  ; the digit, 0 to 9
  jp DM128

DDSHIFT:
  ld a,(DPARAM)  ; the count, to 255
  ld b,a
  jp DL128

DDRSPAN:
  ld a,(DPARAM)  ; span, 1 to 128
  jp DRSPAN

DDGSPAN:
  ld a,(DPARAM)  ; span, 1 to 128
  jp DGSPAN

DDSSPAN:
  ld a,(DPARAM)  ; span, 1 to 128
  jp DSSPAN

DDLSPAN:
  ld b,7         ; crosses a byte
  jr DDLSPAN1

DDLZERO:
  ld b,0         ; no shift at all

DDLSPAN1:
  ld a,(DPARAM)  ; span, 1 to 128
  jp DLSPAN

DDL149:
  ld b,149       ; past most spans
  jr DDLSPAN1

DDM9:
  ld a,9         ; the largest carry
  jr DDMCOUNT

DDM0:
  xor a          ; the digit 0

DDMCOUNT:
  ld c,a         ; keep the digit
  ld a,(DPARAM)  ; span, 1 to 128
  ld b,a
  ld a,c
  jp DMCOUNT

DREMAIN:
  DW 0           ; operations left
DOP:
  DB 0           ; the operation
DPARAM:
  DB 0           ; and its parameter
DLEFT:
  DS 128
DRIGHT:
  DS 128

; The host fills DGUARD and checks it,
; to catch an overflow of the stack.

DGUARD:
  DS 16
DSTACK:
  DS 768
DSTKTOP:

; Magic and the addresses the host
; reads, at the end of the image.

  DB "DWID"
  DW DNEXT,DCALL,DRETURN,DOP,DPARAM
  DW DLEFT,DRIGHT,DSTACK,DSTKTOP
  DW DSTART,DZ128,DB128
