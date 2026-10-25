BDOS EQU $0005
        ORG $0100
START:
        LD   HL,TABLE
        LD   B,$04
        XOR  A
.ADD:
        ADD  A,(HL)
        INC  HL
        DEC  B
        JR   NZ,.ADD
        LD   IX,TABLE
        LD   IY,TABLE+2
        ADD  A,(IX+1)
        ADD  A,(IY-1)
        SET  7,(IX+3)
        RES  7,(IY+1)
        RLC  C
        NEG
        NEG
        LD   (SUM),A
        LD   DE,(SUM)
        LD   A,E
        CALL PUTHEX
        LD   DE,CRLF
        LD   C,$09
        CALL BDOS
        RET
PUTHEX:
        PUSH AF
        RRCA
        RRCA
        RRCA
        RRCA
        CALL .NIB
        POP  AF
.NIB:
        AND  $0F
        ADD  A,$30
        CP   $3A
        JR   C,.OUT
        ADD  A,$07
.OUT:
        LD   E,A
        LD   C,$02
        JP   BDOS
TABLE:
        DB   $01,$02,$03,$04
SUM:
        DW   $0000
CRLF:
        DB   $0D,$0A
        DB   "$"
