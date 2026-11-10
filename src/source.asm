; Independent FCB state and buffered
; source reads. Each scan reopens the
; resolved source. The reader keeps a
; CRC of consumed text, not prefetched
; padding, and enforces the initial
; locator format and line length.

; Reset the FCB at HL before an open or
; make. Keep its first 12 drive/name
; bytes and clear the 24 extent,
; allocation and record bytes. Returns
; HL just past the FCB; changes AF, B
; and DE. No BDOS call.

INITFCB:
  ld de,12       ; preserve the name
  add hl,de
  ld b,24        ; reset FCB position
  xor a          ; fresh open or make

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
; error. The open's attribute bits are
; cleared from the name, so the new COM
; carries none. BDOS may change all
; registers.

NOFINAL:
  ld hl,FINFCB
  call INITFCB   ; probe has no position
  ld de,FINFCB
  ld c,15        ; BDOS open
  call BDOSFF    ; FFh is failure
  ret z          ; FFh means absent
  ld de,FINFCB
  ld c,16        ; BDOS close
  call BDOSFF    ; FFh is failure
  jr nz,FINALRO
  ld a,1         ; the close failed

; defer close warning

  ld (FINFAIL),a
  jp IOERR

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

; Open SRCFCB with fresh extent state.
; Only the first unresolved BAS lookup
; may try BAZ. A successful open sets
; SRCOPEN and pins that choice in
; EXPLICIT for later scans. Returns with
; source owned; a failed open status
; goes to IOERR. A fatal BDOS error may
; not return. BDOS may change every
; register.

OPENSRC:
  ld hl,SRCFCB
  call INITFCB   ; reopen at file start
  ld de,SRCFCB
  ld c,15        ; BDOS open
  call BDOSFF    ; FFh is failure
  jr nz,SRCOK    ; source is now owned

; disable type fallback

  ld a,(EXPLICIT)
  or a
  jp nz,IOERR    ; no other file lookup

  ld a,(SRCFCB+11)
  cp 'S'         ; BAS may retry as BAZ
  jp nz,IOERR    ; no other file lookup
  ld a,'Z'       ; try BAZ once

  ld (SRCFCB+11),a
  jr OPENSRC

SRCOK:
  ld a,1         ; fix later scan names

; source owned by us

  ld (SRCOPEN),a

; disable type fallback

  ld (EXPLICIT),a
  ret            ; source now fixed

; Close the owned source. Accept any
; non-FFh result, then clear SRCOPEN. On
; FFh, keep ownership set so ERROR can
; retry and diagnose cleanup. Returns
; only on success; BDOS may change every
; register.

CLOSESRC:
  ld de,SRCFCB
  ld c,16        ; BDOS close
  call BDOSFF    ; FFh is failure
  jp z,IOERR
  xor a          ; release source owner

; Cleanup must not close this FCB again.

  ld (SRCOPEN),a
  ret            ; source fully closed

; Return the next legal source byte in
; A, or zero at physical or text EOF.
; Preserve BC, DE and HL across record
; reads; BDOS may change index and
; alternate registers. Update HASH,
; SRCCOUNT and buffer cursors for
; consumed bytes, including text EOF.
; Invalid bytes or count wrap terminate.
; No flags result.

READBYTE:
  push bc        ; line length survives
  push de
  push hl        ; line cursor survives
  ld a,(EOFLAG)  ; EOF stays latched
  or a

  jp nz,READZERO

; unread record bytes

  ld a,(SRCLEFT)
  or a           ; record bytes remain?

; still inside this record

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
  ld a,128       ; one prefetched record

; unread record bytes

  ld (SRCLEFT),a

; Consume one buffered byte and fold it
; into the CRC before testing text EOF.

HAVEBYTE:
  ld a,(SRCIDX)  ; byte in source record
  ld e,a
  ld d,0         ; unsigned buffer index
  ld hl,SRCBUF
  add hl,de
  ld a,(hl)      ; consume, not prefetch

; Save the byte across CRC arithmetic.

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

; Count the consumed byte in 32 bits.
; A u24 record plus seven offset bits
; bounds the raw locator below 2 GiB.

  ld hl,(SRCCOUNT)
  inc hl         ; low consumed word

  ld (SRCCOUNT),hl
  ld a,h
  or l
  jr nz,COUNTED  ; no high-word carry

  ld hl,(SRCCOUNT+2)
  inc hl         ; carry into high word

; carry is committed

  ld (SRCCOUNT+2),hl
  bit 7,h        ; record range overflow

  jp nz,CAPACITY

COUNTED:
  ld a,(SRCIDX)  ; byte in source record
  inc a
  ld (SRCIDX),a

; Release exactly the consumed byte;
; another read waits until this is zero.

  ld a,(SRCLEFT)
  dec a

  ld (SRCLEFT),a

; Validate the byte included in the CRC.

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

; Read a physical source fragment into
; LINEBUF, with a zero terminator and
; LINELEN excluding CR/LF. PHYSLN is its
; line in the file. A CR ends a line,
; and so does an LF, except straight
; after a CR. Empty and EOF are told
; apart by EOFLAG. CRLF can
; yield an ignored empty fragment. At
; most 255 bytes fit; refuse the next
; before storing it. Changes AF, B and
; HL; DE survives.

READLINE:
  ld hl,(NLCOUNT)
  inc hl         ; this line's number

; its line in the file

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
  ld (hl),0      ; no CR pending now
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

; Publish the bounded line to SCAN.

  ld (LINELEN),a
  ret

; Reset the sequential reader's cursors,
; 32-bit consumed-byte count and CRC.
; No file is opened here. AF and HL
; change; BC and DE survive. Caller must
; reopen SRCFCB before reading.

RESETIN:
  xor a          ; fresh record cursors
  ld (EOFLAG),a
  ld (LASTCR),a  ; no CR read yet
  ld (SRCIDX),a

; no prefetched record

  ld (SRCLEFT),a
  ld hl,0
  ld (SRCCOUNT),hl

; no LF read yet

  ld (NLCOUNT),hl

; clear count high word

  ld (SRCCOUNT+2),hl
  ld hl,$FFFF    ; CRC-16 starting value
  ld (HASH),hl   ; same CRC each read
  ret
