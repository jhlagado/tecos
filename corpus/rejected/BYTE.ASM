; A forward reference into a DB that overflows a byte.
        ORG     $0100
Start:  LD      A,Big
        RET
Big     EQU     $1234
