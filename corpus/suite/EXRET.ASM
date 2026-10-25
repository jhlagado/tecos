; EXRET.COM: leaves by RET to the address its caller pushed.

BDOS    EQU     $0005

        ORG     $0100
Start:  LD      DE,Msg
        LD      C,9
        CALL    BDOS
        RET

Msg:    DB      "EXIT BY RET",13,10,"$"
