; Memory partition for the native CP/M
; editor. The code, workspace, shadow
; screens and text base are fixed. The
; BDOS address in the word at $0006 is
; the exclusive top of the private
; stack. The text arena ends where the
; stack begins.

; EditorCodeBase

CODEBASE  EQU   $0100

; EditorCodeLimit

CODLIM    EQU   $2400

; EditorWorkspaceBase

WORBAS    EQU   $2400

; EditorWorkspaceLimit

WORLIM    EQU   $2684

; EditorStackSize

STASIZ    EQU   256

; EditorTextMinimum: the arena holds the
; pieces and the page slots before any
; added text.

TEXMIN    EQU   PDFIX+1024

; Supported screen sizes. Selected sizes
; outside them are clamped.
; EditorMinimumColumns

MINCOL    EQU   20

; EditorMaximumColumns

MAXCOL    EQU   80

; EditorMinimumRows

MINROW    EQU   4

; EditorMaximumRows

MAXROW    EQU   24

; The wanted and shown screens, MAXCOL
; cells a row (the row arithmetic in
; trmWad assumes 80), one
; written-since-flush flag per row, and
; the shadow screen's state, which does
; not fit the fixed workspace.
; EditorScreenWant. The document code
; follows the workspace, so the screens
; come after it.

ScrWan    EQU   WORLIM+PDSIZE

; EditorScreenDirty

ScrDir    EQU   ScrWan+2*MAXCOL*MAXROW

; 1 while presentation output goes
; through the shadow screen.
; EditorTerminalShadow

TrmSha    EQU   ScrDir+MAXROW

; Where the presentation's output cursor
; is, and its attribute.
; EditorTerminalRow

TrmRow    EQU   TrmSha+1

; EditorTerminalColumn

TrmCol    EQU   TrmRow+1

; EditorTerminalAttr

TrmAtt    EQU   TrmCol+1

; EditorTerminalEscape

TrmEsc    EQU   TrmAtt+1

; EditorTerminalParameter

TrmPar    EQU   TrmEsc+1

; EditorTerminalSecond

TrmPa2    EQU   TrmPar+1

; Where the terminal's cursor is, and
; its attribute.
; EditorPhysicalRow

PhyRow    EQU   TrmPa2+1

; EditorPhysicalColumn

PhyCol    EQU   PhyRow+1

; EditorPhysicalAttribute

PhyAtt    EQU   PhyCol+1

; Bytes from TerminalRow to
; PhysicalAttribute, cleared when the
; shadow starts.
; EditorTerminalStateBytes

TRMSTAN   EQU   9

; Row flush scratch: the row, its wanted
; cells, the first differing cell, one
; past the last, the send limit and one
; past the last kept cell.
; EditorTerminalFlushRowIndex

TrmFr     EQU   PhyAtt+1

; EditorTerminalWantPointer

TrmWp     EQU   TrmFr+1

; EditorTerminalFirstCell

TrmFc     EQU   TrmWp+2

; EditorTerminalLastLimit

TrmLl     EQU   TrmFc+1

; EditorTerminalSendLimit

TrmKk     EQU   TrmLl+1

; EditorTerminalKeepLimit

TrmKb     EQU   TrmKk+1

; 1 when the terminal is Tecos's video
; console, which inserts and deletes
; characters (ESC [ @ and ESC [ P).
; EditorTerminalInsertDelete

TrmIch    EQU   TrmKb+1

; Registers kept across a direct console
; write, off the stack, so the flush
; stays within the stack the rest of the
; editor needs.
; EditorTerminalSave

TrmSav    EQU   TrmIch+1

; M or L when the presenter moved the
; text up or down a line and the flush
; should move the terminal's rows
; without comparing; 0 otherwise.
; EditorTerminalMoveHint

TrmHint   EQU   TrmSav+6

; Which buffer row holds each screen
; row: want rows use slots 0-23 and
; shown rows 24-47, MAXCOL cells each
; from ScrWan. A scroll rotates entries
; instead of copying rows. The shown map
; must follow the want map.
; EditorTerminalWantMap

TrmWmap   EQU   TrmHint+1

; EditorTerminalShownMap

TrmSmap   EQU   TrmWmap+MAXROW

; The wanted cell the next character
; goes to, valid while TrmPv is 1.
; EditorTerminalPointer

TrmPtr    EQU   TrmSmap+MAXROW

; EditorTerminalPointerValid

TrmPv     EQU   TrmPtr+2

; The shown row being flushed.
; EditorTerminalShownPointer

TrmSp     EQU   TrmPv+1

; EditorTextBase

TEXTBASE  EQU   TrmSp+2

; Lowest BDOS address that leaves the
; minimum arena below the private stack.
; EditorMinimumTop

MINTOP    EQU   TEXTBASE+TEXMIN+STASIZ

; EditorConfigProbe

CFGPRO    EQU   1

; EditorFcb

Fcb       EQU   WORBAS

; EditorTransactionFcb

TraFcb    EQU   Fcb+36

; EditorDma

Dma       EQU   TraFcb+36

; EditorLength

Length    EQU   Dma+128

; EditorCursor

Cursor    EQU   Length+2

; EditorTop

Top       EQU   Cursor+2

; EditorHorizontal

Hor       EQU   Top+2

; EditorDesiredColumn

DesCol    EQU   Hor+2

; EditorFlags

Flags     EQU   DesCol+2

; EditorStatus

Status    EQU   Flags+1

; Loading and interactive search never
; overlap. A successful load has already
; reduced the pending-CR state to zero,
; which also resets the committed query.
; EditorLoadPendingCr

LoaPenCr  EQU   Status+1

; EditorQueryLength

QueLen    EQU   LoaPenCr

; EditorQueryBuffer

QueBuf    EQU   QueLen+1

; EditorQueryCapacity

QUECAP    EQU   64

; EditorSaveState

SavSta    EQU   QueBuf+QUECAP

; EditorScratchA

ScratchA  EQU   SavSta+1

; EditorScratchB

ScratchB  EQU   ScratchA+2

; EditorScratchC

ScratchC  EQU   ScratchB+2

; EditorRenderPointer

RenPoi    EQU   ScratchC+2

; EditorRenderColumn

RenCol    EQU   RenPoi+2

; EditorRenderCount

RenCou    EQU   RenCol+2

; EditorCursorScreenRow

CurScrRo  EQU   RenCou+2

; EditorCursorScreenColumn

CurScrCo  EQU   CurScrRo+1

; Visual columns need 19 bits for a
; tab-only arena that reaches $FFFF.
; Keep low words in their existing
; slots. Byte offsets remain 16-bit.
; EditorHorizontalHigh

HorHig    EQU   CurScrCo+1

; EditorDesiredColumnHigh

DesColHi  EQU   HorHig+1

; EditorRenderColumnHigh

RenColHi  EQU   DesColHi+1

; EditorColumnHigh

ColHig    EQU   RenColHi+1

; EditorTargetColumnHigh

TarColHi  EQU   ColHig+1

; EditorLegacyWorkspaceEnd

LegWorEn  EQU   TarColHi+1

; Document-owned request, result and
; scratch. No session scratch
; is borrowed.
; EditorDocumentStart

DocSta    EQU   LegWorEn

; EditorDocumentRemove

DocRem    EQU   DocSta+2

; EditorDocumentInput

DocInp    EQU   DocRem+2

; EditorDocumentInsert

DocIns    EQU   DocInp+2

; EditorDocChangeStart

DocChaSt  EQU   DocIns+2

; EditorDocChangeRemoved

DocChaRe  EQU   DocChaSt+2

; EditorDocChangeInserted

DocChaIn  EQU   DocChaRe+2

; EditorDocChangeFlags

DocChaFl  EQU   DocChaIn+2

; EditorDocumentEnd

DocEnd    EQU   DocChaFl+1

; EditorDocumentNewLength

DocNewLe  EQU   DocEnd+2

; EditorDocumentTail

DocTai    EQU   DocNewLe+2

; EditorDocumentWorkFlags

DocWorFl  EQU   DocTai+2

; EditorDocumentRangeOffset

DocRanOf  EQU   DocWorFl+1

; EditorDocumentRangeTarget

DocRanTa  EQU   DocRanOf+2

; EditorDocumentRangeCount

DocRanCo  EQU   DocRanTa+2

; EditorDocumentMatchOffset

DocMatOf  EQU   DocRanCo+2

; EditorDocumentMatchInput

DocMatIn  EQU   DocMatOf+2

; EditorDocumentMatchCount

DocMatCo  EQU   DocMatIn+2

; Arena-relative gap bounds: [GapStart,
; GapEnd) is unused storage.
; EditorDocumentGapStart

DocGapSt  EQU   DocMatCo+1

; EditorDocumentGapEnd

DocGapEn  EQU   DocGapSt+2

; EditorDocumentPendingChanges

DocPenCh  EQU   DocGapEn+2

; Arena limit and capacity derived from
; the BDOS address at entry.
; EditorTextLimit

TexLim    EQU   DocPenCh+1

; EditorTextCapacity

TexCap    EQU   TexLim+2

; EditorDocumentWorkspaceEnd

DocWorEn  EQU   TexCap+2

; EditorDocumentErrorRange

DOCERRRA  EQU   1

; EditorDocumentErrorText

DOCERRTE  EQU   2

; EditorDocumentErrorCapacity

DOCERRCA  EQU   3

; EditorDocumentErrorAlias

DOCERRAL  EQU   4

; EditorSessionOpcode

SesOpc    EQU   DocWorEn

; EditorSessionByte

SesByt    EQU   SesOpc+1

; EditorSessionOldCursor

SesOldCu  EQU   SesByt+1

; EditorSessionOldFlags

SesOldFl  EQU   SesOldCu+2

; EditorSessionOldStatus

SesOldSt  EQU   SesOldFl+1

; EditorSessionOutcome

SesOut    EQU   SesOldSt+1

; EditorSessionResultFlags

SesResFl  EQU   SesOut+1

; EditorSessionWorkspaceEnd

SesWorEn  EQU   SesResFl+1

; Bounded viewport cache. No scratch
; here is shared with prompts or BDOS.
; EditorLayoutBoundaries

LayBou    EQU   SesWorEn

; EditorLayoutAnchors

LayAnc    EQU   LayBou+48

; Each anchor: word logical offset +
; phase 0..7 relative to
; OriginHorizontal, or word end-column +
; tag $80|high3. $FF marks an
; undiscovered anchor.
; EditorLayoutCursor

LayCur    EQU   LayAnc+69

; EditorLayoutColumn

LayCol    EQU   LayCur+2

; EditorLayoutCursorRow

LayCurRo  EQU   LayCol+3

; EditorLayoutOriginHorizontal

LayOriHo  EQU   LayCurRo+1

; EditorLayoutOriginTop

LayOriTo  EQU   LayOriHo+3

; Zero-based number of LF bytes before
; the Top that layTopup last brought it
; to, which is OriginTop whenever
; layTopup runs (layout.asm states the
; invariant). Bit 2 of LayoutFlags says
; this cached line count is valid.
; Keeping it separate from the
; visible-row cache lets the status line
; report an absolute source line without
; scanning the whole document on every
; ordinary keypress.
; EditorLayoutTopLine

LayTopLi  EQU   LayOriTo+2

; EditorLayoutRowCount

LayRowCo  EQU   LayTopLi+2

; EditorLayoutFlags

LayFla    EQU   LayRowCo+1

; EditorLayoutRowEnd

LayRowEn  EQU   LayFla+1

; EditorLayoutScanPointer

LayScaPo  EQU   LayRowEn+2

; EditorLayoutScanColumn

LayScaCo  EQU   LayScaPo+2

; EditorLayoutIndex

LayInd    EQU   LayScaCo+3

; EditorLayoutDamage

LayDam    EQU   LayInd+1

; EditorLayoutFirst

LayFir    EQU   LayDam+1

; EditorLayoutDelta

LayDel    EQU   LayFir+1

; EditorLayoutWorkspaceEnd

LayWorEn  EQU   LayDel+2

; EditorDisplayLastFlags

DisLasFl  EQU   LayWorEn

; EditorDisplayLastStatus

DisLasSt  EQU   DisLasFl+1

; EditorDisplayStatusValid

DisStaVa  EQU   DisLasSt+1

; EditorDisplayLastCursor

DisLasCu  EQU   DisStaVa+1

; EditorDisplayRow

DisRow    EQU   DisLasCu+2

; EditorDisplayEndRow

DisEndRo  EQU   DisRow+1

; Selected screen width and the number
; of text rows above the status row.
; EditorColumns

Columns   EQU   DisEndRo+1

; EditorTextRows

TexRows   EQU   Columns+1

; Cells taken by the pending status
; message and its separator; zero
; for none.
; EditorStatusMessageCells

StaMesCe  EQU   TexRows+1

; A one-line scroll found by the
; viewport check, for Prepare to report:
; 4 when the text moved up, 5 when it
; moved down, 0 for none.
; EditorLayoutScrollMove

LayScrmv  EQU   StaMesCe+1

; EditorWorkspaceEnd

; The help page shown, by its status
; code, or 0.
; EditorHelpPage

HelpPg    EQU   LayScrmv+1
SesRec    EQU   HelpPg+1
MainNm    EQU   SesRec+128
StLine    EQU   MainNm+11
LdrVl     EQU   StLine+1
WOREND    EQU   StLine+2

; TED.SES's fields and flags.

SESVER    EQU   3
SOWORK    EQU   1
SOCUR     EQU   12
SOTOP     EQU   14
SOERF     EQU   16
SOERL     EQU   27
SOERC     EQU   29
SOFLG     EQU   30
SOBLD     EQU   31
SOGOOD    EQU   42
SOPMAI    EQU   53
SOPREV    EQU   64
SOFL2     EQU   79
SODRV     EQU   80
SOTLEN    EQU   81
SOTEXT    EQU   82
SOTMAX    EQU   46
SFOK      EQU   1
SFCHG     EQU   2
SFSHO     EQU   4
SFBLD     EQU   8
SFERR     EQU   16
SFBUSY    EQU   32
SFRUN     EQU   64
SFWAIT    EQU   128

; The fields as absolute addresses,
; short enough for an operand.

SesWrk    EQU   SesRec+SOWORK
SesCur    EQU   SesRec+SOCUR
SesVtp    EQU   SesRec+SOTOP
SesEfl    EQU   SesRec+SOERF
SesEln    EQU   SesRec+SOERL
SesEcl    EQU   SesRec+SOERC
SesFlg    EQU   SesRec+SOFLG
SesBlt    EQU   SesRec+SOBLD
SesGod    EQU   SesRec+SOGOOD
SesPmn    EQU   SesRec+SOPMAI
SesPrv    EQU   SesRec+SOPREV
SesPcu    EQU   SesPrv+11
SesPtp    EQU   SesPrv+13
SesFl2    EQU   SesRec+SOFL2
SesDrv    EQU   SesRec+SODRV
SesTln    EQU   SesRec+SOTLEN
SesTxt    EQU   SesRec+SOTEXT

; Mask for a failed build with text
; but no source position to open.

SFNOPL    EQU   SFERR+SFOK+SFSHO+SFBLD

; Length of the status hints in
; data.asm.

STAHINLE  EQU   18

; EditorOpInsert

OPINSERT  EQU   0

; EditorOpNewline

OPNEW     EQU   1

; EditorOpBackspace

OPBAC     EQU   2

; EditorOpDelete

OPDELETE  EQU   3

; EditorOpLeft

OPLEFT    EQU   4

; EditorOpRight

OPRIGHT   EQU   5

; EditorOpUp

OPUP      EQU   6

; EditorOpDown

OPDOWN    EQU   7

; EditorOpFind

OPFIND    EQU   8

; EditorOpFindNext

OPFINNEX  EQU   9

; EditorOpReplace

OPREP     EQU   10

; EditorOpHome, End, PageUp and PageDown

OPHOME    EQU   11
OPEND     EQU   12
OPPGUP    EQU   13
OPPGDN    EQU   14

; EditorFlagDirty

FLADIR    EQU   1

; EditorFlagConfirmQuit

FLACONQU  EQU   2

; EditorFlagDesiredValid

FLADESVA  EQU   4

; EditorFlagNew

FLAGNEW   EQU   $80

; EditorStatusReady

STAREA    EQU   0

; EditorStatusSaved

STASAV    EQU   1

; EditorStatusFull

STAFUL    EQU   2

; EditorStatusBoundary

STABOU    EQU   3

; EditorStatusDiscard

STADIS    EQU   4

; EditorStatusUnnamed

STAUNNAM  EQU   5

; Search statuses carry a high-bit tag
; and half the byte offset of their
; contiguous message. ADD A,A both
; classifies the tag and recovers
; the offset.
; EditorStatusFound

STAFOU    EQU   $80

; EditorStatusWrapped

STAWRA    EQU   $83

; EditorStatusNotFound

STANOTFO  EQU   $87

; EditorStatusNoSearch

STANOSEA  EQU   $8C

; EditorStatusReplaced

STAREP    EQU   $91

; The first help page, after Replaced
; and its pad. The others follow nine
; codes apart.
; EditorStatusHelp

STAHLP    EQU   $96
STAERR    EQU   6
STASES    EQU   7
STANOS    EQU   8
STACHA    EQU   9
STAPRJ    EQU   10

; EditorStatusSaveConflict

STASAVCO  EQU   $10

; EditorStatusSaveCreate

STASAVCR  EQU   $11

; EditorStatusSaveWrite

STASAVWR  EQU   $12

; EditorStatusSaveClose

STASAVCL  EQU   $13

; EditorStatusSaveRename

STASAVRE  EQU   $14

; EditorStatusSaveRollback

STASAVRO  EQU   $15

; EditorStatusSaveReadOnly

STASAVRD  EQU   $16

; The complete temporary file could
; not be opened for document reads.

STASAVOP  EQU   $17

; EditorErrorCommand

ERRCOM    EQU   1

; EditorErrorNotFound

ERRNOTFO  EQU   2

; EditorErrorText

ERRTEX    EQU   3

; EditorErrorCapacity

ERRCAP    EQU   4

; EditorErrorStorage

ERRSTO    EQU   5
