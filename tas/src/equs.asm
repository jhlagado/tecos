; Constants. Workspace addresses are
; defined in data.asm.

; The BDOS entry.

BDOS      EQU   5

; Its address: the top of the TPA.

TPATOP    EQU   6

; The first name on the command.

FCB1      EQU   $5C

; The second name.

FCB2      EQU   $6C

; BDOS: open a file.

FBOPEN    EQU   15

; BDOS: close a file.

FBCLOSE   EQU   16

; BDOS: delete a file.

FBDEL     EQU   19

; BDOS: read a record.

FBREAD    EQU   20

; BDOS: write a record.

FBWRITE   EQU   21

; BDOS: make a file.

FBMAKE    EQU   22

; BDOS: rename a file.

FBREN     EQU   23

; BDOS: the program's return code.

FBCODE    EQU   108

; The default record buffer.

DEFDMA    EQU   $80

; BDOS: set the DMA address.

FBDMA     EQU   26

; BDOS: read at a record number.

FBRAND    EQU   33

; BDOS: write at a record number.

FBRANW    EQU   34

; BDOS: one character out.

FBCON     EQU   2

; Line feed.

LF        EQU   10

; Return.

CR        EQU   13

; The text end of a CP/M file.

EOFCH     EQU   $1A

; A CP/M record.

RECLEN    EQU   128

; The stack under the BDOS entry.

STACKSZ   EQU   400

; Pages kept between image and heap.

ROOM      EQU   2

; The source window, in pages. A line
; starts at least WNKEEP pages below the
; window's end, so that much of it
; is contiguous.

; The window's size.

WNPAGES   EQU   4

; Its size in bytes.

WNSIZE    EQU   WNPAGES*256

; What must remain at a line's start.

WNKEEP    EQU   1

; A symbol record. A private one keeps
; NAMEMAX characters in every block.

; The next in its chain.

RNEXT     EQU   0

; Value; pending chain until defined.

RVAL      EQU   2

; Symbol flags.

RFLAG     EQU   4

; Its number: globals in the order
; first read, privates in their scope's.
; Bit 15 marks a private.

RNUM      EQU   5

; The case it was first spelt in: bit n
; for a small letter at n.

RCASE     EQU   7

; Upper-case name. The last character
; has bit 7 set.

RNAME     EQU   8

; Defined.

FLDEF     EQU   $80

; Value is negative.

FLNEG     EQU   $40

; The value's kind, in bits 4-5.

FLKIND    EQU   $30

; A data label: the bytes after it are
; data. The name's end bit replaced the
; length, so bit 0 is free.

FLDATA    EQU   $01

; Undefined: private. Defined: a label.

FLPRIV    EQU   $08

; The most labels that wait for their
; class at once: a longer run is code.

WAIT_MAX  EQU   8

; The longest name.

NAMEMAX   EQU   8

; A private block.

PRIVSZ    EQU   RNAME+NAMEMAX

; A pending reference.

; The next on this symbol.

PNEXT     EQU   0

; The field's assembled address.
; patchH maps it to memory or patches
; its record in the work file.

PADDR     EQU   2

; The field's kind.

PKIND     EQU   4

; The signed addend.

PADD      EQU   5

; The file's record.

PFILE     EQU   6

; The line.

PLINE     EQU   8

; The column.

PCOL      EQU   10

; A pending block.

PENDSZ    EQU   11

; A later word field on the same
; symbol keeps no place: its entry ends
; at PFILE, and PKIND has PKSHORT set.

PSHORT    EQU   6
PKSHORT   EQU   $80

; A file's name record.

; The next file.

NNEXT     EQU   0

; 1 open, 2 finished.

NSTATE    EQU   2

; Name and type, 11 bytes.

NNAME     EQU   3

; A name record.

NAMESZ    EQU   14

; A frame of the include stack.

; The FCB.

FFCB      EQU   0

; Where to resume: the record.

FRECS     EQU   36

; And the offset in it.

FOFF      EQU   38

; The file's name record.

FNAMEP    EQU   39

; The line it had reached.

FLINE     EQU   41

; Conditions open at its start.

FIFB      EQU   43

; A frame.

FRAMESZ   EQU   44

; The root and eight includes.

MAXDEEP   EQU   9

; A parsed operand, reached through IX.

; What it is: K_ below.

OKND      EQU   0

; Its register or condition code.

OCODE     EQU   1

; DDh or FDh for an index register.

OIXP      EQU   2

; (IX) with no displacement.

OBARE     EQU   3

; Value or displacement.

OVAL      EQU   4

; Its bits 16 to 23.

OEXT      EQU   6

; Its kind: VK_ below.

OVK       EQU   7

; The forward symbol.

OSYM      EQU   8

; Where that symbol stands.

OCOL      EQU   10

; Where its value's text starts.

OSPS      EQU   11

; And where it ends.

OSPE      EQU   13

; An operand.

OPSIZE    EQU   15

; No operand.

K_NONE    EQU   0

; A register, (HL), (IX+d).

K_R8      EQU   1

; BC DE HL SP IX IY.

K_RR      EQU   2

; AF.

K_AF      EQU   3

; AF'.

K_AFP     EQU   4

; A condition other than C.

K_CC      EQU   5

; I.

K_I       EQU   6

; R.

K_R       EQU   7

; (BC).

K_MBC     EQU   8

; (DE).

K_MDE     EQU   9

; (SP).

K_MSP     EQU   10

; (C).

K_MC      EQU   11

; (nn).

K_MEM     EQU   12

; nn.

K_NUM     EQU   13

; An index half: refused.

K_BAD     EQU   14

; A value's kind, in B through the
; evaluator. Bit 7 says the value is a
; forward reference: the value is then
; its addend, FSYM its symbol, bits 5
; and 6 its transform, and bits 0-1 the
; addend's kind.

; Absolute.

VK_ABS    EQU   0

; Relocatable.

VK_REL    EQU   1

; The high byte of a relocatable.

VK_HIGH   EQU   2

; No page offset can correct it.

VK_ERR    EQU   3

; A forward reference.

VK_FWD    EQU   $80

; LOW of one.

VK_LOW    EQU   $40

; HIGH of one.

VK_HI     EQU   $20

; A field's kind, in a pending reference
; and for the driver's marks.

; A byte, 0 to 255.

FK_BYTE   EQU   1

; A word.

FK_WORD   EQU   2

; A relative displacement.

FK_REL    EQU   3

; An index displacement.

FK_DISP   EQU   4

; A DB value's low byte.

FK_TRNC   EQU   5

; LOW of the value.

FK_LOW    EQU   6

; HIGH of the value.

FK_HIGH   EQU   7

; An operand word encodes its kind in
; the high nibble and its code in the
; low nibble. For an index pair, bit 3
; is set and bit 2 distinguishes IY.

; C.

W_C       EQU   K_R8*16+1

; BC.

W_BC      EQU   K_RR*16+0

; DE.

W_DE      EQU   K_RR*16+1

; HL.

W_HL      EQU   K_RR*16+2

; SP.

W_SP      EQU   K_RR*16+3

; IX.

W_IX      EQU   K_RR*16+10

; IY.

W_IY      EQU   K_RR*16+14

; The form table's classes, in the
; table's numbering: those below C_HL
; are a kind and a code in ClsTab, the
; rest have tests in fits.ASM.

; No operand.

C_NONE    EQU   0

; A byte register.

C_R8      EQU   1

; A.

C_A       EQU   2

; HL, IX, IY.

C_HLX     EQU   3

; BC DE HL SP.

C_RR      EQU   4

; SP.

C_SP      EQU   5

; DE.

C_DE      EQU   6

; (BC).

C_MBC     EQU   7

; (DE).

C_MDE     EQU   8

; (SP).

C_MSP     EQU   9

; (C).

C_MC      EQU   10

; AF.

C_AF      EQU   11

; AF'.

C_AFP     EQU   12

; I.

C_I       EQU   13

; R.

C_R       EQU   14

; HL alone.

C_HL      EQU   15

; BC DE HL AF.

C_RRP     EQU   16

; A condition.

C_CC      EQU   17

; One of JR's conditions.

C_CC4     EQU   18

; (HL), (IX), (IY) for JP.

C_MHLX    EQU   19

; A register, for (C).

C_R8C     EQU   20

; A byte.

C_N       EQU   21

; A word.

C_NN      EQU   22

; (nn).

C_MNN     EQU   23

; (n).

C_PN      EQU   24

; A relative target.

C_E       EQU   25

; A bit number.

C_BIT     EQU   26

; A restart.

C_RST     EQU   27

; IM 0.

C_IM0     EQU   28

; IM 1.

C_IM1     EQU   29

; IM 2.

C_IM2     EQU   30

; The symbol file's record: CP/M's
; own buffer.

DBGBUF    EQU   $0080

; Lists in the sort of the globals.

SBINCNT   EQU   16

; A driver's header.

DHLEN     EQU   25

; A dependency.

DEPLEN    EQU   9

; Buckets less one.

HASHMSK   EQU   127

; The operand words.

WORDCNT   EQU   23

; The program file's token kinds: a
; name, LOW or HIGH before a bracket,
; and a number.

TNAME     EQU   $80
TFN       EQU   $81
TNUM      EQU   $82

; The forms of its fields.

FM_NUM    EQU   0
FM_NAME   EQU   1
FM_ADD    EQU   2
FM_LOW    EQU   3
FM_HIGH   EQU   4
FM_CON    EQU   5
FM_EXP    EQU   6
FM_STR    EQU   7
