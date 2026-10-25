; HALT.COM: prints HALTING, then executes HALT with interrupts disabled. Run
; from the CCP it never returns; a debugger must stop before the HALT and
; report it.

BDOS    EQU     $0005

        ORG     $0100
Start:  LD      DE,Msg
        LD      C,9
        CALL    BDOS
        DI
Stop:   HALT
        RET

Msg:    DB      "HALTING",13,10,"$"
