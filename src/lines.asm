; The line table: where each numbered
; line's code starts. An entry is four
; bytes, DW the line number then DW its
; code's address. The table grows down
; from the TPA's top at 0006h, NBASE,
; to NEND, so the first line's entry is
; highest and the numbers ascend as the
; entries descend. The symbol arena
; grows up from COMEND, and SLIMIT
; follows NEND, so one check keeps the
; two apart. Pass 1 appends each line
; with its address, already final since
; every statement's code has the same
; length in both passes. Pass 2 checks
; each line against its entry.

; Start an empty line table under the
; TPA's top and an empty symbol arena
; from COMEND up to it. NPHASE, which
; only the build tools read, becomes 2.
; Bounds SINIT refuses are CAPACITY.
; Main registers change.

STINIT:
  ld hl,(6)      ; the TPA's top
  ld (NBASE),hl  ; the table's top
  ld (NEND),hl   ; no entries yet
  ex de,hl       ; the symbols' limit
  ld hl,COMEND   ; and their base
  call SINIT
  jp c,CAPACITY
  ld a,2         ; the tables are set
  ld (NPHASE),a
  ret

; Note line NUMBER, whose code starts at
; POS. SCAN has checked that the numbers
; ascend. Pass 1 appends an entry, which
; is CAPACITY if it would meet the
; symbols. Pass 2 takes the next entry
; and requires the same number and
; address, else CHANGED. Main registers
; change, so the caller keeps its source
; cursor.

LNOTE:
  ld a,(PASS)
  cp 1           ; pass 1 appends
  jr nz,LBOUND
  ld hl,(NEND)
  ld de,4        ; one entry
  or a
  sbc hl,de      ; the new entry
  jp c,CAPACITY  ; below address 0
  ld (NNEW),hl
  ld de,(SEND)   ; the symbols' end
  or a
  sbc hl,de      ; still above them?
  jp c,CAPACITY
  ld hl,(NNEW)
  ld de,(NUMBER)
  ld (hl),e      ; the line number
  inc hl
  ld (hl),d      ; its high byte
  inc hl
  ld de,(POS)
  ld (hl),e      ; its code's address
  inc hl
  ld (hl),d      ; its high byte
  ld hl,(NNEW)   ; the table's new end
  ld (NEND),hl
  ld (LCURSOR),hl

; Symbols may grow only up to here.

  ld (SLIMIT),hl
  ret            ; appended

; Pass 2 steps down one entry per
; numbered line and requires the same
; number at the same address.

LBOUND:
  ld hl,(LCURSOR)
  ld de,(NEND)
  or a
  sbc hl,de      ; entries left below?
  jp z,CHANGED   ; an extra line
  jp c,CHANGED   ; past the table
  ld hl,(LCURSOR)
  ld de,4        ; one entry down
  or a
  sbc hl,de      ; this line's entry
  ld (LCURSOR),hl
  ld e,(hl)      ; DE = its number
  inc hl
  ld d,(hl)      ; its high byte
  inc hl         ; the address word
  push hl        ; kept
  ld hl,(NUMBER)
  or a
  sbc hl,de      ; the same number?
  pop hl
  jp nz,CHANGED  ; it changed
  ld de,(POS)
  ld a,(hl)
  cp e           ; the same address?
  jp nz,CHANGED
  inc hl
  ld a,(hl)
  cp d           ; the high bytes?
  jp nz,CHANGED
  ret            ; both agree

; Look up line DE. Return carry clear
; and HL its code's address, or carry
; set and HL zero when there is no such
; line. In pass 1 a line not yet read is
; not in the table. Pass 2 finds every
; line. AF, BC, DE and HL change.

LLOOKUP:
  ld (LTARGET),de
  ld hl,(NBASE)  ; above the first entry

LFIND:
  ld de,(NEND)
  push hl        ; the entry above
  or a
  sbc hl,de      ; past the last entry?
  pop hl
  jr z,LMISSING  ; then it is absent
  ld de,4        ; one entry down
  or a
  sbc hl,de      ; the next entry
  ld c,(hl)      ; BC = its number
  inc hl
  ld b,(hl)      ; its high byte
  dec hl
  push hl        ; the entry
  ld hl,(LTARGET)
  or a
  sbc hl,bc      ; unsigned order
  pop hl
  jr z,LFOUND
  jr c,LMISSING  ; past the line wanted
  jr LFIND       ; try the next line

LFOUND:
  inc hl
  inc hl         ; the address word
  ld e,(hl)      ; DE = the address
  inc hl
  ld d,(hl)
  ex de,hl       ; HL = the code
  or a           ; found: carry clear
  ret

LMISSING:
  ld hl,0        ; no such line
  scf            ; absent
  ret

; Point LCURSOR above the first entry,
; for the start of a pass. Only HL
; changes. The flags survive.

LRESET:
  ld hl,(NBASE)  ; above the first entry
  ld (LCURSOR),hl
  ret            ; LCURSOR = NBASE

; At the end of a pass, require every
; entry to have been met: a line pass 2
; did not find means the source changed,
; as an extra line does, so CHANGED. In
; pass 1 this always holds. AF, DE and
; HL change.

LCLOSE:
  ld hl,(LCURSOR)
  ld de,(NEND)

CHKSAME:
  or a
  sbc hl,de      ; every entry met?
  jp nz,CHANGED  ; one was not
  ret            ; all met
