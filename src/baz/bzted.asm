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

tedInit:
  ld hl,Tedses   ; the session file
  call tOpen     ; Z: no session
  ret z
  ld hl,TedErr   ; the error file
  call tOpen     ; an old one?
  jr z,tiOn
  ld a,(Tfcb+9)
  rlca           ; t1 bit 7: read-only
  ret c          ; kept, none written
  ld de,Tfcb     ; the old one
  ld c,19        ; delete it
  call 5

tiOn:
  ld a,1         ; write one on failure
  ld (TeDon),a
  ret

; With a session, put BAZ between the
; runtime and its failure: its error
; raise first records the message and
; line, and its failure exit writes
; TED.ERR. The four bytes the jump
; covers run from Raise0. Main
; registers change.

tedHook:
  ld a,(TeDon)
  or a           ; a session?
  ret z
  ld hl,GORAIS   ; the raise
  ld de,Raise0   ; its first bytes
  ld bc,4        ; whole instructions
  ldir
  ld a,$C3       ; JP
  ld (GORAIS),a  ; jumps to BAZ
  ld hl,bzRaise
  ld (GORAIS+1),hl
  ld (RT_FAIL),a
  ld hl,bzFail   ; as does the exit
  ld (RT_FAIL+1),hl
  ret

; The error raise: keep the line, the
; message and its length, then raise.

bzRaise:
  ld (ErrLn),hl  ; the line
  ld (ErrMsg),de
  ld a,b         ; the length
  ld (ErrMLen),a
  jp Raise0      ; as the runtime has it

; The failure exit, after the message is
; printed: give back RST 1 to 5, which
; RT_FAIL's first instruction does,
; write TED.ERR for the error kept, and
; go on with the rest of RT_FAIL. Never
; returns.

bzFail:
  call RT_RSW    ; RST 1 to 5 back
  ld hl,(ErrMsg)
  ld a,h
  or l           ; an error kept?
  jr z,bfExit
  ld de,(ErrLn)  ; the BASIC line
  call physFind  ; HL = its file line
  ld de,$80      ; the record
  ld a,h
  or l           ; found?
  call nz,tedPlace
  ld hl,(ErrMsg)
  ld a,(ErrMLen)
  ld c,a
  ld b,0         ; BC = its length
  ldir           ; the message
  ld hl,(ErrLn)  ; the line again
  call wDec      ; and its line
  ld a,13        ; CR LF
  ld (de),a
  inc de         ; then LF
  ld a,10
  ld (de),a
  inc de
  ld a,e         ; past the record's
  sub $80        ; the length
  ld c,a
  call tedPut

bfExit:
  jp RT_FAIL+3   ; status 1, warm boot

; A load error: the message at HL, up
; to its $, after the place when a line
; is being read. Main registers change.

tedLoad:
  ld de,$80      ; the record
  push hl
  ld hl,(Phys)   ; the file line
  ld a,h
  or l           ; reading a line?
  call nz,tedPlace
  pop hl

tlCopy:
  ld a,(hl)
  cp '$'         ; its end?
  jr z,tlDone
  ld (de),a      ; a byte of it
  inc de         ; on
  inc hl         ; the next byte
  jr tlCopy

tlDone:
  ld a,e
  sub $80        ; the length
  ld c,a

; Write TED.ERR: its record is the C
; bytes at 0080h, then ^Z, as BAZA
; writes it. Nothing without a session.
; BDOS statuses are not checked. Main
; registers change.

tedPut:
  ld a,(TeDon)
  or a           ; a session?
  ret z
  ld a,c
  add a,$80      ; the text's end
  ld l,a
  ld h,0         ; HL in the record

tpFill:
  ld (hl),$1A    ; ^Z to the end
  inc l          ; the next byte
  jr nz,tpFill   ; up to 0100h
  ld hl,TedErr
  call tName     ; a fresh FCB
  ld c,22        ; make TED.ERR
  call 5
  ld de,$80      ; the record
  ld c,26        ; the record's DMA
  call 5
  ld de,Tfcb     ; the file
  ld c,21        ; write it
  call 5
  ld de,Tfcb     ; the file
  ld c,16        ; close it
  jp 5

; Write the place at DE: the source's
; name, a dot and its type, then :, the
; file line HL and :1: as BAZA's TED.ERR
; has it. Return DE past it. Main
; registers change.

tedPlace:
  push hl        ; the line
  ld hl,$5D      ; the name
  ld b,11        ; name and type

tpName:
  ld a,b
  cp 3           ; the type next?
  jr nz,tpChar
  ld a,'.'
  ld (de),a      ; a dot before it
  inc de         ; after it

tpChar:
  ld a,(hl)
  and $7F        ; no attribute bit
  cp ' '         ; a blank pads it
  jr z,tpSkip
  ld (de),a      ; a byte of it
  inc de

tpSkip:
  inc hl         ; the next byte
  djnz tpName    ; all eleven
  ld a,':'       ; then the line
  ld (de),a
  inc de         ; after it
  pop hl         ; the file line
  call wDec      ; its digits
  ld hl,TpTail   ; and column 1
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

physFind:
  ld (PfWant),de
  xor a          ; from the start
  ld ($68),a     ; the extent
  ld ($6A),a     ; its s2
  ld ($7C),a     ; the record
  ld (PfHeld),a  ; no byte held
  ld de,$5C      ; the source's FCB
  ld c,15        ; open it again
  call 5
  inc a          ; FFh: not there
  jr z,pfNone
  ld de,$80      ; the record
  ld c,26        ; records at 0080h
  call 5
  ld a,128       ; none read yet
  ld (PfPos),a
  ld hl,0
  ld (PfCount),hl

pfLine:
  ld hl,(PfCount)
  inc hl         ; one more line
  ld (PfCount),hl
  ld de,0        ; its number
  ld c,d         ; no digit yet

pfDigit:
  call pfByte
  cp 32          ; spaces skipped
  jr z,pfDigit
  cp 9           ; and tabs
  jr z,pfDigit
  ld b,a         ; the byte
  sub '0'
  cp 10          ; a digit?
  jr nc,pfNumber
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
  jr pfDigit

pfNumber:
  ld a,c
  or a           ; a number?
  jr z,pfRest
  ld hl,(PfWant)
  or a           ; clear borrow
  sbc hl,de      ; the one wanted?
  jr z,pfHit

; On to the line's end, B its byte so
; far.

pfRest:
  ld a,b
  cp 26          ; the text's end
  jr z,pfNone
  cp 10          ; LF ends it
  jr z,pfLine
  cp 13          ; and CR
  jr z,pfcr
  call pfByte
  ld b,a         ; the next
  jr pfRest

; CR, perhaps with LF after: a byte
; other than LF starts the next line.

pfcr:
  call pfByte
  cp 10          ; CR LF?
  jr z,pfLine
  inc a          ; held, plus one
  ld (PfHeld),a
  jr pfLine

pfHit:
  ld hl,(PfCount)
  ret

pfNone:
  ld hl,0        ; no such line
  ret

; The source's next byte in A, or ^Z at
; its end. Only AF changes.

pfByte:
  ld a,(PfHeld)
  or a           ; one held?
  jr z,pfbRead
  dec a          ; its value
  push af
  xor a
  ld (PfHeld),a  ; none now
  pop af
  ret

pfbRead:
  push hl        ; all kept
  push de
  push bc
  ld a,(PfPos)   ; where we are
  cp 128         ; a record left?
  jr c,pfbGet
  ld de,$5C
  ld c,20        ; read the next
  call 5
  or a           ; the file's end?
  ld a,26        ; ^Z
  jr nz,pfbRet
  xor a          ; at its start

pfbGet:
  ld l,a
  inc a          ; the byte after
  ld (PfPos),a
  ld h,0
  ld de,$80
  add hl,de      ; this byte
  ld a,(hl)

pfbRet:
  pop bc         ; theirs back
  pop de
  pop hl
  ret

; Open the file named at HL, a drive
; byte and 8.3 name, in Tfcb. Z when it
; is absent. Neither file it opens is
; written, so it is not closed. AF, BC,
; DE and HL change.

tOpen:
  call tName     ; DE = Tfcb
  ld c,15        ; open
  call 5
  inc a          ; FFh: absent
  ret

; Copy the drive and 8.3 name at HL to
; Tfcb, with the rest zero. Return DE
; at Tfcb. AF, BC and HL change.

tName:
  ld de,Tfcb
  ld bc,12       ; drive and 8.3 name
  ldir
  xor a
  ld b,24        ; the rest

tnZero:
  ld (de),a      ; zeroed
  inc de
  djnz tnZero
  ld de,Tfcb
  ret

; Write HL in decimal at DE, without
; leading zeros, and return C the count
; of digits. AF, B and HL change.

wDec:
  xor a
  ld (WdCnt),a   ; no digit yet
  ld bc,-10000
  call wdPlace   ; ten thousands
  ld bc,-1000
  call wdPlace   ; thousands
  ld bc,-100
  call wdPlace   ; hundreds
  ld bc,-10
  call wdPlace   ; tens
  ld a,l
  add a,'0'      ; units always
  ld (de),a
  inc de
  ld a,(WdCnt)
  inc a          ; and counted
  ld c,a
  ret

; One decimal digit of HL, for the
; place whose negated value is BC. A
; leading zero is skipped.

wdPlace:
  ld a,'0'-1     ; counts the place

wdSub:
  inc a
  add hl,bc      ; one less of it
  jr c,wdSub     ; until it goes under
  sbc hl,bc      ; put the last back
  cp '0'         ; a zero digit?
  jr nz,wdPut
  ld c,a
  ld a,(WdCnt)
  or a           ; a leading zero?
  ld a,c
  ret z          ; skipped

wdPut:
  ld (de),a      ; the digit
  inc de
  ld a,(WdCnt)
  inc a          ; one more
  ld (WdCnt),a
  ret

; GORAIS's first four bytes, copied in
; by tedHook, then a jump to the rest.

Raise0:   DS    4
          DB    $C3
          DW    GORAIS+4
Tedses:   DB    0,"TED     SES"
TedErr:   DB    0,"TED     ERR"
TpTail:   DB    ":1: "
TeDon:    DB    0
WdCnt:    DB    0
ErrMLen:  DB    0
PfPos:    DB    0
PfHeld:   DB    0
ErrLn:    DW    0
ErrMsg:   DW    0
PfWant:   DW    0
PfCount:  DW    0
Phys:     DW    0
Tfcb:     DS    36
