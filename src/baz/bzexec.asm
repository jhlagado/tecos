; BAZ's executor: it runs the program
; area line by line, each statement by
; its first token. Each line ends with
; a zero byte, which never appears
; where a token is expected.

; Output follows the compiled runtime's
; console: bytes go through BDOS 6, or
; function 2 for FFh, COLUMN counts the
; bytes since the last CR or LF, and the
; line wraps after the 80th. Errors
; print "?NAME ERROR IN n" and end with
; status 1, as a compiled program does.

BZLADDR   EQU   $0D

; Run the program from its first line.
; Never returns.

RUNPROG:
  ld hl,PROGBASE

; Start the line whose header is at HL.
; A zero length ends the program.

RUNLINE:
  ld e,(hl)      ; its length
  inc hl
  ld d,(hl)      ; DE = its length
  ld a,d
  or e           ; the program's end?
  jp z,EXITOK    ; none: the end
  dec hl
  ld (CURLINE),hl
  inc hl
  inc hl         ; past the length
  inc hl         ; past the number
  inc hl

; Run the statement at HL.

RUNSTMT:
  ld a,(hl)      ; the first token
  or a           ; the line's end
  jr z,NEXTLINE
  cp ':'         ; an empty statement
  jr z,RUNNEXT
  inc hl         ; past its token
  cp $99         ; PRINT
  jp z,XPRINT
  cp $89         ; GOTO
  jp z,XGOTO
  cp $CB         ; GO
  jp z,XGO
  cp $80         ; END
  jp z,EXITOK
  cp $90         ; STOP ends as END
  jp z,EXITOK
  jp NOTIMPL     ; not yet run by BAZ

; Past a colon to the next statement.

RUNNEXT:
  inc hl         ; past the colon
  jr RUNSTMT     ; and on

; The next line follows this one.

NEXTLINE:
  ld hl,(CURLINE)
  ld e,(hl)      ; its length
  inc hl
  ld d,(hl)      ; its length
  dec hl
  add hl,de      ; the next header
  jr RUNLINE     ; and run it

; At the end of a statement, HL at its
; last byte: go on, or fail SYNTAX if
; anything else follows.

STMTEND:
  ld a,(hl)      ; what follows
  or a           ; the line's end
  jr z,NEXTLINE  ; the line ends
  cp ':'         ; the next statement
  jr z,RUNNEXT   ; or a colon
  jp SYNERR      ; anything else

; GO, then TO: as GOTO.

XGO:
  ld a,(hl)      ; after GO
  cp $A4         ; TO
  jp nz,SYNERR
  inc hl         ; past TO

; GOTO and its line. The first time, the
; line number becomes the line's
; address, in place, so later runs jump
; straight to it.

XGOTO:
  call LINEREF   ; HL = the line
  jr RUNLINE     ; run it

; Take the line reference at HL: an
; address already found, or a whole
; number, which is found now and
; written over. Return HL at the line's
; header. A missing line is UNDEF'D
; STATEMENT. AF, BC and DE change.

LINEREF:
  ld a,(hl)      ; the reference
  cp BZLADDR     ; found already?
  jr z,LRADDR    ; an address
  cp BZINT       ; a line number?
  jp nz,SYNERR
  push hl        ; the reference
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = the number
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
  ld hl,PROGBASE

FLLOOP:
  ld c,(hl)      ; its length
  inc hl
  ld b,(hl)      ; BC = its length
  ld a,b
  or c           ; the program's end?
  jr z,FLNONE
  inc hl
  ld a,(hl)      ; its number, low
  inc hl
  cp e           ; the low byte?
  jr nz,FLNEXT   ; no
  ld a,(hl)      ; and high
  cp d           ; the high byte?
  jr nz,FLNEXT   ; no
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

; PRINT: strings, ; and , for now. A
; comma moves to the next 16-column
; zone. A newline follows unless ; or ,
; ends the list.

XPRINT:
  ld a,(hl)      ; the next item
  or a           ; the end: a newline
  jr z,XPNL
  cp ':'         ; the statement end
  jr z,XPNL
  cp $CC         ; ELSE
  jr z,XPNL      ; or ELSE
  cp ';'         ; joins items
  jr z,XPSEMI    ; a semicolon
  cp ','         ; the next zone
  jr z,XPCOMMA   ; a comma
  cp BZSTR       ; a string
  jp nz,NOTIMPL  ; expressions later
  inc hl         ; past the marker
  ld b,(hl)      ; its length
  inc hl         ; past the length
  call PRBYTES   ; its bytes
  jr XPRINT      ; the next item

XPNL:
  push hl        ; the BDOS loses it
  call PRNEW     ; CR LF
  pop hl
  jp STMTEND     ; and on

; ; or , then the end: no newline.

XPSEMI:
  inc hl         ; past the ;

XPAFTER:
  ld a,(hl)      ; what follows
  or a           ; the line's end
  jp z,NEXTLINE  ; the line ends
  cp ':'         ; the statement's
  jp z,RUNNEXT   ; the statement ends
  cp $CC         ; ELSE
  jp z,STMTEND   ; ELSE ends it
  jr XPRINT      ; another item

XPCOMMA:
  inc hl         ; past the ,
  ld a,(COLUMN)  ; the column

XPZONE:
  sub 16         ; within the zone
  jr nc,XPZONE
  neg            ; spaces to its end
  ld b,a         ; the count

XPSPACE:
  push bc
  push hl        ; the BDOS loses it
  ld a,' '
  call OUTBYTE   ; a space
  pop hl
  pop bc
  djnz XPSPACE   ; all of them
  jr XPAFTER     ; what follows

; Print the B bytes at HL, B may be
; zero. Return HL past them. Main
; registers change, but HL.

PRBYTES:
  ld a,b         ; the count
  or a           ; none?
  ret z          ; none

PRLOOP:
  push bc        ; the count
  push hl        ; the cursor
  ld a,(hl)      ; the byte
  call OUTBYTE   ; one byte
  pop hl
  inc hl         ; the next
  pop bc
  djnz PRLOOP
  ret

; Print CR LF. Main registers change,
; HL among them, as for OUTBYTE.

PRNEW:
  ld a,13        ; CR
  call OUTBYTE
  ld a,10        ; LF
  jr OUTBYTE     ; and LF

; Send byte A to the console. COLUMN
; counts the bytes since the last CR or
; LF, and after the 80th the line wraps
; with CR LF. Function 6 sends TAB as
; one byte, but takes FFh as a request
; for a key, so FFh goes through
; function 2. Main registers change.

OUTBYTE:
  ld (SAVCHAR),a
  ld e,a         ; the byte to send
  ld c,6         ; direct output
  cp $FF         ; FFh?
  jr nz,OUTCALL  ; no: function 6
  ld c,2         ; console output

OUTCALL:
  call 5         ; BDOS
  ld a,(SAVCHAR)
  cp 13          ; CR?
  jr z,COLZERO   ; a new line
  cp 10          ; LF?
  jr z,COLZERO
  ld a,(COLUMN)
  inc a          ; one more on the line
  cp 80          ; the screen is full?
  jr nc,WRAPLINE
  ld (COLUMN),a
  ret

WRAPLINE:
  ld e,13        ; CR
  ld c,6         ; direct output
  call 5
  ld e,10        ; LF
  ld c,6         ; direct output
  call 5

COLZERO:
  xor a          ; column 0
  ld (COLUMN),a
  ret

; Run-time errors: the message, then
; " ERROR IN " and the line, as BAZA's
; runtime prints them.

UNDEFERR:
  ld de,MSGUNDEF
  jr RTERROR     ; print and end

SYNERR:
  ld de,MSGSYNT  ; the message
  jr RTERROR     ; print and end

NOTIMPL:
  ld de,MSGNOTI  ; the message

; End a part-printed line, print "?",
; the $-ended name at DE, " ERROR IN "
; and the current line, then CR LF, and
; end with status 1.

RTERROR:
  push de        ; the message
  ld a,(COLUMN)  ; the column
  or a           ; mid-line?
  call nz,PRNEW
  ld a,'?'       ; the mark
  call OUTBYTE
  pop hl         ; the name

RTENAME:
  ld a,(hl)      ; a byte
  cp '$'         ; its end?
  jr z,RTEIN     ; its end
  push hl
  call OUTBYTE   ; one byte
  pop hl
  inc hl         ; the next
  jr RTENAME     ; and on

RTEIN:
  ld hl,MSGIN    ; " ERROR IN "
  ld b,10        ; ten bytes
  call PRBYTES
  ld hl,(CURLINE)
  inc hl         ; past the length
  inc hl         ; past the length
  ld e,(hl)
  inc hl
  ld d,(hl)      ; the line's number
  ex de,hl       ; HL = it
  call PRNUM     ; in decimal
  call PRNEW     ; CR LF
  ld de,1        ; failure
  jr EXITCODE    ; and end

; The program ends: status 0.

EXITOK:
  ld de,0        ; success

; Set the DMA back, give TEC-OS status
; DE and warm boot.

EXITCODE:
  push de        ; the status
  ld de,$0080    ; the DMA
  ld c,26        ; set the DMA address
  call 5         ; BDOS
  pop de         ; the status
  ld c,108       ; the return code
  call 5         ; BDOS
  jp 0           ; warm boot

; Print HL in decimal through OUTBYTE,
; without leading zeros. Main registers
; change.

PRNUM:
  ld de,DECBUF+5
  ld a,'$'       ; the end mark
  ld (de),a      ; the string's end

PRNLOOP:
  dec de         ; one place up
  push de
  ld e,10        ; the divisor
  call DIV16     ; HL / 10, A = rest
  pop de         ; the place
  add a,'0'      ; the digit
  ld (de),a      ; the digit
  ld a,h         ; the quotient
  or l           ; more digits?
  jr nz,PRNLOOP
  ex de,hl       ; HL = the first

PRNOUT:
  ld a,(hl)      ; a digit
  cp '$'         ; the end?
  ret z          ; the end
  push hl
  call OUTBYTE   ; one digit
  pop hl
  inc hl         ; the next
  jr PRNOUT      ; and on

MSGUNDEF: DB    "UNDEF'D STATEMENT$"
MSGSYNT:  DB    "SYNTAX$"
MSGNOTI:  DB    "NOT IMPLEMENTED$"
MSGIN:    DB    " ERROR IN "
CURLINE:  DW    0
COLUMN:   DB    0
SAVCHAR:  DB    0
