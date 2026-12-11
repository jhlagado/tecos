; The fixed workspace, after the code.
; Nothing here is in the COM. Pages are
; aligned where the code uses a page's
; high byte alone.

; A page past the code:
; the root checks it.

BSS0      EQU   $3800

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

; The private list.

PRIVH     EQU   WEND+2

; Its tail.

PRIVT     EQU   PRIVH+2

; Privates undefined.

PUNDEF    EQU   PRIVT+2

; Free private blocks.

VFREE     EQU   PUNDEF+2

; Free pending blocks.

PFREE     EQU   VFREE+2

; The forward symbol.

; The free list of short entries.

PFREES    EQU   PFREE+2
FSYM      EQU   PFREES+2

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

; FFh for a driver.

DRVMODE   EQU   SCOPE+1

; The name's length.

NAMLEN    EQU   DRVMODE+1

; Its hash.

HASHV     EQU   NAMLEN+1

; The name read is private.

PRIVF     EQU   HASHV+1

; A hash bucket.

BUCKET    EQU   PRIVF+1

; The index prefix.

IXP       EQU   BUCKET+2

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

; A definition's top byte.

DEFX      EQU   OPX+1

; Its kind.

DEFK      EQU   DEFX+1

; The opcode a shared form list's forms
; add, or 0.

OPDL      EQU   DEFK+1

; The error.

ERRNO     EQU   OPDL+1

; Where an error's line is kept.

ERRTP     EQU   ERRNO+1

; The left operand's sign.

LSIGN     EQU   ERRTP+2

; XOR of the operand signs.

XSIGN     EQU   LSIGN+1

; The left value, then its kind; the
; right value, and the result, then its
; kind: each kind beside its value, so
; both move as two words.

VL        EQU   XSIGN+1
KL        EQU   VL+3
VR        EQU   KL+1
KR        EQU   VR+3

; A sum or remainder.

VA        EQU   KR+1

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

; The image's sum so far.

DBGSUM    EQU   DBGP+2

; The image's end.

DBGENDA   EQU   DBGSUM+2

; The merge's result.

MHEAD     EQU   DBGENDA+2

; The link its next record goes in.

MTAIL     EQU   MHEAD+2

; Files met so far.

NPARTS    EQU   MTAIL+2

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

; The labels waiting for their class:
; the count, then their records.

WAITC     EQU   SBINS+2*SBINCNT
WAITN     EQU   WAITC+1

HEXMODE   EQU   WAITN+2*WAIT_MAX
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

; The HEX writer runs after the last
; source line, so its buffers lie over
; the idle source window.

HXIN      EQU   WBUF
HXOUT     EQU   HXIN+128
HXDATA    EQU   HXOUT+128

; Source records and a visible mark.

SPINTICK  EQU   HXFCB+36
SPINON    EQU   SPINTICK+1
; The program file's writer, tbg.asm.

; Comments go in the program file: FFh.

TBGC      EQU   SPINON+1

; An index entry, 16 bytes, as the spool
; takes it: the statement's first
; address,

STA       EQU   TBGC+1

; where the next line's records start,

LSTART    EQU   STA+2

; where the scope's privates start,

PBASE     EQU   LSTART+3

; the statements so far,

STNUM     EQU   PBASE+2

; and the file's number, then six zeros.

IDXF      EQU   STNUM+2

; The statements' bytes so far.

TPOS      EQU   IDXF+7

; Where the last index entry's did.

LCHK      EQU   TPOS+3

; Statements since that entry.

SINCE     EQU   LCHK+3

; Index entries so far.

NCHK      EQU   SINCE+1

; The next global's number.

GNUM      EQU   NCHK+2

; The next private's, in its scope.

PNUM      EQU   GNUM+2

; The next file's number.

FILEN     EQU   PNUM+2

; Each open file's number.

FSTK      EQU   FILEN+1

; The statement's kind.

STKIND    EQU   FSTK+MAXDEEP

; The next byte of its fields.

FLDP      EQU   STKIND+1

; And of its head.

HDP       EQU   FLDP+2

; Its head.

HDBUF     EQU   HDP+2

; The record it defines, or 0.

DEFR      EQU   HDBUF+9

; That name as spelt.

DEFSP     EQU   DEFR+2

; Bit 0: the line has a statement.

LINEF     EQU   DEFSP+2

; The line's first byte past blanks.

LINEB     EQU   LINEF+1

; FFh after a blank line.

LBLANK    EQU   LINEB+2

; The least column of a comment that
; goes on, FFh for none.

UNDER     EQU   LBLANK+1

; The name getName read, as spelt.

NAMEAT    EQU   UNDER+1

; FFh: the line is kept whole.

PCTL      EQU   NAMEAT+2

; The sort's key in a record.

MKOFF     EQU   PCTL+1

; The spool buffer's next byte.

SPLP      EQU   MKOFF+1

; A field's text.

SPS       EQU   SPLP+2

; Its end.

SPE       EQU   SPS+2

; Its offset.

FLDOFF    EQU   SPE+2

; Its kind.

FKIND     EQU   FLDOFF+1

; The text being read.

TKBEG     EQU   FKIND+1

; Its end.

TKEND     EQU   TKBEG+2

; Its tokens, at most seven.

TOKN      EQU   TKEND+2

; Not 0: a name among them.

TNAMES    EQU   TOKN+1

; A token's kind.

TK        EQU   TNAMES+1

; The first six: kind, start, end.

TOKS      EQU   TK+1

; The kind before.

TPREV     EQU   TOKS+30

; A constant added.

TADD      EQU   TPREV+1

; 1: it was hex.

THEX      EQU   TADD+2

; A number's digits.

NDIG      EQU   THEX+1

; What lookup changes, kept.

NMSAVE    EQU   NDIG+1

; A name record.

NMBUF     EQU   NMSAVE+13

; An include's path.

PATHS     EQU   NMBUF+16

; The depth before it.

DEP0      EQU   PATHS+2

; The program file's records so far.

DBRECS    EQU   DEP0+1

; Each section's first record.

SECF      EQU   DBRECS+2

; The spool's units copied.

SPTAG     EQU   SECF+10

; The statement's fields.

FLDBUF    EQU   SPTAG+1

; The spool, NAME.$$S.

SPLFCB    EQU   FLDBUF+300

; Its buffer.

SPLBUF    EQU   SPLFCB+36

; The image starts here.

IMAGE     EQU   SPLBUF+128

; Memory less address, at 0100h.

IMGD100   EQU   IMAGE-$0100

; What start-up clears.

BSSLEN    EQU   IMAGE-BSS0

; A memory address to an offset.

IMGNEG    EQU   0-IMAGE
