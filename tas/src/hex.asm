; Intel HEX is made from the completed,
; patched image. Reserved gaps have a
; separate list; explicit fill is data.
; The binary work file stays available
; until the text work file is complete.

; hxGap keeps all registers. Each gap
; owns six heap bytes: link, address,
; count. Addresses survive a slide.

hxGap:
  push af
  ld a,(HEXMODE)
  or a
  jr z,.done
  ld a,b
  or c
  jr z,.done
  push hl
  push de
  push bc
  push bc
  call here
  push de
  ld bc,6
  call alloc
  ld de,(HXTAIL)
  ld a,d
  or e
  jr z,.first
  ld a,l
  ld (de),a
  inc de
  ld a,h
  ld (de),a
  jr .tail

.first:
  ld (HXHEAD),hl

.tail:
  ld (HXTAIL),hl
  xor a
  ld (hl),a
  inc hl
  ld (hl),a
  inc hl
  pop de
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  pop de
  ld (hl),e
  inc hl
  ld (hl),d
  pop bc
  pop de
  pop hl

.done:
  pop af
  ret

; Save the true end before outHook
; rebases DELTA or outTail pads records.

hxEnd:
  ld a,(HEXMODE)
  or a
  ret z
  call here
  ld (HXENDAD),de
  ret

; hxWrite replaces the closed binary
; work file with a closed HEX work file.
; The public target and DBG stay intact
; until this entire conversion succeeds.

hxWrite:
  ld hl,TMPFCB
  ld de,HXFCB
  ld bc,12
  ldir
  xor a
  ld b,24

.clear:
  ld (de),a
  inc de
  djnz .clear
  ld de,HXFCB
  ld c,FBOPEN
  call BDOS
  inc a
  jp z,erDisk
  ld hl,OUTFCB
  ld bc,HXWORK
  call fcbSet
  ld c,FBDEL
  call tbd
  ld c,FBMAKE
  call tbd
  inc a
  jp z,erDisk
  ld hl,HXOUT
  ld (HXOP),hl
  ld hl,0
  ld (HXPOS),hl
  dec hl
  ld (HXREC),hl
  ld hl,(IMGBASE)
  ld de,(DELTA)
  or a
  sbc hl,de
  ld (HXADDR),hl
  ex de,hl
  ld hl,(HXENDAD)
  or a
  sbc hl,de
  ld (HXLEFT),hl
  ld hl,(HXHEAD)
  ld (HXGAPP),hl

.next:
  ld hl,(HXLEFT)
  ld a,h
  or l
  jp z,.eof
  call hxAtGap
  jr nz,.record
  ld hl,(HXGAPP)
  ld e,(hl)
  inc hl
  ld d,(hl)
  ld (HXGAPP),de
  inc hl
  inc hl
  inc hl
  ld c,(hl)
  inc hl
  ld b,(hl)
  ld hl,(HXADDR)
  add hl,bc
  ld (HXADDR),hl
  ld hl,(HXPOS)
  add hl,bc
  ld (HXPOS),hl
  ld hl,(HXLEFT)
  or a
  sbc hl,bc
  ld (HXLEFT),hl
  jp .next

.record:
  ld hl,(HXADDR)
  ld (HXROW),hl
  xor a
  ld (HXCOUNT),a

.gather:
  call hxGet
  ld hl,HXDATA
  ld e,a
  ld a,(HXCOUNT)
  ld c,a
  ld b,0
  add hl,bc
  ld (hl),e
  inc a
  ld (HXCOUNT),a
  ld hl,(HXADDR)
  inc hl
  ld (HXADDR),hl
  ld hl,(HXPOS)
  inc hl
  ld (HXPOS),hl
  ld hl,(HXLEFT)
  dec hl
  ld (HXLEFT),hl
  ld a,h
  or l
  jr z,.send
  ld a,(HXCOUNT)
  cp 16
  jr z,.send
  call hxAtGap
  jr nz,.gather

.send:
  call hxRecord
  jp .next

.eof:
  ld hl,HXEOF

.text:
  ld a,(hl)
  or a
  jr z,.pad
  call hxPut
  inc hl
  jr .text

.pad:
  ld hl,(HXOP)
  ld de,HXOUT
  or a
  sbc hl,de
  jr z,.close
  ld a,$1A
  call hxPut
  jr .pad

.close:
  ld c,FBCLOSE
  call tbd
  inc a
  jp z,erDisk
  ld de,HXFCB
  ld c,FBCLOSE
  call BDOS
  inc a
  jp z,erDisk
  ld de,HXFCB
  ld c,FBDEL
  call BDOS
  inc a
  jp z,erDisk
  xor a
  ld (HXFCB+1),a
  inc a
  ld (HXREADY),a
  ret

; Z means the next gap starts here.

hxAtGap:
  ld hl,(HXGAPP)
  ld a,h
  or l
  jr z,.none
  inc hl
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  ld hl,(HXADDR)
  or a
  sbc hl,de
  ret

.none:
  or 1
  ret

; Read the byte at the raw file offset,
; caching one random-access record.

hxGet:
  ld hl,(HXPOS)
  ld a,l
  and 127
  push af
  ld b,7

.shift:
  srl h
  rr l
  djnz .shift
  push hl
  ld de,(HXREC)
  or a
  sbc hl,de
  pop hl
  jr z,.cached
  ld (HXREC),hl
  ld (HXFCB+33),hl
  ld de,HXIN
  ld c,FBDMA
  call BDOS
  ld de,HXFCB
  ld c,FBRAND
  call BDOS
  or a
  jp nz,erDisk

.cached:
  pop af
  ld e,a
  ld d,0
  ld hl,HXIN
  add hl,de
  ld a,(hl)
  ret

; One data record, up to sixteen bytes.
; The checksum covers count, address,
; type zero and all of the data.

hxRecord:
  xor a
  ld (HXSUM),a
  ld a,':'
  call hxPut
  ld a,(HXCOUNT)
  call hxByte
  ld hl,(HXROW)
  ld a,h
  call hxByte
  ld a,l
  call hxByte
  xor a
  call hxByte
  ld hl,HXDATA
  ld a,(HXCOUNT)
  ld b,a

.data:
  ld a,(hl)
  call hxByte
  inc hl
  djnz .data
  ld a,(HXSUM)
  neg
  call hxByte
  ld a,13
  call hxPut
  ld a,10
  jp hxPut

; Add A to the checksum and print it.
; All other registers are kept.

hxByte:
  push af
  push hl
  ld hl,HXSUM
  add a,(hl)
  ld (hl),a
  pop hl
  pop af
  push af
  rrca
  rrca
  rrca
  rrca
  call .digit
  pop af

.digit:
  and 15
  add a,'0'
  cp '9'+1
  jr c,.put
  add a,7

.put:
  jp hxPut

; Buffered CP/M text. Keep BC, DE, HL.

hxPut:
  push hl
  push de
  ld hl,(HXOP)
  ld (hl),a
  inc hl
  ld (HXOP),hl
  ld de,HXOUT+128
  or a
  sbc hl,de
  pop de
  pop hl
  ret nz
  push hl
  push bc
  push de
  ld de,HXOUT
  ld (HXOP),de
  ld c,FBDMA
  call BDOS
  ld c,FBWRITE
  call tbd
  or a
  jp nz,erDisk
  pop de
  pop bc
  pop hl
  ret

HXWORK:   DB    "$$H"
HXEOF:    DB    ":00000001FF",13,10,0
