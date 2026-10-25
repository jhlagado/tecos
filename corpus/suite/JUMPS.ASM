; JUMPS.COM: unconditional JP nn and JR e, each with the one successor at its
; target. Prints JUMPS OK.

BDOS    EQU     $0005

        ORG     $0100
Start:  JP      Far
Back:   JR      Done
        DB      $76                     ; never reached: HALT
Far:    JR      Back
Done:   LD      DE,Msg
        LD      C,9
        JP      BDOS                    ; tail jump to 0005h

Msg:    DB      "JUMPS OK",13,10,"$"
