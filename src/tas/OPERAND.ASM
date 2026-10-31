; Operands: each is parsed once into a record reached through IX, which holds
; its kind, its register code, and its value with the value's kind.

; OPER parses one operand into IX's record, HL at it. A bracket starts memory,
; a port or an index. A register or condition word is recognised next, before
; any symbol, so these names cannot be used alone as symbols in an operand.
OPER:	XOR	A		; Each operand starts clear.
	LD	(IX+OBARE),A
	LD	(IX+OCODE),A
	LD	(IX+OVK),A
	CALL	SKIPB		; HL at its first byte.
	CP	'('		; Brackets have their own parser.
	JR	Z,OPPAREN
	CALL	WORD		; Z and A the word's value if it is one.
	JR	NZ,.expr	; No register word: an expression.
	CALL	SETWORD		; Fills in kind and code.
	LD	A,(IX+OKND)	; AF alone can take an apostrophe.
	CP	K_AF
	RET	NZ		; Nothing else to do for other kinds.
	LD	A,(HL)
	CP	$27		; The apostrophe of AF'.
	RET	NZ		; No apostrophe: plain AF.
	INC	HL
	LD	(IX+OKND),K_AFP	; The alternate pair is a kind of its own.
	RET
.expr:	CALL	EXPR		; Anything else is an expression.
	LD	A,K_NUM		; A number, not a bracket.
	JR	SETVAL

; OPPAREN parses a bracketed operand, HL at the bracket: a register inside it,
; or an expression. A closing bracket must follow.
OPPAREN:
	INC	HL
	CALL	SKIPB		; The first byte inside.
	CALL	WORD		; HL, BC, DE, SP, C, IX or IY in brackets.
	JR	NZ,.mem		; NZ: not a word, so an expression.
	CALL	INDIR		; Sets the record, or refuses the word.
	CALL	SKIPB		; What follows the operand.
.close:	CP	')'		; Every form ends with this bracket.
	JP	NZ,EREXPR	; The bracket is missing.
	INC	HL		; The source moves past the bracket.
	RET
.mem:	CALL	EXPR		; The value, in C:DE.
	LD	A,K_MEM		; A memory address or port: FITS decides.
	CALL	SETVAL		; The record now holds the value.
	CALL	SKIPB		; What follows the operand.
	JR	.close		; It must close.

; SETVAL stores kind A and the value C:DE with its kind B in IX's record, and
; for a forward value the symbol and its column.
SETVAL:	LD	(IX+OKND),A
	LD	(IX+OVAL),E	; The value goes in the record.
	LD	(IX+OVAL+1),D
	LD	(IX+OEXT),C	; Its top byte.
	LD	(IX+OVK),B	; The value's kind, for the driver rules.
	BIT	7,B		; Only a forward value needs the rest.
	RET	Z
	LD	DE,(FSYM)	; The symbol the field waits on.
	LD	(IX+OSYM),E
	LD	(IX+OSYM+1),D
	LD	A,(FCOL)	; Where that symbol stands on its line.
	LD	(IX+OCOL),A
	RET

; INDIR sets IX's record for a register word in brackets. Takes A the word's
; value, HL after it. (A), (NC) and the like are refused, as they are for Atom.
INDIR:	LD	B,A		; B keeps the word's value.
	CP	W_C		; Each pair below sets E before the branch;
	LD	E,K_MC		; LD leaves the comparison's flags alone.
	JR	Z,.kind
	CP	W_BC		; (BC)?
	LD	E,K_MBC
	JR	Z,.kind
	CP	W_DE		; (DE)?
	LD	E,K_MDE
	JR	Z,.kind
	CP	W_SP		; (SP)?
	LD	E,K_MSP
	JR	Z,.kind
	CP	W_HL		; (HL)?
	JR	Z,.hl
	CP	W_IX		; (IX?
	LD	E,$DD
	JR	Z,.idx
	CP	W_IY		; (IY?
	LD	E,$FD
	JP	NZ,ERFORM	; Not a value this field can take.
.idx:	LD	(IX+OIXP),E	; DDh or FDh, for the bytes.
	LD	(IX+OKND),K_R8	; It behaves as (HL), code 6, with a prefix.
	LD	(IX+OCODE),6
	CALL	SKIPB		; A sign or a bracket comes next.
	CP	')'
	JR	Z,.bare		; (IX) has no displacement.
	CP	'+'		; The sign belongs to the expression, which
	JR	Z,.dsp		; starts on it: (IX-1) is minus one.
	CP	'-'		; Must be + or -.
	JP	NZ,EREXPR
.dsp:	CALL	EXPR		; Starts on the sign.
	LD	A,K_R8		; Still a byte operand.
	JR	SETVAL		; The record now holds the value.
.bare:	LD	(IX+OBARE),1	; Only JP (IX) cares that it was bare.
	XOR	A		; Displacement of zero.
	LD	(IX+OVAL),A
	LD	(IX+OVAL+1),A
	LD	(IX+OEXT),A	; Top byte too.
	RET
.hl:	LD	(IX+OKND),K_R8	; (HL) is a byte operand,
	LD	(IX+OCODE),6	; with the code of (HL).
	RET
.kind:	LD	(IX+OKND),E	; The value's kind, for the driver rules.
	RET

; SETWORD sets IX's record from a word's value: the kind in the high half, the
; code in the low half. Bit 3 of the low half marks an index pair, and bit 2 of
; it says IY. Changes A, B and E.
SETWORD:
	LD	B,A
	AND	$0F		; The low half is the code.
	LD	E,A
	BIT	3,E
	JR	Z,.simple	; Clear: register or condition.
	LD	(IX+OCODE),2	; IX and IY act as HL, code 2.
	LD	A,E
	AND	4		; Bit 2 picks IX or IY.
	LD	A,$DD
	JR	Z,.ix
	LD	A,$FD		; IY.
.ix:	LD	(IX+OIXP),A	; DDh or FDh, for the bytes.
	JR	.kind		; Then the kind.
.simple:
	LD	(IX+OCODE),E	; The code, as it is.
.kind:	LD	A,B
	RRCA			; Four rotates put the kind in the low half.
	RRCA
	RRCA
	RRCA
	AND	$0F		; The high half, shifted down.
	LD	(IX+OKND),A
	RET

; WORD reads a register or condition word at HL. Returns Z, A its value and HL
; past it, or NZ and HL unchanged. A word has one to three characters, so names
; of four or more leave at the check on the fourth without any table search.
WORD:	LD	D,HIGH(CLS)
	LD	E,(HL)		; The first byte.
	LD	A,(DE)		; Its class: 0 for no name character.
	CP	'A'		; Letters and underscore sort from 'A' up.
	RET	C		; NZ: no word starts this way.
	LD	B,A		; B and C hold the first two characters.
	INC	HL
	LD	E,(HL)		; The second byte.
	LD	A,(DE)
	LD	C,A
	OR	A		; C is 0 for a one-character name.
	JR	Z,.look		; Z: one character.
	INC	HL
	LD	E,(HL)
	LD	A,(DE)		; Its class: 0 for no name character.
	OR	A
	JR	Z,.look		; Z: two characters.
	PUSH	HL		; Three characters: only an index half.
	INC	HL
	LD	E,(HL)		; The fourth byte's class comes through HL,
	LD	D,A
	LD	H,HIGH(CLS)	; since D now holds the third character.
	LD	L,E
	LD	A,(HL)
	OR	A
	POP	HL		; HL back at the third.
	JR	NZ,.no2		; NZ: too long for any word.
	LD	A,B		; IXH, IXL, IYH and IYL are words that no form
	CP	'I'		; Must start I.
	JR	NZ,.no2		; read as symbols, which would change the code.
	LD	A,C
	AND	$FE		; X and Y differ only in bit 0.
	CP	'X'		; 'X' and 'Y' after dropping bit 0.
	JR	NZ,.no2
	LD	A,D
	CP	'H'		; Third is H,
	JR	Z,.half
	CP	'L'		; or L.
	JR	NZ,.no2
.half:	INC	HL		; HL past the word.
	LD	A,K_BAD*16	; K_BAD fits no class.
	CP	A		; Z tells the caller a word was found.
	RET
.no2:	DEC	HL		; HL was left at the third character.
	DEC	HL
	OR	1		; NZ tells the caller no word is here.
	RET
.look:	PUSH	HL		; Compare against each word in WORDTAB.
	LD	HL,WORDTAB	; The first entry.
	LD	E,WORDCNT	; E counts down the entries.
.next:	LD	A,(HL)
	INC	HL		; Second character next.
	CP	B		; Three bytes an entry: two characters, value.
	JR	NZ,.skip
	LD	A,(HL)
	CP	C		; The second must match too.
	JR	Z,.found
.skip:	INC	HL		; Past the second and its value.
	INC	HL
	DEC	E
	JR	NZ,.next	; Every entry of the table is tried.
	POP	HL		; Not a word: put HL back at its start,
	DEC	HL		; one byte back for one character,
	LD	A,C
	OR	A
	JR	Z,.nw
	DEC	HL		; two for two.
.nw:	OR	1		; NZ tells the caller no word is here.
	RET
.found:	INC	HL
	LD	A,(HL)		; The value goes in the record.
	POP	HL		; HL past the word.
	CP	A		; Z tells the caller a word was found.
	RET
