; The listing: the program printed by
; the rebuilding rules of format.md in
; listing mode, with its
; source comments.
;
; A line is a statement: its address and
; its text, after its labels and any
; comments of their own. The regions,
; the stream's hints and comments and
; the scope are each followed by a
; cursor that moves up as the listing
; does. The stream's cursor starts at
; the block before the address, so an
; ORG that goes backwards loses the
; hints and comments it passes over.

LISTL EQU 20     ; Lines an L lists.
CTRLZ EQU $1A    ; The end of a text
                 ; file.
NCMT EQU 4       ; Comments held for one
                 ; line.

;@ROUTINE
; L [address] [,n]: n lines from the
; address, or on from the last listing.
;
; List.

cmdL:
  call argPeek   ; An address?

; Else on, when there is

  ld hl,(lsNext)
  or a           ; none,
  jr z,.go       ; or
  cp ','         ; only
  jr z,.go       ; a count.
  call getAddr   ; The address.
  jp c,cmdBad    ; Unreadable.

; How many lines?

.go:
  push hl        ; Keep the address.
  call getAddr   ; A count?
  ld b,l         ; Up to 255,
  pop hl         ; the address.
  jr c,.dflt     ; None given.
  inc b          ; Zero
  dec b          ; is
  jr nz,listN    ; the default.

; Twenty.

.dflt:
  ld b,LISTL     ; The count.

;@ROUTINE IN HL,B
; List B statements from HL.
;
; List.

listN:
  ld (lsAt),hl   ; From here.
  ld a,b         ; The count.
  ld (lsN),a     ; Kept.
  ld a,(wnRows)  ; A window, with PUTAT:
  ld (wnLeft),a  ; its rows,
  ld a,1         ; from row 1.
  ld (wnRow),a   ; Kept.
  call wnClr     ; The line empty.
  call lsSeek    ; The cursors.

; One statement.

.line:
  call lsLine    ; Listed.
  ld hl,lsN      ; Counted.
  dec (hl)       ; One fewer.
  jr nz,.line    ; More.

; The window's rows left, blank.

.blank:
  ld a,(wnLeft)  ; Any?
  or a           ; Test.
  jr z,.done     ; No.
  ld a,10        ; An empty line.
  call putc      ; Drawn.
  jr .blank      ; On.

; Where the next L goes on.

.done:
  ld hl,(lsAt)   ; Where the next L goes
                 ; on.

; Kept.

  ld (lsNext),hl
  ret            ; Done.

;@ROUTINE
; Set the cursors to lsAt: the scope,
; the region and the stream.
;
; Seek.

lsSeek:
  ld hl,(lsAt)   ; The scope there.
  call scopeOf   ; Its owner.

; Kept.

  ld (lsScope),de
  call scGet     ; Its privates.
  ld hl,(hdEnd)  ; The image's end,
  ld a,(dbgOk)   ; with a debug file;
  or a           ; without one
  jr nz,.end     ; there is no end,
  ld h,a         ; and
  ld l,a         ; code everywhere.

; Kept.

.end:
  ld (lsEnd),hl  ; The end.
  ld (lsKind),a  ; Before any region:
                 ; bytes, or code.
  ld hl,(rgTab)  ; The regions from the
                 ; first.
  ld (lsReg),hl  ; Kept.
  call rgStep    ; The one in force.
  ld a,1         ; The stream: none
  ld (pEof),a    ; without a file.
  ld a,(dbgOk)   ; A file?
  or a           ; Test.
  ret z          ; No.

; The last block whose address

  ld hl,(blkTab)
  ld (lsBlk),hl  ; is below lsAt; block
                 ; 0 at least.
  ld bc,(nBlk)   ; Every block.

; One.

.blk:
  ld a,b         ; Any left?
  or c           ; Test.
  jr z,.pick     ; No.
  push hl        ; Keep the entry.
  call ldDE      ; The address before
                 ; it.
  ld a,(hl)      ; Its record: FFFFh
  inc hl         ; when no entry
  and (hl)       ; starts in the block.
  pop hl         ; The entry.
  inc a          ; Unset?
  jr z,.skip     ; Pass over it.
  push hl        ; Keep it.
  ld hl,(lsAt)   ; lsAt - address - 1:
  scf            ; carry when
  sbc hl,de      ; the address >= lsAt.
  pop hl         ; The entry.
  jr c,.pick     ; Too far: the one
                 ; before.
  ld (lsBlk),hl  ; A candidate.

; The next block.

.skip:
  ld de,5        ; Five bytes on.
  add hl,de      ; There.
  dec bc         ; One fewer.
  jr .blk        ; Again.

; Start the stream there.

.pick:
  ld hl,(lsBlk)  ; The block.
  call ldDE      ; The address in force,
  ld (sLast),de  ; kept.
  call ldDE      ; Its first entry's
                 ; record,
  ld a,(hl)      ; and offset.
  ex de,hl       ; There.
  call sSeek     ; Set.
  xor a          ; The stream
  ld (pEof),a    ; has entries.
  jr nxtEnt      ; The first.

;@ROUTINE
; Move the region cursor up to lsAt:
; lsKind the kind in force, lsReg the
; next region.
;
; The region in force.

rgStep:
  ld hl,(lsReg)  ; The next region.

; One.

.one:
  ld de,(rgEnd)  ; Compare
  call cpHD      ; the end.
  jr nc,.done    ; Yes.
  ld c,(hl)      ; Its kind.
  inc hl         ; Its address,
  call ldDE      ; low
  push hl        ; Keep it.
  ld hl,(lsAt)   ; Above lsAt?
  or a           ; Compare:
  sbc hl,de      ; carry if so.
  pop hl         ; The next.
  jr c,.back     ; Not in force yet.
  ld a,c         ; In force:
  ld (lsKind),a  ; its kind.
  jr .one        ; On.

; This one is next.

.back:
  dec hl         ; Back
  dec hl         ; three
  dec hl         ; bytes.

; Kept.

.done:
  ld (lsReg),hl  ; The next region.
  ret            ; Return.

;@ROUTINE
; The stream's next entry with an
; address: pAddr and pFlags, its body
; not read; pEof at the end. Tagged
; records are passed over, and while the
; load scan runs they are kept: groups
; and part lengths in the downward list,
; the parts' place; and each block's
; first entry is noted.
;
; The next entry.

nxtEnt:
  ld a,(scanOn)  ; Scanning?
  or a           ; Test.

; Note its block.

  call nz,blkNote
  call sByte     ; Its first byte.
  cp $FE         ; Tagged?
  jr z,.tag      ; Yes.
  call sAddr     ; Its address.
  ld (pAddr),hl  ; Kept.
  call sByte     ; Its flags.
  ld (pFlags),a  ; Kept.
  ret            ; Return.

; Which?

.tag:
  call sByte     ; The tag.
  cp $FF         ; The end?
  jp z,.end      ; Yes.
  cp $60         ; A part's length?
  jr z,.plen     ; Yes.
  cp $50         ; The parts?
  jp z,.parts    ; Yes.
  call sWord     ; A group: its count.
  push hl        ; Kept.
  ld hl,(sRec)   ; Its records' place:
  ld (grRec),hl  ; record
  ld a,(sOff)    ; and
  ld (grOff),a   ; offset.
  pop de         ; The count.
  push de        ; Kept.
  ld hl,$FFFF    ; Lowest label so far:
                 ; none.
  ld (gLow),hl   ; Kept.

; Each record of the group.

.rec:
  ld a,d         ; Any left?
  or e           ; Test.
  jr z,.grpDone  ; Done.
  ld b,6         ; Skip the name to its
                 ; flags.

; Six bytes.

.flags:
  call sByte     ; One.
  djnz .flags    ; The last is the
                 ; flags.
  ld c,a         ; Kept.
  call sWord     ; The value.
  bit 4,c        ; A label?
  jr z,.next     ; No.
  push de        ; Keep the count.
  ld de,(gLow)   ; Below
  call cpHD      ; the lowest?
  pop de         ; The count.
  jr nc,.next    ; No.
  ld (gLow),hl   ; The lowest.

; The next record.

.next:
  dec de         ; One fewer.
  jr .rec        ; Again.

; Keep it while scanning: tag 2, place,
; count, lowest label.

.grpDone:
  call .scan     ; Scanning?
  pop de         ; The count.
  jr z,nxtEnt    ; No.
  push de        ; Keep it.
  ld hl,-8       ; Its entry, downwards.
  call downNew   ; HL the entry.
  ld (hl),2      ; Tag 2.
  inc hl         ; The place.
  ld de,(grRec)  ; Record,
  call stDE      ; kept.
  ld a,(grOff)   ; Offset,
  ld (hl),a      ; kept.
  inc hl         ; The count.
  pop de         ; It.
  call stDE      ; Kept.
  ld de,(gLow)   ; The lowest label.
  call stDE      ; Kept.
  jp nxtEnt      ; On.

; A part's length: tag 3, part, length.

.plen:
  call sByte     ; The part.
  ld c,a         ; Kept.
  call sWord     ; The length.
  ex de,hl       ; In DE.
  call .scan     ; Scanning?
  jp z,nxtEnt    ; No.
  push de        ; Keep the length.
  ld hl,-4       ; Four bytes,
                 ; downwards.
  call downNew   ; HL the entry.
  ld (hl),3      ; Tag 3.
  inc hl         ; The part.
  ld (hl),c      ; Kept.
  inc hl         ; The length.
  pop de         ; It.
  call stDE      ; Kept.
  jp nxtEnt      ; On.

; The parts' names: where they are, then
; past them.

.parts:
  call sByte     ; Their count.
  ld (nParts),a  ; Kept.
  ld hl,(sRec)   ; Their place:

; record

  ld (partRec),hl
  ld a,(sOff)    ; and

; offset.

  ld (partOff),a
  ld a,(nParts)  ; Past every name.
  call sNames    ; Skipped.
  jp nxtEnt      ; The next.

; No more.

.end:
  ld a,1         ; The end.
  ld (pEof),a    ; Kept.
  ret            ; Return.

; NZ while scanning.

.scan:
  ld a,(scanOn)  ; The flag.
  or a           ; Test.
  ret            ; Return.

;@ROUTINE IN A
; Skip A part names in the stream,
; eleven bytes each.
;
; Skip names.

sNames:
  ld l,a         ; Eleven bytes
  ld h,0         ; a name:
  ld d,h         ; keep
  ld e,l         ; the count,
  add hl,hl      ; 2,
  add hl,hl      ; 4,
  add hl,de      ; 5,
  add hl,hl      ; 10,
  add hl,de      ; 11.

; Skip HL bytes.

.skip:
  ld a,h         ; Any left?
  or l           ; Test.
  ret z          ; No.
  call sByte     ; One.
  dec hl         ; Counted.
  jr .skip       ; Again.

;@ROUTINE IN HL
; Take the stream's entries at HL into
; the hints and comments, passing over
; those below it.
;
; Entries at HL.

gather:
  ld (gAt),hl    ; The address.

; The pending entry.

.one:
  ld a,(pEof)    ; Any?
  or a           ; Test.
  ret nz         ; No.
  ld hl,(pAddr)  ; Its address,
  ld de,(gAt)    ; against the one
                 ; wanted.
  call cpHD      ; Compare.
  jr z,.take     ; At it.
  ret nc         ; Beyond it: later.
  call eRead     ; Below: passed over.
  jr .next       ; On.

; At it: by type.

.take:
  call eRead     ; Its body.
  or a           ; A hint?
  jr z,.hint     ; Yes.
  jp m,.next     ; A region: nothing
                 ; more.
  ld a,(cNum)    ; A comment: room for
                 ; it?
  cp NCMT        ; Test.
  jr nc,.next    ; No: dropped.
  inc a          ; One more.
  ld (cNum),a    ; Kept.
  dec a          ; Its slot,
  add a,a        ; four
  add a,a        ; bytes
  ld hl,cTab     ; each.
  ld bc,4        ; Kind, part, offset.
  jr .keep       ; Kept.

; Operand oo's slot.

.hint:
  ld a,c         ; The operand,
  rrca           ; from
  rrca           ; bits
  rrca           ; 5 and
  rrca           ; 4.
  and 3          ; 0 to 2.
  ld e,a         ; Five
  add a,a        ; bytes
  add a,a        ; a
  add a,e        ; slot.
  ld hl,hTab     ; There.
  ld bc,5        ; Form, hash, addend.

; Copy the body to slot A at HL.

.keep:
  call addA      ; The slot.
  ex de,hl       ; DE the slot.
  ld hl,eTmp     ; The body.
  ldir           ; Kept.

; The next entry.

.next:
  call nxtEnt    ; Read.
  jr .one        ; Again.

;@ROUTINE OUT A,C
; Read the pending entry's body into
; eTmp: a hint's form, hash and addend,
; or a comment's kind, part and offset.
; A is its type: 0 a hint, 40h a
; comment, 80h a region; C its flags.
;
; An entry's body.

eRead:
  ld a,(pFlags)  ; The flags.
  ld c,a         ; Kept.
  and $C0        ; The type.
  ret m          ; A region has none.
  ld hl,eTmp     ; The body.
  jr z,.hint     ; A hint.
  ld a,c         ; A comment: its kind,
  rrca           ; from
  rrca           ; bits
  rrca           ; 5 and
  rrca           ; 4,
  and 3          ; to 1 and 0.
  ld (hl),a      ; Kept.
  inc hl         ; Then part and offset.
  ld b,3         ; Three bytes.
  call .bytes    ; Read.
  ld a,$40       ; A comment.
  ret            ; Return.

; Form, hash, addend.

.hint:
  ld a,c         ; The form,
  and 7          ; 1, 2 or 3.
  ld e,a         ; Kept.
  ld (hl),a      ; Stored.
  inc hl         ; Hash and addend:
  push hl        ; zero
  ld b,4         ; unless

; read.

.zero:
  ld (hl),0      ; One.
  inc hl         ; Next.
  djnz .zero     ; All.
  pop hl         ; The hash.
  cp 3           ; A literal?
  jr nc,.done    ; Has nothing more.
  ld b,2         ; The hash.
  call .bytes    ; Read.
  ld a,e         ; An addend?
  cp 2           ; Test.
  jr nz,.done    ; No.
  call sByte     ; A byte,
  ld (hl),a      ; low,
  inc hl         ; signed:
  rla            ; its sign
  sbc a,a        ; extended.
  ld (hl),a      ; High.
  bit 3,c        ; Or two bytes?
  jr z,.done     ; One.
  call sByte     ; The high byte.
  ld (hl),a      ; Read.

; A hint.

.done:
  xor a          ; Type 0.
  ret            ; Return.

; Read B bytes to HL.

.bytes:
  call sByte     ; One.
  ld (hl),a      ; Kept.
  inc hl         ; Next.
  djnz .bytes    ; All.
  ret            ; Return.

;@ROUTINE IN A,HL OUT HL PRESERVES BC,DE
; HL plus A.
;
; Add.

addA:
  add a,l        ; Low.
  ld l,a         ; Kept.
  ret nc         ; No carry.
  inc h          ; Carry.
  ret            ; Return.
