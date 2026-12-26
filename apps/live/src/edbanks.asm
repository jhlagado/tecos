; Common switch entry. The caller's
; return points to an overlay number
; followed by JP to its linked entry.
; Restore the original flags for the
; conditional Find navigation paths.

gate:
  ex (sp),hl
  push af
  ld a,(hl)
  inc hl
  push hl
  ld hl,active
  cp (hl)
  jr z,.done
  push bc
  push de
  push ix
  push iy

.retry:
  ld (hl),0      ; reject partial load
  push hl
  push af
  call fetch
  jr nc,.loaded
  call ioAsk
  pop af
  pop hl
  jr .retry

.loaded:
  pop af
  pop hl
  ld (hl),a
  pop iy
  pop ix
  pop de
  pop bc

.done:
  pop hl
  pop af
  ex (sp),hl
  ret
active:   DB    0

fetch:
  jp loadBank
  DB 1,$C9       ; never reached

toLoadNo:
  call gate
  DB 3
  jp loadNote

toShowNo:
  call gate
  DB 3
  jp showNote

toApAdd:
  call gate
  DB 4
  jp apAdd

toRecon:
  call gate
  DB 2
  jp recon

toVwLoad:
  call gate
  DB 3
  jp vwLoad

toVwDraw:
  call gate
  DB 3
  jp vwDraw

toEdHelp:
  call gate
  DB 3
  jp edHelp

toEdBegi:
  call gate
  DB 3
  jp edBegin

toEdNew:
  call gate
  DB 3
  jp edNew

toClCopy:
  call gate
  DB 3
  jp clCopy

toSpDel:
  call gate
  DB 4
  jp spDel

toClPast:
  call gate
  DB 1
  jp clPaste

toFdStep:
  call gate
  DB 3
  jp fdStep

toPjPass:
  call gate
  DB 2
  jp pjPass

toNextAd:
  call gate
  DB 2
  jp NextAddr

toFdRun:
  call gate
  DB 3
  jp fdRun

toEdBack:
  call gate
  DB 3
  jp edBack

toCpNext:
  call gate
  DB 3
  jp cpNext

toCpUndo:
  call gate
  DB 3
  jp cpUndo

toVwRows:
  call gate
  DB 3
  jp vwRows

toEdLine:
  call gate
  DB 1
  jp edLine

toClNext:
  call gate
  DB 1
  jp clNext

toFdTail:
  call gate
  DB 3
  jp fdTail

TN_RES    EQU   29
RES_UNLD  EQU   1
RES_TOP   EQU   2
BOTTOM    EQU   Hdr-13*256

; A selects Edit, Execute or Find.
; The gateway clears active before a
; transfer. Use a fresh FCB each time.

loadBank:
  ld (choice),a
  add a,'0'
  ld (fcb+7),a
  ld hl,fcb+12
  ld b,24
  xor a

.clear:
  ld (hl),a
  inc hl
  djnz .clear
  call acquire

readOv:
  push af
  ld de,$80      ; Editor DMA
  ld c,26
  call 5
  pop af
  ret c

; Check the entire relocated body, its
; length a resident count of units.
; The resident table binds the command
; and link to each legal Editor page.

  ld a,(choice)
  ld hl,records-1
  add a,l
  ld l,a
  adc a,h
  sub l
  ld h,a
  ld a,(hl)      ; 32-byte units
  ld hl,BOTTOM+32
  ld de,0

.rec:
  push af
  ld b,32

; CRC-16/XMODEM. Fold the high
; nibble into x, then combine x,
; x << 5 and x << 12 with E << 8.

.sum:
  ld a,d
  xor (hl)
  ld c,a
  rrca
  rrca
  rrca
  rrca
  and 15
  xor c
  ld c,a         ; x
  rrca
  rrca
  rrca
  ld d,a         ; x rotated right 3
  and $E0
  xor c
  ld c,a         ; the new E
  ld a,d
  and 31
  xor e
  ld e,a
  ld a,d
  rrca
  and $F0
  xor e
  ld d,a
  ld e,c
  inc hl
  djnz .sum
  pop af
  dec a
  jr nz,.rec
  ld hl,BOTTOM
  ld a,h
  sub $7A
  ret c
  cp 18
  jr nc,reject
  add a,a
  add a,a
  ld c,a
  ld a,(choice)
  dec a
  add a,c
  add a,a
  ld c,a
  ld hl,checks
  add hl,bc
  ld a,(hl)
  cp e
  jr nz,reject
  inc hl
  ld a,(hl)
  cp d
  ret z

reject:
  scf
  ret

choice:   DB    0
fcb:      DB    0,"LIVEOV1 ","SVC"
          DS    24

; Share LIVE's ownership token. The
; guest panel already uses its vector
; area, so keep our own 48 bytes.

acquire:
  call release
  ret c
  ld hl,BOTTOM
  ld de,fcb
  ld bc,TN_RES
  call change
  ret c

; A successful install may have
; the wrong size. Track only that
; particular child for removal.

  ld a,(SESSION+6)
  cp b
  jr nz,stale
  ld (held),hl
  ld (SESSION+4),hl
  ld de,BOTTOM
  or a
  sbc hl,de
  ret z

stale:
  scf
  ret
held:     DW    0

; Check both fields before any change.
; Return only at the Editor root.

release:
  ld bc,RES_TOP*256+TN_RES
  call TEC_SVC
  ret c
  ld a,(SESSION+6)
  cp b
  jr nz,.bad
  ld de,(SESSION+4)
  or a
  sbc hl,de
  jr nz,.bad
  ex de,hl
  ld de,Hdr
  or a
  sbc hl,de
  add hl,de
  jr z,.ok
  ld de,(held)
  or a
  sbc hl,de
  jr nz,.bad
  ex de,hl
  ld bc,RES_UNLD*256+TN_RES
  call change
  ret c
  ld de,Hdr
  sbc hl,de
  jr nz,.bad
  ld a,(SESSION+6)
  inc a
  cp b
  jr nz,.bad
  ld (held),hl   ; HL is zero
  ld (SESSION+4),de
  ld (SESSION+6),a

.ok:
  or a
  ret

.bad:
  scf
  ret

change:
  push bc
  push de
  push hl
  ld hl,8
  ld de,AsBytes+64
  ld bc,48
  ldir
  pop hl
  pop de
  pop bc
  call TEC_SVC
  push bc
  push hl
  ld hl,AsBytes+64
  ld de,8
  ld bc,48
  ldir
  pop hl
  pop bc
  ret

; Never return with the child held.

finish:
  push af
  call release
  jr nc,.done

; Panel already returned. Avoid
; re-entering endEdit through ioAsk.

  ld hl,blocked
  ld bc,$0302
  call TEC_SVC

.wait:
  call keyPoll
  jr z,.wait
  cp 49          ; N
  jr nz,.wait
  pop af
  jr finish

.done:
  pop af
  ld sp,(ccpSp)
  ret
blocked:  DB    "Module held. N retry"

checks:   DS    144
records:  DS    4

EdEnd:
