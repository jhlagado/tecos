; SELFLOOP.COM: DJNZ $, whose successor equals PC while B counts down, so a
; debugger cannot put its breakpoint there and must execute the instruction
; itself. Prints SELFLOOP OK.

BDOS    EQU     $0005

        ORG     $0100
Start:  LD      B,5
Wait:   DJNZ    Wait                    ; successor is PC until B is zero
        LD      A,3
Spin:   DEC     A
        JR      NZ,Spin
        LD      DE,Msg
        LD      C,9
        CALL    BDOS
        RET

Msg:    DB      "SELFLOOP OK",13,10,"$"
