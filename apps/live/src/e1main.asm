; Point at the session name except
; during clipboard file operations.

IxCount   EQU   SESSION+217

; Z for the plain checks: a plain
; project, or one rich line replaced
; by code without fields. Otherwise
; A is still the project kind.

smKind:
  cp 3
  ret z
  cp 10
  ret nz
  ld hl,(EdRemove)
  dec hl
  ld a,h
  or l
  ld hl,AsRefN
  or (hl)
  ld a,10
  ret

; Keep the Debugger index for one
; same-length change to code without
; fields in a saved project. Every
; edit has already cleared smSame.
; smFast checks the ticket. Runs after
; ramEdit, before the ticket is cleared
; and RAM changes.

smMark:
  ld a,(RcOk)
  sub 2
  ld hl,AsRefN
  or (hl)
  ret nz         ; pending, or REF
  ld a,(IxCount)
  ld (smSame),a
  ld hl,(LcOff)
  ld (smAt),hl
  ld a,(AsLen)
  ld (smLen),a
  ret

; One instruction for another. Keep
; every instruction boundary and the
; same label, if any. References are
; reconciled on save before resume.

ramEdit:
  ld a,(StopTag)
  or a
  ret z
  ld hl,(EdRemove)
  dec hl         ; one replaced line
  ld a,h
  or l
  jr nz,.end
  ld hl,(EdFirst)
  call lnGet
  ld a,(LnFlags)
  and $F0        ; old kind, not refs
  ld hl,AsKind
  or (hl)
  jr nz,.end     ; data declaration
  ld a,(LnLen)
  or a
  jr z,.end      ; blank or definition
  ld hl,AsLen
  cp (hl)
  jr nz,.end
  call symOf     ; HL is old symbol
  ld a,(AsDefK)
  jr nz,.named
  or a
  jr nz,.end     ; adding a label
  jr .patch

.named:
  dec a
  jr nz,.end     ; removing a label
  call symAt
  ld de,AsDefN
  call cmp8
  jr nz,.end     ; renaming a label

.patch:
  ld a,'P'
  ld (StopTag),a
  ld hl,PatchMsg
  jp msgStr

.end:
  jp endAsk
PatchMsg: DB    "Patched. Esc",0

; Skip spaces at HL. A the byte there,
; Z at the text's end.

skipSp:
  ld a,(hl)
  inc hl
  cp ' '
  jr z,skipSp
  dec hl
  or a
  ret

; I and R: the line of text at HL as
; line EdFirst, replacing EdRemove
; lines. Carry and A an error. Bound the
; general writer before accepting an
; edit. Its slot map takes two bytes per
; slot. Each name takes 14 bytes. Allow
; two index bytes per statement (records
; <=48 bytes, marks at 512 or 32
; statements), including DB chunks of
; eight, labels and the envelope.

edLine:
  xor a
  ld (smSame),a
  push hl
  ld hl,(EdFirst)
  call locate
  ld de,(LcOff)
  inc d          ; COM origin
  pop hl

; Take the line at HL: its own slot, the
; one way in for code of the same length
; and, for all else, the fourth bank.

  xor a
  ld (nmNewN),a
  call asLine
  jp c,nmUndo
  ld (AsSp),sp   ; a full table ends
                 ; here
  ld a,(AsDefK)
  or a
  jr z,.named
  ld de,AsDefN
  call nmSlot
  jp c,nmUndo
  ld (EdDefId),hl
  jr .rows       ; never in place

.named:
  ld a,(AsLen)
  or a
  ld a,1         ; no statement
  scf
  ret z

; In place: a row of code by as much
; code, with the same number of fields.
; Only a plain project keeps a field's
; row, as nothing else writes it anew.

  ld hl,(EdRemove)
  dec hl
  ld a,h
  or l
  ld hl,(PjFlt)  ; nor with a fault to
  or h           ; be counted again
  or l
  ld hl,AsKind
  or (hl)
  jr nz,.rows
  ld a,(SESSION+134)
  cp 3
  jr z,.plain
  ld a,(AsRefN)
  or a
  jr nz,.rows

.plain:
  ld hl,(EdFirst)
  call lnGet
  ld a,(LnFlags)
  cp 2
  jr nc,.rows
  ld hl,AsRefN
  cp (hl)
  jr nz,.rows
  call symOf
  jr nz,.rows
  ld a,(LnLen)
  ld hl,AsLen
  cp (hl)
  jr nz,.rows
  ld a,(AsRefN)
  or a
  call nz,newRef
  jr nc,.same
  or a
  jp nz,nmUndo   ; out of range

.rows:
  jp toApAdd

.same:
  call ramEdit
  jp c,nmUndo
  call smMark
  xor a
  ld (smTag),a
  ld (IxCount),a
  ld a,(AsRefN)
  or a
  call z,rowMark    ; Z back
  call nz,putRef

pkImage:
  ld de,(LcOff)
  inc d          ; COM at 0100h
  ld hl,AsBytes
  ld a,(AsLen)
  ld c,a
  ld b,0
  ldir
  ld a,1         ; needs Save
  ld (SESSION+131),a
  ld hl,RcOk
  cp (hl)
  ret nc         ; pending or bound
  ld (hl),a      ; saved, now bound
  or a
  ret

; Match a compact direct field at
; offset one. A word takes three
; bytes in all, a relative jump two.
; Carry with A 0 leaves it to the rows.

newRef:
  ld a,(AsLen)
  cp 3
  ld bc,$0111    ; word, packed tag
  jr z,.check
  cp 2
  jr nz,.bad
  ld bc,$0221    ; relative, tag

.check:
  ld a,(pkTag)
  cp c
  jr nz,.bad
  ld hl,(AsRefs)    ; offset and field
  ld c,1
  sbc hl,bc      ; the compare was equal
  jr nz,.bad
  ld a,(AsRefs+3)
  dec a          ; a name alone
  jr nz,.bad
  ld hl,(AsRefs+4)
  ld (InSlot),hl
  ld a,h
  inc a
  jr z,.bad      ; $ is not a label
  call stGet
  cp ST_DEF+ST_LABEL
  jr nz,.bad
  call vtGet
  ld a,(AsLen)
  cp 2
  jr z,.rel
  ld (AsBytes+1),de
  or a
  ret

.rel:

; DE target minus the PC after JR.
; Bias by 128 to check both ends
; of the signed range in one test.

  ld hl,(LcOff)
  inc h          ; COM at 0100h
  inc hl
  inc hl
  ex de,hl
  or a
  sbc hl,de
  ld e,l
  ld bc,128
  add hl,bc
  ld a,h
  or a
  jr nz,.range
  ld a,e
  ld (AsBytes+1),a
  or a
  ret

.range:
  ld a,2         ; out of range
  scf
  ret

.bad:
  xor a
  scf
  ret

; Mark the row as replaced, so that Save
; writes its statement anew. The tag is
; the row's one byte. An inserted row's
; statement is new already.

rowMark:
  ld hl,(EdFirst)
  call lnGet
  ld hl,(rowPtr)
  dec hl
  ld a,(hl)
  cp 7
  ret z
  add a,a
  jr c,.done     ; marked before
  set 7,(hl)
  ld de,rowBuf
  sbc hl,de      ; no carry from add
  ld a,l
  or $80
  ld (smTag),a
  ld hl,Fcbs+36
  ld (pkFcb),hl
  ld hl,(Fcbs+69)
  dec hl         ; the record just read
  ld (pkRec),hl
  ld (smRow),hl
  xor a
  ld (rowCount),a   ; and its cursor
  call pkWrite

.done:
  xor a          ; no fields to put
  ret

; Locate the last two bytes in the
; row. The FCB points one record
; beyond the buffered data.

putRef:
  xor a
  ld (rowCount),a
  ld hl,(Fcbs+69)
  dec hl
  ld a,(rowAvail)
  ld c,a
  ld a,126
  sub c
  jr nc,.offset
  dec hl
  ld a,127

.offset:
  ld de,InSlot
  ld b,2
  ld c,0
  jr pkPart

; Copy B bytes from DE to place A of
; record HL. C bit 1 selects X03 over
; X02.

pkPart:
  ld (pkRec),hl
  ld hl,Fcbs+36
  bit 1,c
  jr z,.file
  ld hl,Fcbs+72

.file:
  ld (pkFcb),hl
  ld hl,(pkRec)

.more:
  ld (pkRec),hl
  push de
  push bc
  push af

.read:
  ld hl,(pkRec)
  ld de,(pkFcb)
  ld bc,rowBuf
  call recRead
  jr nc,.copy
  call ioAsk
  jr .read

.copy:
  pop af
  pop bc
  pop de
  push bc        ; retain file mode
  ld c,a         ; offset in record
  ld hl,rowBuf
  call plusA

.loop:
  ld a,(de)
  ld (hl),a
  inc de
  inc hl
  dec b
  jr z,.last
  inc c
  bit 7,c
  jr z,.loop
  ld a,b
  pop bc
  ld b,a
  push bc
  push de
  call pkWrite
  pop de
  pop bc
  ld hl,(pkRec)
  inc hl
  xor a
  jr .more

.last:
  pop bc

pkWrite:

.retry:
  ld hl,(pkRec)
  ld de,(pkFcb)
  ld bc,rowBuf
  ld a,F_RWRITE
  call recIo
  ret nc
  call ioAsk
  jr .retry

pkFcb:    DW    0
pkRec:    DW    0
