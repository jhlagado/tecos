; TEDP's document: the same calls as
; document.asm, over a piece table. The
; original file stays on the card, read
; through a four-page cache; added text
; is kept in RAM. A piece is the kind,
; 0 for the file or 1 for added text,
; then its start and length. Saving
; writes the whole document, and the new
; file becomes the one piece.

; Offsets are logical and 16-bit, as in
; document.asm, so a document holds at
; most 65,535 bytes.

; PDMAX, PDPAGE and PDSLOTS are in
; tedp.asm, ahead of memory.asm. The
; added text starts at PDADD0.

PDTAB0    EQU   TEXTBASE+PDMAX*5
PDADD0    EQU   PDTAB0+PDSLOTS*PDPAGE

; Set the arena from TEXTBASE to HL: the
; piece table, the page slots, then the
; added text in the rest.
;@ROUTINE in HL out A clobbers carry,zero,sign,parity,halfCarry,DE,HL
; EditorDocumentSetLimit

DOCSETLI:
  ld (TEXLIM),hl
  ld de,PDADD0
  or a
  sbc hl,de
  ld (TEXCAP),hl
  ret

;@ROUTINE out A,HL,carry,zero clobbers sign,parity,halfCarry
; EditorDocumentReset

DOCRES:
  ld hl,0
  ld (LENGTH),hl
  ld (PDNP),hl
  ld (PDTOP),hl
  ld a,2
  ld (DOCPENCH),a
  xor a
  ld (DOCCHAFL),a
  ld (PDOPEN),a

; Nothing cached: no span, no piece
; cursor, no page.

PDFORGE:
  xor a          ; No span kept.
  ld (PDLN),a
  ld (PDLN+1),a
  ld hl,0
  ld (PDCI),hl
  ld (PDCS),hl
  ld hl,$FFFF
  ld (PDTAG),hl
  ld (PDTAG+2),hl
  ld (PDTAG+4),hl
  ld (PDTAG+6),hl
  ret

; Loading counts the file's bytes; they
; stay in the file. BC and A survive. A
; carry says the file is too long.
;@ROUTINE in A out A,carry,zero clobbers sign,parity,halfCarry,DE,HL
; EditorDocumentAppend

DOCAPP:
  ld hl,(LENGTH)
  inc hl
  push af
  ld a,h
  or l
  jr z,DOCAPPFU
  ld (LENGTH),hl
  ld a,2
  ld (DOCPENCH),a
  pop af
  or a
  ret

; EditorDocumentAppendFull

DOCAPPFU:
  pop af
  scf
  ret

; After a load, the file named in FCB
; is the document's one piece; an empty
; document has none. A survives.

PDBIND:
  push af
  call PDFORGE
  ld hl,0
  ld (PDNP),hl
  ld (PDTOP),hl
  xor a
  ld (PDOPEN),a
  ld hl,(LENGTH)
  ld a,h
  or l
  jr z,PDBIND1
  ld hl,FCB
  ld de,PDFCB
  ld bc,12
  ldir
  ld h,d
  ld l,e
  inc de
  ld (hl),0
  ld bc,23
  ldir
  ld de,PDFCB
  ld c,15
  call CALLBDOS
  inc a
  jr z,PDBIND1
  ld a,1
  ld (PDOPEN),a
  ld (PDNP),a
  ld hl,(PDTABP)
  xor a
  ld (hl),a      ; From the file,
  inc hl
  ld (hl),a      ; at offset 0,
  inc hl
  ld (hl),a
  inc hl
  ld de,(LENGTH)
  ld (hl),e      ; the whole length.
  inc hl
  ld (hl),d

PDBIND1:
  pop af
  ret

; After a good Save the saved file is
; the document, so it becomes the one
; piece and the added text goes.
; Changes all but IX and IY.

PDREBAS:
  xor a
  jp PDBIND

; DOCREABY reads the byte at logical HL.
; On success, A holds the byte and HL
; its address in RAM. EOF or a range
; error sets carry. BC survives.
;@ROUTINE in HL out A,HL,carry,zero clobbers sign,parity,halfCarry,DE
; EditorDocumentReadByte

; RST 4's slot holds LD DE,(LENGTH)
; and OR A, then jumps here.

DOCREABY:
  sbc hl,de
  jr nc,DOCREAB1
  add hl,de

; Within the kept span, the byte is at
; once: no call, no search.

  ld de,(PDLS)
  or a
  sbc hl,de      ; Into the span.
  jr c,DOCREAB2
  ex de,hl
  ld hl,(PDLN)
  scf
  sbc hl,de      ; Past its end?
  jr c,DOCREAB3
  ld hl,(PDLP)
  add hl,de
  ld a,(hl)
  or a
  ret

; Before the span: HL back to the
; offset.

DOCREAB2:
  add hl,de
  jr DOCREAB4

; After it.

DOCREAB3:
  ld hl,(PDLS)
  add hl,de

DOCREAB4:
  push bc
  call PDSLOW
  pop bc
  jr c,DOCREAB1
  ld a,(hl)
  or a
  ret

; EditorDocumentReadByteEnd

DOCREAB1:
  scf
  ret

; Forward span at logical HL: its first
; byte's address in HL and a nonzero
; count in BC. EOF or range gives BC=0
; and carry. A span ends at a piece's
; or a page's end.
;@ROUTINE in HL out A,HL,BC,carry,zero clobbers sign,parity,halfCarry,DE
; EditorDocumentReadSpan

DOCREASP:
  ld de,(LENGTH)
  push hl
  or a
  sbc hl,de
  pop hl
  jr nc,DOCREAS3
  call PDSPAN
  jr c,DOCREAS3
  xor a
  ret

; EditorDocumentReadSpanEnd

DOCREAS3:
  ld bc,0
  scf
  ret

; The span at logical HL, below LENGTH:
; HL its address, BC its count. The
; last span found is kept, so reading
; on through it costs no search. Carry
; for a read that failed.

PDSPAN:
  push hl
  ld de,(PDLS)
  or a
  sbc hl,de      ; Into the kept span.
  jr c,PDSMISS
  ld b,h
  ld c,l
  ld hl,(PDLN)
  or a
  sbc hl,bc      ; Bytes left in it.
  jr c,PDSMISS
  jr z,PDSMISS
  push hl
  ld hl,(PDLP)
  add hl,bc
  pop bc
  pop de
  or a
  ret

PDSMISS:
  pop hl

; Find the piece, then its bytes. IX is
; the caller's again after.

PDSLOW:
  push ix
  call PDSLO1
  pop ix
  ret

PDSLO1:
  ld (PDP),hl
  call PDFIND
  ld hl,(PDP)
  ld de,(PDFS)
  or a
  sbc hl,de
  ld (PDOFF),hl  ; The offset in the
                 ; piece.
  ld ix,(PDFE)
  ld a,(ix+0)
  or a
  jr z,PDSFILE

; Added text: the whole piece is one
; span in RAM.

  ld l,(ix+1)
  ld h,(ix+2)
  ld de,(PDADDP)
  add hl,de
  ld (PDLP),hl
  ld hl,(PDFS)
  ld (PDLS),hl
  ld l,(ix+3)
  ld h,(ix+4)
  ld (PDLN),hl
  jr PDSKEEP

; From the file: the part of the piece
; within one page.

PDSFILE:
  ld l,(ix+1)
  ld h,(ix+2)
  ld de,(PDOFF)
  add hl,de      ; The byte's place in
  ld (PDFO),hl   ; the file.
  ld a,h
  srl a          ; Its page: offset/512.
  call PDLOAD
  ret c
  ld (PDLP),hl   ; The page's address.
  ld a,(PDFO+1)
  and 1
  ld d,a
  ld a,(PDFO)
  ld e,a         ; Offset in the page.
  add hl,de
  ld (PDLP),hl   ; The byte's address.
  ld (PDT),de
  ld hl,PDPAGE
  or a
  sbc hl,de      ; Left in the page.
  push hl
  ld l,(ix+3)
  ld h,(ix+4)
  ld de,(PDOFF)
  or a
  sbc hl,de      ; Left in the piece.
  pop de
  push hl
  or a
  sbc hl,de
  pop hl
  jr c,PDSFIL1
  ex de,hl       ; The page ends first.

PDSFIL1:
  ld (PDLN),hl
  ld hl,(PDP)
  ld (PDLS),hl

PDSKEEP:
  ld hl,(PDLS)
  ld de,(PDP)
  ex de,hl
  or a
  sbc hl,de
  ld b,h
  ld c,l         ; P less the span's
  ld hl,(PDLN)   ; start.
  or a
  sbc hl,bc
  push hl
  ld hl,(PDLP)
  add hl,bc
  pop bc
  or a
  ret

; Page A of the file into a slot: HL its
; address, carry for a failed read. Four
; records, a slot round, the one read
; longest ago replaced.

PDLOAD:
  ld (PDPG),a
  ld hl,PDTAG
  ld b,0

PDLOAD1:
  ld a,(PDPG)
  cp (hl)
  jr nz,PDLOAD2
  inc hl
  ld a,(hl)
  dec hl
  or a
  jp z,PDLOADH   ; Already there.

PDLOAD2:
  inc hl
  inc hl
  inc b
  ld a,b
  cp PDSLOTS
  jr nz,PDLOAD1
  ld a,(PDNEXT)
  ld b,a
  inc a
  and PDSLOTS-1
  ld (PDNEXT),a
  ld a,b
  add a,a
  ld e,a
  ld d,0
  ld hl,PDTAG
  add hl,de
  ld (hl),$FF    ; Unknown while read.
  inc hl
  ld (hl),$FF
  push hl
  push bc
  call PDSLOT
  ld (PDT),hl
  ld a,(PDPG)
  ld l,a
  ld h,0
  add hl,hl
  add hl,hl      ; Its first record.
  ld (PDFCB+33),hl
  xor a
  ld (PDFCB+35),a
  ld b,4

PDREAD:
  push bc
  ld de,(PDT)
  ld c,26
  call CALLBDOS
  ld de,PDFCB
  ld c,33
  call CALLBDOS
  pop bc
  cp 2
  jr nc,PDRBAD   ; 1 is past the file's
                 ; end: a page's tail.
  ld hl,(PDT)
  ld de,128
  add hl,de
  ld (PDT),hl
  ld hl,(PDFCB+33)
  inc hl
  ld (PDFCB+33),hl
  djnz PDREAD
  ld de,DMA      ; TED's own DMA again.
  ld c,26
  call CALLBDOS
  pop bc
  pop hl
  ld a,(PDPG)
  dec hl
  ld (hl),a
  inc hl
  ld (hl),0
  call PDSLOT
  or a
  ret

PDRBAD:
  ld de,DMA
  ld c,26
  call CALLBDOS
  pop bc
  pop hl
  xor a          ; No span kept.
  ld (PDLN),a
  ld (PDLN+1),a
  scf
  ret

PDLOADH:
  call PDSLOT
  or a
  ret

; The address of slot B.

PDSLOT:
  ld hl,(PDCBUF)
  ld a,b
  add a,a        ; 512 bytes: B*2 to
  add a,h        ; the high byte.
  ld h,a
  ret

; The piece holding logical (PDP), below
; LENGTH, or PDNP at the end: index in
; PDFI, start in PDFS, entry in PDFE.
; From the last piece found when it lies
; before, else from the first.

PDFIND:
  ld hl,(PDP)
  ld de,(PDCS)
  or a
  sbc hl,de
  jr nc,PDFIND1
  ld hl,0
  ld (PDCI),hl
  ld (PDCS),hl

PDFIND1:
  ld hl,(PDCI)
  ld (PDFI),hl
  call PDENT
  ld (PDFE),hl
  ld hl,(PDCS)
  ld (PDFS),hl

PDFIND2:
  ld hl,(PDFI)
  ld de,(PDNP)
  or a
  sbc hl,de
  jr nc,PDFEND   ; Past the last piece.
  ld ix,(PDFE)
  ld l,(ix+3)
  ld h,(ix+4)
  ld de,(PDFS)
  add hl,de      ; This piece's end.
  ld de,(PDP)
  or a
  sbc hl,de
  jr z,PDFNEXT
  jr nc,PDFHIT

PDFNEXT:
  ld l,(ix+3)
  ld h,(ix+4)
  ld de,(PDFS)
  add hl,de
  ld (PDFS),hl
  ld hl,(PDFI)
  inc hl
  ld (PDFI),hl
  ld de,5
  add ix,de
  ld (PDFE),ix
  jr PDFIND2

PDFHIT:
  ld hl,(PDFI)
  ld (PDCI),hl
  ld hl,(PDFS)
  ld (PDCS),hl

PDFEND:
  ret

; HL = the entry of piece HL.

PDENT:
  ld d,h
  ld e,l
  add hl,hl
  add hl,hl
  add hl,de
  ld de,(PDTABP)
  add hl,de
  ret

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
  jp c,DOCRANER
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
; request words, as document.asm's: the
; same checks, then the piece table
; changes instead of the gap.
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

; Room for the added bytes, and for two
; more pieces at most.

  ld hl,(PDTOP)
  ld de,(DOCINS)
  add hl,de
  jp c,DOCCAPER
  ld de,(TEXCAP)
  ex de,hl
  or a
  sbc hl,de
  jp c,DOCCAPER
  ld hl,(PDNP)
  ld de,PDMAX-2
  or a
  sbc hl,de
  jp nc,DOCCAPER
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
  jp c,DOCRANER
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
  call PDEDIT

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
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry
; EditorDocumentAcknowledgeChanges

DOCACKCH:
  xor a
  ld (DOCPENCH),a
  ret

; The accepted splice on the pieces: the
; removed range goes, then the inserted
; bytes join the added text and a piece
; names them. Every check has passed.

PDEDIT:
  xor a          ; No span kept.
  ld (PDLN),a
  ld (PDLN+1),a
  ld hl,0
  ld (PDCI),hl
  ld (PDCS),hl
  ld hl,(DOCREM)
  ld a,h
  or l
  jr z,PDEINS
  ld hl,(DOCEND)
  call PDSPLIT
  ld (PDB),hl    ; First piece after.
  ld hl,(PDNP)
  ld (PDK),hl
  ld hl,(DOCSTA)
  call PDSPLIT   ; First piece removed.
  ld (PDA),hl

; A split at the start moves the end's
; piece up by one.

  ld hl,(PDNP)
  ld de,(PDK)
  or a
  sbc hl,de
  ld de,(PDB)
  add hl,de
  ld de,(PDA)
  or a
  sbc hl,de
  ld b,h
  ld c,l         ; Pieces to remove.
  ld hl,(PDA)
  call PDDEL
  xor a          ; No span kept.
  ld (PDLN),a
  ld (PDLN+1),a
  ld hl,0
  ld (PDCI),hl
  ld (PDCS),hl

PDEINS:
  ld hl,(DOCINS)
  ld a,h
  or l
  ret z
  ld hl,(DOCSTA)
  call PDSPLIT
  ld (PDA),hl

; The bytes go on the added text.

  ld hl,(PDTOP)
  ld de,(PDADDP)
  add hl,de
  ex de,hl
  ld hl,(DOCINP)
  ld bc,(DOCINS)
  ldir

; A piece of added text that ends where
; these begin grows instead.

  ld hl,(PDA)
  ld a,h
  or l
  jr z,PDENEW
  dec hl
  call PDENT
  push hl
  pop ix
  ld a,(ix+0)
  or a
  jr z,PDENEW
  ld l,(ix+1)
  ld h,(ix+2)
  ld e,(ix+3)
  ld d,(ix+4)
  add hl,de
  ld de,(PDTOP)
  or a
  sbc hl,de
  jr nz,PDENEW
  ld l,(ix+3)
  ld h,(ix+4)
  ld de,(DOCINS)
  add hl,de
  ld (ix+3),l
  ld (ix+4),h
  jr PDEDONE

PDENEW:
  ld hl,(PDA)
  call PDOPENS   ; Room at index PDA.
  ld hl,(PDA)
  call PDENT
  ld (hl),1
  inc hl
  ld de,(PDTOP)
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  ld de,(DOCINS)
  ld (hl),e
  inc hl
  ld (hl),d

PDEDONE:
  ld hl,(PDTOP)
  ld de,(DOCINS)
  add hl,de
  ld (PDTOP),hl
  xor a          ; No span kept.
  ld (PDLN),a
  ld (PDLN+1),a
  ld hl,0
  ld (PDCI),hl
  ld (PDCS),hl
  ret

; A piece boundary at logical HL, at
; most LENGTH: HL the index of the piece
; that starts there, splitting one if
; need be.

PDSPLIT:
  ld (PDP),hl
  ld de,(LENGTH)
  or a
  sbc hl,de
  jr nz,PDSPL1
  ld hl,(PDNP)   ; The end.
  ret

PDSPL1:
  call PDFIND
  ld hl,(PDP)
  ld de,(PDFS)
  or a
  sbc hl,de
  jr nz,PDSPL2
  ld hl,(PDFI)   ; A piece starts here.
  ret

PDSPL2:
  ld (PDOFF),hl
  ld hl,(PDFI)
  inc hl
  push hl
  call PDOPENS   ; Room after it.
  ld hl,(PDFI)
  call PDENT
  push hl
  pop ix         ; The piece cut short,
  ld de,5        ; then the rest.
  add hl,de
  ld a,(ix+0)
  ld (hl),a
  inc hl
  ld e,(ix+1)
  ld d,(ix+2)
  push hl
  ld hl,(PDOFF)
  add hl,de
  ex de,hl
  pop hl
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  push hl
  ld l,(ix+3)
  ld h,(ix+4)
  ld de,(PDOFF)
  or a
  sbc hl,de
  ex de,hl
  pop hl
  ld (hl),e
  inc hl
  ld (hl),d
  ld hl,(PDOFF)
  ld (ix+3),l
  ld (ix+4),h
  xor a          ; No span kept.
  ld (PDLN),a
  ld (PDLN+1),a
  ld hl,0
  ld (PDCI),hl
  ld (PDCS),hl
  pop hl
  ret

; Room for one piece at index HL: those
; from it on move up one.

PDOPENS:
  push hl
  ld hl,(PDNP)
  call PDENT
  dec hl         ; The last byte in use.
  pop de
  push hl
  ex de,hl
  call PDENT     ; The first to move.
  ex de,hl
  pop hl
  push hl
  or a
  sbc hl,de
  inc hl         ; Bytes to move.
  ld b,h
  ld c,l
  pop hl
  ld a,b
  or c
  jr z,PDOPEN1
  ld d,h
  ld e,l
  inc de
  inc de
  inc de
  inc de
  inc de
  lddr

PDOPEN1:
  ld hl,(PDNP)
  inc hl
  ld (PDNP),hl
  ret

; BC pieces from index HL go: those
; after them move down.

PDDEL:
  ld a,b
  or c
  ret z
  ld (PDN),bc
  ld (PDK),hl
  add hl,bc
  push hl        ; The first kept.
  call PDENT
  push hl        ; Its entry.
  ld hl,(PDK)
  call PDENT
  ex de,hl       ; The first to go.
  pop hl
  pop bc
  push hl
  ld hl,(PDNP)
  or a
  sbc hl,bc      ; Pieces kept after.
  ld b,h
  ld c,l
  add hl,hl
  add hl,hl
  add hl,bc      ; Their bytes.
  ld b,h
  ld c,l
  pop hl
  ld a,b
  or c
  jr z,PDDEL1
  ldir

PDDEL1:
  ld hl,(PDNP)
  ld bc,(PDN)
  or a
  sbc hl,bc
  ld (PDNP),hl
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

; The arena's parts, set by DOCSETLI.

PDTABP:   DW    TEXTBASE
PDCBUF:   DW    PDTAB0
PDADDP:   DW    PDADD0

; The pieces in use, and the added text.

PDNP:     DW    0
PDTOP:    DW    0
PDOPEN:   DB    0

; The kept span: logical start, length
; and address. Length 0 keeps none.

PDLS:     DW    0
PDLN:     DW    0
PDLP:     DW    0

; The last piece found: index and start.

PDCI:     DW    0
PDCS:     DW    0

; Scratch for a search, a split and a
; page.

PDP:      DW    0
PDOFF:    DW    0
PDFI:     DW    0
PDFS:     DW    0
PDFE:     DW    0
PDFO:     DW    0
PDT:      DW    0
PDA:      DW    0
PDB:      DW    0
PDK:      DW    0
PDN:      DW    0
PDPG:     DB    0
PDNEXT:   DB    0

; Each slot's page, high byte FFh for
; none.

PDTAG:    DS    8

; The original file, open for reading.

PDFCB:    DS    36
