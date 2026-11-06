; Four-byte line/address entries reuse
; the normalization arena after its
; index is released. Pass1 inventories
; sorted line keys, pass2 binds absolute
; addresses; pass3 checks the layout.

; Start an empty compiler line table in
; free TPA. Reinitialize the index arena
; and pointers, with four-byte entries
; instead of editor locators. Set phase2
; ownership for memory instrumentation.
; No input; main registers change.
; Refusal terminates through CAPACITY.

LINIT:
  ld de,COMEND   ; reuse released index
  ld hl,(6)
  call NINIT     ; checked arena bounds
  jp c,CAPACITY  ; refuse arena overflow
  ld a,2         ; compiler table phase
  ld (NPHASE),a
  ret

; Note NUMBER at POS for the current
; PASS. Input keys are canonical and
; strictly ascending. Pass1 appends the
; key and an unbound address; pass2 sets
; the address, pass3 checks it. LCURSOR
; advances one entry. Main registers
; change; caller saves source cursor.
; PASS must be1..3 with intact state.
; LRESET starts, LCLOSE ends each scan.
; Bounds or identity failures terminate.

LNOTE:
  ld a,(PASS)    ; same parser per scan
  cp 1           ; discover before use
  jr nz,LBOUND
  ld hl,(NEND)   ; append after entries

; stable table cursor

  ld (LCURSOR),hl
  ld de,4        ; key and address pair
  add hl,de
  jp c,CAPACITY  ; refuse arena overflow
  ld (NNEW),hl   ; reserve before writes
  ex de,hl
  ld hl,(NLIMIT)
  or a           ; exclusive arena limit
  sbc hl,de
  jp c,CAPACITY  ; refuse arena overflow

; current line record

  ld hl,(LCURSOR)

; canonical numeric key

  ld de,(NUMBER)
  ld (hl),e      ; store word low byte
  inc hl         ; key high byte
  ld (hl),d      ; store word high byte
  inc hl
  xor a          ; address not bound yet
  ld (hl),a
  inc hl
  ld (hl),a
  ld hl,(NNEW)   ; checked new table end
  ld (NEND),hl   ; publish checked entry

; stable table cursor

  ld (LCURSOR),hl
  ret

LBOUND:

; current line record

  ld hl,(LCURSOR)
  ld de,(NEND)
  push hl        ; retain table cursor
  or a
  sbc hl,de      ; no entry beyond table
  pop hl
  jp nc,CHANGED  ; unexpected extra line
  ld e,(hl)      ; saved key low byte
  inc hl
  ld d,(hl)      ; saved key high byte
  inc hl         ; address field
  push hl        ; retain table cursor
  ld hl,(NUMBER)
  or a
  sbc hl,de      ; same canonical key
  pop hl
  jp nz,CHANGED  ; reject altered layout

; absolute code position

  ld de,(POS)
  ld a,(PASS)    ; same parser per scan
  cp 2           ; only sizing binds
  jr nz,LCHECK
  ld (hl),e      ; store word low byte
  inc hl
  ld (hl),d      ; store word high byte
  inc hl
  jr LADVANCE

LCHECK:
  ld a,(hl)
  cp e           ; low address agrees
  jp nz,CHANGED  ; reject altered layout
  inc hl
  ld a,(hl)
  cp d           ; high address agrees
  jp nz,CHANGED  ; reject altered layout
  inc hl

LADVANCE:

; stable table cursor

  ld (LCURSOR),hl
  ret

; Look up line DE. Return HL address and
; carry clear if found, or HL zero and
; carry set if absent. During pass1 and
; for a forward entry in pass2 a found
; address may still be zero; only pass3
; consumes the completed addresses.
; Changes AF, BC, DE and HL. No BDOS.

LLOOKUP:

; preserve requested key

  ld (LTARGET),de
  ld hl,(NBASE)  ; first retained entry

LFIND:
  ld de,(NEND)
  push hl        ; retain table cursor
  or a
  sbc hl,de      ; exclusive search end
  pop hl
  jr z,LMISSING  ; no entry beyond end
  ld c,(hl)      ; candidate key low
  inc hl
  ld b,(hl)      ; candidate key high
  inc hl         ; now at address field
  push hl        ; retain table cursor

; requested numeric key

  ld hl,(LTARGET)
  or a
  sbc hl,bc      ; unsigned line order
  pop hl
  jr z,LFOUND    ; equal canonical key
  jr c,LMISSING  ; past requested line
  inc hl
  inc hl         ; next four-byte record
  jr LFIND

LFOUND:
  ld e,(hl)      ; address low byte
  inc hl
  ld d,(hl)      ; address high byte
  ex de,hl       ; absolute code address
  or a           ; found, carry clear
  ret

LMISSING:
  ld hl,0        ; missing target marker
  scf
  ret

; Begin a compiler scan at the first
; table entry. Call before every pass;
; LNOTE appends from NEND in pass1.
; Only HL changes. Flags survive.

LRESET:
  ld hl,(NBASE)
  ld (LCURSOR),hl
  ret

; Require the pass to have consumed the
; entire line table. Missing trailing
; lines are changed input/layout, just
; like extra entries. Return on success;
; otherwise CHANGED does not return in
; the compiler. AF, DE and HL change.

LCLOSE:
  ld hl,(LCURSOR)
  ld de,(NEND)
  or a           ; unsigned end check
  sbc hl,de      ; every entry consumed?
  jp nz,CHANGED
  ret
