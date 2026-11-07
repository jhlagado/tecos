; Recoverable save using NAME.$$$
; and NAME.BAK.

; EditorSaveCodeStart

SAVCODST:

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorSave

SAVE:
  ld a,(FCB+1)
  cp ' '
  jp z,SAVUNNAM
  xor a
  ld (SAVSTA),a
  call SAVSETTE
  call SAVREQAB
  jr c,SAVCON
  call SAVSETBA
  call SAVREQAB
  jr nc,SAVPRERE

; EditorSaveConflict

SAVCON:
  ld a,STASAVCO
  jp SAVEFAIL

; EditorSavePreflightReady

SAVPRERE:
  call SAVSETTE
  ld c,22
  call TRACAL
  inc a
  jr z,SAVCREFA
  ld a,1
  ld (SAVSTA),a
  call SAVWRICO
  jr c,SAVWRIFA
  ld c,16
  call TRACAL
  inc a
  jr z,SAVCLOFA
  ld a,(FLAGS)
  rlca
  jr c,SAVINSTE
  call SAVCOPSE
  ld hl,TRAFCB
  call SAVBUIRE
  ld hl,$4142
  ld (TRAFCB+25),hl
  ld a,'K'
  ld (TRAFCB+27),a
  ld c,23
  call TRACAL
  inc a
  jr z,SAVRENFA
  ld a,3
  ld (SAVSTA),a

; EditorSaveInstallTemporary

SAVINSTE:
  call SAVSETTE
  ld hl,FCB
  call SAVBUIRE
  ld c,23
  call TRACAL
  inc a
  jr z,SAVRENFA
  ld a,(SAVSTA)
  dec a
  jr z,SAVSUC
  ld a,7
  ld (SAVSTA),a
  call SAVSETBA
  ld c,19
  call TRACAL
  inc a
  jr z,SAVRENFA

; EditorSaveSuccess

SAVSUC:
  xor a
  ld (SAVSTA),a
  ld a,(FLAGS)
  and $74
  ld (FLAGS),a
  ld a,STASAV
  ld (STATUS),a
  call SESSAV
  or a
  ret

; EditorSaveCreateFailure

SAVCREFA:
  ld a,STASAVCR
  jr SAVEFAIL

; EditorSaveWriteFailure

SAVWRIFA:
  ld a,STASAVWR
  jr SAVEFAIL

; EditorSaveCloseFailure

SAVCLOFA:
  ld a,STASAVCL
  jr SAVEFAIL

; EditorSaveRenameFailure

SAVRENFA:
  ld a,STASAVRE

; EditorSaveFail

SAVEFAIL:
  ld (STATUS),a
  call SAVROL
  scf
  ret

; An unnamed buffer asks for a name on
; the status row, checks it as the
; command line would and saves under it;
; a file of that name is not replaced.
; Escape leaves the buffer unnamed; a
; name that is not valid shows No name
; and rings the bell.
; EditorSaveUnnamed

SAVUNNAM:
  ld hl,DMA
  ld (hl),0
  ld de,SAVPRO
  call LITINP
  jr c,SAVUNCAN
  ld hl,DMA
  ld b,(hl)
  inc hl
  call COMSKISP
  jr z,SAVUNBAD
  call COMNAME
  jp nc,SAVE

; EditorSaveUnnamedBad

SAVUNBAD:
  ld a,' '       ; still unnamed
  ld (FCB+1),a
  ld a,STAUNNAM
  ld (STATUS),a
  scf
  ret

; EditorSaveUnnamedCancel

SAVUNCAN:
  xor a
  ld (STATUS),a
  ret

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorSaveRequireAbsent

SAVREQAB:
  ld c,15
  call TRACAL
  inc a
  jr z,SAVABS
  scf
  ret

; EditorSaveAbsent

SAVABS:
  xor a
  ret

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorSaveWriteContent

SAVWRICO:
  ld hl,0
  ld (SCRATCHA),hl
  ld hl,(LENGTH)
  ld (SCRATCHB),hl

; EditorSaveRecordLoop

SAVRECLO:
  ld hl,(SCRATCHB)
  ld a,h
  or l
  ret z
  ld de,128
  or a
  sbc hl,de
  jr c,SAVSHOCO
  ld hl,128
  jr SAVCOURE

; EditorSaveShortCount

SAVSHOCO:
  add hl,de

; EditorSaveCountReady

SAVCOURE:
  ld (SCRATCHC),hl
  ld hl,(SCRATCHA)
  call DOCREASP
  ret c
  push hl
  ld h,b
  ld l,c
  ld de,(SCRATCHC)
  or a
  sbc hl,de
  pop hl
  jr c,SAVSTARE
  ld a,(SCRATCHC)
  cp 128
  jr nz,SAVSTARE
  ex de,hl
  jr SAVRECRE

; EditorSaveStageRecord

SAVSTARE:
  ld hl,DMA
  ld de,DMA+1
  ld bc,127
  ld (hl),$1A
  ldir
  ld hl,(SCRATCHA)
  ld de,DMA
  ld bc,(SCRATCHC)
  call DOCREARA
  ret c
  ld de,DMA

; EditorSaveRecordReady

SAVRECRE:
  call SETDMA
  call SAVWRIRE
  ret c
  ld hl,(SCRATCHA)
  ld de,(SCRATCHC)
  add hl,de
  ld (SCRATCHA),hl
  ld hl,(SCRATCHB)
  or a
  sbc hl,de
  ld (SCRATCHB),hl
  jr SAVRECLO

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorSaveWriteRecord

SAVWRIRE:
  ld c,21
  call TRACAL
  or a
  ret z
  scf
  ret

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorSaveRollback

SAVROL:
  ld a,(SAVSTA)
  or a
  ret z
  and 4
  jr z,SAVROLTE
  call SAVCOPSE
  ld c,19
  call TRACAL

; EditorSaveRollbackTemporary

SAVROLTE:
  call SAVSETTE
  ld c,16
  call TRACAL
  call SAVSETTE
  ld c,19
  call TRACAL
  ld a,(SAVSTA)
  and 2
  jr z,SAVROLDO
  call SAVSETBA
  ld hl,FCB
  call SAVBUIRE
  ld c,23
  call TRACAL
  inc a
  jr nz,SAVROLDO
  ld a,STASAVRO
  ld (STATUS),a

; EditorSaveRollbackDone

SAVROLDO:
  xor a
  ld (SAVSTA),a
  ret

;@ROUTINE out A clobbers carry,zero,sign,parity,halfCarry,BC,DE,HL
; EditorSaveCopySelected

SAVCOPSE:
  ld hl,FCB
  ld de,TRAFCB
  jp BUILDFCB

;@ROUTINE out A clobbers carry,zero,sign,parity,halfCarry,BC,DE,HL
; EditorSaveSetTemporary

SAVSETTE:
  call SAVCOPSE
  ld hl,$2424
  ld a,'$'
  jr SAVSETEX

;@ROUTINE out A clobbers carry,zero,sign,parity,halfCarry,BC,DE,HL
; EditorSaveSetBackup

SAVSETBA:
  call SAVCOPSE
  ld hl,$4142
  ld a,'K'

;@ROUTINE in A,HL out A clobbers carry,zero,sign,parity,halfCarry,BC,DE,HL
; EditorSaveSetExtension

SAVSETEX:
  ld (TRAFCB+9),hl
  ld (TRAFCB+11),a
  ret

;@ROUTINE in HL out A clobbers carry,zero,sign,parity,halfCarry,BC,DE,HL
; EditorSaveBuildRename

SAVBUIRE:
  ld de,TRAFCB+16
  ld bc,12
  ldir
  ret

; EditorSaveCodeEnd

SAVCODEN:
