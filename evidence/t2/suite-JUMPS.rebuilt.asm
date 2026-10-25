BDOS EQU $0005
        ORG $0100
START:
        JP   FAR
BACK:
        JR   DONE
        DB   $76
FAR:
        JR   BACK
DONE:
        LD   DE,MSG
        LD   C,$09
        JP   BDOS
MSG:
        DB   "JUMPS OK"
        DB   $0D,$0A
        DB   "$"
