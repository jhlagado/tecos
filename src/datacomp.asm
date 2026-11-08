; DATA, READ and RESTORE. A DATA
; statement becomes a block in the code
; that the code jumps over, linked to
; the block before it; the run-time DT
; module walks the blocks in source
; order. Items that read as numbers are
; converted while compiling, so READ
; needs no run-time number parser.

; DATA with HL after its token. The raw
; items run to a colon outside quotes
; or the line's end. Main registers
; change.

TRYDATA:
  ld (DTSRC),hl  ; the raw items
  xor a          ; measure only
  call DTITEMS   ; DE = item bytes
  ld hl,(POS)    ; after the JP
  add hl,de
  ld de,8        ; JP, header, end tag
  add hl,de      ; after the block
  ex de,hl       ; DE = jump target
  ld a,$C3       ; JP after the block
  call EMIT
  call WORDOUT
  ld de,(LASTDT)
  ld hl,(POS)    ; block start
  ld (LASTDT),hl
  call WORDOUT   ; link to the last
  ld de,(NUMBER)
  call WORDOUT   ; the DATA line
  ld hl,(DTSRC)  ; the items again
  ld a,1         ; emit
  call DTITEMS   ; emit them
  xor a          ; end tag
  call EMIT
  jp NEXTSTMT

; Walk the items from DTSRC. A is 0 to
; measure, returning DE as their bytes,
; or 1 to emit them. Return HL at the
; statement's end. Main registers
; change.

DTITEMS:
  ld (DTMODE),a  ; 0 measure
  ld hl,0        ; no bytes yet
  ld (DTSIZE),hl
  ld hl,(DTSRC)

DTILOOP:
  call SPACES    ; leading spaces go
  ld (DTTEXT),hl
  cp 34          ; quoted?
  jr z,DTIQUOT

; Unquoted text runs to a comma, colon
; or the line's end, spaces and all.

  ld b,0         ; its length

DTIUNQ:
  ld a,(hl)      ; next raw byte
  or a           ; line end
  jr z,DTIUEND
  cp ':'         ; statement end
  jr z,DTIUEND
  cp ','         ; next item
  jr z,DTIUEND
  inc hl         ; part of the item
  inc b          ; its length
  jr DTIUNQ

DTIUEND:
  push hl
  ld a,b         ; text length
  ld (DTLEN),a
  call DTISNUM   ; tag 1 or 2
  call DTPUT
  pop hl         ; the delimiter
  jr DTINEXT

DTIQUOT:
  inc hl         ; past the quote
  ld (DTTEXT),hl
  ld b,0         ; text length

DTIQLP:
  ld a,(hl)      ; next quoted byte
  or a           ; open at line end
  jr z,DTIQEND
  inc hl
  cp 34          ; closing quote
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
; quote before the comma; anything else
; is SYNTAX.

DTIQSKP:
  ld a,(hl)      ; next raw byte
  or a           ; line end
  jr z,DTINEXT
  cp ':'         ; statement end
  jr z,DTINEXT
  cp ','         ; next item
  jr z,DTINEXT
  cp 32          ; a space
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
; spaces are allowed. Main registers
; change.

DTISNUM:
  ld hl,(DTTEXT)
  ld a,(DTLEN)   ; text length
  ld b,a
  call DTNUM     ; parse a prefix
  or a           ; overflow?
  ld a,3         ; OVERFLOW if read
  ret nz

DTISP:
  ld a,b         ; bytes left
  or a           ; all consumed?
  ld a,2         ; a number
  ret z
  ld a,(hl)      ; next byte
  cp 32          ; a trailing space
  ld a,1         ; text alone
  ret nz
  inc hl         ; skip the space
  dec b
  jr DTISP

; F32DEC on HL/B with ASCII signs, as
; NLPARSE uses it: A is 1 after an
; overflow, else 0 with HL/B its tail.

DTNUM:
  ld (NLSP),sp   ; overflow returns
  ld (NLIX),ix   ; index register
  ld de,NLVALUE  ; the value
  ld c,0         ; ASCII signs
  call F32DEC
  xor a          ; parsed
  ret

; Count, or emit, one item of tag A:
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
  ld a,(DTMODE)  ; 0 measure
  or a           ; measuring?
  ret z
  ld a,c         ; the tag
  call EMIT      ; tag
  ld a,(DTLEN)
  ld b,a         ; B = length
  call EMIT      ; length
  ld hl,(DTTEXT)
  ld a,b
  or a           ; empty?
  jr z,DTPNUM

DTPTEXT:
  ld a,(hl)      ; text byte
  call EMIT
  inc hl         ; next text byte
  djnz DTPTEXT

DTPNUM:
  ld a,c
  cp 2           ; a number?
  ret nz
  ld hl,NLVALUE  ; the f32 bytes
  ld b,4         ; its f32

DTPVAL:
  ld a,(hl)      ; value byte
  call EMIT
  inc hl         ; next value byte
  djnz DTPVAL
  ret

; READ with HL after its token: each
; variable or element in turn takes
; the next item. Main registers change.

TRYREAD:
  call DTUSE     ; the DT module
  xor a          ; READ
  ld (RDMODE),a

RDLOOP:
  call SPACES    ; to the target
  ld (ARSTART),hl
  call NAMEKEY   ; the target
  jp c,SYNERR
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
  call VCELL     ; its cell
  ld (TARGCELL),de

RDITEM:
  push hl        ; source cursor
  ld a,$11       ; LD DE,slot 0
  call EMIT
  call RDSLOT    ; DE = slot 0
  call WORDOUT
  ld a,$3E       ; LD A,kind
  call EMIT
  ld a,(TARGTYPE)
  cp 2           ; a string?
  jr z,RDKIND    ; 2: a string
  xor a          ; a number

RDKIND:
  call EMIT
  ld a,(RDMODE)  ; READ, INPUT or GET
  ld de,DT_READ
  or a
  jr z,RDREAD
  ld de,IN_ITM
  dec a          ; INPUT?
  jr z,RDIN
  ld de,IN_KEY   ; GET

RDIN:
  call INCALL
  ld a,(RDMODE)
  dec a          ; INPUT?
  call z,INSKIPST
  jr RDSTORE

RDREAD:
  call DTCALL

RDSTORE:
  ld a,(TARGTYPE)
  cp 1           ; an integer?
  jr z,RDINT
  ld b,4         ; f32 bytes
  or a           ; f32?
  jr z,RDCOPY
  ld b,3         ; descriptor bytes

RDCOPY:
  ld a,(DTARR)   ; target form
  or a           ; an element?
  jr z,RDCSCAL
  ld a,$D1       ; POP DE: element
  call EMIT
  jr RDCLDIR

RDCSCAL:
  ld a,$11       ; LD DE,cell
  call EMIT
  ld de,(TARGCELL)
  call WORDOUT

RDCLDIR:
  ld a,$21       ; LD HL,slot 0
  call EMIT
  call RDSLOT    ; DE = slot 0
  call WORDOUT
  ld a,$01       ; LD BC,size
  call EMIT
  ld a,b         ; B = size
  call EMIT
  xor a          ; high byte
  call EMIT
  ld a,$ED       ; LDIR
  call EMIT
  ld a,$B0       ; LDIR second byte
  call EMIT
  jr RDNEXT

; An integer takes F32I16 in place.

RDINT:
  ld a,64+8      ; conversions
  call XPSELECT
  ld a,$21       ; LD HL,slot 0
  call EMIT
  call RDSLOT    ; DE = slot 0
  call WORDOUT
  ld a,$54       ; LD D,H
  call EMIT
  ld a,$5D       ; LD E,L
  call EMIT
  ld a,$CD       ; CALL F32I16
  call EMIT
  ld hl,(NOUTI16)
  ld de,I6_TOI   ; its offset
  add hl,de      ; conversion entry
  ex de,hl       ; DE = the entry
  call WORDOUT
  ld a,$2A       ; LD HL,(slot 0)
  call EMIT
  call RDSLOT    ; DE = slot 0
  call WORDOUT
  ld a,(DTARR)   ; target form
  or a           ; an element?
  jr nz,RDIELEM
  ld a,$22       ; LD (cell),HL
  call EMIT
  ld de,(TARGCELL)
  call WORDOUT
  jr RDNEXT

RDIELEM:
  ld a,$D1       ; POP DE: element
  call EMIT
  ld a,$EB       ; EX DE,HL
  call EMIT
  ld a,$73       ; LD (HL),E
  call EMIT
  ld a,$23       ; INC HL
  call EMIT
  ld a,$72       ; LD (HL),D
  call EMIT

RDNEXT:
  pop hl
  call SPACES
  cp ','         ; another target?
  jr nz,RDEND
  inc hl
  jp RDLOOP

RDEND:
  ld a,(RDMODE)
  cp 1           ; INPUT ends here
  jp nz,NEXTSTMT
  ld de,IN_FIN
  call INCALL
  jp NEXTSTMT

; Return DE at slot 0's payload.

RDSLOT:
  ld de,(NOUTEVL)
  inc de         ; after its tag
  ret

; RESTORE with HL after its token.

TRYREST:
  call DTUSE
  ld de,DT_REST
  call DTCALL
  jp NEXTSTMT

; Select the DT module and the slot
; arena. HL survives.

DTUSE:
  ld a,1
  ld (MODDATA),a

; Select the slot arena and transfer.

SLOTUSE:
  push hl
  ld a,1
  ld (MODGO),a   ; errors use transfer
  ld a,4         ; the slot arena
  call XPSELECT
  pop hl
  ret

; Emit CALL to the DT module's entry at
; offset DE. HL survives.

DTCALL:
  push hl
  ld a,$CD       ; CALL the entry
  call EMIT
  ld hl,(NOUTDT)
  add hl,de      ; relocated entry
  ex de,hl
  call WORDOUT
  pop hl
  ret

; INPUT ["prompt";] targets with HL
; after its token. The prompt's bytes
; are jumped over. Main registers
; change.

TRYINPUT:
  call INUSE
  ld a,1         ; INPUT
  ld (RDMODE),a
  call SPACES
  cp 34          ; a prompt?
  jr nz,INNOPR
  call QLIT      ; its bytes
  call SPACES
  cp ';'         ; required after it
  jp nz,SYNERR
  inc hl
  push hl        ; source cursor
  ld a,$C3       ; JP over the bytes
  call EMIT
  ld hl,(POS)
  inc hl
  inc hl         ; after this word
  ld (STRADDR),hl
  ld a,(LITLEN)
  ld e,a
  ld d,0
  add hl,de      ; after the bytes
  ex de,hl
  call WORDOUT
  ld a,(LITLEN)
  or a           ; empty?
  jr z,INPRLD
  ld b,a
  ld hl,(LITPTR)

INPRB:
  ld a,(hl)      ; prompt byte
  call EMIT
  inc hl
  djnz INPRB

INPRLD:
  ld a,$21       ; LD HL,prompt
  call EMIT
  ld de,(STRADDR)
  call WORDOUT
  ld a,$06       ; LD B,length
  call EMIT
  ld a,(LITLEN)
  call EMIT      ; prompt length
  pop hl
  jr INBEGIN     ; source cursor

INNOPR:
  ld a,$06       ; LD B,0: no prompt
  call EMIT
  xor a
  call EMIT      ; high byte

INBEGIN:
  ld de,IN_BEG
  call INCALL
  jp RDLOOP

; GET targets with HL after its token.

TRYGET:
  call INUSE
  ld a,2         ; GET
  ld (RDMODE),a
  jp RDLOOP

; Select the INPUT module and what it
; uses. HL survives.

INUSE:
  call SLOTUSE   ; slots and transfer
  ld a,1
  ld (MODIN),a
  ld (MODSTR),a  ; strings are made
  ld (MODVAL),a  ; numbers are parsed
  ret

; Emit CALL to the INPUT module's entry
; at offset DE. HL survives.

INCALL:
  push hl
  ld a,$CD       ; CALL the entry
  call EMIT
  ld hl,(NOUTIN)
  add hl,de      ; relocated entry
  ex de,hl
  call WORDOUT
  pop hl
  ret

; After IN_ITEM, emit the jump that
; skips the store below when a blank
; line has abandoned the INPUT, given by
; carry. An element's address is popped
; first. The store's length follows the
; target: 11 or 14 bytes for an f32 or
; string and an integer variable, 9 or
; 16 for elements. HL survives.

INSKIPST:
  push hl
  ld a,(TARGTYPE)
  cp 1           ; an integer?
  ld b,11        ; variable store
  ld c,9         ; element store
  jr nz,INSKSZ
  ld b,14        ; integer variable
  ld c,16        ; integer element

INSKSZ:
  ld a,(DTARR)
  or a           ; an element?
  jr nz,INSKEL
  ld a,$38       ; JR C,past the store
  call EMIT
  ld a,b         ; its length
  call EMIT
  pop hl
  ret

INSKEL:
  ld a,$30       ; JR NC,the store
  call EMIT
  ld a,3         ; over POP and JR
  call EMIT
  ld a,$D1       ; POP DE: discard
  call EMIT
  ld a,$18       ; JR past the store
  call EMIT
  ld a,c         ; its length
  call EMIT
  pop hl
  ret
