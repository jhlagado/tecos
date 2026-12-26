; The custom marks combine a breakpoint
; dot and a PC bar.

LCDCMD    EQU   $04
LCDDAT    EQU   $84

; Code follows PC until the selection
; moves. Each row has one marker, four
; address digits, a selection gutter,
; thirteen instruction cells and a flag.

codeDraw:
  call lcdClear

lcdCode:
  ld hl,(CdTop)
  ld a,(CdFree)
  inc a
  jr nz,.normal
  call cdHead
  ld (LsAt),hl
  ld a,1
  ld (CdLine),a
  ld b,a
  jr nz,.address
  jr .row

.normal:
  ld (LsAt),hl
  xor a
  ld (CdLine),a  ; The screen row.
  ld b,a         ; Skip the definition.

.row:
  call cdLabel   ; A label's row first,
                 ; with labels.

.address:
  ld a,b
  add a,a
  ld hl,CdRows
  call addA
  ld de,(LsAt)
  ld (hl),e      ; The row's address.
  inc hl
  ld (hl),d
  ld a,(CdLine)
  push de
  call cdAddr    ; Its bounded
                 ; instruction field.
  ex (sp),hl     ; The address.
  ld c,' '
  call cpPc
  jr nz,.bp
  ld c,4         ; PC's bar.

.bp:
  call bpHas
  jr c,.put
  res 5,c        ; No blank:
  inc c
  inc c          ; a breakpoint's dot.

.put:
  pop de
  ld a,c
  ld (de),a
  call cdW       ; DE at the selection
                 ; gutter.
  xor a
  ld (LcdClip),a
  ld c,a         ; Not the selection.
  ld a,(CdSel)
  cp b
  ld a,c
  jr nz,.skip
  ld a,(CdLine)
  ld (CdSelR),a
  ld a,'>'
  ld (de),a
  inc c          ; The selection.
  ld a,(CdHoff)

.skip:
  ld (LcdSkip),a
  push bc
  call cdMixed   ; code or data
  call lcdDone
  pop bc
  dec c
  jr nz,.next
  ld a,(LcdClip)
  ld (CdClip),a  ; Whether Right can
                 ; show more.

.next:
  inc b
  ld hl,CdLine
  inc (hl)
  ld a,(hl)
  cp 4
  jr nz,.row
  ld a,b
  ld (CdCnt),a   ; The instructions
                 ; shown.
  dec a
  ld hl,CdSel
  cp (hl)
  jr nc,.follow
  ld (hl),a      ; Past the last one
                 ; shown.

.again:
  jp codeDraw

; Following PC: select it, or start at
; it.

.follow:
  ld a,(CdFree)
  or a
  jr nz,codeShow
  ld hl,CdRows
  ld b,a

.find:
  call ldDE
  push hl
  ld hl,(RegPC)
  call cpHD
  pop hl
  jr z,.pc
  inc b
  ld a,(CdCnt)
  cp b
  jr nz,.find
  call cdAtPc
  jr .again

.pc:
  ld a,(CdSel)
  cp b
  ld a,b
  ld (CdSel),a
  jr nz,.again

; Once Code is drawn, the first 64 bytes
; of its row buffer are free until the
; next lcdClear. Keep the program's
; eight glyphs there.

codeShow:
  call lcdFlags
  ret c
  ld d,$40
  call cgAddr
  in a,(LCDDAT)  ; Prime the LCD's data
                 ; register.
  ld d,0         ; Address of the
                 ; discarded read.
  ld b,64

.save:
  call cgWait
  ret c

.addr:
  in a,(LCDCMD)
  and 63
  cp d           ; AC may change just
                 ; after busy clears.
  jr nz,.read
  dec e
  jr nz,.addr
  ret

.read:
  ld d,a
  ld hl,LcdMem
  call addA
  in a,(LCDDAT)  ; One full turn, in
                 ; either entry
                 ; direction.
  ld (hl),a
  djnz .save
  ld hl,CgOwned
  inc (hl)
  ld d,$50       ; Install slots 2, 4
                 ; and 6.
  ld hl,CgRows

.glyph:
  ld bc,8*256+LCDDAT

.row:
  call cgAddr
  inc d
  outi
  jr nz,.row
  ld a,d
  add a,8
  ld d,a
  jp p,.glyph
  jr cgDone

cgFree:
  ld hl,CgOwned
  ld a,(hl)
  or a
  ret z
  dec (hl)
  ld hl,LcdMem
  ld d,$40
  ld bc,64*256+LCDDAT

cgWrite:
  call cgAddr
  inc d
  outi
  jr nz,cgWrite

cgDone:
  ld d,$80       ; Return to display
                 ; RAM.

; Select the address and wait for the
; controller to finish.

cgAddr:
  call cgWait
  ld a,d
  out (LCDCMD),a

cgWait:
  ld e,0

.wait:
  in a,(LCDCMD)
  rlca
  ret nc
  dec e
  jr nz,.wait
  ret

; Breakpoint, current PC, and their
; overlay.

CgRows:   DB    0,0,24,28,24,0,0,0
  DB 16,24,20,18,20,24,16,0
  DB 16,24,28,30,28,24,16,0

; Code's text field, columns 6 to 18, or
; 2 to 18 with the addresses hidden.
; Names and Find keep lcdAddr.

cdAddr:
  call lcdAddr
  ld a,(EditView)
  rra            ; Addresses shown?
  ret nc
  push hl
  inc hl
  inc hl
  ld (LcdOut),hl
  pop hl
  ret

; DE at the marker and HL the address:
; the address unless it is hidden, and
; DE at the gutter.

cdW:
  ld a,(EditView)
  rra
  jp nc,incW
  inc de
  ret

; F2 shows or hides Code's addresses and
; F3 switches hex and decimal. The
; Editor shares both in EditView.

cdAddrs:
  ld c,1
  jr cdBits

cdBase:
  ld c,2

cdBits:
  ld a,(LcdView)
  or a
  ret nz         ; Code only.
  ld hl,EditView
  ld a,(hl)
  xor c
  ld (hl),a
  dec c
  jr z,cdDraw    ; F2 says nothing.
  and 2
  jr z,.hex
  call say
  ISTR "Decimal"
  jr cdSay

.hex:
  call say
  ISTR "Hex"

cdSay:
  call msgPos

cdDraw:
  jp lcdStop

; Code from PC, following it: after a
; step leaves the rows shown, and P.

cdAtPc:
  ld hl,(RegPC)
  call cdSet

; Code follows PC again: after every
; step and run, and P.

cdFollow:
  ld a,(CdFree)
  inc a
  jr z,cdAtPc
  xor a
  jp freeSet

; Start Code's screen at HL with the
; selection on its first row, browsing:
; PC is left alone.
; In HL.

cdSet:
  ld (CdTop),hl
  ld hl,$0100    ; Free, and the first
                 ; row
  ld (CdSel),hl  ; selected: CdSel, then
                 ; CdFree.
  ret

; Up and Down move the selection, then
; the screen. Left and Right move the
; selected row's text by four columns,
; to show the part cut off.

lcdCNav:
  call cdPan
  call cdDefNav
  ld hl,CdSel
  cp K_DOWN
  jr z,.down
  ld a,(hl)      ; Up.
  or a
  jr z,.back
  dec (hl)
  jr .free

.down:
  ld a,(CdCnt)
  dec a
  cp (hl)
  jr z,.scroll
  inc (hl)

.free:
  ld (CdFree),a  ; Not zero either way:
                 ; browsing.

.show:
  jp lcdStop

.scroll:
  ld hl,(CdRows+2)
  call cdSet
  ld a,3
  ld (CdSel),a   ; The selection stays
                 ; on the last row.
  jr .show

.back:
  ld hl,(CdTop)
  call cdPrev
  call cdSet
  jr .show

; Left and Right move the text by four
; columns, to show the part cut off, and
; return from the caller; other keys
; return.
; In A.

cdPan:
  ld hl,CdHoff
  cp K_RIGHT     ; viewGo gave the key.
  jr z,.right
  cp K_LEFT
  ret nz
  pop de
  ld a,(hl)
  or a
  ret z          ; Already at its start.
  sub 4
  jr .side

.right:
  pop de
CdClip    EQU   $+1
  ld a,0         ; The selected row's
                 ; text went past column
                 ; 19.
  or a
  ret z          ; Nothing past column
                 ; 19.
  ld a,(hl)
  add a,4

.side:

setStop:
  ld (hl),a
  jp lcdStop

; The instruction before HL: exact when
; decoding from PC, at most 255 bytes
; back, reaches HL; else the first of
; the sixteen bytes before HL that
; decodes on to HL; else HL-1.
; In HL. Out HL.

cdPrev:
  ld (CdWant),hl
  ld de,(RegPC)
  or a
  sbc hl,de      ; HL - PC
  jr c,.sync
  jr z,.sync
  ld a,h
  or a
  jr nz,.sync    ; More than 255 bytes.
  ex de,hl
  call cdWalk
  ret nc

.sync:
  ld b,16

.try:
  ld hl,(CdWant)
  ld e,b
  ld d,0
  or a
  sbc hl,de
  jr c,.next     ; Below zero.
  push bc
  call cdWalk
  pop bc
  ret nc

.next:
  djnz .try
  ld hl,(CdWant)
  dec hl
  ret

; Decode on from HL. No carry, and HL
; the instruction, when one ends at
; CdWant; carry when one runs past it.

cdWalk:
  ld (CdP),hl
  call lcdNext
  ld de,(CdWant)
  or a
  sbc hl,de
  jr c,.on
  ld hl,(CdP)
  ret z          ; It ends there.
  scf            ; Past it.
  ret

.on:
  add hl,de
  jr cdWalk

; past the instruction at HL, or past
; one byte that is none.
; In HL. Out HL, HL.

lcdNext:
  push hl
  call tDecode
  pop hl
  jr nc,.len
  ld a,1

.len:
  jp addA

; Code marks the selected instruction.

markCode:
  ld hl,(CdSel)  ; H is CdFree
  inc h
  ld a,l
  ld hl,(CdTop)  ; line for a definition
  scf
  ret z
  ld hl,CdRows

; Word A of the table at HL, with no
; carry.
; In A, HL. Out HL.

wordAt:
  add a,a
  call addA
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  or a
  ret

; Enter follows a control transfer in
; Code. For LD it opens Memory at an
; absolute address or a labelled
; immediate word.

cdEnter:
  ld a,(KeyNow+1)
  rra            ; Shift+Enter: the
  jp c,liveNext  ; Editor at the line.
  call markCode
  ret c
  call cdType
  jp c,memPush
  call tDecode
  ret c
  call decTo
  jr c,cdPush

; Only LD has an address or a word that
; is no target.

  ld a,(DecKind)
  cp K_ADRD      ; Destination (nn).
  jr z,.mem
  cp K_ADR       ; Source (nn).
  jr z,.mem
  cp K_NN        ; Source immediate
                 ; word.
  ret nz
  push hl
  call sLookup
  pop hl
  ret c

.mem:
  jp memPush

; Follow an address in Memory or Text.
; Other views open Code.

goFound:
  call hsPush
  xor a
  ld (CdHoff),a
  ld a,(LcdView)
  cp V_MEM
  jr c,cdOpen
  jp memSet

; Code at HL, with the view left kept
; for Esc.

cdPush:
  call hsPush

cdOpen:
  call cdSet
  ld a,V_CODE
  jp viewSet

; Show the prompt at HL and read an
; address of up to four hex digits. Esc
; gives carry.
; In HL. Out HL, carry.

hexAsk:
  call textAsk
  ret c

; Convert the nonempty hex input into
; HL.

hexValue:
  ld de,AskBuf
  ld a,(AskN)
  ld b,a
  ld hl,0

.digit:

; Reject overflow before shifting.

  ld a,$0F
  cp h
  ret c
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl
  ld a,(de)
  inc de
  call hexDigit
  ret c
  or l
  ld l,a
  djnz .digit

; OR L cleared carry.

  ret

; Collect AskN characters in AskBuf. A
; word accepts four hex digits in place.
; Find allows an eight letter name. Esc
; cancels either field.
; Out carry.

textAsk:
  xor a
  ld (AskN),a

.show:
  ld a,(WordType)
  or a
  jr z,.prompt
  call lcdStop
  call keyInput
  jr .normal

.prompt:
  ld hl,FindTxt
  call istr
  ld hl,AskBuf
  ld a,(AskN)
  inc a
  ld b,a
  jr .next

.typed:
  ld a,(hl)
  inc hl
  call putc

.next:
  djnz .typed
  ld a,'_'
  call putc
  call lcdMsg
  call filter
  ret c

.normal:
  cp K_ESC
  scf
  ret z
  ld hl,AskN
  cp K_ENTER
  jr nz,.bs
  ld a,(hl)
  or a
  ret nz         ; Something typed.
  ld a,(WordType)
  or a
  jr z,.show
  scf            ; Leave the word as it
                 ; was.
  ret

.bs:
  cp K_BS
  jr nz,.char
  ld a,(hl)
  or a
  jr z,.show
  dec (hl)
  jr .show

.char:
  call keyChr
  jr c,.show
  ld c,a
  ld b,8
  ld a,(WordType)
  or a
  jr z,.room
  ld b,4
  ld a,c
  cp 'G'
  jr nc,.show    ; Not hex.

.room:
  ld a,(hl)
  cp b
  jr z,.show     ; Full.
  inc (hl)
  ld hl,AskBuf
  call addA
  ld (hl),c
  jr .show

; The letter or digit of key A, or carry
; when it is neither.
; In A. Out A, carry.

keyChr:
  cp K_0
  ret c
  cp K_0+10
  jr nc,.alpha
  add a,'0'-K_0
  ret

.alpha:
  sub K_A
  ret c
  cp 26
  ccf
  ret c
  add a,'A'
  ret

; The hex digit of key A, or carry when
; it is none.
; In A. Out A, carry.

keyHex:
  call keyChr
  ret c

hexDigit:
  cp 'G'
  ccf
  ret c          ; Past F.
  sub '0'
  cp 10
  ccf
  ret nc
  sub 'A'-'0'-10
  ret

; Esc's history: up to HDEPTH views and
; their positions, each from before A,
; G, P, opening a label or a register
; key in Memory opened another. HSIZE
; bytes from LcdView each, the newest
; last.

; Keep the view and its position for
; Esc, dropping the oldest when HDEPTH
; are kept.
; Keeps HL.

hsPush:
  push hl
  ld hl,LcdView+HSIZE*HDEPTH-1
  ld de,LcdView+HSIZE*(HDEPTH+1)-1
  ld bc,HSIZE*HDEPTH
  lddr           ; Each a place older:
                 ; the oldest goes.
  ld hl,HsN
  ld a,(hl)
  cp HDEPTH
  jr nc,.full
  inc (hl)

.full:
  pop hl
  ret

; Esc returns to the newest view kept,
; and with none does nothing: Q quits. A
; prompt, help and the quit question
; take Esc themselves.

lcdEsc:
  ld hl,HsN
  ld a,(hl)
  or a
  ret z
  dec (hl)
  ld hl,HsBuf
  ld de,LcdView
  ld bc,HSIZE*HDEPTH
  ldir           ; Each a place newer.
  ld a,(LcdView)
  jp viewSet

; Fn+7: Step Over. A call runs to the
; instruction after it, and stops there
; only when SP is back at the caller's,
; so a deeper invocation of a recursive
; routine reaching the same address runs
; on. Any other instruction is one step.

lcdOver:
  call cdFollow
  ld hl,(RegSP)
  ld (OvSP),hl
  xor a
  call step1
  jr c,showIt
OverAt    EQU   $+1
  ld hl,0        ; The call's return, or
                 ; 0: not a call.
  ld a,h
  or l
  jr z,showIt    ; Not a call.
  ld (OvX),hl

.check:
  ld hl,(RegSP)
  ld de,(OvSP)
  call cpHD
  jr nc,showIt   ; The caller's frame.
  call offTo     ; Deeper: one step off,
                 ; and on to it again.
  jr nc,.check

; The stop's display, within a short
; jump of the stepping keys.

showIt:
  jp showStop

; Fn+5 with Code's selection off PC: run
; to HL, with a stop there that is no
; breakpoint. A breakpoint on the way or
; an exit stops it first.
; In HL.

lcdHere:
  call inCom
  jp c,lcdStop
  ld (OvX),hl
  call cdFollow
  call offTo
  jp coTest

; Fn+6: Step Out. Step over calls until
; a return lifts SP above where it was,
; so a breakpoint partway through a
; routine, a recursive call and pushes
; and pops before the return all work.
; The program keeps the LCD while it
; steps, so the count shows only at the
; end; a key held stops it.

lcdFin:
  ld hl,0
  ld (TrN),hl
  ld hl,(RegSP)
  ld (OvSP),hl   ; The frame it starts
                 ; in.
  call cdFollow

.step:
  xor a          ; Over calls, at full
                 ; speed.
  call step1
  jr c,showIt    ; A step's own stop
                 ; says why.
  ld hl,(TrN)
  inc hl
  ld (TrN),hl
  ld a,(DecFlow)    ; The step's
                    ; instruction.
  sub 9          ; RET, RET cc, RETI and
                 ; RETN:
  cp 3
  jr nc,.on
  ld hl,(OvSP)   ; out when SP is above
  ld de,(RegSP)  ; the start.
  call cpHD
  jr c,.done

.on:
  ld a,(TrN)
  and 15
  jr nz,.step
  call keyScan   ; Every 16 steps,
  jr z,.step     ; a key ends it; keep
                 ; the guest's LCD until
                 ; then.

.done:
  call say
  ISTR "Steps "
  ld hl,(TrN)
  call hex4
  jr showIt
