; A small cache of records of the .LIN,
; .REF and .SYM files. Each slot has a
; tag: the file number (0 for empty),
; the record, and 1 if it was written.
; Slots are reused in turn; a written
; one goes back to its file first.

CACHEN    EQU   4
TAGSZ     EQU   4
F_RWRITE  EQU   34  ; Random write.

; Empty the cache, writing nothing.

cClear:
  ld hl,CTag

; With CNext and

  ld b,CACHEN*TAGSZ+3
  jp zeroB       ; CMiss.

; Record HL of file A, read if need be.
; HL is left at its 128 bytes and CLast
; at its slot. Keeps BC and DE. A failed
; read sets CErr and leaves zeros; one
; past the end of the file leaves zeros.

cGet:
  push bc
  push de
  ex de,hl       ; DE is the record.
  ld c,a
  ld hl,CTag
  ld b,0

; Advance past each tag once. A hit
; needs only B, the slot number.

.find:
  ld a,(hl)
  inc hl
  cp c
  jr nz,.three
  ld a,(hl)
  inc hl
  cp e
  jr nz,.two
  ld a,(hl)
  cp d
  jr z,.found
  dec hl

.three:
  inc hl

.two:
  inc hl
  inc hl
  inc b
  ld a,b
  cp CACHEN
  jr nz,.find

; Scan only on a miss.

  ld hl,CTag
  ld b,0

.victim:
  ld a,(hl)
  cp c
  jr nz,.nextTag
  ld a,(CLast)   ; Keep the last slot.
  cp b
  jr nz,.take

.nextTag:
  inc hl
  inc hl
  inc hl
  inc hl
  inc b
  ld a,b
  cp CACHEN
  jr nz,.victim
  ld b,(hl)      ; CNext follows CTag.

.take:
  ld a,(CNext)
  cp b
  call z,cNextB
  push bc
  push de
  call cBack     ; Write it back first.
  pop de
  pop bc
  call cTagP
  ld (hl),c
  inc hl
  ld (hl),e
  inc hl
  ld (hl),d

; cBack left a clean tag.

  ld hl,(CMiss)
  inc hl
  ld (CMiss),hl
  ld c,F_RREAD
  call cIo
  jr nc,.done
  push bc
  push hl
  ld b,128
  call zeroB
  pop hl
  pop bc
  jr .done

.found:

; Advance on a hit too, so a second
; lookup cannot evict this record.

  ld a,(CNext)
  cp b
  call z,cNextB
  call cSlot

.done:
  ld a,b
  ld (CLast),a
  pop de
  pop bc
  ret

; All four slots remain available.

cNextB:
  inc a
  and CACHEN-1
  ld (CNext),a
  ret

; Mark the slot of the last cGet
; written. Keeps all but flags.

cDirty:
  push af
  xor a
  ld (IxCount),a
  push bc
  push hl
  ld a,(CLast)
  ld b,a
  call cFlag
  ld (hl),1
  pop hl
  pop bc
  pop af
  ret

; Write slot B back if it was written.
; Keeps nothing.

cFlag:
  call cTagP
  inc hl
  inc hl
  inc hl
  ret

cBack:
  call cFlag
  ld a,(hl)
  or a
  ret z          ; empty slots are clean
  push hl
  ld c,F_RWRITE
  call cIo
  pop hl
  xor a          ; an error sets CErr
  ld (hl),a      ; clear before reuse
  ret

; B slot, C function. Hold the slot
; until the transfer succeeds.

cIo:
  push bc
  call cTagP
  ld a,(hl)
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  push de
  call cSlot
  push hl
  ld hl,Fcbs     ; files 1..3
  ld de,FCBLEN

.fcb:
  add hl,de
  dec a
  jr nz,.fcb
  ex de,hl
  ld a,c
  pop bc
  pop hl
  push bc
  call recIo
  pop hl
  pop bc
  ret nc
  bit 1,c        ; write (34), not read
  jr nz,.bad
  cp 1
  scf
  ret z
  cp 4
  scf
  ret z

.bad:
  push bc
  call ioAsk
  pop bc
  jr cIo

; N retries the interrupted transfer.
; Only Y abandons the whole session.
; Changed blocks to the card. Ask until
; it takes them.

ioFlush:
  ld c,48
  call BDOS
  inc a
  ret nz

ioAsk:
  xor a
  ld (IxCount),a
  ld c,48        ; what was written
  call BDOS
  call keyPoll   ; ignore a held key
  ld hl,IoMsg
  ld bc,$0302
  call TEC_SVC

.key:
  call keyPoll   ; no buffered answers
  jr z,.key
  cp K_Y
  jr z,.quit
  cp K_N
  jr nz,.key
  jr ioFlush

.quit:
  ld sp,StackTop
  ld a,'Q'
  jp endEdit
IoMsg:    DB    "N Retry Y lose edits"

; HL to slot B's tag. Keeps BC, DE.

cTagP:
  ld a,b
  add a,a
  add a,a
  ld hl,CTag
  jp plusA

; HL to slot B's buffer. Keeps BC, DE.

cSlot:

; Both callers have saved DE.

  ld h,b
  ld l,0
  srl h
  rr l
  ld de,CBuf
  add hl,de
  ret

; HL to byte HL of file A, in the cache.
; Keeps BC, DE.

tbAt:
  push bc
  push af
  ld a,l
  and 127
  ld c,a
  add hl,hl
  ld l,h
  ld h,0
  rl h
  pop af
  call cGet
  ld b,0
  add hl,bc
  pop bc
  ret
