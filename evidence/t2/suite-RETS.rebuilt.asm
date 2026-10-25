BDOS EQU $0005
        ORG $0100
START:
        LD   B,$00
        CALL R1
        CALL R2
        CALL R3
        CALL R4
        LD   A,B
        CP   $04
        LD   DE,FAIL
        JR   NZ,.PRINT
        LD   DE,MSG
.PRINT:
        LD   C,$09
        CALL BDOS
        RET
R1:
        INC  B
        RET
R2:
        INC  B
        XOR  A
        RET  NZ
        RET  Z
R3:
        INC  B
        RETI
R4:
        INC  B
        RETN
MSG:
        DB   "RETS OK"
        DB   $0D,$0A
        DB   "$"
FAIL:
        DB   "RETS FAIL"
        DB   $0D,$0A
        DB   "$"
