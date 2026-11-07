; Native seven-digit formatter fixture.
; Harness seeds only a raw f32 value;
; all text is produced by target code.

  ORG $0100
  jp QFSTART
FWORK     EQU   $6000
%include "DECWIDE.ASM"
%include "FMTSTATE.ASM"
%include "F32FMT.ASM"
%include "FCOUNT.INC"

; Exercise the native formatter once per
; input. Native code seeds caller regs;
; the harness observes returned text
; and errors. Fatal paths reset SP on
; the next iteration. Return to OS.

QFSTART:
  ld hl,NCASES   ; finite test count
  ld (QFCOUNT),hl

QFNEXT:
  ld sp,QFTOP    ; discard fatal frames
  exx            ; native caller alts
  ld bc,$2345
  ld de,$6789
  ld hl,$ABCD
  exx
  ld hl,$A5D7    ; caller AF' too
  push hl
  pop af         ; exact caller flags
  ex af,af'
  ld ix,$1357    ; public index contract
  ld iy,$2468
  ld hl,QFVALUE  ; owned four-byte value

QFCALL:
  call F32FMT    ; native formatter

QFRET:
  xor a          ; successful status0

QFSTORE:
  ld hl,(QFCOUNT)
  dec hl         ; one complete value
  ld (QFCOUNT),hl
  ld a,h
  or l
  jp nz,QFNEXT
  ld c,26        ; default DMA on exit
  ld de,$0080
  call 5
  jp 0           ; real OS warm boot

; Record invalid numeric bits. This is
; a nonreturning fixture hook; next
; iteration resets its own stack.
; Prior FTEXT must remain unchanged.

TRAP_IQ:
  ld a,1
  jp QFSTORE

QFCOUNT:
  DW 0
QFVALUE:
  DS 4
QFGUARD:
  DS 16
QFSTACK:
  DS 768
QFTOP:
  DB "FMTC"
  DW QFNEXT,QFCALL,QFRET,QFSTORE
  DW QFCOUNT,QFVALUE,QFSTACK,QFTOP
  DW QFSTART,F32FMT,FTABLE,FMTEND
  DW FWORK,FTEXT,TRAP_IQ
