; Baza's constant data and the layout of
; its workspace. BAZC.ASM includes this
; file last, so CodeEnd ends the code
; and the constants below follow it in
; BAZC.COM. The compiler's state is a
; chain of EQUs from WORKBASE, in the
; zero-filled workspace at BSSBASE that
; start clears, so none of it is in the
; file. The 768-byte stack follows it,
; and COMEND, its top, is the end of
; everything the compiler occupies.

CodeEnd:

; File types and names, in FCB form
; with no drive byte. BAS is the default
; source type and COM the output's.
; makeTemp steps TempName's six digits
; until the name is free. Magic begins
; every generated program's footer.

BasType:  DB    "BAS"
ComType:  DB    "COM"
TempName: DB    "BZ000000$$$"
Magic:    DB    "BZ01"

; The RST image: a JP for each of RST 1
; to RST 5, at 0008h to 0028h, to emit,
; wordOut, emits, spaces and ldHlw. RST
; 6 is left to the debugger, so emitW
; is a CALL. rstSwap exchanges the five
; with the vectors, so while the
; compiler runs this image holds the
; old ones, and finish swaps them back.

RstImg:   DB    $C3
          DW    emit
          DB    $C3
          DW    wordOut
          DB    $C3
          DW    emits
          DB    $C3
          DW    spaces
          DB    $C3
          DW    ldHlw

; Each "$" message is printed by BDOS
; function 9. MEMLEN is
; the TPA message without its "$", the
; record TED.ERR receives.

OkMsg:    DB    "COM written",13,10,"$"
UseMsg:   DB    "Usage: BAZC [d:]name",13,10,"$"
MemMsg:   DB    "TPA too small",13,10,"$"
MEMLEN    EQU   $-MemMsg-1

; The backup's type while an old COM is
; replaced, and CP/M's default FCB and
; record buffer, which the TED.ERR
; code uses.

BakType:  DB    "$$B"
DEFFCB    EQU   $5C
DEFDMA    EQU   $80

; The compiler's own failures and the
; warnings for a close that fails.

ExistMsg: DB    "Output is read-only",13,10,"$"
IoMsg:    DB    "File I/O failed",13,10,"$"
ChngMsg:  DB    "Source changed",13,10,"$"
CapMsg:   DB    "Capacity exceeded",13,10,"$"
BadMsg:   DB    "Invalid source byte",13,10,"$"
OrdMsg:   DB    "Line numbers must"
          DB    " ascend",13,10,"$"
SliceMsg: DB    "Not implemented",13,10,"$"
TempMsg:  DB    "Temporary retained: $"
FinWarn:  DB    "Final$"
SrcWarn:  DB    "Source$"
OutWarn:  DB    "Temporary$"
CloseF:   DB    " close failed"
          DB    13,10,"$"
EndMsg:   DB    13,10,"$"

; ErpTail follows the line number in a
; TED.ERR record: column 1, then the
; message. Tedses and TedErr are
; TED's session and error files, as a
; drive byte and an 8.3 name.

ErpTail:  DB    ":1: $"
Tedses:   DB    0,"TED     SES"
TedErr:   DB    0,"TED     ERR"

; ModTab lists the optional runtime
; modules and work areas, in the order
; they follow the application. mlRun
; lays them out and mpRun emits them.
; A record is:
;   DW the MOD byte that selects it
;   DB a mask: it is selected when that
;      byte AND the mask is not zero
;   DW the NOUT word that gets its
;      address in the program
;   DW its BAZC.RTL directory entry, or
;      8000h plus the size of a work
;      area, which is zeroed instead
;   DB the count of its classes, then
;      each class's MclTab number, in
;      the order its fixups use them
; A zero word ends the table.
; MODMATH's bits are 1 the binary core,
; 2 unary, 4 the slot arena, 8 floor,
; 16 compare, 32 logic, 64 the 16-bit
; conversions and 128 FOR.

ModTab:
  DW MODMATH     ; the loader, for any
  DB $FF         ; maths at all
  DW NOUTLOAD,RL_AL
  DB 1,1         ; quantity hook
  DW MODMATH     ; unary operators
  DB 2
  DW NOUTUNA,RL_AU
  DB 2,0,1       ; loader, quantity
  DW MODMATH     ; the arithmetic core
  DB 1
  DW NOUTCORE,RL_AC

; Itself, its work area and the
; division and overflow hooks.

  DB 4,2,3,4,5
  DW MODMATH     ; binary operators
  DB 1
  DW NOUTBIN,RL_AB
  DB 3,0,2,1     ; loader, core, hook
  DW MODMATH     ; the core's 24-byte
  DB 1           ; work area
  DW NOUTMW,24+$8000
  DB 0
  DW MODMATH     ; floor
  DB 8
  DW NOUTFLO,RL_IF
  DB 2,6,1       ; itself, quantity
  DW MODMATH     ; comparison
  DB 16
  DW NOUTCMP,RL_CM
  DB 3,7,0,1     ; itself, loader, hook
  DW MODMATH     ; 16-bit conversions,
  DB 96          ; for logic as well
  DW NOUTI16,RL_I6
  DB 4,8,6,1,12  ; and the console
  DW MODMATH     ; logic
  DB 32
  DW NOUTLOG,RL_LG

; Itself, conversions, its work area
; and the quantity hook.

  DB 4,9,8,10,1
  DW MODMATH     ; logic's 4-byte
  DB 32          ; work area
  DW NOUTLW,4+$8000
  DB 0
  DW MODMATH     ; FOR and NEXT
  DB 128
  DW NOUTFOR,RL_FR

; Itself, console, transfer, control,
; binary, compare and conversions.

  DB 7,11,12,13,14,15,7,8
  DW MODARR      ; arrays: console,
  DB $FF         ; transfer, conversions
  DW NOUTARR,RL_AR
  DB 4,16,12,13,8
  DW MODSTR      ; strings
  DB $FF
  DW NOUTSTR,RL_SR
  DB 3,17,12,13  ; console, transfer
  DW MODVAL      ; the decimal parser
  DB $FF         ; and its work area
  DW NOUTVAL,RL_DV
  DB 4,18,19,12,13
  DW MODVAL      ; the parser's 400
  DB $FF         ; bytes of work area
  DW NOUTDVW,400+$8000
  DB 0
  DW MODDATA     ; READ and DATA
  DB $FF
  DW NOUTDT,RL_DT
  DB 3,20,12,13
  DW MODIN       ; numeric INPUT
  DB 1
  DW NOUTIN,RL_IN

; Itself, console, transfer, strings
; and the decimal parser.

  DB 5,21,12,13,17,18
  DW MODIN       ; string INPUT and GET
  DB 2
  DW NOUTIN,RL_IS
  DB 4,21,12,13,17
  DW MODFN       ; DEF FN calls
  DB $FF
  DW NOUTFN,RL_FN
  DB 3,22,12,13
  DW MODMF       ; maths functions
  DB $FF
  DW NOUTMF,RL_MF

; Itself, console, transfer, binary,
; floor and conversions.

  DB 6,23,12,13,15,6,8
  DW MODRND      ; RND without trig/log
  DB $FF
  DW NOUTRND,RL_RN
  DB 4,24,12,15,6
  DW MODWORD     ; integer values
  DB $FF
  DW NOUTWRD,RL_WD

; Itself, console, binary, unary,
; compare, logic and conversions.

  DB 7,26,12,15,25,7,9,8
  DW 0           ; the table's end

; MclTab has one record per relocation
; class, numbered from 0 in this order:
; DW the word that holds where that code
; lies in the program, then DW the
; address the library assembled it at.
; mClass gives their difference, which
; a fixup of that class adds. Classes
; 12 to 14, the console, transfer and
; control modules, hold the delta
; itself, so their base is 0. NDELTAS
; has room for seven deltas, so no
; ModTab record lists more classes.

MclTab:
  DW NOUTLOAD,CB_LOAD
  DW NOUTERR,CB_QTY
  DW NOUTCORE,CB_CORE
  DW NOUTMW,CB_WORK
  DW NOUTDIV,CB_DIV
  DW NOUTOV,CB_OV
  DW NOUTFLO,CB_FLOOR
  DW NOUTCMP,CB_CMP
  DW NOUTI16,CB_I16
  DW NOUTLOG,CB_LOG
  DW NOUTLW,CB_LWORK
  DW NOUTFOR,CB_FOR
  DW RTDELTA,0
  DW GODELTA,0
  DW CTDELTA,0
  DW NOUTBIN,CB_BIN
  DW NOUTARR,CB_ARR
  DW NOUTSTR,CB_STR
  DW NOUTVAL,CB_DEC
  DW NOUTDVW,CB_DWORK
  DW NOUTDT,CB_DT
  DW NOUTIN,CB_IN
  DW NOUTFN,CB_FN
  DW NOUTMF,CB_MF
  DW NOUTRND,CB_RND
  DW NOUTUNA,CB_UNA
  DW NOUTWRD,CB_WRD

; The reference's error texts, which
; compile-time errors print and the
; generated error hooks carry. Each is
; stored without the " error IN " that
; ends them all, which ErrIn holds
; once. Each LEN is the whole text's
; length, ErrIn's included.

ErrIn:    DB    " ERROR IN "
ERRINLEN  EQU   $-ErrIn
CsynMsg:  DB    "?SYNTAX"
CSYNLEN   EQU   $-CsynMsg+ERRINLEN
CundMsg:  DB    "?UNDEF'D STATEMENT"
CUNDLEN   EQU   $-CundMsg+ERRINLEN
NiqMsg:   DB    "?ILLEGAL QUANTITY"
NIQLEN    EQU   $-NiqMsg+ERRINLEN
NovMsg:   DB    "?OVERFLOW"
NOVLEN    EQU   $-NovMsg+ERRINLEN
CufMsg:   DB    "?UNDEF'D FUNCTION"
CUFLEN    EQU   $-CufMsg+ERRINLEN
NtyMsg:   DB    "?TYPE MISMATCH"
NTYLEN    EQU   $-NtyMsg+ERRINLEN
NDivMsg:  DB    "?DIVISION BY ZERO"
NDIVLEN   EQU   $-NDivMsg+ERRINLEN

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

; Range analysis: RNGSTEP is zero, or
; the step of RngShape a recording
; parse has reached, from 1. RNGNAME
; is the recorded integer scalar's
; source, bound only once admitted.

RNGSTEP   EQU   XPKEEPW+1
RNGNAME   EQU   RNGSTEP+1
STKBASE   EQU   RNGNAME+2
STKTOP    EQU   STKBASE+768
COMEND    EQU   STKTOP
BSSLEN    EQU   STKBASE-BSSBASE

; Ensure the executable fits below
; the workspace. The receipt follows
; this guard and is never executed.

  DS (BSSBASE-$)>>15

; The receipt: addresses the native
; build tools read from a probe build,
; which sets RECEIPTS. It is the last
; data, so BAZC.COM, built without it,
; has the same addresses.

%IF RECEIPTS
Receipt:
  DB "BZCM"
  DW COMEND,STKBASE,STKTOP,0,start,LINEBUF,OUTBUF,SRCBUF,CodeEnd,WORKBASE
  DW NPHASE,NEND
  DW SBase,Send,SLimit
  DB "BNUM"
  DW NuBegin,NuEnd,NUMWORK,NwBase
  DW NpBase,0,nmStream,NmBEnd
  DW NmVEnd,nlParse,NlValue,nm_Byte
  DW MODNUM,NOUTFMT,NOUTWRK,NOUTAPP
  DB "BARI"
  DW 0,0,0,0
  DW 0,0,xpParse,XpCEnd
  DW XPEND,MODMATH,XPMAXALL,NOUTLOAD
  DW NOUTCORE,NOUTBIN,NOUTUNA,NOUTDIV
  DW NOUTOV,NOUTMW,NOUTEVL
  DW xpAtom,xpReduce
  DB "BINT"
  DW 0,MODARR,MODVAL,MODSTR
  DW NOUTFLO,MODDATA,MODIN,MODFN,FNACC
  DW MODMF,MODRND,MODWORD
%ENDIF
