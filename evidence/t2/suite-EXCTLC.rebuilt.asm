BDOS EQU $0005
        ORG $0100
START:
        LD   DE,PROMPT
        LD   C,$09
        CALL BDOS
        LD   DE,LINE
        LD   C,$0A
        CALL BDOS
        LD   DE,MSG
        LD   C,$09
        CALL BDOS
        RET
PROMPT:
        DB   "TYPE ^C: $"
MSG:
        DB   $0D,$0A
        DB   "NO ^C"
        DB   $0D,$0A
        DB   "$"
LINE:
        DB   $10,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00
