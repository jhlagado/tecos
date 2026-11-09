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
; arguments; never returns.

NOMEM:
  ld de,MEMMSG

; Print DE and stop with status one; the
; vectors are not claimed yet.

EARLYERR:
  ld c,9         ; CP/M diagnostic text
  call 5
  ld de,1        ; failure return status
  jp FINISHX

; A loaded service holds a restart
; vector the compiler needs.

RSTBUSY:
  ld de,RSTMSG
  jr EARLYERR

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
; returns status one. Registers are
; disposable; this entry never returns.

ERROR:
  ld c,9         ; CP/M diagnostic text
  call 5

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

ERRDONE:
  ld de,1        ; failure return status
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
; Give back RST 1 to RST 6, then
; restore default DMA before setting
; TEC-OS return code 108, then jump to
; warm boot at zero. Never returns; no
; register or flag state survives as a
; caller result. No ROM warm-boot
; address is assumed.

FINISH:
  push de        ; keep exit status
  call RSTSWAP   ; the old vectors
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
  push bc        ; bytes left
  push hl        ; text cursor
  ld e,(hl)      ; next text byte
  ld c,2         ; console output
  call 5
  pop hl
  pop bc
  inc hl
  djnz CERROR    ; whole error text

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
  push hl        ; remaining value
  push bc        ; value and flag
  ld e,a         ; character to print
  ld c,2         ; console output
  call 5
  pop bc
  pop hl         ; caller state
  ret
