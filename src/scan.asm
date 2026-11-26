; The statement scanner. scan reads each
; source line, checks its number,
; tokenises its body and sends each
; statement to its compiler. PRINT, END,
; STOP and the separators between
; statements are compiled here, the
; others in their own files.

; A statement compiler starts with HL
; after its keyword, or at the name of
; an implied LET, and ends by jumping to
; nextStmt with HL after the statement,
; or to popNxt or xpEmpnx with that
; cursor on the stack. Its code follows
; genCtx's record of the line and
; statement.

; Compile the lines of the open source
; up to its end, then return. Each line
; needs a number, 0 to 63999, above the
; one before, and a body. Its key and
; address go to the line table, and its
; body is tokenised in place. No body is
; SYNTAX, a number out of order is
; orderErr, and no number, or one past
; 63999, is slice. Main registers
; change.

scan:
  call readLine

; An empty line needs no number: skip
; it, or stop at the end.

  ld a,(LINELEN)
  or a           ; empty or the end?
  jr nz,nonempty
  ld a,(EOFLAG)
  or a           ; the end?
  ret nz
  jr scan

nonempty:
  ld hl,LINEBUF
  call edLine    ; DE = the line number
  jp c,slice     ; none, or too big
  cp 2           ; only blanks?
  jr z,scan
  ld (NUMBER),de
  or a           ; no body?
  jp z,synErr
  ld bc,0        ; IDs restart per line
  ld (STMTID),bc
  xor a          ; no IF awaits an ELSE
  ld (ELSDEP),a
  push hl        ; keep first body byte
  ld a,(LINSEEN)
  or a           ; a line before it?
  jr z,firstLin  ; line 0 may be first

; The number must be above the last
; one: lower or equal is orderErr.

  ld hl,(NUMBER)
  ld de,(LASTLINE)
  or a           ; clear compare borrow
  sbc hl,de
  jp c,orderErr  ; lower
  ld a,h
  or l
  jp z,orderErr  ; the same number

firstLin:
  ld hl,(NUMBER)
  ld (LASTLINE),hl
  ld a,1         ; a line is recorded
  ld (LINSEEN),a
  pop hl
  push hl        ; lNote changes HL
  call lNote     ; the line's address
  pop hl
  call CRUNCH    ; tokenise the body
  rst $20
  or a           ; nothing but blanks?
  jp z,slice

; Dispatch a statement on its first
; byte. Bytes in a literal, REM or DATA
; stay as written, so they are never
; taken for keywords.

statemen:
  rst $20
  or a           ; the line's end
  jr z,scan
  cp $8F         ; REM: skip the line
  jr z,scan
  call genCtx    ; record BASIC location
  cp 'A'         ; a letter starts an
  jr c,stKey     ; implied LET
  cp 'Z'+1
  jp c,tryLet

stKey:
  inc hl         ; past the token
  push hl        ; the source cursor
  ld hl,StTab
  ld b,STTABN    ; the statements

stkLoop:
  cp (hl)        ; this one's token?
  inc hl
  jp z,stkHit
  inc hl         ; past its handler
  inc hl
  djnz stkLoop
  pop hl         ; none: as it was

; From + to ABS, $AA to $B6, are the
; operators and first functions, which
; cannot start a statement: SYNTAX. The
; others are END, STOP or not taken.

  cp $AA         ; below +?
  jr c,stEnd
  cp $B7         ; up to ABS?
  jp c,synErr

stEnd:
  cp $90         ; STOP ends as END
  jr z,stEnds
  cp $80         ; END
  jp nz,slice

stEnds:
  call spendSt   ; statement end?
  jp nz,synErr

; END and STOP jump to the runtime's
; exit, so code after them on the line
; is never reached.

genStop:
  ld a,$C3       ; JP RT_EXIT
  ld de,RT_EXIT
  call emitRt
  jp nextStmt

; Compile a PRINT list, with HL after
; PRINT or ?. A literal is printed as
; written, and TAB(, SPC( and other
; items go to their compilers. A comma
; moves to the next zone, a semicolon or
; nothing joins items, and a newline
; follows unless a comma or semicolon
; ends the list. Jumps on to nextStmt.
; Uses LITPTR and LITLEN. Main
; registers change.

print:
  rst $20
  cp ';'         ; separator may trail
  jp z,semicol
  cp ','         ; to the next zone
  jp z,comma
  or a
  jr z,newline
  cp ':'         ; end of this PRINT
  jr z,newline
  cp $CC         ; or ELSE
  jr z,newline
  cp $A3         ; TAB(
  jp z,prTab
  cp $A6         ; SPC(
  jp z,prTab
  cp ')'         ; ) starts no item
  jp z,synErr
  cp 34          ; a literal?
  jp nz,nPrint   ; no: an expression
  ld (XPSOURCE),hl
  call qLit
  push hl        ; after the literal
  call xpHasOp   ; an operator follows?
  pop hl
  jp nz,exprPnt  ; a string expression
  push hl
  call genLit    ; print it as written
  pop hl

; After an item: a separator, another
; item straight after it, or the end.

printEnd:
  rst $20
  cp ';'         ; no final newline yet
  jr z,semicol
  cp ','         ; to the next zone
  jp z,comma
  cp '('         ; adjacent grouped item
  jr z,print
  call isFunc    ; adjacent function
  jr c,print

prNofUnc:
  cp 34          ; adjacent literal item
  jr z,print
  cp $A3         ; adjacent TAB(
  jr z,print
  cp $A6         ; adjacent SPC(
  jr z,print
  cp 'A'         ; adjacent name
  jr c,printSep
  cp 'Z'+1
  jr c,print

printSep:
  cp '.'         ; adjacent number
  jr z,print
  cp '0'
  jr c,prBound
  cp '9'+1       ; a digit?
  jr c,print

prBound:
  cp ')'         ; unmatched bracket
  jp z,synErr
  call endsT     ; PRINT ends here?
  jp nz,slice

; RST 4 prints CR LF. Keep the source
; cursor across emission.

newline:
  push hl        ; keep line boundary
  ld a,$E7       ; RST 4
  rst $08
  pop hl
  jr nextStmt

semicol:
  inc hl         ; past the semicolon

semiaft:
  call spendSt   ; statement end?
  jp nz,print    ; no: the next item
  jr nextStmt    ; yes: no newline

; Statement ends: release the slots,
; take back the saved source cursor,
; then go on to the next statement.

xpEmpnx:
  call xpEmpty   ; release the slots

popNxt:
  pop hl         ; the source cursor

nextStmt:
  rst $20
  or a           ; next physical line
  jp z,scan
  cp $CC         ; ELSE is a statement
  jp z,statemen
  cp ':'         ; next statement only
  jp nz,slice
  inc hl         ; skip the colon
  jp statemen

; Read the name at HL as nameKey does,
; but a byte that cannot start a name
; is SYNTAX.

nameKs:
  call nameKey
  ret nc
  jp synErr

; Skip spaces at HL, then require the
; byte inline after the CALL and step
; past it. Any other byte is SYNTAX. A
; holds the byte. AF changes.

expect:
  rst $20
  ex (sp),hl     ; HL = the byte wanted
  cp (hl)        ; the source's?
  inc hl         ; return past it
  ex (sp),hl
  jp nz,synErr
  inc hl         ; past the source byte
  ret

; Z when A ends a statement: the line's
; end, a colon or ELSE. spendSt skips
; the spaces at HL first, leaving HL on
; the byte. AF changes.

spendSt:
  rst $20

endsT:
  or a           ; the line's end?
  ret z
  cp ':'
  ret z
  cp $CC         ; ELSE
  ret

%include "SPACE.ASM"

; A comma moves to the next 16-column
; zone, as in Level II BASIC: it prints
; 16 - (column mod 16) spaces from a
; run of sixteen emitted once per
; program, and like a semicolon it
; suppresses the final newline. Main
; registers change.

comma:
  inc hl         ; consume the comma
  push hl
  call spRun     ; the spaces
  ld a,$3A       ; LD A,(column)
  jr commaZ

; Emit the run of sixteen spaces that
; PRINT uses, once per program, with a
; JP over it, and set PRSPACE to its
; address. Main registers change.

spRun:
  ld hl,(PRSPACE)
  ld a,h
  or l           ; spaces emitted yet?
  ret nz
  ld a,$C3       ; JP over the spaces
  rst $08
  ld hl,(POS)
  inc hl
  inc hl         ; after this word
  ld (PRSPACE),hl
  ld de,16       ; sixteen spaces
  add hl,de
  ex de,hl       ; DE = after them
  rst $10
  ld b,16        ; the spaces

commasP:
  ld a,' '       ; one space
  rst $08
  djnz commasP
  ret

commaZ:
  ld de,RT_COL
  call emitRt    ; LD A,(column)

; Emit SUB 16, the zone width, JR
; NC,back to SUB, four bytes back, NEG:
; spaces wanted, LD B,A, LD HL,spaces.

  rst $18
  DB 8,$D6,16,$30,$FC,$ED,$44,$47
  DB $21
  ld de,(PRSPACE)
  rst $10
  ld a,$CD       ; CALL counted print
  ld de,RT_PRINT
  call emitRt
  pop hl         ; source cursor
  jp semiaft

; A statement's handler is entered with
; HL after its token, A the token, and
; nothing else.

stkHit:
  ld e,(hl)      ; DE = its handler
  inc hl
  ld d,(hl)
  pop hl         ; after the token
  push de
  ret            ; to the handler

; Each statement's token and handler.

StTab:
  DB $88
  DW tryLet
  DB $89
  DW tryGoto
  DB $8B
  DW tryIf
  DB $81
  DW tryFor
  DB $82
  DW tryNext
  DB $86
  DW tryDim
  DB $83
  DW tryData
  DB $87
  DW tryRead
  DB $8C
  DW tryRest
  DB $85
  DW tryInput
  DB $96
  DW tryDef
  DB $A1
  DW tryGet
  DB $91
  DW tryOn
  DB $8D
  DW tryGsub
  DB $8E
  DW tryRet
  DB $CB
  DW tryGo
  DB $99
  DW print
  DB $CC
  DW tryElse
  DB $D2
  DW tryCls
  DB $CF
  DW tryOut
  DB $D6
  DW tryRandZ
  DB $D7
  DW tryRand
  DB $D5
  DW tryResum
  DB $97
  DW tryPoke
  DB $D8
  DW tryCall
  DB $92
  DW tryWait
  DB $DF
  DW trySwap
STTABN    EQU   ($-StTab)/3
