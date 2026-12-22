; The document and the session. All of it
; outlives a run.

Dirty:    DB    0
Running:  DB    0
Console:  DB    0
Cursor:   DW    0
TextEnd:  DW    0
; While editing, the end of the clipboard
; that starts at Foot. During a run, the
; top of the string space, below the
; clipboard, which waits under the names.
Clip:     DW    0
Builder:  DB    "BASEC "
DocName:  DB    "Untitled$"
          DS    6

; The scanner's names and types. See
; LAYOUT.INC for the fields.
LoadTop:  DS    57

; The output column, then a flag that is
; set while a program holds the display.
RT_COL:   DB    0,0

; What a run leaves for the editor.
FaultNo:  DW    0
errCode:  DB    0

Clear:    DB    27,"[2J",27,"[H$"
