; Source files. A window of whole records is parsed in place. A line starts
; with at least a page of the file after it, or the file's end. The window
; ends with a line feed and an end-of-file mark, so a comment's search needs
; no count. Each frame of the include stack keeps its file's place as a record
; and an offset.

; OPENSRC opens the file whose FCB is at CURF and fills the window. A file that
; cannot be opened is an error. Returns HL at the file's first byte.
OPENSRC:
	LD	DE,(CURF)
	LD	C,FBOPEN
	CALL	BDOS		; Open returns FFh if the file is not there.
	INC	A
	JP	Z,ERFILE
	LD	HL,0		; Records read so far locates the resume point.
	LD	(RECS),HL	; The file's first record will be read next.
	XOR	A
	LD	(EOFF),A	; EOFF says the window holds the file's end.
	LD	DE,WBUF
	CALL	FILLW		; Starting at the window's first byte.
	LD	HL,WBUF		; The first line is the window's first byte.
	RET

; FILLW reads whole records into the window at DE while they fit, then writes
; the sentinels after them. Sets WEND, and EOFF if the file ran out.
FILLW:	LD	HL,WTOP-RECLEN	; A record fits if it can start by here.
	OR	A
	SBC	HL,DE
	JR	C,.end		; No more room: mark the end here.
	PUSH	DE		; The next record's place is the DMA address.
	LD	C,FBDMA		; DE is already the DMA address.
	CALL	BDOS
	LD	DE,(CURF)
	LD	C,FBREAD	; Sequential, from the frame's FCB.
	CALL	BDOS
	POP	DE
	OR	A		; Non-zero from the BDOS: no more records.
	JR	NZ,.eof
	LD	HL,(RECS)	; RECS counts records read from this file.
	INC	HL
	LD	(RECS),HL
	LD	HL,RECLEN
	ADD	HL,DE		; Advance past the record just read.
	EX	DE,HL
	JR	FILLW
.eof:	LD	A,1
	LD	(EOFF),A	; FILLW's callers learn this from EOFF.
.end:	EX	DE,HL		; The sentinels follow the data, even in the
	LD	(WEND),HL	; two bytes reserved past the window's top.
	LD	(HL),LF
	INC	HL
	LD	(HL),EOFCH	; The end-of-text byte, one past the line feed.
	RET

; REFILL slides the window, HL at a line's start in its last part: what
; remains moves to the start and more is read. Returns HL at the same line.
; Once the file has run out there is nothing to do. A line that passed the
; sentinel is too long.
REFILL:	LD	A,(EOFF)
	OR	A		; Reading can stop once the file has ended.
	RET	NZ
	EX	DE,HL
	LD	HL,(WEND)	; What remains is WEND less the line.
	OR	A
	SBC	HL,DE		; HL is the bytes to keep.
	JP	C,ERLINE	; Past WEND: the line ate the sentinel.
	LD	B,H
	LD	C,L
	EX	DE,HL
	LD	DE,WBUF		; Moved to the window's very start.
	LD	A,B
	OR	C		; Nothing to move if the line is at WEND.
	JR	Z,.none
	LDIR			; Slide what remains down.
.none:	CALL	FILLW		; DE is now just after it.
	LD	HL,WBUF		; Same line, new address.
	RET

; INCNAME reads a quoted file name into INCFCB, HL after the opening quote,
; and leaves HL after the closing one. A directory is dropped: the name after
; the last slash is the one used, on the current drive. Letters, digits and _
; only.
INCNAME:
	LD	D,H
	LD	E,L
.slash:	LD	A,(HL)		; Scan to the closing quote, DE following the
	CP	'"'		; character after each slash.
	JR	Z,.base		; Stop at the closing quote,
	CP	' '
	JR	C,.base		; or at the line's end.
	INC	HL
	CP	'/'		; A slash: the name restarts after it.
	JR	NZ,.slash
	LD	D,H
	LD	E,L
	JR	.slash
.base:	EX	DE,HL		; HL at the name, past any directory.
	LD	DE,INCFCB+1	; The name and type start blank.
	LD	B,11
	PUSH	DE
	LD	A,' '		; Eleven blanks into the FCB's name.
.clr:	LD	(DE),A
	INC	DE
	DJNZ	.clr
	POP	DE		; DE back at the name's first byte.
	LD	B,8		; Up to eight characters of name.
	CALL	.part
	CP	'.'		; A period introduces the type.
	JR	NZ,.close	; No period: the type stays blank.
	INC	HL		; HL moves to the name itself.
	LD	DE,INCFCB+9
	LD	B,3		; Up to three of type.
	CALL	.part
.close:	CP	'"'
	JP	NZ,ERINCL	; Anything else in the name is an error.
	INC	HL
	LD	A,(INCFCB+1)	; A name is needed.
	CP	' '		; Blank first character: no name.
	JP	Z,ERINCL
	RET
.part:	PUSH	DE		; returning A, the byte that stopped it.
	LD	D,HIGH(CLS)	; Class of this byte.
	LD	E,(HL)
	LD	A,(DE)
	POP	DE
	OR	A		; A non-name byte ends this part.
	JR	Z,.stop
	INC	B		; A ninth character is an error.
	DEC	B
	JP	Z,ERINCL
	LD	(DE),A		; Stored folded to upper case.
	INC	DE
	INC	HL
	DEC	B		; One less room.
	JR	.part
.stop:	LD	A,(HL)		; What stopped it is for the caller to see.
	RET

; NEWNAME records a file at HL's 11 bytes: state open, at the head of the file
; list. Returns HL at the record. Error messages and pending references use it.
NEWNAME:
	PUSH	HL
	LD	BC,NAMESZ	; File records stay for the whole build.
	CALL	ALLOC
	LD	DE,(NAMEL)
	LD	(HL),E		; Link at the head of the file list.
	INC	HL
	LD	(HL),D
	INC	HL
	LD	(HL),1		; State 1: this file is open.
	INC	HL
	LD	A,(NPARTS)	; Parts are numbered as they are met.
	LD	(HL),A
	INC	A		; The 256th file does not fit the part byte.
	JP	Z,ERINC2
	LD	(NPARTS),A
	INC	HL
	EX	DE,HL		; DE at the record's name.
	POP	HL
	LD	BC,11
	LDIR			; DE ends just past the name.
	LD	HL,0-NAMESZ	; Back from the name's end to the record.
	ADD	HL,DE
	LD	(NAMEL),HL	; NAMEL holds the new head.
	RET

; PUSHFILE starts the file named in INCFCB, HL at the next line of the current
; one. A file assembled already is skipped, one still open is a cycle.
; Otherwise the current file's place goes in its frame and the new file starts
; in the next. Returns HL at the next line to read, in whichever file that is.
PUSHFILE:
	LD	(SRCP),HL	; The line to go on from, if nothing happens.
	LD	HL,(NAMEL)	; Each file seen so far.
.walk:	LD	A,H
	OR	L		; End of the list: this file is new.
	JR	Z,.new
	PUSH	HL		; Compare this record's name with the new one.
	LD	DE,NNAME
	ADD	HL,DE		; HL at this record's name.
	LD	DE,INCFCB+1
	LD	B,11		; Eleven bytes of name and type.
.cmp:	LD	A,(DE)
	CP	(HL)
	JR	NZ,.diff	; Any difference: not this file.
	INC	HL
	INC	DE
	DJNZ	.cmp
	POP	HL		; The same file: look at its state.
	INC	HL
	INC	HL
	LD	A,(HL)		; State 1 is open, 2 finished.
	DEC	A
	JP	Z,ERCYC		; Still open: it is including itself.
	LD	HL,(SRCP)
	RET			; Finished: skipped, as each file goes once.
.diff:	POP	HL
	LD	A,(HL)		; The next record along the list.
	INC	HL
	LD	H,(HL)
	LD	L,A
	JR	.walk
.new:	LD	A,(DEPTH)	; The root and eight more, as Atom has it.
	CP	MAXDEEP-1	; MAXDEEP-1 includes under the root.
	JP	NC,ERINC2
	INC	A
	LD	(DEPTH),A	; One level deeper.
	LD	IX,(CURF)	; Fill in the parent's frame.
	LD	HL,(WEND)	; The bytes of the window after the next line
	LD	DE,(SRCP)	; lie in the file past the place to resume.
	OR	A
	SBC	HL,DE		; Bytes after the line.
	LD	DE,RECLEN-1	; Round them up to whole records.
	ADD	HL,DE
	ADD	HL,HL		; Bit 7 moves into H: H is the record count.
	LD	L,H
	LD	H,0		; H had the count; the rest is cleared.
	PUSH	HL
	EX	DE,HL		; Those records must be read again.
	LD	HL,(RECS)
	OR	A
	SBC	HL,DE		; Records read less those to read again.
	LD	(IX+FRECS),L	; The first record that holds the next line.
	LD	(IX+FRECS+1),H
	POP	DE		; DE is the count of records again.
	LD	A,E		; The offset is (records*128 - bytes), kept
	RRCA			; to seven bits by the end, so only the
	AND	$80		; low bytes matter, and the records' bit 0.
	LD	E,A
	LD	A,(SRCP)	; The low byte of the next line's address.
	LD	HL,WEND
	ADD	A,E
	SUB	(HL)		; Line plus records less the end.
	AND	RECLEN-1	; Seven bits: the place in the record.
	LD	(IX+FOFF),A
	LD	HL,(CURNAME)
	LD	(IX+FNAMEP),L	; The parent's record of its file name.
	LD	(IX+FNAMEP+1),H
	LD	HL,(LINENO)
	LD	(IX+FLINE),L	; The parent's line, to resume counting.
	LD	(IX+FLINE+1),H
	LD	A,(IFBASE)	; Conditions: this file's base goes with it,
	LD	(IX+FIFB),A
	LD	A,(IFLEVEL)	; and the new file starts from what is open.
	LD	(IFBASE),A
	LD	DE,FRAMESZ
	ADD	IX,DE		; IX is the new frame.
	LD	(CURF),IX
	PUSH	IX		; The new frame starts with its FCB.
	POP	DE		; DE is the new frame's FCB.
	LD	HL,FRAMES	; Includes are on the root file's drive.
	LDI			; One byte: the drive.
	LD	HL,INCFCB+1
	LD	BC,11		; The FCB's name and type.
	LDIR
	XOR	A		; Clear the rest of the FCB.
	LD	B,36-12		; What remains of a 36-byte FCB.
.clr:	LD	(DE),A
	INC	DE
	DJNZ	.clr
	LD	HL,INCFCB+1
	CALL	NEWNAME		; Remember this file for once-only checks.
	PUSH	HL		; It becomes current only once it has opened,
	CALL	OPENSRC		; so that an error names the line with %INCLUDE.
	EX	(SP),HL
	LD	(CURNAME),HL	; The current file, for messages and pending.
	LD	HL,0
	LD	(LINENO),HL	; A new file starts at line 0.
	POP	HL		; HL is the included file's first line.
	RET

; FILEEND ends a file. The root's end finishes the build. Otherwise the parent's
; frame comes back: its window is read again from the record holding its next
; line, and assembly goes on there.
FILEEND:
	CALL	DBGLEN		; The debug file records its length.
	LD	HL,(CURNAME)
	INC	HL		; HL at the record's state.
	INC	HL
	LD	(HL),2		; State 2: finished.
	LD	A,(DEPTH)
	OR	A		; The root has no parent frame.
	JP	Z,FINISH
	DEC	A
	LD	(DEPTH),A	; One include fewer.
	LD	IX,(CURF)
	LD	DE,0-FRAMESZ
	ADD	IX,DE		; Back to the parent's frame.
	LD	(CURF),IX	; The frame stays current for the next file.
	LD	L,(IX+FNAMEP)
	LD	H,(IX+FNAMEP+1)
	LD	(CURNAME),HL	; Messages go back to the parent.
	LD	L,(IX+FLINE)
	LD	H,(IX+FLINE+1)
	LD	(LINENO),HL	; Lines go on from the %INCLUDE line.
	LD	A,(IX+FIFB)
	LD	(IFBASE),A	; Conditions go back to the parent's base.
	LD	L,(IX+FRECS)
	LD	H,(IX+FRECS+1)
	LD	(RECS),HL	; RECS will count from the resume record.
	LD	(IX+33),L	; Random read of that record, to place the file.
	LD	(IX+34),H
	LD	(IX+35),0	; The third byte of the record number.
	LD	DE,WBUF		; Its data lands in the window and is read
	LD	C,FBDMA		; again below, as CP/M's sequential read
	CALL	BDOS		; starts with the record just read at random.
	LD	DE,(CURF)
	LD	C,FBRAND
	CALL	BDOS
	XOR	A		; Not the end of the file, as far as is known.
	LD	(EOFF),A
	LD	DE,WBUF
	CALL	FILLW		; Fill the window from the resume record.
	LD	IX,(CURF)
	LD	E,(IX+FOFF)	; The offset within the record found on entry.
	LD	D,0
	LD	HL,WBUF		; Add the offset to the window's start.
	ADD	HL,DE
	JP	NEWLINE		; HL is the parent's next line.
