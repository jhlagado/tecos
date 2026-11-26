; Save through NAME.$$$. The old file
; is NAME.BAK until the new one is in
; place; a good save deletes NAME.BAK.

; EditorSaveCodeStart

savCodSt:

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL,IX
; EditorSave

save:
  ld a,(Fcb+1)
  cp ' '
  jp z,savUnnam
  call savRolDo
  call savCopSe
  call savReqAb
  jr nc,savWork
  ld a,(Flags)
  rlca
  jr nc,savRochk
  ld a,' '
  ld (Fcb+1),a
  jr savCon

; Save read-only check (savRochk).
; Open copied the entry's type bytes
; into TraFcb. Bit 7 of the first marks
; a read-only file. Refuse it with its
; own status before creating any file.

savRochk:
  ld a,(TraFcb+9)
  rlca
  ld a,STASAVRD
  jp c,saveFail

savWork:
  call savSetTe
  call savReqAb
  jr c,savCon
  call savSetBa
  call savReqAb
  jr nc,savPreRe

; EditorSaveConflict

savCon:
  ld a,STASAVCO
  jp saveFail

; EditorSavePreflightReady

savPreRe:
  call savSetTe
  ld c,22
  rst $18
  inc a
  ld a,STASAVCR
  jr z,saveFail
  ld a,1
  ld (SavSta),a
  call savWriCo
  ld a,STASAVWR
  jr c,saveFail
  ld c,16
  rst $18
  inc a
  ld a,STASAVCL
  jr z,saveFail
  ld a,(Flags)
  rlca
  jr c,savInsTe
  call savCopSe
  ld hl,TraFcb
  call savBuiRe
  ld hl,$4142
  ld (TraFcb+25),hl
  ld a,'K'
  ld (TraFcb+27),a
  ld c,23
  rst $18
  inc a
  jr z,savRenFa
  ld a,3
  ld (SavSta),a

; EditorSaveInstallTemporary

savInsTe:
  call savSetTe
  ld hl,Fcb
  call savBuiRe
  ld c,23
  rst $18
  inc a
  jr z,savRenFa
  ld a,(SavSta)
  dec a
  jr z,savSuc
  ld a,7
  ld (SavSta),a
  call savSetBa
  ld c,19
  rst $18

; The new file is installed, so the
; save has succeeded. Delete returns
; FFh only when no NAME.BAK matched.
; Disk and read-only errors end the
; program in the BDOS instead. Never
; roll back the installed file here.

; EditorSaveSuccess

savSuc:
  call pdRebas   ; The saved file is
                 ; now the document.
  call savRolDo
  ld hl,Flags
  ld a,(hl)
  and $74
  ld (hl),a
  inc hl
  ld (hl),STASAV
  call sesSav
  or a
  ret

; EditorSaveRenameFailure

savRenFa:
  ld a,STASAVRE

; EditorSaveFail

saveFail:
  ld (Status),a
  call savRol
  scf
  ret

; savUnnam prompts for a filename on
; the status row and validates it using
; the command-line rules. The save
; preserves an existing file of that
; name. Escape leaves the buffer
; unnamed. An invalid name produces
; No name and rings the bell.
; EditorSaveUnnamed

savUnnam:
  ld hl,Dma
  ld (hl),0
  ld de,SavPro
  call litInp
  jr c,savUnCan
  ld hl,Dma
  ld b,(hl)
  inc hl
  call comSkiSp
  jr z,savUnBad
  call comName
  jp nc,save

; EditorSaveUnnamedBad

savUnBad:
  ld a,' '       ; still unnamed
  ld (Fcb+1),a
  ld a,STAUNNAM
  ld (Status),a
  scf
  ret

; EditorSaveUnnamedCancel

savUnCan:
  xor a
  ld (Status),a
  ret

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorSaveRequireAbsent

savReqAb:
  ld c,15
  rst $18
  add a,1
  ccf
  ret

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorSaveWriteContent

savWriCo:
  ld hl,0
  ld (ScratchA),hl
  ld hl,(Length)
  ld (ScratchB),hl

; EditorSaveRecordLoop

savRecLo:
  ld hl,(ScratchB)
  ld a,h
  or l
  ret z
  ld de,128
  sbc hl,de
  jr c,savShoCo
  ex de,hl
  jr savCouRe

; EditorSaveShortCount

savShoCo:
  add hl,de

; EditorSaveCountReady

savCouRe:
  ld (ScratchC),hl
  ld hl,(ScratchA)
  call docReaSp
  ret c
  ld a,(ScratchC)
  cp 128
  jr nz,savStaRe
  ld a,b
  or a
  jr nz,savDir
  bit 7,c
  jr z,savStaRe

savDir:
  ex de,hl
  jr savRecRe

; EditorSaveStageRecord

savStaRe:
  ld hl,Dma
  ld de,Dma+1
  ld bc,127
  ld (hl),$1A
  ldir
  ld hl,(ScratchA)
  ld de,Dma
  ld bc,(ScratchC)
  call docReaRa
  ret c
  ld de,Dma

; EditorSaveRecordReady

savRecRe:
  call setDma
  call savWriRe
  ret c
  ld hl,(ScratchA)
  ld de,(ScratchC)
  add hl,de
  ld (ScratchA),hl
  ld hl,(ScratchB)

; Both values are offsets below Length,
; so the add left carry clear.

  sbc hl,de
  ld (ScratchB),hl
  jr savRecLo

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorSaveWriteRecord

savWriRe:
  ld c,21
  rst $18
  or a
  ret z
  scf
  ret

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorSaveRollback

savRol:
  ld a,(SavSta)
  or a
  ret z
  and 4
  jr z,savRolTe
  call savCopSe
  ld c,19
  rst $18

; EditorSaveRollbackTemporary

savRolTe:
  call savSetTe
  ld c,16
  rst $18
  ld c,19
  rst $18
  ld a,(SavSta)
  and 2
  jr z,savRolDo
  call savSetBa
  ld hl,Fcb
  call savBuiRe
  ld c,23
  rst $18
  inc a
  jr nz,savRolDo
  ld a,STASAVRO
  ld (Status),a

; EditorSaveRollbackDone

savRolDo:
  xor a
  ld (SavSta),a
  ret

;@ROUTINE out A clobbers carry,zero,sign,parity,halfCarry,BC,DE,HL
; EditorSaveCopySelected

savCopSe:
  ld hl,Fcb
  ld de,TraFcb
  jp buildFcb

;@ROUTINE out A clobbers carry,zero,sign,parity,halfCarry,BC,DE,HL
; EditorSaveSetTemporary

savSetTe:
  call savCopSe
  ld hl,$2424
  ld a,l
  jr savSetEx

;@ROUTINE out A clobbers carry,zero,sign,parity,halfCarry,BC,DE,HL
; EditorSaveSetBackup

savSetBa:
  call savCopSe
  ld hl,$4142
  ld a,'K'

;@ROUTINE in A,HL out A clobbers carry,zero,sign,parity,halfCarry,BC,DE,HL
; EditorSaveSetExtension

savSetEx:
  ld (TraFcb+9),hl
  ld (TraFcb+11),a
  ret

;@ROUTINE in HL out A clobbers carry,zero,sign,parity,halfCarry,BC,DE,HL
; EditorSaveBuildRename

savBuiRe:
  ld de,TraFcb+16
  ld bc,12
  ldir
  ret

; EditorSaveCodeEnd

savCodEn:
