; T1 SEROUT: serial output only. Sends
; fixed text through the ROM's own
; TXBYTE at Tecos's timing, 4800 baud
; 8N2, so a board's log shows whether
; Tecos's transmit is right. Runs at
; 4000h under MON3 (docs/hwtest.md).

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
  ld hl,Sending  ; while it sends
  ld a,LROW2
  call lcdRow
  call sendAll   ; the report
  ld de,SentMsg  ; GO sends it again
  jr again

; The whole report: BEGIN, INFO, a line
; of U, the printable set three times,
; 100 numbered lines, SUM and END.

sendAll:
  call crlf      ; a clean start
  ld hl,0        ; count from BEGIN
  ld (TxCount),hl
  ld (TxSum),hl
  call puti      ; the first line
  DB "BEGIN T1 SEROUT v1.0 id=",0
  call putId     ; this build's ID
  call crlf
  call puti      ; the timing used
  DB "T1 INFO 4800 8N2 bit=",0
  ld hl,TXBITC   ; T-states a bit
  call putDec
  call puti
  DB "T txdly=",0
  ld hl,TXDLY    ; the bit's delay
  call putDec
  call puti
  DB " txstop=",0
  ld hl,TXSTOP   ; the stop bits'
  call putDec
  call puti
  DB " sp=",0
  ld hl,(EntrySp)   ; MON3's SP
  call putHex16
  call crlf
  call puti      ; 55h: 0 and 1 bits
  DB "T1 U ",0   ; in turn
  ld b,64        ; 64 of them

.u:
  ld a,'U'       ; one more
  call putc
  djnz .u
  call crlf
  ld c,3         ; the set three times

.ascii:
  call puti      ; one line of it
  DB "T1 ASCII ",0
  ld a,' '       ; 20h-7Eh

.char:
  call putc      ; keeps A
  inc a          ; the next
  cp $7F         ; past the end?
  jr nz,.char
  call crlf
  dec c          ; another line
  jr nz,.ascii
  xor a          ; line 1 from space
  ld (LineFrom),a
  inc a          ; numbered from 1
  ld (LineNum),a

; A numbered line: "T1 Lnnn [", 64
; printable characters from LineFrom,
; wrapping at 95, then "] " and their
; sum in hex. Each line starts one
; character later than the last.

.line:
  call puti      ; the line's number
  DB "T1 L",0
  ld a,(LineNum)
  call putDec3
  call puti      ; the bracket
  DB " [",0
  ld hl,0        ; the characters' sum
  ld d,h
  ld a,(LineFrom)   ; the first one's
  ld c,a         ; index, 0-94
  ld b,64        ; characters a line

.lchar:
  ld a,c         ; the index
  add a,' '      ; the character
  call putc
  ld e,a
  add hl,de      ; summed
  inc c          ; the next, wrapping
  ld a,c
  cp 95          ; past the set?
  jr nz,.lnext
  ld c,0         ; back to space

.lnext:
  djnz .lchar    ; to 64 characters
  call puti      ; the bracket
  DB "] ",0
  call putHex16  ; the sum
  call crlf
  ld a,(LineFrom)   ; one character on
  inc a
  cp 95          ; wrapping at 95
  jr nz,.from
  xor a          ; back to space

.from:
  ld (LineFrom),a   ; the next line's
  ld a,(LineNum)    ; and its number
  inc a
  ld (LineNum),a
  cp 101         ; 100 lines
  jr nz,.line
  ld hl,(TxSum)  ; BEGIN to here
  push hl
  ld hl,(TxCount)   ; the bytes so far
  call puti
  DB "T1 SUM bytes=",0
  call putDec    ; the count
  call puti
  DB " sum=",0
  pop hl         ; their sum
  call putHex16
  call crlf
  call puti      ; the end
  DB "END T1",CR,LF,0
  ret

Title:    DB    "T1 SEROUT v1.0",0
LogOn:    DB    "Log on? GO=send",0
Sending:  DB    "Sending...",0
SentMsg:  DB    "Sent. GO=again",0
ImgId:    DB    0,0,0,0

%INCLUDE "hwtest/common.asm"
%INCLUDE "hwtest/gen/serial.asm"
