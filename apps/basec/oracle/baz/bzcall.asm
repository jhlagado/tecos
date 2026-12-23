; DEF CALL, CALL and REG, as BAZC's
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

xdCall:
  inc hl         ; past CALL
  call clName    ; ClCell = its cell
  ld a,(hl)      ; what follows
  cp $B2         ; =
  jp nz,synErr
  inc hl
  ld a,(hl)
  cp $DA         ; ROM?
  jr z,xdRom     ; yes
  cp BZSTR       ; a service's name?
  jr z,xdsvc     ; yes

; An address.

  rst $08        ; DE = the value
  rst $10        ; a number
  push hl        ; the source
  call chkAdr    ; HL = the address
  push hl
  rst $20        ; its slot freed
  pop hl         ; the address
  jr xdSet

; ROM n: LD C,n and JP BF40h in DEF's
; bytes.

xdRom:
  inc hl         ; past ROM
  call clNum     ; A = n, 0 to 255
  push hl
  ld hl,(FnTpl)  ; the stub's place
  push hl
  ld (hl),$0E    ; LD C,n
  inc hl         ; then n
  ld (hl),a
  inc hl
  ld (hl),$C3    ; JP BF40h
  inc hl         ; its address
  ld (hl),$40
  inc hl
  ld (hl),$BF
  pop hl         ; the stub

; HL is the routine: the cell's JP.

xdSet:
  ld de,(ClCell)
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

xdsvc:
  inc hl
  ld a,(hl)      ; its length
  dec a          ; 1 to 8
  cp 8           ; no more than
  jp nc,synErr
  inc a
  ld c,a         ; C = the length
  ld b,0
  inc hl
  push bc        ; the length
  ld de,(FnTpl)  ; the name's place
  push de
  ld a,' '       ; a space
  ld b,8

xdPad:
  ld (de),a      ; spaces first
  inc de         ; the next
  djnz xdPad
  pop de         ; the name's place
  pop bc         ; its length
  ldir           ; then the name
  call comma
  call clNum     ; A = the version
  push af
  call comma
  call clNum     ; A = the entry
  cp 128         ; 0 to 127
  jp nc,synErr
  ld (CLenT),a   ; kept
  pop af         ; the version
  push hl        ; the source
  ld b,a         ; the version
  ld de,(FnTpl)  ; the name
  ld c,13        ; TNFIND
  call $BF40     ; the ROM's entry
  jp c,clunDef   ; none found
  ld a,(CLenT)   ; the entry
  add a,a        ; two bytes each
  ld e,a
  ld d,0
  add hl,de      ; its entry's word
  ld e,(hl)      ; its address
  inc hl
  ld d,(hl)
  ex de,hl       ; HL = the routine
  jr xdSet

; CALL name, register = value, and so
; on. A byte register takes a checked
; byte and a word register a word, as
; F32ADR makes it, or the address of a
; string's bytes, S$, or of an array's
; first element, T(), taken last, after
; every value, so nothing moves it.

xCall:
  call clName    ; ClCell = its cell
  xor a          ; none
  ld (CLnAdr),a  ; no addresses yet

xcLoop:
  ld a,(hl)      ; the next
  or a           ; the line's end?
  jr z,xcDo
  cp ':'         ; the statement's?
  jr z,xcDo      ; yes
  cp $CC         ; ELSE?
  jr z,xcDo      ; yes
  call comma     ; then an argument
  ld a,(hl)      ; its token
  cp 9           ; a register
  jp nz,synErr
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
  ld de,ClrTab
  add hl,de      ; its entry
  ld a,(hl)      ; the entry's place
  ld (ClrOff),a  ; its place
  inc hl
  ld a,(hl)      ; its kind
  ld (Clrknd),a  ; byte or word
  pop hl         ; the source
  ld a,(hl)
  cp $B2         ; =
  jp nz,synErr
  inc hl         ; past =
  ld a,(Clrknd)
  or a           ; a word?
  jr z,xcByte
  call clAddr    ; an address form?
  jr z,xcLoop

; A word: the value floored as F32ADR
; does it.

  rst $08        ; DE = the value
  rst $10        ; a number
  push hl        ; the source
  ld h,d
  ld l,e         ; in place
  call clArgW    ; DE = the word's
  call F32ADR    ; the word made
  rst $20        ; its slot freed
  pop hl
  jr xcLoop

xcByte:
  call byteArg   ; A = the byte
  push af        ; the byte
  call clArgW    ; DE = the byte's
  pop af
  ld (de),a      ; stored
  jr xcLoop

; The call: the cell checked, the
; addresses taken, the registers
; loaded, the routine called and what
; it returns kept for REG.

xcDo:
  ld (ClSrc),hl  ; kept
  ld hl,(ClCell)
  ld a,(hl)      ; its first byte
  cp $C3         ; a JP there?
  jp nz,clunDef
  ld (XcCell),hl
  call cladrs    ; the addresses
  ld hl,(CtHl)   ; the arguments
  ld de,(CtDe)
  ld bc,(CtBc)
  ld a,(CtA)     ; then A

; CALL the cell, whose address XcCell
; holds.

  DB    $CD
XcCell:   DW    0
  ld (Crhl),hl   ; what it returns
  push af        ; F and A
  pop hl
  ld (Craf),hl   ; F first, then A
  ld (Crbc),bc   ; the rest
  ld (Crde),de
  ld hl,VStk     ; no values
  ld (RT_CTX+8),hl
  ld hl,(ClSrc)  ; the source
  rst $28        ; and on

; Read the call name at HL, marker 07h
; and its slot: ClCell its cell. A
; string name or a bracket after it is
; SYNTAX. Return HL after it. Main
; registers change.

clName:
  ld a,(hl)      ; its marker
  cp BZVAR+6     ; a call name
  jp nz,synErr
  inc hl         ; past it
  ld a,(hl)      ; its slot
  inc hl
  push hl        ; the source
  rst $18        ; HL = its cell
  ld (ClCell),hl
  pop hl         ; the source
  ld a,(hl)
  cp '('         ; not an array
  jp z,synErr
  ret            ; with HL after

; A whole number, 0 to 255, at HL: A,
; and HL after it. Anything else is
; SYNTAX. AF, DE and HL change.

clNum:
  ld a,(hl)      ; its token
  cp BZINT       ; a whole number
  jp nz,synErr
  inc hl
  ld a,(hl)      ; the low byte
  inc hl
  ld e,a
  ld a,(hl)      ; the high byte
  inc hl
  or a           ; above 255?
  jp nz,synErr
  ld a,e         ; the number
  ret

; DE = the register's argument byte or
; word, from ClrOff. Only DE changes.

clArgW:
  push af
  push hl
  ld a,(ClrOff)  ; its place
  ld e,a
  ld d,0
  ld hl,CtA      ; the arguments
  add hl,de      ; the place's address
  ex de,hl
  pop hl
  pop af
  ret

; A word register's S$ or T(): kept in
; ClaTab as its kind, 0 for a string's
; bytes and 1 for an array's elements,
; its place and its cell, for cladrs.
; Return Z with HL after it, or NZ with
; HL kept. AF, BC and DE change.

clAddr:
  ld a,(hl)      ; its marker
  cp BZVAR+2     ; a string variable
  jr z,clAStr
  cp BZVAR+3     ; an array
  jr c,claNo
  cp BZVAR+6
  jr nc,claNo
  inc hl         ; to the token after
  inc hl
  ld a,(hl)
  dec hl
  dec hl
  cp '('         ; T(
  jr nz,claNo
  inc hl
  inc hl
  inc hl
  ld a,(hl)      ; two on
  dec hl
  dec hl
  dec hl
  cp ')'         ; T()
  jr nz,claNo
  inc hl         ; past the marker
  ld a,(hl)      ; its slot
  inc hl
  inc hl
  inc hl         ; past ( and )
  push hl        ; after the bracket
  rst $18        ; HL = its cell
  ld c,1         ; its elements
  jr claKeep

clAStr:
  inc hl         ; to after the slot
  inc hl         ; past it
  ld a,(hl)      ; what follows
  or a           ; alone, at the end
  jr z,clAs2
  cp ':'         ; the statement's end?
  jr z,clAs2
  cp $CC
  jr z,clAs2
  cp ','         ; or before a comma
  jr z,clAs2
  dec hl         ; back to
  dec hl

claNo:
  or 1           ; NZ: a value
  ret

clAs2:
  dec hl         ; its slot's place
  ld a,(hl)      ; its slot
  inc hl
  push hl
  call strCell   ; HL = its cell
  ld c,0         ; a string's bytes

; Keep kind C, ClrOff and cell HL.

claKeep:
  ex de,hl       ; DE = the cell
  ld a,(CLnAdr)  ; those kept
  cp 3           ; room for three
  jp nc,synErr
  inc a          ; one more
  ld (CLnAdr),a
  dec a          ; its index
  add a,a        ; four bytes each
  add a,a        ; times four
  ld l,a
  ld h,0
  ld b,d         ; B = the cell's high
  ld a,e
  ld de,ClaTab
  add hl,de      ; the entry
  ld (hl),c      ; the kind
  inc hl         ; its place's byte
  ld e,a
  ld a,(ClrOff)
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

cladrs:
  ld a,(CLnAdr)  ; those kept
  or a           ; any?
  ret z
  ld b,a         ; B = their count
  ld hl,ClaTab

claLoop:
  push bc        ; those left
  ld c,(hl)      ; the kind
  inc hl
  ld a,(hl)      ; its place
  ld (ClrOff),a
  inc hl
  ld e,(hl)      ; the cell's low
  inc hl
  ld d,(hl)      ; DE = the cell
  inc hl
  push hl
  ex de,hl
  ld a,c         ; its kind
  or a           ; a string?
  jr nz,claArr
  inc hl         ; its bytes' pointer
  ld a,(hl)      ; the pointer's low
  inc hl
  ld h,(hl)
  ld l,a
  jr claPut

; An array: block + 2 + 2n, n its
; subscript count.

claArr:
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

claPut:
  call clArgW    ; DE = its word
  ex de,hl       ; HL = the word
  ld (hl),e      ; its low byte
  inc hl
  ld (hl),d      ; the address
  pop hl
  pop bc         ; those left
  djnz claLoop
  ret

clunDef:
  ld de,Clunm    ; UNDEF'D FUNCTION
  ld b,CLUNN     ; its length
  jp rtError

; REG("r"): what the last CALL left in
; register r: A, F, B, C, D, E, H or L
; as 0 to 255, AF, BC, DE or HL as a
; signed word, CY as the carry, 1 or 0.
; Any other name is SYNTAX.

prReg:
  inc hl         ; past REG
  ld a,(hl)      ; its bracket?
  cp '('         ; its bracket
  jp nz,synErr
  inc hl
  ld a,(hl)      ; its token
  cp BZSTR       ; a string's text
  jp nz,synErr
  inc hl
  ld a,(hl)      ; its length
  ld c,a         ; C = the length
  dec a          ; one or two
  cp 2
  jp nc,synErr
  inc hl
  ld a,(hl)      ; the first letter
  and $DF        ; as a capital
  ld e,a
  ld d,0         ; one letter so far
  ld a,c         ; the length again
  dec a          ; length one?
  jr z,prrOne
  inc hl
  ld a,(hl)      ; the second
  and $DF
  ld d,a

prrOne:
  inc hl         ; past the text
  call close     ; its bracket
  push hl
  ld hl,CRegT    ; the result names
  ld b,13        ; the names

prrLoop:
  ld a,(hl)      ; the first letter
  inc hl
  cp e           ; the first?
  ld a,(hl)      ; the second
  inc hl
  jr nz,prrNext
  cp d           ; the second?
  jr z,prrhIt

prrNext:
  inc hl         ; to the next
  inc hl         ; its place and kind
  djnz prrLoop
  jp synErr

prrhIt:
  ld c,(hl)      ; its place
  inc hl
  ld a,(hl)      ; its kind
  ld b,0         ; BC = the place
  ld hl,Craf
  add hl,bc      ; HL = the value
  or a           ; a byte?
  jr z,prrByte
  dec a          ; a word?
  jr z,prrWord
  ld a,(hl)      ; the flags
  and 1          ; the carry
  jr prrb2

prrByte:
  ld a,(hl)      ; the byte

prrb2:
  ld (CrTmp),a   ; as a word
  xor a
  ld (CrTmp+1),a
  ld hl,CrTmp    ; the word

prrWord:
  call newNum    ; DE = a slot
  call I16F32    ; the number
  pop hl
  ret

; Each argument register: its place in
; CtA's block, and 0 for a byte or 1
; for a word, three bytes with a spare.

ClrTab:   DB    0,0,0,2,0,0,1,0,0
          DB    4,0,0,3,0,0,6,0,0
          DB    5,0,0,1,1,0,3,1,0
          DB    5,1,0

; Each result name, its place from Craf
; and its kind: 0 a byte, 1 a word, 2
; the carry.

CRegT:    DB    "A",0,1,0,"F",0,0,0
          DB    "B",0,3,0,"C",0,2,0
          DB    "D",0,5,0,"E",0,4,0
          DB    "H",0,7,0,"L",0,6,0
          DB    "AF",0,1,"BC",2,1
          DB    "DE",4,1,"HL",6,1
          DB    "CY",0,2
Clunm:    DB    "?UNDEF'D FUNCTION"
          DB    " ERROR IN "
CLUNN     EQU   $-Clunm
CtA:      DB    0
CtBc:     DW    0
CtDe:     DW    0
CtHl:     DW    0
Craf:     DW    0
Crbc:     DW    0
Crde:     DW    0
Crhl:     DW    0
CrTmp:    DW    0
ClCell:   DW    0
ClSrc:    DW    0
ClaTab:   DS    12
CLnAdr:   DB    0
ClrOff:   DB    0
Clrknd:   DB    0
CLenT:    DB    0
