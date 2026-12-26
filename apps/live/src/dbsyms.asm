; Labels come from the tables shared
; with the Editor: a value and a state
; for each slot of the names file. A
; label's number here is its slot.

; Print the name of a label whose value
; is HL. Carry when there is none.
; In HL. Out carry. Keeps BC.

sName:
  call sLookup
  ret c
  call nmPrint
  or a
  ret

; HL is an address. Return its label's
; slot in HL, or set carry. Where rows
; define several, the first one counts.

sLookup:
  push bc
  ex de,hl
  ld a,(SyOk)
  or a
  scf
  jr z,.out
  ld hl,Vals
  call labFind
  jr c,.out
  push hl
  call valPtr
  inc hl
  inc hl
  call labFind   ; another?
  jr c,.one
  call labRow
  jr c,.one      ; not read
  ex (sp),hl

.one:
  pop hl
  or a

.out:
  pop bc
  ret

; From the value at HL on, the next
; label whose value is DE. HL its slot,
; or carry. Keep DE. B is the table's
; last page and one.

labFind:

; 256 slots

  ld a,(Capacity+1)
  add a,a        ; take two pages
  add a,HIGH(Vals)
  ld b,a
  jr .test

.slot:
  ld a,(hl)
  inc l
  cp e
  jr z,.low

.next:
  inc l
  jr nz,.slot
  inc h

.test:
  ld a,h
  cp b
  jr nz,.slot
  scf
  ret

.low:
  ld a,(hl)
  cp d
  jr nz,.next
  push hl
  call slotOf
  call isLab
  jr z,.hit
  pop hl
  jr .next

.hit:
  inc sp         ; its value's place
  inc sp
  ret            ; carry is clear

; DE is an address with several labels.
; HL is the slot its rows define first,
; or carry.

labRow:
  ld h,d
  ld l,e
  dec hl
  call lineFor   ; the byte before it
  ld hl,0
  jr c,.row      ; the program's start
  ld hl,(LinBuf)
  call pkFirst
  ld a,(SrcLeft)    ; 32 at the first
                    ; row
  neg
  add a,33       ; the row after it
  call addA

.row:
  call cpLin
  ccf
  ret c
  push hl
  call linAt
  pop bc
  ret c
  ld a,(hl)      ; its length
  push af
  call ld2DE
  ex de,hl       ; its definition
  ld a,h
  cp $DB
  jr nc,.none
  call isLab
  jr z,.hit

.none:
  pop af
  ld h,b
  ld l,c
  inc hl
  or a
  jr z,.row      ; no bytes yet
  scf
  ret

.hit:
  pop bc
  ret            ; carry is clear

; Print the name of the label in slot HL
; and return its value in HL. Carry when
; the name cannot be read.
; In HL. Out HL, carry. Keeps BC.

sNth:
  call nmPrint
  ret c
  call valAt
  ex de,hl
  ret

; Find's next match, in the order below.

labMore:
  ld a,1
  ld (FdOn),a
  call labNext
  ld a,0
  ld (FdOn),a
  ret

; The label after the one in slot HL, by
; address and then by slot, or before
; it. labNext takes FFFFh for the first.
; Carry when there is none.
; In HL. Out HL, carry. Keeps BC.

labPrev:
  push bc
  ld bc,$37FF    ; SCF, complement
  jr labScan

labNext:
  push bc
  ld bc,$B700    ; OR A, as they are

; Values are compared as they are or
; complemented, so that both directions
; look for the least one above HL's.

labScan:
  ld a,c
  ld (LbLow),a
  ld (LbHigh),a
  ld (LbSide),a
  ld a,b
  ld (LbTie),a
  ld de,$00FF    ; below every label
  ld a,h
  inc a
  jr z,.first
  call valAt
  ld a,e
  xor c
  ld e,a
  ld a,d
  xor c
  ld d,a
  call valPtr
  inc hl         ; past its value
  inc hl
  ld a,c
  cpl
  and 1
  or l           ; and past itself
  ld l,a
  ld (LbAt),hl

.first:
  ld a,(Capacity+1)
  add a,a
  add a,HIGH(Vals)
  ld (LbEnd),a
  exx
  ld hl,$FFFF    ; the best yet
  exx
  ld hl,Vals

.slot:
  ld a,(hl)
  inc l
LbLow     EQU   $+1
  xor 0
  ld c,a
  ld a,(hl)
  inc hl
LbHigh    EQU   $+1
  xor 0
  ld b,a
  ld a,d
  sub b
  jr c,.above
  jr nz,.next
  ld a,e
  sub c
  jr c,.above
  jr nz,.next

; The same address. Slots decide.

  push de
LbAt      EQU   $+1
  ld de,0
  call cpHD
  pop de
  sbc a,a
LbSide    EQU   $+1
  xor 0
  jr nz,.next

.above:
  ld a,c
  exx
LbTie     EQU   $
  or a           ; the first of equals
  sbc a,l        ; or the last
  exx
  ld a,b
  exx
  sbc a,h
  exx
  jr nc,.next
  push hl
  dec hl
  call slotOf
  call isLab
  jr nz,.no
  push bc
  push hl
  exx
  pop de         ; its slot
  pop hl         ; its value
  exx

.no:
  pop hl

.next:
  ld a,l
  or a
  jr nz,.slot
  ld a,h
LbEnd     EQU   $+1
  cp 0
  jr nz,.slot
  exx
  push de
  ld a,h
  exx
  pop hl
  pop bc
  inc a          ; FFh when none
  sub 1
  ret

; The place of slot HL's value.

valPtr:
  add hl,hl
  ld a,h
  add a,HIGH(Vals)
  ld h,a
  ret

; The slot whose value's high byte is at
; HL.

slotOf:
  ld a,h
  sub HIGH(Vals)
  ld h,a
  srl h
  rr l
  ret

; Slot HL's value in DE. Keep BC, HL.

valAt:
  push hl
  call valPtr
  call ldDE
  pop hl
  ret

; Slot HL's state in A: 0 for none, 1 or
; 2 for an equate, 3 for a label. Keep
; BC, DE, HL.

stAt:
  push hl
  push bc
  ld a,h
  srl a          ; 512 slots to a bank
  ld b,a
  inc b
  ld a,h
  and 1
  add a,HIGH(States)
  ld h,a
  ld a,(hl)
  jr .in

.bank:
  rrca
  rrca

.in:
  djnz .bank
  and 3
  pop bc
  pop hl
  ret

; Z if slot HL is a label and, while
; Find asks, one of its matches. Z
; clears carry. Keep BC, DE, HL.

isLab:
  call stAt
  cp 3
  ret nz
FdOn      EQU   $+1
  ld a,0
  or a
  ret z
  push hl
  push de
  push bc
  ld a,l
  and 7
  inc a
  ld c,a
  ld b,3
  call recOf     ; eight slots a byte
  ld de,FdMasks
  add hl,de
  ld a,(hl)
  ld b,c

.rotate:
  rra
  djnz .rotate
  sbc a,a        ; a set bit misses
  pop bc
  pop de
  pop hl
  ret

; Item HL of a section with two to the B
; items a record: HL its record in the
; section and A its byte in the record.

recOf:
  xor a

.bit:
  srl h
  rr l
  rra            ; The item, from the
                 ; top.
  djnz .bit
  rra            ; Half a record is 128
                 ; bytes.
  ret

; Print the name in slot HL. Carry when
; it cannot be read.
; In HL. Keeps BC, HL.

nmPrint:
  push bc
  push hl
  call nmAt
  call nc,emitName
  pop hl
  pop bc
  ret
