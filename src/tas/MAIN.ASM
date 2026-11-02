; Start-up: what TAS does between the CCP and the first source line.
	ORG	$0100

; START is entered by the CCP. It clears the fixed workspace, puts the stack
; under the BDOS and the heap under the stack, builds the class table, takes
; the source and output names from the command line, and starts the first file.
; Nothing is returned: control passes to NEWLINE and ends in the CCP.
START:	LD	HL,BSS0		; The fixed workspace starts at zero.
	LD	DE,BSS0+1	; LDIR ripples the zero up the block.
	LD	BC,BSSLEN-1	; So most variables need no setting here.
	LD	(HL),0
	LDIR			; HEAPLO is set after this, or it would go.
	LD	HL,(TPATOP)	; The BDOS entry is the top of usable memory.
	LD	SP,HL		; The stack sits right under the BDOS.
	LD	BC,0-STACKSZ	; The heap starts below the stack's reserve.
	ADD	HL,BC
	LD	(HEAPLO),HL	; Symbols and pending references start here.
	LD	BC,64		; Expressions may use the stack down to here.
	ADD	HL,BC		; That is 64 bytes clear, for BDOS calls.
	LD	(STKLIM),HL	; GUARD compares the stack with this.
	LD	HL,CLSINIT	; Each range of bytes that can be in a name.
.cls:	LD	E,(HL)		; The range's first byte.
	INC	E		; A first byte of 255 ends the list.
	JR	Z,.args
	DEC	E		; E is that first byte again.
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
.args:	LD	HL,FCB1		; The source's drive, name and type.
	LD	DE,FRAMES	; Frame 0 is the root's FCB.
	LD	BC,12
	LDIR			; Twelve bytes are copied.
	LD	A,(FRAMES+1)	; No name on the command line: say how to run.
	CP	' '
	JP	Z,ERUSE
	LD	HL,FRAMES+9	; A source with no type is taken as .ASM.
	LD	DE,TXTASM
	CALL	DEFTYPE		; Default if no type was given.
	LD	HL,FRAMES+9	; A DBG source would be overwritten.
	CALL	NOTYPE
	LD	A,(FCB2+1)	; Is there a second name on the line?
	CP	' '
	LD	HL,FCB1		; Without one the output has the source's name.
	JR	Z,.outn
	LD	HL,FCB2		; With one the output takes that name.
.outn:	LD	DE,OUTFCB
	LD	BC,9
	LDIR			; Drive and eight bytes of name.
	LD	DE,OUTFCB+9	; The output's type comes next.
	LD	A,(FCB2+1)
	CP	' '
	JR	NZ,.typ		; A second name has its own type.
	LD	(DE),A		; No second name: blank, for DEFTYPE below.
	JR	.dflt
.typ:	LD	HL,FCB2+9	; The second name's type.
	LD	BC,3
	LDIR
.dflt:	LD	HL,OUTFCB+9	; An output with no type is a .COM.
	LD	DE,TXTCOM
	CALL	DEFTYPE		; Blank becomes COM.
	LD	HL,OUTFCB+9	; DBG or a work type would lose the output.
	CALL	NOTYPE
	LD	HL,OUTFCB+9	; The type SVC alone selects a driver build.
	LD	DE,TXTDRV
	CALL	TYPEQ		; B is 0 only if all three bytes matched.
	LD	A,B		; Only a B of 0 borrows, making DRVMODE FFh.
	SUB	1
	SBC	A,A		; A driver: FFh. Anything else: 0.
	LD	(DRVMODE),A
	LD	HL,FRAMES+1	; Record the root file for error messages.
	CALL	NEWNAME		; HL is the file's record.
	LD	(CURNAME),HL
	LD	HL,IMAGE	; The image starts after the workspace.
	LD	(PTR),HL
	LD	(IMGBASE),HL	; The window starts there too.
	LD	HL,IMGD100	; The first byte is at 0100h until an ORG.
	LD	(DELTA),HL
	LD	HL,FRAMES	; Frame 0 is the root file; read its window.
	LD	(CURF),HL
	CALL	OPENSRC
	CALL	DBGOPEN		; The debug file starts alongside.
	JR	NEWLINE		; And so to the statement loop.

; NOTYPE refuses the type at HL if it is DBG or starts with $, the types of the
; debug file and of the work files, which would take the file's place.
NOTYPE:	LD	A,(HL)
	CP	'$'		; $$$ and $$D are both work files.
	JR	Z,.bad
	LD	DE,TXTDBG
	CALL	TYPEQ		; NZ: not the debug file's type.
	RET	NZ
.bad:	JP	ERUSE		; Refused, with the usage line.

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
TXTDRV:	DB	"SVC"
CLSINIT:
	DB	'0',10,0	; Name characters: first byte, count, fold.
	DB	'A',26,0
	DB	'a',26,0-32	; Lower case folds to upper.
	DB	'_',1,0		; Names compare without regard to case.
	DB	255
