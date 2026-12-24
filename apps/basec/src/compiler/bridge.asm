; The editor sent NAME.BAS /ccccssss.
; Keep a private reply line before the
; first disk access reuses 0080h. Only
; accept a checked name and eight A..P
; digits, never an arbitrary command.

bcStart:
  ld a,($80)
  cp 16
  jr c,bcDirect
  cp 27
  jr nc,bcDirect
  ld l,a
  ld h,0
  ld de,$78
  add hl,de      ; slash before digits
  ld a,(hl)
  cp '/'
  jr nz,bcDirect
  dec hl
  ld a,(hl)
  cp 32
  jp nz,usage
  inc hl
  inc hl
  ld b,8
  ld de,0
bcDigits:
  ld a,(hl)
  inc hl
  sub 'A'
  cp 16
  jp nc,usage
  ex de,hl
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl
  or l
  ld l,a
  ex de,hl
  djnz bcDigits
  ld (BcSum),de
  ld a,($80)
  ld c,a
  sub 10
  ld ($80),a
  push bc
  call cmdLine
  pop bc
  jr bcType

; Shell builds have no editor reply.
bcDirect:
  call cmdLine
  ld c,0
bcType:
  ld hl,SRCFCB+9
  ld de,BasType
  ld b,3
bcExt:
  ld a,(de)
  cp (hl)
  jp nz,usage
  inc hl
  inc de
  djnz bcExt
  ld a,c
  or a
  jr z,bcCheck

  ld hl,$81
  ld de,BcName
  ldir
  ld (BcEnd),de
bcCheck:

; Never replace the editor, compiler
; or legacy tool with a generated COM.

  ld hl,SRCFCB+1
  ld de,BcNames
  ld b,4
bcGuard:
  push bc
  push hl
  ld b,8
  ld c,0
bcCmp:
  ld a,(de)
  xor (hl)
  or c
  ld c,a
  inc de
  inc hl
  djnz bcCmp
  pop hl
  pop bc
  jp z,proTecT
  djnz bcGuard
  ret

bcVerify:
  ld hl,(BcEnd)
  ld a,h
  or l
  ret z          ; shell build

  ld hl,(BcSum)
  ld de,(HASH)
  or a
  sbc hl,de
  jp nz,changed
  ret

; Success and failure both warm boot
; into BASE. BDOS 108 has already seen
; the result. No session file exists.

; DE names the first diagnostic.
; Keep the physical row for language
; errors only. File and library errors
; must never select a source line.

bcWhy:
  ld hl,BcErrors
  ld b,8
bcFind:
  ld a,(hl)
  inc hl
  cp e
  ld a,(hl)
  inc hl
  jr nz,bcSkip
  cp d
  jr z,bcHit
bcSkip:
  inc hl         ; skip reason byte
  djnz bcFind
  ld a,'1'       ; other source error
  jr bcCode
bcHit:
  ld a,(hl)
bcCode:
  ld (BcStatus),a
  cp '5'
  ret c
  ld hl,0
  ld (PHYSLN),hl
  ret

BcErrors:
  DW SliceMsg
  DB '2'
  DW OrdMsg
  DB '3'
  DW CapMsg
  DB '4'
  DW IoMsg
  DB '5'
  DW ExistMsg
  DB '5'
  DW LibMMsg
  DB '6'
  DW LibBMsg
  DB '6'
  DW ChngMsg
  DB '7'
BcStatus: DB    '0'

bcReply:
  ld de,(BcEnd)
  ld a,d
  or e
  jp z,0         ; shell or bad request
  ld hl,(PHYSLN)
  ld b,4
bcRow:
  xor a
  ld c,4
bcShift:
  add hl,hl
  rla
  dec c
  jr nz,bcShift
  add a,'A'
  ld (de),a
  inc de
  djnz bcRow
  ld a,(BcStatus)
  ld (de),a
  inc de
  ld hl,OkMsg
  ld a,(ERRLEN)
  or a
  jr z,bcCopy
  ld hl,SRCBUF
bcCopy:
  ld b,72
bcText:
  ld a,(hl)
  cp 32
  jr c,bcDone
  cp '!'
  jr z,bcDone
  cp '$'
  jr z,bcDone
  ld (de),a
  inc hl
  inc de
  djnz bcText
bcDone:
  xor a
  ld (de),a
  ld de,BcBase
  ld a,($50)
  or a
  jr z,bcReturn
  add a,'A'-1
  ld (BcDrive),a
  ld de,BcDrive
bcReturn:
  ld c,26
  call 5
  ld c,47
  call 5
  jp 0

BcNames:  DB    "BASE    BASEC   "
          DB    "BAZC    BAZ     "

; The end of the reply, or 0 for none.
; It is in the image, as an exit before
; the workspace is cleared reads it.
; BcDrive and BcBase are the image's
; last bytes, and BcName follows them.
; The reply runs on into NUMWORK, which
; no exit uses.

BcEnd:    DW    0
