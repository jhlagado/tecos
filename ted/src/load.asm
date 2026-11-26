; Sequential text-file
; loader and validator. It runs only at
; the start, in the start-up overlay. A
; file ends at its first ^Z, or at a run
; of 00h that fills the rest of its last
; record, as a file written without a
; ^Z is padded. A bad byte stops the
; load with its line and column.

; EditorLoadCodeStart

loaCodSt:

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorLoadFile

loadFile:

  ld hl,1        ; The first byte is at
                 ; line 1, column 1.
  ld (LoaLin),hl
  ld (LoaCol),hl
  xor a
  ld (LoaPenCr),a
  call docRes
  ld a,(Fcb+1)
  cp ' '
  ld a,FLAGNEW
  jr z,loaRes    ; No name: a new,
                 ; empty buffer.
  ld c,15
  call selCal
  inc a
  jp z,loaNotFo
  ld de,Dma
  call setDma

; EditorLoadRecord

loaRec:

  ld c,20
  call selCal
  or a
  jr z,loaScaRe
  dec a
  jr z,loaPhyEo
  jr loaSto

; EditorLoadScanRecord

loaScaRe:

  ld hl,Dma
  ld b,128

; EditorLoadByte

loadByte:

  ld a,(hl)
  cp $1A
  jr z,loaTexEo
  or a
  jp z,loaNul    ; 00h may be the
                 ; padding at the end.
  call loaValBy
  jr c,loaTexEr
  push hl
  call loaApp    ; Keeps A, the byte.
  pop hl
  jr c,loaCap

; The place moves on past the byte: an
; LF starts the next line.

  ld de,(LoaCol)
  inc de
  cp 10
  jr nz,loadB1   ; Any other byte is one
                 ; more column.
  ld de,(LoaLin)
  inc de
  ld (LoaLin),de
  ld de,1        ; The new line's first
                 ; column.

loadB1:
  ld (LoaCol),de
  inc hl
  djnz loadByte
  jr loaRec

; EditorLoadTextEof

loaTexEo:

  ld a,(LoaPenCr)
  or a
  jr nz,loaTexEr
  jr loaClo

; EditorLoadPhysicalEof

loaPhyEo:

  ld a,(LoaPenCr)
  or a
  jr nz,loaTexEr

; EditorLoadClose

loaClo:

  ld c,16
  call selCal
  inc a
  jr z,loaSto
  xor a

; EditorLoadReset

loaRes:

  ld hl,0

; Adjacent high bytes of horizontal and
; desired columns.

  ld (HorHig),hl
  ld (Cursor),hl
  ld (Top),hl
  ld (Hor),hl
  ld (DesCol),hl
  ld l,a
  ld (Flags),hl
  ld a,(LayFla)
  and $FB
  ld (LayFla),a
  ret

; EditorLoadNotFound

loaNotFo:

  ld a,FLADIR|FLAGNEW
  or a
  jr loaRes

; EditorLoadTextError

loaTexEr:

  call loaPla    ; The bad byte's place,
                 ; for runError.
  ld a,ERRTEX
  scf
  ret

; EditorLoadCapacity

loaCap:

  ld a,ERRCAP
  scf
  ret

; EditorLoadStorage

loaSto:

  ld a,ERRSTO
  scf
  ret

;@ROUTINE in A out A,carry,zero clobbers sign,parity,halfCarry,C
; EditorLoadValidateByte

loaValBy:

  ld c,a
  ld a,(LoaPenCr)
  or a
  jr z,loaValOr
  ld a,c
  cp 10
  jr nz,loaValBa
  xor a
  ld (LoaPenCr),a
  ld a,c
  ret

; EditorLoadValidateOrdinary

loaValOr:

  ld a,c
  cp 13
  jr z,loaValCr
  cp 9
  jr z,loaValGo
  cp 10
  jr z,loaValGo
  cp 32
  jr c,loaValBa
  cp 127
  jr nc,loaValBa

; EditorLoadValidateGood

loaValGo:

  or a
  ret

; EditorLoadValidateCr

loaValCr:

  ld a,1
  ld (LoaPenCr),a
  ld a,c
  or a
  ret

; EditorLoadValidateBad

loaValBa:

  ld a,c
  scf
  ret

;@ROUTINE in A out A,carry,zero clobbers sign,parity,halfCarry,DE,HL
; EditorLoadAppend

loaApp:

  jp docApp

; A 00h at HL, B bytes left in the
; record with it. It ends the file only
; if 00h fills the rest of the record
; and no record follows; otherwise it is
; a bad byte, at this place.

loaNul:
  push hl
  push bc        ; The place, kept for a
                 ; bad byte.

loaNu1:
  ld a,(hl)
  or a
  jr nz,loaNu2   ; Something after the
                 ; 00h: not padding.
  inc hl
  djnz loaNu1
  ld c,20        ; Read on: the end of
                 ; the file, or more.
  call selCal
  pop bc
  pop hl
  or a
  jr z,loaTexEr  ; Another record: the
                 ; 00h was in the text.
  dec a
  jp z,loaTexEo  ; 1, the end: the 00h
                 ; ended the file.
  jr loaSto      ; Any other result
                 ; failed to read.

loaNu2:
  pop bc
  pop hl
  jr loaTexEr

; Writes the place of the byte being
; read into LoaWhr, for runError to
; print after the error's code. Takes
; LoaLin and LoaCol. Changes A, BC, DE,
; HL.

loaPla:
  ld de,LoaWhr
  ld a,'L'
  ld hl,(LoaLin)
  call loaFld    ; " L" and the line.
  ld a,'C'
  ld hl,(LoaCol)
  call loaFld    ; " C" and the column.
  ld hl,newline
  ld bc,3        ; CR, LF and the $.
  ldir
  ret

; Writes a blank, the letter in A and
; HL in decimal at DE. Takes A, HL and
; DE. Returns DE after the digits.
; Changes A, BC, DE, HL.

loaFld:
  ex de,hl
  ld (hl),' '
  inc hl
  ld (hl),a
  inc hl
  ex de,hl       ; DE after the letter.
  ld bc,-10000   ; Each power of ten
                 ; gives one digit.
  call loadIg
  ld bc,-1000
  call loadIg
  ld bc,-100
  call loadIg
  ld c,$F6       ; -10, B still FFh.
  call loadIg
  ld a,l         ; The units are left.
  add a,'0'
  ld (de),a
  inc de
  ret

; One decimal digit of HL by BC, the
; power of ten negated, at DE. A zero
; with no digit before it, only the
; letter, is left out. Takes HL, BC and
; DE. Returns HL less the digit's worth
; and DE after any digit. Changes A,
; DE, HL.

loadIg:
  ld a,'0'-1

loadG1:
  inc a          ; One more of this
                 ; power fits.
  add hl,bc
  jr c,loadG1
  sbc hl,bc      ; Carry is clear: the
                 ; last power back.
  cp '0'
  jr nz,loadG2   ; A digit to write.
  dec de
  ld a,(de)      ; The byte before: the
                 ; letter, or a digit.
  inc de
  cp 'A'
  ret nc         ; The letter: no
                 ; leading zero.
  ld a,'0'

loadG2:
  ld (de),a
  inc de
  ret

; EditorLoadCodeEnd

loaCodEn:

; The place of the byte being read.

LoaLin:   DW    0
LoaCol:   DW    0

; What runError prints after the error's
; code: the line's end alone, or a bad
; byte's place before it, as
; " L12 C5". It holds the longest place.

LoaWhr:   DB    13,10,"$"
  DS 15
