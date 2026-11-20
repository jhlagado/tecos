; Replace bytes in the active document.
; VPOS, VECUT u32; VEHAS 0/1 selects
; optional positive VSPEC reference.
; VEMODE 0 joins, 1 coalesces edges.
; Publish once after full verification.

VEDIT:
  ld a,1
  call VGUARD
  ld a,(VERR)
  or a
  jr z,.allowed
  cp 4
  ret z
  jp VEZERO

.allowed:
  ld hl,0
  ld (VRESULT),hl
  ld hl,(VNEXT)
  ld (VEFIRST),hl
  ld hl,VEPOS
  ld de,VPOS
  call COPY32
  ld a,(VEMODE)
  cp 2
  jp nc,VEBADIN
  ld a,(VQMODE)
  cp 2
  jp nc,VEBADIN
  or a
  jr z,.qdone
  ld a,(VQSIZE)
  dec a
  cp 32
  jp nc,VEBADIN

.qdone:
  ld a,(VEHAS)
  cp 2
  jp nc,VEBADIN
  ld hl,VEINLEN
  call ZERO32
  ld a,(VEHAS)
  or a
  jr z,.source
  call VSPECOK
  ld a,(VERR)
  or a
  jp nz,VEFAIL
  ld hl,VEINLEN
  ld de,VSPEC+5
  call COPY32

.source:
  xor a
  ld (VEHEIGHT),a
  ld hl,VEOLDLEN
  call ZERO32
  ld hl,(VROOT)
  ld a,h
  or l
  jr z,.length
  ld (VNODE),hl
  call VGET
  ld a,(VERR)
  or a
  jp nz,VEFAIL
  ld a,(VBUF+1)
  ld (VEHEIGHT),a
  ld hl,VEOLDLEN
  ld de,VBUF+4
  call COPY32

.length:
  ld hl,VDOC
  ld de,VEOLDLEN
  call CMP32
  jp nz,VEINTEGR
  ld hl,VEPOS
  ld de,VEOLDLEN
  call CMP32
  jp c,VEBADIN
  ld hl,VENEWLEN
  ld de,VEOLDLEN
  call COPY32
  ld hl,VENEWLEN
  ld de,VEPOS
  call SUB32
  ld hl,VECUT
  ld de,VENEWLEN
  call CMP32
  jp c,VEBADIN
  ld hl,VENEWLEN
  ld de,VEOLDLEN
  call COPY32
  ld hl,VENEWLEN
  ld de,VECUT
  call SUB32
  ld hl,VENEWLEN
  ld de,VEINLEN
  call ADD32
  ld a,(VENEWLEN+3)
  or a
  jp nz,VEBADIN
  ld a,(VEHAS)
  or a
  jr nz,.insert
  ld hl,VECUT
  call NONZERO
  jr nz,.empty
  ld hl,(VROOT)
  ld (VRESULT),hl
  jp VERETURN

.empty:
  ld hl,VENEWLEN
  call NONZERO
  jr nz,.admit
  ld hl,0
  ld (VRESULT),hl
  jp VECERT

.insert:
  ld hl,VECUT
  ld de,VEOLDLEN
  call CMP32
  jr nz,.admit
  call VQSTART
  ld a,(VERR)
  or a
  jp nz,VEFAIL
  call VILEAF
  ld a,(VERR)
  or a
  jp nz,VEFAIL
  jp VECERT

.admit:
  call VEBUDGET
  ld a,(VERR)
  or a
  jp nz,VEFAIL
  call VQSTART
  ld a,(VERR)
  or a
  jp nz,VEFAIL
  ld hl,(VROOT)
  ld (VTARGET),hl
  call VISPLIT
  ld a,(VERR)
  or a
  jp nz,VEFAIL
  ld hl,(VSLEFT)
  ld (VEBEFORE),hl
  ld hl,(VSRIGHT)
  ld (VTARGET),hl
  ld hl,VPOS
  ld de,VECUT
  call COPY32
  call VISPLIT
  ld a,(VERR)
  or a
  jp nz,VEFAIL
  ld hl,(VSRIGHT)
  ld (VEAFTER),hl
  ld a,(VEHAS)
  or a
  jr z,.after
  call VILEAF
  ld a,(VERR)
  or a
  jp nz,VEFAIL
  ld hl,(VRESULT)
  ld (VRIGHT),hl
  ld hl,(VEBEFORE)
  ld (VLEFT),hl
  call VEJOIN
  ld a,(VERR)
  or a
  jp nz,VEFAIL
  ld hl,(VRESULT)
  ld (VEBEFORE),hl

.after:
  ld hl,(VEBEFORE)
  ld (VLEFT),hl
  ld hl,(VEAFTER)
  ld (VRIGHT),hl
  call VEJOIN
  ld a,(VERR)
  or a
  jp nz,VEFAIL
  jp VECERT

VEJOIN:
  ld a,(VEMODE)
  or a
  jp z,VIJOIN
  jp VICJOIN

; Conservative compound ID reserve.
; B=min(old height+2,32). Reference:
; (6B+8)B+32; coalesced:
; (18B+24)B+192. Not disk admission.

VEBUDGET:
  ld a,(VEHEIGHT)
  add a,2
  cp 33
  jr c,.height
  ld a,32

.height:
  ld (VEBH),a
  ld l,a
  ld h,0
  add hl,hl
  ld d,h
  ld e,l
  add hl,hl
  add hl,de
  ld a,(VEMODE)
  or a
  jr nz,.coal
  ld de,8
  add hl,de
  ex de,hl
  ld hl,32
  jr .mul

.coal:
  ld d,h
  ld e,l
  add hl,hl
  add hl,de
  ld de,24
  add hl,de
  ex de,hl
  ld hl,192

.mul:
  ld a,(VEBH)
  ld b,a

.loop:
  add hl,de
  djnz .loop
  ld de,(VNEXT)
  add hl,de
  jp c,VRANGE
  ret

VECERT:
  call VQFIN
  ld a,(VERR)
  or a
  jp nz,VEFAIL
  ld hl,VSNEED
  ld de,VENEWLEN
  call COPY32
  ld hl,(VRESULT)
  call VSVERIFY
  ld a,(VERR)
  or a
  jp nz,VEFAIL

VEPUB:
  ld hl,(VRESULT)
  ld (VROOT),hl
  ld hl,VDOC
  ld de,VENEWLEN
  call COPY32

VERETURN:
  call VEPOSRET
  jp VQDONE

VEPOSRET:
  ld hl,VPOS
  ld de,VEPOS
  jp COPY32

VEINTEGR:
  call VBAD
  jr VEFAIL

VEBADIN:
  call VRANGE

VEFAIL:
  call VQABORT
  call VEZERO
  call VEPOSRET
  ld hl,(VNEXT)
  ld de,(VEFIRST)
  or a
  sbc hl,de
  ret z
  jp VUNCERT

VEZERO:
  ld hl,0
  ld (VRESULT),hl
  ret

VECUT:    DS    4
VEHAS:    DB    0
VEMODE:   DB    0
VEFIRST:  DW    0
VEBEFORE: DW    0
VEAFTER:  DW    0
VEPOS:    DS    4
VEOLDLEN: DS    4
VENEWLEN: DS    4
VEINLEN:  DS    4
VEHEIGHT: DB    0
VEBH:     DB    0
