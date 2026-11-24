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

TRYDATA:
  ld (DTSRC),hl  ; the raw items
  xor a          ; measure only
  call DTITEMS   ; DE = item bytes
  ld hl,(POS)    ; at the JP
  add hl,de

; The JP's 3 bytes, the link and line
; words and the end tag.

  ld de,8
  add hl,de      ; after the block
  ex de,hl       ; DE = jump target
  ld a,$C3       ; JP after the block
  call EMITW
  ld de,(LASTDT)
  ld hl,(POS)    ; the block's start
  ld (LASTDT),hl
  rst $10        ; the previous block
  ld de,(NUMBER)
  rst $10        ; the DATA line
  ld hl,(DTSRC)  ; the items again
  ld a,1         ; emit
  call DTITEMS
  xor a          ; the end tag
  rst $08
  jp NEXTSTMT

; Walk the items from DTSRC. A is 0 to
; measure, returning DE as the bytes
; they take, or 1 to emit them. Return
; HL at the statement's end. Main
; registers change.

DTITEMS:
  ld (DTMODE),a  ; 0 measure
  ld hl,0        ; no bytes yet
  ld (DTSIZE),hl
  ld hl,(DTSRC)

DTILOOP:
  rst $20        ; leading spaces go
  ld (DTTEXT),hl
  cp 34          ; quoted?
  jr z,DTIQUOT

; Unquoted text runs to a comma, colon
; or the line's end, trailing spaces
; and all.

  ld b,0         ; its length

DTIUNQ:
  ld a,(hl)      ; next raw byte
  or a           ; the line's end?
  jr z,DTIUEND
  cp ':'         ; statement end?
  jr z,DTIUEND
  cp ','         ; next item?
  jr z,DTIUEND
  inc hl         ; part of the item
  inc b          ; its length
  jr DTIUNQ

DTIUEND:
  push hl
  ld a,b         ; text length
  ld (DTLEN),a
  call DTISNUM   ; tag 1, 2 or 3
  call DTPUT
  pop hl         ; the delimiter
  jr DTINEXT

; A quoted item is always text, and one
; left open ends with the line.

DTIQUOT:
  inc hl         ; past the quote
  ld (DTTEXT),hl
  ld b,0         ; text length

DTIQLP:
  ld a,(hl)      ; next quoted byte
  or a           ; open at line end?
  jr z,DTIQEND
  inc hl
  cp 34          ; the closing quote?
  jr z,DTIQEND
  inc b          ; part of the text
  jr DTIQLP

DTIQEND:
  push hl
  ld a,b         ; text length
  ld (DTLEN),a
  ld a,1         ; text only
  call DTPUT
  pop hl

; Only spaces may follow the closing
; quote before the delimiter.

DTIQSKP:
  ld a,(hl)      ; next raw byte
  or a           ; the line's end?
  jr z,DTINEXT
  cp ':'         ; statement end?
  jr z,DTINEXT
  cp ','         ; next item?
  jr z,DTINEXT
  cp 32          ; a space?
  jp nz,SYNERR
  inc hl         ; skip it
  jr DTIQSKP

DTINEXT:
  ld a,(hl)      ; the delimiter
  cp ','         ; another item?
  jr nz,DTIDONE
  inc hl         ; past the comma
  jr DTILOOP

DTIDONE:
  ld de,(DTSIZE)
  ret

; Return A = 2 when the DTLEN bytes at
; DTTEXT are a number, its f32 in
; NLVALUE, 3 when they are a number too
; large for f32, and else 1. Trailing
; spaces are allowed, and an empty item
; is the number 0. Main registers
; change.

DTISNUM:
  ld hl,(DTTEXT)
  ld a,(DTLEN)   ; text length
  ld b,a
  call DTNUM     ; parse a prefix
  or a           ; overflow?
  ld a,3         ; OVERFLOW if read
  ret nz

; Only spaces may be left after it.

DTISP:
  ld a,b         ; bytes left
  or a           ; all consumed?
  jr z,DTISINT   ; a number
  ld a,(hl)      ; next byte
  cp 32          ; a trailing space
  ld a,1         ; text alone
  ret nz
  inc hl         ; skip the space
  dec b
  jr DTISP

; A number is tag 4 when its text is
; digits alone, perhaps after a minus
; sign, and else tag 2. A minus needs a
; digit other than 0, so -0 keeps its
; sign in an f32.

DTISINT:
  ld hl,(DTTEXT)
  ld a,(DTLEN)
  ld b,a
  or a           ; empty is 0
  jr z,DTISI4
  ld c,0         ; no minus
  ld a,(hl)
  cp '-'         ; a minus sign?
  jr nz,DTISIL
  ld c,a         ; one was taken
  inc hl
  dec b
  jr z,DTISI2    ; a minus alone

DTISIL:
  ld a,b
  cp 5           ; four digits at most
  jr nc,DTISI2

DTISID:
  ld a,(hl)
  cp '0'         ; a digit?
  jr c,DTISI2
  cp '9'+1
  jr nc,DTISI2
  sub '0'        ; nonzero clears C
  jr z,DTISIZ
  ld c,0         ; the minus is fine

DTISIZ:
  inc hl
  djnz DTISID
  ld a,c
  or a           ; a minus on 0?
  jr nz,DTISI2

DTISI4:
  ld a,4         ; digits alone
  ret

DTISI2:
  ld a,2         ; with its f32
  ret

; Parse a number from the B bytes at HL
; into NLVALUE with F32DEC, taking ASCII
; signs. Return A 0, or 1 after an
; overflow, with HL and B after what was
; read. An overflow comes back through
; NLFOV in numlit.asm, which restores
; the SP and IX saved here. Main
; registers change.

DTNUM:
  ld (NLSP),sp   ; for NLFOV's return
  ld (NLIX),ix
  ld de,NLVALUE  ; the value
  ld c,0         ; ASCII signs
  call F32DEC
  xor a          ; parsed
  ret

; Count, or in emit mode also emit, one
; item of tag A from DTTEXT and DTLEN:
; the tag, length, text and, for tag 2,
; NLVALUE. Main registers change.

DTPUT:
  ld c,a         ; the tag
  ld a,(DTLEN)
  ld e,a         ; text length
  ld d,0
  inc de
  inc de         ; tag and length
  ld a,c
  cp 2           ; a number too?
  jr nz,DTPSZ
  inc de         ; four more
  inc de
  inc de
  inc de         ; its f32

DTPSZ:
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
  jr z,DTPNUM

DTPTEXT:
  ld a,(hl)      ; text byte
  rst $08
  inc hl         ; next text byte
  djnz DTPTEXT

DTPNUM:
  ld a,c
  cp 2           ; a number?
  ret nz
  jp NLVOUT      ; emit the f32 bytes

; Compile READ with HL after its token.
; Each variable or element in turn
; takes the next item. INPUT and GET
; join at RDLOOP with RDMODE 1 or 2. An
; integer takes the floor of a number.
; Jumps on to the next statement. Main
; registers change.

TRYREAD:
  call DTUSE     ; the DT module
  xor a          ; READ
  ld (RDMODE),a

RDLOOP:
  rst $20        ; to the target
  ld (ARSTART),hl
  call NAMEKS    ; A = the kind
  ld (TARGTYPE),a
  xor a
  ld (DTARR),a   ; a variable
  ld a,(hl)      ; after the name
  cp '('         ; an element?
  jr nz,RDSCAL
  ld a,1         ; address mode
  ld (DTARR),a   ; an element
  call ARPARSE   ; emits PUSH address
  jr RDITEM

RDSCAL:
  ld a,(TARGTYPE)
  call VCELL     ; DE = its cell
  ld (TARGCELL),de

; LD DE,slot 0 and LD A,kind for the
; call: 2 for a string, 0 for a number
; of either kind.

RDITEM:
  ld a,(RDMODE)
  cp 1           ; INPUT, not READ/GET
  jr nz,RDVALUE
  ld a,(TARGTYPE)
  cp 2           ; string target?
  jr z,RDVALUE
  ld a,1         ; numeric INPUT variant
  ld (MODIN),a
  ld (MODVAL),a  ; and its parser

RDVALUE:
  push hl        ; the source cursor
  ld a,$11       ; LD DE,slot 0
  rst $08
  call RDSLOT    ; DE = slot 0
  rst $10
  ld a,$3E       ; LD A,kind
  rst $08
  ld a,(TARGTYPE)
  cp 2           ; a string?
  jr z,RDKIND
  xor a          ; a number

RDKIND:
  rst $08
  ld a,(RDMODE)  ; READ, INPUT or GET
  ld de,DT_READ
  or a
  jr z,RDREAD
  ld de,IN_ITM   ; CALL IN_ITEM
  dec a          ; INPUT?
  jr z,RDIN
  ld de,IN_KEY   ; CALL IN_GET

RDIN:
  call INCALL
  jr RDSTORE

RDREAD:
  call DTCALL    ; CALL DT_READ

RDSTORE:
  ld a,(TARGTYPE)
  cp 1           ; an integer?
  jr z,RDINT
  ld b,4         ; f32 bytes
  or a           ; f32?
  jr z,RDCOPY
  ld b,3         ; descriptor bytes

; DE is the target: POP DE for an
; element, whose address was pushed
; before the call, or LD DE,cell.

RDCOPY:
  ld a,(DTARR)
  or a           ; an element?
  jr z,RDCSCAL
  ld a,$D1       ; POP DE
  rst $08
  jr RDCLDIR

RDCSCAL:
  ld de,(TARGCELL)
  call LDDEW     ; LD DE,cell

; LD HL,slot 0, LD BC,size and LDIR.

RDCLDIR:
  ld a,$21       ; LD HL,slot 0
  rst $08
  call RDSLOT    ; DE = slot 0
  rst $10
  ld a,b         ; B = size
  call LDIRA     ; LD BC,size: LDIR
  jr RDNEXT

; An integer takes the floor of the
; number. F32I16 writes it over slot 0,
; or raises ILLEGAL QUANTITY.

RDINT:
  call SELCV     ; the conversions
  ld a,$21       ; LD HL,slot 0
  rst $08
  call RDSLOT    ; DE = slot 0
  rst $10
  rst $18        ; LD D,H, LD E,L, CALL
  DB 3,$54,$5D,$CD
  ld de,I6_TOI
  call I16WORD   ; its address
  ld a,$2A       ; LD HL,(slot 0)
  rst $08
  call RDSLOT    ; DE = slot 0
  rst $10
  ld a,(DTARR)
  or a           ; an element?
  jr nz,RDIELEM
  ld a,$22       ; LD (cell),HL
  ld de,(TARGCELL)
  call EMITW
  jr RDNEXT

; POP DE, the element, then EX DE,HL,
; LD (HL),E, INC HL and LD (HL),D.

RDIELEM:
  rst $18
  DB 5,$D1,$EB,$73,$23,$72

RDNEXT:
  pop hl         ; the source cursor
  rst $20
  cp ','         ; another target?
  jr nz,RDEND
  inc hl         ; past the comma
  jp RDLOOP

; INPUT ends with CALL IN_END. Its exit,
; the address after that call, is where
; a blank first line leaves to, and is
; recorded under its key.

RDEND:
  ld a,(RDMODE)
  cp 1           ; INPUT?
  jp nz,NEXTSTMT
  ld de,IN_FIN   ; CALL IN_END
  call INCALL
  push hl        ; POPNXT takes it back
  call INKEY
  jp FNSETNX     ; end, next statement

; Return DE at slot 0's value, past its
; tag. Only DE changes.

RDSLOT:
  ld de,(NOUTEVL)
  inc de         ; after its tag
  ret

; Compile RESTORE with HL after its
; token: the next READ takes the first
; item. Jumps on to the next statement.
; Main registers change.

TRYREST:
  call DTUSE
  ld de,DT_REST  ; CALL DT_REST
  call DTCALL
  jp NEXTSTMT

; Select the DT module, and with
; SLOTUSE the slot arena and the
; transfer module that raises errors.
; HL survives, A changes.

DTUSE:
  ld a,1
  ld (MODDATA),a

SLOTUSE:
  push hl
  call SETGO     ; transfer selected
  ld a,4         ; the slot arena
  call XPSELECT
  pop hl
  ret

; Emit a CALL to the DT module's entry
; at offset DE. HL survives, A and DE
; change.

DTCALL:
  push hl
  ld hl,(NOUTDT)
  call CALLREL   ; relocated entry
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

TRYINPUT:
  call INUSE
  ld a,1         ; INPUT
  ld (RDMODE),a
  ld de,(INSTMT)
  inc de         ; a new key
  ld (INSTMT),de
  ld (INNUM),de  ; this INPUT's
  rst $20
  cp 34          ; a prompt?
  jr nz,INNOPR
  call QLIT      ; its bytes
  rst $20
  cp ';'         ; required after it
  jp nz,SYNERR
  inc hl
  push hl        ; the source cursor
  call LITJP     ; JP over the bytes
  ld de,(STRADDR)
  rst $28        ; LD HL,prompt
  ld a,$06       ; LD B,length
  rst $08
  ld a,(LITLEN)
  rst $08        ; prompt length
  pop hl         ; the source cursor
  jr INBEGIN

; With B 0, IN_START prints no prompt
; and does not read HL.

INNOPR:
  ld a,$06       ; LD B,0
  rst $08
  xor a
  rst $08

; LD DE,exit, recorded in pass 1 and
; zero until then, and CALL IN_START.

INBEGIN:
  ld a,$11       ; LD DE,exit
  rst $08
  call INKEY     ; this INPUT's row
  call FNEND     ; DE = the exit
  rst $10
  ld de,IN_BEG   ; CALL IN_START
  call INCALL
  jp RDLOOP

; Compile GET targets with HL after its
; token, as READ's, each taking the next
; key or none. Main registers change.

TRYGET:
  call INUSE
  ld a,2         ; GET
  ld (RDMODE),a
  jp RDLOOP

; Select the INPUT module and what it
; uses: the slot arena, transfer, the
; string module for its ST_MAKE. The
; numeric target in RDLOOP alone adds
; VAL's parser. HL survives, A changes.

INUSE:
  call SLOTUSE   ; slots and transfer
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

INCALL:
  push hl
  ld hl,(NOUTIN)
  call CALLREL   ; relocated entry
  pop hl
  ret

; Make this INPUT's key the one FNEND
; and FNSETEND use. HL survives, A and
; DE change.

INKEY:
  ld de,(INNUM)

; Make statement key DE the one FNEND
; and FNSETEND use. HL survives, A
; changes.

SKEY:
  ld (FNKEY),de
  ld a,5         ; statement namespace
  ld (FNKEYNS),a
  ret
