FCB2 EQU $006C
FCB1 EQU $005C
BDOS EQU $0005
DMA EQU $0080
        ORG $0100
START:
        LD   HL,FCB2
        LD   DE,DEST
        LD   BC,$0010
        LDIR
        XOR  A
        LD   (FCB1+32),A
        LD   (DEST+32),A
        LD   DE,FCB1
        LD   C,$0F
        CALL BDOS
        INC  A
        LD   DE,MNOSRC
        JR   Z,FAIL
        LD   DE,DEST
        LD   C,$13
        CALL BDOS
        LD   DE,DEST
        LD   C,$16
        CALL BDOS
        INC  A
        LD   DE,MNODST
        JR   Z,FAIL
        LD   HL,$0000
        LD   (COUNT),HL
LOOP:
        LD   DE,DMA
        LD   C,$1A
        CALL BDOS
        LD   DE,FCB1
        LD   C,$14
        CALL BDOS
        OR   A
        JR   NZ,DONE
        LD   DE,DEST
        LD   C,$15
        CALL BDOS
        OR   A
        LD   DE,MWRITE
        JR   NZ,FAIL
        LD   HL,(COUNT)
        INC  HL
        LD   (COUNT),HL
        JR   LOOP
DONE:
        LD   DE,DEST
        LD   C,$10
        CALL BDOS
        INC  A
        LD   DE,MCLOSE
        JR   Z,FAIL
        LD   DE,MCOPIED
        LD   C,$09
        CALL BDOS
        LD   A,(COUNT+1)
        CALL HEX
        LD   A,(COUNT)
        CALL HEX
        LD   DE,MCRLF
FAIL:
        LD   C,$09
        JP   BDOS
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
COUNT:
        DW   $0000
MNOSRC:
        DB   "NO SOURCE"
        DB   $0D,$0A
        DB   "$"
MNODST:
        DB   "CANNOT MAKE DEST"
        DB   $0D,$0A
        DB   "$"
MWRITE:
        DB   "WRITE ERROR"
        DB   $0D,$0A
        DB   "$"
MCLOSE:
        DB   "CLOSE ERROR"
        DB   $0D,$0A
        DB   "$"
MCOPIED:
        DB   "COPIED $"
MCRLF:
        DB   $0D,$0A
        DB   "$"
DEST:
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
