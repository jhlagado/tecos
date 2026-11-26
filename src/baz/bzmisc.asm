; PEEK, POS, FRE and INP, and POKE, OUT
; and WAIT, each as BAZA's code does
; them: a byte argument is checked, 0 to
; 255, and an address is floored to a
; word by F32ADR, -32768 to 65535, so -1
; is FFFFh.

; PEEK(a): the byte at address a.

PRPEEK:
  call FNARG     ; DE = a number
  push hl        ; the source
  call CHKADR    ; HL = the address
  ld a,(hl)      ; the byte there
  pop hl

; The byte A as a number in the top
; slot, as BAZA's code makes it, with
; the source kept.

PRBYTE:
  push hl
  call TOPPAY    ; DE = the slot
  ex de,hl       ; HL = it
  call ST_BYTE   ; A as f32
  pop hl
  jp TAGNUM      ; a number now

; POS(x): PRINT's column. x is not
; looked at, of either type.

PRPOS:
  call ANYARG    ; the bracket's value
  ld a,(RT_COL)  ; the column
  jr PRBYTE

; FRE(x): the free bytes between the
; arrays and the strings. x is not
; looked at.

PRFRE:
  call ANYARG    ; the bracket's value
  push hl
  ld hl,(RT_CTX+12)
  ld de,(RT_CTX+10)
  or a           ; clear borrow
  sbc hl,de      ; the gap
  push hl
  call TOPPAY    ; DE = the slot
  pop hl
  call GOWRDF    ; the word as f32
  pop hl
  jp TAGNUM      ; a number now

; INP(p): the byte at port p.

PRINP:
  call FNARG     ; DE = a number
  call CHKBYTE   ; 0 to 255
  push hl
  ld a,(de)
  ld c,a         ; the port
  in a,(c)       ; its byte
  pop hl
  jr PRBYTE

; The bracketed value of any type at
; the token at HL, into a new slot.
; Return HL after the bracket. Main
; registers change.

ANYARG:
  inc hl         ; past the token
  ld a,(hl)
  cp '('         ; its bracket
  jp nz,SYNERR
  jp PRBRACK     ; the value

; Make the number in the slot at DE an
; address with F32ADR, in place: return
; HL the word. DE survives. Main
; registers change, but the source in
; HL is lost.

CHKADR:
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

XPOKE:
  rst $08        ; DE = the address
  rst $10        ; a number
  push hl        ; the source
  call CHKADR    ; HL = the address
  rst $20        ; its slot freed
  ex (sp),hl     ; kept, HL = source
  call COMMA     ; then the value
  call BYTEARG   ; A = the value
  pop de         ; the address
  ld (de),a      ; stored
  rst $28

; OUT p,v: the byte v to port p, which
; is on the high address lines too.

XOUT:
  call BYTEARG   ; A = the port
  push af
  call COMMA     ; then the value
  call BYTEARG   ; A = the value
  pop bc         ; B = the port
  ld c,b
  out (c),a      ; written
  rst $28

; WAIT p,m or WAIT p,m,f: read port p
; until its byte, exclusive-ORed with f,
; or zero, and ANDed with m, is not
; zero. Nothing breaks into the wait.

XWAIT:
  call BYTEARG   ; A = the port
  push af
  call COMMA     ; then the mask
  call BYTEARG   ; A = the mask
  push af
  xor a          ; no flip
  ld d,a
  ld a,(hl)
  cp ','         ; a flip byte too?
  jr nz,XWHAVE
  inc hl
  call BYTEARG   ; A = the flip
  ld d,a

XWHAVE:
  pop af
  ld e,a         ; E = the mask
  pop bc         ; B = the port
  ld c,b

XWLOOP:
  in a,(c)       ; the port's byte
  xor d          ; flipped
  and e          ; masked
  jr z,XWLOOP    ; until not zero
  rst $28

; A byte argument at HL: an expression,
; a number, checked 0 to 255. Return A
; it and HL after it, with its slot
; freed. Main registers change.

BYTEARG:
  rst $08        ; DE = the value
  call NUMWORD   ; a number
  call CHKBYTE   ; 0 to 255
  ld a,(de)
  push af
  rst $20        ; freed
  pop af
  ret

; Step HL past a comma there, or SYNTAX.
; Only AF and HL change.

COMMA:
  ld a,(hl)
  cp ','         ; the comma?
  jp nz,SYNERR
  inc hl         ; past it
  ret

; ON ERROR GOTO n, tokens ERR and OR: as
; BAZA's code does, the trap the
; transfer module takes is armed, with
; the arena's base for it to empty the
; slots back to, or disarmed by line 0.
; The trap is ONESTUB, which runs line
; n. Its frames stay.

XONERR:
  inc hl         ; past ERR
  ld a,(hl)
  cp $B0         ; OR
  jp nz,SYNERR
  inc hl
  ld a,(hl)
  cp $89         ; GOTO
  jp nz,SYNERR
  inc hl
  ld a,(hl)
  cp BZINT       ; a line number?
  jr nz,XOELINE
  inc hl
  ld a,(hl)
  inc hl
  or (hl)        ; line 0?
  dec hl
  dec hl
  jr nz,XOELINE
  ld de,0        ; disarmed
  ld (GOTRAP),de
  jr XOEDONE

XOELINE:
  push hl        ; the reference
  call LINEREF   ; HL = its header
  ld (ONERRLN),hl
  ld hl,ONESTUB  ; the trap
  ld (GOTRAP),hl
  ld hl,VSTK     ; the arena's base
  ld (GOTRAP+2),hl
  pop hl

XOEDONE:
  call TOKSKIP   ; past the line
  rst $28

; The trap: run the ON ERROR line.

ONESTUB:
  ld hl,(ONERRLN)
  jp RUNLINE

; RESUME n runs line n, as GOTO n does.
; RESUME alone and RESUME NEXT are
; SYNTAX, as in BAZA.

XRESUME:
  jp XGOTO       ; HL at the line

; ERR and ERL: the transfer module's,
; each a whole number in a new slot.

PRERR:
  inc hl         ; past ERR
  call NEWNUM    ; DE = a slot
  push hl
  call GOERRF    ; ERR
  pop hl
  ret

; ERL, as ERR.

PRERL:
  inc hl         ; past ERL
  call NEWNUM    ; DE = a slot
  push hl
  call GOERLF    ; ERL
  pop hl
  ret

; SWAP a,b: two variables or elements of
; one kind, else TYPE MISMATCH, their
; values exchanged a byte at a time:
; four for an f32, two for an integer
; and three for a string's descriptor.

XSWAP:
  call TARGET    ; the first
  ld de,(RDADR)
  ld a,(RDKIND)
  push de        ; its address
  push af        ; its kind
  call COMMA     ; then the second
  call TARGET
  pop af
  ld b,a         ; the first's kind
  ld a,(RDKIND)
  cp b           ; the same kind?
  jp nz,TYPEERR
  call ELSIZE    ; C = the size
  ld b,c
  pop de         ; the first
  push hl        ; the source
  ld hl,(RDADR)  ; the second

XSWLOOP:
  ld a,(de)
  ld c,(hl)
  ld (hl),a      ; exchanged
  ld a,c
  ld (de),a
  inc hl
  inc de
  djnz XSWLOOP   ; each byte
  pop hl
  rst $28

; HEX$(n): n floored to a word as an
; address is, its hex digits by the
; conversions' F32HEX, made a string.

PRHEX:
  call FNARG     ; DE = a number
  push hl
  push de        ; the slot
  ex de,hl
  call F32HEX    ; HL digits, B count
  pop de
  call ST_MAKE   ; into the slot
  pop hl
  jp TAGSTR      ; a string now

; VARPTR(v): the address of variable v
; or of an element, as a number from
; -32768 to 32767. The address is BAZ's
; cell, which a POKE may write as a
; compiled program's.

PRVPTR:
  inc hl         ; past VARPTR
  ld a,(hl)
  cp '('         ; its bracket
  jp nz,SYNERR
  inc hl
  call TARGET    ; RDADR, the address
  call CLOSE
  call NEWNUM    ; DE = a slot
  push hl
  ld hl,RDADR    ; the word
  call I16F32    ; as a number
  pop hl
  ret

ONERRLN:  DW    0
