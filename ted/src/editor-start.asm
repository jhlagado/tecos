; The start-up part, in the shadow screens, past the workspace in the COM.
	DS	WORLIM-$	; The COM's filler, up to the workspace's end.
; The project module's start-up part. It sits in the shadow screens, dead until
; the first draw, so it runs from RUN up to RENDER and is then overwritten. This
; file holds its variables, the start-up order and the command tail. The other
; parts follow in editor-start-project.asm, editor-start-session.asm,
; editor-start-promote.asm and editor-start-place.asm.

; Variables of the start-up, all gone with the overlay.
STWEND:	DW	0		; The end of the name in the tail.
STBAD:	DW	0		; THOR.PRJ's bad line, 0 while it is valid.
STPNO:	DW	0		; The line being read in THOR.PRJ.
STPEND:	DW	0		; The end of THOR.PRJ's text in memory.
STCOL:	DB	0		; The error's column, 0 for none.
STSEEN:	DB	0		; A bit for each key the file has given.
STPHAS:	DB	0		; 1 when THOR.PRJ exists.
STREST:	DB	0		; 1 restores the place, 2 goes to the error.
STCOUN:	DB	0		; The keys added to the file so far.
STERRF:	DB	0		; 1 when THOR.ERR was there to read.
STSTA:	DB	0		; The message for the first draw.
STTAIL0:
	DB	0		; 1 when the tail named a file.
STARGS:	DW	0		; THOR.PRJ's ARGS value, 0 for none.
STDRVT:	DB	0		; The tail's drive, 1 for A:, 0 for none.
STMDRV:	DB	0		; MAIN's drive, likewise.

; The whole start, from RUN. The tail comes first: a tail Edit refuses ends the
; run with no file touched and nothing taken from the build. Recovery is next,
; before anything reads THOR.PRJ. Takes the command tail. Returns carry and the
; error's code in A when the run must end, or carry clear with the file loaded.
; Changes all.
STARTUP:
	CALL	STTAIL		; Takes the line number out of the tail.
	CALL	PRECOM		; Edit's own check of what is left.
	RET	C		; Carry: refused, and no file has been touched.
	CALL	STRECV		; A rewrite cut short is finished here.
	CALL	STPRJ		; THOR.PRJ's keys, read before the session.
	CALL	STSES		; The record every later step reads.
	CALL	STRES		; After the session, whose flags it changes.
	LD	HL,(STBAD)	; Set when THOR.PRJ has a bad line.
	LD	A,H		; Nothing is learned into a bad THOR.PRJ.
	OR	L
	CALL	Z,STPROM
	CALL	STCHOS		; The file, its line and the message.
	CALL	STDRVS		; The project's drive, into the FCB.
	CALL	STRUN		; A run key's program may take over here.
	CALL	LOADFILE	; The chosen file, or an empty buffer.
	JP	C,STLOAF	; Message and session are dealt with there.
	LD	A,(STSTA)	; The message chosen above, the file now in.
	LD	(STATUS),A
	CALL	STPLAC		; Line, column or saved place in the text.
	CALL	STLDRV		; The load drive, now that STLINE is free.
	CALL	STWAIT		; Only after a run key's program.
	XOR	A		; This start has used the chain and place flags.
	LD	(SESFL2),A
	CALL	STZFIL		; The record's bytes in their final form.
	CALL	STSWER		; Writes the session, then drops THOR.ERR.
	OR	A
	RET
; Writes the session, then deletes THOR.ERR, so a reset reads the same file
; again. A session that wasn't written keeps the file: its flags would read as a
; good build. Takes nothing. Changes A, BC, DE, HL.
STSWER:
	CALL	SESWRF
	LD	A,(STATUS)	; SESWRF left STASES here if the write failed.
	CP	STASES		; The write's failure shows as this message.
	RET	Z		; THOR.ERR stays, read again at the next start.
	LD	A,(STERRF)
	OR	A		; No THOR.ERR this start, so nothing to delete.
	RET	Z
	LD	HL,ERRTYP	; THOR.ERR, whose result the session now holds.
	JP	STDEL		; Returns to STSWER's caller.
; Fills what the session's text leaves with ^Z, as the record's layout has it.
; Takes nothing. Changes A, B, DE, HL.
STZFIL:
	LD	A,(SESTLN)
	LD	E,A		; The length as an offset into the text.
	LD	D,0
	LD	HL,SESTXT	; The text's field in the record.
	ADD	HL,DE		; HL at the first byte after the text.
	LD	B,A
	LD	A,SOTMAX	; The bytes left of the 46.
	SUB	B
	RET	Z		; A full text leaves none.
	LD	B,A
				; One ^Z for each byte left.
STZFI1:
	LD	(HL),$1A	; ^Z marks the rest of the field as unused.
	INC	HL
	DJNZ	STZFI1
	RET
; A run key's build came back good: the program runs, then TED. A name on the
; tail, a bad THOR.PRJ or a failed build ends the run key. Takes nothing.
; Returns only if the run isn't due or the chain was refused, with STSTA set in
; that case. Changes A, BC, DE, HL.
STRUN:
	LD	HL,SESFLG	; The flags, kept in HL through the tests.
	BIT	6,(HL)		; Run pending?
	RET	Z		; No run was asked for.
	RES	6,(HL)		; Used once, whatever comes of it.
	LD	A,(STTAIL0)
	OR	A		; A name on the tail ends it.
	RET	NZ		; STRUN returns and the named file opens.
	LD	DE,(STBAD)
	LD	A,D		; So does a bad THOR.PRJ.
	OR	E
	RET	NZ		; No ARGS can be trusted in a bad file.
	BIT	0,(HL)		; The result: a failed build shows its error.
	RET	Z		; Bit 0 clear: the build failed.
	SET	7,(HL)		; The next TED waits for a key before it draws.
	CALL	SESWRF		; On disk before the chain, for the next TED.
	LD	HL,SESBLT	; The name of what was built.
	LD	(SCRATCHA),HL
	CALL	STLDRV		; The load drive, for this chain alone.
	LD	HL,STTPLR	; Code 2: the name without its type.
	LD	DE,DMA		; Function 47 takes its line from the DMA.
	CALL	BLDTXT
	CALL	STARG		; After the name, THOR.PRJ's ARGS.
	LD	HL,STTPLT	; The way back after the program.
	CALL	BLDTXT		; Then !TED, to come back.
	LD	C,47		; Doesn't return unless it refuses.
	CALL	CALLBDOS	; Function 47 uses the line at the DMA.
; Refused: the work file opens, with the message.
	LD	HL,SESFLG	; The wait flag was set for the program's end.
	RES	7,(HL)		; No program ran, so there is nothing to read.
	XOR	A		; STLINE's high byte back to 0 for STPLAC.
	LD	(LDRVL),A
	LD	A,STACHA	; The message for the first draw.
	LD	(STSTA),A
	RET

; Adds ARGS after the program's name: up to a comment, a ! or a control, 100
; at most, with no blanks left at the end. Takes DE at the line's end so far.
; Returns DE after what it added. Changes A, B, DE, HL.
STARG:
	LD	HL,(STARGS)	; Set by STVAL at the ARGS line.
	LD	A,H		; The address is 0 with no ARGS line.
	OR	L		; Zero if THOR.PRJ gave no ARGS.
	RET	Z
	LD	A,' '		; The blank between the name and the arguments.
	LD	(DE),A
	INC	DE
	LD	B,100		; The most ARGS that goes on the line.
				; Copies the value, up to any byte that ends it.
STARG1:
	LD	A,(HL)
	CP	';'		; A comment.
	JR	Z,STARG2	; Ends the value, and so do the next two.
	CP	'!'		; This would split the chained line.
	JR	Z,STARG2
	CP	' '		; CR, LF or ^Z: the value's line has ended.
	JR	C,STARG2
	LD	(DE),A
	INC	DE
	INC	HL
	DJNZ	STARG1		; Stops at 100 even in mid-value.
				; Back over blanks, an empty value's included.
STARG2:
	DEC	DE
	LD	A,(DE)
	CP	' '		; A blank at the end would reach the program.
	JR	Z,STARG2	; Keeps going back while blanks remain.
	INC	DE		; After the last byte that counts.
	RET			; DE at the place for the next text.

; After Run, waits for a key before the draw, so that the program's output can
; be read. Takes nothing. Changes A, BC, DE, HL.
STWAIT:
	LD	HL,SESFLG
	BIT	7,(HL)		; The wait flag, set by the run key's start.
	RET	Z		; Not after a run: no wait.
	RES	7,(HL)		; It holds for this start alone.
	LD	DE,STWATX	; The prompt Press a key, at the cursor.
	LD	C,9		; Print to the $.
	CALL	CALLBDOS
				; Function 6 with E FF: a key, or 0 for none.
STWAI1:
	LD	E,$FF
	LD	C,6		; Raw console I/O, which doesn't echo.
	CALL	CALLBDOS
	OR	A
	JR	Z,STWAI1	; No key yet.
	RET			; The key itself is thrown away.

; A chosen file that won't load leaves the session, so the next bare start can't
; fail the same way. Takes A the error's code, by a jump from STARTUP. Returns
; to RUN with carry and the code. Changes BC, DE, HL.
STLOAF:
	PUSH	AF		; RUNERROR prints this code.
	LD	A,(STTAIL0)	; Was the file named on the tail?
	OR	A
	JR	NZ,STLOF2	; A file named on the tail wasn't the session's.
	LD	A,(STREST)
	DEC	A		; 1, the work file at its place.
	JR	Z,STLOF1	; STREST 1: the work file is what failed.
	DEC	A		; 2, the error's file.
	JR	NZ,STLOF2	; STREST 0: nothing of the session's was used.
	LD	HL,SESFLG	; STREST 2: the error's file failed.
	RES	4,(HL)		; No error place is held any more.
	XOR	A		; And its text goes with it.
	LD	(SESTLN),A
	JR	STLOF2		; The rest of the flags as for every failure.
				; The work file failed: it is no longer one.
STLOF1:
	LD	HL,SESWRK	; Blanks make it absent for the next start.
	CALL	STCLRN
				; Every failure drops what was to happen next.
STLOF2:
	LD	HL,SESFLG
	LD	A,(HL)
	AND	$3F		; Clears bits 6 and 7, run pending and wait.
	LD	(HL),A
	XOR	A		; No chain or place holds for the next start.
	LD	(SESFL2),A
	CALL	STZFIL		; The record's bytes in their final form.
	CALL	STSWER		; The session, and THOR.ERR's delete after it.
	POP	AF		; The error's code, for RUNERROR.
	SCF			; RUN goes to RUNERROR.
	RET
; Puts blanks over the 11 bytes at HL, which makes a name absent. Takes HL.
; Returns HL after them. Changes B, HL.
STCLRN:
	LD	B,11		; A name is always 11 bytes in FCB form.
				; One blank for each of the 11.
STCLR1:
	LD	(HL),' '	; Blank means absent, byte by byte.
	INC	HL
	DJNZ	STCLR1
	RET

; Passes over the blanks and tabs at HL. Takes HL. Returns HL at the next byte
; and A that byte. Changes A, HL.
STBLK:
	LD	A,(HL)		; The byte under the scan.
	CP	' '
	JR	Z,STBLK1	; A blank: one more to pass.
	CP	9		; Tab, which THOR.PRJ may use for a blank.
	RET	NZ		; Any byte but a tab stops the scan.
				; On to the next byte.
STBLK1:
	INC	HL
	JR	STBLK

; Reads a decimal at HL. Takes HL. Returns DE the number and HL after it, or
; carry past 65,535, past 5 digits or with no digit. Changes A, C, DE, HL.
STDEC:
	LD	DE,0		; The number so far.
	LD	C,0		; Counts the digits.
				; One digit each time round.
STDEC1:
	LD	A,(HL)
	SUB	'0'
	CP	10		; A wraps above 9 for anything but a digit.
	JR	NC,STDEC9	; Not a digit: the number ends here.
	PUSH	HL		; HL is needed for the sum.
	LD	H,D
	LD	L,E		; HL is a copy of DE, the number so far.
	ADD	HL,HL		; Times 2, then 4.
	JR	C,STDEC8	; Each carry below means past 65,535.
	ADD	HL,HL
	JR	C,STDEC8
	ADD	HL,DE		; Times 5, then 10.
	JR	C,STDEC8	; A 16-bit overflow here too.
	ADD	HL,HL
	JR	C,STDEC8	; Past 65,535.
	LD	E,A		; The digit joins it.
	LD	D,0
	ADD	HL,DE
	JR	C,STDEC8	; The digit overflowed it.
	EX	DE,HL		; The total stays in DE.
	POP	HL
	INC	HL
	INC	C
	LD	A,C
	CP	6		; Under 6 digits so far: go on.
	JR	C,STDEC1
	SCF			; A sixth digit is too many.
	RET
				; Too big: the saved pointer goes first.
STDEC8:
	POP	HL
	SCF			; Carry set: past 65,535.
	RET
				; The first byte past the digits.
STDEC9:
	LD	A,C
	CP	1		; Carry only when there were no digits.
	RET			; A is the count of digits, carry if none.

; The line argument: cut from the tail into STLINE, or left there for PRECOM to
; refuse. Only a valid number after the name is cut. Takes the command tail.
; Returns COMLEN at the name's end when it cut one. Changes A, BC, DE, HL.
STTAIL:
	LD	A,(COMLEN)	; The tail's length, kept at 0080h.
	CP	127		; Too long to hold the 0: left for PRECOM.
	RET	NC
	LD	E,A
	LD	D,0
	LD	HL,COMSTA
	ADD	HL,DE		; HL at the byte after the tail.
	LD	(HL),0		; A 0 ends the tail for the scans below.
	LD	HL,COMSTA
	CALL	STBLK		; Any blanks ahead of the name.
	CALL	STDRVP		; A drive before it?
	OR	A
	JR	Z,STTAI1	; None.
	LD	(STDRVT),A	; Kept for STDRVS.
	DEC	HL		; Blanks over the X: so PRECOM
	LD	(HL),' '	; sees the name alone.
	DEC	HL
	LD	(HL),' '	; The letter too.
	INC	HL
	INC	HL		; Back at the name.
				; Passes over the first word, the file's name.
STTAI1:
	LD	A,(HL)
	OR	A
	RET	Z		; No more than a name: no line to cut.
	CP	' '		; The blank after the name.
	JR	Z,STTAI2
	INC	HL
	JR	STTAI1
				; Something may follow the name.
STTAI2:
	LD	(STWEND),HL	; The length the tail takes if a number follows.
	CALL	STBLK
	OR	A
	RET	Z		; Only blanks follow.
	CALL	STDEC		; Line number, DE, HL after it.
	RET	C		; Not a number that fits: PRECOM refuses it.
	CALL	STBLK		; The byte after the number's blanks.
	OR	A
	RET	NZ		; More after the number: refused too.
	LD	A,D
	OR	E
	RET	Z		; Line 0 is refused as well.
	LD	(STLINE),DE	; The line for STPLAC.
	LD	HL,(STWEND)	; Cuts the tail back to the name alone.
	LD	DE,COMSTA	; The tail's start, to take from the end.
	OR	A
	SBC	HL,DE		; The name's end less the tail's start.
	LD	A,L
	LD	(COMLEN),A	; PRECOM sees the name alone.
	RET

; Reads a drive before a name: A: to P:, folded. Takes HL at the name. Returns
; A the drive, 1 for A:, and HL past the colon, or A 0 and HL as it was.
; Changes A.
STDRVP:
	INC	HL
	LD	A,(HL)
	DEC	HL
	CP	':'		; A colon second: a drive letter first.
	JR	NZ,STDRP0
	LD	A,(HL)
	CALL	STFOLD
	SUB	'A'
	CP	16		; A to P.
	JR	NC,STDRP0
	INC	HL		; Past the letter and the colon.
	INC	HL
	INC	A		; A: is drive 1.
	RET
				; Not a drive: the name as it stands.
STDRP0:
	XOR	A		; No drive.
	RET

; The project's drive: the tail's when a name was typed, else MAIN's when the
; session has none, else the session's. Every file TED opens and every chained
; line takes it. Takes STTAIL0, STDRVT, STMDRV and the session. Returns the
; session's drive set and the FCB's drive byte. Changes A.
STDRVS:
	LD	A,(STTAIL0)
	OR	A
	JR	Z,STDRS1	; A bare start.
	LD	A,(STDRVT)	; A typed name: its drive, or the current.
	JR	STDRS2
				; A bare start keeps what the session holds.
STDRS1:
	LD	A,(SESDRV)
	OR	A
	JR	NZ,STDRS3	; The session's drive stands.
	LD	HL,(STBAD)
	LD	A,H
	OR	L
	JR	NZ,STDRS3	; A bad THOR.PRJ gives no drive.
	LD	A,(STMDRV)	; MAIN's, if THOR.PRJ gave one.
				; The drive chosen becomes the session's.
STDRS2:
	LD	(SESDRV),A
				; And the FCB's, whatever opens.
STDRS3:
	LD	A,(SESDRV)
	LD	(FCB),A		; Read by LOADFILE and by SAVE.
	LD	A,(STTAIL0)
	OR	A
	RET	NZ		; A typed name keeps its drive.
	LD	HL,(STBAD)
	LD	A,H
	OR	L
	RET	Z		; THOR.PRJ is valid: nothing more.
	XOR	A		; A bare start opens a bad THOR.PRJ,
	LD	(FCB),A		; which is on the current drive.
	RET

; The drive TED was loaded from, for the chained lines: 0050h, which the CCP
; sets, 1 for A:. A 0 there means the drive current at the start, by function
; 25. Takes 0050h. Returns LDRVL, 1 for A:. Changes A, BC, DE, HL.
STLDRV:
	LD	A,($50)		; The CCP's load drive, or 0.
	OR	A
	JR	NZ,STLDR1	; The CCP named the drive.
	LD	C,25		; The current drive, 0 for A:.
	CALL	CALLBDOS
	INC	A		; 1 for A:, as 0050h has it.
				; The drive, kept for BLDTXT's code 3.
STLDR1:
	LD	(LDRVL),A
	RET
