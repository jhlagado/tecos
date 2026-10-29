; Console output and input, through the real BDOS.

;@ROUTINE
; The listing's window: a line is held in wnBuf and drawn at its row with
; PUTAT, hardware service 16 through FF0Bh, at its line feed. When PUTAT
; refuses (status 2: the console is not the video, or the video is
; claimed), the line goes to the BDOS and so does the rest.

WNLEN       EQU     80                  ; A row's cells.
HWSVC       EQU     $FF0B               ; TEC-OS's hardware services.

wnPut: ; E is the character.
    LD   A,E                            ; It.
    CP   10                             ; A line feed
    JR   Z,.draw                        ; draws the line.
    CP   13                             ; A return
    JR   Z,pcRet                        ; is the row's start already.
    LD   HL,wnCnt                       ; Held so far.
    LD   A,(HL)                         ; The count.
    CP   WNLEN                          ; Past the row?
    JR   NC,pcRet                       ; Clipped.
    INC  (HL)                           ; One more.
    LD   HL,wnBuf                       ; Its place:
    ADD  A,L                            ; the buffer
    LD   L,A                            ; plus
    JR   NC,.in                         ; the
    INC  H                              ; count.
.in: ; There.
    LD   (HL),E                         ; Held.
    JR   pcRet                          ; Done.
.draw: ; The line, padded with spaces.
    LD   HL,wnRow                       ; Its row,
    LD   D,(HL)                         ; then the next.
    INC  (HL)                           ; Moved on.
    LD   HL,wnLeft                      ; One row
    DEC  (HL)                           ; fewer.
    LD   E,0                            ; From column 0,
    LD   B,WNLEN                        ; the row's cells,
    LD   HL,wnBuf                       ; from the buffer.
    LD   C,16                           ; PUTAT.
    PUSH IX                             ; Keep IX
    PUSH IY                             ; and IY.
    CALL HWSVC                          ; Drawn.
    POP  IY                             ; Restore IY
    POP  IX                             ; and IX.
    JR   NC,.next                       ; Drawn: the next line.
    XOR  A                              ; Refused: the BDOS
    LD   (wnLeft),A                     ; from here on.
    LD   HL,wnBuf                       ; The line held
    LD   A,(wnCnt)                      ; so far.
    LD   B,A                            ; Its count,
    INC  B                              ; one more for the first
    JR   .end                           ; test.
.out: ; One character.
    LD   A,(HL)                         ; It.
    INC  HL                             ; Past it.
    CALL putc                           ; Printed.
.end: ; Any more?
    DJNZ .out                           ; Yes.
    CALL crlf                           ; The line's end.
.next: ; An empty line.
    CALL wnClr                          ; Cleared.
    JR   pcRet                          ; Done.

;@ROUTINE
; Fill the window's line with spaces, none held.

wnClr: ; Clear.
    LD   HL,wnBuf                       ; The buffer:
    LD   (HL),' '                       ; a space,
    LD   DE,wnBuf+1                     ; then
    LD   BC,WNLEN-1                     ; the rest
    LDIR                                ; the same.
    XOR  A                              ; None
    LD   (wnCnt),A                      ; held.
    RET                                 ; Return.

;@ROUTINE IN A PRESERVES BC,DE,HL
; Print the character in A.

putc: ; One character.
    PUSH BC                             ; Keep BC.
    PUSH DE                             ; Keep DE.
    PUSH HL                             ; Keep HL.
    LD   E,A                            ; The character.
    LD   A,(wnLeft)                     ; Into the listing's window?
    OR   A                              ; Test.
    JR   NZ,wnPut                       ; Yes.
    LD   C,2                            ; Console output.
    CALL bdos                           ; Print it.
pcRet: ; Done.
    POP  HL                             ; Restore HL.
    POP  DE                             ; Restore DE.
    POP  BC                             ; Restore BC.
    RET                                 ; Return.


;@ROUTINE IN C,DE OUT A,HL
; Call the real BDOS, keeping IX and IY.

bdos: ; Call the BDOS.
    PUSH IX                             ; Keep IX.
    PUSH IY                             ; Keep IY.
    LD   HL,(realBd)                    ; The real entry,
    CALL .go                            ; called.
    POP  IY                             ; Restore IY.
    POP  IX                             ; Restore IX.
    RET                                 ; Return.
.go: ; Jump to it.
    JP   (HL)                           ; Enter the BDOS.

crlf: ; A new line.
    LD   A,13                           ; CR.
    CALL putc                           ; Print it.
    LD   A,10                           ; LF.
    JR   putc                           ; Print it.

space: ; A space.
    LD   A,' '                          ; The space.
    JR   putc                           ; Print it.

;@ROUTINE IN B PRESERVES DE,HL
; Print B spaces.

spN: ; Spaces.
    CALL space                          ; One.
    DJNZ spN                            ; All.
    RET                                 ; Return.

;@ROUTINE IN HL PRESERVES BC,DE
; Print the zero-terminated string at HL; HL ends past the zero.

puts: ; A string.
    LD   A,(HL)                         ; One character.
    INC  HL                             ; Past it.
    OR   A                              ; The end?
    RET  Z                              ; Yes.
    CALL putc                           ; Print it.
    JR   puts                           ; The next.

;@ROUTINE IN HL PRESERVES BC,DE,HL
; Print HL as four hex digits; hex2 prints A as two.

hex4: ; A word.
    LD   A,H                            ; High byte.
    CALL hex2                           ; Print it.
    LD   A,L                            ; Low byte.
hex2: ; A byte.
    PUSH AF                             ; Keep it.
    RRCA                                ; The high digit.
    RRCA                                ; Shift.
    RRCA                                ; Shift.
    RRCA                                ; Shift.
    CALL .digit                         ; Print it.
    POP  AF                             ; The low digit.
.digit: ; One digit.
    AND  $0F                            ; Four bits.
    ADD  A,$90                          ; The DAA trick:
    DAA                                 ; 0-9 or A-F.
    ADC  A,$40                          ; Then
    DAA                                 ; to ASCII.
    JR   putc                           ; Print it.

;@ROUTINE IN HL
; Print HL in hex with a leading $.

hexS: ; A $ word.
    LD   A,'$'                          ; The prefix.
    CALL putc                           ; Print it.
    JR   hex4                           ; The word.

;@ROUTINE IN A
; Print A, 0 to 255, in decimal.

dec8: ; A byte in decimal.
    LD   L,A                            ; As a word.
    LD   H,0                            ; Zero-extended.

;@ROUTINE IN HL
; Print HL in decimal, without leading zeros.

dec16: ; A word in decimal.
    LD   B,0                            ; No digit printed yet.
    LD   DE,10000                       ; From the ten thousands.
    CALL .place                         ; That digit.
    LD   DE,1000                        ; Thousands.
    CALL .place                         ; That digit.
    LD   DE,100                         ; Hundreds.
    CALL .place                         ; That digit.
    LD   DE,10                          ; Tens.
    CALL .place                         ; That digit.
    LD   A,L                            ; Units, always.
    JR   .out                           ; Print it.
.place: ; Divide HL by DE: the digit.
    XOR  A                              ; Count subtractions.
.sub: ; Once.
    OR   A                              ; Clear carry.
    SBC  HL,DE                          ; Take DE.
    JR   C,.back                        ; Too far.
    INC  A                              ; One more.
    JR   .sub                           ; Again.
.back: ; Undo the last.
    ADD  HL,DE                          ; Restore.
    OR   A                              ; A zero?
    JR   NZ,.out                        ; No: print it.
    INC  B                              ; Anything printed yet?
    DEC  B                              ; Test B.
    RET  Z                              ; No: skip a leading zero.
.out: ; Print the digit.
    INC  B                              ; Digits from now on.
    ADD  A,'0'                          ; As ASCII.
    JP   putc                           ; Print it.

;@ROUTINE OUT A,HL
; Read a line into lineBuf, uppercase, ended by zero. HL is its start and A
; its first character.

getLine: ; Read a line.
    LD   DE,lineBuf-2                   ; BDOS's buffer: size, count, text.
    LD   A,LINELEN                      ; Its size.
    LD   (DE),A                         ; Set it.
    LD   C,10                           ; Read a console line.
    CALL bdos                           ; Read it.
    LD   HL,lineBuf-1                   ; The count.
    LD   E,(HL)                         ; Characters read.
    LD   D,0                            ; As a word.
    INC  HL                             ; The text.
    PUSH HL                             ; Keep its start.
    ADD  HL,DE                          ; Its end.
    LD   (HL),0                         ; Ended by zero.
    POP  HL                             ; The start.
    PUSH HL                             ; Keep it.
.up: ; Uppercase each character.
    LD   A,(HL)                         ; One.
    OR   A                              ; The end?
    JR   Z,.done                        ; Yes.
    CP   'a'                            ; Lowercase?
    JR   C,.next                        ; No.
    CP   'z'+1                          ; Still lowercase?
    JR   NC,.next                       ; No.
    SUB  $20                            ; Uppercase.
    LD   (HL),A                         ; Keep it.
.next: ; The next.
    INC  HL                             ; Advance.
    JR   .up                            ; Again.
.done: ; Return the start.
    CALL crlf                           ; End the echoed line.
    POP  HL                             ; The start.
    LD   A,(HL)                         ; Its first character.
    RET                                 ; Return.

;@ROUTINE IN HL OUT A,HL
; Skip spaces at HL. A is the first other character.

skipSp: ; Skip spaces.
    LD   A,(HL)                         ; One character.
    CP   ' '                            ; A space?
    RET  NZ                             ; No.
    INC  HL                             ; Skip it.
    JR   skipSp                         ; Again.

;@ROUTINE
; Print the string after the call, zero-terminated, and return past it.

say: ; An inline string.
    EX   (SP),HL                        ; HL is the string.
    CALL puts                           ; Print it.
    EX   (SP),HL                        ; Return past it.
    RET                                 ; Return.
