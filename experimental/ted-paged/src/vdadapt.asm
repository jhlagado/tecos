; Changed-range comparison adapter.
; Fill each read up to request/EOF;
; VAREAD can stop at span/record edge.
; New sparse read accumulation buffer.

DOCLEN    EQU   VDOC
EDITPOS   EQU   VPOS
READLEN   EQU   VTREQ
READBUF   EQU   $4880
PUTBUF    EQU   VAPUT
DELETE    EQU   VECUT
PUTLEN    EQU   VACOUNT

EDINIT:
  call VWINIT
  jp VWERROR

VWINIT:
  call VAOPEN
  ld a,(VERR)
  or a
  ret nz
  ld hl,VTLENA
  call NONZERO
  ret z
  xor a
  ld (VSPEC),a
  ld hl,VSPEC+1
  call ZERO32
  ld hl,VSPEC+5
  ld de,VTLENA
  call COPY32
  call VLEAF
  ld a,(VERR)
  or a
  ret nz
  ld hl,(VRESULT)
  ld (VTARGET),hl
  jp VSELECT

EDREPL:
  call VDREPL
  jp VWERROR

; Closing detaches the window only.
; Private files are not reclaimed.

EDCLOSE:
  call VAEND
  jp VWERROR

EDREAD:
  call VWRUN
  jp VWERROR

VWRUN:
  ld hl,0
  ld (RCOUNT),hl
  xor a
  ld (VERR),a
  ld hl,(READLEN)
  ld de,129
  or a
  sbc hl,de
  jp nc,VRANGE
  ld hl,(READLEN)
  ld (VWREQ),hl
  ld (VWLEFT),hl
  ld hl,VWRPOS
  ld de,EDITPOS
  call COPY32
  ld hl,VWRAT
  ld de,EDITPOS
  call COPY32
  ld hl,READBUF
  ld (VWOUT),hl

.loop:
  ld hl,(VWLEFT)
  ld a,h
  or l
  jr z,.done
  ld (READLEN),hl
  ld hl,EDITPOS
  ld de,VWRAT
  call COPY32
  call VAREAD
  ld a,(VERR)
  or a
  jr nz,.failed
  ld a,(VTN)
  or a
  jr z,.done
  ld c,a
  ld b,0
  ld (VWCHUNK),bc
  ld hl,VTOUT
  ld de,(VWOUT)
  ldir
  ld (VWOUT),de
  ld hl,(RCOUNT)
  ld de,(VWCHUNK)
  add hl,de
  ld (RCOUNT),hl
  ld hl,(VWLEFT)
  or a
  sbc hl,de
  ld (VWLEFT),hl
  ld hl,VWPART
  call ZERO32
  ld hl,(VWCHUNK)
  ld (VWPART),hl
  ld hl,VWRAT
  ld de,VWPART
  call ADD32
  jr .loop

.failed:
  ld hl,0
  ld (RCOUNT),hl

.done:
  ld hl,EDITPOS
  ld de,VWRPOS
  call COPY32
  ld hl,(VWREQ)
  ld (READLEN),hl
  ret

; Window insertion also rejects its
; known document-size ceiling in RAM.
; Other W03 window code is unchanged.

VWINS:
  call WREADY
  ret nz
  ld a,(WCHAR)
  cp $1A
  ld a,6
  jp z,WERROR
  ld a,(VDOC+3)
  or a
  jp nz,WRANGE
  ld a,(VDOC+2)
  cp $FF
  jp nz,WINS
  call WGETLEN
  ld hl,WDOC
  ld de,VWMAX
  call CMP32
  jp c,WRANGE
  jp z,WRANGE
  jp WINS

; Preserve SUB code 6 for the window.
; Backend context code 6 becomes 8.

VWERROR:
  ld a,(VERR)
  cp 6
  jr nz,.store
  ld a,8

.store:
  ld (EDERR),a
  or a
  ret

; Exact PG1 increment primitive.

COUNT:
  inc (hl)
  ret nz
  inc hl
  inc (hl)
  ret nz
  inc hl
  inc (hl)
  ret nz
  inc hl
  inc (hl)
  ret

EDERR:    DB    0
RCOUNT:   DW    0
VWREQ:    DW    0
VWLEFT:   DW    0
VWOUT:    DW    0
VWCHUNK:  DW    0
VWRPOS:   DS    4
VWRAT:    DS    4
VWPART:   DS    4
VWMAX:    DB    $FF,$FF,$FF,0
