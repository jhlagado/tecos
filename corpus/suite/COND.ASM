; COND.COM: JP cc, JR cc, DJNZ and CALL cc, both taken and not taken, each
; with two successors. Prints COND OK and the count it reached.

BDOS    EQU     $0005

        ORG     $0100
Start:  LD      C,0                     ; count of branches taken
        XOR     A                       ; Z set, C clear
        JP      NZ,Bad                  ; not taken
        JP      Z,.z1                   ; taken
        JP      Bad
.z1:    INC     C
        JR      C,Bad                   ; not taken
        JR      NC,.z2                  ; taken
        JR      Bad
.z2:    INC     C
        XOR     A                       ; Z set again
        CALL    NZ,Bad                  ; not taken
        CALL    Z,Count                 ; taken
        LD      B,3
.loop:  DJNZ    .loop                   ; taken twice, then falls through
        XOR     A                       ; parity even, sign clear
        JP      PE,.pe                  ; taken
        JP      Bad
.pe:    JP      M,Bad                   ; not taken
        LD      A,C
        ADD     A,'0'
        LD      (Digit),A
        LD      DE,Msg
        LD      C,9
        CALL    BDOS
        RET
Count:  INC     C
        RET
Bad:    LD      DE,Fail
        LD      C,9
        JP      BDOS

Msg:    DB      "COND OK "
Digit:  DB      "?",13,10,"$"
Fail:   DB      "COND FAIL",13,10,"$"
