; The initial numbered-line parser.
; PRINT, END and transfers become fixed
; native templates. General expressions,
; general lowering and deferred
; historical errors remain
; implementation work; unsupported forms
; are diagnosed.

; Parse numbered lines from the open
; source and feed supported statements
; to EMIT. Return at EOF. Line numbers
; must ascend in the file; other
; unsupported forms terminate through
; SLICE. Uses line, number and literal
; state; changes AF, BC, DE and HL. BDOS
; can change other registers.

SCAN:
  call READLINE

; Empty physical lines do not need a
; BASIC line number.

  ld a,(LINELEN)
  or a           ; empty fragment or EOF

  jr nz,NONEMPTY
  ld a,(EOFLAG)  ; EOF stays latched
  or a           ; EOF without more text
  ret nz         ; no text left at EOF
  jr SCAN

; Read the BASIC line number before
; recognizing any statement keyword.

NONEMPTY:
  ld hl,LINEBUF
  call EDLINE    ; shared header parser
  jp c,SLICE
  cp 2           ; blank has no effect
  jr z,SCAN
  ld (NUMBER),de
  or a           ; bare line number
  jp z,SYNERR
  ld bc,0        ; IDs restart per line
  ld (STMTID),bc
  xor a          ; no IF awaits an ELSE
  ld (ELSDEP),a
  push hl        ; keep first body byte

; line 0 may be first
; prior line exists?

  ld a,(LINSEEN)
  or a           ; prior numbered line?
  jr z,FIRSTLIN  ; line 0 may be first

; BASIC line number
; canonical line key

  ld hl,(NUMBER)

; ascending slice order

  ld de,(LASTLINE)
  or a           ; clear compare borrow
  sbc hl,de      ; compare line order
  jp c,ORDERERR  ; descending source
  ld a,h
  or l           ; equal line is invalid
  jp z,ORDERERR  ; duplicate source line

FIRSTLIN:

; BASIC line number
; canonical line key

  ld hl,(NUMBER)

; ascending slice order

  ld (LASTLINE),hl
  ld a,1         ; first line recorded

; Remember that a numbered line exists.

  ld (LINSEEN),a
  pop hl
  push hl        ; line table uses HL
  call LNOTE
  pop hl
  call CRUNCH    ; transient token body
  rst $20
  or a
  jp z,SLICE     ; bare line not handled

; Dispatch historical token bytes. Raw
; REM/DATA/string bytes are never
; reconsidered as statement keywords.

STATEMEN:
  rst $20
  or a           ; physical line end
  jr z,SCAN
  cp $8F         ; REM has no effects
  jr z,SCAN
  call GENCTX    ; record BASIC location
  cp 'A'         ; implicit assignment
  jr c,STKEY
  cp 'Z'+1
  jp c,TRYLET

STKEY:
  inc hl         ; consume keyword token
  cp $88         ; explicit LET
  jp z,TRYLET
  cp $89         ; GOTO
  jp z,TRYGOTO
  cp $8B         ; IF
  jp z,TRYIF
  cp $81         ; FOR
  jp z,TRYFOR
  cp $82         ; NEXT
  jp z,TRYNEXT
  cp $86         ; DIM
  jp z,TRYDIM
  cp $83         ; DATA
  jp z,TRYDATA
  cp $87         ; READ
  jp z,TRYREAD
  cp $8C         ; RESTORE
  jp z,TRYREST
  cp $85         ; INPUT
  jp z,TRYINPUT
  cp $96         ; DEF
  jp z,TRYDEF
  cp $A1         ; GET
  jp z,TRYGET
  cp $91         ; ON
  jp z,TRYON
  cp $8D         ; GOSUB
  jp z,TRYGSUB
  cp $8E         ; RETURN
  jp z,TRYRET
  cp $CB         ; separated GO TO
  jp z,TRYGO
  cp $99         ; PRINT, including ?
  jr z,PRINT
  cp $CC         ; ELSE
  jp z,TRYELSE
  cp $D2         ; CLS
  jp z,TRYCLS
  cp $CF         ; OUT
  jp z,TRYOUT
  cp $D6         ; RANDOMIZE
  jp z,TRYRANDZ
  cp $D7         ; RANDOM
  jp z,TRYRAND
  cp $D5         ; RESUME
  jp z,TRYRESUM
  cp $97         ; POKE
  jp z,TRYPOKE
  cp $AA         ; expression operators
                 ; cannot start a stmt
  jr c,STEND
  cp $B7         ; operators/functions
  jp c,SYNERR

STEND:
  cp $90         ; STOP ends as END
  jr z,STENDS
  cp $80         ; END
  jp nz,SLICE

STENDS:
  call SPENDST   ; statement end?
  jp nz,SYNERR

; END transfers directly to runtime
; exit; later emitted code is
; unreachable.

GENSTOP:
  ld a,$C3       ; absolute runtime exit
  ld de,RT_EXIT  ; shared termination
  call EMITRT
  jp NEXTSTMT

; Compile a PRINT list with HL after its
; keyword or question mark. Literal text
; stays byte-exact; a semicolon
; suppresses the final newline, and a
; colon ends the list. Continues through
; NEXTSTMT rather than returning. Uses
; LITPTR and LITLEN; changes AF, BC, DE
; and HL.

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
  cp ')'         ; invalid primary
  jp z,SYNERR
  cp 34          ; literal or variable
  jp nz,NPRINT
  ld (XPSOURCE),hl
  call QLIT
  push hl        ; keep source boundary
  call XPHASOP   ; an operator follows?
  pop hl
  jp nz,EXPRPNT
  push hl        ; keep source boundary
  call GENLIT
  pop hl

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
  cp 'A'         ; adjacent scalar item
  jr c,PRINTSEP
  cp 'Z'+1       ; ASCII identifiers
  jr c,PRINT

PRINTSEP:
  cp '.'         ; adjacent numeric item
  jr z,PRINT
  cp '0'         ; next digit primary
  jr c,PRBOUND
  cp '9'+1
  jr c,PRINT

PRBOUND:
  cp ')'         ; keep printed prefix
  jp z,SYNERR
  call ENDST     ; PRINT ends here?
  jp nz,SLICE

; The generated newline uses the same
; counted literal template as user text.

NEWLINE:
  push hl        ; keep line boundary
  ld hl,CRLF

; This literal is static, so no source
; line lifetime is needed.

  ld (LITPTR),hl
  ld a,2         ; CR LF literal length
  ld (LITLEN),a  ; number of text bytes
  call GENLIT
  pop hl
  jr NEXTSTMT

SEMICOL:
  inc hl         ; consume the separator

SEMIAFT:
  call SPENDST   ; statement end?
  jp nz,PRINT
  jr NEXTSTMT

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

; NAMEKEY, with a bad first byte
; SYNTAX.

NAMEKS:
  call NAMEKEY
  ret nc
  jp SYNERR

; Skip spaces at HL, then require the
; byte after the CALL and step past it;
; any other is SYNTAX. A changes.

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
; spaces first.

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
; JP over it. Main registers change.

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
