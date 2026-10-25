BDOS EQU $0005
        ORG $0100
START:
        EI
        LD   BC,$07D0
.WAIT:
        DEC  BC
        LD   A,B
        OR   C
        JR   NZ,.WAIT
        DI
        LD   DE,MSG
        LD   C,$09
        CALL BDOS
        RET
MSG:
        DB   "EI OK"
        DB   $0D,$0A
        DB   "$"
