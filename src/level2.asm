; Level II statements (BZ-31): CLS,
; OUT, RANDOMIZE and RANDOM.

; CLS clears the screen and homes the
; cursor with ESC [2J ESC [H, which the
; TEC-OS video terminal and a serial
; terminal both obey, then puts PRINT's
; column back to 0. Main registers
; change.

TRYCLS:
  push hl        ; source cursor
  ld hl,CLSSEQ   ; the sequence
  ld (LITPTR),hl
  ld a,CLSLEN    ; its length
  ld (LITLEN),a
  call GENLIT    ; printed as text
  ld a,175       ; XOR A
  call EMIT
  ld a,$32       ; LD (column),A
  call EMIT
  ld de,RT_COL
  call RTWORD    ; the console's column
  pop hl
  jp NEXTSTMT

; OUT port,value, each a checked byte,
; with HL after OUT. Main registers
; change.

TRYOUT:
  call OUTARG    ; A = the port
  ld a,$F5       ; PUSH AF
  call EMIT
  call SPACES
  cp ','         ; then the value
  jp nz,SYNERR
  inc hl         ; past the comma
  call OUTARG    ; A = the value
  ld a,$C1       ; POP BC: B = port
  call EMIT
  ld a,$48       ; LD C,B
  call EMIT
  ld a,$ED       ; OUT (C),A
  call EMIT
  ld a,$79       ; second byte
  call EMIT
  jp NEXTSTMT

; Emit the expression at HL as a checked
; byte in A at run time. Return HL after
; it. Main registers change.

OUTARG:
  call FXPR      ; to slot 0
  push hl        ; source cursor
  ld a,1         ; errors use transfer
  ld (MODGO),a
  ld a,64+8      ; the conversions
  call XPSELECT
  xor a          ; slot 0
  call XPBYTE    ; checked in place
  ld a,$3A       ; LD A,(slot)
  call EMIT
  xor a          ; slot 0
  call XPSLOT    ; DE = its payload
  call WORDOUT
  call XPEMPTY   ; release the slot
  pop hl
  ret

; RANDOMIZE n seeds RND from n, as
; RND(-n) does. RANDOMIZE alone, and
; RANDOM, mix the R register into the
; state as RND(0) does. Main registers
; change.

TRYRANDZ:
  call SPACES
  call ENDST     ; no seed given?
  jr z,TRYRAND
  call FXPR      ; the seed to slot 0
  push hl        ; source cursor
  push de        ; its payload
  call MFUSE     ; the maths module
  pop de
  ld a,$21       ; LD HL,slot+3
  call EMIT
  push de        ; the payload
  inc de
  inc de
  inc de         ; sign and exponent
  call WORDOUT
  pop de
  ld a,$CB       ; SET 7,(HL): negative
  call EMIT
  ld a,$FE       ; second byte
  call EMIT
  ld a,$21       ; LD HL,slot
  call EMIT
  call WORDOUT
  ld a,$3E       ; LD A,1: RND
  call EMIT
  ld a,1         ; RND's number
  call EMIT
  ld a,$CD       ; CALL MF_FN
  call EMIT
  ld hl,(NOUTMF)
  ld de,MF_ENT
  add hl,de      ; relocated entry
  ex de,hl
  call WORDOUT
  call XPEMPTY   ; release the slot
  pop hl
  jp NEXTSTMT

TRYRAND:
  push hl        ; source cursor
  ld a,$ED       ; LD A,R
  call EMIT
  ld a,$5F       ; second byte
  call EMIT
  ld a,$21       ; LD HL,state+3
  call EMIT
  ld de,RT_CTX+27
  call RTWORD    ; the state's top byte
  ld a,$AE       ; XOR (HL)
  call EMIT
  ld a,$77       ; LD (HL),A
  call EMIT
  pop hl
  jp NEXTSTMT
CLSSEQ:   DB    27,"[2J",27,"[H"
CLSLEN    EQU   $-CLSSEQ
