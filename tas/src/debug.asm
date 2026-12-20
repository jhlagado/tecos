; The program file, NAME.TBG, version 4,
; described in docs/tbg4.md and written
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
  call bdosOk    ; FFh: the directory
                 ; is full.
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
  inc l          ; 128 bytes held when L
                 ; wraps to zero.
  ld (DBGP),hl   ; Its successor.
  pop hl
  ret nz

dbgFlush:
  push hl        ; The caller's
                 ; registers wait over
                 ; the write.
  push de
  push bc
  ld de,DBGBUF
  ld (DBGP),de   ; The buffer starts
                 ; again.
  call dma       ; The record is sent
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
  call lenOf     ; HL the bytes the
                 ; window still holds,
                 ; summed now. A slide
                 ; has summed what went
                 ; before.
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
; with zeros. Returns the next record
; number in HL.

dbgPad:
  ld a,(DBGP)    ; The buffer's start
                 ; shows it empty.
  cp DBGBUF&255
  jr nz,.pad
  ld hl,(DBRECS)
  ret

.pad:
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

; Add the records of list HL to the
; sort. Bin n holds a sorted list of
; 2^n records or nothing. Adding one
; record works like a binary increment.
; Each carry merges two lists.

reAdd:
  ld a,h
  or l
  ret z
  ld e,(hl)      ; Save the rest of the
  ld (hl),0      ; list and detach one
  inc hl         ; record.
  ld d,(hl)
  ld (hl),0
  dec hl
  push de
  ex de,hl       ; DE is the carry.
  ld hl,SBINS    ; HL at bin 0.

.bin:
  ld c,(hl)
  inc hl
  ld b,(hl)
  ld a,b
  or c
  jr z,.put      ; Empty bin.
  ld (hl),0      ; Clear it before
  dec hl         ; carrying the merged
  ld (hl),0      ; list to the next.
  push hl
  ld h,b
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
  pop hl
  jr reAdd

; merge merges the sorted lists at HL
; and DE by unsigned value, either of
; which may be empty. Returns HL at the
; result. It works through the links
; alone, so sorting needs no memory but
; the bins. Changes A, BC and DE.

merge:
  ld bc,MHEAD    ; BC points to the link
                 ; for the next record.

.loop:
  ld a,h
  or l
  jr z,.right    ; Only DE remains.
  ld a,d
  or e
  jr z,.link     ; Only HL remains.
  push bc
  push hl
  push de
  ld a,(MKOFF)   ; Same key offset in
  ld c,a         ; both records.
  ld b,0
  add hl,bc
  ex de,hl
  add hl,bc
  ld a,(de)
  ld c,a
  inc de
  ld a,(de)
  ld b,a         ; BC is the left key.
  ld a,(hl)
  sub c
  inc hl
  ld a,(hl)
  sbc a,b        ; Carry selects the
  pop de         ; right list. Ties go
  pop hl         ; to the left.
  pop bc
  jr nc,.take
  ex de,hl

.take:
  ld a,l         ; Append HL. Keep the
  ld (bc),a      ; carry until the two
  inc bc         ; lists are back in
  ld a,h         ; their original order.
  ld (bc),a
  ld b,h
  ld c,l
  ld a,(hl)      ; Follow its link.
  inc hl
  ld h,(hl)
  ld l,a
  jr nc,.loop
  ex de,hl
  jr .loop

.right:
  ex de,hl

.link:
  ld a,l         ; Attach the remaining
  ld (bc),a      ; list in one step.
  inc bc
  ld a,h
  ld (bc),a
  ld hl,(MHEAD)
  ret
