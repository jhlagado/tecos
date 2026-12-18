; MATRIX.COM: read the matrix keyboard directly, not through the BDOS, and
; record each change: +NN as key NN (hex, row * 8 + column) goes down and
; -NN as it comes up. Port FEh gives one row's columns, pressed bits low,
; for the active-low row mask on the high address byte. After eight changes
; it prints them and returns: printing while it scans would miss a key.

BDOS    EQU     $0005
EVENTS  EQU     8

        ORG     $0100
SCAN:   LD      IX,STATE
        LD      D,$FE           ; the first row's mask
        LD      E,0             ; and its first key
ROW:    LD      B,D
        LD      C,$FE
        IN      A,(C)
        CPL                     ; pressed bits high
        LD      H,A             ; the row now
        XOR     (IX+0)
        LD      L,A             ; its changed columns
        LD      (IX+0),H
        LD      B,8
COL:    SRL     L
        JR      NC,NEXT
        PUSH    HL
        LD      A,'-'
        BIT     0,H
        JR      Z,SIGN
        LD      A,'+'
SIGN:   LD      HL,(LOGP)
        LD      (HL),A          ; the sign, then the key
        INC     HL
        LD      (HL),E
        INC     HL
        LD      (LOGP),HL
        POP     HL
        LD      A,(COUNT)
        INC     A
        LD      (COUNT),A
        CP      EVENTS
        JR      Z,SHOW
NEXT:   SRL     H
        INC     E
        DJNZ    COL
        INC     IX
        RLC     D               ; the next row; NC after the eighth
        JR      C,ROW
        JR      SCAN

SHOW:   LD      HL,LOG
        LD      B,EVENTS
SHOW1:  PUSH    BC
        LD      A,(HL)
        INC     HL
        PUSH    HL
        CALL    PUT
        POP     HL
        LD      A,(HL)
        INC     HL
        PUSH    HL
        CALL    HEX
        LD      A,' '
        CALL    PUT
        POP     HL
        POP     BC
        DJNZ    SHOW1
        RET

HEX:    PUSH    AF
        RRCA
        RRCA
        RRCA
        RRCA
        CALL    NIB
        POP     AF
NIB:    AND     $0F
        ADD     A,$90
        DAA
        ADC     A,$40
        DAA
PUT:    LD      E,A
        LD      C,2
        JP      BDOS

COUNT:  DB      0
LOGP:   DW      LOG
STATE:  DB      0,0,0,0,0,0,0,0
LOG:    DS      2*EVENTS
