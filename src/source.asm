; Source reading and the FCB helpers.
; The source is read one 128-byte
; record at a time into SRCBUF and
; handed to scan a line at a time in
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

openFcb:
  push hl        ; the FCB
  call initFcb   ; a fresh open
  pop de
  ld c,15        ; BDOS open
  jp bdosFf      ; Z: it failed

; Reset the FCB at HL before an open or
; make: keep its drive and name, the
; first 12 bytes, and zero the other 24.
; Returns HL just past the FCB, A zero.
; AF, B and DE change. No BDOS call.

initFcb:
  ld de,12       ; past the name
  add hl,de
  ld b,24        ; the FCB's state
  xor a

initLoop:
  ld (hl),a
  inc hl
  djnz initLoop  ; no inherited extent
  ret

; Check the final COM at FINFCB. An
; existing one is replaced when the
; compile succeeds, unless it is marked
; read-only: then proTecT ends the build
; and it stays. A failed close of the
; probe sets FINFAIL and is an I/O
; error. The open copies the entry's
; attribute bits into the name, so they
; are cleared and the new COM carries
; none. Falls into clrAttr. All
; registers may change.

noFinal:
  ld hl,FINFCB
  call openFcb   ; Z: it failed
  ret z          ; no COM yet
  ld de,FINFCB
  ld c,16        ; BDOS close
  call bdosFf    ; Z: it failed
  jr nz,finalRo
  ld a,1         ; error warns that the
  ld (FINFAIL),a
  jp ioErr       ; probe close failed

finalRo:
  ld a,(FINFCB+9)
  rlca           ; t1 bit 7: read-only
  jp c,proTecT   ; it stays
  ld a,1         ; publish keeps it
  ld (FINEXIST),a
  ld hl,FINFCB+1

; Clear the attribute bits of the 8.3
; name at HL. B and HL change.

clrAttr:
  ld b,11        ; name and type bytes

clraLoop:
  res 7,(hl)     ; attribute bit
  inc hl
  djnz clraLoop
  ret

; Open SRCFCB from its start: the name
; as given, or with BAS when no type
; was given. Sets SRCOPEN. A failed open
; is ioErr. All registers may change.

openSrc:
  ld hl,SRCFCB
  call openFcb   ; Z: it failed
  jp z,ioErr

; error closes the source while
; SRCOPEN is set.

  ld a,1
  ld (SRCOPEN),a
  ret

; Close the source. A failure is ioErr
; and leaves SRCOPEN set, so error tries
; again and warns if that fails too.
; Returns only on success, with SRCOPEN
; clear. All registers may change.

closeSrc:
  ld de,SRCFCB
  ld c,16        ; BDOS close
  call bdosFf    ; Z: it failed
  jp z,ioErr
  xor a          ; error leaves it be
  ld (SRCOPEN),a
  ret

; Return the next source byte in A, or
; zero at the file's end or at a ^Z, and
; zero from then on. Each byte consumed,
; the ^Z too, is counted into HASH and
; SRCCOUNT. A read error is ioErr, a
; byte that is not text is badSrc, and a
; count reaching 2^31 is capacity. BC,
; DE and HL survive. The flags are not
; a result.

readByte:
  push bc        ; line length survives
  push de
  push hl        ; line cursor survives
  ld a,(EOFLAG)  ; EOF stays latched
  or a
  jp nz,readZero
  ld a,(SRCLEFT)
  or a           ; record bytes remain?
  jr nz,haveByte
  ld de,SRCBUF
  call setDma    ; select DMA record
  ld de,SRCFCB
  ld c,20        ; sequential read
  call 5
  or a           ; read status, 0 is OK
  jr z,readOk
  cp 1           ; only 1 is file EOF
  jp nz,ioErr
  ld a,1         ; latch physical EOF
  ld (EOFLAG),a  ; EOF stays latched
  jr readZero

readOk:
  xor a          ; start of fresh record
  ld (SRCIDX),a  ; byte in source record
  ld a,128       ; one record unread
  ld (SRCLEFT),a

; Consume one buffered byte and fold it
; into the CRC before testing text EOF.

haveByte:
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

crcLoop:
  add hl,hl      ; outgoing bit is carry
  jr nc,crcNext  ; zero carry: no XOR
  ld a,h
  xor $10        ; 1021h high feedback
  ld h,a
  ld a,l
  xor $21        ; 1021h low feedback
  ld l,a

crcNext:
  djnz crcLoop   ; finish this byte CRC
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
  jr nz,counted  ; no high-word carry
  ld hl,(SRCCOUNT+2)
  inc hl         ; carry into high word
  ld (SRCCOUNT+2),hl
  bit 7,h        ; 2^31 bytes?
  jp nz,capacity

counted:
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
  jr nz,checkChr
  ld a,1
  ld (EOFLAG),a  ; EOF stays latched

readZero:
  xor a          ; EOF sentinel, not NUL
  jr readRet

checkChr:
  cp 9           ; TAB is legal source
  jr z,readRet
  cp 10          ; LF ends a fragment
  jr z,readRet
  cp 13          ; CR ends a fragment
  jr z,readRet
  cp 32          ; below printable text
  jp c,badSrc
  cp $7F         ; DEL is not source
  jp nc,badSrc

readRet:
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
; that scan skips. EOFLAG tells an empty
; line from the end. A 256th byte is
; capacity. AF, B and HL change. C and
; DE survive.

readLine:
  ld hl,(NLCOUNT)
  inc hl         ; this line's number
  ld (PHYSLN),hl
  ld hl,LINEBUF
  ld b,0         ; no line bytes yet

readLin:
  call readByte
  or a           ; EOF ends last line
  jr z,lineEnd
  cp 13          ; CR is not line data
  jr z,lineEnd
  cp 10          ; LF is not line data
  jr z,lineEnd
  inc b          ; refuse byte 256
  jp z,capacity  ; guard before store
  ld (hl),a
  inc hl
  jr readLin

lineEnd:
  push hl        ; the buffer cursor
  ld hl,LASTCR
  cp 10          ; an LF?
  jr z,lineLf
  ld (hl),a      ; CR: 13, EOF: 0
  or a           ; EOF ends no line
  jr z,lineDone
  jr lineCnt

; An LF straight after a CR, with no
; bytes between, ends the same line.

lineLf:
  ld a,(hl)
  ld (hl),0      ; no CR before now
  or a           ; a CR before it?
  jr z,lineCnt
  ld a,b
  or a           ; bytes between?
  jr z,lineDone

lineCnt:
  ld hl,(NLCOUNT)
  inc hl         ; one more line
  ld (NLCOUNT),hl

lineDone:
  pop hl

lineZero:
  ld (hl),0      ; parser stops here
  ld a,b         ; newline not counted
  ld (LINELEN),a
  ret

; Reset the reader for a pass: its
; cursors, the 32-bit byte count, the
; line count and the CRC. No file is
; opened here, so openSrc follows. AF
; and HL change. BC and DE survive.

resetIn:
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
