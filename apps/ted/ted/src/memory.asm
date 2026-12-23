; Memory partition for the native CP/M
; editor. The image holds the resident
; code and data from CODEBASE, then the
; document code, then the start-up
; overlay, which runs once from the
; shadow screens. The shadow state, the
; workspace and the text follow the
; screens, out of the image, at the
; addresses ram.asm gives. The BDOS
; address in the word at $0006 is the
; exclusive top of the private stack.
; Byte output reserves a shown screen
; between the text arena and the stack.
; Row output leaves that RAM for edits.

; EditorCodeBase

CODEBASE  EQU   $0100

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

; EditorConfigProbe

CFGPRO    EQU   1

; EditorDocumentErrorRange

DOCERRRA  EQU   1

; EditorDocumentErrorText

DOCERRTE  EQU   2

; EditorDocumentErrorCapacity

DOCERRCA  EQU   3

; EditorDocumentErrorAlias

DOCERRAL  EQU   4

; TED.SES's fields and flags. The root
; at SOROOT names the source F9 and F5
; build. Bytes 53 to 63 and flag bit 1
; are spare.

SESVER    EQU   4
SOWORK    EQU   1
SOCUR     EQU   12
SOTOP     EQU   14
SOERF     EQU   16
SOERL     EQU   27
SOERC     EQU   29
SOFLG     EQU   30
SOBLD     EQU   31
SOROOT    EQU   42
SOPREV    EQU   64
SOFL2     EQU   79
SODRV     EQU   80
SOTLEN    EQU   81
SOTEXT    EQU   82
SOTMAX    EQU   46
SFOK      EQU   1
SFSHO     EQU   4
SFBLD     EQU   8
SFERR     EQU   16
SFBUSY    EQU   32
SFRUN     EQU   64
SFWAIT    EQU   128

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

; EditorStatusBoundary: no message.

STABOU    EQU   3

; The code that prints the error text.

STAERR    EQU   6

; The messages in StaMsg in data.asm:
; bit 7, then the message's place in
; it. The help pages come last, so a
; code at STAHLP or above is one, and
; F1 steps through them one by one.

STASAV    EQU   $80
STAFUL    EQU   $81
STADIS    EQU   $82
STAUNNAM  EQU   $83
STASES    EQU   $84
STANOS    EQU   $85
STACHA    EQU   $86
STAFOU    EQU   $87
STAWRA    EQU   $88
STANOTFO  EQU   $89
STANOSEA  EQU   $8A
STAREP    EQU   $8B
STAHLP    EQU   $8C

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
