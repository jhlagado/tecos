; Compatibility command wrappers over
; the logical document interface.
; The command and session routines
; manage the cursor, dirty flag and
; status separately from document state.
; EditorBufferCodeStart

BUFCODST:

;@ROUTINE in A out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorBufferInsertByte

BUFINSBY:

  ld (SCRATCHC),a
  ld hl,1
  jr BUFINS

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorBufferInsertNewline

BUFINSNE:

  ld hl,$0A0D
  ld (SCRATCHC),hl
  ld hl,2

; EditorBufferInsert

BUFINS:

  ld (DOCINS),hl
  ld hl,SCRATCHC
  ld (DOCINP),hl
  ld hl,0
  ld (DOCREM),hl
  ld hl,(CURSOR)
  ld (DOCSTA),hl
  call DOCSPL
  jr c,BUFDOCFA
  ld hl,(CURSOR)
  ld de,(DOCINS)
  add hl,de
  ld (CURSOR),hl
  jp BUFCHA

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorBufferBackspace

BUFBAC:

  ld hl,(CURSOR)
  ld a,h
  or l
  jp z,BUFBOU
  dec hl
  push hl
  call DOCREABY
  pop hl
  cp 10
  jr nz,BUFBACON
  ld a,h
  or l
  jr z,BUFBACON
  dec hl
  push hl
  call DOCREABY
  pop hl
  cp 13
  jr z,BUFBACTW
  inc hl

; EditorBufferBackspaceOne

BUFBACON:

  ld a,1
  jr BUFBACAP

; EditorBufferBackspaceTwo

BUFBACTW:

  ld a,2

; EditorBufferBackspaceApply

BUFBACAP:

  ld (DOCSTA),hl
  call BUFDELAT
  ret c
  ld hl,(DOCSTA)
  ld (CURSOR),hl
  or a
  ret

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorBufferDelete

BUFDEL:

  ld hl,(CURSOR)
  call DOCREABY
  jp c,BUFBOU
  cp 13
  ld a,1
  jr nz,BUFDELSP
  ld a,2

; The byte-count deletion command
; delegates document changes to DOCSPL.
;@ROUTINE in A out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorBufferDeleteSpan

BUFDELSP:

  ld hl,(CURSOR)
  ld (DOCSTA),hl

; EditorBufferDeleteAt

BUFDELAT:

  ld l,a
  ld h,0
  ld (DOCREM),hl
  ld hl,0
  ld (DOCINS),hl
  ld (DOCINP),hl
  call DOCSPL
  jr nc,BUFCHA

; EditorBufferDocumentFailure

BUFDOCFA:

  cp DOCERRCA
  jp nz,BUFBOU

; EditorBufferFull

BUFFUL:

  ld a,STAFUL
  ld (STATUS),a
  scf
  ret

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,HL
; EditorBufferChanged

BUFCHA:

  ld hl,FLAGS
  set 0,(hl)
  xor a
  ld (STATUS),a
  ret

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry
; EditorBufferBoundary

BUFBOU:

  ld a,STABOU
  ld (STATUS),a
  scf
  ret

;@ROUTINE in HL out A,HL,carry,zero clobbers sign,parity,halfCarry,DE
; EditorBufferByteAt

BUFBYTAT:

  jp DOCREABY

; EditorBufferCodeEnd

BUFCODEN:
