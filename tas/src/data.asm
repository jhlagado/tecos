; The fixed workspace, after the code.
; Nothing here is in the COM. Pages are
; aligned where the code uses a page's
; high byte alone.

; A page past the code:
; the root checks it.

BSS0      EQU   $3000

; The class table: a page.

CLS       EQU   BSS0

; The hash index: a page.

HASHT     EQU   CLS+256

; The source window.

WBUF      EQU   HASHT+256

; Its end.

WTOP      EQU   WBUF+WNSIZE

; The window end's page.

WTOPH     EQU   HIGH(WTOP)

; A line from this page refills.

WNLIMH    EQU   WTOPH-WNKEEP

; Variables, from the sentinels' two
; bytes. NAMBUF ends the page.

; The output cursor, in memory.

PTR       EQU   WTOP+2

; The image's first byte, in memory.

IMGBASE   EQU   PTR+2

; Memory less address.

DELTA     EQU   IMGBASE+2

; The heap's low end.

HEAPLO    EQU   DELTA+2

; The stack's floor.

STKLIM    EQU   HEAPLO+2

; This line's start.

LINEP     EQU   STKLIM+2

; This line's number.

LINENO    EQU   LINEP+2

; Where an error points.

ERRP      EQU   LINENO+2

; The operation's place.

MNPOS     EQU   ERRP+2

; The source, kept.

SRCP      EQU   MNPOS+2

; The current frame.

CURF      EQU   SRCP+2

; The current file's record.

CURNAME   EQU   CURF+2

; The files.

NAMEL     EQU   CURNAME+2

; Records read of this file.

RECS      EQU   NAMEL+2

; The window's data end.

WEND      EQU   RECS+2

; A hash bucket.

BUCKET    EQU   WEND+2

; The private list.

PRIVH     EQU   BUCKET+2

; Its tail.

PRIVT     EQU   PRIVH+2

; Privates undefined.

PUNDEF    EQU   PRIVT+2

; Free private blocks.

VFREE     EQU   PUNDEF+2

; Free pending blocks.

PFREE     EQU   VFREE+2

; The forward symbol.

FSYM      EQU   PFREE+2

; The operation's forms.

FORMP     EQU   FSYM+2

; A definition's value.

DEFV      EQU   FORMP+2

; An undefined symbol to name.

UNDEFR    EQU   DEFV+2

; The writer's pointer.

OUTP      EQU   UNDEFR+2

; A driver's marks.

MARKS     EQU   OUTP+2

; Their bitmap.

BITMAP    EQU   MARKS+2

; The driver's image bytes.

DRVN      EQU   BITMAP+2

; The last mark's offset.

DRVLAST   EQU   DRVN+2

; A number's end.

NUMEND    EQU   DRVLAST+2

; A forward addend.

FADD      EQU   NUMEND+2

; Its column: follows FADD.

FCOL      EQU   FADD+1

; The window holds the file's end.

EOFF      EQU   FCOL+1

; Includes open.

DEPTH     EQU   EOFF+1

; A global label has been seen.

SCOPE     EQU   DEPTH+1

; The name read is private.

PRIVF     EQU   SCOPE+1

; FFh for a driver.

DRVMODE   EQU   PRIVF+1

; The name's length.

NAMLEN    EQU   DRVMODE+1

; Its hash.

HASHV     EQU   NAMLEN+1

; The index prefix.

IXP       EQU   HASHV+1

; The first code.

K1        EQU   IXP+1

; The second code.

K2        EQU   K1+1

; The form's first byte.

FORM1     EQU   K2+1

; Its second.

FORM2     EQU   FORM1+1

; A fill byte.

FILLB     EQU   FORM2+1

; A string's mode.

SMODE     EQU   FILLB+1

; An operator's level.

OPLV      EQU   SMODE+1

; Its number.

OPID      EQU   OPLV+1

; The one applied.

OPX       EQU   OPID+1

; The left kind.

KL        EQU   OPX+1

; The right kind.

KR        EQU   KL+1

; A definition's top byte.

DEFX      EQU   KR+1

; Its kind.

DEFK      EQU   DEFX+1

; The error.

ERRNO     EQU   DEFK+1

; Where an error's line is kept.

ERRTP     EQU   ERRNO+1

; Printing past leading zeros.

PRSEEN    EQU   ERRTP+2

; The left operand's sign.

LSIGN     EQU   PRSEEN+1

; XOR of the operand signs.

XSIGN     EQU   LSIGN+1

; The left value.

VL        EQU   XSIGN+1

; The right value, and the result.

VR        EQU   VL+3

; A sum or remainder.

VA        EQU   VR+3

; A quotient.

VQ        EQU   VA+3

; A trial.

VT        EQU   VQ+3

; The first operand.

OP1       EQU   VT+3

; The second.

OP2       EQU   OP1+OPSIZE

; Image-window and debug-writer
; variables follow.

VARSEND   EQU   OP2+OPSIZE

; The window: records written.

WRECN     EQU   VARSEND

; The file's first address.

WBASE     EQU   WRECN+2

; A far field's place in its record.

WFAROFF   EQU   WBASE+2

; Its record.

WFARREC   EQU   WFAROFF+1

; Conditions: bit 0, has had its %ELSE.

IFMASK    EQU   WFARREC+2

; Conditions open.

IFLEVEL   EQU   IFMASK+2

; Depth within skipped text.

IFSKIP    EQU   IFLEVEL+1

; IFLEVEL at this file's start.

IFBASE    EQU   IFSKIP+1

; The debug buffer's next byte.

DBGP      EQU   IFBASE+1

; Debug records written.

DBGRECS   EQU   DBGP+2

; The record the globals start in.

DBGGREC   EQU   DBGRECS+2

; Globals in the file.

DBGNGL    EQU   DBGGREC+2

; The last statement's address.

DBGADDR   EQU   DBGNGL+2

; Its line.

DBGLINE   EQU   DBGADDR+2

; The image's sum so far.

DBGSUM    EQU   DBGLINE+2

; The image's end.

DBGENDA   EQU   DBGSUM+2

; The merge's result.

MHEAD     EQU   DBGENDA+2

; The link its next record goes in.

MTAIL     EQU   MHEAD+2

; The last byte's kind, FFh for a break.

DBGKIND   EQU   MTAIL+2

; The last statement's part.

DBGPART   EQU   DBGKIND+1

; This line has its statement.

DBGDONE   EQU   DBGPART+1

; A symbol's format flags.

DBGFLG    EQU   DBGDONE+1

; Files met so far.

NPARTS    EQU   DBGFLG+1

; A name, up to the page's end.

NAMBUF    EQU   WTOP+$F8

; An included file's name.

INCFCB    EQU   NAMBUF+8

; The output's name.

OUTFCB    EQU   INCFCB+12

; The work file.

TMPFCB    EQU   OUTFCB+12

; The include stack.

FRAMES    EQU   TMPFCB+36

; The include stack's size.

FRAMEB    EQU   MAXDEEP*FRAMESZ

; The debug work file.

DBGFCB    EQU   FRAMES+FRAMEB

; The sort's lists of records.

SBINS     EQU   DBGFCB+36

; The image starts here.

HEXMODE   EQU   SBINS+2*SBINCNT
HXREADY   EQU   HEXMODE+1
HXHEAD    EQU   HXREADY+1
HXTAIL    EQU   HXHEAD+2
HXENDAD   EQU   HXTAIL+2
HXADDR    EQU   HXENDAD+2
HXLEFT    EQU   HXADDR+2
HXPOS     EQU   HXLEFT+2
HXGAPP    EQU   HXPOS+2
HXREC     EQU   HXGAPP+2
HXROW     EQU   HXREC+2
HXCOUNT   EQU   HXROW+2
HXSUM     EQU   HXCOUNT+1
HXOP      EQU   HXSUM+1
HXFCB     EQU   HXOP+2
HXIN      EQU   HXFCB+36
HXOUT     EQU   HXIN+128
HXDATA    EQU   HXOUT+128

; Source records and a visible mark.

SPINTICK  EQU   HXDATA+16
SPINON    EQU   SPINTICK+1
IMAGE     EQU   SPINON+1

; Memory less address, at 0100h.

IMGD100   EQU   IMAGE-$0100

; What start-up clears.

BSSLEN    EQU   IMAGE-BSS0

; A memory address to an offset.

IMGNEG    EQU   0-IMAGE
