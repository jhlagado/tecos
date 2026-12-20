BuildErr  EQU   EdSpaceX+21
edMain:
  xor a
  ld (BuildErr),a
  ld hl,(6)
  ld (Clip),hl
  ld sp,BzStkTop
  ld hl,TextBase
  ld (TextEnd),hl
  ld (hl),26
  ld (Cursor),hl
  ld a,($5D)
  cp 32
  jp z,edShow
  ld hl,$5C
  ld de,FileFCB
  ld bc,12
  ldir
  ld a,(FileFCB+9)
  cp 32
  jr nz,bootLoad
  ld hl,BasType
  ld de,FileFCB+9
  ld bc,3
  ldir
bootLoad:
  call edLoad

; The tail remains at 0080h. A return
; has /, cursor, CRC, physical row and
; the diagnostic. Each word is A..P.

  ld hl,$80
  ld c,(hl)
  ld b,0
  inc hl
  ld a,'/'
  cpir
  jp nz,edShow
  ld a,c
  cp 14
  jp c,edShow
  push hl
  add hl,bc
  ld (hl),'$'
  pop de
  call bcRead
  ld bc,TextBase
  add hl,bc
  jp c,edShow
  push hl
  ex de,hl
  push hl
  call bcHash
  pop de
  push hl
  call bcRead
  pop bc
  or a
  sbc hl,bc
  jr nz,bcStale
  call bcRead
  ex de,hl
  pop bc
  push hl        ; message
  ld a,(hl)      ; result category
  sub '0'
  cp 8
  jp nc,edShow
  ld (BuildErr),a
  inc hl
  ex (sp),hl     ; diagnostic text
  ld a,d
  or e
  jr nz,bcRow
  ld hl,(TextEnd)
  or a
  sbc hl,bc
  jr c,bcStale
  ld h,b
  ld l,c
  jr bcAt
bcRow:
  ld hl,TextBase
bcSeek:
  dec de
  ld a,d
  or e
  jr z,bcFound
  call edEnd
  cp 26
  jr z,bcStale
  inc hl
  jr bcSeek
bcFound:
  call edReadNo
bcAt:
  ld (Cursor),hl
  pop de
  jp edError
bcStale:
  ld a,7
  ld (BuildErr),a
  ld de,StaleMsg
  jp edError
StaleMsg: DB    "Source changed$"

bcRead:
  ld hl,0
  ld b,4
bcDigit:
  ld a,(de)
  inc de
  sub 'A'
  cp 16
  jp nc,edShow
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl
  or l
  ld l,a
  djnz bcDigit
  ret
