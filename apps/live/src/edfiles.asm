; The project's files: NAME.X01, the
; header and the target, then .X02 the
; rows, .X03 the references and .X04 the
; names, on the current drive.

F_OPEN    EQU   15  ; Open a file.
F_DMA     EQU   26  ; Set the DMA.
F_RREAD   EQU   33  ; Random read.
FCBLEN    EQU   36
FCB_R     EQU   33  ; Random record.

; File numbers: their FCBs, in order.

FSYM      EQU   3

; The header fields kept.

H_LEN     EQU   6
H_FLT     EQU   18
H_SUM     EQU   20
H_FLAGS   EQU   22
F_CLOSE   EQU   16  ; Close a file.
F_DEL     EQU   19  ; Delete a file.
F_MAKE    EQU   22  ; Make a file.
F_REN     EQU   23  ; Rename a file.

; Keep the table cursor, count and
; type across BDOS. Z on failure.

fOpen:
  ld c,F_OPEN

fKeep:
  push bc
  push hl
  push de
  call BDOS
  pop de
  pop hl
  pop bc
  inc a
  ret

; Advance DE only after a good open.

fNext:
  call fOpen
  scf
  ret z
  push hl
  ld hl,FCBLEN
  add hl,de
  ex de,hl
  pop hl         ; FCB array fits, NC
  ret

; Open the four tables and check the
; header. The target is already in
; memory. Carry on failure, with an
; error number in A.

pjLoad:
insNew    EQU   pjLoad
  xor a
  ld (RcOk),a
  call cClear
  ld de,Fcbs
  ld hl,Types
  ld b,4

.fcb:
  push bc
  call mkFcb
  pop bc
  call fNext
  ret c
  djnz .fcb
  ld de,Fcbs     ; The header.
  ld hl,0
  ld bc,LineBuf
  call recRead
  ret c
  ld hl,LineBuf
  ld de,Magic

; Check signature and origin together.
; HL then points to the length.

  ld b,H_LEN
  call cmpBytes
  scf
  ret nz
  ld de,PjLen
  ld b,H_FLT+2-H_LEN
  call cmpBytes
  jr z,.same
  xor a          ; another project's
  ld (CkVals),a

.same:
  ld hl,LineBuf+H_LEN
  ld de,PjLen
  ld bc,H_FLT+2-H_LEN
  ldir
  ld hl,(PjCap)
  ld de,SYMMAX+1
  or a
  sbc hl,de
  ccf
  ret c

; The exact image is already in RAM.
; No final record rounding or DMA.

  ld hl,(PjLen)
  ld de,EDITEND-TARGET+1
  sbc hl,de      ; carry clear above
  ccf
  ret c
  add hl,de
  inc h          ; end above 0100h
  ld de,(SESSION+100)
  or a
  sbc hl,de
  scf
  ret nz
  ld a,(LineBuf+H_FLAGS)
  cp 2
  ccf
  ret c
  or $80         ; read-only first pass
  ld (PjPend),a
  call pjInit
  ret c
  call rowInit
  ret c
  call ixCheck
  ret c
  ld a,(PjPend)
  and 1
  ld (PjPend),a
  jr nz,.pending
  ld a,(Pick)
  dec a
  ret nz
  ld a,2         ; already saved
  ld (RcOk),a
  ret

.pending:
  xor a          ; pending, now bounded
  ld (RcOk),a
  call toRecon
  ret c
  xor a
  ret

; Only a whole copy that matches a clean
; header can skip the walk.

ixCheck:
  ld a,(PjPend)
  ld hl,CkVals
  cp (hl)        ; 80h, none pending
  jp nz,toRecon
  ld hl,(PjFlt)
  ld a,h
  or l
  jp nz,toRecon
  inc a
  ld (RcOk),a
  ret

; Take the tables from the copy. CkVals
; 80h once they are the ones that belong
; to the rows.

coRead:
  xor a
  ld (CkVals),a
  ld a,(IxCount)
  dec a
  ret nz
  ld c,20
  call coIo
  jr c,.bad
  call coSum
  ld de,(IxCount+1)
  or a
  sbc hl,de
  jr z,.good

.bad:
  xor a
  ld (IxCount),a
  ret

.good:
  ld a,$80
  ld (CkVals),a
  ret

; A saved visit can leave without
; writing again.

svCheck:

wrFinish:
  ld a,(WrPend)
  or a
  ret z
  jp wrRetry

F_WRITE   EQU   21

; Create NAME.$$$. Carry on failure.

wrOpen:
  call wrFinish
  ret c          ; keep the only copy
  ld de,WrFcb
  ld hl,TmpType
  call mkFcb
  ld c,F_DEL
  call fKeep
  ld c,F_MAKE
  call fKeep
  scf
  ret z
  or a
  ret

; BC points to the next full record.

wrRec:

; BDOS advances CR and the extent.

  ld d,b
  ld e,c
  ld c,F_DMA
  call BDOS
  ld de,WrFcb
  ld c,F_WRITE
  call BDOS
  neg            ; carry on error
  ret

; Close NAME.$$$, delete NAME and the
; type at HL, and rename the one to the
; other. Carry if it fails.

wrClose:
  ld de,WrFcb
  ld c,F_CLOSE
  call fKeep
  scf
  ret z

; Delete uses only drive and name.
; Build them in the second half of
; the rename pair, clear 16 bytes.

  ld de,WrFcb+16
  ld b,16
  call mkSized
  ld c,F_DEL
  call BDOS

; The old name has gone. On failure
; retry before reusing NAME.$$$ for
; a save, export or clipboard copy.

wrRetry:
  ld de,WrFcb
  ld c,F_REN
  call BDOS
  ld (WrPend),a
  neg
  ret

; Zero the B bytes at HL. Keeps A, C,
; DE.

zeroB:
  ld (hl),0
  inc hl
  djnz zeroB
  ret

TmpType:  DB    "$$$"

Magic:    DB    "TEA1"
PjOrg:    DW    TARGET
Types     EQU   SESSION+119

; Make the FCB at DE for TgtName and the
; type at HL. HL is left after the type;
; DE is kept.

mkFcb:
  ld b,FCBLEN

mkSized:
  push de
  push hl
  ld h,d
  ld l,e
  call zeroB
  inc de         ; Current drive.
  ld hl,(TgtName)
  ld bc,8
  ldir
  pop hl
  ld bc,3
  ldir
  pop de
  ret

; Read record HL of the file whose FCB
; is at DE into BC. Carry and A the BDOS
; code if it fails. Keeps nothing.

recRead:
  ld a,F_RREAD

; The same with BDOS function A: 33 to
; read, 34 to write.

recIo:
  push af
  push de
  push hl
  ld d,b
  ld e,c
  ld c,F_DMA
  call BDOS
  pop de         ; The record.
  pop hl         ; The FCB.
  push hl
  ld bc,FCB_R
  add hl,bc
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  ld (hl),0
  pop de
  pop af
  ld c,a
  call BDOS
  or a
  ret z
  scf
  ret

; Export and Run. Both reconcile first
; and refuse a project with faults or no
; bytes, so the last good NAME.COM
; stays.

E_FAULT   EQU   9   ; Faults, or empty.

; Reconcile; carry and E_FAULT unless
; the target can run.

runOk:
  ret c
  ld hl,(PjFlt)
  ld a,h
  or l
  jr nz,.not
  ld hl,(PjLen)
  ld a,h
  or l
  ret nz

.not:
  ld a,E_FAULT
  scf
  ret

; Fill the LCD or message row. Keep the
; space in A for the whole run.

blankB:
  ld a,' '

.fill:
  ld (hl),a
  inc hl
  djnz .fill
  ret

; A in upper case.

upper:
  cp 'a'
  ret c
  cp 'z'+1
  ret nc
  sub $20
  ret
