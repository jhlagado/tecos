;@ROUTINE IN HL,DE OUT A
; Read record HL of the debug file into
; the 128 bytes at DE; A is 0 when it
; was read. With bit 15 set, HL is a
; source part's record instead: bits 14
; to 9 the part, which is the one open
; in workFcb, and 8 to 0 the record.
;
; A random read.

rdRec:
  push de        ; Keep the place.
  ld de,dbgFcb   ; The debug file,
  bit 7,h        ; or
  jr z,.file     ; a part's,
  ld a,h         ; whose record
  and 1          ; is the low
  ld h,a         ; nine bits.
  ld de,workFcb  ; Its FCB.

; DE the FCB.

.file:
  push de        ; Keep it.
  ex de,hl       ; HL the FCB.
  ld bc,33       ; The random field:
  add hl,bc      ; the record,
  call stDE      ; low,
  ld (hl),b      ; overflow.
  pop hl         ; The FCB.
  pop de         ; The DMA.
  push hl        ; Keep the FCB.
  ld c,26        ; Set the DMA.
  call bdos      ; Set.
  pop de         ; The FCB.
  ld c,33        ; Read random.
  jp bdos        ; Read.

;@ROUTINE IN HL OUT HL,CARRY
; Record HL, of the debug file or a part
; as rdRec numbers them, through the
; cache: HL is its 128 bytes; carry if
; it cannot be read.
;
; A cached record.

cRec:
  ex de,hl       ; DE the record.
  ld hl,(cache)  ; The slots.
  ld b,NCACHE    ; All of them.

; This slot?

.find:
  ld a,(hl)      ; Its record, low.
  cp e           ; Same?
  inc hl         ; High.
  jr nz,.next    ; No.
  ld a,(hl)      ; High.
  cp d           ; Same?
  jr nz,.next    ; No.
  inc hl         ; Its data.
  ret            ; Found; no carry from
                 ; CP.

; The next slot.

.next:
  push de        ; Keep the record.
  ld de,CSLOT-1  ; One slot on.
  add hl,de      ; There.
  pop de         ; The record.
  djnz .find     ; All.
  ld hl,cGen     ; A slot is refilled:
  inc (hl)       ; pointers into it are
                 ; stale.
  ld a,(cNext)   ; The next victim,
  inc a          ; in turn.
  cp NCACHE      ; Wrapped?
  jr c,.vic      ; No.
  xor a          ; From the first.

; Slot A.

.vic:
  ld (cNext),a   ; Kept.
  ld hl,(cache)  ; Its address:
  ld bc,CSLOT    ; slot times

; the slot's size.

.step:
  or a           ; This one?
  jr z,.at       ; Yes.
  add hl,bc      ; One on.
  dec a          ; Counted.
  jr .step       ; Again.

; Read into it.

.at:
  call stDE      ; Its record.
  push hl        ; Keep it.
  ex de,hl       ; HL the record, DE the
                 ; data.
  call rdRec     ; Read.
  pop hl         ; The data.
  or a           ; Read?
  ret z          ; Yes: no carry.
  dec hl         ; No: the slot
  ld (hl),$FF    ; holds
  dec hl         ; nothing,
  ld (hl),$FF    ; record FFFFh.
  scf            ; Failed.
  ret            ; Return.

;@ROUTINE
; The globals: resident when they fit
; below the downward list, with a
; record's slack, else read through the
; cache; either way the index holds each
; record's first value.
;
; Load and index the globals.

gLoad:
  ld hl,(hdN)    ; Their bytes:
  add hl,hl      ; eight
  add hl,hl      ; each,
  add hl,hl      ; then
  ld de,128      ; a record
  add hl,de      ; of slack.
  ex de,hl       ; DE needed.

; Room above the regions:

  ld hl,(downPtr)
  ld bc,(rgEnd)  ; the downward list's
                 ; bottom
  or a           ; less
  sbc hl,bc      ; the regions' end.
  sbc hl,de      ; Enough?
  sbc a,a        ; Paged, 0, if not;
  inc a          ; else resident, 1.
  ld (gRes),a    ; Kept.
  ld hl,(rgEnd)  ; At the regions' end,
  ld (gBase),hl  ; where resident ones
                 ; go.

; From their first record,

  ld de,(hdGRec)
  ld bc,(gRecs)  ; every record,

; indexed.

  ld ix,(gIndex)

; One record.

.rec:
  ld a,b         ; Any left?
  or c           ; Test.
  jr z,.done     ; Done.
  push bc        ; Keep the count.
  push de        ; And the record.
  ld a,(gRes)    ; Resident?
  or a           ; Test.
  jr z,.paged    ; No.
  push hl        ; Keep the place.
  ex de,hl       ; HL the record, DE the
                 ; place.
  call rdRec     ; Read it there.
  pop hl         ; The place.
  push hl        ; Its first value
  jr .first      ; is there.

; Through the cache.

.paged:
  push hl        ; Keep the place.
  ex de,hl       ; The record.
  call cRec      ; Its bytes.

; HL the record's bytes.

.first:
  ld de,syValue  ; Its first value.
  add hl,de      ; There.
  ld a,(hl)      ; Low,
  ld (ix+0),a    ; indexed,
  inc hl         ; and
  ld a,(hl)      ; high.
  ld (ix+1),a    ; Kept.
  inc ix         ; The next
  inc ix         ; entry.
  pop hl         ; The place.
  ld de,128      ; One record on.
  add hl,de      ; There.
  pop de         ; The record.
  inc de         ; The next.
  pop bc         ; The count.
  dec bc         ; One fewer.
  jr .rec        ; Again.

; The scratch space follows: after the
; resident globals, or the

.done:
  ld a,(gRes)    ; regions when the
                 ; globals are paged.
  or a           ; Resident?
  jr nz,.scr     ; HL is past them.
  ld hl,(rgEnd)  ; Else the regions'
                 ; end.

; Kept.

.scr:

; The scratch space.

  ld (scBase),hl
  ret            ; Return.

syValue EQU 6    ; A symbol record's
                 ; value.

;@ROUTINE IN HL OUT HL
; The address of global HL's 8-byte
; record, resident or through the cache.
;
; A global's record.

gPtr:
  ld a,(gRes)    ; Resident?
  or a           ; Test.
  jr z,.paged    ; No.
  add hl,hl      ; Eight bytes each:
  add hl,hl      ; times
  add hl,hl      ; eight.
  ld de,(gBase)  ; From the base.
  add hl,de      ; There.
  ret            ; Return.

; Record i / 16, offset (i % 16) * 8.

.paged:
  ld a,l         ; The offset:
  and 15         ; i % 16,
  add a,a        ; times
  add a,a        ; eight,
  add a,a        ; kept
  push af        ; aside.
  srl h          ; The record: i / 16.
  rr l           ; Halve,
  srl h          ; four
  rr l           ; times.
  srl h          ; Three,
  rr l           ; and
  srl h          ; four.
  rr l           ; Done.

; From the globals' first record.

  ld de,(hdGRec)
  add hl,de      ; The record.
  call cRec      ; Its bytes.
  pop af         ; The offset.
  add a,l        ; Added
  ld l,a         ; to the
  ret nc         ; pointer.
  inc h          ; With carry.
  ret            ; Return.

;@ROUTINE
; No debug file: no globals, regions,
; groups or parts, the arena empty.
;
; Forget the debug file.

dfClear:

; The arena's top:

  ld hl,(arBase)
aPat1 EQU $+1    ; The loader sets the
                 ; arena's size.
  ld de,CACHEAT  ; the cache
  add hl,de      ; below it.
  ld (cache),hl  ; Kept.
  ld b,NCACHE    ; Every slot empty:
  ld de,CSLOT-1  ; record FFFFh.

; One slot.

.empty:
  ld (hl),$FF    ; Low byte.
  inc hl         ; High byte.
  ld (hl),$FF    ; Empty.
  add hl,de      ; The next.
  djnz .empty    ; All.
  ld hl,cGen     ; Every pointer
  inc (hl)       ; stale.
  ld hl,dfZero   ; None of anything:
  ld b,DFZLEN    ; globals, blocks,

; privates held, parts.

.zero:
  ld (hl),0      ; One byte.
  inc hl         ; Next.
  djnz .zero     ; All.
  ld hl,$FFFF    ; No scope
  ld (scVal),hl  ; held.

; No regions,

  ld hl,(arFree)
  ld (rgTab),hl  ; their
  ld (rgEnd),hl  ; table empty,

; the scratch space there.

  ld (scBase),hl

; The downward list

  ld hl,(arBase)
aPat2 EQU $+1    ; The loader sets the
                 ; arena's size.
  ld de,ARENA    ; empty
  add hl,de      ; at the arena's

; top.

  ld (downPtr),hl

; Kept.

  ld (downEnd),hl
  ld a,$FF       ; No part
  ld (cPart),a   ; open.
  ret            ; Return.

;@ROUTINE PRESERVES AF,BC,DE
; Keep the stream's place; sRest goes
; back to it.
;
; Keep the place.

sSave:
  ld hl,(sRec)   ; The record,
  ld (svRec),hl  ; kept.
  ld hl,(sLast)  ; The address in force,

; kept.

  ld (svLast),hl
  ld hl,sOff     ; The offset,
  push af        ; with A
  ld a,(hl)      ; kept
  ld (svOff),a   ; aside.
  pop af         ; Restore A.
  ret            ; Return.

;@ROUTINE
; Back to the place sSave kept.
;
; Go back.

sRest:

; The address in force.

  ld hl,(svLast)
  ld (sLast),hl  ; Restored.
  ld hl,(svRec)  ; The record
  ld a,(svOff)   ; and offset.

;@ROUTINE IN HL,A
; Set the stream to record HL, offset A.
;
; Set the place.

sSeek:
  ld (sRec),hl   ; The record.
  ld (sOff),a    ; The offset.
  jp sStale      ; sByte reads it.

;@ROUTINE IN HL,DE OUT CARRY,ZERO PRESERVES BC,DE,HL
; Compare HL with DE: carry when below,
; zero when equal.
;
; Compare.

cpHD:
  push hl        ; Keep HL.
  or a           ; Clear carry.
  sbc hl,de      ; HL - DE.
  pop hl         ; Restore HL.
  ret            ; Flags set.
