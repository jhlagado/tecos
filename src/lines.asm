; Four-byte line entries, key then code
; address, fill free TPA downwards from
; the ceiling at 0006h. Symbols grow up
; from the compiler's end, and SLIMIT
; follows the table's low end, so the
; two meet with one collision check.
; Pass1 appends keys and their final
; addresses in source order and pass2
; checks them.

; Start an empty line table under the
; ceiling and an empty symbol arena at
; COMEND. Set phase 2 ownership for the
; memory instrumentation. No input;
; main registers change. Refusal ends
; through CAPACITY.

STINIT:
  ld hl,(6)      ; TPA ceiling
  ld (NBASE),hl  ; exclusive table top
  ld (NEND),hl   ; no entries yet
  ex de,hl       ; symbol limit
  ld hl,COMEND   ; symbols start here
  call SINIT
  jp c,CAPACITY  ; arena bounds invalid
  ld a,2         ; compiler table phase
  ld (NPHASE),a
  ret

; Note NUMBER at POS for the current
; PASS. Keys arrive strictly ascending.
; Pass1 appends the key and address
; below the table, since application
; addresses are final from 0103h; pass2
; checks them.
; Main registers change; the caller
; saves its source cursor. A full arena
; or a changed layout does not return.

LNOTE:
  ld a,(PASS)    ; same parser per scan
  cp 1           ; discover before use
  jr nz,LBOUND
  ld hl,(NEND)
  ld de,4        ; one key/address pair
  or a
  sbc hl,de      ; next entry below
  jp c,CAPACITY  ; refuse address wrap
  ld (NNEW),hl   ; candidate low end
  ld de,(SEND)   ; live symbol end
  or a
  sbc hl,de      ; room above symbols
  jp c,CAPACITY  ; would meet symbols
  ld hl,(NNEW)   ; new entry
  ld de,(NUMBER)
  ld (hl),e      ; canonical key
  inc hl
  ld (hl),d      ; key high byte
  inc hl
  ld de,(POS)    ; final code address
  ld (hl),e
  inc hl
  ld (hl),d
  ld hl,(NNEW)   ; checked new end
  ld (NEND),hl   ; publish the entry
  ld (LCURSOR),hl

; Symbols may grow only up to here.

  ld (SLIMIT),hl
  ret

; Pass2 steps down one entry per
; numbered line and requires the same
; key at the same address.

LBOUND:
  ld hl,(LCURSOR)
  ld de,(NEND)   ; table low end
  or a
  sbc hl,de      ; entries left below?
  jp z,CHANGED   ; unexpected extra line
  jp c,CHANGED   ; cursor below table
  ld hl,(LCURSOR)
  ld de,4        ; one entry down
  or a
  sbc hl,de      ; this line's entry
  ld (LCURSOR),hl
  ld e,(hl)      ; saved key
  inc hl
  ld d,(hl)      ; key high byte
  inc hl         ; address field
  push hl        ; keep field address
  ld hl,(NUMBER)
  or a
  sbc hl,de      ; same canonical key
  pop hl
  jp nz,CHANGED  ; reject altered input
  ld de,(POS)    ; absolute code address
  ld a,(hl)
  cp e           ; low address agrees
  jp nz,CHANGED  ; reject altered layout
  inc hl
  ld a,(hl)
  cp d           ; high address agrees
  jp nz,CHANGED
  ret

; Look up line DE. Return HL address and
; carry clear if found, or HL zero and
; carry set if absent. In pass1 a
; forward line is not yet in the table;
; pass2 sees every line. Entries
; descend in memory as keys ascend.
; Changes AF, BC, DE and HL. No BDOS.

LLOOKUP:
  ld (LTARGET),de
  ld hl,(NBASE)  ; above the first entry

LFIND:
  ld de,(NEND)   ; table low end
  push hl        ; keep cursor
  or a
  sbc hl,de      ; past the last entry?
  pop hl
  jr z,LMISSING  ; searched every entry
  ld de,4        ; one entry down
  or a
  sbc hl,de      ; next entry down
  ld c,(hl)      ; candidate key
  inc hl
  ld b,(hl)      ; key high byte
  dec hl
  push hl        ; keep entry address
  ld hl,(LTARGET)
  or a
  sbc hl,bc      ; unsigned line order
  pop hl
  jr z,LFOUND    ; equal key
  jr c,LMISSING  ; past requested line
  jr LFIND       ; try the next line

LFOUND:
  inc hl
  inc hl         ; address field
  ld e,(hl)      ; bound address
  inc hl
  ld d,(hl)
  ex de,hl       ; absolute code address
  or a           ; found, carry clear
  ret

LMISSING:
  ld hl,0        ; missing target marker
  scf
  ret

; Begin a compiler scan above the first
; entry. Call before every pass. Only HL
; changes; flags survive.

LRESET:
  ld hl,(NBASE)  ; above first entry
  ld (LCURSOR),hl
  ret

; Require the pass to have consumed the
; whole line table. Missing trailing
; lines are changed input, like extra
; entries. Return on success; otherwise
; CHANGED does not return. AF, DE and HL
; change.

LCLOSE:
  ld hl,(LCURSOR)
  ld de,(NEND)   ; table low end
  or a
  sbc hl,de      ; every entry consumed?
  jp nz,CHANGED
  ret
