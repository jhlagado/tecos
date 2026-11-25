; TED.ERR, for TED's run key, which
; chains BAZ NAME.BAS!TED. When TED.SES
; is on the current drive, BAZ deletes
; an old TED.ERR at the start and, if
; the program fails to load or stops
; with an error, writes the one record
; BAZA writes: NAME.BAS:line:1: and the
; message, then CR LF, the line being
; the one in the file, from 1. TED then
; opens the source there. A read-only
; TED.ERR is kept, and none is written.

; At the start: note a session, and
; delete an old TED.ERR. Main registers
; change.

TEDINIT:
  ld hl,TEDSES   ; the session file
  call TOPEN     ; Z: no session
  ret z
  ld hl,TEDERR   ; the error file
  call TOPEN     ; an old one?
  jr z,TION
  ld a,(TFCB+9)
  rlca           ; t1 bit 7: read-only
  ret c          ; kept, none written
  ld de,TFCB     ; the old one
  ld c,19        ; delete it
  call 5

TION:
  ld a,1         ; write one on failure
  ld (TEDON),a
  ret

; With a session, put BAZ between the
; runtime and its failure: its error
; raise first records the message and
; line, and its failure exit writes
; TED.ERR. The four bytes the jump
; covers run from RAISE0. Main
; registers change.

TEDHOOK:
  ld a,(TEDON)
  or a           ; a session?
  ret z
  ld hl,GORAIS   ; the raise
  ld de,RAISE0   ; its first bytes
  ld bc,4        ; whole instructions
  ldir
  ld a,$C3       ; JP
  ld (GORAIS),a  ; jumps to BAZ
  ld hl,BZRAISE
  ld (GORAIS+1),hl
  ld (RT_FAIL),a
  ld hl,BZFAIL   ; as does the exit
  ld (RT_FAIL+1),hl
  ret

; The error raise: keep the line, the
; message and its length, then raise.

BZRAISE:
  ld (ERRLN),hl  ; the line
  ld (ERRMSG),de
  ld a,b         ; the length
  ld (ERRMLEN),a
  jp RAISE0      ; as the runtime has it

; The failure exit, after the message is
; printed: give back RST 1 to 5, which
; RT_FAIL's first instruction does,
; write TED.ERR for the error kept, and
; go on with the rest of RT_FAIL. Never
; returns.

BZFAIL:
  call RT_RSW    ; RST 1 to 5 back
  ld hl,(ERRMSG)
  ld a,h
  or l           ; an error kept?
  jr z,BFEXIT
  ld de,(ERRLN)  ; the BASIC line
  call PHYSFIND  ; HL = its file line
  ld de,$80      ; the record
  ld a,h
  or l           ; found?
  call nz,TEDPLACE
  ld hl,(ERRMSG)
  ld a,(ERRMLEN)
  ld c,a
  ld b,0         ; BC = its length
  ldir           ; the message
  ld hl,(ERRLN)  ; the line again
  call WDEC      ; and its line
  ld a,13        ; CR LF
  ld (de),a
  inc de         ; then LF
  ld a,10
  ld (de),a
  inc de
  ld a,e         ; past the record's
  sub $80        ; the length
  ld c,a
  call TEDPUT

BFEXIT:
  jp RT_FAIL+3   ; status 1, warm boot

; A load error: the message at HL, up
; to its $, after the place when a line
; is being read. Main registers change.

TEDLOAD:
  ld de,$80      ; the record
  push hl
  ld hl,(PHYS)   ; the file line
  ld a,h
  or l           ; reading a line?
  call nz,TEDPLACE
  pop hl

TLCOPY:
  ld a,(hl)
  cp '$'         ; its end?
  jr z,TLDONE
  ld (de),a      ; a byte of it
  inc de         ; on
  inc hl         ; the next byte
  jr TLCOPY

TLDONE:
  ld a,e
  sub $80        ; the length
  ld c,a

; Write TED.ERR: its record is the C
; bytes at 0080h, then ^Z, as BAZA
; writes it. Nothing without a session.
; BDOS statuses are not checked. Main
; registers change.

TEDPUT:
  ld a,(TEDON)
  or a           ; a session?
  ret z
  ld a,c
  add a,$80      ; the text's end
  ld l,a
  ld h,0         ; HL in the record

TPFILL:
  ld (hl),$1A    ; ^Z to the end
  inc l          ; the next byte
  jr nz,TPFILL   ; up to 0100h
  ld hl,TEDERR
  call TNAME     ; a fresh FCB
  ld c,22        ; make TED.ERR
  call 5
  ld de,$80      ; the record
  ld c,26        ; the record's DMA
  call 5
  ld de,TFCB     ; the file
  ld c,21        ; write it
  call 5
  ld de,TFCB     ; the file
  ld c,16        ; close it
  jp 5

; Write the place at DE: the source's
; name, a dot and its type, then :, the
; file line HL and :1: as BAZA's TED.ERR
; has it. Return DE past it. Main
; registers change.

TEDPLACE:
  push hl        ; the line
  ld hl,$5D      ; the name
  ld b,11        ; name and type

TPNAME:
  ld a,b
  cp 3           ; the type next?
  jr nz,TPCHAR
  ld a,'.'
  ld (de),a      ; a dot before it
  inc de         ; after it

TPCHAR:
  ld a,(hl)
  and $7F        ; no attribute bit
  cp ' '         ; a blank pads it
  jr z,TPSKIP
  ld (de),a      ; a byte of it
  inc de

TPSKIP:
  inc hl         ; the next byte
  djnz TPNAME    ; all eleven
  ld a,':'       ; then the line
  ld (de),a
  inc de         ; after it
  pop hl         ; the file line
  call WDEC      ; its digits
  ld hl,TPTAIL   ; and column 1
  ld bc,4        ; four bytes
  ldir
  ret

; Find the file line of BASIC line DE,
; by reading the source again from its
; start: HL is the line from 1, or 0
; when no line has that number. A line
; ends at LF, CR or CR LF, as BAZ reads
; it, and its number is read as BAZ
; reads it. Main registers change.

PHYSFIND:
  ld (PFWANT),de
  xor a          ; from the start
  ld ($68),a     ; the extent
  ld ($6A),a     ; its s2
  ld ($7C),a     ; the record
  ld (PFHELD),a  ; no byte held
  ld de,$5C      ; the source's FCB
  ld c,15        ; open it again
  call 5
  inc a          ; FFh: not there
  jr z,PFNONE
  ld de,$80      ; the record
  ld c,26        ; records at 0080h
  call 5
  ld a,128       ; none read yet
  ld (PFPOS),a
  ld hl,0
  ld (PFCOUNT),hl

PFLINE:
  ld hl,(PFCOUNT)
  inc hl         ; one more line
  ld (PFCOUNT),hl
  ld de,0        ; its number
  ld c,d         ; no digit yet

PFDIGIT:
  call PFBYTE
  cp 32          ; spaces skipped
  jr z,PFDIGIT
  cp 9           ; and tabs
  jr z,PFDIGIT
  ld b,a         ; the byte
  sub '0'
  cp 10          ; a digit?
  jr nc,PFNUMBER
  ld h,d
  ld l,e         ; HL = the number
  add hl,hl      ; times 2
  add hl,hl      ; times 4
  add hl,de      ; times 5
  add hl,hl      ; times 10
  ld e,a
  ld d,0
  add hl,de      ; plus the digit
  ex de,hl       ; DE = the number
  ld c,1         ; one seen
  jr PFDIGIT

PFNUMBER:
  ld a,c
  or a           ; a number?
  jr z,PFREST
  ld hl,(PFWANT)
  or a           ; clear borrow
  sbc hl,de      ; the one wanted?
  jr z,PFHIT

; On to the line's end, B its byte so
; far.

PFREST:
  ld a,b
  cp 26          ; the text's end
  jr z,PFNONE
  cp 10          ; LF ends it
  jr z,PFLINE
  cp 13          ; and CR
  jr z,PFCR
  call PFBYTE
  ld b,a         ; the next
  jr PFREST

; CR, perhaps with LF after: a byte
; other than LF starts the next line.

PFCR:
  call PFBYTE
  cp 10          ; CR LF?
  jr z,PFLINE
  inc a          ; held, plus one
  ld (PFHELD),a
  jr PFLINE

PFHIT:
  ld hl,(PFCOUNT)
  ret

PFNONE:
  ld hl,0        ; no such line
  ret

; The source's next byte in A, or ^Z at
; its end. Only AF changes.

PFBYTE:
  ld a,(PFHELD)
  or a           ; one held?
  jr z,PFBREAD
  dec a          ; its value
  push af
  xor a
  ld (PFHELD),a  ; none now
  pop af
  ret

PFBREAD:
  push hl        ; all kept
  push de
  push bc
  ld a,(PFPOS)   ; where we are
  cp 128         ; a record left?
  jr c,PFBGET
  ld de,$5C
  ld c,20        ; read the next
  call 5
  or a           ; the file's end?
  ld a,26        ; ^Z
  jr nz,PFBRET
  xor a          ; at its start

PFBGET:
  ld l,a
  inc a          ; the byte after
  ld (PFPOS),a
  ld h,0
  ld de,$80
  add hl,de      ; this byte
  ld a,(hl)

PFBRET:
  pop bc         ; theirs back
  pop de
  pop hl
  ret

; Open the file named at HL, a drive
; byte and 8.3 name, in TFCB. Z when it
; is absent. Neither file it opens is
; written, so it is not closed. AF, BC,
; DE and HL change.

TOPEN:
  call TNAME     ; DE = TFCB
  ld c,15        ; open
  call 5
  inc a          ; FFh: absent
  ret

; Copy the drive and 8.3 name at HL to
; TFCB, with the rest zero. Return DE
; at TFCB. AF, BC and HL change.

TNAME:
  ld de,TFCB
  ld bc,12       ; drive and 8.3 name
  ldir
  xor a
  ld b,24        ; the rest

TNZERO:
  ld (de),a      ; zeroed
  inc de
  djnz TNZERO
  ld de,TFCB
  ret

; Write HL in decimal at DE, without
; leading zeros, and return C the count
; of digits. AF, B and HL change.

WDEC:
  xor a
  ld (WDCNT),a   ; no digit yet
  ld bc,-10000
  call WDPLACE   ; ten thousands
  ld bc,-1000
  call WDPLACE   ; thousands
  ld bc,-100
  call WDPLACE   ; hundreds
  ld bc,-10
  call WDPLACE   ; tens
  ld a,l
  add a,'0'      ; units always
  ld (de),a
  inc de
  ld a,(WDCNT)
  inc a          ; and counted
  ld c,a
  ret

; One decimal digit of HL, for the
; place whose negated value is BC. A
; leading zero is skipped.

WDPLACE:
  ld a,'0'-1     ; counts the place

WDSUB:
  inc a
  add hl,bc      ; one less of it
  jr c,WDSUB     ; until it goes under
  sbc hl,bc      ; put the last back
  cp '0'         ; a zero digit?
  jr nz,WDPUT
  ld c,a
  ld a,(WDCNT)
  or a           ; a leading zero?
  ld a,c
  ret z          ; skipped

WDPUT:
  ld (de),a      ; the digit
  inc de
  ld a,(WDCNT)
  inc a          ; one more
  ld (WDCNT),a
  ret

; GORAIS's first four bytes, copied in
; by TEDHOOK, then a jump to the rest.

RAISE0:   DS    4
          DB    $C3
          DW    GORAIS+4
TEDSES:   DB    0,"TED     SES"
TEDERR:   DB    0,"TED     ERR"
TPTAIL:   DB    ":1: "
TEDON:    DB    0
WDCNT:    DB    0
ERRMLEN:  DB    0
PFPOS:    DB    0
PFHELD:   DB    0
ERRLN:    DW    0
ERRMSG:   DW    0
PFWANT:   DW    0
PFCOUNT:  DW    0
PHYS:     DW    0
TFCB:     DS    36
