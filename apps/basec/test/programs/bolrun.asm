; Test program for F32CMP (numeric
; relations) and F32LOG (NOT, AND and
; OR), in f32cmp.asm and f32log.asm in
; the runtime's src/runtime/f32. Run by
; tools/qualify-logic-compare.mjs,
; which supplies NCASES in BCOUNT.INC.
; At QBNEXT the host fills QBVALUE,
; points QBSRC (left and result) and
; QBRIGHT into it and sets QBMODE and
; QBOP. At QBSTORE it reads the status
; in A, 0 or 1 for an illegal quantity,
; and checks the twelve bytes, which a
; trap leaves unchanged, and the order
; in which the operands were loaded.

  ORG $0100
  jp QBSTART
QBKERNEL:
%include "F32LOAD.ASM"
%include "F32INT.ASM"
%include "F32CMP.ASM"
%include "F32LOG.ASM"
QBEND:
%include "BCOUNT.INC"

; Run NCASES operations, then warm
; boot. QBMODE 0 is F32CMP with QBOP a
; relation mask (greater 1, equal 2,
; less 4). QBMODE 1 is F32LOG with QBOP
; 0 NOT, 1 AND or 2 OR. IX, IY and the
; alternates are seeded so the host can
; check at QBRET that they were kept.
; Every register is scratch.

QBSTART:
  ld hl,NCASES   ; operations to run
  ld (QBCOUNT),hl

QBNEXT:
  ld sp,QBTOP    ; drop a trap's frames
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
  ld hl,(QBSRC)  ; left and result
  ld de,(QBRIGHT)
  ld a,(QBMODE)
  or a           ; 0: a relation
  ld a,(QBOP)    ; keeps the flags
  jr nz,QBLOGIC

QBCALL:
  call F32CMP    ; -1 or 0 at HL
  jr QBRET

QBLOGIC:
  call F32LOG    ; via 16-bit integers

QBRET:
  xor a          ; status 0: success

QBSTORE:
  ld hl,(QBCOUNT)
  dec hl         ; one operation done
  ld (QBCOUNT),hl
  ld a,h
  or l           ; any left?
  jp nz,QBNEXT
  ld c,26        ; BDOS set DMA, back
  ld de,$0080    ; to the default
  call 5
  jp 0           ; warm boot

; The illegal quantity hook, for an
; invalid value, operation or integer.
; Status 1. It never returns, and the
; result must not have been written.

TRAP_IQ:
  ld a,1         ; illegal quantity
  jp QBSTORE

QBCOUNT:
  DW 0           ; operations left
QBOP:
  DB 0           ; the operation
QBMODE:
  DB 0           ; compare or logic
QBRIGHT:
  DW 0           ; the right operand
QBSRC:
  DW 0           ; the left operand
QBVALUE:
  DS 12

; The host fills each guard and checks
; it: QBGUARD after QBVALUE, QBWPRE and
; QBWPOST round F32LOG's four bytes of
; work and QBPAD below the stack.

QBGUARD:
  DS 16
QBWPRE:
  DS 16
LOGWORK:
  DS 4
QBWPOST:
  DS 16
QBPAD:
  DS 16
QBSTACK:
  DS 768
QBTOP:

; Magic and the addresses the host
; reads, at the end of the image.

  DB "LOGC"
  DW QBNEXT,QBCALL,QBLOGIC,QBRET
  DW QBSTORE,QBCOUNT,QBOP,QBMODE
  DW QBRIGHT,QBSRC,QBVALUE,QBSTACK
  DW QBTOP,QBSTART,QBKERNEL,QBEND
  DW TRAP_IQ,LOGWORK,F32CMP,CMPEND
  DW F32LOG,LOGEND,F32I16,I16F32
  DW F32LOAD,F32FLO,INTEND
