; Bounded forward literal search with
; one committed query per execution.

; EditorSearchCodeStart

seaCodSt:

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL,IXH,IXL,IYH,IYL
; EditorSearchBegin

seaBeg:

  ld hl,QueLen
  ld de,Dma
  ld bc,QUECAP+1
  ldir
  ld hl,QueLen
  ld de,SeaPro
  call litInp
  jr c,seaCan
  ld a,(QueLen)
  or a
  jp nz,seaAcc

; EditorSearchCancel

seaCan:

  ld hl,Dma
  ld de,QueLen
  ld bc,QUECAP+1
  ldir

; EditorReadyReturn

reaRet:

  xor a
  ld (Status),a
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

litInp:

  xor a
  ld (DisStaVa),a
  ld (RenPoi),hl
  ld (RenCol),de

; EditorLiteralInputRender

litInpr1:

  ld de,(RenCol)
  call renLit

; EditorLiteralInputRead

litInpRe:

  call readByte
  cp 27
  jr z,litInpCa
  cp 13
  ret z
  cp 8
  jr z,litInpDe
  cp 9
  jr z,litInpAp
  cp 32
  jr c,litInpRi
  cp 127
  jr c,litInpAp
  jr z,litInpDe

; EditorLiteralInputRing

litInpRi:

  ld a,7
  call outByt
  jr litInpRe

; EditorLiteralInputDelete

litInpDe:

  ld hl,(RenPoi)
  ld a,(hl)
  or a
  jr z,litInpRi
  dec (hl)
  jr litInpr1

; EditorLiteralInputAppend

litInpAp:

  ld c,a
  ld hl,(RenPoi)
  ld a,(hl)
  cp QUECAP
  jr nc,litInpRi
  inc (hl)
  inc hl
  ld e,a
  ld d,0
  add hl,de
  ld (hl),c
  jr litInpr1

; EditorLiteralInputCancel

litInpCa:

  scf
  ret

; EditorSearchAccepted

seaAcc:

  ld a,OPFIND
  jp sesExe

; Render the prompt in DE and the
; literal's final bytes on the status
; row. A literal wider than the cells
; after the prompt shows only its tail,
; so the cursor after it stays inside
; the final column.
;@ROUTINE in DE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorRenderLiteral

renLit:

  call staBeg
  ld hl,(RenPoi)
  ld b,(hl)
  inc hl
  ld a,(Columns)
  dec a
  ld c,a
  ld a,(RenCou)
  add a,b
  sub c
  jr c,renLitVi
  ld e,a
  ld d,0
  add hl,de
  ld a,b
  sub e
  ld b,a

; EditorRenderLiteralVisible

renLitVi:

  ld a,b
  or a
  jr z,renLitFi

; EditorRenderLiteralLoop

renLitLo:

  ld a,(hl)
  cp 9
  jr nz,renLitBy
  ld a,'>'

; EditorRenderLiteralByte

renLitBy:

  push hl
  push bc
  rst $10
  pop bc
  pop hl
  inc hl
  djnz renLitLo

; EditorRenderLiteralFill

renLitFi:

  ld a,(RenCou)
  ld h,a
  ld a,(TexRows)
  ld l,a
  ld (CurScrRo),hl
  jp staFil

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL,IXH,IXL,IYH,IYL
; EditorSearchInitial

seaIni:

  ld hl,(Cursor)
  jr seaCheQu

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorSearchRepeat

seaRep:

  ld hl,(Cursor)
  inc hl

; EditorSearchCheckQuery

seaCheQu:

  ld a,(QueLen)
  or a
  jr z,seaNoQue
  ld c,a

; EditorSearchStart

seaSta:

  ld a,STAFOU
  ld (Status),a
  ld de,(Length)
  ld (ScratchA),de
  jr seaNor

; EditorSearchAdvance

seaAdv:

  ld hl,(ScratchB)
  inc hl
  ld de,(Length)

; EditorSearchNormalize

seaNor:

  push hl
  or a
  sbc hl,de
  pop hl
  jr c,seaStaRe
  sbc hl,hl
  ld a,STAWRA
  ld (Status),a

; EditorSearchStartReady

seaStaRe:

  ld (ScratchB),hl

; EditorSearchLoop

seaLoo:

  ld hl,(ScratchA)
  ld a,h
  or l
  jr z,seaNotFo
  dec hl
  ld (ScratchA),hl
  ld hl,(ScratchB)
  call repMatAt
  jr nz,seaAdv

; EditorSearchFound

seaFou:

  ld hl,(ScratchB)
  ld (Cursor),hl
  ld hl,Flags
  res 2,(hl)
  ld a,(Status)
  or a
  ret

; EditorSearchNoQuery

seaNoQue:

  ld a,STANOSEA
  jr seaFai

; EditorSearchNotFound

seaNotFo:

  ld a,STANOTFO

; EditorSearchFailure

seaFai:

  ld (Status),a
  scf
  ret

; ^P: the last query searched for back
; from the cursor, past the start to the
; end, as ^N searches forward.

seaPrk:

  call selClr
  call seaPrv
  jp comCom

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorSearchPrevious

seaPrv:

  ld a,(QueLen)
  or a
  jr z,seaNoQue
  ld c,a
  ld a,STAFOU
  ld (Status),a
  ld de,(Length)
  ld (ScratchA),de
  ld hl,(Cursor)

; EditorSearchPreviousStep

seaPr1:

  ld a,h
  or l
  jr nz,seaPr2

; Past the start: on from the end.

  ld hl,(Length)
  ld a,STAWRA
  ld (Status),a

; EditorSearchPreviousTry

seaPr2:

  dec hl
  ld (ScratchB),hl
  ld hl,(ScratchA)
  ld a,h
  or l
  jr z,seaNotFo
  dec hl
  ld (ScratchA),hl
  ld hl,(ScratchB)
  call repMatAt
  jr z,seaFou
  ld hl,(ScratchB)
  jr seaPr1

; EditorSearchCodeEnd

seaCodEn:
