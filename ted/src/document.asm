; Lazy-gap document implementation.
; Logical offsets, not physical
; addresses, cross the mutation
; boundary. Calls are non-reentrant and
; use no console, file or session state.
; Span pointers remain valid only until
; reset, append or splice. Request/input
; storage must stay stable and outside
; document-owned scratch for the call.
; EditorDocumentCodeStart

DOCCODST:

; Set the exclusive arena limit from HL,
; which entry has already checked
; against the minimum arena.
;@ROUTINE in HL out A clobbers carry,zero,sign,parity,halfCarry,DE,HL
; EditorDocumentSetLimit

DOCSETLI:

  ld (TEXLIM),hl
  ld de,TEXTBASE
  or a
  sbc hl,de
  ld (TEXCAP),hl
  ret

;@ROUTINE out A,HL,carry,zero clobbers sign,parity,halfCarry
; EditorDocumentReset

DOCRES:

  ld hl,0
  ld (LENGTH),hl
  ld (DOCGAPST),hl
  ld hl,(TEXCAP)
  ld (DOCGAPEN),hl
  ld a,2
  ld (DOCPENCH),a
  xor a
  ld (DOCCHAFL),a
  ret

; DOCAPP appends a byte during loading,
; after reset and before interactive
; edits. The caller validates encoding.
; The gap remains after the loaded
; prefix. BC and input A are preserved.
; A full append changes neither length
; nor arena. No command change is
; emitted.
;@ROUTINE in A out A,carry,zero clobbers sign,parity,halfCarry,DE,HL
; EditorDocumentAppend

DOCAPP:

  ld de,(LENGTH)
  ld hl,(TEXCAP)
  or a
  sbc hl,de
  jr z,DOCAPPFU
  ld hl,TEXTBASE
  add hl,de
  ld (hl),a
  inc de
  ld (LENGTH),de
  ld (DOCGAPST),de
  push af
  ld a,2
  ld (DOCPENCH),a
  pop af
  or a
  ret

; EditorDocumentAppendFull

DOCAPPFU:

  scf
  ret

; DOCREABY reads the byte at logical HL.
; On success, A holds the byte and HL
; its physical address. EOF or a range
; error sets carry. BC is preserved for
; compatibility with the original
; byte-reader interface.
;@ROUTINE in HL out A,HL,carry,zero clobbers sign,parity,halfCarry,DE
; EditorDocumentReadByte

; RST 4's slot holds LD DE,(LENGTH)
; and OR A, then jumps here.

DOCREABY:
  sbc hl,de
  jr nc,DOCREAB1
  add hl,de
  call DOCPHYAD
  ld a,(hl)
  or a
  ret

; EditorDocumentReadByteEnd

DOCREAB1:

  scf
  ret

; Map an already-validated logical byte
; offset, without reading that byte. BC
; survives. No relocation or writable
; state is involved.
;@ROUTINE in HL out A,HL,carry,zero clobbers sign,parity,halfCarry,DE
; EditorDocumentPhysicalAddress

DOCPHYAD:

  ld de,(DOCGAPST)
  or a
  sbc hl,de
  jr nc,DOCPHYSU
  add hl,de
  jr DOCPHYBA

; EditorDocumentPhysicalSuffix

DOCPHYSU:

  ld de,(DOCGAPEN)
  add hl,de

; EditorDocumentPhysicalBase

DOCPHYBA:

  ld de,TEXTBASE
  add hl,de
  xor a
  ret

; Forward span at logical HL: physical
; HL and nonzero BC on success.
; EOF/range returns BC=0, carry set.
; Stops at the gap or EOF, without
; relocation. With a zero-sized gap the
; two adjacent physical spans
; may remain separate.
;@ROUTINE in HL out A,HL,BC,carry,zero clobbers sign,parity,halfCarry,DE
; EditorDocumentReadSpan

DOCREASP:

  ld de,(LENGTH)
  push hl
  or a
  sbc hl,de
  pop hl
  jr nc,DOCREAS3
  ld de,(DOCGAPST)
  push hl
  or a
  sbc hl,de
  pop hl
  jr c,DOCREAS2
  ld de,(LENGTH)

; EditorDocumentReadSpanCount

DOCREAS2:

  push hl
  ex de,hl
  or a
  sbc hl,de
  ld b,h
  ld c,l
  pop hl
  jp DOCPHYAD

; EditorDocumentReadSpanEnd

DOCREAS3:

  ld bc,0
  scf
  ret

; Backward span before exclusive logical
; HL. Successful HL is the final byte;
; BC counts backward to the gap or
; start. Zero/out-of-range
; returns BC=0/carry.
;@ROUTINE in HL out A,HL,BC,carry,zero clobbers sign,parity,halfCarry,DE
; EditorDocumentReadSpanBackward

DOCREAS1:

  ld a,h
  or l
  jr z,DOCREAS3
  ld de,(LENGTH)
  push hl
  or a
  sbc hl,de
  pop hl
  jr c,DOCBACVA
  jr nz,DOCREAS3

; EditorDocumentBackwardValid

DOCBACVA:

  push hl
  ld de,(DOCGAPST)
  or a
  sbc hl,de
  jr c,DOCBACPR
  jr z,DOCBACPR
  ld b,h
  ld c,l
  pop hl
  jr DOCBACAD

; EditorDocumentBackwardPrefix

DOCBACPR:

  pop hl
  ld b,h
  ld c,l

; EditorDocumentBackwardAddress

DOCBACAD:

  dec hl
  jp DOCPHYAD

; Checked logical copy to external DE,
; BC bytes. Zero length at EOF is valid.
; Destination must not overlap the arena
; or document scratch. All bounds are
; checked before the first destination
; write. Spans are consumed in bulk.
;@ROUTINE in HL,DE,BC out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorDocumentReadRange

DOCREARA:

  ld (DOCRANOF),hl
  ld (DOCRANTA),de
  ld (DOCRANCO),bc
  add hl,bc
  jp c,DOCRANER
  ld de,(LENGTH)
  or a
  sbc hl,de
  jp c,DOCRANVA
  jp nz,DOCRANER

; EditorDocumentRangeValid

DOCRANVA:

  ld a,b
  or c
  ret z
  ld hl,(DOCRANTA)
  call DOCCHEEX
  ret c

; EditorDocumentReadRangeLoop

DOCREAR1:

  ld hl,(DOCRANOF)
  call DOCREASP

; The validated range guarantees a
; nonempty span.

  ld de,(DOCRANCO)
  push hl
  ld h,b
  ld l,c
  or a
  sbc hl,de
  jr c,DOCREAR2
  ld b,d
  ld c,e

; EditorDocumentReadRangeSpan

DOCREAR2:

  pop hl
  push bc
  ld de,(DOCRANTA)
  ldir
  ld (DOCRANTA),de
  pop bc
  ld hl,(DOCRANOF)
  add hl,bc
  ld (DOCRANOF),hl
  ld hl,(DOCRANCO)
  or a
  sbc hl,bc
  ld (DOCRANCO),hl
  ld a,h
  or l
  jr nz,DOCREAR1
  ret

; HL pointer, BC nonzero count. Reject
; wrapped spans and overlap with the
; arena or any document
; request/result/scratch byte before
; reading/writing.
;@ROUTINE in HL,BC out A,carry,zero clobbers sign,parity,halfCarry,DE,HL
; EditorDocumentCheckExternal

DOCCHEEX:

; Length remains in its legacy slot but
; is document-owned state.

  push hl
  add hl,bc
  jr c,DOCEXTWR
  ld de,LENGTH
  or a
  sbc hl,de
  pop hl
  jr c,DOCEXTAR
  jr z,DOCEXTAR
  push hl
  ld de,LENGTH+2
  or a
  sbc hl,de
  pop hl
  jp c,DOCALIER

; EditorDocumentExternalArena

DOCEXTAR:

  push hl
  add hl,bc
  jr c,DOCEXTWR
  ld de,TEXTBASE
  or a
  sbc hl,de
  pop hl
  jr c,DOCEXTWO
  jr z,DOCEXTWO
  push hl
  ld de,(TEXLIM)
  or a
  sbc hl,de
  pop hl
  jp c,DOCALIER

; EditorDocumentExternalWorkspace

DOCEXTWO:

  push hl
  add hl,bc
  ld de,DOCSTA
  or a
  sbc hl,de
  pop hl
  jr c,DOCEXTRE
  jr z,DOCEXTRE
  ld de,DOCWOREN
  or a
  sbc hl,de
  jp c,DOCALIER

; EditorDocumentExternalReady

DOCEXTRE:

  xor a
  ret

; EditorDocumentExternalWrap

DOCEXTWR:

  pop hl
  jp DOCRANER

; Exact literal match across spans. C
; nonzero (1..64), DE stable query bytes
; excluding newlines. Z=match, NZ=no
; match including EOF. C is preserved.
; Reads never change DocChange fields or
; session scratch.
;@ROUTINE in HL,DE,C out A,carry,zero clobbers sign,parity,halfCarry,B,DE,HL
; EditorDocumentMatchLiteral

DOCMATLI:

  push bc
  ld (DOCMATOF),hl
  ld (DOCMATIN),de
  ld a,c
  ld (DOCMATCO),a

; EditorDocumentMatchSpan

DOCMATSP:

  ld hl,(DOCMATOF)
  call DOCREASP
  jr c,DOCMATNO
  ld de,(DOCMATIN)

; EditorDocumentMatchLoop

DOCMATLO:

  ld a,(de)
  cp (hl)
  jr nz,DOCMATNO
  inc hl
  inc de
  ld a,(DOCMATCO)
  dec a
  ld (DOCMATCO),a
  jr z,DOCMATYE
  push hl
  ld hl,(DOCMATOF)
  inc hl
  ld (DOCMATOF),hl
  pop hl
  dec bc
  ld a,b
  or c
  jr nz,DOCMATLO
  ld (DOCMATIN),de
  jr DOCMATSP

; EditorDocumentMatchYes

DOCMATYE:

  xor a
  pop bc
  ret

; EditorDocumentMatchNo

DOCMATNO:

  ld a,1
  or a
  pop bc
  ret

; Atomic validated splice using four
; request words. Success A=0/carry
; clear; failure A=error/carry set.
; Result flags zero for rejection or an
; empty splice. Result range words are
; meaningful only when content
; flag bit 0 is set.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorDocumentSplice

DOCSPL:

  xor a
  ld (DOCCHAFL),a
  ld hl,(DOCSTA)
  ld de,(LENGTH)
  or a
  sbc hl,de
  jp c,DOCSTAVA
  jp nz,DOCRANER

; EditorDocumentStartValid

DOCSTAVA:

  ld hl,(DOCSTA)
  ld de,(DOCREM)
  add hl,de
  jp c,DOCRANER
  ld (DOCEND),hl
  ld de,(LENGTH)
  or a
  sbc hl,de
  jp c,DOCENDVA
  jp nz,DOCRANER

; EditorDocumentEndValid

DOCENDVA:

  ld hl,(DOCSTA)
  call DOCCHEEN
  ret c
  ld hl,(DOCEND)
  call DOCCHEEN
  ret c
  ld hl,(LENGTH)
  ld de,(DOCREM)
  or a
  sbc hl,de
  ld de,(DOCINS)
  add hl,de
  jp c,DOCCAPER
  ld (DOCNEWLE),hl
  ld de,(TEXCAP)
  or a
  sbc hl,de
  jp c,DOCCAPVA
  jp nz,DOCCAPER

; EditorDocumentCapacityValid

DOCCAPVA:

  ld a,1
  ld (DOCWORFL),a
  ld bc,(DOCINS)
  ld a,b
  or c
  jr z,DOCINPVA
  ld hl,(DOCINP)
  call DOCCHEEX
  ret c
  ld hl,(DOCINP)
  ld d,0

; EditorDocumentValidateInput

DOCVALIN:

  ld a,(hl)
  ld e,a
  ld a,d
  or a
  ld a,e
  jr z,DOCVALOR
  cp 10
  jp nz,DOCTEXER
  ld d,0
  jr DOCVALNE

; EditorDocumentValidateOrdinary

DOCVALOR:

  cp 13
  jr nz,DOCVALNO
  ld d,1
  jr DOCVALNE

; EditorDocumentValidateNotCr

DOCVALNO:

  cp 10
  jr z,DOCVALNE
  cp 9
  jr z,DOCVALN1
  cp 32
  jp c,DOCTEXER
  cp 127
  jp nc,DOCTEXER
  jr DOCVALN1

; EditorDocumentValidateNewline

DOCVALNE:

  ld a,3
  ld (DOCWORFL),a

; EditorDocumentValidateNext

DOCVALN1:

  inc hl
  dec bc
  ld a,b
  or c
  jr nz,DOCVALIN
  ld a,d
  or a
  jp nz,DOCTEXER

; EditorDocumentInputValid

DOCINPVA:

  ld bc,(DOCREM)
  ld hl,(DOCINS)
  ld a,h
  or l
  or b
  or c
  ret z
  ld a,b
  or c
  jr z,DOCREMSC
  ld (DOCRANCO),bc
  ld hl,(DOCSTA)
  ld (DOCRANOF),hl

; EditorDocumentRemovedSpan

DOCREMSP:

  ld hl,(DOCRANOF)
  call DOCREASP

; Clamp the physical span to the
; still-unscanned removed range.

  push hl
  ld hl,(DOCRANCO)
  or a
  sbc hl,bc
  jr nc,DOCREMS1
  ld bc,(DOCRANCO)

; EditorDocumentRemovedSpanCount

DOCREMS1:

  ld hl,(DOCRANOF)
  add hl,bc
  ld (DOCRANOF),hl
  ld hl,(DOCRANCO)
  or a
  sbc hl,bc
  ld (DOCRANCO),hl
  pop hl

; EditorDocumentScanRemoved

DOCSCARE:

  ld a,(hl)
  cp 10
  jr nz,DOCSCAR1
  ld a,3
  ld (DOCWORFL),a
  jr DOCREMSC

; EditorDocumentScanRemovedNext

DOCSCAR1:

  inc hl
  dec bc
  ld a,b
  or c
  jr nz,DOCSCARE
  ld hl,(DOCRANCO)
  ld a,h
  or l
  jr nz,DOCREMSP

; EditorDocumentRemovedScanned

DOCREMSC:

; All rejection checks are complete.
; Only accepted edits relocate.

  call DOCMOVGA

; Removed bytes become additional gap
; space before inserting, so equal-sized
; replacement is valid even in a
; previously full arena.

  ld hl,(DOCGAPEN)
  ld de,(DOCREM)
  add hl,de
  ld (DOCGAPEN),hl
  ld bc,(DOCINS)
  ld a,b
  or c
  jr z,DOCPUB
  ld hl,(DOCGAPST)
  ld de,TEXTBASE
  add hl,de
  ex de,hl
  ld hl,(DOCINP)
  ldir
  ld hl,(DOCGAPST)
  ld de,(DOCINS)
  add hl,de
  ld (DOCGAPST),hl

; EditorDocumentPublish

DOCPUB:

  ld hl,(DOCNEWLE)
  ld (LENGTH),hl
  ld hl,(DOCSTA)
  ld (DOCCHAST),hl
  ld hl,(DOCREM)
  ld (DOCCHARE),hl
  ld hl,(DOCINS)
  ld (DOCCHAIN),hl
  ld a,(DOCWORFL)
  ld (DOCCHAFL),a
  ld a,(DOCPENCH)
  cp 2
  jr nc,DOCCHACO
  inc a
  ld (DOCPENCH),a

; EditorDocumentChangeCountReady

DOCCHACO:

  xor a
  ret

; DOCACKCH clears the pending-change
; count after synchronous consumption.
; The count saturates at two to
; distinguish an unconsumed batch from
; a single range update.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry
; EditorDocumentAcknowledgeChanges

DOCACKCH:

  xor a
  ld (DOCPENCH),a
  ret

; Move the gap to the prevalidated
; request start. A zero-sized gap needs
; only new bounds, and a gap already at
; the edit point copies no document
; bytes. The direction-specific block
; transfer protects overlap. No
; zero-count LDIR.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorDocumentMoveGap

DOCMOVGA:

  ld hl,(DOCGAPEN)
  ld de,(DOCGAPST)
  or a
  sbc hl,de
  jr z,DOCMOVEM
  ld hl,(DOCSTA)
  or a
  sbc hl,de
  ret z
  jr c,DOCMOVLE
  ld (DOCTAI),hl
  ld b,h
  ld c,l
  ld hl,(DOCGAPST)
  ld de,TEXTBASE
  add hl,de
  push hl
  ld hl,(DOCGAPEN)
  add hl,de
  pop de
  ldir
  ld hl,(DOCGAPEN)
  ld de,(DOCTAI)
  add hl,de
  jr DOCMOVPU

; EditorDocumentMoveLeft

DOCMOVLE:

  ld hl,(DOCGAPST)
  ld de,(DOCSTA)
  or a
  sbc hl,de
  ld (DOCTAI),hl
  ld b,h
  ld c,l
  ld hl,(DOCGAPEN)
  ld de,TEXTBASE-1
  add hl,de
  push hl
  ld hl,(DOCGAPST)
  add hl,de
  pop de
  lddr
  ld hl,(DOCGAPEN)
  ld de,(DOCTAI)
  or a
  sbc hl,de

; EditorDocumentMovePublish

DOCMOVPU:

  ld (DOCGAPEN),hl
  ld hl,(DOCSTA)
  ld (DOCGAPST),hl
  or a
  ret

; EditorDocumentMoveEmptyGap

DOCMOVEM:

  ld hl,(DOCSTA)
  ld (DOCGAPST),hl
  ld (DOCGAPEN),hl
  or a
  ret

; A legal cursor/range endpoint cannot
; follow the CR half of a CRLF pair.
;@ROUTINE in HL out A,carry,zero clobbers sign,parity,halfCarry,DE,HL
; EditorDocumentCheckEndpoint

DOCCHEEN:

  ld a,h
  or l
  ret z
  dec hl
  rst $20
  cp 13
  jp z,DOCTEXER
  or a
  ret

; EditorDocumentRangeError

DOCRANER:

  ld a,DOCERRRA
  scf
  ret

; EditorDocumentTextError

DOCTEXER:

  ld a,DOCERRTE
  scf
  ret

; EditorDocumentCapacityError

DOCCAPER:

  ld a,DOCERRCA
  scf
  ret

; EditorDocumentAliasError

DOCALIER:

  ld a,DOCERRAL
  scf
  ret

; EditorDocumentCodeEnd

DOCCODEN:
