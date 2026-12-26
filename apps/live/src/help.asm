; LIVE.HLP: the help pages. Each is one
; 128-byte record: the page before, the
; page after, A5h for the Debugger or
; A6h for the Editor, four rows of 20
; characters, then 1Ah to the end. 255
; is no page. LIVE opens the first page
; of each view by its number.

          ORG   $0100

; Page 0.

  DB 255,31,$A5
  DB "CODE        HELP 1/6"
  DB "E Edit   F Find     "
  DB "Space breakpoint    "
  DB "<> pages    Esc back"
  DS 45,$1A

; Page 1.

  DB 255,255,$A5
  DB "REGISTERS   HELP 1/1"
  DB "Arrows select pair  "
  DB "Enter edit  M follow"
  DB "Esc back            "
  DS 45,$1A

; Page 2.

  DB 255,36,$A5
  DB "NAMES       HELP 1/2"
  DB "F Find   Enter jump "
  DB "M Memory  C Code    "
  DB "<> pages    Esc back"
  DS 45,$1A

; Page 3.

  DB 255,255,$A5
  DB "STACK       HELP 1/1"
  DB "Up/Down select word "
  DB "Enter edit  M follow"
  DB "Esc back            "
  DS 45,$1A

; Page 4.

  DB 255,37,$A5
  DB "MEMORY      HELP 1/4"
  DB "Enter type hex pairs"
  DB "T Text  F Find      "
  DB "<> pages    Esc back"
  DS 45,$1A

; Page 5.

  DB 255,40,$A5
  DB "TEXT        HELP 1/3"
  DB "Enter type  Esc end "
  DB "M Hex C Code F Find "
  DB "<> pages    Esc back"
  DS 45,$1A

; Page 6.

  DB 255,255,$A5
  DB "ENDED       HELP 1/1"
  DB "F10 restart from RAM"
  DB "S Save L Load Q Quit"
  DB "Esc back            "
  DS 45,$1A

; Page 7.

  DB 255,255,$A5
  DB "REGISTER    HELP 1/1"
  DB "Type 1-4 hex digits "
  DB "Enter set Esc cancel"
  DB "Esc back            "
  DS 45,$1A

; Page 8.

  DB 255,42,$A5
  DB "FIND        HELP 1/2"
  DB "Type name or hex    "
  DB "Up/Down pick match  "
  DB "<> pages    Esc back"
  DS 45,$1A

; Page 9.

  DB 255,255,$A5
  DB "STACK WORD  HELP 1/1"
  DB "Type 1-4 hex digits "
  DB "Enter set Esc cancel"
  DB "Esc back            "
  DS 45,$1A

; Page 10.

  DB 255,255,$A5
  DB "HEX BYTE    HELP 1/1"
  DB "Two digits write now"
  DB "Esc drops lone digit"
  DB "Esc back            "
  DS 45,$1A

; Page 11.

  DB 255,255,$A5
  DB "CHARACTER   HELP 1/1"
  DB "Each key writes now "
  DB "Esc ends text entry "
  DB "Esc back            "
  DS 45,$1A

; Page 12.

  DB 255,43,$A6
  DB "EDIT        HELP 1/4"
  DB "Enter edits a line  "
  DB "Esc returns to Debug"
  DB "<> pages    Esc back"
  DS 45,$1A

; Page 13.

  DB 255,46,$A6
  DB "EDIT LINE   HELP 1/2"
  DB "Enter accepts line  "
  DB "Esc cancels changes "
  DB "<> pages    Esc back"
  DS 45,$1A

; Page 14.

  DB 255,255,$A6
  DB "INSERT      HELP 1/1"
  DB "Enter inserts line  "
  DB "Esc cancels insert  "
  DB "Esc back            "
  DS 45,$1A

; Page 15.

  DB 255,255,$A6
  DB "NEXT LINE   HELP 1/1"
  DB "Type another line   "
  DB "Esc if empty to exit"
  DB "Esc back            "
  DS 45,$1A

; Page 16.

  DB 255,47,$A6
  DB "FIND        HELP 1/2"
  DB "Type name or hex    "
  DB "Up/Down pick a match"
  DB "<> pages    Esc back"
  DS 45,$1A

; Page 17.

  DB 255,48,$A6
  DB "MARKS       HELP 1/2"
  DB "Ctrl+C copy  ^X cut "
  DB "BS deletes selection"
  DB "<> pages    Esc back"
  DS 45,$1A

; Page 18.

  DB 255,255,$A6
  DB "Error syntax        "
  DB "Check the operands  "
  DB "or Esc to cancel    "
  DB "Esc back            "
  DS 45,$1A

; Page 19.

  DB 255,255,$A6
  DB "Error out of range  "
  DB "Check value or jump "
  DB "Use JP for long JR  "
  DB "Esc back            "
  DS 45,$1A

; Page 20.

  DB 255,255,$A6
  DB "Error too many refs "
  DB "Reduce the number   "
  DB "of symbol references"
  DB "Esc back            "
  DS 45,$1A

; Page 21.

  DB 255,255,$A6
  DB "Error name redefined"
  DB "Name already in use "
  DB "Choose a new name   "
  DB "Esc back            "
  DS 45,$1A

; Page 22.

  DB 255,255,$A6
  DB "Error symbols full  "
  DB "Remove unused names "
  DB "before adding more  "
  DB "Esc back            "
  DS 45,$1A

; Page 23.

  DB 255,255,$A6
  DB "Error no room       "
  DB "Shorten the program "
  DB "or reduce the insert"
  DB "Esc back            "
  DS 45,$1A

; Page 24.

  DB 255,255,$A6
  DB "Error not found     "
  DB "Check name or hex   "
  DB "within the program  "
  DB "Esc back            "
  DS 45,$1A

; Page 25.

  DB 255,255,$A6
  DB "Error file I/O      "
  DB "Check disk space    "
  DB "and write access    "
  DB "Esc back            "
  DS 45,$1A

; Page 26.

  DB 255,255,$A6
  DB "Error no program    "
  DB "Enter a line before "
  DB "returning to Debug  "
  DB "Esc back            "
  DS 45,$1A

; Page 27.

  DB 255,255,$A6
  DB "Error undefined name"
  DB "Define the name or  "
  DB "edit its reference  "
  DB "Esc back            "
  DS 45,$1A

; Page 28.

  DB 255,255,$A6
  DB "Too long            "
  DB "Limit 80 characters "
  DB "Split the data lines"
  DB "Esc back            "
  DS 45,$1A

; Page 29.

  DB 255,255,$A6
  DB "Y reloads disk. Esc "
  DB "                    "
  DB "                    "
  DB "                    "
  DS 45,$1A

; Page 30.

  DB 255,255,$A6
  DB "Y ends run. Esc back"
  DB "                    "
  DB "                    "
  DB "                    "
  DS 45,$1A

; Page 31.

  DB 0,32,$A5
  DB "CODE        HELP 2/6"
  DB "F7 over  F8 step in "
  DB "F6 out   F5 run to >"
  DB "<> pages    Esc back"
  DS 45,$1A

; Page 32.

  DB 31,33,$A5
  DB "CODE        HELP 3/6"
  DB "S Save  * unsaved   "
  DB "L Reload   Q Quit   "
  DB "<> pages    Esc back"
  DS 45,$1A

; Page 33.

  DB 32,34,$A5
  DB "CODE        HELP 4/6"
  DB "N Names   T Text    "
  DB "R Registers  K Stack"
  DB "<> pages    Esc back"
  DS 45,$1A

; Page 34.

  DB 33,35,$A5
  DB "CODE        HELP 5/6"
  DB "P PC   F10 restart  "
  DB "M Memory  Tab views "
  DB "<> pages    Esc back"
  DS 45,$1A

; Page 35.

  DB 34,255,$A5
  DB "CODE        HELP 6/6"
  DB "F2 show/hide address"
  DB "F3 decimal or hex   "
  DB "<> pages    Esc back"
  DS 45,$1A

; Page 36.

  DB 2,255,$A5
  DB "NAMES       HELP 2/2"
  DB "Ctrl Up/Down page   "
  DB "Space breakpoint    "
  DB "<> pages    Esc back"
  DS 45,$1A

; Page 37.

  DB 4,38,$A5
  DB "MEMORY      HELP 2/4"
  DB "M pointer  C Code   "
  DB "Esc retrace jump    "
  DB "<> pages    Esc back"
  DS 45,$1A

; Page 38.

  DB 37,39,$A5
  DB "MEMORY      HELP 3/4"
  DB "Writes change RAM   "
  DB "C then E to review  "
  DB "<> pages    Esc back"
  DS 45,$1A

; Page 39.

  DB 38,255,$A5
  DB "MEMORY      HELP 4/4"
  DB "At the RAM prompt   "
  DB "N revert RAM  Q quit"
  DB "<> pages    Esc back"
  DS 45,$1A

; Page 40.

  DB 5,41,$A5
  DB "TEXT        HELP 2/3"
  DB "Writes change RAM   "
  DB "C then E to review  "
  DB "<> pages    Esc back"
  DS 45,$1A

; Page 41.

  DB 40,255,$A5
  DB "TEXT        HELP 3/3"
  DB "At the RAM prompt   "
  DB "N revert RAM  Q quit"
  DB "<> pages    Esc back"
  DS 45,$1A

; Page 42.

  DB 8,255,$A5
  DB "FIND        HELP 2/2"
  DB "Enter go  Esc cancel"
  DB "Code Ctrl Up/Down   "
  DB "<> pages    Esc back"
  DS 45,$1A

; Page 43.

  DB 12,44,$A6
  DB "EDIT        HELP 2/4"
  DB "Ctrl+Enter add above"
  DB "Ctrl+Y delete line  "
  DB "<> pages    Esc back"
  DS 45,$1A

; Page 44.

  DB 43,45,$A6
  DB "EDIT        HELP 3/4"
  DB "Shift Up/Down mark  "
  DB "Ctrl+V paste        "
  DB "<> pages    Esc back"
  DS 45,$1A

; Page 45.

  DB 44,255,$A6
  DB "EDIT        HELP 4/4"
  DB "Ctrl+F Find F2 addr "
  DB "F3 decimal/hex      "
  DB "<> pages    Esc back"
  DS 45,$1A

; Page 46.

  DB 13,255,$A6
  DB "EDIT LINE   HELP 2/2"
  DB "Tab next match      "
  DB "BS restores prefix  "
  DB "<> pages    Esc back"
  DS 45,$1A

; Page 47.

  DB 16,255,$A6
  DB "FIND        HELP 2/2"
  DB "Enter go  Esc cancel"
  DB "Ctrl Up/Down refs   "
  DB "<> pages    Esc back"
  DS 45,$1A

; Page 48.

  DB 17,255,$A6
  DB "MARKS       HELP 2/2"
  DB "Type to replace     "
  DB "Enter keep  Esc undo"
  DB "<> pages    Esc back"
  DS 45,$1A
