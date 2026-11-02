; Errors. Every error stops the build and prints file, line, column and message.
; Most entries are three bytes: LD A with the message's number, then 01h, the
; opcode of LD BC,nn, which takes the next entry's load as its operand. So each
; entry keeps its number in A and runs on through the rest into ERROR.

; The command line named no source.
ERUSE:	LD	A,1
	DB	1		; LD BC,nn: passes over ERBEG's load.
; No statement can start with this byte.
ERBEG:	LD	A,2
	DB	1		; LD BC,nn: passes over ERUNK's load.
; A name that is no operation.
ERUNK:	LD	A,3
	DB	1		; LD BC,nn: passes over ERLONG's load.
; A name past its length.
ERLONG:	LD	A,4
	DB	1		; LD BC,nn: passes over ERNUM's load.
; A malformed number.
ERNUM:	LD	A,5
	DB	1		; LD BC,nn: passes over ERSTR's load.
; A malformed string or character.
ERSTR:	LD	A,6
	DB	1		; LD BC,nn: passes over EREXPR's load.
; An expression is missing or malformed.
EREXPR:	LD	A,7
	DB	1		; LD BC,nn: passes over ERRNG's load.
; A value that does not fit its place.
ERRNG:	LD	A,8
	DB	1		; LD BC,nn: passes over ERFWD's load.
; A forward expression needs more than a pending entry holds.
ERFWD:	LD	A,9
	DB	1		; LD BC,nn: passes over ERKNOW's load.
; This value must be known here.
ERKNOW:	LD	A,10
	DB	1		; LD BC,nn: passes over ERDUP's load.
; A name defined twice.
ERDUP:	LD	A,11
	DB	1		; LD BC,nn: passes over ERUND's load.
; A symbol never defined.
ERUND:	LD	A,12
	DB	1		; LD BC,nn: passes over ERPRIV's load.
; A private label left undefined as its scope closed.
ERPRIV:	LD	A,13
	DB	1		; LD BC,nn: passes over ERSCOP's load.
; A private name with no global label before it.
ERSCOP:	LD	A,14
	DB	1		; LD BC,nn: passes over ERFAR's load.
; A jump past a signed byte.
ERFAR:	LD	A,15
	DB	1		; LD BC,nn: passes over ERTEXT's load.
; Text after a statement.
ERTEXT:	LD	A,16
	DB	1		; LD BC,nn: passes over ERFULL's load.
; The arena has run out.
ERFULL:	LD	A,17
	DB	1		; LD BC,nn: passes over ERLINE's load.
; A line too long for the window.
ERLINE:	LD	A,18
	DB	1		; LD BC,nn: passes over ERFILE's load.
; A source file that cannot be opened.
ERFILE:	LD	A,19
	DB	1		; LD BC,nn: passes over ERINCL's load.
; A malformed %INCLUDE.
ERINCL:	LD	A,20
	DB	1		; LD BC,nn: passes over ERCYC's load.
; A file that includes itself.
ERCYC:	LD	A,21
	DB	1		; LD BC,nn: passes over ERINC2's load.
; Includes nested past the limit.
ERINC2:	LD	A,22
	DB	1		; LD BC,nn: passes over ERDIR's load.
; A directive this assembler does not have.
ERDIR:	LD	A,23
	DB	1		; LD BC,nn: passes over ERDIV0's load.
; Division by zero in an expression.
ERDIV0:	LD	A,24
	DB	1		; LD BC,nn: passes over ERDEEP's load.
; An expression nested past the stack.
ERDEEP:	LD	A,25
	DB	1		; LD BC,nn: passes over ERDISK's load.
; A write that failed: usually a full disk.
ERDISK:	LD	A,26
	DB	1		; LD BC,nn: passes over ERREL's load.
; A value no page offset can correct.
ERREL:	LD	A,27
	DB	1		; LD BC,nn: passes over ERBASE's load.
; A COM or driver that does not start at 0100h.
ERBASE:	LD	A,28
	DB	1		; LD BC,nn: passes over ERBACK's load.
; An ORG below the cursor.
ERBACK:	LD	A,29
	DB	1		; LD BC,nn: passes over ERCOND's load.
; A %IF, %ELSE or %ENDIF out of balance in its file.
ERCOND:	LD	A,32
	DB	1		; LD BC,nn: passes over ERNEED's load.
; A driver with no INIT or REMOVE.
ERNEED:	LD	A,30
	JR	ERROR		; This entry is the last of the run.

; ERFORM reports operands that fit no form, pointing at the mnemonic.
ERFORM:	LD	HL,(MNPOS)	; A form error points at the operation.
	LD	(ERRP),HL	; ERRP had the last token read.
	LD	A,31

; ERROR prints the place and the message numbered A, then ends the build. No
; place is printed before the first line. Never returns.
ERROR:	LD	(ERRNO),A
	LD	HL,(TPATOP)	; Any depth of stack may be left behind.
	LD	SP,HL
	LD	HL,DEFDMA	; What prints now is also kept, for THOR.ERR.
	LD	(ERRTP),HL
	LD	HL,(LINENO)	; Line 0: no source reading has begun.
	LD	A,H
	OR	L
	JR	Z,.msg
	LD	HL,(CURNAME)	; The current file's record has its name.
	LD	DE,NNAME
	ADD	HL,DE
	CALL	PRNAME		; NAME.TYP, without its blanks.
	LD	HL,(LINENO)	; Then the line.
	CALL	PRCOLON
	LD	HL,(ERRP)	; The column is the place in the line.
	LD	DE,(LINEP)	; Less the line's start, plus one.
	OR	A
	SBC	HL,DE
	INC	HL
	CALL	PRCOLON		; The column.
	LD	A,':'		; Then a colon and a space.
	CALL	PRCH
	CALL	PRSP
.msg:	LD	A,(ERRNO)	; Saved through the printing above.
	CALL	MSGOUT
	LD	HL,(UNDEFR)	; An undefined symbol is named as well.
	LD	A,H		; Zero unless one was set.
	OR	L
	JR	Z,.nl
	CALL	PRSP
	LD	HL,(UNDEFR)	; Its flags, just before its name.
	LD	DE,RFLAG
	ADD	HL,DE
	LD	A,(HL)
	PUSH	AF		; Flags survive the period's print.
	AND	FLPRIV		; A private name prints with its period.
	PUSH	HL
	LD	A,'.'
	CALL	NZ,PRCH
	POP	HL
	POP	AF		; The flags again.
	AND	FLLEN		; The record's length, less one.
	INC	A		; B counts the characters to print.
	LD	B,A
.nm:	INC	HL		; The next character of the name.
	LD	A,(HL)
	PUSH	HL		; The BDOS changes all registers.
	PUSH	BC
	CALL	PRCH
	POP	BC
	POP	HL
	DJNZ	.nm		; Each character of the name.
.nl:	LD	HL,TXTNL
	CALL	PRTEXT
	JP	ERREXIT		; Any work file must go.

TXTNL:	ISTR	"\r\n"		; A line's end on the console.

; PRCOLON prints a colon, then HL in decimal with no leading zeros.
PRCOLON:
	XOR	A		; No digit has been shown yet.
	LD	(PRSEEN),A
	PUSH	HL		; The number waits while the colon prints.
	LD	A,':'
	CALL	PRCH
	POP	HL
	LD	DE,10000	; The ten thousands digit.
	CALL	.dig		; .dig drops a leading zero.
	LD	DE,1000		; The thousands digit.
	CALL	.dig
	LD	DE,100		; Hundreds.
	CALL	.dig
	LD	DE,10		; Tens.
	CALL	.dig
	LD	A,L		; What remains is the units.
	ADD	A,'0'
	JR	PRCH
.dig:	LD	A,'0'-1		; A counts how many DE fit in HL.
.sub:	INC	A		; The loop goes one subtraction too far.
	OR	A
	SBC	HL,DE
	JR	NC,.sub
	ADD	HL,DE		; The last subtraction is undone.
	LD	C,A		; C holds the digit from here on.
	LD	A,(PRSEEN)	; A zero prints only after a nonzero.
	OR	A
	JR	NZ,.show
	LD	A,C		; Still in the leading zeros.
	CP	'0'		; Another zero is dropped.
	RET	Z
	LD	(PRSEEN),A	; A non-zero digit ends them.
.show:	LD	A,C
	PUSH	HL		; The rest of the number waits.
	CALL	PRCH
	POP	HL
	RET

; PRSP prints a space.
PRSP:	LD	A,' '

; PRCH prints the character in A. Changes all registers but those the BDOS
; keeps.
PRCH:	LD	E,A
	LD	HL,(ERRTP)	; Bit 7 of L: an error's line is being kept.
	BIT	7,L
	JR	Z,.con		; Off before an error, and past the record.
	LD	(HL),E		; E is still the character.
	INC	L
	LD	(ERRTP),HL
.con:	LD	C,FBCON
	JP	BDOS

; PRTEXT prints the text at HL, which has bit 7 on its last byte.
PRTEXT:	LD	A,(HL)
	AND	$7F		; The mark is not printed.
	PUSH	HL		; The BDOS changes HL.
	CALL	PRCH
	POP	HL
	BIT	7,(HL)		; Tested before the INC, which leaves Z.
	INC	HL
	JR	Z,PRTEXT
	RET

; PRNAME prints the 11-byte file name at HL as NAME.TYP, without its blanks.
PRNAME:	LD	B,8		; Eight of name first.
	CALL	.part
	LD	A,(HL)		; A blank type prints nothing, no period.
	CP	' '
	RET	Z
	PUSH	HL		; Kept while the period prints.
	LD	A,'.'
	CALL	PRCH
	POP	HL
	LD	B,3		; Then three of type.
.part:	LD	A,(HL)		; Up to B characters, the blanks left out.
	INC	HL
	AND	$7F		; Attribute bits are not part of a name.
	PUSH	HL		; Pointer and count stay safe.
	PUSH	BC
	CP	' '		; A blank pads the field; it is not shown.
	CALL	NZ,PRCH
	POP	BC
	POP	HL
	DJNZ	.part		; All B bytes of the field.
	RET
