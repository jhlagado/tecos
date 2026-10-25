; RETS.COM: RET, RET cc taken and not taken, RETI and RETN, each returning to
; the word on the stack. Prints RETS OK.

BDOS    EQU     $0005

        ORG     $0100
Start:  LD      B,0
        CALL    R1
        CALL    R2
        CALL    R3
        CALL    R4
        LD      A,B
        CP      4
        LD      DE,Fail
        JR      NZ,.print
        LD      DE,Msg
.print: LD      C,9
        CALL    BDOS
        RET
R1:     INC     B
        RET                             ; plain
R2:     INC     B
        XOR     A
        RET     NZ                      ; not taken
        RET     Z                       ; taken
R3:     INC     B
        RETI
R4:     INC     B
        RETN

Msg:    DB      "RETS OK",13,10,"$"
Fail:   DB      "RETS FAIL",13,10,"$"
