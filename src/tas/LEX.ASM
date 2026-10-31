; Text: blanks, names, numbers, characters and strings. HL is the source, and is
; left after what was read.

; SKIPB passes spaces and tabs. Returns A the first other byte.
SKIPB:	LD	A,(HL)
	CP	' '
	JR	Z,.on
	CP	9		; A tab counts as a blank too.
	RET	NZ
.on:	INC	HL
	JR	SKIPB

; GETNAME reads a name at HL into NAMBUF, folded to upper case, setting NAMLEN
; and HASHV. NAMBUF ends a page, so the ninth character shows as C wrapping to
; zero and needs no counter. Changes A, BC and DE.
GETNAME:
	LD	BC,NAMBUF
	LD	D,HIGH(CLS)	; D stays on the class table's page.
	XOR	A		; The hash starts at 0 and lives in A'.
	EX	AF,AF'
.loop:	LD	E,(HL)		; A class of 0 ends the name.
	LD	A,(DE)
	OR	A
	JR	Z,.end		; Stop at the first byte that is not a name's.
	LD	(BC),A		; Stored folded, in BC's place.
	LD	E,A		; Hash: rotate, then mix in the character.
	EX	AF,AF'		; The hash waits in A' between characters.
	RLCA
	XOR	E
	EX	AF,AF'
	INC	HL		; Past the character.
	INC	C		; C wraps to zero after the eighth.
	JR	NZ,.loop
	LD	E,(HL)		; The ninth byte's class comes next.
	LD	A,(DE)		; A class of zero ends the name exactly here.
	OR	A
	JP	NZ,GETLONG	; A ninth character needs a long-name directive.
.end:	EX	AF,AF'		; The hash comes back from A'.
	LD	(HASHV),A
	LD	A,C		; The length comes from how far C moved.
	SUB	LOW(NAMBUF)	; C started at NAMBUF's low byte.
	LD	(NAMLEN),A
	RET

; NUMBER reads a literal starting with a digit. As in Atom the whole run of name
; characters is one token, and its last character picks the base: H, B or none.
; Returns DE, with BC 0 for an absolute value that fits 16 bits.
NUMBER:	PUSH	HL
	LD	D,HIGH(CLS)	; D keeps the class table's page.
.run:	LD	E,(HL)		; Find the end of the run.
	LD	A,(DE)
	OR	A
	JR	Z,.end		; The run ends at the first non-name byte.
	LD	C,A		; C ends up holding its last character.
	INC	HL
	JR	.run
.end:	LD	(NUMEND),HL	; Kept: HL goes back to convert the digits.
	POP	HL		; HL back at the run's start.
	LD	A,C		; The suffix selects the radix in C.
	LD	C,16
	CP	'H'		; A last byte of H means hexadecimal.
	JR	Z,.suffix
	LD	C,2
	CP	'B'		; B means binary.
	JR	Z,.suffix
	LD	C,10
	CALL	DIGITS		; Decimal has no suffix.
	JR	.check		; Digits must reach the end of the run.
.suffix:
	CALL	DIGITS
	INC	HL		; Step over the H or B.
.check:	PUSH	DE
	LD	DE,(NUMEND)	; Compare HL with the run's end.
	OR	A
	SBC	HL,DE		; The digits must have stopped at the end.
	EX	DE,HL		; DE back to the value, HL at the run's end.
	POP	DE
	JP	NZ,ERNUM
	LD	BC,0		; Absolute, top byte zero.
	RET

; DIGITS reads digits at HL in radix C, stopping at the first that is not one.
; Returns DE the value, refusing more than 16 bits. Changes A and B.
DIGITS:	LD	DE,0
.loop:	LD	A,(HL)
	CP	' '		; A control byte would fold onto a digit.
	RET	C		; Below space: stop, no digit.
	OR	$20		; Bit 5 folds a letter to lower case.
	SUB	'0'		; Digits have it set already.
	CP	10
	JR	C,.digit	; Decimal digits are done.
	SUB	'a'-'0'		; Letters a to f follow digits.
	CP	6		; Six letters are valid hexadecimal digits.
	RET	NC
	ADD	A,10		; A through F are 10 through 15.
.digit:	CP	C		; A digit of a larger radix ends the number.
	RET	NC		; Stops before a digit too large for C.
	PUSH	HL
	LD	B,C		; B counts radix additions: a short multiply.
	LD	HL,0		; HL will be value times radix.
.mul:	ADD	HL,DE		; Value times radix goes up in HL.
	JP	C,ERNUM		; Carry: past 16 bits.
	DJNZ	.mul
	ADD	A,L		; Then add in the digit.
	LD	L,A
	JR	NC,.nc		; The digit's carry goes to H.
	INC	H
	JP	Z,ERNUM		; H wrapping past FFh: past 16 bits.
.nc:	EX	DE,HL		; The value goes back into DE.
	POP	HL
	INC	HL		; Past the digit.
	JR	.loop

; CHARLIT reads a character literal, HL at its apostrophe. Straight after a name
; character Atom takes the apostrophe as punctuation, so it is an error there.
; Returns DE the byte and BC 0.
CHARLIT:
	DEC	HL		; Look at the byte before the apostrophe.
	LD	D,HIGH(CLS)
	LD	E,(HL)		; Class of the previous byte.
	LD	A,(DE)
	OR	A
	JP	NZ,EREXPR	; Not zero: it follows a name.
	INC	HL
	INC	HL		; The apostrophe, then its payload.
	LD	A,(HL)
	INC	HL
	CP	$27		; An empty literal is refused.
	JP	Z,ERSTR
	CP	'\\'		; A backslash starts an escape.
	JR	NZ,.plain
	CALL	ESCAPE
	JR	.close
.plain:	CP	' '		; A plain character must be printable.
	JP	C,ERSTR
	CP	$7F		; DEL and above are refused.
	JP	NC,ERSTR
.close:	LD	E,A		; The value is one byte.
	LD	D,0
	LD	A,(HL)
	INC	HL		; Exactly one character, then the apostrophe.
	CP	$27
	JP	NZ,ERSTR
	LD	BC,0		; Absolute, top byte zero.
	RET

; ESCAPE decodes the selector at HL, just after a backslash, into A, passing
; it. \xHH takes two hex digits. An unknown selector is an error. Keeps B, DE.
ESCAPE:	LD	A,(HL)
	INC	HL
	CP	'x'		; \xHH is the two-digit form.
	JR	Z,.hex
	PUSH	HL		; Search the table with A kept.
	LD	C,7		; ESCTAB has seven selector and byte pairs.
	LD	HL,ESCTAB
.next:	CP	(HL)		; A selector match gives Z, tested after INC.
	INC	HL
	JR	Z,.hit
	INC	HL
	DEC	C		; Count down the pairs.
	JR	NZ,.next
	JP	ERSTR
.hit:	LD	A,(HL)		; The byte the selector stands for.
	POP	HL
	RET
.hex:	CALL	HEX1
	ADD	A,A		; High digit up to the high nibble.
	ADD	A,A
	ADD	A,A
	ADD	A,A
	LD	C,A
	CALL	HEX1		; Low digit next.
	OR	C		; C is the high nibble.
	RET

; HEX1 reads one hexadecimal digit at HL into A, or refuses the string.
HEX1:	LD	A,(HL)
	INC	HL
	CP	' '		; Below space is no digit.
	JP	C,ERSTR
	OR	$20		; Bit 5 folds letters to lower case.
	SUB	'0'
	CP	10
	RET	C		; Decimal digits are done.
	SUB	'a'-'0'
	CP	6		; Six letters are valid.
	JP	NC,ERSTR
	ADD	A,10
	RET
; Each escape's selector, then the byte it stands for.
ESCTAB:	DB	'0',0,'n',LF
	DB	'r',CR,'t',9
	DB	$27,$27,'"','"'
	DB	'\\','\\'

; STRING emits a quoted string at the cursor, HL at the quote, A its mode: 0
; plain, 1 ending in zero, 2 led by its count, 3 with bit 7 on its last byte.
; Stops with HL after the closing quote.
STRING:	LD	(SMODE),A
	LD	(ERRP),HL	; Errors in a string point at its start.
	LD	DE,(PTR)
	CP	2		; A counted string leaves room for the count.
	JR	NZ,.start
	INC	DE
.start:	INC	HL
	LD	B,254		; Atom's limit on a string's raw length.
.loop:	LD	A,(HL)		; Take the next raw byte.
	INC	HL
	CP	'"'		; A closing quote ends the text.
	JR	Z,.end
	DEC	B		; B has counted down to the limit.
	JP	Z,ERSTR
	CP	' '		; A control byte, or the line's end.
	JP	C,ERSTR		; Either leaves the string unterminated.
	CP	$7F		; DEL and above are refused.
	JP	NC,ERSTR
	CP	'\\'		; A backslash starts an escape.
	JR	NZ,.put
	CALL	ESCAPE
.put:	LD	(DE),A		; Bytes go straight into the image.
	INC	DE
	JR	.loop
.end:	LD	A,(SMODE)	; The mode decides what comes after the text.
	OR	A
	JR	Z,.done		; Plain strings need nothing more.
	DEC	A		; Mode 1: A is zero here, the terminator.
	JR	NZ,.count
	LD	(DE),A		; The zero after the text.
	INC	DE
	JR	.done
.count:	DEC	A		; Mode 2: fill in the count.
	JR	NZ,.bit7	; Mode 3 goes on below.
	PUSH	HL
	LD	HL,(PTR)	; The count's place, then the span from it.
	EX	DE,HL
	PUSH	HL		; Hold the end while the span is worked out.
	OR	A
	SBC	HL,DE
	DEC	L		; The span includes the count byte itself.
	EX	DE,HL		; The place in HL, the count in E.
	LD	(HL),E
	POP	DE		; DE back at the end, HL the source.
	POP	HL
	JR	.done
.bit7:	PUSH	HL		; Mode 3: an empty ISTR has no last byte.
	LD	HL,(PTR)
	OR	A		; Empty if the end equals the start.
	SBC	HL,DE
	POP	HL
	JR	Z,.done
	DEC	DE		; Otherwise set bit 7 on the last byte.
	LD	A,(DE)
	OR	$80		; ISTR's mark on its last byte.
	LD	(DE),A
	INC	DE
.done:	LD	A,E		; E is the string's end, low byte.
	PUSH	HL		; An empty string stays out of the debug file.
	LD	HL,PTR		; Against where the string began.
	CP	(HL)
	JR	NZ,.text	; The low bytes alone can tell them apart.
	LD	A,D
	INC	HL
	CP	(HL)
.text:	LD	A,3		; Kind 3 for the debug file: text.
	CALL	NZ,DBGITEM
	POP	HL
	LD	(PTR),DE	; The cursor moves past all of it.
	RET
