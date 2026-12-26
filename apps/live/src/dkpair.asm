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

; The supervisor passes LIVEBASE at
; a page boundary. Session fields
; below 256 share the same high byte.

operate:
  ld hl,(Context)
  ld l,92
  ld de,TgtName
  ld bc,8
  ldir
  ld l,102
  ex de,hl
  ld hl,Names
  ld bc,17
  ldir
  ex de,hl
  ld l,133
  ld a,(hl)
  cp 'O'
  jp z,opening

; Follow the active file set on
; every return from the debugger.

  push af
  bit 1,(ix+120)
  call nz,otherSet
  pop af
  cp 'S'         ; LIVESAV did not load
  jp z,lost
  cp 'Q'

; A normal return already released
; X06. The final scan still checks it.

  ld hl,Scratch
  jp z,finSet
  cp 'U'         ; discard from Edit
  jr z,.load
  cp 'R'         ; reload from Debug
  jp nz,badPair

.load:
  ld a,'R'
  ld hl,Loading

; Borrow the Debug row buffer and
; one byte above it for TN_LSAV.
; The supervisor stack is idle until
; this service returns the panel.

.start:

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
DkPanel   EQU   $
  ld hl,(Context)
  ld l,136
  ld c,27
  jp $BF40

.job:
  ld a,(Action)
  or a
  jp z,readPair
  jp reload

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

Loading:  DB    "Loading project...  "
Loaded:   DB    "DEBUG Project loaded"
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

opening:
  call pickSet
  call clrFlags
  ld hl,Loading
  call borrow
  call resume
  jr c,opBad
  call vacant
  jr z,opBad
  call wrOpen
  jr c,opBad
  call lbZero
  ld hl,PairId
  ld de,LineBuf
  ld bc,16
  ldir
  ld a,2         ; owns both sets
  ld (de),a
  ld bc,LineBuf
  call wrRec
  jr c,opFail
  ld hl,Run
  call wrClose
  jr c,opFail
  jr openCom

; Lend the panel to row HL as diskBusy
; does. Without a snapshot no row.

borrow:
  push hl
  ld b,0
  call DkPanel
  pop hl
  ret c
  ld (SpinRow),hl
  ld bc,$0302
  jp $BF40

; Exits before diskBusy return the
; panel first.

opNew:
  call unborrow
  jp create

opFail:
  call finish

opBad:
  call unborrow
  xor a
  ret

unborrow:
  ld hl,(SpinRow)
  ld a,h
  or l
  ret z
  ld hl,0
  ld (SpinRow),hl
  ld b,1
  jp DkPanel

; One directory pass for NAME.???
; including system entries. Z means
; the project stem has a conflict.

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

openCom:
  ld hl,ComType
  ld de,TmpFcb
  call imOpen
  jr c,opNew
  xor a          ; retain opening
                 ; diagnostics
  ld hl,Loading
  call diskBusy
  jp c,failed
  jr fresh

readPair:
  ld hl,FreshEnd
  ld b,6
  call zeroB
  ld a,1
  ld (FreshTbl),a
  call imMain
  push af
  xor a
  ld (FreshTbl),a
  pop af
  ex de,hl
  ld hl,Made
  or a
  sbc hl,de
  jp nz,rawDone
  call unpack
  ret c
  call flags
  ld (hl),2
  ld a,(insState)
  cp 3
  jr nz,.route
  push hl
  call wOrder
  pop hl
  jr nz,.route
  set 3,(hl)

.route:
  ld a,(Envelope)
  xor 3
  ret nz
  ld a,(RichSrc)
  or a
  ret nz
  ld a,(NmRec+5)
  or a
  ret nz
  ld a,(NmRec+12)
  xor 5
  ret nz
  ld a,(NmRec+24)
  xor 3
  ret nz
  ld de,(NmRec+28)
  ld a,d
  or e
  ret nz
  ld de,(NmRec+30)
  ld a,d
  or e
  ret nz
  ld de,(ImLen)
  ld a,d
  cp 32
  jr c,.plain

; Larger plain images need workspace
; above the image for the slot map,
; names and index. At most 255 names.

  ld a,(NmN+1)
  or a
  ret nz
  ld a,d
  cp 65
  ret nc

.plain:
  or a           ; Clear carry on
                 ; success.
  ld (hl),3
  ret

fresh:
  xor a          ; clear stop, end and
                 ; flags
  ld ix,(Context)
  ld (ix+55),a
  ld (ix+100),a
  ld (ix+101),a
  ld hl,131
  push ix
  pop de
  add hl,de
  ld (hl),a
  inc hl
  ld (hl),a
  ld de,217-132
  add hl,de
  ld a,(CoGood)
  ld (hl),a      ; the copy and its sum
  inc hl
  ld de,(CoCrc)
  ld (hl),e
  inc hl
  ld (hl),d
  ld a,'N'
  ret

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

; At the prompt DE explains the
; failure before the supervisor
; returns its error. During reload
; leave the guest console alone.

pairWhy:
  ld a,(Action)
  or a
  jr nz,.done
  ld c,9
  call BDOS

.done:
  scf
  ret

create:
  ld hl,ComType
  call rawFind
  jr nz,.present
  ld hl,TbgType
  call rawFind
  jr z,.offer

.present:
  ld de,NoImage
  call pairWhy
  jr failed

.offer:

; Share LineBuf while no file is open.
; The key scan needs eight bytes and
; the saved LCD uses the following 81.

  ld b,0
  call .panel
  jr c,failed
  call .prompt
  push af
  ld b,1
  call .panel
  pop bc         ; B holds the answer.
  jr c,failed
  ld a,b
  or a
  jr z,finish
  ld hl,$100
  ld (ImOrg),hl
  ld hl,128
  ld (ImCap),hl
  call imNew
  jr c,failed
  call seed
  jr c,failed
  ld a,'C'       ; LIVESAV publishes it
  ret

.panel:
  ld hl,LineBuf+8
  ld c,27        ; TN_LSAV
  jp $BF40

.prompt:
  ld hl,Ask
  ld bc,$0202
  call $BF40     ; advance by one row
  jr c,.cancel
  ld b,3         ; TN_LCD keeps C
  call $BF40
  jr c,.cancel

.wait:
  ld hl,LineBuf
  ld c,6
  call $BF40
  ld a,(LineBuf+6)
  bit 1,a
  jr nz,.cancel
  ld a,(LineBuf+1)
  bit 4,a
  jr nz,.cancel
  ld a,(LineBuf+7)
  bit 4,a
  jr z,.wait
  ret            ; Y is nonzero.

.cancel:
  xor a
  ret

; A new COM can always return to CCP.

seed:
  call pjLoad
  ret c
  ld (AsSp),sp
  xor a
  ld (VwEd),a
  ld (AsKind),a
  ld (AsDefK),a
  ld (AsRefN),a
  ld hl,NONE
  ld (EdDefId),hl
  ld hl,1
  ld (ImLen),hl
  call psInit
  ld hl,$100
  ld (hl),$C9    ; first RET
  ld a,1
  call imAdd
  ret c
  call psFinish
  ret c
  jp pjSave

ioErr:
  ld a,(Action)
  ld hl,NoLoad
  cp 'R'
  jr z,diskBack
  ld hl,NoSave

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
RamSize   EQU   12*256
RamTail   EQU   $100+RamSize

; X01-05, X14 and X11 alternate
; with X21-25, X34 and X31. Only
; publish the switch after import.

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

pickSet:
  ld hl,(Context)
  ld l,119
  ex de,hl
  ld hl,Types
  ld bc,12
  ldir
  ret

clrFlags:
  call flags
  xor a
  ld (hl),a
  inc hl
  ld (hl),a
  ret

; The incoming map can use any part
; of guest RAM. Keep the old files,
; CPU stop and flags until it passes.

reload:
  call rollback
  jp c,badPair
  call fullRam
  jp c,ioErr
  call flags
  ld e,(hl)
  inc hl
  ld d,(hl)
  ld a,e
  ld (RawPrev),a
  push de
  call clrFlags
  call otherSet
  call readPair
  jr c,.undo
  pop de
  call pickSet
  call otherSet
  call cleanup
  call fresh
  ld hl,Loaded
  jp report

.undo:
  call flags     ; uses DE for offset
  pop de         ; saved pair flags
  ld (hl),e
  inc hl
  ld (hl),d
  call restore
  jp c,badPair
  call cleanup
  jp ioErr

Reading:  DB    0

; X12 marks a live session. X13 is
; the same marker during replacement.
; Complete or undo before discarding
; any scratch or touching the guest.

resume:
  call rollback
  ret c
  ld hl,Run
  call owned
  ret c
  ret z
  ld a,(LineBuf+16)
  cp 2
  jp nz,finish

; Reset can interrupt a reload
; with both sets still on disk.

  ld hl,OldC     ; include stale backups
  call eraseSet
  jp endRun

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

Names:    DB    "TBUG    TEA     ",0

; Search all extents, even when the
; first extent cannot be opened.
; HL points at the type. Z if absent.

rawFind:
  push hl
  ld de,LineBuf
  ld c,F_DMA
  call BDOS
  pop hl
  ld de,TmpFcb
  call mkFcb
  ld a,'?'
  ld (TmpFcb+12),a
  ld c,17
  call BDOS
  inc a
  ret

; Only a missing file gets here.
; Reload of a paired project must
; still find its original companion.

RawPrev:  DB    0
RawOk:    DB    0
RawSize:  DB    "COM exceeds 16384 byt"
          DB    "es"
          DB    13,10,"$"

rawCom:
  ld a,(Action)
  or a
  jr z,.search
  ld a,(RawPrev)
  bit 2,a
  ld hl,NoMeta
  ret z

.search:
  ld hl,TbgType
  call rawFind
  ld hl,NoMeta
  ret nz
  ld hl,ComType
  call imgOpen
  ld hl,NoImage
  ret c
  ld de,ImFcb
  ld c,F_SIZE
  call BDOS
  ld hl,(ImFcb+34)
  ld a,h
  or l
  ld hl,RawSize
  ret nz
  ld a,(ImFcb+33)
  cp 129         ; Up to 16 KiB.
  ret nc
  or a
  ld hl,NoImage
  ret z
  ld h,a
  ld l,0
  srl h
  rr l           ; Records times 128.
  ld (ImLen),hl
  ex de,hl
  ld hl,(Ceiling)
  dec h
  or a
  sbc hl,de
  ld hl,NoRoom
  ret c

; Set up the same private files as an
; import with no names or expressions.

  ld hl,$100
  ld (ImOrg),hl
  ld hl,256
  ld (ImCap),hl
  ld hl,0
  ld (ImNames),hl
  ld (NmN),hl
  ld hl,XCode
  ld (XOut),hl
  call imNew
  jr c,.fail
  call pjLoad
  jr c,.fail
  call btClear
  ld hl,NoRoom
  ret c
  call psInit
  call rawRows
  jr c,.fail
  call psFinish
  jr c,.fail
  call btSave
  call xtWrite
  jr c,.fail
  call cFlush
  ld a,(CErr)
  or a
  jr nz,.fail

; imgLoad repeats the size check before
; the first transfer to guest RAM.

  ld hl,ComType
  call imgOpen
  ld hl,NoImage
  ret c
  call imgLoad
  ld hl,NoImage
  ret c
  ld a,1
  ld (RcOk),a
  call pjSave
  ld hl,RawOk
  ret nc

.fail:
  ld hl,NoMake
  ret

; A single byte per row on small files.
; Use four per row from 8 KiB so both
; the line index and export tables fit.
; Every CP/M record is divisible by
; four.

rawRows:
  ld (AsSp),sp
  xor a
  ld (VwEd),a
  ld (AsRefN),a
  ld (AsDefK),a
  inc a
  ld (AsKind),a
  ld hl,NONE
  ld (EdDefId),hl

.next:
  ld a,(ImLen+1)
  cp 32
  ld a,1
  jr c,.add
  ld a,4

.add:
  call imAdd
  ret c
  ld hl,(ImLen)
  ld de,(PjLen)
  or a
  sbc hl,de
  ret c
  jr nz,.next
  ret

; readPair has cleared FreshTbl.
; DE holds the diagnostic or RawOk.

rawDone:
  ld hl,RawOk
  or a
  sbc hl,de
  jp nz,pairWhy
  call flags
  ld (hl),7      ; Plain, active, raw.
  or a
  ret

RichSrc:  DB    0
Envelope: DB    0
Suffix:   DB    ".ASM",0
          DB    8,8,0,0,0,$21,0,1

; The exporter starts with NAME.ASM,
; no path and ORG 0100. Both records
; fit in the first statement buffer.
; Structural editing requires one file,
; ORG, instructions and label rows.
; Keep reading other projects normally.
; With rows <=16 bytes, 32 rows use
; at most 512 bytes plus the envelope.
; 9216 rows fit the 560 index marks.

insState: DB    0

insShape:
  ld a,(insState)
  or a
  jr z,.start
  dec a
  jr z,.org
  dec a
  jr nz,insBad
  ld a,(ImKb)
  or a           ; instruction
  ret z
  cp $2B         ; label
  ret z
  cp 13          ; file end
  jr nz,insBad
  jr .next

.start:
  ld a,(ImKb)
  cp 12
  jr nz,insBad
  jr .next

.org:
  ld a,(ImKb)
  cp 8
  jr nz,insBad

.next:
  ld hl,insState
  inc (hl)
  ret

insBad:
  ld a,255
  ld (insState),a
  ret

; The count was read already. Both
; file records must name file zero.

insFile:
  ld a,(insState)
  inc a
  jp z,sSkip
  ld hl,(SEnd)
  ld a,l
  cp 4
  jr c,.bad
  ld hl,(SPos)
  ld a,l
  cp 3
  jr nz,.bad
  call sByte
  or a
  jp z,sSkip

.bad:
  call insBad
  jp sSkip

classify:
  ld a,(RichSrc)
  or a
  ret nz
  ld a,(Envelope)
  or a
  jr z,.first
  dec a
  jr z,.org
  dec a
  jp nz,rich
  ld a,(ImKb)
  cp 13
  jr z,.last
  cp 3
  ret c
  cp $2B
  ret z
  cp $2A
  ret z
  jp rich

.first:
  ld a,(OutBuf)
  sub 10
  cp 9
  jp nc,rich
  or a
  jr z,rich
  ld b,a
  add a,4
  ld hl,(OutBuf+1)
  ld de,12
  sbc hl,de
  jr nz,rich
  ld hl,OutBuf+3
  ld c,a
  ld a,(hl)
  or a
  jr nz,rich
  inc hl
  ld a,(hl)
  cp c
  jr nz,rich
  inc hl
  ld de,TgtName

.name:
  ld a,(de)
  cp (hl)
  jr nz,rich
  inc hl
  inc de
  djnz .name
  ld a,(OutBuf)
  cp 18
  jr z,.suffix
  ld a,(de)
  cp ' '
  jr nz,rich

.suffix:
  ld de,Suffix
  ld b,13

.match:
  ld a,(de)
  cp (hl)
  jr nz,rich
  inc hl
  inc de
  djnz .match

.org:
  ld hl,Envelope
  inc (hl)
  ret

.last:
  ld hl,(SEnd)
  ld de,4
  or a
  sbc hl,de
  jr nz,rich
  ld hl,(StLen)
  dec hl
  dec hl         ; count and file ID
  ld a,(StHigh)
  or h
  or l
  jr nz,rich

; Read the count and file ID, even
; across a record, then replay both
; from the buffer to the statement.

  call sByte
  ld c,a
  call sByte
  ld b,a
  ld hl,OutBuf
  ld (SPtr),hl
  ld (hl),c
  inc hl
  ld (hl),b
  ld hl,2
  ld (SPos),hl
  ld (StLen),hl
  ld a,l
  ld (SLeft),a
  ld a,b
  or c
  jr z,.org

rich:
  push af
  ld a,1
  ld (RichSrc),a
  pop af
  ret

; A creation leaves no project and
; fails LIVE. A save keeps the stopped
; session and reports Save failed.

lost:
  ld a,(ix+101)  ; image end, high
  or a
  jp z,failed
  jp ioErr
Count:    DW    0
Context:  DW    0
Ceiling:  DW    0
Action:   DB    0
Ask:      DB    "One RET at 0100     "
          DB    "Create project? Y/N "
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

; Keep the debugger's checked record
; as an optional final TBG section.
; The source comparison excludes it.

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

unpack:
  ld hl,TbgType
  call header
  ret c
  ld a,(NmRec+12)
  dec a
  call slot
  ld a,(hl)
  cp $42
  jr nz,.plain
  push hl
  pop ix
  ld hl,(LastRec)
  dec hl
  ld (LastRec),hl
  ld a,(ix+2)
  cp l
  scf
  ret nz
  ld a,(ix+3)
  cp h
  scf
  ret nz
  ld a,(ix+4)
  cp 128
  scf
  ret nz
  ld a,(ix+1)
  or (ix+5)
  or (ix+6)
  or (ix+7)
  scf
  ret nz
  ld de,ImFcb
  ld bc,LineBuf
  call recRead
  ret c
  ld hl,(LineBuf)
  ld de,$014C
  or a
  sbc hl,de
  scf
  ret nz
  ld hl,NmRec+12
  dec (hl)
  ld a,(hl)
  call slot
  ld b,8
  call zeroB
  call wrOpen
  ret c
  ld bc,LineBuf
  call wrRec
  ret c
  ld hl,Breaks
  call wrClose
  ret c
  call flags
  inc hl
  ld (hl),1

.plain:
  call wrOpen
  ret c

.copy:
  ld hl,(SvRec)
  ld de,(LastRec)
  or a
  sbc hl,de
  jr z,.end
  add hl,de
  ld de,ImFcb
  ld bc,LineBuf
  call recRead
  ret c
  ld bc,LineBuf
  call wrRec
  ret c
  jr .copy

.end:
  ld bc,NmRec
  call wrRec
  ret c
  ld hl,Source
  jp wrClose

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

wOrder:
  ld a,(NmRec+12)
  cp 5
  ret nz
  ld hl,NmRec+16
  ld de,WKinds
  ld b,5

.order:
  ld a,(de)
  cp (hl)
  ret nz
  inc de
  push de
  ld de,8
  add hl,de
  pop de
  djnz .order
  ret

WKinds:   DB    4,3,5,1,2
