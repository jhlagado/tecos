BDOS EQU $0005
        ORG $0100
        LD   DE,DRAW
        LD   C,$09
        JP   BDOS
DRAW:
        DB   $1B
        DB   "[2J"
        DB   $1B
        DB   "[Htop"
        DB   $1B
        DB   "[5;1Hbottom"
        DB   $1B
        DB   "[2;4r"
        DB   $1B
        DB   "[2;1Ha"
        DB   $0D,$0A
        DB   "b"
        DB   $0D,$0A
        DB   "c"
        DB   $0D,$0A
        DB   "d"
        DB   $1B
        DB   "[r"
        DB   $1B
        DB   "[10;1H$"
