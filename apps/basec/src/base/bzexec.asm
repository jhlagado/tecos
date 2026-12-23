; BAZ's executor: it runs the program
; area line by line, each statement by
; its first token. Each line ends with
; a zero byte, which never appears
; where a token is expected.

; Output, errors and the exit are the
; compiled runtime's own, from BAZRT:
; the console's RT_PRINT, RT_EOL and
; column, the transfer module's error
; raise and RT_EXIT. So a program prints
; and fails under BAZ as it does when
; BAZC compiles it.

BZLADDR   EQU   $0D

; Run the program from its first line,
; with RST 1 to 5 claimed as a compiled
; program's START claims them, so the
; runtime's exits give them back. Never
; returns.

runProg:
  call RT_RSW    ; claim RST 1 to 5
  call varInit   ; the cells, zeroed
  call dtReset   ; READ from the start
  ld hl,(ProgBase) ; the first line

; Start the line whose header is at HL.
; A zero length ends the program. The
; context gets the line's number, for
; errors and ERL.

runLine:
  ld (CurLine),hl
  ld e,(hl)      ; its length
  inc hl
  ld d,(hl)
  ld a,d
  or e           ; the program's end?
  jp z,RT_EXIT   ; status 0
  inc hl         ; past the length
  ld e,(hl)
  inc hl
  ld d,(hl)      ; the line's number
  ld (RT_CTX),de
  ld a,(BrCount)
  dec a
  ld (BrCount),a
  call z,brCheck
  inc hl         ; the first token

; Run the statement at HL.

runStmt:
  ld a,(hl)      ; its first token
  or a           ; the line's end
  jp z,lineEnd
  cp BZVAR+6     ; LET, implied
  jp c,xLetV
  cp ':'         ; an empty statement
  jp z,runNext
  inc hl         ; past its token
  cp $80         ; not a statement's?
  jp c,notImpl
  cp $9A
  jr nc,runHigh

; The token's word in StmtTab, A kept.

  push hl        ; the source
  ld e,a
  ld d,0
  ld hl,StmtTab
  dec h
  add hl,de
  add hl,de
  ld e,(hl)      ; DE = the routine
  inc hl
  ld d,(hl)
  ex de,hl
  ex (sp),hl     ; HL = the source
  ret            ; into the routine

; Statements outside the jump table.

runHigh:
  cp $D7         ; RANDOM
  jp z,xrAnd
  cp $D6         ; RANDOMIZE
  jp z,xRandZ
  cp $CC         ; ELSE ends a THEN
  jp z,nextLine
  cp $CB         ; GO
  jp z,xGo
  cp $D2         ; CLS
  jp z,xcls
  cp $CF         ; OUT
  jp z,xOut
  cp $D5         ; RESUME
  jp z,xResume
  cp $D8         ; CALL
  jp z,xCall
  cp $9F
  jp z,xOpen
  cp $A0
  jp z,xClose
  cp $A1         ; GET
  jp z,xGet
  cp $DF         ; SWAP
  jp z,notImpl
  cp $A4
  jp c,notImpl
  jp synErr      ; anything else

; Past a colon to the next statement.

runNext:
  inc hl         ; past the colon
  jp runStmt     ; and on

; The next line follows this one.

lineEnd:
  inc hl         ; past zero to header
  jp runLine

; ELSE skips tokens still on the line.
nextLine:
  ld hl,(CurLine)
  ld e,(hl)      ; its length
  inc hl
  ld d,(hl)
  dec hl
  add hl,de      ; the next header
  jp runLine     ; and run it

; At the end of a statement, HL at what
; follows it: go on, end THEN's branch
; at an ELSE, or fail SYNTAX if
; anything else is there.

rstEnd:
  pop af         ; discard RST return
stmtEnd:
  ld a,(hl)      ; what follows
  or a           ; the line ends
  jr z,lineEnd
  cp ':'         ; or a colon
  jr z,runNext
  cp $CC         ; ELSE: THEN's end
  jr z,nextLine
  jp synErr      ; anything else

; GO, then TO: as GOTO.

xGo:
  ld a,(hl)      ; after GO
  cp $A4         ; TO
  jp nz,synErr   ; nothing else
  inc hl         ; past TO

; GOTO and its line. The first time, the
; line number becomes the line's
; address, in place, so later runs jump
; straight to it.

xGoto:
  call lineRef   ; HL = the line
  jp runLine     ; run it

; Take the line reference at HL: an
; address already found, or a whole
; number, which is found now and
; written over. Return HL at the line's
; header. A missing line is UNDEF'D
; STATEMENT. AF, BC and DE change.

lineRef:
  ld a,(hl)      ; the reference
  cp BZLADDR     ; found already?
  jr z,lrAddr
  cp BZNUM       ; one above 32767,
  jp z,lrText    ; kept as text
  cp BZINT       ; a line number?
  jp nz,unDefErr
  push hl        ; the reference
  inc hl
  ld e,(hl)      ; DE = the number
  inc hl
  ld d,(hl)
  call findLine  ; HL = its header
  jp c,unDefErr  ; not found
  ex de,hl       ; DE = the header
  pop hl         ; the reference
  ld (hl),BZLADDR
  inc hl
  ld (hl),e      ; the address
  inc hl
  ld (hl),d      ; high byte
  ex de,hl       ; HL = the header
  ret

lrAddr:
  inc hl
  ld a,(hl)      ; low byte
  inc hl
  ld h,(hl)      ; high byte
  ld l,a         ; HL = the header
  ret

; Find the line numbered DE. Return HL
; at its header and carry clear, or
; carry set when there is none. AF and
; BC change.

findLine:
  ld hl,(ProgBase)

flLoop:
  ld c,(hl)      ; its length
  inc hl
  ld b,(hl)
  ld a,b
  or c           ; the program's end?
  jr z,flNone
  inc hl
  ld a,(hl)      ; its number, low
  inc hl
  cp e           ; the same?
  jr nz,flNext
  ld a,(hl)      ; and high
  cp d           ; the same?
  jr nz,flNext
  dec hl         ; back to the header
  dec hl
  dec hl
  or a           ; found: carry clear
  ret

flNext:
  dec hl         ; back to the header
  dec hl
  dec hl
  add hl,bc      ; the next line
  jr flLoop      ; and on

flNone:
  scf            ; none
  ret

; PRINT: expressions, ; and , for now.
; A comma moves to the next 16-column
; zone. A newline follows unless ; or ,
; ends the list.

xPrint:
  call atEnd
  jr z,xpNl
  cp ';'         ; joins items
  jr z,xpSemi
  cp ','         ; the next zone
  jr z,xpComma
  cp $A3         ; TAB(
  jr z,xpTab
  cp $A6         ; SPC(
  jr z,xpTab
  rst $08        ; DE = its slot
  push hl
  call numTag
  or a           ; a number?
  jr z,xpNum
  ex de,hl       ; HL = the string
  ld b,(hl)      ; its length
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  ex de,hl       ; HL = its bytes
  inc b
  dec b          ; empty?
  call nz,ioPrint
  jr xpDrop      ; the slot freed

; A number, as BAZC's code prints it:
; the formatter's text, then a space
; written after it.

xpNum:
  ex de,hl       ; HL = the slot
  call F32FMT
  ld a,32
  ld (de),a
  inc b
  call ioPrint

xpDrop:
  pop hl
  rst $20        ; the slot freed
  jr xPrint      ; the next item

xpNl:
  push hl        ; RT_EOL loses it
  call ioEol    ; CR LF
  pop hl
  call ioReset
  rst $28        ; and on

;                ; or , then the end: no newline.

xpSemi:
  inc hl         ; past the ;

xpAfter:
  call atEnd
  jr nz,xPrint
  call ioReset
  rst $28

xpComma:
  inc hl         ; past the ,
  ld a,(RT_COL)  ; the column

xpZone:
  sub 16         ; within the zone
  jr nc,xpZone
  neg            ; spaces to its end
  ld b,a         ; the count

xpSpace:
  push bc
  push hl
  ld hl,Space    ; one space
  ld b,1
  call ioPrint
  pop hl
  pop bc
  djnz xpSpace   ; all of them
  jr xpAfter     ; what follows

; TAB(n) and SPC(n), n a checked byte,
; as BAZC's code has them: TAB moves to
; column n, printing nothing when PRINT
; is there or past it, and SPC prints n
; spaces. A semicolon is implied after
; either.

xpTab:
  push af        ; TAB or SPC
  inc hl         ; past it
  rst $08        ; DE = n
  call numWord   ; a number
  call chkByte   ; 0 to 255
  call close     ; its bracket
  ld a,(de)
  ld b,a         ; B = n
  rst $20
  pop af
  cp $A6         ; SPC?
  jr z,xpSpc
  ld a,(RT_COL)  ; the column
  sub b          ; at or past n?
  jr nc,xpAfter
  neg            ; the spaces to n
  ld b,a
  jr xpSpace

xpSpc:
  ld a,b
  or a           ; no spaces?
  jr z,xpAfter
  jr xpSpace     ; B of them

; LET, or a name that starts a
; statement: the name, =, and an
; expression stored in its cell, an
; integer through F32I16, which floors
; it and raises ILLEGAL QUANTITY out of
; range, as BAZC's code does.

xLetV:
  ld a,(hl)
  cp BZVAR+1
  jp z,xlIntF
  cp BZVAR+3
  jr nc,xlArr
  or a
  jp z,synErr
xlKind:
  ld b,a         ; the kind
  inc hl
  ld c,(hl)      ; its slot
  inc hl
  ld a,(hl)
  cp $B2         ; =
  jp nz,synErr
  inc hl         ; past =
  push bc        ; kind and slot
  rst $08        ; DE = the value
  pop bc
  push hl        ; source
  ld a,b
  cp BZVAR+2
  jr z,xlStr
  dec de
  ld a,(de)
  inc de
  dec a          ; string in numeric LET
  jp z,typeErr
  ld a,c
  rst $18
  ex de,hl
  ld a,b
  sub BZVAR
  call elSize
  call putValue
xlDone:
  pop hl         ; the source
  rst $20
  rst $28        ; and on

; A string: its descriptor copied to the
; variable's cell.

xlStr:
  call strTop
  ld a,c
  call strCell   ; HL = the cell
  ex de,hl       ; DE cell, HL value
  ld bc,3
  ldir           ; the descriptor
  jr xlDone

; HL payload, DE cell, C width.
; Carry marks an integer destination.
; BIT keeps carry across the tag test.

putValue:
  ld a,c
  cp 3
  dec hl
  bit 1,(hl)
  inc hl
  jr nz,putWord
  jp c,F32I16
putCopy:
  ld b,0
  ldir
  ret
putWord:
  jp nc,I16F32
  jr putCopy

; An array element: the subscripts, =
; and the value, then AR_ADR's element,
; as BAZC's code stores one, an integer
; through F32I16.

xlArr:
  cp BZVAR+4     ; an integer one
  jp z,xlAIntF

xlArrF:
  call arrHead
  ld a,(hl)
  cp $B2         ; =
  jp nz,synErr
  inc hl         ; past =
  pop af
  push de        ; the first
  push bc        ; the count
  push af        ; the kind
  rst $08        ; DE = the value
  pop af
  push af
  cp 2           ; a string?
  call z,strTop
  call nz,numWord
  ld (LetSrc),hl
  pop af
  pop bc         ; B = the count
  call elSize    ; C = the size
  pop de         ; the first
  pop hl         ; the cell
  push bc
  call AR_ADR    ; HL = the element
  pop bc
  call topPay    ; DE = the value
  ex de,hl       ; DE element
  call putValue
xlaEnd:
  ld hl,VStk     ; no values
  ld (RT_CTX+8),hl
  ld hl,(LetSrc)
  rst $28        ; and on

; DIM: each array and its bounds, made
; by the array module's AR_DIM.

arrHead:
  sub BZVAR+3    ; 0 f32, 1 int, 2 str
  cp 3           ; not an array?
  jp nc,synErr
  ld c,a
  inc hl
  ld a,(hl)      ; its slot
  inc hl
  pop de         ; return address
  push hl
  rst $18        ; HL = its cell
  ex (sp),hl     ; kept, HL = source
  ld a,c
  push af        ; the kind
  push de        ; return with kind
  jp subS        ; and cell stacked

xDim:
  ld a,(hl)
  call arrHead
  pop af
  call elSize    ; C = the size
  ex (sp),hl     ; HL = the cell
  call AR_DIM    ; made
  ld hl,VStk     ; no values
  ld (RT_CTX+8),hl
  pop hl         ; the source
  ld a,(hl)
  cp ','         ; another?
  jp nz,stmtEnd
  inc hl
  jr xDim

; IF: a false condition, a value of
; zero, skips to its ELSE, or to the
; next line. A true one runs THEN's
; line or statement, or GOTO's line.

xIfF32:
  rst $08
  ex de,hl       ; HL = payload
  dec hl
  ld a,(hl)
  inc hl
  or a
  jr z,ifFloat
  dec a
  jp z,typeErr
  ld a,(hl)      ; either byte set?
  inc hl
  or (hl)
  jr ifDrop
ifFloat:
  inc hl
  inc hl
  ld a,(hl)
  rla
  inc hl
  ld a,(hl)
  rla            ; exponent only
ifDrop:
  ex de,hl
  rst $20        ; dropSlot preserves A

xIfDec:
  or a           ; zero: false
  jr z,xIfFalse
  ld a,(hl)
  cp $89         ; GOTO
  jr z,xIfGoto
  cp $A7         ; THEN
  jp nz,synErr
xIfHit:
  inc hl
  ld a,(hl)
  cp BZINT       ; a line number?
  jp z,xGoto
  cp BZLADDR     ; or its address?
  jp z,xGoto
  cp BZNUM       ; or one as text?
  jp nz,runStmt  ; else a statement
  jp xGoto

xIfGoto:
  inc hl         ; past GOTO
  jp xGoto

; False: the ELSE at this depth, nested
; IFs counted, then its line or its
; statement; else the next line.

xIfFalse:
  ld b,0         ; IFs inside

xIfScan:
  ld a,(hl)
  or a           ; the line's end
  jp z,lineEnd
  cp $8B         ; an IF inside
  jr z,xiFin
  cp $CC         ; an ELSE
  jr z,xIfElse

xIfSkip:
  call tokSkip   ; past this token
  jr xIfScan

xiFin:
  inc b          ; one deeper
  jr xIfSkip

xIfElse:
  ld a,b
  or a           ; this IF's ELSE?
  jr z,xIfHit
  dec b          ; an inner one's
  jr xIfSkip

varInit:
  ld hl,CtA      ; clear after loading
  ld b,15
clrRegs:
  ld (hl),0
  inc hl
  djnz clrRegs
  ld hl,(PEnd)
  inc hl
  inc hl
  ld (VarBase),hl
  ld a,(nNum)
  ld e,a
  ld d,0
  add hl,de
  add hl,de
  add hl,de
  add hl,de
  ld (StrBase),hl
  ex de,hl
  ld a,(nStr)
  ld l,a
  ld h,0
  ld b,h
  ld c,l
  add hl,hl
  add hl,bc
  ld (StrLen),hl
  add hl,de
  ld (Varend),hl
  ld de,(VarBase)
  or a
  sbc hl,de
  ld b,h
  ld c,l
  ld hl,(Clip)
  ld (RT_CTX+12),hl
  ld de,(Varend)
  or a
  sbc hl,de
  jp c,outMem
  push hl        ; free after cells
  ld hl,(VarBase)
  ld a,b
  or c
  jr z,ctxInit
  ld (hl),0
  ld d,h
  ld e,l
  inc de
  dec bc
  ld a,b
  or c
  jr z,ctxInit
  ldir           ; replicate the zero
ctxInit:
  ld hl,VStk
  ld (RT_CTX+8),hl
  pop hl         ; DE at Varend
  ld bc,512      ; the frames' bytes
  ld a,h         ; free over 256
  cp 32          ; 8 KB or more?
  jr c,ctxHalf   ; no: 512
  ld b,4         ; yes: 1,024

ctxHalf:
  or a           ; clear borrow
  sbc hl,bc      ; room for them?
  jr c,ctxBoot   ; else all there is
  ex de,hl       ; HL = the cells' end
  add hl,bc      ; where frames end
  jr ctxReady
ctxBoot:
  ld hl,(Clip)
ctxReady:
  ld (RT_CTX+10),hl
  ld (RT_CTX+20),hl
  ld (RT_CTX+6),hl

  ret

; FOR stores the start in the control
; variable. xfPush saves the limit,
; step, line and position of the loop
; body in the frame for NEXT.

xFor:
  ld a,(hl)
  cp BZVAR       ; an f32
  jr z,xfKind
  cp BZVAR+1     ; or an integer
  jp nz,synErr   ; nothing else

xfKind:
  ld (ForKind),a
  inc hl
  ld a,(hl)      ; its slot
  inc hl
  push hl
  rst $18        ; HL = its cell
  ld (ForCell),hl
  pop hl
  ld a,(hl)
  cp $B2         ; =
  jp nz,synErr
  inc hl
  rst $08        ; DE = the start
  rst $10        ; an f32
  push hl
  ld hl,(ForCell)
  ex de,hl       ; DE cell, HL start
  ld a,(ForKind)
  cp BZVAR       ; an f32?
  jr nz,xfStI
  ld bc,4
  ldir           ; stored
  jr xfStD

xfStI:
  call F32I16    ; floored, stored

xfStD:
  pop hl
  rst $20
  ld a,(hl)
  cp $A4         ; TO
  jp nz,synErr
  inc hl
  rst $08        ; DE = the limit
  rst $10        ; an f32
  push hl
  ex de,hl
  ld de,limitF
  ld bc,4
  ldir
  pop hl
  rst $20
  ld de,0        ; STEP 1
  ld a,(hl)
  cp $A9         ; STEP?
  jp nz,xfPush
  inc hl
  rst $08        ; DE = the step
  rst $10        ; an f32

; DE points at the step value.

  jp xfPush
xNext:
  ld de,0        ; the newest loop
  ld a,(hl)
  cp BZVAR       ; a name?
  jr z,xnName
  cp BZVAR+1
  jr z,xnName
  call atEnd     ; or nothing
  jp nz,synErr
  jp xnCall

xnName:
  inc hl
  ld a,(hl)      ; its slot
  inc hl
  push hl
  rst $18        ; HL = its cell
  ex de,hl       ; DE = it
  pop hl

  jp xnCall
nextItem:
  ld hl,(NxPtr)
  ld a,(hl)
  cp ','         ; another name?
  jp nz,stmtEnd
  inc hl
  jr xNext

; Save the token after the destination
; and the current line for RETURN.

xGosub:
  push hl
  call tokSkip
  call subFrame
  pop hl
  jp xGoto
xOn:
  ld a,(hl)
  cp $D3         ; ON ERROR
  jp z,xOnErr
  rst $08        ; DE = the selector
  call numWord   ; a number
  call chkByte   ; 0 to 255
  ld a,(de)      ; its value
  push af
  rst $20
  pop af
  ld c,a         ; C = the selector
  ld a,(hl)
  inc hl         ; past the keyword
  cp $89         ; GOTO
  jr z,onGoto
  cp $8D         ; GOSUB
  jp nz,synErr
  call onPick    ; HL line, DE after
  ld a,h
  or l           ; none chosen?
  jr z,onNone
  push hl        ; the line chosen
  ex de,hl       ; return after it
  call subFrame
  pop hl
  jp xGoto       ; and the line

onGoto:
  call onPick    ; HL line, DE after
  ld a,h
  or l           ; one chosen?
  jp nz,xGoto

onNone:
  ex de,hl       ; after the list
  rst $28

; The list of lines at HL: HL the
; reference chosen by C, from 1, or 0
; for none, and DE after the list. A
; reference that is not a line is
; SYNTAX. AF, C, DE and HL change.

onPick:
  ld de,0        ; none chosen

onPLp:
  ld a,(hl)
  cp BZINT       ; a line number
  jr z,onPRef
  cp BZLADDR     ; or its address
  jr z,onPRef
  cp BZNUM       ; or one as text
  jp nz,synErr

onPRef:
  dec c          ; this one?
  jr nz,onPSkip
  ld d,h
  ld e,l         ; chosen

onPSkip:
  call tokSkip   ; past it
  ld a,(hl)
  cp ','         ; another?
  jr nz,onPEnd
  inc hl
  jr onPLp

onPEnd:
  ex de,hl       ; HL chosen, DE after
  ret

; RETURN resumes the newest GOSUB.

xReturn:
  call atEnd     ; nothing after it
  jp nz,synErr
  jp popSub

; Run-time errors, raised as BAZC's
; code raises them: HL the line, DE the
; message and B its length, then the
; transfer module's GORAIS, which
; prints it, or takes ON ERROR's path.

unDefErr:
  ld de,MsgUndef
  ld b,MSGUNDLN
  jr rtError     ; raise it

synErr:
  ld de,MsgSynt
  ld b,MSGSYNLN-10
  jr rtError

typeErr:
  ld de,MsgType
  ld b,MSGTYPLN
  jr rtError     ; raise it

outMem:
  ld de,MsgOutM
  ld b,MSGOUTLN
  jr rtError

notImpl:
  ld de,MsgNotI
  ld b,MSGNOTLN

rtError:
  set 7,b        ; append the suffix
  ld hl,(RT_CTX)
  jp GORAIS

          DB    8
MsgUndef: DB    "?UNDEF'D STATEMENT"
MSGUNDLN  EQU   $-MsgUndef
          DB    2
MsgSynt:  DB    "?SYNTAX ERROR IN "
MSGSYNLN  EQU   $-MsgSynt
          DB    0
MsgNotI:  DB    "?NOT IMPLEMENTED"
MSGNOTLN  EQU   $-MsgNotI
          DB    7
MsgOutM:  DB    "?OUT OF MEMORY"
MSGOUTLN  EQU   $-MsgOutM
          DB    13
MsgType:  DB    "?TYPE MISMATCH"
MSGTYPLN  EQU   $-MsgType
Space:    DB    " "
