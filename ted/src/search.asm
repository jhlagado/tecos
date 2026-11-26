; Bounded forward literal search with
; one committed query per execution.

; EditorSearchCodeStart

SEACODST:

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL,IXH,IXL,IYH,IYL
; EditorSearchBegin

SEABEG:

  ld hl,QUELEN
  ld de,DMA
  ld bc,QUECAP+1
  ldir
  ld hl,QUELEN
  ld de,SEAPRO
  call LITINP
  jr c,SEACAN
  ld a,(QUELEN)
  or a
  jp nz,SEAACC

; EditorSearchCancel

SEACAN:

  ld hl,DMA
  ld de,QUELEN
  ld bc,QUECAP+1
  ldir

; EditorReadyReturn

REARET:

  xor a
  ld (STATUS),a
  ret

; Read one bounded literal into the
; length byte and contiguous payload at
; HL. DE selects its reverse-video
; prompt. Escape returns carry set;
; Enter returns carry clear.
; Unsupported controls ring locally and
; leave the literal intact.
;@ROUTINE in DE,HL out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorLiteralInput

LITINP:

  xor a
  ld (DISSTAVA),a
  ld (RENPOI),hl
  ld (RENCOL),de

; EditorLiteralInputRender

LITINPR1:

  ld de,(RENCOL)
  call RENLIT

; EditorLiteralInputRead

LITINPRE:

  call READBYTE
  cp 27
  jr z,LITINPCA
  cp 13
  ret z
  cp 8
  jr z,LITINPDE
  cp 9
  jr z,LITINPAP
  cp 32
  jr c,LITINPRI
  cp 127
  jr c,LITINPAP
  jr z,LITINPDE

; EditorLiteralInputRing

LITINPRI:

  ld a,7
  call OUTBYT
  jr LITINPRE

; EditorLiteralInputDelete

LITINPDE:

  ld hl,(RENPOI)
  ld a,(hl)
  or a
  jr z,LITINPRI
  dec (hl)
  jr LITINPR1

; EditorLiteralInputAppend

LITINPAP:

  ld c,a
  ld hl,(RENPOI)
  ld a,(hl)
  cp QUECAP
  jr nc,LITINPRI
  inc (hl)
  inc hl
  ld e,a
  ld d,0
  add hl,de
  ld (hl),c
  jr LITINPR1

; EditorLiteralInputCancel

LITINPCA:

  scf
  ret

; EditorSearchAccepted

SEAACC:

  ld a,OPFIND
  jp SESEXE

; Render the prompt in DE and the
; literal's final bytes on the status
; row. A literal wider than the cells
; after the prompt shows only its tail,
; so the cursor after it stays inside
; the final column.
;@ROUTINE in DE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorRenderLiteral

RENLIT:

  call STABEG
  ld hl,(RENPOI)
  ld b,(hl)
  inc hl
  ld a,(COLUMNS)
  dec a
  ld c,a
  ld a,(RENCOU)
  add a,b
  sub c
  jr c,RENLITVI
  ld e,a
  ld d,0
  add hl,de
  ld a,b
  sub e
  ld b,a

; EditorRenderLiteralVisible

RENLITVI:

  ld a,b
  or a
  jr z,RENLITFI

; EditorRenderLiteralLoop

RENLITLO:

  ld a,(hl)
  cp 9
  jr nz,RENLITBY
  ld a,'>'

; EditorRenderLiteralByte

RENLITBY:

  push hl
  push bc
  rst $10
  pop bc
  pop hl
  inc hl
  djnz RENLITLO

; EditorRenderLiteralFill

RENLITFI:

  ld a,(RENCOU)
  ld h,a
  ld a,(TEXROWS)
  ld l,a
  ld (CURSCRRO),hl
  jp STAFIL

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL,IXH,IXL,IYH,IYL
; EditorSearchInitial

SEAINI:

  ld hl,(CURSOR)
  jr SEACHEQU

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorSearchRepeat

SEAREP:

  ld hl,(CURSOR)
  inc hl

; EditorSearchCheckQuery

SEACHEQU:

  ld a,(QUELEN)
  or a
  jr z,SEANOQUE
  ld c,a

; EditorSearchStart

SEASTA:

  ld a,STAFOU
  ld (STATUS),a
  ld de,(LENGTH)
  ld (SCRATCHA),de
  jr SEANOR

; EditorSearchAdvance

SEAADV:

  ld hl,(SCRATCHB)
  inc hl
  ld de,(LENGTH)

; EditorSearchNormalize

SEANOR:

  push hl
  or a
  sbc hl,de
  pop hl
  jr c,SEASTARE
  sbc hl,hl
  ld a,STAWRA
  ld (STATUS),a

; EditorSearchStartReady

SEASTARE:

  ld (SCRATCHB),hl

; EditorSearchLoop

SEALOO:

  ld hl,(SCRATCHA)
  ld a,h
  or l
  jr z,SEANOTFO
  dec hl
  ld (SCRATCHA),hl
  ld hl,(SCRATCHB)
  call REPMATAT
  jr nz,SEAADV

; EditorSearchFound

SEAFOU:

  ld hl,(SCRATCHB)
  ld (CURSOR),hl
  ld hl,FLAGS
  res 2,(hl)
  ld a,(STATUS)
  or a
  ret

; EditorSearchNoQuery

SEANOQUE:

  ld a,STANOSEA
  jr SEAFAI

; EditorSearchNotFound

SEANOTFO:

  ld a,STANOTFO

; EditorSearchFailure

SEAFAI:

  ld (STATUS),a
  scf
  ret

; ^P: the last query searched for back
; from the cursor, past the start to the
; end, as ^N searches forward.

SEAPRK:

  call SELCLR
  call SEAPRV
  jp COMCOM

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorSearchPrevious

SEAPRV:

  ld a,(QUELEN)
  or a
  jr z,SEANOQUE
  ld c,a
  ld a,STAFOU
  ld (STATUS),a
  ld de,(LENGTH)
  ld (SCRATCHA),de
  ld hl,(CURSOR)

; EditorSearchPreviousStep

SEAPR1:

  ld a,h
  or l
  jr nz,SEAPR2

; Past the start: on from the end.

  ld hl,(LENGTH)
  ld a,STAWRA
  ld (STATUS),a

; EditorSearchPreviousTry

SEAPR2:

  dec hl
  ld (SCRATCHB),hl
  ld hl,(SCRATCHA)
  ld a,h
  or l
  jr z,SEANOTFO
  dec hl
  ld (SCRATCHA),hl
  ld hl,(SCRATCHB)
  call REPMATAT
  jr z,SEAFOU
  ld hl,(SCRATCHB)
  jr SEAPR1

; EditorSearchCodeEnd

SEACODEN:
