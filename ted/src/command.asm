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
; the session's, SesDrv, so a name typed
; at a prompt stays on its drive.
;@ROUTINE in B,HL out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL,IX
; EditorCommandName

comName:
  ld a,(SesDrv)  ; the session's drive,
                 ; 0 for the current
                 ; drive
  ld (Fcb),a
  ld ix,Fcb+1
  call comNamX
  jr c,comInv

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

; Parses the name in the B bytes at HL
; into the 11 bytes at IX, blanks
; first. Returns carry if it is not one
; 8.3 name with nothing after it.
;@ROUTINE in B,HL,IX out A,B,HL,carry,zero clobbers sign,parity,halfCarry,C,DE,IX

comNamX:
  push hl
  push bc
  push ix
  pop hl
  ld d,h
  ld e,l
  inc de
  ld (hl),' '
  ld bc,10
  ldir
  pop bc
  pop hl
  call comParNa
  ret c
  call comSkiSp
  ret z          ; Nothing after it,
                 ; carry clear.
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

;@ROUTINE in B,HL,IX out A,B,HL,carry,zero clobbers sign,parity,halfCarry,C,D,IX
; EditorCommandParseName

comParNa:
  ld d,8
  ld c,0

; EditorCommandNameByte

.namBy:
  ld a,b
  or a
  jr z,.namDo
  ld a,(hl)
  cp ' '
  jr z,.namDo
  cp '.'
  jr nz,.namDa
  ld a,d
  cp 8
  jr nz,.namBa
  ld a,c
  or a
  jr z,.namBa

; IX on to the type, past the name's
; blanks.

.namPa:
  bit 3,c        ; C is 8 at the type.
  jr nz,.namTy
  inc ix
  inc c
  jr .namPa

.namTy:
  ld d,3
  ld c,0
  jr .namTa

; EditorCommandNameData

.namDa:
  call comFold
  call comNchr
  jr c,.namBa

; EditorCommandFilenameReady

  or a
  inc c
  push af
  ld a,d
  cp c
  jr c,.namOv
  pop af
  ld (ix+0),a
  inc ix

; EditorCommandNameTake

.namTa:
  inc hl
  dec b
  jr .namBy

; EditorCommandNameDone

.namDo:
  ld a,c
  or a
  jr z,.namBa
  ret

; EditorCommandNameOverflow

.namOv:
  pop af

; EditorCommandNameBad

.namBa:
  scf
  ret

; Folds A to upper case, as Edit and the
; CCP fold names. Takes A. Returns A.
; Changes A.

comFold:
  cp 'a'
  ret c          ; Below the lower-case
                 ; letters.
  cp 'z'+1
  ret nc         ; Above them.
  and $DF        ; Bit 5 is all that
                 ; differs.
  ret

; Tests one name character against
; Edit's rule. Each comparison splits
; off a range, allowed or refused. Takes
; A. Returns carry if it's refused.
; Changes nothing but the flags.

comNchr:
  cp '!'
  ret c          ; Controls and the
                 ; blank are refused.
  cp $7F
  ccf            ; DEL and above are
                 ; refused.
  ret c
  cp '*'
  ccf            ; ! to ) are allowed.
  ret nc
  cp '-'
  ret c          ; * + , are refused.
  jr z,.nch8     ; - is allowed.
  cp '0'
  ret c          ; . and / are refused.
  cp ':'
  ccf            ; Digits are allowed.
  ret nc
  cp '@'
  ret c          ; : to ? are refused.
  cp '['

;@ and the letters are allowed.

  ccf
  ret nc
  cp '^'
  ret c          ; [ \ ] are refused.
  cp '_'         ; Only _ remains to
                 ; refuse.
  jr nz,.nch8    ; ^ and what is past _
                 ; are allowed.
  scf            ; _ itself is refused.
  ret

; Allowed: carry clear.

.nch8:
  or a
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
