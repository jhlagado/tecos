; First records follow the view order,
; then one context per view. Code
; lends its slot to End and Names
; lends its slot to Find.
; Each holds two links, a format tag
; and four rows. FF ends the chain.

lcdHelp:
  call whyA
  ld a,NVIEW     ; Program ended
  jr nz,.open
  ld a,(LcdView)

.open:
  call guide
  jp nc,lcdStop
  call say
  ISTR "No help file"
  jp lcdStop

; Keep the field and selection intact.
; Find displays its prompt over row 4.

fldHelp:
  ld hl,(WordType)
  ld a,h         ; MmEdit
  or l
  jr nz,.edit
  ld a,NVIEW+V_SYMS
  call guide
  ld a,20
  ld (MsgN),a
  jp lcdShow

.edit:
  ld a,(LcdView)
  add a,NVIEW    ; entry by view
  call guide
  jp lcdShow

HlpName:  DB    1,"LIVE    "

; A gives the first record. Carry on
; missing or incompatible help.

guide:
  push af
  call userIn
  ld a,'H'
  ld hl,'P'*256+'L'
  ld de,HlpName
  call nameOf
  call fOpenOnA  ; Starter first
  jr nc,.opened
  xor a
  ld (WorkFcb),a
  call fOpen

.opened:
  pop de         ; D first record
  jp c,fileEnd
  push de

; Borrow the reference record. Find
; keeps its miss masks in SvcArena.

  xor a
  ld (rowCount),a
  ld de,NBuf
  call dmaAt
  pop de
  ld a,d

.read:
  ld (WorkFcb+33),a
  ld c,33
  call fCall
  or a
  jr nz,.bad
  ld hl,NBuf+2
  ld a,(hl)
  cp $A5
  jr nz,.bad
  inc hl
  call lcdDraw

.key:
  call keyNext
  cp K_ESC
  jr z,.done
  cp K_1
  jr nz,.turn
  ld a,c
  cp KM_FN
  jr z,.done
  jr .key

.turn:
  sub K_LEFT
  cp 2
  jr nc,.key
  ld hl,NBuf
  call addA
  ld a,(hl)
  cp $FF
  jr z,.key
  jr .read

.bad:
  scf

.done:
  push af
  call savClose
  pop af
  jp fileEnd
