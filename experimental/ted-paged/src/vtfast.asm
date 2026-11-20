; Optional bounded read accelerators.
; Mode bits: 1 span finger, 2 record.
; Same code/RAM in every profile.
; Backings immutable during session.

VTDROP:
  xor a
  ld (VFHAVE),a
  ld (VCHAVE),a
  ret

; Seek unless a checked immutable
; root/span covers the new position.

VTFIND:
  xor a
  ld (VFRESH),a
  ld a,(VTMODE)
  and 1
  jr z,.miss
  ld a,(VFHAVE)
  or a
  jr z,.miss
  ld hl,(VROOT)
  ld de,(VFROOT)
  or a
  sbc hl,de
  jr nz,.miss
  ld hl,VPOS
  ld de,VFPOS
  call CMP32
  jr c,.delta
  jr nz,.miss

.delta:
  ld hl,VFDEL
  ld de,VPOS
  call COPY32
  ld hl,VFDEL
  ld de,VFPOS
  call SUB32
  ld hl,VFDEL
  ld de,VFSPAN+5
  call CMP32
  jr c,.miss
  jr z,.miss
  ld hl,VFSPAN
  ld de,VSPAN
  ld bc,9
  ldir
  ld hl,VSPAN+1
  ld de,VFDEL
  call ADD32
  ld hl,VSPAN+5
  ld de,VFDEL
  jp SUB32

.miss:
  ld a,1
  ld (VFRESH),a
  jp VSEEK

; Cache only after backing bounds
; pass, never an unchecked span.

VFSAVE:
  ld a,(VTMODE)
  and 1
  ret z
  ld a,(VFRESH)
  or a
  ret z
  ld hl,(VROOT)
  ld (VFROOT),hl
  ld hl,VFPOS
  ld de,VPOS
  call COPY32
  ld hl,VSPAN
  ld de,VFSPAN
  ld bc,9
  ldir
  ld a,1
  ld (VFHAVE),a
  ret

; One backing-record cache in VTBUF.
; Tag with aligned offset and FCB.
; Invalidate before every miss read.
; Publish only after successful close.

VTLOAD:
  ld hl,VCCUR
  ld de,VTOFF
  call COPY32
  ld a,(VCCUR)
  and $80
  ld (VCCUR),a
  ld a,(VTMODE)
  and 2
  jr z,.miss
  ld a,(VCHAVE)
  or a
  jr z,.miss
  ld hl,(VTFPTR)
  ld de,(VCFILE)
  or a
  sbc hl,de
  jr nz,.miss
  ld hl,VCCUR
  ld de,VCTAG
  call CMP32
  ret z

.miss:
  xor a
  ld (VCHAVE),a
  call VTFOPEN
  ld a,(VERR)
  or a
  ret nz
  call VTFREAD
  or a
  call nz,VIO
  call VTFCLOSE
  ld a,(VERR)
  or a
  ret nz
  ld a,(VTMODE)
  and 2
  ret z
  ld hl,VCTAG
  ld de,VCCUR
  call COPY32
  ld hl,(VTFPTR)
  ld (VCFILE),hl
  ld a,1
  ld (VCHAVE),a
  ret

VTMODE:   DB    0
VFHAVE:   DB    0
VFRESH:   DB    0
VFROOT:   DW    0
VFPOS:    DS    4
VFSPAN:   DS    9
VFDEL:    DS    4
VCHAVE:   DB    0
VCFILE:   DW    0
VCTAG:    DS    4
VCCUR:    DS    4
