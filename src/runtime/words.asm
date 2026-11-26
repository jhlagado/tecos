; Integer values in expressions. A
; numeric slot holds an f32, tag 0, or
; a signed word, tag 2, in the first
; two bytes of its payload. Whole
; numbers and integer variables are
; read as words, and the operators on
; two words give a word whenever the
; f32 operation would give the same
; value. Past a word, and with an f32
; on either side, both are made f32 and
; the f32 operation runs, so a result
; is always the f32 one. The runtime
; never makes a negative zero, so a
; zero word is the f32 zero. The string
; collector takes tag 1 alone as a
; string, so a word is safe in a slot.

; The imports are F32BIN, F32UNA,
; F32CMP and F32LOG, the conversions
; I16F32, F32I16, I16IDV, I16MOD and
; F32IDM, and RT_CTX. IX, IY and the
; alternates are kept by every entry.

; Apply operation A to the numbers in
; the slots whose payloads are at HL,
; the left, and DE, the right: + AAh, -
; ABh, * ACh, a relation E1h to E7h, AND
; AFh, OR B0h, XOR DCh, \ 5Ch or MOD
; DDh. The result replaces the left,
; tagged. Returns carry clear, or carry
; set with nothing stored when \ or MOD
; divides by zero. Errors are the f32
; operation's. Other registers change.

WD_OP:
  ld b,a         ; the operation
  dec hl
  ld c,(hl)      ; the left's tag
  inc hl
  dec de
  ld a,(de)      ; the right's
  inc de
  and c          ; both words?
  cp 2
  jp nz,WDF32
  push bc        ; the operation
  push hl        ; the left's payload
  push de        ; the right's
  ld a,(de)      ; its low byte
  ld c,a
  inc de
  ld a,(de)      ; its high byte
  ld d,a
  ld e,c         ; DE = the right
  ld a,(hl)      ; the left's low
  inc hl
  ld h,(hl)      ; and high
  ld l,a         ; HL = the left
  ld a,b
  cp $E0         ; a relation?
  jr nc,WDREL
  cp $AA         ; +
  jr z,WDADD
  cp $AB         ; -
  jr z,WDSUB
  cp $AC         ; *
  jr z,WDMUL
  cp 175         ; AND
  jr z,WDAND
  cp $B0         ; OR
  jr z,WDOR
  cp $DC         ; XOR
  jr z,WDXOR

; \ and MOD. -32768 \ -1 is 32768, past
; a word, so it goes the f32 way.

  ld a,d
  or e           ; by zero?
  jr z,WDZERO
  ld a,d
  and e
  inc a          ; by -1?
  jr nz,WDDIV
  ld a,h
  xor $80        ; 80h: zero
  or l           ; -32768?
  jr z,WDOVF

WDDIV:
  ld a,b         ; the operation
  cp $5C         ; \
  jr z,WDIDV
  call I16MOD    ; MOD
  jr WDPUT

WDIDV:
  call I16IDV    ; the quotient
  jr WDPUT

WDAND:
  ld a,h
  and d          ; the high bytes
  ld h,a
  ld a,l
  and e          ; the low
  ld l,a
  jr WDPUT

WDOR:
  ld a,h
  or d           ; the high bytes
  ld h,a
  ld a,l
  or e           ; the low
  ld l,a
  jr WDPUT

WDXOR:
  ld a,h
  xor d          ; the high bytes
  ld h,a
  ld a,l
  xor e          ; the low
  ld l,a
  jr WDPUT

WDADD:
  or a           ; no carry in
  adc hl,de      ; sets overflow
  jp pe,WDOVF
  jr WDPUT

WDSUB:
  or a           ; no borrow in
  sbc hl,de      ; sets overflow
  jp pe,WDOVF
  jr WDPUT

WDMUL:
  call WDIMUL    ; carry: too big
  jr c,WDOVF
  jr WDPUT

; A relation: -1 when it holds, else 0.
; With the sign bits turned over, an
; unsigned SBC orders signed words:
; carry when left < right, zero when
; they are equal.

WDREL:
  and 7          ; the relation
  ld c,a
  ld a,h
  xor $80        ; the left's turned
  ld h,a
  ld a,d
  xor $80        ; the right's
  ld d,a
  or a           ; no borrow in
  sbc hl,de      ; compared
  ld b,2         ; = holds
  jr z,WDRHAVE
  ld b,4         ; < holds
  jr c,WDRHAVE
  ld b,1         ; > holds

WDRHAVE:
  ld a,c         ; the relation
  and b          ; zero: false
  ld hl,0        ; false
  jr z,WDPUT
  dec hl         ; -1: true

; The word in HL replaces the left,
; which stays a word.

WDPUT:
  pop de         ; the right's payload
  pop de         ; the left's
  pop bc         ; the operation
  ex de,hl       ; HL = the left's
  ld (hl),e      ; the result
  inc hl
  ld (hl),d
  or a           ; carry clear
  ret

WDZERO:
  pop de         ; the right's payload
  pop hl         ; the left's
  pop bc         ; the operation
  scf            ; nothing stored
  ret

; Past a word: the f32 way.

WDOVF:
  pop de         ; the right's payload
  pop hl         ; the left's
  pop bc         ; the operation

; Make both f32, then the f32 operation
; B, as compiled code calls it.

WDF32:
  call WD_F32    ; the left
  ex de,hl
  call WD_F32    ; the right
  ex de,hl
  ld a,b
  cp $E0         ; a relation?
  jr c,WDFNREL
  and 7          ; its mask
  call F32CMP
  jr WDCLEAR

WDFNREL:
  sub $AA        ; + - * are 0 to 2
  cp 3
  jr nc,WDFLOG
  call F32BIN    ; + - or *
  jr WDCLEAR

WDFLOG:
  ld a,b         ; the operation
  cp 175         ; AND
  ld c,1         ; F32LOG's AND
  jr z,WDFLOGC
  cp $B0         ; OR
  ld c,2         ; its OR
  jr z,WDFLOGC
  cp $DC         ; XOR
  ld c,3         ; its XOR
  jr z,WDFLOGC
  cp $DD         ; MOD
  ld a,1         ; F32IDM's MOD
  jp z,F32IDM    ; its carry: by zero
  xor a          ; \
  jp F32IDM

WDFLOGC:
  ld a,c         ; the operation
  call F32LOG

; Only a division's carry says
; anything.

WDCLEAR:
  or a           ; carry clear
  ret

; Make the slot whose payload is at HL
; an f32 if it holds a word. Only AF
; changes.

WD_F32:
  dec hl
  ld a,(hl)      ; its tag
  inc hl
  cp 2           ; a word?
  ret nz
  push bc        ; kept
  push de
  push hl
  dec hl
  ld (hl),0      ; an f32 now
  inc hl
  ld d,h
  ld e,l         ; in place
  call I16F32    ; exactly
  pop hl
  pop de         ; kept
  pop bc
  ret

; Ready the subscript in the slot whose
; payload is at HL for the array
; module: a word not negative is used
; as it is, with carry clear.
; Otherwise it is made an f32 and carry
; is set, for AR_SUB to floor and
; check, as for any f32. HL is kept.
; Only AF changes.

WD_SUB:
  dec hl
  ld a,(hl)      ; its tag
  inc hl
  cp 2           ; a word?
  jr nz,WDSUBF
  inc hl
  ld a,(hl)      ; its high byte
  dec hl
  rla            ; the sign
  ret nc         ; not negative

WDSUBF:
  call WD_F32    ; an f32
  scf            ; for AR_SUB
  ret

; Store the number in the slot whose
; payload is at HL in the integer cell
; at DE: a word as it is, an f32
; floored by F32I16, which raises
; ILLEGAL QUANTITY outside a word.
; Other registers change.

WD_INT:
  dec hl
  ld a,(hl)      ; its tag
  inc hl
  cp 2           ; a word?
  jp nz,F32I16
  ldi            ; copied
  ldi
  ret            ; as it is

; Negate the number in the slot whose
; payload is at HL, in place. A word
; but -32768 stays a word, and anything
; else is the f32 negation. Other
; registers change.

WD_NEG:
  dec hl
  ld a,(hl)      ; its tag
  inc hl
  cp 2           ; a word?
  jr nz,WDNEGF
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = the word
  dec hl
  ld a,d
  xor $80
  or e           ; -32768?
  jr z,WDNEGF
  ex de,hl
  call WDNEGHL   ; negated
  ex de,hl
  ld (hl),e      ; stored back
  inc hl
  ld (hl),d      ; a word still
  ret

WDNEGF:
  call WD_F32    ; an f32
  xor a          ; negate
  jp F32UNA

; NOT of the number in the slot whose
; payload is at HL, in place: a word's
; bits turned, an f32 by F32LOG. Other
; registers change.

WD_NOT:
  dec hl
  ld a,(hl)      ; its tag
  inc hl
  cp 2           ; a word?
  ld a,0         ; NOT, for F32LOG
  jp nz,F32LOG
  ld a,(hl)
  cpl            ; the low byte
  ld (hl),a
  inc hl
  ld a,(hl)
  cpl            ; the high
  ld (hl),a
  ret            ; a word still

; An integer variable read as a value:
; the CALL is followed by its cell and
; the slot's payload address. Copy the
; word there, tag it a word and set
; evalTop past it. Returns past the
; words. Other registers change.

WD_PUB:
  pop hl         ; the inline words
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = the cell
  inc hl
  jr WDPUBS

; A whole number read as a value: the
; CALL is followed by the word and the
; slot's payload address, as WD_PUB.

WD_LIT:
  pop hl         ; the inline words
  ld d,h
  ld e,l         ; DE = the word's
  inc hl         ; own address
  inc hl

WDPUBS:
  ld c,(hl)
  inc hl
  ld b,(hl)      ; BC = the slot
  inc hl
  push hl        ; the return
  ld a,(de)
  ld (bc),a      ; the word copied
  inc de
  inc bc
  ld a,(de)      ; its high byte
  ld (bc),a
  ld h,b
  ld l,c         ; HL at that byte
  dec hl
  dec hl         ; the tag
  ld (hl),2      ; a word
  ld de,5        ; tag and payload
  add hl,de      ; past the slot
  ld (RT_CTX+8),hl
  ret

; An integer array's element read as a
; value: HL is the element, from
; AR_ADR, and DE the slot's payload.
; Copy its word there, tag it a word
; and set evalTop past it. Other
; registers change.

WD_ELM:
  ld a,(hl)      ; the word copied
  ld (de),a
  inc hl
  inc de
  ld a,(hl)      ; its high byte
  ld (de),a
  ex de,hl       ; HL at that byte
  dec hl
  dec hl         ; the tag
  ld (hl),2      ; a word
  ld de,5        ; tag and payload
  add hl,de      ; past the slot
  ld (RT_CTX+8),hl
  ret

; HL = HL * DE, signed words, with
; carry when the product passes -32768
; or 32767. The sizes are multiplied, a
; multiplier that fits a byte taking
; eight steps. AF, BC and DE change.

WDIMUL:
  ld a,h
  xor d          ; the product's sign
  push af        ; kept
  call WDABSHL   ; HL = |HL|
  ex de,hl
  call WDABSHL   ; DE = |DE|
  ld a,h
  or a           ; a byte multiplier?
  jr z,WDMSWAP
  ex de,hl       ; try it the other way

WDMSWAP:
  ld b,d
  ld c,e         ; BC = the multiplicand
  ex de,hl       ; DE = the multiplier
  ld hl,0
  ld a,16        ; sixteen steps
  inc d
  dec d          ; or eight?
  jr nz,WDMLOOP
  ld d,e         ; its byte on top
  ld a,8

WDMLOOP:
  add hl,hl      ; the product doubled
  jr c,WDMOVER
  ex de,hl
  add hl,hl      ; the next bit out
  ex de,hl
  jr nc,WDMSKIP
  add hl,bc      ; the multiplicand in
  jr c,WDMOVER

WDMSKIP:
  dec a          ; the steps left
  jr nz,WDMLOOP

; HL is the product's size, below
; 65536. Positive, it must be below
; 32768. Negative, 32768 will do.

  pop af         ; the sign
  jp m,WDMNEG
  bit 7,h        ; 32768 or more?
  scf
  ret nz
  or a           ; carry clear
  ret

WDMNEG:
  bit 7,h        ; below 32768?
  jr z,WDMNEGIT
  ld a,h
  xor $80
  or l           ; exactly 32768?
  scf
  ret nz

WDMNEGIT:
  call WDNEGHL   ; negative
  or a           ; carry clear
  ret

WDMOVER:
  pop af         ; the sign dropped
  scf
  ret

; HL = |HL|, -32768 giving 8000h. Only
; AF and HL change.

WDABSHL:
  bit 7,h        ; negative?
  ret z

; HL = -HL. Only AF and HL change.

WDNEGHL:
  xor a
  sub l          ; the low byte
  ld l,a
  sbc a,a        ; the borrow
  sub h          ; the high byte
  ld h,a
  ret
