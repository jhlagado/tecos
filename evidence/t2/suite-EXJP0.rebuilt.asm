BDOS EQU $0005
        ORG $0100
START:
        LD   DE,MSG
        LD   C,$09
        CALL BDOS
        JP   $0000
MSG:
        DB   "EXIT BY JP 0"
        DB   $0D,$0A
        DB   "$"
