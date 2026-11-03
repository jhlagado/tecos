; Start-up, deferred promotion: the keys learned from the last good build are
; added to THOR.PRJ, which is rewritten the way a save writes a file.

; Deferred promotion: each pending key the file lacks is appended, and THOR.PRJ
; rewritten by way of THOR.$$$ and THOR.BAK. Pending keys go, and are announced,
; only once the file is whole; any step that fails leaves them, and THOR.PRJ as
; it was. Takes THOR.PRJ's text in the room after the overlay. Changes all.
STPROM:
	LD	A,(SESFLG)
	RRCA			; Bit 0 into carry: only a good build teaches.
	RET	NC
	XOR	A		; No keys added yet.
	LD	(STCOUN),A
	LD	HL,SESPMN	; MAIN's pending name and its text.
	LD	BC,STMKEY
	LD	A,2		; MAIN's bit in STSEEN.
	CALL	STPKEY
	LD	HL,SESPOT	; OUT's pending name and its text.
	LD	BC,STOKEY
	LD	A,4		; OUT's bit.
	CALL	STPKEY
	LD	A,(STCOUN)	; How many keys were added?
	OR	A
	RET	Z		; Nothing to add, so the file stays untouched.
	LD	HL,(STPEND)	; The text's end, the new lines included.
				; ^Z fills the last record to its 128 bytes.
STPM1:
	PUSH	HL
	LD	DE,STAEND
	OR	A
	SBC	HL,DE		; The text's length so far.
	LD	A,L		; Only the low bits count.
	POP	HL
	AND	127		; Zero on a record's boundary.
	JR	Z,STPM2
	LD	(HL),$1A	; Pads the record.
	INC	HL
	JR	STPM1		; Until the record is full.
				; The whole text is ready: it must fit the room.
STPM2:
	LD	(STPEND),HL	; The end, now on a record's boundary.
	LD	DE,STPLIM+1	; One more, so carry means it fits.
	OR	A
	SBC	HL,DE		; 1,024 bytes are allowed, no more.
	JP	NC,STPFAI	; Over 1,024 bytes: the keys stay pending.
	LD	A,(STPHAS)	; Is there an old THOR.PRJ?
	OR	A
	JR	Z,STPM20	; No file yet, so none to protect.
	LD	HL,PRJTYP
	CALL	STHAS		; Opened again for its attributes.
	LD	A,(TRAFCB+9)
	RLCA			; The top bit marks a read-only THOR.PRJ.
	JP	C,STPFAI	; It isn't touched.
				; THOR.$$$ takes the whole text first.
STPM20:
	LD	HL,TEMEXT	; The new file's FCB.
	CALL	THOFCB
	LD	C,22		; Make the file.
	CALL	TRACAL
	INC	A		; 255: no directory room.
	JP	Z,STPFAI
	LD	HL,STAEND	; Writes from the text's start.
				; One record each time round, until STPEND.
STPM3:
	LD	DE,(STPEND)	; The end of what's to go.
	OR	A
	SBC	HL,DE		; Compares the two.
	ADD	HL,DE		; HL restored, SBC's carry kept.
	JR	NC,STPM4	; All written.
	PUSH	HL
	EX	DE,HL		; The record's address becomes the DMA.
	CALL	SETDMA		; DMA at this record.
	LD	C,21		; Write it.
	CALL	TRACAL
	POP	HL
	OR	A
	JR	NZ,STPFA1	; A failed write loses THOR.$$$.
	LD	DE,128		; The next record's place.
	ADD	HL,DE
	JR	STPM3
				; All written: close, then the two renames.
STPM4:
	LD	DE,DMA		; The usual DMA before the close.
	CALL	SETDMA
	LD	C,16		; Close.
	CALL	TRACAL
	INC	A		; 255: a failed close.
	JR	Z,STPFA1	; THOR.$$$ is no use now.
	LD	A,(STPHAS)	; Is there an old THOR.PRJ to keep?
	OR	A
	JR	Z,STPM5		; A new file has no old one to keep.
	LD	HL,PRJTYP	; The old file's FCB.
	CALL	THOFCB
	LD	DE,BACEXT	; Its new type.
	CALL	STREN		; THOR.PRJ to THOR.BAK.
	INC	A		; 255: a failed rename.
	JR	Z,STPFA1	; THOR.PRJ still stands, so THOR.$$$ goes.
				; The new file takes its name.
STPM5:
	LD	HL,TEMEXT	; The new file's FCB.
	CALL	THOFCB
	LD	DE,PRJTYP	; Its final type.
	CALL	STREN		; THOR.$$$ to THOR.PRJ.
	INC	A		; 255: a failed rename.
	JR	Z,STPFAI	; Left for the next start's recovery.
	LD	HL,BACEXT	; The last step: the old copy goes.
	CALL	STDEL
	LD	HL,SESPMN	; The file is whole: the pending keys can go.
	LD	A,(HL)		; Pending MAIN, if any.
	CP	' '
	JR	Z,STPM6		; No MAIN was pending.
	PUSH	HL		; The field, for STANN and STCLRN.
	LD	DE,MAINNM	; This run's MAIN is the name just learned.
	LD	BC,11
	LDIR
	POP	HL
	PUSH	HL
	CALL	STANN		; Into the session's text.
	POP	HL
	CALL	STCLRN		; No longer pending.
				; The same for OUT.
STPM6:
	LD	HL,SESPOT	; Pending OUT, if any.
	LD	A,(HL)
	CP	' '
	RET	Z		; None pending.
	PUSH	HL
	CALL	STANN		; Replaces MAIN's announcement, if it made one.
	POP	HL
	JP	STCLRN		; Returns to STARTUP.
				; After a failure with THOR.$$$ made.
STPFA1:
	LD	DE,DMA		; The DMA may still be in the text.
	CALL	SETDMA
	LD	HL,TEMEXT
	CALL	STDEL		; THOR.PRJ stands, so THOR.$$$ goes.
				; Failed: keys stay pending, none announced.
STPFAI:
	LD	A,STAPRJ	; The message for the first draw.
	LD	(STSTA),A
	RET

; Appends one pending key to the text, unless the file has that key, which
; drops its candidate unwritten. Takes HL its field, BC its text and A its bit
; in STSEEN. Returns STPEND moved and STCOUN counted. Changes A, B, DE, HL.
STPKEY:
	LD	D,A		; D holds the bit.
	LD	A,(STSEEN)
	AND	D		; A key the user has written wins over ours.
	JP	NZ,STCLRN
	LD	A,(HL)		; The pending name's first byte.
	CP	' '
	RET	Z		; Nothing pending for this key.
	PUSH	HL
	LD	DE,(STPEND)	; Writes at the text's end.
	LD	A,(STCOUN)
	OR	A		; Only the first new line can need a line end.
	CALL	Z,STPNL
	LD	H,B		; The key's text to HL.
	LD	L,C
	CALL	STPCPY		; The key, padded to line up.
	POP	HL		; The pending name's field.
	CALL	STUNP		; Its value, as text.
	LD	HL,STLEAR	; " ; learned from TAS", CRLF.
	CALL	STPCPY		; The comment and the line end.
	LD	(STPEND),DE	; The new end.
	LD	HL,STCOUN
	INC	(HL)		; Counted, so that the file gets rewritten.
	RET
; Copies the text at HL to DE, up to its 0. Takes HL and DE. Returns DE after
; the copy. Changes A, DE, HL.
STPCPY:
	LD	A,(HL)
	OR	A		; The 0 isn't copied.
	RET	Z
	LD	(DE),A		; A byte of the text.
	INC	DE
	INC	HL
	JR	STPCPY
; Adds a CRLF at DE if the user's last line has none. Takes DE at the end.
; Returns DE after anything added. Changes A, DE, HL.
STPNL:
	LD	HL,STAEND	; Compares DE with the room's start.
	OR	A
	SBC	HL,DE
	RET	Z		; An empty file has no last line.
	DEC	DE		; Looks at the byte before DE.
	LD	A,(DE)		; The text's last byte.
	INC	DE		; DE back at the end.
	CP	10
	RET	Z		; It ends in its own line end.
	LD	A,13		; The line end the user's line lacks.
	LD	(DE),A
	INC	DE
	LD	A,10		; The LF after the CR.
	LD	(DE),A
	INC	DE
	RET			; DE after the CRLF.

; The announcement: the name at HL after THOR.PRJ:, as the session's text.
; A second key's replaces the first's. Takes HL. Changes A, BC, DE, HL.
STANN:
	LD	DE,SESTXT	; The session's text field.
	PUSH	HL		; The name's address, kept.
	LD	HL,STANT
	LD	BC,10		; THOR.PRJ: and its blank.
	LDIR
	POP	HL
	CALL	STUNP		; DE after the name.
	LD	HL,0-SESTXT	; DE less the field's start is the length.
	ADD	HL,DE
	LD	A,L		; Under 36, so L is all of it.
	LD	(SESTLN),A
	LD	A,STAERR	; The message prints the session's text.
	LD	(STSTA),A	; Shown at the first draw.
	RET

; Writes the 11 bytes at HL as NAME.EXT at DE, leaving out blanks. Takes HL
; and DE. Returns DE after the text. Changes A, B, DE, HL.
STUNP:
	LD	B,8		; The name part.
				; Each byte of the name but the blanks.
STUN1:
	LD	A,(HL)		; The next byte of the name.
	INC	HL
	CP	' '
	JR	Z,STUN2		; A blank is left out.
	LD	(DE),A		; Part of the name.
	INC	DE
				; The count runs on for the blanks too.
STUN2:
	DJNZ	STUN1		; Eight bytes in all.
	LD	A,(HL)		; HL at the type's first byte.
	CP	' '
	RET	Z		; No type, so no dot.
	LD	A,'.'		; The dot before the type.
	LD	(DE),A
	INC	DE
	LD	B,3		; The type's three.
				; The type, up to its first blank.
STUN3:
	LD	A,(HL)		; The next byte of the type.
	INC	HL
	CP	' '
	RET	Z		; A short type ends the text.
	LD	(DE),A
	INC	DE
	DJNZ	STUN3		; Up to three.
	RET

