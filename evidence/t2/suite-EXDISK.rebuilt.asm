BDOS EQU $0005
        ORG $0100
START:
        LD   DE,MSG
        LD   C,$09
        CALL BDOS
        LD   HL,FCB
        LD   DE,$005C
        LD   BC,$0024
        LDIR
        LD   DE,$005C
        LD   C,$0F
        CALL BDOS
        LD   DE,BACK
        LD   C,$09
        CALL BDOS
        RET
MSG:
        DB   "OPENING P:NOFILE"
        DB   $0D,$0A
        DB   "$"
BACK:
        DB   "BDOS RETURNED"
        DB   $0D,$0A
        DB   "$"
FCB:
        DB   $10
        DB   "NOFILE     ",$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
