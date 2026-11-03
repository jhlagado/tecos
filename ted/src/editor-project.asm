; The project module's resident part: the session's write, the keys after ^T
; and the session's message on the status row. The start-up overlay is gone by
; the time these run, so all they need is here or in the workspace.

; EditorProjectCodeStart
PROCODST:
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,HL
; Tells whether the buffer's file is an .ASM, the only kind of file that can
; be the work file. Takes nothing. Returns zero set for an .ASM. Changes A, HL.
SESASM:
	LD	HL,FCB+9	; The type follows the drive and the name.
; Tells whether the type at HL is ASM. Takes HL. Returns as SESASM does.
ISASM:
	LD	A,(HL)
	CP	'A'		; Three letters, any mismatch leaving NZ.
	RET	NZ		; Not A: not an .ASM.
	INC	HL
	LD	A,(HL)
	CP	'S'		; The middle letter.
	RET	NZ
	INC	HL		; On to the last letter.
	LD	A,(HL)
	CP	'M'		; The last letter's result is the answer.
	RET

;@ROUTINE in HL out A clobbers carry,zero,sign,parity,halfCarry,BC,DE,HL
; Builds THOR.xxx in the transaction FCB. Takes HL at the three-byte type.
; Returns the FCB ready to open and A 0. Changes A, BC, DE, HL.
THOFCB:
	PUSH	HL		; The type waits while the name goes in.
	LD	HL,THONAM	; The drive byte and the eight of the name.
	LD	DE,TRAFCB
	LD	BC,9
	LDIR
	POP	HL		; The type's address, kept since the first LDIR.
	LD	C,3		; B is 0 after LDIR, so BC is the type's three.
	LDIR
	XOR	A		; The FCB's other 24 of 36 bytes go to zero.
	LD	B,24		; The count for CLEFCBTA, which fills from DE.
	JP	CLEFCBTA

;@ROUTINE out A clobbers carry,zero,sign,parity,halfCarry,BC,DE,HL
; Writes the session. If the buffer is an .ASM it first takes the work file's
; name, cursor and top; any other file leaves the work file's own in place.
; Takes nothing. Returns STATUS at STASES if the write failed. Changes A, BC,
; DE, HL.
SESWRI:
	CALL	SESASM
	JR	NZ,SESWRF	; Not an .ASM: the record stands as it is.
	LD	HL,(CURSOR)	; The place a bare TED will restore.
	LD	(SESCUR),HL
	LD	HL,(TOP)
	LD	(SESVTP),HL
	LD	HL,FCB+1	; The buffer becomes the work file.
	LD	DE,SESWRK
	LD	BC,11		; A name is 11 bytes in FCB form.
	LDIR
; Writes the record as it stands, by way of THOWRI below. A failed write is
; reported on its own. Takes nothing. Returns and changes as SESWRI does.
SESWRF:
	LD	HL,SESTYP
	LD	DE,SESREC	; THOWRI takes the type and the record.
; Writes one record to THOR.xxx, over any record it holds. Takes HL at the
; type and DE at the 128 bytes. Returns STATUS at STASES on any failure, with
; the DMA back at its usual place. Changes A, BC, DE, HL.
THOWRI:
	PUSH	DE		; THOFCB uses DE.
	CALL	THOFCB
	POP	DE		; THOWRI's record, back for the DMA.
	CALL	SETDMA		; The record to write.
	LD	C,15		; Open: an old file is written from record 0.
	CALL	TRACAL
	INC	A		; 255, no such file, goes to zero.
	JR	Z,SESWR3	; No file: make one.
	LD	A,(TRAFCB+9)	; The type's first byte.
	RLCA			; Its top bit marks a read-only file.
	JR	C,SESWRX	; Writing it would end the program in the BDOS.
	LD	A,(TRAFCB+15)	; Its records: one already there needs no close.
	JR	SESWR1		; A writable file: on to the write.
				; No file yet, so the record makes a new one.
SESWR3:
	LD	C,22		; Make the file.
	CALL	TRACAL
	INC	A		; 255 again: the directory is full.
	JR	Z,SESWRX
	XOR	A		; A new file: its entry needs the close.
				; Writes, then closes a file that had no record.
SESWR1:
	PUSH	AF		; The old file's record count, or 0.
	LD	C,21		; One sequential write.
	CALL	TRACAL
	OR	A		; Any nonzero result means it wasn't written.
	POP	BC		; B the count; POP leaves the flags.
	JR	NZ,SESWRX
	INC	B		; Tests B for 0, leaving A alone.
	DEC	B
	JR	NZ,SESWR2	; Rewritten in place: the directory stands.
	LD	C,16		; The close.
	CALL	TRACAL
	INC	A		; 255: the close failed, with the same message.
	JR	NZ,SESWR2	; Closed: the session is on disk.
				; Every failure ends here, as No session.
SESWRX:
	LD	A,STASES
	LD	(STATUS),A	; Later keys read STATUS for this failure.
				; Everything else expects the usual DMA.
SESWR2:
	LD	DE,DMA		; THOR.PRJ's room and DMA reads need it back.
	JP	SETDMA

; Called for a good save. An .ASM sets the changed flag, since the last build
; no longer matches its source, then the session is written, unless a key
; saved, since the key writes it. Takes nothing. Returns and changes as SESWRI
; does.
SESSAV:
	CALL	SESASM
	JR	NZ,SESSA1	; A text file changes nothing a build uses.
	LD	HL,SESFLG
	SET	1,(HL)		; SFCHG: bit 1 of the flags.
				; A key's save leaves the write to the key.
SESSA1:
	LD	A,(LDRVL)
	RLA			; Bit 7, set by KEYSAV for the save.
	RET	C		; The key writes the session itself.
	JR	SESWRI

; The ^T prefix: the next key names what to do, every action a line of the
; CCP's. Entered by a jump from the main loop. Takes nothing. Leaves through
; the key's routine, or rings and redraws for any other key. Changes all.
COMPRE:
	CALL	READBYTE	; The key named by the prefix.
	CP	27		; An arrow or other sequence begins with Esc.
	JR	Z,PREESC
	OR	$20		; Folded, so ^T B and ^T b are the same key.
	LD	HL,PRETAB
				; Each entry is a key and its routine's address.
PRELOO:
	LD	B,(HL)
	INC	HL
	INC	B		; Tests B for the table's 0, leaving A alone.
	DEC	B		; Back again: zero if B was 0.
	JP	Z,COMUNS	; Not a key: ring as any unsupported key does.
	CP	B
	JR	Z,PREHIT
	INC	HL		; Over the address of a key that didn't match.
	INC	HL
	JR	PRELOO
				; A match: HL is at its routine's address.
PREHIT:
	LD	A,(HL)		; The low byte waits in A while H is loaded.
	INC	HL
	LD	H,(HL)
	LD	L,A
	JP	(HL)		; The keys leave by the chain or the main loop.

; An escape sequence after the prefix is taken whole and rings, so none of it
; is typed into the buffer. Takes nothing. Leaves through COMUNS.
PREESC:
	CALL	REAESCBY
	JP	C,COMUNS	; Carry: nothing followed, so it was a bare Esc.
	CP	'['
	JP	NZ,COMUNS	; Not a sequence with a final byte.
	CALL	REAESCBY	; The final byte, not to be taken as a key.
	JP	COMUNS		; Rings, the sequence used up.

; Saves the buffer for a key. Called from the key's routine, and if the save
; fails or is cancelled it drops that return and goes to the main loop, so the
; key stops there. Takes nothing. Returns only after a good save. Changes all.
KEYSAV:
	LD	HL,LDRVL	; Bit 7 tells SESSAV the key writes the session.
	SET	7,(HL)
	CALL	SAVE		; An unnamed buffer takes its name here.
	LD	HL,LDRVL	; The load drive alone again; flags kept.
	RES	7,(HL)
	JR	C,KEYSA1
	LD	A,(FCB+1)	; SAVE's prompt puts a given name here.
	CP	' '		; Still unnamed: Esc at the prompt.
	RET	NZ
	POP	HL		; The key ends with nothing chained.
	JP	COMREN
				; The failed save has set its own message.
KEYSA1:
	POP	HL		; The key won't go on.
	SCF			; Asks COMCOM for the bell.
	JP	COMCOM		; Rings, and the failure's message shows.

; Chooses the source a key takes: MAIN, the pending MAIN, the buffer's .ASM or
; the work file, in that order. The pending MAIN comes before the buffer so that
; an error opened in an include doesn't change what is built. Takes nothing.
; Returns HL at the 11-byte name, or with none stays on No source, dropping the
; caller's return. Changes A, HL.
BLDSEL:
	LD	HL,MAINNM	; THOR.PRJ's MAIN, as read at start-up.
	LD	A,(HL)
	CP	' '		; An absent name is 11 blanks.
	RET	NZ		; MAIN wins whenever the project names one.
	LD	HL,SESPMN	; The source the last build key used.
	LD	A,(HL)
	CP	' '
	RET	NZ		; The pending name is the next choice.
	CALL	SESASM
	LD	HL,FCB+1	; LD keeps the zero flag SESASM gave.
	RET	Z
	LD	HL,SESWRK	; Last, the work file.
	LD	A,(HL)
	CP	' '
	RET	NZ		; A work file: the last choice.
; Stays on No source, dropping the key's return. Takes nothing.
BLDNOS:
	POP	HL		; The key's return: on to the main loop.
	LD	A,STANOS	; The message for no usable name.
; Writes the session, which a key's save left to the key, then shows the status
; code in A and goes back to the main loop.
BLDSTA:
	PUSH	AF		; The key's message wins over the write's.
	CALL	SESWRI
	POP	AF
	LD	(STATUS),A	; Shared by every message that ends a key.
	JP	COMREN		; Redraws with it and waits for a key.

; ^T R: a build with the run-pending flag, for the start after the build.
; Takes nothing. Leaves as COMBLD does.
COMRUN:
	LD	A,SFRUN		; The flag BLDGO adds to the session's.
	JR	BLDGO		; The rest of the key is the same.
; ^T B: saves, writes THOR.ERR then the session, and chains the build. THOR.ERR
; comes first: a session saying a build runs with no record would read as a
; good build. Takes nothing. Leaves by the chain, or to the main loop with a
; message. Changes all, and STLINE, spare once the file is placed.
COMBLD:
	XOR	A		; No flag to add.
				; A is the flag to add. STLINE keeps it.
BLDGO:
	LD	(STLINE),A
	CALL	KEYSAV
	CALL	BLDSEL		; HL at the source's 11 bytes.
	LD	(SCRATCHA),HL	; The source, for BLDTXT and below.
	LD	HL,TPLBLD
	LD	DE,DMA		; Function 47 takes its line from the DMA.
	CALL	BLDTXT		; The chained line, now at the DMA.
	JP	C,BLDNOQ	; A ! in the name would split the line.
	XOR	A		; Clear, so that STATUS reports this write.
	LD	(STATUS),A
	LD	HL,ERRTYP
	LD	DE,BLDNOT	; 128 bytes go, and only its first line counts.
	CALL	THOWRI		; The DMA moves, leaving the line intact.
	LD	A,(STATUS)	; A failed write left STASES here.
	CP	STASES
	JP	Z,BLDSTA	; No record: the key stays, the flag unset.
	LD	HL,(SCRATCHA)
	LD	A,(MAINNM)
	CP	' '		; Blanks mean no MAIN in THOR.PRJ.
	JR	NZ,BLDNA1	; MAIN stands, so there is nothing to learn.
	LD	DE,SESPMN	; Pending, learned only after a good build.
	LD	BC,11
	LDIR
	LD	HL,(SCRATCHA)	; LDIR moved it, and the output needs it.
				; The output, NAME.COM, for the next start.
BLDNA1:
	LD	DE,SESBLT
	LD	BC,8		; The name part only.
	LDIR
	EX	DE,HL		; HL now at the output's type.
	LD	(HL),'C'	; The output is always a .COM.
	INC	HL
	LD	(HL),'O'
	INC	HL
	LD	(HL),'M'
	XOR	A		; An old message goes with the old build.
	LD	(SESTLN),A
	LD	A,(STLINE)	; The run flag, kept over the save.
	LD	B,A		; B holds it while the flags are read.
	LD	HL,SESFLG
	LD	A,(HL)
	AND	$FE		; Bit 0: the result isn't known yet.
	OR	SFBUSY+SFBLD	; Building, and a build is held.
	OR	B		; The run-pending bit, or nothing.
	LD	(HL),A
	CALL	SESWRI		; A failed write shows, and the chain goes on.
; Chains the line at DMA by function 47, which doesn't return unless it refused.
; Takes the line at DMA. Returns only to the main loop, on Chain refused.
BLDCHN:
	CALL	BLDCH0		; Comes back only on a refusal.
; Shows the refusal and stays in this buffer.
BLDFIN:
	LD	A,STACHA	; Function 47 came back: the message.
	LD	(STATUS),A
	CALL	RENDER		; The chain's exit cleared the screen.
	JP	MAINLOOP	; The key is over and the buffer stays.
; A name that can't go on a line, by a jump: stays on No source.
BLDNOQ:
	LD	A,STANOS	; The message for a name that can't be used.
	JP	BLDSTA
; Leaves the screen as a quit does and chains. Takes the line at DMA. Returns
; only on a refusal, with the building and run-pending flags cleared in memory,
; and THOR.ERR left so the next start says the build didn't finish. Changes all.
BLDCH0:
	CALL	COMEX1		; The terminal back as the CCP expects it.
	LD	C,47		; On success nothing here runs again.
	CALL	CALLBDOS	; Still here: a refusal, or no function 47.
	LD	HL,SESFLG
	LD	A,(HL)
	AND	$9F		; Clears bits 5 and 6, building and run pending.
	LD	(HL),A
	RET			; To the key, which reports the refusal.

; ^T D: the program under TDB. Nothing is built, so no record and no flag.
; Takes nothing. Leaves as COMBLD does.
COMDBG:
	CALL	KEYSAV
	CALL	BLDSEL		; HL at the source's 11 bytes.
	LD	(SCRATCHA),HL	; The name BLDTXT puts on the line.
	LD	HL,TPLDBG
	LD	DE,DMA
	CALL	BLDTXT		; The name alone, since TDB takes no type.
	JP	C,BLDNOQ	; A ! in the name would split the line.
	CALL	SESWRI
	JP	BLDCHN		; Chained like a build.

; ^T O: saves, asks, and chains TED NAME, the buffer becoming the previous
; file. One buffer stays. Takes nothing. Leaves by the chain, or to the main
; loop with a message. Changes all.
COMOPN:
	CALL	KEYSAV
	CALL	SESWRI		; The buffer's place, kept before the chain.
	LD	HL,FCB+1	; COMNAME parses into the FCB, so the buffer's
	LD	DE,TRAFCB+1	; name waits here in case it is needed again.
	LD	BC,11
	LDIR
	LD	HL,DMA
	LD	(HL),0		; The prompt starts with an empty answer.
	LD	DE,OPNPRO
	CALL	LITINP		; Fills the DMA with the answer.
	JP	C,COMREN	; Esc: the name in the FCB was never touched.
	LD	HL,DMA		; The answer's start, for the name's parse.
	LD	B,(HL)		; The answer's length, its text after it.
	INC	HL
	CALL	COMSKISP
	JR	Z,OPNBAD	; Nothing but blanks.
	CALL	COMNAME		; Edit's name rule, into the FCB.
	JR	C,OPNBAD	; A name Edit's rule refuses.
	LD	HL,FCB+1
	LD	(SCRATCHA),HL	; The new name goes on the line.
	LD	HL,TPLTED
	LD	DE,DMA
	CALL	BLDTXT		; Chained line at the DMA, the FCB still new.
	JR	C,OPNBAD	; A ! would split the chained line.
	CALL	OPNFCB		; From here the buffer is the FCB's name again.
	CALL	KEYHLD		; For a refusal, the old previous file.
	CALL	KEYPRV		; The buffer's name and place replace it.
	LD	A,2		; Chained: the start leaves pending MAIN alone.
	LD	(SESFL2),A
	CALL	SESWRF		; The work file was written just above.
	CALL	BLDCH0		; Comes back only on a refusal.
; Function 47 refused: the previous file back as it was, and the chain flag
; cleared on disk. Takes the old record at DMA+64. Leaves through BLDFIN.
KEYUND:
	LD	HL,DMA+64	; Where KEYHLD kept it.
	LD	DE,SESPRV
	LD	BC,15
	LDIR
	XOR	A		; Nothing chained, so the flag goes.
	LD	(SESFL2),A
	CALL	SESWRF		; The disk agrees with memory again.
	JP	BLDFIN		; Then the Chain refused message.
; A refused name: the buffer's own name back, and No name.
OPNBAD:
	CALL	OPNFCB
	LD	A,STAUNNAM	; The message for a refused name.
	JP	BLDSTA
; Puts the buffer's name back from the transaction FCB. Takes nothing. Changes
; BC, DE, HL.
OPNFCB:
	LD	HL,TRAFCB+1	; Where COMOPN kept it.
	LD	DE,FCB+1	; The field the rest of the program reads.
	LD	BC,11
	LDIR
	RET
; Keeps the previous file at DMA+64, clear of the chained line, for a refusal.
; Takes nothing. Changes BC, DE, HL.
KEYHLD:
	LD	HL,SESPRV	; From the session's slot.
	LD	DE,DMA+64
	LD	BC,15		; Its name, its cursor and its top.
	LDIR			; Copied whole, then back to the caller.
	RET
; Records the buffer and its place as the previous file. Takes nothing. Changes
; A, BC, DE, HL.
KEYPRV:
	LD	HL,FCB+1
	LD	DE,SESPRV
	LD	BC,11
	LDIR			; Its name, and HL ends after the field.
	EX	DE,HL		; HL now at the cursor's field.
	LD	DE,(CURSOR)	; Little-endian, as all the record's words are.
	LD	(HL),E
	INC	HL
	LD	(HL),D		; The cursor's high byte.
	INC	HL
	LD	DE,(TOP)	; The view's top follows the cursor.
	LD	(HL),E
	INC	HL
	LD	(HL),D
	RET

; ^T F: the previous file by chain, the buffer taking its record. An .ASM comes
; back at its place, as the place flag and the tail's name agree; a text file
; opens at the top. Takes nothing. Leaves by the chain, or to the main loop with
; a message. Changes all.
COMFLP:
	LD	A,(SESPRV)	; An empty slot holds a blank first byte.
	CP	' '
	JP	Z,BLDNOQ	; No previous file: No source.
	CALL	KEYSAV
	CALL	SESWRI		; The buffer's place, before it is overwritten.
	CALL	KEYHLD		; The target's record, safe at DMA+64.
	LD	HL,SESWRK	; The work file, its cursor and top, held too:
	LD	DE,DMA+96	; an .ASM target overwrites them below.
	LD	BC,15
	LDIR
	LD	HL,DMA+64	; The held record, for the line's name.
	LD	(SCRATCHA),HL	; The target's name goes on the line.
	LD	HL,TPLTED
	LD	DE,DMA
	CALL	BLDTXT
	JP	C,BLDNOQ	; A ! in the target's name stops the flip.
	CALL	KEYPRV		; The buffer goes into the previous slot.
	LD	A,2		; Chained, with no place to restore so far.
	LD	(SESFL2),A
	LD	HL,DMA+64+8	; The target's type, after its eight.
	CALL	ISASM
	JR	NZ,FLPTXT	; Only an .ASM is a work file.
	LD	HL,DMA+64	; The target's record, whole.
	LD	DE,SESWRK
	LD	BC,15
	LDIR
	LD	A,3		; Chained, and bit 0: restore the place.
	LD	(SESFL2),A
				; Text or .ASM, the chain is the same.
FLPTXT:
	CALL	SESWRF		; The record, whichever way it was set.
	CALL	BLDCH0		; Comes back only on a refusal.
	LD	HL,DMA+96	; Refused: the work file as it was,
	LD	DE,SESWRK	; then the rest as for open.
	LD	BC,15
	LDIR
	JP	KEYUND		; Open's undo finishes the job.

; Expands the template at HL to DE, as far as its 0. Byte 1 stands for the name
; at SCRATCHA and its type, byte 2 for the name alone, byte 3 for the drive TED
; was loaded from. Takes HL, DE, SCRATCHA and LDRVL. Returns DE at the copied
; 0, carry clear, or carry at a ! in the name, which would split the chained
; line. Changes A, BC, DE, HL.
BLDTXT:
	LD	A,(HL)
	INC	HL
	LD	(DE),A		; The 0 goes too, ending the line.
	OR	A
	RET	Z		; Carry is clear from the OR.
	CP	3		; Bytes 1 and 2 are the codes for a name.
	JR	C,BLDTX1	; 1 or 2 is a name, written over this byte.
	JR	Z,BLDLD		; 3 is the load drive, before a tool's name.
	INC	DE		; An ordinary byte of the template.
	JR	BLDTXT
				; The load drive: BLDDRV returns to BLDTXT.
BLDLD:
	LD	BC,BLDTXT
	PUSH	BC
	LD	A,(LDRVL)	; 1 for A:, set at the start.
; Writes drive A's letter and colon at DE, or nothing for 0. Takes A and DE.
; Returns DE after them. Changes A, DE.
BLDDRV:
	OR	A
	RET	Z		; The current drive: no letter.
	ADD	A,'A'-1		; Drive 1 is A:.
	LD	(DE),A		; The letter, then the colon.
	INC	DE
	LD	A,':'
	LD	(DE),A
	INC	DE		; DE after the colon, for what follows.
	RET
				; A name: C says which kind, B counts eight.
BLDTX1:
	PUSH	HL		; The template's place.
	LD	C,A		; The code, which BLDDRV leaves.
	LD	A,(SESDRV)	; The project's drive, 0 for the current.
	CALL	BLDDRV		; Its letter, or none.
	LD	HL,(SCRATCHA)	; The name BLDTXT was given.
	LD	B,8
	CALL	BLDCPY		; The name, HL then at the type.
	JR	C,BLDFAI	; A ! can't go on a line.
	DEC	C		; Code 1 goes to zero: the type is wanted.
	JR	NZ,BLDDON	; Code 2: the name alone.
	LD	A,(HL)
	CP	' '		; A blank type's first byte means no type.
	JR	Z,BLDDON	; A typeless name gets no dot.
	LD	A,'.'
	LD	(DE),A
	INC	DE
	LD	B,3		; The type's three letters.
	CALL	BLDCPY
	JR	C,BLDFAI	; A ! in the type.
				; Back to the template's next byte.
BLDDON:
	POP	HL		; The template's place, pushed at BLDTX1.
	JR	BLDTXT		; Carries on after the name.
				; Carry set: drops the place and returns it.
BLDFAI:
	POP	HL		; POP leaves the carry for the key.
	RET

; Copies a field of B bytes from HL to DE up to its first blank. Takes HL, DE
; and B. Returns HL after the field, DE after what was copied, carry clear, or
; carry at a !, which can't go on a line. Changes A, B, DE, HL.
BLDCPY:
	LD	A,(HL)
	INC	HL
	CP	' '
	JR	Z,BLDSKP	; The rest of the field is blank.
	CP	'!'
	SCF			; SCF keeps the zero flag of the compare.
	RET	Z		; A ! in the name.
	LD	(DE),A
	INC	DE
	DJNZ	BLDCPY		; The field's next byte.
	OR	A		; A letter: clears the carry.
	RET
				; HL past this blank: B less 1 more to the end.
BLDSKP:
	DEC	B
	RET	Z		; Carry clear from the compare with a blank.
	INC	HL
	JR	BLDSKP

; Prints the session's text on the status row, by its length, for the STAERR
; message. Takes nothing. Changes A, BC, DE, HL.
STAERM:
	LD	HL,SESTLN	; The length byte, just before the text.
	LD	A,(HL)
	OR	A
	RET	Z		; An empty text prints nothing.
	LD	B,A		; The count of bytes to print.
				; Each byte of the text follows the length.
STAERL:
	INC	HL
	LD	A,(HL)		; The next character, from the record.
	PUSH	HL		; STABYT uses both.
	PUSH	BC
	CALL	STABYT		; Prints it, stopping at the row's end.
	POP	BC		; The count and the place, back from the stack.
	POP	HL
	DJNZ	STAERL		; B bytes in all.
	RET
; EditorProjectCodeEnd
PROCODEN:
