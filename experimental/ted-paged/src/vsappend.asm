; Owned private byte append candidate.
; Source immutable, ordinary text.
; Record-aligned log, no reset import.
; Fail uncertainty freezes appends.

VAPUT     EQU   $4400
VABUF     EQU   $4800

; Metadata initialized, root empty,
; backing unopened. Refuse old log.
; Fixed names, captured drive/user.

VAOPEN:
  ld a,1
  call VGUARD
  ld a,(VERR)
  or a
  ret nz
  ld a,(VAREADY)
  or a
  jp nz,VBUSY
  ld a,(VTREADY)
  ld hl,VHACT
  or (hl)
  jp nz,VBUSY
  ld hl,(VROOT)
  ld a,h
  or l
  jp nz,VBUSY
  ld hl,VDOC
  call NONZERO
  jp nz,VBUSY
  ld a,(VWORK)
  ld (VAWORK),a
  ld (VAFCB),a
  ld (VTFCB),a
  ld a,(VUSER)
  ld (VAUSER),a
  ld hl,VANAME
  ld de,VTFCB+1
  ld bc,11
  ldir
  call VTDROP
  ld hl,VTFCA
  ld (VTFPTR),hl
  call VTSCAN
  ld a,(VERR)
  or a
  ret nz
  ld hl,VTLENA
  ld de,VTLEN
  call COPY32
  call VACLEAR
  ld de,VAFCB
  ld c,15
  call BDOS
  inc a
  jp nz,VBUSY
  ld a,h
  or a
  jp nz,VIO
  ld a,2
  ld (VAREADY),a
  call VACLEAR
  ld de,VAFCB
  ld c,22
  call BDOS
  inc a
  jp z,VIO
  call VADRAIN
  ld a,(VERR)
  or a
  ret nz
  ld hl,VATAIL
  call ZERO32
  ld hl,VTLENB
  call ZERO32
  ld a,1
  ld (VAREADY),a
  ld (VTREADY),a
  ret

VACLEAR:
  ld hl,VAFCB+12
  ld de,VAFCB+13
  ld bc,23
  ld (hl),0
  ldir
  ret

VAGUARD:
  ld a,(VAACT)
  or a
  jp nz,VBUSY
  ld a,1
  call VGUARD
  ld a,(VERR)
  or a
  ret nz
  ld a,(VHACT)
  or a
  jp nz,VBUSY
  ld a,(VAREADY)
  cp 2
  jp z,VFROZEN
  cp 1
  jp nz,VCLOSED
  ld a,(VAUSER)
  ld hl,VUSER
  cp (hl)
  jp nz,VCONFL
  ld a,(VAWORK)
  ld hl,VWORK
  cp (hl)
  jp nz,VCONFL
  ld hl,VAFCB
  cp (hl)
  jp nz,VCONFL
  ld hl,VTFCB
  cp (hl)
  jp nz,VCONFL
  ret

; Guarded append-candidate reading.
; Raw metadata/text APIs stay private.

VAREAD:
  xor a
  ld (VTN),a
  ld a,(VAACT)
  or a
  jp nz,VBUSY
  jp VTREAD

VABEGIN:
  ld a,(VAACT)
  or a
  jp nz,VBUSY
  jp VHBEGIN

VAEND:
  ld a,(VAACT)
  or a
  jp nz,VBUSY
  jp VHEND

; VPOS/cut and 0..1024 bytes VAPUT.
; Reject SUB before any file operation.
; All log writes/readback precede edit.

VAEDIT:
  call VAGUARD
  ld a,(VERR)
  or a
  ret nz
  ld hl,(VACOUNT)
  ld de,1025
  or a
  sbc hl,de
  jp nc,VRANGE
  ld hl,(VACOUNT)
  ld b,h
  ld c,l
  ld a,b
  or c
  jr z,.geometry
  ld hl,VAPUT

.text:
  ld a,(hl)
  cp $1A
  jp z,VRANGE
  inc hl
  dec bc
  ld a,b
  or c
  jr nz,.text

.geometry:
  ld hl,VPOS
  ld de,VDOC
  call CMP32
  jp c,VRANGE
  ld hl,VATEMP
  ld de,VDOC
  call COPY32
  ld hl,VATEMP
  ld de,VPOS
  call SUB32
  ld hl,VECUT
  ld de,VATEMP
  call CMP32
  jp c,VRANGE
  ld hl,VATEMP
  ld de,VDOC
  call COPY32
  ld hl,VATEMP
  ld de,VECUT
  call SUB32
  ld hl,VAADD
  call ZERO32
  ld hl,(VACOUNT)
  ld (VAADD),hl
  ld hl,VATEMP
  ld de,VAADD
  call ADD32
  ld a,(VATEMP+3)
  or a
  jp nz,VRANGE
  ld a,(VEMODE)
  cp 2
  jp nc,VRANGE
  ld a,(VQMODE)
  cp 2
  jp nc,VRANGE
  or a
  jr z,.root
  ld a,(VQSIZE)
  dec a
  cp 32
  jp nc,VRANGE

.root:
  xor a
  ld (VEHEIGHT),a
  ld hl,(VROOT)
  ld a,h
  or l
  jr nz,.check
  ld hl,VDOC
  call NONZERO
  jp nz,VBAD
  jr .admit

.check:
  ld (VNODE),hl
  call VGET
  ld a,(VERR)
  or a
  ret nz
  ld a,(VBUF+1)
  ld (VEHEIGHT),a
  ld hl,VDOC
  ld de,VBUF+4
  call CMP32
  jp nz,VBAD

.admit:
  call VSPREF
  ld a,(VERR)
  or a
  ret nz
  ld hl,(VACOUNT)
  ld a,h
  or l
  jr z,.delete
  call VEBUDGET
  ld a,(VERR)
  or a
  ret nz
  call VAAPP
  ld a,(VERR)
  or a
  ret nz
  ld a,1
  ld (VEHAS),a
  jr VAPUB

.delete:
  xor a
  ld (VEHAS),a
  ld a,1
  ld (VAACT),a

VAPUB:
  call VEDIT
  xor a
  ld (VAACT),a
  ret

; Reserve attempted range before I/O.
; Never reuse a range after uncertainty.
; Certified orphan bytes may remain if
; later metadata construction fails.

VAAPP:
  ld hl,VABASE
  ld de,VATAIL
  call COPY32
  ld hl,(VACOUNT)
  ld de,127
  add hl,de
  ld a,l
  and $80
  ld l,a
  ld (VAADD),hl
  xor a
  ld (VAADD+2),a
  ld (VAADD+3),a
  ld hl,VATEMP
  ld de,VATAIL
  call COPY32
  ld hl,VATEMP
  ld de,VAADD
  call ADD32
  ld hl,VATEMP
  ld de,VALIMIT
  call CMP32
  jp c,VRANGE
  ld hl,VATAIL
  ld de,VATEMP
  call COPY32
  ld a,1
  ld (VAACT),a
  call VTDROP
  ld hl,VAFCB
  ld (VTFPTR),hl
  call VTFOPEN
  ld a,(VERR)
  or a
  jp nz,VAFROZE
  call VARESET

.write:
  call VABUILD
  call VANUM
  ld de,VABUF
  ld c,26
  call BDOS
  ld de,VAFCB
  ld c,34
  call BDOS
  or a
  jp nz,VAFROZE
  call VANEXT
  jr nz,.write
  call VADRAIN
  ld a,(VERR)
  or a
  jp nz,VAFROZE
  ld hl,VAFCB
  ld (VTFPTR),hl
  call VTFOPEN
  ld a,(VERR)
  or a
  jp nz,VAFROZE
  call VARESET

.verify:
  call VABUILD
  ld hl,VTOFF
  ld de,VAPOS
  call COPY32
  call VTFREAD
  or a
  jp nz,VAFROZE
  ld hl,VABUF
  ld de,VTBUF
  ld b,128

.byte:
  ld a,(de)
  cp (hl)
  jp nz,VAFROZE
  inc hl
  inc de
  djnz .byte
  call VANEXT
  jr nz,.verify
  call VTFCLOSE
  ld a,(VERR)
  or a
  jp nz,VAFROZE
  ld hl,VTLENB
  ld de,VATAIL
  call COPY32
  ld a,1
  ld (VSPEC),a
  ld hl,VSPEC+1
  ld de,VABASE
  call COPY32
  ld hl,VSPEC+5
  call ZERO32
  ld hl,(VACOUNT)
  ld (VSPEC+5),hl
  ret

VARESET:
  ld hl,VAPOS
  ld de,VABASE
  call COPY32
  ld hl,VAPUT
  ld (VAINPTR),hl
  ld hl,(VACOUNT)
  ld (VALEFT),hl
  ret

; Build full expected record, SUB pad.
; Caller input is never modified.

VABUILD:
  ld hl,VABUF
  ld de,VABUF+1
  ld bc,127
  ld (hl),$1A
  ldir
  ld hl,(VALEFT)
  ld de,128
  or a
  sbc hl,de
  jr c,.partial
  ld bc,128
  jr .copy

.partial:
  ld bc,(VALEFT)

.copy:
  ld (VACHUNK),bc
  ld hl,(VAINPTR)
  ld de,VABUF
  ldir
  ld (VAINPTR),hl
  ld hl,(VALEFT)
  ld de,(VACHUNK)
  or a
  sbc hl,de
  ld (VALEFT),hl
  ret

VANEXT:
  ld hl,VAPOS
  ld de,VASTEP
  call ADD32
  ld hl,(VALEFT)
  ld a,h
  or l
  ret

VANUM:
  ld hl,VTREC
  ld de,VAPOS
  call COPY32
  ld b,7

.shift:
  ld hl,VTREC+3
  srl (hl)
  dec hl
  rr (hl)
  dec hl
  rr (hl)
  dec hl
  rr (hl)
  djnz .shift
  ld hl,VTREC
  ld de,VAFCB+33
  ld bc,3
  ldir
  ret

VADRAIN:
  ld de,VAFCB
  ld c,16
  call BDOS
  inc a
  call z,VIO
  ld e,0
  ld c,48
  call BDOS
  or a
  call nz,VIO
  ret

; Do not close an uncertain zero FCB.
; No automatic reuse/deletion/recovery.
; Accepted roots/old log ceiling stay.

VAFROZE:
  ld a,2
  ld (VAREADY),a
  xor a
  ld (VAACT),a
  jp VIO

VAREADY:  DB    0
VAACT:    DB    0
VAWORK:   DB    0
VAUSER:   DB    0
VACOUNT:  DW    0
VALEFT:   DW    0
VACHUNK:  DW    0
VAINPTR:  DW    0
VATAIL:   DS    4
VABASE:   DS    4
VAPOS:    DS    4
VATEMP:   DS    4
VAADD:    DS    4
VASTEP:   DB    128,0,0,0
VALIMIT:  DB    0,0,$80,0
VANAME:   DB    "VLOG    VXP"
VAFCB:    DB    2,"VLOG    VXP"
  DS 24
