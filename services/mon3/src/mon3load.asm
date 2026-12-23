; HL points to an uppercase, NUL-terminated filename and optional address.
; DE is the caller's DMA address to restore, BC is its load ceiling.
; Return HL = lowest loaded address (entry), DE = exclusive end, NC.
load:
  push hl
  ld hl,$0100
  ld (Floor),hl
  pop hl
  jr loadFile

; Version 2 takes the caller's inclusive load floor in IY.
loadBand:
  ld (Floor),iy

loadFile:
  ld (SaveDMA),de
  push hl
  ld hl,($0006)  ; never load into resident memory
  or a
  sbc hl,bc
  jr nc,.ceiling
  add hl,bc
  ld b,h
  ld c,l
.ceiling:
  ld (Limit),bc
  pop hl
  call fcbParse  ; the name
  jp c,loadFail       ; no name
  ld de,HexType
  call typeIs    ; Z: the type is HEX
  jp z,loadHex
  ld de,BinType
  call typeIs
  jp nz,loadFail
  ld de,$4000    ; the default
  call skip
  call nz,hexWord   ; an address
  jp c,loadFail       ; a bad one
  ld (LoadAt),de
  call open
  jr z,loadFail  ; not found
  ld c,35        ; size in records (returns FFh)
  call fcbDos
  ld hl,(Fcb+33)
  ld a,(Fcb+35)  ; the size's top
  or a
  jr nz,loadFail    ; over 64K records
  ld a,h
  or l
  jr z,loadFail  ; an empty file
  ld a,h
  cp $02
  jr nc,loadFail    ; 64K or more
  ld b,7         ; 128 bytes each

.bytes:
  add hl,hl      ; records to bytes
  djnz .bytes
  ld de,(LoadAt)    ; the start
  call range
  jr c,loadFail  ; it would not fit
  ld (BinEnd),hl
  ld hl,(LoadAt)

.read:
  push hl
  ex de,hl
  ld c,26        ; DMA = target
  call Bdos
  ld c,20        ; sequential read
  call fcbDos
  pop hl
  or a
  jr nz,loadFail
  ld de,128
  add hl,de
  ld de,(BinEnd)
  or a
  sbc hl,de
  jr z,.loaded
  add hl,de
  jr .read

.loaded:
  ld hl,(LoadAt)
  ld de,(BinEnd)

; Return the entry point in HL and exclusive end in DE.
loadGood:
  push hl
  push de
  call dmaReset
  pop de
  pop hl
  xor a
  ret

loadFail:
  call dmaReset
  ld a,2
  scf
  ret

; Open FCB for a read. Z if there is no such file.

open:
  ld c,15        ; open
  call fcbDos
  inc a          ; FFh: none
  ret

; BDOS function C on the loader's FCB.
fcbDos:
  ld de,Fcb
  jp Bdos

; Z when the parsed name's type is the three letters at DE. Keeps HL.
typeIs:
  push hl        ; the text
  ld hl,Fcb+9
  ld b,3
  call strCmp
  pop hl
  ret

; DE = start, HL = length. Return HL = end (exclusive).
; Protect page zero, MON-3 workspace and the current TPA ceiling.
range:
  ld a,d
  or a
  scf
  ret z
  push hl
  push de
  ex de,hl
  ld de,(Floor)
  or a
  sbc hl,de
  pop de
  pop hl
  ret c
  add hl,de
  ret c
  push hl
  push de
  ld de,(Limit)
  or a
  sbc hl,de
  pop de
  pop hl
  jr z,.work
  jr nc,.outside

.work:
  ld a,d
  cp $0F
  jr nc,.fits
  ld a,h
  cp $08
  jr c,.fits
  jr nz,.outside
  ld a,l
  or a
  jr nz,.outside

.fits:
  or a
  ret

.outside:
  scf
  ret

HexType: DB "HEX"
BinType: DB "BIN"

; Restore the caller's DMA.

dmaReset:
  ld de,(SaveDMA)
  ld c,26
  jp Bdos

skip:
  ld a,(hl)
  cp ' '
  jr nz,.done    ; not a space
  inc hl
  jr skip

.done:
  or a           ; Z at the end
  ret

fcbParse:
  ld de,Fcb
  ld c,TN_PARSE
  call TecCall
  ret c
  ld a,(Fcb+1)
  cp ' '+1
  ret c          ; empty name
  push hl
  ld hl,Fcb+1
  ld bc,11
  ld a,'?'
  cpir           ; reject both '?' and the ROM's expanded '*'
  pop hl
  scf
  ret z
  or a
  ret

Floor: DW 0
Limit: DW 0
SaveDMA: DW 0
LoadAt: DW 0
BinEnd: DW 0
Fcb: DS 36
