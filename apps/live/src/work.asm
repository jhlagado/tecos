; Below the service, from the top down:
; the value table and the checkpoints,
; then WKSZ bytes of work. The target's
; room ends at WkBase, so the service
; file is its image alone. A program run
; there may overwrite all of it: nothing
; here outlives an entry, and each entry
; reads the project again. WorkEnd must
; be at most TblBase.

ImgEnd:
STSIZE    EQU   SYMMAX
%IF LIVEX
WKSZ      EQU   2036
CKALL     EQU   CKMAX*CKSZ
TBLSZ     EQU   SYMMAX*2+STSIZE+CKALL
TblBase   EQU   Hdr-TBLSZ

; SYMMAX words.

Vals      EQU   TblBase

; STSIZE bytes.

States    EQU   Vals+SYMMAX*2
Cks       EQU   States+STSIZE
WkBase    EQU   TblBase-WKSZ
%ENDIF
%IF SAVE
WKSZ      EQU   1908+14*256
TBLSZ     EQU   0
TblBase   EQU   Hdr
WkBase    EQU   TblBase-WKSZ-98
%ENDIF
%IF DISK
WKSZ      EQU   1908+12*256
TBLSZ     EQU   0
TblBase   EQU   Hdr
WkBase    EQU   TblBase-WKSZ

; Below the work, in pages the slot has
; and this service does not use.

CkBuf     EQU   WkBase-480
DirBuf    EQU   CkBuf-128
%ENDIF
LINEMAX   EQU   126
OUTMAX    EQU   128

; A record, a line.

LineBuf   EQU   WkBase
CcpSp     EQU   LineBuf+LINEMAX+3
StackLow  EQU   CcpSp+2
StackTop  EQU   StackLow+128

; A clipboard record.

OutBuf    EQU   StackTop
OutEnd    EQU   OutBuf+OUTMAX
OutPtr    EQU   OutEnd

; X01, X02, X03, X04.

Fcbs      EQU   OutPtr+2

; File, record, written.

CTag      EQU   Fcbs+4*FCBLEN
CNext     EQU   CTag+CACHEN*TAGSZ
CErr      EQU   CNext+1

; Records read.

CMiss     EQU   CErr+1
CBuf      EQU   CMiss+2

; From the header, in its order.

PjLen     EQU   CBuf+CACHEN*128
PjRes     EQU   PjLen+2
PjLines   EQU   PjRes+2
PjRefs    EQU   PjLines+2
PjCap     EQU   PjRefs+2
PjSyms    EQU   PjCap+2
PjFlt     EQU   PjSyms+2
PjSum     EQU   PjFlt+2
LoadEnd   EQU   PjSum+2
LsGoal    EQU   LoadEnd+2

; The next line, its offset, and its
; references.

LsLine    EQU   LsGoal+2
LsOff     EQU   LsLine+2
LsRef     EQU   LsOff+2

; Its record.

LnLen     EQU   LsRef+2
LnFlags   EQU   LnLen+1
LnSym     EQU   LnFlags+1
LnAddr    EQU   LnSym+2
RefN      EQU   LnAddr+2
RefIx     EQU   RefN+1

; 15 records.

RefBuf    EQU   RefIx+2
FmOp      EQU   RefBuf+15*8
FmGrp     EQU   FmOp+1
FmAt      EQU   FmGrp+1
FmLen     EQU   FmAt+2
FmCur0    EQU   FmLen+1
FmCur     EQU   FmCur0+1

; The encoder's.

AsSp      EQU   FmCur+1
AsAddr    EQU   AsSp+2
AsLen     EQU   AsAddr+2
AsKind    EQU   AsLen+1
AsDefK    EQU   AsKind+1
AsDefN    EQU   AsDefK+1
AsDefV    EQU   AsDefN+8
AsDefS    EQU   AsDefV+2
AsRefN    EQU   AsDefS+1

; 15 of REFSZ.

AsRefs    EQU   AsRefN+1
AsBytes   EQU   AsRefs+REFMAX*REFSZ
AsMnem    EQU   AsBytes+128
OpsAt     EQU   AsMnem+1
Op2At     EQU   OpsAt+2

; Class, keyword.

UOps      EQU   Op2At+2
Val1      EQU   UOps+4
Val2      EQU   Val1+VALSZ
PvMark    EQU   Val2+VALSZ
AsCur     EQU   PvMark+1

; 1: decimal.

VDec      EQU   AsCur+1

; Retry bits.

NoKw      EQU   VDec+1
OpHexy    EQU   NoKw+1
OpBit     EQU   OpHexy+1
TxEnd     EQU   OpBit+1
TxLen     EQU   TxEnd+2
DatNext   EQU   TxLen+2
OpDesc    EQU   DatNext+2
OpFirst   EQU   OpDesc+2
LitCl     EQU   OpFirst+1

; 12.

LitBuf    EQU   LitCl+1

; The project's.

IoFn      EQU   LitBuf+12
PjPend    EQU   IoFn+1

; 0 needs repair, 1 reconciled.
; Variable mode also uses 2 after
; a successful save on this visit.

RcOk      EQU   PjPend+1
CLast     EQU   RcOk+1
CkN       EQU   CLast+1
CkR       EQU   CkN+2
CkW       EQU   CkR+2
CkNew     EQU   CkW+2
CkVals    EQU   CkNew+2
LcLine    EQU   CkVals+1
LcLo      EQU   LcLine+2
LcHi      EQU   LcLo+2

; A checkpoint, walked to the line.

LcCur     EQU   LcHi+2
LcOff     EQU   LcCur+2
LcRef     EQU   LcOff+2

; As a checkpoint.

WkLine    EQU   LcRef+2
WkOff     EQU   WkLine+2
WkRef     EQU   WkOff+2
InName    EQU   WkRef+2
InSlot    EQU   InName+2
InTries   EQU   InSlot+2
EdFirst   EQU   InTries+2
EdRemove  EQU   EdFirst+2
EdLast    EQU   EdRemove+2
EdHas     EQU   EdLast+2
EdDefId   EQU   EdHas+1
EdAddr    EQU   EdDefId+2
BgOff     EQU   EdAddr+2
BgRef     EQU   BgOff+2
EnOff     EQU   BgRef+2
EnRef     EQU   EnOff+2
DBytes    EQU   EnRef+2
DLines    EQU   DBytes+2
DRefs     EQU   DLines+2
HasRem    EQU   DRefs+2
DefMet    EQU   HasRem+1
Plain     EQU   DefMet+1
MkSet     EQU   Plain+1
MvFile    EQU   MkSet+1
MvAt      EQU   MvFile+1
MvEnd     EQU   MvAt+2
MvD       EQU   MvEnd+2
RcN       EQU   MvD+2
RcAt      EQU   RcN+1

; The field's address.

RcSite    EQU   RcAt+2
RcFlt     EQU   RcSite+2
SvAt      EQU   RcFlt+1
SvRec     EQU   SvAt+2
TmpFcb    EQU   SvRec+2
WrFcb     EQU   TmpFcb

RenFcb    EQU   TmpFcb+FCBLEN
SvEnd     EQU   RenFcb+FCBLEN

; 8.

CpCur     EQU   SvEnd+2

; 8.

NmBuf     EQU   CpCur+8

; A made form.

FmRow     EQU   NmBuf+8
%IF LIVEX

; The LCD view.

LcdOut    EQU   FmRow+4
LcdEnd    EQU   LcdOut+2
LcdSkip   EQU   LcdEnd+2
LcdClip   EQU   LcdSkip+1

; 4 rows and a spare.

LcdMem    EQU   LcdClip+1
LcdKeys   EQU   LcdMem+100
KeyLast   EQU   LcdKeys+8
VwTop     EQU   KeyLast+1
VwSel     EQU   VwTop+2
VwHoff    EQU   VwSel+2
VwClip    EQU   VwHoff+1
VwMine    EQU   VwClip+1
VwR       EQU   VwMine+1

; Draws.

VwN       EQU   VwR+1
VwCnt     EQU   VwN+2

; Editing.

VwEd      EQU   VwCnt+2
VwUp      EQU   VwEd+1
VwCurR    EQU   VwUp+1
VwMsgOn   EQU   VwCurR+1

; Decimal data.

VwDec     EQU   VwMsgOn+1

; The mark, if on.

VwMkOn    EQU   VwDec+1
VwMark    EQU   VwMkOn+1

; The clipboard.

ClRec     EQU   VwMark+2
ClOff     EQU   ClRec+2
ClDec     EQU   ClOff+1
ClErr     EQU   ClDec+1

; 1 names, 2 opcodes

CpOn      EQU   ClErr+1
CpStart   EQU   CpOn+1
CpLen     EQU   CpStart+1

; 8.

CpTyped   EQU   CpLen+1

; Found.

FdId      EQU   CpTyped+8

; 20.

VwMsg     EQU   FdId+2
EdLen     EQU   VwMsg+20
EdCur     EQU   EdLen+1
EdScr     EQU   EdCur+1

; TEXTMAX.

EdBuf     EQU   EdScr+1
WorkEnd   EQU   EdBuf+80
%ENDIF
%IF SAVE

; The disk service needs no listing
; or drafts.

VwEd      EQU   FmRow+4

; No display mode in the disk service.
; The last record ends at TblBase.

WVars     EQU   VwEd+1
WLabN     EQU   WVars+0
WLabId    EQU   WVars+2
WSp       EQU   WVars+4
WGlobals  EQU   WVars+6
WNames    EQU   WVars+8
WFrom     EQU   WVars+10
WLeft     EQU   WVars+12
WHigh     EQU   WVars+14
WAt       EQU   WVars+15
WHave     EQU   WVars+17
WSize     EQU   WVars+18
WBank     EQU   WVars+20
WStart    EQU   WVars+21
WPage     EQU   WVars+23
WLast     EQU   WVars+24
WSince    EQU   WVars+26
WOrdinal  EQU   WVars+27
WBase     EQU   WVars+29
WFile     EQU   WVars+31
WMark     EQU   WVars+33
WPC       EQU   WVars+35
WLine     EQU   WVars+37
WKey      EQU   WVars+39
WKind     EQU   WVars+41
WCount    EQU   WVars+42
WTag      EQU   WVars+44
WFlags    EQU   WVars+46
WLen      EQU   WVars+47
WCode     EQU   WVars+48
WWait     EQU   WVars+52
WRefId    EQU   WVars+68
WSrc      EQU   WVars+70
WNext1    EQU   WVars+72
WKept     EQU   WVars+74
WNewG     EQU   WVars+76
WOldN     EQU   WVars+78
WPRec     EQU   WVars+80
WPAt      EQU   WVars+82
WUsed     EQU   WVars+84
WSpelt    EQU   WVars+86
WTwin     EQU   WVars+94
WTop      EQU   WVars+96
NmRec     EQU   WVars+98
RamFast   EQU   NmRec+128
WorkEnd   EQU   RamFast+14*256
%ENDIF
%IF DISK

; The disk service needs no listing
; or drafts.

VwEd      EQU   FmRow+4

; No display mode in the disk service.
; The last record ends at TblBase.

NmRec     EQU   VwEd+1
RamFast   EQU   NmRec+128
WorkEnd   EQU   RamFast+12*256
%ENDIF

XTRA      EQU   0
