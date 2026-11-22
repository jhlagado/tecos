; Character LCD prototype for the
; standalone debugger's stop display.
; C003h identifies TEC-OS ABI 5.

lcdAbi:
  ld hl,($C003)
  ld de,$4E54    ; "TN"
  or a
  sbc hl,de
  ret nz
  ld hl,($C005)
  ld de,$0541    ; "A", ABI major 5
  or a
  sbc hl,de
  ret

lcdStop:
  call lcdAbi
  ret nz
  ld a,(why)
  or a
  jr nz,.regs
  ld a,(lcdView)
  dec a
  jp z,lcdStack
  dec a
  jp z,lcdCode
  dec a
  jp z,lcdBytes
  dec a
  jp z,lcdSym
.regs:
  ld ix,lcdRegs
  ld de,lcdRows

.lcdField:
  ld a,(ix+0)
  ld (de),a
  inc de
  ld a,(ix+1)
  ld (de),a
  inc de
  inc de         ; keep the colon
  inc de         ; and space
  ld l,(ix+2)
  ld h,0
  ld bc,rImg
  add hl,bc
  inc hl
  ld a,(hl)
  call lcdHex
  dec hl
  ld a,(hl)
  call lcdHex
  inc de
  inc de         ; two column gaps
  inc ix
  inc ix
  inc ix
  ld a,(ix+0)
  or a
  jr nz,.lcdField

  ld hl,$5453    ; ST: stopped
  ld a,(why)
  or a
  jr z,.state
  ld hl,$5845    ; EX: exited
  ld (lcdRows+18),hl
  ld hl,$2D2D    ; No resumable PC.
  ld (lcdRows+4),hl
  ld (lcdRows+6),hl
  jr .status
.state:
  push hl
  call bpAtPc
  pop hl
  jr nc,.mark
  ld hl,$5042    ; BP: PC is marked
.mark:
  ld (lcdRows+18),hl
.status:
  ld hl,(hdN)
  ld a,h
  or l
  ld hl,$2020
  jr z,.sym
  ld hl,$5953    ; SY: symbols available
.sym:
  ld (lcdRows+8),hl
  ld hl,lcdRows
lcdDraw:
  ld b,0
.lcdRow:
  push bc
  ld c,2         ; TNLCD
  call $C008     ; ABICALL advances HL
  pop bc
  ret c
  inc b
  ld a,b
  cp 4
  jr nz,.lcdRow

; Text printed outside a formatted row, such as a step refusal,
; replaces the last row until the next redraw.

lcdMsg:
  ld hl,(msgAt)
  ld a,h
  or l
  ret z          ; No message.
  ld bc,msgBuf+20
.pad:
  or a
  sbc hl,bc
  jr nc,.show
  add hl,bc
  ld (hl),' '
  inc hl
  jr .pad
.show:
  ld hl,0
  ld (msgAt),hl  ; Shown once.
  ld hl,msgBuf
  ld b,3
  ld c,2         ; TNLCD
  jp $C008

; Called from putc with its registers saved and the character in E.
; Keep printable characters for the message row and drop the rest.

msgPut:
  ld a,e
  cp ' '
  jp c,pcRet
  ld hl,(msgAt)
  ld a,h
  or l
  jr nz,.at
  ld hl,msgBuf   ; A new message.
.at:
  ld bc,msgBuf+20
  or a
  sbc hl,bc
  jp nc,pcRet    ; The row is full.
  add hl,bc
  ld (hl),e
  inc hl
  ld (msgAt),hl
  jp pcRet

lcdHex:
  push af
  rrca
  rrca
  rrca
  rrca
  call lcdDigit
  pop af
lcdDigit:
  and $0F
  add a,$90
  daa
  adc a,$40
  daa
  ld (de),a
  inc de
  ret

lcdRegs:
  DB "PC",14,"IX",8,"SP",12,"IY",10
  DB "AF",0,"DE",4,"BC",2,"HL",6,0

lcdRows:
  DB "  : 0000    : 0000  "
  DB "  : 0000    : 0000  "
  DB "  : 0000    : 0000  "
  DB "  : 0000    : 0000  "

; Use complete matrix reads while the
; debugger owns input. Wait for release
; before executing a command.

lcdKey:
  call lcdPoll
  jr z,lcdKey
  ld d,a
  push de
.wait:
  call lcdPoll
  jr nz,.wait
  pop de
  ld hl,cmdLoop
  push hl
  ld a,d
  cp $40
  jp z,lcdStep   ; S steps
  cp $20
  jp z,lcdRun    ; R runs
  cp $10
  jp z,cmdQ      ; Q quits
  cp $80
  jp z,lcdBreak  ; B toggles breakpoint
  cp 4
  jp z,lcdSave   ; W writes the stopped state
  cp 8
  jr z,.pointer
  cp 2
  jr z,.browse
  cp 1
  ret nz
  ld a,(lcdView)
  inc a
  cp 3
  jr c,.view
  xor a
.view:
  ld (lcdView),a
  jp lcdStop
.pointer:
  ld a,(lcdView)
  cp 3
  ld a,3
  jr nz,.view
  xor a
  jr .view
.browse:
  ld a,(why)
  or a
  ret nz
  ld a,(lcdView)
  cp 2
  jp z,lcdCNav
  cp 4
  jp z,symNav
  cp 3
  ret nz
  ld a,(lcdNav)
  bit 5,a
  jr nz,.left
  bit 6,a
  jr nz,.right
  ld de,-4
  bit 3,a
  jr nz,.offset
  ld de,4
.offset:
  ld hl,(lcdOff)
  add hl,de
  ld (lcdOff),hl
  jp lcdStop
.left:
  ld a,(lcdPtr)
  dec a
  jr .select
.right:
  ld a,(lcdPtr)
  inc a
.select:
  and 7
  ld (lcdPtr),a
  ld hl,0
  ld (lcdOff),hl
  jp lcdStop

; Clear all four character rows.
lcdClear:
  ld hl,lcdMem
  ld (hl),' '
  ld de,lcdMem+1
  ld bc,79
  ldir
  ret

; Four little-endian words starting at the saved SP.
lcdStack:
  call lcdClear
  ld hl,lcdMem
  ld (hl),'S'
  inc hl
  ld (hl),'P'
  inc hl
  ld (hl),'>'
  ld de,lcdMem+4
  ld hl,(rSP)
  ld b,4
.row:
  push bc
  ld a,h
  call lcdHex
  ld a,l
  call lcdHex
  ld a,':'
  ld (de),a
  inc de
  inc de
  ld a,(hl)
  inc hl
  push af
  ld a,(hl)
  inc hl
  call lcdHex
  pop af
  call lcdHex
  ex de,hl
  ld bc,10
  add hl,bc
  ex de,hl
  pop bc
  djnz .row
  ld hl,lcdMem
  jp lcdDraw

; Follow a saved register, with a byte offset that survives stepping.
lcdBytes:
  call lcdClear
  ld a,(lcdPtr)
  ld e,a
  add a,a
  add a,e
  ld e,a
  ld d,0
  ld ix,lcdPtrs
  add ix,de
  ld a,(ix+0)
  ld (lcdMem+18),a
  ld a,(ix+1)
  ld (lcdMem+19),a
  ld l,(ix+2)
  ld h,0
  ld de,rImg
  add hl,de
  ld e,(hl)
  inc hl
  ld d,(hl)
  ld hl,(lcdOff)
  add hl,de
  ld de,lcdMem
  ld b,4
.row:
  push bc
  ld a,h
  call lcdHex
  ld a,l
  call lcdHex
  ld a,':'
  ld (de),a
  inc de
  ld b,4
.byte:
  inc de
  ld a,(hl)
  inc hl
  call lcdHex
  djnz .byte
  inc de
  inc de
  inc de
  pop bc
  djnz .row
  ld hl,lcdMem
  jp lcdDraw

lcdPtrs:
  DB "PC",14,"SP",12,"HL",6,"DE",4
  DB "BC",2,"IX",8,"IY",10,"AF",0

lcdStep:
  ld hl,0
  ld (lcdCAt),hl
  jp cmdT

lcdRun:
  ld hl,0
  ld (lcdCAt),hl
  jp cmdGo

; The top row is the selection. Up retraces instruction
; boundaries from the current stop, and Left recenters.
lcdCNav:
  ld a,(lcdNav)
  bit 6,a
  jp nz,symOpen
  bit 5,a
  jr nz,.reset
  bit 4,a
  jr nz,.down
  bit 3,a
  ret z
  ld hl,(lcdCAt)
  ld a,h
  or l
  ret z
  ld hl,(rPC)
.prev:
  push hl
  call lcdNext
  ld de,(lcdCAt)
  or a
  sbc hl,de
  add hl,de
  pop de
  jr c,.prev
  ex de,hl
  jr .set
.down:
  call lcdStart
  call lcdNext
  ld de,(comEnd)
  or a
  sbc hl,de
  ret nc
  add hl,de
  jr .set
.reset:
  ld hl,0
.set:
  ld (lcdCAt),hl
  jp lcdStop

lcdStart:
  ld hl,(lcdCAt)
  ld a,h
  or l
  ret nz
  ld hl,(rPC)
  ret

; Advance a decoded instruction or one unrecognized byte.
lcdNext:
  push hl
  ld ix,decRec
  call TDECODE
  pop hl
  jr nc,.advance
  ld a,1
.advance:
  jp addA

; Show instructions from the stopped PC, fitting each to one row.
lcdCode:
  call lcdClear
  call lcdStart
  ld (lsAt),hl
  ld hl,lcdMem
  ld (lcdRowAt),hl
.next:
  ld hl,(lsAt)
  ld de,(comEnd)
  ex de,hl
  or a
  sbc hl,de
  jr z,.draw
  jr c,.draw
  ld (lsLim),hl
  ld hl,(lcdRowAt)
  ex de,hl
  ld hl,(lsAt)
  ld a,h
  call lcdHex
  ld a,l
  call lcdHex
  ld a,':'
  ld (de),a
  inc de
  push de
  ld hl,(lsAt)
  call bpFind
  pop de
  jr c,.cursor
  ld a,'*'
  jr .mark
.cursor:
  ld hl,(lcdRowAt)
  ld bc,lcdMem
  or a
  sbc hl,bc
  ld a,' '
  jr nz,.mark
  ld a,'>'
.mark:
  ld (de),a
  inc de
  ld (lcdOut),de
  ex de,hl
  ld de,14
  add hl,de
  ld (lcdEnd),hl
  call stCode
  ld hl,0
  ld (lcdOut),hl
  ld hl,(lcdEnd)
  ld (lcdRowAt),hl
  ld de,lcdMem+80
  or a
  sbc hl,de
  jr c,.next
.draw:
  ld hl,lcdMem
  jp lcdDraw

; Called from putc with its normal registers saved.
lcdPut:
  ld hl,(lcdOut)
  ld bc,(lcdEnd)
  or a
  sbc hl,bc
  jr z,.clip
  add hl,bc
  ld (hl),e
  inc hl
  ld (lcdOut),hl
  jp pcRet
.clip:
  dec bc
  ld a,'>'
  ld (bc),a
  jp pcRet

lcdPoll:
  ld hl,lcdKeys
  ld c,6         ; TNKEYS
  call $C008
  ld a,(lcdKeys+4)
  and $20        ; B
  add a,a
  add a,a
  ld d,a
  ld a,(lcdKeys+6)
  and $79        ; M, P, Q, R, S
  or d           ; Add B
  ret nz
  ld a,(lcdKeys)
  and $78        ; arrows on row 0
  jr z,.noArrow
  ld (lcdNav),a
  ld a,2
  ret
.noArrow:
  ld a,(lcdKeys+7)
  and 4          ; W
  ret

; Toggle the selected Code row, or the next instruction
; from another view. Only loaded COM addresses are writable.
lcdBreak:
  ld a,(why)
  or a
  ret nz
  ld a,(lcdView)
  cp 2
  jr z,.code
  cp 4
  jr z,.symbol
  ld hl,(rPC)
  push hl
  ld ix,decRec
  call TDECODE
  pop hl
  ret c
  ld e,a
  ld d,0
  add hl,de
  ret c
  jr .check
.code:
  call lcdStart
  jr .same
.symbol:
  call symRead
  ret c
  bit 4,(hl)     ; Only labels mark instruction addresses.
  ret z
  inc hl
  call ldDE
  ex de,hl
.same:
  ld de,(rPC)
  or a
  sbc hl,de
  ret z          ; The next instruction to execute is already stopped.
  add hl,de
.check:
  call outside
  ret c
  push hl
  ld de,(comEnd)
  or a
  sbc hl,de
  pop hl
  ret nc
  push hl
  call bpFind
  jr c,.add
  pop de
  xor a
  ld (hl),a
  inc hl
  ld (hl),a
  jp lcdStop
.add:
  ld hl,0
  call bpFind
  pop de
  ret c
  ld (hl),e
  inc hl
  ld (hl),d
  jp lcdStop

; Browse global symbols without using the terminal or source stream.
symOpen:
  ld hl,(hdN)
  ld a,h
  or l
  ret z
  ld hl,0
  ld (symIndex),hl
  ld a,4
  ld (lcdView),a
  jp lcdStop

symNav:
  ld a,(lcdNav)
  bit 5,a
  jr nz,.back
  ld hl,(symIndex)
  bit 3,a
  jr nz,.up
  bit 4,a
  ret z
  inc hl
  ld de,(hdN)
  or a
  sbc hl,de
  ret nc
  add hl,de
  jr .set
.up:
  ld a,h
  or l
  ret z
  dec hl
.set:
  ld (symIndex),hl
  jp lcdStop
.back:
  ld a,2
  ld (lcdView),a
  jp lcdStop

; Return HL at the selected symbol's flags, or carry on a read error.
symRead:
  ld e,$FF
  ld c,32
  call bdos
  push af
  ld a,(symUser)
  ld e,a
  ld c,32
  call bdos
  ld hl,(symIndex)
  ld b,4
.shift:
  srl h
  rr l
  djnz .shift
  ld de,(hdGRec)
  add hl,de
  call cRec
  push hl
  push af
  ld de,(pDma)
  ld c,26
  call bdos
  pop bc
  pop hl
  pop af
  push hl
  push bc
  ld e,a
  ld c,32
  call bdos
  pop af
  pop hl
  ret c
  ld a,(symIndex)
  and 15
  add a,a
  add a,a
  add a,a
  add a,5
  jp addA

lcdSym:
  call lcdClear
  call symRead
  jr c,.draw
  push hl
  inc hl
  call ldDE
  ex de,hl
  push hl
  ld de,lcdMem
  ld a,h
  call lcdHex
  ld a,l
  call lcdHex
  pop hl
  call bpFind
  jr c,.name
  ld a,'*'
  ld (lcdMem+5),a
.name:
  pop hl
  ld de,5
  or a
  sbc hl,de
  ld de,lcdMem+7
  ld (lcdOut),de
  ld de,lcdMem+20
  ld (lcdEnd),de
  call nmPrint
  ld hl,0
  ld (lcdOut),hl
  ld hl,symHelp
  ld de,lcdMem+20
  ld bc,40
  ldir
.draw:
  ld hl,lcdMem
  jp lcdDraw

symIndex: DW 0
symHelp:
  DB "Up/Dn browse symbols"
  DB "B toggle  Left back "

; Write one CP/M record at an ordinary stop. Never replace an
; existing snapshot. The keyboard handoff has its own loop.
lcdSave:
  ld a,(why)
  or a
  ret nz
  ld hl,saveName
  ld de,workFcb
  ld bc,12
  ldir
  xor a
  ld (de),a
  ld hl,workFcb+12
  ld de,workFcb+13
  ld bc,23
  ldir
  call fOpen
  jr c,.create
  call savClose
  ld hl,saveHave
  jr .status
.create:
  ld de,workFcb
  ld c,22
  call bdos
  inc a
  jr z,.error
  ld hl,saveBuf
  ld (hl),0
  ld de,saveBuf+1
  ld bc,127
  ldir
  ld hl,rImg
  ld de,saveBuf
  ld bc,RCLEAR
  ldir
  ld de,saveBuf
  ld c,26
  call bdos
  ld de,workFcb
  ld c,21
  call bdos
  push af
  call savClose
  push af
  ld de,(pDma)
  ld c,26
  call bdos
  pop af
  inc a
  pop bc
  jr z,.error
  ld a,b
  or a
  ld hl,saveDone
  jr nz,.error
  ld hl,(parkCall)
  ld a,h
  or l
  jr z,.done
  ld c,48
  call bdos
  or a
  jr nz,.error
.done:
  ld hl,saveDone
  jr .status
.error:
  ld hl,saveFail
.status:
  ld b,3
  ld c,2
  jp $C008       ; TNLCD, status on the last line

savClose:
  ld de,workFcb
  ld c,16
  jp bdos

saveName: DB 0,"TBGSTATEBIN"
saveHave: DB "TBGSTATE.BIN exists "
saveDone: DB "Saved TBGSTATE.BIN  "
saveFail: DB "Snapshot write error"

lcdEmpty: DB 0
lcdKeys: DS 8
