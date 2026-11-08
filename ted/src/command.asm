; Command-tail parser for EDIT and
; EDIT NAME.EXT.

; EditorCommandLength

COMLEN    EQU   $0080

; EditorCommandStart

COMSTA    EQU   $0081

; EditorCommandCodeStart

COMCODST:

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL,IX
; EditorPrepareCommand

PRECOM:
  ld hl,DEFNAM
  ld de,FCB
  call BUILDFCB
  ld (SAVSTA),a
  ld a,(COMLEN)
  ld b,a
  ld hl,COMSTA
  call COMSKISP
  jr z,COMREA
  ld (SAVSTA),a

; Parse the name in the B bytes at HL
; (spaces already skipped) into the FCB,
; with the command line's rules. Carry
; and A = ERRCOM when it is not one CP/M
; 8.3 name with no drive, or names a
; reserved extension. The FCB's drive is
; the project's, SESDRV, so a name typed
; at a prompt stays on its drive.
;@ROUTINE in B,HL out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL,IX
; EditorCommandName

COMNAME:
  push hl
  ld c,b
  push bc
  ld a,(SESDRV)  ; the project's drive,
                 ; 0 for the current
                 ; drive
  ld (FCB),a
  ld hl,FCB+1
  ld de,FCB+2
  ld bc,10
  ld (hl),' '
  ldir
  pop bc
  pop hl
  call COMPARNA
  jr c,COMINV
  call COMSKISP
  jr nz,COMINV

; EditorCommandReady

COMREA:
  ld hl,FCB+9
  ld de,BACEXT
  call COMEXTEQ
  jr z,COMINV
  ld hl,FCB+9
  ld de,TEMEXT
  call COMEXTEQ
  jr z,COMINV
  xor a
  ret

; EditorCommandInvalid

COMINV:
  ld a,ERRCOM
  scf
  ret

;@ROUTINE in B,HL out A,B,HL,zero clobbers carry,sign,parity,halfCarry
; EditorCommandSkipSpaces

COMSKISP:
  ld a,b
  or a
  ret z
  ld a,(hl)
  cp ' '
  ret nz
  inc hl
  dec b
  jr COMSKISP

;@ROUTINE in B,HL out A,B,HL,carry,zero clobbers sign,parity,halfCarry,C,D,IX
; EditorCommandParseName

COMPARNA:
  ld ix,FCB+1
  ld d,8
  ld c,0

; EditorCommandNameByte

COMNAMBY:
  ld a,b
  or a
  jr z,COMNAMDO
  ld a,(hl)
  cp ' '
  jr z,COMNAMDO
  cp '.'
  jr nz,COMNAMDA
  ld a,d
  cp 8
  jr nz,COMNAMBA
  ld a,c
  or a
  jr z,COMNAMBA
  ld ix,FCB+9
  ld d,3
  ld c,0
  jr COMNAMTA

; EditorCommandNameData

COMNAMDA:
  cp 'a'
  jr c,COMNAMCH
  cp 'z'+1
  jr nc,COMNAMCH
  and $DF

; EditorCommandNameCheck

COMNAMCH:
  cp '!'
  jr c,COMNAMBA
  cp $7F
  jr nc,COMNAMBA
  cp '*'
  jr c,COMFILHI
  cp '-'
  jr c,COMNAMBA
  cp '/'
  jr z,COMNAMBA
  cp ':'
  jr c,COMFILHI
  cp '@'
  jr c,COMNAMBA

; EditorCommandFilenameHigh

COMFILHI:
  cp '['
  jr c,COMFILRE
  cp '^'
  jr c,COMNAMBA
  cp '_'
  jr z,COMNAMBA

; EditorCommandFilenameReady

COMFILRE:
  or a
  inc c
  push af
  ld a,d
  cp c
  jr c,COMNAMOV
  pop af
  ld (ix+0),a
  inc ix

; EditorCommandNameTake

COMNAMTA:
  inc hl
  dec b
  jr COMNAMBY

; EditorCommandNameDone

COMNAMDO:
  ld a,c
  or a
  jr z,COMNAMBA
  ret

; EditorCommandNameOverflow

COMNAMOV:
  pop af

; EditorCommandNameBad

COMNAMBA:
  scf
  ret

;@ROUTINE in DE,HL out A,zero clobbers carry,sign,parity,halfCarry,B,DE,HL
; EditorCommandExtensionEqual

COMEXTEQ:
  ld b,3

; EditorCommandExtensionLoop

COMEXTLO:
  ld a,(de)
  cp (hl)
  ret nz
  inc de
  inc hl
  djnz COMEXTLO
  xor a
  ret

; EditorCommandCodeEnd

COMCODEN:
