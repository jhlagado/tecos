; The symbol file, format 2, described
; in docs/format.md: the globals sorted
; by value from record 0, then the
; header. It is written to a work file
; at the end of assembly and renamed
; only with the output.

; dbgOpen makes the work file NAME.$$D,
; using the source basename. Called once
; the source has opened. Changes all
; registers but HL.

dbgOpen:
  push hl
  ld hl,FRAMES   ; The root's drive and
                 ; name.
  ld de,DBGFCB
  ld bc,TxtDbgW  ; With the work file's
                 ; type.
  call namTyp
  ld a,(OUTFCB)  ; A named output drive
  or a           ; is the debug file's
  jr z,.drv      ; too: NAME.TBG sits
  ld (DBGFCB),a  ; by the COM. Else the
                 ; source's drive stays.

.drv:
  ld de,DBGFCB   ; An old one left by a
                 ; reset goes.
  ld c,FBDEL
  call BDOS
  ld de,DBGFCB
  ld c,FBMAKE    ; A fresh work file.
  call BDOS
  inc a          ; FFh: the directory is
                 ; full.
  jp z,erDisk
  ld hl,DBGBUF   ; An empty buffer.
  ld (DBGP),hl
  pop hl         ; The caller's place in
                 ; the source.
  ret

TxtDbgW:
  DB "$$D"

TxtDbg:
  DB "TBG"

; dbgPut adds A to the file. A full
; record goes to the work file; DBGBUF
; ends page 0, so a low byte of zero
; shows when it is full. Keeps all
; registers but A and the flags.

dbgPut:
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
  call wBdos     ; The record is sent
                 ; from the buffer's
                 ; start.
  ld de,DBGFCB
  ld c,FBWRITE   ; Sequential, after the
                 ; last record.
  call wBdos
  or a           ; Non-zero: the disk is
                 ; full.
  jp nz,erDisk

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

; dbgWord adds the word HL to the
; file, low byte first. Keeps HL.

dbgWord:
  ld a,l         ; The low byte first.
  call dbgPut
  ld a,h         ; And the high byte, by
                 ; a tail call.
  jr dbgPut

; dbgSym adds an 8-byte symbol record
; for the record at HL, its name packed
; in RADIX-40. Takes A the format's
; flags, 0 for a global. Keeps HL.

dbgSym:
  push hl
  push af        ; Flags wait.
  call nameLen   ; B: the name's length.
  pop af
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
  bit 3,c        ; define left this bit
                 ; for a label.
  jr z,.equ
  or $10
  bit 0,c        ; A data label sets bit
  jr z,.equ      ; file bit 3.
  or $08

.equ:
  ld (DBGFLG),a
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
  call dbgPut
  ld a,(DBGFLG)  ; The record's flags
                 ; byte.
  or d           ; With bits 2 to 0 from
                 ; the word.
  call dbgPut
  pop hl         ; The value comes last.
  push hl
  inc hl         ; Past the link to the
                 ; value.
  inc hl
  ld a,(hl)      ; Its low byte.
  inc hl
  ld h,(hl)      ; Its high byte, in H.
  ld l,a
  call dbgWord   ; Two bytes of value
                 ; end the record.
  pop hl
  ret

.word:
  call .pack     ; C characters make the
                 ; word in DE.
  ex de,hl
  call dbgWord   ; The word goes out.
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
  and $7F        ; Bit 7 is the end.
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

; seal ends the source. The image's sum
; and end are taken now, before a
; driver's bytes change. Goes on to
; the output.

seal:

; Nothing precedes the globals, so the
; header's record field is 0.

  ld hl,(DBGRECS)
  ld (DBGGREC),hl
  call here      ; The image's end,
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
                 ; sumImg.
  ld c,l
  call sumImg    ; The sum is whole now.
  jp outHook     ; A driver's work comes
                 ; next, then the
                 ; output.

; sumImg adds BC bytes at DE to the
; image's sum. Keeps nothing but
; the sum.

sumImg:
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

; sumAt adds the byte at HL to the
; image's sum: for a field patched in
; the file. Keeps HL.

sumAt:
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

; dbgPad fills the current record
; with zeros.

dbgPad:
  ld a,(DBGP)    ; The buffer's start
                 ; shows it empty.
  cp DBGBUF&255
  ret z          ; An empty buffer needs
                 ; nothing.
  xor a          ; A zero byte.
  call dbgPut    ; dbgPut writes the
                 ; record when it fills.
  jr dbgPad      ; Until the buffer is
                 ; empty again.

; dbgGlob finishes the file: the globals
; sorted by value, then the header, then
; the close. Runs after a driver's
; labels are read, since it relinks the
; symbols. Changes all registers.

dbgGlob:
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
  call binAdd    ; The record joins the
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
  call merge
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
  call dbgSym
  ld a,(hl)      ; The next global, by
                 ; its link.
  inc hl
  ld h,(hl)
  ld l,a
  jr .out

.head:
  call dbgPad    ; The header starts a
                 ; record of its own.
  ld hl,TxtTDbg  ; Signature, version 2,
                 ; flags 0.
  ld b,6         ; Six bytes in all.

.sig:
  ld a,(hl)
  call dbgPut
  inc hl
  djnz .sig

; Memory less DELTA is the
; first address.

  ld hl,(IMGBASE)
  ld de,(DELTA)
  or a
  sbc hl,de      ; The window's base
                 ; less the delta.
  call dbgWord   ; Header word: first.

; The address seal recorded.

  ld hl,(DBGENDA)
  call dbgWord   ; Header word: end.

; The sum seal completed.

  ld hl,(DBGSUM)
  call dbgWord   ; Header word: sum.

; Where the globals started.

  ld hl,(DBGGREC)
  call dbgWord   ; Header word: globals
                 ; record.

; How many went out.

  ld hl,(DBGNGL)
  call dbgWord   ; Header word: count.
  call dbgPad    ; Zeros to the file's
                 ; end.
  ld de,DBGFCB
  ld c,FBCLOSE   ; The close puts the
                 ; directory right.
  call BDOS      ; It answers in A.
  inc a          ; FFh: the close
                 ; failed.
  jp z,erDisk
  ret

TxtTDbg:
  DB "TDBG",2,0

; dbgShip renames the work file to
; NAME.TBG once the output is in place.

dbgShip:
  call dbgTgt

; An earlier NAME.TBG goes only now.

  ld de,DBGFCB+16
  ld c,FBDEL
  call BDOS
  ld de,DBGFCB
  ld c,FBREN     ; Old name first, new
                 ; name at offset 16.
  jp BDOS        ; The final name is on
                 ; the disk.

; dbgTgt names NAME.TBG at offset 16,
; where a rename FCB has the new name.

dbgTgt:
  ld hl,DBGFCB
  ld de,DBGFCB+16
  ld bc,TxtDbg

; namTyp copies the drive and name at HL
; to DE, then the type at BC.

namTyp:
  push bc
  ld bc,9        ; Drive, then eight of
                 ; name.
  ldir
  pop hl         ; HL addresses the
                 ; three-byte type.
  ld c,3
  ldir
  ret

; binAdd merges the one record at HL
; into the sort's bins, where bin n
; holds a sorted list of 2^n records or
; nothing: the same steps as adding 1 to
; a binary count, each carry being a
; merge. Changes all registers.

binAdd:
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
  call merge     ; Merged with the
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

; merge merges the sorted lists at HL
; and DE by unsigned value, either of
; which may be empty. Returns HL at the
; result. It works through the links
; alone, so sorting needs no memory but
; the bins. Changes A, BC and DE.

merge:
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
