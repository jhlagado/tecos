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
  call RT_RSW    ; claim RST 1 to 5
  ld hl,PROGBASE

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
  jp z,RT_EXIT
  cp $90         ; STOP ends as END
  jp z,RT_EXIT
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
  ld d,(hl)
  dec hl
  add hl,de      ; the next header
  jr RUNLINE     ; and run it

; At the end of a statement, HL at what
; follows it: go on, or fail SYNTAX if
; anything else is there.

STMTEND:
  ld a,(hl)      ; what follows
  or a           ; the line ends
  jr z,NEXTLINE
  cp ':'         ; or a colon
  jr z,RUNNEXT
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
  ld hl,PROGBASE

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
  cp $CC         ; or ELSE
  jr z,XPNL
  cp ';'         ; joins items
  jr z,XPSEMI
  cp ','         ; the next zone
  jr z,XPCOMMA
  cp BZSTR       ; a string
  jp nz,NOTIMPL  ; expressions later
  inc hl         ; past the marker
  ld b,(hl)      ; its length
  inc hl
  call RT_PRINT  ; its bytes
  jr XPRINT      ; the next item

XPNL:
  push hl        ; RT_EOL loses it
  call RT_EOL    ; CR LF
  pop hl
  jp STMTEND     ; and on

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
SPACE:    DB    " "
CURLINE:  DW    0
