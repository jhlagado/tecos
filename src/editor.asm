; Editor-stream line-header parsing.
; Only the numbered edit boundary is
; recognized here. Statement syntax and
; historical deferred errors belong to
; the compiler after normalization.

; Parse zero-ended text at HL, at most
; 255 bytes in a bounded raw/transient
; buffer; suffix may be tokenized.
; Return DE line number and HL
; at body, with A one for insert/replace
; or zero for deletion, carry clear.
; Space/TAB join numeric digits under
; the approved ASCII source profile.
; Blank text returns A two/carry clear;
; invalid or oversized numbers return
; two/set. B and C change; no allocation
; or BDOS. Input bytes remain unchanged.
; Number zero is valid. On refusal the
; DE/HL are unspecified on refusal.

EDLINE:
  ld de,0        ; decimal accumulator
  ld c,0         ; no digit consumed

EDLEAD:
  ld a,(hl)
  cp 32          ; leading source space
  jr z,EDSKIP
  cp 9           ; ASCII TAB whitespace
  jr nz,EDFIRST

EDSKIP:
  inc hl         ; ignore header spacing
  jr EDLEAD

EDFIRST:
  or a           ; blank editor fragment
  jr z,EDEMPTY

EDNUM:
  ld a,(hl)
  cp 32          ; CHRGET skips spaces
  jr z,EDNSPACE
  cp 9           ; TAB acts as space
  jr z,EDNSPACE
  sub '0'
  cp 10          ; body starts here
  jr nc,EDEND
  ld b,a         ; preserve this digit
  ld c,1         ; at least one digit
  push hl        ; keep source cursor
  ld h,d
  ld l,e         ; previous number
  add hl,hl      ; multiply by two
  jr c,EDOVER
  add hl,hl      ; multiply by four
  jr c,EDOVER
  add hl,de      ; multiply by five
  jr c,EDOVER
  add hl,hl      ; multiply by ten
  jr c,EDOVER
  ld e,b
  ld d,0
  add hl,de      ; include next digit
  jr c,EDOVER
  ld a,h
  cp $FA         ; lines end at 63999
  jr nc,EDOVER
  ex de,hl       ; retain checked value
  pop hl

EDNSPACE:
  inc hl         ; next digit or body
  jr EDNUM

EDEND:
  ld a,c
  or a           ; unnumbered text fails
  jr z,EDBAD

EDBODY:
  ld a,(hl)
  cp 32          ; body leading space
  jr z,EDBINC
  or a           ; empty body deletes
  ret z
  ld a,1         ; nonempty replacement
  or a           ; carry clear, keep DE
  ret

EDBINC:
  inc hl         ; body spacing only
  jr EDBODY

; Refuse arithmetic/range overflow with
; the saved cursor removed from stack.
; Return the EDLINE error contract.

EDOVER:
  pop hl         ; balance digit save

EDBAD:
  ld a,2         ; malformed line number
  scf
  ret

; A blank physical fragment has no edit
; effect. Return A two with carry clear;
; the caller must not pass it to NEDIT.

EDEMPTY:
  ld a,2         ; blank, not deletion
  or a
  ret
