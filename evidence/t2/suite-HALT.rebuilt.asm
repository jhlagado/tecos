BDOS EQU $0005
        ORG $0100
START:
        LD   DE,MSG
        LD   C,$09
        CALL BDOS
        DI
STOP:
        HALT
        RET
MSG:
        DB   "HALTING"
        DB   $0D,$0A
        DB   "$"
