; The compiler's workspace: a chain of
; EQUs from WORKBASE, in the zero-filled
; memory at BSSBASE that start clears.
; BAZC.ASM includes this file before the
; code, so that TAS knows each address
; when the code first uses it and keeps
; no pending reference for it. The
; message lengths, which follow their
; messages, stay in DATA.ASM.

; The compiler's state, every byte of
; which starts at zero. It begins after
; DEFTAB, the default kinds of the 26
; letters. A MOD byte selects a runtime
; module or group, and a NOUT word holds
; the address it is given in the
; program. MODMATH's bits are listed at
; ModTab. XPMAXALL is the deepest
; expression's slot count and NOUTEVL
; the slot arena's address.

WORKBASE  EQU   DEFTAB+26
MODMATH   EQU   WORKBASE
XPMAXALL  EQU   MODMATH+1
NOUTLOAD  EQU   XPMAXALL+1
NOUTCORE  EQU   NOUTLOAD+2
NOUTBIN   EQU   NOUTCORE+2
NOUTUNA   EQU   NOUTBIN+2
NOUTFLO   EQU   NOUTUNA+2
NOUTDIV   EQU   NOUTFLO+2
NOUTOV    EQU   NOUTDIV+2
NOUTMW    EQU   NOUTOV+2
NOUTEVL   EQU   NOUTMW+2

; The numeric error hook's line load,
; then the expression parser's source,
; target and progress.

NERRCOD   EQU   NOUTEVL+2
NERRLIN   EQU   NERRCOD+1
XPSOURCE  EQU   NERRLIN+2
XPTARGET  EQU   XPSOURCE+2
XPTAIL    EQU   XPTARGET+2
XPREST    EQU   XPTAIL+2
XPCALLST  EQU   XPREST+1
XPGOP     EQU   XPCALLST+1
XPVALADR  EQU   XPGOP+1
XPRIGHT   EQU   XPVALADR+2

; Assignment and number display: the
; kinds of a target and of its value,
; a literal's sign, and the display,
; error hook and maths helper state.

MODNUM    EQU   XPRIGHT+2
TARGTYPE  EQU   MODNUM+1
RHSTYPE   EQU   TARGTYPE+1
NSIGN     EQU   RHSTYPE+1
NUNARY    EQU   NSIGN+1
NOUTERR   EQU   NUNARY+1
NOUTWID   EQU   NOUTERR+2
NOUTFMT   EQU   NOUTWID+2
NOUTWRK   EQU   NOUTFMT+2
NOUTAPP   EQU   NOUTWRK+2
NOUTCMP   EQU   NOUTAPP+2
NOUTI16   EQU   NOUTCMP+2
NOUTLOG   EQU   NOUTI16+2
NOUTLW    EQU   NOUTLOG+2
XPHELP    EQU   NOUTLW+2
XPHSEL    EQU   XPHELP+2
NVALADR   EQU   XPHSEL+1
NERRTXT   EQU   NVALADR+2
NERRADR   EQU   NERRTXT+2
NERRLEN   EQU   NERRADR+2
NWDELTA   EQU   NERRLEN+1

; NDELTAS holds up to seven class
; deltas for one module's fixups.
; CVPACK is the eight-byte symbol packet
; the binding routines search with and
; CVITER their sweep's cursor. Then the
; cells an assignment copies between.

NDELTAS   EQU   NWDELTA+2
CVITER    EQU   NDELTAS+14
CVPACK    EQU   CVITER+2
TARGCELL  EQU   CVPACK+8
SRCCELL   EQU   TARGCELL+2
STRADDR   EQU   SRCCELL+2

; Transfers and the line table: the
; transfer and control modules' flags,
; GOTO or GOSUB and its target, then
; the line table's cursor and the line
; looked up.

MODGO     EQU   STRADDR+2
MODCTRL   EQU   MODGO+1
GSFLAG    EQU   MODCTRL+1
GODEST    EQU   GSFLAG+1
LCURSOR   EQU   GODEST+2
LTARGET   EQU   LCURSOR+2

; The passes and the files: which pass
; runs, which files are open or ours,
; and the source and output records'
; cursors.

FINFAIL   EQU   LTARGET+2
PASS      EQU   FINFAIL+1
EXPLICIT  EQU   PASS+1
SRCOPEN   EQU   EXPLICIT+1
OUTOPEN   EQU   SRCOPEN+1
OWNED     EQU   OUTOPEN+1
EOFLAG    EQU   OWNED+1
SRCIDX    EQU   EOFLAG+1
SRCLEFT   EQU   SRCIDX+1
LINELEN   EQU   SRCLEFT+1
RAWCHAR   EQU   LINELEN+1
DIGIT     EQU   RAWCHAR+1
LINSEEN   EQU   DIGIT+1
OUTIDX    EQU   LINSEEN+1
OUTCHAR   EQU   OUTIDX+1

; The scan: the literal in hand, the
; source CRC and image size both passes
; must agree on, POS, the line and
; statement being compiled and the
; source's byte count.

LITLEN    EQU   OUTCHAR+1
HASH      EQU   LITLEN+1
HASH1     EQU   HASH+2
POS       EQU   HASH1+2
SIZE1     EQU   POS+2
NUMBER    EQU   SIZE1+2
STMTID    EQU   NUMBER+2
LASTLINE  EQU   STMTID+2
SRCCOUNT  EQU   LASTLINE+2
LITPTR    EQU   SRCCOUNT+4

; The image's end and footer, the
; memory phase for the build tools, the
; console, transfer and control deltas
; and the program's exits.

FOOTADDR  EQU   LITPTR+2
IMGEND    EQU   FOOTADDR+2
NPHASE    EQU   IMGEND+2
RTDELTA   EQU   NPHASE+1
GODELTA   EQU   RTDELTA+2
CTDELTA   EQU   GODELTA+2
RTENTW    EQU   CTDELTA+2
APPXIT    EQU   RTENTW+2
ONCONT    EQU   APPXIT+2

; FOR, arrays and strings, with the
; expression parser's array state.
; STRCELL0 and STRCLEN give the string
; collector the string cells' address
; and size.

XPAKIND   EQU   ONCONT+2
NOUTFOR   EQU   XPAKIND+1
FORCELL   EQU   NOUTFOR+2
MODARR    EQU   FORCELL+2
NOUTARR   EQU   MODARR+1
ARSTART   EQU   NOUTARR+2
ARCUT     EQU   ARSTART+2
ARCUTB    EQU   ARCUT+2
XPAMODE   EQU   ARCUTB+1
XPAEM     EQU   XPAMODE+1
XPARN     EQU   XPAEM+1
XPARKND   EQU   XPARN+1
XPARCEL   EQU   XPARKND+1
MODSTR    EQU   XPARCEL+2
NOUTSTR   EQU   MODSTR+1
XPRTYPE   EQU   NOUTSTR+2
XPLASTI   EQU   XPRTYPE+1
STRCELL0  EQU   XPLASTI+2
STRCLEN   EQU   STRCELL0+2
VCPHASE   EQU   STRCLEN+2

; String functions, the decimal parser,
; DATA, and DEF FN with the symbol row
; its function or INPUT uses.

XPSFS     EQU   VCPHASE+1
XPSFBIT   EQU   XPSFS+1
MODVAL    EQU   XPSFBIT+1
NOUTVAL   EQU   MODVAL+1
NOUTDVW   EQU   NOUTVAL+2
MODDATA   EQU   NOUTDVW+2
NOUTDT    EQU   MODDATA+1
LASTDT    EQU   NOUTDT+2
PRSPACE   EQU   LASTDT+2
CVROW     EQU   PRSPACE+2
MODFN     EQU   CVROW+2
NOUTFN    EQU   MODFN+1
FNCELL    EQU   NOUTFN+2
FNROW     EQU   FNCELL+2
FNPCELL   EQU   FNROW+2
FNSRC     EQU   FNPCELL+2
FNRES     EQU   FNSRC+2
FNMODE    EQU   FNRES+2
FNPEAK    EQU   FNMODE+1
FNACC     EQU   FNPEAK+1
XPSBASE   EQU   FNACC+1
XPAMARK   EQU   XPSBASE+1

; Maths functions, INPUT, and the DATA
; items being compiled.

MODMF     EQU   XPAMARK+1
INSTMT    EQU   MODMF+1
INNUM     EQU   INSTMT+2
FNKEY     EQU   INNUM+2
FNKEYNS   EQU   FNKEY+2
NOUTMF    EQU   FNKEYNS+1
DTSRC     EQU   NOUTMF+2
DTTEXT    EQU   DTSRC+2
DTSIZE    EQU   DTTEXT+2
DTMODE    EQU   DTSIZE+2
DTLEN     EQU   DTMODE+1
DTARR     EQU   DTLEN+1
MODIN     EQU   DTARR+1
NOUTIN    EQU   MODIN+1
RDMODE    EQU   NOUTIN+2

; The line table's top, low end and next
; entry, a source cut, then the library
; record and position libByte reads.

NBASE     EQU   RDMODE+1
NEND      EQU   NBASE+2
NNEW      EQU   NEND+2
PTCUT     EQU   NNEW+2
LIBREC    EQU   PTCUT+2
LIBPOS    EQU   LIBREC+1
LIBLEN    EQU   LIBPOS+2

; Physical lines for diagnostics, the
; TED.ERR record kept, and the final
; COM and its backup.

NLCOUNT   EQU   LIBLEN+2
PHYSLN    EQU   NLCOUNT+2
ERRLEN    EQU   PHYSLN+2
ERRQT     EQU   ERRLEN+1
LASTCR    EQU   ERRQT+1
FINEXIST  EQU   LASTCR+1
BAKOWN    EQU   FINEXIST+1
BAKNAME   EQU   BAKOWN+1

; The disk records moved, which turns
; the progress mark.

TICKS     EQU   BAKNAME+12

; The stack, which start does not clear.
; BSSLEN is the part it does.

CALLON    EQU   TICKS+1
CSBASE    EQU   CALLON+1
CLCELL    EQU   CSBASE+2
CLNUM     EQU   CLCELL+2
CLENT     EQU   CLNUM+1
CLMASK    EQU   CLENT+1
CLNADR    EQU   CLMASK+1
CLXPR     EQU   CLNADR+1
CLROFF    EQU   CLXPR+1
CLRKND    EQU   CLROFF+1
CLANAME   EQU   CLRKND+1
CLAKIND   EQU   CLANAME+2
CLATAB    EQU   CLAKIND+1
VPFLAG    EQU   CLATAB+12
VPDONE    EQU   VPFLAG+1
INTT      EQU   VPDONE+1
INTA      EQU   INTT+8
INTB      EQU   INTA+8
INTV      EQU   INTB+8
INTOP     EQU   INTV+8
MODIDIV   EQU   INTOP+1
MODRND    EQU   MODIDIV+1
NOUTRND   EQU   MODRND+1
MODWORD   EQU   NOUTRND+2
NOUTWRD   EQU   MODWORD+1
XPKEEPW   EQU   NOUTWRD+2

; The integer printer, INTPRT.ASM: its
; flag and its address.

MODIPR    EQU   XPKEEPW+1
NOUTIPR   EQU   MODIPR+1

; Range analysis, RANGE.ASM and
; RGEMIT.ASM: RGON is nonzero while the
; parser records, RGCOUNT counts the
; records in RGRECS, three bytes each,
; and RGFACT holds a two-byte
; descriptor for each. RGSTART is where
; each step's value starts. RGA and RGB
; are two ranges, each a low and a high
; 32-bit bound. The rest is scratch.

RG_MAX    EQU   16
RGON      EQU   NOUTIPR+2
RGCOUNT   EQU   RGON+1
RGPOS     EQU   RGCOUNT+1
RGI       EQU   RGPOS+1
RGLIVE    EQU   RGI+1
RGCHKS    EQU   RGLIVE+1
RGPOW     EQU   RGCHKS+1
RGOPER    EQU   RGPOW+1
RGK       EQU   RGOPER+1
RGSG      EQU   RGK+1
RGC       EQU   RGSG+1
RGRECS    EQU   RGC+2
RGFACT    EQU   RGRECS+3*RG_MAX
RGSTART   EQU   RGFACT+2*RG_MAX
RGW       EQU   RGSTART+RG_MAX
RGNEW     EQU   RGW+12
RGA       EQU   RGNEW+6
RGB       EQU   RGA+8
RGT       EQU   RGB+8
RGP       EQU   RGT+4
RGM       EQU   RGP+4

; RGPAR holds each step's parent, RGCOND
; is nonzero for an IF's condition, and
; RGF is its false branch's address.

RGPAR     EQU   RGM+4
RGCOND    EQU   RGPAR+RG_MAX
RGF       EQU   RGCOND+1

; PCTX is how PIPE.ASM's value is used,
; and RGPOOL the f32 bytes of up to
; eight literals that are not words.

PCTX      EQU   RGF+2
RGPOOL    EQU   PCTX+1
STKBASE   EQU   RGPOOL+32

; The compiler's stack: 256 bytes. The
; native qualification's deepest use is
; 54, since the expression parser keeps
; its own operator stack.

STKTOP    EQU   STKBASE+256
COMEND    EQU   STKTOP
BSSLEN    EQU   STKBASE-BSSBASE
