BDOS EQU $0005
        ORG $0100
START:
        LD   HL,.ONE
        JP   (HL)
        JR   BAD
.ONE:
        LD   IX,.TWO
        JP   (IX)
        JR   BAD
.TWO:
        LD   IY,.THREE
        JP   (IY)
        JR   BAD
.THREE:
        LD   DE,MSG
        LD   C,$09
        CALL BDOS
        RET
BAD:
        LD   DE,FAIL
        LD   C,$09
        JP   BDOS
MSG:
        DB   "JPIND OK"
        DB   $0D,$0A
        DB   "$"
FAIL:
        DB   "JPIND FAIL"
        DB   $0D,$0A
        DB   "$"
