VDPCTL EQU $00BF
VDPDAT EQU $00BE
GLCCMD EQU $0007
        ORG $0100
        LD   A,$02
        OUT  (VDPCTL),A
        LD   A,$80
        OUT  (VDPCTL),A
        LD   A,$80
        OUT  (VDPCTL),A
        LD   A,$81
        OUT  (VDPCTL),A
        XOR  A
        OUT  (VDPCTL),A
        LD   A,$40
        OUT  (VDPCTL),A
        LD   BC,$0800
ZERO:
        XOR  A
        OUT  (VDPDAT),A
        DEC  BC
        LD   A,B
        OR   C
        JR   NZ,ZERO
        LD   A,$34
        OUT  (GLCCMD),A
        LD   B,$00
WAIT:
        DJNZ WAIT
        LD   A,$30
        OUT  (GLCCMD),A
        LD   B,$00
WAIT2:
        DJNZ WAIT2
        LD   A,$08
        OUT  (GLCCMD),A
        LD   B,$00
WAIT3:
        DJNZ WAIT3
        JP   $0000
