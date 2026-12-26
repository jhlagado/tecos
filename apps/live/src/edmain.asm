; The session is below the slot, which
; holds the image and its work.

TARGET    EQU   $0100
SESSION   EQU   $-38*256
EDITEND   EQU   SESSION-256
Panel     EQU   SESSION+7
LiveTag   EQU   SESSION+55
StopTag   EQU   SESSION+459
TN_LSAV   EQU   27
TN_LWAIT  EQU   23
LCDCMD    EQU   $04
StopEnd   EQU   SESSION+512

; The Editor's five bytes follow the
; guest snapshot: the mode and two line
; numbers, kept while the Debugger is
; in.

VwSource  EQU   SESSION+453
VwSaved   EQU   VwSource+1
Pick      EQU   VwSaved+4

Hdr:      DB    'D',0,0,1
          DW    0,0,XTRA,0
          DB    0,0,0
          DW    0
          DB    "LIVEED  "

Record:   DW    0
          DB    "LIVFILE ",3
          DW    entry

init:
  ld hl,Record

remove:
  xor a          ; no hooks
  ret

; The current row's record starts here
; and lies over the head of entry.

ixWrite:  DS    192

entry:
  push ix        ; session from LIVE
  pop hl
  ld de,SESSION
  or a
  sbc hl,de
  jp nz,.bad
  ld hl,(SESSION)
  inc d          ; protected limit
  inc d          ; two pages higher
  sbc hl,de
  jp nz,.bad
  ld (CcpSp),sp
  ld sp,StackTop

; Only the Debugger can mark a checked
; image ready. Consume the mark once and
; retain any suspended guest.

  ld hl,StopTag  ; disk result overlaps
                 ; loan
  ld de,SESSION+136
  ld bc,20
  ldir
  ld hl,LiveTag
  bit 7,(hl)
  jr z,.fail
  res 7,(hl)

; LIVE writes its copy of the vectors as
; a child goes. Keep the adjacent stop
; tag and FCB in spare session space
; while the 81-byte LCD loan covers
; them.

  ld de,StopTag
  ld bc,37
  ldir
  call .panel    ; B=0 after LDIR
  jr c,.lost
  call toLoadNo

.load:
  call pjLoad
  jr nc,.view
  xor a
  ld (CkVals),a  ; invalidate on retry
  call ioAsk
  jr .load

.view:
  call vwRun
endEdit   EQU   $
  push af
  ld b,1         ; return guest panel
  call .panel
  pop de
  ld a,d
  jr nc,.restore

.lost:
  xor a

.restore:
  ld hl,StopTag
  ld de,LiveTag
  ld bc,37
  ldir           ; keep result in A
  ld hl,Pick
  ld e,(hl)      ; incoming handoff
  ld (hl),a
  cp 'T'         ; F2 keeps selection
  jr nz,.back
  dec e
  jr nz,.normal
  ld a,(RcOk)
  sub 2          ; 2 is no edit, t. 3 is
  jr c,.normal   ; one smFast wrote, u.
  add a,'t'
  ld (hl),a      ; no project save

.normal:

; Successful save includes patches.
; Any retained stop can now resume.

  ld a,(LiveTag)
  or a
  jr z,.send
  ld a,'R'

.send:
  ld (LiveTag),a
  ld hl,VwTop
  ld de,VwSaved
  ld bc,4
  ldir
  ld hl,(PjLen)
  inc h          ; end above 0100h
  ld (SESSION+100),hl
  ld a,'N'       ; next service

.back:
  di
  push af
  call ptReset
  pop af
  jp finish
  DB $F9,$C9     ; never reached

.fail:
  xor a
  jr .back

.bad:
  xor a          ; no next tool
  ret

.panel:
  ld hl,Panel
  ld c,TN_LSAV
  jp TEC_SVC

smSame:   DB    0
smAt:     DW    0
smLen:    DB    0

; The X02 record and byte that rowMark
; changed: 80h plus the place, or 0.

smRow:    DW    0
smTag:    DB    0

; 1 while the labels are bound but the
; fields are not.

insN:     DB    0

; Read the shared tables, C 20, or write
; them, C 21. The copy is X15 or X35 of
; the active set. Carry if it fails.

coIo:
  push bc
  ld e,$FF       ; return disk errors
  ld c,45
  call BDOS
  ld hl,SESSION+119
  ld de,TmpFcb
  call mkFcb
  ld hl,TmpFcb+10
  inc (hl)       ; X01 to X15
  inc hl
  ld (hl),'5'
  call fOpen
  pop bc
  jr nz,.open
  bit 0,c
  jr z,.bad      ; none to read
  push bc
  ld c,F_MAKE
  call fKeep
  pop bc
  jr z,.bad

.open:
  ld hl,Vals
  ld b,32

.next:
  push bc
  push hl
  ex de,hl
  ld c,F_DMA
  call BDOS
  pop hl
  ld de,128
  add hl,de
  pop bc
  push bc
  push hl
  ld de,TmpFcb
  call BDOS
  pop hl
  pop bc
  or a
  jr nz,.bad
  djnz .next
  ld de,TmpFcb
  ld c,F_CLOSE
  call fKeep
  jr nz,.out     ; carry is clear

.bad:
  scf

.out:
  push af
  call ptReset
  pop af
  ret

; The CRC of the tables in HL.

coSum:
  ld de,Vals
  ld hl,0
  ld a,16

.part:
  push af
  ld c,255
  call crcBytes
  pop af
  dec a
  jr nz,.part
  ret

; Write the copy after a walk or a save.
; The state is 0 until the tables in
; memory are vouched for by their CRC.
; It tells a copy that failed. NC
; always.

coKeep:
  ld a,(RcOk)
  or a
  ret z
  ld a,(IxCount)
  dec a
  ret z          ; the tables came whole

coSave:
  xor a
  ld (IxCount),a
  ld c,21
  call coIo
  jr nc,coGood
  or a           ; leave the copy
                 ; invalid
  ret

coGood:
  call coSum
  ld (IxCount+1),hl
  ld a,1
  ld (IxCount),a
  or a
  ret

TgtName:  DW    SESSION+92
DecMsg:   DB    "Decimal",0
HexMsg:   DB    "Hex",0
CopyMsg:  DB    "Copied",0

EditPair: DB    "LIVE    "

EditMsg:  DB    "EDIT  Esc to exit",0
HelpMsg:  DB    "No help file",0

; Only Y ends the stop. Carry and
; zero in A cancel before mutation.

endAsk:
  xor a
  ld (smSame),a
  ld a,(StopTag)
  or a
  ret z
  ld hl,EndMsg
  ld bc,$0302    ; TN_LCD, row 3
  call askRow
  ret c
  xor a
  ld (StopTag),a
  ret

; Discard can fail during reload.
; Keep the stop until fresh succeeds.

askRow:
  push hl
  push bc
  call TEC_SVC

.key:
  call keyNext

; The LCD buffer holds pending bytes.
; Show just the question row. A key
; in help never answers the question.

  bit 2,c
  jr z,.answer
  cp K_5-4
  jr nz,.key
  pop bc
  push bc
  ld a,b         ; row 2 discard, 3 stop
  add a,EdMark+10
  call helpRead
  pop bc
  push bc
  jr nz,.key     ; keep resident text
  call TEC_SVC
  call keyNext
  pop bc
  pop hl
  jr askRow

.answer:
  pop bc
  pop hl
  cp K_Y
  ret z
  cp K_N
  jr z,.no
  cp K_ESC
  jr nz,askRow

.no:
  xor a
  scf
  ret

EndMsg:   DB    "End run? Y/N        "
DropMsg:  DB    "Lose all edits? Y/N "

; Console output and line input through
; the BDOS. Each keeps BC, DE and HL
; unless it says otherwise.

BDOS      EQU   $0005

; Put the character in A: into an LCD
; row while LcdOut is set (lcd.asm),
; else the console. Keeps all.

putc:
  push hl
  jp lcdPut      ; nothing else writes
                 ; to open LCD buffers

; Print the text at HL, ended by a zero.
; HL is left after the zero.

puts:
  ld a,(hl)
  inc hl
  or a
  ret z
  call putc
  jr puts

; Put HL as four hex digits.

putHex4:
  ld a,h
  call putHex2
  ld a,l

; Put A as two hex digits.

putHex2:
  push af
  rrca
  rrca
  rrca
  rrca
  call .digit
  pop af

.digit:
  and 15
  cp 10          ; 0-9 to '0'-'9', and
  sbc a,$69      ; 10-15 to 'A'-'F', by
  daa            ; the decimal adjust.
  jr putc

; Print HL in decimal, no leading zeros.

putDec:
  push bc
  push de
  push hl
  ld b,0         ; Digits printed.
  ld de,10000
  call .one
  ld de,1000
  call .one
  ld de,100
  call .one
  ld de,10
  call .one
  ld a,l
  add a,'0'
  call putc
  pop hl
  pop de
  pop bc
  ret

.one:
  ld a,'0'-1

.sub:
  inc a
  or a
  sbc hl,de
  jr nc,.sub
  add hl,de
  cp '0'
  jr nz,.show
  inc b
  dec b
  ret z          ; A leading zero.

.show:
  inc b
  jr putc
