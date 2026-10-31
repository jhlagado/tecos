; The statement loop: each source line becomes a label, an equate, a directive
; or an instruction. The source pointer stays in HL throughout the parser.

; NEWLINE starts a line with HL at its first byte. It slides the source window
; if the line starts too near the window's end, keeps the line's start for
; error columns, counts the line and falls into the room check.
NEWLINE:
	LD	A,H
	CP	WNLIMH		; WNLIMH is the page where a line may no longer
	CALL	NC,REFILL	; have a full page of text after it.
	LD	(LINEP),HL	; Columns are measured from this address.
	LD	(ERRP),HL	; An error found now points at the line's start.
	XOR	A		; The line has no debug statement yet.
	LD	(DBGDONE),A
	LD	DE,(LINENO)	; LINENO counts every source line.
	INC	DE
	LD	(LINENO),DE

	CALL	ROOMQ		; Room for what this line's first item emits.

; STMT reads the statement on this line. It finds the first name, decides
; whether it is a label, an instruction, a directive or the name of an equate,
; and leaves for the routine that handles that. A blank line goes straight on.
STMT:	CALL	SKIPB
	LD	(ERRP),HL	; Errors in this statement point here until
	LD	(MNPOS),HL	; a later token says otherwise; MNPOS stays
	CP	'%'		; for form errors, which name the operation.
	JP	Z,PERCENT	; % at the start of a line is a directive.
	CALL	EOLQ		; Only a comment, or nothing, on the line.
	JP	Z,LINEEND	; Skip to the next line.
	CP	'.'		; A period starts a private name.
	JR	Z,.priv		; Reads the name after the period.
	LD	D,HIGH(CLS)	; Fold the byte through the class table: a
	LD	E,A
	LD	A,(DE)		; The class of this byte.
	CP	'A'		; class of 'A' or above is a letter or _.
	JP	C,ERBEG
	XOR	A
	JR	.name		; A of zero marks a global name.
.priv:	INC	HL		; A private name's first character follows.
	CALL	NAMEQ
	LD	A,1		; A one: private.
.name:	LD	(PRIVF),A	; LOOKUP needs to know which table is meant.
	CALL	GETNAME
	CALL	SKIPB		; What follows the name?
	CP	':'		; A colon makes the name a label, whatever
	JR	Z,DOLABEL	; it spells; LD: is a legal label.
	LD	A,(PRIVF)	; A private name cannot be an instruction.
	OR	A
	JR	NZ,.equ
	CALL	MNLOOK		; Z and DE at the entry if it is an operation.
	JR	Z,OPERATE
.equ:	CALL	ISEQU		; Neither: only NAME EQU value is left.
	JP	NZ,ERUNK	; Nothing it could be.

; DOEQU finishes NAME EQU value with HL at the value. The symbol record comes
; first since evaluating the value reuses NAMBUF. %DEFINE arrives here too.
; The value must be known now; an equate leaves the private scope open.
DOEQU:	PUSH	HL		; The record swaps places with the source
	CALL	LOOKUP		; on the stack, so EXPR gets the source and
	EX	(SP),HL		; the record waits for DEFINE.
	CALL	EXPR		; The value goes in the record.
	BIT	7,B		; Bit 7 of the kind: not known yet.
	JP	NZ,ERKNOW
	EX	(SP),HL		; Swap again: record in HL, source saved.
	CALL	DEFINE		; Also patches what waits on the name.
	POP	HL
	JR	STMTEND		; Only a comment may follow.

; DOLABEL defines the name in NAMBUF as a label, HL at its colon. LABEL: EQU
; value is an equate after all. A global label closes the private scope first.
; If an operation follows the label on the line it is run from here.
DOLABEL:
	INC	HL		; Past the colon.
	CALL	SKIPB		; What follows the colon?
	CALL	ISEQU		; The colon form of an equate.
	JR	Z,DOEQU
	PUSH	HL		; HL is kept over the definition.
	LD	A,(PRIVF)
	OR	A		; Non-zero: a private label.
	JR	NZ,.private	; A private label stays in its scope.
	CALL	CLOSESC
	LD	A,1		; Private labels are legal from now on.
	LD	(SCOPE),A	; SCOPE tells LOOKUP a global has been seen.
.private:
	CALL	LOOKUP		; The label's record.
	PUSH	HL
	CALL	HERE		; A label's value is the cursor's address,
	POP	HL		; HL is the record; DE was set by HERE.
	LD	C,0		; Label values are never negative.
	LD	B,VK_REL+$80	; Relocatable, and marked as a label.
	CALL	DEFINE		; Patches what waits on the name.
	POP	HL		; HL returns to the source text.
	CALL	SKIPB		; Past the blanks, is there more?
	CALL	EOLQ		; A label alone on its line.
	JR	Z,LINEEND
	LD	(ERRP),HL	; Errors now point at the operation.
	LD	(MNPOS),HL
	CALL	NAMEQ		; A second name must be an operation: LABEL:
	CALL	GETNAME		; Reads the operation's name.
	CALL	SKIPB		; The operands' first byte.
	CALL	MNLOOK		; cannot be followed by another label.
	JP	NZ,ERUNK	; Not an operation.

; OPERATE runs what MNLOOK found, with DE at the entry's count byte and HL at
; the operands. The byte is a form count for an instruction, or 80h plus a
; directive's number, which selects a handler from DIRTAB.
OPERATE:
	LD	A,(DE)		; Bit 7 clear: a count of instruction forms.
	OR	A
	JP	P,DOINS		; An instruction goes to DOINS.
	AND	$7F		; Each handler is a word in DIRTAB.
	ADD	A,A
	LD	E,A		; DE is the offset.
	LD	D,0
	PUSH	HL
	LD	HL,DIRTAB
	ADD	HL,DE
	LD	E,(HL)		; The handler's address, from the table.
	INC	HL
	LD	D,(HL)		; DE is the handler.
	POP	HL
	PUSH	DE		; Jump to the handler by returning into it.
	RET

; STMTEND is where every statement finishes, with HL after its operands. Only
; a comment or the line's end may follow; anything else is an error.
STMTEND:
	CALL	ENDQ

; LINEEND takes HL at a line's end. EOFCH means this file is finished; anything
; else moves on to the next line.
LINEEND:
	LD	A,(HL)		; The end-of-file sentinel is never passed,
	CP	EOFCH
	JP	Z,EOFHOOK	; so an included file's end is seen here.
	CALL	EOLNEXT		; Past the line ending.
	JP	NEWLINE		; And round again.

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
	JR	ROOMQ

; ENDQ requires the end of a statement: past any blanks, only a comment or the
; line's end. Leaves HL there, A that byte; anything else is an error.
ENDQ:	CALL	SKIPB
	CALL	EOLQ
	RET	Z
	JP	ERTEXT

; EOLQ tests the byte in A: Z if it ends the code on a line, that is a comment,
; a line ending or the text's end. Changes only the flags.
EOLQ:	CP	';'
	RET	Z
	CP	LF		; The usual line end.
	RET	Z
	CP	CR		; A CR is one of the three line ends.
	RET	Z
	CP	EOFCH		; The text's end.
	RET

; EOLNEXT moves HL from a line's end to the start of the next line, skipping a
; comment. It leaves HL on EOFCH at a file's end. A bare CR is an error, as it
; is for Atom. Changes A, BC, DE and HL.
EOLNEXT:
	LD	A,(HL)
	CP	EOFCH
	RET	Z		; Stay on it.
	CP	';'
	JR	Z,SKIPLN	; A comment runs to the line feed.
	INC	HL		; Past a line feed, or a return;
	CP	LF
	RET	Z		; Line feed: that is the whole ending.
	LD	A,(HL)		; a return must be followed by a line feed.
	CP	LF
	JP	NZ,ERBEG
	INC	HL		; Past its line feed.
	RET

; SKIPLN passes the rest of a line, however long, with HL anywhere in it. The
; window always ends in a line feed, so CPIR needs no count. Stopping on that
; sentinel with more file to read refills the window and carries on.
SKIPLN:	LD	A,LF
	LD	BC,0		; BC of 0 lets CPIR run up to 64K.
	CPIR			; Runs up to the line feed at the window's end.
	LD	A,H		; Only near the window's end can this be the
	CP	WNLIMH		; sentinel, so most comments end here.
	RET	C
	PUSH	HL
	DEC	HL		; CPIR stopped just past the byte it found.
	LD	DE,(WEND)	; The sentinel's address.
	OR	A
	SBC	HL,DE		; Z if the byte found is the sentinel.
	POP	HL
	RET	NZ		; A real line feed before the sentinel.
	LD	A,(EOFF)	; At the file's last window it ends the line.
	OR	A
	RET	NZ		; EOFF set: stop here.
	EX	DE,HL		; Nothing to keep: the window is read afresh
	CALL	REFILL		; from the sentinel's position.
	JR	SKIPLN

; MNLOOK looks up NAMBUF among the instructions and directives. Entries for one
; first letter sit together in MNTAB and MNIDX gives where they start. Returns
; Z with DE at the entry's count byte, or NZ. Keeps HL.
MNLOOK:	LD	A,(NAMLEN)
	CP	7		; No operation has more than six letters,
	JR	NC,.none
	LD	A,(NAMBUF)	; and every one starts with a letter.
	SUB	'A'		; 'A' to 'Z' are 0 to 25.
	CP	26
	JR	NC,.none	; Other first characters are no operation.
	PUSH	HL
	ADD	A,A
	LD	E,A
	LD	D,0		; D of zero.
	LD	HL,MNIDX	; The first entry for this letter.
	ADD	HL,DE		; HL at the letter's word.
	LD	E,(HL)
	INC	HL
	LD	D,(HL)		; DE at its first entry.
.entry:	LD	A,(DE)
	LD	HL,NAMBUF	; Entries for the next letter end the search.
	AND	$7F		; Bit 7 may mark a one-letter name's end.
	CP	(HL)
	JR	NZ,.miss
	LD	A,(NAMLEN)	; B counts the name's characters.
	LD	B,A		; B stops the search at the name's length.
.cmp:	LD	A,(DE)
	XOR	(HL)		; XOR leaves 0 for the same character, or
	JR	Z,.same		; Same character, not the last.
	CP	$80		; 80h for the same character at the entry's
	JR	NZ,.skip	; end, where bit 7 marks the last.
	DEC	B		; The name must end at the same place.
	JR	NZ,.skip	; Name longer than this entry.
	INC	DE		; Found: DE moves to the count byte.
	POP	HL
	XOR	A		; A of 0: Z set.
	RET
.same:	INC	DE
	INC	L		; NAMBUF stays within one page.
	DJNZ	.cmp		; The name may be shorter than the word.
.skip:	LD	A,(DE)		; Skip what is left of this entry's name.
	INC	DE
	RLCA			; Bit 7 into carry.
	JR	NC,.skip
	LD	A,(DE)
	INC	DE		; Past the count byte.
	OR	A		; A directive's count byte has no forms after.
	JP	M,.entry	; Directives have no forms.
	LD	C,A		; Skip three bytes for each form.
	ADD	A,A
	ADD	A,C		; Three times the count.
	ADD	A,E
	LD	E,A
	JR	NC,.entry	; No carry out of E.
	INC	D
	JR	.entry		; On to the next entry.
.miss:	POP	HL
.none:	OR	1		; NZ: not an operation.
	RET

; ISEQU tests whether HL is at the word EQU. Z with HL past it if so; otherwise
; NZ with HL unchanged. Changes A, BC and DE.
ISEQU:	LD	D,HIGH(CLS)	; D is the class table's page.
	LD	BC,TXTEQU	; The text, zero ended.
	PUSH	HL
.cmp:	LD	E,(HL)		; Compare after folding, so equ matches too.
	LD	A,(DE)
	LD	E,A
	LD	A,(BC)		; The text's next byte.
	OR	A		; A zero ends the text.
	JR	Z,.end
	CP	E
	JR	NZ,.no		; Not the word.
	INC	HL
	INC	BC
	JR	.cmp
.end:	OR	E		; A name character here makes a longer name.
	JR	NZ,.no		; A name character: a longer word.
	POP	DE		; Drop the saved position.
	RET			; Z: the word was found.
.no:	POP	HL		; HL back at the start.
	OR	1
	RET
TXTEQU:	DB	"EQU",0

; NAMEQ requires HL to be at a name's first character: letter or underscore.
; Any other byte is an error, since nothing else starts a statement here.
; Returns with A the character's class. Changes DE.
NAMEQ:	LD	D,HIGH(CLS)
	LD	E,(HL)
	LD	A,(DE)		; The first byte's class.
	CP	'A'
	RET	NC		; Letter or underscore.
	JP	ERBEG		; Anything else is an error.

; PERCENT handles a directive at a line's start, HL at the %. %INCLUDE is done
; here; any other word goes to PCTOTH with HL after it.
PERCENT:
	INC	HL
	CALL	NAMEQ		; It needs a word.
	CALL	GETNAME		; NAMBUF now holds the directive's word.
	LD	DE,TXTINCL	; Only INCLUDE is handled here.
	LD	BC,NAMBUF
.cmp:	LD	A,(DE)		; Word byte, or zero at its end.
	OR	A
	JR	Z,.end
	PUSH	HL
	LD	H,B		; Compare through BC, which walks the name.
	LD	L,C
	CP	(HL)
	POP	HL
	JP	NZ,PCTOTH	; Different word: not INCLUDE.
	INC	DE
	INC	C		; C runs through NAMBUF.
	JR	NZ,.cmp
.end:	LD	A,(NAMLEN)	; INCLUDE must match to its full length.
	CP	7
	JP	NZ,PCTOTH	; Longer than INCLUDE: not it.
	CALL	SKIPB		; The file's name, in double quotes.
	CP	'"'
	JP	NZ,ERINCL	; The quote is required.
	INC	HL
	CALL	INCNAME		; Into INCFCB, with any directory dropped.
	CALL	SKIPB
	CALL	EOLQ		; Only a comment may follow the name.
	JP	NZ,ERINCL	; Text after the name.
	CALL	EOLNEXT		; The parent resumes at its next line.
	CALL	PUSHFILE	; Starts the file, or skips it if it was seen.
	JP	NEWLINE		; HL is the line to go on from.
TXTINCL:
	DB	"INCLUDE",0
