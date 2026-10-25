BDOS EQU $0005
        ORG $0100
START:
        LD   C,$00
        XOR  A
        JP   NZ,BAD
        JP   Z,.Z1
        JP   BAD
.Z1:
        INC  C
        JR   C,BAD
        JR   NC,.Z2
        JR   BAD
.Z2:
        INC  C
        XOR  A
        CALL NZ,BAD
        CALL Z,COUNT
        LD   B,$03
.LOOP:
        DJNZ .LOOP
        XOR  A
        JP   PE,.PE
        JP   BAD
.PE:
        JP   M,BAD
        LD   A,C
        ADD  A,$30
        LD   (DIGIT),A
        LD   DE,MSG
        LD   C,$09
        CALL BDOS
        RET
COUNT:
        INC  C
        RET
BAD:
        LD   DE,FAIL
        LD   C,$09
        JP   BDOS
MSG:
        DB   "COND OK "
DIGIT:
        DB   "?"
        DB   $0D,$0A
        DB   "$"
FAIL:
        DB   "COND FAIL"
        DB   $0D,$0A
        DB   "$"
