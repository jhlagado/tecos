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
	CALL	TYPEQ		; NZ: not a COM.
	JR	NZ,.span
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
OUTMK:	LD	HL,OUTFCB	; A read-only output goes no further.
	LD	BC,OUTFCB+9
	CALL	ROTEST
	LD	HL,FRAMES	; Nor a read-only debug file.
	LD	BC,TXTDBG
	CALL	ROTEST
	CALL	WORKNM
	LD	DE,TMPFCB	; A stale work file would block the make.
	LD	C,FBDEL
	CALL	WBDOS		; From a slide, IX and IY are in use.
	LD	DE,TMPFCB
	LD	C,FBMAKE	; A fresh, empty work file.
	CALL	WBDOS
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
	LD	DE,(PTR)	; The end of the data.
	LD	B,L		; L is the zeros to pad, negated.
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

; OUTCLOSE closes the work file, clears THOR.ERR, deletes the old output, renames
; the work file over it and says so. THOR.ERR goes first so that an output of
; that name stays. A failed close is a disk error; the rename's answer goes
; unread.
OUTCLOSE:
	LD	C,FBCLOSE	; Closes the work file.
	CALL	TBD
	INC	A		; FFh: the close failed.
	JP	Z,ERDISK
	CALL	ERRCLR		; A good build leaves no record for TED.
	CALL	WORKNM		; ERRCLR used the work file's FCB.
	LD	DE,OUTFCB	; Only now does the earlier output go.
	LD	C,FBDEL
	CALL	BDOS		; A missing file is not an error here.
	LD	HL,OUTFCB	; A rename FCB has the new name at offset 16.
	LD	DE,TMPFCB+16
	LD	BC,12		; Twelve bytes: drive, name, type.
	LDIR
	LD	C,FBREN		; The work file takes the output's name.
	CALL	TBD
	CALL	DBGSHIP		; The debug file goes with it.
	LD	HL,OUTFCB+1	; Tell the user it worked.
	CALL	PRNAME
	LD	HL,TXTOK
	CALL	PRTEXT
	JP	0		; The build succeeded: back to the CCP.
TXTWORK:
	DB	"$$$"
TXTOK:	ISTR	" written\r\n"	; What a good build prints after the name.

; WORKNM names NAME.$$$ in the work file's FCB, the output's drive and name.
WORKNM:	LD	HL,OUTFCB
	LD	DE,TMPFCB
	LD	BC,TXTWORK
	JP	NAMTYP

; ROQ opens the file named at HL with the type at BC in the work file's FCB.
; Returns carry if it is there and read-only: an open shows the mark at t1,
; bit 7. Returns Z and no carry if it isn't there. Changes all registers.
ROQ:	CALL	FCBSET
	LD	C,FBOPEN
	CALL	TBD
	INC	A		; FFh: not there.
	OR	A		; Carry clear for that answer.
	RET	Z
	LD	A,(TMPFCB+9)
	RLCA			; t1's bit 7 into carry.
	RET

; ROTEST refuses the file named at HL with the type at BC if it is there and
; marked read-only. The work file's FCB is the only one with room. Changes all
; registers.
ROTEST:	CALL	ROQ
	RET	NC		; Absent or writable.
	XOR	A		; No work file yet, so ERREXIT deletes nothing.
	LD	(TMPFCB+1),A
	LD	A,33		; ERROR's message for this.
	JP	ERROR

; THORF names THOR.xxx in the work file's FCB, BC at the type. The work files
; are gone by then, or the build has ended. Changes all registers.
THORF:	LD	HL,TXTTHO
; FCBSET makes the work file's FCB fresh, the name at HL, the type at BC.
FCBSET:	LD	DE,TMPFCB
	CALL	NAMTYP
	XOR	A		; The rest of a fresh FCB.
	LD	B,24
.z:	LD	(DE),A		; Extent, counts and record, all zero.
	INC	DE
	DJNZ	.z
	RET

; TBD calls the BDOS on the work file's FCB.
TBD:	LD	DE,TMPFCB
	JP	WBDOS		; From a slide, IX and IY are in use.

; ERRCLR deletes THOR.ERR, TED's record, only if THOR.SES is there. With no
; session TAS behaves as it always has. A read-only THOR.ERR stays, since the
; BDOS would stop for a key at deleting it. Returns carry if no new record may
; be written. Changes all registers.
ERRCLR:	LD	BC,TXTSES
	CALL	THORF
	LD	C,FBOPEN
	CALL	TBD
	INC	A		; FFh: no session.
	SCF			; SCF leaves Z as it was.
	RET	Z
	LD	HL,TXTTHO
	LD	BC,TXTERR
	CALL	ROQ
	RET	Z		; Not there: nothing to do.
	RET	C		; Read-only: left in place.
	LD	C,FBDEL		; ROQ's open named it in the FCB.
	CALL	TBD
	OR	A		; Carry clear: the way is clear.
	RET

; ERRREC writes the printed line to THOR.ERR, one record, if ERRCLR clears the
; way for it.
ERRREC:	CALL	ERRCLR
	RET	C
	LD	BC,TXTERR	; A fresh FCB for the make.
	CALL	THORF
	LD	C,FBMAKE
	CALL	TBD
	LD	HL,(ERRTP)	; The line's end.
.fill:	LD	(HL),$1A	; ^Z to the record's end, at a page's.
	INC	L
	JR	NZ,.fill
	LD	DE,DEFDMA	; The line was kept there.
	LD	C,FBDMA
	CALL	BDOS
	LD	C,FBWRITE	; A full disk loses it: the build has failed.
	CALL	TBD
	LD	C,FBCLOSE	; Then the file is whole.
	JR	TBD

TXTTHO:	DB	0,"THOR    "	; Drive, then eight of name.
TXTSES:	DB	"SES"		; The session, TED's.
TXTERR:	DB	"ERR"		; The line for TED.
