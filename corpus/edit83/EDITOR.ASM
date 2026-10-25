; Native ATOM dependency order preserves the standalone COM layout.
%INCLUDE "MEMORY.ASM"
%INCLUDE "PROLOGUE.ASM"
%INCLUDE "BDOS.ASM"
%INCLUDE "COMMAND.ASM"
%INCLUDE "DOCUMENT.ASM"
%INCLUDE "LOAD.ASM"
%INCLUDE "BUFFER.ASM"
%INCLUDE "NAVIGATI.ASM"
%INCLUDE "LAYOUT.ASM"
%INCLUDE "SCREEN.ASM"
%INCLUDE "TERMINAL.ASM"
%INCLUDE "SAVE.ASM"
%INCLUDE "SEARCH.ASM"
%INCLUDE "REPLACE.ASM"
%INCLUDE "SESSION.ASM"
%INCLUDE "MAIN.ASM"

; EditorCodeEnd
CODEEND:

; EditorImmutableStart
IMMSTA:
; EditorBackupExtension
BACEXT:    DB "BAK"
; EditorTemporaryExtension
TEMEXT: DB "$$$"
; EditorErrorPrefix
ERRPRE:        DB 13,10,"EDIT error ","$"
; EditorMemoryText
MEMTEX:        DB "06 TPA too small",13,10,"$"
; EditorAbiTag
ABITAG:        DB "TNA"
; EditorNewline
NEWLINE:            DB 13,10,"$"
; EditorClearHome
CLEHOM:          DB 27,"[r",27,"[0m",27,"[2J",27,"[H","$"
; EditorStatusPosition
STAPOS:     DB ";1H",27,"[7m","$"
; EditorReverseOff
REVOFF:         DB 27,"[0m",27,"[","$"
; EditorCursorPrefix
CURPRE:       DB 27,"[","$"
; EditorEraseLine
ERALIN:          DB 27,"[K","$"
; EditorStatusPrefix
STAPRE:       DB "EDIT ",0
; EditorStatusHints
STAHIN:        DB "  ^S Save  ^Q Quit",0
; EditorStatusHintsLength
STAHINLE       EQU 18
; EditorStatusSavedText
STASAVTE:    DB "Saved",0
; EditorStatusFullText
STAFULTE:     DB "Full",0
; EditorStatusDiscardText
STADISTE:  DB "Discard? ^Q again",0
; EditorStatusUnnamedText
STAUNNTE:  DB "No name",0
; EditorStatusSaveFailedText
STASAVFA: DB "Save failed ",0
; EditorStatusFoundText
STAFOUTE:    DB "Found",0
; EditorStatusWrappedText
STAWRATE:  DB "Wrapped",0
; EditorStatusNotFoundText
STANOTF1: DB "Not found",0
; EditorStatusNoSearchText
STANOSE1: DB "No search",0
; The default FCB's leading drive byte also terminates the replacement status.
; EditorStatusReplacedText
STAREPTE: DB "Replaced"
; With no name on the command line the buffer starts new and unnamed.
; EditorDefaultName
DEFNAM:        DB 0,"        ","   "
; EditorSearchPrompt
SEAPRO:       DB "Find: ",0
; EditorReplacePrompt
REPPRO:      DB "Replace: ",0
; EditorSavePrompt
SAVPRO:      DB "Save as: ",0
; EditorImmutableEnd
IMMEND:
; EditorResidentEnd
RESEND:
