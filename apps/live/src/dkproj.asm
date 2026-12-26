; The open project: the value table and
; the checkpoints in memory, and the
; edits, reconciliation and save on the
; files. The target is held at its
; origin, PjOrg: 0100h for a COM, 4000h
; for a MON-3 program, a BIN.

; The most symbols.

SYMMAX    EQU   1536

; Its most lines.

LINEMAXN  EQU   9216
NONE      EQU   $FFFF

; Value table states.

ED_FIND   EQU   3   ; Ctrl+F's.

; Edit errors, after asLine's 1 to 3.

E_FULL    EQU   5   ; No symbol slot.
E_ROOM    EQU   6   ; No room.
E_LINE    EQU   7   ; No such line.

intern:
  ld (InName),de
  ld hl,0
  ld b,8

.hash:
  push bc
  ld b,h
  ld c,l
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,bc      ; Times 33.
  ld a,(de)
  inc de
  add a,l
  ld l,a
  jr nc,.nc
  inc h

.nc:
  pop bc
  djnz .hash
  ld de,(PjCap)  ; At most every slot.
  ld (InTries),de
  jr .mask

.next:           ; The next slot.
  ld hl,(InTries)
  dec hl
  ld (InTries),hl
  ld a,h
  or l
  jr z,.full
  ld hl,(InSlot)
  inc hl

.mask:           ; Wrapped in the table.
  ld de,(PjCap)
  ld a,d
  cp 6
  jr nz,.binary

; Reduce the hash and wrap every
; subsequent probe at six pages.

  ld a,h

.mod:
  sub 6
  jr nc,.mod
  add a,6
  ld h,a
  jr .slot

.binary:
  dec de
  ld a,l
  and e
  ld l,a
  ld a,h
  and d
  ld h,a

.slot:
  ld (InSlot),hl
  call btAt
  ld a,(hl)
  or a
  jr z,.new
  ld de,(InName)
  ld b,8

.same:
  ld a,(de)
  cp (hl)
  jr nz,.next
  inc hl
  inc de
  djnz .same
  ld hl,(InSlot)
  ret

.full:
  ld a,E_FULL
  jp asErr

.new:
  ld a,(VwEd)    ; Ctrl+F only looks.
  cp ED_FIND
  scf
  ret z
  push hl
  ld hl,(PjCap)  ; At most seven
  ld d,h         ; eighths full.
  ld e,l
  srl d
  rr e
  srl d
  rr e
  srl d
  rr e
  or a
  sbc hl,de
  ld de,(PjSyms)
  inc de
  or a
  sbc hl,de
  pop hl
  jr c,.full
  ld (PjSyms),de
  ex de,hl
  ld hl,(InName)
  ld bc,8
  ldir
  xor a
  ld (de),a      ; Named, undefined.
  ld hl,(InSlot)
  ret

; I and R: the line of text at HL as
; line EdFirst, replacing EdRemove
; lines. Carry and A an error. The
; importer only appends. No deletion,
; compaction or downstream index repairs
; until the final scan.

replace:
  xor a
  ld (RcOk),a
  call coMark
  ld hl,(PjLines)
  ld de,LINEMAXN
  or a
  sbc hl,de
  jr nc,.bad
  ld hl,(PjRefs)
  ld (BgRef),hl
  ld a,(AsRefN)
  ld e,a
  ld d,0
  add hl,de
  ld a,h
  cp 32
  jr nc,.bad
  ld (PjRefs),hl
  ld hl,(PjLen)
  ld (BgOff),hl
  ld a,(AsLen)
  ld e,a
  add hl,de
  ld (PjLen),hl
  ex de,hl
  ld hl,(ImLen)
  or a
  sbc hl,de
  jr c,.bad
  ld hl,(PjLines)
  inc hl
  ld (PjLines),hl
  jp edPut

.bad:
  ld a,E_ROOM
  jp asErr
PKLEAD    EQU   16

; Encode a Disk import row directly
; from LnLen, LnFlags, LnSym and AsRefs.
; DE advances over the packed row.
; A source ordinal belongs to the
; metadata stream. Keep it in LnSym.
; Import-only streams. A stream holds
; the next record number, a used count
; and a zero-padded 128-byte record.
; X02 holds packed rows. X03 holds a
; header and two directory records
; with PKORIGIN. The control uses
; four and a source ordinal stream.

psRows:   DS    131
psDir:    DS    131
psLimit   EQU   $

psInit:
  xor a
  ld hl,psRows
  ld (hl),a
  ld de,psRows+1
  ld bc,psLimit-psRows-1
  ldir
  inc a
  ld (psDir),a
  ld a,PKLEAD
  ld (psRows+2),a
  ret

; DE is the end of the new row.

psAdd:
  push ix
  ld hl,pkBuffer
  ld a,e
  sub l
  ld ix,psRows
  call psPut
  jr c,.out
  ld a,(EdFirst)
  and 127
  jr nz,.name
  ld ix,psDir
  ld hl,pkMark
  ld a,3
  call psPut
  jr c,.out

.name:

; A missing slot means the source
; ordinal is DB00h plus the row.
; Refuse any other import mapping.

  ld hl,(LnSym)
  ld a,h
  cp $DB
  jr c,.valid
  ld de,$DB00
  sbc hl,de
  ld de,(EdFirst)
  or a
  sbc hl,de
  jr z,.valid
  scf
  jr .out

.valid:
  or a

.out:
  pop ix
  ret

; Copy A bytes from HL, splitting a
; row at every record boundary.

psPut:
  ld c,a

.next:
  push ix
  pop de
  push hl
  ld l,(ix+2)
  ld h,0
  ld a,128
  sub l
  cp c
  jr c,.take
  ld a,c

.take:
  ld b,a
  add a,l
  ld (ix+2),a
  add hl,de
  inc hl
  inc hl
  inc hl
  ex de,hl
  pop hl
  ld a,c
  sub b
  ld c,b
  ld b,0
  ldir
  bit 7,(ix+2)
  jr z,.done
  push af
  push hl
  call psWrite
  pop hl
  pop bc
  ret c
  ld c,b
  ld a,c
  or a
  jr nz,.next

.done:
  or a
  ret

psFlush:
  ld a,(ix+2)
  or a
  ret z

psWrite:
  push ix
  pop hl
  ld de,psRows
  or a
  sbc hl,de
  ld a,1
  jr z,.file
  inc a

.file:
  call cFcb
  ex de,hl
  push ix
  pop hl
  inc hl
  inc hl
  inc hl
  ld b,h
  ld c,l
  ld l,(ix+0)
  ld h,(ix+1)
  ld a,F_RWRITE
  push ix
  call recIo
  pop ix
  ret c
  inc (ix+0)
  jr nz,.clear
  inc (ix+1)

.clear:
  push ix
  pop hl
  inc hl
  inc hl
  ld b,129
  call zeroB
  or a
  ret

; Publish lengths only after the data
; and all directory records pass.

psFinish:
  push ix
  ld ix,psRows
  call psFlush
  jr c,.out
  ld ix,psDir

.pad:
  ld a,(psDir)
  cp 3
  jr z,.head
  call psWrite
  jr nc,.pad
  jr .out

.head:
  xor a
  ld (psDir),a
  ld hl,PjLines
  ld de,psDir+3
  ld bc,4
  ldir
  ld hl,pkHot
  ld bc,3
  ldir

; The first appended row has no
; original source position.

  ld hl,PjLines
  ld bc,2
  ldi
  ldi
  ld a,1
  ld (de),a
  call psWrite

.out:
  pop ix
  ret

pkRow:
  ld hl,(EdFirst)
  ld a,h
  or l
  jr nz,.check
  ld hl,pkHot
  ld b,3
  call zeroB
  ld a,PKLEAD
  ld (pkHot),a
  ld hl,0

.check:
  ld a,l
  and 127
  jr nz,.encode
  ld hl,pkHot
  ld de,pkMark
  ld bc,3
  ldir

.encode:
  ld de,pkBuffer
  ld a,(LnLen)
  cp 7
  jr nc,.long
  ld b,a
  ld a,(LnFlags)
  and $CE        ; length and 0/1 refs
  jr nz,.long
  ld a,(LnFlags)
  bit 0,a
  jr z,.tag
  add a,7        ; move bit 0 to bit 3

.tag:
  or b
  ld b,a
  ld a,(LnSym+1)
  cp $DB
  jr nc,.short
  set 6,b

.short:
  ld a,b
  ld (de),a
  inc de
  jr .slot

.long:
  ld a,255
  ld (de),a
  inc de
  ld hl,LnLen
  ldi
  ldi
  ld a,(LnSym+1)
  cp $DB
  ld a,0
  adc a,0        ; definition present
  ld (de),a
  inc de

.slot:
  ld a,(LnSym+1)
  cp $DB
  jr c,.def
  jr .fields

.def:
  ld hl,LnSym
  ldi
  ldi

.fields:
  ld a,(AsRefN)
  or a
  jr z,.finish
  ld b,a
  ld hl,AsRefs

.ref:
  push bc
  push hl
  call pkRef
  pop hl
  ld bc,REFSZ
  add hl,bc
  pop bc
  djnz .ref

; The row stream can exceed 64 KiB.
; At most 9216 source ordinals fit
; in 18432 bytes, so two bytes suffice
; for their running offset.

.finish:
  ld h,d
  ld l,e
  ld bc,pkBuffer
  or a
  sbc hl,bc
  ld bc,(pkHot)
  add hl,bc
  ld (pkHot),hl
  jr nc,pkEnd
  ld hl,pkHot+2
  inc (hl)

pkEnd:
  ret

; Three-byte offsets in file order.

pkHot:    DS    3
pkMark:   DS    3

; Offset, field, fixed, slot, addend,
; form. A simple direct operand needs
; only the combined tag and slot.

pkRef:
  ld a,(hl)
  cp 16
  jr nc,.full
  ld b,a
  inc hl
  ld a,(hl)
  cp 15
  jr nc,.back
  rlca
  rlca
  rlca
  rlca
  or b
  ld c,a
  inc hl
  ld a,(hl)
  inc hl
  push hl
  inc hl
  inc hl
  or (hl)
  inc hl
  or (hl)
  ld b,a
  inc hl
  ld a,(hl)
  dec a
  or b
  pop hl
  jr nz,.other
  ld a,c
  ld (de),a
  inc de
  ldi
  ldi
  ret

.other:
  dec hl
  dec hl

.back:
  dec hl

.full:
  ld a,255
  ld (de),a
  inc de
  ld bc,3
  ldir
  push hl
  ld bc,4
  add hl,bc
  ld a,(hl)
  pop hl
  ld (de),a
  inc de
  ld bc,4
  ldir
  ret

; Long header, slot and 15 escapes.

pkBuffer: DS    6+9*15

edPut:

; The name map owns guest RAM until
; all statements have been read.

  ld hl,(BgOff)
  push hl
  ld a,(AsLen)
  ld (LnLen),a
  ld a,(AsKind)
  rlca
  rlca
  rlca
  rlca
  ld hl,AsRefN
  or (hl)
  ld (LnFlags),a
  ld hl,(EdDefId)
  bit 7,h
  jr z,.slot
  ld hl,(EdFirst)
  ld de,$DB00
  add hl,de

.slot:
  ld (LnSym),hl
  call pkRow
  call psAdd
  jp c,asErr
  pop de         ; BgOff.
  ld a,(AsDefK)
  or a
  jr z,.refs
  push de
  ld hl,(EdDefId)
  call btAt      ; its slot
  ld de,12
  add hl,de
  ld de,(EdFirst)   ; its row plus one
  inc de
  ld (hl),e
  inc hl
  ld (hl),d
  pop de
  ld hl,(EdDefId)
  cp 2
  jr z,.equate
  push hl
  ld hl,(PjOrg)
  add hl,de
  ex de,hl
  pop hl
  push hl
  push de
  call btKind
  pop de
  inc hl
  inc hl
  ld (hl),e
  inc hl
  ld (hl),d
  dec hl
  dec hl
  dec hl
  ld (hl),1

  pop hl
  jr .refs

.equate:
  call btKind
  ld (hl),2
  inc hl
  ld a,(AsDefS)
  ld (hl),a
  inc hl
  ld de,(AsDefV)
  ld (hl),e
  inc hl
  ld (hl),d

.refs:
  or a
  ret
