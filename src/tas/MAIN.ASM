; Start-up: what TAS does between the CCP and the first source line.
	ORG	$0100

; START is entered by the CCP. It clears the fixed workspace, puts the stack
; under the BDOS and the heap under the stack, builds the class table, takes
; the source and output names from the command line, and starts the first file.
; Nothing is returned: control passes to NEWLINE and ends in the CCP.
START:	LD	HL,BSS0		; All workspace above the code starts at zero,
	LD	DE,BSS0+1	; LDIR ripples the zero up the block.
	LD	BC,BSSLEN-1	; so most variables need no setting here.
	LD	(HL),0
	LDIR			; HEAPLO is set after this, or it would go.
	LD	HL,(TPATOP)	; The BDOS entry is the top of usable memory.
	LD	SP,HL		; The stack sits right under the BDOS.
	LD	BC,0-STACKSZ	; The heap starts below the stack's reserve.
	ADD	HL,BC
	LD	(HEAPLO),HL	; Symbols and pending references start here.
	LD	BC,64		; Expressions may use the stack down to here,
	ADD	HL,BC		; 64 bytes clear of the heap for BDOS calls.
	LD	(STKLIM),HL	; GUARD compares the stack with this.
	LD	HL,CLSINIT	; Each range of bytes that can be in a name.
.cls:	LD	E,(HL)		; A first byte of 255 ends the list, so test
	INC	E		; it by incrementing, which leaves E restored
	JR	Z,.args
	DEC	E		; for the normal path.
	INC	HL		; B is the count byte.
	LD	B,(HL)		; B counts the range, C folds it to its class.
	INC	HL
	LD	C,(HL)		; C is the fold byte.
	INC	HL
	LD	D,HIGH(CLS)	; DE walks the table: E is the byte's own value.
.fill:	LD	A,E		; A byte's class is the byte plus the fold.
	ADD	A,C
	LD	(DE),A		; Stored at the byte's own place in the page.
	INC	E
	DJNZ	.fill
	JR	.cls		; The next range.
.args:	LD	HL,FCB1		; Drive, name and type of the source go into
	LD	DE,FRAMES	; the first include frame, which is its FCB.
	LD	BC,12
	LDIR			; Twelve bytes are copied.
	LD	A,(FRAMES+1)	; No name on the command line: say how to run.
	CP	' '
	JP	Z,ERUSE
	LD	HL,FRAMES+9	; A source with no type is taken as .ASM.
	LD	DE,TXTASM
	CALL	DEFTYPE		; Default if no type was given.
	LD	A,(FCB2+1)	; With a second name, that is the output;
	CP	' '
	LD	HL,FCB1		; otherwise the output is named for the source.
	JR	Z,.outn
	LD	HL,FCB2		; HL is the second name's FCB.
.outn:	LD	DE,OUTFCB
	LD	BC,9
	LDIR			; Drive and eight bytes of name.
	LD	DE,OUTFCB+9	; Its type comes from the second name, if any,
	LD	A,(FCB2+1)
	CP	' '
	JR	NZ,.typ		; A second name has its own type.
	LD	A,' '		; and a blank type is filled in below.
	LD	(DE),A
	JR	.dflt
.typ:	LD	HL,FCB2+9	; The second name's type.
	LD	BC,3
	LDIR
.dflt:	LD	HL,OUTFCB+9	; An output with no type is a .COM.
	LD	DE,TXTCOM
	CALL	DEFTYPE		; Blank becomes COM.
	LD	HL,OUTFCB+9	; A debug file's type would overwrite the output.
	LD	DE,TXTDBG
	CALL	TYPEQ
	JP	Z,ERUSE
	LD	HL,OUTFCB+9	; The type DRV alone selects a driver build.
	LD	DE,TXTDRV
	CALL	TYPEQ		; B is 0 only if all three bytes matched.
	LD	A,B		; Only a B of 0 borrows, making DRVMODE FFh.
	SUB	1
	SBC	A,A		; A driver: FFh. Anything else: 0.
	LD	(DRVMODE),A
	LD	HL,FRAMES+1	; Record the root file for error messages.
	CALL	NEWNAME		; HL is the file's record.
	LD	(CURNAME),HL
	LD	HL,IMAGE	; The image starts straight after the workspace
	LD	(PTR),HL
	LD	(IMGBASE),HL	; and the first byte will be at address 0100h,
	LD	HL,IMGD100	; as a CP/M program's is, until an ORG says.
	LD	(DELTA),HL
	LD	HL,FRAMES	; Frame 0 is the root file; read its window.
	LD	(CURF),HL
	CALL	OPENSRC
	CALL	DBGOPEN		; The debug file starts alongside.
	JR	NEWLINE		; And so to the statement loop.

; DEFTYPE gives a three-byte type field a default if it is blank.
; Takes HL at the field and DE at the default. Leaves a given type alone.
; Changes A, BC, DE and HL.
DEFTYPE:
	LD	A,(HL)		; A given type starts with a non-blank.
	CP	' '
	RET	NZ
	EX	DE,HL		; HL at the default, DE at the field.
	LD	BC,3
	LDIR			; Three bytes of type copied.
	RET
; TYPEQ compares the three-byte type at HL with the one at DE. Returns Z if they
; are the same, then with B of 0. Changes A, B, DE and HL.
TYPEQ:	LD	B,3		; Three bytes of type to compare.
.next:	LD	A,(DE)
	CP	(HL)
	RET	NZ		; The first difference settles it.
	INC	HL
	INC	DE
	DJNZ	.next		; The flags still hold the last compare's Z.
	RET

TXTASM:	DB	"ASM"
TXTCOM:	DB	"COM"
TXTDRV:	DB	"DRV"
CLSINIT:
	DB	'0',10,0	; Name characters: first byte, count, fold.
	DB	'A',26,0
	DB	'a',26,0-32	; Lower case folds to upper, so names are
	DB	'_',1,0		; compared without regard to case.
	DB	255
