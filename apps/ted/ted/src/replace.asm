; Single literal replacement at an exact
; current query match. The inactive CP/M
; Dma record stages
; the replacement text.

; EditorReplaceCodeStart

repCodSt:

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL,IXH,IXL,IYH,IYL
; EditorReplaceBegin

repBeg:

  ld a,(QueLen)
  or a
  jr z,seaNoQue
  ld c,a
  ld hl,(Cursor)
  call repMatAt
  jr nz,seaNotFo
  ld hl,Dma
  ld (hl),0
  ld de,RepPro
  call litInp
  jp c,reaRet
  ld a,OPREP
  jr sesExe

; Apply the staged replacement at the
; current exact match as one document
; splice. Growth is checked before any
; text or persistent
; editor state changes.
; EditorReplaceApply

repApp:

  ld hl,(Cursor)
  ld (DocSta),hl
  ld a,(QueLen)
  ld l,a
  ld h,0
  ld (DocRem),hl
  ld a,(Dma)
  ld l,a
  ld (DocIns),hl
  ld hl,Dma+1
  ld (DocInp),hl
  call docSpl
  jp c,bufFul

; EditorReplaceChanged

repCha:

  ld hl,Flags
  set 0,(hl)
  res 2,(hl)
  inc hl
  ld (hl),STAREP
  xor a
  ret

; Test the committed query at logical
; offset HL. C is its nonzero length. Z
; means an exact match. NZ also covers a
; query extending beyond logical EOF.
;@ROUTINE in C,HL out A,carry,zero clobbers sign,parity,halfCarry,B,DE,HL
; EditorReplaceMatchAt

repMatAt:

  ld de,QueBuf
  jp docMatLi

; EditorReplaceCodeEnd

repCodEn:
