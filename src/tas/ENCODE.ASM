; Instructions: the operands are parsed into two records, the first form in the
; mnemonic's table entry that they fit is taken, and its bytes are emitted.

; DOINS assembles an instruction. Takes DE at the entry's form count and HL at
; the operands. Tries each form in order; none fitting is an error reported at
; the mnemonic. Goes on to ENCODE, which ends the statement.
DOINS:	LD	(FORMP),DE	; Kept while the operands are parsed.
	XOR	A		; Both operand records start empty, so a form
	LD	(OP1+OKND),A	; expecting no operand matches a kind of 0.
	LD	(OP2+OKND),A	; Second operand's kind too.
	LD	(OP1+OCODE),A
	LD	(OP2+OCODE),A	; Second operand's code too.
	LD	(OP1+OIXP),A	; No index register yet.
	LD	(OP2+OIXP),A	; Second operand's prefix too.
	CALL	SKIPB
	CALL	EOLQ		; An instruction may have no operands.
	JR	Z,.match	; Z: no operands, go straight to matching.
	LD	IX,OP1		; First operand's record.
	CALL	OPER		; IX selects the record OPER fills.
	CALL	SKIPB
	CP	','		; At most two: a third comma fails at STMTEND.
	JR	NZ,.match
	INC	HL		; HL moves to the next item.
	LD	IX,OP2
	CALL	OPER
.match:	XOR	A		; Kind 0 for the debug file: code.
	CALL	DBGITEM
	LD	(SRCP),HL	; HL walks the forms now.
	LD	A,(OP1+OIXP)	; Merge the two records' index prefixes.
	LD	B,A
	LD	A,(OP2+OIXP)	; B and C are the prefixes.
	LD	C,A
	OR	B		; Non-zero if either has one.
	LD	(IXP),A		; IXP is the prefix for the bytes.
	CALL	NZ,IXPAIR	; IX beside IY or plain HL is refused now.
	LD	HL,(FORMP)
	LD	B,(HL)		; B counts the forms.
	INC	HL		; HL at the first form.
.form:	PUSH	BC		; B is the loop's count.
	LD	A,(HL)
	AND	$1F		; the first two are the operands' classes.
	LD	IX,OP1
	CALL	FITS		; Carry: the first operand does not fit.
	JR	C,.nofit	; Carry means try the next form.
	LD	(K1),A		; The code FITS returns goes in the opcode.
	INC	HL		; Peek at the second class byte, keeping HL
	LD	A,(HL)
	DEC	HL		; at the form's start for the next form.
	AND	$1F
	LD	IX,OP2		; Absent operands fit the class for none.
	CALL	FITS
	JR	C,.nofit	; Carry means try the next form.
	LD	(K2),A
	AND	6		; Both codes 6 is the one pair with no form.
	CP	6		; Both codes are 6 or 7 here.
	JR	NZ,.cand
	CALL	HALTQ		; Carry if the form is refused.
	JR	C,.nofit	; LD (HL),(HL) would be HALT's opcode.
.cand:	LD	A,(IXP)		; Most instructions have no index register,
	OR	A		; Z means no prefix to step over.
	JR	Z,ENCODE	; so the form is taken at once.
	CALL	IXFORM		; Some forms have no IX version.
	JR	NC,ENCODE	; No carry: this form is taken.
.nofit:	INC	HL		; Step to the next form.
	INC	HL
	INC	HL
	POP	BC		; The table's candidate count.
	DJNZ	.form		; Each form in turn.
	JP	ERFORM		; All forms tried: the operands are invalid.

; IXPAIR checks an instruction with an index register. Takes B and C the two
; operands' prefixes, at least one not zero. IX with IY, or an index register
; beside plain HL or (HL), is an error. Changes A and HL.
IXPAIR:	LD	A,B
	OR	A		; Zero: only the second has a prefix.
	JR	Z,.other
	LD	A,C
	OR	A
	JR	Z,.other	; Zero: only the first has a prefix.
	CP	B		; Two prefixes must be the same one.
	JP	NZ,ERFORM
	RET			; The same prefix twice is fine.
.other:	LD	A,B		; HL goes to the operand without a prefix.
	OR	A		; Zero: the first operand is the plain one.
	LD	HL,OP2
	JR	NZ,.chk
	LD	HL,OP1
.chk:	LD	A,(HL)		; Its kind, then its code.
	INC	HL		; HL at the code.
	CP	K_R8
	JR	NZ,.rr		; Only byte operands qualify here.
	LD	A,(HL)		; The register's code.
	CP	6		; (HL) cannot pair with an index register.
	JP	Z,ERFORM
	RET			; Any other register is fine.
.rr:	CP	K_RR
	RET	NZ		; Other kinds are fine.
	LD	A,(HL)
	CP	2		; Nor can HL.
	JP	Z,ERFORM
	RET			; Any other pair is fine.

; HALTQ returns carry if both operands are (HL) or the indexed form of it, the
; one LD pair that has no instruction. K2 is known to be 6 or 7. Keeps HL.
HALTQ:	LD	A,(K2)
	CP	6		; 6 is (HL); 7 is A.
	JR	NZ,.no
	LD	A,(K1)
	CP	6		; 6 is (HL); 7 is A.
	JR	NZ,.no
	LD	A,(OP1+OKND)	; Both must be byte operands: a code of 6
	CP	K_R8		; means nothing for other kinds.
	JR	NZ,.no
	LD	A,(OP2+OKND)
	CP	K_R8
	JR	NZ,.no
	SCF			; Carry: refuse this form.
	RET
.no:	OR	A		; No carry: fine.
	RET

; IXFORM returns carry if the form at HL cannot take an index register: any
; with (C), and any with an ED prefix. Keeps HL.
IXFORM:	LD	A,(HL)
	AND	$1F		; Class of the first operand.
	CP	C_MC		; First class is (C).
	JR	Z,.no
	INC	HL
	LD	A,(HL)
	DEC	HL		; HL back at the form.
	RLCA			; ED is bit 7 of the second form byte, seen
	JR	C,.no		; in carry here.
	RRCA			; Restores the byte for the class.
	AND	$1F		; Class of the second operand.
	CP	C_MC		; Second class is (C).
	JR	Z,.no
	OR	A
	RET
.no:	SCF
	RET			; Carry: the form is skipped.

; ENCODE emits the form at HL, with the operand codes in K1 and K2. It places
; those codes in the opcode, then writes any prefix, the opcode and the fields
; in Z80 order, and ends the statement. BC holds the two class bytes.
ENCODE:	POP	BC		; Drop the form count: this form is taken.
	LD	B,(HL)
	INC	HL		; B is the first class byte.
	LD	C,(HL)
	INC	HL		; C is the second.
	LD	D,(HL)		; D is the opcode.
	LD	A,B		; The field routines want the classes later.
	LD	(FORM1),A
	LD	A,C
	LD	(FORM2),A
	LD	A,(K1)		; Bits 5-6 of a class byte say where its code
	LD	E,B		; goes in the opcode.
	CALL	PLACE		; Places the first code.
	OR	D		; Into the opcode.
	LD	D,A
	LD	A,(K2)
	LD	E,C		; Now the second code.
	CALL	PLACE		; The second code goes in the opcode.
	OR	D
	LD	D,A		; D is the whole opcode.
	LD	HL,(PTR)	; Emission starts at the cursor.
	LD	A,(IXP)
	OR	A		; The index prefix comes first of all.
	JR	Z,.nopfx	; A plain instruction skips the prefix.
	LD	(HL),A
	INC	HL		; Past the prefix.
.nopfx:	BIT	7,B		; Bit 7 of the first class byte means CB.
	JR	Z,.notcb	; Not the CB group.
	LD	(HL),$CB
	INC	HL		; Past the CB.
	LD	(PTR),HL	; In the CB group a displacement comes before
	PUSH	DE		; the opcode; D keeps the opcode over DISP.
	CALL	DISP
	POP	DE		; D is the opcode again.
	LD	HL,(PTR)
	LD	(HL),D
	INC	HL
	LD	(PTR),HL	; The cursor passes the bytes so far.
	JR	.imm
.notcb:	BIT	7,C		; Bit 7 of the second means ED.
	JR	Z,.plain	; Not ED either.
	LD	(HL),$ED
	INC	HL		; Past the ED.
.plain:	LD	(HL),D		; Otherwise the opcode, then any displacement.
	INC	HL
	LD	(PTR),HL	; The cursor passes the bytes so far.
	CALL	DISP		; Any displacement comes after the opcode.
.imm:	LD	IX,OP1		; Immediate fields follow in operand order.
	LD	A,(FORM1)
	CALL	IMMED		; Its field, if the class has one.
	LD	IX,OP2
	LD	A,(FORM2)
	CALL	IMMED		; Its field, if the class has one.
	LD	HL,(SRCP)	; The source pointer was kept over the form.
	JP	STMTEND		; Only a comment may follow.

; PLACE shifts a code to its place in the opcode. Takes A the code and E a form
; byte, whose bits 5-6 say 0 none, 1 bits 0-2, 2 bits 3-5, 3 bits 4-5.
; Returns A. A place of 0 goes with a code of 0. Changes H.
PLACE:	LD	H,A
	LD	A,E
	RLCA			; Bits 5-6 of the form byte down to 0-1.
	RLCA
	RLCA			; A is the place's bits.
	AND	3
	CP	2		; Places 0 and 1 need no shift.
	LD	A,H		; Keeps the carry of the compare.
	RET	C		; Carry: this code goes in unshifted.
	ADD	A,A		; Three shifts for bits 3-5.
	ADD	A,A
	ADD	A,A		; Three shifts: bits 3-5.
	BIT	5,E		; Bit 5 still says whether it is place 3.
	RET	Z		; Z: place 2, done.
	ADD	A,A		; Shifted to bits 4-5.
	RET

; DISP emits the displacement of an indexed operand at the cursor, known or
; pending. JP (IX) and instructions on IX itself have none. Advances the cursor.
DISP:	LD	A,(IXP)
	OR	A
	RET	Z		; Z: no index register, no displacement.
	LD	IX,OP1		; Try the first operand.
	LD	A,(FORM1)
	AND	$1F		; Its class: 0 for no name character.
	CP	C_MHLX		; JP (IX) is an indexed form with no byte.
	RET	Z		; Z: JP (IX) has none.
	CALL	.isidx		; Find which operand is the indexed one.
	JR	Z,.got		; Z: the first is the indexed one.
	LD	IX,OP2
	CALL	.isidx
	RET	NZ		; INC IX and the like: a pair, no byte.
.got:	LD	DE,(PTR)	; DE is where the operand byte lands.
	BIT	7,(IX+OVK)	; Bit 7 of the kind: a forward displacement.
	JR	NZ,.fwd		; Forward: a pending entry.
	LD	L,(IX+OVAL)
	LD	H,(IX+OVAL+1)	; Displacement value, in HL.
	LD	A,L		; It must be a signed byte: its high byte is
	RLCA			; bit 7 of its low byte repeated.
	SBC	A,A		; A is the sign of the low byte.
	CP	H
	JP	NZ,ERRNG	; High byte differs: out of range.
	LD	A,L
	LD	(DE),A		; The low byte is the field.
	LD	A,FK_DISP	; A driver refuses a relocatable displacement.
	LD	B,(IX+OVK)	; B is its kind.
	INC	B
	DEC	B		; Z if absolute.
	CALL	NZ,MARKF	; A driver refuses a relocatable here.
	JR	.next
.fwd:	LD	A,(IX+OVK)	; A forward LOW or HIGH makes no displacement.
	AND	VK_LOW+VK_HI
	JP	NZ,ERKNOW	; Not a value this field can take.
	XOR	A		; Zero waits in the field.
	LD	(DE),A
	LD	A,FK_DISP
	CALL	PENDOP		; It waits on the symbol.
.next:	LD	HL,(PTR)
	INC	HL		; Past the displacement.
	LD	(PTR),HL
	RET
.isidx:	LD	A,(IX+OKND)	; byte operand rather than a pair.
	CP	K_R8
	RET	NZ		; Not a byte operand: NZ.
	LD	A,(IX+OIXP)
	OR	A
	JR	Z,.not		; No prefix: a plain register.
	CP	A		; Sets Z: the index matches.
	RET
.not:	OR	1		; Clears Z: a plain register.
	RET

; ADV1 moves the cursor past a one-byte field.
ADV1:	LD	HL,(PTR)
	INC	HL
	LD	(PTR),HL
	RET

; IMMED emits operand IX's value field, if its class has one. Takes A a form
; byte. Classes C_N to C_E are contiguous and are the only ones with a field.
IMMED:	AND	$1F
	SUB	C_N		; Value classes from zero.
	RET	C		; Below C_N: nothing to emit.
	CP	C_E-C_N+1	; Classes past C_E carry their value in the
	RET	NC		; opcode, or have none.
	LD	DE,(PTR)	; DE at the field.
	CP	C_E-C_N
	JR	Z,RELFLD	; C_E is a relative target.
	DEC	A		; C_NN and C_MNN are words, next after C_N;
	JR	Z,.word		; Class 1 is C_NN.
	DEC	A		; what is left, C_N and C_PN, are bytes.
	JR	Z,.word		; Class 2 is C_MNN.
	BIT	7,(IX+OVK)	; Forward values wait in a pending reference.
	JR	NZ,.bfwd	; Forward: a pending entry.
	LD	A,(IX+OVAL)	; FITS has already seen that it fits.
	LD	(DE),A		; The field gets the byte.
	LD	A,FK_BYTE	; A high byte needs a driver's mark.
	LD	B,(IX+OVK)
	INC	B		; Z if absolute.
	DEC	B
	CALL	NZ,MARKF	; A driver may mark this field.
	JR	ADV1		; The cursor passes the byte.
.bfwd:	XOR	A		; A byte to come: zero waits in the field.
	LD	(DE),A		; Zero until the symbol is defined.
	LD	A,FK_BYTE	; The field's kind unless LOW or HIGH.
	CALL	PENDT		; It joins the symbol's pending chain.
	JR	ADV1		; The cursor passes the byte.
.word:	BIT	7,(IX+OVK)	; A word field.
	JR	NZ,.wfwd	; Forward: a pending entry.
	LD	A,(IX+OVAL)	; The low byte first, as the Z80 reads it.
	LD	(DE),A
	INC	DE
	LD	A,(IX+OVAL+1)
	LD	(DE),A		; High byte follows.
	DEC	DE		; DE back at the field for the mark.
	LD	A,FK_WORD
	LD	B,(IX+OVK)	; B is its kind.
	INC	B
	DEC	B		; Z if absolute.
	CALL	NZ,MARKF	; A driver may mark this field.
	JR	.adv2		; The cursor passes the word.
.wfwd:	XOR	A		; A word to come: zeros wait in the field.
	LD	(DE),A
	INC	DE
	LD	(DE),A		; Placeholders, both bytes.
	DEC	DE
	LD	A,FK_WORD	; The field's kind unless LOW or HIGH.
	CALL	PENDT		; It joins the symbol's pending chain.
.adv2:	LD	HL,(PTR)
	INC	HL		; The cursor passes the word.
	INC	HL
	LD	(PTR),HL
	RET

; RELFLD emits a relative field at DE for operand IX. A known target becomes a
; distance from the address after the field; a forward one waits, and cannot be
; LOW or HIGH. Advances the cursor.
RELFLD:	BIT	7,(IX+OVK)
	JR	NZ,.fwd		; Forward: a pending entry.
	LD	L,(IX+OVAL)
	LD	H,(IX+OVAL+1)	; Target address, in HL.
	PUSH	DE		; The field, kept.
	PUSH	HL		; The target, kept.
	CALL	HERE		; The field's address, then one past it:
	POP	HL		; The target again.
	INC	DE		; the next instruction's address.
	OR	A
	SBC	HL,DE		; HL is the distance.
	POP	DE		; DE is the field again.
	LD	A,L		; It must be a signed byte.
	RLCA
	SBC	A,A		; A is the sign of the low byte.
	CP	H
	JP	NZ,ERFAR	; Out of range.
	LD	A,L
	LD	(DE),A		; The distance is the field.
	LD	A,FK_REL
	LD	B,(IX+OVK)	; A driver requires a relocatable target, so
	CALL	MARKF		; this call is made whatever the kind.
	JP	ADV1		; The cursor passes the byte.
.fwd:	LD	A,(IX+OVK)
	AND	VK_LOW+VK_HI	; Forward LOW or HIGH makes no jump target.
	JP	NZ,ERKNOW	; Not a value this field can take.
	XOR	A
	LD	(DE),A		; Zero until the symbol is defined.
	LD	A,FK_REL
	CALL	PENDOP		; It waits on the symbol.
	JP	ADV1		; The cursor passes the byte.

; PENDT queues a pending reference for a field of operand IX. Takes A the
; field's kind if plain and DE the field; LOW(F) or HIGH(F) replaces the kind.
PENDT:	LD	C,A		; C holds the plain kind.
	LD	A,(IX+OVK)
	AND	VK_LOW+VK_HI	; The transform bits of the value's kind.
	JR	Z,.plain	; No transform: plain.
	LD	C,FK_LOW	; LOW's kind.
	AND	VK_LOW		; LOW has its bit set here.
	JR	NZ,.plain	; LOW: the kind stands.
	LD	C,FK_HIGH	; HIGH's kind.
.plain:	LD	A,C		; A is the kind.

; PENDOP queues a reference with A the field kind, DE the field, IX the operand.
; A driver needs the addend to be absolute. Goes on to PENDH.
PENDOP:	PUSH	AF
	LD	A,(IX+OVK)	; Bits 0 and 1 of the value's kind.
	AND	3		; The addend's own kind, in the low two bits.
	CALL	ABSQ		; Refused in a driver unless absolute.
	POP	AF
	LD	L,(IX+OSYM)
	LD	H,(IX+OSYM+1)	; The symbol the field waits on.
	LD	C,(IX+OVAL)	; The addend, added when the symbol is known.
	LD	B,(IX+OCOL)	; Where that symbol stands on its line.
	JP	PENDH		; PENDH queues it.
