; EXCTLC.COM: reads a console line with BDOS function 10. A ^C typed at the
; start of the line ends the program through the ROM warm boot. Any other
; line is echoed back and the program returns.

BDOS    EQU     $0005

        ORG     $0100
Start:  LD      DE,Prompt
        LD      C,9
        CALL    BDOS
        LD      DE,Line
        LD      C,10
        CALL    BDOS
        LD      DE,Msg
        LD      C,9
        CALL    BDOS
        RET

Prompt: DB      "TYPE ^C: $"
Msg:    DB      13,10,"NO ^C",13,10,"$"
Line:   DB      16,0
        DS      16
