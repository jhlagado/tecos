; STACK2.COM: runs with its own stack two bytes from full. The stack holds
; one return address and two free bytes, with a guard of 8 bytes of 55h
; below it. A breakpoint costs the program two bytes of stack, so a debugger
; stopping in Leaf must leave the guard whole. Prints STACK2 OK or STACK2
; GUARD.

BDOS    EQU     $0005

        ORG     $0100
Start:  LD      (Saved),SP
        LD      SP,Top
        CALL    Leaf                    ; uses the two free bytes
        LD      SP,(Saved)
        LD      HL,Guard
        LD      B,8
.check: LD      A,(HL)
        CP      $55
        JR      NZ,.bad
        INC     HL
        DJNZ    .check
        LD      DE,Msg
        JR      .print
.bad:   LD      DE,Fail
.print: LD      C,9
        CALL    BDOS
        RET
Leaf:   NOP
        RET

Saved:  DW      0
Guard:  DB      $55,$55,$55,$55,$55,$55,$55,$55
Stack:  DS      4                       ; Leaf's return address, two free
Top:
Msg:    DB      "STACK2 OK",13,10,"$"
Fail:   DB      "STACK2 GUARD",13,10,"$"
