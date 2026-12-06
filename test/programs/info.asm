; INFO: print what TN_INFO returns, as
; B=bb L=ll H=hh in hex and a new line:
; B the devices and the display that is
; the console, L columns and H rows.

%INCLUDE "../../src/abi.inc"

BDOS    EQU     $0005

        ORG     $0100
        LD      C,TN_INFO
        CALL    TEC_SVC
        PUSH    HL
        LD      A,'B'
        CALL    FIELD           ; B=bb
        POP     HL
        PUSH    HL
        LD      B,L
        LD      A,'L'
        CALL    FIELD           ; L=ll
        POP     HL
        LD      B,H
        LD      A,'H'
        CALL    FIELD           ; H=hh
        LD      DE,CRLF
        LD      C,9
        JP      BDOS

; Print A, "=", B in hex and a space.

FIELD:
        CALL    PUTC
        LD      A,'='
        CALL    PUTC
        LD      A,B
        RRCA
        RRCA
        RRCA
        RRCA
        CALL    NIB
        LD      A,B
        CALL    NIB
        LD      A,' '

; Print A, keeping B.

PUTC:
        PUSH    BC
        LD      E,A
        LD      C,2
        CALL    BDOS
        POP     BC
        RET

; Print A's low four bits in hex.

NIB:
        AND     $0F
        ADD     A,'0'
        CP      '9'+1
        JR      C,PUTC
        ADD     A,7
        JR      PUTC

CRLF:   DB      13,10,"$"
