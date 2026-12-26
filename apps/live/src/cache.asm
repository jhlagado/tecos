; A small cache of records of the .LIN,
; .REF and .SYM files. Each slot has a
; tag: the file number (0 for empty),
; the record, and 1 if it was written.
; Slots are reused in turn; a written
; one goes back to its file first.

CACHEN    EQU   4   ; A power of two.
TAGSZ     EQU   4
F_RWRITE  EQU   34  ; Random write.

; Empty the cache, writing nothing.

cClear:
  ld hl,CTag

; With CNext, CErr,

  ld b,CACHEN*TAGSZ+4
  jp zeroB       ; CMiss.

%IF LIVEX+DISK

; Write every written slot back. Keeps
; nothing.

cFlush:
  ld b,0

.slot:
  push bc
  call cBack
  pop bc
  inc b
  ld a,b
  cp CACHEN
  jr nz,.slot
  ret
%ENDIF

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

.find:
  ld a,(hl)
  cp c
  jr nz,.skip
  inc hl
  ld a,(hl)
  dec hl
  cp e
  jr nz,.skip
  inc hl
  inc hl
  ld a,(hl)
  dec hl
  dec hl
  cp d
  jr z,.found

.skip:
  inc hl
  inc hl
  inc hl
  inc hl
  inc b
  ld a,b
  cp CACHEN
  jr nz,.find
  ld a,(CNext)   ; A miss: the next
  ld b,a         ; slot in turn.
  ld a,(CLast)   ; never the last one
  cp b           ; used, so that two
  jr nz,.take    ; records can be held
  inc b          ; at once.
  ld a,b
  and CACHEN-1
  ld b,a

.take:
  ld a,b
  inc a
  and CACHEN-1
  ld (CNext),a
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
  inc hl
  ld (hl),0
  ld hl,(CMiss)
  inc hl
  ld (CMiss),hl
  push bc        ; The slot.
  call cSlot     ; HL its buffer.
%IF SAVE+DISK
  ld a,(FreshTbl)
  or a
  jr z,.read
  call freshRec
  jr nc,.read
  pop bc
  jr .zeros

.read:
%ENDIF
  push hl
  ld a,c
  call cFcb      ; HL the FCB.
  ex de,hl       ; DE the FCB, HL the
  pop bc         ; record, BC the
  push bc        ; buffer.
  ld a,F_RREAD
  call recIo
  pop hl
  pop bc
  jr nc,.done
%IF SAVE+DISK

; Import can extend a table. On
; save a missing record is fatal.

  ld d,a
  ld a,(Reading)
  or a
  ld a,d
  jr nz,.missing
%ENDIF
  cp 1           ; Past the end: zeros.
  jr z,.zeros
  cp 4
  jr z,.zeros

.missing:
  ld a,1
  ld (CErr),a

.zeros:
  push bc
  push hl
  ld b,128
  call zeroB
  pop hl
  pop bc
  jr .done

.found:
  call cSlot

.done:
  ld a,b
  ld (CLast),a
  pop de
  pop bc
  ret

%IF LIVEX

; Mark the slot of the last cGet
; written. Keeps all but flags.

cDirty:
  push af
  push bc
  push hl
  ld a,(CLast)
  ld b,a
  call cTagP
  inc hl
  inc hl
  inc hl
  ld (hl),1
  pop hl
  pop bc
  pop af
%ELSE

FreshTbl: DB    0
FreshEnd: DS    6   ; LIN, REF, SYM.

; DE record, C file. Carry for a new
; record and advance that file's end.
; Keep BC, DE and the buffer in HL.

freshRec:
  ld a,c
  or a
  ret z
  push bc
  push hl
  add a,a
  ld l,a
  ld h,0
  ld bc,FreshEnd-2
  add hl,bc
  ld a,e
  sub (hl)
  inc hl
  ld a,d
  sbc a,(hl)
  jr c,.old
  ld (hl),d
  dec hl
  ld (hl),e
  inc (hl)
  jr nz,.new
  inc hl
  inc (hl)

.new:
  scf
  jr .done

.old:
  or a

.done:
  pop hl
  pop bc
%ENDIF
  ret

%IF DISK

; Mark the slot of the last cGet
; written. Keeps all but flags.

cDirty:
  push af
  push bc
  push hl
  ld a,(CLast)
  ld b,a
  call cTagP
  inc hl
  inc hl
  inc hl
  ld (hl),1
  pop hl
  pop bc
  pop af
  ret
%ENDIF

; Write slot B back if it was written.
; Keeps nothing.

cBack:
  call cTagP
  ld a,(hl)
  or a
  ret z          ; Empty.
  push hl
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  ld a,(hl)
  ld (hl),0      ; Clean from now.
  pop hl
  or a
  ret z          ; Not written.
  ld a,(hl)      ; The file.
  push de        ; The record.
  call cSlot
  push hl        ; The buffer.
  call cFcb
  ex de,hl
  pop bc
  pop hl
  ld a,F_RWRITE
  call recIo
  ret nc
  ld a,1
  ld (CErr),a
  ret

; HL to slot B's tag. Keeps BC, DE.

cTagP:
  ld a,b
  add a,a
  add a,a
  ld hl,CTag
  add a,l
  ld l,a
  ret nc
  inc h
  ret

; HL to slot B's buffer. Keeps BC, DE.

cSlot:
  push de
  ld h,b
  ld l,0
  srl h
  rr l
  ld de,CBuf
  add hl,de
  pop de
  ret

; HL to file A's FCB. Keeps BC, DE.

cFcb:
  push bc
  ld hl,Fcbs
  ld bc,FCBLEN
  or a
  jr z,.done

.next:
  add hl,bc
  dec a
  jr nz,.next

.done:
  pop bc
  ret

%IF LIVEX+SAVE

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
%ENDIF
