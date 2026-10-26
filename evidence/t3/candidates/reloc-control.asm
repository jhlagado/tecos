TRELOC: LD   (Delta),A
        LD   A,B
        OR   C
        RET  Z
.byte:  LD   A,(IX+0)
        LD   (Bits),A
        PUSH BC
        LD   B,8
.bit:   LD   A,(Bits)
        RLA
        LD   (Bits),A
        LD   A,(HL)
        JR   NC,.copy
        PUSH HL
        LD   HL,Delta
        ADD  A,(HL)
        POP  HL
.copy:  LD   (DE),A
        INC  HL
        INC  DE
        EX   (SP),HL
        DEC  HL
        LD   A,H
        OR   L
        EX   (SP),HL
        JR   Z,.done
        DJNZ .bit
        POP  BC
        DEC  BC
        INC  BC
        INC  IX
        PUSH BC
        POP  BC
        JR   .byte
.done:  POP  BC
        RET
Delta:  DB   0
Bits:   DB   0
