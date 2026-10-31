; The statement loop: each source line becomes a label, an equate, a directive
; or an instruction. The source pointer stays in HL throughout the parser.

; NEWLINE starts a line with HL at its first byte. It slides the source window
; if the line starts too near the window's end, keeps the line's start for
; error columns, counts the line and checks the room.
NEWLINE:
	LD	A,H
	CP	WNLIMH		; Does this line start on the last page?
	CALL	NC,REFILL	; Yes: the window moves on, a page ahead.
	LD	(LINEP),HL	; Columns are measured from this address.
	LD	(ERRP),HL	; An error now points at the line's start.
	XOR	A		; This line has no debug statement yet.
	LD	(DBGDONE),A
	LD	DE,(LINENO)	; LINENO counts every source line.
	INC	DE
	LD	(LINENO),DE

	CALL	ROOMQ		; Room for the line's bytes, before it is read.

; STMT reads the statement on this line. It finds the first name, decides
; whether it is a label, an instruction, a directive or the name of an equate,
; and leaves for the routine that handles that. A blank line goes straight on.
STMT:	CALL	SKIPB
	LD	(ERRP),HL	; Errors in this statement point here.
	LD	(MNPOS),HL	; Form errors will name the operation.
	CP	'%'		; % at a line's start is a directive.
	JP	Z,PERCENT
	CALL	EOLQ		; A comment, or nothing, on the line.
	JP	Z,LINEEND	; On to the next line.
	CP	'.'		; A period starts a private name.
	JR	Z,.priv
	LD	D,HIGH(CLS)	; Fold the byte through the class table.
	LD	E,A
	LD	A,(DE)		; The byte's class.
	CP	'A'		; A class of 'A' or above is a letter or _.
	JP	C,ERBEG		; Nothing else starts a statement.
	XOR	A		; A of zero marks a global name.
	JR	.name
.priv:	INC	HL		; Past the period.
	CALL	NAMEQ		; A name must follow it.
	LD	A,1		; A of one marks a private name.
.name:	LD	(PRIVF),A	; LOOKUP needs to know which table is meant.
	CALL	GETNAME		; The name, folded, into NAMBUF.
	CALL	SKIPB		; What follows the name?
	CP	':'		; A colon makes it a label, whatever it spells.
	JR	Z,DOLABEL	; So LD: is a legal label.
	LD	A,(PRIVF)	; A private name cannot be an operation.
	OR	A
	JR	NZ,.equ
	CALL	MNLOOK		; Z and DE at the entry if it is an operation.
	JR	Z,OPERATE
.equ:	CALL	ISEQU		; Otherwise only NAME EQU value is left.
	JP	NZ,ERUNK	; Nothing it could be.

; DOEQU finishes NAME EQU value with HL at the value. The symbol record comes
; first since evaluating the value reuses NAMBUF. %DEFINE arrives here too.
; The value must be known now; an equate leaves the private scope open.
DOEQU:	PUSH	HL		; The source waits while the record is found.
	CALL	LOOKUP		; HL is the name's record.
	EX	(SP),HL		; The record waits; HL is the source again.
	CALL	EXPR		; C:DE and B are the value.
	BIT	7,B		; Bit 7 of the kind: not known yet.
	JP	NZ,ERKNOW	; An equate's value must be known now.
	EX	(SP),HL		; HL is the record, the source on the stack.
	CALL	DEFINE		; This also patches what waits on the name.
	POP	HL		; The source again.
	JR	STMTEND		; Only a comment may follow.

; DOLABEL defines the name in NAMBUF as a label, HL at its colon. LABEL: EQU
; value is an equate after all. A global label closes the private scope first.
; If an operation follows the label on the line it is run from here.
DOLABEL:
	INC	HL		; Past the colon.
	CALL	SKIPB		; What follows the colon?
	CALL	ISEQU		; LABEL: EQU value is an equate after all.
	JR	Z,DOEQU
	PUSH	HL		; The source waits over the definition.
	LD	A,(PRIVF)
	OR	A		; Non-zero: a private label.
	JR	NZ,.private	; A private label stays in its scope.
	CALL	CLOSESC		; A global label ends the last scope.
	LD	A,1		; Private labels are legal from now on.
	LD	(SCOPE),A	; SCOPE tells LOOKUP a global has been seen.
.private:
	CALL	LOOKUP		; HL is the label's record.
	PUSH	HL
	CALL	HERE		; DE is the cursor's address: the value.
	POP	HL		; HL is the record.
	LD	C,0		; A label's value is never negative.
	LD	B,VK_REL+$80	; Relocatable, and bit 7 marks a label.
	CALL	DEFINE		; This also patches what waits on the name.
	POP	HL		; The source again.
	CALL	SKIPB		; Anything after the label?
	CALL	EOLQ
	JR	Z,LINEEND	; A label alone on its line.
	LD	(ERRP),HL	; Errors now point at the operation.
	LD	(MNPOS),HL
	CALL	NAMEQ		; Only a name can follow a label.
	CALL	GETNAME		; The operation's name, into NAMBUF.
	CALL	SKIPB		; HL at the operands.
	CALL	MNLOOK		; Z and DE at the entry if it is an operation.
	JP	NZ,ERUNK	; A second label cannot follow the first.

; OPERATE runs what MNLOOK found, with DE at the entry's count byte and HL at
; the operands. The byte is a form count for an instruction, or 80h plus a
; directive's number, which selects a handler from DIRTAB.
OPERATE:
	LD	A,(DE)		; The entry's count byte.
	OR	A		; Bit 7 clear: a count of forms.
	JP	P,DOINS		; An instruction goes to DOINS.
	AND	$7F		; The directive's number.
	ADD	A,A		; DIRTAB holds a word for each.
	LD	E,A
	LD	D,0		; DE is the offset.
	PUSH	HL		; The source waits.
	LD	HL,DIRTAB
	ADD	HL,DE		; HL at the handler's word.
	LD	E,(HL)
	INC	HL
	LD	D,(HL)		; DE is the handler.
	POP	HL		; The source again.
	PUSH	DE		; Returning goes to the handler.
	RET

; STMTEND is where every statement finishes, with HL after its operands. Only
; a comment or the line's end may follow; anything else is an error.
STMTEND:
	CALL	ENDQ		; Only a comment or the line's end may follow.

; LINEEND takes HL at a line's end. EOFCH means this file is finished; anything
; else moves on to the next line.
LINEEND:
	LD	A,(HL)		; The byte the line stopped at.
	CP	EOFCH		; Statements stop there; comments pass.
	JP	Z,EOFHOOK	; This file is finished.
	CALL	EOLNEXT		; Past the line ending.
	JP	NEWLINE		; The next line.

; ROOMQ keeps ROOM pages' mark between the image's top and the heap, at least
; 257 bytes: enough for the longest string, 255 bytes, and for any instruction.
; It runs at each line and before each item of DB and DW, whose lines can emit
; far more than that. A slide that gains too little comes round again, and
; refuses when nothing can go. Keeps HL. Changes A, BC and DE.
ROOMQ:	LD	A,(PTR+1)	; Whole pages are enough for this test.
	ADD	A,ROOM		; The image's page, plus the margin.
	LD	D,A
	LD	A,(HEAPLO+1)
	CP	D		; No carry: the heap is above the margin.
	RET	NC
	CALL	SLIDE		; Full: old records go to the work file.
	JR	ROOMQ		; Test again, with what that gained.

; ENDQ requires the end of a statement: past any blanks, only a comment or the
; line's end. Leaves HL there, A that byte; anything else is an error.
ENDQ:	CALL	SKIPB
	CALL	EOLQ		; Z: nothing else is on the line.
	RET	Z
	JP	ERTEXT		; Text that does not belong.

; EOLQ tests the byte in A: Z if it ends the code on a line, that is a comment,
; a line ending or the text's end. Changes only the flags.
EOLQ:	CP	';'		; A comment ends the code.
	RET	Z
	CP	LF		; The usual line end.
	RET	Z
	CP	CR		; The first byte of CR LF.
	RET	Z
	CP	EOFCH		; The text's end.
	RET

; EOLNEXT moves HL from a line's end to the start of the next line, skipping a
; comment. It leaves HL on EOFCH at a file's end. A bare CR is an error, as it
; is for Atom. Changes A, BC, DE and HL.
EOLNEXT:
	LD	A,(HL)
	CP	EOFCH		; The file's end stays where it is.
	RET	Z
	CP	';'		; A comment runs to its line feed.
	JR	Z,SKIPLN
	INC	HL		; Past a line feed, or a return.
	CP	LF
	RET	Z		; A line feed is the whole ending.
	LD	A,(HL)		; A return must have a line feed after it.
	CP	LF
	JP	NZ,ERBEG	; A bare CR is an error, as for Atom.
	INC	HL		; Past that line feed.
	RET

; SKIPLN passes the rest of a line, however long, with HL anywhere in it. The
; window always ends in a line feed, so CPIR needs no count. Stopping on that
; sentinel with more file to read refills the window and carries on.
SKIPLN:	LD	A,LF		; CPIR looks for the line feed.
	LD	BC,0		; BC of 0 lets CPIR run up to 64K.
	CPIR			; The window's sentinel always stops it.
	LD	A,H		; HL is one past the byte found.
	CP	WNLIMH		; The sentinel is on the window's last page.
	RET	C		; Below it, a line feed, or EOFF is set.
	PUSH	HL
	DEC	HL		; HL at the byte CPIR found.
	LD	DE,(WEND)	; The sentinel's address.
	OR	A
	SBC	HL,DE		; Z if that byte is the sentinel.
	POP	HL
	RET	NZ		; A real line feed, before the sentinel.
	LD	A,(EOFF)	; Was this the file's last window?
	OR	A
	RET	NZ		; Yes: the line ends at the sentinel.
	EX	DE,HL		; HL is the sentinel: reading goes on from it.
	CALL	REFILL		; The window is read afresh from there.
	JR	SKIPLN		; The comment goes on.

; MNLOOK looks up NAMBUF among the instructions and directives. Entries for one
; first letter sit together in MNTAB and MNIDX gives where they start. Returns
; Z with DE at the entry's count byte, or NZ. Keeps HL.
MNLOOK:	LD	A,(NAMLEN)
	CP	7		; No operation has more than six letters.
	JR	NC,.none
	LD	A,(NAMBUF)	; Every operation starts with a letter.
	SUB	'A'		; 'A' to 'Z' become 0 to 25.
	CP	26
	JR	NC,.none	; Not a letter: no operation.
	PUSH	HL		; The source waits.
	ADD	A,A		; MNIDX holds a word for each letter.
	LD	E,A
	LD	D,0		; DE is the offset.
	LD	HL,MNIDX
	ADD	HL,DE		; HL at the letter's word.
	LD	E,(HL)
	INC	HL
	LD	D,(HL)		; DE at the letter's first entry.
.entry:	LD	A,(DE)		; The entry's first character.
	LD	HL,NAMBUF
	AND	$7F		; Bit 7 may mark a one-letter name's end.
	CP	(HL)		; A different letter ends the search.
	JR	NZ,.miss	; Entries for the next letter have begun.
	LD	A,(NAMLEN)
	LD	B,A		; B counts the name's characters.
.cmp:	LD	A,(DE)		; The entry's next character.
	XOR	(HL)		; 0 for the same, 80h for the same and last.
	JR	Z,.same
	CP	$80		; The same, at the entry's last character?
	JR	NZ,.skip	; A real difference: on to the next entry.
	DEC	B		; The name must end here too.
	JR	NZ,.skip	; The name is longer than this entry.
	INC	DE		; Found: DE at the count byte.
	POP	HL		; The source again.
	XOR	A		; Z: found.
	RET
.same:	INC	DE		; The entry's next character.
	INC	L		; NAMBUF stays within one page.
	DJNZ	.cmp		; The name may be shorter than the entry.
.skip:	LD	A,(DE)		; Pass the rest of this entry's name.
	INC	DE
	RLCA			; Bit 7 of the last character goes to carry.
	JR	NC,.skip
	LD	A,(DE)		; The count byte.
	INC	DE
	OR	A		; Bit 7 set: a directive, which has no forms.
	JP	M,.entry	; On to the next entry.
	LD	C,A		; Three bytes for each form.
	ADD	A,A
	ADD	A,C		; A is three times the count.
	ADD	A,E		; That many bytes past DE.
	LD	E,A
	JR	NC,.entry	; No carry into D.
	INC	D
	JR	.entry		; On to the next entry.
.miss:	POP	HL		; The source again.
.none:	OR	1		; NZ: not an operation.
	RET

; ISEQU tests whether HL is at the word EQU. Z with HL past it if so; otherwise
; NZ with HL unchanged. Changes A, BC and DE.
ISEQU:	LD	D,HIGH(CLS)	; D is the class table's page.
	LD	BC,TXTEQU	; The word, zero-ended.
	PUSH	HL		; The start, in case this is not the word.
.cmp:	LD	E,(HL)
	LD	A,(DE)		; The source byte, folded by the table.
	LD	E,A
	LD	A,(BC)		; The word's next byte.
	OR	A		; A zero ends the word.
	JR	Z,.end
	CP	E
	JR	NZ,.no		; Not the word.
	INC	HL
	INC	BC
	JR	.cmp
.end:	OR	E		; A is 0: this tests the next byte's class.
	JR	NZ,.no		; A name character: a longer word.
	POP	DE		; Drop the saved start.
	RET			; Z: the word was found.
.no:	POP	HL		; HL back at the start.
	OR	1		; NZ: not the word.
	RET
TXTEQU:	DB	"EQU",0

; NAMEQ requires HL to be at a name's first character: letter or underscore.
; Any other byte is an error, since nothing else starts a statement here.
; Returns with A the character's class. Changes DE.
NAMEQ:	LD	D,HIGH(CLS)
	LD	E,(HL)
	LD	A,(DE)		; The first byte's class.
	CP	'A'
	RET	NC		; A letter or underscore.
	JP	ERBEG		; Anything else is an error.

; PERCENT handles a directive at a line's start, HL at the %. %INCLUDE is done
; here; any other word goes to PCTOTH with HL after it.
PERCENT:
	INC	HL		; Past the %.
	CALL	NAMEQ		; A word must follow.
	CALL	GETNAME		; NAMBUF holds the directive's word.
	LD	DE,TXTINCL	; Only INCLUDE is handled here.
	LD	BC,NAMBUF	; BC walks the word.
.cmp:	LD	A,(DE)		; The text's next byte.
	OR	A		; A zero ends the text.
	JR	Z,.end
	PUSH	HL		; The source waits.
	LD	H,B
	LD	L,C		; HL reads the word through BC.
	CP	(HL)
	POP	HL		; The source again.
	JP	NZ,PCTOTH	; A different word: not INCLUDE.
	INC	DE
	INC	C		; C walks NAMBUF, which ends its page.
	JR	NZ,.cmp		; Seven letters never reach that end.
.end:	LD	A,(NAMLEN)	; The word must be as long as INCLUDE.
	CP	7
	JP	NZ,PCTOTH	; Longer than INCLUDE: not it.
	CALL	SKIPB		; The file's name comes next.
	CP	'"'		; In double quotes.
	JP	NZ,ERINCL	; The quote is required.
	INC	HL		; Past the quote.
	CALL	INCNAME		; Into INCFCB, with any directory dropped.
	CALL	SKIPB
	CALL	EOLQ		; Only a comment may follow the name.
	JP	NZ,ERINCL	; Text after the name.
	CALL	EOLNEXT		; The parent resumes at its next line.
	CALL	PUSHFILE	; Starts the file, or skips one already seen.
	JP	NEWLINE		; HL is the line to go on from.
TXTINCL:
	DB	"INCLUDE",0
