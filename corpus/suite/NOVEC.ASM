; NOVEC.COM: ignores the BDOS address at 0006h and assumes TEC-OS's TPA top,
; filling 8000h-B3FFh with E5h, where a debugger relocated below the BDOS
; lives. Run from the CCP it prints NOVEC DONE and returns.

BDOS    EQU     $0005

        ORG     $0100
Start:  LD      HL,$8000
        LD      DE,$8001
        LD      BC,$B400-$8000-1
        LD      (HL),$E5
        LDIR
        LD      DE,Msg
        LD      C,9
        CALL    BDOS
        RET

Msg:    DB      "NOVEC DONE",13,10,"$"
