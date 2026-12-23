; F9, included by tc.asm: the space
; free on the active volume and on the
; other, the marked files' size or the
; current one's, and whether they fit
; on the other. Any key closes it.

infoKey:
  call clrScr    ; DE: Scr
  cp a           ; the list on show
  call freeAt
  call other
  call ident     ; for both: one card
  ld de,Scr+20
  call freeAt    ; CY: not known
  push af
  call act
  rst panLd
  jr z,.none     ; no files
  call tally     ; (Src): the first
  ld de,Scr+40
  ld (RowPtr),de
  call what      ; its name or a count
  ld hl,Sum
  ld b,6
  call zero

; A 2 KB block has 16 records and a 4 KB
; one 32. Desc is the other volume's:
; its geometry is 2 for G1M, else odd.

.file:
  call srcEnt
  ld de,11
  add hl,de
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  ld c,(hl)      ; CDE: its records
  ld hl,Sum
  call add24
  ld a,d
  or e
  jr z,.whole    ; none, or 65,536
  ld a,(Desc+12)
  rra
  sbc a,a
  and 16
  or 15
  dec de         ; a block's, less one
  or e
  ld e,a
  inc de         ; whole blocks
  ld a,d
  or e
  jr nz,.whole
  inc c          ; 65,536 of them

.whole:
  call add24     ; to Whole
  call nextMk
  jr nc,.file
  ld hl,Sum
  call sizeOf
  pop af
  jr c,.show
  ld de,Scr+60
  ld hl,FitTx
  call text
  ld de,DEFDMA   ; the other's space
  ld hl,Whole
  call less24
  ld de,Scr+60
  ld a,NBIG
  call c,note    ; over Fits
  jr .show

.none:
  pop af

; Scr shown, then a key to A. F9 does no
; more with it.

.show:
shwKey:
  call lcdOut
  jp getKey

; CDE added to the three bytes at HL,
; HL past them.

add24:
  ld a,(hl)
  add a,e
  ld (hl),a
  inc hl
  ld a,(hl)
  adc a,d
  ld (hl),a
  inc hl
  ld a,(hl)
  adc a,c
  ld (hl),a
  inc hl
  ret

; The row at DE: IX's drive and its
; space, left at DEFDMA, or ? and CY
; for NZ, a volume not the one listed.
; The DMA is 0080h between keys.

freeAt:
  push af
  ld (RowPtr),de
  ld hl,19
  add hl,de
  ld (hl),'?'    ; until known
  ld hl,FreeTx
  call text
  call runDrv
  pop af
  scf
  ret nz
  ld e,(ix+PDRV)
  ld c,46
  call dosCall
  ld hl,DEFDMA
  jp nc,sizeOf   ; NC

; A login that fails part way leaves the
; drive logged in, its used blocks free.

  ld a,(ix+PDRV)
  call reset     ; log in again next
  scf
  ret

FreeTx:   DB    "Free",SPACE+80h
FitTx:    DB    "Fit",'s'+80h
