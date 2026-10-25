; EI.COM: enables interrupts for a while, as a program driving a device
; might, then disables them and returns. Under IM 1 an interrupt runs the
; EI; RETI at 0038h.

BDOS    EQU     $0005

        ORG     $0100
Start:  EI
        LD      BC,2000
.wait:  DEC     BC
        LD      A,B
        OR      C
        JR      NZ,.wait
        DI
        LD      DE,Msg
        LD      C,9
        CALL    BDOS
        RET

Msg:    DB      "EI OK",13,10,"$"
