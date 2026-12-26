; The last 456 bytes of PROJSIZE
; hold three records and two FCBs
; before symbol lookup begins. F2
; reuses them only after saving the
; breakpoints and restoring vectors.

HeadBuf   EQU   Hdr-456
ImageBuf  EQU   HeadBuf+128
LinesBuf  EQU   ImageBuf+128
TargetF   EQU   LinesBuf+128
LinesF    EQU   TargetF+36

; On entry the image end is zero.
; A single route name means COM only.
; A project owns its four files. A
; missing header is safe to create
; only on an unused stem.

startIO:
  xor a
  ld de,SESSION+496
  ld b,16
  call fill
  ld (Pick),a    ; cold, follow PC
  call ioBegin
  ld hl,SESSION+102
  ld de,DbgRoute
  ld b,16
  call compare
  jr nz,.fail
  ld a,(hl)
  or a
  jr z,ioProj

.fail:
  jp ioFail

; The guest snapshot and display state
; overlay startIO. Keep its size.

idxSetup:
  call BDOSV
  ld (LiveDisk),a
  ld e,$FF
  ld c,32        ; launch user
  call BDOSV
  ld (SvcUser),a
  ld hl,(SESSION+100)
  ld a,h
  or l
  jp z,startIO
  jp idxSnap
          DS    40-($-idxSetup)

ioProj:
  ld a,$80       ; first visit, hex
  ld (SESSION+453),a
  call teaOpen
  jp z,ioFail    ; require staged set

.load:
  call header
  ld hl,(HeadBuf+6)
  inc h
  ld (SESSION+100),hl
  ld a,(SESSION+103)
  cp 'E'         ; the Editor first
  jr z,.edit
  ld hl,(HeadBuf+18)
  ld a,(HeadBuf+22)
  or h
  or l
  jr nz,.edit
  ld hl,(HeadBuf+6)
  ld a,h
  or l
  jr z,.edit

; The snapshot overwrites startIO up
; to GuestAt, all behind this point.

  push hl
  call insSnap
  call getImage
  pop hl
  inc h
  ld (SvcEnd),hl
  jp beginDbg

.edit:
  call getImage
  jp sendEdit

; F2 arrives after vector and drive
; restoration. Never substitute a
; fresh disk image without approval.

offer:
  call ioBegin
  call reopen

; Skip the comparison when the entry
; checked and nothing wrote since.

  ld a,(MapOk)
  ld (Pick),a
  dec a
  ld hl,Change
  or (hl)
  ld a,1
  call nz,transfer
  ld a,(Change)
  or a
  jr z,givePts
  ld b,a
  xor a
  ld (Pick),a
  ld hl,Changed
  djnz .ask      ; 1 is data alone
  ld hl,Keep

.ask:
  call lcdBlank  ; keeps HL
  ld b,1
  call lcdPage
  ld hl,Leave
  inc b          ; one more row
  call lcdText
  call lcdShow
  call keyFree

.key:
  call keyHeld   ; Q cannot answer
                 ; Discard
  cp K_Q
  jr nz,.choice
  call isDirty
  jr z,quitIO
ioDrop    EQU   $
  call ask
  ISTR "Discard? YN"
  jr z,quitIO
  jr offer

.choice:
  cp K_Y
  jr nz,.other
  ld a,(Change)
  dec a
  jr nz,.key     ; no code adoption
  inc a
  ld (PairMod),a
  jr givePts

.other:
  cp 49          ; N
  jr nz,.key
  xor a
  ld (StopTag),a
  call reopen
  call getImage

givePts:
  ld hl,BpTab
  ld de,SESSION+496
  ld bc,16
  ldir

sendEdit:
  ld hl,StopTag
  set 7,(hl)     ; checked editor entry
  ld a,'N'
  jp doneIO

quitIO:
  ld a,'Q'
  jp doneIO

; Both comparison and reload require
; the original image length.

reopen:
  call teaOpen
  jp z,ioFail
  call header
  ld hl,(HeadBuf+6)
  inc h
  call cpEnd     ; saved program extent
  ret z
  jp ioFail

Keep:     ISTR  "Keep RAM data? Y/N"
Changed:  ISTR  "Code or refs changed"
Leave:    ISTR  "N revert RAM Q quit"
DbgRoute: DB    "TBUG    TEA     "
TeaExt    EQU   SESSION+119
Files     EQU   TeaExt+3
PairMod   EQU   SESSION+131
PairStat  EQU   SESSION+132

isDirty:
  ld a,(PairMod)
  or a
  ret

; Esc's history overlays this space,
; once the raw COM reader's.

rawCom:   DS    67

; Disk errors must return to LIVE rather
; than warm boot in the middle of the
; handoff.

ioBegin:
  ld e,$FF
  jr ioMode

ioReset:
  ld e,0

ioMode:
  ld c,45
  jp BDOSV

beginDbg:
  call ioReset
  jp debug

; Reject a field at or above DE.

below:
  call cpHD
  ret c

ioFail:
  call isDirty
  jr z,.abort
  ld (Change),a  ; A is not 0
  call noIndex
  ld sp,TdbStk   ; drop the failed walk
  call say
  ISTR "N Retry "
  jp ioDrop

.abort:
  xor a
  jp doneIO

; Read the header and require all
; three tables and bounded counts.

header:
  ld de,HeadBuf
  call getRec
  ld hl,HeadBuf
  call chkHead
  jr c,ioFail
  ld hl,(HeadBuf+6)
  ld de,SESSION-511
  call below
  ld hl,(HeadBuf+16)
  ld de,1345
  call below
  ld hl,Files+6
  ld de,(HeadBuf+14)
  ld b,3         ; eight slots

; DE entries, 2^B per record. CP/M
; tables may retain trailing records
; after deletion. Require coverage.

table:
  push bc
  push de
  ld de,LinesF
  call openAt
  jr z,ioFail
  push hl
  ld de,LinesF
  ld c,35
  call BDOSV
  pop hl
  pop de
  pop bc
  ld a,(LinesF+35)
  or a
  jr nz,ioFail
  ld a,d
  or e
  ret z
  push hl
  ex de,hl
  dec hl
  call recOf
  ld de,(LinesF+33)
  call cpHD
  pop hl
  jr nc,ioFail
  ret

; HL points to the project header.
; Both loaders check the signature,
; counts and slot geometry. Carry
; rejects the header in either path.

chkHead:
  ld de,Magic
  ld b,6
  call compare
  scf
  ret nz
  ld de,4        ; skip size and flags
  add hl,de
  call ldDE      ; 0..8192 lines
  ld a,d
  cp 36
  jr c,.refs
  scf
  ret nz
  inc e
  dec e
  ret nz         ; only 2000h at limit

.refs:
  call ldDE      ; 0..8191 references
  ld a,d
  cp 32
  ccf
  ret c
  call ldDE      ; 256, 512, 1024 or
  xor a          ; 1536 slots
  cp e
  ret c
  dec d
  ret z
  ld a,d         ; 1, 3 or 5
  cp 6
  ccf
  ret c
  rra
  ccf
  ret

Magic:    DB    "TEA1",0,1

; In mode 0 copy exact target bytes.
; In mode 1 compare, preserving RAM
; until the operator has answered.

getImage:
  xor a

transfer:

; LinBuf overlaps HeadBuf. Keep the
; sum and retire the cached block.

  ld hl,(HeadBuf+20)
  push hl
  ld hl,LinBuf+1
  ld (hl),$FF
  call walkRam
  pop hl
  call checkSum
  jp c,ioFail
  ret

; Compare the checksum in BC with HL.
; A bad map leaves raw Code available.

checkSum:
  or a
  sbc hl,bc
  ret z
  scf
  ret

; A selects load (0), Edit handoff
; (1) or Debug map check (2). Only
; loading can write the target.
; HL walks RAM, DE the disk record.
; BC accumulates the original bytes.

walkRam:
  ld bc,0
  ld h,a
  ld l,b
  ld (Change),hl    ; reset and set Mode
  ld a,b
  ld (rowCount),a
  ld h,1         ; 0100h
  jr .end

.record:
  push bc
  push hl
  call insStep
  ld a,(Mode)
  cp 2
  jr z,.debug
  ld de,ImageBuf
  dec a
  jr nz,.load
  ld de,rowInit

.load:
  push de
  call getRec
  pop de
  or a
  jr .ready

.debug:
  call readTea
  ld de,SvcArena

.ready:
  pop hl
  pop bc
  ret c

.byte:
  ld a,(Mode)
  or a
  ld a,(de)
  jr nz,.compare
  ld (hl),a
  jr .sum

.compare:
  cp (hl)
  jr z,.sum
  push bc
  push de
  push hl
  call ramDiff
  pop hl
  pop de
  pop bc
  ret c
  ld a,(de)

.sum:
  add a,c
  ld c,a
  jr nc,.next
  inc b

.next:
  inc de
  inc hl

.end:
  ld a,(SESSION+100)
  cp l
  jr nz,.more
  ld a,(SESSION+101)
  cp h
  ret z

.more:
  ld a,l
  and 127
  jr nz,.byte
  jr .record

; Check the live map on Debug entry.
; Handoff reopens the project files
; and uses their fresh line records.

ramDiff:
  ld a,(Mode)
  dec a
  jr z,cmpByte
  ld (Change),a  ; 1: RAM differs
  call lineFor
  ret c
  and $7F        ; fixed data too
  call litData
  ret z
  scf
  ret

; Change 1 if the row holding HL is
; literal data, else 2. A row read
; restores the guest's error mode, so
; ask for returned errors again.

cmpByte:
  ld a,(Change)
  cp 2
  ret z
  call mapOkA
  call nz,lineFor   ; Flags of HL's row.
  jp c,ioFail
  call litData
  ld a,2
  jr nz,.put
  dec a

.put:
  ld (Change),a
  call ioBegin
  or a
  ret

; Only literal bytes or words may
; change without a reload. Quoted DB
; has bit 6 set and no references.

litData:
  cp $50
  ret z
  cp $10
  ret z
  cp $20
  ret

Change    EQU   SESSION+31
Mode      EQU   SESSION+32

; HL advances past the extension.
; Return Z on FF from the BDOS.

teaOpen:
  ld hl,TeaExt

openExt:
  ld de,TargetF

openAt:
  ld c,15

prepare:
  push bc
  push de
  push hl
  ld b,36
  call zFill
  pop hl
  pop de
  push de
  inc de
  push hl
  ld hl,SESSION+92
  ld bc,8
  ldir
  pop hl
  ld c,3
  ldir
  pop de
  pop bc
  push hl
  call BDOSV
  pop hl
  inc a
  ret nz
  ld a,b         ; B=0 only if absent
  jr ioOk

compare:
  ld a,(de)
  cp (hl)
  ret nz
  inc de
  inc hl
  djnz compare
  ret

setDma:
  ld c,26
  jp BDOSV

getRec:
  call setDma
  ld de,TargetF

readFcb:
  ld c,20
  call BDOSV

ioOk:
  or a
  jp nz,ioFail
  ret
