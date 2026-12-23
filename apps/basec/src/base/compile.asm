; Ctrl-B uses the same transactional
; save as Ctrl-S. Only chain names the
; editor can parse back as one BAS file.

bcLaunch:
  ld hl,BcTool
  ld de,FileFCB+1
  ld bc,11
  ldir
  ld a,($50)
  ld (FileFCB),a
  call ioFind
  ld de,BcMiss
  jp z,edError
  ld hl,DocName
  ld a,(DocName+1)
  cp 'n'         ; mixed-case Untitled
  jr nz,bcNamed
  ld de,SaveMsg
  call edName
  jr bcType
bcNamed:
  ld a,'$'
  ld bc,15
  cpir
  ld a,14
  sub c
  ld b,a
  ld hl,DocName
  call ioName
bcType:
  ld hl,FileFCB+9
  ld de,BasType
  ld b,3
bcCheck:
  ld a,(de)
  cp (hl)
  jp nz,bcBad
  inc hl
  inc de
  djnz bcCheck
  call saveDoc

; Prefix the tool's drive if the CCP
; supplied one. DMA is back at 0080h.

  ld de,$80
  ld a,($50)
  or a
  jr z,bcCmd
  add a,'A'-1
  ld (de),a
  inc de
  ld a,':'
  ld (de),a
  inc de
bcCmd:
  ld hl,Builder
bcName:
  ld a,(hl)
  cp '$'
  jr z,bcTail
  ld (de),a
  inc hl
  inc de
  jr bcName
bcTail:
  ld a,32
  ld (de),a
  inc de
  ld a,'/'
  ld (de),a
  inc de
  ld hl,(Cursor)
  ld bc,TextBase
  or a
  sbc hl,bc
  call bcWord
  push de
  call bcHash
  pop de
  call bcWord
  xor a
  ld (de),a
  ld c,47
  call 5
  jp ioError

; Encode a word as four letters A..P.
; HL is the value, DE the destination.

bcWord:
  ld b,4
bcNib:
  xor a
  ld c,4
bcBit:
  add hl,hl
  rla
  dec c
  jr nz,bcBit
  add a,'A'
  ld (de),a
  inc de
  djnz bcNib
  ret

; Match the compiler's CRC over the
; CRLF file including the first ^Z.

bcHash:
  ld de,TextBase
  ld hl,$FFFF
bcNext:
  ld a,(de)
  call bcByte
  ld a,(de)
  inc de
  cp 26
  ret z
  cp 13
  jr nz,bcNext
  ld a,10
  call bcByte
  jr bcNext
bcByte:
  xor h
  ld h,a
  ld b,8
bcLoop:
  add hl,hl
  jr nc,bcShift
  ld a,h
  xor $10
  ld h,a
  ld a,l
  xor $21
  ld l,a
bcShift:
  djnz bcLoop
  ret

bcBad:
  ld de,BcBas
  jp edError
BcTool:   DB    "BASEC   COM"
BcMiss:   DB    "No BASEC.COM$"
BcBas:    DB    "Save as .BAS$"
