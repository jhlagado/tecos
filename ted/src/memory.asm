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
; The text arena ends where the stack
; begins. This file holds the
; constants.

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
