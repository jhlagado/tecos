; Start-up, the choice of file and the cursor's place, then the overlay's text
; and its end, after which THOR.PRJ is read and rewritten.

; Chooses the file, the line and the message: a name on the tail first, then the
; bare rule: a bad THOR.PRJ, an error not yet shown, the work file, MAIN, then
; the area's only .ASM. With none of those the buffer starts unnamed.
; Takes nothing. Returns the name in the FCB, and STLINE, STREST, STSTA. Changes
; all.
STCHOS:
	LD	A,(FCB+1)
	CP	' '		; Blank: no name on the tail.
	JR	Z,STCH0		; No name: the bare rule.
	LD	A,1		; Marks a named start.
	LD	(STTAIL0),A
	LD	A,(MAINNM)	; Did THOR.PRJ give a MAIN?
	CP	' '
	JR	NZ,STCH02	; MAIN stands, so pending MAIN doesn't matter.
	LD	A,(SESFL2)
	AND	2		; A chained open or flip keeps pending MAIN.
	JR	NZ,STCH02
	LD	HL,SESPMN	; A name typed on the tail clears it.
	CALL	STCLRN
				; A flip back to the work file gets its place.
STCH02:
	LD	A,(SESFL2)	; The second flags.
	AND	1		; The place flag.
	JR	Z,STCH03
	LD	HL,(STLINE)
	LD	A,H
	OR	L
	JR	NZ,STCH03	; A line on the tail wins.
	LD	HL,FCB+1
	LD	DE,SESWRK
	LD	B,11		; All 11 must agree.
				; The tail's name must be the work file's.
STCH04:
	LD	A,(DE)
	CP	(HL)
	JR	NZ,STCH03	; Different: a plain open at the top.
	INC	HL
	INC	DE
	DJNZ	STCH04
	LD	A,1		; STPLAC restores the saved place.
	LD	(STREST),A
				; With a name, a bad THOR.PRJ is only a message.
STCH03:
	LD	HL,(STBAD)	; Was THOR.PRJ bad?
	LD	A,H
	OR	L
	RET	Z		; Valid: nothing to show.
	JR	STCHBT		; Shared with the bare rule.
				; The bare rule starts with a bad THOR.PRJ.
STCH0:
	LD	HL,(STBAD)
	LD	A,H
	OR	L
	JR	Z,STCH1		; Valid: on down the rule.
	LD	(STLINE),HL	; Open it at the bad line.
	LD	HL,STPNAM
	CALL	STSETF		; The file to open.
				; The message, for either kind of start.
STCHBT:
	LD	A,STAPRJ
	LD	(STSTA),A	; Shown at the first draw.
	RET
				; An error held and not yet shown comes next.
STCH1:
	LD	A,(SESFLG)
	AND	SFERR+SFSHO	; Held, and not yet shown?
	CP	SFERR
	JR	NZ,STCH2	; No: on down the rule.
	LD	HL,SESEFL
	CALL	STSETF		; The error's file is the one to open.
	LD	HL,(SESELN)	; The error's line and column.
	LD	(STLINE),HL	; For STPLAC.
	LD	A,(SESECL)
	LD	(STCOL),A	; For STPLAC too.
	LD	A,2		; If the file won't load, the error goes.
	LD	(STREST),A
	LD	HL,SESFLG
	SET	2,(HL)		; Shown once. The next bare start has the place.
	LD	A,STAERR
	LD	(STSTA),A	; Shown at the first draw.
	RET
				; Then the work file, at its place.
STCH2:
	LD	HL,SESWRK	; The work file's name.
	LD	A,(HL)
	CP	' '
	JR	Z,STCH3		; None: on down the rule.
	CALL	STSETF		; It reopens.
	LD	A,1		; STPLAC restores its place.
	LD	(STREST),A
; Shows a failed build's text with no place, once: on the file that opens,
; work file or not, the shown flag set so the next start doesn't repeat it.
; Takes the session. Changes A, HL, the shown flag and STSTA.
STNOTE:
	LD	A,(SESFLG)
	AND	SFNOPL		; A failed build with no place, not yet shown?
	CP	SFBLD
	RET	NZ		; Anything else has no message.
	LD	A,(SESTLN)
	OR	A
	RET	Z		; An empty record has no text to show.
	LD	HL,SESFLG
	SET	2,(HL)		; Shown once, on whatever file opens.
	LD	A,STAERR
	LD	(STSTA),A
	RET
				; No work file: MAIN, then the only .ASM.
STCH3:
	CALL	STNOTE		; The text shows here too, and only here.
	LD	HL,MAINNM	; THOR.PRJ's MAIN.
	LD	A,(HL)
	CP	' '
	JR	NZ,STSETF	; MAIN is the file.
	LD	DE,DMA		; The search returns directory records here.
	CALL	SETDMA		; The DMA's four directory entries.
	LD	HL,TRAFCB
	LD	A,(SESDRV)	; The drive STDRVS opens on for a bare start:
	LD	(HL),A		; the session's, 0 for the current.
	INC	HL		; On to the name.
	LD	B,8
				; ????????.ASM matches every .ASM in the area.
STCH4:
	LD	(HL),'?'	; Any character matches.
	INC	HL
	DJNZ	STCH4
	LD	(HL),'A'	; The type is fixed.
	INC	HL
	LD	(HL),'S'
	INC	HL
	LD	(HL),'M'
	LD	C,17		; Search for the first.
	CALL	TRACAL		; A is entry 0 to 3, or 255.
	CP	4		; 255 for none: the buffer stays unnamed.
	RET	NC
	PUSH	AF		; The first's place in the DMA's four entries.
	LD	C,18		; Search for the next.
	CALL	TRACAL
	INC	A		; 255 means there was no second.
	POP	BC		; B is the first's entry number.
	RET	NZ		; More than one: the buffer stays unnamed.
	LD	A,B
	RRCA			; Three rotates of 0 to 3 multiply by 32,
	RRCA			; the size of a directory entry.
	RRCA
	ADD	A,1		; Past the entry's user byte to its name.
	LD	E,A		; The entry's offset in the DMA.
	LD	D,0
	LD	HL,DMA
	ADD	HL,DE		; HL at the entry's 11-byte name.
; Sets the 11 bytes at HL as the file to open. Takes HL. Changes BC, DE, HL.
STSETF:
	LD	DE,FCB+1	; The FCB's name field.
	LD	BC,11
	LDIR
	RET

; Places the cursor, the file loaded: the saved place, or the line and column
; asked for. The view then follows the cursor at the first draw. Takes STREST,
; STLINE and STCOL. Returns CURSOR set, and TOP for a saved place. Changes all.
STPLAC:
	LD	A,(STREST)	; Set by STCHOS, 0 when nothing is to restore.
	DEC	A		; Only 1 is a saved place.
	JR	NZ,STPL1	; 0 or 2: a line and column.
	LD	HL,(SESCUR)
	CALL	STCLMP		; A file changed elsewhere may be shorter.
	CALL	STCRLF		; Never between a CR and its LF.
	LD	(CURSOR),HL
	EX	DE,HL		; DE keeps the cursor.
	LD	HL,(SESVTP)	; The saved top.
	OR	A
	SBC	HL,DE		; Compares the two.
	ADD	HL,DE		; HL restored, SBC's carry kept.
	JR	C,STPLA1	; A top before the cursor stands.
	EX	DE,HL		; A top past the cursor becomes the cursor.
				; The top goes to its line's start.
STPLA1:
	CALL	NAVLINST
	LD	(TOP),HL
	RET
				; A line and column, if any.
STPL1:
	LD	BC,(STLINE)	; The line asked for.
	LD	A,B
	OR	C
	RET	Z		; No line asked for: the top of the file.
	LD	HL,0		; Line 1 is offset 0.
				; One line each time, HL at the line's start.
STPW1:
	DEC	BC		; Line 1 needs no walk.
	LD	A,B
	OR	C
	JR	Z,STPW8		; At the line asked for.
	PUSH	BC
	PUSH	HL
	CALL	NAVNEXLI	; HL the next line, carry at the text's end.
	POP	DE		; This line's start, for a walk past the end.
	POP	BC
	JR	C,STPW7		; No next line.
	PUSH	DE		; DE holds the line's start.
	LD	DE,(LENGTH)
	OR	A
	SBC	HL,DE		; Compares HL with the length.
	ADD	HL,DE		; Leaves HL and the zero flag from SBC.
	POP	DE
	JR	NZ,STPW1	; Not the end: on to the next line.
				; Past the end: the empty line after a final LF
				; isn't a line, so the last real one is used.
STPW7:
	EX	DE,HL		; HL at the last line's start.
				; Then along the line, for a build error.
STPW8:
	LD	A,(STCOL)	; The error's column.
	OR	A
	JR	Z,STPW9		; No column.
	LD	B,A		; The count, from 1.
				; Column less one bytes, to the line's end.
STPW2:
	DEC	B		; Column 1 is the line's start.
	JR	Z,STPW9
	PUSH	BC
	PUSH	HL
	CALL	BUFBYTAT	; A the byte at HL, carry at the text's end.
	POP	HL
	POP	BC
	JR	C,STPW9		; The text's end.
	CP	13		; The CR ends the line.
	JR	Z,STPW9
	CP	10		; So does a bare LF.
	JR	Z,STPW9
	INC	HL		; One byte along.
	JR	STPW2
				; Wherever the walk stopped.
STPW9:
	LD	(CURSOR),HL	; The new cursor.
	RET

; Keeps the cursor from falling between a CR and its LF, moving it back over the
; CR. Takes HL. Returns HL. Changes A, BC, DE.
STCRLF:
	LD	A,H
	OR	L
	RET	Z		; Offset 0 has nothing before it.
	PUSH	HL		; BUFBYTAT doesn't keep HL.
	CALL	BUFBYTAT	; A the byte at the cursor.
	POP	HL
	CP	10
	RET	NZ		; Only an LF can follow a CR.
	DEC	HL		; The byte before it.
	PUSH	HL
	CALL	BUFBYTAT
	POP	HL
	CP	13
	RET	Z		; The LF has its CR: HL stays at the CR.
	INC	HL		; A bare LF: HL goes back to it.
	RET

; Keeps HL no further than the text's end. Takes HL. Returns HL, and DE at the
; text's length unless it was cut, then at the old HL. Changes DE, HL.
STCLMP:
	LD	DE,(LENGTH)	; The text's length.
	OR	A
	SBC	HL,DE		; Compares the two.
	ADD	HL,DE		; HL restored, SBC's carry kept.
	RET	C		; Before the end: it stands.
	EX	DE,HL		; Past the end: the end.
	RET

; The line a run chains, as templates for BLDTXT: the name alone, the way back.
STTPLR:	DB	2,0
STTPLT:	DB	"!",3,"TED",0
; Printed by function 9, which stops at the $.
STWATX:	DB	"Press a key$"
; THOR.PRJ's keys in number order, each with its 0, and a 0 to end them.
STKEYS:	DB	"MAIN",0,"ARGS",0,0
; THOR.PRJ as the file to open, in FCB form.
STPNAM:	DB	"THOR    PRJ"
PRJTYP:	DB	"PRJ"
; Any type, for the search of THOR.??? before the recovery.
STQTYP:	DB	"???"
; The keys a rewrite adds, padded so that their values line up.
STMKEY:	DB	"MAIN   ",0
; The comment at the end of a learned line.
STLEAR:	DB	" ; learned from TAS",13,10,0
; The announcement's front: 10 bytes, with no 0.
STANT:	DB	"THOR.PRJ: "
; EditorStartEnd
STAEND:
STPLIM	EQU	STAEND+1024
