; SHELL.SVC's built-ins that left the
; ROM: SERVICES and COPY, in the
; overlay. Included by shell.asm, whose
; loader enters each handler with HL
; after its word.

; SERVICES: each resident from the
; lowest owner, B at LINE, upward: its
; header's name and its pages, up to
; the next owner or the stub's page, C
; at LINE. Each line starts with CR LF,
; so the ROM's blank line after the
; last is its line end, as before.

CMDSVC:
  ld a,(LOWPG)   ; the lowest owner

SV1:
  or a
  jr z,SV3       ; the list's end
  ld h,a         ; its header page
  call CRLF      ; a new line, HL kept
  ld l,17        ; the header's name
  ld b,8
  call PUTTRIM   ; its name
  ld e,SPACE
  call PUTC      ; then a space
  push hl        ; the owner's page
  ld l,8         ; the next owner's page
  ld a,(hl)      ; 0: the stub next
  or a
  jr nz,SV2      ; 0: the stub is next
  ld a,(STUBPG)  ; the stub's page

SV2:
  sub h          ; the pages it owns
  call PUTDEC8   ; then the count
  pop hl         ; the owner's page
  ld l,8
  ld a,(hl)      ; the next owner
  jr SV1         ; the next owner

SV3:
  jp BDONE       ; code 0

; COPY source destination, as the ROM's
; was: two unambiguous names, checked
; before any I/O. FCBONE is the source,
; CFCB the destination, 0080h the
; record. A blank destination name
; takes the source's name and type. The
; same name twice is refused.

CMDCOPY:
  push hl        ; the tail
  call FOLD      ; its names folded
  call CRLF      ; after the line
  pop hl
  ld de,FCBONE   ; the source FCB
  call CPNAME    ; the source
  ld de,CFCB     ; the destination's
  call CPPARSE   ; the destination
  call ENDCHK    ; nothing after it
  inc de         ; the name's first byte
  ld a,(de)
  cp SPACE       ; blank?
  jr nz,CPD1     ; a name was given
  ld hl,FCBONE+1
  ld bc,11
  ldir           ; the source's name

CPD1:
  call CPCHK     ; the destination
  ld hl,FCBONE   ; compare the two
  ld de,CFCB
  ld b,12        ; drive, name, type

CPSAME:
  ld a,(de)
  cp (hl)        ; same byte?
  jr nz,CPGO     ; they differ
  inc hl
  inc de
  djnz CPSAME    ; all twelve

CPBAD:
  jp BADW

; Open the source, then delete and make
; the destination: replacing a file is
; destructive before copying begins.

CPGO:
  call SETDMA    ; DMA 0080h
  call DOSSEQ
  DB 15*2+0      ; open the source
  inc a          ; FFh to zero
  ld de,CPNOSRC
  jr z,CPFAIL    ; FFh: none
  call DOSSEQ
  DB 19*2+1      ; delete the old one
  call DOSSEQ
  DB 22*2+1      ; then make it
  inc a          ; FFh to zero
  ld de,CPNODST
  jr z,CPFAIL    ; FFh: no room
  ld hl,0        ; no records yet
  ld (CCOUNT),hl

; Read a record and write it, counting
; the writes, until a read fails.

CPLOOP:
  call DOSSEQ
  DB 20*2+0      ; read the source
  or a           ; 0: a record read
  jr nz,CPDONE   ; its end or an error
  call DOSSEQ
  DB 21*2+1      ; write the destination
  or a           ; 0: written
  jr nz,CPWERR
  ld hl,(CCOUNT)
  inc hl         ; one more record
  ld (CCOUNT),hl
  jr CPLOOP      ; the next record

; Close the destination, then print
; COPIED and the count in hex.

CPDONE:
  call DOSSEQ
  DB 16*2+1      ; close the destination
  inc a          ; FFh to zero
  ld de,CPCLOSE
  jr z,CPFAIL    ; FFh: not closed
  ld de,CPCOPIED
  call PUTS      ; COPIED
  ld a,(CCOUNT+1)
  call PUTHEX    ; high byte first
  ld a,(CCOUNT)
  call PUTHEX    ; low byte
  call CRLF      ; after the count
  jp BDONE       ; code 0

; A failed write: close the destination
; and report it. Earlier writes stay.

CPWERR:
  call DOSSEQ    ; close it anyway
  DB 16*2+1      ; close it
  ld de,CPWRITE

CPFAIL:
  jp ERRMSG      ; code FF00h

; A name at HL into the FCB at DE, as
; CPPARSE, and refused through BADW if
; empty or wild. CPCHK checks the FCB
; parsed last. HL is kept.

CPNAME:
  call CPPARSE   ; parse, then check

CPCHK:
  call UNAMBIG   ; empty or wild?
  jr c,CPBAD     ; empty or wild
  ret

; Past spaces, parse a name at HL into
; the FCB at DE, refusing a bad one
; through BADW. A zero drive becomes
; the current one. Returns HL at the
; delimiter and DE at the FCB.

CPPARSE:
  call SKIPSP
  push de        ; keep the FCB
  call PARSEFCB
  pop de
  jr c,CPBAD     ; a bad name
  ld a,(de)      ; its drive byte
  or a
  ret nz         ; a drive was named
  ld a,(CURDSK)
  and $0F        ; the current drive
  inc a          ; the current drive
  ld (de),a
  ret

; Refuse text after the last name.

ENDCHK:
  call SKIPSP    ; past spaces
  or a
  ret z          ; the tail's end
  jp BADW        ; refused

; BDOS by the byte after the CALL: the
; function times two, with bit 0 the
; FCB, 0 FCBONE and 1 CFCB.

DOSSEQ:
  ex (sp),hl     ; HL: after CALL
  ld c,(hl)      ; the byte after CALL
  inc hl         ; past the byte
  ex (sp),hl     ; return past it
  srl c          ; C = the function
  ld de,FCBONE   ; bit 0 clear
  jr nc,DOSGO    ; bit 0 clear
  ld de,CFCB     ; bit 0 set

DOSGO:
  jp BDOS

CPNOSRC: DB "NO SOURCE$"
CPNODST: DB "CANNOT MAKE DEST$"
CPWRITE: DB "WRITE ERROR$"
CPCLOSE: DB "CLOSE ERROR$"
CPCOPIED: DB "COPIED $"


; A, 0 to 99, in decimal, with no
; leading zero: a service's pages,
; below 58. PDNZ is set once a digit is
; printed.

PUTDEC8:
  ld b,a         ; the value
  xor a
  ld (PDNZ),a    ; none printed yet
  ld a,b
  ld c,10        ; tens first
  call PD1       ; the tens
  add a,'0'      ; the units
  ld e,a         ; print it
  jp PUTC

; The digit of A in base C, printed if
; it is not a leading zero. Returns A
; less that digit's part.

PD1:
  ld b,'0'-1     ; the digit, from 0

PD2:
  inc b          ; one more C
  sub c
  jr nc,PD2      ; one more C
  add a,c        ; one C back
  ld c,a         ; the remainder
  ld a,b         ; the digit
  cp '0'
  jr nz,PD3      ; a nonzero digit
  ld a,(PDNZ)    ; one printed yet?
  or a
  ld a,c
  ret z          ; a leading zero

PD3:
  ld e,b         ; print it
  push bc
  call PUTC
  pop bc
  ld a,1         ; so later ones show
  ld (PDNZ),a    ; a digit printed
  ld a,c         ; the remainder
  ret

; A as two hex digits.

PUTHEX:
  push af        ; keep the value
  rrca
  rrca
  rrca
  rrca           ; the high digit
  call PH1       ; print it
  pop af         ; the low digit

PH1:
  and $0F        ; the low nibble
  add a,$90      ; 90h to 9Fh
  daa            ; A to F: 00h-05h, CY
  adc a,$40      ; D0h-D9h or 41h-46h
  daa            ; '0'-'9' or 'A'-'F'
  ld e,a         ; print it
  jp PUTC

; TYPE, ERA and REN, as the ROM's were.
; Each prints its line's CR LF only when
; it prints something, as the ROM's
; ended a quiet ERA or REN with no blank
; line. A refusal names the operand, as
; the ROM's did: PIECE is moved to it.

; TYPE name: the file through the ROM's
; pager to its 1Ah, read into 0080h.

CMDTYPE:
  call OVARG     ; folded, PIECE moved
  call CRLF      ; after the line, HL kept
  ld a,(hl)
  or a
  jr z,TYNO      ; no name: NO FILE
  ld de,FCBONE
  call CPNAME    ; one complete name
  call ENDCHK
  call SETDMA
  call DOSSEQ
  DB 15*2+0      ; open it
  inc a
  jr z,TYNO      ; FFh: NO FILE

TY1:
  call DOSSEQ
  DB 20*2+0      ; the next record
  or a
  jr nz,TYEND    ; its end or an error
  ld hl,DEFDMA

TY2:
  ld a,(hl)
  cp $1A         ; the text's end
  jr z,TYEND
  ld e,a
  push hl
  call OPAGE     ; paged
  pop hl
  jr c,TYEND     ; stopped
  inc l          ; 00h past the record
  jr nz,TY2
  jr TY1         ; the next record

TYEND:
  call DOSSEQ
  DB 16*2+0      ; close it
  jp BDONE

; ERA pattern, and DEL: all eleven ? ask
; ALL (Y/N)? first, and only a reply
; starting Y or y deletes.

CMDERA:
  call OVARG     ; folded, PIECE moved
  ld de,FCBONE
  call OVPARS    ; the pattern
  ld a,(de)      ; FCBONE+1
  cp SPACE
  jr z,OVBAD     ; no name
  ex de,hl
  ld b,11

ER1:
  ld a,(hl)
  cp '?'
  jr nz,ERDEL    ; not all ?
  inc hl
  djnz ER1
  call CRLF
  ld de,ALLQ
  call PUTS
  call CONIN
  cp CR
  jp z,BDONE     ; no reply: nothing
  and $DF
  ld b,a         ; the reply's first

ER2:
  push bc
  call CONIN     ; to the CR
  pop bc
  cp CR
  jr nz,ER2
  ld a,b
  cp 'Y'
  jp nz,BDONE    ; not confirmed

ERDEL:
  call DOSSEQ
  DB 19*2+0      ; delete
  inc a
  jp nz,BDONE    ; deleted

OVNOF:
  call CRLF

TYNO:
  ld de,NOFIL

OVMSG2:
  call PUTS
  jp FAILED      ; code FF00h

; The operand: the tail folded, then
; past spaces, with PIECE at it for a
; refusal. A is its first byte.

OVARG:
  push hl
  call FOLD
  pop hl
  call SKIPSP
  ld (PIECE),hl
  ret

; A name at HL into the FCB at DE, as
; the ROM parses it, refused if bad,
; empty or wild. OVPARS refuses only a
; bad name or text after it, and
; returns DE at the FCB's name.

OVNAME:
  call PARSEFCB
  jr c,OVBAD
  call UNAMBIG
  ret nc

OVBAD:
  call CRLF      ; after the line
  jp BADW

OVPARS:
  call PARSEFCB
  jr c,OVBAD
  call SKIPSP
  or a
  jr nz,OVBAD    ; text after it
  ld de,FCBONE+1
  ret

; REN NEW=OLD: two complete names with
; no blank around =. One drive named
; is both's; two different are refused.
; NEW is CFCB, OLD FCBONE.

CMDREN:
  call OVARG     ; folded, PIECE moved
  cp '='
  jr z,OVBAD     ; no NEW
  ld de,CFCB
  call OVNAME    ; NEW
  ld a,(hl)
  cp '='
  jr nz,OVBAD    ; no =
  inc hl
  ld a,(hl)
  cp SPACE+1
  jr c,OVBAD     ; no OLD
  cp '='
  jr z,OVBAD
  ld de,FCBONE
  call OVNAME    ; OLD
  call SKIPSP
  or a
  jr nz,OVBAD    ; text after it
  ld hl,FCBONE
  ld a,(CFCB)
  or a
  jr z,RN1       ; NEW's drive: OLD's
  cp (hl)
  jr z,RN2       ; the same drive
  ld b,a
  ld a,(hl)
  or a
  jr nz,OVBAD    ; two drives
  ld (hl),b      ; OLD's drive: NEW's

RN1:
  ld a,(hl)
  ld (CFCB),a

RN2:
  call SETDMA
  call DOSSEQ
  DB 17*2+1      ; NEW there?
  inc a
  jr nz,RNEX     ; it is
  ld hl,CFCB
  ld de,FCBONE+16
  ld bc,12
  ldir           ; NEW after OLD
  call DOSSEQ
  DB 23*2+0      ; rename
  inc a
  jp nz,BDONE    ; renamed
  jp OVNOF       ; no OLD

RNEX:
  call CRLF
  ld de,EXIST
  jp OVMSG2

; A key through BDOS 1, echoed.

CONIN:
  ld c,1
  jp BDOS

NOFIL:    DB    "NO FILE$"
EXIST:    DB    "FILE EXISTS$"
ALLQ:     DB    "ALL (Y/N)?$"

; Overlay only, from here: the parser,
; the FCB check and the name printer.

; The ROM's name parser, TN_PARSE: the
; name at HL into the 36-byte FCB at
; DE, whose drive, name, type and rest
; are cleared first. Carry for a bad
; name or drive. Returns HL at the
; delimiter. FCBBASE keeps the FCB for
; UNAMBIG. Changes AF, BC and DE.

PARSEFCB:
  ld (FCBBASE),de
  ld c,TN_PARSE
  jp TEC_SVC     ; the ROM's parser

; Carry if the FCB at FCBBASE has no
; name, or a ? in its name or type.
; HL and BC are kept.

UNAMBIG:
  push hl
  push bc
  ld hl,(FCBBASE)
  inc hl
  ld a,(hl)      ; the name's first
  cp SPACE       ; blank: no name
  jr z,UNA1      ; no name: Z, carry
  ld bc,11       ; name and type
  ld a,'?'       ; wild?
  cpir           ; Z if a ? is found

UNA1:
  pop bc         ; restore
  pop hl
  scf            ; Z: carry, refused
  ret z          ; refused
  or a           ; NZ: clear carry
  ret

; B bytes at HL, each masked to seven
; bits: a name, its spaces left out.

PUTTRIM:
  ld c,SPACE     ; spaces left out

PT0:
  ld a,(hl)      ; the next byte
  and $7F
  cp c           ; left out?
  jr z,PTSK      ; a space: none
  ld e,a
  call PUTC      ; print it

PTSK:
  inc hl         ; on through the name
  djnz PT0
  ret
