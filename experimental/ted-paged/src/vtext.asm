; Read-only ordinary-text backing.
; Fixed diagnostic names, no Save.
; No cached source identity/recovery.
; Caller excludes external changes.
; Private FCBs; explicit drives/user.

VTBUF     EQU   $4300
VTOUT     EQU   $4380

; Scan both files to first SUB/EOF.
; Do not create or write either file.
; Publish ready only after both close.

VTOPEN:
  xor a
  call VGUARD
  ld a,(VERR)
  or a
  ret nz
  ld a,(VTREADY)
  or a
  jp nz,VBUSY
  call VTDROP
  ld a,(VWORK)
  ld (VTFCB),a
  ld hl,VTFCA
  ld (VTFPTR),hl
  call VTSCAN
  ld a,(VERR)
  or a
  ret nz
  ld hl,VTLENA
  ld de,VTLEN
  call COPY32
  ld hl,VTFCB
  ld (VTFPTR),hl
  call VTSCAN
  ld a,(VERR)
  or a
  ret nz
  ld hl,VTLENB
  ld de,VTLEN
  call COPY32
  ld a,1
  ld (VTREADY),a
  ret

VTFOPEN:
  ld hl,(VTFPTR)
  ld de,12
  add hl,de
  ld b,24
  xor a

.clear:
  ld (hl),a
  inc hl
  djnz .clear
  ld de,(VTFPTR)
  ld c,15
  call BDOS
  inc a
  jp z,VIO
  ret

VTFCLOSE:
  ld de,(VTFPTR)
  ld c,16
  call BDOS
  inc a
  call z,VIO
  ret

VTSCAN:
  ld hl,VTLEN
  call ZERO32
  call VTFOPEN
  ld a,(VERR)
  or a
  ret nz

.record:
  ld de,VTBUF
  ld c,26
  call BDOS
  ld de,(VTFPTR)
  ld c,20
  call BDOS
  cp 1
  jp z,VTFCLOSE
  or a
  jr nz,.bad
  ld hl,VTBUF
  ld b,128

.byte:
  ld a,(hl)
  cp $1A
  jp z,VTFCLOSE
  inc hl
  push hl
  push bc
  ld hl,VTLEN
  ld de,VTONE
  call ADD32
  pop bc
  pop hl
  ld a,(VTLEN+3)
  or a
  jr nz,.range
  djnz .byte
  jr .record

.range:
  call VRANGE
  jp VTFCLOSE

.bad:
  call VIO
  jp VTFCLOSE

; Random record for VTOFF / 128.
; Return BDOS status, do not classify.

VTFREAD:
  ld hl,VTREC
  ld de,VTOFF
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
  ld hl,(VTFPTR)
  ld de,33
  add hl,de
  ex de,hl
  ld hl,VTREC
  ld bc,3
  ldir
  ld de,VTBUF
  ld c,26
  call BDOS
  ld de,(VTFPTR)
  ld c,33
  jp BDOS

VTGUARD:
  xor a
  call VGUARD
  ld a,(VERR)
  or a
  ret nz
  ld a,(VTREADY)
  cp 1
  jp nz,VCLOSED
  jp VHCHK

; Validate kind/offset/length against
; the scanned backing, without I/O.
; HL = 9-byte span; VERR on failure.

VTBOUND:
  ld (VTSPTR),hl
  ld a,(hl)
  cp 2
  jp nc,VRANGE
  ld de,VTLENA
  or a
  jr z,.which
  ld de,VTLENB

.which:
  ld (VTLIMIT),de
  inc hl
  ex de,hl
  ld hl,VTEND
  call COPY32
  ld hl,(VTSPTR)
  ld de,5
  add hl,de
  ex de,hl
  ld hl,VTEND
  call ADD32
  ld a,(VTEND+3)
  or a
  jp nz,VRANGE
  ld hl,VTEND
  ld de,(VTLIMIT)
  call CMP32
  jp c,VRANGE
  ret

; Validated metadata edit over fixed
; backing snapshots. No byte append.

VTEDIT:
  call VTGUARD
  ld a,(VERR)
  or a
  ret nz
  ld a,(VEHAS)
  cp 1
  jr nz,.edit
  ld hl,VSPEC
  call VTBOUND
  ld a,(VERR)
  or a
  ret nz

.edit:
  jp VEDIT

; VPOS input, VTREQ 1..128. Return
; VTN bytes in VTOUT, at most one span
; and backing record. EOF = 0, no I/O.
; Error exposes zero bytes. VPOS stays.
; Scoped chunks await final VHEND.

VTREAD:
  xor a
  ld (VTN),a
  call VTGUARD
  ld a,(VERR)
  or a
  ret nz
  ld a,(VTMODE)
  cp 4
  jp nc,VRANGE
  ld hl,(VTREQ)
  dec hl
  ld a,h
  or a
  jp nz,VRANGE
  ld a,l
  cp 128
  jp nc,VRANGE
  ld hl,VPOS
  ld de,VDOC
  call CMP32
  jp c,VRANGE
  ret z
  call VTFIND
  ld a,(VERR)
  or a
  ret nz
  ld hl,VSPAN
  call VTBOUND
  ld a,(VERR)
  or a
  ret nz
  call VFSAVE
  ld hl,VTOFF
  ld de,VSPAN+1
  call COPY32
  ld hl,VTFCA
  ld a,(VSPAN)
  or a
  jr z,.file
  ld hl,VTFCB

.file:
  ld (VTFPTR),hl
  ld a,(VTOFF)
  and 127
  ld (VTDELTA),a
  ld b,a
  ld a,128
  sub b
  ld b,a
  ld a,(VTREQ)
  cp b
  jr nc,.span
  ld b,a

.span:
  ld a,(VSPAN+6)
  ld hl,VSPAN+7
  or (hl)
  inc hl
  or (hl)
  jr nz,.count
  ld a,(VSPAN+5)
  cp b
  jr nc,.count
  ld b,a

.count:
  ld a,b
  ld (VTCOPY),a
  call VTLOAD
  ld a,(VERR)
  or a
  ret nz
  ld a,(VTDELTA)
  ld e,a
  ld d,0
  ld hl,VTBUF
  add hl,de
  ld de,VTOUT
  ld a,(VTCOPY)
  ld c,a
  ld b,0
  ldir
  ld a,(VTCOPY)
  ld (VTN),a
  ret

VTREADY:  DB    0
VTREQ:    DW    128
VTN:      DB    0
VTCOPY:   DB    0
VTDELTA:  DB    0
VTFPTR:   DW    0
VTSPTR:   DW    0
VTLIMIT:  DW    0
VTOFF:    DS    4
VTREC:    DS    4
VTEND:    DS    4
VTLEN:    DS    4
VTLENA:   DS    4
VTLENB:   DS    4
VTONE:    DB    1,0,0,0
VTFCA:    DB    1,"SOURCE  TXT"
  DS 24
VTFCB:    DB    2,"INSERT  TXT"
  DS 24
