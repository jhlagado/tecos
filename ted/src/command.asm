; Command-tail parser for EDIT and
; EDIT NAME.EXT.

; EditorCommandLength

COMLEN    EQU   $0080

; EditorCommandStart

COMSTA    EQU   $0081

; EditorCommandCodeStart

comCodSt:

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL,IX
; EditorPrepareCommand

preCom:
  ld hl,DefNam
  ld de,Fcb
  call buildFcb
  ld (SavSta),a
  ld a,(COMLEN)
  ld b,a
  ld hl,COMSTA
  call comSkiSp
  jr z,comRea
  ld (SavSta),a

; Parse the name in the B bytes at HL
; (spaces already skipped) into the Fcb,
; with the command line's rules. Carry
; and A = ERRCOM when it is not one CP/M
; 8.3 name with no drive, or names a
; reserved extension. The Fcb's drive is
; the project's, SesDrv, so a name typed
; at a prompt stays on its drive.
;@ROUTINE in B,HL out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL,IX
; EditorCommandName

comName:
  push hl
  ld c,b
  push bc
  ld a,(SesDrv)  ; the project's drive,
                 ; 0 for the current
                 ; drive
  ld (Fcb),a
  ld hl,Fcb+1
  ld de,Fcb+2
  ld bc,10
  ld (hl),' '
  ldir
  pop bc
  pop hl
  call comParNa
  jr c,comInv
  call comSkiSp
  jr nz,comInv

; EditorCommandReady

comRea:
  ld hl,Fcb+9
  ld de,BacExt
  call comExtEq
  jr z,comInv
  ld hl,Fcb+9
  ld de,TemExt
  call comExtEq
  jr z,comInv
  xor a
  ret

; EditorCommandInvalid

comInv:
  ld a,ERRCOM
  scf
  ret

;@ROUTINE in B,HL out A,B,HL,zero clobbers carry,sign,parity,halfCarry
; EditorCommandSkipSpaces

comSkiSp:
  ld a,b
  or a
  ret z
  ld a,(hl)
  cp ' '
  ret nz
  inc hl
  dec b
  jr comSkiSp

;@ROUTINE in B,HL out A,B,HL,carry,zero clobbers sign,parity,halfCarry,C,D,IX
; EditorCommandParseName

comParNa:
  ld ix,Fcb+1
  ld d,8
  ld c,0

; EditorCommandNameByte

comNamBy:
  ld a,b
  or a
  jr z,comNamDo
  ld a,(hl)
  cp ' '
  jr z,comNamDo
  cp '.'
  jr nz,comNamDa
  ld a,d
  cp 8
  jr nz,comNamBa
  ld a,c
  or a
  jr z,comNamBa
  ld ix,Fcb+9
  ld d,3
  ld c,0
  jr comNamTa

; EditorCommandNameData

comNamDa:
  cp 'a'
  jr c,comNamCh
  cp 'z'+1
  jr nc,comNamCh
  and $DF

; EditorCommandNameCheck

comNamCh:
  cp '!'
  jr c,comNamBa
  cp $7F
  jr nc,comNamBa
  cp '*'
  jr c,comFilHi
  cp '-'
  jr c,comNamBa
  cp '/'
  jr z,comNamBa
  cp ':'
  jr c,comFilHi
  cp '@'
  jr c,comNamBa

; EditorCommandFilenameHigh

comFilHi:
  cp '['
  jr c,comFilRe
  cp '^'
  jr c,comNamBa
  cp '_'
  jr z,comNamBa

; EditorCommandFilenameReady

comFilRe:
  or a
  inc c
  push af
  ld a,d
  cp c
  jr c,comNamOv
  pop af
  ld (ix+0),a
  inc ix

; EditorCommandNameTake

comNamTa:
  inc hl
  dec b
  jr comNamBy

; EditorCommandNameDone

comNamDo:
  ld a,c
  or a
  jr z,comNamBa
  ret

; EditorCommandNameOverflow

comNamOv:
  pop af

; EditorCommandNameBad

comNamBa:
  scf
  ret

;@ROUTINE in DE,HL out A,zero clobbers carry,sign,parity,halfCarry,B,DE,HL
; EditorCommandExtensionEqual

comExtEq:
  ld b,3

; EditorCommandExtensionLoop

comExtLo:
  ld a,(de)
  cp (hl)
  ret nz
  inc de
  inc hl
  djnz comExtLo
  xor a
  ret

; EditorCommandCodeEnd

comCodEn:
