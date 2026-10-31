; A .DRV. Each byte to relocate is listed as it is settled, whenever that is,
; and at the end the list becomes a bitmap, so that order and duplicates
; cannot matter. A marked byte has 1 taken off, which makes the image for page
; 0, and the gaps between marked bytes are written after the image.

; MARKF applies the relocation rules to one field. Takes A the field's kind, B
; its value's kind, DE the field in memory. Outside a driver it does nothing.
; In one it lists a byte to relocate, or refuses the value.
MARKF:	LD	C,A		; C holds the field kind.
	LD	A,(DRVMODE)
	OR	A
	RET	Z
	LD	A,C		; The field kind again.
	LD	HL,MARKT-1	; MARKT is indexed from field kind 1.
	ADD	A,L		; Add it to the table's address.
	LD	L,A
	JR	NC,.nc
	INC	H
.nc:	LD	A,(HL)		; Two bits for each kind of value.
	INC	B		; Shift them down by the value's kind.
.shift:	DEC	B
	JR	Z,.got		; B counted down: the rule is in the low bits.
	RRCA
	RRCA
	JR	.shift
.got:	AND	3		; 0: no mark; 1: this byte; 2: the next; 3: an
	RET	Z		; error: no page offset can correct it.
	DEC	A		; Rule 1 marks the field itself.
	JR	Z,.mark
	DEC	A		; Rule 2 marks the byte after it.
	JP	NZ,ERREL	; Rule 3 refuses the value.
	INC	DE		; The field's high byte is the marked one.
.mark:	LD	BC,4		; A node: the next node and the byte's address.
	CALL	ALLOC		; The heap holds the nodes.
	LD	BC,(MARKS)	; The node links to the old head.
	LD	(HL),C
	INC	HL
	LD	(HL),B
	INC	HL		; Then the address of the marked byte.
	LD	(HL),E
	INC	HL
	LD	(HL),D
	DEC	HL		; HL back at the node's start.
	DEC	HL
	DEC	HL
	LD	(MARKS),HL	; The list's head moves to this node.
	RET
MARKT:	DB	$DC		; Per field: kind 0 in the low two bits.
	DB	$D8		; A word: its high byte for a label.
	DB	$F3		; Relative: the target must be a label.
	DB	$FC		; A displacement must be absolute.
	DB	$D0		; DB's low byte stands; a high byte is marked.
	DB	$F0		; LOW of a label stands; of a high byte, no.
	DB	$F4		; HIGH of a label is marked.

; LOOKSYM finds the name at HL, for the driver's labels. Returns DE its value
; less 0100h, an offset from the header. Carry if it is not defined.
LOOKSYM:
	XOR	A
	LD	(PRIVF),A	; Not a private name.
	CALL	GETNAME		; The name at HL, as for a statement.
	CALL	LOOKUP		; LOOKUP makes it if absent, then undefined.
	BIT	7,A		; Bit 7 of the flags: defined.
	SCF
	RET	Z
	INC	HL		; HL moves to the value.
	INC	HL
	LD	E,(HL)
	INC	HL
	LD	D,(HL)
	DEC	D		; Less 0100h: only the high byte changes.
	OR	A		; No carry: defined.
	RET

; DRVFIN turns the image into a driver. Fills in the header from INIT, REMOVE
; and DEPS, builds the bitmap under the heap, takes 1 from each marked byte, and
; leaves the gap list after the file, with PTR at its end.
DRVFIN:	LD	HL,(DELTA)	; A driver is assembled at 0100h.
	LD	DE,IMGD100
	OR	A
	SBC	HL,DE		; DELTA must be its value for 0100h.
	JP	NZ,ERBASE
	LD	HL,(PTR)
	LD	DE,IMAGE	; IMAGE: nothing has slid in a driver.
	OR	A
	SBC	HL,DE
	LD	(DRVN),HL	; Everything so far is the image, until DEPS.
	LD	DE,DHLEN	; It must at least hold a header.
	OR	A
	SBC	HL,DE
	JP	C,ERREL		; Too short to be a driver.
	LD	HL,TXTREM
	CALL	LOOKSYM		; Offset, in DE.
	JP	C,ERNEED	; Both labels are required.
	LD	(IMAGE+4),DE	; Offset 4: REMOVE from the header's start.
	LD	HL,TXTINIT
	CALL	LOOKSYM
	JP	C,ERNEED
	LD	(IMAGE+15),DE	; Offset 15: INIT likewise.
	LD	HL,TXTDEPS
	CALL	LOOKSYM
	JR	C,.nodep	; No DEPS label: no dependencies.
	LD	HL,(DRVN)
	OR	A		; Bytes after DEPS are the dependencies.
	SBC	HL,DE
	JP	C,ERREL		; DEPS must lie inside what was assembled.
	LD	(DRVN),DE	; The image ends at DEPS.
	LD	C,0		; What follows must be whole 9-byte entries.
	LD	DE,0-DEPLEN	; Negative nine, to step by adding.
.dep:	LD	A,H		; HL counts what remains, to zero exactly.
	OR	L
	JR	Z,.deps
	ADD	HL,DE		; Carry: a whole entry was there.
	JP	NC,ERREL	; No carry: less than an entry remained.
	INC	C		; C counts the entries.
	JR	.dep
.deps:	LD	A,C
	LD	(IMAGE+2),A	; Offset 2: the count of them.
.nodep:	LD	HL,(DRVN)	; The image's length, with DEPS removed.
	LD	(IMAGE+6),HL	; Offset 6: header and image.
	LD	DE,8		; A byte of bitmap for each eight of image.
	ADD	HL,DE		; HL+8 over 8 is a safe size.
	SRL	H
	RR	L
	SRL	H
	RR	L
	SRL	H		; Three shifts divide by eight.
	RR	L
	PUSH	HL		; The size, kept for clearing below.
	LD	B,H
	LD	C,L		; BC bytes more from the heap.
	CALL	ALLOC		; The bitmap sits under the heap, and the
	LD	(BITMAP),HL	; gaps grow up after the file towards it.
	POP	BC		; BC is the size.
	LD	D,H
	LD	E,L
	INC	DE		; DE one ahead of HL for a ripple clear.
	LD	(HL),0		; The first byte seeds the clear.
	DEC	BC
	LD	A,B
	OR	C		; One byte long: nothing to ripple.
	JR	Z,.walk
	LDIR			; Zero through the map.
.walk:	LD	HL,(MARKS)	; The newest mark first; order is no matter.
.mark:	LD	A,H		; For each listed byte, set its bit.
	OR	L		; A zero link ends the list.
	JR	Z,.gaps
	LD	E,(HL)
	INC	HL
	LD	D,(HL)		; The next node, kept on the stack.
	INC	HL
	PUSH	DE		; The list's next node.
	LD	E,(HL)
	INC	HL		; The byte's memory address.
	LD	D,(HL)
	LD	HL,IMGNEG	; The byte's offset in the image.
	ADD	HL,DE		; HL is the offset.
	PUSH	HL
	LD	DE,DHLEN	; None may fall in the header.
	OR	A
	SBC	HL,DE
	JP	C,ERREL		; Header bytes are never relocated.
	POP	HL
	PUSH	HL
	LD	DE,(DRVN)	; Nor past the image, in the dependencies.
	OR	A
	SBC	HL,DE
	JP	NC,ERREL	; Dependencies are never relocated.
	POP	HL
	LD	A,L		; The bit's number within its byte.
	AND	7
	LD	B,A
	SRL	H		; Eight offsets a bitmap byte: shift by three.
	RR	L
	SRL	H
	RR	L
	SRL	H		; Three shifts: eight offsets a bitmap byte.
	RR	L
	LD	DE,(BITMAP)	; The bitmap's byte.
	ADD	HL,DE
	INC	B
	LD	A,$80		; Rotate to that bit: LSB of the byte is bit 0.
.bit:	RLCA			; One rotation per bit number, plus one.
	DJNZ	.bit
	OR	(HL)		; A duplicate just sets the same bit.
	LD	(HL),A
	POP	HL		; Back to the next node.
	JR	.mark
.gaps:	LD	HL,(PTR)	; The gaps go straight after the file,
	LD	(OUTP),HL	; OUTP walks the gap list as it is built.
	LD	HL,DHLEN-1	; the first measured from the byte before the
	LD	(DRVLAST),HL	; Gaps count from offset 24.
	LD	HL,DHLEN	; Scan from the image's first byte.
.scan:	LD	DE,(DRVN)	; Scan each byte of the image for its bit.
	PUSH	HL
	OR	A
	SBC	HL,DE
	POP	HL
	JR	NC,.fin		; Past the end: all scanned.
	PUSH	HL
	LD	A,L		; As for setting: the bit's number,
	AND	7
	LD	B,A		; B is the bit's place in its byte.
	SRL	H		; Three shifts again, to the bitmap byte.
	RR	L
	SRL	H
	RR	L
	SRL	H
	RR	L		; HL is now the bitmap's byte offset.
	LD	DE,(BITMAP)	; and the bitmap's byte.
	ADD	HL,DE
	INC	B
	LD	A,(HL)
.tst:	RRCA			; The last RRCA leaves the bit in carry.
	DJNZ	.tst
	POP	HL		; HL back at the offset.
	JR	NC,.nextb	; No carry: not marked, next byte.
	PUSH	HL
	LD	DE,IMAGE	; A marked byte: 1 less, for page 0.
	ADD	HL,DE
	DEC	(HL)
	POP	HL		; The byte stays relocatable in the file.
	LD	DE,(DRVLAST)	; The gap from the last marked byte.
	LD	(DRVLAST),HL	; This byte is the new last.
	PUSH	HL
	OR	A		; HL is the gap since the last mark.
	SBC	HL,DE
	LD	DE,(OUTP)
.big:	LD	A,H		; exactly 255 is 255 then 0.
	OR	A
	JR	NZ,.bump	; Above 255 by the high byte.
	LD	A,L
	CP	255
	JR	C,.small	; Below 255: the plain case.
.bump:	LD	A,255
	LD	(DE),A
	INC	DE
	LD	BC,0-255
	ADD	HL,BC		; 255 is subtracted and the loop tries again.
	JR	.big
.small:	LD	(DE),A
	INC	DE		; A gap below 255 ends the entry.
	LD	(OUTP),DE	; The list pointer moves.
	LD	HL,(BITMAP)	; The gaps must not meet the bitmap.
	DEC	H
	OR	A
	SBC	HL,DE
	JP	C,ERFULL
	POP	HL		; The offset again.
.nextb:	INC	HL		; On to the next image byte.
	JR	.scan
.fin:	LD	HL,(OUTP)
	LD	DE,(PTR)	; The list began at the file's end.
	OR	A
	SBC	HL,DE
	LD	(IMAGE+10),HL	; Offset 10: the gaps' length.
	LD	HL,(OUTP)
	LD	(PTR),HL	; The file now ends after the gaps.
	RET
TXTREM:	DB	"REMOVE",0
TXTINIT:
	DB	"INIT",0
TXTDEPS:
	DB	"DEPS",0
