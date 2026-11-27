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
  call tedHook   ; TED.ERR on failure
  call RT_RSW    ; claim RST 1 to 5
  call rstSet    ; and point them here
  call varInit   ; the cells, zeroed
  call ctxInit   ; the context, frames
  call dtReset   ; READ from the start
  ld hl,(Prog)   ; the first line

; Start the line whose header is at HL.
; A zero length ends the program. The
; context gets the line's number, for
; errors and ERL.

runLine:
  ld e,(hl)      ; its length
  inc hl
  ld d,(hl)
  ld a,d
  or e           ; the program's end?
  jp z,RT_EXIT   ; status 0
  dec hl
  ld (CurLine),hl
  inc hl
  inc hl         ; past the length
  ld e,(hl)
  inc hl
  ld d,(hl)      ; the line's number
  ld (RT_CTX),de
  inc hl         ; the first token

; Run the statement at HL.

runStmt:
  ld a,(hl)      ; its first token
  or a           ; the line's end
  jp z,nextLine
  cp ':'         ; an empty statement
  jp z,runNext
  cp BZVAR+6     ; LET, implied
  jp c,xLetV
  inc hl         ; past its token
  cp $80         ; not a statement's?
  jp c,notImpl
  cp $A4         ; past the table?
  jr nc,runHigh

; The token's word in StmtTab, A kept.

  push hl        ; the source
  ld l,a
  ld h,0
  add hl,hl      ; two bytes each
  ld de,StmtTab
  add hl,de
  dec h          ; less 80h words
  ld e,(hl)      ; DE = the routine
  inc hl
  ld d,(hl)
  ex de,hl
  ex (sp),hl     ; HL = the source
  ret            ; into the routine

; The few statements from A4h, where
; the functions and operators begin.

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
  cp $DF         ; SWAP
  jp z,xSwap
  jp synErr      ; anything else

; Past a colon to the next statement.

runNext:
  inc hl         ; past the colon
  jp runStmt     ; and on

; The next line follows this one.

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

stmtEnd:
  ld a,(hl)      ; what follows
  or a           ; the line ends
  jr z,nextLine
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
  ld hl,(Prog)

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
  ld a,(hl)      ; the next item
  or a           ; the end: a newline
  jr z,xpNl
  cp ':'         ; the statement end
  jr z,xpNl
  cp $CC         ; or ELSE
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
  call nz,RT_PRINT
  jr xpDrop      ; the slot freed

; A number, as BAZC's code prints it:
; the formatter's text, then a space
; written after it.

xpNum:
  ex de,hl       ; HL = the slot
  call F32FMT    ; HL text, B length
  call RT_PRINT  ; HL after the text
  ld (hl),32     ; a space after it
  ld b,1
  call RT_PRINT

xpDrop:
  pop hl
  rst $20        ; the slot freed
  jr xPrint      ; the next item

xpNl:
  push hl        ; RT_EOL loses it
  call RT_EOL    ; CR LF
  pop hl
  rst $28        ; and on

; ; or , then the end: no newline.

xpSemi:
  inc hl         ; past the ;

xpAfter:
  ld a,(hl)      ; what follows
  or a           ; the line's end
  jp z,nextLine
  cp ':'         ; the statement's
  jp z,runNext
  cp $CC         ; ELSE ends it
  jp z,stmtEnd
  jr xPrint      ; another item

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
  call RT_PRINT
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
  ld a,(hl)      ; the name's kind
  cp BZVAR+2     ; a string?
  jr z,xlStr
  cp BZVAR+3     ; an array?
  jr nc,xlArr
  cp BZVAR       ; an f32
  jr z,xlKind
  cp BZVAR+1     ; an integer
  jp z,xlIntF
  jp synErr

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
  call numWord   ; a number
  pop bc
  push hl        ; the source
  ld a,c
  rst $18        ; HL = the cell
  ex de,hl       ; DE cell, HL value
  ld a,b
  cp BZVAR       ; an f32?
  jr nz,xlInt
  call topF32    ; a word made f32
  ld bc,4
  ldir           ; the value stored
  jr xlDone

xlInt:
  call topTag
  cp 2           ; a word?
  jr nz,xlIf32
  ldi            ; stored as it is
  ldi
  jr xlDone

xlIf32:
  call F32I16    ; floored, stored

xlDone:
  pop hl         ; the source
  rst $20
  rst $28        ; and on

; A string: its descriptor copied to the
; variable's cell.

xlStr:
  inc hl
  ld c,(hl)      ; its slot
  inc hl
  ld a,(hl)
  cp $B2         ; =
  jp nz,synErr
  inc hl         ; past =
  push bc
  rst $08        ; DE = the value
  call strTop    ; a string
  pop bc
  push hl        ; the source
  ld a,c
  call strCell   ; HL = the cell
  ex de,hl       ; DE cell, HL value
  ld bc,3
  ldir           ; the descriptor
  jr xlDone

; An array element: the subscripts, =
; and the value, then AR_ADR's element,
; as BAZC's code stores one, an integer
; through F32I16.

xlArr:
  cp BZVAR+4     ; an integer one
  jp z,xlAIntF

xlArrF:
  sub BZVAR+3    ; 0 f32, 1 int, 2 str
  cp 3           ; not an array?
  jp nc,synErr
  ld c,a
  inc hl
  ld a,(hl)      ; its slot
  inc hl
  push hl
  rst $18        ; HL = its cell
  ex (sp),hl     ; kept, HL = source
  ld a,c
  push af        ; the kind
  call subS      ; B, DE = the first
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
  ld a,c
  cp 2           ; an integer?
  jr z,xlaInt
  call topF32    ; a word made f32
  ld b,0         ; 4 or 3 bytes
  ldir           ; stored
  jr xlaEnd

xlaInt:
  call topTag
  cp 2           ; a word?
  jr nz,xlaIf
  ldi            ; stored as it is
  ldi
  jr xlaEnd

xlaIf:
  call F32I16    ; floored, stored

xlaEnd:
  ld hl,VStk     ; no values
  ld (RT_CTX+8),hl
  ld hl,(LetSrc)
  rst $28        ; and on

; DIM: each array and its bounds, made
; by the array module's AR_DIM.

xDim:
  ld a,(hl)
  sub BZVAR+3    ; 0 f32, 1 int, 2 str
  cp 3           ; not an array?
  jp nc,synErr
  ld c,a
  inc hl
  ld a,(hl)      ; its slot
  inc hl
  push hl
  rst $18        ; HL = its cell
  ex (sp),hl     ; kept, HL = source
  ld a,c
  push af        ; the kind
  call subS      ; B, DE = the first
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
  rst $08        ; DE = the value
  rst $10        ; a number
  push hl
  ex de,hl
  inc hl
  inc hl
  ld a,(hl)      ; its exponent's low
  rla            ; bit, into carry
  inc hl
  ld a,(hl)      ; and the rest
  rla            ; the exponent in A
  pop hl
  push af
  rst $20
  pop af

xIfDec:
  or a           ; zero: false
  jr z,xIfFalse
  ld a,(hl)
  cp $89         ; GOTO
  jr z,xIfGoto
  cp $A7         ; THEN
  jp nz,synErr
  inc hl         ; past THEN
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
  jp z,nextLine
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

xIfHit:
  inc hl         ; past ELSE
  ld a,(hl)
  cp BZINT       ; a line number?
  jp z,xGoto
  cp BZLADDR     ; or its address?
  jp z,xGoto
  cp BZNUM       ; or one as text?
  jp nz,runStmt  ; else a statement
  jp xGoto

; Set up the variable cells, zeroed:
; for each name used, four bytes from
; VarBase for a number and three from
; StrBase for a string. They go over the
; tokenizer, LoadBase to LoadEnd, when
; they fit, or else after the program.
; Varend is the image's end, below the
; stack. Main registers change.

varInit:
  ld a,(NNames)  ; the names used
  ld l,a
  ld h,0
  ld d,h
  ld e,l
  add hl,hl      ; three a name
  add hl,de
  ld (StrLen),hl
  add hl,de      ; and four more, for
  add hl,de      ; a number's cell
  add hl,de
  add hl,de
  ld (VarLen),hl
  ld b,h
  ld c,l         ; BC = their bytes
  ld hl,(PEnd)
  inc hl         ; past the end word
  inc hl
  ld (Varend),hl

; Over the tokenizer when it is still
; free and they fit, else after the
; tokens.

  push hl
  ld a,(LdFree)
  or a           ; the tokenizer free?
  scf            ; no: after the
  jr z,viFit     ; tokens
  ld hl,LoadEnd
  ld de,LoadBase
  or a           ; clear borrow
  sbc hl,de      ; its bytes
  sbc hl,bc      ; room for them?

viFit:
  pop hl         ; the tokens' end
  jr c,viAfter   ; no: after them
  ld hl,LoadBase

viAfter:
  ld (VarBase),hl
  ld a,(NNames)
  ld e,a         ; E = their count
  ld d,0         ; DE = the names
  add hl,de      ; four bytes a name
  add hl,de
  add hl,de      ; by the names'
  add hl,de
  ld (StrBase),hl
  ld de,(StrLen)
  add hl,de      ; past the strings'
  ex de,hl       ; DE = their end
  ld hl,(VarBase)
  ld bc,LoadBase
  or a           ; clear borrow
  sbc hl,bc      ; over the tokenizer?
  jr z,viRoom    ; yes: the end kept
  ld (Varend),de

viRoom:
  ld de,(Varend)
  ld hl,(VarBase)
  push hl        ; their start
  ld hl,(6)      ; the ceiling
  ld bc,-768     ; less the stack
  add hl,bc
  or a           ; clear borrow
  sbc hl,de      ; room for them?
  jp c,outMem
  pop hl
  ld bc,(VarLen)

viZero:
  ld a,b
  or c           ; all done?
  ret z
  ld (hl),0      ; zero
  inc hl
  dec bc
  jr viZero

; Set the context as a compiled START
; does: the ceiling, the strings' top
; 768 bytes below it, the image's end
; after the variable cells and no
; values. Then the control module's
; startup makes the frame arena there
; and returns through the RET at its
; CTAPP, and the string module learns
; its roots. Main registers change.

ctxInit:
  ld hl,$1234    ; RND's seed,
  ld (RT_CTX+24),hl
  ld hl,$5A4A    ; 5A4A1234h, as START
  ld (RT_CTX+26),hl
  ld hl,(6)      ; the ceiling
  ld (RT_CTX+16),hl
  ld de,-768     ; the stack's share
  add hl,de      ; its low end
  ld (RT_CTX+12),hl
  ld hl,(Varend)
  ld (RT_CTX+14),hl
  ld (RT_CTX+10),hl
  ld hl,VStk     ; no values
  ld (RT_CTX+8),hl

; A compiled program gives the frames
; 1,024 bytes, about 146 FOR and GOSUB
; frames. BAZ gives that when 8 KB or
; more are free above the cells, else
; 512, about 73: for the time of CT_BOOT
; the strings' low end is put where the
; frames end, so the control module
; takes no more.

  ld hl,(RT_CTX+12)
  push hl        ; the strings' top
  ld de,(Varend)
  or a           ; clear borrow
  sbc hl,de      ; the bytes free
  jr c,ctxBoot   ; none at all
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
  ld (RT_CTX+12),hl

ctxBoot:
  call CT_BOOT   ; frames, and back
  pop hl         ; the top again
  ld (RT_CTX+12),hl
  ld hl,(StrBase)
  ld de,(StrLen)
  ld bc,VStk     ; the slots' base
  jp ST_INIT     ; the roots

; FOR: the variable, =, the start, TO,
; the limit and an optional STEP. The
; start is stored, the limit handed to
; FORLIM, and the frame pushed by the
; runtime's FORPUSH, or FORPUSHI for an
; integer, as BAZC's code does. The
; body FORPUSH records is the code
; written in the nine bytes after FOR:
; LD HL with the statement's end, LD DE
; with this line and JP forRes, so NEXT
; resumes BAZ there.

xFor:
  ld (BodyAt),hl
  ld de,9
  add hl,de      ; the variable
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
  call FORLIM    ; kept by the runtime
  pop hl
  rst $20
  ld de,0        ; STEP 1
  ld a,(hl)
  cp $A9         ; STEP?
  jr nz,xfPush
  inc hl
  rst $08        ; DE = the step
  rst $10        ; an f32

; Write the body's code, then push the
; frame. FORPUSH takes its return as
; the body, and runs it.

xfPush:
  push de        ; the step or zero
  ld de,forRes
  call bodySet   ; the nine bytes
  ld hl,(ForCell)
  pop de         ; the step
  ld bc,(BodyAt)
  push bc        ; the body
  ld a,(ForKind)
  cp BZVAR       ; an f32?
  jp z,FORPUSH
  jp FORPUSHI    ; an integer

; Write at BodyAt: LD HL,HL, LD DE with
; this line's header, JP DE. Main
; registers change, but HL.

bodySet:
  push hl
  push de        ; the target
  ld de,(BodyAt)
  ex de,hl       ; HL at the bytes
  ld (hl),$21    ; LD HL,
  inc hl
  ld (hl),e      ; the token
  inc hl
  ld (hl),d
  inc hl
  ld (hl),$11    ; LD DE,
  inc hl
  ld de,(CurLine)
  ld (hl),e      ; this line
  inc hl
  ld (hl),d
  inc hl
  ld (hl),$C3    ; JP
  inc hl
  pop de         ; the target
  ld (hl),e
  inc hl
  ld (hl),d      ; the JP's target
  pop hl
  ret

; A frame's body, entered with HL at the
; token to resume at and DE at its
; line's header: no values held.

forRes:
  ld (CurLine),de
  push hl        ; the token
  ld hl,VStk
  ld (RT_CTX+8),hl
  pop hl
  rst $28        ; and on

; NEXT, with no name or a list of them:
; the runtime's FORNEXT for each, with
; the cell or zero. A loop still going
; jumps to its body; a finished one
; returns here.

xNext:
  ld de,0        ; the newest loop
  ld a,(hl)
  cp BZVAR       ; a name?
  jr z,xnName
  cp BZVAR+1
  jr z,xnName
  call atEnd     ; or nothing
  jp nz,synErr
  jr xnCall

xnName:
  inc hl
  ld a,(hl)      ; its slot
  inc hl
  push hl
  rst $18        ; HL = its cell
  ex de,hl       ; DE = it
  pop hl

xnCall:
  ld (NxPtr),hl  ; kept over FORNEXT
  ex de,hl       ; HL = cell or zero
  call xnFast    ; done: returns
  ld hl,(NxPtr)
  ld a,(hl)
  cp ','         ; another name?
  jp nz,stmtEnd
  inc hl
  jr xNext

; GOSUB: the nine bytes return to the
; token after the line, then the
; runtime's GSUBPUSH pushes the frame
; with that return and this line, and
; the line runs.

xGosub:
  ld (BodyAt),hl
  ld de,9        ; past them and the
  add hl,de      ; line, to return to
  call tokSkip   ; past the line
  ld de,forRes
  call bodySet   ; the nine bytes
  ld de,(RT_CTX)
  ld hl,(BodyAt)
  call CT_PSR    ; the frame
  ld hl,(BodyAt)
  ld de,9
  add hl,de      ; the line
  call lineRef   ; HL = its header
  jp runLine

; ON n GOTO or GOSUB a list of lines:
; n a checked byte, as BAZC's code has
; it, then the nth line, or the next
; statement when there is none. GOSUB
; returns after the list.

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
  ld (BodyAt),hl
  ld de,9
  add hl,de      ; the list
  call onPick    ; HL line, DE after
  ld a,h
  or l           ; none chosen?
  jr z,onNone
  push hl        ; the line chosen
  ex de,hl       ; return after it
  ld de,forRes
  call bodySet
  ld de,(RT_CTX)
  ld hl,(BodyAt)
  call CT_PSR    ; the frame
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

; RETURN: the runtime's RRETURN gives
; the newest GOSUB's return in HL.

xReturn:
  call atEnd     ; nothing after it
  jp nz,synErr
  call CT_RET    ; HL = the return
  jp (hl)        ; forRes, through it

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
  ld b,MSGSYNLN
  jr rtError     ; raise it

typeErr:
  ld de,MsgType
  ld b,MSGTYPLN
  jr rtError     ; raise it

outMem:
  ld de,MsgOutM
  ld b,MSGOUTLN
  jr rtError     ; raise it

notImpl:
  ld de,MsgNotI
  ld b,MSGNOTLN

rtError:
  ld hl,(RT_CTX)
  jp GORAIS      ; never returns

MsgUndef: DB    "?UNDEF'D STATEMENT"
          DB    " ERROR IN "
MSGUNDLN  EQU   $-MsgUndef
MsgSynt:  DB    "?SYNTAX ERROR IN "
MSGSYNLN  EQU   $-MsgSynt
MsgNotI:  DB    "?NOT IMPLEMENTED"
          DB    " ERROR IN "
MSGNOTLN  EQU   $-MsgNotI
MsgOutM:  DB    "?OUT OF MEMORY ERROR"
          DB    " IN "
MSGOUTLN  EQU   $-MsgOutM
MsgType:  DB    "?TYPE MISMATCH"
          DB    " ERROR IN "
MSGTYPLN  EQU   $-MsgType
Space:    DB    " "
Varend:   DW    0
LetSrc:   DW    0
VarLen:   DW    0
StrLen:   DW    0
CurLine:  DW    0
BodyAt:   DW    0
ForCell:  DW    0
NxPtr:    DW    0
ForKind:  DB    0
