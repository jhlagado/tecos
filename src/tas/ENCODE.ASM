; Instructions: the operands are parsed into two records, the first form in the
; mnemonic's table entry that they fit is taken, and its bytes are emitted.

; DOINS assembles an instruction. Takes DE at the entry's form count and HL at
; the operands. Tries each form in order; none fitting is an error reported at
; the mnemonic. Goes on to ENCODE, which ends the statement.
DOINS:	LD	(FORMP),DE	; The entry waits while the operands are parsed.
	XOR	A		; Kind 0 is the one an absent operand fits.
	LD	(OP1+OKND),A	; The first operand's kind starts as none.
	LD	(OP2+OKND),A	; So does the second's.
	LD	(OP1+OCODE),A	; Register codes start at 0.
	LD	(OP2+OCODE),A
	LD	(OP1+OIXP),A	; Neither operand has an index prefix yet.
	LD	(OP2+OIXP),A
	CALL	SKIPB
	CALL	EOLQ		; An instruction may have no operands.
	JR	Z,.match	; None: go straight to the forms.
	LD	IX,OP1		; OPER fills the record at IX.
	CALL	OPER
	CALL	SKIPB
	CP	','		; A comma means a second operand.
	JR	NZ,.match	; One operand; a third fails at STMTEND.
	INC	HL		; Past the comma.
	LD	IX,OP2		; The second operand's record.
	CALL	OPER
.match:	XOR	A		; Debug kind 0: this line's bytes are code.
	CALL	DBGITEM
	LD	(SRCP),HL	; The source waits: HL walks the forms now.
	LD	A,(OP1+OIXP)	; B takes the first operand's prefix.
	LD	B,A
	LD	A,(OP2+OIXP)	; C takes the second's.
	LD	C,A
	OR	B		; A is non-zero if either has a prefix.
	LD	(IXP),A		; The prefix the emitted bytes will use.
	CALL	NZ,IXPAIR	; IX beside IY or plain HL is refused now.
	LD	HL,(FORMP)	; The mnemonic's table entry.
	LD	B,(HL)		; B counts its forms.
	INC	HL		; HL at the first form's class byte.
.form:	PUSH	BC		; The count waits while this form is tried.
	LD	A,(HL)		; The first class byte.
	AND	$1F		; Its low five bits are the class.
	LD	IX,OP1		; The first operand against that class.
	CALL	FITS		; Carry: this operand does not fit.
	JR	C,.nofit	; Try the next form.
	LD	(K1),A		; The code FITS returned, for the opcode.
	INC	HL		; Look at the second class byte.
	LD	A,(HL)
	DEC	HL		; HL stays at the form's start.
	AND	$1F		; The second operand's class.
	LD	IX,OP2		; An absent operand fits the class for none.
	CALL	FITS		; Carry: this operand does not fit.
	JR	C,.nofit	; Try the next form.
	LD	(K2),A		; The second code, for the opcode.
	AND	6		; Only codes 6 and 7 leave 6 here.
	CP	6		; Code 6 is (HL), and code 7 is A.
	JR	NZ,.cand	; Any other second code cannot be (HL).
	CALL	HALTQ		; Carry: both operands are (HL).
	JR	C,.nofit	; LD (HL),(HL) would be HALT's opcode.
.cand:	LD	A,(IXP)		; The usual case has no index register.
	OR	A
	JR	Z,ENCODE	; No prefix: this form is taken.
	CALL	IXFORM		; Some forms have no indexed version.
	JR	NC,ENCODE	; No carry: this form is taken.
.nofit:	INC	HL		; Step over the form's three bytes.
	INC	HL
	INC	HL
	POP	BC		; The form count again.
	DJNZ	.form		; Each form in turn.
	JP	ERFORM		; No form fits: the operands are invalid.

; IXPAIR checks an instruction with an index register. Takes B and C the two
; operands' prefixes, at least one not zero. IX with IY, or an index register
; beside plain HL or (HL), is an error. Changes A and HL.
IXPAIR:	LD	A,B		; The first operand's prefix.
	OR	A
	JR	Z,.other	; None: only the second has one.
	LD	A,C		; The second operand's prefix.
	OR	A
	JR	Z,.other	; None: only the first has one.
	CP	B		; Two prefixes must be the same register.
	JP	NZ,ERFORM	; IX beside IY.
	RET			; The same prefix twice is allowed.
.other:	LD	A,B		; Which operand has no prefix?
	OR	A
	LD	HL,OP2		; The first has one: the second is plain.
	JR	NZ,.chk
	LD	HL,OP1		; The first has none: it is the plain one.
.chk:	LD	A,(HL)		; The plain operand's kind.
	INC	HL		; HL at its code.
	CP	K_R8
	JR	NZ,.rr		; Not a byte operand: it may be a pair.
	LD	A,(HL)		; The register's code.
	CP	6		; Code 6 is (HL).
	JP	Z,ERFORM	; (HL) cannot stand beside an index register.
	RET			; Any other byte register is allowed.
.rr:	CP	K_RR
	RET	NZ		; Kinds other than pairs are allowed.
	LD	A,(HL)		; The pair's code.
	CP	2		; Code 2 is HL.
	JP	Z,ERFORM	; HL cannot stand beside an index register.
	RET			; Any other pair is allowed.

; HALTQ returns carry if both operands are (HL) or the indexed form of it, the
; one LD pair that has no instruction. K2 is known to be 6 or 7. Keeps HL.
HALTQ:	LD	A,(K2)		; The second operand's code.
	CP	6		; 6 is (HL) and 7 is A.
	JR	NZ,.no		; The second operand is not (HL).
	LD	A,(K1)		; The first operand's code.
	CP	6		; Again 6 is (HL).
	JR	NZ,.no		; The first operand is not (HL).
	LD	A,(OP1+OKND)	; Code 6 means (HL) only for a byte operand.
	CP	K_R8
	JR	NZ,.no		; The first is some other kind.
	LD	A,(OP2+OKND)	; The same for the second operand.
	CP	K_R8
	JR	NZ,.no		; The second is some other kind.
	SCF			; Carry: this form is refused.
	RET
.no:	OR	A		; No carry: this form may stand.
	RET

; IXFORM returns carry if the form at HL cannot take an index register: any
; with (C), and any with an ED prefix. Keeps HL.
IXFORM:	LD	A,(HL)		; The first class byte.
	AND	$1F		; The first operand's class.
	CP	C_MC		; (C) has no indexed form.
	JR	Z,.no
	INC	HL		; Look at the second class byte.
	LD	A,(HL)
	DEC	HL		; HL stays at the form's start.
	RLCA			; Bit 7 of this byte means ED: it goes to carry.
	JR	C,.no		; ED forms have no indexed version.
	RRCA			; The byte comes back, for its class.
	AND	$1F		; The second operand's class.
	CP	C_MC		; (C) has no indexed form here either.
	JR	Z,.no
	OR	A		; No carry: the form can be indexed.
	RET
.no:	SCF			; Carry: the form is skipped.
	RET

; ENCODE emits the form at HL, with the operand codes in K1 and K2. It places
; those codes in the opcode, then writes any prefix, the opcode and the fields
; in Z80 order, and ends the statement. BC holds the two class bytes.
ENCODE:	POP	BC		; Drop the form count: this form is taken.
	LD	B,(HL)		; B is the first class byte.
	INC	HL
	LD	C,(HL)		; C is the second.
	INC	HL
	LD	D,(HL)		; D is the opcode so far.
	LD	A,B		; The field routines read the classes later.
	LD	(FORM1),A
	LD	A,C
	LD	(FORM2),A
	LD	A,(K1)		; The first operand's code.
	LD	E,B		; E's bits 5-6 say where it goes.
	CALL	PLACE		; A is the code, shifted to its place.
	OR	D		; Merged into the opcode.
	LD	D,A
	LD	A,(K2)		; The second operand's code.
	LD	E,C		; Its place comes from the second class byte.
	CALL	PLACE		; A is that code in its place.
	OR	D		; Merged in too.
	LD	D,A		; D is the whole opcode.
	LD	HL,(PTR)	; Emission starts at the cursor.
	LD	A,(IXP)		; Any index prefix comes first of all.
	OR	A
	JR	Z,.nopfx	; A plain instruction has no prefix.
	LD	(HL),A		; The DDh or FDh.
	INC	HL
.nopfx:	BIT	7,B		; Bit 7 of the first class byte means CB.
	JR	Z,.notcb	; Not the CB group.
	LD	(HL),$CB
	INC	HL
	LD	(PTR),HL	; The cursor passes the prefix and CB.
	PUSH	DE		; D keeps the opcode over DISP.
	CALL	DISP		; In the CB group the displacement comes first.
	POP	DE		; D is the opcode again.
	LD	HL,(PTR)	; The opcode goes after the displacement.
	LD	(HL),D
	INC	HL
	LD	(PTR),HL	; The cursor passes the opcode.
	JR	.imm
.notcb:	BIT	7,C		; Bit 7 of the second class byte means ED.
	JR	Z,.plain	; Not the ED group either.
	LD	(HL),$ED
	INC	HL
.plain:	LD	(HL),D		; The opcode.
	INC	HL
	LD	(PTR),HL	; The cursor passes the bytes so far.
	CALL	DISP		; Any displacement follows the opcode.
.imm:	LD	IX,OP1		; Immediate fields follow in operand order.
	LD	A,(FORM1)
	CALL	IMMED		; The first operand's field, if it has one.
	LD	IX,OP2		; The second operand.
	LD	A,(FORM2)
	CALL	IMMED		; Its field, if it has one.
	LD	HL,(SRCP)	; The source pointer comes back.
	JP	STMTEND		; Only a comment may follow.

; PLACE shifts a code to its place in the opcode. Takes A the code and E a form
; byte, whose bits 5-6 say 0 none, 1 bits 0-2, 2 bits 3-5, 3 bits 4-5.
; Returns A. A place of 0 goes with a code of 0. Changes H.
PLACE:	LD	H,A		; H keeps the code.
	LD	A,E
	RLCA			; Three rotates bring bits 5-6 down to 0-1.
	RLCA
	RLCA
	AND	3		; A is the place.
	CP	2		; Places 0 and 1 need no shift.
	LD	A,H		; The code again; LD keeps the carry.
	RET	C		; Carry: the code goes in unshifted.
	ADD	A,A		; Three doublings put it at bits 3-5.
	ADD	A,A
	ADD	A,A
	BIT	5,E		; Bit 5 of the form byte is set for place 3.
	RET	Z		; Place 2 stops at bits 3-5.
	ADD	A,A		; One more doubling: bits 4-5 for place 3.
	RET

; DISP emits the displacement of an indexed operand at the cursor, known or
; pending. JP (IX) and instructions on IX itself have none. Advances the cursor.
DISP:	LD	A,(IXP)		; The instruction's index prefix.
	OR	A
	RET	Z		; No index register: no displacement.
	LD	IX,OP1		; Try the first operand.
	LD	A,(FORM1)
	AND	$1F		; Its class.
	CP	C_MHLX		; JP (IX) is indexed with no displacement.
	RET	Z		; So it has no byte here.
	CALL	.isidx		; Z: the first operand is the indexed one.
	JR	Z,.got
	LD	IX,OP2		; Otherwise try the second.
	CALL	.isidx
	RET	NZ		; INC IX and the like: a pair, no displacement.
.got:	LD	DE,(PTR)	; DE is where the displacement byte lands.
	BIT	7,(IX+OVK)	; Bit 7 of the kind: a forward value.
	JR	NZ,.fwd
	LD	L,(IX+OVAL)
	LD	H,(IX+OVAL+1)	; HL is the displacement.
	LD	A,L
	RLCA			; Bit 7 of the low byte goes to carry.
	SBC	A,A		; A is that bit repeated: 00h or FFh.
	CP	H		; A signed byte's high byte is just that.
	JP	NZ,ERRNG	; It does not fit a signed byte.
	LD	A,L
	LD	(DE),A		; The low byte is the field.
	LD	A,FK_DISP	; The kind of field, for a driver's rule.
	LD	B,(IX+OVK)	; B is the value's kind.
	INC	B
	DEC	B		; Z if absolute.
	CALL	NZ,MARKF	; A driver refuses a relocatable here.
	JR	.next
.fwd:	LD	A,(IX+OVK)
	AND	VK_LOW+VK_HI	; The value's LOW and HIGH bits.
	JP	NZ,ERKNOW	; A forward LOW or HIGH is no displacement.
	XOR	A		; A zero waits in the field.
	LD	(DE),A
	LD	A,FK_DISP
	CALL	PENDOP		; It joins the symbol's pending chain.
.next:	LD	HL,(PTR)	; The cursor is read afresh: a slide moves it.
	INC	HL		; It passes the displacement.
	LD	(PTR),HL
	RET
.isidx:	LD	A,(IX+OKND)	; An indexed operand is a byte operand.
	CP	K_R8
	RET	NZ		; Not a byte operand: NZ.
	LD	A,(IX+OIXP)	; And it has a prefix.
	OR	A
	JR	Z,.not		; No prefix: a plain register.
	CP	A		; Sets Z: this is the indexed operand.
	RET
.not:	OR	1		; Clears Z: it is not.
	RET

; ADV1 moves the cursor past a one-byte field.
ADV1:	LD	HL,(PTR)
	INC	HL
	LD	(PTR),HL
	RET

; IMMED emits operand IX's value field, if its class has one. Takes A a form
; byte. Classes C_N to C_E are contiguous and are the only ones with a field.
IMMED:	AND	$1F		; The class.
	SUB	C_N		; Value classes count from zero.
	RET	C		; Below C_N: no field.
	CP	C_E-C_N+1	; Classes past C_E have no field here.
	RET	NC
	LD	DE,(PTR)	; DE at the field.
	CP	C_E-C_N		; C_E is a relative target.
	JR	Z,RELFLD
	DEC	A		; Class 1 is C_NN.
	JR	Z,.word		; A word field.
	DEC	A		; Class 2 is C_MNN.
	JR	Z,.word		; A word field too.
	BIT	7,(IX+OVK)	; C_N and C_PN are left: byte fields.
	JR	NZ,.bfwd	; A forward value waits in a pending entry.
	LD	A,(IX+OVAL)	; FITS has seen that it fits.
	LD	(DE),A		; The field gets the byte.
	LD	A,FK_BYTE	; The kind of field, for a driver's rule.
	LD	B,(IX+OVK)	; B is the value's kind.
	INC	B
	DEC	B		; Z if absolute.
	CALL	NZ,MARKF	; A driver may mark this byte.
	JR	ADV1		; The cursor passes the byte.
.bfwd:	XOR	A		; A zero waits in the field.
	LD	(DE),A
	LD	A,FK_BYTE	; The field's kind unless LOW or HIGH.
	CALL	PENDT		; It joins the symbol's pending chain.
	JR	ADV1		; The cursor passes the byte.
.word:	BIT	7,(IX+OVK)	; Bit 7 of the kind: a forward value.
	JR	NZ,.wfwd	; A forward value waits in a pending entry.
	LD	A,(IX+OVAL)	; The low byte first, as the Z80 reads it.
	LD	(DE),A		; The high byte follows.
	INC	DE
	LD	A,(IX+OVAL+1)
	LD	(DE),A
	DEC	DE		; DE back at the field for a driver's mark.
	LD	A,FK_WORD	; The kind of field, for a driver's rule.
	LD	B,(IX+OVK)	; B is the value's kind.
	INC	B
	DEC	B		; Z if absolute.
	CALL	NZ,MARKF	; A driver may mark this word.
	JR	.adv2		; The cursor passes the word.
.wfwd:	XOR	A		; Two zeros wait in the field.
	LD	(DE),A
	INC	DE
	LD	(DE),A
	DEC	DE		; DE back at the field.
	LD	A,FK_WORD	; The field's kind unless LOW or HIGH.
	CALL	PENDT		; It joins the symbol's pending chain.
.adv2:	LD	HL,(PTR)	; The cursor is read afresh: a slide moves it.
	INC	HL		; It passes the word.
	INC	HL
	LD	(PTR),HL
	RET

; RELFLD emits a relative field at DE for operand IX. A known target becomes a
; distance from the address after the field; a forward one waits, and cannot be
; LOW or HIGH. Advances the cursor.
RELFLD:	BIT	7,(IX+OVK)	; Bit 7 of the kind: a forward target.
	JR	NZ,.fwd
	LD	L,(IX+OVAL)
	LD	H,(IX+OVAL+1)	; HL is the target address.
	PUSH	DE		; The field waits.
	PUSH	HL		; The target waits.
	CALL	HERE		; DE is the field's own address.
	POP	HL
	INC	DE		; A jump counts from the byte after it.
	OR	A
	SBC	HL,DE		; HL is the distance.
	POP	DE		; DE is the field again.
	LD	A,L
	RLCA			; Bit 7 of the low byte goes to carry.
	SBC	A,A		; A is that bit repeated: 00h or FFh.
	CP	H		; A signed byte's high byte is just that.
	JP	NZ,ERFAR	; The target is out of range.
	LD	A,L
	LD	(DE),A		; The distance is the field.
	LD	A,FK_REL	; The kind of field, for a driver's rule.
	LD	B,(IX+OVK)	; B is the target's kind.
	CALL	MARKF		; A driver requires a relocatable target.
	JP	ADV1		; The cursor passes the byte.
.fwd:	LD	A,(IX+OVK)
	AND	VK_LOW+VK_HI	; The value's LOW and HIGH bits.
	JP	NZ,ERKNOW	; A forward LOW or HIGH is no jump target.
	XOR	A		; A zero waits in the field.
	LD	(DE),A
	LD	A,FK_REL
	CALL	PENDOP		; It joins the symbol's pending chain.
	JP	ADV1		; The cursor passes the byte.

; PENDT queues a pending reference for a field of operand IX. Takes A the
; field's kind if plain and DE the field; LOW(F) or HIGH(F) replaces the kind.
PENDT:	LD	C,A		; C keeps the plain kind.
	LD	A,(IX+OVK)
	AND	VK_LOW+VK_HI	; The value's LOW and HIGH bits.
	JR	Z,.plain	; Neither: the plain kind stands.
	LD	C,FK_LOW	; LOW's field kind, if it was LOW.
	AND	VK_LOW		; Its bit tells the two apart.
	JR	NZ,.plain	; It was LOW.
	LD	C,FK_HIGH	; HIGH's field kind.
.plain:	LD	A,C		; A is the field's kind.

; PENDOP queues a reference with A the field kind, DE the field, IX the operand.
; A driver needs the addend to be absolute. Goes on to PENDH.
PENDOP:	PUSH	AF		; The field's kind waits.
	LD	A,(IX+OVK)
	AND	3		; The addend's kind, in the low two bits.
	CALL	ABSQ		; Refused in a driver unless absolute.
	POP	AF
	LD	L,(IX+OSYM)
	LD	H,(IX+OSYM+1)	; HL is the symbol the field waits on.
	LD	C,(IX+OVAL)	; C is the addend, for the patch.
	LD	B,(IX+OCOL)	; B is the column, for an error at the patch.
	JP	PENDH		; PENDH queues it.
