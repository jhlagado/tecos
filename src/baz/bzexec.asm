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
; BAZA compiles it.

BZLADDR   EQU   $0D

; Run the program from its first line,
; with RST 1 to 5 claimed as a compiled
; program's START claims them, so the
; runtime's exits give them back. Never
; returns.

RUNPROG:
  call TEDHOOK   ; TED.ERR on failure
  call RT_RSW    ; claim RST 1 to 5
  call RSTSET    ; and point them here
  call VARINIT   ; the cells, zeroed
  call CTXINIT   ; the context, frames
  call DTRESET   ; READ from the start
  ld hl,(PROG)   ; the first line

; Start the line whose header is at HL.
; A zero length ends the program. The
; context gets the line's number, for
; errors and ERL.

RUNLINE:
  ld e,(hl)      ; its length
  inc hl
  ld d,(hl)
  ld a,d
  or e           ; the program's end?
  jp z,RT_EXIT   ; status 0
  dec hl
  ld (CURLINE),hl
  inc hl
  inc hl         ; past the length
  ld e,(hl)
  inc hl
  ld d,(hl)      ; the line's number
  ld (RT_CTX),de
  inc hl         ; the first token

; Run the statement at HL.

RUNSTMT:
  ld a,(hl)      ; its first token
  or a           ; the line's end
  jp z,NEXTLINE
  cp ':'         ; an empty statement
  jp z,RUNNEXT
  cp BZVAR+6     ; LET, implied
  jp c,XLETV
  inc hl         ; past its token
  cp $88         ; LET
  jp z,XLETV
  cp $86         ; DIM
  jp z,XDIM
  cp $87         ; READ
  jp z,XREAD
  cp $83         ; DATA
  jp z,XDATA
  cp $8C         ; RESTORE
  jp z,XREST
  cp $91         ; ON
  jp z,XON
  cp $85         ; INPUT
  jp z,XINPUT
  cp $A1         ; GET
  jp z,XGET
  cp $DF         ; SWAP
  jp z,XSWAP
  cp $D2         ; CLS
  jp z,XCLS
  cp $D6         ; RANDOMIZE
  jp z,XRANDZ
  cp $D7         ; RANDOM
  jp z,XRAND
  cp $97         ; POKE
  jp z,XPOKE
  cp $D5         ; RESUME
  jp z,XRESUME
  cp $96         ; DEF
  jp z,XDEF
  cp $CF         ; OUT
  jp z,XOUT
  cp $92         ; WAIT
  jp z,XWAIT
  cp $8B         ; IF
  jp z,XIF
  cp $CC         ; ELSE ends a THEN
  jp z,NEXTLINE
  cp $81         ; FOR
  jp z,XFOR
  cp $82         ; NEXT
  jp z,XNEXT
  cp $8D         ; GOSUB
  jp z,XGOSUB
  cp $8E         ; RETURN
  jp z,XRETURN
  cp $99         ; PRINT
  jp z,XPRINT
  cp $89         ; GOTO
  jp z,XGOTO
  cp $CB         ; GO
  jp z,XGO
  cp $80         ; END
  jp z,RT_EXIT
  cp $90         ; STOP ends as END
  jp z,RT_EXIT
  jp NOTIMPL     ; not yet run by BAZ

; Past a colon to the next statement.

RUNNEXT:
  inc hl         ; past the colon
  jp RUNSTMT     ; and on

; The next line follows this one.

NEXTLINE:
  ld hl,(CURLINE)
  ld e,(hl)      ; its length
  inc hl
  ld d,(hl)
  dec hl
  add hl,de      ; the next header
  jp RUNLINE     ; and run it

; At the end of a statement, HL at what
; follows it: go on, end THEN's branch
; at an ELSE, or fail SYNTAX if
; anything else is there.

STMTEND:
  ld a,(hl)      ; what follows
  or a           ; the line ends
  jr z,NEXTLINE
  cp ':'         ; or a colon
  jr z,RUNNEXT
  cp $CC         ; ELSE: THEN's end
  jr z,NEXTLINE
  jp SYNERR      ; anything else

; GO, then TO: as GOTO.

XGO:
  ld a,(hl)      ; after GO
  cp $A4         ; TO
  jp nz,SYNERR   ; nothing else
  inc hl         ; past TO

; GOTO and its line. The first time, the
; line number becomes the line's
; address, in place, so later runs jump
; straight to it.

XGOTO:
  call LINEREF   ; HL = the line
  jp RUNLINE     ; run it

; Take the line reference at HL: an
; address already found, or a whole
; number, which is found now and
; written over. Return HL at the line's
; header. A missing line is UNDEF'D
; STATEMENT. AF, BC and DE change.

LINEREF:
  ld a,(hl)      ; the reference
  cp BZLADDR     ; found already?
  jr z,LRADDR
  cp BZINT       ; a line number?
  jp nz,SYNERR   ; nor a number
  push hl        ; the reference
  inc hl
  ld e,(hl)      ; DE = the number
  inc hl
  ld d,(hl)
  call FINDLINE  ; HL = its header
  jp c,UNDEFERR  ; not found
  ex de,hl       ; DE = the header
  pop hl         ; the reference
  ld (hl),BZLADDR
  inc hl
  ld (hl),e      ; the address
  inc hl
  ld (hl),d      ; high byte
  ex de,hl       ; HL = the header
  ret

LRADDR:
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

FINDLINE:
  ld hl,(PROG)

FLLOOP:
  ld c,(hl)      ; its length
  inc hl
  ld b,(hl)
  ld a,b
  or c           ; the program's end?
  jr z,FLNONE
  inc hl
  ld a,(hl)      ; its number, low
  inc hl
  cp e           ; the same?
  jr nz,FLNEXT
  ld a,(hl)      ; and high
  cp d           ; the same?
  jr nz,FLNEXT
  dec hl         ; back to the header
  dec hl
  dec hl
  or a           ; found: carry clear
  ret

FLNEXT:
  dec hl         ; back to the header
  dec hl
  dec hl
  add hl,bc      ; the next line
  jr FLLOOP      ; and on

FLNONE:
  scf            ; none
  ret

; PRINT: expressions, ; and , for now.
; A comma moves to the next 16-column
; zone. A newline follows unless ; or ,
; ends the list.

XPRINT:
  ld a,(hl)      ; the next item
  or a           ; the end: a newline
  jr z,XPNL
  cp ':'         ; the statement end
  jr z,XPNL
  cp $CC         ; or ELSE
  jr z,XPNL
  cp ';'         ; joins items
  jr z,XPSEMI
  cp ','         ; the next zone
  jr z,XPCOMMA
  cp $A3         ; TAB(
  jr z,XPTAB
  cp $A6         ; SPC(
  jr z,XPTAB
  rst $08        ; DE = its slot
  push hl
  call TOPTAG
  or a           ; a number?
  jr z,XPNUM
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
  jr XPDROP      ; the slot freed

; A number, as BAZA's code prints it:
; the formatter's text, then a space
; written after it.

XPNUM:
  ex de,hl       ; HL = the slot
  call F32FMT    ; HL text, B length
  call RT_PRINT  ; HL after the text
  ld (hl),32     ; a space after it
  ld b,1
  call RT_PRINT

XPDROP:
  pop hl
  rst $20        ; the slot freed
  jr XPRINT      ; the next item

XPNL:
  push hl        ; RT_EOL loses it
  call RT_EOL    ; CR LF
  pop hl
  rst $28        ; and on

; ; or , then the end: no newline.

XPSEMI:
  inc hl         ; past the ;

XPAFTER:
  ld a,(hl)      ; what follows
  or a           ; the line's end
  jp z,NEXTLINE
  cp ':'         ; the statement's
  jp z,RUNNEXT
  cp $CC         ; ELSE ends it
  jp z,STMTEND
  jr XPRINT      ; another item

XPCOMMA:
  inc hl         ; past the ,
  ld a,(RT_COL)  ; the column

XPZONE:
  sub 16         ; within the zone
  jr nc,XPZONE
  neg            ; spaces to its end
  ld b,a         ; the count

XPSPACE:
  push bc
  push hl
  ld hl,SPACE    ; one space
  ld b,1
  call RT_PRINT
  pop hl
  pop bc
  djnz XPSPACE   ; all of them
  jr XPAFTER     ; what follows

; TAB(n) and SPC(n), n a checked byte,
; as BAZA's code has them: TAB moves to
; column n, printing nothing when PRINT
; is there or past it, and SPC prints n
; spaces. A semicolon is implied after
; either.

XPTAB:
  push af        ; TAB or SPC
  inc hl         ; past it
  rst $08        ; DE = n
  rst $10        ; a number
  call CHKBYTE   ; 0 to 255
  call CLOSE     ; its bracket
  ld a,(de)
  ld b,a         ; B = n
  rst $20
  pop af
  cp $A6         ; SPC?
  jr z,XPSPC
  ld a,(RT_COL)  ; the column
  sub b          ; at or past n?
  jr nc,XPAFTER
  neg            ; the spaces to n
  ld b,a
  jr XPSPACE

XPSPC:
  ld a,b
  or a           ; no spaces?
  jr z,XPAFTER
  jr XPSPACE     ; B of them

; LET, or a name that starts a
; statement: the name, =, and an
; expression stored in its cell, an
; integer through F32I16, which floors
; it and raises ILLEGAL QUANTITY out of
; range, as BAZA's code does.

XLETV:
  ld a,(hl)      ; the name's kind
  cp BZVAR+2     ; a string?
  jr z,XLSTR
  cp BZVAR+3     ; an array?
  jr nc,XLARR
  cp BZVAR       ; an f32
  jr z,XLKIND
  cp BZVAR+1     ; or an integer
  jp nz,SYNERR

XLKIND:
  ld b,a         ; the kind
  inc hl
  ld c,(hl)      ; its slot
  inc hl
  ld a,(hl)
  cp $B2         ; =
  jp nz,SYNERR
  inc hl         ; past =
  push bc        ; kind and slot
  rst $08        ; DE = the value
  rst $10        ; a number
  pop bc
  push hl        ; the source
  ld a,c
  rst $18        ; HL = the cell
  ex de,hl       ; DE cell, HL value
  ld a,b
  cp BZVAR       ; an f32?
  jr nz,XLINT
  ld bc,4
  ldir           ; the value stored
  jr XLDONE

XLINT:
  call F32I16    ; floored, stored

XLDONE:
  pop hl         ; the source
  rst $20
  rst $28        ; and on

; A string: its descriptor copied to the
; variable's cell.

XLSTR:
  inc hl
  ld c,(hl)      ; its slot
  inc hl
  ld a,(hl)
  cp $B2         ; =
  jp nz,SYNERR
  inc hl         ; past =
  push bc
  rst $08        ; DE = the value
  call STRTOP    ; a string
  pop bc
  push hl        ; the source
  ld a,c
  call STRCELL   ; HL = the cell
  ex de,hl       ; DE cell, HL value
  ld bc,3
  ldir           ; the descriptor
  jr XLDONE

; An array element: the subscripts, =
; and the value, then AR_ADR's element,
; as BAZA's code stores one, an integer
; through F32I16.

XLARR:
  sub BZVAR+3    ; 0 f32, 1 int, 2 str
  cp 3           ; not an array?
  jp nc,SYNERR
  ld c,a
  inc hl
  ld a,(hl)      ; its slot
  inc hl
  push hl
  rst $18        ; HL = its cell
  ex (sp),hl     ; kept, HL = source
  ld a,c
  push af        ; the kind
  call SUBS      ; B, DE = the first
  ld a,(hl)
  cp $B2         ; =
  jp nz,SYNERR
  inc hl         ; past =
  pop af
  push de        ; the first
  push bc        ; the count
  push af        ; the kind
  rst $08        ; DE = the value
  pop af
  push af
  cp 2           ; a string?
  call z,STRTOP
  call nz,NUMTOP
  ld (LETSRC),hl
  pop af
  pop bc         ; B = the count
  call ELSIZE    ; C = the size
  pop de         ; the first
  pop hl         ; the cell
  push bc
  call AR_ADR    ; HL = the element
  pop bc
  call TOPPAY    ; DE = the value
  ex de,hl       ; DE element
  ld a,c
  cp 2           ; an integer?
  jr z,XLAINT
  ld b,0         ; 4 or 3 bytes
  ldir           ; stored
  jr XLAEND

XLAINT:
  call F32I16    ; floored, stored

XLAEND:
  ld hl,VSTK     ; no values
  ld (RT_CTX+8),hl
  ld hl,(LETSRC)
  rst $28        ; and on

; DIM: each array and its bounds, made
; by the array module's AR_DIM.

XDIM:
  ld a,(hl)
  sub BZVAR+3    ; 0 f32, 1 int, 2 str
  cp 3           ; not an array?
  jp nc,SYNERR
  ld c,a
  inc hl
  ld a,(hl)      ; its slot
  inc hl
  push hl
  rst $18        ; HL = its cell
  ex (sp),hl     ; kept, HL = source
  ld a,c
  push af        ; the kind
  call SUBS      ; B, DE = the first
  pop af
  call ELSIZE    ; C = the size
  ex (sp),hl     ; HL = the cell
  call AR_DIM    ; made
  ld hl,VSTK     ; no values
  ld (RT_CTX+8),hl
  pop hl         ; the source
  ld a,(hl)
  cp ','         ; another?
  jp nz,STMTEND
  inc hl
  jr XDIM

; IF: a false condition, a value of
; zero, skips to its ELSE, or to the
; next line. A true one runs THEN's
; line or statement, or GOTO's line.

XIF:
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
  or a           ; zero: false
  jr z,XIFFALSE
  ld a,(hl)
  cp $89         ; GOTO
  jr z,XIFGOTO
  cp $A7         ; THEN
  jp nz,SYNERR
  inc hl         ; past THEN
  ld a,(hl)
  cp BZINT       ; a line number?
  jp z,XGOTO
  cp BZLADDR     ; or its address?
  jp nz,RUNSTMT  ; else a statement
  jp XGOTO

XIFGOTO:
  inc hl         ; past GOTO
  jp XGOTO

; False: the ELSE at this depth, nested
; IFs counted, then its line or its
; statement; else the next line.

XIFFALSE:
  ld b,0         ; IFs inside

XIFSCAN:
  ld a,(hl)
  or a           ; the line's end
  jp z,NEXTLINE
  cp $8B         ; an IF inside
  jr z,XIFIN
  cp $CC         ; an ELSE
  jr z,XIFELSE

XIFSKIP:
  call TOKSKIP   ; past this token
  jr XIFSCAN

XIFIN:
  inc b          ; one deeper
  jr XIFSKIP

XIFELSE:
  ld a,b
  or a           ; this IF's ELSE?
  jr z,XIFHIT
  dec b          ; an inner one's
  jr XIFSKIP

XIFHIT:
  inc hl         ; past ELSE
  ld a,(hl)
  cp BZINT       ; a line number?
  jp z,XGOTO
  cp BZLADDR     ; or its address?
  jp nz,RUNSTMT  ; else a statement
  jp XGOTO

; Step HL past the token there, with its
; operands. Only AF and HL change.

TOKSKIP:
  ld a,(hl)
  inc hl         ; past the token
  cp $81         ; FOR and GOSUB keep
  jr z,TSBODY    ; nine bytes after
  cp $8D
  jr z,TSBODY
  cp $96         ; DEF keeps 18
  jr z,TSDEF
  cp BZVAR       ; a name: its slot
  ret c
  cp BZINT       ; 01h to 07h
  jr c,TSONE
  jr z,TSTWO     ; a whole number
  cp BZLADDR     ; a line's address
  jr z,TSTWO
  cp BZSTR       ; 0Ah to 0Ch: a
  ret c          ; length and bytes
  cp BZNUM+1
  ret nc         ; any other byte
  push de
  ld e,(hl)      ; the length
  ld d,0
  inc hl
  add hl,de      ; past the bytes
  pop de
  ret

TSBODY:
  push de
  ld de,9        ; past the nine
  add hl,de
  pop de
  ret

TSDEF:
  push de
  ld de,18       ; past the eighteen
  add hl,de
  pop de
  ret

TSTWO:
  inc hl         ; two bytes

TSONE:
  inc hl         ; one byte
  ret

; Set up the variable cells, zeroed:
; for each name used, four bytes from
; VARBASE for a number and three from
; STRBASE for a string. They go over the
; tokenizer, LOADBASE to LOADEND, when
; they fit, or else after the program.
; VAREND is the image's end, below the
; stack. Main registers change.

VARINIT:
  ld a,(NSLOTS)  ; the names used
  ld l,a
  ld h,0
  ld d,h
  ld e,l
  add hl,hl      ; three a name
  add hl,de
  ld (STRLEN),hl
  add hl,de      ; and four more, for
  add hl,de      ; a number's cell
  add hl,de
  add hl,de
  ld (VARLEN),hl
  ld b,h
  ld c,l         ; BC = their bytes
  ld hl,(PEND)
  inc hl         ; past the end word
  inc hl
  ld (VAREND),hl

; Over the tokenizer when they fit,
; which only loading uses, else after
; the tokens.

  push hl
  ld hl,LOADEND
  ld de,LOADBASE
  or a           ; clear borrow
  sbc hl,de      ; its bytes
  sbc hl,bc      ; room for them?
  pop hl         ; the tokens' end
  jr c,VIAFTER   ; no: after them
  ld hl,LOADBASE

VIAFTER:
  ld (VARBASE),hl
  ld a,(NSLOTS)
  ld e,a         ; E = their count
  ld d,0         ; DE = the names
  add hl,de      ; four bytes a name
  add hl,de
  add hl,de      ; by the names'
  add hl,de
  ld (STRBASE),hl
  ld de,(STRLEN)
  add hl,de      ; past the strings'
  ex de,hl       ; DE = their end
  ld hl,(VARBASE)
  ld bc,LOADBASE
  or a           ; clear borrow
  sbc hl,bc      ; over the tokenizer?
  jr z,VIROOM    ; yes: the end kept
  ld (VAREND),de

VIROOM:
  ld de,(VAREND)
  ld hl,(VARBASE)
  push hl        ; their start
  ld hl,(6)      ; the ceiling
  ld bc,-768     ; less the stack
  add hl,bc
  or a           ; clear borrow
  sbc hl,de      ; room for them?
  jp c,OUTMEM
  pop hl
  ld bc,(VARLEN)

VIZERO:
  ld a,b
  or c           ; all done?
  ret z
  ld (hl),0      ; zero
  inc hl
  dec bc
  jr VIZERO

; Set the context as a compiled START
; does: the ceiling, the strings' top
; 768 bytes below it, the image's end
; after the variable cells and no
; values. Then the control module's
; startup makes the frame arena there
; and returns through the RET at its
; CTAPP, and the string module learns
; its roots. Main registers change.

CTXINIT:
  ld hl,$1234    ; RND's seed,
  ld (RT_CTX+24),hl
  ld hl,$5A4A    ; 5A4A1234h, as START
  ld (RT_CTX+26),hl
  ld hl,(6)      ; the ceiling
  ld (RT_CTX+16),hl
  ld de,-768     ; the stack's share
  add hl,de      ; its low end
  ld (RT_CTX+12),hl
  ld hl,(VAREND)
  ld (RT_CTX+14),hl
  ld (RT_CTX+10),hl
  ld hl,VSTK     ; no values
  ld (RT_CTX+8),hl

; BAZ gives the frames 512 bytes, about
; 73 FOR and GOSUB frames, where a
; compiled program has 1,024: for the
; time of CT_BOOT the strings' low end
; is put where those 512 bytes end, so
; the control module takes no more.

  ld de,(RT_CTX+12)
  push de        ; the strings' top
  ld hl,(VAREND)
  ld bc,512      ; the frames' bytes
  add hl,bc      ; where they end
  ex de,hl       ; DE = there
  or a           ; clear borrow
  sbc hl,de      ; room above them?
  jr c,CTXBOOT   ; else all there is
  ld (RT_CTX+12),de

CTXBOOT:
  call CT_BOOT   ; frames, and back
  pop hl         ; the top again
  ld (RT_CTX+12),hl
  ld hl,(STRBASE)
  ld de,(STRLEN)
  ld bc,VSTK     ; the slots' base
  jp ST_INIT     ; the roots

; FOR: the variable, =, the start, TO,
; the limit and an optional STEP. The
; start is stored, the limit handed to
; FORLIM, and the frame pushed by the
; runtime's FORPUSH, or FORPUSHI for an
; integer, as BAZA's code does. The
; body FORPUSH records is the code
; written in the nine bytes after FOR:
; LD HL with the statement's end, LD DE
; with this line and JP FORRES, so NEXT
; resumes BAZ there.

XFOR:
  ld (BODYAT),hl
  ld de,9
  add hl,de      ; the variable
  ld a,(hl)
  cp BZVAR       ; an f32
  jr z,XFKIND
  cp BZVAR+1     ; or an integer
  jp nz,SYNERR   ; nothing else

XFKIND:
  ld (FORKIND),a
  inc hl
  ld a,(hl)      ; its slot
  inc hl
  push hl
  rst $18        ; HL = its cell
  ld (FORCELL),hl
  pop hl
  ld a,(hl)
  cp $B2         ; =
  jp nz,SYNERR
  inc hl
  rst $08        ; DE = the start
  push hl
  ld hl,(FORCELL)
  ex de,hl       ; DE cell, HL start
  ld a,(FORKIND)
  cp BZVAR       ; an f32?
  jr nz,XFSTI
  ld bc,4
  ldir           ; stored
  jr XFSTD

XFSTI:
  call F32I16    ; floored, stored

XFSTD:
  pop hl
  rst $20
  ld a,(hl)
  cp $A4         ; TO
  jp nz,SYNERR
  inc hl
  rst $08        ; DE = the limit
  push hl
  ex de,hl
  call FORLIM    ; kept by the runtime
  pop hl
  rst $20
  ld de,0        ; STEP 1
  ld a,(hl)
  cp $A9         ; STEP?
  jr nz,XFPUSH
  inc hl
  rst $08        ; DE = the step

; Write the body's code, then push the
; frame. FORPUSH takes its return as
; the body, and runs it.

XFPUSH:
  push de        ; the step or zero
  ld de,FORRES
  call BODYSET   ; the nine bytes
  ld hl,(FORCELL)
  pop de         ; the step
  ld bc,(BODYAT)
  push bc        ; the body
  ld a,(FORKIND)
  cp BZVAR       ; an f32?
  jp z,FORPUSH
  jp FORPUSHI    ; an integer

; Write at BODYAT: LD HL,HL, LD DE with
; this line's header, JP DE. Main
; registers change, but HL.

BODYSET:
  push hl
  push de        ; the target
  ld de,(BODYAT)
  ex de,hl       ; HL at the bytes
  ld (hl),$21    ; LD HL,
  inc hl
  ld (hl),e      ; the token
  inc hl
  ld (hl),d
  inc hl
  ld (hl),$11    ; LD DE,
  inc hl
  ld de,(CURLINE)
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

FORRES:
  ld (CURLINE),de
  push hl        ; the token
  ld hl,VSTK
  ld (RT_CTX+8),hl
  pop hl
  rst $28        ; and on

; NEXT, with no name or a list of them:
; the runtime's FORNEXT for each, with
; the cell or zero. A loop still going
; jumps to its body; a finished one
; returns here.

XNEXT:
  ld de,0        ; the newest loop
  ld a,(hl)
  cp BZVAR       ; a name?
  jr z,XNNAME
  cp BZVAR+1
  jr nz,XNCALL

XNNAME:
  inc hl
  ld a,(hl)      ; its slot
  inc hl
  push hl
  rst $18        ; HL = its cell
  ex de,hl       ; DE = it
  pop hl

XNCALL:
  ld (NXPTR),hl  ; kept over FORNEXT
  ex de,hl       ; HL = cell or zero
  call FORNEXT   ; done: returns
  ld hl,(NXPTR)
  ld a,(hl)
  cp ','         ; another name?
  jp nz,STMTEND
  inc hl
  jr XNEXT

; GOSUB: the nine bytes return to the
; token after the line, then the
; runtime's GSUBPUSH pushes the frame
; with that return and this line, and
; the line runs.

XGOSUB:
  ld (BODYAT),hl
  ld de,12       ; past them and the
  add hl,de      ; line, to return to
  ld de,FORRES
  call BODYSET
  ld de,(RT_CTX)
  ld hl,(BODYAT)
  call CT_PSR    ; the frame
  ld hl,(BODYAT)
  ld de,9
  add hl,de      ; the line
  call LINEREF   ; HL = its header
  jp RUNLINE

; ON n GOTO or GOSUB a list of lines:
; n a checked byte, as BAZA's code has
; it, then the nth line, or the next
; statement when there is none. GOSUB
; returns after the list.

XON:
  ld a,(hl)
  cp $D3         ; ON ERROR
  jp z,XONERR
  rst $08        ; DE = the selector
  rst $10        ; a number
  call CHKBYTE   ; 0 to 255
  ld a,(de)      ; its value
  push af
  rst $20
  pop af
  ld c,a         ; C = the selector
  ld a,(hl)
  inc hl         ; past the keyword
  cp $89         ; GOTO
  jr z,ONGOTO
  cp $8D         ; GOSUB
  jp nz,SYNERR
  ld (BODYAT),hl
  ld de,9
  add hl,de      ; the list
  call ONPICK    ; HL line, DE after
  ld a,h
  or l           ; none chosen?
  jr z,ONNONE
  push hl        ; the line chosen
  ex de,hl       ; return after it
  ld de,FORRES
  call BODYSET
  ld de,(RT_CTX)
  ld hl,(BODYAT)
  call CT_PSR    ; the frame
  pop hl
  jp XGOTO       ; and the line

ONGOTO:
  call ONPICK    ; HL line, DE after
  ld a,h
  or l           ; one chosen?
  jp nz,XGOTO

ONNONE:
  ex de,hl       ; after the list
  rst $28

; The list of lines at HL: HL the
; reference chosen by C, from 1, or 0
; for none, and DE after the list. A
; reference that is not a line is
; SYNTAX. AF, C, DE and HL change.

ONPICK:
  ld de,0        ; none chosen

ONPLP:
  ld a,(hl)
  cp BZINT       ; a line number
  jr z,ONPREF
  cp BZLADDR     ; or its address
  jp nz,SYNERR

ONPREF:
  dec c          ; this one?
  jr nz,ONPSKIP
  ld d,h
  ld e,l         ; chosen

ONPSKIP:
  call TOKSKIP   ; past it
  ld a,(hl)
  cp ','         ; another?
  jr nz,ONPEND
  inc hl
  jr ONPLP

ONPEND:
  ex de,hl       ; HL chosen, DE after
  ret

; CLS: ESC [2J ESC [H, as BAZA's code
; prints, then column 0.

XCLS:
  push hl
  ld hl,CLSSEQ   ; the sequence
  ld b,CLSLEN
  call RT_PRINT
  xor a          ; column 0
  ld (RT_COL),a
  pop hl
  rst $28

; RANDOMIZE n seeds RND from n made
; negative, as BAZA's code does it, and
; RANDOMIZE alone is RANDOM.

XRANDZ:
  ld a,(hl)
  or a           ; the line's end?
  jr z,XRAND
  cp ':'         ; the statement's?
  jr z,XRAND
  cp $CC         ; ELSE?
  jr z,XRAND
  rst $08        ; DE = the seed
  rst $10        ; a number
  push hl
  ex de,hl       ; HL = it
  push hl
  inc hl
  inc hl
  inc hl         ; sign and exponent
  set 7,(hl)     ; made negative
  pop hl
  ld a,1         ; RND
  call RN_FN     ; seeded
  pop hl
  rst $20
  rst $28

; RANDOM: the R register mixed into the
; top byte of RND's state.

XRAND:
  ld a,r         ; a varying byte
  push hl
  ld hl,RT_CTX+27
  xor (hl)       ; mixed in
  ld (hl),a
  pop hl
  rst $28

; RETURN: the runtime's RRETURN gives
; the newest GOSUB's return in HL.

XRETURN:
  call CT_RET    ; HL = the return
  jp (hl)        ; FORRES, through it

; Run-time errors, raised as BAZA's
; code raises them: HL the line, DE the
; message and B its length, then the
; transfer module's GORAIS, which
; prints it, or takes ON ERROR's path.

UNDEFERR:
  ld de,MSGUNDEF
  ld b,MSGUNDLN
  jr RTERROR     ; raise it

SYNERR:
  ld de,MSGSYNT
  ld b,MSGSYNLN
  jr RTERROR     ; raise it

TYPEERR:
  ld de,MSGTYPE
  ld b,MSGTYPLN
  jr RTERROR     ; raise it

OUTMEM:
  ld de,MSGOUTM
  ld b,MSGOUTLN
  jr RTERROR     ; raise it

NOTIMPL:
  ld de,MSGNOTI
  ld b,MSGNOTLN

RTERROR:
  ld hl,(RT_CTX)
  jp GORAIS      ; never returns

MSGUNDEF: DB    "?UNDEF'D STATEMENT"
          DB    " ERROR IN "
MSGUNDLN  EQU   $-MSGUNDEF
MSGSYNT:  DB    "?SYNTAX ERROR IN "
MSGSYNLN  EQU   $-MSGSYNT
MSGNOTI:  DB    "?NOT IMPLEMENTED"
          DB    " ERROR IN "
MSGNOTLN  EQU   $-MSGNOTI
MSGOUTM:  DB    "?OUT OF MEMORY ERROR"
          DB    " IN "
MSGOUTLN  EQU   $-MSGOUTM
MSGTYPE:  DB    "?TYPE MISMATCH"
          DB    " ERROR IN "
MSGTYPLN  EQU   $-MSGTYPE
SPACE:    DB    " "
CLSSEQ:   DB    27,"[2J",27,"[H"
CLSLEN    EQU   $-CLSSEQ
VAREND:   DW    0
LETSRC:   DW    0
VARLEN:   DW    0
STRLEN:   DW    0
CURLINE:  DW    0
BODYAT:   DW    0
FORCELL:  DW    0
NXPTR:    DW    0
FORKIND:  DB    0
