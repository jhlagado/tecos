; LSAV: borrow the LCD as a debugger
; does. TN_LSAV B=0 saves it, LCD row 1
; gets "BORROWED", and "lent" is printed
; to the console; a key, then TN_LSAV B=1
; gives it back and "back" is printed.
; Then warm boot. With /W in the tail,
; it writes row 1 and prints without
; borrowing, and warm boots after the
; key.

%INCLUDE "../../src/abi.inc"

BDOS    EQU     $0005

        ORG     $0100
        LD      A,($0082)       ; the tail's switch
        CP      '/'
        JR      Z,SHARE
        LD      B,0
        CALL    LSAV            ; borrow the panel
SHARE:
        LD      B,1
        LD      HL,ROW
        LD      C,TN_LCD
        CALL    TEC_SVC         ; the debugger's row
        LD      DE,LENT
        LD      C,9
        CALL    BDOS            ; console output
        LD      C,1
        CALL    BDOS            ; a key
        LD      A,($0082)
        CP      '/'
        JP      Z,0
        LD      B,1
        CALL    LSAV            ; give it back
        LD      DE,BACK
        LD      C,9
        CALL    BDOS
        JP      0

LSAV:
        LD      HL,SAVED
        LD      C,TN_LSAV
        JP      TEC_SVC

ROW:    DB      "BORROWED            "
LENT:   DB      "lent",13,10,"$"
BACK:   DB      13,10,"back",13,10,"$"
SAVED:  DS      81
