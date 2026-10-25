        ORG $0100
START:
        LD   DE,TITLE
        LD   C,$09
        CALL $0005
        LD   B,$01
COUNT:
        LD   A,B
        ADD  A,$30
        LD   E,A
        LD   C,$02
        PUSH BC
        CALL $0005
        POP  BC
        LD   E,$20
        LD   C,$02
        PUSH BC
        CALL $0005
        POP  BC
        INC  B
        LD   A,B
        CP   $06
        JR   NZ,COUNT
        LD   DE,PROMPT
        LD   C,$09
        CALL $0005
        LD   C,$01
        CALL $0005
        RET
TITLE:
        DB   $0D,$0A
        DB   "ATOM CP/M DEMO"
        DB   $0D,$0A
        DB   "Counting with a Z80 loop: $"
PROMPT:
        DB   $0D,$0A
        DB   "Press any key to return to CP/M.$"
