; The sliding image window. While the
; arena has room no record moves. When
; the heap meets the image, every whole
; record below a kept tail goes to the
; work file, the tail moves down, and
; addresses move with DELTA. A field
; below the window is patched in the
; file, through the free memory above
; the cursor: at a label the line's room
; check has left a page there. Records
; go by random write, since a far patch
; moves the file's position. A driver
; keeps the arena-full error.

; Kept below the cursor at a slide.

WINTAIL   EQU   4096

; Kept instead when the arena is full.
; Far fields are patched in the file,
; so a short tail costs only speed.

MINTAIL   EQU   256

; slide sends the image's old records to
; the file. It reports an error if the
; tail is all there is, which means
; symbols and pending entries fill the
; arena. Keeps HL.

slide:
  push hl

; Nothing here applies to a driver.

  ld a,(DRVMODE)
  or a
  jp nz,erFull
  call lenOf     ; The window's bytes
                 ; less the tail may go.

  ld de,0-WINTAIL
  add hl,de      ; Carry set means bytes
                 ; above the tail.
  jr c,.cut
  ld de,WINTAIL-MINTAIL
  add hl,de      ; Now less the short
                 ; tail instead.
  jp nc,erFull   ; No carry: the image
                 ; is under even that.

.cut:
  ld a,l         ; Whole records only.
  and $80
  ld l,a
  or h
  jp z,erFull    ; Less than a record:
                 ; nothing can go.
  push hl
  ld a,(outMk)   ; outMk holds a jump
                 ; once the file is
                 ; made.
  cp $C3         ; The jump's opcode is
                 ; the mark.
  call nz,wOpen
  pop bc         ; BC is the bytes to
                 ; send.
  push bc        ; Preserve the byte
                 ; count for the rest
                 ; of the slide.

; They join the image's sum as
; they leave.

  ld de,(IMGBASE)
  push bc
  call sumImg
  pop bc

; Write from the window's start.

  ld de,(IMGBASE)

.rec:
  call wRec      ; wRec keeps BC and DE.
  ld hl,RECLEN
  add hl,de      ; DE moves up a record.
  ex de,hl
  ld hl,0-RECLEN
  add hl,bc      ; BC comes down a
                 ; record.
  ld b,h
  ld c,l
  ld a,b
  or c           ; Done when no bytes
                 ; remain.
  jr nz,.rec
  ex de,hl       ; The tail starts after
                 ; what was written.
  push hl        ; HL is where the tail
                 ; starts.
  ld hl,(PTR)
  pop de
  or a           ; Bytes from there to
                 ; the cursor.
  sbc hl,de
  ld b,h
  ld c,l         ; BC is the tail's
                 ; length.
  inc bc         ; A pending entry can
                 ; slide with a field
                 ; open.
  inc bc         ; Its two zeros at the
                 ; cursor move as well.
  ex de,hl       ; HL is the tail's
                 ; start again.

; To the window's first byte.

  ld de,(IMGBASE)
  ldir           ; Move the tail to the
                 ; window's start.
  dec de         ; DE stopped past the
                 ; field's two bytes.
  dec de
  ld (PTR),de    ; That is the new
                 ; cursor.
  pop de         ; The bytes that left.

; The window's old address.

  call orgOf     ; Plus what left, it
                 ; must stay below
                 ; 10000h.
  add hl,de      ; Carry: the window
                 ; would pass 10000h.
  jp c,erFull
  ld hl,(DELTA)  ; Memory less address
                 ; falls by the bytes
                 ; moved.
  or a
  sbc hl,de      ; DE is still the bytes
                 ; that left.
  ld (DELTA),hl
  call wWrap     ; The cursor must not
                 ; have passed FFFFh.
  pop hl
  ret

; alloc's way out: slide keeps the block
; in HL.

FULLAL    EQU   slide

; orgOf gives HL the window's first
; address: IMGBASE less DELTA. Changes
; BC.

orgOf:
  ld hl,(IMGBASE)
  ld bc,(DELTA)
  or a
  sbc hl,bc      ; HL is that address.
  ret

; lenOf gives HL the window's length:
; PTR less IMGBASE. Changes DE.

lenOf:
  ld hl,(PTR)
  ld de,(IMGBASE)
  or a
  sbc hl,de
  ret

; wWrap rejects a cursor that has passed
; FFFFh, which then lies below the
; window.

wWrap:
  call here      ; DE is the cursor's
                 ; address.
  call orgOf     ; The window's first
                 ; address.
  ex de,hl       ; HL is the cursor, DE
                 ; the window's start.
  or a           ; The subtraction above
                 ; can leave a carry.
  sbc hl,de      ; A cursor below the
                 ; window has wrapped.
  ret nc         ; No carry: at or above
                 ; the window.
  jp erFull

; wOpen makes the work file on the first
; slide, with output's own code: a RET
; put at outRec makes outMk a
; subroutine. Then outMk is overwritten
; with a jump to outTail, so output's
; checks at the end lead to the window's
; last writes.

wOpen:

; The file's first byte has
; this address.

  call orgOf
  ld (WBASE),hl  ; WBASE is that address
                 ; for the build.
  ld hl,outRec
  ld (hl),$C9    ; C9h is RET.
  call outMk     ; Runs to the RET just
                 ; planted.
  ld a,$C3       ; C3h is JP.
  ld (outMk),a
  ld hl,outTail

; output never makes the file again.

  ld (outMk+1),hl
  ret

; dma sets the DMA address to DE, into
; wBdos.

dma:
  ld c,FBDMA

; wBdos calls the BDOS keeping IX and
; IY, which the parser has in use.

wBdos:
  push ix
  push iy
  call BDOS      ; Registers go through
                 ; the BDOS.
  pop iy
  pop ix
  ret            ; A has the BDOS's
                 ; answer.

; bdosOk calls the BDOS, and fails on a
; disk error, FFh. A the answer plus 1.

bdosOk:
  call BDOS
  inc a
  jp z,erDisk
  ret

; wRw reads or writes one record by
; number, for BDOS function C, HL the
; record and DE the buffer address. A
; nonzero BDOS status ends the build
; with a disk error. Keeps DE.

wRw:
  push de
  push bc        ; C is needed after the
                 ; DMA call.

; The record number for a random read
; or write.

  ld (TMPFCB+33),hl
  call dma       ; DE is the record's
                 ; place.
  pop bc         ; Function C.
  ld de,TMPFCB
  call wBdos     ; Function C on the
                 ; work file.
  pop de
  or a           ; A BDOS status of zero
                 ; means it worked.
  ret z
  jp erDisk

; wRec writes the record at DE as the
; file's next. Keeps BC and DE.

wRec:
  push bc
  ld hl,(WRECN)  ; The next record
                 ; number.
  ld c,FBRANW    ; Written at its place,
                 ; not after the last.
  call wRw
  ld hl,(WRECN)
  inc hl         ; One more record has
                 ; gone.
  ld (WRECN),hl
  pop bc
  ret

; pendH turns a field's memory place
; into an address, which a slide cannot
; change, and queues the reference.
; Keeps HL and A.

pendH:
  push hl
  ex de,hl       ; HL is the field.
  ld de,(DELTA)
  or a
  sbc hl,de      ; Memory less DELTA is
                 ; its address.
  ex de,hl       ; DE is the address.
  pop hl
  jp pendV       ; pendV takes the
                 ; address as it would a
                 ; field.

; patchH patches a field with an address
; at IX+PADDR, in the window or in
; the file.

patchH:
  ld l,(ix+PADDR)

; HL is the field's address.

  ld h,(ix+PADDR+1)
  ld de,(WRECN)  ; Records written so
                 ; far.
  ld a,d         ; None is the usual
                 ; case.
  or e
  jr z,.near     ; Nothing has gone: the
                 ; field is in memory.
  push hl        ; Kept to rejoin the
                 ; near path.
  ld bc,(WBASE)  ; The offset in the
                 ; file gives the
                 ; record.
  or a
  sbc hl,bc      ; HL is the offset from
                 ; the file's start.
  ld a,l         ; Its low seven bits
                 ; are the place inside.
  and RECLEN-1

; wFar needs this if the field is far.

  ld (WFAROFF),a
  add hl,hl      ; Bit 15 and up, into a
                 ; record number.
  ld a,0
  rla
  ld l,h         ; Bits 7 to 15 of the
                 ; offset.
  ld h,a

; wFar needs this if the field is far.

  ld (WFARREC),hl
  or a           ; A record already
                 ; written means the
                 ; file.
  sbc hl,de      ; Carry: below the
                 ; records written.
  pop hl
  jr c,wFar      ; Carry: the field is
                 ; in the file.

.near:
  ld de,(DELTA)  ; In memory after all.
  add hl,de      ; Memory is address
                 ; plus DELTA.

; patch reads the field's place here.

  ld (ix+PADDR),l
  ld (ix+PADDR+1),h
  jp patch

; wFar patches a field in the file. A
; relative field this far away is out of
; range. The field's record comes in
; above the cursor, where patch can
; change it as usual.

wFar:

; patch could not check this
; one properly.

  ld a,(ix+PKIND)
  and $7F        ; Less the short mark.
  cp FK_REL      ; Past the tail, so out
                 ; of JR's reach too.
  jr nz,.read
  call atPlace   ; Point at the
                 ; reference.
  jp erFar

.read:
  call wRecRd    ; The field's record,
                 ; above the cursor.

; The field's place in the record
; just read.

  ld a,(WFAROFF)
  ld l,a
  ld h,0
  add hl,de      ; DE is that memory.
  ld (ix+PADDR),l
  ld (ix+PADDR+1),h
  call patch     ; Now the field holds
                 ; its value.

; The sum had zeros here: add the
; new bytes.

  ld a,(WFAROFF)
  ld l,a         ; HL is that byte in
                 ; the record's buffer.
  ld h,0
  ld de,(PTR)
  add hl,de
  call sumAt

; A word has a second byte.

  ld a,(ix+PKIND)
  and $7F        ; Less the short mark.
  cp FK_WORD
  jr nz,.back

; It may lie in the next record.

  ld a,(WFAROFF)
  cp RECLEN-1
  jr z,.back
  inc hl
  call sumAt

.back:

; Write the record back.

  ld hl,(WFARREC)
  ld de,(PTR)    ; Written back from the
                 ; same memory.
  ld c,FBRANW
  call wRw

; Was the field the record's last byte?

  ld a,(WFAROFF)
  inc a          ; Then a word's high
                 ; byte is in the next.
  cp RECLEN
  ret nz         ; Not the last byte:
                 ; done.

; Only a word reaches into the
; next byte.

  ld a,(ix+PKIND)
  and $7F        ; Less the short mark.
  cp FK_WORD
  ret nz         ; One byte fields are
                 ; done.

; wCross finishes a word across two
; records, with its high byte just past
; the record in memory. The next record
; is in the file, or is the
; window's first.

wCross:
  ld hl,(PTR)
  ld de,RECLEN
  add hl,de      ; Just past the record
                 ; that was read.
  ld a,(hl)      ; The word's high byte
                 ; landed here.
  push af        ; It is kept over the
                 ; next read.
  ld hl,(WFARREC)
  inc hl

; The next record's number.

  ld (WFARREC),hl
  ld de,(WRECN)  ; The next record:
                 ; written yet?
  or a
  sbc hl,de      ; Carry: it is in the
                 ; file.
  jr c,wcFile

; wcBase: the high byte is the window's
; first, still in memory.

wcBase:
  pop af

; The window starts with that record.

  ld hl,(IMGBASE)
  ld (hl),a      ; The high byte is the
                 ; record's first byte.
  ret

; wcFile: the high byte goes into the
; next record, in the file.

wcFile:
  call wRecRd
  pop af         ; The high byte again.
  ld (de),a      ; The record's first
                 ; byte.
  ex de,hl       ; It joins the sum too.
  call sumAt
  ex de,hl

; Then write it back.

  ld hl,(WFARREC)
  ld c,FBRANW
  jp wRw

; wRecRd reads record WFARREC to the
; cursor. Returns DE at it.

wRecRd:
  ld hl,(WFARREC)
  ld de,(PTR)    ; Reads into the free
                 ; memory above the
                 ; cursor.
  ld c,FBRAND    ; Function 33: read by
                 ; number.
  jp wRw

; fullFil continues a DS or gap of BC
; bytes that would pass the room left:
; fill what fits, slide, and go on. Ends
; the statement.

fullFil:

.loop:

; The heap's low end.

  ld hl,(HEAPLO)
  dec h          ; Two pages' margin
                 ; below it is kept.
  dec h
  ld de,(PTR)    ; Less the cursor.
  or a
  sbc hl,de
  jr c,.slide    ; No room at all: slide
                 ; first.
  jr z,.slide    ; Exactly none: the
                 ; same.
  push hl        ; Do all BC bytes fit?
  or a
  sbc hl,bc
  pop hl         ; HL is still the room.
  jr c,.fill     ; Less room than bytes:
                 ; fill the room.
  ld h,b         ; All of them: the
                 ; count is BC.
  ld l,c

.fill:
  push bc        ; Both counts are kept
                 ; over the fill.
  push hl
  ld b,h         ; BC is this part's
                 ; count.
  ld c,l
  ld hl,(PTR)
  ld a,(FILLB)   ; The fill byte, from
                 ; fill.
  ld (hl),a      ; First byte, then LDIR
                 ; copies it along.
  ld d,h
  ld e,l
  inc de         ; DE one past HL for
                 ; LDIR's ripple.
  dec bc         ; The first byte is
                 ; done already.
  ld a,b
  or c
  jr z,.one
  ldir           ; Copies the first byte
                 ; along.

.one:
  ld (PTR),de    ; The cursor moves past
                 ; this part.
  pop de         ; This part.
  pop hl         ; All of the count.
  or a           ; Bytes left to do.
  sbc hl,de      ; HL is what remains.
  ld b,h
  ld c,l
  ld a,b
  or c           ; Zero: the whole count
                 ; is done.
  jr z,.done

.slide:
  push bc
  call slide     ; Slide to make room
                 ; for the rest.
  pop bc
  jr .loop

.done:
  ld hl,(SRCP)   ; fill kept the source
                 ; here.
  jp stmtEnd

; outHook runs at the end of the source.
; With records written, the address
; check in output needs a DELTA that
; goes with the window's start at the
; file's start.

outHook:
  call hxEnd     ; Before DELTA or final
                 ; record padding moves.
  ld hl,(WRECN)  ; Records written?
  ld a,h
  or l
  jp z,output    ; None: the whole image
                 ; is in memory.
  call wWrap     ; Check the final
                 ; cursor as well.
  ld hl,(IMGBASE)
  ld de,(WBASE)
  or a           ; DE is the file's
                 ; first address.
  sbc hl,de      ; Now IMGBASE less
                 ; DELTA is that
                 ; address.
  ld (DELTA),hl
  jp output

; outTail writes the last records and
; goes on to the close. Zeros fill
; the last.

outTail:

; Whole records from the window's start?

  ld a,(IMGBASE)
  ld b,a         ; Low bytes are enough
                 ; for a place in a
                 ; record.
  ld a,(PTR)
  sub b          ; Seven bits show how
                 ; far into a record.
  and RECLEN-1
  jr z,.go
  ld hl,(PTR)    ; A zero pads the last
                 ; record.
  ld (hl),0
  inc hl
  ld (PTR),hl    ; The cursor moves past
                 ; it.
  jr outTail     ; On until whole.

.go:

; Records from the window's start.

  ld de,(IMGBASE)

.rec:
  ld hl,(PTR)
  or a
  sbc hl,de
  jp z,outClose  ; All gone: go and
                 ; close the file.
  call wRec      ; wRec keeps DE.
  ld hl,RECLEN
  add hl,de      ; On to the next 128
                 ; bytes.
  ex de,hl
  jr .rec

; errExit ends a failed build: no work
; file stays behind.

errExit:
  ld de,TMPFCB   ; Each work file, if it
                 ; got a name.
  call .del
  ld de,DBGFCB
  call .del
  ld de,SPLFCB
  call .del
  ld de,HXFCB
  call .del
  ld de,$FF00    ; The code an & piece
                 ; tests. It goes first.
  ld c,FBCODE
  call BDOS
  call errRec    ; With room freed, the
                 ; line for TED.
  jp 0           ; The build has failed:
                 ; back to the CCP.

.del:
  inc de         ; Offset 1 is the
                 ; name's first byte.
  ld a,(de)
  dec de
  or a           ; Zero: this file was
                 ; never begun.
  ret z
  ld c,FBDEL
  jp BDOS
