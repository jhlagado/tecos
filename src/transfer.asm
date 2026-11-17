; GOTO, GO TO, GOSUB and RETURN. Each
; target line's address comes from the
; line table: pass 1 leaves a line not
; yet read as zero, and in pass 2 a
; missing line is UNDEF'D STATEMENT at
; compile time. A GOTO emits a JP to
; the target, three bytes. A GOSUB
; first emits nine more: LD HL with its
; continuation, LD DE,line and CALL to
; the control module's push of a
; seven-byte frame. The continuation is
; the code just after, 12 bytes on.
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

; GOSUB's frame push is in the control
; module, which needs the transfer
; module. A GOTO is a plain JP and
; needs neither.

XFER:
  ld a,(GSFLAG)
  or a           ; GOSUB?
  call nz,SETGO  ; the transfer module
  push hl        ; the source cursor
  call ONDEST    ; DE = the target
  jr GENXFER

; Compile GO, with HL after its token:
; only GO TO is taken, as GOTO, and GO
; followed by anything else is SYNTAX.
; Main registers change.

TRYGO:
  xor a          ; no frame
  ld (GSFLAG),a  ; 0 GOTO, 1 GOSUB
  push hl        ; as XFER keeps it
  rst $20
  cp $A4         ; the TO token
  jr nz,BADGO
  inc hl         ; past TO
  call ONDEST    ; DE = the target
  jr GENXFER

BADGO:
  jp SYNERR      ; GO without TO

; Emit the transfer, a JP straight to
; the target line's code. Pass 2 has
; every line's address, and a missing
; one is UNDEF'D STATEMENT here, so the
; jump needs no run-time check. GOSUB
; first pushes its frame. The stack
; holds the source cursor after the
; keyword.

GENXFER:
  ld (GODEST),de
  ld a,(GSFLAG)
  or a           ; GOTO: no frame
  jr z,XFERJUMP
  ld a,12
  call POSFWD    ; past both sequences
  rst $28        ; LD HL,continuation
  ld de,(NUMBER)
  call LDDEW     ; LD DE,this line
  ld a,$CD       ; CALL the frame push
  ld de,CT_PUSH
  call EMITCT

XFERJUMP:
  ld a,$C3       ; JP the target
  rst $08
  ld de,(GODEST)
  rst $10        ; its address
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
