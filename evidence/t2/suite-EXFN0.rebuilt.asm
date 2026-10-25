BDOS EQU $0005
        ORG $0100
START:
        LD   DE,MSG
        LD   C,$09
        CALL BDOS
        LD   C,$00
        CALL BDOS
        DB   $76
MSG:
        DB   "EXIT BY FUNCTION 0"
        DB   $0D,$0A
        DB   "$"
