BDOS EQU $0005
        ORG $0100
START:
        LD   A,$05
        LD   (PATCH+1),A
        LD   A,$3C
        LD   (SLOT),A
PATCH:
        LD   A,$00
SLOT:
        NOP
        INC  A
        ADD  A,$30
        LD   (DIGIT),A
        LD   DE,MSG
        LD   C,$09
        CALL BDOS
        RET
MSG:
        DB   "SELFMOD "
DIGIT:
        DB   "?"
        DB   $0D,$0A
        DB   "$"
