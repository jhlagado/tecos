; The document and the session. All of it
; outlives a run.

Dirty:    DB    0
Running:  DB    0
Console:  DB    0
; The default drive at the start, 0 for A.
Home:     DB    0
; The row of the cursor and its column.
Cursor:   DW    0
Pos:      DB    0
TextEnd:  DW    0
; While editing, the end of the clipboard
; that starts at Foot. During a run, the
; top of the string space, below the
; clipboard, which waits under the names.
Clip:     DW    0
; The state of RND goes on from one run
; to the next.
Seed:     DW    $1234,$5A4A
; Nonzero if the program needs maths.
UseMath:  DB    0
Builder:  DB    "BASEC "
DocName:  DB    "Untitled$"
          DS    6

; The scanner's names and types. See
; LAYOUT.INC for the fields.
LoadTop:  DS    57

; The output column, then a flag that is
; set while a program holds the display.
RT_COL:   DB    0,0

; What a run leaves for the editor: the
; line and the code of its end.
FaultNo:  DW    0
errCode:  DB    0

; The line getLine reads, after its limit
; and its length. The cold start uses it
; first: CP/M has loaded the whole file,
; so move the editor part and the rest of
; the cold start down to their place.
INBUF:
launch:
  ld hl,EditMem
  ld de,EditOrg
  ld bc,EditLen
  ldir

; A card error returns from the BDOS. By
; default Tecos would leave for the shell
; and the program in memory would go.
  ld e,255
  ld c,45
  call 5

; The CCP leaves 0 for BASE's drive if the
; command named none.
  ld c,25
  call 5
  ld (Home),a
  inc a
  ld b,a
  ld a,($50)
  or a
  jr nz,launched
  ld a,b
launched:
  ld (LdDrive),a
  jp EditWork
          DS    INBUF+82-$

Clear:    DB    27,"[2J",27,"[H$"
