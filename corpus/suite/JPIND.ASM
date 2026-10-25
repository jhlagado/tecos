; JPIND.COM: JP (HL), JP (IX) and JP (IY), each with the register's value as
; its successor. Prints JPIND OK.

BDOS    EQU     $0005

        ORG     $0100
Start:  LD      HL,.one
        JP      (HL)
        JR      Bad
.one:   LD      IX,.two
        JP      (IX)
        JR      Bad
.two:   LD      IY,.three
        JP      (IY)
        JR      Bad
.three: LD      DE,Msg
        LD      C,9
        CALL    BDOS
        RET
Bad:    LD      DE,Fail
        LD      C,9
        JP      BDOS

Msg:    DB      "JPIND OK",13,10,"$"
Fail:   DB      "JPIND FAIL",13,10,"$"
