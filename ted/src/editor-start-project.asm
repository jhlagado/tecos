; Start-up, recovery and THOR.PRJ: a rewrite cut short is put right, then the
; file is read whole and its keys checked by Edit's rules.

; Tells whether THOR.xxx is there, leaving it open in the transaction FCB with
; its attributes. Takes HL at the type. Returns zero when it isn't. Changes A,
; BC, DE, HL.
STHAS:
	CALL	THOFCB
	LD	C,15		; Open. Nothing is written, so no close is due.
	CALL	TRACAL
	INC	A		; 255, not found, goes to zero.
	RET

; Puts right a rewrite of THOR.PRJ that was cut short. There are four states:
; THOR.$$$ with THOR.PRJ stopped before the renames, so THOR.$$$ goes. THOR.$$$
; and THOR.BAK with no THOR.PRJ stopped between them, so the rename is finished
; and THOR.BAK goes. THOR.BAK with THOR.PRJ stopped before the last delete, so
; THOR.BAK goes. THOR.$$$ alone was a new file, so it goes, the keys still
; pending in the session. One search of THOR.??? first tells whether THOR.$$$
; or THOR.BAK is there at all, so a start with neither opens nothing here.
; Takes nothing. Changes A, BC, DE, HL.
STRECV:
	LD	DE,DMA		; The search's entries come to the DMA.
	CALL	SETDMA
	LD	HL,STQTYP	; Any type: THOR.???.
	CALL	THOFCB
	LD	C,17		; Search for the first.
				; Each entry found, or 255 at the end.
STREC3:
	CALL	TRACAL
	INC	A		; 255, no more, goes to zero.
	RET	Z		; Neither file: nothing to put right.
	DEC	A		; The entry's number, 0 to 3, in the DMA.
	RRCA			; Times 32: three right rotations of 0 to 3.
	RRCA
	RRCA
	LD	HL,DMA+9	; The entry's type.
	ADD	A,L		; The offset added to the low byte,
	LD	L,A		; and any carry goes on to H.
	JR	NC,STREC4
	INC	H
				; HL at the type: $$$ or BAK means recovery.
STREC4:
	LD	A,(HL)
	AND	$7F		; Without the read-only bit.
	CP	'$'		; Only THOR.$$$ starts with a $.
	JR	Z,STREC5
	CP	'B'		; THOR.BAK is the other.
	JR	NZ,STREC6
	INC	HL
	LD	A,(HL)
	AND	$7F		; Its second letter, without the attribute.
	CP	'A'
	JR	NZ,STREC6
	INC	HL		; On to the last letter.
	LD	A,(HL)
	AND	$7F
	CP	'K'
	JR	Z,STREC5	; THOR.BAK: the recovery runs.
				; Not one of them: the next entry.
STREC6:
	LD	C,18		; Search for the next.
	JR	STREC3
				; One is left: the four states, by opens.
STREC5:
	LD	HL,TEMEXT
	CALL	STHAS
	JR	Z,STREC2	; No THOR.$$$: only THOR.BAK can be left.
	LD	HL,PRJTYP
	CALL	STHAS
	JR	NZ,STREC1	; THOR.PRJ is whole, so THOR.$$$ is waste.
	LD	HL,BACEXT
	CALL	STHAS
	JR	Z,STREC1	; THOR.$$$ alone, a new file not finished.
	LD	HL,TEMEXT	; Between the renames: THOR.$$$ is the new file.
	CALL	THOFCB
	LD	DE,PRJTYP
	CALL	STREN		; THOR.$$$ takes its name, the new file whole.
	JR	STREC2		; THOR.BAK is what's left now.
				; A file that didn't finish is thrown away.
STREC1:
	LD	HL,TEMEXT	; The unfinished file's type.
	CALL	STDEL
				; Stopped before the last delete, THOR.BAK goes.
STREC2:
	LD	HL,BACEXT	; THOR.BAK's turn, whichever state came before.
	CALL	STHAS
	RET	Z
	LD	HL,PRJTYP	; THOR.BAK with no THOR.PRJ is kept.
	CALL	STHAS
	RET	Z
	LD	HL,BACEXT	; Falls into the delete.
; Deletes THOR.xxx, unless it's read-only, where the BDOS would end the program.
; Takes HL at the type. Changes A, BC, DE, HL.
STDEL:
	CALL	STHAS		; Open, for its attributes and its presence.
	RET	Z		; Nothing to delete.
	LD	A,(TRAFCB+9)	; The type's first byte.
	RLCA			; Its top bit marks a read-only file.
	RET	C		; Read-only: left where it is.
	LD	C,19		; Delete.
	JP	TRACAL		; A is the delete's result.

; Renames the file in the transaction FCB to THOR.xxx. Takes DE at the new type,
; with the old name in the FCB. Returns A 255 on a failure. Changes A, BC, DE,
; HL.
STREN:
	PUSH	DE		; The type goes on after the name.
	LD	HL,THONAM
	LD	DE,TRAFCB+16	; The new name sits in the FCB's second half.
	LD	BC,9
	LDIR
	POP	HL
	LD	C,3		; B is 0 after LDIR.
	LDIR			; Its three bytes, after the eight.
	LD	C,23		; Rename.
	JP	TRACAL		; Returns A 255 if the BDOS found no file.

; Reads THOR.PRJ whole into the room after the overlay, then checks its lines.
; A file over 1,024 bytes is invalid at line 1. Takes nothing. Returns MAINNM,
; STPEND, STPHAS, STSEEN and STARGS set, and STBAD at any bad line. Changes all.
STPRJ:
	LD	HL,MAINNM	; MAIN stays absent until a line gives it.
	LD	B,11
				; One blank for each byte of the name.
STPR0:
	LD	(HL),' '
	INC	HL
	DJNZ	STPR0
	LD	HL,STAEND	; An empty file ends where the room starts.
	LD	(STPEND),HL	; The rewrite's add point, if nothing is read.
	LD	HL,PRJTYP
	CALL	STHAS		; Is THOR.PRJ there?
	RET	Z		; No project file is a valid state.
	LD	A,1
	LD	(STPHAS),A	; A rewrite renames any old file.
	LD	HL,STAEND	; Records go here one after another.
				; Each pass reads a record: HL says where.
STPR1:
	LD	DE,STPLIM	; The room's limit, 1,024 bytes.
	OR	A
	SBC	HL,DE		; Compares HL with the limit.
	ADD	HL,DE		; HL restored, SBC's carry kept.
	JR	C,STPR10	; Below the limit: the record goes in the room.
; Full: it fits only if the file ends here.
	PUSH	HL
	LD	DE,DMA		; A last read, into the DMA, to see the end.
	CALL	SETDMA		; Keeps the DMA away from the room.
	LD	C,20		; Read one record.
	CALL	TRACAL
	POP	HL
	OR	A		; Zero means there was another record.
	JR	NZ,STPR2	; Nonzero is the end of the file: it fits.
	LD	HL,1		; Too long: invalid at line 1.
	LD	(STBAD),HL
	RET
				; There is room for the next record.
STPR10:
	PUSH	HL		; HL is the next record's place.
	EX	DE,HL		; The record's place, as the DMA.
	CALL	SETDMA
	LD	C,20		; Read the next record.
	CALL	TRACAL
	POP	HL
	OR	A
	JR	NZ,STPR2	; The end: HL is after the last record read.
	LD	DE,128
	ADD	HL,DE
	JR	STPR1
				; All read: a ^Z ends a full last record.
STPR2:
	LD	(HL),$1A
	LD	DE,DMA		; The usual DMA, for the session's turn.
	CALL	SETDMA
	LD	HL,STAEND	; Now the lines, from the text's start.
	LD	DE,0		; The line number, counted from 1.
				; Each line starts here, DE the line before.
STPL0:
	INC	DE
	LD	(STPNO),DE
	CALL	STBLK
	CP	$1A		; The text ends at its first ^Z.
	JR	Z,STPEOF
	CP	13		; An empty line.
	JR	Z,STPEOL
	CP	10		; Another, with no CR.
	JR	Z,STPEOL
	CP	';'		; A line that is all comment.
	JR	Z,STPEOL
	CALL	STKEY		; C is the key's number, HL after it.
	JR	C,STPBAD	; An unknown key, or one given twice.
	CALL	STVAL
	JR	C,STPBAD
				; To the next line, whatever is left of this.
STPEOL:
	LD	A,(HL)
	CP	$1A
	JR	Z,STPEOF	; The last line had no line end.
	INC	HL
	CP	10		; The LF that ends this line.
	JR	NZ,STPEOL
	LD	DE,(STPNO)	; STKEY and STVAL use DE.
	JR	STPL0
				; The rewrite adds new lines from here.
STPEOF:
	LD	(STPEND),HL
	RET
				; The line that failed is what STBAD holds.
STPBAD:
	LD	HL,(STPNO)	; The line that was being read.
	LD	(STBAD),HL
	RET

; Folds A to upper case, as Edit and the CCP fold names. Takes A. Returns A.
; Changes A.
STFOLD:
	CP	'a'
	RET	C		; Below the lower-case letters.
	CP	'z'+1
	RET	NC		; Above them.
	AND	$DF		; Bit 5 is all that differs.
	RET

; Reads a line's key. Takes HL at its first word. Returns C the key's
; number from 1 and HL after it, or carry if it's unknown or given twice, which
; is recorded in STSEEN. Changes A, BC, DE, HL.
STKEY:
	LD	DE,STKEYS	; The table of known keys.
	LD	C,1		; MAIN is key 1.
				; One key each time, from the word's start.
STKE1:
	PUSH	HL
				; Compares the word with this key, byte by byte.
STKE2:
	LD	A,(DE)
	OR	A
	JR	Z,STKE3		; The key's 0: all of it matched.
	LD	A,(HL)
	CALL	STFOLD		; THOR.PRJ's case doesn't matter.
	EX	DE,HL		; CP takes only (HL), and DE has the key's byte.
	CP	(HL)
	EX	DE,HL
	JR	NZ,STKE5	; Not this key.
	INC	HL
	INC	DE
	JR	STKE2
				; The word must end, or MAINX would match MAIN.
STKE3:
	LD	A,(HL)
	CP	' '		; A blank ends the word.
	JR	Z,STKE4
	CP	9		; Tab.
	JR	Z,STKE4
	CP	13		; CR.
	JR	Z,STKE4
	CP	10		; LF.
	JR	Z,STKE4
	CP	$1A		; The end of the text.
	JR	Z,STKE4
	CP	';'		; A comment.
	JR	NZ,STKE5
				; A match. HL stays after the key.
STKE4:
	POP	DE		; Drops the word's start.
	LD	A,1		; Bit 0, rotated once for each key.
	LD	B,C
				; The key's number becomes a bit, MAIN being 2.
STKE41:
	RLCA
	DJNZ	STKE41
	LD	B,A		; The key's bit, in B.
	LD	A,(STSEEN)
	AND	B
	SCF			; Given already: a key twice is invalid.
	RET	NZ
	LD	A,(STSEEN)
	OR	B		; The key's bit is added.
	LD	(STSEEN),A	; For the next line, and for the promotion.
	OR	A		; Clears carry for a good key.
	RET
				; No match: over this key to the next.
STKE5:
	LD	A,(DE)		; The rest of this key's text.
	INC	DE
	OR	A
	JR	NZ,STKE5
	POP	HL		; Back to the word's start.
	INC	C
	LD	A,(DE)
	OR	A		; An empty key ends the table.
	JR	NZ,STKE1
	SCF			; Unknown.
	RET

; Takes a key's value: MAIN or ARGS, the two keys THOR.PRJ has. MAIN needs
; one, may name a drive, is stored and must pass Edit's rule; ARGS takes
; anything. Takes HL after the key and
; C its number. Returns carry if the value is invalid. Changes A, BC, DE, HL.
STVAL:
	CALL	STBLK
	LD	B,A		; The value's first byte.
	LD	A,C
	CP	2		; ARGS.
	JR	NZ,STVAL1	; Not ARGS: it is MAIN.
	LD	(STARGS),HL	; Read at the run key: HL stays at it.
	OR	A		; Clears carry: any ARGS is valid.
	RET
				; MAIN, the one other key.
STVAL1:
	LD	A,B		; An empty value is invalid.
	CP	' '+1		; Controls and blanks mean nothing is there.
	RET	C
	CP	';'
	SCF			; A comment here means no value was given.
	RET	Z
	CALL	STDRVP		; MAIN may name a drive.
	LD	(STMDRV),A
	LD	DE,MAINNM	; MAIN's value, kept for the build key.
	CALL	STNAME		; Parsed into 11 bytes.
	PUSH	HL
	LD	HL,MAINNM
	CALL	STNCHK		; Edit's rule, on the parsed name.
	POP	HL
	RET	C		; A name Edit's rule refuses.
				; Only a comment may follow the value.
STVEND:
	CALL	STBLK
	CP	' '		; Below a blank is a control or line end.
	CCF			; Clear carry for a control: the line ends.
	RET	NC
	CP	';'
	RET	Z		; A comment, carry clear from CP.
	SCF			; Anything else after the value is invalid.
	RET

; Applies Edit's name rule to the 11 bytes at HL. Takes HL. Returns carry if
; it refuses them: no name, a bad character, or the type BAK or $$$. Changes A,
; B, DE, HL.
STNCHK:
	LD	A,(HL)
	CP	' '		; The first byte blank means no name.
	SCF			; An empty name is refused.
	RET	Z
	LD	B,11		; All 11 bytes of the FCB form.
				; Each byte that isn't a blank must pass.
STNCH1:
	LD	A,(HL)
	CP	' '		; Blanks are padding, not characters.
	CALL	NZ,STNCHR
	RET	C		; A character Edit refuses.
	INC	HL
	DJNZ	STNCH1
	DEC	HL		; Back to the type's three bytes.
	DEC	HL
	DEC	HL
	PUSH	HL		; COMEXTEQ moves it.
	LD	DE,BACEXT
	CALL	COMEXTEQ	; Zero if the type is BAK.
	POP	HL
	SCF
	RET	Z		; A save would make and delete such a file.
	LD	DE,TEMEXT
	CALL	COMEXTEQ
	SCF
	RET	Z		; Refused: the type is SAVE's own.
	OR	A		; Clears carry: the name stands.
	RET
; Tests one name character against Edit's rule. Each comparison splits off a
; range, allowed or refused. Takes A. Returns carry if it's refused. Changes
; nothing but the flags.
STNCHR:
	CP	'!'
	RET	C		; Controls and the blank are refused.
	CP	$7F
	CCF			; DEL and above are refused.
	RET	C
	CP	'*'
	CCF			; ! to ) are allowed.
	RET	NC
	CP	'-'
	RET	C		; * + , are refused.
	JR	Z,STNCH8	; - is allowed.
	CP	'0'
	RET	C		; . and / are refused.
	CP	':'
	CCF			; Digits are allowed.
	RET	NC
	CP	'@'
	RET	C		; : to ? are refused.
	CP	'['
	CCF			; @ and the letters are allowed.
	RET	NC
	CP	'^'
	RET	C		; [ \ ] are refused.
	CP	'_'		; Only _ remains to refuse.
	JR	NZ,STNCH8	; ^ and what is past _ are allowed.
	SCF			; _ itself is refused.
	RET
				; Allowed: carry clear.
STNCH8:
	OR	A
	RET

; Parses NAME.EXT at HL, folded, into the 11 bytes at DE, spaces first. Takes HL
; and DE. Returns HL after the name and A the byte that ended it, with any dot
; lacking a type marked so that STNCHK refuses it. Changes A, B, DE, HL.
STNAME:
	PUSH	DE		; Blanks first: an absent part stays absent.
	LD	B,11
	LD	A,' '
				; One blank for each of the 11.
STNAM0:
	LD	(DE),A		; The field starts all blank.
	INC	DE
	DJNZ	STNAM0
	POP	DE		; DE back at the start of the field.
	LD	B,8		; The name part holds eight.
				; One character of the name part.
STNAM1:
	CALL	STNAMC
	JR	Z,STNAM3	; The end, with no type.
	CP	'.'		; A dot ends the name part early.
	JR	Z,STNAM2
	LD	(DE),A		; Part of the name.
	INC	DE
	INC	HL
	DJNZ	STNAM1
	LD	A,(HL)		; Eight taken: only a dot may follow.
	CP	'.'		; A dot must follow all eight.
	JR	NZ,STNAM8	; Not a dot: the name ends, or is too long.
				; The type: B name bytes are left to skip.
STNAM2:
	INC	HL		; Over the dot.
	LD	A,E		; DE plus the B bytes left reaches the type.
	ADD	A,B		; B more bytes along.
	LD	E,A
	LD	A,D
	ADC	A,0		; The carry into the high byte.
	LD	D,A
	LD	B,3		; The type holds three.
	CALL	STNAMC
	JR	NZ,STNAM5	; A letter of the type: stored at STNAM5.
; A dot with no type: a character the name rule refuses, for STNCHK.
	PUSH	AF		; A is the byte that ended the name.
	LD	A,'*'		; Bad in any name, so STNCHK refuses it.
	LD	(DE),A
	POP	AF
	JR	STNAM3		; HL stays on the byte that ended the name.
				; The type's next character.
STNAM4:
	CALL	STNAMC		; The type's next byte, or its end.
	JR	Z,STNAM3
				; The first of the type joins here.
STNAM5:
	LD	(DE),A		; Stored in the type field.
	INC	DE
	INC	HL
	DJNZ	STNAM4
				; Full, or a name too long: A is the next byte.
STNAM8:
	LD	A,(HL)		; The byte that ended it, for the caller.
				; Clears carry for every way out.
STNAM3:
	OR	A
	RET
; Gives the next name character, folded, or says it has ended. Takes HL.
; Returns A the byte, zero set at the name's end. Changes A.
STNAMC:
	LD	A,(HL)
	CALL	STFOLD		; Name characters are folded to upper case.
	CP	':'		; Ends a name in THOR.ERR's NAME.EXT:line.
	RET	Z		; Zero: STNAME's caller sees the colon.
	CP	' '+1
	JR	C,STNAMZ	; A blank or a control ends it too.
	CP	';'		; A semicolon ends a name in THOR.PRJ.
	RET	NZ		; Any other byte is part of the name.
				; A blank, a control or a semicolon ends it.
STNAMZ:
	CP	A		; Zero set, A unchanged.
	RET

