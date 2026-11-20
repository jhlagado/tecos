; CRC32 reflected update. D:E:H:L is
; the running CRC, IX input, C bytes.
; C=0 denotes 256 bytes, not empty.

CRCRUN:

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
