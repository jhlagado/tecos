; CRC32 reflected update. D:E:H:L is
; the running CRC, IX input, C bytes.
; C=0 denotes 256 bytes, not empty.

; Four 256-byte table planes. Reserved
; RAM, never document/DMA/window space.
; Both comparison modes reserve it.

CRCTAB    EQU   $7000

CRCRUN:
  ld a,(CRCFAST)
  or a
  jp z,CRCBITS
  ld a,(CRCSET)
  or a
  call z,CRCMAKE

.byte:
  ld a,(ix+0)
  xor l
  ld l,a
  ld b,h
  ld h,CRCTAB>>8
  ld a,(hl)
  xor b
  ld b,a
  inc h
  ld a,(hl)
  xor e
  push af
  inc h
  ld a,(hl)
  xor d
  ld e,a
  inc h
  ld d,(hl)
  pop af
  ld h,a
  ld l,b
  inc ix
  dec c
  jr nz,.byte
  ld b,0
  ret

; Build from the bitwise reference.
; Preserve caller CRC, count and input.
; IY is untouched by both paths.

CRCMAKE:
  push bc
  push de
  push hl
  push ix
  ld hl,CRCTAB
  ld (CRCPTR),hl

.entry:
  ld hl,(CRCPTR)
  ld h,0
  ld de,0
  ld ix,CRCZERO
  ld c,1
  call CRCBITS
  ld a,l
  ld b,h
  ld hl,(CRCPTR)
  ld (hl),a
  inc h
  ld (hl),b
  inc h
  ld (hl),e
  inc h
  ld (hl),d
  ld hl,(CRCPTR)
  inc hl
  ld (CRCPTR),hl
  ld a,l
  or a
  jr nz,.entry
  ld a,1
  ld (CRCSET),a
  pop ix
  pop hl
  pop de
  pop bc
  ret

CRCFAST:  DB    1
CRCSET:   DB    0
CRCZERO:  DB    0
CRCPTR:   DW    0

; CRCFAST=0 is the reference path.
; C=0 still means 256, not zero bytes.

CRCBITS:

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
  ret
