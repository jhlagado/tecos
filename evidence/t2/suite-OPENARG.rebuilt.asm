FCB EQU $005C
BDOS EQU $0005
DMA EQU $0080
        ORG $0100
START:
        XOR  A
        LD   (FCB+32),A
        LD   DE,FCB
        LD   C,$0F
        CALL BDOS
        INC  A
        LD   DE,NOFILE
        JR   Z,.PRINT
        LD   DE,FCB
        LD   C,$14
        CALL BDOS
        LD   HL,DMA
        LD   B,$80
.FIND:
        LD   A,(HL)
        CP   $0D
        JR   Z,.END
        INC  HL
        DJNZ .FIND
.END:
        LD   (HL),$24
        LD   DE,DMA
        LD   C,$09
        CALL BDOS
        LD   DE,CRLF
.PRINT:
        LD   C,$09
        CALL BDOS
        RET
NOFILE:
        DB   "NO FILE"
CRLF:
        DB   $0D,$0A
        DB   "$"
