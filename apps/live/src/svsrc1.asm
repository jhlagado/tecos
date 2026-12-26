; Stream the private snapshot after
; saving the guest and staging COM.
; Every failed check returns carry
; before either public rename.

WMap      EQU   $0100
WValues   EQU   $0C00
WIn       EQU   $2400
WRow      EQU   $2500
WBuf      EQU   $2600
WFiles    EQU   $2700
WIndex    EQU   $2800

; 1, or 0 for the source writer, which
; gives names their numbers in the TBG
; and writes a new value in decimal.

WStyle:   DB    1

wSave:
  ld (WSp),sp
  xor a
  ld (WStyle),a
  ld a,1
  ld (Reading),a
  call pjLoad
  jp c,wBad
  ld hl,(PjFlt)
  ld a,h
  or l
  jp nz,wBad
  ld hl,(PjCap)
  ld a,l
  or a
  jp nz,wBad
  ld a,h         ; 1, 2, 4 or 6
  cp 6
  jr z,.sized
  jp nc,wBad
  dec a
  jp m,wBad
  and h
  jp nz,wBad

.sized:
  ld hl,(Ceiling)
  ld de,WEnd
  sbc hl,de
  jp c,wBad
  call wrOpen
  jr c,wBad
  call wrTgt
  jr c,wBad
  ld hl,NextC
  call wrClose
  jr c,wBad
  ld hl,Source
  call header
  jr c,wBad
  call wOrder
  jr nz,wBad
  jr wBody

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

wBody:
  call wSlots
  call wrOpen
  jr c,wBad
  ld hl,(PjLines)
  ld (rowWant),hl
  ld hl,(PjRefs)
  ld (rowWant+2),hl
  call rowInit
  jr c,wBad
  call wStream
  call wTables
  ld hl,(PjLen)
  inc h
  ld (NmRec+8),hl
  ld hl,(PjSum)
  ld (NmRec+10),hl
  ld bc,NmRec
  call wrRec
  jr c,wBad
  ld hl,NextT
  call wrClose
  jr c,wBad
  call packBp
  ret
WKinds:   DB    4,3,5,1,2

wBad:
  ld sp,(WSp)
  scf
  ret

; Copy the 16-byte slot's kind,
; sign and value into a 4-byte cell.

wSlots:
  ld hl,0
  ld de,WValues

.slot:
  push hl
  push de
  call symAt
  ld de,8
  add hl,de
  pop de
  ld a,8         ; slots per record

.copy:
  push af
  ld a,(hl)
  inc hl
  bit 0,(hl)
  jr z,.plus
  or 4

.plus:
  or $38         ; no number
  ld (de),a
  inc de
  ld a,255
  ld (de),a
  inc de
  inc hl
  ldi
  ldi
  inc hl
  inc hl
  ld a,(hl)
  inc hl
  or (hl)
  jr z,.none
  push hl
  ld hl,-4
  add hl,de
  set 6,(hl)
  pop hl

.none:
  ld bc,9
  add hl,bc
  pop af
  dec a
  jr nz,.copy
  pop hl
  ld bc,8
  add hl,bc
  ld a,(PjCap+1)
  cp h
  jr nz,.slot
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl      ; past the slots
  push hl
  ld de,$B00
  add hl,de
  ld a,FSYM
  call tbAt
  ld de,WGlobals
  ld bc,4
  ldir
  ld hl,(WNames)
  or a
  ex de,hl
  ld hl,1344
  sbc hl,de
  jr c,wBad
  ld hl,(WNames)
  ld de,(WGlobals)
  sbc hl,de
  jr c,wBad

; Bound directory walks by the map.

  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl
  ld de,(NmRec+28)
  or a
  sbc hl,de
  jp nz,wBad
  ld hl,(WGlobals)
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl
  ld de,(NmRec+44)
  sbc hl,de
  jp nz,wBad
  pop hl
  ld de,WMap

.map:
  push hl
  push de
  ld a,FSYM
  call tbAt
  pop de
  ld bc,128
  ldir
  pop hl
  ld bc,128
  add hl,bc
  ld a,d
  cp $0C
  jr c,.map
  ld a,(CErr)
  or a
  jp nz,wBad
  jp wNumber

; Ordinal HL to slot DE.

wSlot:
  ld de,(WNames)
  or a
  sbc hl,de
  jp nc,wBad
  add hl,de
  add hl,hl
  inc h
  ld e,(hl)
  inc hl
  ld d,(hl)
  ld a,(PjCap+1)
  dec a
  cp d
  jp c,wBad
  ret

; Next input record.

wRead:
  ld hl,(WFrom)
  inc hl
  ld (WFrom),hl
  dec hl
  ld de,ImFcb
  ld bc,WIn
  call recRead
  jp c,wBad
  ret

; Retain BC DE HL across I/O.

wByte:
  push hl
  ld hl,(WAt)
  bit 7,l
  jr z,.have
  push de
  push bc
  call wRead
  pop bc
  pop de
  ld hl,WIn

.have:
  ld a,(hl)
  inc hl
  ld (WAt),hl
  pop hl
  ret

; Append B bytes at HL, including
; the length byte, to statements.

wEmit:
  ld a,(WHave)
  ld e,a
  ld d,WBuf/256
  add a,b
  ld (WHave),a
  ld a,b
  ld c,b
  ld b,0
  push hl
  ld hl,(WSize)
  add hl,bc
  ld (WSize),hl
  jr nc,.copy
  ld hl,WBank
  inc (hl)
  jp z,wBad

.copy:
  pop hl
  ld a,(WHave)
  cp 128
  jr nc,.full
  ldir
  ret

.full:
  sub 128
  ld (WHave),a
  push af
  ld a,128
  sub e
  ld c,a
  ldir
  push hl
  ld bc,WBuf
  call wrRec
  jp c,wBad
  pop hl
  pop af
  or a
  ret z
  ld c,a
  ld b,0
  ld de,WBuf
  ldir
  ret

wStream:
  ld hl,(NmRec+18)
  ld (WFrom),hl
  ld hl,(NmRec+20)
  ld (WLeft),hl
  ld a,(NmRec+22)
  ld (WHigh),a
  ld a,(NmRec+23)
  or a
  jp nz,wBad
  ld hl,0
  ld (WLine),hl
  ld (WBase),hl
  ld (WOrdinal),hl
  ld (WLabN),hl
  ld (WLast),hl
  ld (WSize),hl
  ld (WStart),hl
  ld (NmRec+18),hl
  ld (WBank),a
  ld (WPage),a
  ld (WHave),a
  ld hl,$DB00
  ld (WKey),hl
  ld hl,WMoved
  ld b,192
  call zeroB
  ld hl,WZero
  ld b,WZeroN
  call zeroB
  ld hl,$0100
  ld (WPC),hl
  ld (WOldN),hl
  ld a,h         ; no scope yet
  ld (WMerge),a
  ld hl,WIn+128
  ld (WAt),hl
  ld hl,WFiles
  ld (WFile),hl
  ld hl,WIndex
  ld (WMark),hl
  ld a,32
  ld (WSince),a

.next:
  ld hl,(WLeft)
  ld a,(WHigh)
  or h
  or l
  jp z,wFinish
  call wByte
  cp 3
  jp c,wBad
  cp 129
  jp nc,wBad
  ld e,a
  ld d,0
  or a
  sbc hl,de
  ld (WLeft),hl
  jr nc,.fits
  ld hl,WHigh
  ld a,(hl)
  or a
  jp z,wBad
  dec (hl)

.fits:
  ld hl,WRow
  ld (hl),e
  ld b,e
  dec b
  ld de,(WAt)
  ld a,e
  add a,b
  cp 129
  jr nc,.read    ; crosses a record
  inc hl
  ex de,hl
  ld c,b
  ld b,0
  ldir
  ld (WAt),hl
  jr .kind

.read:
  call wByte
  inc hl
  ld (hl),a
  djnz .read

.kind:
  ld a,(WRow+1)
  and 31
  ld (WKind),a
  cp 12
  jr c,.stmt
  cp 14
  jr nc,.note
  ld a,(WRow)
  cp 4
  jp c,wBad
  ld hl,(WFile)
  ld a,(WKind)
  cp 12
  ld a,(WRow+3)
  jr nz,.end
  inc l
  bit 6,l        ; the names moved
  jp nz,wBad
  ld (hl),a
  jr .file

.end:
  cp (hl)
  jp nz,wBad
  dec l
  jp m,wBad
  push hl
  call z,wRest   ; the last file's end
  pop hl

.file:
  ld (WFile),hl
  jr .copy

.stmt:
  call wHead
  call wLineUp
  ld a,0
  ld (WTail),a
  rla
  ld (WGone),a
  call wRefs
  ld a,(WGone)
  or a
  jp nz,.next
  call wPlaced
  call wMarkAt
  ld de,(WDef)
  ld a,(WKind)
  cp 10
  jr z,.placed
  ld a,d
  and e
  inc a
  call nz,wLabel

.placed:
  ld a,(WKind)
  call wPlace

.copy:
  ld hl,WRow
  ld b,(hl)
  call wEmit
  ld a,(WKind)
  cp 14
  call c,wBound
  jp .next

; A dropped statement's comment goes
; too, unless a new one took its place.

.note:
  cp 17
  push af
  call z,wIfLine
  pop af
  ld hl,WTail
  cp 18
  jr z,.goes
  cp 14
  jr z,.line
  ld (hl),0
  cp 15
  jr nz,.copy
  ld a,(WGone)
  ld de,(WAnew-1)
  or a
  jr z,.copy
  xor a
  ld (WAnew),a
  or d
  jr nz,.copy
  ld (hl),1
  jp .next

.line:
  ld a,(WRow+3)
  dec a
  jr z,.goes     ; on from a comment
  ld (hl),0

.goes:
  ld a,(hl)
  or a
  jp nz,.next
  jr .copy

wBound:
  ld hl,(WSize)
  ld (WStart),hl
  ld a,(WBank)
  ld (WPage),a
  ret

; Match the statements read with the
; rows. A fresh row is a new statement.
; A row's key counts the statements
; before it that were dropped, and those
; after the last row were dropped too.
; Names are numbered again, without the
; ones gone. The most services leave
; this much.

WEnd      EQU   $6000
WLabels   EQU   WEnd-1344*4
WOut      EQU   WRow+128

WZero:           ; zero at the start

; how many wait still to drop a row is
; read and its key used one was dropped
; after a new one cut a comment its
; name's slot

WWaitN:   DB    0
WSkip:    DW    0
WHeld:    DB    0
WTaken:   DB    0
WGone:    DB    0
WAnew:    DB    0
WTail:    DB    0
WDef:     DW    0
WHeadAt:  DW    0

; the old address privates before no
; scope, or two a private came in

WOld:     DW    0
WScope:   DW    0
WMerge:   DB    0
WCross:   DB    0
WZeroN    EQU   $-WZero

; HL to the cell of slot HL. Its first
; byte has the kind, bit 2 a minus, bits
; 3 to 5 the top of its number, bit 6 a
; key and bit 7 a data label. The rest
; of the number and the value follow.

wCell:
  add hl,hl
  add hl,hl
  ld de,WValues
  add hl,de
  ret

; HL the number of slot DE, 07FFh for
; none, and Z if so.

wOrdAt:
  push de
  ex de,hl
  call wCell
  pop de
  ld a,(hl)
  and $38
  rrca
  rrca
  rrca
  inc hl
  ld l,(hl)
  ld h,a
  cp 7
  ret

; Number every global still defined, as
; they were and then the new ones by
; slot. A private has none until it is
; met, so that they follow the scopes.

wNumber:
  ld hl,(WGlobals)

.private:        ; not to pass for new
  ld de,(WNames)
  or a
  sbc hl,de
  jr z,.globals
  add hl,de
  push hl
  call wSlot
  ex de,hl
  ld de,$7FE
  call wSet
  pop hl
  inc hl
  jr .private

.globals:        ; HL 0
  ld (WNext1),hl

.old:
  ld de,(WGlobals)
  or a
  sbc hl,de
  jr z,.kept
  add hl,de
  push hl
  call wSlot
  call wGive
  pop hl
  inc hl
  jr .old

.kept:
  ld hl,(WNext1)
  ld (WKept),hl
  ld hl,0

.slot:
  push hl
  ex de,hl
  call wOrdAt
  jr nz,.has
  inc l
  call z,wGive

.has:
  pop hl
  inc hl
  ld a,(PjCap+1)
  cp h
  jr nz,.slot
  ld hl,(WNext1)
  ld (WNewG),hl
  ret

; Give slot DE the next number, or none
; if its name has gone.

wGive:
  ex de,hl
  push hl
  call wCell
  ld a,(hl)
  and 3
  pop hl
  ld de,$7FF
  jr z,wSet
  ld de,(WNext1)
  inc de
  ld (WNext1),de
  dec de

wSet:            ; slot HL number DE
  push de
  call wCell
  pop de
  ld a,d
  rlca
  rlca
  rlca
  ld d,a
  ld a,(hl)
  and $C7
  or d
  ld (hl),a
  inc hl
  ld (hl),e
  ret

; The reference to slot DE: BC as the
; current scope names it, HL among all,
; both with bit 15 set for a private.

wNum:
  ld (WUsed),de
  call wOrdAt
  jr nz,.has
  inc l
  jp z,wBad      ; its name has gone
  push de
  call wGive     ; a private first met
  pop de
  call wOrdAt
  jp z,wBad

.has:
  ld b,h
  ld c,l
  ld de,(WNewG)
  or a
  sbc hl,de
  add hl,de
  ret c
  sbc hl,de
  push hl
  ld a,(WMerge)
  or a
  jp nz,wCut
  ld de,(WScope)
  or a
  sbc hl,de
  jp c,wCut      ; another scope's
  ld b,h
  ld c,l
  set 7,b
  pop hl
  set 7,h
  ret

; Give the reference at HL its new
; number. HL past it, DE its slot.

wRef:
  ld e,(hl)
  inc hl
  ld d,(hl)
  push hl
  push de
  call wRefSlot
  pop bc         ; as it was
  pop hl
  push de
  ld a,(WGone)
  or a
  jr nz,.past
  push hl
  push bc
  call wNum
  ld (WRefId),hl
  pop af
  pop hl
  and $40        ; its case follows
  or b
  ld (hl),a
  dec hl
  ld (hl),c
  inc hl

.past:
  bit 6,(hl)
  inc hl
  jr z,.done
  inc hl

.done:
  pop de
  ret

; DE the slot of reference DE.

wRefSlot:
  res 6,d
  ex de,hl
  bit 7,h
  jp z,wSlot
  res 7,h
  ld de,(WBase)
  add hl,de
  ld de,(WGlobals)
  add hl,de
  jp wSlot

; A scope starts at the privates met.

wBegins:
  call wMet
  ld (WScope),hl
  xor a
  ld (WMerge),a
  ld (WCross),a
  ret

; HL how many privates have been met.

wMet:
  ld hl,(WNext1)
  ld de,(WNewG)
  or a
  sbc hl,de
  ret

; The statement read: its count and the
; slot of the name it defines.

wHead:
  ld hl,WRow+2
  ld e,(hl)
  inc hl
  ld d,0
  ld a,e
  inc a
  jr nz,.short
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl

.short:
  ld (WCount),de
  ld (WHeadAt),hl
  ld de,NONE
  ld a,(WRow+1)
  bit 5,a
  jr z,.none
  ld e,(hl)
  inc hl
  ld d,(hl)
  call wRefSlot

.none:
  ld (WDef),de
  ld hl,(WOldN)
  ld (WOld),hl
  ld de,(WCount)
  add hl,de
  ld (WOldN),hl
  ret

; Write its new numbers, and follow the
; old ones past it.

wRefs:
  ld de,(WDef)
  ld a,d
  and e
  inc a
  jr z,.whole
  ld a,(WGone)
  or a
  push af
  call z,wDefine
  pop af
  call nz,wLeave

.whole:
  ld hl,(WHeadAt)
  ld a,(WRow+1)
  bit 5,a
  jr z,.fields
  inc hl
  bit 7,(hl)
  push af
  dec hl
  call wRef
  ld de,(WRefId)
  ld (WLabId),de
  pop af
  jp nz,.private
  ld a,(WKind)
  cp 10
  jr z,.fields
  ld e,(hl)
  inc hl
  ld d,(hl)
  push hl
  ld (WBase),de
  ex de,hl
  ld a,(WGone)
  or a
  jr nz,.merge
  call wBegins
  ex de,hl
  pop hl
  ld (hl),d
  dec hl
  ld (hl),e
  inc hl
  jr .scoped

.merge:
  call wMet
  ld de,(WScope)
  or a
  sbc hl,de
  jr z,.apart
  ld a,1
  ld (WMerge),a

.apart:
  pop hl

.scoped:
  inc hl

.fields:
  ld a,(WRow)
  cp l
  ret z
  jp c,wBad
  inc hl
  ld b,(hl)
  inc hl
  ld a,b
  and 15
  jr z,.number
  cp 5
  jr nc,.text
  push af
  call wRef
  ld a,(WGone)
  or a
  jr nz,.gone
  pop af
  push af
  call wAhead

.gone:
  pop af
  dec a
  jr z,.fields
  jr .word

.number:
  inc hl
  ld a,b
  and $70
  jr nz,.fields

.word:
  inc hl
  inc hl
  jr .fields

.text:
  cp 8
  ret nc
  ld c,(hl)
  inc hl
  sub 7
  jr nz,.expr
  inc c          ; a string's length
  jr nz,.fields
  jr .word

.expr:
  ld b,0
  push hl
  add hl,bc
  ex (sp),hl
  pop de         ; past the text
  ld a,(de)
  push af
  push de
  xor a
  ld (de),a
  ld a,(WGone)
  or a
  call z,wText
  pop hl
  pop af
  ld (hl),a
  jr .fields

; One that came in may be spelt the
; same.

.private:
  ld a,(WGone)
  or a
  jr nz,.fields
  ld a,(WCross)
  or a
  jr z,.fields
  push hl
  ld de,(WDef)
  call wClash
  pop hl
  jr .fields

; Line the statement up with its rows.
; Carry if it was dropped.

wLineUp:
  ld hl,(WSkip)
  ld a,h
  or l
  jr nz,.drop
  call wPeekRow
  ret c          ; after the last row
  jr nz,.old
  call wNewRow
  jr wLineUp

.old:
  ld hl,WTaken
  ld a,(hl)
  ld (hl),1
  or a
  jr nz,.match
  call wKeyOf
  ld (WSkip),hl
  jr wLineUp

.drop:           ; by the rows it had
  ld de,(WCount)

.part:
  dec hl
  ld a,d
  or a
  jr z,.dropped
  push hl
  ld hl,-255
  add hl,de
  ex de,hl
  pop hl
  ld a,h
  or l
  jp z,wBad      ; part of one
  jr .part

.dropped:
  ld (WSkip),hl
  scf
  ret

.match:
  ld hl,(WTag)
  ld a,h
  cp $DB
  jr c,.named
  ld hl,NONE

.named:
  ld de,(WDef)
  or a
  sbc hl,de
  jp nz,wBad
  xor a
  ld (WAnew),a
  ld (WHeld),a
  ld hl,(WKey)
  inc hl
  ld (WKey),hl
  ld hl,(WCount)

.split:
  ld a,h
  or a
  jr z,.last
  ld a,(WLen)
  inc a
  jp nz,wBad
  ld de,-255
  add hl,de
  push hl
  call wNext
  ld de,$DB00
  ld hl,(WTag)
  or a
  sbc hl,de
  jp nz,wBad
  ld hl,(WKey)
  inc hl
  ld (WKey),hl
  pop hl
  jr .split

.last:
  ld a,(WLen)
  cp l
  jp z,wSame
  jp nc,wBad
  ld a,(WKind)
  cp 6
  jp nz,wBad
  ld a,(WLen)
  sub l
  ld e,a
  ld d,$FF
  ld hl,(WCount)
  add hl,de
  ld (WCount),hl
  ld a,(WRow+2)
  inc a
  jr nz,.small   ; one-byte count
  ld (WRow+3),hl    ; 255 and a word
  ret            ; carry clear

.small:
  ld a,l         ; below the old count
  ld (WRow+2),a  ; so never 255
  or a
  ret

; The next row, kept until it is used.
; Carry if none is left, Z if fresh.

wPeekRow:
  ld a,(WHeld)
  or a
  jr nz,.have
  ld hl,(WLine)
  ld de,(PjLines)
  or a
  sbc hl,de
  scf
  ret z
  call wNext
  ld hl,1
  ld (WHeld),hl  ; its key not used

.have:
  ld a,(WTag+1)
  or a
  inc a
  ret z
  ld a,(WLen)
  or a
  jr nz,.old
  ld a,(WFlags)
  xor $80
  ret z

.old:
  or 1
  ret

; HL how many statements were dropped
; before the row read. A label's count
; is in its slot, any other row's in its
; key.

wKeyOf:
  ld hl,(WTag)
  ld de,$DB00
  or a
  sbc hl,de
  ret nc
  add hl,de
  push hl
  call wCell
  bit 6,(hl)
  pop hl
  jr z,.none
  call symAt
  ld de,14
  add hl,de
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  ret

.none:
  ld hl,0
  ret

; ALIGN's filler must still end at its
; boundary, and an ORG or a filler of
; unknown boundary stay where they were.

wPlaced:
  ld a,(WKind)
  cp 7
  jr z,.fill
  cp 8
  ret nz

.same:
  ld hl,(WPC)
  ld de,(WOld)
  or a
  sbc hl,de
  jp nz,wBad
  ret

.fill:
  ld hl,(WHeadAt)
  inc hl
  ld a,(hl)
  or a           ; a plain number
  jr nz,.same
  inc hl
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  ld a,d
  or e
  jr z,.same
  push de
  ld hl,(WCount)
  sbc hl,de
  jp nc,wBad     ; more than it needs
  ld hl,(WPC)
  ld de,(WCount)
  add hl,de
  pop de

.mod:
  or a
  sbc hl,de
  jr z,.done
  jr nc,.mod
  jp wBad

.done:
  ret

; What a statement of kind A placed: the
; labels waiting take data, or code.

wPlace:
  ld c,a
  cp 7
  ret nc
  ld hl,(WCount)
  ld a,h
  or l
  ret z
  ld hl,WWaitN
  ld b,(hl)
  ld (hl),0
  ld a,c
  or a
  ret z
  ld hl,WWait
  inc b
  jr .next

.label:
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  push hl
  ex de,hl
  call wCell
  set 7,(hl)
  pop hl

.next:
  djnz .label
  ret

; The label of slot DE goes on the list,
; and waits for its bytes. WPC is past
; them.

wLabel:
  push de
  ld hl,(WLabN)
  ld de,1344
  or a
  sbc hl,de
  jp nc,wBad
  add hl,de
  inc hl
  ld (WLabN),hl
  dec hl
  add hl,hl
  add hl,hl
  ld de,WLabels
  add hl,de
  ex de,hl
  ld hl,(WPC)
  ld bc,(WCount)
  or a
  sbc hl,bc
  ex de,hl
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  ld de,(WLabId)
  ld (hl),e
  inc hl
  ld (hl),d
  bit 7,d
  pop de
  ret nz
  ld hl,WWaitN
  ld a,(hl)
  cp 8
  ret nc         ; no more wait
  inc (hl)
  ld hl,WWait
  add a,a
  ld c,a
  ld b,0
  add hl,bc
  ld (hl),e
  inc hl
  ld (hl),d
  ret

; Write the row read as statements of
; its own. The one read before stays as
; it is in WRow, and its count is kept.

wNewRow:
  ld hl,(WCount)
  push hl
  ld a,1
  ld (WAnew),a
  xor a
  ld (WHeld),a
  call wOpen
  ld a,(WLen)
  or a
  jr nz,.body
  ld hl,(WTag)
  call wCell
  ld a,(hl)
  and 3
  dec a
  jr z,.label
  ld a,(hl)      ; an equate
  and 4          ; its minus, bit 4
  rlca
  rlca
  inc hl
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  push de
  push af
  ld a,$2A
  call wBegin
  call wNamed
  ld de,(WTag)   ; ADD: is a label, but
  call wOther    ; ADD EQU 5 adds
  jr c,.value
  ld de,10
  add hl,de
  bit 0,(hl)
  jp nz,wReads

.value:
  xor a          ; operand 0, a number
  call rPut
  call rPut
  pop af         ; decimal, its minus
  pop hl
  call rStyle
  call wClose
  jr .done

.label:
  ld a,$2B
  call wBegin
  call wNamed
  ld hl,(WLabId)
  bit 7,h
  jr nz,.end
  call wBegins
  ld a,l
  call rPut
  ld a,h
  call rPut

.end:
  call wClose
  ld de,(WTag)
  call wLabel
  jr .done

.body:
  ld hl,rowData+4
  ld de,RefBuf
  ld bc,120
  ldir
  ld a,(WFlags)
  ld c,a
  and 15
  ld (RefN),a
  ld a,c
  and $70
  jr z,.code
  cp $50
  jr z,.text
  call wItems

.done:
  pop hl
  ld (WCount),hl
  ret

.text:
  ld a,1
  call wBegin
  xor a
  call rPut
  ld a,$37       ; a byte's string
  call rPut
  ld a,(WLen)
  call rPut
  call wCounted
  jr .done

.code:
  call wFetch
  call fmFind
  jp c,wBad
  ld a,(FmLen)
  ld hl,WLen
  cp (hl)
  jp nz,wBad
  xor a
  call wBegin
  call exIns
  call wCounted
  jr .done

; DB or DW: as many items in a record as
; it has room for.

wItems:
  rrca
  rrca
  rrca
  rrca
  ld (ExK),a
  ld c,0

.record:
  ld a,(WLen)
  sub c
  ret z
  push bc
  call wOpen
  ld a,(ExK)
  call wBegin
  pop bc
  ld b,0

.item:
  push bc
  ld a,(ExK)
  dec a
  ld h,$30
  jr z,.byte
  ld h,$10

.byte:
  call exFld
  pop bc
  ld a,(ExK)
  ld d,a
  add a,c
  ld c,a
  ld a,d
  add a,b
  ld b,a
  ld a,(WLen)
  cp c
  jr z,.full
  ld a,(ExPtr)
  cp 246         ; ten bytes at most
  jr c,.item

.full:
  push bc
  ld a,b
  call wCountOf
  pop bc
  jr .record
