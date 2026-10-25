; EXDISK.COM: selects drive P:, which the card does not have, and opens a
; file there. TEC-OS reports the BDOS error, waits for a key and ends the
; program through the ROM warm boot.

BDOS    EQU     $0005

        ORG     $0100
Start:  LD      DE,Msg
        LD      C,9
        CALL    BDOS
        LD      HL,Fcb
        LD      DE,$005C
        LD      BC,36
        LDIR
        LD      DE,$005C
        LD      C,15                    ; open P:NOFILE
        CALL    BDOS
        LD      DE,Back
        LD      C,9
        CALL    BDOS
        RET

Msg:    DB      "OPENING P:NOFILE",13,10,"$"
Back:   DB      "BDOS RETURNED",13,10,"$"
Fcb:    DB      16,"NOFILE     "
        DS      24
