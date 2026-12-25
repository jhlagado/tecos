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

; Low words of the status divisors.
; 100000 = 65536 + 34464.

StaPows:  DW    34464,10000,1000,100,10

; The type the old file takes while a
; save writes the new one.
; EditorBackupExtension

BacExt:   DB    "BAK"

; The type a save writes to, renamed
; once the file is whole.
; EditorTemporaryExtension

TemExt:   DB    "$$$"

; Printed by a failed start, ahead of
; the two-digit code.
; EditorErrorPrefix

ErrPre:   DB    13,10,"EDIT error ","$"

; The one failure printed before any
; memory is written.
; EditorMemoryText

MemTex:   DB    "06 TPA too small",13,10,"$"

; The three bytes that mark Tecos's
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

; Opens the status row. The screen code
; skips its five bytes to drop the name.
; EditorStatusPrefix

StaPre:   DB    "TED  ",0

; The keys named at the right of the
; status row, cells allowing.
; EditorStatusHints

StaF1:    DB    " F1",0
StaHelp:  DB    "  F1 Help",0
StaHin:   DB    "  F1 Help  ^Q Quit",0

; STAHINLE in memory.asm defines the
; 18-cell hint length.
; EditorStatusHintsLength

; The status messages, one after
; another, each with its 0. A status
; code with bit 7 set names the one
; its low bits count to; memory.asm
; gives their order.
; EditorStatusMessages

StaMsg:

; Shown after a good save.

  DB "Saved",0

; The text area has no room for the
; change.

  DB "Full",0

; Prompt for confirmation before
; discarding a changed buffer.

  DB "Save? Y/N/Esc",0

; A prompt gave a name that cannot be
; used.

  DB "No name",0

; TED.ERR or TED.SES could not be
; written.

  DB "No session",0

; No usable source name was available
; for the chained command.

  DB "No source",0

; Function 47 came back instead of
; chaining.

  DB "Chain refused",0

; A search stopped on a match, found
; it from the top, found none, or had
; no query; then a replace.

  DB "Found",0
  DB "Wrapped",0
  DB "Not found",0
  DB "No search",0
  DB "Replaced",0

; Help rows fit the 20-column LCD.

HelpText:
  DB "TED Help",0
  DB "F3 Open / flip file",0
  DB "F5 Build and run",0
  DB "F9 Build with TAS",0
  DB "Fn+1/3/5/9 = F keys",0
  DB "^S Save  ^Q Quit",0
  DB "^F Find  ^L Go line",0
  DB "^Up/^Dn Prev/Next",0
  DB "^R Replace at match",0
  DB "Arrows Move",0
  DB "Fn+Up/Dn Page",0
  DB "Fn+Left/Right Ends",0
  DB "Shift+move Select",0
  DB "Esc Drop selection",0
  DB "^C Copy  ^X Cut",0
  DB "^V Paste  ^Y Del row",0
  DB "Enter Split line",0
  DB "BS Left  Del Forward",0
  DB "Tab Indent",0
  DB "Shift+Tab Outdent",0
  DB 0

HelpBack: DB    "Up/Dn  Esc/F1 Back",0

; A failed save: the cause is printed
; after it.
; EditorStatusSaveFailedText

StaSavFa: DB    "Save failed ",0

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
; the word of its build line. A 0 ends
; the table. Any other type is text.
; F9 builds a source and F5 builds it,
; then runs the program.

LanTab:   DB    "ASM"
  DW TplBld      ; TAS builds it.
  DB 0

; Command lines for function 47. Byte 1
; stands for the name at ScratchA with
; its type, byte 2 for the name alone,
; byte 3 for the drive TED was loaded
; from and its colon, byte 4 for the
; session's drive and its colon. !TED
; brings the editor back afterwards.

TplBld:   DB    3,"TAS ",4,1
  DB "!",3,"TED",0

; Open and flip end here: the chained
; editor stays until the user quits.
; TplNam alone gives a name and its
; type, for a prompt's text.

TplTed:   DB    3,"TED ",4
TplNam:   DB    1,0

; The F3 prompt, read the way Save as:
; is, and F9's and F5's when the
; buffer isn't the root.

OpnPro:   DB    "Open: ",0
BldPro:   DB    "Build: ",0
RunPro:   DB    "Run: ",0

; The empty text that lets the session's
; own text use the separated print.

StaSpt:   DB    0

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

; EditorImmutableEnd

immEnd:

; EditorResidentEnd

resEnd:
