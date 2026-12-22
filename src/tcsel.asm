; TC's range marks, included by tc.asm.
; Shift with Up or Down opens a range
; at the current file, the anchor, then
; moves. The marks become those from
; before the range plus every file from
; the anchor to the cursor, so moving
; back retracts the range and restores
; each file it leaves. Any other key
; closes the range. Escape clears the
; active panel's marks.

shUpKey:
  call anchor
  ret z          ; no files
  call upKey
  jr range

shDnKey:
  call anchor
  ret z          ; no files
  call downKey

; The marks from Base, then the files
; from the anchor to the cursor marked.

range:
  call mrkHL
  ex de,hl
  ldir           ; the marks before
  ld l,(ix+PCUR)
  ld h,(ix+PCUR+1)
  ld de,(Anc)
  call cmpDE
  jr c,.mark     ; cursor the lower
  ex de,hl       ; anchor the lower

.mark:
  push hl
  push de
  call markAt
  or (hl)
  ld (hl),a      ; file HL marked
  pop de
  pop hl
  or a
  sbc hl,de
  ret z          ; the higher end
  add hl,de
  inc hl
  jr .mark

; Open a range unless one is open:
; the cursor its anchor, the marks
; kept in Base. Z: no files.

anchor:
  call panLd
  ret z          ; no files
  ld a,(AncOn)
  or a
  ret nz         ; open already
  ld (Anc),hl    ; the cursor
  call mrkHL
  ldir
  or h           ; NZ, A nonzero
  ld (AncOn),a
  ret

; HL: IX's marks, 64 bytes, in BC.
; DE: Base.

mrkHL:
  ld l,(ix+PMRK)
  ld h,(ix+PMRK+1)
  ld de,Base
  ld bc,64
  ret

; Escape: no marks. Every reading of a
; directory comes here too.

escKey:
  call stale     ; every row changes
  call mrkHL
  ld b,c
  jp zero
