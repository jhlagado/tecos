BDOS EQU $0005
        ORG $0100
        LD   DE,DRAW
        LD   C,$09
        CALL BDOS
        LD   C,$0B
        JP   BDOS
DRAW:
        DB   $1B
        DB   "[2J"
        DB   $1B
        DB   "[HL1"
        DB   $0D,$0A
        DB   "L2"
        DB   $0D,$0A
        DB   "L3"
        DB   $1B
        DB   "[1;1H"
        DB   $1B
        DB   "[M$"
