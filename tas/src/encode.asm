; Instruction assembly parses the
; operands into two records. It emits
; the first matching form from the
; mnemonic's table entry.

; DOINS assembles an instruction. Takes
; DE at the entry's form count and HL at
; the operands. Tries each form in
; order. No matching form produces an
; error at the mnemonic. Goes on to
; ENCODE, which ends the statement.

DOINS:
  ld (FORMP),de  ; The entry waits while
                 ; the operands are
                 ; parsed.
  xor a          ; Kind 0 is the one an
                 ; absent operand fits.

; The first operand's kind starts
; as none.

  ld (OP1+OKND),a

; So does the second's.

  ld (OP2+OKND),a

; Register codes start at 0.

  ld (OP1+OCODE),a
  ld (OP2+OCODE),a

; Neither operand has an index
; prefix yet.

  ld (OP1+OIXP),a
  ld (OP2+OIXP),a
  call SKIPB
  call EOLQ      ; An instruction may
                 ; have no operands.
  jr z,.match    ; None: go straight to
                 ; the forms.
  cp '\\'        ; Nor before a
                 ; backslash.
  jr z,.match
  ld ix,OP1      ; OPER fills the record
                 ; at IX.
  call OPER
  call SKIPB
  cp ','         ; A comma means a
                 ; second operand.
  jr nz,.match   ; One operand; a third
                 ; fails at STMTEND.
  inc hl         ; Past the comma.
  ld ix,OP2      ; The second operand's
                 ; record.
  call OPER

.match:
  xor a          ; Debug kind 0: this
                 ; line's bytes are
                 ; code.
  call DBGITEM
  ld (SRCP),hl   ; The source waits: HL
                 ; walks the forms now.

; B takes the first operand's prefix.

  ld a,(OP1+OIXP)
  ld b,a

; C takes the second's.

  ld a,(OP2+OIXP)
  ld c,a
  or b           ; A is non-zero if
                 ; either has a prefix.
  ld (IXP),a     ; The prefix the
                 ; emitted bytes will
                 ; use.

; IX beside IY or plain HL is
; refused now.

  call nz,IXPAIR
  ld hl,(FORMP)  ; The mnemonic's table
                 ; entry.
  ld b,(hl)      ; B counts its forms.
  inc hl         ; HL at the first
                 ; form's class byte.

.form:
  push bc        ; The count waits while
                 ; this form is tried.
  ld a,(hl)      ; The first class byte.
  and $1F        ; Its low five bits are
                 ; the class.
  ld ix,OP1      ; The first operand
                 ; against that class.
  call FITS      ; Carry: this operand
                 ; does not fit.
  jr c,.nofit    ; Try the next form.
  ld (K1),a      ; The code FITS
                 ; returned, for the
                 ; opcode.
  inc hl         ; Look at the second
                 ; class byte.
  ld a,(hl)
  dec hl         ; HL stays at the
                 ; form's start.
  and $1F        ; The second operand's
                 ; class.
  ld ix,OP2      ; An absent operand
                 ; fits the class for
                 ; none.
  call FITS      ; Carry: this operand
                 ; does not fit.
  jr c,.nofit    ; Try the next form.
  ld (K2),a      ; The second code, for
                 ; the opcode.
  and 6          ; Only codes 6 and 7
                 ; leave 6 here.
  cp 6           ; Code 6 is (HL), and
                 ; code 7 is A.
  jr nz,.cand    ; Any other second code
                 ; cannot be (HL).
  call HALTQ     ; Carry: both operands
                 ; are (HL).
  jr c,.nofit    ; LD (HL),(HL) would be
                 ; HALT's opcode.

.cand:
  ld a,(IXP)     ; The usual case has no
                 ; index register.
  or a
  jr z,ENCODE    ; No prefix: this form
                 ; is taken.
  call IXFORM    ; Some forms have no
                 ; indexed version.
  jr nc,ENCODE   ; No carry: this form
                 ; is taken.

.nofit:
  inc hl         ; Step over the form's
                 ; three bytes.
  inc hl
  inc hl
  pop bc         ; The form count again.
  djnz .form     ; Each form in turn.
  jp ERFORM      ; No form fits: the
                 ; operands are invalid.

; IXPAIR checks an instruction with an
; index register. Takes B and C the two
; operands' prefixes, at least one not
; zero. IX with IY, or an index register
; beside plain HL or (HL), is an error.
; Changes A and HL.

IXPAIR:
  ld a,b         ; The first operand's
                 ; prefix.
  or a
  jr z,.other    ; None: only the second
                 ; has one.
  ld a,c         ; The second operand's
                 ; prefix.
  or a
  jr z,.other    ; None: only the first
                 ; has one.
  cp b           ; Two prefixes must be
                 ; the same register.
  jp nz,ERFORM   ; IX beside IY.
  ret            ; The same prefix twice
                 ; is allowed.

.other:
  ld a,b         ; Which operand has no
                 ; prefix?
  or a
  ld hl,OP2      ; The first has one:
                 ; the second is plain.
  jr nz,.chk
  ld hl,OP1      ; The first has none:
                 ; it is the plain one.

.chk:
  ld a,(hl)      ; The plain operand's
                 ; kind.
  inc hl         ; HL at its code.
  cp K_R8
  jr nz,.rr      ; Not a byte operand:
                 ; it may be a pair.
  ld a,(hl)      ; The register's code.
  cp 6           ; Code 6 is (HL).
  jp z,ERFORM    ; (HL) cannot stand
                 ; beside an index
                 ; register.
  ret            ; Any other byte
                 ; register is allowed.

.rr:
  cp K_RR
  ret nz         ; Kinds other than
                 ; pairs are allowed.
  ld a,(hl)      ; The pair's code.
  cp 2           ; Code 2 is HL.
  jp z,ERFORM    ; HL cannot stand
                 ; beside an index
                 ; register.
  ret            ; Any other pair is
                 ; allowed.

; HALTQ returns carry if both operands
; are (HL) or the indexed form of it,
; the one LD pair that has no
; instruction. K2 is known to be 6 or 7.
; Keeps HL.

HALTQ:
  ld a,(K2)      ; The second operand's
                 ; code.
  cp 6           ; 6 is (HL) and 7 is A.
  jr nz,.no      ; The second operand is
                 ; not (HL).
  ld a,(K1)      ; The first operand's
                 ; code.
  cp 6           ; Again 6 is (HL).
  jr nz,.no      ; The first operand is
                 ; not (HL).

; Code 6 means (HL) only for a
; byte operand.

  ld a,(OP1+OKND)
  cp K_R8
  jr nz,.no      ; The first is some
                 ; other kind.

; The same for the second operand.

  ld a,(OP2+OKND)
  cp K_R8
  jr nz,.no      ; The second is some
                 ; other kind.
  scf            ; Carry: this form is
                 ; refused.
  ret

.no:
  or a           ; No carry: this form
                 ; may stand.
  ret

; IXFORM returns carry if the form at HL
; cannot take an index register: any
; with (C), and any with an ED prefix.
; Keeps HL.

IXFORM:
  ld a,(hl)      ; The first class byte.
  and $1F        ; The first operand's
                 ; class.
  cp C_MC        ; (C) has no indexed
                 ; form.
  jr z,.no
  inc hl         ; Look at the second
                 ; class byte.
  ld a,(hl)
  dec hl         ; HL stays at the
                 ; form's start.
  rlca           ; Bit 7 of this byte
                 ; means ED: it goes to
                 ; carry.
  jr c,.no       ; ED forms have no
                 ; indexed version.
  rrca           ; The byte comes back,
                 ; for its class.
  and $1F        ; The second operand's
                 ; class.
  cp C_MC        ; (C) has no indexed
                 ; form here either.
  jr z,.no
  or a           ; No carry: the form
                 ; can be indexed.
  ret

.no:
  scf            ; Carry: the form is
                 ; skipped.
  ret

; ENCODE emits the form at HL, with the
; operand codes in K1 and K2. It places
; those codes in the opcode, then writes
; any prefix, the opcode and the fields
; in Z80 order, and ends the statement.
; It loads the class bytes into B and C.

ENCODE:
  pop bc         ; Drop the form count:
                 ; this form is taken.
  ld b,(hl)      ; B is the first class
                 ; byte.
  inc hl
  ld c,(hl)      ; C is the second.
  inc hl
  ld d,(hl)      ; D is the opcode so
                 ; far.
  ld a,b         ; The field routines
                 ; read the classes
                 ; later.
  ld (FORM1),a
  ld a,c
  ld (FORM2),a
  ld a,(K1)      ; The first operand's
                 ; code.
  ld e,b         ; E's bits 5-6 say
                 ; where it goes.
  call PLACE     ; A is the code,
                 ; shifted to its place.
  or d           ; Merged into the
                 ; opcode.
  ld d,a
  ld a,(K2)      ; The second operand's
                 ; code.
  ld e,c         ; Its place comes from
                 ; the second class
                 ; byte.
  call PLACE     ; A is that code in its
                 ; place.
  or d           ; Merged in too.
  ld d,a         ; D is the whole
                 ; opcode.
  ld hl,(PTR)    ; Emission starts at
                 ; the cursor.
  ld a,(IXP)     ; Any index prefix
                 ; comes first of all.
  or a
  jr z,.nopfx    ; A plain instruction
                 ; has no prefix.
  ld (hl),a      ; The DDh or FDh.
  inc hl

.nopfx:
  bit 7,b        ; Bit 7 of the first
                 ; class byte means CB.
  jr z,.notcb    ; Not the CB group.
  ld (hl),$CB
  inc hl
  ld (PTR),hl    ; The cursor passes the
                 ; prefix and CB.
  push de        ; D keeps the opcode
                 ; over DISP.
  call DISP      ; In the CB group the
                 ; displacement comes
                 ; first.
  pop de         ; D is the opcode
                 ; again.
  ld hl,(PTR)    ; The opcode goes after
                 ; the displacement.
  ld (hl),d
  inc hl
  ld (PTR),hl    ; The cursor passes the
                 ; opcode.
  jr .imm

.notcb:
  bit 7,c        ; Bit 7 of the second
                 ; class byte means ED.
  jr z,.plain    ; Not the ED group
                 ; either.
  ld (hl),$ED
  inc hl

.plain:
  ld (hl),d      ; The opcode.
  inc hl
  ld (PTR),hl    ; The cursor passes the
                 ; bytes so far.
  call DISP      ; Any displacement
                 ; follows the opcode.

.imm:
  ld ix,OP1      ; Immediate fields
                 ; follow in operand
                 ; order.
  ld a,(FORM1)
  call IMMED     ; The first operand's
                 ; field, if it has one.
  ld ix,OP2      ; The second operand.
  ld a,(FORM2)
  call IMMED     ; Its field, if it has
                 ; one.
  ld hl,(SRCP)   ; Restore the source
                 ; pointer from SRCP.
  jp STMTEND     ; Only a comment may
                 ; follow.

; PLACE shifts a code to its place in
; the opcode. Takes A the code and E a
; form byte, whose bits 5-6 say 0 none,
; 1 bits 0-2, 2 bits 3-5, 3 bits 4-5.
; Returns A. A place of 0 goes with a
; code of 0. Changes H.

PLACE:
  ld h,a         ; H keeps the code.
  ld a,e
  rlca           ; Three rotates bring
                 ; bits 5-6 down to 0-1.
  rlca
  rlca
  and 3          ; A is the place.
  cp 2           ; Places 0 and 1 need
                 ; no shift.
  ld a,h         ; The code again; LD
                 ; keeps the carry.
  ret c          ; Carry: the code goes
                 ; in unshifted.
  add a,a        ; Three doublings put
                 ; it at bits 3-5.
  add a,a
  add a,a
  bit 5,e        ; Bit 5 of the form
                 ; byte is set for place
                 ; 3.
  ret z          ; Place 2 stops at bits
                 ; 3-5.
  add a,a        ; One more doubling:
                 ; bits 4-5 for place 3.
  ret

; DISP emits the displacement of an
; indexed operand at the cursor, known
; or pending. JP (IX) and instructions
; on IX itself have none. Advances
; the cursor.

DISP:
  ld a,(IXP)     ; The instruction's
                 ; index prefix.
  or a
  ret z          ; No index register: no
                 ; displacement.
  ld ix,OP1      ; Try the first
                 ; operand.
  ld a,(FORM1)
  and $1F        ; Its class.
  cp C_MHLX      ; JP (IX) is indexed
                 ; with no displacement.
  ret z          ; So it has no byte
                 ; here.
  call .isidx    ; Z: the first operand
                 ; is the indexed one.
  jr z,.got
  ld ix,OP2      ; Otherwise try the
                 ; second.
  call .isidx
  ret nz         ; INC IX and the like:
                 ; a pair, no
                 ; displacement.

.got:
  ld de,(PTR)    ; DE is where the
                 ; displacement byte
                 ; lands.

; Bit 7 of the kind: a forward value.

  bit 7,(ix+OVK)
  jr nz,.fwd
  ld l,(ix+OVAL)

; HL is the displacement.

  ld h,(ix+OVAL+1)
  ld a,l
  rlca           ; Bit 7 of the low byte
                 ; goes to carry.
  sbc a,a        ; A is that bit
                 ; repeated: 00h or FFh.
  cp h           ; A signed byte's high
                 ; byte is just that.
  jp nz,ERRNG    ; It does not fit a
                 ; signed byte.
  ld a,l
  ld (de),a      ; The low byte is the
                 ; field.
  ld a,FK_DISP   ; The kind of field,
                 ; for a driver's rule.
  ld b,(ix+OVK)  ; B is the value's
                 ; kind.
  inc b
  dec b          ; Z if absolute.
  call nz,MARKF  ; A driver refuses a
                 ; relocatable here.
  jr .next

.fwd:
  ld a,(ix+OVK)

; The value's LOW and HIGH bits.

  and VK_LOW+VK_HI
  jp nz,ERKNOW   ; A forward LOW or HIGH
                 ; is no displacement.
  xor a          ; A zero waits in the
                 ; field.
  ld (de),a
  ld a,FK_DISP
  call PENDOP    ; It joins the symbol's
                 ; pending chain.

.next:
  ld hl,(PTR)    ; The cursor is read
                 ; afresh: a slide moves
                 ; it.
  inc hl         ; It passes the
                 ; displacement.
  ld (PTR),hl
  ret

.isidx:

; An indexed operand is a byte operand.

  ld a,(ix+OKND)
  cp K_R8
  ret nz         ; Not a byte operand:
                 ; NZ.

; And it has a prefix.

  ld a,(ix+OIXP)
  or a
  jr z,.not      ; No prefix: a plain
                 ; register.
  cp a           ; Sets Z: this is the
                 ; indexed operand.
  ret

.not:
  or 1           ; Clears Z: it is not.
  ret

; ADV1 moves the cursor past a
; one-byte field.

ADV1:
  ld hl,(PTR)
  inc hl
  ld (PTR),hl
  ret

; IMMED emits operand IX's value field,
; if its class has one. Takes A a form
; byte. Classes C_N to C_E are
; contiguous and are the only ones with
; a field.

IMMED:
  and $1F        ; The class.
  sub C_N        ; Value classes count
                 ; from zero.
  ret c          ; Below C_N: no field.
  cp C_E-C_N+1   ; Classes past C_E have
                 ; no field here.
  ret nc
  ld de,(PTR)    ; DE at the field.
  cp C_E-C_N     ; C_E is a relative
                 ; target.
  jr z,RELFLD
  dec a          ; Class 1 is C_NN.
  jr z,.word     ; A word field.
  dec a          ; Class 2 is C_MNN.
  jr z,.word     ; A word field too.

; C_N and C_PN are left: byte fields.

  bit 7,(ix+OVK)
  jr nz,.bfwd    ; A forward value waits
                 ; in a pending entry.

; FITS has checked the byte range.

  ld a,(ix+OVAL)
  ld (de),a      ; The field gets the
                 ; byte.
  ld a,FK_BYTE   ; The kind of field,
                 ; for a driver's rule.
  ld b,(ix+OVK)  ; B is the value's
                 ; kind.
  inc b
  dec b          ; Z if absolute.
  call nz,MARKF  ; A driver may mark
                 ; this byte.
  jr ADV1        ; The cursor passes the
                 ; byte.

.bfwd:
  xor a          ; A zero waits in the
                 ; field.
  ld (de),a
  ld a,FK_BYTE   ; The field's kind
                 ; unless LOW or HIGH.
  call PENDT     ; It joins the symbol's
                 ; pending chain.
  jr ADV1        ; The cursor passes the
                 ; byte.

.word:

; Bit 7 of the kind: a forward value.

  bit 7,(ix+OVK)
  jr nz,.wfwd    ; A forward value waits
                 ; in a pending entry.

; The low byte first, as the Z80
; reads it.

  ld a,(ix+OVAL)
  ld (de),a
  inc de         ; The high byte
                 ; follows.
  ld a,(ix+OVAL+1)
  ld (de),a
  dec de         ; DE back at the field
                 ; for a driver's mark.
  ld a,FK_WORD   ; The kind of field,
                 ; for a driver's rule.
  ld b,(ix+OVK)  ; B is the value's
                 ; kind.
  inc b
  dec b          ; Z if absolute.
  call nz,MARKF  ; A driver may mark
                 ; this word.
  jr .adv2       ; The cursor passes the
                 ; word.

.wfwd:
  xor a          ; Two zeros wait in the
                 ; field.
  ld (de),a
  inc de
  ld (de),a
  dec de         ; DE back at the field.
  ld a,FK_WORD   ; The field's kind
                 ; unless LOW or HIGH.
  call PENDT     ; It joins the symbol's
                 ; pending chain.

.adv2:
  ld hl,(PTR)    ; The cursor is read
                 ; afresh: a slide moves
                 ; it.
  inc hl         ; It passes the word.
  inc hl
  ld (PTR),hl
  ret

; RELFLD emits a relative field at DE
; for operand IX. A known target becomes
; a distance from the address after the
; field; a forward one waits, and cannot
; be LOW or HIGH. Advances the cursor.

RELFLD:

; Bit 7 of the kind: a forward target.

  bit 7,(ix+OVK)
  jr nz,.fwd
  ld l,(ix+OVAL)

; HL is the target address.

  ld h,(ix+OVAL+1)
  push de        ; The field waits.
  push hl        ; The target waits.
  call HERE      ; DE is the field's own
                 ; address.
  pop hl
  inc de         ; A jump counts from
                 ; the byte after it.
  or a
  sbc hl,de      ; HL is the distance.
  pop de         ; DE is the field
                 ; again.
  ld a,l
  rlca           ; Bit 7 of the low byte
                 ; goes to carry.
  sbc a,a        ; A is that bit
                 ; repeated: 00h or FFh.
  cp h           ; A signed byte's high
                 ; byte is just that.
  jp nz,ERFAR    ; The target is out of
                 ; range.
  ld a,l
  ld (de),a      ; The distance is the
                 ; field.
  ld a,FK_REL    ; The kind of field,
                 ; for a driver's rule.
  ld b,(ix+OVK)  ; B is the target's
                 ; kind.
  call MARKF     ; A driver requires a
                 ; relocatable target.
  jp ADV1        ; The cursor passes the
                 ; byte.

.fwd:
  ld a,(ix+OVK)

; The value's LOW and HIGH bits.

  and VK_LOW+VK_HI
  jp nz,ERKNOW   ; A forward LOW or HIGH
                 ; is no jump target.
  xor a          ; A zero waits in the
                 ; field.
  ld (de),a
  ld a,FK_REL
  call PENDOP    ; It joins the symbol's
                 ; pending chain.
  jp ADV1        ; The cursor passes the
                 ; byte.

; PENDT queues a pending reference for a
; field of operand IX. Takes A the
; field's kind if plain and DE the
; field; LOW(F) or HIGH(F) replaces
; the kind.

PENDT:
  ld c,a         ; C keeps the plain
                 ; kind.
  ld a,(ix+OVK)

; The value's LOW and HIGH bits.

  and VK_LOW+VK_HI
  jr z,.plain    ; Neither: the plain
                 ; kind stands.
  ld c,FK_LOW    ; LOW's field kind, if
                 ; it was LOW.
  and VK_LOW     ; Its bit tells the two
                 ; apart.
  jr nz,.plain   ; It was LOW.
  ld c,FK_HIGH   ; HIGH's field kind.

.plain:
  ld a,c         ; A is the field's
                 ; kind.

; PENDOP queues a reference with A the
; field kind, DE the field, IX the
; operand. Driver mode requires an
; absolute addend. Goes on to PENDH.

PENDOP:
  push af        ; The field's kind
                 ; waits.
  ld a,(ix+OVK)
  and 3          ; The addend's kind, in
                 ; the low two bits.
  call ABSQ      ; Refused in a driver
                 ; unless absolute.
  pop af
  ld l,(ix+OSYM)

; HL is the symbol the field waits on.

  ld h,(ix+OSYM+1)

; C is the addend, for the patch.

  ld c,(ix+OVAL)

; B is the column, for an error at
; the patch.

  ld b,(ix+OCOL)
  jp PENDH       ; PENDH queues it.
