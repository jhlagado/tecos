; DATA, READ and RESTORE, then INPUT
; and GET, which share READ's list of
; targets. A DATA statement becomes a
; block in the code that the code jumps
; over, linked to the block before it.
; The DT module reverses the chain at
; the start, so READ takes the blocks in
; source order. A block is the link, the
; DATA line, the items and a zero tag.
; An item is a tag, a length byte and
; its text without quotes, then for tag
; 2 its f32 value. Tag 1 is text that is
; not a number, tag 2 a number and tag 3
; a number too large for f32. Tag 4 is
; a whole number of up to four digits,
; perhaps after a minus sign, or an
; empty item: READ makes its value from
; the digits, so it needs no f32. Other
; numbers are converted while compiling,
; so READ needs no decimal parser.

; Each target gets one run-time call
; that leaves the item in slot 0, then
; code that stores it. INPUT and GET
; read from the console instead.

; Compile DATA with HL after its token.
; The items run to a colon outside
; quotes or the line's end. Text after
; a closing quote, other than spaces,
; is SYNTAX. Jumps on to the next
; statement. Main registers change.

tryData:
  ld (DTSRC),hl  ; the raw items
  xor a          ; measure only
  call dtItems   ; DE = item bytes
  ld hl,(POS)    ; at the JP
  add hl,de

; The JP's 3 bytes, the link and line
; words and the end tag.

  ld de,8
  add hl,de      ; after the block
  ex de,hl       ; DE = jump target
  ld a,$C3       ; JP after the block
  call emitW
  ld de,(LASTDT)
  ld hl,(POS)    ; the block's start
  ld (LASTDT),hl
  rst $10        ; the previous block
  ld de,(NUMBER)
  rst $10        ; the DATA line
  ld hl,(DTSRC)  ; the items again
  ld a,1         ; emit
  call dtItems
  xor a          ; the end tag
  rst $08
  jp nextStmt

; Walk the items from DTSRC. A is 0 to
; measure, returning DE as the bytes
; they take, or 1 to emit them. Return
; HL at the statement's end. Main
; registers change.

dtItems:
  ld (DTMODE),a  ; 0 measure
  ld hl,0        ; no bytes yet
  ld (DTSIZE),hl
  ld hl,(DTSRC)

dtILoop:
  rst $20        ; leading spaces go
  ld (DTTEXT),hl
  cp 34          ; quoted?
  jr z,dtIquot

; Unquoted text runs to a comma, colon
; or the line's end, trailing spaces
; and all.

  ld b,0         ; its length

dtIunq:
  ld a,(hl)      ; next raw byte
  or a           ; the line's end?
  jr z,dtIuEnd
  cp ':'         ; statement end?
  jr z,dtIuEnd
  cp ','         ; next item?
  jr z,dtIuEnd
  inc hl         ; part of the item
  inc b          ; its length
  jr dtIunq

dtIuEnd:
  push hl
  ld a,b         ; text length
  ld (DTLEN),a
  call dtIsNum   ; tag 1, 2 or 3
  call dtPut
  pop hl         ; the delimiter
  jr dtINext

; A quoted item is always text, and one
; left open ends with the line.

dtIquot:
  inc hl         ; past the quote
  ld (DTTEXT),hl
  ld b,0         ; text length

dtIqLp:
  ld a,(hl)      ; next quoted byte
  or a           ; open at line end?
  jr z,dtIqEnd
  inc hl
  cp 34          ; the closing quote?
  jr z,dtIqEnd
  inc b          ; part of the text
  jr dtIqLp

dtIqEnd:
  push hl
  ld a,b         ; text length
  ld (DTLEN),a
  ld a,1         ; text only
  call dtPut
  pop hl

; Only spaces may follow the closing
; quote before the delimiter.

dtIqskp:
  ld a,(hl)      ; next raw byte
  or a           ; the line's end?
  jr z,dtINext
  cp ':'         ; statement end?
  jr z,dtINext
  cp ','         ; next item?
  jr z,dtINext
  cp 32          ; a space?
  jp nz,synErr
  inc hl         ; skip it
  jr dtIqskp

dtINext:
  ld a,(hl)      ; the delimiter
  cp ','         ; another item?
  jr nz,dtIDone
  inc hl         ; past the comma
  jr dtILoop

dtIDone:
  ld de,(DTSIZE)
  ret

; Return A = 2 when the DTLEN bytes at
; DTTEXT are a number, its f32 in
; NlValue, 3 when they are a number too
; large for f32, and else 1. Trailing
; spaces are allowed, and an empty item
; is the number 0. Main registers
; change.

dtIsNum:
  ld hl,(DTTEXT)
  ld a,(DTLEN)   ; text length
  ld b,a
  call dtNum     ; parse a prefix
  or a           ; overflow?
  ld a,3         ; OVERFLOW if read
  ret nz

; Only spaces may be left after it.

dtIsP:
  ld a,b         ; bytes left
  or a           ; all consumed?
  jr z,dtIsInt   ; a number
  ld a,(hl)      ; next byte
  cp 32          ; a trailing space
  ld a,1         ; text alone
  ret nz
  inc hl         ; skip the space
  dec b
  jr dtIsP

; A number is tag 4 when its text is
; digits alone, perhaps after a minus
; sign, and else tag 2. A minus needs a
; digit other than 0, so -0 keeps its
; sign in an f32.

dtIsInt:
  ld hl,(DTTEXT)
  ld a,(DTLEN)
  ld b,a
  or a           ; empty is 0
  jr z,dtIsI4
  ld c,0         ; no minus
  ld a,(hl)
  cp '-'         ; a minus sign?
  jr nz,dtIsIl
  ld c,a         ; one was taken
  inc hl
  dec b
  jr z,dtIsI2    ; a minus alone

dtIsIl:
  ld a,b
  cp 5           ; four digits at most
  jr nc,dtIsI2

dtIsId:
  ld a,(hl)
  cp '0'         ; a digit?
  jr c,dtIsI2
  cp '9'+1
  jr nc,dtIsI2
  sub '0'        ; nonzero clears C
  jr z,dtIsIz
  ld c,0         ; the minus is fine

dtIsIz:
  inc hl
  djnz dtIsId
  ld a,c
  or a           ; a minus on 0?
  jr nz,dtIsI2

dtIsI4:
  ld a,4         ; digits alone
  ret

dtIsI2:
  ld a,2         ; with its f32
  ret

; Parse a number from the B bytes at HL
; into NlValue with F32DEC, taking ASCII
; signs. Return A 0, or 1 after an
; overflow, with HL and B after what was
; read. An overflow comes back through
; nlFov in numlit.asm, which restores
; the SP and IX saved here. Main
; registers change.

dtNum:
  ld (NlSp),sp   ; for nlFov's return
  ld (NlIx),ix
  ld de,NlValue  ; the value
  ld c,0         ; ASCII signs
  call F32DEC
  xor a          ; parsed
  ret

; Count, or in emit mode also emit, one
; item of tag A from DTTEXT and DTLEN:
; the tag, length, text and, for tag 2,
; NlValue. Main registers change.

dtPut:
  ld c,a         ; the tag
  ld a,(DTLEN)
  ld e,a         ; text length
  ld d,0
  inc de
  inc de         ; tag and length
  ld a,c
  cp 2           ; a number too?
  jr nz,dtPsz
  inc de         ; four more
  inc de
  inc de
  inc de         ; its f32

dtPsz:
  ld hl,(DTSIZE)
  add hl,de
  ld (DTSIZE),hl
  ld a,(DTMODE)
  or a           ; measuring?
  ret z
  ld a,c         ; the tag
  rst $08
  ld a,(DTLEN)
  ld b,a         ; B = length
  rst $08        ; the length byte
  ld hl,(DTTEXT)
  ld a,b
  or a           ; empty?
  jr z,dtPNum

dtPText:
  ld a,(hl)      ; text byte
  rst $08
  inc hl         ; next text byte
  djnz dtPText

dtPNum:
  ld a,c
  cp 2           ; a number?
  ret nz
  jp nlVOut      ; emit the f32 bytes

; Compile READ with HL after its token.
; Each variable or element in turn
; takes the next item. INPUT and GET
; join at rdLoop with RDMODE 1 or 2. An
; integer takes the floor of a number.
; Jumps on to the next statement. Main
; registers change.

tryRead:
  call dtUse     ; the DT module
  xor a          ; READ
  ld (RDMODE),a

rdLoop:
  rst $20        ; to the target
  ld (ARSTART),hl
  call nameKs    ; A = the kind
  ld (TARGTYPE),a
  xor a
  ld (DTARR),a   ; a variable
  ld a,(hl)      ; after the name
  cp '('         ; an element?
  jr nz,rdscal
  ld a,1         ; address mode
  ld (DTARR),a   ; an element
  call arParse   ; emits PUSH address
  jr rdItem

rdscal:
  ld a,(TARGTYPE)
  call vCell     ; DE = its cell
  ld (TARGCELL),de

; LD DE,slot 0 and LD A,kind for the
; call: 2 for a string, 0 for a number
; of either kind.

rdItem:
  ld a,(RDMODE)
  cp 1           ; INPUT, not READ/GET
  jr nz,rdValue
  ld a,(TARGTYPE)
  cp 2           ; string target?
  jr z,rdValue
  ld a,1         ; numeric INPUT variant
  ld (MODIN),a
  ld (MODVAL),a  ; and its parser

rdValue:
  push hl        ; the source cursor
  ld a,$11       ; LD DE,slot 0
  rst $08
  call rdSlot    ; DE = slot 0
  rst $10
  ld a,$3E       ; LD A,kind
  rst $08
  ld a,(TARGTYPE)
  cp 2           ; a string?
  jr z,rdKind
  xor a          ; a number

rdKind:
  rst $08
  ld a,(RDMODE)  ; READ, INPUT or GET
  ld de,DT_READ
  or a
  jr z,rdRead
  ld de,IN_ITM   ; CALL IN_ITEM
  dec a          ; INPUT?
  jr z,rdIn
  ld de,IN_KEY   ; CALL IN_GET

rdIn:
  call inCall
  jr rdStore

rdRead:
  call dtCall    ; CALL DT_READ

rdStore:
  ld a,(TARGTYPE)
  cp 1           ; an integer?
  jr z,rdInt
  ld b,4         ; f32 bytes
  or a           ; f32?
  jr z,rdCopy
  ld b,3         ; descriptor bytes

; DE is the target: POP DE for an
; element, whose address was pushed
; before the call, or LD DE,cell.

rdCopy:
  ld a,(DTARR)
  or a           ; an element?
  jr z,rdcscal
  ld a,$D1       ; POP DE
  rst $08
  jr rdClDir

rdcscal:
  ld de,(TARGCELL)
  call ldDew     ; LD DE,cell

; LD HL,slot 0, LD BC,size and LDIR.

rdClDir:
  ld a,$21       ; LD HL,slot 0
  rst $08
  call rdSlot    ; DE = slot 0
  rst $10
  ld a,b         ; B = size
  call lDirA     ; LD BC,size: LDIR
  jr rdNext

; An integer takes the floor of the
; number. F32I16 writes it over slot 0,
; or raises ILLEGAL QUANTITY.

rdInt:
  call selCv     ; the conversions
  ld a,$21       ; LD HL,slot 0
  rst $08
  call rdSlot    ; DE = slot 0
  rst $10
  rst $18        ; LD D,H, LD E,L, CALL
  DB 3,$54,$5D,$CD
  ld de,I6_TOI
  call i16Word   ; its address
  ld a,$2A       ; LD HL,(slot 0)
  rst $08
  call rdSlot    ; DE = slot 0
  rst $10
  ld a,(DTARR)
  or a           ; an element?
  jr nz,rdiElem
  ld a,$22       ; LD (cell),HL
  ld de,(TARGCELL)
  call emitW
  jr rdNext

; POP DE, the element, then EX DE,HL,
; LD (HL),E, INC HL and LD (HL),D.

rdiElem:
  rst $18
  DB 5,$D1,$EB,$73,$23,$72

; An element's subscript may have used
; the slots, which RST 5 then frees.

rdNext:
  ld a,(DTARR)
  or a           ; an element?
  call nz,xpEmpty   ; RST 5
  pop hl         ; the source cursor
  rst $20
  cp ','         ; another target?
  jr nz,rdEnd
  inc hl         ; past the comma
  jp rdLoop

; INPUT ends with CALL IN_END. Its exit,
; the address after that call, is where
; a blank first line leaves to, and is
; recorded under its key.

rdEnd:
  ld a,(RDMODE)
  cp 1           ; INPUT?
  jp nz,nextStmt
  ld de,IN_FIN   ; CALL IN_END
  call inCall
  push hl        ; popNxt takes it back
  call inKey
  jp fnSetNx     ; end, next statement

; Return DE at slot 0's value, past its
; tag. Only DE changes.

rdSlot:
  ld de,(NOUTEVL)
  inc de         ; after its tag
  ret

; Compile RESTORE with HL after its
; token: the next READ takes the first
; item. Jumps on to the next statement.
; Main registers change.

tryRest:
  call dtUse
  ld de,DT_REST  ; CALL DT_REST
  call dtCall
  jp nextStmt

; Select the DT module, and with
; slotUse the slot arena and the
; transfer module that raises errors.
; HL survives, A changes.

dtUse:
  ld a,1
  ld (MODDATA),a

slotUse:
  push hl
  call setGo     ; transfer selected
  ld a,4         ; the slot arena
  call xpSelect
  pop hl
  ret

; Emit a CALL to the DT module's entry
; at offset DE. HL survives, A and DE
; change.

dtCall:
  push hl
  ld hl,(NOUTDT)
  call callRel   ; relocated entry
  pop hl
  ret

; Compile INPUT ["prompt";] targets with
; HL after its token. The statement
; takes a key, as an IF with an ELSE
; does, under which pass 1 records its
; exit for pass 2. The prompt's bytes
; are jumped over. A prompt without its
; semicolon is SYNTAX. Then the targets
; are compiled as READ's. Main registers
; change.

tryInput:
  call inUse
  ld a,1         ; INPUT
  ld (RDMODE),a
  ld de,(INSTMT)
  inc de         ; a new key
  ld (INSTMT),de
  ld (INNUM),de  ; this INPUT's
  rst $20
  cp 34          ; a prompt?
  jr nz,inNoPr
  call qLit      ; its bytes
  rst $20
  cp ';'         ; required after it
  jp nz,synErr
  inc hl
  push hl        ; the source cursor
  call litJp     ; JP over the bytes
  ld de,(STRADDR)
  rst $28        ; LD HL,prompt
  ld a,$06       ; LD B,length
  rst $08
  ld a,(LITLEN)
  rst $08        ; prompt length
  pop hl         ; the source cursor
  jr inBegin

; With B 0, IN_START prints no prompt
; and does not read HL.

inNoPr:
  ld a,$06       ; LD B,0
  rst $08
  xor a
  rst $08

; LD DE,exit, recorded in pass 1 and
; zero until then, and CALL IN_START.

inBegin:
  ld a,$11       ; LD DE,exit
  rst $08
  call inKey     ; this INPUT's row
  call fnEnd     ; DE = the exit
  rst $10
  ld de,IN_BEG   ; CALL IN_START
  call inCall
  jp rdLoop

; Compile GET targets with HL after its
; token, as READ's, each taking the next
; key or none. Main registers change.

tryGet:
  call inUse
  ld a,2         ; GET
  ld (RDMODE),a
  jp rdLoop

; Select the INPUT module and what it
; uses: the slot arena, transfer, the
; string module for its ST_MAKE. The
; numeric target in rdLoop alone adds
; VAL's parser. HL survives, A changes.

inUse:
  call slotUse   ; slots and transfer
  ld a,1
  ld (MODSTR),a  ; strings are made
  ld a,(MODIN)
  or a           ; keep a numeric choice
  ret nz
  ld a,2         ; strings first
  ld (MODIN),a
  ret

; Emit a CALL to the INPUT module's
; entry at offset DE. HL survives, A
; and DE change.

inCall:
  push hl
  ld hl,(NOUTIN)
  call callRel   ; relocated entry
  pop hl
  ret

; Make this INPUT's key the one fnEnd
; and fnSetEnd use. HL survives, A and
; DE change.

inKey:
  ld de,(INNUM)

; Make statement key DE the one fnEnd
; and fnSetEnd use. HL survives, A
; changes.

sKey:
  ld (FNKEY),de
  ld a,5         ; statement namespace
  ld (FNKEYNS),a
  ret
