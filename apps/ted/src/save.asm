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
  jp z,.unnam
  call savRolDo
  call savCopSe
  call savReqAb
  jr nc,.work
  ld a,(Flags)
  rlca
  jr nc,.rochk
  ld a,' '
  ld (Fcb+1),a
  jr .con

; Save read-only check (savRochk).
; Open copied the entry's type bytes
; into TraFcb. Bit 7 of the first marks
; a read-only file. Refuse it with its
; own status before creating any file.

.rochk:
  ld a,(TraFcb+9)
  rlca
  ld a,STASAVRD
  jp c,.fail

.work:
  call savSetTe
  call savReqAb
  jr c,.con
  call savSetBa
  call savReqAb
  jr nc,.preRe

; EditorSaveConflict

.con:
  ld a,STASAVCO
  jp .fail

; EditorSavePreflightReady

.preRe:
  call savSetTe
  ld c,22
  rst $18
  inc a
  ld a,STASAVCR
  jr z,.fail
  ld a,1
  ld (SavSta),a
  call savWriCo
  ld a,STASAVWR
  jr c,.fail
  ld hl,TraFcb
  call pdSeal    ; Open the new extent
                 ; before either rename.
  jr c,.fail
  ld a,(Flags)
  rlca
  jr c,.insTe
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
  jr z,.renFa
  ld a,3
  ld (SavSta),a

; EditorSaveInstallTemporary

.insTe:
  call savSetTe
  ld hl,Fcb
  call savBuiRe
  ld c,23
  rst $18
  inc a
  jr z,.renFa
  ld a,(SavSta)
  dec a
  jr z,.suc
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

.suc:
  call pdBind    ; The saved file is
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

.renFa:
  ld a,STASAVRE

; EditorSaveFail

.fail:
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

.unnam:
  ld hl,Dma
  ld (hl),0
  ld de,SavPro
  call litInp
  jr c,.unCan
  ld hl,Dma
  ld b,(hl)
  inc hl
  call comSkiSp
  jr z,.unBad
  call comName
  jr c,.unBad
  call save
  ret nc
  ld a,' '       ; Retry asks for the
  ld (Fcb+1),a   ; name again.
  ret

; EditorSaveUnnamedBad

.unBad:
  ld a,' '       ; still unnamed
  ld (Fcb+1),a
  ld a,STAUNNAM
  ld (Status),a
  scf
  ret

; EditorSaveUnnamedCancel

.unCan:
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

; Stage BC bytes from ScratchA.
; DE returns at the start of Dma.

savStage:
  ld hl,(ScratchA)
  ld de,Dma
  call docReaRa
  ld de,Dma
  ret

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorSaveWriteContent

savWriCo:
  ld hl,0
  ld de,(Length)

; Write DE bytes from logical HL to
; TraFcb, the last record ^Z-filled.
;@ROUTINE in DE,HL out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL

savWriRg:
  ld (ScratchA),hl
  ld (ScratchB),de

; EditorSaveRecordLoop

.recLo:
  ld hl,(ScratchB)
  ld de,128
  rst $28
  jr c,.shoCo
  ld (ScratchB),hl

; EditorSaveCountReady

.couRe:
  ld hl,(ScratchA)
  call docReaSp
  ret c
  ld a,b
  or a
  jr nz,.dir
  bit 7,c
  jr z,.staRe

.dir:
  ex de,hl
  jr .recRe

; EditorSaveStageRecord
; A split record overwrites all of
; Dma. Only the short tail needs ^Z.

.staRe:
  ld bc,128
  call savStage
  ret c

; EditorSaveRecordReady

.recRe:
  call setDma
  call savWriRe
  ret c
  ld hl,(ScratchA)
  ld de,128
  add hl,de
  ld (ScratchA),hl
  jr .recLo

; EditorSaveShortCount

.shoCo:
  add hl,de
  ld a,l
  or a
  ret z
  push hl
  call savZfl
  pop bc
  call savStage
  ret c
  call setDma

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorSaveWriteRecord

savWriRe:
  ld c,21
  rst $18
  or a
  ret z
  scf
  ret

; Fill Dma with ^Z, DE at it.
;@ROUTINE out DE clobbers parity,halfCarry,BC,HL

savZfl:
  ld hl,Dma
  ld de,Dma+1
  ld bc,127
  ld (hl),$1A
  ldir
  ld de,Dma
  ret

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorSaveRollback

savRol:
  ld a,(SavSta)
  or a
  ret z
  and 4
  jr z,.rolTe
  call savCopSe
  ld c,19
  rst $18

; EditorSaveRollbackTemporary

.rolTe:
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
