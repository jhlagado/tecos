; Constants. Workspace addresses are in DATA.ASM, after the code.

BDOS	EQU	5		; The BDOS entry.
TPATOP	EQU	6		; Its address: the top of the TPA.
FCB1	EQU	$5C		; The first name on the command.
FCB2	EQU	$6C		; The second name.
FBOPEN	EQU	15		; BDOS: open a file.
FBCLOSE	EQU	16		; BDOS: close a file.
FBDEL	EQU	19		; BDOS: delete a file.
FBREAD	EQU	20		; BDOS: read a record.
FBWRITE	EQU	21		; BDOS: write a record.
FBMAKE	EQU	22		; BDOS: make a file.
FBREN	EQU	23		; BDOS: rename a file.
FBCODE	EQU	108		; BDOS: the program's return code.
DEFDMA	EQU	$80		; The default record buffer.
FBDMA	EQU	26		; BDOS: set the DMA address.
FBRAND	EQU	33		; BDOS: read at a record number.
FBRANW	EQU	34		; BDOS: write at a record number.
FBCON	EQU	2		; BDOS: one character out.

LF	EQU	10		; Line feed.
CR	EQU	13		; Return.
EOFCH	EQU	$1A		; The text end of a CP/M file.
RECLEN	EQU	128		; A CP/M record.
STACKSZ	EQU	400		; The stack under the BDOS entry.
ROOM	EQU	2		; Pages kept between image and heap.

; The source window, in pages. A line starts at least WNKEEP pages below
; the window's end, so that much of it is contiguous.

WNPAGES	EQU	4		; The window's size.
WNSIZE	EQU	WNPAGES*256	; Its size in bytes.
WNKEEP	EQU	1		; What must remain at a line's start.

; A symbol record. A private one keeps NAMEMAX characters in every block.

RNEXT	EQU	0		; The next in its chain.
RVAL	EQU	2		; Value; pending chain until defined.
RFLAG	EQU	4		; Flags and name length.
RNAME	EQU	5		; The name, upper case.
FLDEF	EQU	$80		; Defined.
FLNEG	EQU	$40		; Value is negative.
FLKIND	EQU	$30		; The value's kind, in bits 4-5.
FLPRIV	EQU	$08		; Undefined: private. Defined: a label.
FLLEN	EQU	$07		; The name's length less one.
NAMEMAX	EQU	8		; The longest name.
PRIVSZ	EQU	RNAME+NAMEMAX	; A private block.

; A pending reference.

PNEXT	EQU	0		; The next on this symbol.
PADDR	EQU	2		; The field's address: PATCHH makes it memory.
PKIND	EQU	4		; The field's kind.
PADD	EQU	5		; The signed addend.
PFILE	EQU	6		; The file's record.
PLINE	EQU	8		; The line.
PCOL	EQU	10		; The column.
PENDSZ	EQU	11		; A pending block.

; A file's name record.

NNEXT	EQU	0		; The next file.
NSTATE	EQU	2		; 1 open, 2 finished.
NPART	EQU	3		; Its part number in the debug file.
NNAME	EQU	4		; Name and type, 11 bytes.
NAMESZ	EQU	15		; A name record.

; A frame of the include stack.

FFCB	EQU	0		; The FCB.
FRECS	EQU	36		; Where to resume: the record.
FOFF	EQU	38		; And the offset in it.
FNAMEP	EQU	39		; The file's name record.
FLINE	EQU	41		; The line it had reached.
FIFB	EQU	43		; Conditions open at its start.
FRAMESZ	EQU	44		; A frame.
MAXDEEP	EQU	9		; The root and eight, as Atom.

; A parsed operand, reached through IX.

OKND	EQU	0		; What it is: K_ below.
OCODE	EQU	1		; Its register or condition code.
OIXP	EQU	2		; DDh or FDh for an index register.
OBARE	EQU	3		; (IX) with no displacement.
OVAL	EQU	4		; Value or displacement.
OEXT	EQU	6		; Its bits 16 to 23.
OVK	EQU	7		; Its kind: VK_ below.
OSYM	EQU	8		; The forward symbol.
OCOL	EQU	10		; Where that symbol stands.
OPSIZE	EQU	11		; An operand.

K_NONE	EQU	0		; No operand.
K_R8	EQU	1		; A register, (HL), (IX+d).
K_RR	EQU	2		; BC DE HL SP IX IY.
K_AF	EQU	3		; AF.
K_AFP	EQU	4		; AF'.
K_CC	EQU	5		; A condition but C.
K_I	EQU	6		; I.
K_R	EQU	7		; R.
K_MBC	EQU	8		; (BC).
K_MDE	EQU	9		; (DE).
K_MSP	EQU	10		; (SP).
K_MC	EQU	11		; (C).
K_MEM	EQU	12		; (nn).
K_NUM	EQU	13		; nn.
K_BAD	EQU	14		; An index half: refused.

; A value's kind, in B through the evaluator. Bit 7 says the value is a
; forward reference: the value is then its addend, FSYM its symbol, bits 5
; and 6 its transform, and bits 0-1 the addend's kind.

VK_ABS	EQU	0		; Absolute.
VK_REL	EQU	1		; Relocatable.
VK_HIGH	EQU	2		; The high byte of a relocatable.
VK_ERR	EQU	3		; No page offset can correct it.
VK_FWD	EQU	$80		; A forward reference.
VK_LOW	EQU	$40		; LOW of one.
VK_HI	EQU	$20		; HIGH of one.

; A field's kind, in a pending reference and for the driver's marks.

FK_BYTE	EQU	1		; A byte, 0 to 255.
FK_WORD	EQU	2		; A word.
FK_REL	EQU	3		; A relative displacement.
FK_DISP	EQU	4		; An index displacement.
FK_TRNC	EQU	5		; A DB value's low byte.
FK_LOW	EQU	6		; LOW of the value.
FK_HIGH	EQU	7		; HIGH of the value.

; A word's value: the operand's kind in the high half; the low half is its
; code, or an index pair's bit 3 with bit 2 for IY.

W_C	EQU	K_R8*16+1	; C.
W_BC	EQU	K_RR*16+0	; BC.
W_DE	EQU	K_RR*16+1	; DE.
W_HL	EQU	K_RR*16+2	; HL.
W_SP	EQU	K_RR*16+3	; SP.
W_IX	EQU	K_RR*16+10	; IX.
W_IY	EQU	K_RR*16+14	; IY.

; The form table's classes, in the table's numbering: those below C_HL are a
; kind and a code in CLSTAB, the rest have tests in FITS.ASM.

C_NONE	EQU	0		; No operand.
C_R8	EQU	1		; A byte register.
C_A	EQU	2		; A.
C_HLX	EQU	3		; HL, IX, IY.
C_RR	EQU	4		; BC DE HL SP.
C_SP	EQU	5		; SP.
C_DE	EQU	6		; DE.
C_MBC	EQU	7		; (BC).
C_MDE	EQU	8		; (DE).
C_MSP	EQU	9		; (SP).
C_MC	EQU	10		; (C).
C_AF	EQU	11		; AF.
C_AFP	EQU	12		; AF'.
C_I	EQU	13		; I.
C_R	EQU	14		; R.
C_HL	EQU	15		; HL alone.
C_RRP	EQU	16		; BC DE HL AF.
C_CC	EQU	17		; A condition.
C_CC4	EQU	18		; One of JR's conditions.
C_MHLX	EQU	19		; (HL), (IX), (IY) for JP.
C_R8C	EQU	20		; A register, for (C).
C_N	EQU	21		; A byte.
C_NN	EQU	22		; A word.
C_MNN	EQU	23		; (nn).
C_PN	EQU	24		; (n).
C_E	EQU	25		; A relative target.
C_BIT	EQU	26		; A bit number.
C_RST	EQU	27		; A restart.
C_IM0	EQU	28		; IM 0.
C_IM1	EQU	29		; IM 1.
C_IM2	EQU	30		; IM 2.

DBGBUF	EQU	$0080		; The debug stream's record: CP/M's own buffer.
SBINCNT	EQU	16		; Lists in the sort of the globals.
DHLEN	EQU	25		; A driver's header.
DEPLEN	EQU	9		; A dependency.
HASHMSK	EQU	127		; Buckets less one.
WORDCNT	EQU	23		; The operand words.
