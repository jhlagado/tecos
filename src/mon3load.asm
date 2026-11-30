; HL points to an uppercase, NUL-terminated filename and optional address.
; DE is the caller's DMA address to restore, BC is its load ceiling.
; Return HL = lowest loaded address (entry), DE = exclusive end, NC.
load:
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
  push hl        ; the text
  ld hl,Fcb+9
  ld de,HexType
  ld b,3
  call strCmp    ; Z: the type is HEX
  pop hl
  jp z,loadHex
  push hl
  ld hl,Fcb+9
  ld de,BinType
  ld b,3
  call strCmp
  pop hl
  jp nz,loadFail
  ld de,$4000    ; the default
  call skip
  call nz,hexWord   ; an address
  jp c,loadFail       ; a bad one
  ld (LoadAt),de
  call open
  jr z,loadFail  ; not found
  ld de,Fcb
  ld c,35        ; size in records (returns FFh)
  call Bdos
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
  ld de,Fcb
  ld c,20        ; sequential read
  call Bdos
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
  ld de,Fcb
  ld c,15        ; open
  call Bdos
  inc a          ; FFh: none
  ret

; DE = start, HL = length. Return HL = end (exclusive).
; Protect page zero, MON-3 workspace and the current TPA ceiling.
range:
  ld a,d
  or a
  scf
  ret z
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
  push hl        ; the text
  ld h,d
  ld l,e
  ld (hl),0      ; the drive: default
  inc de
  ld bc,35
  ldir           ; zeros throughout
  ld hl,Fcb+1
  ld b,11

.blank:
  ld (hl),' '    ; a blank name
  inc hl
  djnz .blank
  pop hl         ; the text
  ld a,(hl)
  or a
  scf
  ret z          ; nothing there
  inc hl
  ld a,(hl)      ; the next one
  dec hl
  cp ':'
  jr nz,.name    ; no drive
  ld a,(hl)
  sub 'A'
  cp 16          ; carry: A to P
  ccf
  ret c          ; no such drive
  inc a
  ld (Fcb),a     ; 1 is A:
  inc hl
  inc hl         ; past the colon

.name:
  ld de,Fcb+1
  ld b,8         ; eight characters
  call fcbField  ; the name
  ret c          ; a wildcard
  bit 7,b        ; B below 0: too long
  scf
  ret nz
  ld a,(hl)
  cp '.'
  jr nz,.check   ; no type
  inc hl
  ld de,Fcb+9
  ld b,3         ; three for the type
  call fcbField  ; the type
  ret c          ; a wildcard
  bit 7,b        ; too long
  scf
  ret nz

.check:
  ld a,(Fcb+1)
  cp ' '+1       ; carry: blank
  ret

; Copy a field at HL to DE, B bytes at
; most, to a dot or a space or the end.
; Carry at a ? or *. A longer field is
; read to its end, B going below zero.

fcbField:
  ld a,(hl)
  cp '.'
  ret z          ; the name's end, NC
  cp ' '+1
  ccf
  ret nc         ; the field's end
  cp '?'
  scf
  ret z          ; a wildcard
  cp '*'
  scf
  ret z          ; and the other
  inc hl
  dec b          ; room for it?
  jp m,fcbField  ; no: read past it
  ld (de),a      ; one more in
  inc de
  jr fcbField

Limit: DW 0
SaveDMA: DW 0
LoadAt: DW 0
BinEnd: DW 0
Fcb: DS 36
