VEC EQU $0030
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
        XOR  A
        RST  48
        RST  48
        PUSH AF
        LD   HL,SAVED
        LD   DE,VEC
        LD   BC,$0003
        LDIR
        POP  AF
        CP   $02
        LD   DE,FAIL
        JR   NZ,.PRINT
        LD   DE,MSG
.PRINT:
        LD   C,$09
        CALL BDOS
        RET
HANDLER:
        INC  A
        RET
SAVED:
        NOP
        NOP
        NOP
MSG:
        DB   "RST30 OK"
        DB   $0D,$0A
        DB   "$"
FAIL:
        DB   "RST30 FAIL"
        DB   $0D,$0A
        DB   "$"
