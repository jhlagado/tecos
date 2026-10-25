BDOS EQU $0005
        ORG $0100
START:
        LD   B,$05
WAIT:
        DJNZ WAIT
        LD   A,$03
SPIN:
        DEC  A
        JR   NZ,SPIN
        LD   DE,MSG
        LD   C,$09
        CALL BDOS
        RET
MSG:
        DB   "SELFLOOP OK"
        DB   $0D,$0A
        DB   "$"
