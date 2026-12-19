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
  call clr24     ; The rest of the FCB
                 ; zero.
  ld c,FBOPEN
  call hxBdos
  ld hl,OUTFCB
  ld bc,HXWORK
  call fcbSet
  call tDel      ; A fresh work file.
  call tMake
  inc a
  jp z,erDisk
  ld hl,HXOUT
  ld (HXOP),hl
  ld hl,$FFFF
  ld (HXREC),hl
  call orgOf     ; The image's origin.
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
  jr z,.eof
  ld bc,16       ; At most 16 bytes a
  call .min      ; record.
  ld hl,(HXGAPP)
  ld a,h
  or l
  jr z,.emit
  inc hl         ; Distance to the next
  inc hl         ; gap.
  ld e,(hl)
  inc hl
  ld d,(hl)
  ld hl,(HXADDR)
  ex de,hl
  or a
  sbc hl,de
  ld a,h
  or l
  jr nz,.clamp
  ld hl,(HXGAPP)    ; At a gap: step
                    ; past it.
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
  ld hl,(HXPOS)
  add hl,bc
  ld (HXPOS),hl
  call .adv
  jr .next

.clamp:
  call .min      ; Stop before the gap.

.emit:
  xor a
  ld (HXSUM),a
  ld a,':'
  call hxPut
  ld a,c         ; Count, 1 to 16.
  call hxByte
  ld hl,(HXADDR)
  ld a,h
  call hxByte
  ld a,l
  call hxByte
  xor a          ; Record type 00.
  call hxByte
  push bc        ; Kept for .adv.
  ld b,c

.data:
  push bc
  call hxGet
  pop bc
  call hxByte
  djnz .data
  ld a,(HXSUM)
  neg
  call hxByte
  ld a,13
  call hxPut
  ld a,10
  call hxPut
  pop bc
  call .adv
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
  ld a,(HXOP)
  cp LOW(HXOUT)
  jr z,.close
  ld a,$1A
  call hxPut
  jr .pad

.close:
  call tbd0
  inc a
  jp z,erDisk
  ld c,FBCLOSE
  call hxBdos
  ld c,FBDEL
  call hxBdos
  xor a
  ld (HXFCB+1),a
  inc a
  ld (HXREADY),a
  ret

; Clamp BC to HL when HL < BC.

.min:
  ld a,h
  or a
  ret nz
  ld a,l
  cp c
  ret nc
  ld c,a
  ret

; Advance HXADDR and take BC from
; HXLEFT.

.adv:
  ld hl,(HXADDR)
  add hl,bc
  ld (HXADDR),hl
  ld hl,(HXLEFT)
  or a
  sbc hl,bc
  ld (HXLEFT),hl
  ret

; Run BDOS function C on HXFCB.

hxBdos:
  ld de,HXFCB
  jp bdosOk

; Read the byte at the raw file offset,
; caching one random-access record, and
; advance HXPOS.

hxGet:
  ld hl,(HXPOS)
  inc hl
  ld (HXPOS),hl
  dec hl
  ld a,l
  and 127
  push af
  add hl,hl      ; Offset over 128.
  ld l,h
  ld a,0
  rla
  ld h,a
  push hl
  ld de,(HXREC)
  or a
  sbc hl,de
  pop hl
  jr z,.cached
  ld (HXREC),hl
  ld (HXFCB+33),hl
  ld de,HXIN
  call dma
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
  and $0F
  add a,$90
  daa
  adc a,$40
  daa

; Into hxPut, which follows.

; Buffered CP/M text. HXOUT fills the
; top half of WBUF's first page, so L
; wraps to 0 when full. Keep BC, DE, HL.

hxPut:
  push hl
  ld hl,(HXOP)
  ld (hl),a
  inc l
  ld (HXOP),hl
  pop hl
  ret nz
  push hl
  push bc
  push de
  ld de,HXOUT
  ld (HXOP),de
  call dma
  call tWrite
  or a
  jp nz,erDisk
  pop de
  pop bc
  pop hl
  ret

HXWORK:   DB    "$$H"
HXEOF:    DB    ":00000001FF",13,10,0
