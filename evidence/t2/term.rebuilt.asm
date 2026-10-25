BDOS EQU $0005
        ORG $0100
        LD   DE,DRAW
        LD   C,$09
        CALL BDOS
        LD   A,($0080)
        OR   A
        RET  Z
        LD   B,$1E
        LD   A,$30
        LD   (LINE+2),A
LOOP:
        PUSH BC
        LD   DE,LINE
        LD   C,$09
        CALL BDOS
        LD   HL,LINE+2
        INC  (HL)
        LD   A,(HL)
        CP   $3A
        JR   NZ,NEXT
        LD   (HL),$30
        DEC  HL
        INC  (HL)
NEXT:
        POP  BC
        DJNZ LOOP
        RET
DRAW:
        DB   $1B
        DB   "[2J"
        DB   $1B
        DB   "[HABCDEFG"
        DB   $1B
        DB   "[1;3H"
        DB   $1B
        DB   "[K"
        DB   $1B
        DB   "[5;10HX"
        DB   $1B
        DB   "[7mR"
        DB   $1B
        DB   "[0m"
        DB   $0D,$0A
        DB   "$"
LINE:
        DB   "L00"
        DB   $0D,$0A
        DB   "$"
