; Compiler constants, state and private
; storage, in native link order. Source
; and output FCBs and DMA records are
; separate. Stack storage follows the
; line buffer. The final receipt is
; development metadata outside COMEND.

CODEEND:
BASTYPE:  DB    "BAS"
COMTYPE:  DB    "COM"
TEMPNAME: DB    "BZ000000$$$"
MAGIC:    DB    "BZ01"
CRLF:     DB    13,10
OKMSG:    DB    "COM written",13,10,"$"
USEMSG:   DB    "Usage: BAZA [drive:]name[.BAS|.BAZ]",13,10,"$"
MEMMSG:   DB    "Compiler does not fit TPA",13,10,"$"
EXISTMSG: DB    "Output already exists",13,10,"$"
IOMSG:    DB    "File I/O failed",13,10,"$"
CHNGMSG:  DB    "Source changed between scans",13,10,"$"
CAPMSG:   DB    "Initial slice capacity exceeded",13,10,"$"
BADMSG:   DB    "Invalid source byte",13,10,"$"
ORDMSG:   DB    "Line numbers must"
          DB    " ascend",13,10,"$"
SLICEMSG: DB    "BZ2 slice: construct not yet implemented",13,10,"$"
TIMEMSG:  DB    "UNSUPPORTED PLATFORM"
  DB " FEATURE",13,10,"$"
TEMPMSG:  DB    "Temporary retained: $"
FINWARN:  DB    "Secondary: final close failed",13,10,"$"
SRCWARN:  DB    "Secondary: source close failed",13,10,"$"
OUTWARN:  DB    "Secondary: temporary close failed",13,10,"$"
ENDMSG:   DB    13,10,"$"

CSYNMSG:  DB    "?SYNTAX ERROR IN "
CSYNLEN   EQU   $-CSYNMSG
CUNDMSG:  DB    "?UNDEF'D STATEMENT"
          DB    " ERROR IN "
CUNDLEN   EQU   $-CUNDMSG
NIQMSG:   DB    "?ILLEGAL QUANTITY ERROR IN "
NIQEND:
NIQLEN    EQU   NIQEND-NIQMSG
NOVMSG:   DB    "?OVERFLOW ERROR IN "
NOVEND:
NOVLEN    EQU   NOVEND-NOVMSG
NTYMSG:   DB    "?TYPE MISMATCH ERROR IN "
NTYEND:
NTYLEN    EQU   NTYEND-NTYMSG

NDIVMSG:
  DB "?DIVISION BY ZERO ERROR IN "
NDIVEND:
NDIVLEN   EQU   NDIVEND-NDIVMSG

WORKBASE:
MODMATH:  DB    0
XPMAXALL: DB    0
NOUTLOAD: DW    0
NOUTCORE: DW    0
NOUTBIN:  DW    0
NOUTUNA:  DW    0
NOUTFLO:  DW    0
NOUTDIV:  DW    0
NOUTOV:   DW    0
NOUTMW:   DW    0
NOUTEVL:  DW    0
NERRCOD:  DB    0
NERRLIN:  DW    0
XPSOURCE: DW    0
XPTARGET: DW    0
XPTAIL:   DW    0
XPREST:   DB    0
XPCALLST: DB    0
XPGOP:    DB    0
XPVALADR: DW    0
XPRIGHT:  DW    0
MODNUM:   DB    0
TARGTYPE: DB    0
RHSTYPE:  DB    0
NSIGN:    DB    0
NUNARY:   DB    0
NOUTERR:  DW    0
NOUTWID:  DW    0
NOUTFMT:  DW    0
NOUTWRK:  DW    0
NOUTAPP:  DW    0
NOUTCMP:  DW    0
NOUTI16:  DW    0
NOUTLOG:  DW    0
NOUTLW:   DW    0
XPHELP:   DW    0
XPHSEL:   DB    0
NVALADR:  DW    0
NERRTXT:  DW    0
NERRADR:  DW    0
NERRLEN:  DB    0
NWDELTA:  DS    2
NDELTAS:  DS    12
CVITER:   DW    0
CVPACK:   DS    8
TARGCELL: DW    0
SRCCELL:  DW    0
STRADDR:  DW    0
MODGO:    DB    0
MODCTRL:  DB    0
GSFLAG:   DB    0
GODEST:   DW    0
LCURSOR:  DW    0
LTARGET:  DW    0
FINFAIL:  DB    0
PASS:     DB    0
EXPLICIT: DB    0
SRCOPEN:  DB    0
OUTOPEN:  DB    0
OWNED:    DB    0
EOFLAG:   DB    0
SRCIDX:   DB    0
SRCLEFT:  DB    0
LINELEN:  DB    0
RAWCHAR:  DB    0
DIGIT:    DB    0
LINSEEN:  DB    0
OUTIDX:   DB    0
OUTCHAR:  DB    0
LITLEN:   DB    0
HASH:     DW    0
HASH1:    DW    0
POS:      DW    0
SIZE1:    DW    0
NUMBER:   DW    0
STMTID:   DW    0
LASTLINE: DW    0
SRCCOUNT: DS    4
LITPTR:   DW    0
FOOTADDR: DW    0
IMGEND:   DW    0
NPHASE:   DB    0
RTDELTA:  DW    0
GODELTA:  DW    0
CTDELTA:  DW    0
RTENTW:   DW    0
APPXIT:   DW    0
ONCONT:   DW    0
XPAKIND:  DB    0
NOUTFOR:  DW    0
FORCELL:  DW    0
MODARR:   DB    0
NOUTARR:  DW    0
ARSTART:  DW    0
ARCUT:    DW    0
ARCUTB:   DB    0
XPAMODE:  DB    0
XPAEM:    DB    0
XPARN:    DB    0
XPARKND:  DB    0
XPARCEL:  DW    0
MODSTR:   DB    0
NOUTSTR:  DW    0
XPRTYPE:  DB    0
XPLASTI:  DW    0
STRCELL0: DW    0
STRCLEN:  DW    0
VCPHASE:  DB    0
XPSFS:    DB    0
XPSFBIT:  DB    0
MODVAL:   DB    0
NOUTVAL:  DW    0
NOUTDVW:  DW    0
MODDATA:  DB    0
NOUTDT:   DW    0
LASTDT:   DW    0
PRSPACE:  DW    0
CVROW:    DW    0
MODFN:    DB    0
NOUTFN:   DW    0
FNCELL:   DW    0
FNROW:    DW    0
FNPCELL:  DW    0
FNSRC:    DW    0
FNRES:    DW    0
FNMODE:   DB    0
FNPEAK:   DB    0
FNACC:    DB    0
XPSBASE:  DB    0
XPAMARK:  DB    0
MODMF:    DB    0
INSTMT:   DW    0
INNUM:    DW    0
FNKEY:    DW    0
FNKEYNS:  DB    0
NOUTMF:   DW    0
DTSRC:    DW    0
DTTEXT:   DW    0
DTSIZE:   DW    0
DTMODE:   DB    0
DTLEN:    DB    0
DTARR:    DB    0
MODIN:    DB    0
NOUTIN:   DW    0
RDMODE:   DB    0
NBASE:    DW    0
NEND:     DW    0
NNEW:     DW    0

; Development receipt: addresses the
; native build tools read. It is the
; last data in the file.

RECEIPT:
  DB "BZCM"
  DW COMEND,STKBASE,STKTOP,0,START,LINEBUF,OUTBUF,SRCBUF,CODEEND,WORKBASE
  DW NPHASE,NEND
  DW SBASE,SEND,SLIMIT
  DB "BNUM"
  DW NUBEGIN,NUEND,NUMWORK,NWBASE
  DW NPBASE,0,NMSTREAM,NMBEND
  DW NMVEND,NLPARSE,NLVALUE,NM_BYTE
  DW MODNUM,NOUTFMT,NOUTWRK,NOUTAPP
  DB "BARI"
  DW 0,0,0,0
  DW 0,0,XPPARSE,XPCEND
  DW XPEND,MODMATH,XPMAXALL,NOUTLOAD
  DW NOUTCORE,NOUTBIN,NOUTUNA,NOUTDIV
  DW NOUTOV,NOUTMW,NOUTEVL
  DW XPATOM,XPREDUCE
  DB "BINT"
  DW 0,MODARR,MODVAL,MODSTR
  DW NOUTFLO,MODDATA,MODIN,MODFN,FNACC
  DW MODMF

; The workspace must start above here.

  DS (BSSBASE-$)>>15
