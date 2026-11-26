; Operand tests match a parsed operand
; to an instruction-form class. IX
; addresses the operand record. Carry
; indicates failure. On success, carry
; is clear and A holds the opcode code.
; All tests preserve HL, which doIns
; uses to address the current form.

; fits tests operand IX against class A.
; Classes below C_HL are a pair in
; ClsTab, a kind and a code; the rest
; each have a routine, selected
; from .tab.

fits:
  cp C_HL        ; Table classes are the
                 ; common ones.
  jr nc,.spec
  push hl        ; HL is kept for the
                 ; caller.
  add a,a        ; Two bytes a class in
                 ; ClsTab.
  ld e,a
  ld d,0
  ld hl,ClsTab   ; Each class has two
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
  jr nz,noFit    ; The wrong kind: no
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
  jr nz,noFit    ; The wrong code.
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

.tab:     DW    fitHl
  DW fitRrp      ; C_RRP.
  DW fitCc       ; C_CC.
  DW fitCc4      ; C_CC4.
  DW fitMhl      ; C_MHLX.
  DW fitR8c      ; C_R8C.
  DW fitN        ; C_N.
  DW fitNn       ; C_NN.
  DW fitMnn      ; C_MNN.
  DW fitPn       ; C_PN.
  DW fitE        ; C_E.
  DW fitBit      ; C_BIT.
  DW fitRst      ; C_RST.
  DW fitIm0      ; C_IM0.
  DW fitIm1      ; C_IM1.
  DW fitIm2      ; C_IM2.

; noFit is the shared exit for an
; operand that does not fit.

noFit:
  scf
  ret

; fitOk0 is the shared exit for one that
; fits with no code to place.

fitOk0:
  xor a
  ret

; fitHl accepts HL itself, not IX or IY.

fitHl:

; An index pair has a prefix.

  ld a,(ix+OIXP)
  or a           ; Not zero: IX or IY.
  jr nz,noFit
  ld a,(ix+OKND)
  cp K_RR
  jr nz,noFit    ; Only a register pair
                 ; qualifies.
  ld a,(ix+OCODE)
  cp 2           ; HL has pair code 2.
  jr nz,noFit    ; Any other pair cannot
                 ; be used here.
  jr fitOk0

; fitRrp accepts the pairs of PUSH and
; POP: BC, DE, HL, IX, IY and AF.

fitRrp:
  ld a,(ix+OKND)
  cp K_AF        ; AF is taken before
                 ; the pairs.
  jr z,.af       ; AF sits where SP
                 ; would be, code 3.
  cp K_RR
  jr nz,noFit    ; Only a register pair
                 ; qualifies.
  ld a,(ix+OCODE)
  cp 3           ; SP has code 3.
  jr z,noFit     ; SP has no PUSH.
  or a           ; Carry clear says the
                 ; operand fits.
  ret

.af:
  ld a,3
  or a           ; Carry clear says the
                 ; operand fits.
  ret

; fitCc accepts a condition. C is read
; as a register by word, so the register
; with code 1 also counts, as
; condition 3.

fitCc:
  ld a,(ix+OKND)
  cp K_CC        ; NZ, Z, NC and the
                 ; rest.
  jr z,.cc
  cp K_R8
  jr nz,noFit    ; Not a register
                 ; either.
  ld a,(ix+OCODE)
  dec a          ; Register C's code is
                 ; 1.
  jr nz,noFit    ; Any other register is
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

; fitCc4 accepts the four conditions JR
; has, those with codes below 4.

fitCc4:
  call fitCc
  ret c          ; Not a condition.
  cp 4           ; Carry for 0 to 3.
  ccf            ; CP gives carry for a
                 ; good code; invert it.
  ret            ; Now carry means no
                 ; fit.

; fitMhl accepts the operand of JP (HL).
; (IX) qualifies only when written with
; no displacement at all, so (IX+0) is
; rejected here.

fitMhl:
  ld a,(ix+OKND)
  cp K_R8        ; Only byte operands
                 ; qualify here.
  jr nz,noFit
  ld a,(ix+OCODE)
  cp 6           ; (HL) or an indexed
                 ; form of it.
  jr nz,noFit    ; Any other register
                 ; cannot be indexed.

; Is it indexed?

  ld a,(ix+OIXP)
  or a
  jr z,fitOk0    ; No index: plain (HL)
                 ; fits as it is.

; OBARE marks the form with no
; displacement.

  ld a,(ix+OBARE)
  or a
  jr z,noFit     ; (IX+d) is refused for
                 ; JP.
  jr fitOk0

; fitR8c accepts a byte register other
; than (HL) for IN r,(C) and OUT (C),r.

fitR8c:
  ld a,(ix+OKND)
  cp K_R8        ; Only byte operands
                 ; qualify here.
  jr nz,noFit
  ld a,(ix+OCODE)
  cp 6
  jr z,noFit     ; (HL) is refused.
  or a
  ret            ; Carry clear says the
                 ; operand fits.

; fitN accepts a byte immediate.

fitN:
  ld a,(ix+OKND)
  cp K_NUM       ; This class takes a
                 ; number, not a
                 ; register.
  jp nz,noFit

; byteQ accepts a value that fits a
; byte. A forward value is checked at
; its patch. The range is 0 to 255, so
; -1 does not fit.

byteQ:
  bit 7,(ix+OVK)
  jp nz,fitOk0   ; A forward value fits
                 ; for now.

; Negative values all have a high byte.

  ld a,(ix+OVAL+1)
  or a
  jp nz,noFit    ; Not zero: not a byte.
  jp fitOk0      ; It fits, with nothing
                 ; to place.

; fitNn accepts a word immediate,
; already in range from expr.

fitNn:
  ld a,(ix+OKND)
  cp K_NUM       ; This class takes a
                 ; number, not a
                 ; register.
  jp nz,noFit
  jp fitOk0      ; It fits, with nothing
                 ; to place.

; fitMnn accepts a bracketed address.

fitMnn:
  ld a,(ix+OKND)
  cp K_MEM       ; This class takes a
                 ; bracketed value.
  jp nz,noFit
  jp fitOk0      ; It fits, with nothing
                 ; to place.

; fitPn accepts a bracketed port, which
; must fit a byte.

fitPn:
  ld a,(ix+OKND)
  cp K_MEM       ; This class takes a
                 ; bracketed value.
  jp nz,noFit
  jr byteQ       ; The rest is as for a
                 ; byte.

; fitE accepts a relative target; relFld
; checks its reach.

fitE:
  jr fitNn       ; As for a word.

; knownN requires a number known now, in
; 0 to 255, for a bit, restart or mode:
; these go in the opcode, so a forward
; value cannot wait. In a driver the
; value must be absolute too. Returns A
; the value, or carry. Changes D.

knownN:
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

; fitBit accepts a bit number, 0 to 7,
; and places it.

fitBit:
  call knownN
  ret c          ; Carry came back: this
                 ; form cannot apply.
  cp 8           ; Carry for 0 to 7.
  ccf            ; Now carry means no
                 ; fit.
  ret

; fitRst accepts a restart: 0 to 56 by
; eights. Its code is the address
; over 8.

fitRst:
  call knownN
  ret c          ; Carry came back: this
                 ; form cannot apply.
  cp 57          ; Above 56 is no
                 ; restart.
  jp nc,noFit
  ld d,a
  and 7          ; Multiples of eight
                 ; only.
  jp nz,noFit    ; Not a multiple of 8.
  ld a,d
  rrca           ; Three shifts divide
                 ; by 8.
  rrca
  rrca
  or a           ; Carry clear says the
                 ; operand fits.
  ret

; fitIm0, fitIm1 and fitIm2 accept the
; one value each IM form takes.

fitIm0:
  ld e,0         ; Mode 0.
  jr fitIm

; fitIm1 is IM 1's test.

fitIm1:
  ld e,1         ; Mode 1.
  jr fitIm

; fitIm2 is IM 2's test.

fitIm2:
  ld e,2         ; Mode 2.

; fitIm compares a known number with the
; mode in E.

fitIm:
  call knownN
  ret c          ; Carry came back: this
                 ; form cannot apply.
  cp e           ; The one value this
                 ; form takes.
  jp nz,noFit
  jp fitOk0      ; Fits, and nothing to
                 ; place.
