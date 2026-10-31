; The output is written once, at the end, to a work file, which is renamed over
; the name asked for only when all is well. A failed build leaves earlier files.

; OUTPUT writes the image IMGBASE up to PTR, once all source has been
; assembled. A driver has its last step first. A .COM must start at 0100h, as
; Atom requires, and no image may pass the top of memory. Ends in the CCP.
OUTPUT:	LD	A,(DRVMODE)
	OR	A
	CALL	NZ,DRVFIN	; DRVFIN changes the image and PTR.
	CALL	DBGGLOB		; The debug file ends now.
	LD	HL,OUTFCB+9	; Only type COM has the 0100h rule.
	LD	DE,TXTCOM
	LD	B,3		; Three bytes of type to compare.
.typ:	LD	A,(DE)
	CP	(HL)
	JR	NZ,.span	; Any difference: not a COM.
	INC	HL
	INC	DE
	DJNZ	.typ
	LD	HL,(IMGBASE)	; The address of the image's first byte.
	LD	DE,(DELTA)
	OR	A
	SBC	HL,DE		; Memory less DELTA is the address.
	LD	DE,$0100
	OR	A
	SBC	HL,DE		; The address must be exactly 0100h.
	JP	NZ,ERBASE
.span:	LD	HL,(PTR)	; The image's bytes, plus its first address.
	LD	DE,(IMGBASE)	; PTR less IMGBASE is the length.
	OR	A
	SBC	HL,DE
	EX	DE,HL		; DE has the length, HL IMGBASE.
	LD	BC,(DELTA)
	OR	A
	SBC	HL,BC		; HL is the first address.
	ADD	HL,DE		; Carry means past 10000h.
	JR	NC,.fits	; Exactly at 10000h is still in range.
	LD	A,H
	OR	L
	JP	NZ,ERFULL	; Anything beyond 10000h is refused.
.fits:

; OUTMK makes the work file NAME.$$$, removing any left from an earlier build.
; The window calls this part on its own, with a return in place of OUTREC.
OUTMK:	LD	HL,OUTFCB	; The output's drive and name, with type $$$.
	LD	DE,TMPFCB	; The work file's FCB.
	LD	BC,9		; Drive and eight name bytes.
	LDIR
	LD	HL,TXTWORK	; Then the type $$$.
	LD	C,3
	LDIR
	LD	DE,TMPFCB	; A stale work file would block the make.
	LD	C,FBDEL
	CALL	BDOS
	LD	DE,TMPFCB
	LD	C,FBMAKE	; A fresh, empty work file.
	CALL	BDOS
	INC	A		; FFh: no directory entry free.
	JP	Z,ERDISK

; OUTREC writes the image a record at a time, starting from memory IMGBASE.
OUTREC:	LD	HL,(IMGBASE)	; Start at the first record.
.rec:	LD	(OUTP),HL	; OUTP is the record being written.
	LD	DE,(PTR)	; Compare the record with the image's end.
	OR	A
	SBC	HL,DE		; Past the end: all written.
	JR	NC,OUTCLOSE	; Carry clear: none left.
	LD	HL,RECLEN	; Does this record pass the image's end?
	LD	DE,(OUTP)
	ADD	HL,DE		; HL is the end of this record.
	EX	DE,HL
	LD	HL,(PTR)
	OR	A
	SBC	HL,DE		; Carry: the record passes the end.
	JR	NC,.full
	LD	DE,(PTR)	; Then the file's last record is padded with
	LD	B,L		; zeros: L is the count, negated.
	XOR	A		; Zero padding, as a COM has it.
.pad:	LD	(DE),A
	INC	DE
	INC	B		; B counts up to zero.
	JR	NZ,.pad
.full:	LD	DE,(OUTP)	; The record goes out straight from the image.
	LD	C,FBDMA		; The record is written from where it stands.
	CALL	BDOS
	LD	DE,TMPFCB
	LD	C,FBWRITE	; Sequential, as nothing moves the file.
	CALL	BDOS
	OR	A		; Non-zero: the write failed.
	JP	NZ,ERDISK
	LD	HL,(OUTP)
	LD	DE,RECLEN	; On to the next 128 bytes.
	ADD	HL,DE
	JR	.rec

; OUTCLOSE closes the work file, deletes the old output, renames the work file
; over it and says so. A failed BDOS call here is a disk error.
OUTCLOSE:
	LD	DE,TMPFCB
	LD	C,FBCLOSE	; Closes the work file.
	CALL	BDOS
	INC	A		; FFh: the close failed.
	JP	Z,ERDISK
	LD	DE,OUTFCB	; Only now does the earlier output go.
	LD	C,FBDEL
	CALL	BDOS		; A missing file is not an error here.
	LD	HL,OUTFCB	; A rename FCB has the new name at offset 16.
	LD	DE,TMPFCB+16
	LD	BC,12		; Twelve bytes: drive, name, type.
	LDIR
	LD	DE,TMPFCB
	LD	C,FBREN		; The work file takes the output's name.
	CALL	BDOS
	CALL	DBGSHIP		; The debug file goes with it.
	LD	HL,OUTFCB+1	; Tell the user it worked.
	CALL	PRNAME
	LD	HL,TXTOK
	CALL	PRTEXT
	JP	0		; The build succeeded: back to the CCP.
TXTWORK:
	DB	"$$$"
TXTOK:	ISTR	" written\r\n"	; What a good build prints after the name.
