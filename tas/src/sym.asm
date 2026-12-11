; Symbols. A hash index leads to records
; in the heap, which comes down from the
; top of the TPA. A global record has
; enough name storage for its actual
; length. A private record uses a
; fixed-size pool block that is reused
; after the private scope closes.
; An undefined symbol's value
; word heads a chain of
; pending references.

; allocF takes a block from the free
; list whose head is at HL, or from the
; heap if the list is empty. Takes BC
; the block's size for that case.
; Returns HL.

allocF:
  ld e,(hl)      ; DE is the list's
                 ; head.
  inc hl
  ld d,(hl)
  ld a,d         ; Zero head: the list
                 ; is empty.
  or e
  jr z,alloc     ; An empty list falls
                 ; through to the heap.
  ld a,(de)      ; The first block's
                 ; link: its low byte.
  dec hl         ; Its link becomes the
                 ; list's head.
  ld (hl),a      ; HL points back at the
                 ; head's low byte.
  inc de
  ld a,(de)
  inc hl
  ld (hl),a      ; The head word is
                 ; rewritten in two
                 ; steps.
  dec de
  ex de,hl       ; The block is returned
                 ; in HL.
  ret

; alloc takes BC bytes from the heap.
; Returns HL at them. A heap that
; reaches the image goes to the window's
; hook, which keeps HL.

alloc:

; The heap's low end moves down by BC.

  ld hl,(HEAPLO)
  or a
  sbc hl,bc

; The new low end is the block itself.

  ld (HEAPLO),hl
  ld a,(PTR+1)   ; The image's page plus
                 ; one.
  inc a          ; roomQ holds the rest
                 ; back.
  cp h
  jp nc,FULLAL   ; The window's hook
                 ; keeps HL, so alloc
                 ; returns.
  ret

; lookup finds the name in NAMBUF, in
; the private list if PRIVF says so,
; else through the hash index, and makes
; a record if it is new. Returns HL at
; the record and A its flags.

lookup:
  ld c,0         ; No length key: the
                 ; name's end is bit 7.
  ld a,(PRIVF)   ; A private name uses
                 ; its own list.
  or a
  jr nz,lookP
  ld a,(HASHV)   ; The hash picks the
                 ; bucket.
  and HASHMSK    ; HASHMSK leaves a
                 ; bucket's number.
  add a,a
  ld l,a

; A bucket is a word in a
; page-aligned table.

  ld h,HIGH(HASHT)

; Kept in case the record must be made.

  ld (BUCKET),hl

.walk:
  ld a,(hl)      ; HL at a link: the
                 ; record it points to,
                 ; or 0.
  inc hl         ; HL takes the next
                 ; record's address.
  ld h,(hl)
  ld l,a
  or h           ; A zero link ends the
                 ; chain.
  jr z,.new
  call nameEq    ; Z: this record is the
                 ; name.
  jp nz,.walk
  jp recFlag     ; Return the record's
                 ; flags in A.

.new:
  ld a,(NAMLEN)  ; A record is the fixed
                 ; part and the name.
  add a,RNAME
  ld b,0         ; B is 0: BC is the
                 ; record's size.
  push bc        ; The key is kept over
                 ; alloc.
  ld c,a
  call alloc
  pop bc         ; C is the key again.
  ex de,hl       ; The new record goes
                 ; at the bucket's head.

; Its next is the old head.

  ld hl,(BUCKET)
  ld a,(hl)
  ld (de),a
  ld (hl),e
  inc hl
  ld a,(hl)      ; The bucket's high
                 ; byte comes through A.
  ld (hl),d      ; The bucket's high
                 ; byte.
  inc de
  ld (de),a
  dec de
  ex de,hl       ; HL is the new record
                 ; again.
  jr recFill

; lookP does lookup's work for a private
; name: a list walked in full, since a
; scope holds few names. A private name
; before any global label is an error.

lookP:
  ld a,(SCOPE)
  or a
  jp z,erScop    ; No global label yet:
                 ; refused.
  ld hl,(PRIVH)  ; HL walks the scope's
                 ; private list.

.walk:
  ld a,h
  or l           ; A zero link ends the
                 ; list.
  jr z,.new
  call nameEq    ; Compares the whole
                 ; name.
  jr z,recFlag
  ld a,(hl)
  inc hl         ; On to the next
                 ; private record.
  ld h,(hl)
  ld l,a
  jr .walk

.new:
  push bc        ; A new block, from the
                 ; pool if one is free.
  ld hl,VFREE
  ld bc,PRIVSZ   ; Blocks have room for
                 ; the longest name.
  call allocF
  pop bc         ; C is the key again.
  ld de,(PRIVH)
  ld (hl),e      ; This block's next is
                 ; the old head.
  inc hl
  ld (hl),d
  dec hl
  ld a,d         ; Was the list empty?
  or e           ; The first in a scope
                 ; stays the tail.
  jr nz,.link
  ld (PRIVT),hl

.link:
  ld (PRIVH),hl  ; This block is the new
                 ; head.

; The record stays undefined until
; define stores its value.

  ld de,(PUNDEF)
  inc de
  ld (PUNDEF),de
  ld a,c         ; Its flags mark it
                 ; private until then.
  or FLPRIV
  ld c,a

; recFill fills a new record at HL with
; key C: an empty pending chain and the
; name from NAMBUF. Goes on to return
; its flags.

recFill:
  push hl
  inc hl
  inc hl         ; HL at the value word.
  xor a          ; The value word starts
                 ; at zero: no pending.
  ld (hl),a
  inc hl
  ld (hl),a
  inc hl
  ld (hl),c      ; Bit 7 clear:
                 ; undefined.
  pop hl
  push hl
  call recNum    ; Its number and case.
  ld de,RNAME
  add hl,de
  ex de,hl
  ld hl,NAMBUF   ; The name is stored as
                 ; it stands in NAMBUF.
  ld a,(NAMLEN)
  ld c,a
  ld b,0
  ldir
  ex de,hl       ; HL one past the name.
  dec hl
  set 7,(hl)     ; The last character
                 ; carries the end bit.
  pop hl         ; The record, back in
                 ; HL.

; recFlag returns A, the flags of the
; record at HL. Keeps HL.

recFlag:
  push hl        ; HL must come back
                 ; unchanged.
  ld de,RFLAG
  add hl,de      ; The flags sit at a
                 ; fixed offset.
  ld a,(hl)
  pop hl         ; HL is unchanged for
                 ; the caller.
  ret

; nameLen returns the length of the name
; in the record at HL. B receives the
; count. Changes A, DE and flags.

nameLen:
  push hl
  ld de,RNAME
  add hl,de      ; HL at the first
                 ; character.
  ld b,0

.count:
  inc b
  ld a,(hl)
  inc hl
  add a,a        ; Bit 7, the end bit,
                 ; goes to carry.
  jr nc,.count
  pop hl
  ret

; nameEq compares the record at HL with
; NAMBUF: Z if the same. Each character
; is compared, and the record's name
; must end where NAMBUF's does.
; Keeps HL.

nameEq:
  push hl
  ld de,RNAME
  add hl,de      ; HL at the name in the
  ex de,hl       ; record, DE there.
  ld hl,NAMBUF
  ld a,(NAMLEN)
  ld b,a

.loop:
  ld a,(de)
  and $7F        ; Without its end bit.
  cp (hl)        ; NAMBUF's character.
  jr nz,.out     ; Different: no match.
  ld a,(de)
  add a,a        ; The end bit to carry.
  jr c,.end      ; The name ends here.
  inc hl
  inc de
  djnz .loop
  or 1           ; NZ: the record's name
  jr .out        ; is longer.

.end:
  dec b          ; Z: NAMBUF ends too.

.out:
  pop hl         ; Z or NZ survives the
  ret

; define gives the record at HL the
; value DE, top byte C, and patches
; every field waiting on it. B is the
; kind, with bit 7 set for a label.
; Defining a name twice is an error. A
; private definition decrements
; PUNDEF, the undefined-private count.

define:
  ld (DEFV),de   ; patch reads these for
                 ; every pending entry.
  ld a,c
  ld (DEFX),a
  ld a,b
  and 3          ; Bit 7 of B is not the
                 ; kind: it marks a
                 ; label.
  ld (DEFK),a
  ld de,RFLAG    ; HL moves to the
                 ; flags.
  add hl,de
  ld a,(hl)      ; The flags are one
                 ; byte past the value
                 ; word.
  bit 7,a
  jp nz,erDup    ; A symbol has one
                 ; definition.
  bit 3,a        ; Bit 3 of a new record
                 ; marks a private.
  jr z,.global

; PUNDEF counts a scope's
; undefined privates.

  ld de,(PUNDEF)
  dec de
  ld (PUNDEF),de

.global:

; From here bit 3 will mean a label.

  and ~FLPRIV&255
  or FLDEF       ; Defined, from now on.
  inc c          ; A nonzero top byte
                 ; means a negative
                 ; value.
  dec c          ; C is 0 or FFh, the
                 ; value's top byte.
  jr z,.pos
  or FLNEG

.pos:
  bit 7,b        ; doLabel sets this; an
                 ; equate does not.
  jr z,.equ
  or FLPRIV

.equ:
  ld e,a
  ld a,(DEFK)    ; The kind goes in bits
                 ; 4-5.
  rlca
  rlca           ; Four rotates put the
                 ; kind in bits 4-5.
  rlca
  rlca
  or e           ; The new flags are
                 ; written once.
  ld (hl),a
  dec hl         ; The value word holds
                 ; the pending chain.
  ld b,(hl)      ; B takes the chain as
                 ; the value goes in.
  ld a,(DEFV+1)
  ld (hl),a
  dec hl
  ld c,(hl)      ; The value word holds
                 ; the chain's low byte.
  ld a,(DEFV)
  ld (hl),a

.chain:
  ld a,b         ; BC walks the chain of
                 ; pending references.
  or c
  ret z          ; End of the chain: all
                 ; fields are patched.
  push bc
  pop ix         ; IX addresses the
                 ; pending entry.
  call patchH    ; The window's hook
                 ; finds the field
                 ; first.
  ld c,(ix+PNEXT)

; The next entry, before this one
; is reused.

  ld b,(ix+PNEXT+1)
  ld hl,PFREE    ; The block goes back
                 ; on its free list.
  bit 7,(ix+PKIND)
  jr z,.free
  ld hl,PFREES   ; A short one's own.

.free:
  ld e,(hl)
  inc hl
  ld d,(hl)      ; The list's head.
  ld (ix+PNEXT),e
  ld (ix+PNEXT+1),d
  push ix
  pop de
  ld (hl),d      ; It heads the list.
  dec hl
  ld (hl),e
  jr .chain

; patch fills the field of the pending
; reference at IX from the symbol's
; value plus the addend, with each field
; kind's own range check. A failure is
; reported at the reference, not at
; the definition.

patch:

; Sign-extend the addend into DE.
; D supplies the sign byte for the
; upper two bytes of the 24-bit sum.

  ld a,(ix+PADD)
  ld e,a         ; E is the addend's low
                 ; byte.
  rlca
  sbc a,a
  ld d,a         ; D is its sign, for
                 ; both upper bytes.
  ld hl,(DEFV)   ; Add it to the
                 ; symbol's value: C:HL.
  ld a,l
  add a,e
  ld l,a         ; Low byte of the sum.
  ld a,h
  adc a,d        ; Middle byte, with
                 ; carry.
  ld h,a
  ld a,(DEFX)
  adc a,d        ; Top byte, with carry.
  ld c,a
  or a           ; The sum must stay in
                 ; the word's range.
  jr z,.ok       ; A top byte of 0 is in
                 ; range.
  inc a          ; Only FFh is a legal
                 ; top byte otherwise.
  jr nz,.range
  bit 7,h        ; Then bit 15 must be
                 ; set.
  jr z,.range

.ok:

; The field's memory place.

  ld e,(ix+PADDR)
  ld d,(ix+PADDR+1)

; The field's kind, tested by DEC A.

  ld a,(ix+PKIND)
  and $7F        ; Less the short mark.
  dec a          ; After four, A is 1 to
                 ; 3 for kinds 5 to 7.
  jr z,.byte     ; Kind 1: a
                 ; range-checked byte.
  dec a
  jr z,.word     ; Kind 2: a word.
  dec a
  jr z,.rel      ; Kind 3: relative.
  dec a
  jr z,.disp     ; Kind 4: an index
                 ; displacement.
  cp 3           ; Kind 7 is HIGH.
  jr z,.high
  ld a,l         ; Kinds 5 and 6 take
                 ; the low byte.

.put:
  ld (de),a      ; The field gets its
                 ; one byte.

.mark:
  ld a,(DEFK)    ; Now a driver may need
                 ; a mark for this
                 ; field.
  ld b,a         ; The value's kind and
                 ; the field's kind.
  ld a,(ix+PKIND)
  and $7F        ; Less the short mark.
  jp markF       ; markF does nothing
                 ; unless in a driver.

.byte:
  ld a,h         ; Kind 1 must fit a
                 ; byte exactly.
  or c
  jr nz,.range   ; Above 255 or
                 ; negative: refused.
  ld a,l
  jr .put

.word:
  ld a,l
  ld (de),a      ; Words are
                 ; little-endian in the
                 ; image.
  inc de
  ld a,h
  ld (de),a
  dec de         ; DE back at the field
                 ; for the mark.
  jr .mark

.high:
  ld a,h         ; Bits 8 to 15.
  jr .put

.disp:
  ld a,l         ; Kind 4 is a signed
                 ; byte, all 24 bits of
                 ; it.
  rlca
  sbc a,a
  cp h
  jr nz,.range   ; The middle byte must
                 ; be the sign.
  cp c
  jr nz,.range   ; The top byte too.
  ld a,l
  jr .put

.rel:
  push de        ; Kind 3 counts from
                 ; the byte after the
                 ; field.
  push hl        ; The field and value
                 ; wait.
  ld hl,(DELTA)  ; The field's memory
                 ; less DELTA is its
                 ; address.
  ex de,hl
  or a           ; HL holds the field's
                 ; address.
  sbc hl,de
  inc hl         ; One past the field.
  ex de,hl
  pop hl
  or a
  sbc hl,de      ; Distance from the end
                 ; of the field.
  pop de
  ld a,l         ; The distance must be
                 ; a signed byte.
  rlca
  sbc a,a
  cp h
  ld a,l         ; Keeps Z of the
                 ; compare.
  jr z,.put
  call atPlace   ; Out of range: report
                 ; at the reference.
  jp erFar

.range:
  call atPlace   ; Out of range: report
                 ; at the reference.
  jp erRng

; atPlace points the error report at the
; pending reference IX: its file, line
; and column. LINEP goes to 0 so that
; ERRP is the column by itself.

atPlace:
  bit 7,(ix+PKIND)
  ret nz         ; A short entry: the
                 ; definition's place.
  ld l,(ix+PFILE)
  ld h,(ix+PFILE+1)

; Errors will name this file.

  ld (CURNAME),hl
  ld l,(ix+PLINE)
  ld h,(ix+PLINE+1)

; And this line.

  ld (LINENO),hl
  ld l,(ix+PCOL)
  ld h,0
  dec hl         ; And this column:
                 ; error counts from
                 ; one.
  ld (ERRP),hl
  ld hl,0
  ld (LINEP),hl  ; LINEP of 0 means ERRP
                 ; is the column alone.
  ret

; pendV queues a field on a symbol.
; Takes A the field's kind, DE the
; field, HL the symbol, C the addend, B
; the column. The current file and line
; are stored too, so that an error at
; the patch can name this reference.

pendV:
  push hl
  push bc
  push de
  push af
  cp FK_WORD     ; A word, and the chain
  jr nz,.full    ; started: no place.
  inc hl
  inc hl
  ld a,(hl)      ; The chain's head.
  inc hl
  or (hl)
  jr z,.full     ; The first keeps its
                 ; place for errors.
  ld hl,PFREES   ; A short block, from
  ld bc,PSHORT   ; its own free list.
  ld a,PKSHORT   ; Marked short.
  jr .make

.full:
  ld hl,PFREE    ; All the parts wait on
                 ; the stack for the
                 ; block.
  ld bc,PENDSZ
  xor a          ; No mark.

.make:
  push af        ; The mark.
  call allocF    ; A block from the free
                 ; list, or the heap.
  push hl
  pop iy         ; IY addresses the new
                 ; entry.
  pop bc         ; B is the mark.
  pop af         ; A is the field's kind.
  or b           ; With the mark.
  ld (iy+PKIND),a   ; The patch operation.
  pop de
  ld (iy+PADDR),e   ; The field.
  ld (iy+PADDR+1),d
  pop bc
  ld (iy+PADD),c    ; The addend.
  rlca           ; The mark, in carry.
  jr c,.link     ; Short: no more.
  ld (iy+PCOL),b    ; The column.

; Pending entries carry the
; file's record.

  ld de,(CURNAME)
  ld (iy+PFILE),e

; Its name, for errors at the patch.

  ld (iy+PFILE+1),d
  ld de,(LINENO)
  ld (iy+PLINE),e

; The line, for errors at the patch.

  ld (iy+PLINE+1),d

.link:
  pop hl         ; The symbol: its value
                 ; word heads the chain.
  inc hl
  inc hl
  ld e,(hl)      ; The old chain head.
  ld (iy+PNEXT),e
  inc hl
  ld d,(hl)

; The old head follows this entry.

  ld (iy+PNEXT+1),d
  push iy        ; The new entry becomes
                 ; the head.
  pop de
  ld (hl),d
  dec hl
  ld (hl),e      ; The chain's head word
                 ; now names this entry.
  ret

; closeSc closes the private scope at a
; global label. A private still
; undefined is an error here. All the
; scope's blocks go to the
; free pool.

closeSc:
  ld hl,(PUNDEF)
  ld a,h
  or l           ; Any undefined in this
                 ; scope?
  jp nz,erPriv
  call tsScope   ; Its privates go to
                 ; the spool.
  ld hl,(PRIVH)
  ld a,h         ; An empty scope has
                 ; nothing to free.
  or l
  ret z
  ld de,(VFREE)  ; The whole list joins
                 ; the free list.
  ld hl,(PRIVT)  ; The scope's first
                 ; block is the list's
                 ; tail.
  ld (hl),e
  inc hl         ; The tail's next is
                 ; the old free list.
  ld (hl),d
  ld hl,(PRIVH)
  ld (VFREE),hl  ; The scope's head
                 ; heads the free list.
  ld hl,0
  ld (PRIVH),hl  ; The scope is empty
                 ; now.
  ret

; finish runs at the root file's end.
; Anything still undefined is an error
; at its first reference, the earliest
; symbol first;
; otherwise the output is written.

finish:
  ld hl,(PUNDEF)
  ld a,h
  or l           ; Any private undefined
                 ; at the end?
  jr z,.global
  ld hl,(PRIVH)

.pw:
  call recFlag   ; PUNDEF says there is
                 ; one: find it.
  bit 7,a
  jr z,erUndef   ; Report this one at
                 ; its first reference.
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a         ; On along the list.
  jr .pw

.global:
  ld hl,0        ; No undefined record
                 ; found yet.

; BUCKET now holds the
; highest undefined.

  ld (BUCKET),hl
  ld hl,HASHT

; One count per bucket.

  ld b,HASHMSK+1

.bucket:
  push bc
  push hl        ; The bucket's address
                 ; is kept for the next.

.walk:
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  or h           ; A zero link ends this
                 ; bucket.
  jr z,.nextb    ; End of this bucket's
                 ; chain.
  call recFlag
  bit 7,a
  jr nz,.walk    ; Skip defined records.
  ex de,hl       ; Is this one above the
                 ; best so far?
  ld hl,(BUCKET)
  or a
  sbc hl,de
  ex de,hl       ; The record back in
                 ; HL.
  jr nc,.walk    ; Not above the best:
                 ; next.

; Above: this is now the best.

  ld (BUCKET),hl
  jr .walk

.nextb:
  pop hl
  inc hl         ; Next bucket, a word
                 ; further.
  inc hl
  pop bc
  djnz .bucket   ; On through every
                 ; bucket.
  ld hl,(BUCKET)
  ld a,h
  or l
  jp z,seal      ; No undefined symbol:
                 ; the output is next.

; erUndef reports the undefined symbol
; at HL, at its first reference: chains
; grow at the head, so that is the
; chain's last entry.

erUndef:
  ld (UNDEFR),hl
  inc hl
  inc hl
  ld e,(hl)      ; The chain's head from
                 ; the value word.
  inc hl
  ld d,(hl)

.tail:
  push de        ; IX walks the chain.
  pop ix
  ld e,(ix+PNEXT)
  ld d,(ix+PNEXT+1)
  ld a,d
  or e           ; A zero link is the
                 ; first reference.
  jr nz,.tail    ; Until an entry with
                 ; no next.
  call atPlace   ; Point errors at that
                 ; first reference.
  jp erUnd
