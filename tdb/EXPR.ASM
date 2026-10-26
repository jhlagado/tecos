; Command arguments: addresses as a symbol, Owner.private, $hex or decimal,
; plus or minus one constant; and the commas between arguments.

;@ROUTINE OUT A,HL
; The next argument's first character, after spaces, at HL; inPtr stays.

argPeek: ; Look.
    LD   HL,(inPtr)                     ; The line.
    JR   skipSp                         ; Past spaces.

;@ROUTINE OUT A,ZERO
; Skip spaces and one comma at inPtr. Zero set when no argument follows.

argNext: ; Move to the next argument.
    CALL argPeek                        ; Past spaces.
    CP   ','                            ; A comma?
    JR   NZ,.at                         ; No.
    INC  HL                             ; Skip it.
    CALL skipSp                         ; And spaces.
.at: ; Here the argument starts.
    LD   (inPtr),HL                     ; Keep the place.
    OR   A                              ; Zero at the end of the line.
    RET                                 ; Return.

;@ROUTINE OUT HL,CARRY
; Read an address at inPtr: a term, then + or - and a number. Carry if
; there is none or it cannot be read; the command fails.

getAddr: ; An address.
    CALL argNext                        ; Any?
    SCF                                 ; None: fail.
    RET  Z                              ; Return.
    CALL getTerm                        ; The first term.
    RET  C                              ; Not readable.
.more: ; An addend?
    PUSH HL                             ; Keep the value.
    LD   HL,(inPtr)                     ; What follows.
    LD   A,(HL)                         ; One character.
    CP   '+'                            ; Plus?
    JR   Z,.add                         ; Yes.
    CP   '-'                            ; Minus?
    JR   Z,.add                         ; Yes.
    POP  HL                             ; No addend.
    OR   A                              ; Success.
    RET                                 ; Return.
.add: ; Read the number.
    INC  HL                             ; Past the sign.
    LD   (inPtr),HL                     ; Keep the place.
    PUSH AF                             ; Keep the sign.
    CALL getNum                         ; The number.
    POP  BC                             ; The sign in B.
    POP  DE                             ; The value.
    RET  C                              ; Unreadable.
    LD   A,B                            ; Minus?
    CP   '-'                            ; Test.
    JR   NZ,.plus                       ; Plus.
    EX   DE,HL                          ; Value minus number:
    OR   A                              ; clear carry,
    SBC  HL,DE                          ; subtract.
    JR   .more                          ; Another?
.plus: ; Value plus number.
    ADD  HL,DE                          ; Add.
    JR   .more                          ; Another?

;@ROUTINE OUT HL,CARRY
; A term: a number, or a symbol's value.

getTerm: ; A term.
    LD   HL,(inPtr)                     ; Its first character.
    LD   A,(HL)                         ; Look at it.
    CP   '$'                            ; Hex?
    JR   Z,getNum                       ; A number.
    CP   '0'                            ; A digit?
    JR   C,.name                        ; No.
    CP   '9'+1                          ; Still a digit?
    JR   C,getNum                       ; A number.
.name: ; A symbol: up to a character that cannot be in a name.
    LD   DE,(inPtr)                     ; Its start.
    LD   B,0                            ; Its length.
.scan: ; One character.
    LD   A,(HL)                         ; Look.
    CALL isName                         ; Part of a name, or a period?
    JR   C,.end                         ; No.
    INC  HL                             ; Yes.
    INC  B                              ; Count it.
    JR   .scan                          ; More.
.end: ; Look it up.
    LD   (inPtr),HL                     ; Past the name.
    LD   A,B                            ; Empty?
    OR   A                              ; Test.
    SCF                                 ; Fail if so.
    RET  Z                              ; Return.
    EX   DE,HL                          ; HL is the name, B its length.
    JP   symByNm                      ; Its value in HL, carry if unknown.

;@ROUTINE IN A OUT CARRY
; Carry when A cannot be part of a name: letters, digits, _ and . are.

isName: ; A name character?
    CP   '.'                            ; A period.
    RET  Z                              ; Yes.
    CP   '_'                            ; An underscore.
    RET  Z                              ; Yes.
    CP   '0'                            ; Below the digits?
    RET  C                              ; Not a name character.
    CP   '9'+1                          ; A digit?
    CCF                                 ; Carry clear for a digit.
    RET  NC                             ; Yes.
    CP   'A'                            ; Below the letters?
    RET  C                              ; Not one.
    CP   'Z'+1                          ; A letter?
    CCF                                 ; Carry clear for a letter.
    RET                                 ; Return.

;@ROUTINE OUT HL,CARRY
; A number at inPtr: $ and hex digits, or decimal digits.

getNum: ; A number.
    LD   DE,(inPtr)                     ; The text.
    LD   HL,0                           ; The value.
    LD   A,(DE)                         ; The first character.
    CP   '$'                            ; Hex?
    LD   C,10                           ; Decimal unless so.
    JR   NZ,.first                      ; Decimal.
    LD   C,16                           ; Hex.
    INC  DE                             ; Past the $.
.first: ; At least one digit.
    LD   A,(DE)                         ; It.
    CALL .digit                         ; Its value.
    RET  C                              ; None.
.loop: ; Accumulate.
    PUSH DE                             ; Keep the place.
    LD   E,A                            ; The digit.
    LD   D,0                            ; As a word.
    PUSH DE                             ; Keep it.
    LD   D,H                            ; HL times C:
    LD   E,L                            ; keep HL,
    LD   B,C                            ; count C,
    LD   HL,0                           ; from zero.
.mul: ; Add HL once per count.
    ADD  HL,DE                          ; Add.
    DJNZ .mul                           ; C times.
    POP  DE                             ; The digit.
    ADD  HL,DE                          ; Added.
    POP  DE                             ; The place.
    INC  DE                             ; The next character.
    LD   A,(DE)                         ; It.
    CALL .digit                         ; A digit?
    JR   NC,.loop                       ; Yes: more.
    LD   (inPtr),DE                     ; Past the number.
    OR   A                              ; Success.
    RET                                 ; Return.
.digit: ; A digit's value in the base C, carry if not one.
    SUB  '0'                            ; From 0.
    RET  C                              ; Below.
    CP   10                             ; A decimal digit?
    JR   C,.inBase                      ; Yes.
    SUB  7                              ; Letters from 10.
    CP   10                             ; Between 9 and A?
    RET  C                              ; Not a digit.
.inBase: ; Within the base?
    CP   C                              ; Below it?
    CCF                                 ; Carry when not.
    RET                                 ; Return.
