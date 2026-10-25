; CALLS.COM: CALL nn and RST n. Installs its own handler at 0028h for RST 28h,
; calls a subroutine and the restart, and prints CALLS OK. Restores the bytes
; at 0028h before it returns.

BDOS    EQU     $0005
VEC     EQU     $0028

        ORG     $0100
Start:  LD      HL,VEC                  ; save the vector's three bytes
        LD      DE,Saved
        LD      BC,3
        LDIR
        LD      A,$C3                   ; JP Handler at 0028h
        LD      (VEC),A
        LD      HL,Handler
        LD      (VEC+1),HL
        LD      B,0
        CALL    Sub                     ; B = 1
        RST     $28                     ; B = 2
        LD      A,B
        LD      (Count),A
        LD      HL,Saved                ; put the vector back
        LD      DE,VEC
        LD      BC,3
        LDIR
        LD      A,(Count)
        CP      2
        LD      DE,Fail
        JR      NZ,.print
        LD      DE,Msg
.print: LD      C,9
        CALL    BDOS
        RET
Sub:    INC     B
        RET
Handler:
        INC     B
        RET

Saved:  DS      3
Count:  DB      0
Msg:    DB      "CALLS OK",13,10,"$"
Fail:   DB      "CALLS FAIL",13,10,"$"
