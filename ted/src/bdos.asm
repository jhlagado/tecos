; CP/M BDOS and FCB helpers. IX and IY
; are not standardised by CP/M, so the
; wrapper preserves both around every
; guest operating-system call.

CpmBdos   EQU   $0005

; EditorBdosCodeStart

BDOCODST:

;@ROUTINE in C,DE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorCallBdos

CALLBDOS:

  push ix
  push iy
  call CpmBdos
  pop iy
  pop ix
  ret

;@ROUTINE in DE,HL out A,HL,carry,zero clobbers sign,parity,halfCarry,BC,DE
; EditorBuildFcb

BUILDFCB:

  ld bc,12
  ldir
  xor a
  ld b,24

; EditorClearFcbTail

CLEFCBTA:

  ld (de),a
  inc de
  djnz CLEFCBTA
  ret

;@ROUTINE in DE out A clobbers carry,zero,sign,parity,halfCarry,BC,DE,HL
; EditorSetDma

SETDMA:

  ld c,26
  jr CALLBDOS

;@ROUTINE in C out A clobbers carry,zero,sign,parity,halfCarry,BC,DE,HL
; EditorTransactionCall

; TRACAL, RST 3: LD DE,TRAFCB and JP
; CALLBDOS, both in the slot.

;@ROUTINE in C out A clobbers carry,zero,sign,parity,halfCarry,BC,DE,HL
; EditorSelectedCall

SELCAL:

  ld de,FCB
  jr CALLBDOS

; EditorBdosCodeEnd

BDOCODEN:
