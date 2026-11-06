; Source normalization IO. The sorted
; index owns free TPA only during this
; phase. Canonical text is a private
; temporary, released before publishing
; the final COM. All disk operations use
; actual CP/M FCB services.

; Build a canonical source from numbered
; editor lines. Replace SRCFCB with its
; temporary name only after raw identity
; revalidation and checked output close.
; Failure retains/reports owned files.
; Returns with index released, CANOWN
; set and no open handles. Main and
; alternate registers are scratch.
; Caller has protected the final COM.

NORMAL:
  ld a,1         ; arena reserved now
  ld (NPHASE),a  ; guard owns the arena
  ld de,COMEND   ; reuse after compiler
  ld hl,(6)
  call NINIT     ; actual TPA ceiling
  jp c,CAPACITY  ; stop before collision
  call RESETIN
  call OPENSRC   ; settle BAS/BAZ lookup

; A raw locator is captured before its
; physical line is read. Blank fragments
; and CRLF's second byte cause no edits.

NCOLLECT:
  call MAKELOC
  call READLINE

  ld a,(LINELEN)
  ld (NREC+6),a  ; physical bytes only
  xor a
  ld (NREC+7),a  ; length fits one byte
  ld hl,LINEBUF  ; bounded physical line
  call EDLINE    ; header parsing only
  jp c,SLICE     ; invalid source header
  cp 2           ; ignore blank fragment
  jr z,NCEMPTY
  ld (NREC),de   ; numeric editor key
  ld hl,NREC     ; disjoint input record
  call NEDIT     ; last edit wins
  jp c,CAPACITY  ; stop before collision
  jr NCOLLECT

NCEMPTY:
  ld a,(EOFLAG)
  or a           ; blank before EOF?
  jr z,NCOLLECT
  call CLOSESRC  ; check owned close
  ld hl,(HASH)

; pin raw content CRC

  ld (NRAWCRC),hl

  ld hl,SRCCOUNT

; pin raw byte count

  ld de,NRAWSIZE
  ld bc,4        ; raw length identity
  ldir
  call MAKETEMP  ; claims canonical file
  call OPENSRC   ; random reads use FCB
  ld hl,(NBASE)
  ld (NITER),hl  ; saved disk cursor

; Visit retained entries in numeric
; order. Random rereads do not reuse the
; sequential reader's prefetched state.

NCANON:
  ld hl,(NITER)  ; sorted line cursor
  ld de,(NEND)
  or a
  sbc hl,de      ; exclusive index end
  jr z,NCANDONE  ; all retained lines
  call LOADLINE
  ld hl,LINEBUF  ; bounded physical line

  ld a,(LINELEN)

; retained physical text

  ld b,a

NCTEXT:
  ld a,(hl)
  call NPUT      ; byte-exact source
  inc hl
  djnz NCTEXT
  ld a,13        ; one canonical newline
  call NPUT
  ld hl,(NITER)  ; sorted line cursor
  ld de,8        ; next sorted entry
  add hl,de      ; descriptor after key
  ld (NITER),hl  ; saved disk cursor
  jr NCANON

NCANDONE:
  call CLOSESRC  ; check owned close
  ld a,$1A       ; text EOF before pad
  call NPUT
  ld a,(OUTIDX)  ; pending record bytes
  or a
  call nz,FLUSH  ; pad only the last one
  call RAWCHECK  ; recheck raw identity
  ld de,OUTFCB
  ld c,16        ; close canonical text
  call 5
  cp $FF         ; FFh alone is failure

; retain file diagnostic

  jp z,IOERR
  xor a          ; output handle closed

  ld (OUTOPEN),a
  ld hl,OUTFCB
  ld de,CANFCB   ; save recovery FCB
  ld bc,36       ; save recovery name
  ldir
  ld hl,OUTFCB
  ld de,SRCFCB   ; select scan source
  ld bc,12       ; redirect source scans
  ldir
  ld a,1         ; new canonical owner
  ld (CANOWN),a  ; transfer ownership
  xor a
  ld (OWNED),a   ; OUTFCB may be reused
  ld (NPHASE),a  ; release index arena
  ret

; Reset the sequential reader's cursors,
; 32-bit consumed-byte count and CRC.
; No file is opened here. AF and HL
; change; BC and DE survive. Caller must
; reopen SRCFCB before reading.

RESETIN:
  xor a          ; fresh record cursors
  ld (EOFLAG),a
  ld (SRCIDX),a

; no prefetched record

  ld (SRCLEFT),a
  ld hl,0

  ld (SRCCOUNT),hl

; clear count high word

  ld (SRCCOUNT+2),hl
  ld hl,$FFFF    ; CRC-16 starting value
  ld (HASH),hl   ; same CRC each read
  ret

; Populate NREC's locator from the raw
; consumed-byte count. Divide by 128 for
; the u24 record and retain low seven
; bits for its byte offset. The reader
; refuses offsets outside that format.
; Changes AF, BC, DE and HL. NREC's key
; and length are filled by NCOLLECT.

MAKELOC:

  ld a,(SRCCOUNT)
  and 127        ; byte within a record

; record-relative offset

  ld (NREC+5),a

  ld hl,SRCCOUNT
  ld de,NLOC     ; preserve raw position
  ld bc,4        ; private count copy
  ldir
  ld b,7         ; record size is 128

NLOCSHFT:
  ld hl,NLOC+3
  srl (hl)       ; unsigned 32-bit shift
  dec hl         ; carry to next byte
  rr (hl)
  dec hl         ; carry to next byte
  rr (hl)
  dec hl         ; carry to next byte
  rr (hl)
  djnz NLOCSHFT
  ld hl,NLOC
  ld de,NREC+2   ; locator record field
  ld bc,3        ; all 24 record bits
  ldir
  ret

; Revalidate the original raw file after
; canonical random reads, comparing CRC
; and all four consumed-length bytes.
; Close before returning. Any mismatch
; ends through CHANGED. IO failures
; retain their primary diagnostic.
; All main registers are scratch.

RAWCHECK:
  call RESETIN
  call OPENSRC   ; fresh independent FCB

NRAWLOOP:
  call READBYTE
  or a           ; consume raw bytes

; zero means EOF

  jr nz,NRAWLOOP
  call CLOSESRC  ; check owned close
  ld hl,(HASH)

  ld de,(NRAWCRC)
  or a
  sbc hl,de      ; same finite CRC
  jp nz,CHANGED  ; identity must match

  ld hl,SRCCOUNT

; pin raw byte count

  ld de,NRAWSIZE
  ld b,4         ; full length identity

NRAWLEN:
  ld a,(de)
  cp (hl)
  jp nz,CHANGED  ; identity must match
  inc hl
  inc de         ; next identity byte
  djnz NRAWLEN   ; all four length bytes
  ret

; Load the indexed physical line into
; LINEBUF using BDOS random reads. The
; offset plus255bytes may span3records.
; Each chunk is reread and compared.
; All statuses must be zero. Returns
; LINELEN and a zero-ended LINEBUF;
; changes all main registers. NITER and
; the index survive disk calls.

LOADLINE:
  ld hl,(NITER)  ; sorted line cursor
  ld de,2        ; skip numeric line key
  add hl,de      ; descriptor after key

  ld de,SRCFCB+33
  ld bc,3        ; CP/M random record
  ldir
  ld a,(hl)

; first-record offset

  ld (NOFFSET),a
  inc hl
  ld a,(hl)

; retained lines nonempty

  or a
  jp z,CHANGED

  ld (LINELEN),a
  ld (NLEFT),a   ; bytes still needed
  inc hl
  ld a,(hl)
  or a           ; 255-byte line bound
  jp nz,CHANGED  ; identity must match
  ld hl,LINEBUF  ; bounded physical line
  ld (NDEST),hl  ; cursor survives BDOS

NREADREC:
  ld de,SRCBUF
  ld c,26        ; random-read DMA
  call 5
  ld de,SRCFCB   ; select scan source
  ld c,33        ; real random read
  call 5
  or a
  jp nz,IOERR    ; refuse failed reread

  ld a,(NOFFSET)
  ld e,a
  ld d,0         ; unsigned offset byte
  ld hl,SRCBUF
  add hl,de      ; record data offset
  ld a,128
  sub e          ; bytes left in record
  ld b,a
  ld a,(NLEFT)
  cp b
  jr nc,NCHUNK
  ld b,a         ; shorter final chunk

NCHUNK:
  ld a,(NLEFT)
  sub b
  ld (NLEFT),a   ; bytes still needed
  ld a,b         ; save count for reread
  ld (NCHLEN),a
  ld c,b
  ld b,0         ; unsigned copy count
  ld de,(NDEST)
  ld (NCHDEST),de
  ldir           ; chunk lies within DMA
  ld (NDEST),de  ; advance output cursor

; bind paired read bytes

  call NVERIFY
  ld a,(NLEFT)
  or a

; exact requested length

  jr z,NLINEEND
  xor a          ; next record, offset0

; first-record offset

  ld (NOFFSET),a

  ld hl,SRCFCB+33
  inc (hl)       ; u24 record increment

; record carry done

  jr nz,NREADREC
  inc hl
  inc (hl)

; record carry done

  jr nz,NREADREC
  inc hl
  inc (hl)
  jp z,CAPACITY  ; refuse record wrap
  jr NREADREC

NLINEEND:
  xor a          ; parser terminator
  ld (de),a
  ret

; Reread the same raw record and compare
; only the requested bytes against the
; chunk already copied into LINEBUF.
; NCHDEST/NCHLEN survive BDOS. Reject a
; status failure or mismatched byte
; before writing canonical text. Main
; registers change; DE returns the
; exclusive chunk end, used by caller.
; The index survives.
; This detects one-off read faults, not
; identical paired faults or an atomic
; snapshot during concurrent edits.

NVERIFY:
  ld de,SRCBUF

; independent reread DMA

  ld c,26
  call 5
  ld de,SRCFCB
  ld c,33        ; same random record
  call 5
  or a           ; require read success
  jp nz,IOERR
  ld a,(NOFFSET)
  ld e,a
  ld d,0         ; unsigned chunk offset
  ld hl,SRCBUF
  add hl,de      ; verified data begins
  ld de,(NCHDEST)
  ld a,(NCHLEN)
  ld b,a         ; count is never zero

NCHECK:
  ld a,(de)

; original versus reread

  cp (hl)
  jp nz,CHANGED
  inc hl
  inc de         ; next requested byte
  djnz NCHECK
  ret

; Erase only this run's closed canonical
; temporary. Called before final rename,
; so erase failure cannot accompany a
; reported successful compilation. On
; FFh retains ownership for reporting.
; Returns with CANOWN clear on success;
; BDOS may change every register.

DROPCAN:
  ld a,(CANOWN)
  or a           ; no owned source file
  ret z
  ld de,CANFCB   ; save recovery FCB
  ld c,19        ; erase owned name
  call 5
  cp $FF         ; FFh alone is failure

; retain file diagnostic

  jp z,IOERR
  xor a
  ld (CANOWN),a  ; file no longer owned
  ret
