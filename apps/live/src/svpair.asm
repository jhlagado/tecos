entry:
  push ix
  pop hl
  ld (Context),hl
  dec h
  ld (Ceiling),hl
  ld hl,WkBase
  ld e,(ix+0)
  ld d,(ix+1)
  or a
  sbc hl,de
  ld a,0
  ret c
  ld (CcpSp),sp
  ld sp,StackTop
  call operate
  push af
  ld de,$80
  ld c,F_DMA
  call BDOS
  pop af
  ld sp,(CcpSp)
  ret

diskBusy:
  ld (Action),a
  ld de,(SpinRow)
  ld a,d
  or e
  jr nz,.lent
  push hl
  ld b,0
  call .panel
  pop hl
  jr nc,.show
  ld a,(Action)
  or a
  jp nz,ioErr
  scf
  ret

.show:
  ld (SpinRow),hl
  ld bc,$0302
  call $BF40

.lent:
  call .job
  push af
  ld hl,0
  ld (SpinRow),hl
  ld b,1
  call .panel
  pop af
  ret

.panel:
  ld hl,(Context)
  ld l,136
  ld c,27
  jp $BF40

.job:
  jp writing

; Advance every 16 successful records.
; recIo promises only zero and NC here.
; Tick at the next call.

spinNow:
  ld hl,SpinN
  ld a,(hl)
  or 15
  ld (hl),a

spinDisk:
  ld hl,(SpinRow)
  ld a,h
  or l
  ret z
  ld a,(SpinN)
  inc a
  ld (SpinN),a
  and 15
  ret nz
  push hl
  ld a,(SpinN)
  rrca
  rrca
  rrca
  rrca
  and 3
  ld e,a
  ld d,0
  ld hl,Spokes
  add hl,de
  ld a,(hl)
  pop hl
  push hl
  ld de,19
  add hl,de
  ld (hl),a
  pop hl
  ld bc,$0302
  jp $BF40
SpinRow:  DW    0
SpinN:    DB    0
Spokes:   DB    "|/-/"

Saving:   DB    "Saving project...   "
Saved:    DB    "Project saved       "
NoSave:   DB    "Save failed         "
NoLoad:   DB    "Load failed         "

; Use the message row across the
; handoff. Debug consumes the length
; once. Edit checks for a failed read.

report:
  push hl
  ld hl,(Context)
  ld l,132
  ld (hl),20
  ld de,459-132
  add hl,de
  ex de,hl
  pop hl
  ld bc,20
  ldir
  ld a,'N'
  ret

vacant:
  ld de,LineBuf
  ld c,F_DMA
  call BDOS
  ld de,TmpFcb
  ld hl,AnyExt
  call mkFcb
  ld c,17        ; search first

.seek:
  call BDOS
  inc a
  jr nz,.entry
  inc a          ; NZ, no conflicts
  ret

.entry:
  dec a
  rrca           ; slot times 32
  rrca
  rrca
  ld l,a
  ld h,0
  ld de,LineBuf+9
  add hl,de
  ld de,Reserved

.type:
  push hl
  ld b,3

.byte:
  ld a,(de)
  xor (hl)
  and $7F        ; ignore attributes
  jr nz,.miss
  inc de
  inc hl
  djnz .byte
  pop hl
  ret            ; Z, reserved

.miss:
  inc de
  djnz .miss
  pop hl
  ld a,(de)
  or a
  jr nz,.type
  ld c,18        ; search next
  jr .seek
AnyExt:   DB    "???"

failed:
  call finish

badPair:
  xor a
  ret

finish:
  ld hl,RamType

finSet:
  push hl
  call rollback
  pop hl
  ld a,0         ; keep carry for resume
  ret c

; Normal exits have one active set.

  call eraseSet

endRun:

; Retain ownership when any working
; file survives an attempted erase.

  call vacant
  jr z,donePair
  ld hl,Run
  call erase

donePair:
  or a
  ld a,'D'
  ret

writing:
  call rollback
  jr c,badPair
  call snapshot
  jr c,ioErr
  call publish
  push af
  call restore
  pop de
  jr c,badPair
  bit 0,e
  jr nz,ioErr
  ld a,(Action)
  cp 'K'
  jr z,finish
  ld hl,(Context)
  ld l,131
  ld (hl),0
  ld hl,Saved
  jr diskBack

ioErr:
  ld a,(Action)
  ld hl,NoLoad
  cp 'R'
  jr z,diskBack
  ld hl,(Context)
  ld l,217
  ld (hl),0
  ld hl,(WWhy)

diskBack:
  push hl
  ld hl,RamType
  call erase
  pop hl
  jp report

snapshot:

fullRam:
  ld hl,(Ceiling)
  ld de,RamTail
  or a
  sbc hl,de
  ret c
  call wrOpen
  ret c
  ld hl,$100
  ld de,RamFast
  ld bc,RamSize
  ldir
  ld hl,RamBits
  ld b,64        ; up to 512 records
  call zeroB
  call ramStart

.scan:
  ld hl,(RamAt)
  ld b,128
  xor a

.zero:
  or (hl)
  jr nz,.keep
  inc hl
  djnz .zero
  jr .next

.keep:
  ld hl,(RamMark)
  ld a,(RamMask)
  or (hl)
  ld (hl),a
  ld bc,(RamAt)
  call wrRec
  ret c

.next:
  call ramNext
  jr nz,.scan
  ld hl,RamType
  jp wrClose

restore:

; Restart the full restore once after
; an I/O failure. The map is intact.

  call ramRead
  ret nc

ramRead:
  ld hl,RamType
  ld de,TmpFcb
  call imOpen
  ret c
  ld hl,RamFast
  ld de,$100
  ld bc,RamSize
  ldir
  call ramStart
  ld hl,0
  ld (RamRec),hl

.read:
  ld hl,(RamMark)
  ld a,(RamMask)
  and (hl)
  ld hl,(RamAt)
  jr z,.zero
  ld b,h
  ld c,l
  ld hl,(RamRec)
  ld de,TmpFcb
  call recRead
  ret c
  ld hl,(RamRec)
  inc hl
  ld (RamRec),hl
  jr .next

.zero:
  ld b,128
  call zeroB

.next:
  call ramNext
  jr nz,.read
  ret

ramStart:
  ld hl,RamTail
  ld (RamAt),hl
  ld hl,RamBits
  ld (RamMark),hl
  ld a,1
  ld (RamMask),a
  ret

; Z when the page-aligned ceiling is
; reached. Retain the map for retry.

ramNext:
  ld a,(RamMask)
  rlca
  ld (RamMask),a
  jr nc,.advance
  ld hl,(RamMark)
  inc hl
  ld (RamMark),hl

.advance:
  ld hl,(RamAt)
  ld de,128
  add hl,de
  ld (RamAt),hl
  ld a,(Ceiling+1)
  cp h
  ret

RamAt:    DW    0
RamMark:  DW    0
RamRec:   DW    0
RamMask:  DB    0
RamBits:  DS    64
RamSize   EQU   14*256
RamTail   EQU   $100+RamSize

otherSet:
  ld hl,Scratch+1
  ld de,AllFiles+1
  ld b,8

.flip:
  ld a,(hl)
  ld (de),a      ; keep both sets
                 ; visible
  xor 2
  ld (hl),a
  inc hl
  inc hl
  inc hl
  inc de
  inc de
  inc de
  djnz .flip
  ret

wStaged:

; Only a checked session can own
; scratch and replacement records.

  ld hl,Run
  ld de,Txn
  call move
  ret c
  ld hl,ComType
  ld de,OldC
  call moveIf
  jr c,.abort
  ld hl,TbgType
  ld de,OldT
  call moveIf
  jr c,.abort
  ld hl,NextC
  ld de,ComType
  call move
  jr c,.abort
  ld hl,NextT
  ld de,TbgType
  call move
  jr nc,rollback

.abort:
  call rollback
  scf
  ret

owned:
  ld de,ImFcb
  call imOpen
  jr nc,.found
  xor a
  ret

.found:
  ld de,ImFcb
  ld hl,0
  ld bc,LineBuf
  call recRead
  ret c
  ld de,PairId
  ld hl,LineBuf
  ld b,16

.byte:
  ld a,(de)
  cp (hl)
  scf
  ret nz
  inc hl
  inc de
  djnz .byte
  or 1
  ret

rollback:
  ld hl,Txn
  call owned
  ret c
  ret z
  ld hl,NextT
  ld de,TmpFcb
  call imOpen
  jr c,.complete
  ld hl,NextC
  ld de,TmpFcb
  call imOpen
  jr nc,.prior
  ld hl,ComType
  ld de,NextC
  call move
  ret c

.prior:
  ld hl,OldC
  ld de,ComType
  call moveIf
  ret c
  ld hl,OldT
  ld de,TbgType
  call moveIf
  ret c
  jr .clear

.complete:
  call verify
  ret c
  ld hl,OldC
  call erase
  ld hl,OldT
  call erase

.clear:
  ld hl,Txn
  ld de,Run
  jr move

moveIf:
  push hl
  push de
  ld de,TmpFcb
  call imOpen
  pop de
  pop hl
  jr nc,move
  or a
  ret

move:
  push de
  ld de,RenFcb
  call mkFcb
  pop hl
  ld de,TmpFcb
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

cleanup:
  ld hl,RamType

eraseSet:

.next:
  push hl
  call erase
  pop hl
  ld de,3
  add hl,de
  ld a,(hl)
  or a
  jr nz,.next
  ret

erase:
  ld de,TmpFcb
  call mkFcb
  call spinNow
  ld de,TmpFcb
  ld c,F_DEL
  jp BDOS

Count:    DW    0
Context:  DW    0
Ceiling:  DW    0
Action:   DB    0
Reserved: DB    "TEALIVLINREFSYM"
OldC:     DB    "X09"
OldT:     DB    "X10"

; A new session reserves the union.
; Old markers own X06 and Scratch.

AllFiles: DB    "X21X22X23X24X25X34X31"
          DB    "X35"
RamType:  DB    "X06"
Scratch:  DB    "X01X02X03X04"
Breaks:   DB    "X05"
Source:   DB    "X14"
Original: DB    "X11"
Copy:     DB    "X15"
          DB    "$$$"
NextC:    DB    "X07"
NextT:    DB    "X08",0
Run:      DB    "X12"
Txn:      DB    "X13",0

flags:
  ld hl,(Context)
  ld de,134
  add hl,de
  ret

LastRec:  DW    0

header:
  ld de,ImFcb
  call imOpen
  ret c
  ld de,ImFcb
  ld c,F_SIZE
  call BDOS
  ld hl,(ImFcb+33)
  dec hl
  ld (LastRec),hl
  ld de,ImFcb
  ld bc,NmRec
  jp recRead

slot:
  ld l,a
  ld h,0
  add hl,hl
  add hl,hl
  add hl,hl
  ld de,NmRec+16
  add hl,de
  ret

packBp:
  ld hl,Breaks
  ld de,TbFcb
  call imOpen
  jr nc,.present
  call flags
  inc hl
  ld a,(hl)
  or a
  ret z
  scf
  ret

.present:
  ld hl,NextT
  call header
  ret c
  ld hl,NmRec+12
  ld a,(hl)
  cp 14
  ccf
  ret c
  inc (hl)
  call slot
  ld (hl),$42
  inc hl
  ld (hl),0
  inc hl
  ld de,(LastRec)
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  ld (hl),128
  inc hl
  ld b,3
  call zeroB
  ld de,TbFcb
  ld hl,0
  ld bc,LineBuf
  call recRead
  ret c
  ld hl,(LastRec)
  ld de,ImFcb
  ld bc,LineBuf
  ld a,F_RWRITE
  call recIo
  ret c
  ld hl,(LastRec)
  inc hl
  ld de,ImFcb
  ld bc,NmRec
  ld a,F_RWRITE
  call recIo
  ret c
  ld de,ImFcb
  ld c,F_CLOSE
  call BDOS
  inc a
  scf
  ret z
  or a
  ret

; Inspect the actual installed files
; before releasing either backup.

verify:
  ld hl,TbgType
  call header
  ret c
  ld hl,NmRec
  ld de,TbgHead
  ld b,5

.mark:
  ld a,(de)
  cp (hl)
  scf
  ret nz
  inc hl
  inc de
  djnz .mark
  ld hl,ComType
  ld de,ImFcb
  call imOpen
  ret c
  ld c,F_SIZE
  ld de,ImFcb
  call BDOS
  ld hl,(NmRec+8)
  ld de,$100
  or a
  sbc hl,de
  ret c
  ld (Count),hl
  ld de,127
  add hl,de
  add hl,hl
  ld a,(ImFcb+33)
  cp h
  scf
  ret nz
  ld hl,(ImFcb+34)
  ld a,h
  or l
  scf
  ret nz
  ld hl,0
  ld de,0

.rec:
  push hl
  push de
  ld bc,LineBuf
  ld de,ImFcb
  call recRead
  pop de
  pop hl
  ret c
  inc hl
  push hl
  ld hl,LineBuf
  ld b,128

.byte:
  ld a,(hl)
  inc hl
  add a,e
  ld e,a
  jr nc,.low
  inc d

.low:
  push hl
  ld hl,(Count)
  dec hl
  ld (Count),hl
  ld a,h
  or l
  pop hl
  jr z,.end
  djnz .byte
  pop hl
  jr .rec

.end:
  pop hl
  ld hl,(NmRec+10)
  or a
  sbc hl,de
  ret z
  scf
  ret
