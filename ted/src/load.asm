; Sequential text-file
; loader and validator.

; EditorLoadCodeStart

LOACODST:

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorLoadFile

LOADFILE:

  xor a
  ld (LOAPENCR),a
  call DOCRES
  ld a,(FCB+1)
  cp ' '
  ld a,FLAGNEW
  jr z,LOARES
  ld c,15
  call SELCAL
  inc a
  jr z,LOANOTFO
  ld de,DMA
  call SETDMA

; EditorLoadRecord

LOAREC:

  ld c,20
  call SELCAL
  or a
  jr z,LOASCARE
  dec a
  jr z,LOAPHYEO
  jr LOASTO

; EditorLoadScanRecord

LOASCARE:

  ld hl,DMA
  ld b,128

; EditorLoadByte

LOADBYTE:

  ld a,(hl)
  cp $1A
  jr z,LOATEXEO
  call LOAVALBY
  jr c,LOATEXER
  push hl
  call LOAAPP
  pop hl
  jr c,LOACAP
  inc hl
  djnz LOADBYTE
  jr LOAREC

; EditorLoadTextEof

LOATEXEO:

  ld a,(LOAPENCR)
  or a
  jr nz,LOATEXER
  jr LOACLO

; EditorLoadPhysicalEof

LOAPHYEO:

  ld a,(LOAPENCR)
  or a
  jr nz,LOATEXER

; EditorLoadClose

LOACLO:

  ld c,16
  call SELCAL
  inc a
  jr z,LOASTO
  xor a

; EditorLoadReset

LOARES:

  ld hl,0

; Adjacent high bytes of horizontal and
; desired columns.

  ld (HORHIG),hl
  ld (CURSOR),hl
  ld (TOP),hl
  ld (HOR),hl
  ld (DESCOL),hl
  ld l,a
  ld (FLAGS),hl
  ld a,(LAYFLA)
  and $FB
  ld (LAYFLA),a
  ret

; EditorLoadNotFound

LOANOTFO:

  ld a,FLADIR|FLAGNEW
  or a
  jr LOARES

; EditorLoadTextError

LOATEXER:

  ld a,ERRTEX
  scf
  ret

; EditorLoadCapacity

LOACAP:

  ld a,ERRCAP
  scf
  ret

; EditorLoadStorage

LOASTO:

  ld a,ERRSTO
  scf
  ret

;@ROUTINE in A out A,carry,zero clobbers sign,parity,halfCarry,C
; EditorLoadValidateByte

LOAVALBY:

  ld c,a
  ld a,(LOAPENCR)
  or a
  jr z,LOAVALOR
  ld a,c
  cp 10
  jr nz,LOAVALBA
  xor a
  ld (LOAPENCR),a
  ld a,c
  ret

; EditorLoadValidateOrdinary

LOAVALOR:

  ld a,c
  cp 13
  jr z,LOAVALCR
  cp 9
  jr z,LOAVALGO
  cp 10
  jr z,LOAVALGO
  cp 32
  jr c,LOAVALBA
  cp 127
  jr nc,LOAVALBA

; EditorLoadValidateGood

LOAVALGO:

  or a
  ret

; EditorLoadValidateCr

LOAVALCR:

  ld a,1
  ld (LOAPENCR),a
  ld a,c
  or a
  ret

; EditorLoadValidateBad

LOAVALBA:

  ld a,c
  scf
  ret

;@ROUTINE in A out A,carry,zero clobbers sign,parity,halfCarry,DE,HL
; EditorLoadAppend

LOAAPP:

  jp DOCAPP

; EditorLoadCodeEnd

LOACODEN:
