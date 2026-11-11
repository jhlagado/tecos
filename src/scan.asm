; The statement scanner. SCAN reads each
; source line, checks its number,
; tokenises its body and sends each
; statement to its compiler. PRINT, END,
; STOP and the separators between
; statements are compiled here, the
; others in their own files.

; A statement compiler starts with HL
; after its keyword, or at the name of
; an implied LET, and ends by jumping to
; NEXTSTMT with HL after the statement,
; or to POPNXT or XPEMPNX with that
; cursor on the stack. Its code follows
; GENCTX's record of the line and
; statement.

; Compile the lines of the open source
; up to its end, then return. Each line
; needs a number, 0 to 63999, above the
; one before, and a body. Its key and
; address go to the line table, and its
; body is tokenised in place. No body is
; SYNTAX, a number out of order is
; ORDERERR, and no number, or one past
; 63999, is SLICE. Main registers
; change.

SCAN:
  call READLINE

; An empty line needs no number: skip
; it, or stop at the end.

  ld a,(LINELEN)
  or a           ; empty or the end?
  jr nz,NONEMPTY
  ld a,(EOFLAG)
  or a           ; the end?
  ret nz
  jr SCAN

NONEMPTY:
  ld hl,LINEBUF
  call EDLINE    ; DE = the line number
  jp c,SLICE     ; none, or too big
  cp 2           ; only blanks?
  jr z,SCAN
  ld (NUMBER),de
  or a           ; no body?
  jp z,SYNERR
  ld bc,0        ; IDs restart per line
  ld (STMTID),bc
  xor a          ; no IF awaits an ELSE
  ld (ELSDEP),a
  push hl        ; keep first body byte
  ld a,(LINSEEN)
  or a           ; a line before it?
  jr z,FIRSTLIN  ; line 0 may be first

; The number must be above the last
; one: lower or equal is ORDERERR.

  ld hl,(NUMBER)
  ld de,(LASTLINE)
  or a           ; clear compare borrow
  sbc hl,de
  jp c,ORDERERR  ; lower
  ld a,h
  or l
  jp z,ORDERERR  ; the same number

FIRSTLIN:
  ld hl,(NUMBER)
  ld (LASTLINE),hl
  ld a,1         ; a line is recorded
  ld (LINSEEN),a
  pop hl
  push hl        ; LNOTE changes HL
  call LNOTE     ; the line's address
  pop hl
  call CRUNCH    ; tokenise the body
  rst $20
  or a           ; nothing but blanks?
  jp z,SLICE

; Dispatch a statement on its first
; byte. Bytes in a literal, REM or DATA
; stay as written, so they are never
; taken for keywords.

STATEMEN:
  rst $20
  or a           ; the line's end
  jr z,SCAN
  cp $8F         ; REM: skip the line
  jr z,SCAN
  call GENCTX    ; record BASIC location
  cp 'A'         ; a letter starts an
  jr c,STKEY     ; implied LET
  cp 'Z'+1
  jp c,TRYLET

STKEY:
  inc hl         ; past the token
  push hl        ; the source cursor
  ld hl,STTAB
  ld b,STTABN    ; the statements

STKLOOP:
  cp (hl)        ; this one's token?
  inc hl
  jp z,STKHIT
  inc hl         ; past its handler
  inc hl
  djnz STKLOOP
  pop hl         ; none: as it was

; From + to ABS, $AA to $B6, are the
; operators and first functions, which
; cannot start a statement: SYNTAX. The
; others are END, STOP or not taken.

  cp $AA         ; below +?
  jr c,STEND
  cp $B7         ; up to ABS?
  jp c,SYNERR

STEND:
  cp $90         ; STOP ends as END
  jr z,STENDS
  cp $80         ; END
  jp nz,SLICE

STENDS:
  call SPENDST   ; statement end?
  jp nz,SYNERR

; END and STOP jump to the runtime's
; exit, so code after them on the line
; is never reached.

GENSTOP:
  ld a,$C3       ; JP RT_EXIT
  ld de,RT_EXIT
  call EMITRT
  jp NEXTSTMT

; Compile a PRINT list, with HL after
; PRINT or ?. A literal is printed as
; written, and TAB(, SPC( and other
; items go to their compilers. A comma
; moves to the next zone, a semicolon or
; nothing joins items, and a newline
; follows unless a comma or semicolon
; ends the list. Jumps on to NEXTSTMT.
; Uses LITPTR and LITLEN. Main
; registers change.

PRINT:
  rst $20
  cp ';'         ; separator may trail
  jp z,SEMICOL
  cp ','         ; to the next zone
  jp z,COMMA
  or a
  jr z,NEWLINE
  cp ':'         ; end of this PRINT
  jr z,NEWLINE
  cp $CC         ; or ELSE
  jr z,NEWLINE
  cp $A3         ; TAB(
  jp z,PRTAB
  cp $A6         ; SPC(
  jp z,PRTAB
  cp ')'         ; ) starts no item
  jp z,SYNERR
  cp 34          ; a literal?
  jp nz,NPRINT   ; no: an expression
  ld (XPSOURCE),hl
  call QLIT
  push hl        ; after the literal
  call XPHASOP   ; an operator follows?
  pop hl
  jp nz,EXPRPNT  ; a string expression
  push hl
  call GENLIT    ; print it as written
  pop hl

; After an item: a separator, another
; item straight after it, or the end.

PRINTEND:
  rst $20
  cp ';'         ; no final newline yet
  jr z,SEMICOL
  cp ','         ; to the next zone
  jp z,COMMA
  cp '('         ; adjacent grouped item
  jr z,PRINT
  call ISFUNC    ; adjacent function
  jr c,PRINT

PRNOFUNC:
  cp 34          ; adjacent literal item
  jr z,PRINT
  cp $A3         ; adjacent TAB(
  jr z,PRINT
  cp $A6         ; adjacent SPC(
  jr z,PRINT
  cp 'A'         ; adjacent name
  jr c,PRINTSEP
  cp 'Z'+1
  jr c,PRINT

PRINTSEP:
  cp '.'         ; adjacent number
  jr z,PRINT
  cp '0'
  jr c,PRBOUND
  cp '9'+1       ; a digit?
  jr c,PRINT

PRBOUND:
  cp ')'         ; unmatched bracket
  jp z,SYNERR
  call ENDST     ; PRINT ends here?
  jp nz,SLICE

; The newline is printed as a two-byte
; literal, CR LF, from CRLF, which
; needs no source line.

NEWLINE:
  push hl        ; keep line boundary
  ld hl,CRLF
  ld (LITPTR),hl
  ld a,2         ; CR LF
  ld (LITLEN),a
  call GENLIT
  pop hl
  jr NEXTSTMT

SEMICOL:
  inc hl         ; past the semicolon

SEMIAFT:
  call SPENDST   ; statement end?
  jp nz,PRINT    ; no: the next item
  jr NEXTSTMT    ; yes: no newline

; Statement ends: release the slots,
; take back the saved source cursor,
; then go on to the next statement.

XPEMPNX:
  call XPEMPTY   ; release the slots

POPNXT:
  pop hl         ; the source cursor

NEXTSTMT:
  rst $20
  or a           ; next physical line
  jp z,SCAN
  cp $CC         ; ELSE is a statement
  jp z,STATEMEN
  cp ':'         ; next statement only
  jp nz,SLICE
  inc hl         ; skip the colon
  jp STATEMEN

; Read the name at HL as NAMEKEY does,
; but a byte that cannot start a name
; is SYNTAX.

NAMEKS:
  call NAMEKEY
  ret nc
  jp SYNERR

; Skip spaces at HL, then require the
; byte inline after the CALL and step
; past it. Any other byte is SYNTAX. A
; holds the byte. AF changes.

EXPECT:
  rst $20
  ex (sp),hl     ; HL = the byte wanted
  cp (hl)        ; the source's?
  inc hl         ; return past it
  ex (sp),hl
  jp nz,SYNERR
  inc hl         ; past the source byte
  ret

; Z when A ends a statement: the line's
; end, a colon or ELSE. SPENDST skips
; the spaces at HL first, leaving HL on
; the byte. AF changes.

SPENDST:
  rst $20

ENDST:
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

COMMA:
  inc hl         ; consume the comma
  push hl
  call SPRUN     ; the spaces
  ld a,$3A       ; LD A,(column)
  jr COMMAZ

; Emit the run of sixteen spaces that
; PRINT uses, once per program, with a
; JP over it, and set PRSPACE to its
; address. Main registers change.

SPRUN:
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

COMMASP:
  ld a,' '       ; one space
  rst $08
  djnz COMMASP
  ret

COMMAZ:
  ld de,RT_COL
  call EMITRT    ; LD A,(column)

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
  call EMITRT
  pop hl         ; source cursor
  jp SEMIAFT

; A statement's handler is entered with
; HL after its token, A the token, and
; nothing else.

STKHIT:
  ld e,(hl)      ; DE = its handler
  inc hl
  ld d,(hl)
  pop hl         ; after the token
  push de
  ret            ; to the handler

; Each statement's token and handler.

STTAB:
  DB $88
  DW TRYLET
  DB $89
  DW TRYGOTO
  DB $8B
  DW TRYIF
  DB $81
  DW TRYFOR
  DB $82
  DW TRYNEXT
  DB $86
  DW TRYDIM
  DB $83
  DW TRYDATA
  DB $87
  DW TRYREAD
  DB $8C
  DW TRYREST
  DB $85
  DW TRYINPUT
  DB $96
  DW TRYDEF
  DB $A1
  DW TRYGET
  DB $91
  DW TRYON
  DB $8D
  DW TRYGSUB
  DB $8E
  DW TRYRET
  DB $CB
  DW TRYGO
  DB $99
  DW PRINT
  DB $CC
  DW TRYELSE
  DB $D2
  DW TRYCLS
  DB $CF
  DW TRYOUT
  DB $D6
  DW TRYRANDZ
  DB $D7
  DW TRYRAND
  DB $D5
  DW TRYRESUM
  DB $97
  DW TRYPOKE
  DB $D8
  DW TRYCALL
  DB $92
  DW TRYWAIT
  DB $DF
  DW TRYSWAP
STTABN    EQU   ($-STTAB)/3
