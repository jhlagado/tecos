BDOS EQU $0005
        ORG $0100
START:
        LD   (SAVED),SP
        LD   SP,TOP
        CALL LEAF
        LD   SP,(SAVED)
        LD   HL,GUARD
        LD   B,$08
.CHECK:
        LD   A,(HL)
        CP   $55
        JR   NZ,.BAD
        INC  HL
        DJNZ .CHECK
        LD   DE,MSG
        JR   .PRINT
.BAD:
        LD   DE,FAIL
.PRINT:
        LD   C,$09
        CALL BDOS
        RET
LEAF:
        NOP
        RET
SAVED:
        DW   $0000
GUARD:
        DB   $55,$55,$55,$55,$55,$55,$55,$55
STACK:
        DB   $00,$00,$00,$00
MSG:
TOP:
        DB   "STACK2 OK"
        DB   $0D,$0A
        DB   "$"
FAIL:
        DB   "STACK2 GUARD"
        DB   $0D,$0A
        DB   "$"
