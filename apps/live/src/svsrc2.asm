wOpen:
  ld hl,WOut+1
  ld (ExPtr),hl
  ret

; Kind A, no bytes yet.

wBegin:
  call rPut
  xor a
  jp rPut

; The name of slot WTag, defined here. A
; private may come from any scope.

wNamed:
  ld de,(WTag)
  call wDefine
  ld hl,(WTag)
  call wRefOut
  ld a,(WLabId+1)
  rla
  ret nc
  ld a,1
  ld (WCross),a
  ld de,(WTag)
  jp wClash

; As rRef: the reference to slot HL.

wRefOut:
  ex de,hl
  call wNum
  ld (WLabId),hl
  ld a,c
  call rPut
  ld a,b
  jp rPut

; End the record, of all the row's
; bytes, A or none.

wCounted:
  ld a,(WLen)

wCountOf:
  ld (WOut+2),a
  jr wEnded

wClose:
  xor a

wEnded:
  ld l,a
  ld h,0
  ld (WCount),hl
  call wMarkAt
  ld a,(ExPtr)
  sub 128
  ld hl,WOut
  ld (hl),a
  ld b,a
  call wEmit
  ld a,(WOut+1)
  and 31
  call wPlace
  jp wBound

; The row's first bytes, at WCode, from
; the staged image, for fmFind.

wFetch:
  ld hl,NextC
  ld de,RenFcb
  call imOpen
  jp c,wBad
  ld hl,WCode
  ld (LnAddr),hl
  ld de,WCode
  ld hl,(WPC)
  dec h
  ld b,4

.byte:
  push bc
  push de
  call wPeek
  ld a,c
  pop de
  ld (de),a
  inc de
  pop bc
  djnz .byte
  ret

; Every row left is fresh.

wRest:
  call wPeekRow
  ret c
  jp nz,wBad
  call wNewRow
  jr wRest

; The privates by their new numbers,
; each with its value and flags. They
; are read from record WFrom on, in any
; order.

wPrivs:
  ld hl,(WFrom)
  ld (WPRec),hl
  ld hl,(WGlobals)
  ld (WPAt),hl
  ld de,(WNewG)

.next:
  ld hl,(WNext1)
  or a
  sbc hl,de
  ret z
  push de

.find:           ; most are the next one
  ld hl,(WPAt)
  ld de,(WNames)
  or a
  sbc hl,de
  add hl,de
  jr c,.try
  ld hl,(WGlobals)

.try:
  push hl
  inc hl
  ld (WPAt),hl
  dec hl
  call wSlot
  call wOrdAt
  pop bc
  ex de,hl
  ex (sp),hl     ; its slot, for ours
  or a
  sbc hl,de
  add hl,de
  jr z,.found
  ex (sp),hl
  jr .find

.found:
  inc hl
  ex (sp),hl
  push hl
  ld h,b
  ld l,c
  ld de,(WGlobals)
  or a
  sbc hl,de
  ld a,l
  ld b,3

.eighth:         ; eight to a record
  srl h
  rr l
  djnz .eighth
  ld de,(WPRec)
  add hl,de
  ex de,hl
  ld hl,(WFrom)
  scf
  sbc hl,de
  jr z,.have     ; read last
  ld (WFrom),de
  push af
  call wRead
  pop af

.have:
  and 7
  rlca
  rlca
  rlca
  rlca
  ld l,a
  ld h,WIn/256
  pop de
  call wName
  pop de
  jr .next

; The old globals, each with its value
; and flags, read from record WFrom.

wDir:
  ld hl,WIn+128
  ld (WSrc),hl
  ld hl,0

.next:
  ld de,(WGlobals)
  or a
  sbc hl,de
  ret z
  add hl,de
  push hl
  call wSlot
  push de
  ld hl,(WSrc)
  bit 7,l
  jr z,.have
  call wRead
  ld hl,WIn

.have:
  push hl
  ld de,16
  add hl,de
  ld (WSrc),hl
  pop hl
  pop de
  call wName
  pop hl
  inc hl
  jr .next

; Write the 16-byte name at HL, of slot
; DE, unless it has gone.

wName:
  push hl
  ex de,hl
  call wCell
  ld a,(hl)
  ld b,a
  and 3
  jr z,.gone
  ld c,8         ; defined
  dec a
  jr nz,.sign
  inc c          ; a label
  bit 7,b
  jr z,.sign
  set 1,c

.sign:
  ld a,b
  and 4
  or c
  ld c,a
  inc hl
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  pop hl
  push hl
  push bc
  ld bc,8
  add hl,bc
  pop bc
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  ld (hl),c
  pop hl
  ld b,16
  jp wEmit

.gone:
  pop hl
  ret

; The new globals, by slot.

wNewNms:
  ld hl,0

.slot:
  push hl
  ex de,hl
  call wOrdAt
  ex de,hl
  ld hl,(WKept)
  or a
  sbc hl,de
  jr z,.from
  jr nc,.next

.from:
  ld hl,(WNewG)
  scf
  sbc hl,de
  jr c,.next
  pop hl
  push hl
  call symAt
  ld de,WRow
  ld b,8

.char:
  ld a,(hl)
  inc hl
  sub ' '
  jr z,.pad
  add a,' '

.pad:
  ld (de),a
  inc de
  djnz .char
  ld h,d
  ld l,e
  ld b,8
  call zeroB
  ld hl,WRow
  pop de
  push de
  call wName

.next:
  pop hl
  inc hl
  ld a,(PjCap+1)
  cp h
  jr nz,.slot
  ret

; Fill the record begun.

wPad:
  ld a,(WHave)
  or a
  ret z
  ld e,a
  xor a
  ld (WHave),a
  ld d,a
  ld hl,WBuf
  call wrMem
  jp c,wBad
  ret

; HL times 16, the length of HL names.

wLen16:
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl
  ret

wTables:
  ld hl,(NmRec+26)
  ld (WFrom),hl
  ld hl,(SvRec)
  ld (NmRec+26),hl
  call wPrivs
  call wPad
  call wMet
  call wLen16
  ld (NmRec+28),hl
  ld hl,(SvRec)
  ld (NmRec+34),hl
  ld hl,(WMark)
  ld de,WIndex
  or a
  sbc hl,de
  ld (NmRec+36),hl
  ex de,hl
  ld hl,WIndex
  call wrMem
  jp c,wBad
  ld hl,(NmRec+42)
  ld (WFrom),hl
  ld hl,(SvRec)
  ld (NmRec+42),hl
  call wDir
  call wNewNms
  call wPad
  ld hl,(WNewG)
  call wLen16
  ld (NmRec+44),hl
  ld hl,(SvRec)
  ld (NmRec+50),hl
  ld hl,(WLabN)
  add hl,hl
  add hl,hl
  ld (NmRec+52),hl
  ex de,hl
  ld hl,WLabels
  call wrMem
  jp c,wBad
  ret

; What TAS will ask of a name in the
; source written: that it is of the
; scope it is used in, and that what
; must be known by then is defined
; above.

; The names defined by now, a bit to a
; slot, then those whose statement has
; gone and whose new one is to come. TAS
; nests files 9 deep, so the page of
; their numbers has room for these.

WDefs:    DS    192
WMoved    EQU   WFiles+64
WMovedN:  DW    0   ; how many the
                    ; record held
WHad:     DW    -1

; What the panel says of a failed save.

WWhy:     DW    NoSave
WhyText:  DS    10
          DB    "$         "

wCut:
  call wSay
  DB "Cut off:  "

wLate:
  call wSay
  DB "Too late: "

wIf:
  call wSay
  DB "%IF uses: "

wReads:
  call wSay
  DB "TAS word: "

wTwice:
  call wSay
  DB "Twice:    "

wSay:            ; and the slot's name
  pop hl
  ld de,WhyText
  ld (WWhy),de
  ld bc,10
  ldir
  push de
  ld hl,(WUsed)
  inc h
  jp z,wBad      ; or $
  dec h
  call symAt
  pop de
  ld bc,8
  ldir
  jp wBad

; A the bit of slot DE in the set at HL,
; and HL its byte. NZ if it is there.
; Keeps DE.

wBit:
  push de
  ld a,e
  and 7
  ld b,a
  inc b
  ld a,e
  srl d
  rra
  srl d
  rra
  srl d
  rra
  ld e,a
  add hl,de
  xor a
  scf

.bit:
  rla
  djnz .bit
  pop de
  ld b,a
  and (hl)
  ld a,b
  ret

; Slot DE has its statement here.

wDefine:
  ld hl,WDefs
  call wBit
  or (hl)
  ld (hl),a
  ld hl,WMoved
  call wBit
  ret z
  xor (hl)
  ld (hl),a
  ld hl,(WMovedN)
  dec hl
  ld (WMovedN),hl
  ret

; The old statement of slot DE has gone.
; It moved down if it is still defined
; and has not been met.

wLeave:
  ld hl,WDefs
  call wBit
  ret nz
  push de
  ex de,hl
  call wCell
  pop de
  ld a,(hl)
  and 3
  ret z
  ld hl,WMoved
  call wBit
  or (hl)
  ld (hl),a
  ld hl,(WMovedN)
  inc hl
  ld (WMovedN),hl
  ret

; The use of slot DE in form A, with any
; constant at HL. A directive needs it
; known, and a field can wait only for a
; name less than a byte away. Keeps A,
; DE and HL.

wAhead:
  push af
  push hl
  ld (WUsed),de
  ld c,a
  ld hl,WDefs
  call wBit
  pop hl
  jr nz,.known
  ld a,(WKind)
  cp 6
  jp nc,wLate
  dec c
  call nz,wNear

.known:
  pop af
  ret

wNear:
  ld a,(hl)
  inc hl
  rla
  sbc a,a
  xor (hl)
  dec hl
  ret z
  jp wLate

; The same of a new row, slot WUsed, by
; the source writer alone.

wNewAt:
  ld a,(WStyle)
  or a
  ret nz
  push hl
  ld de,(WUsed)
  ld hl,WDefs
  call wBit
  pop hl
  ret nz
  jr wNear

; A line kept as it was. TAS reads each
; %IF again, so what it uses must be as
; it was.

wIfLine:
  ld hl,(WRow)   ; its length
  ld h,WRow/256
  ld (hl),0
  ld l,6
  ld a,(hl)
  and $DF
  cp 'F'
  ret nz
  ld l,4
  ld a,(hl)
  cp '%'
  ret nz
  ld l,7         ; past %IF

; The names in the text at HL, 0-ended.
; One that moved down was above it, and
; TAS may refuse it now.

wText:
  ld a,(hl)
  or a
  ret z
  cp ';'         ; a comment
  ret z
  inc hl
  cp $27
  jr z,.char
  cp '.'
  jr z,.private
  cp '$'
  jr z,.dollar
  cp '0'         ; and so past % too
  jr c,wText
  cp '9'+1
  jr c,.number
  dec hl
  call wWord
  jr z,.other
  push hl
  call wGlobal
  pop hl
  jr wText

.other:
  inc hl
  jr wText

.dollar:
  call wWord
  jr nz,wText    ; hex
  ld a,(WKind)
  cp 17
  jr nz,wText
  push hl
  ld hl,(WPC)
  ld de,(WOldN)
  or a
  sbc hl,de
  pop hl
  jr z,wText
  ld de,-1
  ld (WUsed),de
  jp wIf

.number:
  call wWord
  jr wText

.char:
  ld a,(hl)
  inc hl
  cp $5C         ; a backslash
  jr nz,.quote
  inc hl

.quote:
  ld a,(hl)
  or a
  ret z
  inc hl
  cp $27
  jr nz,.quote
  jr wText

.private:
  call wWord
  push hl
  call wPrivate
  pop hl
  jr wText

; WSpelt from HL in capitals, padded
; with zeros. HL past it, and Z if none.

wWord:
  ld de,WSpelt
  ld b,8

.char:
  ld a,(hl)
  cp 'a'
  jr c,.case
  cp 'z'+1
  jr nc,.pad
  sub 32

.case:
  cp '0'
  jr c,.pad
  cp '9'+1
  jr c,.put
  cp '_'
  jr z,.put
  cp 'A'
  jr c,.pad
  cp 'Z'+1
  jr nc,.pad

.put:
  ld (de),a
  inc de
  inc hl
  djnz .char
  jr .any

.pad:
  xor a

.fill:
  ld (de),a
  inc de
  djnz .fill

.any:
  ld a,(WSpelt)
  or a
  ret

; The private WSpelt of the old scope:
; the first so spelt from where that
; starts.

wPrivate:
  ld hl,(WBase)
  ld de,(WGlobals)
  add hl,de
  ld de,(WNames)
  call wFind
  jr nc,.found
  ld a,(WKind)
  cp 17
  ret z          ; as in wUse
  jp wBad

.found:
  push hl
  call wSlot
  call wNum
  pop hl
  jr wUse

; The global WSpelt, unless it is LOW or
; HIGH. A line of code asks only of
; those that moved.

wGlobal:
  ld a,(WKind)
  cp 17
  jr z,.find
  ld hl,(WMovedN)
  ld a,h
  or l
  ret z

.find:
  ld hl,0
  ld de,(WGlobals)
  call wFind
  ret c

; Name HL is used in a text. In an %IF
; it must be defined by now, and as
; before. TAS did not read the %IF if
; the name was below it, as in an arm it
; skips.

wUse:
  push hl
  call wSlot
  ld (WUsed),de
  ld hl,WMoved
  call wBit
  jp nz,wLate
  ld a,(WKind)
  cp 17
  pop hl
  ret nz
  push hl
  ld hl,WDefs
  call wBit
  pop hl
  jr nz,.known
  ex de,hl
  call wCell
  ld a,(hl)
  and 3
  ret nz         ; still below
  jp wIf

.known:
  push de
  call wEnt
  ex (sp),hl
  call wCell
  pop de
  ex de,hl
  ld bc,10       ; its minus
  add hl,bc
  ld a,(de)
  xor (hl)
  and 4
  jp nz,wIf
  inc de         ; and its value
  inc de
  dec hl
  dec hl
  ld a,(de)
  cp (hl)
  jp nz,wIf
  inc de
  inc hl
  ld a,(de)
  cp (hl)
  ret z
  jp wIf

; Slot DE is a private defined here. TAS
; refuses another of its spelling in the
; scope, which LIVE shows by another
; name.

wClash:
  call wOldOf
  call wEnt
  ld de,WSpelt
  ld bc,8
  ldir
  ld hl,(WGlobals)

.next:
  ld de,(WNames)
  call wFind
  ret c
  push hl
  call wSlot
  ld hl,(WTwin)
  or a
  sbc hl,de
  jr z,.past     ; itself
  call wOrdAt
  ld a,h
  cp 7
  jr nc,.past    ; not met
  ld bc,(WNewG)
  or a
  sbc hl,bc
  ld bc,(WScope)
  sbc hl,bc
  jr c,.past     ; an earlier scope
  ld (WUsed),de
  jp wTwice

.past:
  pop hl
  inc hl
  jr .next

; HL the old number of slot DE. Carry if
; it is new.

wOldOf:
  ld (WTwin),de
  ld hl,0

.next:
  ld de,(WNames)
  or a
  sbc hl,de
  add hl,de
  ccf
  ret c
  push hl
  call wSlot
  ld hl,(WTwin)
  or a
  sbc hl,de
  pop hl
  ret z
  inc hl
  jr .next

; HL the first name spelt WSpelt, from
; number HL on and below DE. Carry if
; there is none. A global that has not
; moved is passed over, but for an %IF.

wFind:
  ld (WTop),de

.next:
  ld de,(WTop)
  or a
  sbc hl,de
  add hl,de
  ccf
  ret c
  push hl
  ld a,(WKind)
  cp 17
  jr z,.read
  ld de,(WGlobals)
  or a
  sbc hl,de
  add hl,de
  jr nc,.read
  call wSlot
  ld hl,WMoved
  call wBit
  jr z,.not
  pop hl
  push hl

.read:
  call wEnt
  ld de,WSpelt
  ld b,8

.char:
  ld a,(de)
  cp (hl)
  jr nz,.not
  inc hl
  inc de
  djnz .char
  pop hl
  ret            ; carry clear: equal

.not:
  pop hl
  inc hl
  jr .next

; HL to the 16 bytes the source gave old
; name HL: the globals have a table, and
; the privates.

wEnt:
  ld de,(WGlobals)
  or a
  sbc hl,de
  ld bc,(NmRec+26)
  jr nc,.private
  add hl,de
  ld bc,(NmRec+42)

.private:
  ld a,l
  and 7
  push af
  ld a,3

.eighth:         ; eight to a record
  srl h
  rr l
  dec a
  jr nz,.eighth
  add hl,bc
  ld de,(WHad)
  or a
  sbc hl,de
  add hl,de
  jr z,.held
  ld (WHad),hl
  ld de,ImFcb
  ld bc,WIn+128
  call recRead
  jp c,wBad

.held:
  pop af
  rlca
  rlca
  rlca
  rlca
  add a,128
  ld l,a
  ld h,WIn/256
  ret

; HL to the 16 bytes of slot DE if it is
; a global the source spells otherwise:
; a word of TAS's, or hex. Carry if not.

wOther:
  ld (WUsed),de
  call wOldOf
  ret c
  ld de,(WGlobals)
  or a
  sbc hl,de
  add hl,de
  ccf
  ret c
  call wEnt
  push hl
  ld hl,(WUsed)
  call symAt
  pop de
  push de
  ld b,8

.char:
  ld a,(de)
  or a
  jr z,.end      ; and something added?
  inc de
  inc hl
  djnz .char
  ld a,' '
  jr .same

.end:
  ld a,(hl)

.same:
  pop hl
  cp ' '+1
  ret

; The operand just written, of a new
; row. TAS reads P or HL there as its
; own, and not as the name. One of two
; characters is taken for a register
; unless it ends in a digit.

wOper:
  ld a,(WStyle)
  or a
  ret nz
  ld a,(WOut+1)
  or a
  ret nz         ; only of an
                 ; instruction
  ld de,(WUsed)
  call wOther
  ret c
  inc hl
  ld a,(hl)
  cp '0'
  jr c,.one
  cp '9'+1
  ret c

.one:
  inc hl
  ld a,(hl)
  or a
  ret nz
  jp wReads

; A new row's $ and its constant, as the
; text of a field of kind H. DE is at
; the form of its reference.

exHere:
  ld a,h
  or 5
  call rPut
  ld hl,3
  add hl,de
  ld e,(hl)
  inc hl
  ld d,(hl)
  ld hl,(ExPtr)
  push hl        ; its length, to come
  call rPut
  ld a,'$'
  call rPut
  ld a,d
  or e
  jr z,.end
  ex de,hl
  ld a,'+'
  bit 7,h
  jr z,.sign
  xor a
  sub l
  ld l,a
  sbc a,a
  sub h
  ld h,a
  ld a,'-'

.sign:
  call rPut
  call rDec

.end:
  pop hl
  ld a,(ExPtr)
  sub l
  dec a
  ld (hl),a
  ret

; HL in decimal into the record.

rDec:
  xor a
  ld b,16

.bit:
  add hl,hl
  rla
  cp 10
  jr c,.less
  sub 10
  inc l

.less:
  djnz .bit
  push af
  ld a,h
  or l
  call nz,rDec
  pop af
  add a,'0'
  jp rPut

; A row replaced by code of the same
; length keeps its place, not its
; statement: the old operand may be an
; expression, carry a minus or belong
; to another instruction. Bit 7 of the
; packed tag marks it.

wSame:
  ld a,(WFlags)
  and $B0        ; fixed data has a kind
  cp $80
  call z,wFresh
  or a
  ret

; WRow for a replaced row, from its
; staged bytes: no field, or the one
; number. A number in the same kind of
; field keeps how it was written, else
; it is decimal. The writer has TmpFcb,
; and nothing is renamed until it ends.

wFresh:
  ld hl,NextC
  ld de,RenFcb
  call imOpen
  jp c,wBad
  ld hl,(WPC)
  dec h          ; offset in the image
  call wPeek
  ld a,(WLen)
  ld e,a
  dec a
  jr z,.none
  ld a,c
  cp $CB
  jr z,.none
  cp $ED
  jr z,.long
  and $DF
  cp $DD         ; DD or FD
  jr z,.index
  bit 0,e
  jr nz,.word    ; three bytes
  ld a,c
  and $C7
  jr nz,.byte
  ld d,$20       ; a relative jump
  jr .last

; HL at the second byte.

.index:
  push de
  call wPeek
  pop de
  ld a,c
  and $F7        ; LD IXH or IXL
  cp $26
  jr z,.byte
  cp $36         ; LD (IX+d),n
  jr z,.byte
  ld a,c
  cp $CB
  jr z,.none

.long:
  ld a,e
  cp 4
  jr nz,.none

.word:
  ld d,$10
  dec e
  jr .last

.none:
  ld a,3
  ld (WRow),a
  ret

.byte:
  ld d,$30

.last:
  dec e
  ld hl,WRow
  ld a,(hl)
  ld (hl),6
  inc hl
  inc hl
  inc hl
  ld (hl),e
  inc hl
  cp 6           ; one field before,
  jr nz,.fresh
  ld a,(hl)      ; a number, in the
  cp d           ; same kind of field
  jr nz,.fresh
  inc hl
  cp $30         ; A character, style 3,
  ld a,(hl)      ; stays one only in a
  adc a,0        ; byte. Bit 4 is a
                 ; minus.
  and $14
  ret z
  dec hl

.fresh:
  ld (hl),d
  inc hl
  ld (hl),0
  ret

; C the image's byte HL. HL to the next.

wPeek:
  push hl
  ld a,l
  and 127
  push af
  add hl,hl
  ld l,h
  ld h,0
  rl h
  ld de,RenFcb
  ld bc,WIn+128  ; free half of the page
  call recRead
  jp c,wBad
  ld hl,-1
  ld (WHad),hl
  pop af
  ld hl,WIn+128
  add a,l
  ld l,a
  ld c,(hl)
  pop hl
  inc hl
  ret

wNext:
  ld hl,(WLine)
  ld de,(PjLines)
  or a
  sbc hl,de
  jp nc,wBad
  add hl,de
  inc hl
  ld (WLine),hl
  dec hl
  call rowAt
  jp c,wBad
  ld hl,rowData
  ld a,(hl)
  ld (WLen),a
  inc hl
  ld a,(hl)
  ld (WFlags),a
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  ld (WTag),de
  ret

; Save the current scope and file
; before advancing to the next PC.

wMarkAt:
  ld a,(WSince)
  cp 32
  jr nc,.mark
  ld hl,(WStart)
  ld de,(WLast)
  or a
  sbc hl,de
  ld a,h
  cp 2
  jr c,.advance

.mark:
  ld hl,(WMark)
  ld a,h
  cp WLabels/256
  jp nc,wBad
  ld de,(WPC)
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  ex de,hl
  ld hl,(WStart)
  ld (WLast),hl
  ld hl,WStart
  ld bc,3
  ldir
  ld hl,WScope
  ld bc,2
  ldir
  ld hl,WOrdinal
  ld bc,2
  ldir
  ld hl,(WFile)
  ld a,l
  or a
  jp z,wBad
  ld a,(hl)
  ld (de),a
  inc de
  ex de,hl
  ld de,(WLabN)
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  ld b,4
  call zeroB
  ld (WMark),hl
  xor a
  ld (WSince),a

.advance:
  ld hl,WSince
  inc (hl)
  ld hl,(WOrdinal)
  inc hl
  ld (WOrdinal),hl
  ld hl,(WPC)
  ld de,(WCount)
  add hl,de
  jp c,wBad
  ld (WPC),hl
  ret

wFinish:
  ld hl,(WKey)
  ld de,$DB00
  or a
  sbc hl,de
  ld de,(rowHead+7)
  or a
  sbc hl,de
  jp nz,wBad
  ld a,(CErr)
  or a
  jp nz,wBad
  ld hl,(WFile)
  ld a,l
  or a
  jp nz,wBad
  ld hl,(WLine)
  ld de,(PjLines)
  sbc hl,de
  jp nz,wBad
  ld hl,(WPC)
  dec h
  ld de,(PjLen)
  sbc hl,de
  jp nz,wBad
  ld hl,(WSize)
  ld (NmRec+20),hl
  ld a,(WBank)
  ld (NmRec+22),a
  jp wPad
