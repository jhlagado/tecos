; DEF CALL, CALL and REG, as BAZA's
; code runs them. A call name's cell,
; in its own name space, holds a JP to
; the routine once its DEF CALL has
; run, and CALL calls the cell. A cell
; with no JP is UNDEF'D FUNCTION. The
; tokenizer writes each register named
; in a CALL as 09h and its number.

; DEF CALL name = form, HL at CALL after
; DEF's 18 bytes. The form is ROM n,
; a service 0 to 255, by a stub in
; those bytes; "NAME",version,entry,
; that entry of the service NAME found
; by TNFIND, ROM service 13; or an
; expression, an address. Context byte
; 19 marks that DEF CALL has run, so a
; fatal error gives back the display.

XDCALL:
  inc hl         ; past CALL
  call CLNAME    ; CLCELL = its cell
  ld a,(hl)      ; what follows
  cp $B2         ; =
  jp nz,SYNERR
  inc hl
  ld a,(hl)
  cp $DA         ; ROM?
  jr z,XDROM     ; yes
  cp BZSTR       ; a service's name?
  jr z,XDSVC     ; yes

; An address.

  rst $08        ; DE = the value
  rst $10        ; a number
  push hl        ; the source
  call CHKADR    ; HL = the address
  push hl
  rst $20        ; its slot freed
  pop hl         ; the address
  jr XDSET

; ROM n: LD C,n and JP C008h in DEF's
; bytes.

XDROM:
  inc hl         ; past ROM
  call CLNUM     ; A = n, 0 to 255
  push hl
  ld hl,(FNTPL)  ; the stub's place
  push hl
  ld (hl),$0E    ; LD C,n
  inc hl         ; then n
  ld (hl),a
  inc hl
  ld (hl),$C3    ; JP C008h
  inc hl         ; its address
  ld (hl),$08
  inc hl
  ld (hl),$C0
  pop hl         ; the stub

; HL is the routine: the cell's JP.

XDSET:
  ld de,(CLCELL)
  ld a,$C3       ; JP
  ld (de),a      ; in the cell
  ld (RT_COL+1),a
  inc de
  ld a,l         ; its low byte
  ld (de),a      ; the routine
  inc de
  ld a,h         ; and high
  ld (de),a
  pop hl         ; the source
  rst $28        ; nothing may follow

; "NAME",version,entry: the name padded
; to eight with spaces in DEF's bytes.

XDSVC:
  inc hl
  ld a,(hl)      ; its length
  dec a          ; 1 to 8
  cp 8           ; no more than
  jp nc,SYNERR
  inc a
  ld c,a         ; C = the length
  ld b,0
  inc hl
  push bc        ; the length
  ld de,(FNTPL)  ; the name's place
  push de
  ld a,' '       ; a space
  ld b,8

XDPAD:
  ld (de),a      ; spaces first
  inc de         ; the next
  djnz XDPAD
  pop de         ; the name's place
  pop bc         ; its length
  ldir           ; then the name
  call COMMA
  call CLNUM     ; A = the version
  push af
  call COMMA
  call CLNUM     ; A = the entry
  cp 128         ; 0 to 127
  jp nc,SYNERR
  ld (CLENT),a   ; kept
  pop af         ; the version
  push hl        ; the source
  ld b,a         ; the version
  ld de,(FNTPL)  ; the name
  ld c,13        ; TNFIND
  call $C008     ; the ROM's entry
  jp c,CLUNDEF   ; none found
  ld a,(CLENT)   ; the entry
  add a,a        ; two bytes each
  ld e,a
  ld d,0
  add hl,de      ; its entry's word
  ld e,(hl)      ; its address
  inc hl
  ld d,(hl)
  ex de,hl       ; HL = the routine
  jr XDSET

; CALL name, register = value, and so
; on. A byte register takes a checked
; byte and a word register a word, as
; F32ADR makes it, or the address of a
; string's bytes, S$, or of an array's
; first element, T(), taken last, after
; every value, so nothing moves it.

XCALL:
  call CLNAME    ; CLCELL = its cell
  xor a          ; none
  ld (CLNADR),a  ; no addresses yet

XCLOOP:
  ld a,(hl)      ; the next
  or a           ; the line's end?
  jr z,XCDO
  cp ':'         ; the statement's?
  jr z,XCDO      ; yes
  cp $CC         ; ELSE?
  jr z,XCDO      ; yes
  call COMMA     ; then an argument
  ld a,(hl)      ; its token
  cp 9           ; a register
  jp nz,SYNERR
  inc hl         ; past it
  ld a,(hl)      ; its number
  inc hl
  push hl
  ld l,a         ; HL = the number
  ld h,0
  ld d,h         ; DE = it too
  ld e,l
  add hl,hl      ; two bytes each
  add hl,de      ; three
  ld de,CLRTAB
  add hl,de      ; its entry
  ld a,(hl)      ; the entry's place
  ld (CLROFF),a  ; its place
  inc hl
  ld a,(hl)      ; its kind
  ld (CLRKND),a  ; byte or word
  pop hl         ; the source
  ld a,(hl)
  cp $B2         ; =
  jp nz,SYNERR
  inc hl         ; past =
  ld a,(CLRKND)
  or a           ; a word?
  jr z,XCBYTE
  call CLADDR    ; an address form?
  jr z,XCLOOP

; A word: the value floored as F32ADR
; does it.

  rst $08        ; DE = the value
  rst $10        ; a number
  push hl        ; the source
  ld h,d
  ld l,e         ; in place
  call CLARGW    ; DE = the word's
  call F32ADR    ; the word made
  rst $20        ; its slot freed
  pop hl
  jr XCLOOP

XCBYTE:
  call BYTEARG   ; A = the byte
  push af        ; the byte
  call CLARGW    ; DE = the byte's
  pop af
  ld (de),a      ; stored
  jr XCLOOP

; The call: the cell checked, the
; addresses taken, the registers
; loaded, the routine called and what
; it returns kept for REG.

XCDO:
  ld (CLSRC),hl  ; kept
  ld hl,(CLCELL)
  ld a,(hl)      ; its first byte
  cp $C3         ; a JP there?
  jp nz,CLUNDEF
  ld (XCCELL),hl
  call CLADRS    ; the addresses
  ld hl,(CTHL)   ; the arguments
  ld de,(CTDE)
  ld bc,(CTBC)
  ld a,(CTA)     ; then A

; CALL the cell, whose address XCCELL
; holds.

  DB    $CD
XCCELL:   DW    0
  ld (CRHL),hl   ; what it returns
  push af        ; F and A
  pop hl
  ld (CRAF),hl   ; F first, then A
  ld (CRBC),bc   ; the rest
  ld (CRDE),de
  ld hl,VSTK     ; no values
  ld (RT_CTX+8),hl
  ld hl,(CLSRC)  ; the source
  rst $28        ; and on

; Read the call name at HL, marker 07h
; and its slot: CLCELL its cell. A
; string name or a bracket after it is
; SYNTAX. Return HL after it. Main
; registers change.

CLNAME:
  ld a,(hl)      ; its marker
  cp BZVAR+6     ; a call name
  jp nz,SYNERR
  inc hl         ; past it
  ld a,(hl)      ; its slot
  inc hl
  push hl        ; the source
  rst $18        ; HL = its cell
  ld (CLCELL),hl
  pop hl         ; the source
  ld a,(hl)
  cp '('         ; not an array
  jp z,SYNERR
  ret            ; with HL after

; A whole number, 0 to 255, at HL: A,
; and HL after it. Anything else is
; SYNTAX. AF, DE and HL change.

CLNUM:
  ld a,(hl)      ; its token
  cp BZINT       ; a whole number
  jp nz,SYNERR
  inc hl
  ld a,(hl)      ; the low byte
  inc hl
  ld e,a
  ld a,(hl)      ; the high byte
  inc hl
  or a           ; above 255?
  jp nz,SYNERR
  ld a,e         ; the number
  ret

; DE = the register's argument byte or
; word, from CLROFF. Only DE changes.

CLARGW:
  push af
  push hl
  ld a,(CLROFF)  ; its place
  ld e,a
  ld d,0
  ld hl,CTA      ; the arguments
  add hl,de      ; the place's address
  ex de,hl
  pop hl
  pop af
  ret

; A word register's S$ or T(): kept in
; CLATAB as its kind, 0 for a string's
; bytes and 1 for an array's elements,
; its place and its cell, for CLADRS.
; Return Z with HL after it, or NZ with
; HL kept. AF, BC and DE change.

CLADDR:
  ld a,(hl)      ; its marker
  cp BZVAR+2     ; a string variable
  jr z,CLASTR
  cp BZVAR+3     ; an array
  jr c,CLANO
  cp BZVAR+6
  jr nc,CLANO
  inc hl         ; to the token after
  inc hl
  ld a,(hl)
  dec hl
  dec hl
  cp '('         ; T(
  jr nz,CLANO
  inc hl
  inc hl
  inc hl
  ld a,(hl)      ; two on
  dec hl
  dec hl
  dec hl
  cp ')'         ; T()
  jr nz,CLANO
  inc hl         ; past the marker
  ld a,(hl)      ; its slot
  inc hl
  inc hl
  inc hl         ; past ( and )
  push hl        ; after the bracket
  rst $18        ; HL = its cell
  ld c,1         ; its elements
  jr CLAKEEP

CLASTR:
  inc hl         ; to after the slot
  inc hl         ; past it
  ld a,(hl)      ; what follows
  or a           ; alone, at the end
  jr z,CLAS2
  cp ':'         ; the statement's end?
  jr z,CLAS2
  cp $CC
  jr z,CLAS2
  cp ','         ; or before a comma
  jr z,CLAS2
  dec hl         ; back to
  dec hl

CLANO:
  or 1           ; NZ: a value
  ret

CLAS2:
  dec hl         ; its slot's place
  ld a,(hl)      ; its slot
  inc hl
  push hl
  call STRCELL   ; HL = its cell
  ld c,0         ; a string's bytes

; Keep kind C, CLROFF and cell HL.

CLAKEEP:
  ex de,hl       ; DE = the cell
  ld a,(CLNADR)  ; those kept
  cp 3           ; room for three
  jp nc,SYNERR
  inc a          ; one more
  ld (CLNADR),a
  dec a          ; its index
  add a,a        ; four bytes each
  add a,a        ; times four
  ld l,a
  ld h,0
  ld b,d         ; B = the cell's high
  ld a,e
  ld de,CLATAB
  add hl,de      ; the entry
  ld (hl),c      ; the kind
  inc hl         ; its place's byte
  ld e,a
  ld a,(CLROFF)
  ld (hl),a      ; its place
  inc hl         ; the cell's low
  ld (hl),e      ; the cell
  inc hl
  ld (hl),b
  pop hl         ; after it
  xor a          ; Z: kept
  ret

; Take each kept address into its word:
; a string's bytes from its descriptor,
; an array's first element from its
; block, which must exist, else
; ILLEGAL QUANTITY. Main registers
; change.

CLADRS:
  ld a,(CLNADR)  ; those kept
  or a           ; any?
  ret z
  ld b,a         ; B = their count
  ld hl,CLATAB

CLALOOP:
  push bc        ; those left
  ld c,(hl)      ; the kind
  inc hl
  ld a,(hl)      ; its place
  ld (CLROFF),a
  inc hl
  ld e,(hl)      ; the cell's low
  inc hl
  ld d,(hl)      ; DE = the cell
  inc hl
  push hl
  ex de,hl
  ld a,c         ; its kind
  or a           ; a string?
  jr nz,CLAARR
  inc hl         ; its bytes' pointer
  ld a,(hl)      ; the pointer's low
  inc hl
  ld h,(hl)
  ld l,a
  jr CLAPUT

; An array: block + 2 + 2n, n its
; subscript count.

CLAARR:
  ld a,(hl)      ; the block's low
  inc hl
  ld h,(hl)
  ld l,a         ; HL = its block
  or h           ; made?
  jp z,QHOOK     ; ILLEGAL QUANTITY
  ld e,(hl)      ; n
  ld d,0         ; DE = n
  inc hl
  inc hl         ; past n and size
  add hl,de
  add hl,de      ; past the bounds

CLAPUT:
  call CLARGW    ; DE = its word
  ex de,hl       ; HL = the word
  ld (hl),e      ; its low byte
  inc hl
  ld (hl),d      ; the address
  pop hl
  pop bc         ; those left
  djnz CLALOOP
  ret

CLUNDEF:
  ld de,CLUNM    ; UNDEF'D FUNCTION
  ld b,CLUNN     ; its length
  jp RTERROR

; REG("r"): what the last CALL left in
; register r: A, F, B, C, D, E, H or L
; as 0 to 255, AF, BC, DE or HL as a
; signed word, CY as the carry, 1 or 0.
; Any other name is SYNTAX.

PRREG:
  inc hl         ; past REG
  ld a,(hl)      ; its bracket?
  cp '('         ; its bracket
  jp nz,SYNERR
  inc hl
  ld a,(hl)      ; its token
  cp BZSTR       ; a string's text
  jp nz,SYNERR
  inc hl
  ld a,(hl)      ; its length
  ld c,a         ; C = the length
  dec a          ; one or two
  cp 2
  jp nc,SYNERR
  inc hl
  ld a,(hl)      ; the first letter
  and $DF        ; as a capital
  ld e,a
  ld d,0         ; one letter so far
  ld a,c         ; the length again
  dec a          ; length one?
  jr z,PRRONE
  inc hl
  ld a,(hl)      ; the second
  and $DF
  ld d,a

PRRONE:
  inc hl         ; past the text
  call CLOSE     ; its bracket
  push hl
  ld hl,CREGT    ; the result names
  ld b,13        ; the names

PRRLOOP:
  ld a,(hl)      ; the first letter
  inc hl
  cp e           ; the first?
  ld a,(hl)      ; the second
  inc hl
  jr nz,PRRNEXT
  cp d           ; the second?
  jr z,PRRHIT

PRRNEXT:
  inc hl         ; to the next
  inc hl         ; its place and kind
  djnz PRRLOOP
  jp SYNERR

PRRHIT:
  ld c,(hl)      ; its place
  inc hl
  ld a,(hl)      ; its kind
  ld b,0         ; BC = the place
  ld hl,CRAF
  add hl,bc      ; HL = the value
  or a           ; a byte?
  jr z,PRRBYTE
  dec a          ; a word?
  jr z,PRRWORD
  ld a,(hl)      ; the flags
  and 1          ; the carry
  jr PRRB2

PRRBYTE:
  ld a,(hl)      ; the byte

PRRB2:
  ld (CRTMP),a   ; as a word
  xor a
  ld (CRTMP+1),a
  ld hl,CRTMP    ; the word

PRRWORD:
  call NEWNUM    ; DE = a slot
  call I16F32    ; the number
  pop hl
  ret

; Each argument register: its place in
; CTA's block, and 0 for a byte or 1
; for a word, three bytes with a spare.

CLRTAB:   DB    0,0,0,2,0,0,1,0,0
          DB    4,0,0,3,0,0,6,0,0
          DB    5,0,0,1,1,0,3,1,0
          DB    5,1,0

; Each result name, its place from CRAF
; and its kind: 0 a byte, 1 a word, 2
; the carry.

CREGT:    DB    "A",0,1,0,"F",0,0,0
          DB    "B",0,3,0,"C",0,2,0
          DB    "D",0,5,0,"E",0,4,0
          DB    "H",0,7,0,"L",0,6,0
          DB    "AF",0,1,"BC",2,1
          DB    "DE",4,1,"HL",6,1
          DB    "CY",0,2
CLUNM:    DB    "?UNDEF'D FUNCTION"
          DB    " ERROR IN "
CLUNN     EQU   $-CLUNM
CTA:      DB    0
CTBC:     DW    0
CTDE:     DW    0
CTHL:     DW    0
CRAF:     DW    0
CRBC:     DW    0
CRDE:     DW    0
CRHL:     DW    0
CRTMP:    DW    0
CLCELL:   DW    0
CLSRC:    DW    0
CLATAB:   DS    12
CLNADR:   DB    0
CLROFF:   DB    0
CLRKND:   DB    0
CLENT:    DB    0
