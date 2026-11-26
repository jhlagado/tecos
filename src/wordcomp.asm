; Integer values in compiled
; expressions. A slot of type 2 holds a
; number that the words module keeps as
; a word while it can: whole numbers
; and integer variables are read as
; words, and the operators that keep
; words call WD_OP, which works in
; words when both are words and the
; result fits, else the f32 way. Its
; tag at run time says which it holds.
; Anything that wants an f32 has the
; slot made one through WD_F32 first,
; so the f32 code never meets a word.
; The results are BAZ's and the f32
; ones.

; Select the words module and every
; module its operations fall back to:
; arithmetic, unary, floor, compare,
; logic and the conversions. A, B, C
; and F change.

SELWD:
  ld a,1+2+8+16+32+64
  call XPSELECT
  ld a,1         ; and the words
  ld (MODWORD),a
  ret

; Emit a CALL of the words module's
; entry at offset DE. AF, DE and HL
; change.

WDCALL:
  ld hl,(NOUTWRD)
  jp CALLREL     ; relocated entry

; Return in A the type of slot A, 0 for
; a number or 1 for a string, a word
; made an f32 first by the code emitted
; here. BC survives; DE and HL change.

XPTYGETF:
  push bc
  ld b,a         ; the slot
  call XPTYGET
  cp 2           ; a word?
  jr nz,XPTGFX
  ld a,b
  call XPWF32    ; made an f32
  xor a          ; a number now

XPTGFX:
  pop bc
  ret

; Emit LD HL,slot and CALL WD_F32 for
; slot A, and record it a number. BC
; survives; AF, DE and HL change.

XPWF32:
  push bc
  call XPSLOT    ; DE = its payload
  rst $28        ; LD HL,slot
  ld de,WO_F32
  call WDCALL    ; CALL WD_F32
  xor a          ; a number
  call XPTYSET
  pop bc
  ret

; Z when a whole number or an integer
; variable read now should be a word:
; after a word, as in K% + 1, or when
; an operator that keeps words follows
; it, as in 1 + K%. After an f32, as in
; K + 1, the word would only be made an
; f32 later, and so it would alone, as
; in FOR I = 1 TO 9, or as an argument.
; A, DE and HL change.

XPWANTW:
  ld a,(XPDEPTH)

; XPWANTI does the same for the value
; going to slot A.

XPWANTI:
  or a           ; the first value?
  jr z,XPWLOOK
  dec a          ; the one before
  call XPTYGET
  or a           ; an f32?
  jr z,XPWNOT
  cp 2           ; a word?
  ret z

; What follows, at XPTAIL: + - * AND
; OR, the relations, XOR, MOD or \.

XPWLOOK:
  ld hl,(XPTAIL)

XPWSPACE:
  ld a,(hl)      ; the next byte
  inc hl
  cp 32          ; a space?
  jr z,XPWSPACE
  cp $AA         ; below + ?
  jr c,XPWLOW
  cp $B4         ; past < ?
  jr nc,XPWHIGH
  cp $AD         ; / is f32
  jr z,XPWNOT
  cp $AE         ; and so is ^
  jr z,XPWNOT
  cp a           ; Z: a word
  ret

XPWLOW:
  cp $5C         ; \ ?
  ret z
  jr XPWNOT

XPWHIGH:
  cp $DC         ; XOR?
  ret z
  cp $DD         ; MOD?
  ret z

XPWNOT:
  ld a,1
  or a           ; NZ: an f32
  ret

; An integer variable whose cell is in
; SRCCELL, for the slot at XPVALADR: as
; a word, CALL WD_PUB with the cell and
; the slot, 7 bytes, and type 2. Carry
; when it should be an f32 instead.
; Main registers change.

XPAWORD:
  call XPWANTW   ; a word wanted?
  scf
  ret nz
  call SELWD
  ld de,WO_PUB
  call WDCALL    ; CALL WD_PUB
  ld de,(SRCCELL)
  rst $10        ; the cell
  ld de,(XPVALADR)
  rst $10        ; the slot
  ld a,2         ; a word's type
  call XPTYSET
  or a           ; carry clear
  ret

; A literal whose f32 is in NLVALUE, for
; the slot at XPVALADR: when it is a
; whole number from 0 to 32767 and a
; word is wanted, CALL WD_LIT with the
; word and the slot, and type 2. Carry
; when it should be an f32 instead.
; Main registers change.

XPLWORD:
  call XPWANTW   ; a word wanted?
  scf
  ret nz
  call NLWORD    ; DE = its word
  ret c          ; not whole
  push de
  call SELWD
  ld de,WO_LIT
  call WDCALL    ; CALL WD_LIT
  pop de
  rst $10        ; the word
  ld de,(XPVALADR)
  rst $10        ; the slot
  ld a,2         ; a word's type
  call XPTYSET
  or a           ; carry clear
  ret

; DE = the f32 in NLVALUE as a word,
; when it is a whole number from 0 to
; 32767; else carry. Its exponent must
; be 127 to 141, and the bits shifted
; out to leave the whole part zero.
; Main registers change.

NLWORD:
  ld hl,(NLVALUE)
  ld a,(NLVALUE+2)
  ld c,a
  ld a,(NLVALUE+3)
  ld b,a         ; B C H L, high first
  or c
  or h
  or l           ; zero?
  ld d,a
  ld e,a         ; DE = 0
  ret z          ; carry clear
  bit 7,b        ; negative?
  scf
  ret nz
  ld a,c
  rla            ; exponent bit 0
  ld a,b
  rla            ; the exponent
  cp 127         ; below 1?
  ret c
  cp 142         ; 32768 or more?
  ccf
  ret c
  ld d,a
  ld a,150       ; the shift: 9 to 23
  sub d
  ld b,a
  ld a,c
  or $80         ; the hidden bit
  ld e,a         ; E H L, the bits

NLWLOOP:
  srl e
  rr h
  rr l           ; one bit out
  ret c          ; a fraction
  djnz NLWLOOP
  ex de,hl       ; DE = the word
  or a           ; carry clear
  ret

; XPREDUCE's unary operator on a word,
; with XPGOP the operator: minus is
; CALL WD_NEG and NOT CALL WD_NOT, in
; place, the type kept. A function has
; its operand made an f32 and goes on
; as a number.

XPRUWORD:
  ld a,(XPGOP)
  cp $D0         ; minus
  ld de,WO_NEG
  jr z,XPRUWC
  cp $A8         ; NOT
  ld de,WO_NOT
  jr z,XPRUWC
  ld a,(XPDEPTH)
  dec a          ; the operand
  call XPWF32    ; made an f32
  jp XPRDISP

XPRUWC:
  push de        ; the entry
  call SELWD
  ld a,(XPDEPTH)
  dec a          ; the operand
  call XPSLOT
  rst $28        ; LD HL,slot
  pop de
  call WDCALL    ; in place
  jp XPCBOK      ; the depth stays

; XPREDUCE's binary operator on two
; numbers of different types, A the
; right's and C the left's: a string
; with a number is TYPE MISMATCH, and a
; word with an f32 is made an f32.

XPRMIX:
  cp 1           ; a string right?
  jp z,TYPERR
  ld a,c
  cp 1           ; or left?
  jp z,TYPERR
  ld a,(XPDEPTH)
  dec a          ; the left
  call XPTYGETF
  ld a,(XPDEPTH)
  call XPTYGETF  ; the right
  jp XPRDISP

; At an expression's end, through
; XPRUN: a word result is made an f32,
; unless the statement keeps words, as
; LET to an integer does, the parse
; failed, or an array is compiled for
; its address. XPKEEPW is cleared.
; Main registers change.

XPRWEND:
  ld hl,XPKEEPW
  ld a,(hl)
  ld (hl),0      ; cleared
  or a           ; words kept?
  ret nz
  ld a,(XPCALLST)
  or a           ; the parse failed?
  ret nz
  ld a,(XPAMODE)
  or a           ; an address?
  ret nz
  ld a,(XPTYPES)
  cp 2           ; a word?
  ret nz
  xor a          ; slot 0
  jp XPWF32

; An integer element in value mode, for
; XPARRAY with its result in slot A:
; when a word is wanted, the CALL of
; AR_ADR, then LD DE,slot and CALL
; WD_ELM, which copies its word, and
; type 2. Carry when it should be an
; f32 through AR_GET instead, with
; nothing emitted. Main registers
; change.

XPAEWORD:
  ld hl,(XPINPUT)
  ld (XPTAIL),hl
  call XPWANTI   ; a word wanted?
  scf
  ret nz
  call SELWD
  ld de,AR_ADR   ; the element
  ld hl,(NOUTARR)
  add hl,de      ; relocated entry
  ex de,hl
  rst $10        ; after the CALL
  ld de,(XPVALADR)
  call LDDEW     ; LD DE,slot
  ld de,WO_ELM
  call WDCALL    ; CALL WD_ELM
  ld a,2         ; a word's type
  call XPTYSET
  or a           ; carry clear
  ret

; Two words. / and ^ are f32. The rest
; are LD HL,left, LD DE,right, LD A,op
; and CALL WD_OP, then for \ and MOD JP
; C to the DIVISION BY ZERO hook, and
; the result is type 2.

XPRWORD:
  ld a,(XPGOP)
  cp $AD         ; /
  jr z,XPRWF
  cp $AE         ; ^
  jr z,XPRWF
  call SELWD
  call XPPAIR    ; left and right
  ld a,$3E       ; LD A,op
  rst $08
  ld a,(XPGOP)
  rst $08        ; the operation
  ld de,WO_OP
  call WDCALL    ; CALL WD_OP
  ld a,(XPGOP)
  cp $5C         ; \
  jr z,XPRWDIV
  cp $DD         ; MOD
  jr nz,XPRWTY

XPRWDIV:
  ld a,1         ; brings the hook
  ld (MODIDIV),a
  ld a,$DA       ; JP C,hook
  ld de,(NOUTDIV)
  call EMITW

XPRWTY:
  ld a,2         ; the left: type 2
  call XPTYSET
  jp XPSETOK     ; free the right slot

XPRWF:
  ld a,(XPDEPTH)
  dec a          ; the left
  call XPWF32
  ld a,(XPDEPTH)
  call XPWF32    ; the right
  jp XPRDISP
