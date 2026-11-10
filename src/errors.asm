; Fatal compiler diagnostics and
; cleanup. Keep the primary failure even
; when a close also fails. An owned
; temporary is named for recovery, not
; silently deleted. Every error path
; ends at warm boot.

; Reject an invalid invocation. No
; arguments; select the message for
; ERROR, which never returns. DE changes
; before ERROR takes over.

USAGE:
  ld de,USEMSG
  jr ERROR       ; no file opened yet

; Reject a compiler image above the TPA
; ceiling; the incoming stack is still
; in use. The workspace is not cleared
; yet and no file is open, so only the
; message is printed before FINISH. No
; arguments; never returns. THOR.ERR
; is written from page zero, since the
; workspace isn't there.

NOMEM:
  ld de,MEMMSG
  ld c,9         ; CP/M diagnostic text
  call 5
  ld hl,MEMMSG   ; THOR.ERR's record,
  ld c,MEMLEN    ; with no place
  call THORREC
  ld de,$FF00    ; failure return code
  jp FINISHX     ; nothing claimed yet

; Protect the existing final COM; do not
; replace it. No arguments; select the
; message for ERROR, which never
; returns. DE changes before ERROR takes
; over.

PROTECT:

  ld de,EXISTMSG
  jr ERROR       ; keep existing final

; Retain the file I/O failure as the
; primary diagnostic. No arguments;
; select the message for ERROR, which
; never returns. DE changes before ERROR
; takes over.

IOERR:
  ld de,IOMSG
  jr ERROR       ; keep first I/O cause

; Reject changed source or layout before
; publishing the temporary. No
; arguments; select the message for
; ERROR, which never returns. DE changes
; before ERROR takes over.

CHANGED:
  ld de,CHNGMSG
  jr ERROR       ; abandon publication

; Refuse an initial-slice size or
; arithmetic bound. No arguments; select
; the message for ERROR, which never
; returns. DE changes before ERROR takes
; over.

CAPACITY:
  ld de,CAPMSG
  jr ERROR       ; overflow is refused

; Reject a byte outside the source-text
; contract. No arguments; select the
; message for ERROR, which never
; returns. DE changes before ERROR takes
; over.

BADSRC:
  ld de,BADMSG
  jr ERROR       ; reject invalid text

; Diagnose a construct outside the
; implemented slice. No arguments;
; select the message for ERROR, which
; never returns. DE changes before ERROR
; takes over.

SLICE:

  ld de,SLICEMSG

  jr ERROR       ; incomplete slice

; Reject a line number that does not
; exceed the one before it. Source is
; compiled as written, not edited.

ORDERERR:
  ld de,ORDMSG   ; out-of-order line
  jr ERROR       ; never returns

; Terminate with the primary
; dollar-ended message at DE. Close
; owned source and temporary handles,
; reporting secondary close failures
; without losing that primary error.
; Name any owned temporary; never delete
; it silently. FINISH restores DMA and
; returns code FF00h. Registers are
; disposable; this entry never returns.

ERROR:
  call ERRPRE    ; THOR.ERR's place
  call ERRSTR    ; print and keep it

; defer close warning

  ld a,(FINFAIL)
  or a           ; prior close failure
  jr z,ERRSRC    ; no secondary warning
  ld de,FINWARN
  ld c,9         ; CP/M diagnostic text
  call 5

ERRSRC:

; source owned by us

  ld a,(SRCOPEN)
  or a           ; source still open
  jr z,ERRCLOSE
  ld de,SRCFCB
  ld c,16        ; BDOS close
  call BDOSFF    ; FFh is failure

; keep primary failure

  jr nz,ERRCLOSE
  ld de,SRCWARN
  ld c,9         ; CP/M diagnostic text
  call 5

ERRCLOSE:

; temporary still open

  ld a,(OUTOPEN)
  or a           ; temp still open
  jr z,ERRTEMP
  ld de,OUTFCB
  ld c,16        ; BDOS close
  call BDOSFF    ; FFh is failure
  jr nz,ERRTEMP  ; keep primary failure
  ld de,OUTWARN
  ld c,9         ; CP/M diagnostic text
  call 5

; Report the exact temporary that this
; run owns, including its type.

ERRTEMP:
  ld a,(OWNED)
  or a           ; current output owned?
  jr z,ERRDONE

; output recovery name

  ld hl,OUTFCB+1
  call REPORTMP  ; exact recovery name
  ld a,(BAKOWN)
  or a           ; the old COM put by?
  jr z,ERRDONE
  ld hl,BAKNAME+1
  call REPORTMP  ; where the old COM is

; FF00h, as TAS gives: under TEC-OS, as
; under CP/M 3, a code from FF00h to
; FFFEh is a failure, so the CCP skips
; a ! : piece after it. 1 is a success.

ERRDONE:
  ld de,$FF00    ; failure return code
  jr FINISH

; Report the owned 8.3 name at HL with a
; diagnostic prefix and newline. Caller
; selects only this run's owned files.
; Returns after printing; BDOS may
; change all registers. No file changes.

REPORTMP:
  push hl        ; keep recovery name
  ld de,TEMPMSG
  ld c,9         ; dollar-ended message
  call 5
  pop hl
  ld b,11        ; fixed base plus type

; Format the fixed eight-byte base and
; three-byte type with a separating dot.

ERRNAME:
  ld a,b
  cp 3           ; type after 8 bytes
  jr nz,ERRCHAR
  push bc
  push hl
  ld e,'.'
  ld c,2         ; one filename byte
  call 5
  pop hl
  pop bc

ERRCHAR:
  push bc
  push hl        ; name cursor survives
  ld e,(hl)
  ld c,2         ; one filename byte
  call 5
  pop hl
  pop bc
  inc hl
  djnz ERRNAME   ; exact recovery name
  ld de,ENDMSG
  ld c,9         ; CP/M diagnostic text
  call 5

  ret

; End the compiler with status in DE.
; Give back RST 1 to RST 6 and settle
; THOR.ERR, then restore DMA before
; setting
; TEC-OS return code 108, then jump to
; warm boot at zero. Never returns; no
; register or flag state survives as a
; caller result. No ROM warm-boot
; address is assumed.

FINISH:
  push de        ; keep exit status
  call RSTSWAP   ; the old vectors
  call THORDO    ; TED's THOR.ERR
  jr FINDMA

FINISHX:
  push de        ; keep exit status

FINDMA:
  ld de,$80
  ld c,26        ; select DMA record
  call 5
  pop de         ; then set that status
  ld c,108       ; TEC-OS return code
  call 5
  jp 0

; Exchange the six vectors with RSTIMG:
; the first call claims them and keeps
; the old bytes, the second puts those
; back. Main registers change.

RSTSWAP:
  ld hl,RSTIMG
  ld de,8        ; RST 1
  ld b,6

RSWVEC:
  ld c,3         ; JP and its target

RSWBYTE:
  ld a,(de)      ; vector byte
  push af
  ld a,(hl)      ; image byte
  ld (de),a
  pop af
  ld (hl),a      ; kept
  inc hl         ; next image byte
  inc de
  dec c          ; the next of three
  jr nz,RSWBYTE
  ld a,e
  add a,5        ; the next vector
  ld e,a
  djnz RSWVEC
  ret

; Report a BASIC error found while
; compiling (BZ-22): its BASIC error
; text and the line number, then the
; usual cleanup, so no program is
; published.
; Syntax, missing static targets, static
; type mismatches and oversized literals
; are found here; errors that depend on
; data stay at run time.

SYNERR:
  ld hl,CSYNMSG  ; ?SYNTAX ERROR IN
  ld b,CSYNLEN
  jr CERROR

UNDERR:
  ld hl,CUNDMSG  ; ?UNDEF'D STATEMENT
  ld b,CUNDLEN
  jr CERROR

TYPERR:
  ld hl,NTYMSG   ; ?TYPE MISMATCH
  ld b,NTYLEN
  jr CERROR

OVERR:
  ld hl,NOVMSG   ; ?OVERFLOW
  ld b,NOVLEN

; Print B text bytes from HL, then the
; line number and a newline through
; ERROR, which never returns.

CERROR:
  call ERRPRE    ; THOR.ERR's place

CERRLOOP:
  ld e,(hl)      ; next text byte
  call ERRCH     ; print and keep it
  inc hl
  djnz CERRLOOP  ; whole error text

; Then the line being compiled.

  ld hl,(NUMBER)
  call PRDEC     ; decimal line

; A source error leaves nothing worth
; recovering, so this run's temporary,
; claimed before pass2, is closed and
; erased. A failed erase keeps OWNED so
; that ERROR names the file.

  ld a,(OWNED)
  or a           ; temporary claimed?
  jr z,CERRDONE
  ld de,OUTFCB
  ld c,16        ; close it first
  call 5
  inc a          ; FFh is failure
  jr z,CERRDONE  ; ERROR reports it
  xor a
  ld (OUTOPEN),a
  ld de,OUTFCB
  ld c,19        ; erase this run's file
  call 5
  inc a          ; FFh is failure
  jr z,CERRDONE
  xor a
  ld (OWNED),a   ; nothing to report

CERRDONE:
  ld de,ENDMSG   ; newline
  jp ERROR

; Print HL, at most 65535, in decimal
; without leading zeros. Main registers
; change; BDOS may change the others.

PRDEC:
  ld b,0         ; no digit printed yet
  ld de,10000
  call PRDIG     ; ten thousands
  ld de,1000
  call PRDIG     ; thousands
  ld de,100
  call PRDIG     ; hundreds
  ld de,10
  call PRDIG     ; tens
  ld a,l         ; units remain
  add a,'0'      ; units always print
  jr PRCHAR

PRDIG:
  ld a,'0'-1     ; count subtractions

PRDLOOP:
  inc a
  or a           ; clear borrow
  sbc hl,de
  jr nc,PRDLOOP  ; digit not complete
  add hl,de      ; undo the extra one
  cp '0'         ; a zero digit?
  jr nz,PRDOUT
  ld c,a         ; keep the digit
  ld a,b
  or a           ; leading zero?
  ld a,c
  ret z          ; skip it

PRDOUT:
  ld b,1         ; later zeros print

PRCHAR:
  ld e,a         ; character to print
  jp ERRCH       ; HL and BC survive

; Print the character in E and keep it
; for THOR.ERR, up to the first line's
; LF, in SRCBUF, which no failure reads
; again. ERRQT set keeps it without
; printing. ERRLEN counts the bytes
; kept, with bit 7 set once the line
; ends. A changes; BC, DE, HL survive.

ERRCH:
  push hl
  push bc
  push de        ; the character
  ld a,(ERRQT)
  or a           ; only kept?
  ld c,2         ; console output
  call z,5
  pop de
  ld a,(ERRLEN)
  cp 126         ; full, or line ended
  jr nc,ERRCHX
  ld hl,SRCBUF
  ld c,a         ; bytes kept so far
  ld b,0
  add hl,bc
  ld (hl),e      ; kept
  inc a          ; one more
  ld b,a
  ld a,e
  cp 10          ; the line's end?
  ld a,b
  jr nz,ERRCHS
  or $80         ; nothing more kept

ERRCHS:
  ld (ERRLEN),a

ERRCHX:
  pop bc
  pop hl         ; the caller's
  ret

; Print and keep the dollar-ended text
; at DE. A and DE change.

ERRSTR:
  ld a,(de)
  cp '$'         ; its end
  ret z
  push de
  ld e,a         ; the character
  call ERRCH
  pop de
  inc de         ; the next
  jr ERRSTR

; Begin THOR.ERR's record with the place
; TED opens, NAME.BAS:line:1:, before
; the first error text. The line is the
; one in the file, from 1; the column is
; always 1. No line being read: no
; place. All registers survive but A.

ERRPRE:
  ld a,(ERRLEN)
  or a           ; text kept already?
  ret nz
  push hl
  push de        ; all kept
  push bc
  ld hl,(PHYSLN)
  ld a,h
  or l           ; reading a line?
  jr z,ERPDONE
  push hl        ; its number
  ld a,1         ; keep, don't print
  ld (ERRQT),a
  ld hl,SRCFCB+1
  ld b,11        ; name and type

; The name without its blanks, a dot
; before the type.

ERPNAME:
  ld a,b
  cp 3           ; the type next?
  ld e,'.'
  call z,ERRCH
  ld a,(hl)
  and $7F        ; no attribute bit
  ld e,a
  cp ' '         ; a blank pads it
  call nz,ERRCH
  inc hl         ; the next byte
  djnz ERPNAME
  ld e,':'       ; then the line
  call ERRCH
  pop hl
  call PRDEC     ; kept, not printed
  ld de,ERPTAIL  ; the column, 1
  call ERRSTR
  xor a          ; print again
  ld (ERRQT),a

ERPDONE:
  pop bc         ; the caller's
  pop de
  pop hl
  ret

; Settle THOR.ERR for TED at the end: a
; failure's record is the line ERRCH
; kept, a good compile has none.

THORDO:
  ld a,(ERRLEN)
  and $7F        ; bytes kept
  ld c,a
  ld hl,SRCBUF

; Settle THOR.ERR, only when THOR.SES is
; on the current drive. The old one goes
; unless it is read-only. HL is the new
; record's text and C its length, or 0
; for none: one record, the text then
; ^Z. It uses only the default FCB at
; 5Ch and the buffer at 80h, so it works
; before the workspace is cleared. BDOS
; statuses are not checked: the exit
; status says how it went. All
; registers change.

THORREC:
  push hl        ; the text
  push bc        ; its length
  ld hl,THORSES
  call THOPEN    ; Z: no session
  jr z,THDONE
  ld hl,THORERR
  call THOPEN
  jr z,THNEW     ; none to remove
  ld a,(DEFFCB+9)
  rlca           ; t1 bit 7: read-only
  jr c,THDONE    ; it stays
  ld de,DEFFCB
  ld c,19        ; delete the old one
  call 5

THNEW:
  pop bc
  pop hl
  ld a,c
  or a           ; a good compile?
  ret z
  ld de,DEFDMA
  ld b,0         ; BC = the length
  ldir           ; the text

THFILL:
  ld a,$1A       ; ^Z to the end
  ld (de),a
  inc de
  ld a,e
  or a           ; past FFh?
  jr nz,THFILL
  ld hl,THORERR
  call THNAME    ; a fresh FCB
  ld c,22        ; make THOR.ERR
  call 5
  ld de,DEFDMA
  ld c,26        ; the record's DMA
  call 5
  ld de,DEFFCB
  ld c,21        ; write it
  call 5
  ld de,DEFFCB
  ld c,16        ; close it
  jp 5

THDONE:
  pop bc
  pop hl         ; nothing to write
  ret

; Open the file named at HL in the
; default FCB. Z when it is absent. All
; registers change.

THOPEN:
  call THNAME
  ld c,15        ; BDOS open
  jp BDOSFF

; Copy the drive and 8.3 name at HL into
; a fresh default FCB. Returns DE at it.
; A, BC and HL change.

THNAME:
  ld de,DEFFCB
  ld bc,12       ; drive and 8.3 name
  ldir
  ld hl,DEFFCB
  call INITFCB   ; no inherited state
  ld de,DEFFCB
  ret
