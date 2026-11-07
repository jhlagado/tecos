; Single literal replacement at an exact
; current query match. The inactive CP/M
; DMA record stages
; the replacement text.

; EditorReplaceCodeStart

REPCODST:

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL,IXH,IXL,IYH,IYL
; EditorReplaceBegin

REPBEG:

  ld a,(QUELEN)
  or a
  jr z,SEANOQUE
  ld c,a
  ld hl,(CURSOR)
  call REPMATAT
  jr nz,SEANOTFO
  ld hl,DMA
  ld (hl),0
  ld de,REPPRO
  call LITINP
  jp c,REARET
  ld a,OPREP
  jp SESEXE

; Apply the staged replacement at the
; current exact match as one document
; splice. Growth is checked before any
; text or persistent
; editor state changes.
; EditorReplaceApply

REPAPP:

  ld hl,(CURSOR)
  ld (DOCSTA),hl
  ld a,(QUELEN)
  ld l,a
  ld h,0
  ld (DOCREM),hl
  ld a,(DMA)
  ld l,a
  ld (DOCINS),hl
  ld hl,DMA+1
  ld (DOCINP),hl
  call DOCSPL
  jp c,BUFFUL

; EditorReplaceChanged

REPCHA:

  ld hl,FLAGS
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

REPMATAT:

  ld de,QUEBUF
  jp DOCMATLI

; EditorReplaceCodeEnd

REPCODEN:
