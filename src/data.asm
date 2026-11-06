; Compiler constants, state and private
; storage, in native link order. Source
; and output FCBs and DMA records are
; separate. Stack storage follows the
; line buffer. The final receipt is
; development metadata outside COMEND.

CODEEND:
KWPRINT: DB "PRINT",0
KWEND: DB "END",0
KWGOTO: DB "GOTO",0
KWGO: DB "GO",0
KWGSUB: DB "GOSUB",0
KWTO: DB "TO",0
KWREM: DB "REM",0
BASTYPE: DB "BAS"
COMTYPE: DB "COM"
TEMPNAME: DB "BZ000000$$$"
MAGIC: DB "BZ01"
CRLF: DB 13,10
OKMSG: DB "COM written",13,10,"$"
USEMSG: DB "Usage: BAZA [drive:]name[.BAS|.BAZ]",13,10,"$"
MEMMSG: DB "Compiler does not fit TPA",13,10,"$"
EXISTMSG: DB "Output already exists",13,10,"$"
IOMSG: DB "File I/O failed",13,10,"$"
CHNGMSG: DB "Source changed between scans",13,10,"$"
CAPMSG: DB "Initial slice capacity exceeded",13,10,"$"
BADMSG: DB "Invalid source byte",13,10,"$"
SLICEMSG: DB "BZ2 slice: construct not yet implemented",13,10,"$"
TEMPMSG: DB "Temporary retained: $"
FINWARN: DB "Secondary: final close failed",13,10,"$"
SRCWARN: DB "Secondary: source close failed",13,10,"$"
OUTWARN: DB "Secondary: temporary close failed",13,10,"$"
ENDMSG: DB 13,10,"$"

WORKBASE:
MODGO: DB 0
LCURSOR: DW 0
LTARGET: DW 0
FINFAIL: DB 0
PASS: DB 0
EXPLICIT: DB 0
SRCOPEN: DB 0
OUTOPEN: DB 0
OWNED: DB 0
EOFLAG: DB 0
SRCIDX: DB 0
SRCLEFT: DB 0
LINELEN: DB 0
RAWCHAR: DB 0
DIGIT: DB 0
LINSEEN: DB 0
OUTIDX: DB 0
OUTCHAR: DB 0
LITLEN: DB 0
HASH: DW 0
HASH1: DW 0
POS: DW 0
SIZE1: DW 0
NUMBER: DW 0
LASTLINE: DW 0
SRCCOUNT: DS 4
LITPTR: DW 0
FOOTADDR: DW 0
IMGEND: DW 0
NPHASE: DB 0
CANOWN: DB 0
NREC: DS 8
NLOC: DS 4
NITER: DW 0
NDEST: DW 0
NOFFSET: DB 0
NLEFT: DB 0
NCHLEN: DB 0
NCHDEST: DW 0
NRAWCRC: DW 0
NRAWSIZE: DS 4
CANFCB: DS 36
SRCFCB: DS 36
FINFCB: DS 36
OUTFCB: DS 36
RENFCB: DS 36
SRCBUF: DS 128
OUTBUF: DS 128
LINEBUF: DS 256
STKBASE: DS 768

STKTOP:

COMEND:
  DB "BZCM"
  DW COMEND,STKBASE,STKTOP,RTDATA,START,LINEBUF,OUTBUF,SRCBUF,CODEEND,WORKBASE
  DW NPHASE,NEND
