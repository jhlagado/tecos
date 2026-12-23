; CP/M BDOS and Fcb helpers. IX and IY
; are not standardised by CP/M, so the
; wrapper preserves both around every
; guest operating-system call.

CPMBDOS   EQU   $0005

; EditorBdosCodeStart

bdoCodSt:

;@ROUTINE in C,DE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorCallBdos

callBdos:

  push ix
  push iy
  call CPMBDOS
  pop iy
  pop ix
  ret

;@ROUTINE in DE,HL out A,HL,carry,zero clobbers sign,parity,halfCarry,BC,DE
; EditorBuildFcb

buildFcb:

  ld bc,12
  ldir
  xor a
  ld b,24

; EditorClearFcbTail

cleFcbTa:

  ld (de),a
  inc de
  djnz cleFcbTa
  ret

;@ROUTINE in DE out A clobbers carry,zero,sign,parity,halfCarry,BC,DE,HL
; EditorSetDma

setDma:

  ld c,26
  jr callBdos

;@ROUTINE in C out A clobbers carry,zero,sign,parity,halfCarry,BC,DE,HL
; EditorTransactionCall

; TRACAL, RST 3: LD DE,TraFcb and JP
; callBdos, both in the slot.

;@ROUTINE in C out A clobbers carry,zero,sign,parity,halfCarry,BC,DE,HL
; EditorSelectedCall

selCal:

  ld de,Fcb
  jr callBdos

; EditorBdosCodeEnd

bdoCodEn:
