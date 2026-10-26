; The commands that show and change state: B, X, D, S, F, and the display
; at every stop.

LISTS       EQU     7                   ; Lines listed at a stop.

;@ROUTINE
; Show the registers and the lines at PC; after an exit, say which. First,
; a breakpoint the program stored over.

showStop: ; Where the program stands.
    LD   HL,(owAt)                      ; A breakpoint stored over?
    LD   A,H                            ; Its address is 0100h or more,
    OR   A                              ; so its high byte is not 0.
    JR   Z,.kept                        ; None.
    CALL say                            ; Say where.
    DB   "overwritten ",0               ; The program's byte stays.
    CALL hex4                           ; The address.
    CALL crlf                           ; End the line.
.kept: ; An exit?
    LD   A,(why)                        ; An exit?
    OR   A                              ; whyBp is 0.
    CALL NZ,sayWhy                      ; Say which.
    CALL showRegs                       ; The registers.
    LD   A,(why)                        ; After an exit
    OR   A                              ; there is no PC
    RET  NZ                             ; to list.
    LD   HL,(rPC)                       ; From PC,
    LD   B,LISTS                        ; a few lines.
    JP   listN                          ; Listed.

;@ROUTINE OUT CARRY
; Say how the program ended. Carry set, for a stop.

sayWhy: ; How it ended.
    CALL say                            ; The common part.
    DB   "exit by ",0                   ; Printed.
    LD   A,(why)                        ; Which.
    LD   HL,whyText                     ; The texts:
.find: ; the A'th, from 1.
    DEC  A                              ; This one?
    JR   Z,.show                        ; Yes.
.skip: ; Past a text.
    LD   B,(HL)                         ; One byte.
    INC  HL                             ; Next.
    INC  B                              ; Test it,
    DJNZ .skip                          ; until the zero.
    JR   .find                          ; The next text.
.show: ; Print it.
    CALL puts                           ; The text.
    CALL crlf                           ; End the line.
    SCF                                 ; A stop.
    RET                                 ; Return.
whyText: ; By reason, from 1.
    DB   "RET",0                        ; whyRet.
    DB   "JP 0",0                       ; whyJp0.
    DB   "BDOS 0",0                     ; whyFn0.

;@ROUTINE
; X [rr=value]: show the registers, setting a register pair first.

cmdX: ; Registers.
    CALL argNext                        ; A setting?
    JR   Z,showRegs                     ; No: show them.
    LD   DE,regShow                     ; Find it: two letters, offset.
.find: ; One entry.
    LD   A,(DE)                         ; Its first letter.
    OR   A                              ; The end?
    JP   Z,cmdBad                       ; Unknown.
    CP   (HL)                           ; The first typed?
    JR   NZ,.no1                        ; No.
    INC  HL                             ; The second
    INC  DE                             ; letters.
    LD   A,(DE)                         ; The same?
    CP   (HL)                           ; Test.
    JR   NZ,.no2                        ; No.
    INC  HL                             ; Then
    LD   A,(HL)                         ; an
    CP   '='                            ; equals sign?
    JR   NZ,.no3                        ; No.
    INC  HL                             ; The value
    LD   (inPtr),HL                     ; follows.
    INC  DE                             ; The register's
    LD   A,(DE)                         ; offset.
    PUSH AF                             ; Keep it.
    CALL getAddr                        ; The value.
    POP  BC                             ; B the offset.
    JP   C,cmdBad                       ; Not one.
    EX   DE,HL                          ; DE the value.
    LD   HL,rImg                        ; The register
    LD   A,B                            ; in
    CALL addA                           ; the image.
    LD   (HL),E                         ; Low byte.
    INC  HL                             ; High byte.
    LD   (HL),D                         ; Set.
    JR   showRegs                       ; Show them.
.no3: ; Back to the name's start,
    DEC  HL                             ; and
.no2: ; the entry's.
    DEC  HL                             ; Back.
    DEC  DE                             ; Back.
.no1: ; The next entry.
    INC  DE                             ; Three
    INC  DE                             ; bytes
    INC  DE                             ; on.
    JR   .find                          ; Again.

;@ROUTINE
; The register line: PC=0100  AF=0044 BC=... SP=83FE  Z  DI

showRegs: ; Show the registers.
    LD   HL,regShow                     ; Name and offset pairs.
.one: ; One register.
    LD   A,(HL)                         ; The first letter.
    OR   A                              ; The end?
    JR   Z,.flags                       ; Then the flags.
    CALL putc                           ; Print the name:
    INC  HL                             ; two letters,
    LD   A,(HL)                         ; then
    CALL putc                           ; =.
    INC  HL                             ; The offset.
    LD   A,'='                          ; The sign.
    CALL putc                           ; Printed.
    LD   E,(HL)                         ; The offset.
    INC  HL                             ; The next entry.
    PUSH HL                             ; Keep the place.
    LD   D,0                            ; As a word.
    LD   HL,rImg                        ; The register.
    ADD  HL,DE                          ; Its address.
    LD   E,(HL)                         ; Low byte.
    INC  HL                             ; High byte.
    LD   D,(HL)                         ; The value.
    EX   DE,HL                          ; In HL.
    CALL hex4                           ; Printed.
    CALL space                          ; Then a space.
    POP  HL                             ; The place.
    JR   .one                           ; The next.
.flags: ; Each flag set, by letter.
    LD   A,(rAF)                        ; F.
    LD   C,A                            ; Keep it.
    LD   HL,flagNms                   ; S Z - H - P N C, bits 7 to 0.
    LD   B,8                            ; Eight.
.flag: ; One bit.
    LD   A,(HL)                         ; Its letter.
    INC  HL                             ; The next.
    SLA  C                              ; Set?
    JR   NC,.noFlag                     ; No.
    CP   '-'                            ; An unnamed bit?
    CALL NZ,putc                        ; Print the letter.
.noFlag: ; The next bit.
    DJNZ .flag                          ; All eight.
    CALL space                          ; Then
    CALL space                          ; interrupts:
    LD   A,(rIFF)                       ; on?
    OR   A                              ; Test.
    LD   A,'D'                          ; DI,
    JR   Z,.ie                          ; or
    LD   A,'E'                          ; EI.
.ie: ; Print it.
    CALL putc                           ; D or E,
    LD   A,'I'                          ; then
    CALL putc                           ; I.
    JP   crlf                           ; End the line.
regShow: ; The register line's order.
    DB   "PC",14,"AF",0,"BC",2,"DE",4,"HL",6,"IX",8,"IY",10,"SP",12,0
flagNms: ; F's bits from 7.
    DB   "SZ-H-PNC"                     ; Two unnamed.

;@ROUTINE
; B: list breakpoints. B addr: set one. B -addr: clear it.

cmdB: ; Breakpoints.
    CALL argNext                        ; Anything?
    JR   Z,.list                        ; No: list them.
    CP   '-'                            ; Clear?
    JR   Z,.clear                       ; Yes.
    CALL getAddr                        ; The address.
    JP   C,cmdBad                       ; Unreadable.
    CALL outside                        ; Refused outside the program.
    JP   C,cmdBad                       ; Say so.
    PUSH HL                             ; Keep the address.
    LD   HL,0                           ; Find a free slot.
    CALL bpFind                         ; HL its address, carry if none.
    POP  DE                             ; The address.
    JP   C,cmdBad                       ; Full.
    LD   (HL),E                         ; Stored.
    INC  HL                             ; High byte.
    LD   (HL),D                         ; Stored.
    RET                                 ; Done.
.clear: ; Clear one.
    LD   HL,(inPtr)                     ; Past the '-'.
    INC  HL                             ; There.
    LD   (inPtr),HL                     ; Kept.
    CALL getAddr                        ; The address.
    JP   C,cmdBad                       ; Unreadable.
    CALL bpFind                         ; Its slot.
    JP   C,cmdBad                       ; Not set.
    XOR  A                              ; Free it.
    LD   (HL),A                         ; Low byte.
    INC  HL                             ; High byte.
    LD   (HL),A                         ; Free.
    RET                                 ; Done.
.list: ; Each set slot, listed as its line.
    LD   HL,bpTab                       ; The table.
    LD   B,NBP                          ; All slots.
.one: ; One.
    CALL ldDE                           ; Its address.
    LD   A,D                            ; Free?
    OR   E                              ; Test.
    JR   Z,.next                        ; Yes.
    PUSH BC                             ; Keep the count.
    PUSH HL                             ; And the place.
    EX   DE,HL                          ; The address.
    LD   B,1                            ; One line,
    CALL listN                          ; with its labels.
    POP  HL                             ; The place.
    POP  BC                             ; The count.
.next: ; The next slot.
    DJNZ .one                           ; All.
    RET                                 ; Done.

;@ROUTINE IN HL OUT HL,CARRY
; Find the breakpoint slot holding HL (zero finds a free one). HL is the
; slot; carry if there is none.

bpFind: ; A slot.
    EX   DE,HL                          ; DE the value.
    LD   HL,bpTab                       ; The table.
    LD   B,NBP                          ; All slots.
.one: ; One slot.
    LD   A,(HL)                         ; Low byte.
    CP   E                              ; Same?
    INC  HL                             ; High byte.
    JR   NZ,.next                       ; No.
    LD   A,(HL)                         ; High byte.
    CP   D                              ; Same?
    JR   NZ,.next                       ; No.
    DEC  HL                             ; The slot.
    OR   A                              ; Found.
    RET                                 ; Return.
.next: ; The next.
    INC  HL                             ; Past it.
    DJNZ .one                           ; All.
    SCF                                 ; None.
    RET                                 ; Return.

;@ROUTINE
; D [addr] [,n]: n bytes from addr in hex and ASCII, 16 a line.

cmdD: ; Dump.
    CALL getAddr                        ; From where?
    JR   NC,.from                       ; Given.
    LD   HL,(dumpAt)                    ; Else on from the last.
.from: ; How many?
    PUSH HL                             ; Keep the start.
    CALL getAddr                        ; A count?
    JR   NC,.count                      ; Given.
    LD   HL,128                         ; Else 128.
.count: ; The lines.
    EX   DE,HL                          ; DE the count.
    POP  HL                             ; The start.
.line: ; One line.
    LD   A,D                            ; Any left?
    OR   E                              ; Test.
    JR   Z,.end                         ; No.
    CALL hex4                           ; The address.
    CALL space                          ; A space.
    LD   B,16                           ; Up to 16 bytes.
    PUSH HL                             ; Keep the line's start.
    PUSH DE                             ; And the count.
.hex: ; One byte in hex.
    LD   A,D                            ; Any left?
    OR   E                              ; Test.
    JR   Z,.ascii                       ; No.
    LD   A,(HL)                         ; The byte.
    CALL hex2                           ; Printed.
    CALL space                          ; A space.
    INC  HL                             ; The next.
    DEC  DE                             ; Counted.
    DJNZ .hex                           ; The line.
.ascii: ; Then the same bytes as characters.
    POP  DE                             ; The count again.
    POP  HL                             ; The line's start.
    LD   B,16                           ; Up to 16.
.char: ; One character.
    LD   A,D                            ; Any left?
    OR   E                              ; Test.
    JR   Z,.eol                         ; No.
    LD   A,(HL)                         ; The byte.
    CP   ' '                            ; Printable?
    JR   C,.dot                         ; No.
    CP   $7F                            ; Still?
    JR   C,.show                        ; Yes.
.dot: ; Not printable.
    LD   A,'.'                          ; A dot.
.show: ; Print it.
    CALL putc                           ; Printed.
    INC  HL                             ; The next.
    DEC  DE                             ; Counted.
    DJNZ .char                          ; The line.
.eol: ; End the line.
    CALL crlf                           ; Done.
    JR   .line                          ; The next.
.end: ; Remember where.
    LD   (dumpAt),HL                    ; For the next D.
    RET                                 ; Done.

;@ROUTINE
; S addr: show each byte and take a new value; an empty line keeps it, a
; period ends.

cmdS: ; Substitute.
    CALL getAddr                        ; Where?
    JP   C,cmdBad                       ; Required.
.byte: ; One byte.
    PUSH HL                             ; Keep the place.
    CALL hex4                           ; The address.
    CALL space                          ; A space.
    POP  HL                             ; The place.
    PUSH HL                             ; Kept.
    LD   A,(HL)                         ; The byte.
    CALL hex2                           ; Shown.
    CALL space                          ; A space.
    CALL getLine                        ; The answer.
    POP  DE                             ; The place.
    OR   A                              ; Empty?
    JR   Z,.next                        ; Keep it.
    CP   '.'                            ; End?
    RET  Z                              ; Done.
    LD   (inPtr),HL                     ; Read a value.
    PUSH DE                             ; Keep the place.
    CALL getAddr                        ; The value.
    POP  DE                             ; The place.
    JP   C,cmdBad                       ; Not one.
    LD   A,L                            ; Its low byte
    LD   (DE),A                         ; replaces it.
.next: ; The next byte.
    EX   DE,HL                          ; The place.
    INC  HL                             ; On.
    JR   .byte                          ; Again.

;@ROUTINE
; F name: its value. F $addr or F number: the symbols with that value.

cmdF: ; Find.
    CALL argNext                        ; What?
    JP   Z,cmdBad                       ; Required.
    CP   '$'                            ; An address?
    JR   Z,.value                       ; Yes.
    CP   '0'                            ; A digit?
    JR   C,.name                        ; No.
    CP   '9'+1                          ; Still?
    JR   C,.value                       ; A number.
.name: ; A name: show its value.
    CALL getAddr                        ; Look it up.
    JP   C,cmdBad                       ; Unknown.
    JP   hexS                           ; Its value.
.value: ; A value: the symbols that have it.
    CALL getAddr                        ; Read it.
    JP   C,cmdBad                       ; Unreadable.
    JP   namesAt                        ; Every symbol with it.
