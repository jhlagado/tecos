BDOS EQU $0005
        ORG $0100
START:
        LD   DE,MSG
        LD   C,$09
        CALL BDOS
        RET
MSG:
        DB   "EXIT BY RET"
        DB   $0D,$0A
        DB   "$"
