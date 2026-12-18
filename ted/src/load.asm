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

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL,IX,IY
; EditorLoadFile

loadFile:

  xor a
  ld (LoaPenCr),a
  ld ix,1        ; The first byte is on
  ld iy,Dma-1    ; line 1, column 1.
  call docRes
  ld a,(Fcb+1)
  cp ' '
  ld a,FLAGNEW
  jp z,loaRes    ; No name: a new,
                 ; empty buffer.
  ld c,15
  call selCal
  inc a
  jp z,loaNotFo
  ld de,Dma
  call setDma

; EditorLoadRecord

.rec:

  ld c,20
  call selCal
  or a
  jr z,.scaRe
  dec a
  jp z,loaPhyEo
  jp loaSto

; A record is checked in one loop, B
; counting its bytes. IX is the line and
; IY the column base: a byte's column is
; its address less IY. An LF moves IY to
; itself, so the next byte is column 1.
; callBdos keeps IX and IY, so they last
; from record to record. The 65,536th
; byte is the last of the 512th record,
; so the room is checked once a record:
; a byte refused or ending the file
; before it is found first, as a byte
; at a time would find it.
; EditorLoadScanRecord

.scaRe:

  ld hl,Dma
  ld b,128
  ld a,(LoaPenCr)
  or a
  jr nz,.pend    ; A CR ended the last
                 ; record.

; EditorLoadByte: 20h to 7Eh pass on
; one range test.

.byte:
  ld a,(hl)
  cp $7F
  jr nc,loaBad   ; 7Fh and above.
  cp ' '
  jr c,.ctl      ; A control byte.

.take:
  inc hl
  djnz .byte

; The whole record is text. The next
; record's bytes are at Dma again.

.full:
  ld de,-128
  add iy,de
  call loaLen
  jr c,loaCap    ; Past 65,535 bytes.
  jr .rec

.zed:
  call loaLen
  jr loaClo

; A CR: its LF must come next, in this
; record or the next. 00h may still be
; padding, which loaNul refuses with
; the CR pending.

.cr:
  ld a,1
  ld (LoaPenCr),a
  inc hl
  djnz .pend
  jr .full

.pend:
  ld a,(hl)
  cp 10
  jr nz,.pnot
  xor a          ; The CR's LF.
  ld (LoaPenCr),a

; An LF: the next line, whose first
; column is the next byte. At the line
; stPlac wants, its start is noted.

.lf:
  inc ix
  push hl
  pop iy
  ld de,(StLine)
  push ix
  ex (sp),hl     ; HL the line.
  sbc hl,de      ; Carry is clear here.
  ex (sp),hl
  pop de
  jr nz,.take    ; Not the line wanted.

; Its start: the byte after this LF, as
; an offset in the file.

  push hl
  ld de,1-Dma
  add hl,de
  ld de,(Length)
  add hl,de      ; Whole records before.
  ld (LoaLin),hl
  pop hl
  jr .take

; A control byte: LF, TAB and CR are
; text, ^Z ends the file, 00h may be
; padding and any other is refused, as
; is any byte but LF after a CR.

.ctl:
  cp 10
  jr z,.lf
  cp 9
  jr z,.take
  cp 13
  jr z,.cr
  cp $1A
  jr z,.zed

.pnot:
  or a
  jr nz,loaBad
  call loaEnd

; A 00h at HL, B bytes left in the
; record with it, its column in LoaCol.
; It ends the file only if 00h fills the
; rest of the record and no record
; follows; otherwise it is a bad byte,
; at this place.

loaNul:
  ld a,(hl)
  or a
  jr nz,loaTexEr
  inc hl         ; Only 00h so far:
                 ; perhaps padding.
  djnz loaNul
  ld c,20        ; Read on: the end of
                 ; the file, or more.
  call selCal
  or a
  jr z,loaTexEr  ; Another record: the
                 ; 00h was in the text.
  dec a
  jr z,loaTexEo  ; 1, the end: the 00h
                 ; ended the file.
  jr loaSto      ; Any other result
                 ; failed to read.

; EditorLoadCapacity

loaCap:

  ld a,ERRCAP
  scf
  ret

; A bad byte at HL: its place, then the
; error.

loaBad:
  call loaEnd

; EditorLoadTextError

loaTexEr:

  call loaPla    ; The bad byte's place,
                 ; for runError.
  ld a,ERRTEX
  scf
  ret

; EditorLoadPhysicalEof: a CR left
; pending is refused where its LF would
; be, at Dma.

loaPhyEo:

  ld hl,Dma
  call loaEnd

; EditorLoadTextEof

loaTexEo:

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

; EditorLoadStorage

loaSto:

  ld a,ERRSTO
  scf
  ret

; The read stops at HL: its column goes
; to LoaCol, then loaLen. Changes DE.

loaEnd:
  push hl
  push iy
  pop de
  or a
  sbc hl,de
  ld (LoaCol),hl
  pop hl

; The bytes of the record before HL join
; Length. Carry if it passes 65,535,
; which only a whole record can do, and
; only to 65,536: Length is then left
; at 65,535, the bytes taken before the
; one refused. HL and B survive; DE
; changes.

loaLen:
  push hl
  ld de,-Dma
  add hl,de      ; HL less Dma.
  ld de,(Length)
  add hl,de
  jr nc,.lenSt
  dec hl         ; 0 back to FFFFh.

.lenSt:
  ld (Length),hl
  pop hl
  ret

; Writes the refused byte's place into
; LoaWhr, for runError to print after
; the error's code. Takes the line in
; IX and the column in LoaCol. Changes
; A, BC, DE, HL.

loaPla:
  ld de,LoaWhr
  ld a,'L'
  push ix
  pop hl
  call loaFld    ; " L" and the line.
  ld a,'C'
  ld hl,(LoaCol)
  call loaFld    ; " C" and the column.
  ld hl,Newline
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

.g1:
  inc a          ; One more of this
                 ; power fits.
  add hl,bc
  jr c,.g1
  sbc hl,bc      ; Carry is clear: the
                 ; last power back.
  cp '0'
  jr nz,.g2      ; A digit to write.
  dec de
  ld a,(de)      ; The byte before: the
                 ; letter, or a digit.
  inc de
  cp 'A'
  ret nc         ; The letter: no
                 ; leading zero.
  ld a,'0'

.g2:
  ld (de),a
  inc de
  ret

; EditorLoadCodeEnd

loaCodEn:

; A refused byte's column.

LoaCol:   DW    0

; The start of StLine's line, or FFFFh
; when no LF began it.

LoaLin:   DW    $FFFF

; What runError prints after the error's
; code: the line's end alone, or a bad
; byte's place before it, as
; " L12 C5". It holds the longest place.

LoaWhr:   DB    13,10,"$"
  DS 15
