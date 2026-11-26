; Resident read-only data follows the
; code: file types, terminal sequences,
; messages and the language table.
; Strings use their output routine's
; terminator: $ for console text, 0 for
; status text.

; EditorCodeEnd

codeEnd:

; EditorImmutableStart

immSta:

; The type the old file takes while a
; save writes the new one.
; EditorBackupExtension

BacExt:   DB    "BAK"

; The type a save writes to, renamed
; once the file is whole.
; EditorTemporaryExtension

TemExt:   DB    "$$$"

; The types of TED.PRJ's own rewrite
; files, apart from save's $$$ and BAK,
; so that a source named TED keeps its
; own.

PrTemp:   DB    "PR$"
PrBack:   DB    "PRB"

; Printed by a failed start, ahead of
; the two-digit code.
; EditorErrorPrefix

ErrPre:   DB    13,10,"EDIT error ","$"

; The one failure printed before any
; memory is written.
; EditorMemoryText

MemTex:   DB    "06 TPA too small",13,10,"$"

; The three bytes that mark TEC-OS's
; ABI table.
; EditorAbiTag

AbiTag:   DB    "TNA"

; EditorNewline

Newline:

; The line end after a failed
; start's message.

  DB 13,10,"$"

; Scrolling region reset, plain text,
; the screen cleared, the cursor home.
; EditorClearHome

CleHom:   DB    27,"[r",27,"[0m",27,"[2J",27,"[H","$"

; The end of a cursor move to the status
; row, and reverse video on.
; EditorStatusPosition

StaPos:   DB    ";1H",27,"[7m","$"

; Reverse video off, and the start of
; the next cursor move.
; EditorReverseOff

RevOff:   DB    27,"[0m",27,"[","$"

; The start of every cursor move.
; EditorCursorPrefix

CurPre:   DB    27,"[","$"

; Erases from the cursor to the end of
; the row.
; EditorEraseLine

EraLin:   DB    27,"[K","$"

; Opens the status row. The screen code
; skips its five bytes to drop the name.
; EditorStatusPrefix

StaPre:   DB    "TED  ",0

; The keys named at the right of the
; status row, cells allowing.
; EditorStatusHints

StaHin:   DB    "  F1 Help  ^Q Quit",0

; STAHINLE in memory.asm defines the
; 18-cell hint length.
; EditorStatusHintsLength
; EditorStatusSavedText

StaSavTe:

; Shown after a good save.

  DB "Saved",0

; EditorStatusFullText

StaFulTe:

; The text area has no room for
; the change.

  DB "Full",0

; EditorStatusDiscardText

StaDisTe:

; Prompt for confirmation before
; discarding a changed buffer.

  DB "Discard? ^Q again",0

; EditorStatusUnnamedText

StaUnnTe:

; A prompt gave a name that cannot
; be used.

  DB "No name",0

; EditorStatusSaveFailedText

StaSavFa:

; The cause is printed after it.

  DB "Save failed ",0

; EditorStatusFoundText

StaFouTe:

; A search stopped on a match.

  DB "Found",0

; EditorStatusWrappedText

StaWraTe:

; The match was found from the top.

  DB "Wrapped",0

; EditorStatusNotFoundText

StaNotf1:

; The whole text holds no match.

  DB "Not found",0

; EditorStatusNoSearchText

StaNose1:

; Repeat or replace with no query held.

  DB "No search",0

; EditorStatusReplacedText

StaRepTe:

  DB "Replaced",0,0

; The help pages F1 shows in turn, each
; nine codes after the one before:
; seventeen bytes and a pad.
; EditorStatusHelpText

StaHlpte:
  DB "F5 Run  F9 Build",0,0
  DB "F3 Open  ^S Save",0,0
  DB "^F Find  ^N Next",0,0
  DB "^R Repl  ^Q Quit",0,0
  DB "Fn+Up/Dn  Pages",0,0,0
  DB "Fn+< >  Home End",0,0
  DB "^C Copy  ^X Cut",0,0,0
  DB "^V Paste  Sh Sel",0,0
  DB "^P Prev  ^L Line",0,0
  DB "^Y Del  Tab Ind",0,0,0

; With no name on the command line the
; buffer starts new and unnamed.
; EditorDefaultName

DefNam:   DB    0,"        ","   "

; EditorSearchPrompt

SeaPro:   DB    "Find: ",0

; EditorReplacePrompt

RepPro:   DB    "Replace: ",0

; EditorSavePrompt

SavPro:   DB    "Save as: ",0

; The front of every TED.xxx Fcb: the
; current drive and the name.

ThoNam:   DB    0,"TED     "

; The session file's type.

SesTyp:   DB    "SES"

; The languages: a source's type, then
; the word of its build line. A new
; language is one more row. A 0 ends
; the table. Any other type is text.

LanTab:   DB    "ASM"
  DW TplBld      ; TAS builds it,
  DW 0           ; and F5 runs the
                 ; program.
  DB "BAS"
  DW TplBaz      ; BAZA compiles it,
  DW TplBzr      ; and BAZ runs it.
  DB 0

; Command lines for function 47. Byte 1
; stands for the name at ScratchA with
; its type, byte 2 for the name alone,
; byte 3 for the drive TED was loaded
; from and its colon. !TED brings the
; editor back afterwards. A build line
; names its tool first, for TED.PRJ's
; comment.

TplBld:   DB    3,"TAS ",1,"!",3,"TED",0
TplBaz:   DB    3,"BAZA ",1
  DB "!",3,"TED",0

; F5 on BASIC: the interpreter runs the
; source and TED comes back.

TplBzr:   DB    3,"BAZ ",1,"!",3,"TED",0

; Open and flip end here: the chained
; editor stays until the user quits.

TplTed:   DB    3,"TED ",1,0

; A bare TED, for F5 when the build is
; current.

TplAgn:   DB    3,"TED",0
ComTyp:   DB    "COM"

; The F3 prompt, read the way Save as:
; is.

OpnPro:   DB    "Open: ",0

; The empty text that lets the session's
; own text use the separated print.

StaSpt:   DB    0

StaSest:

; TED.ERR or TED.SES could not
; be written.

  DB "No session",0

StaNost:

; No usable source name was available
; for the chained command.

  DB "No source",0

; TED's own TED.ERR, written before a
; build is chained, so that a build
; which never finishes reads as a
; failure. Only the text up to the CR is
; read back.

BldNot:   DB    "build did not finish",13,10

; The result file's type. These bytes
; follow the text into the
; 128-byte record.

ErrTyp:   DB    "ERR"

StaChat:

; Function 47 came back instead
; of chaining.

  DB "Chain refused",0

StaPrjt:

; TED.PRJ is invalid or could not
; be rewritten.

  DB "Check TED.PRJ",0

; EditorImmutableEnd

immEnd:

; EditorResidentEnd

resEnd:
