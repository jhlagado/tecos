; DATA, READ and RESTORE. A DATA
; statement stays as written, after its
; token and 0Bh and a length, and READ
; takes its items apart one at a time,
; by the rules BAZC's compiler splits
; them by. Longer numbers pass through
; the same parser as VAL. Bad text
; gives SYNTAX at the DATA
; line, a number too large OVERFLOW at
; the READ, and no item left OUT OF
; DATA at the READ.

; DATA run as a statement: its items
; are passed over.

xData:
  inc hl         ; past 0Bh
  ld e,(hl)      ; the length
  ld d,0
  inc hl
  add hl,de      ; past the items
  rst $28        ; and on

; RESTORE: the next READ takes the
; first item of the first DATA.

xRest:
  push hl
  call dtReset   ; from the start
  pop hl
  rst $28

; The search for DATA restarts at the
; first line. Main registers change.

dtReset:
  ld hl,(FirstD)
  ld a,h
  or l
  jr nz,dtRsAll
  ld hl,(ProgBase)
dtRsAll:
  ld (DtNextL),hl
  ld hl,DtZero   ; that line next
  ld (DtScan),hl
  ld hl,0        ; no items in hand
  ld (DtPtr),hl
  ret

; READ: each target in turn takes the
; next item, a string its text where
; it lies, which never moves, and a
; number its value, an integer floored
; by F32I16 as BAZC's code does.

xRead:
  call target    ; Rdadr and RdKind
  push hl        ; the source
  call dtItem    ; HL text, B length
  ld c,a         ; quoted or not
  ld a,(RdKind)
  cp 2           ; a string?
  jr z,rdStr
  ld a,c
  or a           ; quoted is text
  jp nz,dtSyn
  ld a,b
  or a           ; empty is 0
  jr z,rdZero
  call rdWhole   ; digits alone?
  jr nc,rdStore  ; converted
  ld de,RdVal    ; the value
  ld c,0         ; ASCII signs
  call F32DEC    ; HL, B after it

; Only spaces may follow the number.

rdSpace:
  ld a,b
  or a           ; all of it read?
  jr z,rdStore
  ld a,(hl)
  cp 32          ; a space?
  jp nz,dtSyn    ; else not a number
  inc hl
  dec b          ; one fewer
  jr rdSpace

rdZero:
  ld hl,0        ; the value 0
  ld (RdVal),hl
  ld (RdVal+2),hl

rdStore:
  ld hl,RdVal
  ld de,(Rdadr)  ; the target
  ld a,(RdKind)
  or a           ; an f32?
  jr nz,rdInt
  ld bc,4
  ldir           ; stored
  jr rdNext

rdInt:
  call F32I16    ; floored, stored
  jr rdNext

; A string: a descriptor of the text,
; address 0 when it is empty.

rdStr:
  ld de,(Rdadr)
  ex de,hl       ; HL = the target
  ld (hl),b      ; the length
  inc hl
  ld a,b
  or a           ; empty?
  jr nz,rdsadr
  ld d,a         ; address 0
  ld e,a

rdsadr:
  ld (hl),e      ; the address
  inc hl
  ld (hl),d

rdNext:
  pop hl         ; the source
  ld a,(hl)
  cp ','         ; another target?
  jp nz,stmtEnd
  inc hl
  jr xRead

; Read up to four decimal digits and
; an optional minus as a signed word.
; Carry selects the decimal parser.

rdWhole:
  push hl
  push bc
  ld de,0        ; the value
  ld c,d         ; no minus
  ld a,(hl)
  cp '-'         ; a minus sign?
  jr nz,rwCount
  ld c,a         ; one, so far on 0
  inc hl
  dec b
  jr z,rwNo      ; a minus alone

rwCount:
  ld a,b
  cp 5           ; four digits at most
  jr nc,rwNo

rwDigit:
  ld a,(hl)
  sub '0'        ; a digit?
  jr c,rwNo
  cp 10          ; or above 9
  jr nc,rwNo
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
  djnz rwDigit
  ld a,d
  or e           ; zero?
  jr nz,rwSign
  ld a,c
  or a           ; -0?
  jr nz,rwNo

rwSign:
  ld a,c
  or a           ; negative?
  jr z,rwMake
  xor a
  sub e          ; 0 - DE
  ld e,a
  sbc a,a        ; less the borrow
  sub d
  ld d,a         ; DE = -DE

rwMake:
  ld (RdWord),de
  ld hl,RdWord   ; the word
  ld de,RdVal    ; as an f32
  call I16F32    ; exactly
  pop bc         ; B kept
  pop hl
  or a           ; NC: done
  ret

rwNo:
  pop bc
  pop hl
  scf            ; C: the parser's
  ret

; The target at HL, a variable or an
; element: its address in Rdadr, its
; kind in RdKind, 0 for an f32, 1 an
; integer and 2 a string. Return HL
; after it. Main registers change.

target:
  ld a,(hl)
  sub BZVAR      ; 0 to 5
  cp 6           ; a name?
  jp nc,synErr
  inc hl
  cp 3           ; an array?
  jr nc,tgArr
  ld (RdKind),a
  ld c,a         ; the kind
  ld a,(hl)      ; its slot
  inc hl
  push hl
  ld b,a
  ld a,c
  cp 2           ; a string?
  ld a,b
  jr z,tgStr
  rst $18        ; a number's cell
  jr tgSet

tgStr:
  call strCell   ; a string's cell

tgSet:
  ld (Rdadr),hl
  pop hl
  ret

; An element: its subscripts and the
; array module's AR_ADR.

tgArr:
  sub 3          ; 0 to 2
  ld (RdKind),a
  ld de,(RT_CTX+8)
  ld (TgTop),de  ; the slots in use
  ld a,(hl)      ; its slot
  inc hl
  push hl
  rst $18        ; HL = its cell
  ex (sp),hl     ; kept, HL = source
  call subS      ; B, DE = the first
  ld a,(RdKind)
  call elSize    ; C = the size
  ex (sp),hl     ; HL = the cell
  call AR_ADR    ; HL = the element
  ld (Rdadr),hl
  ld hl,(TgTop)  ; the subscripts'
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

dtItem:
  ld hl,(DtPtr)
  ld a,h
  or l           ; items in hand?
  call z,dtFind  ; else the next DATA
  ld a,(DtLeft)
  ld c,a         ; bytes left

diSkip:
  ld a,c
  or a           ; none left?
  jr z,diunq     ; an empty item
  ld a,(hl)
  cp 32          ; a space before?
  jr nz,diQuote
  inc hl
  dec c          ; one fewer
  jr diSkip

diQuote:
  cp 34          ; quoted?
  jr z,diquot

diunq:
  ld d,h
  ld e,l         ; DE = its text
  ld b,0         ; its length

diuLp:
  ld a,c
  or a           ; the DATA's end?
  jr z,diuEnd
  ld a,(hl)
  cp ','         ; the next item?
  jr z,diuEnd
  inc hl
  inc b          ; part of it
  dec c
  jr diuLp

diuEnd:
  xor a          ; unquoted
  jr didOne

diquot:
  inc hl         ; past the quote
  dec c
  ld d,h
  ld e,l         ; DE = its text
  ld b,0

diqLp:
  ld a,c
  or a           ; left open?
  jr z,diqsk
  ld a,(hl)
  inc hl
  dec c
  cp 34          ; the closing quote?
  jr z,diqsk
  inc b          ; part of the text
  jr diqLp

; Only spaces before the delimiter.

diqsk:
  ld a,c
  or a           ; the DATA's end?
  jr z,diqOk
  ld a,(hl)
  cp ','         ; the next item?
  jr z,diqOk
  cp 32          ; a space?
  jp nz,dtSyn
  inc hl
  dec c          ; one fewer
  jr diqsk

diqOk:
  ld a,1         ; quoted

; HL is at a comma, or C is 0 at the
; DATA's end. After a comma the next
; item is in this DATA, empty if none
; follows it.

didOne:
  push af
  ld a,c
  or a           ; the DATA's end?
  jr z,diLast
  inc hl         ; past the comma
  dec c
  ld (DtPtr),hl  ; the next item
  ld a,c
  ld (DtLeft),a
  jr diRet

diLast:
  ld hl,0        ; none in hand
  ld (DtPtr),hl

diRet:
  ex de,hl       ; HL = the text
  pop af
  ret

; Find the next DATA, from DtScan in
; the line before DtNextL. Return HL
; at its items, with DtLeft their
; length. None left is OUT OF DATA.
; Main registers change.

dtFind:
  ld hl,(DtScan)

dfLoop:
  ld a,(hl)
  or a           ; the line's end?
  jr z,dfLine
  cp $83         ; DATA?
  jr z,dfHit
  call tokSkip   ; past this token
  jr dfLoop

dfLine:
  ld hl,(DtNextL)
  ld e,(hl)      ; its length
  inc hl
  ld d,(hl)
  ld a,d
  or e           ; the program's end?
  jr z,dfOut
  inc hl
  ld c,(hl)      ; its number
  inc hl
  ld b,(hl)
  inc hl         ; its first token
  ld (DtCurN),bc
  push hl
  ld hl,(DtNextL)
  add hl,de      ; the line after
  ld (DtNextL),hl
  pop hl         ; HL again
  jr dfLoop

dfHit:
  ld de,(DtCurN)
  ld (DtLNum),de
  inc hl         ; past DATA
  inc hl         ; past 0Bh
  ld a,(hl)      ; the length
  ld (DtLeft),a
  inc hl         ; the items
  ld e,a
  ld d,0
  push hl
  add hl,de      ; past them
  ld (DtScan),hl
  pop hl
  ret

; None left: so too for later READs.

dfOut:
  ld hl,DtZero
  ld (DtScan),hl
  ld de,MsGood   ; OUT OF DATA
  ld b,MSGOODLN
  jp rtError     ; at the READ

; SYNTAX at the DATA's line, as BAZC's
; READ reports text that is no number.

dtSyn:
  ld hl,(DtLNum)
  ld de,MsgSynt
  ld b,MSGSYNLN
  jp GORAIS      ; never returns

          DB    4
MsGood:   DB    "?OUT OF DATA"
MSGOODLN  EQU   $-MsGood
DtZero    EQU   oneF
DtLeft    EQU   RT_CTX+14

; INPUT, with or without a prompt and
; its semicolon: the input module's
; IN_START, then IN_ITEM for each
; target and IN_END, as BAZC's code
; calls them. A bad item restarts at
; the return from IN_START, so the
; targets are read again from InList.
; A blank line leaves at inSkip.

xInput:
  ld b,0         ; no prompt
  ld a,(hl)
  cp BZSTR       ; a prompt?
  jr nz,xInNoPr
  inc hl
  ld b,(hl)      ; its length
  inc hl
  ld (InPrm),hl  ; its bytes
  ld e,b
  ld d,0
  add hl,de      ; past them
  ld a,(hl)
  cp ';'         ; required after it
  jp nz,synErr
  inc hl

xInNoPr:
  ld (InList),hl
  ld hl,(InPrm)
  ld de,inSkip   ; a blank line's exit
  call IN_START  ; a line read
  ld hl,(InList)

xInLoop:
  call target    ; Rdadr and RdKind
  ld (Incur),hl
  call inSlot    ; DE, A for the call
  call IN_ITEM   ; into the slot
  call inStore   ; and to the target

xInNext:
  ld hl,(Incur)
  ld a,(hl)
  cp ','         ; another target?
  jr nz,xInEnd
  inc hl
  jr xInLoop

xInEnd:
  call IN_END    ; extra ignored
  xor a
  ld (Route),a
  ld hl,(Incur)
  rst $28

; GET, each target taking the key
; waiting, or none, by the input
; module's IN_GET, as BAZC's code has
; it: a string the key or "", a number
; its digit or 0.

xGet:
  ld a,(hl)
  cp '#'
  jr nz,getItem
  inc hl
  xor a
  call ioSelect
getItem:
  call target    ; Rdadr and RdKind
  push hl
  call inSlot    ; DE, A for the call
  call IN_GET    ; into the slot
  call inStore   ; and to the target
  pop hl
  ld a,(hl)
  cp ','         ; another target?
  jr nz,getEnd
  inc hl
  jr getItem
getEnd:
  xor a
  ld (Route),a
  rst $28

; A new slot for an item of RdKind: DE
; at it, A 2 for a string or 0 for a
; number, as the input module takes
; them. Main registers change, but HL.

inSlot:
  push hl
  ld hl,VStk     ; one slot
  ld (RT_CTX+8),hl
  pop hl
  ld a,(RdKind)
  cp 2           ; a string?
  push af
  call z,newStr  ; DE = its slot
  pop af
  call nz,newNum
  ld a,(RdKind)
  cp 2           ; 2 for a string
  ret z
  xor a          ; 0 for a number
  ret

; Store the item in the top slot at
; Rdadr as RdKind has it, an integer
; floored by F32I16, and free the slot.
; Main registers change.

inStore:
  call topPay    ; DE = it
  ex de,hl       ; HL = the item
  ld de,(Rdadr)  ; the target
  ld a,(RdKind)
  cp 1           ; an integer?
  jr z,isInt
  ld bc,4        ; an f32's bytes
  or a           ; an f32?
  jr z,isCopy
  dec c          ; a descriptor's 3

isCopy:
  ldir           ; stored
  jr isDone

isInt:
  call F32I16    ; floored, stored

isDone:
  ld hl,VStk     ; the slot freed
  ld (RT_CTX+8),hl
  ret

; A blank line: on past the targets to
; the statement's end.

inSkip:
  xor a
  ld (Route),a
  ld hl,VStk     ; no values
  ld (RT_CTX+8),hl
  ld hl,(InList)

inSLoop:
  ld a,(hl)
  or a           ; the line's end?
  jp z,stmtEnd
  cp ':'         ; the statement's?
  jp z,stmtEnd
  cp $CC         ; ELSE?
  jp z,stmtEnd
  call tokSkip   ; past a token
  jr inSLoop

INNUMS    EQU   1
; INPUT and GET. The interpreter
; calls IN_START, then IN_ITEM for each
; target, storing each item as it
; comes, then IN_END. Console INPUT
; shares the editor line reader.
;
; Items are separated by commas, and a
; quoted item may hold commas. Too few
; items ask for more with ??, and extra
; ones are EXTRA IGNORED. A bad number,
; text after a quoted item or a quoted
; item for a number prints REDO FROM
; START and the statement starts again.
; A blank line at the first prompt
; leaves the statement.
;
; Numeric items use F32DEC. ST_MAKE
; copies text into string space.

; Start an INPUT: print the B bytes at
; HL, if any, and "? ", then read a
; line. The return address, the first
; item's code, is kept with the stack
; pointer for a restart. DE is the
; address past the statement, where a
; blank line leaves to. Main registers
; change.

IN_START:
  jp I_START

; Take the next INPUT item.

IN_ITEM:
  jp I_ITEM

; Finish INPUT and check trailing text.

IN_END:
  jp I_END

; Read a key without waiting.

IN_GET:
  jp I_GET

; The implementations below have the
; same public offsets in both variants.

I_START:
  xor a          ; no REDO pending
  ld (INRPEND),a
  ld (INPROMP),hl
  ld (INEXIT),de
  ld a,b         ; prompt length
  ld (INPLEN),a
  pop de         ; DE = the first item
  ld (INRET),de
  ld (INSP),sp   ; the caller's stack
  push de        ; back as it was
  call INASK
  jp INBLANK     ; leave if blank

; Print the prompt and "? ", and read a
; line. INREAD prints the B bytes at HL
; instead, then reads.

INASK:
  ld hl,(INPROMP)
  ld a,(INPLEN)  ; prompt length
  ld b,a
  or a           ; a prompt?
  call nz,RT_PRINT
  ld hl,INQ      ; "? "
  ld b,2

INREAD:
  ld a,(Route)
  or a
  jp nz,ioLine
  call RT_PRINT  ; the prompt mark
  ld a,80        ; the longest line
  call getLine
inBuffer:
  ld hl,INBUF+1  ; the count
  ld a,(hl)      ; bytes typed
  inc hl         ; the text
  ld (INPTR),hl
  ld (INLEFT),a  ; bytes unread
  xor a          ; no item taken yet
  ld (INTAKEN),a
  ret

; Read the next item into the slot at
; DE: an f32 when A is 0, a string when
; A is 2. The line used up asks for
; another with ??, and a blank line
; there is one empty item, 0 or "", as
; in the reference. A pending REDO is
; taken first. Main registers change.

I_ITEM:
  ld (INDEST),de
  ld (INKIND),a  ; kind wanted
  call INRCHK    ; a REDO pending?
  ld a,(INTAKEN)
  or a           ; the line's first?
  jr z,INITEM    ; no comma before it
  call INWHITE   ; A = next byte
  jr z,INMORE    ; the line is used up
  cp ','         ; the separator?
  jr nz,INITEM
  call INADV     ; past it
  jr INITEM

INMORE:
  ld hl,INQQ     ; "?? "
  ld b,3
  call INREAD    ; a new line

INITEM:
  ld a,1         ; an item is taken
  ld (INTAKEN),a
  call INWHITE   ; past leading spaces
  ld hl,(INPTR)  ; the item's start
  ld (INTEXT),hl
  cp 34          ; quoted?
  jr z,INQUOTE
  ld b,0         ; its length

; Unquoted: up to a comma or the end.

INUNQ:
  ld a,(INLEFT)  ; bytes unread
  cp b           ; all taken?
  jr z,INUEND
  ld a,(hl)
  cp ','         ; the item's end?
  jr z,INUEND
  inc hl         ; part of it
  inc b
  jr INUNQ

INUEND:
  ld a,b         ; its length
  ld (INLEN),a
  call INTAKE    ; consume B bytes
  ld a,(INKIND)  ; kind wanted
  or a           ; a number wanted?
  jr nz,INSTR

; A number: the whole item must parse,
; trailing spaces aside.

%IF INNUMS
  ld hl,(INTEXT)
  ld a,(INLEN)   ; its length
  ld b,a
  ld de,(INDEST)
  ld c,0         ; ASCII signs
  call F32DEC    ; into the slot

INNUMSP:
  ld a,b         ; bytes left
  or a           ; all parsed?
  ret z
  ld a,(hl)
  cp 32          ; a trailing space?
  jr nz,INRLATE
  inc hl         ; skip it
  dec b
  jr INNUMSP

%ELSE
  jp INSTR       ; string-only INPUT
%ENDIF

; Quoted: up to the closing quote, or
; the end if there is none.

INQUOTE:
  call INADV     ; past the quote
  ld hl,(INPTR)  ; the text
  ld (INTEXT),hl
  ld b,0         ; its length

INQLP:
  ld a,(INLEFT)  ; bytes unread
  cp b           ; all taken?
  jr z,INQEND
  ld a,(hl)
  cp 34          ; the closing quote?
  jr z,INQEND
  inc hl         ; part of it
  inc b
  jr INQLP

; Only spaces, then a comma or the end,
; may follow the closing quote.

INQEND:
  ld a,b         ; its length
  ld (INLEN),a
  call INTAKE    ; consume the text
  call INWHITE   ; A = next byte
  cp 34          ; the closing quote?
  call z,INADV
  call INWHITE   ; a comma or the end?
  jr z,INQOK
  cp ','
  jp nz,INREDO   ; no: start again

; A quoted item is never a number.

INQOK:
  ld a,(INKIND)  ; kind wanted
  or a           ; a number wanted?
  jr z,INREDO

; Make the string from the item's text.

INSTR:
  ld hl,(INTEXT)
  ld a,(INLEN)   ; its length
  ld b,a
  ld de,(INDEST)
  jp ST_MAKE     ; into string space

; Text after a number: as in the
; reference, the number is stored, and
; the restart waits for the next item
; or the statement's end. A changes.

INRLATE:
  ld a,1         ; a REDO is pending
  ld (INRPEND),a
  ret

; Take a pending REDO, or return with
; only A changed.

INRCHK:
  ld a,(INRPEND)
  or a           ; pending?
  ret z
  xor a          ; taken now
  ld (INRPEND),a

; Restart the statement: say so, ask
; again, drop everything the items
; pushed and go back to the first item.
; Items already stored keep their new
; values.

INREDO:
  ld a,(Route)
  or a
  jp nz,ioError
  ld hl,INREDOM  ; REDO FROM START
  ld b,INREDON
  call RT_PRINT
  call INASK     ; ask again
  ld sp,(INSP)   ; the caller's stack
  ld hl,(INRET)  ; the first item
  push hl

; Leave the statement by its exit when
; the line is blank, or return to the
; first item.

INBLANK:
  ld a,(INLEFT)
  or a           ; blank?
  ret nz         ; no: the items
  pop hl         ; not to the items
  ld hl,(INEXIT)
  jp (hl)        ; past the statement

; End an INPUT: take a pending REDO,
; and anything left on the line is
; EXTRA IGNORED. Main registers change.

I_END:
  call INRCHK    ; a REDO pending?
  call INWHITE   ; A = next byte
  ret z          ; nothing left
  ld hl,INXTRA   ; EXTRA IGNORED
  ld b,INXTRAN
  jp RT_PRINT

; Skip spaces. Return A, the next byte,
; and Z at the line's end. A zero byte
; in the line returns NZ and A = 0. B,
; DE and HL may change.

INWHITE:
  ld a,(INLEFT)  ; bytes unread
  or a           ; the line's end?
  ret z
  ld hl,(INPTR)
  ld a,(hl)      ; the next byte
  cp 32          ; a space?
  jr nz,INSKNZ
  call INADV     ; skip it
  jr INWHITE

INSKNZ:
  or a           ; NZ: not the end
  ret nz
  inc a          ; a zero byte is data,
  ld a,0         ; so NZ with A = 0
  ret

; Consume one byte, or B bytes from
; INTAKE. A, DE and HL change, and
; INADV sets B to 1.

INADV:
  ld b,1         ; one byte

INTAKE:
  ld hl,(INPTR)  ; the cursor
  ld e,b
  ld d,0         ; B as a word
  add hl,de
  ld (INPTR),hl  ; moved on
  ld a,(INLEFT)  ; bytes unread
  sub b
  ld (INLEFT),a  ; fewer now
  ret

; GET: the waiting key, if any, into
; the slot at DE. When A is 2 it is a
; one-byte string, or "" with no key.
; When A is 0 it is a digit's value, or
; 0 with no key, and any other key is
; SYNTAX. Main registers change.

I_GET:
  ld (INDEST),de
  ld (INKIND),a  ; kind wanted
  ld a,(Route)
  or a
  jr z,getLocal
  call ioByte
  ld b,a
  ld a,(Route)
  cp 2
  ld a,b
  jr z,getStore
  cp 26
  jp z,ioError
  jr getStore
getLocal:
  call getPoll
getStore:
  ld (INKEY),a   ; the key, or 0
  ld b,a
  ld a,(INKIND)  ; kind wanted
  or a           ; a number wanted?
  jr z,INGNUM
  ld a,b         ; the key
  or a           ; none: ""
  ld hl,INKEY    ; its byte
  ld de,(INDEST)
  ld b,1         ; one byte
  jr nz,INGSTR
  ld a,(Route)   ; serial NUL is data
  or a
  jr nz,INGSTR
  ld b,0         ; or none

INGSTR:
  jp ST_MAKE     ; make the string

INGNUM:
  ld a,b         ; the key
  or a           ; none: 0
  jr z,INGVAL
  sub '0'        ; its digit value
  cp 10          ; a digit?
  jr nc,INGSYN

INGVAL:
  ld de,(INDEST)
  ld l,a
  ld h,0
  jp ipValue     ; A as f32

INGSYN:
  jp synErr

INQ:      DB    "? "
INQQ:     DB    "?? "
INREDOM:  DB    "?REDO FROM START"
          DB    13,10
INREDON   EQU   $-INREDOM
INXTRA:   DB    "?EXTRA IGNORED"
          DB    13,10
INXTRAN   EQU   $-INXTRA

; Shared console poll for GET and INKEY$.
getPoll:
  ld a,(KeyCount)
  or a
  jr z,keyFresh
  dec a
  ld (KeyCount),a
  ld c,a
  ld b,0
  ld a,(KeyBuf)
  ret z
  push hl
  ld hl,KeyBuf+1
  ld de,KeyBuf
  ldir
  pop hl
  ret
keyFresh:
  call rawPoll
  cp 3
  jp z,brStop
  ret
rawPoll:
  ld e,$FF
  ld c,6
  push ix
  push iy
  call 5
  pop iy
  pop ix
  ret
