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
  jr nz,seaAcc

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

; Enters with A 1 for a filled-in name
; that the first printable key replaces
; whole. Backspace or DEL first edits
; it instead. Any first key clears the
; flag, and litInp clears it on entry.
;@ROUTINE in A,DE,HL out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL

litFst:
  ld (LitNew),a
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
  ld hl,LitNew
  ld b,(hl)      ; 1 for the first key.
  ld (hl),0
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
  djnz .inpA1    ; Not the first key.
  ld (hl),b      ; The first: B is 0,
                 ; and the text goes.

.inpA1:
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
  call escDrain
  ret c          ; Only a lone Escape.
  jr .inpRe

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
  ld a,h
  or l
  jr nz,seaCheQu
  dec hl         ; FFFFh must wrap too.

; EditorSearchCheckQuery

seaCheQu:

  ld a,(QueLen)
  or a
  jp z,seaNoQue

; EditorSearchStart

seaSta:

; Seed the count from the row at
; the first candidate. LitNew is free
; after input. A cache miss or failed
; read leaves layout to ensVie.

  push hl
  call layFinLi
  ld c,a
  ld b,0
  sbc a,a        ; FF on a miss.
  ld (LitNew),a
  ld hl,(LayTopLi)
  add hl,bc
  ld (ScratchC),hl
  pop hl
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
  rst $28
  pop hl
  jr c,.staRe
  xor a
  ld (LitNew),a
  sbc hl,hl
  ld (ScratchC),hl
  ld a,STAWRA
  ld (Status),a

; EditorSearchStartReady

.staRe:

  ld (ScratchB),hl

; EditorSearchLoop: ScratchB the next
; position, ScratchA the positions left
; to try. docSeek passes those whose
; byte is not the query's first, a span
; at a time, so the match is called
; only where it can succeed. Each match
; call moves the kept span, so the next
; span is fetched afresh.

seaLoo:

  ld hl,(ScratchA)
  ld a,h
  or l
  jp z,seaNotFo
  ex de,hl       ; At most these.
  ld hl,(ScratchB)
  ld a,(QueBuf)
  call docSeek

; Carry: the byte found. ScratchA loses
; those passed, and the one found.

  ex de,hl
  push af
  ld hl,(ScratchA)
  sbc hl,de
  ld (ScratchA),hl
  ld hl,(ScratchB)
  add hl,de
  ld (ScratchB),hl
  pop af
  jr c,.try

; None: on from the span's end, or the
; document's.

  ld de,(Length)
  jr seaNor

; The match at the byte found, already
; counted as tried. HL is ScratchB.

.try:
  ld a,(QueLen)
  ld c,a
  call repMatAt
  jr nz,seaAdv
  call seaView

; EditorSearchFound

seaFou:

  ld hl,(ScratchB)
  ld (Cursor),hl
  ld hl,Flags
  res 2,(hl)
  ld a,(Status)
  or a
  ret

; Keep a visible match in place. A
; distant one goes on the last row,
; or the first when above Top. Pass
; its known line to edTop to avoid
; reading the file again for layout.

seaView:
  ld a,(LitNew)
  or a
  ret nz
  ld hl,(ScratchC)
  ld de,(LayTopLi)
  rst $28
  ld c,0
  jr c,.move
  ld a,(TexRows)
  ld c,a
  ld a,h
  or a
  jr nz,.below
  ld a,l
  cp c
  ret c

.below:
  dec c

.move:
  ld hl,(Top)
  push hl
  ld hl,(ScratchB)
  call navLinSt
  ld de,(ScratchC)
  call edTop
  pop hl
  ld a,(LitNew)
  or a
  ret z

; A failed read on the way back may
; have hidden an LF. Start again
; from the old Top with cold rows.

  ld (Top),hl
  xor a
  ld (LayFla),a
  jp layRes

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

; Ctrl+Up: the last query searched for
; back from the cursor, past the start
; to the end, as Ctrl+Down searches
; forward.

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
  jp z,seaNotFo
  dec hl
  ld (ScratchA),hl
  ld hl,(ScratchB)
  call repMatAt
  jp z,seaFou
  ld hl,(ScratchB)
  jr .pr1

; EditorSearchCodeEnd

seaCodEn:
