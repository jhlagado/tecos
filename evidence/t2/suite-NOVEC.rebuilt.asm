BDOS EQU $0005
        ORG $0100
START:
        LD   HL,$8000
        LD   DE,$8001
        LD   BC,$33FF
        LD   (HL),$E5
        LDIR
        LD   DE,MSG
        LD   C,$09
        CALL BDOS
        RET
MSG:
        DB   "NOVEC DONE"
        DB   $0D,$0A
        DB   "$"
