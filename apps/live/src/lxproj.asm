; The open project: the value table and
; the checkpoints in memory, and the
; edits, reconciliation and save on the
; files. The target is held at its
; origin, PjOrg: 0100h for a COM, 4000h
; for a MON-3 program, a BIN.

; LIVEX keeps one image and appends
; every row in order. Four bytes per
; row give a full 16-bit file offset.

SYMMAX    EQU   2048
LINEMAXN  EQU   16384
CKMAX     EQU   1   ; Seek row zero.
CKSZ      EQU   6   ; Line, offset,
                    ; first reference.
NONE      EQU   $FFFF

; Value table states.

ST_DEF    EQU   1
ST_LABEL  EQU   2
ST_NEG    EQU   4

ED_FIND   EQU   3   ; Ctrl+F's.

; Edit errors, after asLine's 1 to 3.

E_FULL    EQU   5   ; No symbol slot.
E_ROOM    EQU   6   ; No room.

; The state of symbol HL to A. Keeps BC,
; DE, HL.

stGet:
  push hl
  call stAt
  ld a,(hl)
  pop hl
  ret

; Symbol HL's state to A. Keeps BC, DE,
; HL.

stPut:
  push hl
  call stAt
  ld (hl),a
  pop hl
  ret

; HL to the byte holding symbol HL's
; state. Keeps DE.

stAt:
  push de
  ld de,States
  add hl,de
  pop de
  ret

; DE symbol HL's value, HL at its high
; byte. Keeps BC.

vtGet:
  call vtAt
  ld e,(hl)
  inc hl
  ld d,(hl)
  ret

; HL to symbol HL's value. Keeps BC, DE.

vtAt:
  add hl,hl
  push de
  ld de,Vals
  add hl,de
  pop de
  ret

; Symbol HL is a label at DE. Keeps all.

setLbl:
  push hl
  push af
  ld a,ST_DEF+ST_LABEL
  call stPut
  call vtAt
  ld (hl),e
  inc hl
  ld (hl),d
  pop af
  pop hl
  ret

; HL to line HL's record in the cache.
; Keeps BC, DE.

lnAt:
  add hl,hl
  add hl,hl
  ld a,FLIN
  jp tbAt

; Line HL's record to LnLen, LnFlags and
; LnSym. Keeps HL.

lnGet:
  push hl
  call lnAt
  ld de,LnLen
  ld bc,4
  ldir
  pop hl
  ret

; The symbol after HL: carry while one
; is left. DE PjCap.

symNext:
  inc hl
  ld de,(PjCap)
  or a
  sbc hl,de
  add hl,de
  ret

; HL to symbol HL's kind, in its slot.
; Keeps BC.

symKd:
  call symAt
  ld de,8
  add hl,de
  ret

; HL to symbol HL's slot. Keeps BC, DE.

symAt:
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl
  ld a,FSYM
  jp tbAt

; HL to reference HL's record. Keeps BC,
; DE.

refAt:
  add hl,hl
  add hl,hl
  add hl,hl
  ld a,FREF
  jp tbAt

; HL to checkpoint HL. Keeps BC, DE.

ckAt:
  push de
  ld d,h
  ld e,l
  add hl,hl
  add hl,de
  add hl,hl
  ld de,Cks
  add hl,de
  pop de
  ret

; Where line HL starts: LcOff in the
; target and LcRef, its first reference.

locate:
  ld (LcLine),hl
  ld hl,0        ; The last checkpoint
  ld (LcLo),hl   ; at or before it.
  ld hl,(CkN)
  dec hl
  ld (LcHi),hl

.search:
  ld hl,(LcLo)
  ld de,(LcHi)
  or a
  sbc hl,de
  jr nc,.found
  ld hl,(LcLo)
  add hl,de
  inc hl
  srl h
  rr l
  push hl
  call ckAt
  ld e,(hl)
  inc hl
  ld d,(hl)
  ld hl,(LcLine)
  or a
  sbc hl,de
  pop hl
  jr c,.lower
  ld (LcLo),hl
  jr .search

.lower:
  dec hl
  ld (LcHi),hl
  jr .search

.found:
  ld hl,(LcLo)
  call ckAt
  ld de,LcCur
  ld bc,CKSZ
  ldir

.walk:
  ld hl,(LcCur)
  ld de,(LcLine)
  or a
  sbc hl,de
  ret nc
  add hl,de      ; LcCur again.
  call lnGet
  ld hl,LcCur    ; LcCur, LcOff, LcRef.
  call lnStep
  jr .walk

; Step the line, offset and reference
; words at HL past the line read: by
; one, LnLen and LnFlags' count. Keeps
; BC, DE.

lnStep:
  inc (hl)
  jr nz,.off
  inc hl
  inc (hl)
  dec hl

.off:
  inc hl
  inc hl
  ld a,(LnLen)
  add a,(hl)
  ld (hl),a
  inc hl
  jr nc,.ref
  inc (hl)

.ref:
  inc hl

lnRefs:          ; HL to reference
                 ; count.
  ld a,(LnFlags)
  and 15
  add a,(hl)
  ld (hl),a
  ret nc
  inc hl
  inc (hl)
  ret

; Line HL's offset and first reference
; to the two words at DE.

lcTo:
  push de
  call locate
  pop de
  ld hl,LcOff
  ld bc,4
  ldir
  ret

; From the files after pjLoad: the value
; table and the checkpoints.

pjInit:
  ld hl,States
  ld bc,STSIZE

.clear:
  ld (hl),0
  inc hl
  dec bc
  ld a,b
  or c
  jr nz,.clear
  ld a,1         ; Values too.

; The checkpoints, and with A 1 the
; value table, walking every line.

ckWalk:
  ld (CkVals),a
  ld hl,0
  ld (Cks),hl
  ld (Cks+2),hl
  ld (Cks+4),hl
  ld (WkLine),hl
  ld (WkOff),hl
  ld (WkRef),hl
  inc hl
  ld (CkN),hl

.line:
  ld hl,(WkLine)
  call cpLines
  ret nc
  add hl,de      ; WkLine again.
  call lnGet
  ld a,(CkVals)
  or a
  call nz,.define
  ld hl,WkLine   ; WkLine, WkOff, WkRef.
  call lnStep
  jr .line       ; Sequential listing.
  ex de,hl
  ld hl,WkLine
  ld bc,CKSZ
  ldir
  jr .line

.define:
  call symOf
  ret z
  push hl
  call symAt
  ld bc,8
  add hl,bc
  ld a,(hl)      ; The kind.
  inc hl
  ld c,(hl)      ; Flags.
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  pop hl
  cp 1
  jr z,.label
  cp 2
  ret nz
  push hl
  call vtAt
  ld (hl),e
  inc hl
  ld (hl),d
  pop hl
  ld a,c
  and 1
  add a,a
  add a,a
  or ST_DEF
  jp stPut

.label:
  push hl
  ld hl,(WkOff)
  call orgAdd
  ex de,hl
  pop hl
  jp setLbl

; Intern the name at DE: HL its symbol,
; added if new. E_FULL if no room.

intern:
  ld (InName),de
  ld hl,0
  ld b,8

.hash:
  push bc
  ld b,h
  ld c,l
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,bc      ; Times 33.
  ld a,(de)
  inc de
  add a,l
  ld l,a
  jr nc,.nc
  inc h

.nc:
  pop bc
  djnz .hash
  ld de,(PjCap)  ; At most every slot.
  ld (InTries),de
  jr .mask

.next:           ; The next slot.
  ld hl,(InTries)
  dec hl
  ld (InTries),hl
  ld a,h
  or l
  jr z,.full
  ld hl,(InSlot)
  inc hl

.mask:           ; Wrapped in the table.
  ld de,(PjCap)
  dec de
  ld a,l
  and e
  ld l,a
  ld a,h
  and d
  ld h,a
  ld (InSlot),hl
  call symAt
  ld a,(hl)
  or a
  jr z,.new
  ld de,(InName)
  ld b,8

.same:
  ld a,(de)
  cp (hl)
  jr nz,.next
  inc hl
  inc de
  djnz .same
  ld hl,(InSlot)
  ret

.full:
  ld a,E_FULL
  jp asErr

.new:
  ld a,(VwEd)    ; Ctrl+F only looks.
  cp ED_FIND
  scf
  ret z
  push hl
  ld hl,(PjCap)  ; At most seven
  ld d,h         ; eighths full.
  ld e,l
  srl d
  rr e
  srl d
  rr e
  srl d
  rr e
  or a
  sbc hl,de
  ld de,(PjSyms)
  inc de
  or a
  sbc hl,de
  pop hl
  jr c,.full
  ld (PjSyms),de
  ex de,hl
  ld hl,(InName)
  ld bc,8
  ldir
  xor a
  ld (de),a      ; Named, undefined.
  call cDirty
  ld hl,(InSlot)
  ret

; I and R: the line of text at HL as
; line EdFirst, replacing EdRemove
; lines. Carry and A an error. The
; importer only appends. No deletion,
; compaction or downstream index repairs
; until the final scan.

replace:
  xor a
  ld (RcOk),a
  ld hl,(PjLines)
  ld de,LINEMAXN
  or a
  sbc hl,de
  jr nc,.bad
  ld hl,(PjRefs)
  ld (BgRef),hl
  ld a,(AsRefN)
  ld e,a
  ld d,0
  add hl,de
  ld a,h
  cp 32
  jr nc,.bad
  ld (PjRefs),hl
  ld hl,(PjLen)
  ld (BgOff),hl
  ld a,(AsLen)
  ld e,a
  add hl,de
  ld (PjLen),hl
  ex de,hl
  ld hl,(ImLen)
  or a
  sbc hl,de
  jr c,.bad
  ld hl,(PjLines)
  inc hl
  ld (PjLines),hl
  jp edPut

.bad:
  ld a,E_ROOM
  jp asErr

edPut:

; The image is already in place.
; Save the offset for the binding.

  ld hl,(BgOff)
  push hl
  ld a,(AsLen)
  ld (LnLen),a
  ld a,(AsKind)
  rlca
  rlca
  rlca
  rlca
  ld hl,AsRefN
  or (hl)
  ld (LnFlags),a
  ld hl,(EdDefId)
  ld (LnSym),hl
  ld hl,(EdFirst)
  call lnAt
  ex de,hl
  ld hl,LnLen
  ld bc,4
  ldir
  call cDirty
  pop de         ; BgOff.
  ld a,(AsDefK)
  or a
  jr z,.refs
  ld hl,(EdDefId)
  cp 2
  jr z,.equate
  push hl
  ld hl,(PjOrg)
  add hl,de
  ex de,hl
  pop hl
  call setLbl
  push hl
  call symKd
  ld (hl),1
  call cDirty
  pop hl
  jr .refs

.equate:
  push hl
  ld de,(AsDefV)
  call vtAt
  ld (hl),e
  inc hl
  ld (hl),d
  pop hl
  ld a,(AsDefS)
  add a,a
  add a,a
  or ST_DEF
  call stPut
  call symKd
  ld (hl),2
  inc hl
  ld a,(AsDefS)
  ld (hl),a
  inc hl
  ld de,(AsDefV)
  ld (hl),e
  inc hl
  ld (hl),d
  call cDirty

.refs:
  ld a,(AsRefN)
  or a
  ret z
  ld b,a
  ld hl,AsRefs
  ld de,(BgRef)

.ref:
  push bc
  push de
  push hl
  ex de,hl
  call refAt     ; HL the record.
  ex de,hl       ; DE the record.
  pop hl         ; HL the As reference.
  ldi            ; Offset, field and
  ldi            ; fixed.
  ldi
  xor a
  ld (de),a
  inc de
  ldi            ; The target.
  ldi
  ld (de),a      ; The addend.
  inc de
  ld (de),a
  call cDirty
  ld bc,REFSZ-5
  add hl,bc
  pop de
  inc de
  pop bc
  djnz .ref
  ret

; Reconcile: every reference's field
; from its target's value, or zeros and
; a fault. PjFlt the faults.

recon:
  ld a,(RcOk)    ; Done since the last
  or a           ; edit: PjFlt stands.
  ret nz
  ld hl,0
  ld (PjFlt),hl
  ld (WkLine),hl
  ld (WkOff),hl
  ld (WkRef),hl

.line:
  ld hl,(WkLine)
  call cpLines
  jp nc,.done
  add hl,de      ; WkLine again.
  call lnGet
  ld a,(LnFlags)
  and 15
  ld (RcN),a

.ref:
  ld hl,RcN      ; One reference fewer
  ld a,(hl)      ; to do.
  or a
  jp z,.next
  dec (hl)
  ld hl,(WkRef)
  push hl
  inc hl
  ld (WkRef),hl
  pop hl
  call refAt
  ld (RcAt),hl
  ld e,(hl)      ; The site.
  inc hl
  ld d,0
  push hl
  ld hl,(WkOff)
  add hl,de
  call orgAdd    ; Its address.
  ld (RcSite),hl
  pop hl
  ld b,(hl)      ; The field,
  ld a,b
  dec a
  cp 4
  jp nc,.bad
  dec hl
  ld a,(hl)
  or a
  jr nz,.offset
  ld a,(LnFlags)    ; Only data may
                    ; start
  and $30        ; with a reference.
  jp z,.bad

.offset:
  ld a,(LnLen)   ; A word must fit too.
  sub (hl)
  inc hl
  jp c,.bad
  jp z,.bad
  dec b
  jr nz,.fits
  dec a
  jp z,.bad

.fits:
  inc b
  inc hl
  ld c,(hl)      ; the flags,
  inc hl
  inc hl
  ld e,(hl)      ; and the target.
  inc hl
  ld d,(hl)
  xor a
  ld (RcFlt),a
  bit 0,c        ; A 0: not negative.
  jr nz,.value   ; Fixed: DE.
  ex de,hl
  ld de,(PjCap)
  or a
  sbc hl,de
  jp nc,.bad
  add hl,de
  call stGet
  bit 0,a
  jr z,.undef
  and ST_NEG
  call vtGet

.value:
  ld h,a         ; H not 0: negative.
  ld a,b
  cp 2
  jr nz,.range
  ld a,h         ; Relative: a target
  or a           ; 0 to 65535, then the
  jr nz,.rng     ; distance.
  ld hl,(RcSite)
  inc hl
  ex de,hl
  or a
  sbc hl,de
  ex de,hl
  ld a,d
  rla
  sbc a,a
  ld h,a

.range:
  ld a,b         ; DE and H against
  dec a          ; the field's range.
  jr nz,.small
  or h
  jr z,.put
  bit 7,d
  jr nz,.put
  jr .rng

.small:
  ld a,h
  or a
  jr z,.pos
  ld a,d
  inc a
  jr nz,.rng
  bit 7,e
  jr nz,.put
  jr .rng

.undef:
  ld a,1
  jr .fault

.pos:
  or d
  jr nz,.rng
  ld a,b
  cp 3
  jr z,.put      ; A byte: to 255.
  bit 7,e
  jr z,.put

.rng:
  ld a,2

.fault:
  ld (RcFlt),a
  ld hl,(PjFlt)
  inc hl
  ld (PjFlt),hl
  ld de,0

.put:
  ld hl,(RcSite)

; LIVEX checks the original bytes.
; A sum cannot detect swapped words.
; The caller rejects any PjFlt.

  ld a,(hl)
  cp e
  jr nz,.bad
  dec b          ; Only words have
  jp nz,.ref     ; a second byte.
  inc hl
  ld a,(hl)
  cp d
  jp z,.ref

.bad:
  scf
  ret

.next:
  xor a          ; The references are
  ld (LnFlags),a    ; counted already.
  ld hl,WkLine   ; WkLine and WkOff.
  call lnStep
  jp .line

.done:
  xor a
  ld (PjPend),a
  inc a
  ld (RcOk),a
  ret
