; Save through NAME.$$$. The old file
; is NAME.BAK until the new one is in
; place; a good save deletes NAME.BAK.

; EditorSaveCodeStart

SAVCODST:

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL,IX
; EditorSave

SAVE:
  ld a,(FCB+1)
  cp ' '
  jp z,SAVUNNAM
  call SAVROLDO
  call SAVCOPSE
  call SAVREQAB
  jr nc,SAVWORK
  ld a,(FLAGS)
  rlca
  jr nc,SAVROCHK
  ld a,' '
  ld (FCB+1),a
  jr SAVCON

; Save read-only check (SAVROCHK).
; Open copied the entry's type bytes
; into TRAFCB. Bit 7 of the first marks
; a read-only file. Refuse it with its
; own status before creating any file.

SAVROCHK:
  ld a,(TRAFCB+9)
  rlca
  ld a,STASAVRD
  jp c,SAVEFAIL

SAVWORK:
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
  rst $18
  inc a
  ld a,STASAVCR
  jr z,SAVEFAIL
  ld a,1
  ld (SAVSTA),a
  call SAVWRICO
  ld a,STASAVWR
  jr c,SAVEFAIL
  ld c,16
  rst $18
  inc a
  ld a,STASAVCL
  jr z,SAVEFAIL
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
  rst $18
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
  rst $18
  inc a
  jr z,SAVRENFA
  ld a,(SAVSTA)
  dec a
  jr z,SAVSUC
  ld a,7
  ld (SAVSTA),a
  call SAVSETBA
  ld c,19
  rst $18

; The new file is installed, so the
; save has succeeded. Delete returns
; FFh only when no NAME.BAK matched.
; Disk and read-only errors end the
; program in the BDOS instead. Never
; roll back the installed file here.

; EditorSaveSuccess

SAVSUC:
%IF PAGED
  call PDREBAS   ; The saved file is
                 ; now the document.
%ENDIF
  call SAVROLDO
  ld hl,FLAGS
  ld a,(hl)
  and $74
  ld (hl),a
  inc hl
  ld (hl),STASAV
  call SESSAV
  or a
  ret

; EditorSaveRenameFailure

SAVRENFA:
  ld a,STASAVRE

; EditorSaveFail

SAVEFAIL:
  ld (STATUS),a
  call SAVROL
  scf
  ret

; SAVUNNAM prompts for a filename on
; the status row and validates it using
; the command-line rules. The save
; preserves an existing file of that
; name. Escape leaves the buffer
; unnamed. An invalid name produces
; No name and rings the bell.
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
  rst $18
  add a,1
  ccf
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
  sbc hl,de
  jr c,SAVSHOCO
  ex de,hl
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
  ld a,(SCRATCHC)
  cp 128
  jr nz,SAVSTARE
  ld a,b
  or a
  jr nz,SAVDIR
  bit 7,c
  jr z,SAVSTARE

SAVDIR:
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

; Both values are offsets below LENGTH,
; so the add left carry clear.

  sbc hl,de
  ld (SCRATCHB),hl
  jr SAVRECLO

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorSaveWriteRecord

SAVWRIRE:
  ld c,21
  rst $18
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
  rst $18

; EditorSaveRollbackTemporary

SAVROLTE:
  call SAVSETTE
  ld c,16
  rst $18
  ld c,19
  rst $18
  ld a,(SAVSTA)
  and 2
  jr z,SAVROLDO
  call SAVSETBA
  ld hl,FCB
  call SAVBUIRE
  ld c,23
  rst $18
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
  ld a,l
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
