; Compatibility command wrappers over
; the logical document interface.
; The command and session routines
; manage the cursor, dirty flag and
; status separately from document state.
; EditorBufferCodeStart

bufCodSt:

;@ROUTINE in A out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL,IX
; EditorBufferInsertByte

bufInsBy:

  ld (ScratchC),a
  ld hl,1
  jr bufIns

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL,IX
; EditorBufferInsertNewline

bufInsNe:

  ld hl,$0A0D
  ld (ScratchC),hl
  ld hl,2

; EditorBufferInsert

bufIns:

  ld (DocIns),hl
  ld hl,ScratchC

; Insert DocIns bytes from HL at Cursor.
; Only a successful splice moves it.

bufInsAt:
  call bufInsCu
  ret nc
  jr bufDocFa

; The same with no failure status:
; carry and docSpl's A when it fails.
;@ROUTINE in HL out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL,IX

bufInsCu:
  ld (DocInp),hl
  ld hl,0
  ld (DocRem),hl
  ld hl,(Cursor)
  ld (DocSta),hl
  call docSpl
  ret c
  ld hl,(Cursor)
  ld de,(DocIns)
  add hl,de
  ld (Cursor),hl
  jp bufCha

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL,IX
; EditorBufferBackspace

bufBac:

  ld hl,(Cursor)
  ld a,h
  or l
  jp z,bufBou
  dec hl
  rst $20
  cp 10
  jr nz,.bacOn
  ld a,h
  or l
  jr z,.bacOn
  dec hl
  rst $20
  cp 13
  jr z,.bacTw
  inc hl

; EditorBufferBackspaceOne

.bacOn:

  ld a,1
  jr .bacAp

; EditorBufferBackspaceTwo

.bacTw:

  ld a,2

; EditorBufferBackspaceApply

.bacAp:

  call bufDelAt
  ret c
  ld hl,(DocSta)
  ld (Cursor),hl
  or a
  ret

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL,IX
; EditorBufferDelete

bufDel:

  ld hl,(Cursor)
  rst $20
  jp c,bufBou
  cp 13
  ld a,1
  jr nz,bufDelSp
  ld a,2

; The byte-count deletion command
; delegates document changes to docSpl.
;@ROUTINE in A out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL,IX
; EditorBufferDeleteSpan

bufDelSp:

  ld hl,(Cursor)

; Delete A bytes at logical HL.

bufDelAt:

  ld e,a
  ld d,0
  call bufDelRg
  jr nc,bufCha

; EditorBufferDocumentFailure

bufDocFa:

  cp DOCERRCA
  jp nz,bufBou

; EditorBufferFull

bufFul:

  ld a,STAFUL
  ld (Status),a
  scf
  ret

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,HL
; EditorBufferChanged

bufCha:

  ld hl,Flags
  set 0,(hl)
  xor a
  ld (Status),a
  ret

; Delete DE bytes at logical HL through
; docSpl, its result returned as it is.
;@ROUTINE in DE,HL out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL,IX

bufDelRg:

  ld (DocSta),hl
  ld (DocRem),de
  ld hl,0
  ld (DocIns),hl
  ld (DocInp),hl
  jp docSpl

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry
; EditorBufferBoundary

bufBou:

  ld a,STABOU
  ld (Status),a
  scf
  ret

; EditorBufferCodeEnd

bufCodEn:
