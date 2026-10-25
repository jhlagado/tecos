; OPENARG.COM: opens the file named on its command line through the default
; FCB at 005Ch, whose type field holds 0066h, and prints its first record up
; to the first carriage return. Prints NO FILE if the open fails.

BDOS    EQU     $0005
FCB     EQU     $005C
DMA     EQU     $0080

        ORG     $0100
Start:  XOR     A
        LD      (FCB+32),A              ; current record
        LD      DE,FCB
        LD      C,15
        CALL    BDOS
        INC     A
        LD      DE,NoFile
        JR      Z,.print
        LD      DE,FCB
        LD      C,20                    ; read the first record into 0080h
        CALL    BDOS
        LD      HL,DMA
        LD      B,128
.find:  LD      A,(HL)
        CP      13
        JR      Z,.end
        INC     HL
        DJNZ    .find
.end:   LD      (HL),'$'
        LD      DE,DMA
        LD      C,9
        CALL    BDOS
        LD      DE,Crlf
.print: LD      C,9
        CALL    BDOS
        RET

NoFile: DB      "NO FILE"
Crlf:   DB      13,10,"$"
