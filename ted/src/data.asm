; Resident read-only data follows the
; code: file types, terminal sequences,
; messages and the ^T key table. Strings
; use their output routine's terminator:
; $ for console text, 0 for status text.

; EditorCodeEnd

CODEEND:

; EditorImmutableStart

IMMSTA:

; The type the old file takes while a
; save writes the new one.
; EditorBackupExtension

BACEXT:   DB    "BAK"

; The type a save writes to, renamed
; once the file is whole.
; EditorTemporaryExtension

TEMEXT:   DB    "$$$"

; Printed by a failed start, ahead of
; the two-digit code.
; EditorErrorPrefix

ERRPRE:   DB    13,10,"EDIT error ","$"

; The one failure printed before any
; memory is written.
; EditorMemoryText

MEMTEX:   DB    "06 TPA too small",13,10,"$"

; The three bytes that mark TEC-OS's
; ABI table.
; EditorAbiTag

ABITAG:   DB    "TNA"

; EditorNewline

NEWLINE:

; The line end after a failed
; start's message.

  DB 13,10,"$"

; Scrolling region reset, plain text,
; the screen cleared, the cursor home.
; EditorClearHome

CLEHOM:   DB    27,"[r",27,"[0m",27,"[2J",27,"[H","$"

; The end of a cursor move to the status
; row, and reverse video on.
; EditorStatusPosition

STAPOS:   DB    ";1H",27,"[7m","$"

; Reverse video off, and the start of
; the next cursor move.
; EditorReverseOff

REVOFF:   DB    27,"[0m",27,"[","$"

; The start of every cursor move.
; EditorCursorPrefix

CURPRE:   DB    27,"[","$"

; Erases from the cursor to the end of
; the row.
; EditorEraseLine

ERALIN:   DB    27,"[K","$"

; Opens the status row. The screen code
; skips its five bytes to drop the name.
; EditorStatusPrefix

STAPRE:   DB    "TED  ",0

; The keys named at the right of the
; status row, cells allowing.
; EditorStatusHints

STAHIN:   DB    "  ^S Save  ^Q Quit",0

; STAHINLE in memory.asm defines the
; 18-cell hint length.
; EditorStatusHintsLength
; EditorStatusSavedText

STASAVTE:

; Shown after a good save.

  DB "Saved",0

; EditorStatusFullText

STAFULTE:

; The text area has no room for
; the change.

  DB "Full",0

; EditorStatusDiscardText

STADISTE:

; Prompt for confirmation before
; discarding a changed buffer.

  DB "Discard? ^Q again",0

; EditorStatusUnnamedText

STAUNNTE:

; A prompt gave a name that cannot
; be used.

  DB "No name",0

; EditorStatusSaveFailedText

STASAVFA:

; The cause is printed after it.

  DB "Save failed ",0

; EditorStatusFoundText

STAFOUTE:

; A search stopped on a match.

  DB "Found",0

; EditorStatusWrappedText

STAWRATE:

; The match was found from the top.

  DB "Wrapped",0

; EditorStatusNotFoundText

STANOTF1:

; The whole text holds no match.

  DB "Not found",0

; EditorStatusNoSearchText

STANOSE1:

; Repeat or replace with no query held.

  DB "No search",0

; The default FCB's leading drive byte
; also terminates the
; replacement status.
; EditorStatusReplacedText

STAREPTE:

; DEFNAM's first byte ends this string.

  DB "Replaced"

; With no name on the command line the
; buffer starts new and unnamed.
; EditorDefaultName

DEFNAM:   DB    0,"        ","   "

; EditorSearchPrompt

SEAPRO:   DB    "Find: ",0

; EditorReplacePrompt

REPPRO:   DB    "Replace: ",0

; EditorSavePrompt

SAVPRO:   DB    "Save as: ",0

; The front of every THOR.xxx FCB: the
; current drive and the name.

THONAM:   DB    0,"THOR    "

; The session file's type.

SESTYP:   DB    "SES"

; The languages: a source's type, then
; the words of its build line and its
; debug line, 0 for no debugger. A new
; language is one more row. A 0 ends
; the table. Any other type is text.

LANTAB:   DB    "ASM"
  DW TPLBLD      ; TAS builds it.
  DW TPLDBG      ; TDB debugs it.
  DB "BAS"
  DW TPLBAZ      ; BAZA compiles it.
  DW 0           ; No debugger.
  DB 0

; Command lines for function 47. Byte 1
; stands for the name at SCRATCHA with
; its type, byte 2 for the name alone,
; byte 3 for the drive TED was loaded
; from and its colon. !TED brings the
; editor back afterwards. A build line
; names its tool first, for THOR.PRJ's
; comment.

TPLBLD:   DB    3,"TAS ",1,"!",3,"TED",0
TPLDBG:   DB    3,"TDB ",2,"!",3,"TED",0
TPLBAZ:   DB    3,"BAZA ",1
  DB "!",3,"TED",0

; Open and flip end here: the chained
; editor stays until the user quits.

TPLTED:   DB    3,"TED ",1,0

; The ^T O prompt, read the way Save
; as: is.

OPNPRO:   DB    "Open: ",0

; The keys after ^T, folded to lower
; case, each with its routine. A 0
; ends it.

PRETAB:   DB    'b'
  DW COMBLD      ; Build the source.
  DB 'r'
  DW COMRUN      ; Build, then run what
                 ; was built.
  DB 'd'
  DW COMDBG      ; The program under the
                 ; debugger, no build.
  DB 'o'
  DW COMOPN      ; Ask for a file and
                 ; chain to it.
  DB 'f'
  DW COMFLP      ; Chain to the previous
                 ; file.
  DB 0

; The empty text that lets the session's
; own text use the separated print.

STASPT:   DB    0

STASEST:

; THOR.ERR or THOR.SES could not
; be written.

  DB "No session",0

STANOST:

; No usable source name was available
; for the chained command.

  DB "No source",0

; TED's own THOR.ERR, written before a
; build is chained, so that a build
; which never finishes reads as a
; failure. Only the text up to the CR is
; read back.

BLDNOT:   DB    "build did not finish",13,10

; The result file's type. These bytes
; follow the text into the
; 128-byte record.

ERRTYP:   DB    "ERR"

STACHAT:

; Function 47 came back instead
; of chaining.

  DB "Chain refused",0

STAPRJT:

; THOR.PRJ is invalid or could not
; be rewritten.

  DB "Check THOR.PRJ",0

STANDBT:

; The debug key on a language with
; no debugger.

  DB "No debugger",0

; EditorImmutableEnd

IMMEND:

; EditorResidentEnd

RESEND:
