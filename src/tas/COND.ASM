; %DEFINE, %IF, %ELSE and %ENDIF. A %DEFINE is an equate. A condition is a
; known expression, with an optional single == expression. An inactive branch
; is passed a line at a time, so its text need not assemble. In these
; directives alone a name may have up to 17 characters, zero-filled in its
; record.

; PCTOTH handles a % directive other than %INCLUDE, its word in NAMBUF and HL
; after it. %LINE, and anything unknown, is refused.
PCTOTH:
	LD	DE,PPWORDS	; Find the directive's word.
	CALL	WORDNO
	DEC	A
	JP	Z,DODEF		; WORDNO numbers the words in PPWORDS from 1.
	DEC	A
	JP	Z,DOIF		; Number 2 is %IF.
	DEC	A
	JP	Z,DOELSE	; 3 in the word list.
	DEC	A
	JP	NZ,ERDIR	; Number 4 is %ENDIF, and 0 or more refused.
	CALL	CLOSEIF
	JP	STMTEND		; Only a comment may follow %ENDIF.
PPWORDS:
	DB	"DEFINE",0,"IF",0,"ELSE",0,"ENDIF",0,0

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
	LD	B,A		; B stops the search at the name's length.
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

; GETLONG continues GETNAME past eight characters, up to Atom's 17, only while
; LONGOK says a directive allows it. The rest of the name runs on past NAMBUF
; into INCFCB, which is free on these lines. Enters with D the class table's
; page and the hash in A'. A long name sets its first byte's bit 7 so that it
; can never match a short name; every long name is zero-filled to one length.
GETLONG:
	LD	A,(LONGOK)	; Set only for %DEFINE's name and %IF.
	OR	A
	JP	Z,ERLONG
	LD	A,(PRIVF)	; Private names stay short.
	OR	A
	JP	NZ,ERLONG
	LD	BC,NAMBUF+8	; On from the ninth character.
.loop:	LD	E,(HL)
	LD	A,(DE)
	OR	A		; Stop at the first byte that is not a name's.
	JR	Z,.pad
	LD	(BC),A
	LD	E,A
	EX	AF,AF'		; The hash goes on as it does in GETNAME.
	RLCA
	XOR	E
	EX	AF,AF'
	INC	HL
	INC	C		; C counts through the page after NAMBUF.
	LD	A,C		; Have seventeen been taken?
	CP	LOW(NAMEND)
	JR	NZ,.loop
	LD	E,(HL)
	LD	A,(DE)		; One more name character is too many.
	OR	A		; An eighteenth character is too long.
	JP	NZ,ERLONG
.pad:	LD	A,C		; Zero fill to the fixed length, so that one
	CP	LOW(NAMEND)	; compare covers every long name.
	JR	Z,.end
	XOR	A
	LD	(BC),A
	INC	C		; On to the fixed length.
	JR	.pad
.end:	EX	AF,AF'		; The hash comes back from A'.
	LD	(HASHV),A	; Kept for LOOKUP.
	LD	A,LONGNM	; Every long name has this length.
	LD	(NAMLEN),A
	RET

; DODEF handles %DEFINE NAME value: read the name, allowing a long one, and
; then it is an equate, with the same collisions as one.
DODEF:	CALL	SKIPB		; HL at the name.
	CALL	NAMEQ
	XOR	A		; %DEFINE names are always global.
	LD	(PRIVF),A
	INC	A		; Allowed for this name alone.
	LD	(LONGOK),A
	CALL	GETNAME
	XOR	A		; Then the flag goes down again.
	LD	(LONGOK),A
	LD	A,(NAMLEN)	; DEFINE treats bit 3 as a private's.
	CP	LONGNM
	JP	NZ,DOEQU
	LD	DE,(PUNDEF)	; One more undefined private is counted first,
	INC	DE		; for DEFINE to take away again.
	LD	(PUNDEF),DE
	JP	DOEQU		; The rest is the same as an equate.

; DOIF handles %IF: one known expression, or two joined by ==, gives the
; condition. A false one skips to its %ELSE or %ENDIF.
DOIF:	LD	A,1		; A name in the expression may be long.
	LD	(LONGOK),A
	CALL	EXPRCON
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
	LD	A,C		; Compare all 24 bits: the top bytes first,
	POP	BC
	XOR	C		; Different top bytes leave A non-zero.
	LD	C,A
	EX	(SP),HL		; and the low words by subtraction.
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
.have:	XOR	A		; The expression is done: long names end.
	LD	(LONGOK),A
	CALL	SKIPB		; Text after the condition is an error in
	CALL	EOLQ		; either branch.
	JP	NZ,ERTEXT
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
; are counted in IFSKIP and otherwise ignored. The file must not end here.
SKIP:	LD	C,A		; C is held on the stack across REFILL.
	XOR	A		; IFSKIP counts nested conditions.
	LD	(IFSKIP),A
.line:	LD	A,H		; The window has to slide here as it does in
	CP	WNLIMH		; NEWLINE; C survives REFILL on the stack.
	PUSH	BC
	CALL	NC,REFILL
	POP	BC
	LD	(LINEP),HL
	LD	DE,(LINENO)	; Lines still count, for later errors.
	INC	DE		; LINENO counts this skipped line.
	LD	(LINENO),DE
	CALL	SKIPB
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
	SUB	2		; Words: 2 is IF, 3 ELSE, 4 ENDIF.
	JR	Z,.deeper
	DEC	A		; 3 in the word list.
	JR	Z,.else
	DEC	A		; Number 4 is %ENDIF.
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
