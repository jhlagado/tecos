; SELFMOD.COM: patches the immediate of an instruction it then runs, and
; replaces a NOP with an INC A. The listing of the patched code must show
; the bytes in memory, not the source. Prints SELFMOD 7.

BDOS    EQU     $0005

        ORG     $0100
Start:  LD      A,5
        LD      (Patch+1),A             ; LD A,0 becomes LD A,5
        LD      A,$3C                   ; INC A
        LD      (Slot),A
Patch:  LD      A,0
Slot:   NOP
        INC     A
        ADD     A,'0'
        LD      (Digit),A
        LD      DE,Msg
        LD      C,9
        CALL    BDOS
        RET

Msg:    DB      "SELFMOD "
Digit:  DB      "?",13,10,"$"
