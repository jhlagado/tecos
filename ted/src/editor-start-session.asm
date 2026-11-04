; Start-up, the session and the build's result: THOR.SES into its record, then
; what THOR.ERR, or its absence, says about the last build.

; Reads THOR.SES into its record. A missing file, a failed read or a version
; that isn't the module's gives a fresh record. Takes nothing. Changes A, BC,
; DE, HL.
STSES:
	LD	HL,SESTYP
	CALL	STHAS
	JR	Z,STSE1		; No session yet.
	LD	DE,SESREC	; The one record lands straight in place.
	CALL	SETDMA
	LD	C,20		; Read it.
	CALL	TRACAL
	LD	B,A		; The read's result, over the DMA's reset.
	LD	DE,DMA		; The DMA goes back before the test.
	PUSH	BC
	CALL	SETDMA
	POP	AF		; The result, from B to A.
	OR	A
	JR	NZ,STSE1	; An empty file reads as no session.
	LD	A,(SESREC)	; Offset 0 is the record's version.
	CP	SESVER		; The version this module writes.
	RET	Z		; A good record stands as read.
				; Fresh: every name absent, every number 0.
STSE1:
	LD	HL,SESREC
	LD	(HL),SESVER
	INC	HL		; Offset 1, the work file's name.
	LD	B,78		; Offsets 1 to 78 take blanks.
				; The words among them are put right after.
STSE2:
	LD	(HL),' '
	INC	HL
	DJNZ	STSE2
	LD	(HL),0		; Offset 79, the second flags,
	INC	HL		; 80, the drive,
	LD	(HL),0
	INC	HL		; and 81, the text's length.
	LD	(HL),0
	LD	HL,0		; The words start at 0, not at blanks.
	LD	(SESCUR),HL
	LD	(SESVTP),HL
	LD	(SESELN),HL
	LD	(SESECL),HL	; Two bytes: the column, then the flags.
	LD	(SESPCU),HL	; The previous file's place.
	LD	(SESPTP),HL	; Its top.
	XOR	A		; The second flags.
	LD	(SESFL2),A	; No place and no chain.
	RET

; Takes the build's result: THOR.ERR there means it failed, wherever TAS was run
; from. With no file the building flag means it was good, and with neither flag
; nor file nothing is known. A bare start shows the text. Takes nothing. Changes
; A, BC, DE, HL.
STRES:
	LD	HL,ERRTYP
	CALL	STHAS
	JP	Z,STRE5		; No file: the flag decides.
	LD	DE,DMA
	CALL	SETDMA
	LD	A,$1A		; An empty file's read leaves this: no text.
	LD	(DMA),A
	LD	C,20
	CALL	TRACAL		; The first record, if the file has one.
	LD	A,1		; The file goes after the session is written.
	LD	(STERRF),A
	LD	HL,SESFLG
	LD	A,(HL)		; The flags as the build left them.
	AND	SFCHG		; Only the changed flag outlives a failed build.
	OR	SFBLD		; A build is held, its result bit clear.
	LD	(HL),A
	CALL	STRPAR		; A place, if the line gives one.
	JR	NC,STRE1	; NC: HL is at the text after the place.
	LD	HL,DMA		; No place: the whole line is the text.
				; Up to 46 characters as the session's text.
STRE1:
	LD	DE,SESTXT	; The session's field for the text.
	LD	B,0		; Counts them.
				; Stops at a CR or ^Z, or at the field's end.
STRE2:
	LD	A,(HL)
	CP	13		; A CR ends the diagnostic.
	JR	Z,STRE3
	CP	$1A		; So does ^Z, in a record with no CR.
	JR	Z,STRE3
	LD	(DE),A		; One character of the text.
	INC	DE
	INC	HL
	INC	B
	LD	A,B		; The count so far.
	CP	SOTMAX		; The field holds no more.
	JR	C,STRE2
				; The text is in: its length, then if it shows.
STRE3:
	LD	A,B
	LD	(SESTLN),A	; STAERM prints by this byte.
	LD	A,(FCB+1)	; Blank means a bare start.
	CP	' '
	RET	NZ		; A name on the tail: it stays in the session.
	LD	A,STAERR	; The code that prints the session's text.
	LD	(STSTA),A	; Shown at the first draw.
	RET
; Parses NAME.EXT:line:col: text from THOR.ERR's record. A record naming no
; place is a failed build with nothing to open. Takes the record at DMA. Returns
; HL at the text with the place in the session and SFERR set, or carry for no
; place. Changes A, BC, DE, HL.
STRPAR:
	LD	HL,DMA		; The diagnostic's first bytes.
	LD	DE,SESEFL	; The error's file.
	CALL	STNAME		; HL after the name.
	CP	':'		; A is the byte that ended the name.
	SCF
	RET	NZ		; No colon: the record names no place.
	PUSH	HL
	LD	HL,SESEFL
	CALL	STNCHK		; The name must pass Edit's rule.
	POP	HL
	RET	C		; Refused: no place.
	INC	HL		; Over the colon.
	CALL	STDEC		; The line number.
	RET	C		; Not a line number.
	LD	A,D
	OR	E
	SCF			; Line 0 isn't a place.
	RET	Z
	LD	(SESELN),DE	; The line, into the record.
	LD	A,(HL)
	CP	':'
	SCF			; The line must end in a colon.
	RET	NZ
	INC	HL		; Over the line's colon.
	CALL	STDEC		; The column.
	RET	C		; Not a column.
	LD	A,D
	OR	A		; Under 256 fits as it stands.
	JR	Z,STRPA1	; Fits one byte.
	LD	E,255		; A larger column is held as 255.
				; The column's byte goes in the record.
STRPA1:
	LD	A,E
	LD	(SESECL),A
	LD	A,(HL)
	CP	':'		; And its colon before the text.
	SCF
	RET	NZ		; No colon after it: no place.
	INC	HL		; Over the colon and the blank after it.
	INC	HL
	LD	DE,SESFLG
	LD	A,(DE)
	OR	SFERR		; All parts good: a place is held.
	LD	(DE),A
	OR	A		; Clears carry for the caller.
	RET
				; No THOR.ERR: only the building flag can tell.
STRE5:
	LD	HL,SESFLG
	BIT	5,(HL)
	RET	Z		; No build was running, so nothing has changed.
	LD	A,(HL)		; The flags as they stand.
	AND	SFRUN+SFWAIT	; A run key's flags go on, the rest are cleared.
	OR	SFOK+SFBLD	; A good build, and held.
	LD	(HL),A		; The flags for a good build.
	LD	HL,SESBLT	; The last build is the last good build.
	LD	DE,SESGOD
	LD	BC,11
	LDIR
	RET

