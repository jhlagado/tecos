; W06 source-identity building block.
; Read physical records afresh; retain
; CRC32, record count, first SUB/EOF,
; explicit drive, user and FCB name.
; No source write or recovery claim.

%INCLUDE "bdprobe.asm"

IDCAP:
  call IDSCAN
  ld a,(IDERR)
  or a
  ret nz
  ld hl,IDDATA
  ld de,IDBASE
  ld bc,25
  ldir
  ld a,1
  ld (IDREADY),a
  ld (IDOK),a
  ret

IDVERIFY:
  xor a
  ld (IDERR),a
  ld (IDOK),a
  ld a,(IDREADY)
  or a
  jr nz,.ready
  ld a,5
  jp IDFAIL

.ready:
  ld hl,IDDRIVE
  ld de,IDBASE+13
  ld b,12
  call IDCMP
  jp nz,IDCLASH
  ld e,$FF
  ld c,32
  call BDOS
  ld hl,IDBASE+12
  cp (hl)
  jp nz,IDCLASH
  call IDSCAN
  ld a,(IDERR)
  or a
  ret nz
  ld hl,IDDATA
  ld de,IDBASE
  ld b,25
  call IDCMP
  jp nz,IDCLASH
  ld a,1
  ld (IDOK),a
  ret

IDCMP:
  ld a,(de)
  cp (hl)
  ret nz
  inc hl
  inc de
  djnz IDCMP
  ret

IDSCAN:
  xor a
  ld (IDERR),a
  ld (IDOK),a
  ld (IDFOUND),a
  ld a,(IDDRIVE)
  dec a
  cp 16
  jp nc,IDRANGE
  ld hl,IDNAME
  ld b,11

.name:
  ld a,(hl)
  cp '?'
  jp z,IDRANGE
  inc hl
  djnz .name
  ld e,$FF
  ld c,45
  call BDOS
  ld e,$FF
  ld c,32
  call BDOS
  ld (IDUSER),a
  ld hl,IDFCB
  ld de,IDFCB+1
  ld bc,35
  ld (hl),0
  ldir
  ld a,(IDDRIVE)
  ld (IDFCB),a
  ld hl,IDNAME
  ld de,IDFCB+1
  ld bc,11
  ldir
  ld de,IDFCB
  ld c,15
  call BDOS
  inc a
  jp z,IDIO
  ld de,IDBUF
  ld c,26
  call BDOS
  or a
  jp nz,IDIO
  ld hl,IDDATA
  ld de,IDDATA+1
  ld bc,11
  ld (hl),0
  ldir
  ld hl,IDBYTES
  ld de,IDBYTES+1
  ld bc,3
  ld (hl),0
  ldir
  ld hl,IDCRC
  ld b,4

.initcrc:
  ld (hl),$FF
  inc hl
  djnz .initcrc

.read:
  ld de,IDFCB
  ld c,20
  call BDOS
  ld b,a
  ld a,h
  or a
  jp nz,IDIO
  ld a,b
  or a
  jr z,.data
  cp 1
  jp nz,IDIO
  jr .done

.data:
  call IDFIND
  call IDHASH
  ld hl,IDREC
  call IDINC
  ld hl,(IDBYTES)
  ld de,128
  add hl,de
  ld (IDBYTES),hl
  ld hl,(IDBYTES+2)
  ld de,0
  adc hl,de
  ld (IDBYTES+2),hl
  ld a,h
  or a
  jp nz,IDRANGE
  jr .read

.done:
  ld de,IDFCB
  ld c,16
  call BDOS
  inc a
  jp z,IDIO
  ld a,(IDFOUND)
  or a
  jr nz,.crc
  ld hl,IDBYTES
  ld de,IDLEN
  ld bc,4
  ldir

.crc:
  ld hl,IDCRC
  ld b,4

.invert:
  ld a,(hl)
  cpl
  ld (hl),a
  inc hl
  djnz .invert
  ret

IDFIND:
  ld a,(IDFOUND)
  or a
  ret nz
  ld hl,IDBUF
  ld bc,128

.byte:
  ld a,(hl)
  cp $1A
  jr z,.found
  inc hl
  dec c
  jr nz,.byte
  ret

.found:
  push bc
  ld hl,IDBYTES
  ld de,IDLEN
  ld bc,4
  ldir
  pop bc
  ld a,128
  sub c
  ld e,a
  ld d,0
  ld hl,(IDLEN)
  add hl,de
  ld (IDLEN),hl
  ld hl,(IDLEN+2)
  ld de,0
  adc hl,de
  ld (IDLEN+2),hl
  ld a,1
  ld (IDFOUND),a
  ret

; CRC32/ISO-HDLC, reflected EDB88320h.
; D:E:H:L hold the running CRC. Small
; reference implementation, no table.

IDHASH:
  ld hl,(IDCRC)
  ld de,(IDCRC+2)
  ld ix,IDBUF
  ld c,128

.byte:
  ld a,(ix+0)
  xor l
  ld l,a
  ld b,8

.bit:
  srl d
  rr e
  rr h
  rr l
  jr nc,.next
  ld a,d
  xor $ED
  ld d,a
  ld a,e
  xor $B8
  ld e,a
  ld a,h
  xor $83
  ld h,a
  ld a,l
  xor $20
  ld l,a

.next:
  djnz .bit
  inc ix
  dec c
  jr nz,.byte
  ld (IDCRC),hl
  ld (IDCRC+2),de
  ret

IDINC:
  ld b,4

.byte:
  inc (hl)
  ret nz
  inc hl
  djnz .byte
  ret

IDRANGE:
  ld a,1
  jr IDFAIL

IDIO:
  ld a,2
  jr IDFAIL

IDCLASH:
  ld a,3

IDFAIL:
  ld (IDERR),a
  xor a
  ld (IDOK),a
  ret

IDERR:    DB    0
IDOK:     DB    0
IDREADY:  DB    0
IDFOUND:  DB    0
IDBYTES:  DS    4

IDDATA:
IDCRC:    DS    4
IDREC:    DS    4
IDLEN:    DS    4
IDUSER:   DB    0
IDDRIVE:  DB    1
IDNAME:   DB    "SOURCE  TXT"
IDBASE:   DS    25
IDFCB:    DS    36
IDBUF:    DS    128
