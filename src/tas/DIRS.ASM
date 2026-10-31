; The directives: ORG, DS, ALIGN, DB, DW and the string forms. Each handler is
; entered from OPERATE with HL at its operands and ends at STMTEND.
DIRTAB:	DW	DOBAD		; Handlers by directive number; 0 is EQU.
	DW	DOORG
	DW	DODB
	DW	DODW		; 3, DW.
	DW	DODS		; 4, DS.
	DW	DOALIGN		; 5, ALIGN.
	DW	DOCSTR		; 6, CSTR.
	DW	DOPSTR		; 7, PSTR.
	DW	DOISTR		; 8, ISTR.
	DW	DOINCB		; 9, INCBIN.

; DOBAD: EQU with no name before it reaches the directive table.
DOBAD:	JP	ERUNK

; DOINCB: INCBIN is recognised so that it can be refused by name of error.
DOINCB:	JP	ERDIR

; DOORG sets the cursor. Before any byte exists it only moves the base address,
; so several ORGs may precede the code. After bytes exist it may only go
; forward, and the gap fills with zeros as Atom's COM has it.
DOORG:	CALL	EXPRCON
	LD	A,B		; A driver cannot move by a relocatable.
	CALL	ABSQ		; Kinds must be absolute in a driver.
	PUSH	HL
	LD	HL,(PTR)	; Has anything been emitted or reserved yet?
	LD	BC,(IMGBASE)	; Same as the start: nothing yet.
	OR	A
	SBC	HL,BC
	JR	NZ,.later	; Bytes exist: the slower path.
	LD	HL,(IMGBASE)	; No: address DE will be at memory IMGBASE.
	OR	A
	SBC	HL,DE		; DELTA is memory less address.
	LD	(DELTA),HL	; All later addresses follow from this.
	POP	HL
	JP	STMTEND
.later:	PUSH	DE
	CALL	HERE		; Yes: the gap is the new address less the
	POP	BC		; BC is the target address.
	LD	H,B
	LD	L,C
	OR	A
	SBC	HL,DE		; cursor, and going backward is refused.
	JP	C,ERBACK	; Backward is refused.
	LD	B,H
	LD	C,L		; BC is the gap.
	POP	HL
	JR	GAP		; Zeros to the target, then the line's end.

; DODS handles DS count and DS count,fill. Without a fill the bytes are a gap,
; which is zeros in the file and no statement. With one they are emitted.
DODS:	CALL	EXPRCON
	LD	A,B		; A driver's sizes cannot depend on its page.
	CALL	ABSQ		; A kind is refused in a driver.
	LD	B,D
	LD	C,E		; BC is the count.
	CALL	SKIPB
	CP	','		; A comma means there is a fill byte.
	JR	NZ,GAP		; No comma: a gap, with no statement.
	INC	HL		; HL moves to the next item.
	PUSH	BC
	CALL	EXPRCON
	LD	A,B
	CALL	ABSQ		; A kind is refused in a driver.
	LD	A,E		; DS takes the low byte of the fill.
	POP	BC		; BC is the count.
	JR	FILLD		; Emit BC copies of the low byte.

; GAP reserves BC bytes of zeros, with no statement, then ends the statement.
; The break it leaves in the addresses starts a new region after it.
GAP:	LD	A,$FF		; No kind can follow this one.
	LD	(DBGKIND),A
	XOR	A		; Zero is the gap's byte.
	JR	FILL

; FILLD emits BC bytes of A as data the debug file should see.
FILLD:	PUSH	AF		; The byte waits for the region's entry.
	LD	A,B		; Nothing to record for no bytes.
	OR	C
	LD	A,1		; Kind 1: bytes.
	CALL	NZ,DBGITEM
	POP	AF

; FILL emits BC bytes of A at the cursor, then ends the statement. A run that
; would pass the room left goes to the window's hook. Takes HL at the source.
FILL:	LD	(FILLB),A
	LD	(SRCP),HL	; HL is needed for pointers here.
	LD	A,B
	OR	C
	JR	Z,.done		; A zero count is legal and does nothing.
	LD	HL,(PTR)	; The new cursor, unless memory wraps.
	ADD	HL,BC
	JP	C,FULLFIL	; Past the top of memory.
	EX	DE,HL
	LD	HL,(HEAPLO)	; Two pages stay free below the heap.
	DEC	H
	DEC	H		; Room for one line's output must remain.
	OR	A
	SBC	HL,DE
	JP	C,FULLFIL	; It would reach the heap.
	LD	HL,(PTR)
	LD	(PTR),DE	; The cursor moves past all of it.
	LD	A,(FILLB)	; The fill byte.
	LD	(HL),A		; Write the first byte, then let LDIR copy it
	DEC	BC		; along the remaining BC-1 bytes.
	LD	A,B
	OR	C
	JR	Z,.done		; A one-byte fill is finished.
	LD	D,H
	LD	E,L
	INC	DE		; DE one past HL.
	LDIR			; The ripple copy.
.done:	LD	HL,(SRCP)	; Back to the source.
	JP	STMTEND

; DOALIGN pads with zeros up to the next multiple of the boundary. A boundary
; must be positive and a driver's must be absolute.
DOALIGN:
	CALL	EXPRCON
	LD	A,C
	OR	A
	JP	NZ,ERRNG	; A negative boundary is refused.
	LD	A,D
	OR	E
	JP	Z,ERRNG		; So is zero.
	LD	A,B
	CALL	ABSQ		; A kind is refused in a driver.
	PUSH	HL
	PUSH	DE
	CALL	HERE		; The cursor's address, in DE.
	POP	BC		; BC is the boundary.
	PUSH	BC
	CALL	MODU16		; HL becomes the cursor modulo the boundary.
	POP	BC		; BC is the boundary again.
	LD	A,H
	OR	L
	JR	Z,.none		; Already on a boundary: no padding at all.
	EX	DE,HL		; The padding is the boundary less remainder.
	LD	H,B
	LD	L,C
	OR	A
	SBC	HL,DE		; Boundary less remainder.
	LD	B,H
	LD	C,L		; BC is the padding.
.none:	LD	A,H		; Zero here only when no padding is needed.
	OR	L
	POP	HL		; HL returns to the source text.
	JP	Z,STMTEND	; No padding: nothing is emitted.
	XOR	A		; Zeros, as Atom's padding is, and emitted.
	JR	FILLD

; MODU16 sets HL to DE modulo BC, both unsigned, by restoring division. Sixteen
; rounds shift DE's bits into HL. Changes A and DE; keeps BC.
MODU16:	LD	A,16
	LD	HL,0		; The remainder starts empty.
.loop:	EX	DE,HL		; Next dividend bit moves into the remainder.
	ADD	HL,HL
	EX	DE,HL		; The bit goes out through carry.
	ADC	HL,HL		; Into the remainder.
	JR	C,.sub		; A remainder past 16 bits must exceed BC.
	OR	A
	SBC	HL,BC		; Try subtracting the divisor,
	JR	NC,.next
	ADD	HL,BC		; and undo it if it did not fit.
	JR	.next		; The next round.
.sub:	OR	A
	SBC	HL,BC		; Subtract: the bit past 16 said it fits.
.next:	DEC	A
	JR	NZ,.loop	; Sixteen rounds of the division.
	RET

; ABSQ takes a value's kind in A. A driver build refuses anything but absolute;
; other builds accept every kind. Changes A.
ABSQ:	OR	A
	RET	Z		; Absolute passes always.
	LD	A,(DRVMODE)
	OR	A
	RET	Z		; Not a driver: any kind passes.
	JP	ERREL		; Refused in a driver.

; DODB emits a list of bytes and strings. A forward value leaves a zero and a
; pending reference; a known one gives its low byte. $ moves item by item.
DODB:
.item:	CALL	ROOMQ		; A long line needs room item by item.
	CALL	SKIPB		; Each item starts here.
	CP	'"'		; A double quote starts a string item.
	JR	NZ,.value
	XOR	A		; Mode 0 is a plain string with no ending.
	CALL	STRING		; STRING emits and leaves HL after the quote.
	JR	.more
.value:	CALL	EXPR		; A value item.
	LD	A,1		; Kind 1 for the debug file: bytes.
	CALL	DBGITEM
	PUSH	HL		; HL is kept while the field is made.
	BIT	7,B		; Bit 7 of the kind: a forward reference.
	JR	NZ,.fwd
	LD	A,E
	LD	DE,(PTR)	; The cursor, for the byte.
	LD	(DE),A		; Its low byte goes out, whatever the range.
	INC	B		; Only a non-absolute value can need a mark.
	DEC	B		; Z if absolute.
	LD	A,FK_TRNC
	CALL	NZ,MARKF
	LD	DE,(PTR)
	INC	DE
	LD	(PTR),DE	; The cursor passes the byte.
	JR	.next
.fwd:	LD	DE,(PTR)	; The field waits for the symbol with a zero.
	XOR	A
	LD	(DE),A		; Zero until the symbol is defined.
	LD	A,FK_TRNC
	CALL	PENDDATA
	LD	HL,(PTR)
	INC	HL
	LD	(PTR),HL	; The cursor passes the byte.
.next:	POP	HL		; The source pointer again.
.more:	CALL	SKIPB		; The next byte after the item.
	CP	','		; A comma means another item must follow.
	JP	NZ,STMTEND	; No comma: the statement ends.
	INC	HL
	JR	.item

; DODW emits a list of words, little-endian. No strings; a forward value leaves
; two zero bytes and a pending reference.
DODW:	CALL	ROOMQ		; A long line needs room item by item.
	CALL	EXPR		; Each value of the list in turn.
	LD	A,2		; Kind 2 for the debug file: words.
	CALL	DBGITEM
	PUSH	HL
	BIT	7,B		; Bit 7 of the kind: a forward reference.
	JR	NZ,.fwd
	LD	HL,(PTR)
	LD	(HL),E		; Words are little-endian in the image.
	INC	HL
	LD	(HL),D		; Then high byte.
	INC	HL
	LD	DE,(PTR)	; The field's start, for a driver's mark.
	LD	(PTR),HL	; The cursor moves past both.
	INC	B		; Only a non-absolute value can need a mark.
	DEC	B		; Z if absolute.
	LD	A,FK_WORD
	CALL	NZ,MARKF
	JR	.next
.fwd:	LD	HL,(PTR)	; The field waits for the symbol with zeros.
	XOR	A
	LD	(HL),A		; Placeholders, both bytes.
	INC	HL
	LD	(HL),A
	INC	HL
	LD	DE,(PTR)
	LD	(PTR),HL	; The cursor moves past both.
	LD	A,FK_WORD
	CALL	PENDDATA
.next:	POP	HL
	CALL	SKIPB		; What follows this value?
	CP	','
	JP	NZ,STMTEND	; No comma: the statement ends.
	INC	HL
	JR	DODW		; The comma is passed: the next word follows.

; PENDDATA queues a pending reference for a data item. Takes A the field's kind
; if plain, DE the field, B the value's kind, and FSYM, FADD and FCOL from EXPR.
PENDDATA:
	LD	C,A		; In a driver the addend must be absolute.
	LD	A,B
	AND	3		; Bits 0 and 1 of the kind.
	PUSH	BC
	CALL	ABSQ		; ABSQ uses A; the kind is kept.
	POP	BC
	LD	A,B
	AND	VK_LOW+VK_HI	; LOW(F) or HIGH(F) replaces the plain kind.
	JR	Z,.plain
	LD	C,FK_LOW
	AND	VK_LOW		; LOW has its bit set.
	JR	NZ,.plain
	LD	C,FK_HIGH
.plain:	LD	A,C
	LD	HL,(FSYM)	; The symbol the field waits on.
	LD	BC,(FADD)	; Addend into C and column into B together.
	JP	PENDH		; Queues the reference.

; DOCSTR, DOPSTR and DOISTR handle one string on a statement, each with its own
; ending mode for STRING: 1 a zero, 2 a count before it, 3 bit 7 on its last.
DOCSTR:	LD	A,1		; Mode 1 for STRING.
	JR	ALONE

; DOPSTR is PSTR, with a count before the text.
DOPSTR:	LD	A,2		; Mode 2 for STRING.
	JR	ALONE

; DOISTR is ISTR, with bit 7 on the last byte.
DOISTR:	LD	A,3		; Mode 3 for STRING.

; ALONE requires the one quoted string, A its mode, and ends the statement.
ALONE:	LD	B,A		; B is the mode over SKIPB.
	CALL	SKIPB		; The quote must come first.
	CP	'"'		; A string form without a string is an error.
	JP	NZ,ERSTR
	LD	A,B
	CALL	STRING		; The string's bytes go out.
	JP	STMTEND		; Only a comment may follow.
