; EXFN0.COM: leaves by BDOS function 0.

BDOS    EQU     $0005

        ORG     $0100
Start:  LD      DE,Msg
        LD      C,9
        CALL    BDOS
        LD      C,0
        CALL    BDOS
        DB      $76                     ; never reached: HALT

Msg:    DB      "EXIT BY FUNCTION 0",13,10,"$"
