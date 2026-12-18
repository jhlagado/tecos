; The document, over a piece table. The
; original file stays on the card, read
; through a four-page cache; added text
; is kept in RAM. A piece is the kind,
; 0 for the file or 1 for added text,
; then its start and length. Saving
; writes the whole document, and the new
; file becomes the one piece.

; Offsets are logical and 16-bit, so a
; document holds at most 65,535 bytes.

; PDMAX, PDPAGE and PDSLOTS are in
; ted.asm, ahead of memory.asm. The
; added text starts at PDADD0.

PDTAB0    EQU   TEXTBASE+PDMAX*5
PDADD0    EQU   PDTAB0+PDSLOTS*PDPAGE

; Set the arena from TEXTBASE to HL: the
; piece table, the page slots, then the
; added text in the rest.
;@ROUTINE in HL out A clobbers carry,zero,sign,parity,halfCarry,DE,HL
; EditorDocumentSetLimit

docSetLi:
  ld (TexLim),hl
  ld de,PDADD0
  or a
  sbc hl,de
  ld (TexCap),hl
  ret

;@ROUTINE out A,HL,carry,zero clobbers sign,parity,halfCarry
; EditorDocumentReset

docRes:
  ld hl,0
  ld (Length),hl
  ld (PdNp),hl
  ld (PdTop),hl
  ld a,2
  ld (DocPenCh),a
  xor a
  ld (DocChaFl),a
  ld (PdOpen),a

; Nothing cached: no span, no piece
; cursor, no page.

pdForge:
  call pdReset
  ld hl,$FFFF
  ld (PdTag),hl
  ld (PdTag+2),hl
  ld (PdTag+4),hl
  ld (PdTag+6),hl
  ret

; Edits invalidate the saved span and
; piece cursor. The file pages survive.

pdReset:
  ld hl,0
  ld (PdLn),hl
  ld (PdCi),hl
  ld (PdCs),hl
  xor a
  ret

; Close the completed temporary file
; at HL and open it again for reading.
; Carry returns the save failure code.

pdSeal:
  push hl
  ex de,hl
  ld c,16
  call callBdos
  pop hl
  inc a
  jr nz,.closed
  ld a,STASAVCL
  scf
  ret

.closed:
  call pdPrep
  ret nc
  ld a,STASAVOP
  ret

; Open the file named at HL for random
; reads. Dma holds the new FCB until
; pdBind installs it. An empty document
; needs no backing file. On failure,
; return carry and ERRSTO with the live
; pieces and their FCB still intact.

pdPrep:
  ld de,(Length)
  ld a,d
  or e
  ret z
  ld de,Dma
  call buildFcb
  ld de,Dma
  ld c,15
  call callBdos
  inc a
  jr z,.bad
  or a
  ret

.bad:
  ld a,ERRSTO
  scf
  ret

; Use the file opened by pdPrep as the
; document's one piece. Save renames
; that file after opening it, so take
; the installed name from Fcb and the
; open extent from Dma.

pdBind:
  call pdForge
  ld hl,0
  ld (PdNp),hl
  ld (PdTop),hl
  xor a
  ld (PdOpen),a
  ld hl,(Length)
  ld a,h
  or l
  ret z
  ld hl,Fcb
  ld de,PdFcb
  ld bc,12
  ldir
  ld hl,Dma+12
  ld bc,24
  ldir
  ld a,1
  ld (PdOpen),a
  ld (PdNp),a
  ld hl,(PdTabp)
  xor a
  ld (hl),a      ; From the file,
  inc hl
  ld (hl),a      ; at offset 0,
  inc hl
  ld (hl),a
  inc hl
  ld de,(Length)
  ld (hl),e      ; the whole length.
  inc hl
  ld (hl),d
  ret

; docReaBy reads the byte at logical HL.
; On success, A holds the byte and HL
; its address in RAM. EOF or a range
; error sets carry. BC survives.
;@ROUTINE in HL out A,HL,carry,zero clobbers sign,parity,halfCarry,DE
; EditorDocumentReadByte

; RST 4's slot holds LD DE,(Length)
; and OR A, then jumps here.

docReaBy:
  sbc hl,de
  jr nc,.reab1
  add hl,de

; Within the kept span, the byte is at
; once: no call, no search.

  ld de,(PdLs)
  or a
  sbc hl,de      ; Into the span.
  jr c,.reab2
  ex de,hl
  ld hl,(PdLn)
  scf
  sbc hl,de      ; Past its end?
  jr c,.reab3
  ld hl,(PdLp)
  add hl,de
  ld a,(hl)
  or a
  ret

; Before the span: HL back to the
; offset.

.reab2:
  add hl,de
  jr .reab4

; After it.

.reab3:
  ld hl,(PdLs)
  add hl,de

.reab4:
  push bc
  call pdSlow
  pop bc
  jr c,.reab1
  ld a,(hl)
  or a
  ret

; EditorDocumentReadByteEnd

.reab1:
  scf
  ret

; Forward span at logical HL: its first
; byte's address in HL and a nonzero
; count in BC. EOF or range gives BC=0
; and carry. A span ends at a piece's
; or a page's end.
;@ROUTINE in HL out A,HL,BC,carry,zero clobbers sign,parity,halfCarry,DE
; EditorDocumentReadSpan

docReaSp:
  ld de,(Length)
  push hl
  or a
  sbc hl,de
  pop hl
  jr nc,.reas3
  call pdSpan
  jr c,.reas3
  xor a
  ret

; EditorDocumentReadSpanEnd

.reas3:
  ld bc,0
  scf
  ret

; The span at logical HL, below Length:
; HL its address, BC its count. The
; last span found is kept, so reading
; on through it costs no search. Carry
; for a read that failed.

pdSpan:
  push hl
  ld de,(PdLs)
  or a
  sbc hl,de      ; Into the kept span.
  jr c,.smiss
  ld b,h
  ld c,l
  ld hl,(PdLn)
  or a
  sbc hl,bc      ; Bytes left in it.
  jr c,.smiss
  jr z,.smiss
  push hl
  ld hl,(PdLp)
  add hl,bc
  pop bc
  pop de
  or a
  ret

.smiss:
  pop hl

; Find the piece, then its bytes. IX is
; the caller's again after.

pdSlow:
  push ix
  call pdSlo1
  pop ix
  ret

pdSlo1:
  ld (PdP),hl
  call pdFind
  ld hl,(PdP)
  ld de,(PdFs)
  or a
  sbc hl,de
  ld (PdOff),hl  ; The offset in the
                 ; piece.
  ld ix,(PdFe)
  ld a,(ix+0)
  or a
  jr z,.sfile

; Added text: the whole piece is one
; span in RAM.

  ld l,(ix+1)
  ld h,(ix+2)
  ld de,(PdAddp)
  add hl,de
  ld (PdLp),hl
  ld hl,(PdFs)
  ld (PdLs),hl
  ld l,(ix+3)
  ld h,(ix+4)
  ld (PdLn),hl
  jr .skeep

; From the file: the part of the piece
; within one page.

.sfile:
  ld l,(ix+1)
  ld h,(ix+2)
  ld de,(PdOff)
  add hl,de      ; The byte's place in
  ld (PdFo),hl   ; the file.
  ld a,h
  srl a          ; Its page: offset/512.
  call pdLoad
  ret c
  ld (PdLp),hl   ; The page's address.
  ld a,(PdFo+1)
  and 1
  ld d,a
  ld a,(PdFo)
  ld e,a         ; Offset in the page.
  add hl,de
  ld (PdLp),hl   ; The byte's address.
  ld (PdT),de
  ld hl,PDPAGE
  or a
  sbc hl,de      ; Left in the page.
  push hl
  ld l,(ix+3)
  ld h,(ix+4)
  ld de,(PdOff)
  or a
  sbc hl,de      ; Left in the piece.
  pop de
  push hl
  or a
  sbc hl,de
  pop hl
  jr c,.sfil1
  ex de,hl       ; The page ends first.

.sfil1:
  ld (PdLn),hl
  ld hl,(PdP)
  ld (PdLs),hl

.skeep:
  ld hl,(PdLs)
  ld de,(PdP)
  ex de,hl
  or a
  sbc hl,de
  ld b,h
  ld c,l         ; P less the span's
  ld hl,(PdLn)   ; start.
  or a
  sbc hl,bc
  push hl
  ld hl,(PdLp)
  add hl,bc
  pop bc
  or a
  ret

; Page A of the file into a slot: HL its
; address, carry for a failed read. Four
; records fill one slot. A miss takes
; the next slot in round-robin order.

pdLoad:
  ld (PdPg),a
  ld hl,PdTag
  ld b,0

.load1:
  ld a,(PdPg)
  cp (hl)
  jr nz,.load2
  inc hl
  ld a,(hl)
  dec hl
  or a
  jp z,.loadh    ; Already there.

.load2:
  inc hl
  inc hl
  inc b
  ld a,b
  cp PDSLOTS
  jr nz,.load1
  ld a,(PdNext)
  ld b,a
  inc a
  and PDSLOTS-1
  ld (PdNext),a
  ld a,b
  add a,a
  ld e,a
  ld d,0
  ld hl,PdTag
  add hl,de
  ld (hl),$FF    ; Unknown while read.
  inc hl
  ld (hl),$FF
  push hl
  push bc
  call pdSlot
  ld (PdT),hl
  ld a,(PdPg)
  ld l,a
  ld h,0
  add hl,hl
  add hl,hl      ; Its first record.
  ld (PdFcb+33),hl
  xor a
  ld (PdFcb+35),a
  ld b,4

.read:
  push bc
  ld de,(PdT)
  ld c,26
  call callBdos
  ld de,PdFcb
  ld c,33
  call callBdos
  pop bc
  cp 2
  jr nc,.rbad    ; 1 is past the file's
                 ; end: a page's tail.
  ld hl,(PdT)
  ld de,128
  add hl,de
  ld (PdT),hl
  ld hl,(PdFcb+33)
  inc hl
  ld (PdFcb+33),hl
  djnz .read
  ld de,Dma      ; TED's own Dma again.
  ld c,26
  call callBdos
  pop bc
  pop hl
  ld a,(PdPg)
  dec hl
  ld (hl),a
  inc hl
  ld (hl),0
  call pdSlot
  or a
  ret

.rbad:
  ld de,Dma
  ld c,26
  call callBdos
  pop bc
  pop hl
  xor a          ; No span kept.
  ld (PdLn),a
  ld (PdLn+1),a
  scf
  ret

.loadh:
  call pdSlot
  or a
  ret

; The address of slot B.

pdSlot:
  ld hl,(PdCbuf)
  ld a,b
  add a,a        ; 512 bytes: B*2 to
  add a,h        ; the high byte.
  ld h,a
  ret

; The piece holding logical (PdP), below
; Length, or PdNp at the end: index in
; PdFi, start in PdFs, entry in PdFe.
; From the last piece found when it lies
; before, else from the first.

pdFind:
  ld hl,(PdP)
  ld de,(PdCs)
  or a
  sbc hl,de
  jr nc,.find1
  ld hl,0
  ld (PdCi),hl
  ld (PdCs),hl

.find1:
  ld hl,(PdCi)
  ld (PdFi),hl
  call pdEnt
  ld (PdFe),hl
  ld hl,(PdCs)
  ld (PdFs),hl

.find2:
  ld hl,(PdFi)
  ld de,(PdNp)
  or a
  sbc hl,de
  jr nc,.fend    ; Past the last piece.
  ld ix,(PdFe)
  ld l,(ix+3)
  ld h,(ix+4)
  ld de,(PdFs)
  add hl,de      ; This piece's end.
  ld de,(PdP)
  or a
  sbc hl,de
  jr z,.fnext
  jr nc,.fhit

.fnext:
  ld l,(ix+3)
  ld h,(ix+4)
  ld de,(PdFs)
  add hl,de
  ld (PdFs),hl
  ld hl,(PdFi)
  inc hl
  ld (PdFi),hl
  ld de,5
  add ix,de
  ld (PdFe),ix
  jr .find2

.fhit:
  ld hl,(PdFi)
  ld (PdCi),hl
  ld hl,(PdFs)
  ld (PdCs),hl

.fend:
  ret

; HL = the entry of piece HL.

pdEnt:
  ld d,h
  ld e,l
  add hl,hl
  add hl,hl
  add hl,de
  ld de,(PdTabp)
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

docReaRa:
  ld (DocRanOf),hl
  ld (DocRanTa),de
  ld (DocRanCo),bc
  add hl,bc
  jp c,docRanEr
  ld de,(Length)
  or a
  sbc hl,de
  jp c,.ranVa
  jp nz,docRanEr

; EditorDocumentRangeValid

.ranVa:
  ld a,b
  or c
  ret z
  ld hl,(DocRanTa)
  call docCheEx
  ret c

; EditorDocumentReadRangeLoop

.rear1:
  ld hl,(DocRanOf)
  call docReaSp
  jp c,docRanEr
  ld de,(DocRanCo)
  push hl
  ld h,b
  ld l,c
  or a
  sbc hl,de
  jr c,.rear2
  ld b,d
  ld c,e

; EditorDocumentReadRangeSpan

.rear2:
  pop hl
  push bc
  ld de,(DocRanTa)
  ldir
  ld (DocRanTa),de
  pop bc
  ld hl,(DocRanOf)
  add hl,bc
  ld (DocRanOf),hl
  ld hl,(DocRanCo)
  or a
  sbc hl,bc
  ld (DocRanCo),hl
  ld a,h
  or l
  jr nz,.rear1
  ret

; HL pointer, BC nonzero count. Reject
; wrapped spans and overlap with the
; arena or any document
; request/result/scratch byte before
; reading/writing.
;@ROUTINE in HL,BC out A,carry,zero clobbers sign,parity,halfCarry,DE,HL
; EditorDocumentCheckExternal

docCheEx:
  push hl
  add hl,bc
  jr c,.extWr
  ld de,Length
  or a
  sbc hl,de
  pop hl
  jr c,.extAr
  jr z,.extAr
  push hl
  ld de,Length+2
  or a
  sbc hl,de
  pop hl
  jp c,docAliEr

; EditorDocumentExternalArena

.extAr:
  push hl
  add hl,bc
  jr c,.extWr
  ld de,TEXTBASE
  or a
  sbc hl,de
  pop hl
  jr c,.extWo
  jr z,.extWo
  push hl
  ld de,(TexLim)
  or a
  sbc hl,de
  pop hl
  jp c,docAliEr

; EditorDocumentExternalWorkspace

.extWo:
  push hl
  add hl,bc
  ld de,DocSta
  or a
  sbc hl,de
  pop hl
  jr c,.extRe
  jr z,.extRe
  ld de,DocWorEn
  or a
  sbc hl,de
  jp c,docAliEr

; EditorDocumentExternalReady

.extRe:
  xor a
  ret

; EditorDocumentExternalWrap

.extWr:
  pop hl
  jp docRanEr

; Byte A from logical HL, below Length,
; in the span there and within DE
; bytes, DE nonzero: carry with HL the
; bytes before it, or no carry with HL
; the bytes searched. A failed read
; gives carry and HL 0, so the caller's
; match at HL meets the same failure
; there, as a match at every position
; would.
;@ROUTINE in A,DE,HL out HL,carry clobbers A,zero,sign,parity,halfCarry,BC,DE

docSeek:
  push af
  push de
  call docReaSp
  pop de
  jr c,.seeFa
  push hl
  ld h,d
  ld l,e
  sbc hl,bc
  pop hl
  jr nc,.seeAl   ; The span is within.
  ld b,d
  ld c,e

.seeAl:
  pop af
  ld d,b
  ld e,c         ; The count searched.
  cpir
  ex de,hl
  jr z,.seeHi
  or a           ; None: BC is 0, HL
  sbc hl,bc      ; the count.
  ret

.seeHi:
  scf            ; Those before it.
  sbc hl,bc
  scf
  ret

.seeFa:
  pop af
  ld hl,0
  scf
  ret

; Exact literal match across spans. C
; nonzero (1..64), DE stable query bytes
; excluding newlines. Z=match, NZ=no
; match including EOF. C is preserved.
;@ROUTINE in HL,DE,C out A,carry,zero clobbers sign,parity,halfCarry,B,DE,HL
; EditorDocumentMatchLiteral

docMatLi:
  push bc
  ld (DocMatOf),hl
  ld (DocMatIn),de
  ld a,c
  ld (DocMatCo),a

; EditorDocumentMatchSpan

.matSp:
  ld hl,(DocMatOf)
  call docReaSp
  jr c,.matNo
  ld de,(DocMatIn)

; EditorDocumentMatchLoop

.matLo:
  ld a,(de)
  cp (hl)
  jr nz,.matNo
  inc hl
  inc de
  ld a,(DocMatCo)
  dec a
  ld (DocMatCo),a
  jr z,.matYe
  push hl
  ld hl,(DocMatOf)
  inc hl
  ld (DocMatOf),hl
  pop hl
  dec bc
  ld a,b
  or c
  jr nz,.matLo
  ld (DocMatIn),de
  jr .matSp

; EditorDocumentMatchYes

.matYe:
  xor a
  pop bc
  ret

; EditorDocumentMatchNo

.matNo:
  ld a,1
  or a
  pop bc
  ret

; Atomic validated splice using four
; request words: the checks, then the
; piece table changes.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL,IX
; EditorDocumentSplice

docSpl:
  xor a
  ld (DocChaFl),a
  ld hl,(DocSta)
  ld de,(Length)
  or a
  sbc hl,de
  jp c,.staVa
  jp nz,docRanEr

; EditorDocumentStartValid

.staVa:
  ld hl,(DocSta)
  ld de,(DocRem)
  add hl,de
  jp c,docRanEr
  ld (DocEnd),hl
  ld de,(Length)
  or a
  sbc hl,de
  jp c,.endVa
  jp nz,docRanEr

; EditorDocumentEndValid

.endVa:
  ld hl,(DocSta)
  call docCheEn
  ret c
  ld hl,(DocEnd)
  call docCheEn
  ret c
  ld hl,(Length)
  ld de,(DocRem)
  or a
  sbc hl,de
  ld de,(DocIns)
  add hl,de
  jp c,docCapEr
  ld (DocNewLe),hl

; Room for the added bytes, and for two
; more pieces at most.

  ld hl,(PdTop)
  ld de,(DocIns)
  add hl,de
  jp c,docCapEr
  ld de,(TexCap)
  ex de,hl
  or a
  sbc hl,de
  jp c,docCapEr
  ld hl,(PdNp)
  ld de,PDMAX-2
  or a
  sbc hl,de
  jp nc,docCapEr
  ld a,1
  ld (DocWorFl),a
  ld bc,(DocIns)
  ld a,b
  or c
  jr z,.inpVa
  ld hl,(DocInp)
  call docCheEx
  ret c
  ld hl,(DocInp)
  ld d,0

; EditorDocumentValidateInput

.valIn:
  ld a,(hl)
  ld e,a
  ld a,d
  or a
  ld a,e
  jr z,.valOr
  cp 10
  jp nz,docTexEr
  ld d,0
  jr .valNe

; EditorDocumentValidateOrdinary

.valOr:
  cp 13
  jr nz,.valNo
  ld d,1
  jr .valNe

; EditorDocumentValidateNotCr

.valNo:
  cp 10
  jr z,.valNe
  cp 9
  jr z,.valn1
  cp 32
  jp c,docTexEr
  cp 127
  jp nc,docTexEr
  jr .valn1

; EditorDocumentValidateNewline

.valNe:
  ld a,3
  ld (DocWorFl),a

; EditorDocumentValidateNext

.valn1:
  inc hl
  dec bc
  ld a,b
  or c
  jr nz,.valIn
  ld a,d
  or a
  jp nz,docTexEr

; EditorDocumentInputValid

.inpVa:
  ld bc,(DocRem)
  ld hl,(DocIns)
  ld a,h
  or l
  or b
  or c
  ret z
  ld a,b
  or c
  jr z,.remSc
  ld (DocRanCo),bc
  ld hl,(DocSta)
  ld (DocRanOf),hl

; EditorDocumentRemovedSpan

.remSp:
  ld hl,(DocRanOf)
  call docReaSp
  jp c,docRanEr
  push hl
  ld hl,(DocRanCo)
  or a
  sbc hl,bc
  jr nc,.rems1
  ld bc,(DocRanCo)

; EditorDocumentRemovedSpanCount

.rems1:
  ld hl,(DocRanOf)
  add hl,bc
  ld (DocRanOf),hl
  ld hl,(DocRanCo)
  or a
  sbc hl,bc
  ld (DocRanCo),hl
  pop hl

; EditorDocumentScanRemoved

.scaRe:
  ld a,(hl)
  cp 10
  jr nz,.scar1
  ld a,3
  ld (DocWorFl),a
  jr .remSc

; EditorDocumentScanRemovedNext

.scar1:
  inc hl
  dec bc
  ld a,b
  or c
  jr nz,.scaRe
  ld hl,(DocRanCo)
  ld a,h
  or l
  jr nz,.remSp

; EditorDocumentRemovedScanned

.remSc:
  call pdEdit

; EditorDocumentPublish

docPub:
  ld hl,(DocNewLe)
  ld (Length),hl
  ld hl,(DocSta)
  ld (DocChaSt),hl
  ld hl,(DocRem)
  ld (DocChaRe),hl
  ld hl,(DocIns)
  ld (DocChaIn),hl
  ld a,(DocWorFl)
  ld (DocChaFl),a
  ld a,(DocPenCh)
  cp 2
  jr nc,.chaCo
  inc a
  ld (DocPenCh),a

; EditorDocumentChangeCountReady

.chaCo:
  xor a
  ret

; docAckCh clears the pending-change
; count after synchronous consumption.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry
; EditorDocumentAcknowledgeChanges

docAckCh:
  xor a
  ld (DocPenCh),a
  ret

; The accepted splice on the pieces: the
; removed range goes, then the inserted
; bytes join the added text and a piece
; names them. Every check has passed.

pdEdit:
  call pdReset
  ld hl,(DocRem)
  ld a,h
  or l
  jr z,.eins
  ld hl,(DocEnd)
  call pdSplit
  ld (PdB),hl    ; First piece after.
  ld hl,(PdNp)
  ld (PdK),hl
  ld hl,(DocSta)
  call pdSplit   ; First piece removed.
  ld (PdA),hl

; A split at the start moves the end's
; piece up by one.

  ld hl,(PdNp)
  ld de,(PdK)
  or a
  sbc hl,de
  ld de,(PdB)
  add hl,de
  ld de,(PdA)
  or a
  sbc hl,de
  ld b,h
  ld c,l         ; Pieces to remove.
  ld hl,(PdA)
  call pdDel
  call pdReset

.eins:
  ld hl,(DocIns)
  ld a,h
  or l
  ret z
  ld hl,(DocSta)
  call pdSplit
  ld (PdA),hl

; The bytes go on the added text.

  ld hl,(PdTop)
  ld de,(PdAddp)
  add hl,de
  ex de,hl
  ld hl,(DocInp)
  ld bc,(DocIns)
  ldir

; A piece of added text that ends where
; these begin grows instead.

  ld hl,(PdA)
  ld a,h
  or l
  jr z,.enew
  dec hl
  call pdEnt
  push hl
  pop ix
  ld a,(ix+0)
  or a
  jr z,.enew
  ld l,(ix+1)
  ld h,(ix+2)
  ld e,(ix+3)
  ld d,(ix+4)
  add hl,de
  ld de,(PdTop)
  or a
  sbc hl,de
  jr nz,.enew
  ld l,(ix+3)
  ld h,(ix+4)
  ld de,(DocIns)
  add hl,de
  ld (ix+3),l
  ld (ix+4),h
  jr .edone

.enew:
  ld hl,(PdA)
  call pdOpens   ; Room at index PdA.
  ld hl,(PdA)
  call pdEnt
  ld (hl),1
  inc hl
  ld de,(PdTop)
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  ld de,(DocIns)
  ld (hl),e
  inc hl
  ld (hl),d

.edone:
  ld hl,(PdTop)
  ld de,(DocIns)
  add hl,de
  ld (PdTop),hl
  jp pdReset

; A piece boundary at logical HL, at
; most Length: HL the index of the piece
; that starts there, splitting one if
; need be.

pdSplit:
  ld (PdP),hl
  ld de,(Length)
  or a
  sbc hl,de
  jr nz,.spl1
  ld hl,(PdNp)   ; The end.
  ret

.spl1:
  call pdFind
  ld hl,(PdP)
  ld de,(PdFs)
  or a
  sbc hl,de
  jr nz,.spl2
  ld hl,(PdFi)   ; A piece starts here.
  ret

.spl2:
  ld (PdOff),hl
  ld hl,(PdFi)
  inc hl
  push hl
  call pdOpens   ; Room after it.
  ld hl,(PdFi)
  call pdEnt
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
  ld hl,(PdOff)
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
  ld de,(PdOff)
  or a
  sbc hl,de
  ex de,hl
  pop hl
  ld (hl),e
  inc hl
  ld (hl),d
  ld hl,(PdOff)
  ld (ix+3),l
  ld (ix+4),h
  call pdReset
  pop hl
  ret

; Room for one piece at index HL: those
; from it on move up one.

pdOpens:
  push hl
  ld hl,(PdNp)
  call pdEnt
  dec hl         ; The last byte in use.
  pop de
  push hl
  ex de,hl
  call pdEnt     ; The first to move.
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
  jr z,.open1
  ld d,h
  ld e,l
  inc de
  inc de
  inc de
  inc de
  inc de
  lddr

.open1:
  ld hl,(PdNp)
  inc hl
  ld (PdNp),hl
  ret

; BC pieces from index HL go: those
; after them move down.

pdDel:
  ld a,b
  or c
  ret z
  ld (PdN),bc
  ld (PdK),hl
  add hl,bc
  push hl        ; The first kept.
  call pdEnt
  push hl        ; Its entry.
  ld hl,(PdK)
  call pdEnt
  ex de,hl       ; The first to go.
  pop hl
  pop bc
  push hl
  ld hl,(PdNp)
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
  jr z,.del1
  ldir

.del1:
  ld hl,(PdNp)
  ld bc,(PdN)
  or a
  sbc hl,bc
  ld (PdNp),hl
  ret

; A legal cursor/range endpoint cannot
; follow the CR half of a CRLF pair.
;@ROUTINE in HL out A,carry,zero clobbers sign,parity,halfCarry,DE,HL
; EditorDocumentCheckEndpoint

docCheEn:
  ld a,h
  or l
  ret z
  dec hl
  rst $20
  cp 13
  jp z,docTexEr
  or a
  ret

; EditorDocumentRangeError

docRanEr:
  ld a,DOCERRRA
  scf
  ret

; EditorDocumentTextError

docTexEr:
  ld a,DOCERRTE
  scf
  ret

; EditorDocumentCapacityError

docCapEr:
  ld a,DOCERRCA
  scf
  ret

; EditorDocumentAliasError

docAliEr:
  ld a,DOCERRAL
  scf
  ret

; Fixed starts of the piece table,
; page slots and added text. docSetLi
; sets the upper limit for added text.

PdTabp:   DW    TEXTBASE
PdCbuf:   DW    PDTAB0
PdAddp:   DW    PDADD0

; The pieces in use, and the added text.

PdNp:     DW    0
PdTop:    DW    0
PdOpen:   DB    0

; The kept span: logical start, length
; and address. Length 0 keeps none.

PdLs:     DW    0
PdLn:     DW    0
PdLp:     DW    0

; The last piece found: index and start.

PdCi:     DW    0
PdCs:     DW    0

; Scratch for a search, a split and a
; page.

PdP:      DW    0
PdOff:    DW    0
PdFi:     DW    0
PdFs:     DW    0
PdFe:     DW    0
PdFo:     DW    0
PdT:      DW    0
PdA:      DW    0
PdB:      DW    0
PdK:      DW    0
PdN:      DW    0
PdPg:     DB    0
PdNext:   DB    0

; Each slot's page, high byte FFh for
; none.

PdTag:    DS    8

; The original file, open for reading.

PdFcb:    DS    36
