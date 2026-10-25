BDOS EQU $0005
        ORG $0100
        LD   B,$06
LOOP:
        PUSH BC
WAIT:
        LD   E,$FF
        LD   C,$06
        CALL BDOS
        OR   A
        JR   Z,WAIT
        CALL HEX
        LD   E,$20
        LD   C,$02
        CALL BDOS
        POP  BC
        DJNZ LOOP
        RET
HEX:
        PUSH AF
        RRCA
        RRCA
        RRCA
        RRCA
        CALL NIB
        POP  AF
NIB:
        AND  $0F
        ADD  A,$90
        DAA
        ADC  A,$40
        DAA
        LD   E,A
        LD   C,$02
        JP   BDOS
