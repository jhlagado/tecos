        ORG $0100
START:
        LD   DE,MESSAGE
        LD   C,$09
        CALL $0005
        RET
MESSAGE:
        DB   "HELLO FROM THE CP/M RECIPE"
        DB   $0D,$0A
        DB   "$"
