; DE the sum of the target's bytes.

tSum:
  ld hl,(PjOrg)
  ld bc,(PjLen)
  ld de,0

.sum:
  ld a,b
  or c
  ret z
  ld a,(hl)
  add a,e
  ld e,a
  jr nc,.carry
  inc d

.carry:
  inc hl
  dec bc
  jr .sum

leaveOld:
  ld a,(RcOk)
  cp 2           ; 3 after smFast
  jp nc,svCheck

; Save: reconcile, give the label slots
; their addresses, write the tables
; back, then NAME.X01 through NAME.$$$
; and a rename. Carry if it fails.

saveOld:
  xor a
  ld (Pick),a
  call svCheck
  ret c          ; no image change yet
  call recon
  ret c

; Once writing begins, F6 needs a
; successful save to trust the image.

  ld hl,StopTag
  ld a,(hl)
  or a
  jr z,.ready
  ld (hl),'P'

.ready:
  ld a,1         ; retry on any failure
  ld (RcOk),a
  ld hl,0

.label:
  call spinLine
  push hl
  call stGet
  bit 0,a
  jr z,.next
  push af
  push hl
  call vtGet
  pop hl
  call symAt
  ld bc,9
  add hl,bc
  pop af
  and ST_NEG
  rrca
  rrca
  cp (hl)
  jr nz,.sign
  inc hl
  ld a,e
  cp (hl)
  jr nz,.value
  inc hl
  ld a,d
  cp (hl)
  jr z,.next
  jr .high

.sign:
  ld (hl),a
  inc hl

.value:
  ld (hl),e
  inc hl

.high:
  ld (hl),d
  call cDirty

.next:
  pop hl
  call symNext
  jr c,.label
  call cFlush
  call svCheck
  ret c

; Close and open

  ld de,Fcbs+FCBLEN
  ld b,3         ; the tables.

.table:
  ld c,F_CLOSE
  call fKeep
  scf
  ret z          ; keep old header
  call fNext
  ret c
  djnz .table

; NAME.X01 from PjOrg and PjLen to
; PjFlt: the header, then the target.

pjHead:
  call wrOpen
  ret c
  call lbZero    ; The header.
  ld hl,Magic
  ld de,LineBuf
  ld bc,H_LEN    ; signature and origin
  ldir
  ld hl,PjLen
  ld bc,H_FLT+2-H_LEN
  ldir
  call tSum
  ld (LineBuf+H_SUM),de
  ld bc,LineBuf
  call wrRec
  ret c
  call wrTgt
  ret c
  ld hl,Types    ; NAME.X01.
  call wrClose
  ret c

; The header FCB is only used on
; entry. The three tables remain open.
; A valid project save includes its
; runnable image. Incomplete edits
; keep the previous executable.

  ld a,2
  ld (RcOk),a
  jp coSave

; Write DE bytes from HL as records, the
; last padded with zeros. Carry if it
; fails. wrTgt writes the target.

wrTgt:

; BC source, HL remaining bytes.
; Save both only across record I/O.

  ld bc,TARGET
  ld hl,(PjLen)

.record:
  ld a,h
  or l
  ret z
  ld de,128
  sbc hl,de
  jr c,.tail
  push bc
  push hl
  ld h,b
  ld l,c
  call spinLine  ; BC the record.
  ld b,h         ; HL kept.
  ld c,l
  call wrRec
  pop hl
  pop bc
  ret c
  ld a,c
  add a,128
  ld c,a
  jr nc,.record
  inc b
  jr .record

.tail:
  add hl,de      ; 1..127, never zero
  push bc
  push hl
  call lbZero
  pop bc
  pop hl
  ld de,LineBuf
  ldir
  ld bc,LineBuf
  jp wrRec

; Zero LineBuf's 128 bytes.

lbZero:
  ld hl,LineBuf
  ld b,128
  jp zeroB

; Run check immediately before a save.

pjPass:
  call smFast
  call c,recon
  jp runOk

; Esc after the one change smMark
; accepted. Check the image header and
; the index against the project, then
; rewrite the index sum and the changed
; image records in place. The ticket
; stays clear until both files close.
; Carry takes the full return.

smFast:
insTable  EQU   smFast
  ld hl,smSame
  ld a,(hl)
  ld (hl),0      ; one attempt only
  dec a          ; nothing in doubt
  scf
  ret nz
  ld a,(RcOk)
  dec a          ; bound by the edit
  ld hl,WrPend
  or (hl)
  ld hl,(PjFlt)
  or h
  or l
  scf
  ret nz
  ld a,(Pick)
  dec a          ; map was valid
  scf
  ret nz
  ld e,$FF
  ld c,45        ; return disk errors
  call BDOS
  call smIo
  push af
  call ptReset
  pop af
  ret c
  ld a,1
  ld (IxCount),a    ; the tables stand
  ld a,3
  ld (RcOk),a    ; saved, Pick kept
  or a
  ret

smBad:
  scf
  ret

; LineBuf holds the image header. A
; clipboard copy can reuse the image
; FCB, so open the image again.

smIo:
  ld hl,Types
  ld de,Fcbs
  call mkFcb
  call fOpen
  jr z,smBad
  ld hl,0
  ld bc,LineBuf
  call recRead
  ret c
  ld hl,LineBuf
  ld de,Magic
  ld b,H_LEN
  call cmpBytes
  jr nz,smBad
  ld de,PjLen    ; length to faults
  ld b,H_SUM-H_LEN
  call cmpBytes
  jr nz,smBad
  call tSum      ; DE the new sum
  ld (LineBuf+H_SUM),de

; The header loses its signature until
; every changed record is written.

smImage:
  ld hl,LineBuf
  inc (hl)
  call smHead
  ld hl,LineBuf
  dec (hl)
  ret c
  ld hl,(smAt)
  push hl
  add hl,hl
  ld c,h         ; first image record
  pop hl
  ld a,(smLen)
  dec a
  ld e,a
  ld d,0
  add hl,de
  add hl,hl
  ld b,h         ; last image record

.rec:
  push bc
  call smRec
  pop bc
  ret c
  ld a,c
  inc c
  cp b
  jr nz,.rec
  call smHead
  ret c
  ld de,Fcbs
  ld c,F_CLOSE
  call fKeep
  jr z,smBad
  or a
  ret

smHead:
  ld a,34
  ld de,Fcbs
  ld hl,0
  ld bc,LineBuf
  jp recIo

; Image record C is file record C+1.
; Pad the last one with zeros as wrTgt
; does.

smRec:
  ld l,c
  ld h,0
  inc hl
  push hl        ; file record
  ld h,c
  ld l,0
  srl h
  rr l
  inc h          ; its bytes at 0100h
  ld a,(PjLen)
  and 127
  jr z,.whole
  push hl
  ld hl,(PjLen)
  dec hl
  add hl,hl
  ld a,h         ; last image record
  cp c
  pop hl
  jr nz,.whole
  push hl
  ld hl,OutBuf
  ld b,128
  call zeroB
  pop hl
  ld a,(PjLen)
  and 127
  ld c,a
  ld b,0
  ld de,OutBuf
  ldir
  ld hl,OutBuf

.whole:
  ld b,h
  ld c,l
  pop hl
  ld de,Fcbs
  ld a,34
  jp recIo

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

; Borrow scratch outside a draft,
; never the stopped guest arguments.

WorkFcb   EQU   EdBuf

NextAddr:

pjLeave:
  call leaveOld
  jr afterPj

afterPj:
  ret c

savePts:
  ld a,(BpFlag)
  or a
  ret z
  ld e,$FF       ; return errors
  ld c,45
  call BDOS
  ld de,WorkFcb  ; NAME.X05 or X15
  ld hl,Types
  call mkFcb
  ld a,'5'
  ld (WorkFcb+11),a
  ld c,F_DEL     ; FFh and H = 0: none
  call BDOS
  inc a
  jr nz,.flush
  or h
  jr nz,.done

.flush:
  ld de,WorkFcb
  ld c,48
  call BDOS
  or a

.done:
  push af
  call ptReset
  pop af
  jr z,.saved
  call ioAsk
  jr savePts

.saved:

; no record

  ld (SESSION+135),a
  ld (BpFlag),a
  inc a
  ld (SESSION+131),a
  ret
