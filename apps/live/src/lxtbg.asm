; Export and Run. Both reconcile first
; and refuse a project with faults or no
; bytes, so the last good NAME.COM
; stays.

E_FAULT   EQU   9   ; Faults, or empty.

ComType:  DB    "COM"

; "BIN", in ".BIN ".

BinType   EQU   BinDot+1

; Reconcile; carry and E_FAULT unless
; the target can run.

pjRun:
  call recon
  ld hl,(PjFlt)
  ld a,h
  or l
  jr nz,.not
  ld hl,(PjLen)
  ld a,h
  or l
  ret nz

.not:
  ld a,E_FAULT
  scf
  ret

; E: NAME.COM, or NAME.BIN when the
; origin is not 0100h. Carry and A the
; error if it fails: E_FAULT, or 8 for
; the files.

pjExp:
  call pjRun
  ret c

wrCom:
  call wrOpen
  jr c,.fail
  call wrTgt
  jr c,.fail
  ld hl,(PjOrg)  ; A COM at 0100h,
  dec h
  ld a,h
  or l
  ld hl,ComType
  jr z,.com
  ld hl,BinType  ; else a BIN.

.com:
  call wrClose
  ret nc

.fail:
  ld a,8
  scf
  ret

; G: the tail at HL, what follows the G,
; becomes the program's: at 0080h, upper
; case, and its first two names in the
; FCBs at 005Ch and 006Ch, as the CCP
; would leave them.

tail:
  push hl
  ld de,$0081
  ld b,0

.copy:
  ld a,(hl)
  or a
  jr z,.copied
  call upper
  ld (de),a
  inc hl
  inc de
  inc b
  ld a,b
  cp 126
  jr c,.copy

.copied:
  xor a
  ld (de),a
  ld a,b
  ld ($0080),a
  ld hl,$005C    ; Blank FCBs.
  ld b,$0080-$005C
  call zeroB
  ld hl,$005D
  call blank11
  ld hl,$006D
  call blank11
  pop hl
  ld de,$005C
  call tlName
  ld de,$006C

; The name at HL into the FCB at DE,
; after spaces: a drive with a colon, up
; to 8 characters, and a type after a
; dot. HL after it.

tlName:
  call skipSp
  ret z
  inc hl
  ld a,(hl)
  dec hl
  cp ':'
  jr nz,.name
  ld a,(hl)
  call upper
  sub '@'
  ld (de),a
  inc hl
  inc hl

.name:
  inc de
  ld b,8
  call .part

.skip:
  ld a,(hl)      ; Past a long name.
  call .end
  jr z,.ended
  inc hl
  jr .skip

.ended:
  cp '.'
  ret nz
  inc hl
  ld b,3

; Up to B characters at HL into DE,
; which moves on by B.

.part:
  ld a,(hl)
  call .end
  jr z,.pad
  call upper
  ld (de),a
  inc hl
  inc de
  djnz .part
  ret

.pad:
  inc de
  djnz .pad
  ret

; Z for the end of a name.

.end:
  or a
  ret z
  cp ' '
  ret z
  cp '.'
  ret

; Eleven spaces at HL.

blank11:
  ld b,11

; B spaces at HL. Keeps A.

blankB:
  ld (hl),' '
  inc hl
  djnz blankB
  ret

; A in upper case.

upper:
  cp 'a'
  ret c
  cp 'z'+1
  ret nc
  sub $20
  ret

; NAME.TBG for a single NAME.ASM,
; without comments or private symbols.

TbgType:  DB    "TBG"
TbgHead:  DB    "TDBG",4,0

; A out, through LineBuf. Keeps BC, DE,
; HL. If the write fails, the export
; does, from AsSp.

exOut:
  push bc
  push de
  push hl
  ld hl,ExN
  ld c,(hl)
  inc (hl)
  ld b,0
  ld hl,LineBuf
  add hl,bc
  ld (hl),a
  ld a,c
  cp 127
  jr nz,.done
  xor a
  ld (ExN),a
  ld bc,LineBuf
  call wrRec
  ld a,8
  jr c,exFail

.done:
  pop hl
  pop de
  pop bc
  ret

; The export fails, A the error.

exFail:
  ld sp,(AsSp)
  scf
  ret
