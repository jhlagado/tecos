; PEEK, POS, FRE and INP, and POKE, OUT
; and WAIT, each as BAZC's code does
; them: a byte argument is checked, 0 to
; 255, and an address is floored to a
; word by F32ADR, -32768 to 65535, so -1
; is FFFFh.

; PEEK(a): the byte at address a.

prpeek:
  call fnArg     ; DE = a number
  push hl        ; the source
  call chkAdr    ; HL = the address
  ld a,(hl)      ; the byte there
  pop hl

; The byte A as a number in the top
; slot, as BAZC's code makes it, with
; the source kept.

prByte:
  push hl
  call topPay    ; DE = the slot
  ex de,hl       ; HL = it
  call ST_BYTE   ; A as f32
  pop hl
  jp tagNum      ; a number now

; POS(x): PRINT's column. x is not
; looked at, of either type.

prPos:
  call anyArg    ; the bracket's value
  ld a,(RT_COL)  ; the column
  jr prByte

; FRE(x): the free bytes between the
; arrays and the strings. x is not
; looked at.

prFre:
  call anyArg    ; the bracket's value
  push hl
  ld hl,(RT_CTX+12)
  ld de,(RT_CTX+10)
  or a           ; clear borrow
  sbc hl,de      ; the gap
  push hl
  call topPay    ; DE = the slot
  pop hl
  call GOWRDF    ; the word as f32
  pop hl
  jp tagNum      ; a number now

; INP(p): the byte at port p.

prInp:
  call fnArg     ; DE = a number
  call chkByte   ; 0 to 255
  push hl
  ld a,(de)
  ld c,a         ; the port
  in a,(c)       ; its byte
  pop hl
  jr prByte

; The bracketed value of any type at
; the token at HL, into a new slot.
; Return HL after the bracket. Main
; registers change.

anyArg:
  inc hl         ; past the token
  ld a,(hl)
  cp '('         ; its bracket
  jp nz,synErr
  jp prbrack     ; the value

; Make the number in the slot at DE an
; address with F32ADR, in place: return
; HL the word. DE survives. Main
; registers change, but the source in
; HL is lost.

chkAdr:
  push de
  ld h,d
  ld l,e         ; in place
  call F32ADR    ; floored, checked
  pop de
  ld a,(de)      ; the word's low
  ld l,a
  inc de
  ld a,(de)      ; and its high
  ld h,a         ; HL = the word
  dec de
  ret

; POKE a,v: the byte v at address a, the
; address taken first.

xPoke:
  rst $08        ; DE = the address
  rst $10        ; a number
  push hl        ; the source
  call chkAdr    ; HL = the address
  rst $20        ; its slot freed
  ex (sp),hl     ; kept, HL = source
  call comma     ; then the value
  call byteArg   ; A = the value
  pop de         ; the address
  ld (de),a      ; stored
  rst $28

; OUT p,v: the byte v to port p, which
; is on the high address lines too.

xOut:
  call byteArg   ; A = the port
  push af
  call comma     ; then the value
  call byteArg   ; A = the value
  pop bc         ; B = the port
  ld c,b
  out (c),a      ; written
  rst $28

; WAIT p,m or WAIT p,m,f: read port p
; until its byte, exclusive-ORed with f,
; or zero, and ANDed with m, is not
; zero. Nothing breaks into the wait.

xWait:
  call byteArg   ; A = the port
  push af
  call comma     ; then the mask
  call byteArg   ; A = the mask
  push af
  xor a          ; no flip
  ld d,a
  ld a,(hl)
  cp ','         ; a flip byte too?
  jr nz,xwHave
  inc hl
  call byteArg   ; A = the flip
  ld d,a

xwHave:
  pop af
  ld e,a         ; E = the mask
  pop bc         ; B = the port
  ld c,b

xwLoop:
  in a,(c)       ; the port's byte
  xor d          ; flipped
  and e          ; masked
  jr z,xwLoop    ; until not zero
  rst $28

; A byte argument at HL: an expression,
; a number, checked 0 to 255. An integer
; sum, then a comma or the end, is
; worked out as a word. Return A
; it and HL after it, with its slot
; freed. Main registers change.

byteArg:
  push hl        ; the argument
  call iSum      ; an integer sum?
  jr c,baF32
  ld a,(hl)
  cp ','         ; then a comma
  jr z,baInt
  call atEnd     ; or the end?
  jr nz,baF32

baInt:
  pop af         ; the start dropped
  ld a,d
  or a           ; above 255?
  jp nz,QHOOK    ; ILLEGAL QUANTITY
  ld a,e         ; the byte
  ret

baF32:
  pop hl         ; the argument
  rst $08        ; DE = the value
  call numWord   ; a number
  call chkByte   ; 0 to 255
  ld a,(de)
  push af
  rst $20        ; freed
  pop af
  ret

; Step HL past a comma there, or SYNTAX.
; Only AF and HL change.

comma:
  ld a,(hl)
  cp ','         ; the comma?
  jp nz,synErr
  inc hl         ; past it
  ret

; ON ERROR GOTO n, tokens ERR and OR: as
; BAZC's code does, the trap the
; transfer module takes is armed, with
; the arena's base for it to empty the
; slots back to, or disarmed by line 0.
; The trap is oneStub, which runs line
; n. Its frames stay.

xOnErr:
  inc hl         ; past ERR
  ld a,(hl)
  cp $B0         ; OR
  jp nz,synErr
  inc hl
  ld a,(hl)
  cp $89         ; GOTO
  jp nz,synErr
  inc hl
  ld a,(hl)
  cp BZINT       ; a line number?
  jr nz,xoeLine
  inc hl
  ld a,(hl)
  inc hl
  or (hl)        ; line 0?
  dec hl
  dec hl
  jr nz,xoeLine
  ld de,0        ; disarmed
  ld (GOTRAP),de
  jr xoeDone

xoeLine:
  push hl        ; the reference
  call lineRef   ; HL = its header
  ld (OnErrLn),hl
  ld hl,oneStub  ; the trap
  ld (GOTRAP),hl
  ld hl,VStk     ; the arena's base
  ld (GOTRAP+2),hl
  pop hl

xoeDone:
  call tokSkip   ; past the line
  rst $28

; The trap: run the ON ERROR line.

oneStub:
  ld hl,(OnErrLn)
  jp runLine

; RESUME n runs line n, as GOTO n does.
; RESUME alone and RESUME NEXT are
; SYNTAX, as in BAZC.

xResume:
  jp xGoto       ; HL at the line

; ERR and ERL: the transfer module's,
; each a whole number in a new slot.

prErr:
  inc hl         ; past ERR
  call newNum    ; DE = a slot
  push hl
  call GOERRF    ; ERR
  pop hl
  ret

; ERL, as ERR.

preRl:
  inc hl         ; past ERL
  call newNum    ; DE = a slot
  push hl
  call GOERLF    ; ERL
  pop hl
  ret

; SWAP a,b: two variables or elements of
; one kind, else TYPE MISMATCH, their
; values exchanged a byte at a time:
; four for an f32, two for an integer
; and three for a string's descriptor.

xSwap:
  call target    ; the first
  ld de,(Rdadr)
  ld a,(RdKind)
  push de        ; its address
  push af        ; its kind
  call comma     ; then the second
  call target
  pop af
  ld b,a         ; the first's kind
  ld a,(RdKind)
  cp b           ; the same kind?
  jp nz,typeErr
  call elSize    ; C = the size
  ld b,c
  pop de         ; the first
  push hl        ; the source
  ld hl,(Rdadr)  ; the second

xswLoop:
  ld a,(de)
  ld c,(hl)
  ld (hl),a      ; exchanged
  ld a,c
  ld (de),a
  inc hl
  inc de
  djnz xswLoop   ; each byte
  pop hl
  rst $28

; HEX$(n): n floored to a word as an
; address is, its hex digits by the
; conversions' F32HEX, made a string.

prHex:
  call fnArg     ; DE = a number
  push hl
  push de        ; the slot
  ex de,hl
  call F32HEX    ; HL digits, B count
  pop de
  call ST_MAKE   ; into the slot
  pop hl
  jp tagStr      ; a string now

; VARPTR(v): the address of variable v
; or of an element, as a number from
; -32768 to 32767. The address is BAZ's
; cell, which a POKE may write as a
; compiled program's.

prvPtr:
  inc hl         ; past VARPTR
  ld a,(hl)
  cp '('         ; its bracket
  jp nz,synErr
  inc hl
  call target    ; Rdadr, the address
  call close
  call newNum    ; DE = a slot
  push hl
  ld hl,Rdadr    ; the word
  call I16F32    ; as a number
  pop hl
  ret

OnErrLn:  DW    0
