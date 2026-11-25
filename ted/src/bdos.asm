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

TRACAL:

  ld de,TRAFCB
  jr CALLBDOS

; Exchanges RST 1 to RST 5, 0008h to
; 002Fh, with RSTBUF: TED's vectors in
; and the caller's held, or back. TED
; takes them at its start, gives them
; back before it exits or chains, and
; takes them again if a chain is
; refused (Origo KD-434). RST 6 and
; RST 7 are left alone.
;@ROUTINE clobbers A,carry,zero,BC,DE,HL
; EditorRestartSwap

RSTSWP:
  ld hl,$0008
  ld de,RSTBUF
  ld b,40

RSTSW1:
  ld c,(hl)
  ld a,(de)
  ld (hl),a
  ld a,c
  ld (de),a
  inc hl
  inc de
  djnz RSTSW1
  ret

;@ROUTINE in C out A clobbers carry,zero,sign,parity,halfCarry,BC,DE,HL
; EditorSelectedCall

SELCAL:

  ld de,FCB
  jr CALLBDOS

; EditorBdosCodeEnd

BDOCODEN:
