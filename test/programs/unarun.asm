; Native unary-operation fixture.
; Observer seeds raw inputs only;
; results come from target execution.

  ORG $0100
  jp QUSTART
%include "F32UNA.ASM"
%include "F32BIN.ASM"
%include "UCOUNT.INC"

; Arithmetic entries are unreachable.
; Reuse the exact qualified loader;
; any accidental core call must fail.

FADD:

FSUB:

FMUL:

FDIV:
  jp TRAP_IQ     ; forbidden core entry

; Initialise count; each case resets
; the stack after a fatal test hook.

QUSTART:
  ld hl,NCASES   ; bounded case count

; remaining cases

  ld (QUCOUNT),hl

QUNEXT:
  ld sp,QUTOP    ; discard fatal frames
  exx            ; caller alternate regs
  ld bc,$2345
  ld de,$6789    ; alternate DE sentinel
  ld hl,$ABCD    ; alternate HL sentinel
  exx
  ld hl,$A5D7    ; exact caller AF'
  push hl
  pop af         ; load exact flags
  ex af,af'      ; retain alternate AF
  ld ix,$1357    ; index sentinels
  ld iy,$2468    ; preserved index value
  ld a,(QUOP)    ; observer input op
  ld hl,(QUSRC)  ; possibly unaligned

QUCALL:
  call F32UNA    ; checked native helper

QURET:
  xor a          ; successful result

QUSTORE:
  ld hl,(QUCOUNT)
  dec hl         ; complete one case

; remaining cases

  ld (QUCOUNT),hl
  ld a,h
  or l           ; remaining count test
  jp nz,QUNEXT
  ld c,26        ; restore default DMA
  ld de,$0080
  call 5
  jp 0           ; real OS warm boot

; Fatal hook reports quantity status;
; the next case discards its frames.

TRAP_IQ:
  ld a,1         ; nonreturning fault
  jp QUSTORE

QUCOUNT:
  DW 0
QUOP:
  DB 0
QUSRC:
  DW 0
QUVALUE:
  DS 8
QUGUARD:
  DS 16
QUPAD:
  DS 16
QUSTACK:
  DS 768
QUTOP:
  DB "UNAC"
  DW QUNEXT,QUCALL,QURET,QUSTORE
  DW QUCOUNT,QUOP,QUSRC,QUVALUE
  DW QUSTACK,QUTOP,QUSTART,F32UNA
  DW UNAEND,F32BIN,F32END,TRAP_IQ
