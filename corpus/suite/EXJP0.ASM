; EXJP0.COM: leaves by JP 0, through the RAM BIOS table's WBOOT entry.

BDOS    EQU     $0005

        ORG     $0100
Start:  LD      DE,Msg
        LD      C,9
        CALL    BDOS
        JP      0

Msg:    DB      "EXIT BY JP 0",13,10,"$"
