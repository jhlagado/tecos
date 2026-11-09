; INPUT and GET. A line is read with
; BDOS function 10, which echoes the
; keys and the closing CR; INPUT adds
; the LF. Items are separated by commas
; and a quoted item may hold commas. Too
; few items ask for more with ??, extra
; ones are ignored with a message, a
; bad number or text after a quoted
; item restarts the statement with REDO
; FROM START, and a blank line abandons
; it. The imports are
; the console's print and context, the
; transfer module's error raise, the
; string module's ST_MAKE and ST_BYTE,
; and VAL's parser.

; Start an INPUT: print the B bytes at
; HL and ?, then read a line. The point
; it returns to is kept for a restart,
; and DE, the address just past the
; statement, is where a blank first line
; leaves to. Main registers change.

IN_START:
  xor a          ; no REDO pending
  ld (INRPEND),a
  ld (INPROMP),hl
  ld (INEXIT),de
  ld a,b         ; prompt length
  ld (INPLEN),a
  pop de         ; where items begin
  ld (INRET),de  ; resume point
  ld (INSP),sp   ; the stack there
  push de        ; back as it was
  call INASK
  jp INBLANK     ; abandon if blank

INASK:
  ld hl,(INPROMP)
  ld a,(INPLEN)  ; prompt length
  ld b,a
  or a           ; a prompt?
  call nz,RT_PRINT
  ld hl,INQ      ; "? "
  ld b,2         ; two bytes

INREAD:
  call RT_PRINT  ; the prompt mark
  ld a,80        ; longest line
  ld (INBUF),a   ; buffer maximum
  ld de,INBUF    ; the buffer
  ld c,10        ; read console buffer
  push ix        ; BDOS may use
  push iy
  call 5         ; read the line
  pop iy
  pop ix         ; restored
  ld hl,INLF     ; finish the line
  ld b,1         ; one byte
  call RT_PRINT  ; the LF
  ld hl,INBUF+1  ; the count
  ld a,(hl)      ; bytes typed
  inc hl         ; the text
  ld (INPTR),hl
  ld (INLEFT),a  ; bytes unread
  xor a          ; no item taken yet
  ld (INTAKEN),a
  ret            ; line read

; Read the next item into the slot at
; DE: an f32 when A is 0, a string when
; A is 2. A blank line at ?? is one
; empty item, 0 or "", as in the
; reference. Main registers change.

IN_ITEM:
  ld (INSLOT),de
  ld (INKIND),a  ; kind wanted
  call INRCHK    ; a REDO pending?
  ld a,(INTAKEN)
  or a           ; the first item?
  jr z,INITEM    ; no comma yet
  call INSKIP    ; A = next byte
  jr z,INMORE    ; the line is used up
  cp ','         ; the separator
  jr nz,INITEM
  call INADV     ; past it
  jr INITEM      ; the item

INMORE:
  ld hl,INQQ     ; "?? "
  ld b,3         ; three bytes
  call INREAD    ; a new line, which
                 ; may be one empty item

INITEM:
  ld a,1         ; items begin
  ld (INTAKEN),a
  call INSKIP    ; leading spaces go
  ld hl,(INPTR)  ; the item start
  ld (INTEXT),hl
  cp 34          ; quoted?
  jr z,INQUOTE
  ld b,0         ; its length

INUNQ:
  ld a,(INLEFT)  ; bytes unread
  cp b           ; line end?
  jr z,INUEND
  ld a,(hl)      ; next byte
  cp ','         ; item end
  jr z,INUEND
  inc hl         ; part of it
  inc b          ; its length
  jr INUNQ

INUEND:
  ld a,b         ; item length
  ld (INLEN),a
  call INTAKE    ; consume B bytes
  ld a,(INKIND)  ; kind wanted
  or a           ; a number wanted?
  jr nz,INSTR

; A number: the whole item must parse,
; trailing spaces aside.

  ld hl,(INTEXT)
  ld a,(INLEN)   ; item length
  ld b,a
  ld de,(INSLOT)
  ld c,0         ; ASCII signs
  call F32DEC    ; into the slot

INNUMSP:
  ld a,b         ; bytes left
  or a           ; all consumed?
  ret z
  ld a,(hl)      ; next byte
  cp 32          ; a trailing space
  jr nz,INRLATE
  inc hl         ; skip it
  dec b
  jr INNUMSP

INQUOTE:
  call INADV     ; past the quote
  ld hl,(INPTR)  ; quoted text
  ld (INTEXT),hl
  ld b,0         ; its length

INQLP:
  ld a,(INLEFT)  ; bytes unread
  cp b           ; line end?
  jr z,INQEND
  ld a,(hl)      ; next byte
  cp 34          ; closing quote
  jr z,INQEND
  inc hl         ; part of it
  inc b          ; its length
  jr INQLP

INQEND:
  ld a,b         ; text length
  ld (INLEN),a
  call INTAKE    ; consume the text
  call INSKIP    ; A = next byte
  cp 34          ; the closing quote?
  call z,INADV
  call INSKIP    ; then a comma or end
  jr z,INQOK
  cp ','
  jp nz,INREDO   ; anything else

INQOK:
  ld a,(INKIND)  ; kind wanted
  or a           ; a number wanted?
  jr z,INREDO

INSTR:
  ld hl,(INTEXT)
  ld a,(INLEN)   ; text length
  ld b,a
  ld de,(INSLOT)
  jp ST_MAKE     ; into string space

; Text after a number: as in the
; reference, the number is stored first
; and the next item or the statement's
; end restarts it.

INRLATE:
  ld a,1         ; a REDO is pending
  ld (INRPEND),a
  ret

; Restart a pending REDO. A changes.

INRCHK:
  ld a,(INRPEND)
  or a           ; pending?
  ret z
  xor a          ; taken now
  ld (INRPEND),a

; Restart the statement: say so, ask
; again and resume after IN_START.

INREDO:
  ld hl,INREDOM  ; REDO message
  ld b,INREDON
  call RT_PRINT  ; say so
  call INASK     ; ask again
  ld sp,(INSP)   ; discard frames
  ld hl,(INRET)  ; first item
  push hl        ; resume there

; A blank first line abandons the
; statement with every variable as it
; was: leave by the exit address.

INBLANK:
  ld a,(INLEFT)
  or a           ; blank?
  ret nz         ; items follow
  pop hl         ; not to the items
  ld hl,(INEXIT)
  jp (hl)        ; past the statement

; End an INPUT: anything left is EXTRA
; IGNORED.

IN_END:
  call INRCHK    ; a REDO pending?
  call INSKIP    ; A = next byte
  ret z          ; nothing left
  ld hl,INXTRA   ; the message
  ld b,INXTRAN
  jp RT_PRINT

; Skip spaces; return A at the next byte
; and Z at the line's end.

INSKIP:
  ld a,(INLEFT)  ; bytes unread
  or a           ; line end?
  ret z
  ld hl,(INPTR)  ; current byte
  ld a,(hl)
  cp 32          ; a space?
  jr nz,INSKNZ
  call INADV     ; skip a space
  jr INSKIP

INSKNZ:
  or a           ; NZ: not the end
  ret nz
  inc a          ; a zero byte is data
  ld a,0         ; A = 0
  ret

; Consume one byte, or B with INTAKE.

INADV:
  ld b,1         ; one byte

INTAKE:
  ld hl,(INPTR)  ; the cursor
  ld e,b
  ld d,0         ; B as a word
  add hl,de
  ld (INPTR),hl  ; moved on
  ld a,(INLEFT)  ; bytes unread
  sub b
  ld (INLEFT),a  ; fewer now
  ret            ; consumed

; GET: the next key, if any, into the
; slot at DE: a one-byte string, or ""
; when none, when A is 2; a digit's
; value, or 0 when none, when A is 0.
; Another key read as a number is
; SYNTAX. Main registers change.

IN_GET:
  ld (INSLOT),de
  ld (INKIND),a  ; kind wanted
  ld e,$FF       ; direct input
  ld c,6         ; direct console
  push ix        ; BDOS may use
  push iy
  call 5         ; poll for a key
  pop iy
  pop ix         ; restored
  ld (INKEY),a   ; the key or 0
  ld b,a
  ld a,(INKIND)  ; kind wanted
  or a           ; a number wanted?
  jr z,INGNUM
  ld a,b         ; the key
  or a           ; no key: empty
  ld hl,INKEY    ; its byte
  ld de,(INSLOT)
  ld b,1         ; one byte
  jr nz,INGSTR
  ld b,0         ; or none

INGSTR:
  jp ST_MAKE     ; make the string

INGNUM:
  ld a,b         ; the key
  or a           ; no key: 0
  jr z,INGVAL
  sub '0'        ; its digit value
  cp 10          ; a digit?
  jr nc,INGSYN

INGVAL:
  ld hl,(INSLOT)
  jp ST_BYTE     ; its value as f32

INGSYN:
  ld hl,(RT_CTX)
  ld de,INSYN    ; SYNTAX
  ld b,INSYNN    ; message length
  jp GORAIS      ; never returns

INQ:      DB    "? "
INQQ:     DB    "?? "
INLF:     DB    10
INREDOM:  DB    "?REDO FROM START"
          DB    13,10
INREDON   EQU   $-INREDOM
INXTRA:   DB    "?EXTRA IGNORED"
          DB    13,10
INXTRAN   EQU   $-INXTRA
INSYN:    DB    "?SYNTAX ERROR IN "
INSYNN    EQU   $-INSYN
INPROMP:  DW    0
INRET:    DW    0
INEXIT:   DW    0
INSP:     DW    0
INPTR:    DW    0
INTEXT:   DW    0
INSLOT:   DW    0
INPLEN:   DB    0
INLEFT:   DB    0
INLEN:    DB    0
INKIND:   DB    0
INTAKEN:  DB    0
INKEY:    DB    0
INRPEND:  DB    0
INBUF:    DS    82
