; DATA, READ and RESTORE. A DATA
; statement stays as written, after its
; token and 0Bh and a length, and READ
; takes its items apart one at a time,
; by the rules BAZA's compiler splits
; them by. A number item is read by the
; decimal parser BAZA uses, so a value
; is the same under both. Text that is
; not a number is SYNTAX at the DATA
; line, a number too large OVERFLOW at
; the READ, and no item left OUT OF
; DATA at the READ.

; DATA run as a statement: its items
; are passed over.

XDATA:
  inc hl         ; past 0Bh
  ld e,(hl)      ; the length
  ld d,0
  inc hl
  add hl,de      ; past the items
  rst $28        ; and on

; RESTORE: the next READ takes the
; first item of the first DATA.

XREST:
  push hl
  call DTRESET   ; from the start
  pop hl
  rst $28

; The search for DATA restarts at the
; first line. Main registers change.

DTRESET:
  ld hl,(FIRSTD)
  ld de,(PROG)   ; the first DATA's
  inc hl         ; offset, FFFFh if
  ld a,h
  or l           ; there is none
  ex de,hl       ; HL = the first line
  jr z,DTRSALL
  ex de,hl
  dec hl
  add hl,de      ; its line

DTRSALL:
  ld (DTNEXTL),hl
  ld hl,DTZERO   ; that line next
  ld (DTSCAN),hl
  ld hl,0        ; no items in hand
  ld (DTPTR),hl
  ret

; READ: each target in turn takes the
; next item, a string its text where
; it lies, which never moves, and a
; number its value, an integer floored
; by F32I16 as BAZA's code does.

XREAD:
  call TARGET    ; RDADR and RDKIND
  push hl        ; the source
  call DTITEM    ; HL text, B length
  ld c,a         ; quoted or not
  ld a,(RDKIND)
  cp 2           ; a string?
  jr z,RDSTR
  ld a,c
  or a           ; quoted is text
  jp nz,DTSYN
  ld a,b
  or a           ; empty is 0
  jr z,RDZERO
  call RDWHOLE   ; digits alone?
  jr nc,RDSTORE  ; converted
  ld de,RDVAL    ; the value
  ld c,0         ; ASCII signs
  call F32DEC    ; HL, B after it

; Only spaces may follow the number.

RDSPACE:
  ld a,b
  or a           ; all of it read?
  jr z,RDSTORE
  ld a,(hl)
  cp 32          ; a space?
  jp nz,DTSYN    ; else not a number
  inc hl
  dec b          ; one fewer
  jr RDSPACE

RDZERO:
  ld hl,0        ; the value 0
  ld (RDVAL),hl
  ld (RDVAL+2),hl

RDSTORE:
  ld hl,RDVAL
  ld de,(RDADR)  ; the target
  ld a,(RDKIND)
  or a           ; an f32?
  jr nz,RDINT
  ld bc,4
  ldir           ; stored
  jr RDNEXT

RDINT:
  call F32I16    ; floored, stored
  jr RDNEXT

; A string: a descriptor of the text,
; address 0 when it is empty.

RDSTR:
  ld de,(RDADR)
  ex de,hl       ; HL = the target
  ld (hl),b      ; the length
  inc hl
  ld a,b
  or a           ; empty?
  jr nz,RDSADR
  ld d,a         ; address 0
  ld e,a

RDSADR:
  ld (hl),e      ; the address
  inc hl
  ld (hl),d

RDNEXT:
  pop hl         ; the source
  ld a,(hl)
  cp ','         ; another target?
  jp nz,STMTEND
  inc hl
  jr XREAD

; INPUT, with or without a prompt and
; its semicolon: the input module's
; IN_START, then IN_ITEM for each
; target and IN_END, as BAZA's code
; calls them. A bad item restarts at
; the return from IN_START, so the
; targets are read again from INLIST.
; A blank line leaves at INSKIP.

XINPUT:
  ld b,0         ; no prompt
  ld a,(hl)
  cp BZSTR       ; a prompt?
  jr nz,XINNOPR
  inc hl
  ld b,(hl)      ; its length
  inc hl
  ld (INPRM),hl  ; its bytes
  ld e,b
  ld d,0
  add hl,de      ; past them
  ld a,(hl)
  cp ';'         ; required after it
  jp nz,SYNERR
  inc hl

XINNOPR:
  ld (INLIST),hl
  ld hl,(INPRM)
  ld de,INSKIP   ; a blank line's exit
  call IN_START  ; a line read
  ld hl,(INLIST)

XINLOOP:
  call TARGET    ; RDADR and RDKIND
  ld (INCUR),hl
  call INSLOT    ; DE, A for the call
  call IN_ITEM   ; into the slot
  call INSTORE   ; and to the target

XINNEXT:
  ld hl,(INCUR)
  ld a,(hl)
  cp ','         ; another target?
  jr nz,XINEND
  inc hl
  jr XINLOOP

XINEND:
  call IN_END    ; extra ignored
  ld hl,(INCUR)
  rst $28

; GET, each target taking the key
; waiting, or none, by the input
; module's IN_GET, as BAZA's code has
; it: a string the key or "", a number
; its digit or 0.

XGET:
  call TARGET    ; RDADR and RDKIND
  push hl
  call INSLOT    ; DE, A for the call
  call IN_GET    ; into the slot
  call INSTORE   ; and to the target
  pop hl
  ld a,(hl)
  cp ','         ; another target?
  jp nz,STMTEND
  inc hl
  jr XGET

; A new slot for an item of RDKIND: DE
; at it, A 2 for a string or 0 for a
; number, as the input module takes
; them. Main registers change, but HL.

INSLOT:
  push hl
  ld hl,VSTK     ; one slot
  ld (RT_CTX+8),hl
  pop hl
  ld a,(RDKIND)
  cp 2           ; a string?
  push af
  call z,NEWSTR  ; DE = its slot
  pop af
  call nz,NEWNUM
  ld a,(RDKIND)
  cp 2           ; 2 for a string
  ret z
  xor a          ; 0 for a number
  ret

; Store the item in the top slot at
; RDADR as RDKIND has it, an integer
; floored by F32I16, and free the slot.
; Main registers change.

INSTORE:
  call TOPPAY    ; DE = it
  ex de,hl       ; HL = the item
  ld de,(RDADR)  ; the target
  ld a,(RDKIND)
  cp 1           ; an integer?
  jr z,ISINT
  ld bc,4        ; an f32's bytes
  or a           ; an f32?
  jr z,ISCOPY
  dec c          ; a descriptor's 3

ISCOPY:
  ldir           ; stored
  jr ISDONE

ISINT:
  call F32I16    ; floored, stored

ISDONE:
  ld hl,VSTK     ; the slot freed
  ld (RT_CTX+8),hl
  ret

; A blank line: on past the targets to
; the statement's end.

INSKIP:
  ld hl,VSTK     ; no values
  ld (RT_CTX+8),hl
  ld hl,(INLIST)

INSLOOP:
  ld a,(hl)
  or a           ; the line's end?
  jp z,STMTEND
  cp ':'         ; the statement's?
  jp z,STMTEND
  cp $CC         ; ELSE?
  jp z,STMTEND
  call TOKSKIP   ; past a token
  jr INSLOOP

; A whole number of up to four digits,
; perhaps after a minus sign, is BAZA's
; tag 4 item: its value is made from
; the digits, exactly as the parser
; would make it, without the parser.
; -0 is left to the parser, which keeps
; its sign. Given HL at the B bytes of
; the item, return NC with RDVAL set,
; or C with HL and B kept. AF, C and DE
; change.

RDWHOLE:
  push hl
  push bc
  ld de,0        ; the value
  ld c,d         ; no minus
  ld a,(hl)
  cp '-'         ; a minus sign?
  jr nz,RWCOUNT
  ld c,a         ; one, so far on 0
  inc hl
  dec b
  jr z,RWNO      ; a minus alone

RWCOUNT:
  ld a,b
  cp 5           ; four digits at most
  jr nc,RWNO

RWDIGIT:
  ld a,(hl)
  sub '0'        ; a digit?
  jr c,RWNO
  cp 10          ; or above 9
  jr nc,RWNO
  push hl        ; the text
  ld h,d
  ld l,e         ; HL = the value
  add hl,hl      ; times 2
  add hl,hl      ; times 4
  add hl,de      ; times 5
  add hl,hl      ; times 10
  ld e,a
  ld d,0         ; DE = the digit
  add hl,de      ; plus the digit
  ex de,hl       ; DE = the value
  pop hl         ; the text again
  inc hl
  djnz RWDIGIT
  ld a,d
  or e           ; zero?
  jr nz,RWSIGN
  ld a,c
  or a           ; -0?
  jr nz,RWNO

RWSIGN:
  ld a,c
  or a           ; negative?
  jr z,RWMAKE
  xor a
  sub e          ; 0 - DE
  ld e,a
  sbc a,a        ; less the borrow
  sub d
  ld d,a         ; DE = -DE

RWMAKE:
  ld (RDWORD),de
  ld hl,RDWORD   ; the word
  ld de,RDVAL    ; as an f32
  call I16F32    ; exactly
  pop bc         ; B kept
  pop hl
  or a           ; NC: done
  ret

RWNO:
  pop bc
  pop hl
  scf            ; C: the parser's
  ret

; The target at HL, a variable or an
; element: its address in RDADR, its
; kind in RDKIND, 0 for an f32, 1 an
; integer and 2 a string. Return HL
; after it. Main registers change.

TARGET:
  ld a,(hl)
  sub BZVAR      ; 0 to 5
  cp 6           ; a name?
  jp nc,SYNERR
  inc hl
  cp 3           ; an array?
  jr nc,TGARR
  ld (RDKIND),a
  ld c,a         ; the kind
  ld a,(hl)      ; its slot
  inc hl
  push hl
  ld b,a
  ld a,c
  cp 2           ; a string?
  ld a,b
  jr z,TGSTR
  rst $18        ; a number's cell
  jr TGSET

TGSTR:
  call STRCELL   ; a string's cell

TGSET:
  ld (RDADR),hl
  pop hl
  ret

; An element: its subscripts and the
; array module's AR_ADR.

TGARR:
  sub 3          ; 0 to 2
  ld (RDKIND),a
  ld de,(RT_CTX+8)
  ld (TGTOP),de  ; the slots in use
  ld a,(hl)      ; its slot
  inc hl
  push hl
  rst $18        ; HL = its cell
  ex (sp),hl     ; kept, HL = source
  call SUBS      ; B, DE = the first
  ld a,(RDKIND)
  call ELSIZE    ; C = the size
  ex (sp),hl     ; HL = the cell
  call AR_ADR    ; HL = the element
  ld (RDADR),hl
  ld hl,(TGTOP)  ; the subscripts'
  ld (RT_CTX+8),hl
  pop hl         ; the source
  ret

; The next item: HL at its text, B its
; length and A 1 when it was quoted or
; else 0. Spaces before an item go. An
; unquoted one runs to a comma or the
; DATA's end, a quoted one to its
; closing quote, after which only
; spaces may come. Main registers
; change.

DTITEM:
  ld hl,(DTPTR)
  ld a,h
  or l           ; items in hand?
  call z,DTFIND  ; else the next DATA
  ld a,(DTLEFT)
  ld c,a         ; bytes left

DISKIP:
  ld a,c
  or a           ; none left?
  jr z,DIUNQ     ; an empty item
  ld a,(hl)
  cp 32          ; a space before?
  jr nz,DIQUOTE
  inc hl
  dec c          ; one fewer
  jr DISKIP

DIQUOTE:
  cp 34          ; quoted?
  jr z,DIQUOT

DIUNQ:
  ld d,h
  ld e,l         ; DE = its text
  ld b,0         ; its length

DIULP:
  ld a,c
  or a           ; the DATA's end?
  jr z,DIUEND
  ld a,(hl)
  cp ','         ; the next item?
  jr z,DIUEND
  inc hl
  inc b          ; part of it
  dec c
  jr DIULP

DIUEND:
  xor a          ; unquoted
  jr DIDONE

DIQUOT:
  inc hl         ; past the quote
  dec c
  ld d,h
  ld e,l         ; DE = its text
  ld b,0

DIQLP:
  ld a,c
  or a           ; left open?
  jr z,DIQSK
  ld a,(hl)
  inc hl
  dec c
  cp 34          ; the closing quote?
  jr z,DIQSK
  inc b          ; part of the text
  jr DIQLP

; Only spaces before the delimiter.

DIQSK:
  ld a,c
  or a           ; the DATA's end?
  jr z,DIQOK
  ld a,(hl)
  cp ','         ; the next item?
  jr z,DIQOK
  cp 32          ; a space?
  jp nz,DTSYN
  inc hl
  dec c          ; one fewer
  jr DIQSK

DIQOK:
  ld a,1         ; quoted

; HL is at a comma, or C is 0 at the
; DATA's end. After a comma the next
; item is in this DATA, empty if none
; follows it.

DIDONE:
  push af
  ld a,c
  or a           ; the DATA's end?
  jr z,DILAST
  inc hl         ; past the comma
  dec c
  ld (DTPTR),hl  ; the next item
  ld a,c
  ld (DTLEFT),a
  jr DIRET

DILAST:
  ld hl,0        ; none in hand
  ld (DTPTR),hl

DIRET:
  ex de,hl       ; HL = the text
  pop af
  ret

; Find the next DATA, from DTSCAN in
; the line before DTNEXTL. Return HL
; at its items, with DTLEFT their
; length. None left is OUT OF DATA.
; Main registers change.

DTFIND:
  ld hl,(DTSCAN)

DFLOOP:
  ld a,(hl)
  or a           ; the line's end?
  jr z,DFLINE
  cp $83         ; DATA?
  jr z,DFHIT
  call TOKSKIP   ; past this token
  jr DFLOOP

DFLINE:
  ld hl,(DTNEXTL)
  ld e,(hl)      ; its length
  inc hl
  ld d,(hl)
  ld a,d
  or e           ; the program's end?
  jr z,DFOUT
  inc hl
  ld c,(hl)      ; its number
  inc hl
  ld b,(hl)
  inc hl         ; its first token
  ld (DTCURN),bc
  push hl
  ld hl,(DTNEXTL)
  add hl,de      ; the line after
  ld (DTNEXTL),hl
  pop hl         ; HL again
  jr DFLOOP

DFHIT:
  ld de,(DTCURN)
  ld (DTLNUM),de
  inc hl         ; past DATA
  inc hl         ; past 0Bh
  ld a,(hl)      ; the length
  ld (DTLEFT),a
  inc hl         ; the items
  ld e,a
  ld d,0
  push hl
  add hl,de      ; past them
  ld (DTSCAN),hl
  pop hl
  ret

; None left: so too for later READs.

DFOUT:
  ld hl,DTZERO
  ld (DTSCAN),hl
  ld de,MSGOOD   ; OUT OF DATA
  ld b,MSGOODLN
  jp RTERROR     ; at the READ

; SYNTAX at the DATA's line, as BAZA's
; READ reports text that is no number.

DTSYN:
  ld hl,(DTLNUM)
  ld de,MSGSYNT
  ld b,MSGSYNLN
  jp GORAIS      ; never returns

MSGOOD:   DB    "?OUT OF DATA"
          DB    " ERROR IN "
MSGOODLN  EQU   $-MSGOOD
DTZERO:   DB    0
DTLEFT:   DB    0
RDKIND:   DB    0
DTPTR:    DW    0
DTSCAN:   DW    0
DTNEXTL:  DW    0
DTCURN:   DW    0
DTLNUM:   DW    0
RDADR:    DW    0
RDVAL:    DS    4
RDWORD:   DW    0
TGTOP:    DW    0
INPRM:    DW    0
INLIST:   DW    0
INCUR:    DW    0
