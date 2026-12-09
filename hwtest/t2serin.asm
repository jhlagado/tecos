; T2 SERIN: serial input. Receives lines
; with the ROM's own RXBITS, polling as
; the ROM's CINLP does, and sends each
; back as its count, sum, stop-bit
; errors, hex and text, so a board's log
; shows whether Tecos's receive is
; right. Runs at 4000h under MON3
; (docs/hwtest.md).

  ORG $4000

start:
  di             ; as Tecos runs
  ld (EntrySp),sp   ; MON3's, for hwExit
  ld sp,STK_TOP  ; our own stack
  ld a,i         ; MON3's I, for hwExit
  ld (SaveI),a
  call clrSeg    ; digits dark
  ld de,LogOn    ; nothing is sent
                 ; before GO

again:
  ld hl,Title    ; row 1
  call askGo     ; GO or AD
  jp nz,hwExit   ; AD: leave
  ld hl,Waiting  ; while it listens
  ld a,LROW2
  call lcdRow
  ld hl,EscMsg   ; how to stop
  ld a,LROW4
  call lcdRow
  call header    ; BEGIN and INFO
  xor a          ; no lines yet
  ld (LineNum),a

.next:
  call puti      ; ready for a line
  DB "T2 READY",CR,LF,0
  call rxLine    ; Z: Esc ended it
  jr z,.ended
  call report    ; the line back
  ld hl,LineNum  ; one more line
  inc (hl)
  jr .next

.ended:
  call puti      ; the lines received
  DB "END T2 lines=",0
  ld a,(LineNum)
  call putDec3
  call crlf
  ld de,DoneMsg  ; GO starts again
  jr again

; BEGIN, INFO and the instructions.

header:
  call crlf      ; a clean start
  call puti      ; the first line
  DB "BEGIN T2 SERIN v1.0 id=",0
  call putId     ; this build's ID
  call crlf
  call puti      ; the timing used
  DB "T2 INFO 4800 rxbit=",0
  ld hl,RXBITC   ; T-states a bit
  call putDec
  call puti
  DB "T rxdly=",0
  ld hl,RXDLY    ; a bit's delay
  call putDec
  call puti
  DB " rxhalf=",0
  ld hl,RXHALF   ; to the first middle
  call putDec
  call puti
  DB " sp=",0
  ld hl,(EntrySp)   ; MON3's SP
  call putHex16
  call crlf
  call puti      ; what to do
  DB "# Type on the computer, in"
  DB " CoolTerm, not on the keypad."
  DB CR,LF
  DB "# 1: type hello, press Enter."
  DB " 2: send T2LINE.TXT. 3: Esc."
  DB CR,LF
  DB "# Wait for READY each time. If"
  DB " nothing comes back, press"
  DB " RESET.",CR,LF,0
  ret

; Receive a line into RxBuf with the
; ROM's RXBITS, polling as CINLP does.
; CR or LF ends it, and an empty line is
; passed over; RX_MAX bytes end it as
; full. Then any bytes within about
; 7 ms, such as an LF after the CR, are
; read and counted in RxAfter. Esc as a
; line's first byte ends the test: Z.
; Otherwise NZ with RxCount, RxFerr (the
; bytes whose first stop bit read low),
; RxFull and RxAfter. Changes all.

rxLine:
  ld hl,RxBuf    ; the line's bytes
  ld e,0         ; none yet
  xor a          ; no errors, not full,
  ld (RxFerr),a  ; nothing after
  ld (RxFull),a
  ld (RxAfter),a

.wait:
  in a,(KEYPORT)    ; as CINLP polls
  in a,(STSPORT)    ; the RX line
  rlca           ; bit 7 to carry
  jr c,.wait     ; no start bit yet
  call RXBITS    ; A: the raw byte
  ld c,a
  in a,(STSPORT)    ; the stop bit,
  rlca           ; high if in step
  jr c,.stopOk
  ld a,(RxFerr)  ; low: one more error
  inc a
  ld (RxFerr),a

.stopOk:
  ld a,c         ; the byte
  cp CR          ; a line's end?
  jr z,.eol
  cp LF
  jr z,.eol
  cp ESC         ; Esc first ends it
  jr nz,.keep
  inc e          ; Z if no bytes yet
  dec e
  ret z

.keep:
  ld (hl),a      ; kept
  inc hl
  inc e          ; counted
  ld a,e
  cp RX_MAX      ; full?
  jr nz,.wait
  ld a,1         ; full
  ld (RxFull),a
  jr .done

.eol:
  inc e          ; an empty line:
  dec e          ; wait on
  jr z,.wait

.done:
  ld a,e         ; the count
  ld (RxCount),a
  ld hl,600      ; 48 T-states a turn

.drain:
  in a,(STSPORT)    ; another start bit?
  rlca
  jr nc,.extra
  dec hl         ; no: count down
  ld a,h
  or l
  jr nz,.drain
  inc a          ; NZ: a line
  ret

.extra:
  push hl        ; the countdown
  call RXBITS    ; read and dropped
  pop hl
  ld a,(RxAfter)    ; counted
  inc a
  ld (RxAfter),a
  jr .drain

; Send the line back: "T2 RX" with the
; count, the 16-bit sum, the stop-bit
; errors, the bytes with bit 7 set and
; the bytes after the line's end, then
; "T2 HEX" rows of 16 and "T2 TXT" with
; each byte outside 20h-7Eh as a dot.

report:
  ld hl,RxBuf    ; the line
  ld a,(RxCount)    ; its length
  ld b,a
  ld de,0        ; the sum
  ld c,d         ; bit 7 set: none yet

.sum:
  ld a,(hl)      ; the next byte
  inc hl
  bit 7,a        ; bit 7 set?
  jr z,.low
  inc c          ; counted

.low:
  add a,e        ; summed
  ld e,a
  jr nc,.noCarry
  inc d          ; the carry

.noCarry:
  djnz .sum      ; to the end
  ld a,c         ; kept
  ld (RxHigh),a
  ld (RxSum),de
  call puti      ; the summary line
  DB "T2 RX n=",0
  ld a,(RxCount)    ; bytes
  call putDec3
  call puti
  DB " sum=",0
  ld hl,(RxSum)  ; their sum
  call putHex16
  call puti
  DB " ferr=",0
  ld a,(RxFerr)  ; stop bits low
  call putDec3
  call puti
  DB " hi=",0
  ld a,(RxHigh)  ; bit 7 set
  call putDec3
  call puti
  DB " after=",0
  ld a,(RxAfter)    ; after the end
  call putDec3
  ld a,(RxFull)  ; full?
  or a
  jr z,.hex
  call puti
  DB " full",0

.hex:
  call crlf      ; the hex rows
  ld hl,RxBuf
  ld a,(RxCount)
  ld b,a         ; bytes left

.row:
  call puti      ; a row of 16
  DB "T2 HEX",0
  ld c,16        ; bytes a row

.byte:
  ld a,' '       ; a space
  call putc
  ld a,(hl)      ; then the byte
  inc hl
  call putHex8
  dec b          ; the last?
  jr z,.text
  dec c          ; the row full?
  jr nz,.byte
  call crlf      ; the next row
  jr .row

.text:
  call crlf      ; the text line
  call puti
  DB "T2 TXT ",0
  ld hl,RxBuf
  ld a,(RxCount)
  ld b,a         ; bytes left

.tchar:
  ld a,(hl)      ; the next byte
  inc hl
  cp ' '         ; below space?
  jr c,.dot
  cp $7F         ; printable
  jr c,.show

.dot:
  ld a,'.'       ; not printable

.show:
  call putc      ; sent
  djnz .tchar
  jp crlf        ; the line's end

Title:    DB    "T2 SERIN v1.0",0
LogOn:    DB    "Log on? GO=start",0
Waiting:  DB    "Waiting for lines",0
EscMsg:   DB    "Esc ends; or RESET",0
DoneMsg:  DB    "Done. GO=again",0
ImgId:    DB    0,0,0,0

%INCLUDE "hwtest/common.asm"
%INCLUDE "hwtest/gen/serial.asm"
