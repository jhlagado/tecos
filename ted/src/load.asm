; Sequential text-file
; loader and validator. It runs only at
; the start, in the start-up overlay. A
; file ends at its first ^Z, or at a run
; of 00h that fills the rest of its last
; record, as a file written without a
; ^Z is padded. A bad byte stops the
; load with its line and column.

; EditorLoadCodeStart

LOACODST:

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorLoadFile

LOADFILE:

  ld hl,1        ; The first byte is at
                 ; line 1, column 1.
  ld (LOALIN),hl
  ld (LOACOL),hl
  xor a
  ld (LOAPENCR),a
  call DOCRES
  ld a,(FCB+1)
  cp ' '
  ld a,FLAGNEW
  jr z,LOARES    ; No name: a new,
                 ; empty buffer.
  ld c,15
  call SELCAL
  inc a
  jp z,LOANOTFO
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
  or a
  jp z,LOANUL    ; 00h may be the
                 ; padding at the end.
  call LOAVALBY
  jr c,LOATEXER
  push hl
  call LOAAPP    ; Keeps A, the byte.
  pop hl
  jr c,LOACAP

; The place moves on past the byte: an
; LF starts the next line.

  ld de,(LOACOL)
  inc de
  cp 10
  jr nz,LOADB1   ; Any other byte is one
                 ; more column.
  ld de,(LOALIN)
  inc de
  ld (LOALIN),de
  ld de,1        ; The new line's first
                 ; column.

LOADB1:
  ld (LOACOL),de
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

  call LOAPLA    ; The bad byte's place,
                 ; for RUNERROR.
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

; A 00h at HL, B bytes left in the
; record with it. It ends the file only
; if 00h fills the rest of the record
; and no record follows; otherwise it is
; a bad byte, at this place.

LOANUL:
  push hl
  push bc        ; The place, kept for a
                 ; bad byte.

LOANU1:
  ld a,(hl)
  or a
  jr nz,LOANU2   ; Something after the
                 ; 00h: not padding.
  inc hl
  djnz LOANU1
  ld c,20        ; Read on: the end of
                 ; the file, or more.
  call SELCAL
  pop bc
  pop hl
  or a
  jr z,LOATEXER  ; Another record: the
                 ; 00h was in the text.
  dec a
  jp z,LOATEXEO  ; 1, the end: the 00h
                 ; ended the file.
  jr LOASTO      ; Any other result
                 ; failed to read.

LOANU2:
  pop bc
  pop hl
  jr LOATEXER

; Writes the place of the byte being
; read into LOAWHR, for RUNERROR to
; print after the error's code. Takes
; LOALIN and LOACOL. Changes A, BC, DE,
; HL.

LOAPLA:
  ld de,LOAWHR
  ld a,'L'
  ld hl,(LOALIN)
  call LOAFLD    ; " L" and the line.
  ld a,'C'
  ld hl,(LOACOL)
  call LOAFLD    ; " C" and the column.
  ld hl,NEWLINE
  ld bc,3        ; CR, LF and the $.
  ldir
  ret

; Writes a blank, the letter in A and
; HL in decimal at DE. Takes A, HL and
; DE. Returns DE after the digits.
; Changes A, BC, DE, HL.

LOAFLD:
  ex de,hl
  ld (hl),' '
  inc hl
  ld (hl),a
  inc hl
  ex de,hl       ; DE after the letter.
  ld bc,-10000   ; Each power of ten
                 ; gives one digit.
  call LOADIG
  ld bc,-1000
  call LOADIG
  ld bc,-100
  call LOADIG
  ld c,$F6       ; -10, B still FFh.
  call LOADIG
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

LOADIG:
  ld a,'0'-1

LOADG1:
  inc a          ; One more of this
                 ; power fits.
  add hl,bc
  jr c,LOADG1
  sbc hl,bc      ; Carry is clear: the
                 ; last power back.
  cp '0'
  jr nz,LOADG2   ; A digit to write.
  dec de
  ld a,(de)      ; The byte before: the
                 ; letter, or a digit.
  inc de
  cp 'A'
  ret nc         ; The letter: no
                 ; leading zero.
  ld a,'0'

LOADG2:
  ld (de),a
  inc de
  ret

; EditorLoadCodeEnd

LOACODEN:

; The place of the byte being read.

LOALIN:   DW    0
LOACOL:   DW    0

; What RUNERROR prints after the error's
; code: the line's end alone, or a bad
; byte's place before it, as
; " L12 C5". It holds the longest place.

LOAWHR:   DB    13,10,"$"
  DS 15
