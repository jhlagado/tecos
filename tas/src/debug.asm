; The debug file, format 2, described in
; docs/format.md. Statements and regions
; are streamed to a work file as they
; are assembled, private groups as
; scopes close and part lengths as files
; end. At the end come the part names,
; the sorted globals and the header. The
; work file is renamed only with
; the output.

; DBGOPEN makes the work file NAME.$$D,
; using the source basename, and opens
; the stream. Called once the source has
; opened. Changes all registers but HL.

DBGOPEN:
  push hl
  ld hl,FRAMES   ; The root's drive and
                 ; name.
  ld de,DBGFCB
  ld bc,TXTDBGW  ; With the work file's
                 ; type.
  call NAMTYP
  ld de,DBGFCB   ; An old one left by a
                 ; reset goes.
  ld c,FBDEL
  call BDOS
  ld de,DBGFCB
  ld c,FBMAKE    ; A fresh work file.
  call BDOS
  inc a          ; FFh: the directory is
                 ; full.
  jp z,ERDISK
  ld hl,DBGBUF   ; An empty buffer.
  ld (DBGP),hl
  ld a,$FF       ; FFh is no kind and no
                 ; part yet.

; The first byte will start a region.

  ld (DBGKIND),a
  ld (DBGPART),a
  pop hl         ; The caller's place in
                 ; the source.
  ret

TXTDBGW:
  DB "$$D"

TXTDBG:
  DB "TBG"

; DBGPUT adds A to the stream. A full
; record goes to the work file; DBGBUF
; ends page 0, so a low byte of zero
; shows when it is full. Keeps all
; registers but A and the flags.

DBGPUT:
  push hl
  ld hl,(DBGP)   ; The next free byte.
  ld (hl),a
  inc l
  ld (DBGP),hl   ; Its successor.
  ld a,l         ; 128 bytes held?
  or a
  pop hl
  ret nz
  push hl        ; The caller's
                 ; registers wait over
                 ; the write.
  push de
  push bc
  ld de,DBGBUF
  ld (DBGP),de   ; The buffer starts
                 ; again.
  ld c,FBDMA
  call WBDOS     ; The record is sent
                 ; from the buffer's
                 ; start.
  ld de,DBGFCB
  ld c,FBWRITE   ; Sequential, after the
                 ; last record.
  call WBDOS
  or a           ; Non-zero: the disk is
                 ; full.
  jp nz,ERDISK

; Counted, for the header.

  ld hl,(DBGRECS)
  inc hl
  ld (DBGRECS),hl
  pop bc         ; The caller's
                 ; registers are
                 ; unchanged.
  pop de
  pop hl
  ret

; DBGWORD adds the word HL to the
; stream, low byte first. Keeps HL.

DBGWORD:
  ld a,l         ; The low byte first.
  call DBGPUT
  ld a,h         ; And the high byte, by
                 ; a tail call.
  jr DBGPUT

; DBGTAG adds a tagged entry's opening:
; 00h, then the tag in A.

DBGTAG:
  push af        ; The tag waits for the
                 ; zero.
  xor a          ; The opening zero.
  call DBGPUT
  pop af
  jr DBGPUT      ; Sent by a tail call.

; DBGITEM records that bytes of kind A
; are about to be emitted at the cursor.
; A new kind, or a break in the
; addresses, starts a region, and the
; first bytes of a line start a
; statement. Keeps BC, DE and HL.

DBGITEM:
  push hl
  push de
  push bc
  ld hl,DBGKIND
  cp (hl)        ; The same kind, going
                 ; on from the last?
  ld (hl),a
  push af        ; The answer waits;
                 ; HERE changes the
                 ; flags.
  call HERE
  ex de,hl       ; HL is the address of
                 ; the first byte.
  pop af
  jr z,.state
  add a,$20      ; Tag 20h + kind, then
                 ; the address.
  call DBGTAG
  call DBGWORD

.state:

; This line has its statement already?

  ld a,(DBGDONE)
  or a
  jr nz,.out
  inc a          ; Now it will have.
  ld (DBGDONE),a
  call DBGSTMT

.out:
  pop bc         ; The caller's
                 ; registers are
                 ; unchanged.
  pop de
  pop hl
  ret

; DBGSTMT writes a statement at address
; HL, for the current line: one byte if
; address and line each move by 1 to 15,
; longer if not, and an entry of its own
; if the part has changed. Changes
; all registers.

DBGSTMT:

; The step from the last
; statement's address.

  ld de,(DBGADDR)

; The next step counts from this one.

  ld (DBGADDR),hl
  or a
  sbc hl,de      ; The difference, in
                 ; HL.
  ex de,hl       ; NIBBLE takes it in
                 ; DE.
  call NIBBLE    ; A is the step, or 0
                 ; if it does not fit.
  add a,a        ; It makes the byte's
                 ; high half.
  add a,a
  add a,a
  add a,a
  ld c,a

; The same for the line.

  ld hl,(LINENO)
  ld de,(DBGLINE)
  ld (DBGLINE),hl
  or a
  sbc hl,de      ; The line's step this
                 ; time.
  ex de,hl
  call NIBBLE    ; A is that step, or 0.
  ld b,a         ; The low half, kept
                 ; apart for the test
                 ; below.

; This file's part number, in
; its record.

  ld hl,(CURNAME)
  inc hl         ; Past the record's
                 ; link and state.
  inc hl
  inc hl
  ld e,(hl)

; The part of the last statement.

  ld a,(DBGPART)
  cp e           ; A change of part has
                 ; its own form.
  jr nz,.part
  ld a,b         ; The statement byte,
                 ; both halves.
  or c
  jr z,.tag      ; Neither fits: the
                 ; tagged form.
  call DBGPUT    ; The byte itself.

; An address that did not fit follows.

  ld hl,(DBGADDR)
  inc c          ; A zero high half
                 ; means no address
                 ; fitted.
  dec c
  call z,DBGWORD

; So does a line that did not fit.

  ld hl,(DBGLINE)
  inc b          ; A zero low half means
                 ; no line fitted.
  dec b
  call z,DBGWORD
  ret

.part:
  ld a,e         ; Tag 10h carries part,
                 ; address and line.
  ld (DBGPART),a
  ld a,$10
  call DBGTAG    ; The tag's opening.

; Then the part's number.

  ld a,(DBGPART)
  call DBGPUT
  jr .both       ; The address and line
                 ; are the common tail.

.tag:
  ld a,$01       ; Tag 01h carries
                 ; address and line.
  call DBGTAG    ; The tag's opening.

.both:
  ld hl,(DBGADDR)
  call DBGWORD   ; The address, in full.

; The line, in full.

  ld hl,(DBGLINE)
  jp DBGWORD

; NIBBLE tests the step DE: A is its
; value if it is from 1 to 15,
; otherwise 0.

NIBBLE:
  ld a,d         ; A high byte means a
                 ; step above 15.
  or a
  jr nz,.far
  ld a,e         ; The low byte must
                 ; be below 16.
  cp 16          ; A step of 1 to 15 is
                 ; returned as it is.
  ret c

.far:
  xor a          ; Zero steps and long
                 ; ones both give 0.
  ret

; DBGSYM adds an 8-byte symbol record
; for the record at HL, its name packed
; in RADIX-40. Takes A the format's
; flags, bit 7 for a private. Keeps HL.

DBGSYM:
  push hl
  ld de,RFLAG    ; The flags and name
                 ; follow the value.
  add hl,de      ; HL at the flags byte.
  ld c,(hl)
  or $40         ; The format's
                 ; "defined" bit.
  bit 6,c        ; A negative equate has
                 ; bit 5.
  jr z,.pos
  or $20

.pos:
  bit 3,c        ; DEFINE left this bit
                 ; for a label.
  jr z,.equ
  or $10

.equ:
  ld (DBGFLG),a
  ld a,c         ; B counts the name's
                 ; characters.
  and FLLEN      ; Length less one is
                 ; held in the flags.
  inc a          ; Now the true length.
  ld b,a
  ld c,3         ; The first word holds
                 ; three characters.
  call .word
  ld c,3         ; The second word holds
                 ; three more.
  call .word
  ld c,2         ; The third word holds
                 ; the last two.
  call .pack
  ld a,e         ; Its high bits share a
                 ; byte with the flags.
  call DBGPUT
  ld a,(DBGFLG)  ; The record's flags
                 ; byte.
  or d           ; With bits 2 to 0 from
                 ; the word.
  call DBGPUT
  pop hl         ; The value comes last.
  push hl
  inc hl         ; Past the link to the
                 ; value.
  inc hl
  ld a,(hl)      ; Its low byte.
  inc hl
  ld h,(hl)      ; Its high byte, in H.
  ld l,a
  call DBGWORD   ; Two bytes of value
                 ; end the record.
  pop hl
  ret

.word:
  call .pack     ; C characters make the
                 ; word in DE.
  ex de,hl
  call DBGWORD   ; The word goes out.
  ex de,hl
  ret

.pack:
  ld de,0        ; DE becomes C
                 ; characters in base
                 ; 40.

.char:
  push hl
  ld h,d         ; HL starts as the word
                 ; so far.
  ld l,e
  add hl,hl      ; Four times the word.
  add hl,hl
  add hl,de      ; Five times: HL plus
                 ; the old DE.
  add hl,hl      ; Forty times, after
                 ; three more doublings.
  add hl,hl
  add hl,hl
  ex de,hl       ; DE holds the product.
  pop hl
  xor a          ; Past the name, the
                 ; pad is 0.
  inc b          ; Are any characters
                 ; left?
  dec b
  jr z,.add
  dec b          ; One fewer now.
  inc hl         ; HL starts at the
                 ; flags, before the
                 ; name.
  ld a,(hl)
  sub 'A'-1      ; Letters become 1 to
                 ; 26.
  jr c,.digit
  cp 27
  jr c,.add
  ld a,37        ; The underscore is 37.
  jr .add

.digit:
  add a,$2B      ; Digits become 27 to
                 ; 36.

.add:
  add a,e        ; In with the word so
                 ; far.
  ld e,a
  jr nc,.nc
  inc d

.nc:
  dec c          ; The word's next
                 ; character.
  jr nz,.char
  ret

; DBGPRIV writes the private group of
; the scope closing: a count, then a
; record for each. Called only with at
; least one private. Changes
; all registers.

DBGPRIV:
  ld a,$30       ; The group's tag.
  call DBGTAG
  ld hl,(PRIVH)  ; Count along the list.
  ld de,0

.cnt:
  inc de
  ld a,(hl)      ; The record's link,
                 ; low byte.
  inc hl
  ld h,(hl)      ; And its high byte.
  ld l,a
  or h           ; A zero link ends the
                 ; scope's list?
  jr nz,.cnt
  ex de,hl
  call DBGWORD   ; The count first.
  ld hl,(PRIVH)

.rec:
  ld a,$80       ; The format's private
                 ; bit.
  call DBGSYM
  ld a,(hl)      ; The next private.
  inc hl         ; Its link, high byte.
  ld h,(hl)
  ld l,a
  or h           ; A zero link ends the
                 ; group.
  jr nz,.rec
  ret

; DBGLEN writes a file's length as the
; file ends: the records read less what
; lies after the first ^Z in the window
; still held. A ^Z in an earlier window,
; or padding skipped inside a comment,
; is not subtracted from the length.
; The recorded length is then too large.
; Takes the file's place from RECS and
; the window. Changes all registers.

DBGLEN:
  ld a,$60
  call DBGTAG    ; The tag of a part's
                 ; length.

; This file's number is in its record.

  ld hl,(CURNAME)
  inc hl
  inc hl
  inc hl
  ld a,(hl)
  call DBGPUT    ; The part's number.
  ld hl,WBUF     ; The first ^Z; the
                 ; sentinel stops the
                 ; search.
  ld a,EOFCH     ; What CPIR looks for.
  ld bc,0        ; A count that cannot
                 ; run out first.
  cpir
  dec hl         ; HL is at it.
  ex de,hl
  ld hl,(WEND)   ; The sentinel's
                 ; address.
  or a
  sbc hl,de      ; Bytes from the ^Z to
                 ; the window's end.
  jr nc,.in
  ld hl,0

.in:
  ex de,hl
  ld hl,(RECS)   ; A:HL becomes
                 ; RECS*128: the file so
                 ; far.
  xor a          ; A collects the bit
                 ; shifted out.
  srl h
  rr l
  rra            ; Bit 0 of RECS lands
                 ; in bit 7.
  ld c,h         ; The top byte.
  ld h,l         ; The middle byte.
  ld l,a         ; The low byte.
  or a
  sbc hl,de      ; Less what lies past
                 ; the end of text.
  ld a,c
  sbc a,0
  ld c,a
  call DBGWORD   ; Three bytes, low
                 ; first.
  ld a,c
  jp DBGPUT

; SEAL ends the source. The last private
; group, the part names and the end
; entry finish the stream. The image's
; sum and end are taken now, before a
; driver's bytes change. Goes on to
; the output.

SEAL:
  ld hl,(PRIVH)  ; The last scope's
                 ; privates, if any.
  ld a,h
  or l

; Written while the scope's list is
; still whole.

  call nz,DBGPRIV
  ld a,$50       ; The parts, by number.
  call DBGTAG
  ld a,(NPARTS)  ; The number of names
                 ; to come.
  call DBGPUT
  ld hl,(NAMEL)  ; Newest first: turn
                 ; the list round.
  ld de,0        ; The new list starts
                 ; empty.

.turn:
  ld c,(hl)      ; The next file.
  inc hl         ; Link's high byte; BC
                 ; keeps the old link.
  ld b,(hl)
  ld (hl),d      ; This file's link goes
                 ; backward.
  dec hl
  ld (hl),e
  ex de,hl
  ld h,b         ; On to the next file.
  ld l,c
  ld a,h         ; A zero link ends the
                 ; old list.
  or l
  jr nz,.turn
  ex de,hl       ; HL is the root now.

.part:
  push hl
  ld de,NNAME    ; Eleven bytes of name
                 ; and type.
  add hl,de      ; HL at the name.
  ld b,11

.nm:
  ld a,(hl)
  call DBGPUT
  inc hl
  djnz .nm       ; The name goes out
                 ; whole, with its type.
  pop hl
  ld a,(hl)      ; The next file along.
  inc hl
  ld h,(hl)
  ld l,a
  or h           ; A zero link ends the
                 ; list.
  jr nz,.part
  ld a,$FF       ; The end entry.
  call DBGTAG
  call DBGPAD    ; The globals start on
                 ; a record.

; The header records which one.

  ld hl,(DBGRECS)
  ld (DBGGREC),hl
  call HERE      ; The image's end,
                 ; exclusive.
  ld (DBGENDA),de
  ld hl,(PTR)    ; What is still in
                 ; memory is summed now.

; A slide has summed what went before.

  ld de,(IMGBASE)
  or a
  sbc hl,de      ; HL is the bytes the
                 ; window still holds.
  ld b,h         ; BC counts them for
                 ; SUMIMG.
  ld c,l
  call SUMIMG    ; The sum is whole now.
  jp OUTHOOK     ; A driver's work comes
                 ; next, then the
                 ; output.

; SUMIMG adds BC bytes at DE to the
; image's sum. Keeps nothing but
; the sum.

SUMIMG:
  ld hl,(DBGSUM)

.loop:
  ld a,b
  or c
  jr z,.end      ; BC at zero: all bytes
                 ; are in.
  ld a,(de)      ; The next byte of the
                 ; image.
  add a,l        ; Into the low half of
                 ; the sum.
  ld l,a
  jr nc,.nc      ; The carry reaches the
                 ; high half.
  inc h

.nc:
  inc de
  dec bc
  jr .loop

.end:

; The sum is kept.

  ld (DBGSUM),hl
  ret

; SUMAT adds the byte at HL to the
; image's sum: for a field patched in
; the file. Keeps HL.

SUMAT:
  push hl
  ld e,(hl)      ; The byte, widened to
                 ; a word.
  ld d,0
  ld hl,(DBGSUM)
  add hl,de

; The sum is kept.

  ld (DBGSUM),hl
  pop hl
  ret

; DBGPAD fills the current record
; with zeros.

DBGPAD:
  ld a,(DBGP)    ; The buffer's start
                 ; shows it empty.
  cp DBGBUF&255
  ret z          ; An empty buffer needs
                 ; nothing.
  xor a          ; A zero byte.
  call DBGPUT    ; DBGPUT writes the
                 ; record when it fills.
  jr DBGPAD      ; Until the buffer is
                 ; empty again.

; DBGGLOB finishes the file: the globals
; sorted by value, then the header, then
; the close. Runs after a driver's
; labels are read, since it relinks the
; symbols. Changes all registers.

DBGGLOB:
  ld hl,HASHT    ; Every chain of the
                 ; hash index.

; Each bucket is a word.

  ld b,HASHMSK+1

.bkt:
  push bc        ; B counts the buckets
                 ; left.
  ld e,(hl)      ; DE is the bucket's
                 ; first record.
  inc hl
  ld d,(hl)
  inc hl
  push hl        ; The bucket table's
                 ; place.

.rec:
  ld a,d         ; A zero link ends the
                 ; chain.
  or e
  jr z,.next     ; On to the next
                 ; bucket.
  push de
  ld hl,RFLAG    ; The defined flag
                 ; controls inclusion
                 ; in the global list.
  add hl,de      ; HL at the flags byte.
  ld a,(hl)
  cpl            ; Bit 7 of A: never
                 ; defined, as an absent
                 ; DEPS.
  pop hl         ; HL is this record.
  ld e,(hl)      ; The next record,
                 ; before the link
                 ; changes.
  inc hl
  ld d,(hl)
  dec hl         ; HL at the record's
                 ; start.
  or a           ; The sign flag shows
                 ; bit 7.
  jp m,.rec      ; Left out: on to the
                 ; next record.
  push de

; One more global for the header.

  ld de,(DBGNGL)
  inc de
  ld (DBGNGL),de
  call BINADD    ; The record joins the
                 ; sort.
  pop de         ; DE is the chain's
                 ; next record.
  jr .rec

.next:
  pop hl
  pop bc
  djnz .bkt      ; Every bucket of the
                 ; hash index.
  ld hl,SBINS    ; Merge the bins
                 ; together.
  ld de,0        ; An empty list to
                 ; merge into.
  ld b,SBINCNT

.all:
  push bc        ; B counts the bins
                 ; left.
  ld c,(hl)      ; This bin's list,
                 ; perhaps empty.
  inc hl
  ld b,(hl)
  inc hl
  push hl        ; The bin table's
                 ; place.
  ld h,b
  ld l,c         ; HL is that list.
  call MERGE
  ex de,hl       ; DE is the list so
                 ; far.
  pop hl
  pop bc
  djnz .all      ; Each bin joins the
                 ; list so far.
  ex de,hl       ; HL is the whole list,
                 ; by value.

.out:
  ld a,h         ; A zero link ends the
                 ; list.
  or l
  jr z,.head
  xor a          ; A global has no
                 ; private bit.
  call DBGSYM
  ld a,(hl)      ; The next global, by
                 ; its link.
  inc hl
  ld h,(hl)
  ld l,a
  jr .out

.head:
  call DBGPAD    ; The header starts a
                 ; record of its own.
  ld hl,TXTTDBG  ; Signature, version 2,
                 ; flags 0.
  ld b,6         ; Six bytes in all.

.sig:
  ld a,(hl)
  call DBGPUT
  inc hl
  djnz .sig

; Memory less DELTA is the
; first address.

  ld hl,(IMGBASE)
  ld de,(DELTA)
  or a
  sbc hl,de      ; The window's base
                 ; less the delta.
  call DBGWORD   ; Header word: first.

; The address SEAL recorded.

  ld hl,(DBGENDA)
  call DBGWORD   ; Header word: end.

; The sum SEAL completed.

  ld hl,(DBGSUM)
  call DBGWORD   ; Header word: sum.

; Where the globals started.

  ld hl,(DBGGREC)
  call DBGWORD   ; Header word: globals
                 ; record.

; How many went out.

  ld hl,(DBGNGL)
  call DBGWORD   ; Header word: count.
  call DBGPAD    ; Zeros to the file's
                 ; end.
  ld de,DBGFCB
  ld c,FBCLOSE   ; The close puts the
                 ; directory right.
  call BDOS      ; It answers in A.
  inc a          ; FFh: the close
                 ; failed.
  jp z,ERDISK
  ret

TXTTDBG:
  DB "TDBG",2,0

; DBGSHIP renames the work file to
; NAME.TBG once the output is in place.

DBGSHIP:
  call DBGTGT

; An earlier NAME.TBG goes only now.

  ld de,DBGFCB+16
  ld c,FBDEL
  call BDOS
  ld de,DBGFCB
  ld c,FBREN     ; Old name first, new
                 ; name at offset 16.
  jp BDOS        ; The final name is on
                 ; the disk.

; DBGTGT names NAME.TBG at offset 16,
; where a rename FCB has the new name.

DBGTGT:
  ld hl,DBGFCB
  ld de,DBGFCB+16
  ld bc,TXTDBG

; NAMTYP copies the drive and name at HL
; to DE, then the type at BC.

NAMTYP:
  push bc
  ld bc,9        ; Drive, then eight of
                 ; name.
  ldir
  pop hl         ; HL addresses the
                 ; three-byte type.
  ld c,3
  ldir
  ret

; BINADD merges the one record at HL
; into the sort's bins, where bin n
; holds a sorted list of 2^n records or
; nothing: the same steps as adding 1 to
; a binary count, each carry being a
; merge. Changes all registers.

BINADD:
  ld (hl),0      ; A list of one.
  inc hl         ; The link's high byte
                 ; too.
  ld (hl),0
  dec hl         ; HL at the record
                 ; again.
  ex de,hl       ; DE is the carry.
  ld hl,SBINS    ; HL at bin 0.

.bin:
  ld a,(hl)      ; This bin's list.
  inc hl         ; Both bytes of the
                 ; head: zero is empty.
  or (hl)
  jr z,.put      ; Empty: the carry
                 ; stops here.
  ld a,(hl)      ; The bin's list, high
                 ; byte.
  ld (hl),0      ; The bin is emptied as
                 ; it is read.
  dec hl         ; Down to the link's
                 ; low byte.
  ld c,(hl)      ; C is its low byte.
  ld (hl),0      ; And that byte is
                 ; cleared too.
  push hl        ; The bin's place waits
                 ; over the merge.
  ld h,a         ; HL is the bin's list.
  ld l,c
  call MERGE     ; Merged with the
                 ; carry, it is the
                 ; carry.
  ex de,hl       ; DE is the carry.
  pop hl
  inc hl         ; On to the next bin.
  inc hl
  jr .bin

.put:
  ld (hl),d      ; The carry settles in
                 ; this bin.
  dec hl
  ld (hl),e      ; Low byte too.
  ret

; MERGE merges the sorted lists at HL
; and DE by unsigned value, either of
; which may be empty. Returns HL at the
; result. It works through the links
; alone, so sorting needs no memory but
; the bins. Changes A, BC and DE.

MERGE:
  ld bc,MHEAD    ; MHEAD acts as a link
                 ; before the first.
  ld (MTAIL),bc  ; The first record
                 ; links in there.

.loop:
  ld a,h
  or l           ; A zero head: empty.
  jr z,.deres    ; HL's list has run
                 ; out.
  ld a,d
  or e           ; A zero head: empty.
  jr z,.link     ; So has DE's: both end
                 ; the same way.
  push hl        ; Each list's place
                 ; waits over the
                 ; compare.
  push de
  inc hl         ; BC takes the value of
                 ; HL's first record.
  inc hl         ; The value follows the
                 ; link.
  ld c,(hl)
  inc hl         ; Value's low byte,
                 ; then the high.
  ld b,(hl)
  ex de,hl       ; HL takes the value of
                 ; DE's.
  inc hl
  inc hl         ; The value follows the
                 ; link.
  ld a,(hl)
  inc hl         ; Value's low byte.
  ld h,(hl)
  ld l,a         ; HL is its value.
  or a           ; Carry if DE's first
                 ; is the smaller.
  sbc hl,bc
  pop de
  pop hl
  jr nc,.take
  ex de,hl       ; The list to take from
                 ; is always HL.

.take:
  call .tie      ; The chosen record
                 ; joins the result.
  ld (MTAIL),hl  ; Its link is where the
                 ; next one goes.
  ld a,(hl)      ; HL moves along its
                 ; list.
  inc hl
  ld h,(hl)
  ld l,a         ; HL at its next
                 ; record.
  jr .loop       ; On until a list runs
                 ; out.

.deres:
  ex de,hl       ; What is left of the
                 ; other list.

.link:
  call .tie      ; The rest joins the
                 ; result whole.
  ld hl,(MHEAD)  ; The whole list.
  ret

.tie:
  ld bc,(MTAIL)  ; Link the result's
                 ; last record to HL.
  ld a,l
  ld (bc),a
  inc bc         ; The other byte of the
                 ; link.
  ld a,h
  ld (bc),a
  ret
