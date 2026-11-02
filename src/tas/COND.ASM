; %IF, %ELSE and %ENDIF. A condition is a known expression, with an optional
; single == expression. An inactive branch is passed a line at a time, so its
; text need not assemble, but a % word there must be one of PPWORDS.

; PCTOTH handles a % directive other than %INCLUDE, with A its number from
; WORDNO and HL after its word. %DEFINE, %LINE and anything unknown are refused.
PCTOTH:
	DEC	A
	JP	Z,DOIF		; WORDNO numbers the words in PPWORDS from 1.
	DEC	A
	JP	Z,DOELSE	; Number 2 is %ELSE.
	DEC	A
	JP	NZ,ERDIR	; Any number but 3 is no directive here.
	CALL	CLOSEIF
	JP	STMTEND		; Only a comment may follow.
PPWORDS:
	DB	"IF",0,"ELSE",0,"ENDIF",0,"INCLUDE",0,0

; WORDNO finds NAMBUF among the words at DE. Returns A its number from 1, or 0.
; Keeps HL.
WORDNO:	PUSH	HL
	LD	C,0		; Numbered from 1.
.next:	LD	A,(DE)
	OR	A		; A second zero ends the list.
	JR	Z,.none
	INC	C		; C numbers the words.
	LD	HL,NAMBUF	; Compare a word against the whole name.
	LD	A,(NAMLEN)
	LD	B,A		; B counts the name. An empty one can't match.
.cmp:	LD	A,(DE)
	OR	A
	JR	Z,.end		; A zero in the word means it ended early.
	CP	(HL)
	JR	NZ,.skip	; A mismatch ends this word's chance.
	INC	DE
	INC	L
	DJNZ	.cmp		; The name may be shorter than the word.
	LD	A,(DE)		; The name ran out: the word must have too.
	OR	A
	JR	Z,.hit
.skip:	LD	A,(DE)		; Pass the rest of this word.
	INC	DE
	OR	A
	JR	NZ,.skip	; Stop after this word's zero.
	JR	.next
.end:	INC	DE		; The word ended first: not this one, either.
	JR	.next
.hit:	LD	A,C		; The word's number.
.none:	POP	HL		; HL was never changed for the caller.
	RET

; DOIF handles %IF: one known expression, or two joined by ==, gives the
; condition. A false one skips to its %ELSE or %ENDIF.
DOIF:	CALL	EXPRCON
	CALL	SKIPB		; HL at what follows the first value.
	CP	'='		; A single = is an error, not a comparison.
	JR	NZ,.have
	INC	HL		; Past the first equals sign.
	LD	A,(HL)
	CP	'='
	JP	NZ,EREXPR
	INC	HL		; Past the second.
	PUSH	DE		; The first value waits on the stack.
	PUSH	BC
	CALL	EXPRCON		; The second must be known too.
	LD	A,C		; The top bytes are compared first.
	POP	BC
	XOR	C		; Different top bytes leave A non-zero.
	LD	C,A
	EX	(SP),HL		; The low words are compared by subtraction.
	OR	A
	SBC	HL,DE		; Compare the low words.
	LD	A,H
	OR	L		; Any bit set means different.
	OR	C
	POP	HL		; Back at the source.
	SUB	1		; Equal gives A of 0: carry, then FFh.
	SBC	A,A
	LD	D,A		; DE is now true or false, as a value is.
	LD	E,A
.have:	CALL	ENDQ		; Text after it is an error in either branch.
	LD	A,D
	OR	E
	PUSH	AF		; A is the condition for later.
	LD	A,(IFLEVEL)
	INC	A		; One more condition open.
	LD	(IFLEVEL),A
	CP	17		; Sixteen levels, as Atom has.
	JP	NC,ERDEEP
	LD	DE,(IFMASK)	; A new bit 0: this level has had no %ELSE.
	EX	DE,HL
	ADD	HL,HL		; The mask moves up by one.
	EX	DE,HL
	LD	(IFMASK),DE
	POP	AF		; True: the branch runs as ordinary source.
	JP	NZ,STMTEND
	CALL	EOLNEXT		; False: the rest of this line goes too.
	LD	A,1		; A of 1: %ELSE can end the skip.

; SKIP passes lines of an inactive branch, HL at the first. Takes A as 1 if an
; %ELSE at this level ends the skip, or 0 if only %ENDIF does. Nested conditions
; are counted in IFSKIP and otherwise ignored: their conditions are not read.
; %INCLUDE is passed over and any other % word refused. The file must not end
; here.
SKIP:	LD	C,A		; C is held on the stack across REFILL.
	XOR	A		; IFSKIP counts nested conditions.
	LD	(IFSKIP),A
.line:	LD	A,H		; A line late in the window moves it on.
	CP	WNLIMH		; The same test as NEWLINE's.
	PUSH	BC		; C survives REFILL on the stack.
	CALL	NC,REFILL
	POP	BC
	LD	(LINEP),HL
	LD	DE,(LINENO)	; Lines still count, for later errors.
	INC	DE		; LINENO counts this skipped line.
	LD	(LINENO),DE
	CALL	SKIPB
	LD	(ERRP),HL	; Errors point at this line's first word.
	CP	EOFCH		; EOFCH here means no %ENDIF was found.
	JP	Z,ERCOND
	CP	'%'
	JR	NZ,.pass	; Only a % line can matter.
	INC	HL
	PUSH	BC
	CALL	GETNAME		; Its word, for WORDNO.
	LD	DE,PPWORDS
	CALL	WORDNO		; The word's number, or 0.
	POP	BC
	OR	A		; Number 0, not in PPWORDS, is refused.
	JP	Z,ERDIR
	DEC	A		; Words: 1 is IF, 2 ELSE, 3 ENDIF, 4 is passed.
	JR	Z,.deeper
	DEC	A		; Number 2 is %ELSE.
	JR	Z,.else
	DEC	A		; Number 3 is %ENDIF.
	JR	NZ,.pass
	LD	A,(IFSKIP)	; At depth 0 %ENDIF ends the skip.
	OR	A
	JR	Z,.endif
	DEC	A		; A nested %ENDIF.
	LD	(IFSKIP),A
	JR	.pass
.deeper:
	LD	A,(IFSKIP)
	INC	A		; A nested %IF.
	JP	Z,ERDEEP	; 255 is the limit: the count is one byte.
	LD	(IFSKIP),A
	JR	.pass
.else:	LD	A,(IFSKIP)
	OR	A		; Nested %ELSE is not ours.
	JR	NZ,.pass
	INC	C		; %ELSE ends it only if none has yet.
	DEC	C
	JP	Z,ERCOND	; C of 0 means this branch already had one.
	LD	A,(IFMASK)	; This level now has its %ELSE.
	OR	1
	LD	(IFMASK),A
	JP	STMTEND		; The next line runs as ordinary source.
.endif:	CALL	CLOSEIF
	JP	STMTEND		; Only a comment may follow.
.pass:	PUSH	BC
	CALL	SKIPLN		; To the next line's start.
	POP	BC
	JR	.line

; IFOPEN requires a condition opened in this file, so that a file cannot close
; its includer's. Returns A, the level. Changes B.
IFOPEN:	LD	A,(IFBASE)
	LD	B,A
	LD	A,(IFLEVEL)	; Level in A, with base in B.
	CP	B
	RET	NZ		; Above this file's base: fine.
	JP	ERCOND		; None of this file's conditions is open.

; DOELSE handles %ELSE reached in an active branch: the rest is inactive, up to
; the matching %ENDIF. A second %ELSE is an error.
DOELSE:	CALL	IFOPEN
	LD	A,(IFMASK)	; Bit 0 records this level's %ELSE.
	RRCA			; Bit 0 into carry.
	JP	C,ERCOND
	CALL	ENDQ		; A comment may follow, as after %ENDIF.
	CALL	EOLNEXT
	XOR	A		; A of 0: %ELSE no longer ends the skip.
	JP	SKIP

; CLOSEIF handles %ENDIF: one level fewer, and that level's mask bit goes.
CLOSEIF:
	CALL	IFOPEN
	DEC	A
	LD	(IFLEVEL),A
	LD	DE,(IFMASK)	; The mask's bit for this level goes.
	SRL	D
	RR	E
	LD	(IFMASK),DE
	RET

; EOFHOOK checks a file's end: every condition it opened must have closed.
EOFHOOK:
	LD	A,(IFBASE)	; Compare the level with this file's base.
	LD	B,A		; Compare level and base.
	LD	A,(IFLEVEL)
	CP	B
	JP	NZ,ERCOND
	JP	FILEEND
