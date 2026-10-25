BDOS EQU $0005
        ORG $0100
        LD   HL,TEXT
PUNCH:
        LD   A,(HL)
        OR   A
        JR   Z,READ
        PUSH HL
        LD   E,A
        LD   C,$04
        CALL BDOS
        POP  HL
        INC  HL
        JR   PUNCH
READ:
        LD   B,$03
RLOOP:
        PUSH BC
        LD   C,$03
        CALL BDOS
        CALL HEX
        LD   E,$20
        LD   C,$02
        CALL BDOS
        POP  BC
        DJNZ RLOOP
        RET
HEX:
        PUSH AF
        RRCA
        RRCA
        RRCA
        RRCA
        CALL NIB
        POP  AF
NIB:
        AND  $0F
        ADD  A,$90
        DAA
        ADC  A,$40
        DAA
        LD   E,A
        LD   C,$02
        JP   BDOS
TEXT:
        DB   "PUN"
        DB   $00
