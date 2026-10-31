; The sliding image window. While the arena has room nothing here runs. When
; the heap meets the image, every whole record below a kept tail goes to the
; work file, the tail moves down, and addresses move with DELTA. A field below
; the window is patched in the file, through the free memory above the cursor:
; at a label the line's room check has left a page there. Records go by random
; write, since a far patch moves the file's position. A driver keeps the
; arena-full error.
WINTAIL	EQU	4096		; Kept below the cursor at a slide.

; FULLNL is ROOMCHK's way out when the arena is full, HL at the line.
FULLNL:	CALL	SLIDE		; Then the room check runs again, and fails
	JP	ROOMCHK		; if the slide gained too little.

; SLIDE sends the image's old records to the file. It refuses if the tail is all
; there is, which means symbols and pending entries fill the arena. Keeps HL.
SLIDE:	PUSH	HL
	LD	A,(DRVMODE)	; Nothing here applies to a driver.
	OR	A
	JP	NZ,ERFULL
	LD	HL,(PTR)	; The window's bytes less the tail may go.
	LD	DE,(IMGBASE)	; PTR less IMGBASE is the window's length.
	OR	A
	SBC	HL,DE
	LD	DE,0-WINTAIL
	ADD	HL,DE		; Carry set means bytes above the tail.
	JP	NC,ERFULL	; No carry: the image is under the tail.
	LD	A,L		; Whole records only.
	AND	$80
	LD	L,A
	OR	H
	JP	Z,ERFULL	; Less than a record: nothing can go.
	PUSH	HL
	LD	A,(OUTMK)	; OUTMK holds a jump once the file is made.
	CP	$C3		; The jump's opcode is the mark.
	CALL	NZ,WOPEN
	POP	BC		; BC is the bytes to send.
	PUSH	BC		; And kept for the rest of the slide.
	LD	DE,(IMGBASE)	; They join the image's sum as they leave.
	PUSH	BC
	CALL	SUMIMG
	POP	BC
	LD	DE,(IMGBASE)	; Write from the window's start.
.rec:	CALL	WREC		; WREC keeps BC and DE.
	LD	HL,RECLEN
	ADD	HL,DE		; DE moves up a record.
	EX	DE,HL
	LD	HL,0-RECLEN
	ADD	HL,BC		; BC comes down a record.
	LD	B,H
	LD	C,L
	LD	A,B
	OR	C		; Done when no bytes remain.
	JR	NZ,.rec
	EX	DE,HL		; The tail starts after what was written.
	PUSH	HL		; HL is where the tail starts.
	LD	HL,(PTR)
	POP	DE
	OR	A		; Bytes from there to the cursor.
	SBC	HL,DE
	LD	B,H
	LD	C,L		; BC is the tail's length.
	INC	BC		; A slide from a pending entry finds a field's
	INC	BC		; two zeros at the cursor: they move as well.
	EX	DE,HL		; HL is the tail's start again.
	LD	DE,(IMGBASE)	; To the window's first byte.
	LDIR			; Move the tail to the window's start.
	DEC	DE		; DE stopped past the field's two bytes.
	DEC	DE
	LD	(PTR),DE	; That is the new cursor.
	POP	DE		; The bytes that left.
	LD	HL,(IMGBASE)	; The window's old address, plus the bytes that
	LD	BC,(DELTA)	; left, must stay below 10000h.
	OR	A
	SBC	HL,BC
	ADD	HL,DE		; Carry: the window would pass 10000h.
	JP	C,ERFULL
	LD	HL,(DELTA)	; Memory less address falls by the bytes moved.
	OR	A
	SBC	HL,DE		; DE is still the bytes that left.
	LD	(DELTA),HL
	CALL	WWRAP		; The cursor must not have passed FFFFh.
	POP	HL
	RET
FULLAL	EQU	SLIDE		; Full in the heap: HL is the block, and SLIDE

; WWRAP refuses a cursor that has passed FFFFh, which then lies below the
; window.
WWRAP:	CALL	HERE		; keeps it.
	LD	HL,(IMGBASE)	; The window's first address.
	LD	BC,(DELTA)
	OR	A
	SBC	HL,BC		; HL is that address.
	EX	DE,HL		; SBC's carry is clear after the one above,
	SBC	HL,DE		; which cannot borrow unless already wrapped.
	RET	NC		; No carry: cursor at or above the window.
	JP	ERFULL

; WOPEN makes the work file on the first slide, with OUTPUT's own code: a RET
; put at OUTREC makes OUTMK a subroutine. Then OUTMK is overwritten with a
; jump to OUTTAIL, so OUTPUT's checks at the end lead to the window's last
; writes.
WOPEN:	LD	HL,(IMGBASE)	; The file's first byte has this address.
	LD	DE,(DELTA)
	OR	A
	SBC	HL,DE
	LD	(WBASE),HL	; WBASE is that address for the build.
	LD	HL,OUTREC
	LD	(HL),$C9	; C9h is RET.
	CALL	OUTMK		; Runs to the RET just planted.
	LD	A,$C3		; C3h is JP.
	LD	(OUTMK),A
	LD	HL,OUTTAIL
	LD	(OUTMK+1),HL	; OUTPUT never makes the file again.
	RET

; WBDOS calls the BDOS keeping IX and IY, which the parser has in use.
WBDOS:	PUSH	IX
	PUSH	IY
	CALL	BDOS		; Registers go through the BDOS.
	POP	IY
	POP	IX
	RET			; A has the BDOS's answer.

; WRW reads or writes one record by number, for BDOS function C, HL the record
; and DE the memory. Refuses a build that fails. Keeps DE.
WRW:	PUSH	DE
	PUSH	BC		; C is needed after the DMA call.
	LD	(TMPFCB+33),HL	; The record number for a random read or write.
	LD	C,FBDMA
	CALL	WBDOS
	POP	BC		; Function C.
	LD	DE,TMPFCB
	CALL	WBDOS		; Function C on the work file.
	POP	DE
	OR	A		; A BDOS status of zero means it worked.
	RET	Z
	JP	ERDISK

; WREC writes the record at DE as the file's next. Keeps BC and DE.
WREC:	PUSH	BC
	LD	HL,(WRECN)	; The next record number.
	LD	C,FBRANW	; Written at its place, not after the last.
	CALL	WRW
	LD	HL,(WRECN)
	INC	HL		; One more record has gone.
	LD	(WRECN),HL
	POP	BC
	RET

; PENDH turns a field's memory place into an address, which a slide cannot
; change, and queues the reference. Keeps HL and A.
PENDH:	PUSH	HL
	EX	DE,HL		; HL is the field.
	LD	DE,(DELTA)
	OR	A
	SBC	HL,DE		; Memory less DELTA is its address.
	EX	DE,HL		; DE is the address.
	POP	HL
	JP	PENDV		; PENDV takes the address as it would a field.

; PATCHH patches a field with an address at IX+PADDR, in the window or in the
; file.
PATCHH:	LD	L,(IX+PADDR)
	LD	H,(IX+PADDR+1)	; HL is the field's address.
	LD	DE,(WRECN)	; Records written, or none at all, the usual
	LD	A,D		; case: then the field must be in memory.
	OR	E
	JR	Z,.near		; Nothing has gone: the field is in memory.
	PUSH	HL		; Kept to rejoin the near path.
	LD	BC,(WBASE)	; The offset in the file gives the record,
	OR	A
	SBC	HL,BC		; HL is the offset from the file's start.
	LD	A,L		; and its low seven bits the place inside.
	AND	RECLEN-1
	LD	(WFAROFF),A	; WFAR needs this if the field is far.
	ADD	HL,HL		; Bit 15 and up, into a record number.
	LD	A,0
	RLA
	LD	L,H		; Bits 7 to 15 of the offset.
	LD	H,A
	LD	(WFARREC),HL	; WFAR needs this if the field is far.
	OR	A		; A record already written means the file.
	SBC	HL,DE		; Carry: below the records written.
	POP	HL
	JR	C,WFAR		; Carry: the field is in the file.
.near:	LD	DE,(DELTA)	; In memory after all.
	ADD	HL,DE		; Memory is address plus DELTA.
	LD	(IX+PADDR),L	; PATCH reads the field's place here.
	LD	(IX+PADDR+1),H
	JP	PATCH

; WFAR patches a field in the file. A relative field this far away is out of
; range. The field's record comes in above the cursor, where PATCH can change
; it as usual.
WFAR:	LD	A,(IX+PKIND)	; PATCH could not check this one properly.
	CP	FK_REL		; Past the tail, so out of JR's reach too.
	JR	NZ,.read
	CALL	ATPLACE		; Point at the reference.
	JP	ERFAR
.read:	CALL	WRECRD		; The field's record, above the cursor.
	LD	A,(WFAROFF)	; The field's place in the record just read.
	LD	L,A
	LD	H,0
	ADD	HL,DE		; DE is that memory.
	LD	(IX+PADDR),L
	LD	(IX+PADDR+1),H
	CALL	PATCH		; Now the field holds its value.
	LD	A,(WFAROFF)	; The sum had zeros here: add the new bytes.
	LD	L,A		; HL is that byte in the record's buffer.
	LD	H,0
	LD	DE,(PTR)
	ADD	HL,DE
	CALL	SUMAT
	LD	A,(IX+PKIND)	; A word has a second byte,
	CP	FK_WORD
	JR	NZ,.back
	LD	A,(WFAROFF)	; if that byte is in this record.
	CP	RECLEN-1
	JR	Z,.back
	INC	HL
	CALL	SUMAT
.back:
	LD	HL,(WFARREC)	; Write the record back.
	LD	DE,(PTR)	; Written back from the same memory.
	LD	C,FBRANW
	CALL	WRW
	LD	A,(WFAROFF)	; A word in the record's last byte has its
	INC	A		; high byte in the next record.
	CP	RECLEN
	RET	NZ		; Not the last byte: done.
	LD	A,(IX+PKIND)	; Only a word reaches into the next byte.
	CP	FK_WORD
	RET	NZ		; One byte fields are done.

; WCROSS finishes a word across two records, with its high byte just past the
; record in memory. The next record is in the file, or is the window's first.
WCROSS:	LD	HL,(PTR)
	LD	DE,RECLEN
	ADD	HL,DE		; Just past the record that was read.
	LD	A,(HL)		; The word's high byte landed here.
	PUSH	AF		; It is kept over the next read.
	LD	HL,(WFARREC)
	INC	HL
	LD	(WFARREC),HL	; The next record's number.
	LD	DE,(WRECN)	; The next record: written yet?
	OR	A
	SBC	HL,DE		; Carry: it is in the file.
	JR	C,WCFILE

; WCBASE: the high byte is the window's first, still in memory.
WCBASE:	POP	AF
	LD	HL,(IMGBASE)	; The window starts with that record.
	LD	(HL),A		; The high byte is the record's first byte.
	RET

; WCFILE: the high byte goes into the next record, in the file.
WCFILE:	CALL	WRECRD
	POP	AF		; The high byte again.
	LD	(DE),A		; The record's first byte.
	EX	DE,HL		; It joins the sum too.
	CALL	SUMAT
	EX	DE,HL
	LD	HL,(WFARREC)	; Then write it back.
	LD	C,FBRANW
	JP	WRW

; WRECRD reads record WFARREC to the cursor. Returns DE at it.
WRECRD:	LD	HL,(WFARREC)
	LD	DE,(PTR)	; Reads into the free memory above the cursor.
	LD	C,FBRAND	; Function 33: read by number.
	JP	WRW

; FULLFIL continues a DS or gap of BC bytes that would pass the room left: fill
; what fits, slide, and go on. Ends the statement.
FULLFIL:
.loop:	LD	HL,(HEAPLO)	; The room is what lies under the heap's two
	DEC	H		; pages' margin.
	DEC	H
	LD	DE,(PTR)	; Less the cursor.
	OR	A
	SBC	HL,DE
	JR	C,.slide	; No room at all: slide first.
	JR	Z,.slide	; Exactly none: the same.
	PUSH	HL		; Do all BC bytes fit?
	OR	A
	SBC	HL,BC
	POP	HL		; HL is still the room.
	JR	C,.fill		; Less room than bytes: fill the room.
	LD	H,B		; All of them: the count is BC.
	LD	L,C
.fill:	PUSH	BC		; Both counts are kept over the fill.
	PUSH	HL
	LD	B,H		; BC is this part's count.
	LD	C,L
	LD	HL,(PTR)
	LD	A,(FILLB)	; The fill byte, from FILL.
	LD	(HL),A		; First byte, then LDIR copies it along.
	LD	D,H
	LD	E,L
	INC	DE		; DE one past HL for LDIR's ripple.
	DEC	BC		; The first byte is done already.
	LD	A,B
	OR	C
	JR	Z,.one
	LDIR			; Copies the first byte along.
.one:	LD	(PTR),DE	; The cursor moves past this part.
	POP	DE		; This part.
	POP	HL		; All of the count.
	OR	A		; Bytes left to do.
	SBC	HL,DE		; HL is what remains.
	LD	B,H
	LD	C,L
	LD	A,B
	OR	C		; Zero: the whole count is done.
	JR	Z,.done
.slide:	PUSH	BC
	CALL	SLIDE		; Slide to make room for the rest.
	POP	BC
	JR	.loop
.done:	LD	HL,(SRCP)	; FILL kept the source here.
	JP	STMTEND

; OUTHOOK runs at the end of the source. With records written, the address check
; in OUTPUT needs a DELTA that goes with the window's start at the file's start.
OUTHOOK:
	LD	HL,(WRECN)	; Records written?
	LD	A,H
	OR	L
	JP	Z,OUTPUT	; None: the whole image is in memory.
	CALL	WWRAP		; Check the final cursor as well.
	LD	HL,(IMGBASE)
	LD	DE,(WBASE)
	OR	A		; DE is the file's first address.
	SBC	HL,DE		; Now IMGBASE less DELTA is that address.
	LD	(DELTA),HL
	JP	OUTPUT

; OUTTAIL writes the last records and goes on to the close. Zeros fill the last.
OUTTAIL:
	LD	A,(IMGBASE)	; Whole records from the window's start?
	LD	B,A		; Low bytes are enough for a place in a record.
	LD	A,(PTR)
	SUB	B		; Seven bits show how far into a record.
	AND	RECLEN-1
	JR	Z,.go
	LD	HL,(PTR)	; A zero pads the last record.
	LD	(HL),0
	INC	HL
	LD	(PTR),HL	; The cursor moves past it.
	JR	OUTTAIL		; On until whole.
.go:	LD	DE,(IMGBASE)	; Records from the window's start.
.rec:	LD	HL,(PTR)
	OR	A
	SBC	HL,DE
	JP	Z,OUTCLOSE	; All gone: go and close the file.
	CALL	WREC		; WREC keeps DE.
	LD	HL,RECLEN
	ADD	HL,DE		; On to the next 128 bytes.
	EX	DE,HL
	JR	.rec

; ERREXIT ends a failed build: no work file stays behind.
ERREXIT:
	LD	DE,TMPFCB	; Each work file, if it got a name.
	CALL	.del
	LD	DE,DBGFCB
	CALL	.del
	JP	0		; The build has failed: back to the CCP.
.del:	INC	DE		; Offset 1 is the name's first byte.
	LD	A,(DE)
	DEC	DE
	OR	A		; Zero: this file was never begun.
	RET	Z
	LD	C,FBDEL
	JP	BDOS
