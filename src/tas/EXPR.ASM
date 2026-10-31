; Expressions, by precedence climbing. A value is 24 bits in C:DE, as Atom's
; working values are, with its kind in B: absolute, relocatable, a marked high
; byte, or something no page offset can correct. HL is the source throughout.

; EXPR evaluates a whole expression at HL and applies Atom's final checks: a
; known result must lie in -32768 to 65535, a forward addend in -128 to 127.
; Returns C:DE and B. For a forward value it also sets FSYM, FCOL and FADD.
EXPR:	XOR	A		; FSYM's high byte is zero until a forward
	LD	(FSYM+1),A	; symbol is met.
	CALL	EVAL		; A is 0, the lowest level: all operators.
	BIT	7,B		; Bit 7 of the kind marks a forward value.
	JR	NZ,.fwd
	LD	A,C		; A top byte of 0 is 0 to 65535.
	OR	A		; Zero top byte: Z, and the value stands.
	RET	Z
	INC	A		; FFh becomes zero if it is a negative.
	JP	NZ,ERRNG
	BIT	7,D		; with bit 15 set: down to -32768.
	RET	NZ
	JP	ERRNG
.fwd:	LD	A,E		; The pending entry keeps one byte of addend.
	LD	(FADD),A
	RLCA			; Its sign, spread over a byte, must be what
	SBC	A,A		; the upper two bytes hold.
	CP	D
	JP	NZ,ERRNG	; A wrong middle byte: too large.
	CP	C
	JP	NZ,ERRNG
	RET

; EXPRCON evaluates an expression that must be known now, for ORG, DS, ALIGN
; and %IF. Returns as EXPR does.
EXPRCON:
	CALL	EXPR
	BIT	7,B		; Forward values cannot be used here.
	RET	Z
	JP	ERKNOW

; GUARD refuses an expression nested deep enough to reach the stack's floor,
; below which the stack would run into the heap. Keeps HL and BC. Changes DE.
GUARD:	PUSH	HL
	LD	HL,0
	ADD	HL,SP		; HL now holds SP.
	LD	DE,(STKLIM)
	OR	A
	SBC	HL,DE		; Carry: SP is under STKLIM.
	POP	HL
	RET	NC
	JP	ERDEEP

; EVAL0 evaluates inside brackets, where every operator counts.
EVAL0:	XOR	A

; EVAL takes A, the precedence level already held, and evaluates operators
; above it: a value, then each such operator with its right side evaluated at
; that operator's level, so equal levels group to the left. Returns C:DE and B.
EVAL:	PUSH	AF		; The level sits on the stack over the loop.
	CALL	GUARD
	CALL	UNARY
.loop:	CALL	SKIPB		; HL stops at an operator or a delimiter.
	CALL	OPFIND		; Z: none, and the value is complete.
	JR	Z,.done
	POP	AF		; Copy the held level back to A.
	PUSH	AF
	PUSH	HL
	LD	HL,OPLV		; Our level must exceed the one held.
	CP	(HL)
	POP	HL
	JR	NC,.done	; Not higher: the caller takes this operator.
	LD	A,(OPID)	; Pass the operator: shifts have two bytes.
	INC	HL		; Past the first byte of the operator.
	CP	3		; 3 is <<,
	JR	Z,.two
	CP	4		; and 4 is >>.
	JR	NZ,.one
.two:	INC	HL
.one:	PUSH	DE		; The left value waits on the stack
	PUSH	BC
	PUSH	AF		; under the operator's number.
	LD	A,(OPLV)
	CALL	EVAL		; The right side, at this operator's level.
	POP	AF
	LD	(OPX),A		; ARITH works on these fixed places.
	LD	(VR),DE		; Right value, fixed place.
	LD	A,C
	LD	(VR+2),A	; Top byte, then kind.
	LD	A,B
	LD	(KR),A
	POP	BC		; Left kind and top byte, as they were pushed.
	POP	DE
	LD	(VL),DE
	LD	A,C
	LD	(VL+2),A	; Left value, fixed place.
	LD	A,B
	LD	(KL),A
	PUSH	HL		; ARITH's routines use HL.
	CALL	ARITH
	POP	HL
	LD	DE,(VR)		; The result continues as the left value.
	LD	A,(VR+2)
	LD	C,A
	LD	A,(KR)		; BC holds top byte and kind as it does always.
	LD	B,A
	JR	.loop		; Look for a further operator at this level.
.done:	POP	AF		; Discard the level; flags do not matter here.
	RET

; OPFIND looks up the operator at HL, its first byte in A. Returns the level in
; A, with NZ, and sets OPLV and OPID; or Z if it is not an operator. The usual
; delimiters are tested first. Keeps BC, DE and HL.
OPFIND:	CP	','		; Comma, bracket and comment end most
	JR	Z,.none		; expressions, so they cost little here.
	CP	')'		; A closing bracket is a delimiter too.
	JR	Z,.none
	CP	';'		; So is the start of a comment.
	JR	Z,.none
	CP	'%'		; Every operator sorts at % or above.
	JR	C,.none		; Space, line end and other low bytes.
	PUSH	HL		; Everything else is searched for in OPTAB.
	PUSH	BC
	LD	HL,OPTAB
	LD	B,A		; The source byte is held in B for the walk.
.next:	LD	A,(HL)
	OR	A		; A zero first byte ends the table.
	JR	Z,.out
	INC	HL		; Three bytes an entry: byte, level, number.
	CP	B
	JR	Z,.hit		; Found: HL at its level byte.
	INC	HL
	INC	HL		; Skip level and number.
	JR	.next
.hit:	LD	A,(HL)
	LD	(OPLV),A	; Level kept for EVAL's comparison.
	INC	HL
	LD	C,(HL)
	LD	A,C
	LD	(OPID),A	; Number kept to pick the routine.
	POP	BC
	POP	HL
	CP	3		; Shifts are numbers 3 and 4.
	JR	Z,.shift	; Both shifts need the doubled-byte check.
	CP	4
	JR	Z,.shift
	CP	9		; Number 9 is remainder.
	JR	NZ,.lvl
	PUSH	HL		; Atom's tokenizer reads % then 0 or 1 as a
	INC	HL		; binary number even here, and so it is an
	LD	A,(HL)		; error after a value.
	POP	HL
	AND	$FE		; '0' and '1' differ only in bit 0.
	CP	'0'
	JP	Z,EREXPR	; The tokenizer's reading makes this an error.
.lvl:	LD	A,(OPLV)	; Back to the level, with NZ for found.
	OR	A
	RET
.shift:	PUSH	HL		; The second byte of << or >> must match.
	LD	A,(HL)		; Compare the operator's byte with the next.
	INC	HL
	CP	(HL)
	POP	HL
	JP	NZ,EREXPR
	JR	.lvl		; Doubled: a shift after all.
.out:	POP	BC		; Restore what the search borrowed.
	POP	HL
.none:	XOR	A		; A of 0 and Z: no operator.
	RET
OPTAB:	DB	'+',5,5		; how tightly each binds, as in Atom.
	DB	'-',5,6
	DB	'*',6,7
	DB	'|',1,0
	DB	'&',3,2
	DB	'/',6,8		; Divide, binding as * does.
	DB	'%',6,9		; Remainder, binding as * does.
	DB	'<',4,3		; Left shift: two bytes, checked in OPFIND.
	DB	'>',4,4		; Right shift, likewise.
	DB	'^',2,1		; Exclusive or, above |.
	DB	0		; A zero byte ends the table.

; UNARY reads prefixes then a value. Minus and not recurse, so they guard the
; stack; plus does nothing and loops. Returns C:DE and B.
UNARY:	CALL	SKIPB
	CP	'+'		; Unary plus is passed and has no effect.
	JR	Z,.plus
	CP	'-'		; Minus and complement need their value first.
	JR	Z,.minus
	CP	'~'
	JR	NZ,PRIMARY	; Anything else starts a value.
	INC	HL		; Complement all 24 bits.
	CALL	GUARD		; Deep chains of ~ could reach the heap.
	CALL	UNARY		; Its value, itself perhaps prefixed.
	CALL	UNKIND		; Kind first, as the value does not affect it.
	LD	A,E
	CPL
	LD	E,A
	LD	A,D
	CPL			; The middle byte, then the top.
	LD	D,A
	LD	A,C
	CPL			; All three bytes flipped.
	LD	C,A
	RET			; C:DE now holds the complement.
.plus:	INC	HL
	JR	UNARY		; Loop rather than recurse: no stack is used.
.minus:	INC	HL		; Past the minus.
	CALL	GUARD		; Deep chains of - could reach the heap.
	CALL	UNARY
	CALL	UNKIND		; As for complement.
	XOR	A		; Negate all 24 bits, as Atom does, with no
	SUB	E		; overflow test.
	LD	E,A
	LD	A,0		; LD keeps the borrow for the middle byte.
	SBC	A,D
	LD	D,A
	LD	A,0		; And again for the top byte.
	SBC	A,C
	LD	C,A
	RET

; UNKIND sets a value's kind after unary minus or not. A forward value cannot
; take either, having no tree to keep them. A relocatable negated or
; complemented cannot be corrected by a page offset.
UNKIND:	BIT	7,B
	JP	NZ,ERFWD
	INC	B
	DEC	B		; Tests B for absolute.
	RET	Z
	LD	B,VK_ERR	; A kind that a driver will refuse if used.
	RET

; PRIMARY reads one value, A its first byte: brackets, here or hexadecimal,
; binary, a character, a private name, a number, LOW or HIGH, or a symbol.
PRIMARY:
	LD	(ERRP),HL	; Errors in this value point at its start.
	CP	'('		; Each form has a branch of its own below.
	JP	Z,.paren	; Brackets, then the literals by first byte.
	CP	'$'
	JP	Z,.dollar
	CP	'%'
	JP	Z,.binary	; Binary, with a leading %.
	CP	$27		; The apostrophe, as a number.
	JP	Z,CHARLIT
	CP	'.'		; A period: a private name, with its dot.
	JP	Z,.priv
	LD	D,HIGH(CLS)	; Class 0 cannot start a value.
	LD	E,A
	LD	A,(DE)
	OR	A
	JP	Z,EREXPR
	CP	'A'		; Digits sort below letters.
	JP	C,NUMBER
	XOR	A		; A global name.
	LD	(PRIVF),A	; Tell LOOKUP this is global.
	CALL	GETNAME		; Reads the name, folded and hashed.
	LD	A,(NAMLEN)	; LOW and HIGH are functions only if a bracket
	CP	3		; follows; otherwise they are plain symbols.
	JR	Z,.low
	CP	4
	JP	NZ,SYMVAL	; Other lengths must be symbols.
	LD	DE,TXTHIGH	; Length 4: only HIGH can be a function.
	LD	B,VK_HI		; B carries the transform to apply.
	JR	.func
.low:	LD	DE,TXTLOW	; Length 3: only LOW can be a function.
	LD	B,VK_LOW
.func:	LD	C,A		; C counts the name's length.
	PUSH	HL
	LD	HL,NAMBUF	; Compare the name with the function's text.
.cmp:	LD	A,(DE)		; One character at a time.
	CP	(HL)
	JR	NZ,.sym
	INC	DE
	INC	L		; NAMBUF does not cross a page in this name.
	DEC	C		; C ran out: it is the function's name.
	JR	NZ,.cmp
	POP	HL		; Blanks are allowed before the bracket.
	CALL	SKIPB		; A bracket decides between function and name.
	CP	'('
	JP	NZ,SYMVAL
	INC	HL		; HL moves inside the bracket.
	PUSH	BC		; BC holds the transform over the argument.
	CALL	EVAL0		; Any expression may be the argument.
	CALL	CLOSEP		; Its bracket must close.
	POP	AF		; A is the transform, popped from B.
	BIT	7,B		; A forward argument takes the transform as
	JR	NZ,.pend	; its kind, to be applied at the patch.
	CP	VK_HI
	JR	NZ,.lowv	; HIGH: the middle byte becomes the value.
	LD	E,D		; HIGH of a value is its bits 8 to 15.
	LD	A,B
	CP	VK_REL		; High byte of a relocatable: a marked byte.
	LD	B,VK_HIGH	; This LD leaves the Z of the compare.
	JR	Z,.top
	OR	A		; Of an absolute: absolute.
	JR	NZ,.bad
	LD	B,A		; Zero: absolute stays absolute.
	JR	.top		; Of anything else: uncorrectable.
.lowv:	LD	A,B		; LOW of a marked byte means nothing here.
	CP	VK_HIGH		; Kinds 0 and 1 have a sensible low byte.
	JR	NC,.bad
	LD	B,0		; Low byte of an address is absolute.
.top:	LD	D,0		; LOW and HIGH both clear the upper bytes.
	LD	C,0
	RET
.bad:	LD	B,VK_ERR	; Keep the value, with a kind a driver refuses.
	JR	.top		; Rejoin so the value is still cleared.
.pend:	LD	C,A
	LD	A,B		; One transform on a plain forward value only.
	AND	VK_LOW+VK_HI
	JP	NZ,ERFWD	; LOW(HIGH(F)) cannot be held in an entry.
	LD	A,B
	OR	C		; The transform joins the kind.
	LD	B,A
	LD	C,0		; Spread the addend's sign over the top byte,
	LD	A,E		; as if the transform had not touched it.
	RLCA
	SBC	A,A
	LD	C,A
	RET
.sym:	POP	HL		; Drop the source saved at the compare.
	JP	SYMVAL
.paren:	INC	HL		; HL moves inside the bracket.
	CALL	EVAL0
	JP	CLOSEP
.priv:	INC	HL		; HL moves to the name itself.
	CALL	NAMEQ		; The name after the period must start well.
	LD	A,1
	LD	(PRIVF),A	; Tell LOOKUP this is private.
	CALL	GETNAME
	JP	SYMVAL
.dollar:
	INC	HL		; $ alone is the cursor; followed by a name's
	LD	D,HIGH(CLS)	; Is a name's character next?
	LD	E,(HL)
	LD	A,(DE)
	OR	A
	JR	NZ,.hex		; Non-zero class: digits, or an error below.
	CALL	HERE		; $ is relocatable.
	LD	BC,VK_REL*256	; B of VK_REL, C of 0.
	RET
.hex:	LD	C,16		; Hexadecimal digits after the $.
	JR	.digits
.binary:
	INC	HL
	LD	A,(HL)		; A % where a value goes must be binary.
	AND	$FE
	CP	'0'
	JP	NZ,EREXPR
	LD	C,2		; Base 2 from here.
.digits:
	CALL	DIGITS		; Prefixed digits must end the name run.
	LD	B,HIGH(CLS)	; BC is the class table entry for this byte.
	LD	C,(HL)
	LD	A,(BC)
	OR	A		; A letter after digits is an error.
	JP	NZ,ERNUM
	LD	BC,0		; Absolute, top byte zero.
	RET

; CLOSEP requires a closing bracket, then passes it.
CLOSEP:	CALL	SKIPB
	CP	')'
	JP	NZ,EREXPR	; A missing bracket fails here.
	INC	HL
	RET
TXTLOW:	DB	"LOW"
TXTHIGH:
	DB	"HIGH"

; SYMVAL returns the value of the name in NAMBUF. A defined symbol gives its
; value, kind and sign; an undefined one becomes the expression's forward
; symbol, of which there can be only one. Keeps HL.
SYMVAL:	PUSH	HL
	CALL	LOOKUP		; Makes the record at first mention.
	BIT	7,A		; Bit 7 of the flags: defined.
	JR	Z,.fwd
	LD	C,A		; Keep the flags for the sign below.
	INC	HL
	INC	HL
	LD	E,(HL)		; The value word, low then high.
	INC	HL
	LD	D,(HL)
	RRCA			; Kind is in bits 4 and 5 of the flags.
	RRCA
	RRCA
	RRCA
	AND	3
	LD	B,A		; B takes the two kind bits.
	LD	A,C		; The sign last, for the Z flag it leaves.
	AND	FLNEG		; A negative equate gets a top byte of FFh.
	LD	C,0
	POP	HL		; POP keeps Z for the conditional return.
	RET	Z
	DEC	C		; C goes from 0 to FFh.
	RET
.fwd:	LD	A,(FSYM+1)	; Two forward symbols can never combine.
	OR	A
	JP	NZ,ERFWD
	LD	(FSYM),HL	; This symbol becomes the expression's one.
	LD	HL,(ERRP)	; The column travels to the pending entry.
	LD	DE,(LINEP)
	OR	A
	SBC	HL,DE		; HL is the offset within the line.
	INC	L
	LD	A,L		; The column, from one, in a byte.
	LD	(FCOL),A
	LD	DE,0		; The value so far is an addend of zero.
	LD	BC,VK_FWD*256	; B of VK_FWD, C of 0.
	POP	HL
	RET

; HERE returns DE, the address of the cursor: memory less DELTA. Keeps BC, HL.
HERE:	LD	DE,(PTR)
	PUSH	HL		; HL must survive for the parser.
	LD	HL,(DELTA)
	EX	DE,HL
	OR	A
	SBC	HL,DE		; Cursor less DELTA.
	EX	DE,HL
	POP	HL
	RET
