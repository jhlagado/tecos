VEC EQU $0028
BDOS EQU $0005
        ORG $0100
START:
        LD   HL,VEC
        LD   DE,SAVED
        LD   BC,$0003
        LDIR
        LD   A,$C3
        LD   (VEC),A
        LD   HL,HANDLER
        LD   (VEC+1),HL
        LD   B,$00
        CALL SUB
        RST  40
        LD   A,B
        LD   (COUNT),A
        LD   HL,SAVED
        LD   DE,VEC
        LD   BC,$0003
        LDIR
        LD   A,(COUNT)
        CP   $02
        LD   DE,FAIL
        JR   NZ,.PRINT
        LD   DE,MSG
.PRINT:
        LD   C,$09
        CALL BDOS
        RET
SUB:
        INC  B
        RET
HANDLER:
        INC  B
        RET
SAVED:
        NOP
        NOP
        NOP
COUNT:
        DB   $00
MSG:
        DB   "CALLS OK"
        DB   $0D,$0A
        DB   "$"
FAIL:
        DB   "CALLS FAIL"
        DB   $0D,$0A
        DB   "$"
