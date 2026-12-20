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
  call topPay
putByte:
  ld (de),a
  inc de
  xor a
  ld (de),a
  dec de
  dec de
  ld a,2
  ld (de),a
  ret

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
  call asFree    ; the word as f32
  pop hl
  jp tagNum      ; a number now

; Read an argument of either type.

anyArg:
  inc hl         ; past the token
  ld a,(hl)
  cp '('         ; its bracket
  jp nz,synErr
  jp prbrack     ; the value

; INP reads port C.

prInp:
  call fnArg     ; DE = a number
  call chkByte   ; 0 to 255
  push hl
  ld a,(de)
  ld c,a         ; the port
  in a,(c)       ; its byte
  pop hl
  jr prByte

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

; Take a byte expression at HL.
; Try a whole sum before using the
; general evaluator. Return A from
; 0 to 255 with HL past the value.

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

; Unsigned HL to f32 in DE.

asFree:
  push de
  ld b,0
  jp IPMAG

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
  push hl
  ld l,0

xwLoop:
  in a,(c)       ; the port's byte
  xor d          ; flipped
  and e          ; masked
  jr nz,xwDone
  dec l
  jr nz,xwLoop
  call brCheck
  jr xwLoop
xwDone:
  pop hl
  rst $28

; ON ERROR GOTO arms the line pointer.
; Line zero cancels the handler.

xOnErr:
  inc hl         ; past ERR
  ld a,$B0       ; OR
  call expect
  ld a,$89       ; GOTO
  call expect
  push hl        ; reference
  ld a,(hl)
  cp BZINT
  jr nz,armLine
  inc hl
  ld a,(hl)
  inc hl
  or (hl)
  ld hl,0        ; disarm on zero
  jr z,armDone

armLine:
  pop hl
  push hl
  call lineRef   ; address of header

armDone:
  ld (errTrap),hl
  pop hl
  call tokSkip
  rst $28

; RESUME requires a line number.
; A cached address is legal too.

xResume:
  ld a,(hl)
  cp BZINT
  jp z,xGoto
  cp BZNUM
  jp z,xGoto
  cp BZLADDR
  jp z,xGoto
  jp synErr

prErr:
  inc hl
  call newNum
  ld a,(errCode)
  jp putByte

prErl:
  inc hl
  call newNum
  push hl
  ld hl,(errLine)
  call asFree
  pop hl
  ret

; HEX$ returns one to four digits.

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
  call openP

; A subscript may call VARPTR again.
; Keep the outer target's kind and
; its saved top of stack intact.

  ld a,(RdKind)
  push af
  ld de,(TgTop)
  push de
  call target
  call close
  ld a,(RdKind)
  cp 2
  jr nz,vpReady
  push hl
  ld hl,(Rdadr)
  call writable
  pop hl
vpReady:
  pop de
  ld (TgTop),de
  pop af
  ld (RdKind),a
  call newNum
  push hl
  ld hl,(Rdadr)  ; signed address
  call ipValue
  pop hl
  ret

; Keep digits in the idle SQR buffer.
; ST_MAKE uses FWORK while copying.

F32HEX:
  ld de,MQ
  call F32ADR    ; the word
  ld hl,(MQ)
  ld de,MQ       ; the digits go here
  ld b,4         ; four of them

HXDIGIT:
  xor a
  add hl,hl      ; the top four bits
  rla            ; come out into A
  add hl,hl
  rla            ; the second
  add hl,hl
  rla            ; the third
  add hl,hl
  rla            ; and the fourth
  add a,'0'      ; 0 to 9
  cp '9'+1
  jr c,HXPUT
  add a,7        ; A to F

HXPUT:
  ld (de),a      ; the digit
  inc de
  djnz HXDIGIT
  ld hl,MQ       ; from the first
  ld b,4

; Step past leading zeros, but keep the
; last digit.

HXLEAD:
  ld a,b
  dec a          ; one digit left?
  ret z
  ld a,(hl)
  cp '0'         ; a leading zero?
  ret nz
  inc hl
  dec b
  jr HXLEAD
