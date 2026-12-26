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

FLIN      EQU   1
FREF      EQU   2
FSYM      EQU   3

; The header fields kept.

H_ORG     EQU   4
H_LEN     EQU   6
H_FLT     EQU   18
H_SUM     EQU   20
H_FLAGS   EQU   22
F_CLOSE   EQU   16  ; Close a file.
F_DEL     EQU   19  ; Delete a file.
F_MAKE    EQU   22  ; Make a file.
F_REN     EQU   23  ; Rename a file.

; Open the four tables and check the
; header. The target is already in
; memory. Carry on failure, with an
; error number in A.

pjLoad:
  xor a
  ld (PjOpen),a
  ld (RcOk),a
  call cClear
  ld de,Fcbs
  ld hl,Types
  ld b,4

.fcb:
  push bc
  call mkFcb
  push hl
  ld c,F_OPEN
  push de
  call BDOS
  pop de
  pop hl
  pop bc
  inc a
  ld a,1
  scf
  ret z          ; Not found.
  push hl
  ld hl,FCBLEN
  add hl,de
  ex de,hl
  pop hl
  djnz .fcb
  ld de,Fcbs     ; The header.
  ld hl,0
  ld bc,LineBuf
  call recRead
  ld a,5
  ret c
  ld hl,LineBuf
  ld de,Magic
  ld b,4

.magic:
  ld a,(de)
  cp (hl)
  ld a,2
  scf
  ret nz
  inc hl
  inc de
  djnz .magic
  ld hl,(LineBuf+H_ORG)
%IF LIVEX
  inc h
  dec h
  scf
  ret z          ; Below 0100h.
%ELSE
  dec h          ; COM only
  ld a,h
  or l
  scf
  ret nz
  inc h
%ENDIF
  ld (PjOrg),hl  ; Where it is held.
  ld hl,LineBuf+H_LEN
  ld de,PjLen
  ld bc,H_FLT+2-H_LEN
  ldir
  ld hl,(LineBuf+H_SUM)
  ld (PjSum),hl
%IF LIVEX
  ld hl,(PjCap)
%ELSE
  ld hl,(PjLines)
  ld de,LINEMAXN+1
  or a
  sbc hl,de
  ccf
  ret c
  ld a,(PjRefs+1)
  cp 32
  ccf
  ret c
  ld hl,(PjCap)
  ld a,h
  or l
  scf
  ret z          ; map must be nonempty
  ld de,(PjSyms)
  or a
  sbc hl,de
  ret c
  add hl,de
%ENDIF
  ld de,SYMMAX+1
  or a
  sbc hl,de
  ld a,6
  ccf
  ret c
  ld hl,(PjLen)  ; The end, rounded up
  ld de,127      ; to a record, must
  add hl,de      ; be below the Editor.
  ld a,3
  ret c
  ld a,l
  and $80
  ld l,a
  call orgAdd
  ld a,3
  ret c
  ex de,hl
%IF LIVEX
  ld hl,WkBase
%ELSE
  ld hl,(Ceiling)
%ENDIF
  or a
  sbc hl,de
  ret c          ; A 3 still.
  ld (LoadEnd),de
  ld hl,1        ; Record 1 on.
  ld bc,(PjOrg)

.load:
  push hl
  ld h,b
  ld l,c
  ld de,(LoadEnd)
  or a
  sbc hl,de
  pop hl
  jr z,.loaded
  push hl
  push bc
  ld de,Fcbs
  call recRead
  pop bc
  pop hl
  ld a,5
  ret c
  inc hl
  ld a,c
  add a,128
  ld c,a
  jr nc,.load
  inc b
  jr .load

.loaded:
  call tSum
  ld hl,(PjSum)
  or a
  sbc hl,de
  ld a,4
  scf
  ret nz
%IF LIVEX
  call pjInit
  call recon
%ELSE
  ld a,(Reading)
  or a
  ret nz
  ld hl,PjLen
  ld b,8         ; Length through refs.
  xor a

.count:
  or (hl)
  inc hl
  djnz .count
  inc hl         ; Skip capacity.
  inc hl
  ld b,4         ; Symbols and faults.

.more:
  or (hl)
  inc hl
  djnz .more
  scf
  ret nz
%ENDIF
  ld a,1
  ld (PjOpen),a
  xor a
  ret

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

%IF LIVEX+DISK

; Save: reconcile, give the label slots
; their addresses, write the tables
; back, then NAME.X01 through NAME.$$$
; and a rename. Carry if it fails.

pjSave:
%ENDIF
%IF LIVEX
  call recon
  ld hl,0

.label:
  push hl
  call stGet
  and ST_DEF+ST_LABEL
  cp ST_DEF+ST_LABEL
  jr nz,.next
  push hl
  call vtGet
  pop hl
  call symAt
  ld bc,10
  add hl,bc
  ld (hl),e
  inc hl
  ld (hl),d
  call cDirty

.next:
  pop hl
  call symNext
  jr c,.label
%ENDIF
%IF LIVEX+DISK
  call cFlush
  ld a,(CErr)
  or a
  scf
  ret nz

; Close and open

  ld de,Fcbs+FCBLEN
  ld b,3         ; the tables.

.table:
  push bc
  push de
  ld c,F_CLOSE
  call BDOS
  pop de
  push de
  ld c,F_OPEN
  call BDOS
  pop de
  pop bc
  ld hl,FCBLEN
  add hl,de
  ex de,hl
  djnz .table

; NAME.X01 from PjOrg and PjLen to
; PjFlt: the header, then the target.

pjHead:
  call wrOpen
  ret c
  call lbZero    ; The header.
  ld hl,Magic
  ld de,LineBuf
  ld bc,4
  ldir
  ld hl,(PjOrg)
  ld (LineBuf+H_ORG),hl
  ld hl,PjLen
  ld de,LineBuf+H_LEN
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
  ld de,Fcbs
  ld hl,Types
  call mkFcb
  ld c,F_OPEN
  call BDOS
  or a
  ret

; A new project, empty, at 0100h:
; NAME.LIN and NAME.REF empty, NEWCAP
; empty slots in NAME.SYM, and NAME.X01
; last, so that a project that could not
; be made has no NAME.X01. Carry if a
; file cannot be written.

NEWCAP    EQU   512
%ENDIF
%IF LIVEX

pjNew:
  ld hl,Types+3  ; NAME.LIN.
  call wrEmpty
  ret c
  ld hl,Types+6  ; NAME.REF.
  call wrEmpty
  ret c
  call wrOpen    ; NAME.SYM.
  ret c
  call lbZero
  ld b,NEWCAP*16/128

.sym:
  push bc
  ld bc,LineBuf
  call wrRec
  pop bc
  ret c
  djnz .sym
  ld hl,Types+9
  call wrClose
  ret c
  ld hl,$0100
  ld (PjOrg),hl
  ld hl,PjLen    ; No bytes, lines,

; references or

  ld b,H_FLT+2-H_LEN
  call zeroB     ; symbols.
  ld hl,NEWCAP
  ld (PjCap),hl
  jp pjHead
%ENDIF

%IF LIVEX+DISK

; An empty file of the type at HL.

wrEmpty:
  push hl
  call wrOpen
  pop hl
  ret c
  jp wrClose
%ENDIF

%IF LIVEX

; Create NAME.$$$. Carry on failure.

wrOpen:
%ENDIF

%IF DISK

; HL plus the project's origin.

orgAdd:
  ld de,(PjOrg)
  add hl,de
  ret
%ENDIF

%IF SAVE+DISK

; Create NAME.$$$. Carry on failure.

wrOpen:
  call spinNow
%ENDIF
  ld de,WrFcb
  ld hl,TmpType
  call mkFcb
  ld c,F_DEL
  call BDOS
  ld de,WrFcb
  ld c,F_MAKE
  call BDOS
  inc a
  scf
  ret z
  ld hl,0
  ld (SvRec),hl
  or a
  ret

; BC points to the next full record.

wrRec:
  ld de,TmpFcb
  ld hl,(SvRec)
  ld a,F_RWRITE
  call recIo
  ret c
  ld hl,(SvRec)
  inc hl
  ld (SvRec),hl
  ret

; Write DE bytes from HL as records, the
; last padded with zeros. Carry if it
; fails. wrTgt writes the target.

wrTgt:
  ld hl,(PjOrg)
  ld de,(PjLen)

wrMem:
  ld (SvAt),hl
  add hl,de
  ld (SvEnd),hl

.record:
  ld hl,(SvEnd)
  ld de,(SvAt)
  or a
  sbc hl,de      ; Bytes left.
  ret z
  ld bc,(SvAt)
  ld de,128
  or a
  sbc hl,de
  jr nc,.whole
  add hl,de      ; Fewer than 128.
  push hl
  call lbZero
  pop bc
  ld hl,(SvAt)
  ld de,LineBuf
  ldir
  ld hl,(SvEnd)
  ld (SvAt),hl
  ld bc,LineBuf
  jr wrRec

.whole:
  call wrRec
  ret c
  ld hl,(SvAt)
  ld de,128
  add hl,de
  ld (SvAt),hl
  jr .record

; Close NAME.$$$, delete NAME and the
; type at HL, and rename the one to the
; other. Carry if it fails.

wrClose:
  push hl
  ld de,WrFcb
  ld c,F_CLOSE
  call BDOS
  pop hl
  inc a
  scf
  ret z
  ld de,TmpFcb
  call mkFcb
  ld c,F_DEL
  call BDOS
  ld de,RenFcb
  ld hl,TmpType
  call mkFcb
  ld hl,TmpFcb
  ld de,RenFcb+16
  ld bc,12
  ldir
  ld de,RenFcb
  ld c,F_REN
  call BDOS
  inc a
  scf
  ret z
  or a
  ret

; Zero LineBuf's 128 bytes.

lbZero:
  ld hl,LineBuf
  ld b,128

; Zero the B bytes at HL. Keeps A, C,
; DE.

zeroB:
  ld (hl),0
  inc hl
  djnz zeroB
  ret

TmpType:  DB    "$$$"

Magic:    DB    "TEA1"
%IF LIVEX
Types:    DB    "X01X02X03X04"
%ELSE
Types     EQU   Scratch
%ENDIF

; Make the FCB at DE for TgtName and the
; type at HL. HL is left after the type;
; DE is kept.

mkFcb:
  push de
  push hl
  ld h,d
  ld l,e
  ld b,FCBLEN
  call zeroB
  inc de         ; Current drive.
  ld hl,TgtName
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
  ld (IoFn),a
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
  ld a,(IoFn)
  ld c,a
  call BDOS
  or a
%IF LIVEX
  ret z
%ELSE
  jr nz,.error
  call spinDisk
  xor a
  ret

.error:
%ENDIF
  scf
  ret
