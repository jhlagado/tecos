; Test program for F32DEC, the decimal
; to f32 conversion in the runtime's
; src/runtime/f32/decparse.asm. Run by
; tools/qualify-decimal.mjs, which
; supplies NCASES in DCOUNT.INC. At
; DPNEXT the host writes each input to
; DPLEN, DPMODE and DPTEXT and fills
; DPOUT, DWORK and the guards. It reads
; HL and B, the cursor and the bytes
; left, at DPRETURN, and the status in
; A at DPSTORE: 0 success, 1 overflow
; with DPOUT unchanged, 2 the invariant
; hook. It compares the value at DPOUT
; with exact rational arithmetic.

  ORG $0100
  jp DPSTART

; F32DEC's 400 bytes of workspace,
; above the program's own stack.

DWORK     EQU   $6000
%include "DECSTATE.ASM"
%include "DECWIDE.ASM"
%include "DECPARSE.ASM"
%include "DECF32.ASM"
DPKEND:
%include "DCOUNT.INC"

; Convert NCASES inputs, then warm boot.
; IX, IY and the alternates are seeded
; before each call so the host can
; check at DPRETURN that F32DEC kept
; them. Every register is scratch.

DPSTART:
  ld hl,NCASES   ; inputs to convert
  ld (DPREMAIN),hl

DPNEXT:

; A trap leaves its frames behind.

  ld sp,DPSTKTOP
  exx            ; values to be kept
  ld bc,$1234
  ld de,$5678
  ld hl,$9ABC
  exx
  ld hl,$A5D7    ; and AF' too
  push hl
  pop af         ; via the stack
  ex af,af'
  ld ix,$4321    ; and IX and IY
  ld iy,$8765
  ld a,(DPLEN)   ; 0 to 255 bytes
  ld b,a
  ld a,(DPMODE)  ; bit 0: token signs,
  ld c,a         ; bit 1: TAB is space
  ld hl,DPTEXT   ; the input text
  ld de,DPOUT    ; the f32 result

DPCALL:
  call F32DEC

DPRETURN:
  xor a          ; status 0: success

DPSTORE:
  ld hl,(DPREMAIN)
  dec hl         ; one input done
  ld (DPREMAIN),hl
  ld a,h
  or l           ; any left?
  jp nz,DPNEXT
  ld c,26        ; BDOS set DMA, back
  ld de,$0080    ; to the default
  call 5
  jp 0           ; warm boot

; The overflow hook. Status 1. It never
; returns, and DPOUT must still hold
; what the host put there.

TRAP_FOV:
  ld a,1         ; overflow
  jp DPSTORE

; The invariant hook, reached only if
; the workspace overflows, which no
; input of 255 bytes may cause. Status
; 2. It never returns.

TRAP_IQ:
  ld a,2         ; a fixture failure
  jp DPSTORE

DPREMAIN:
  DW 0           ; inputs left
DPLEN:
  DB 0           ; the input's length
DPMODE:
  DB 0           ; and its mode
DPTEXT:
  DS 256
DPOUT:
  DS 4

; The host fills DPGUARD and checks it,
; to catch an overflow of the stack.

DPGUARD:
  DS 16
DPSTACK:
  DS 768
DPSTKTOP:

; Magic and the addresses the host
; reads, at the end of the image.

  DB "DPRS"
  DW DPNEXT,DPCALL,DPRETURN,DPSTORE
  DW DPLEN,DPMODE,DPTEXT,DPOUT
  DW DPSTACK,DPSTKTOP,DPSTART,DPKEND
  DW TRAP_FOV,TRAP_IQ,DWORK
