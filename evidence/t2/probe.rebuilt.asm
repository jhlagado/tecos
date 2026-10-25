BDOS EQU $0005
NREC EQU $012C
DMA EQU $0080
FCB EQU $005C
STACK EQU $049B
        ORG $0100
        LD   SP,STACK
T01:
        LD   C,$0C
        CALL BDOS
        LD   A,L
        CP   $22
        CALL RESULT
T02:
        LD   HL,NPROBE
        CALL SETFCB
        LD   C,$13
        CALL FCBCALL
        LD   C,$16
        CALL FCBCALL
        INC  A
        CALL NZOK
T03:
        LD   HL,$0000
        LD   (RECNO),HL
.WR:
        CALL FILLREC
        LD   C,$15
        CALL FCBCALL
        OR   A
        JR   NZ,.WRF
        LD   HL,(RECNO)
        INC  HL
        LD   (RECNO),HL
        LD   DE,NREC
        OR   A
        SBC  HL,DE
        JR   NZ,.WR
        XOR  A
.WRF:
        CALL RESULT
T04:
        LD   C,$10
        CALL FCBCALL
        INC  A
        CALL NZOK
T05:
        LD   HL,NPROBE
        CALL SETFCB
        LD   C,$0F
        CALL FCBCALL
        INC  A
        JR   Z,.RDF
        LD   HL,$0000
        LD   (RECNO),HL
.RD:
        LD   C,$14
        CALL FCBCALL
        OR   A
        JR   NZ,.RDF
        CALL CHKREC
        JR   NZ,.RDF
        LD   HL,(RECNO)
        INC  HL
        LD   (RECNO),HL
        LD   DE,NREC
        OR   A
        SBC  HL,DE
        JR   NZ,.RD
        LD   C,$14
        CALL FCBCALL
        CP   $01
        JR   .RDR
.RDF:
        OR   $01
.RDR:
        CALL RESULT
T06:
        LD   HL,$00C8
        CALL RNDREAD
        CALL RESULT
T07:
        LD   HL,$0005
        LD   (RECNO),HL
        CALL FILLREC
        LD   A,$A5
        LD   (DMA+2),A
        LD   HL,$0005
        LD   (FCB+33),HL
        XOR  A
        LD   (FCB+35),A
        LD   C,$22
        CALL FCBCALL
        OR   A
        JR   NZ,.RWF
        LD   HL,$0004
        CALL RNDREAD
        JR   NZ,.RWF
        LD   HL,$0006
        CALL RNDREAD
        JR   NZ,.RWF
        LD   HL,$0005
        LD   (FCB+33),HL
        LD   C,$21
        CALL FCBCALL
        OR   A
        JR   NZ,.RWF
        LD   A,(DMA+2)
        CP   $A5
.RWF:
        CALL RESULT
T08:
        LD   C,$23
        CALL FCBCALL
        LD   HL,(FCB+33)
        LD   DE,NREC
        OR   A
        SBC  HL,DE
        CALL RESULT
T09:
        LD   HL,$03E8
        LD   (RECNO),HL
        CALL FILLREC
        LD   HL,$03E8
        LD   (FCB+33),HL
        XOR  A
        LD   (FCB+35),A
        LD   C,$22
        CALL FCBCALL
        OR   A
        CALL RESULT
T10:
        LD   C,$10
        CALL FCBCALL
        INC  A
        JR   Z,.SZF
        LD   HL,NPROBE
        CALL SETFCB
        LD   C,$0F
        CALL FCBCALL
        INC  A
        JR   Z,.SZF
        LD   C,$23
        CALL FCBCALL
        LD   HL,(FCB+33)
        LD   (SIZEW),HL
        LD   DE,$03E9
        OR   A
        SBC  HL,DE
        JR   .SZR
.SZF:
        OR   $01
.SZR:
        CALL RESULT
T11:
        LD   HL,$03E8
        CALL RNDREAD
        JR   NZ,.SPF
        LD   HL,$0000
        CALL RNDREAD
        JR   NZ,.SPF
        LD   C,$10
        CALL FCBCALL
        INC  A
        JR   Z,.SPF
        XOR  A
        JR   .SPR
.SPF:
        OR   $01
.SPR:
        CALL RESULT
T12:
        LD   HL,NPROBE
        CALL SETFCB
        LD   HL,NPROBE2
        LD   DE,FCB+16
        LD   BC,$000C
        LDIR
        LD   C,$17
        CALL FCBCALL
        INC  A
        JR   Z,.RNF
        LD   HL,NPROBE
        CALL SETFCB
        LD   C,$0F
        CALL FCBCALL
        INC  A
        JR   NZ,.RNF
        XOR  A
        JR   .RNR
.RNF:
        OR   $01
.RNR:
        CALL RESULT
T13:
        LD   HL,NWILD
        CALL SETFCB
        LD   C,$11
        CALL FCBCALL
        INC  A
        JR   Z,.SRF
        DEC  A
        ADD  A,A
        ADD  A,A
        ADD  A,A
        ADD  A,A
        ADD  A,A
        LD   L,A
        LD   H,$00
        LD   DE,DMA+1
        ADD  HL,DE
        LD   DE,NPROBE2+1
        LD   B,$0B
.SRC:
        LD   A,(DE)
        CP   (HL)
        JR   NZ,.SRF
        INC  HL
        INC  DE
        DJNZ .SRC
        XOR  A
        JR   .SRR
.SRF:
        OR   $01
.SRR:
        CALL RESULT
T14:
        LD   E,$03
        LD   C,$20
        CALL BDOS
        LD   HL,NU3
        CALL SETFCB
        LD   C,$16
        CALL FCBCALL
        INC  A
        JR   Z,.USF
        LD   C,$10
        CALL FCBCALL
        LD   E,$00
        LD   C,$20
        CALL BDOS
        LD   HL,NU3
        CALL SETFCB
        LD   C,$0F
        CALL FCBCALL
        INC  A
        JR   NZ,.USF
        LD   E,$03
        LD   C,$20
        CALL BDOS
        LD   HL,NU3
        CALL SETFCB
        LD   C,$13
        CALL FCBCALL
        LD   E,$00
        LD   C,$20
        CALL BDOS
        XOR  A
        JR   .USR
.USF:
        OR   $01
.USR:
        CALL RESULT
T15:
        LD   E,$01
        LD   C,$0E
        CALL BDOS
        LD   C,$19
        CALL BDOS
        CP   $01
        JR   NZ,.DBF
        LD   HL,NBFILE
        CALL SETFCB
        LD   C,$13
        CALL FCBCALL
        LD   C,$16
        CALL FCBCALL
        INC  A
        JR   Z,.DBF
        LD   C,$10
        CALL FCBCALL
        INC  A
        JR   Z,.DBF
        LD   E,$00
        LD   C,$0E
        CALL BDOS
        XOR  A
        JR   .DBR
.DBF:
        OR   $01
.DBR:
        CALL RESULT
T16:
        LD   HL,NPROBE2
        CALL SETFCB
        LD   C,$13
        CALL FCBCALL
        INC  A
        JR   Z,.DLF
        LD   HL,NPROBE2
        CALL SETFCB
        LD   C,$0F
        CALL FCBCALL
        INC  A
        JR   NZ,.DLF
        XOR  A
        JR   .DLR
.DLF:
        OR   $01
.DLR:
        CALL RESULT
        LD   DE,MDONE
        LD   C,$09
        CALL BDOS
        LD   C,$00
        JP   BDOS
SETFCB:
        LD   DE,FCB
        LD   BC,$000C
        LDIR
        LD   B,$18
        XOR  A
.Z:
        LD   (DE),A
        INC  DE
        DJNZ .Z
        RET
FCBCALL:
        LD   DE,FCB
        JP   BDOS
FILLREC:
        LD   HL,(RECNO)
        LD   (DMA),HL
        LD   A,L
        LD   HL,DMA+2
        LD   B,$7E
.F:
        LD   (HL),A
        INC  HL
        DJNZ .F
        RET
CHKREC:
        LD   HL,(DMA)
        LD   DE,(RECNO)
        OR   A
        SBC  HL,DE
        RET  NZ
        LD   A,E
        LD   HL,DMA+2
        LD   B,$7E
.C:
        CP   (HL)
        RET  NZ
        INC  HL
        DJNZ .C
        RET
RNDREAD:
        LD   (RECNO),HL
        LD   (FCB+33),HL
        XOR  A
        LD   (FCB+35),A
        LD   C,$21
        CALL FCBCALL
        OR   A
        RET  NZ
        JR   CHKREC
NZOK:
        JR   Z,RESULTF
        XOR  A
        JR   RESULT
RESULTF:
        OR   $01
RESULT:
        PUSH AF
        LD   A,(TESTNO)
        ADD  A,$01
        DAA
        LD   (TESTNO),A
        LD   E,$54
        CALL PUTC
        LD   A,(TESTNO)
        RRCA
        RRCA
        RRCA
        RRCA
        AND  $0F
        ADD  A,$30
        LD   E,A
        CALL PUTC
        LD   A,(TESTNO)
        AND  $0F
        ADD  A,$30
        LD   E,A
        CALL PUTC
        POP  AF
        LD   DE,MOK
        JR   Z,.P
        LD   DE,MFAIL
.P:
        LD   C,$09
        JP   BDOS
PUTC:
        LD   C,$02
        JP   BDOS
TESTNO:
        DB   $00
RECNO:
        DW   $0000
SIZEW:
        DW   $0000
NPROBE:
        DB   $00
        DB   "PROBE   DAT"
NPROBE2:
        DB   $00
        DB   "PROBE2  DAT"
NWILD:
        DB   $00
        DB   "????????DAT"
NU3:
        DB   $00
        DB   "U3      DAT"
NBFILE:
        DB   $00
        DB   "BFILE   DAT"
MOK:
        DB   " ok"
        DB   $0D,$0A
        DB   "$"
MFAIL:
        DB   " FAIL"
        DB   $0D,$0A
        DB   "$"
MDONE:
        DB   "DONE"
        DB   $0D,$0A
        DB   "$",$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
