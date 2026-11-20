; Explicit read-only backing scope.
; Policy 0 per-read, 1 retained FCBs.
; Chunks provisional until VHEND.
; No external file/media changes.

VHBEGIN:
  call VTGUARD
  ld a,(VERR)
  or a
  ret nz
  ld a,(VHACT)
  or a
  jp nz,VBUSY
  ld a,(VHPOL)
  cp 2
  jp nc,VRANGE
  ld (VHMODE),a
  ld a,(VTFCA)
  cp 1
  jp nz,VCONFL
  ld (VHADR),a
  ld a,(VWORK)
  ld hl,VTFCB
  cp (hl)
  jp nz,VCONFL
  ld (VHWDR),a
  ld a,(VUSER)
  ld (VHUSER),a
  xor a
  ld (VHAOPEN),a
  ld (VHBOPEN),a
  ld a,1
  ld (VHACT),a
  ret

; Guard before hits as well as I/O.

VHCHK:
  ld a,(VHACT)
  or a
  ret z
  cp 1
  jp nz,VIO
  ld a,(VUSER)
  ld hl,VHUSER
  cp (hl)
  jp nz,VCONFL
  ld a,(VWORK)
  ld hl,VHWDR
  cp (hl)
  jp nz,VCONFL
  ld a,(VTFCA)
  ld hl,VHADR
  cp (hl)
  jp nz,VCONFL
  ld a,(VTFCB)
  ld hl,VHWDR
  cp (hl)
  jp nz,VCONFL
  ret

; Read one block. Per-read reference
; still withholds output until close.
; Retained chunks await final VHEND.

VHLOAD:
  ld a,(VHACT)
  cp 1
  jr nz,.normal
  ld a,(VHMODE)
  or a
  jr z,.normal
  ld hl,(VTFPTR)
  ld de,VTFCA
  or a
  sbc hl,de
  ld hl,VHAOPEN
  jr z,.flag
  ld hl,(VTFPTR)
  ld de,VTFCB
  or a
  sbc hl,de
  jp nz,VBAD
  ld hl,VHBOPEN

.flag:
  ld (VHFPTR),hl
  ld a,(hl)
  or a
  jr nz,.read
  ld (hl),2
  call VTFOPEN
  ld a,(VERR)
  or a
  jp nz,VHFAIL
  ld hl,(VHFPTR)
  ld (hl),1

.read:
  call VTFREAD
  or a
  ret z
  call VIO
  jp VHFAIL

.normal:
  call VTFOPEN
  ld a,(VERR)
  or a
  ret nz
  call VTFREAD
  or a
  call nz,VIO
  call VTFCLOSE
  ret

VHFAIL:
  ld hl,(VHFPTR)
  ld (hl),2
  ld a,2
  ld (VHACT),a
  xor a
  ld (VCHAVE),a
  ld (VTN),a
  ret

; Cleanup may run in changed context.
; Reopen canonical owned FCB before
; closing: a failed open/read/close
; may leave uncertain FCB state.
; Never close an uncertain zero FCB.
; Restore the caller's observed user.

VHEND:
  xor a
  ld (VERR),a
  ld a,(VQOWNER)
  ld hl,VBPHASE
  or (hl)
  jp nz,VBUSY
  call VTDROP
  xor a
  ld (VTN),a
  ld (VHERR),a
  ld a,(VHACT)
  or a
  ret z
  ld a,(VHAOPEN)
  ld hl,VHBOPEN
  or (hl)
  jr nz,.drain
  xor a
  ld (VHACT),a
  ret

.drain:
  ld e,$FF
  ld c,32
  call BDOS
  ld (VHOLDUSR),a
  ld a,(VHUSER)
  ld e,a
  ld c,32
  call BDOS
  ld a,(VHADR)
  ld (VTFCA),a
  ld a,(VHWDR)
  ld (VTFCB),a
  ld hl,VHAOPEN
  ld (VHFPTR),hl
  ld hl,VTFCA
  ld (VTFPTR),hl
  call VHCLEAN
  ld hl,VHBOPEN
  ld (VHFPTR),hl
  ld hl,VTFCB
  ld (VTFPTR),hl
  call VHCLEAN
  ld a,(VHOLDUSR)
  ld e,a
  ld c,32
  call BDOS
  ld a,(VHAOPEN)
  ld hl,VHBOPEN
  or (hl)
  jr nz,.poison
  xor a
  ld (VHACT),a
  ld a,(VHERR)
  ld (VERR),a
  ret

.poison:
  ld a,2
  ld (VHACT),a
  jp VIO

VHCLEAN:
  ld hl,(VHFPTR)
  ld a,(hl)
  or a
  ret z
  ld (hl),2
  xor a
  ld (VERR),a
  call VTFOPEN
  ld a,(VERR)
  or a
  jr nz,.error
  call VTFCLOSE
  ld a,(VERR)
  or a
  jr nz,.error
  ld hl,(VHFPTR)
  ld (hl),0
  ret

.error:
  ld a,2
  ld (VHERR),a
  ret

VHPOL:    DB    0
VHMODE:   DB    0
VHACT:    DB    0
VHAOPEN:  DB    0
VHBOPEN:  DB    0
VHADR:    DB    1
VHWDR:    DB    2
VHUSER:   DB    0
VHOLDUSR: DB    0
VHERR:    DB    0
VHFPTR:   DW    0
