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
  jr c,.can
  ld a,(QueLen)
  or a
  jp nz,seaAcc

; EditorSearchCancel

.can:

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

.inpr1:

  ld de,(RenCol)
  call renLit

; EditorLiteralInputRead

.inpRe:

  call readByte
  cp 27
  jr z,.inpCa
  cp 13
  ret z
  cp 8
  jr z,.inpDe
  cp 9
  jr z,.inpAp
  cp 32
  jr c,.inpRi
  cp 127
  jr c,.inpAp
  jr z,.inpDe

; EditorLiteralInputRing

.inpRi:

  ld a,7
  call outByt
  jr .inpRe

; EditorLiteralInputDelete

.inpDe:

  ld hl,(RenPoi)
  ld a,(hl)
  or a
  jr z,.inpRi
  dec (hl)
  jr .inpr1

; EditorLiteralInputAppend

.inpAp:

  ld c,a
  ld hl,(RenPoi)
  ld a,(hl)
  cp QUECAP
  jr nc,.inpRi
  inc (hl)
  inc hl
  ld e,a
  ld d,0
  add hl,de
  ld (hl),c
  jr .inpr1

; EditorLiteralInputCancel

.inpCa:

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
  jr c,.litVi
  ld e,a
  ld d,0
  add hl,de
  ld a,b
  sub e
  ld b,a

; EditorRenderLiteralVisible

.litVi:

  ld a,b
  or a
  jr z,.litFi

; EditorRenderLiteralLoop

.litLo:

  ld a,(hl)
  cp 9
  jr nz,.litBy
  ld a,'>'

; EditorRenderLiteralByte

.litBy:

  push hl
  push bc
  rst $10
  pop bc
  pop hl
  inc hl
  djnz .litLo

; EditorRenderLiteralFill

.litFi:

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
  jr c,.staRe
  sbc hl,hl
  ld a,STAWRA
  ld (Status),a

; EditorSearchStartReady

.staRe:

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

.pr1:

  ld a,h
  or l
  jr nz,.pr2

; Past the start: on from the end.

  ld hl,(Length)
  ld a,STAWRA
  ld (Status),a

; EditorSearchPreviousTry

.pr2:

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
  jr .pr1

; EditorSearchCodeEnd

seaCodEn:
