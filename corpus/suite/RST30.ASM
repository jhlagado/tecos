; RST30.COM: uses RST 30h itself, with its own handler at 0030h, the
; debugger's default breakpoint vector. Restores the vector before it
; returns. Prints RST30 OK.

BDOS    EQU     $0005
VEC     EQU     $0030

        ORG     $0100
Start:  LD      HL,VEC
        LD      DE,Saved
        LD      BC,3
        LDIR
        LD      A,$C3
        LD      (VEC),A
        LD      HL,Handler
        LD      (VEC+1),HL
        XOR     A
        RST     $30
        RST     $30
        PUSH    AF
        LD      HL,Saved
        LD      DE,VEC
        LD      BC,3
        LDIR
        POP     AF
        CP      2
        LD      DE,Fail
        JR      NZ,.print
        LD      DE,Msg
.print: LD      C,9
        CALL    BDOS
        RET
Handler:
        INC     A
        RET

Saved:  DS      3
Msg:    DB      "RST30 OK",13,10,"$"
Fail:   DB      "RST30 FAIL",13,10,"$"
