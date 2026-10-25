; SEQ.COM: sequential instructions of every prefix group, each with one
; successor at PC plus its length. Prints the sum it computes and returns.

BDOS    EQU     $0005

        ORG     $0100
Start:  LD      HL,Table                ; unprefixed
        LD      B,4
        XOR     A
.add:   ADD     A,(HL)
        INC     HL
        DEC     B
        JR      NZ,.add
        LD      IX,Table                ; DD prefix
        LD      IY,Table+2              ; FD prefix
        ADD     A,(IX+1)                ; DD with displacement
        ADD     A,(IY-1)                ; FD with a negative displacement
        SET     7,(IX+3)                ; DDCB
        RES     7,(IY+1)                ; FDCB
        RLC     C                       ; CB
        NEG                             ; ED
        NEG
        LD      (Sum),A
        LD      DE,(Sum)                ; ED with an address
        LD      A,E
        CALL    PutHex
        LD      DE,Crlf
        LD      C,9
        CALL    BDOS
        RET

; Print A as two hex digits.
PutHex: PUSH    AF
        RRCA
        RRCA
        RRCA
        RRCA
        CALL    .nib
        POP     AF
.nib:   AND     $0F
        ADD     A,'0'
        CP      '9'+1
        JR      C,.out
        ADD     A,7
.out:   LD      E,A
        LD      C,2
        JP      BDOS

Table:  DB      1,2,3,4
Sum:    DW      0
Crlf:   DB      13,10,"$"
