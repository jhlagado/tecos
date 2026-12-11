; The program file, NAME.TBG, version 3,
; described in docs/tbg3.md and written
; by tbg.asm. It is written to a work
; file as TAS reads and renamed only
; with the output.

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
  ld hl,(DBRECS)    ; One more record.
  inc hl
  ld (DBRECS),hl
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

; seal ends the source. The image's sum
; and end are taken now, before a
; driver's bytes change. Goes on to
; the output.

seal:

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

; keyAt moves HL to the sort's key, at
; MKOFF in the record. Changes A.

keyAt:
  ld a,(MKOFF)
  add a,l
  ld l,a
  adc a,h
  sub l
  ld h,a
  ret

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
  call keyAt     ; BC takes the key of
  ld c,(hl)      ; HL's first record.
  inc hl
  ld b,(hl)
  ex de,hl       ; HL takes the key of
  call keyAt     ; DE's.
  ld a,(hl)
  inc hl         ; Value's low byte.
  ld h,(hl)
  ld l,a         ; HL is its value.
  or a           ; Carry if DE's first
                 ; is the smaller.
  sbc hl,bc
  pop de
  pop hl
  jr nc,.take    ; Of equal keys, HL's
                 ; first: the sort keeps
                 ; their order.
  ex de,hl       ; DE's is taken, and
  call .step     ; the lists change
  ex de,hl       ; back.
  jr .loop

.take:
  call .step
  jr .loop       ; On until a list runs
                 ; out.

.step:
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
  ret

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
