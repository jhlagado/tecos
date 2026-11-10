; GOTO, GO TO, GOSUB and RETURN. Each
; target line's address comes from the
; line table: pass 1 leaves a line not
; yet read as zero, and in pass 2 a
; missing line is UNDEF'D STATEMENT at
; compile time. A GOTO emits nine
; bytes, LD HL,line, LD DE,target and
; JP to the transfer module's GOTO,
; which names the line in any fault.
; A GOSUB first emits nine more: LD HL
; with its continuation, LD DE,line and
; CALL to the control module's push of
; a seven-byte frame. The continuation
; is the code just after, 18 bytes on.
; RETURN calls the control module's
; RETURN, which gives that address in
; HL, and jumps to it.

; Compile GOTO, with HL after its token,
; or at a line number that stands for
; one, as after THEN. The rest of the
; line is not reached, so compiling
; resumes at the ELSE of an IF still
; open, or at the next line. Main
; registers change.

TRYGOTO:
  xor a          ; no frame
  ld (GSFLAG),a  ; 0 GOTO, 1 GOSUB
  jr XFER

; Compile GOSUB, with HL after its
; token. The frame is pushed before the
; jump, so a full control stack is
; OUT OF MEMORY first, as in the
; reference. RETURN resumes after the
; statement, at its first colon outside
; quotes. Main registers change.

TRYGSUB:
  ld a,1         ; push a frame
  ld (GSFLAG),a  ; 0 GOTO, 1 GOSUB

; The control module holds the push.

  ld (MODCTRL),a

; Shared by both: the source cursor
; after the keyword stays on the stack.

XFER:
  call SETGO     ; the transfer module
  push hl        ; the source cursor
  call GETDEST   ; DE = the target
  jr GENXFER

; Compile GO, with HL after its token:
; only GO TO is taken, as GOTO, and GO
; followed by anything else is SYNTAX.
; Main registers change.

TRYGO:
  xor a          ; no frame
  ld (GSFLAG),a  ; 0 GOTO, 1 GOSUB
  call SETGO     ; the transfer module
  push hl        ; as XFER keeps it
  rst $20
  cp $A4         ; the TO token
  jr nz,BADGO
  inc hl         ; past TO
  call GETDEST
  jr GENXFER

BADGO:
  jp SYNERR      ; GO without TO

; Return in DE the code address of the
; line whose number is at HL, with HL
; after it. No digits means line 0, as
; in the reference. A number above
; 63999 is SYNTAX. In pass 1 a line not
; yet read gives DE zero, and in pass 2
; a missing line is UNDEF'D STATEMENT.
; Main registers change.

GETDEST:
  rst $20
  cp '0'         ; a digit?
  jr c,DESTZERO
  cp '9'+1
  jr nc,DESTZERO
  call EDLINE    ; DE = the number
  jr c,DESTBAD
  jr DESTLOOK

DESTZERO:
  ld de,0        ; no digits: line 0

DESTLOOK:
  call LLOOKUP   ; HL = its code, or 0
  jr nc,DESTOK
  ld a,(PASS)
  cp 2           ; pass 2 has them all
  jp z,UNDERR

DESTOK:
  ex de,hl       ; DE = the target
  ret

DESTBAD:
  jp SYNERR      ; too large

; Emit the transfer. The stack holds the
; source cursor after the keyword.

GENXFER:
  ld (GODEST),de
  ld a,(GSFLAG)
  or a           ; GOTO: no frame
  jr z,XFERJUMP
  ld hl,(POS)
  ld de,18       ; past both sequences
  add hl,de
  ex de,hl       ; the continuation
  rst $28        ; LD HL,continuation
  ld de,(NUMBER)
  call LDDEW     ; LD DE,this line
  ld a,$CD       ; CALL the frame push
  ld de,CT_PUSH
  call EMITCT

XFERJUMP:
  ld de,(NUMBER)
  rst $28        ; LD HL,this line
  ld de,(GODEST)
  call LDDEW     ; LD DE,the target
  ld a,$C3       ; JP to the transfer
  ld de,GOTOADDR
  call EMITGO
  pop hl         ; the source cursor
  ld a,(GSFLAG)
  or a           ; GOTO: the rest is
  jr z,GOSKIP    ; not reached
  call TAILCOL   ; RETURN resumes here
  jp NEXTSTMT

; A GOTO ends its branch. Compiling
; resumes at the ELSE of an IF still
; open, or at the next line.

GOSKIP:
  ld a,(ELSDEP)
  or a           ; an IF awaits ELSE?
  jp z,SCAN
  call ELMATCH   ; HL at its ELSE
  jp z,STATEMEN
  jp SCAN        ; none on this line

; Compile RETURN, with HL after its
; token. Text after it in the statement
; is SYNTAX. Emit CALL to the control
; module's RETURN, which takes the
; frame, a RETURN WITHOUT GOSUB raised
; through the transfer module, then
; JP (HL) to the continuation. Any
; statements after it are compiled as
; usual although nothing reaches them.
; Main registers change.

TRYRET:
  ld a,1         ; the control module

; And the transfer module for its error.

  ld (MODCTRL),a
  ld (MODGO),a
  call SPENDST   ; the statement's end?
  jp nz,SYNERR   ; text after RETURN

RETGOOD:
  ld a,$CD       ; CALL its RETURN
  ld de,CT_RET
  call EMITCT
  ld a,$E9       ; JP (HL)
  rst $08
  jp NEXTSTMT

; Move HL to the end of the statement
; at HL: the first colon outside quotes,
; an ELSE or the line's end. Quoted
; text is ASCII, so it holds no ELSE
; token. AF, B and HL change.

TAILCOL:
  ld b,0         ; bit 0: in quotes

TAILBYTE:
  ld a,(hl)
  or a           ; the line's end
  ret z
  cp 34          ; a quote
  jr z,TAILQUOT
  cp $CC         ; ELSE ends it too
  ret z
  cp ':'
  jr nz,TAILNEXT
  bit 0,b        ; a colon outside
  ret z          ; quotes ends it

TAILNEXT:
  inc hl         ; the next byte
  jr TAILBYTE

TAILQUOT:
  ld a,b
  xor 1          ; in or out of quotes
  ld b,a
  jr TAILNEXT
