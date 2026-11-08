; Operand tests match a parsed operand
; to an instruction-form class. IX
; addresses the operand record. Carry
; indicates failure. On success, carry
; is clear and A holds the opcode code.
; All tests preserve HL, which DOINS
; uses to address the current form.

; FITS tests operand IX against class A.
; Classes below C_HL are a pair in
; CLSTAB, a kind and a code; the rest
; each have a routine, selected
; from .tab.

FITS:
  cp C_HL        ; Table classes are the
                 ; common ones.
  jr nc,.spec
  push hl        ; HL is kept for the
                 ; caller.
  add a,a        ; Two bytes a class in
                 ; CLSTAB.
  ld e,a
  ld d,0
  ld hl,CLSTAB   ; Each class has two
                 ; bytes.
  add hl,de      ; HL at the class's
                 ; pair.

; The operand's kind must match first.

  ld a,(ix+OKND)
  cp (hl)        ; A code byte of FFh
                 ; takes any code.
  inc hl
  ld a,(hl)
  pop hl         ; NZ from the kind's
                 ; compare is kept.
  jr nz,NOFIT    ; The wrong kind: no
                 ; fit.
  or a           ; Bit 7 set means any
                 ; code: pass it along.
  jp p,.fixed    ; Not FFh: a fixed
                 ; code.

; The register code goes into
; the opcode.

  ld a,(ix+OCODE)
  or a
  ret            ; Carry clear says the
                 ; operand fits.

.fixed:
  cp (ix+OCODE)  ; A fixed code must
                 ; match, and places
                 ; nothing.
  jr nz,NOFIT    ; The wrong code.
  xor a
  ret            ; Carry clear says the
                 ; operand fits.

.spec:
  sub C_HL       ; Number the special
                 ; classes from zero.
  add a,a        ; Two bytes a routine.
  push hl        ; HL is kept for the
                 ; caller.
  ld e,a
  ld d,0
  ld hl,.tab
  add hl,de      ; HL at the routine's
                 ; address.
  ld e,(hl)
  inc hl
  ld d,(hl)
  pop hl
  push de        ; Jump to the test by
                 ; returning into it.
  ret

; In class order from C_HL.

.tab:     DW    FITHL
  DW FITRRP      ; C_RRP.
  DW FITCC       ; C_CC.
  DW FITCC4      ; C_CC4.
  DW FITMHL      ; C_MHLX.
  DW FITR8C      ; C_R8C.
  DW FITN        ; C_N.
  DW FITNN       ; C_NN.
  DW FITMNN      ; C_MNN.
  DW FITPN       ; C_PN.
  DW FITE        ; C_E.
  DW FITBIT      ; C_BIT.
  DW FITRST      ; C_RST.
  DW FITIM0      ; C_IM0.
  DW FITIM1      ; C_IM1.
  DW FITIM2      ; C_IM2.

; NOFIT is the shared exit for an
; operand that does not fit.

NOFIT:
  scf
  ret

; FITOK0 is the shared exit for one that
; fits with no code to place.

FITOK0:
  xor a
  ret

; FITHL accepts HL itself, not IX or IY.

FITHL:

; An index pair has a prefix.

  ld a,(ix+OIXP)
  or a           ; Not zero: IX or IY.
  jr nz,NOFIT
  ld a,(ix+OKND)
  cp K_RR
  jr nz,NOFIT    ; Only a register pair
                 ; qualifies.
  ld a,(ix+OCODE)
  cp 2           ; HL has pair code 2.
  jr nz,NOFIT    ; Any other pair cannot
                 ; be used here.
  jr FITOK0

; FITRRP accepts the pairs of PUSH and
; POP: BC, DE, HL, IX, IY and AF.

FITRRP:
  ld a,(ix+OKND)
  cp K_AF        ; AF is taken before
                 ; the pairs.
  jr z,.af       ; AF sits where SP
                 ; would be, code 3.
  cp K_RR
  jr nz,NOFIT    ; Only a register pair
                 ; qualifies.
  ld a,(ix+OCODE)
  cp 3           ; SP has code 3.
  jr z,NOFIT     ; SP has no PUSH.
  or a           ; Carry clear says the
                 ; operand fits.
  ret

.af:
  ld a,3
  or a           ; Carry clear says the
                 ; operand fits.
  ret

; FITCC accepts a condition. C is read
; as a register by WORD, so the register
; with code 1 also counts, as
; condition 3.

FITCC:
  ld a,(ix+OKND)
  cp K_CC        ; NZ, Z, NC and the
                 ; rest.
  jr z,.cc
  cp K_R8
  jr nz,NOFIT    ; Not a register
                 ; either.
  ld a,(ix+OCODE)
  dec a          ; Register C's code is
                 ; 1.
  jr nz,NOFIT    ; Any other register is
                 ; no condition.
  ld a,3         ; Condition C's code in
                 ; the opcode.
  or a
  ret

.cc:

; Conditions keep their own codes.

  ld a,(ix+OCODE)
  or a
  ret

; FITCC4 accepts the four conditions JR
; has, those with codes below 4.

FITCC4:
  call FITCC
  ret c          ; Not a condition.
  cp 4           ; Carry for 0 to 3.
  ccf            ; CP gives carry for a
                 ; good code; invert it.
  ret            ; Now carry means no
                 ; fit.

; FITMHL accepts the operand of JP (HL).
; (IX) qualifies only when written with
; no displacement at all, so (IX+0) is
; rejected here as Atom rejects it.

FITMHL:
  ld a,(ix+OKND)
  cp K_R8        ; Only byte operands
                 ; qualify here.
  jr nz,NOFIT
  ld a,(ix+OCODE)
  cp 6           ; (HL) or an indexed
                 ; form of it.
  jr nz,NOFIT    ; Any other register
                 ; cannot be indexed.

; Is it indexed?

  ld a,(ix+OIXP)
  or a
  jr z,FITOK0    ; No index: plain (HL)
                 ; fits as it is.

; OBARE marks the form with no
; displacement.

  ld a,(ix+OBARE)
  or a
  jr z,NOFIT     ; (IX+d) is refused for
                 ; JP.
  jr FITOK0

; FITR8C accepts a byte register other
; than (HL) for IN r,(C) and OUT (C),r.

FITR8C:
  ld a,(ix+OKND)
  cp K_R8        ; Only byte operands
                 ; qualify here.
  jr nz,NOFIT
  ld a,(ix+OCODE)
  cp 6
  jr z,NOFIT     ; (HL) is refused.
  or a
  ret            ; Carry clear says the
                 ; operand fits.

; FITN accepts a byte immediate.

FITN:
  ld a,(ix+OKND)
  cp K_NUM       ; This class takes a
                 ; number, not a
                 ; register.
  jp nz,NOFIT

; BYTEQ accepts a value that fits a
; byte. A forward value is checked at
; its patch. Atom's range is 0 to 255,
; so -1 does not fit.

BYTEQ:
  bit 7,(ix+OVK)
  jp nz,FITOK0   ; A forward value fits
                 ; for now.

; Negative values all have a high byte.

  ld a,(ix+OVAL+1)
  or a
  jp nz,NOFIT    ; Not zero: not a byte.
  jp FITOK0      ; It fits, with nothing
                 ; to place.

; FITNN accepts a word immediate,
; already in range from EXPR.

FITNN:
  ld a,(ix+OKND)
  cp K_NUM       ; This class takes a
                 ; number, not a
                 ; register.
  jp nz,NOFIT
  jp FITOK0      ; It fits, with nothing
                 ; to place.

; FITMNN accepts a bracketed address.

FITMNN:
  ld a,(ix+OKND)
  cp K_MEM       ; This class takes a
                 ; bracketed value.
  jp nz,NOFIT
  jp FITOK0      ; It fits, with nothing
                 ; to place.

; FITPN accepts a bracketed port, which
; must fit a byte.

FITPN:
  ld a,(ix+OKND)
  cp K_MEM       ; This class takes a
                 ; bracketed value.
  jp nz,NOFIT
  jr BYTEQ       ; The rest is as for a
                 ; byte.

; FITE accepts a relative target; RELFLD
; checks its reach.

FITE:
  jr FITNN       ; As for a word.

; KNOWNN requires a number known now, in
; 0 to 255, for a bit, restart or mode:
; these go in the opcode, so a forward
; value cannot wait. In a driver the
; value must be absolute too. Returns A
; the value, or carry. Changes D.

KNOWNN:
  ld a,(ix+OKND)
  cp K_NUM       ; This class takes a
                 ; number, not a
                 ; register.
  jr nz,.no
  ld a,(ix+OVK)
  bit 7,a        ; Forward values have
                 ; nowhere to wait here.
  jr nz,.no      ; Not a value this
                 ; field can take.
  ld d,a

; DRVMODE is FFh in a driver.

  ld a,(DRVMODE)
  and d          ; Any kind bits then
                 ; survive the AND.
  jr nz,.no      ; Not a value this
                 ; field can take.
  ld a,(ix+OVAL+1)
  or a
  jr nz,.no      ; A high byte means
                 ; above 255.
  ld a,(ix+OVAL)
  or a           ; No carry: A is the
                 ; value.
  ret

.no:
  scf            ; Carry: no fit.
  ret

; FITBIT accepts a bit number, 0 to 7,
; and places it.

FITBIT:
  call KNOWNN
  ret c          ; Carry came back: this
                 ; form cannot apply.
  cp 8           ; Carry for 0 to 7.
  ccf            ; Now carry means no
                 ; fit.
  ret

; FITRST accepts a restart: 0 to 56 by
; eights. Its code is the address
; over 8.

FITRST:
  call KNOWNN
  ret c          ; Carry came back: this
                 ; form cannot apply.
  cp 57          ; Above 56 is no
                 ; restart.
  jp nc,NOFIT
  ld d,a
  and 7          ; Multiples of eight
                 ; only.
  jp nz,NOFIT    ; Not a multiple of 8.
  ld a,d
  rrca           ; Three shifts divide
                 ; by 8.
  rrca
  rrca
  or a           ; Carry clear says the
                 ; operand fits.
  ret

; FITIM0, FITIM1 and FITIM2 accept the
; one value each IM form takes.

FITIM0:
  ld e,0         ; Mode 0.
  jr FITIM

; FITIM1 is IM 1's test.

FITIM1:
  ld e,1         ; Mode 1.
  jr FITIM

; FITIM2 is IM 2's test.

FITIM2:
  ld e,2         ; Mode 2.

; FITIM compares a known number with the
; mode in E.

FITIM:
  call KNOWNN
  ret c          ; Carry came back: this
                 ; form cannot apply.
  cp e           ; The one value this
                 ; form takes.
  jp nz,NOFIT
  jp FITOK0      ; Fits, and nothing to
                 ; place.
