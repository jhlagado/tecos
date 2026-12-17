; TCEDIT.OVL, the stub of Tec
; Commander's editor overlay. TC loads
; it at its WsEnd: the build assembles
; this ORG at that address. It shows
; the mode, the text's length and
; capacity in hex and the text's start.
; Enter returns, Escape cancels and X
; adds an X in edit mode. ! and # give
; a bad status and a bad length, to
; test TC's checks.

%INCLUDE "../../src/abi.inc"
%INCLUDE "tcovl.inc"

BDOS      EQU   $0005
CR        EQU   13
ESC       EQU   27
SPACE     EQU   32

  ORG $0100

Base:     DB    "TCE",OVVER
  DW 0           ; identity: the build
  DW Base        ; origin
  DW Size        ; length
  DW 0           ; checksum: the build

; A mode, HL text, BC length, DE
; capacity.

entry:
  ld (Mode),a
  ld (Text),hl
  ld (Len),bc
  ld (Len0),bc   ; for a cancel
  ld (Cap),de
  xor a
  ld (State),a   ; OSSAME

; Row 0 the mode, length and capacity,
; row 1 the text, row 2 the keys and
; row 3 blank.

show:
  call blank
  ld a,(Mode)
  add a,a
  add a,a        ; four bytes a word
  ld e,a
  ld d,0
  ld hl,Words
  add hl,de
  ld de,Row
  ld bc,4
  ldir           ; View or Edit
  ex de,hl
  inc hl
  ld de,(Len)
  call hex4
  ld (hl),'/'
  inc hl
  ld de,(Cap)
  call hex4
  ld hl,Row
  ld b,0
  call line      ; row 0
  call blank
  ld hl,(Len)
  ld de,20
  or a
  sbc hl,de
  add hl,de
  jr c,.part     ; under twenty
  ex de,hl       ; twenty at most

.part:
  ld a,h
  or l
  jr z,.text     ; empty
  ld b,h
  ld c,l
  ld hl,(Text)
  ld de,Row
  ldir

.text:
  ld hl,Row
  ld b,1
  call line
  ld hl,Keys
  inc b
  call line
  call blank
  ld hl,Row
  ld b,3
  call line

; Wait for a key. Others are ignored.
; Escape alone cancels. A sequence,
; such as an arrow, is read and
; ignored.

key:
  call conIn
  cp CR
  jr z,ok        ; Enter
  cp '!'
  jr z,badSt
  cp '#'
  jr z,badLen
  cp ESC
  jr nz,addX
  call more
  jr c,cancel    ; Escape alone

.drain:
  call more
  jr nc,.drain
  jr key

cancel:
  ld bc,(Len0)
  ld a,OSCANC
  ret

ok:
  ld bc,(Len)
  ld a,(State)
  ret

badSt:
  ld bc,(Len)
  ld a,OSEDIT+1
  ret

badLen:
  ld bc,(Cap)
  inc bc
  ld a,OSEDIT
  ret

; X adds an X in edit mode while the
; text has room.

addX:
  and $DF        ; upper case
  cp 'X'
  jr nz,key
  ld a,(Mode)
  or a
  jr z,key       ; view: no changes
  ld hl,(Len)
  ld de,(Cap)
  or a
  sbc hl,de
  jr nc,key      ; full
  add hl,de
  ld de,(Text)
  add hl,de      ; the text's end
  ld (hl),'X'
  ld hl,(Len)
  inc hl
  ld (Len),hl    ; one longer
  ld a,OSEDIT
  ld (State),a   ; now changed
  jp show

; Twenty spaces in Row.

blank:
  ld hl,Row
  ld b,20

.sp:
  ld (hl),SPACE
  inc hl
  djnz .sp
  ret

; DE in hex at HL, HL moved on.

hex4:
  ld a,d
  call hex2
  ld a,e

hex2:
  push af
  rrca
  rrca
  rrca
  rrca
  call hex1
  pop af

hex1:
  and 15
  add a,'0'
  cp '9'+1
  jr c,.put
  add a,7

.put:
  ld (hl),a
  inc hl
  ret

; Twenty bytes at HL to LCD row B. HL
; moves on twenty.

line:
  push bc
  ld c,TN_LCD
  call TEC_SVC
  pop bc
  ret

; Wait for a console byte.

conIn:
  ld e,$FF
  ld c,6
  call BDOS
  or a
  jr z,conIn
  ret

; The next byte of a sequence. Carry
; when none comes within 256 polls.

more:
  ld b,0

.poll:
  push bc
  ld e,$FF
  ld c,6
  call BDOS
  pop bc
  or a
  ret nz
  djnz .poll
  scf
  ret

Words:    DB    "ViewEdit"
Keys:     DB    "Enter Esc X ! or #  "
Mode:     DB    0
State:    DB    0
Text:     DW    0
Len:      DW    0
Len0:     DW    0
Cap:      DW    0
Row:      DS    20
End:
Size      EQU   End-Base
