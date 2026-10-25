BDOS EQU $0005
        ORG $0100
WAIT:
        LD   E,$FF
        LD   C,$06
        CALL BDOS
        OR   A
        JR   Z,WAIT
        RET
