; Does an operand fit a form's class? Each test takes IX at the operand record
; and returns carry if not. If so, A is the code to place in the opcode. All
; keep HL, since DOINS holds its place in the form table there.

; FITS tests operand IX against class A. Classes below C_HL are a pair in
; CLSTAB, a kind and a code; the rest each have a routine, selected from .tab.
FITS:	CP	C_HL		; Table classes are the common ones.
	JR	NC,.spec
	PUSH	HL		; HL is kept for the caller.
	ADD	A,A		; Two bytes a class in CLSTAB.
	LD	E,A
	LD	D,0
	LD	HL,CLSTAB	; Each class has two bytes.
	ADD	HL,DE		; HL at the class's pair.
	LD	A,(IX+OKND)	; The kind must match first; CLSTAB's code
	CP	(HL)		; byte is FFh for any code.
	INC	HL
	LD	A,(HL)
	POP	HL		; NZ from the kind's compare is kept.
	JR	NZ,NOFIT	; The wrong kind: no fit.
	OR	A		; Bit 7 set means any code: pass it along.
	JP	P,.fixed	; Not FFh: a fixed code.
	LD	A,(IX+OCODE)	; The register code goes into the opcode.
	OR	A
	RET			; Carry clear says the operand fits.
.fixed:	CP	(IX+OCODE)	; A fixed code must match, and places nothing.
	JR	NZ,NOFIT	; The wrong code.
	XOR	A
	RET			; Carry clear says the operand fits.
.spec:	SUB	C_HL		; Number the special classes from zero.
	ADD	A,A		; Two bytes a routine.
	PUSH	HL		; HL is kept for the caller.
	LD	E,A
	LD	D,0
	LD	HL,.tab
	ADD	HL,DE		; HL at the routine's address.
	LD	E,(HL)
	INC	HL
	LD	D,(HL)
	POP	HL
	PUSH	DE		; Jump to the test by returning into it.
	RET
.tab:	DW	FITHL		; In class order from C_HL.
	DW	FITRRP		; C_RRP.
	DW	FITCC		; C_CC.
	DW	FITCC4		; C_CC4.
	DW	FITMHL		; C_MHLX.
	DW	FITR8C		; C_R8C.
	DW	FITN		; C_N.
	DW	FITNN		; C_NN.
	DW	FITMNN		; C_MNN.
	DW	FITPN		; C_PN.
	DW	FITE		; C_E.
	DW	FITBIT		; C_BIT.
	DW	FITRST		; C_RST.
	DW	FITIM0		; C_IM0.
	DW	FITIM1		; C_IM1.
	DW	FITIM2		; C_IM2.

; NOFIT is the shared exit for an operand that does not fit.
NOFIT:	SCF
	RET

; FITOK0 is the shared exit for one that fits with no code to place.
FITOK0:	XOR	A
	RET

; FITHL accepts HL itself, not IX or IY.
FITHL:	LD	A,(IX+OIXP)	; An index pair has a prefix.
	OR	A		; Not zero: IX or IY.
	JR	NZ,NOFIT
	LD	A,(IX+OKND)
	CP	K_RR
	JR	NZ,NOFIT	; Only a register pair qualifies.
	LD	A,(IX+OCODE)
	CP	2		; HL has pair code 2.
	JR	NZ,NOFIT	; Any other pair cannot be used here.
	JR	FITOK0

; FITRRP accepts the pairs of PUSH and POP: BC, DE, HL, IX, IY and AF.
FITRRP:	LD	A,(IX+OKND)
	CP	K_AF		; AF is taken before the pairs.
	JR	Z,.af		; AF sits where SP would be, code 3.
	CP	K_RR
	JR	NZ,NOFIT	; Only a register pair qualifies.
	LD	A,(IX+OCODE)
	CP	3		; SP has code 3.
	JR	Z,NOFIT		; SP has no PUSH.
	OR	A		; Carry clear says the operand fits.
	RET
.af:	LD	A,3
	OR	A		; Carry clear says the operand fits.
	RET

; FITCC accepts a condition. C is read as a register by WORD, so the register
; with code 1 also counts, as condition 3.
FITCC:	LD	A,(IX+OKND)
	CP	K_CC		; NZ, Z, NC and the rest.
	JR	Z,.cc
	CP	K_R8
	JR	NZ,NOFIT	; Not a register either.
	LD	A,(IX+OCODE)
	DEC	A		; Register C's code is 1.
	JR	NZ,NOFIT	; Any other register is no condition.
	LD	A,3		; Condition C's code in the opcode.
	OR	A
	RET
.cc:	LD	A,(IX+OCODE)	; Conditions keep their own codes.
	OR	A
	RET

; FITCC4 accepts the four conditions JR has, those with codes below 4.
FITCC4:	CALL	FITCC
	RET	C		; Not a condition.
	CP	4		; Carry for 0 to 3.
	CCF			; CP gives carry for a good code; invert it.
	RET			; Now carry means no fit.

; FITMHL accepts the operand of JP (HL). (IX) qualifies only when written with
; no displacement at all, so (IX+0) is refused here as Atom refuses it.
FITMHL:	LD	A,(IX+OKND)
	CP	K_R8		; Only byte operands qualify here.
	JR	NZ,NOFIT
	LD	A,(IX+OCODE)
	CP	6		; (HL) or an indexed form of it.
	JR	NZ,NOFIT	; Any other register cannot be indexed.
	LD	A,(IX+OIXP)	; Is it indexed?
	OR	A
	JR	Z,FITOK0	; No index: plain (HL) fits as it is.
	LD	A,(IX+OBARE)	; OBARE marks the form with no displacement.
	OR	A
	JR	Z,NOFIT		; (IX+d) is refused for JP.
	JR	FITOK0

; FITR8C accepts a register for IN r,(C) and OUT (C),r: anything with a byte
; register's kind but (HL).
FITR8C:	LD	A,(IX+OKND)
	CP	K_R8		; Only byte operands qualify here.
	JR	NZ,NOFIT
	LD	A,(IX+OCODE)
	CP	6
	JR	Z,NOFIT		; (HL) is refused.
	OR	A
	RET			; Carry clear says the operand fits.

; FITN accepts a byte immediate.
FITN:	LD	A,(IX+OKND)
	CP	K_NUM		; This class takes a number, not a register.
	JP	NZ,NOFIT

; BYTEQ accepts a value that fits a byte. A forward value is checked at its
; patch. Atom's range is 0 to 255, so -1 does not fit.
BYTEQ:	BIT	7,(IX+OVK)
	JP	NZ,FITOK0	; A forward value fits for now.
	LD	A,(IX+OVAL+1)	; Negative values all have a high byte.
	OR	A
	JP	NZ,NOFIT	; Not zero: not a byte.
	JP	FITOK0		; It fits, with nothing to place.

; FITNN accepts a word immediate, already in range from EXPR.
FITNN:	LD	A,(IX+OKND)
	CP	K_NUM		; This class takes a number, not a register.
	JP	NZ,NOFIT
	JP	FITOK0		; It fits, with nothing to place.

; FITMNN accepts a bracketed address.
FITMNN:	LD	A,(IX+OKND)
	CP	K_MEM		; This class takes a bracketed value.
	JP	NZ,NOFIT
	JP	FITOK0		; It fits, with nothing to place.

; FITPN accepts a bracketed port, which must fit a byte.
FITPN:	LD	A,(IX+OKND)
	CP	K_MEM		; This class takes a bracketed value.
	JP	NZ,NOFIT
	JR	BYTEQ		; The rest is as for a byte.

; FITE accepts a relative target; RELFLD checks its reach.
FITE:	JR	FITNN		; As for a word.

; KNOWNN requires a number known now, in 0 to 255, for a bit, restart or mode:
; these go in the opcode, so a forward value cannot wait. In a driver the value
; must be absolute too. Returns A the value, or carry. Changes D.
KNOWNN:	LD	A,(IX+OKND)
	CP	K_NUM		; This class takes a number, not a register.
	JR	NZ,.no
	LD	A,(IX+OVK)
	BIT	7,A		; Forward values have nowhere to wait here.
	JR	NZ,.no		; Not a value this field can take.
	LD	D,A
	LD	A,(DRVMODE)	; DRVMODE is FFh in a driver, so any kind bits
	AND	D		; survive the AND there and are refused.
	JR	NZ,.no		; Not a value this field can take.
	LD	A,(IX+OVAL+1)
	OR	A
	JR	NZ,.no		; A high byte means above 255.
	LD	A,(IX+OVAL)
	OR	A		; No carry: A is the value.
	RET
.no:	SCF			; Carry: no fit.
	RET

; FITBIT accepts a bit number, 0 to 7, and places it.
FITBIT:	CALL	KNOWNN
	RET	C		; Carry came back: this form cannot apply.
	CP	8		; Carry for 0 to 7.
	CCF			; Now carry means no fit.
	RET

; FITRST accepts a restart: 0 to 56 by eights. Its code is the address over 8.
FITRST:	CALL	KNOWNN
	RET	C		; Carry came back: this form cannot apply.
	CP	57		; Above 56 is no restart.
	JP	NC,NOFIT
	LD	D,A
	AND	7		; Multiples of eight only.
	JP	NZ,NOFIT	; Not a multiple of 8.
	LD	A,D
	RRCA			; Three shifts divide by 8.
	RRCA
	RRCA
	OR	A		; Carry clear says the operand fits.
	RET

; FITIM0, FITIM1 and FITIM2 accept the one value each IM form takes.
FITIM0:	LD	E,0		; Mode 0.
	JR	FITIM

; FITIM1 is IM 1's test.
FITIM1:	LD	E,1		; Mode 1.
	JR	FITIM

; FITIM2 is IM 2's test.
FITIM2:	LD	E,2		; Mode 2.

; FITIM compares a known number with the mode in E.
FITIM:	CALL	KNOWNN
	RET	C		; Carry came back: this form cannot apply.
	CP	E		; The one value this form takes.
	JP	NZ,NOFIT
	JP	FITOK0		; Fits, and nothing to place.
