; The fixed workspace, after the code. Nothing here is in the COM. Pages are
; aligned where the code uses a page's high byte alone.

BSS0	EQU	$2900		; A page past the code: the root checks it.
CLS	EQU	BSS0		; The class table: a page.
HASHT	EQU	CLS+256		; The hash index: a page.
WBUF	EQU	HASHT+256	; The source window.
WTOP	EQU	WBUF+WNSIZE	; Its end.
WTOPH	EQU	HIGH(WTOP)	; The window end's page.
WNLIMH	EQU	WTOPH-WNKEEP	; A line from this page refills.

; Variables, from the sentinels' two bytes. NAMBUF ends the page.

PTR	EQU	WTOP+2		; The output cursor, in memory.
IMGBASE	EQU	PTR+2		; The image's first byte, in memory.
DELTA	EQU	IMGBASE+2	; Memory less address.
HEAPLO	EQU	DELTA+2		; The heap's low end.
STKLIM	EQU	HEAPLO+2	; The stack's floor.
LINEP	EQU	STKLIM+2	; This line's start.
LINENO	EQU	LINEP+2		; This line's number.
ERRP	EQU	LINENO+2	; Where an error points.
MNPOS	EQU	ERRP+2		; The operation's place.
SRCP	EQU	MNPOS+2		; The source, kept.
CURF	EQU	SRCP+2		; The current frame.
CURNAME	EQU	CURF+2		; The current file's record.
NAMEL	EQU	CURNAME+2	; The files.
RECS	EQU	NAMEL+2		; Records read of this file.
WEND	EQU	RECS+2		; The window's data end.
BUCKET	EQU	WEND+2		; A hash bucket.
PRIVH	EQU	BUCKET+2	; The private list.
PRIVT	EQU	PRIVH+2		; Its tail.
PUNDEF	EQU	PRIVT+2		; Privates undefined.
VFREE	EQU	PUNDEF+2	; Free private blocks.
PFREE	EQU	VFREE+2		; Free pending blocks.
FSYM	EQU	PFREE+2		; The forward symbol.
FORMP	EQU	FSYM+2		; The operation's forms.
DEFV	EQU	FORMP+2		; A definition's value.
UNDEFR	EQU	DEFV+2		; An undefined symbol to name.
OUTP	EQU	UNDEFR+2	; The writer's pointer.
MARKS	EQU	OUTP+2		; A driver's marks.
BITMAP	EQU	MARKS+2		; Their bitmap.
DRVN	EQU	BITMAP+2	; The driver's image bytes.
DRVLAST	EQU	DRVN+2		; The last mark's offset.
NUMEND	EQU	DRVLAST+2	; A number's end.
FADD	EQU	NUMEND+2	; A forward addend.
FCOL	EQU	FADD+1		; Its column: follows FADD.
EOFF	EQU	FCOL+1		; The window holds the file's end.
DEPTH	EQU	EOFF+1		; Includes open.
SCOPE	EQU	DEPTH+1		; A global label has been seen.
PRIVF	EQU	SCOPE+1		; The name read is private.
DRVMODE	EQU	PRIVF+1		; FFh for a driver.
NAMLEN	EQU	DRVMODE+1	; The name's length.
HASHV	EQU	NAMLEN+1	; Its hash.
IXP	EQU	HASHV+1		; The index prefix.
K1	EQU	IXP+1		; The first code.
K2	EQU	K1+1		; The second code.
FORM1	EQU	K2+1		; The form's first byte.
FORM2	EQU	FORM1+1		; Its second.
FILLB	EQU	FORM2+1		; A fill byte.
SMODE	EQU	FILLB+1		; A string's mode.
OPLV	EQU	SMODE+1		; An operator's level.
OPID	EQU	OPLV+1		; Its number.
OPX	EQU	OPID+1		; The one applied.
KL	EQU	OPX+1		; The left kind.
KR	EQU	KL+1		; The right kind.
DEFX	EQU	KR+1		; A definition's top byte.
DEFK	EQU	DEFX+1		; Its kind.
ERRNO	EQU	DEFK+1		; The error.
PRSEEN	EQU	ERRNO+1		; Printing past leading zeros.
LSIGN	EQU	PRSEEN+1	; The left's sign.
XSIGN	EQU	LSIGN+1		; The two signs' xor.
VL	EQU	XSIGN+1		; The left value.
VR	EQU	VL+3		; The right value, and the result.
VA	EQU	VR+3		; A sum or remainder.
VQ	EQU	VA+3		; A quotient.
VT	EQU	VQ+3		; A trial.
OP1	EQU	VT+3		; The first operand.
OP2	EQU	OP1+OPSIZE	; The second.
VARSEND	EQU	OP2+OPSIZE	; The window's variables and the debug's follow.
WRECN	EQU	VARSEND		; The window: records written.
WBASE	EQU	WRECN+2		; The file's first address.
WFAROFF	EQU	WBASE+2		; A far field's place in its record.
WFARREC	EQU	WFAROFF+1	; Its record.
IFMASK	EQU	WFARREC+2	; Conditions: bit 0, has had its %ELSE.
IFLEVEL	EQU	IFMASK+2	; Conditions open.
IFSKIP	EQU	IFLEVEL+1	; Depth within skipped text.
IFBASE	EQU	IFSKIP+1	; IFLEVEL at this file's start.
LONGOK	EQU	IFBASE+1	; A name may pass eight characters.
DBGP	EQU	LONGOK+1	; The debug buffer's next byte.
DBGRECS	EQU	DBGP+2		; Debug records written.
DBGGREC	EQU	DBGRECS+2	; The record the globals start in.
DBGNGL	EQU	DBGGREC+2	; Globals in the file.
DBGADDR	EQU	DBGNGL+2	; The last statement's address.
DBGLINE	EQU	DBGADDR+2	; Its line.
DBGSUM	EQU	DBGLINE+2	; The image's sum so far.
DBGENDA	EQU	DBGSUM+2	; The image's end.
MHEAD	EQU	DBGENDA+2	; The merge's result.
MTAIL	EQU	MHEAD+2		; The link its next record goes in.
DBGKIND	EQU	MTAIL+2		; The last byte's kind, FFh for a break.
DBGPART	EQU	DBGKIND+1	; The last statement's part.
DBGDONE	EQU	DBGPART+1	; This line has its statement.
DBGFLG	EQU	DBGDONE+1	; A symbol's format flags.
NPARTS	EQU	DBGFLG+1	; Files met so far.
NAMBUF	EQU	WTOP+$F8	; A name, up to the page's end.
NAMEND	EQU	NAMBUF+LONGNM	; The end of a long name.
INCFCB	EQU	NAMBUF+8	; An included file's name.
OUTFCB	EQU	INCFCB+12	; The output's name.
TMPFCB	EQU	OUTFCB+12	; The work file.
FRAMES	EQU	TMPFCB+36	; The include stack.
FRAMEB	EQU	MAXDEEP*FRAMESZ	; The include stack's size.
DBGFCB	EQU	FRAMES+FRAMEB	; The debug work file.
SBINS	EQU	DBGFCB+36	; The sort's lists of records.
IMAGE	EQU	SBINS+2*SBINCNT	; The image starts here.
IMGD100	EQU	IMAGE-$0100	; Memory less address, at 0100h.
BSSLEN	EQU	IMAGE-BSS0	; What start-up clears.
IMGNEG	EQU	0-IMAGE		; A memory address to an offset.
