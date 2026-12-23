; Test program for NLPARSE, the
; compiler's numeric literal reader in
; src/numlit.asm, over the runtime's
; decimal conversion. Run by
; tools/qualify-literal-bridge.mjs,
; which supplies NCASES in LCOUNT.INC.
; At LPNEXT the host writes each input
; to LPLEN and LPTEXT and fills NLVALUE,
; DWORK and the guards. At LPCONT it
; checks that SP, IX, IY and the
; alternates are as they were at the
; call, then reads HL and B, the tail,
; and the carry. At LPSTORE it reads
; the status in A: 0 a value, 1 an
; overflow, 2 not a literal, 3 a
; fixture failure. Every input must
; come back through LPCONT.

  ORG $0100
  jp LPSTART

; The decimal workspace, 400 bytes
; above the program's own stack.

DWORK     EQU   $6000
%include "DECSTATE.ASM"
%include "DECWIDE.ASM"
%include "DECPARSE.ASM"
%include "DECF32.ASM"
LPKEND:
%include "NUMLIT.ASM"
%include "LCOUNT.INC"

; Read NCASES literals, then warm boot.
; IX, IY and the alternates are seeded
; before each call so the host can
; check that NLPARSE kept them, even
; on overflow. Every register is
; scratch.

LPSTART:
  ld hl,NCASES   ; literals to read
  ld (LPCOUNT),hl

LPNEXT:
  ld sp,LPTOP    ; NLPARSE must keep it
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
  ld hl,LPTEXT   ; the source text
  ld a,(LPLEN)   ; and its length
  ld b,a

LPCALL:
  call NLPARSE

LPCONT:
  nop            ; A is the status

LPSTORE:
  ld hl,(LPCOUNT)
  dec hl         ; one literal done
  ld (LPCOUNT),hl
  ld a,h
  or l           ; any left?
  jp nz,LPNEXT
  ld c,26        ; BDOS set DMA, back
  ld de,$0080    ; to the default
  call 5
  jp 0           ; warm boot

; The decimal overflow hook, bound to
; NLFOV as in the compiler. NLFOV
; unwinds to NLPARSE's caller with
; status 1, a deferred overflow.

TRAP_FOV:
  jp NLFOV

; The invariant hook, which no input
; should reach. Status 3 marks the case
; as failed.

TRAP_IQ:
  ld a,3         ; a fixture failure
  jp LPSTORE

LPCOUNT:
  DW 0           ; literals left
LPLEN:
  DB 0           ; the input's length
LPTEXT:
  DS 256

; The host fills LPGUARD and checks it,
; to catch an overflow of the stack.

LPGUARD:
  DS 16
LPSTACK:
  DS 768
LPTOP:

; Magic and the addresses the host
; reads, at the end of the image.

  DB "NLIT"
  DW LPNEXT,LPCALL,LPCONT,LPSTORE
  DW LPCOUNT,LPLEN,LPTEXT,NLVALUE
  DW LPSTACK,LPTOP,LPSTART,LPKEND
  DW NLPARSE,NLSP,NLEND,DWORK
  DW TRAP_FOV,TRAP_IQ
