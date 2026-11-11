; Source reading and the FCB helpers.
; The source is read one 128-byte
; record at a time into SRCBUF and
; handed to SCAN a line at a time in
; LINEBUF, at most 255 bytes, ended by a
; zero. Each pass reopens it and reads
; it again from the start. A CRC of the
; bytes consumed, up to and including a
; ^Z, lets pass 2 show that it read what
; pass 1 did.

; An FCB is 36 bytes: the drive, then
; the 8.3 name, whose bit 7s are the
; attribute bits (t1's is read-only),
; then 24 bytes of extent, allocation
; and record state that a fresh open or
; make needs zeroed.

; Reset the FCB at HL and open it.
; Returns Z when the open failed. All
; registers change.

OPENFCB:
  push hl        ; the FCB
  call INITFCB   ; a fresh open
  pop de
  ld c,15        ; BDOS open
  jp BDOSFF      ; Z: it failed

; Reset the FCB at HL before an open or
; make: keep its drive and name, the
; first 12 bytes, and zero the other 24.
; Returns HL just past the FCB, A zero.
; AF, B and DE change. No BDOS call.

INITFCB:
  ld de,12       ; past the name
  add hl,de
  ld b,24        ; the FCB's state
  xor a

INITLOOP:
  ld (hl),a
  inc hl
  djnz INITLOOP  ; no inherited extent
  ret

; Check the final COM at FINFCB. An
; existing one is replaced when the
; compile succeeds, unless it is marked
; read-only: then PROTECT ends the build
; and it stays. A failed close of the
; probe sets FINFAIL and is an I/O
; error. The open copies the entry's
; attribute bits into the name, so they
; are cleared and the new COM carries
; none. Falls into CLRATTR. All
; registers may change.

NOFINAL:
  ld hl,FINFCB
  call OPENFCB   ; Z: it failed
  ret z          ; no COM yet
  ld de,FINFCB
  ld c,16        ; BDOS close
  call BDOSFF    ; Z: it failed
  jr nz,FINALRO
  ld a,1         ; ERROR warns that the
  ld (FINFAIL),a
  jp IOERR       ; probe close failed

FINALRO:
  ld a,(FINFCB+9)
  rlca           ; t1 bit 7: read-only
  jp c,PROTECT   ; it stays
  ld a,1         ; PUBLISH keeps it
  ld (FINEXIST),a
  ld hl,FINFCB+1

; Clear the attribute bits of the 8.3
; name at HL. B and HL change.

CLRATTR:
  ld b,11        ; name and type bytes

CLRALOOP:
  res 7,(hl)     ; attribute bit
  inc hl
  djnz CLRALOOP
  ret

; Open SRCFCB from its start. With no
; type given, BAS is tried and then BAZ,
; once. The first open that succeeds
; fixes the name, through EXPLICIT, so
; a later pass tries nothing else. Sets
; SRCOPEN. A failed open is IOERR. All
; registers may change.

OPENSRC:
  ld hl,SRCFCB
  call OPENFCB   ; Z: it failed
  jr nz,SRCOK
  ld a,(EXPLICIT)
  or a           ; type fixed already?
  jp nz,IOERR    ; no other file lookup
  ld a,(SRCFCB+11)
  cp 'S'         ; BAS may retry as BAZ
  jp nz,IOERR    ; BAZ failed too
  ld a,'Z'       ; try BAZ once
  ld (SRCFCB+11),a
  jr OPENSRC     ; and open again

; ERROR closes the source while
; SRCOPEN is set.

SRCOK:
  ld a,1
  ld (SRCOPEN),a
  ld (EXPLICIT),a
  ret            ; the name is fixed

; Close the source. A failure is IOERR
; and leaves SRCOPEN set, so ERROR tries
; again and warns if that fails too.
; Returns only on success, with SRCOPEN
; clear. All registers may change.

CLOSESRC:
  ld de,SRCFCB
  ld c,16        ; BDOS close
  call BDOSFF    ; Z: it failed
  jp z,IOERR
  xor a          ; ERROR leaves it be
  ld (SRCOPEN),a
  ret

; Return the next source byte in A, or
; zero at the file's end or at a ^Z, and
; zero from then on. Each byte consumed,
; the ^Z too, is counted into HASH and
; SRCCOUNT. A read error is IOERR, a
; byte that is not text is BADSRC, and a
; count reaching 2^31 is CAPACITY. BC,
; DE and HL survive. The flags are not
; a result.

READBYTE:
  push bc        ; line length survives
  push de
  push hl        ; line cursor survives
  ld a,(EOFLAG)  ; EOF stays latched
  or a
  jp nz,READZERO
  ld a,(SRCLEFT)
  or a           ; record bytes remain?
  jr nz,HAVEBYTE
  ld de,SRCBUF
  ld c,26        ; select DMA record
  call 5
  ld de,SRCFCB
  ld c,20        ; sequential read
  call 5
  or a           ; read status, 0 is OK
  jr z,READOK
  cp 1           ; only 1 is file EOF
  jp nz,IOERR
  ld a,1         ; latch physical EOF
  ld (EOFLAG),a  ; EOF stays latched
  jr READZERO

READOK:
  xor a          ; start of fresh record
  ld (SRCIDX),a  ; byte in source record
  ld a,128       ; one record unread
  ld (SRCLEFT),a

; Consume one buffered byte and fold it
; into the CRC before testing text EOF.

HAVEBYTE:
  ld a,(SRCIDX)  ; byte in source record
  ld e,a
  ld d,0         ; unsigned buffer index
  ld hl,SRCBUF
  add hl,de
  ld a,(hl)      ; kept over the CRC
  ld (RAWCHAR),a
  ld hl,(HASH)   ; CRC of consumed text
  xor h          ; feed CRC high byte
  ld h,a
  ld b,8         ; eight CRC bit steps

; CRC-16/CCITT: the outgoing high bit
; selects polynomial 1021h.

CRCLOOP:
  add hl,hl      ; outgoing bit is carry
  jr nc,CRCNEXT  ; zero carry: no XOR
  ld a,h
  xor $10        ; 1021h high feedback
  ld h,a
  ld a,l
  xor $21        ; 1021h low feedback
  ld l,a

CRCNEXT:
  djnz CRCLOOP   ; finish this byte CRC
  ld (HASH),hl   ; CRC of consumed text

; Count the byte in 32 bits. A byte's
; place in a file is a 24-bit record
; number and a 7-bit offset, so a count
; of 2^31, bit 7 of the high word, is
; past any file.

  ld hl,(SRCCOUNT)
  inc hl         ; low consumed word
  ld (SRCCOUNT),hl
  ld a,h
  or l
  jr nz,COUNTED  ; no high-word carry
  ld hl,(SRCCOUNT+2)
  inc hl         ; carry into high word
  ld (SRCCOUNT+2),hl
  bit 7,h        ; 2^31 bytes?
  jp nz,CAPACITY

COUNTED:
  ld a,(SRCIDX)  ; byte in source record
  inc a
  ld (SRCIDX),a

; The next record is read only once
; this count of unread bytes is zero.

  ld a,(SRCLEFT)
  dec a          ; one fewer unread
  ld (SRCLEFT),a

; Test the byte, which is in the CRC
; whatever it is.

  ld a,(RAWCHAR)
  cp $1A         ; CP/M text ends here
  jr nz,CHECKCHR
  ld a,1
  ld (EOFLAG),a  ; EOF stays latched

READZERO:
  xor a          ; EOF sentinel, not NUL
  jr READRET

CHECKCHR:
  cp 9           ; TAB is legal source
  jr z,READRET
  cp 10          ; LF ends a fragment
  jr z,READRET
  cp 13          ; CR ends a fragment
  jr z,READRET
  cp 32          ; below printable text
  jp c,BADSRC
  cp $7F         ; DEL is not source
  jp nc,BADSRC

READRET:
  pop hl         ; resume line cursor
  pop de
  pop bc         ; restore line count
  ret

; Read the next physical line into
; LINEBUF, ended by a zero, without its
; CR or LF, and return its length in A
; and LINELEN. PHYSLN is its line in the
; file, from 1. A CR ends a line, and so
; does an LF, except straight after a
; CR, where it ends an empty fragment
; that SCAN skips. EOFLAG tells an empty
; line from the end. A 256th byte is
; CAPACITY. AF, B and HL change. C and
; DE survive.

READLINE:
  ld hl,(NLCOUNT)
  inc hl         ; this line's number
  ld (PHYSLN),hl
  ld hl,LINEBUF
  ld b,0         ; no line bytes yet

READLIN:
  call READBYTE
  or a           ; EOF ends last line
  jr z,LINEEND
  cp 13          ; CR is not line data
  jr z,LINEEND
  cp 10          ; LF is not line data
  jr z,LINEEND
  inc b          ; refuse byte 256
  jp z,CAPACITY  ; guard before store
  ld (hl),a
  inc hl
  jr READLIN

LINEEND:
  push hl        ; the buffer cursor
  ld hl,LASTCR
  cp 10          ; an LF?
  jr z,LINELF
  ld (hl),a      ; CR: 13, EOF: 0
  or a           ; EOF ends no line
  jr z,LINEDONE
  jr LINECNT

; An LF straight after a CR, with no
; bytes between, ends the same line.

LINELF:
  ld a,(hl)
  ld (hl),0      ; no CR before now
  or a           ; a CR before it?
  jr z,LINECNT
  ld a,b
  or a           ; bytes between?
  jr z,LINEDONE

LINECNT:
  ld hl,(NLCOUNT)
  inc hl         ; one more line
  ld (NLCOUNT),hl

LINEDONE:
  pop hl

LINEZERO:
  ld (hl),0      ; parser stops here
  ld a,b         ; newline not counted
  ld (LINELEN),a
  ret

; Reset the reader for a pass: its
; cursors, the 32-bit byte count, the
; line count and the CRC. No file is
; opened here, so OPENSRC follows. AF
; and HL change. BC and DE survive.

RESETIN:
  xor a          ; fresh record cursors
  ld (EOFLAG),a
  ld (LASTCR),a  ; no CR read yet
  ld (SRCIDX),a  ; no record read yet
  ld (SRCLEFT),a
  ld hl,0        ; no bytes or lines
  ld (SRCCOUNT),hl
  ld (NLCOUNT),hl
  ld (SRCCOUNT+2),hl
  ld hl,$FFFF    ; CRC-16 starting value
  ld (HASH),hl   ; same CRC each read
  ret
