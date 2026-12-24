; Add the value that Rdadr and RdKind
; describe to the list in WGroup.
; Compiled programs use this file too,
; in WATCHRT.ASM.

  ld hl,Watches
ocSeek:
  call wNext
  jr z,ocNew
  push hl
  inc hl
  inc hl
  ld de,WGroup   ; then Rdadr, the cell
  ld b,4
  call wSame
  pop hl
  jr nz,ocSeek
  jr ocNext

; A string's copy is made first. If
; there is no room for the record after
; it, no record is left without its
; copy.
ocNew:
  push hl        ; the last link
  ld a,(RdKind)
  call elSize    ; C = the size
  push bc
  ld a,c
  cp 3
  jr nz,ocRecord
  ld hl,0
  ld (RdVal),hl
  ex de,hl       ; one element
  ld hl,RdVal
  call ocBlock
; The last link is zero, as the cell of
; a new array is, so this DIM joins the
; record to the chain.
ocRecord:
  pop bc
  pop hl
  push hl
  push bc
  ld de,10       ; eleven bytes
  ld c,1
  call ocBlock
  pop bc
  pop hl
  call wNext
  inc hl
  inc hl
  ex de,hl
  ld hl,WGroup
  push bc
  ld bc,4
  ldir
  pop bc
  ld a,c
  or 128
  ld (de),a
  cp 3+128
  jr nz,ocNext
  inc de
  ld hl,(RdVal)
  inc hl         ; past the header
  inc hl
  inc hl
  inc hl
  ex de,hl
  ld (hl),e
  inc hl
  ld (hl),d
