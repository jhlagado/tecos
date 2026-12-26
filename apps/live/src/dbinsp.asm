; Registers, Flags, Stack and Memory:
; the views for inspecting and editing
; the stopped program's state.

; Each register: its name and its offset
; in RegImg, in the order Registers
; shows them.

RegTab:
  DB " PC SP AF BC DE HL IX IY"
  DB "AF'BC'DE'HL'"

; Registers: two columns of pairs, the
; selection marked >, and the four flags
; down the right edge.

regView:
  ld a,(RegSel)
  and $FE
  sub 6
  jr nc,.top
  xor a

.top:
  ld b,a         ; The first pair shown,
  add a,8
  ld c,a         ; and the one past the
                 ; last.
  ld a,b
  add a,a
  add a,b        ; Three letters each.
  ld hl,RegTab
  call addA
  ld de,LcdMem

.reg:
  push bc
  call copy3     ; The name.
  pop bc
  push hl        ; The next entry.
  push de
  ld a,b
  call regVal
  ex de,hl       ; The pair's value.
  pop de
  ld a,(RegSel)
  cp b
  call z,wordMark
  call incW
  inc de
  bit 0,b
  jr z,.next
  inc de
  inc de

.next:
  pop hl
  inc b
  ld a,b
  cp c
  jr nz,.reg

; One flag per row, from the stopped
; program's F register.

lcdFlags:
  ld a,(RegAF)
  ld c,a
  ld hl,LcdMem+19
  ld de,FlTab
  ld b,4

.flag:
  ld a,(de)
  inc de
  and c
  ld a,(de)
  inc de
  jr nz,.set
  ld a,'.'

.set:
  ld (hl),a
  ld a,20
  call addA
  djnz .flag
  jp lcdShow

FlTab:    DB    $40,"Z",$01,"C",$80,"S"
          DB    $04,"P"

; The arrows move the selection: Up and
; Down a row, Left and Right a column.

regNav:
  sub K_UP       ; Up, Down, Left,
                 ; Right.
  ld hl,RegStep
  call addA
  ld c,(hl)
  ld hl,RegSel
  ld a,(hl)
  add a,c
  cp 12
  ret nc         ; Not past the grid.
  jp setStop
RegStep:  DB    -2,2,-1,1

; Memory at the selected pair's value.

regAddr:
  ld a,(RegSel)
  call regVal
  ex de,hl
  or a
  ret

; Mark the selected word and show
; nonempty input in place.

wordMark:
  ld a,'>'
  ld (de),a
  ld a,(WordType)
  or a
  ret z
  ld a,'*'
  ld (de),a
  ld a,(AskN)
  or a
  ret z
  push bc
  push de
  call hexValue
  pop de
  pop bc
  ret

; Enter or E edits a register pair.
; Enter commits the word at HL-1.

regEdit:
  ld a,(RegSel)
  call regVal

wordEdit:
  push hl        ; Address of the high
                 ; byte.
  ld hl,WordType
  inc (hl)       ; A word is typed.
  call hexAsk
  ex de,hl       ; The word.
  ld hl,WordType
  dec (hl)       ; Carry kept.
  pop hl
  jr c,.show
  ld (hl),d
  dec hl
  ld (hl),e

.show:
  jp lcdStop

; Stack: four words from SP, SP marked
; on the top row and the selection with
; >. A change of SP brings the selection
; back to the top.

lcdStack:
  ld hl,'P'*256+'S'
  ld (LcdMem),hl    ; SP on the top row.
  ld hl,(RegSP)
StkSP     EQU   $+1
  ld de,0        ; The SP the stack view
                 ; was drawn for.
  call cpHD
  jr z,.same
  ld (StkSP),hl
  xor a
  ld (StkSel),a

.same:
  ld de,LcdMem+3
  ld b,0

.row:
  call lcdW      ; The slot's address.
  push de
  call ldDE
  ex (sp),hl     ; Keep the next slot
                 ; for the following
                 ; row.
  ex de,hl
  ld a,(StkSel)
  cp b
  call z,wordMark
  call incW
  ld hl,11       ; The next row's column
                 ; 3.
  add hl,de
  ex de,hl
  pop hl
  inc b
  ld a,b
  cp 4
  jr nz,.row
  jp lcdFlags

stkNav:
  ld hl,StkSel
  cp K_UP
  jr z,.up
  ld a,(hl)      ; Down.
  cp 3
  ret z
  inc (hl)
  jr .show

.up:
  ld a,(hl)
  or a
  ret z
  dec (hl)

.show:
  jp lcdStop

; Enter edits the slot only if both
; bytes are writable. A follows its
; word.

stkEnter:
  call stkSlot
  ld a,h
  or a
  jr z,.denied   ; Page zero.
  ld (Change),a
  ld de,SESSION-4   ; Last address
                    ; available to the
                    ; high byte.
  call cpHD
  jr nc,.denied
  inc hl
  jr wordEdit

.denied:
  call noWrite
  jp lcdStop

stkAddr:
  call stkSlot
  jr hlWord

stkSlot:
  ld a,(StkSel)
  add a,a
  ld hl,(RegSP)
  jp addA

; Follow in Memory: the word at the
; cursor, low byte first.

memAddr:

; Text to Memory keeps the byte.
; In Memory follow its pointer.

  call isText
  jr z,memCur
  call memCur

hlWord:
  call ldDE
  ex de,hl
  or a
  ret

; Memory at the address the selection
; gives. Code gives its instruction's,
; Registers its pair's value, Labels its
; label's, Stack its word and Memory the
; word at the cursor, low byte first.

viewAddr:
  ld a,VW_ADDR
  call viewGo
  ret c          ; Nothing selected.

; Select the byte at HL in Memory.
; memPush keeps the view left for Esc.
; In HL.

memPush:
  call hsPush

memAt:
  call memPut
  ld a,V_MEM
  jp viewSet

; The saved value of RegTab's register
; A.
; In A. Out DE.

regVal:
  add a,a        ; RegImg is in RegTab's
                 ; order.

; The word at offset A of RegImg in DE,
; with HL at its high byte.
; In A. Out DE, HL.

regWord:
  ld hl,RegImg
  call addA
  ld e,(hl)
  inc hl
  ld d,(hl)
  ret

; The selected byte, HL, from PC on
; first use.

memCur:
  ld a,(MmSet)
  or a
  ld hl,(MmCur)
  ret nz
  ld hl,(RegPC)

; Select the byte at HL. The first
; selection is also the viewport's top.

memPut:
  ld (MmCur),hl
  ld a,(MmSet)
  or a
  jr nz,.set
  ld (LcdOff),hl

.set:
  ld a,1
  ld (MmSet),a
  ret

; Z when the view is Text, with the view
; in A.

isText:
  ld a,(LcdView)
  cp V_TEXT
  ret

; B is the row width and C the screen
; width in bytes.

memWidth:
  ld bc,4*256+16
  call isText
  ret nz
  ld bc,8*256+32
  ret

; Align the old top to the row width,
; then move only far enough to show the
; selected byte. Keep four complete rows
; at the upper end.

memTop:
  call memCur
  push hl
  call memWidth
  ld hl,(LcdOff)
  call memAlign
  xor a
  sub c
  ld e,a
  ld d,$FF
  call cpHD
  jr c,.limit
  ex de,hl

.limit:
  ex de,hl
  pop hl
  push hl
  or a
  sbc hl,de      ; The cursor less the
                 ; top.
  ld a,l
  inc h
  dec h          ; Z within a page; the
                 ; carry stays.
  pop hl         ; The cursor.
  jr c,.set      ; Above the top: its
                 ; row is the top.
  jr nz,.below
  cp c
  jr nc,.below
  ex de,hl       ; On the screen: the
                 ; top stays.
  jr .save

.below:
  ld a,c
  sub b
  ld e,a
  ld d,0
  sbc hl,de      ; No carry here: its
                 ; row is the last.

.set:
  call memAlign

.save:
  ld (LcdOff),hl
  ret

memAlign:
  xor a
  sub b
  and l
  ld l,a
  ret

; Four rows of Hex or Text, with a
; gutter before each byte.

lcdBytes:
  call memTop    ; HL the top.
  ld a,(MmCur)
  sub l
  ld (MmMark),a  ; The selected byte's
                 ; place on the screen.
  ld de,LcdMem
  ld b,0

.row:
  call isText
  ld c,8
  jr z,.addr
  inc de
  ld c,4

.addr:
  call lcdW

.byte:
MmMark    EQU   $+1
  ld a,0         ; The selected byte's
                 ; place on the screen.
  cp b
  jr nz,.gap
  ld a,(MmEdit)
  or a
  ld a,'>'
  jr z,.mark
  ld a,'*'

.mark:
  ld (de),a
  ld a,(MmPend)
  or a
  jr z,.gap
  inc de
  call lcdDigit
  ld a,'_'
  ld (de),a
  inc de
  inc hl
  jr .next

.gap:
  inc de
  call isText
  ld a,(hl)
  inc hl
  jr z,.text
  call lcdHex
  jr .next

.text:
  cp ' '
  jr c,.dot
  cp $7F
  jr c,.put

.dot:
  ld a,'.'

.put:
  ld (de),a
  inc de

.next:
  inc b
  dec c
  jr nz,.byte
  call isText
  jr z,.textRow  ; A Text row fills the
                 ; line.
  inc de
  inc de
  inc de
  ld a,b
  cp 16
  jr nz,.row
  jp lcdFlags

.textRow:
  ld a,b
  cp 32
  jr nz,.row
  jp lcdShow

; Arrows move a byte sideways or a row
; vertically. Ctrl+Up and Ctrl+Down move
; one screen. At either end the
; selection stops.

memNav:
  call memCur
  call memWidth
  ld a,(KeyMods)
  and KM_CTRL
  jr z,.row
  ld b,c         ; A screen, not a row.

.row:
  ld a,(KeyNow)
  ld de,1
  cp K_LEFT
  jr z,.back
  cp K_RIGHT
  jr z,.forward
  ld e,b
  cp K_UP
  jr nz,.forward

.back:
  or a
  sbc hl,de
  jr .limit

.forward:
  add hl,de

.limit:
  ret c

memSet:
  ld (MmCur),hl
  jp lcdStop

; E edits in Registers and Memory, as
; Enter does.

viewEdit:
  ld a,(LcdView)
  or a
  jp z,liveNext  ; Code
  call whyA
  jp nz,liveNext    ; ended guest
  ld a,(LcdView)
  dec a          ; V_REGS
  jp z,regEdit   ; Registers: a
                 ; register.
  cp V_MEM-1
  ret nz

; Memory: each two hex digits write a
; byte at the cursor and move on. Esc or
; Enter leaves, dropping a lone digit.
; Only the program's memory, 0100h up to
; the Debugger, is writable.

memEdit:
  ld hl,1
  ld (MmEdit),hl    ; Clear MmPend too.

.draw:
  call lcdStop

.key:
  call keyInput
  cp K_ESC
  jr z,.done
  ld b,a
  call isText
  ld a,b
  jr z,.text
  cp K_ENTER
  jr z,.done
  call keyHex
  jr c,.key
  ld c,a
  ld a,(MmPend)
  or a
  jr nz,.byte
  ld a,c
  or $10
  ld (MmPend),a
  jr .draw

.byte:
  add a,a
  add a,a
  add a,a
  add a,a        ; The first digit,
                 ; without MmPend's
                 ; mark.
  or c
  jr .write

.text:
  call keyAscii
  jr c,.key

.write:
  ld c,a
  xor a
  ld (MmPend),a
  call memCur
  call outside
  jr c,.refuse
  ld (Change),a  ; A is H, not 0
  ld (hl),c
  inc hl
  call outside
  jr c,.end      ; The cursor stays on
                 ; the last writable
                 ; byte.
  ld (MmCur),hl
  jr .draw

.end:
  call say
  ISTR "End of range"
  jr .draw

.refuse:
  call noWrite
  jr .draw

.done:
  ld hl,0
  ld (MmEdit),hl    ; And MmPend.
  jp lcdStop

noWrite:
  call say
  ISTR "Not writable"
  ret
