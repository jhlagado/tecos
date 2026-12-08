; T3 SDINIT: SD card start-up, read
; only. Reads MISO idle, then starts the
; card three times along the ROM's own
; SDINIT path with its own SDCMD, SPIR
; and SPIEND, sending each command's
; answer and how many tries and polls it
; took, the OCR, CSD and CID. Then runs
; the ROM's SDINIT itself three times.
; Nothing is written to the card. Runs
; at 4000h under MON3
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
  ld hl,Testing  ; while it runs
  ld a,LROW2
  call lcdRow
  call header    ; BEGIN and INFO
  call misoIdle  ; the idle line
  xor a          ; none passed yet
  ld (RunsOk),a
  ld (InitsOk),a
  inc a          ; run 1
  ld (RunNum),a

.run:
  call puti      ; a counted run
  DB "T3 RUN ",0
  ld a,(RunNum)  ; its number
  call putDec3
  call crlf
  call cInit     ; A: its code
  push af
  call puti      ; its result
  DB "T3 RUN ",0
  ld a,(RunNum)  ; its number
  call putDec3
  call puti      ; and the code
  DB " err=",0
  pop af
  push af        ; kept for the test
  call putHex8   ; 00: started
  call crlf
  pop af
  or a           ; started?
  jr nz,.next
  ld hl,RunsOk   ; one more good run
  inc (hl)

.next:
  ld hl,RunNum   ; the next run
  inc (hl)
  ld a,(hl)
  cp 4           ; three runs
  jr nz,.run
  ld a,1         ; SDINIT's turn
  ld (RunNum),a

.init:
  call SDINIT    ; the ROM's own
  push af        ; its code
  call puti      ; its line
  DB "T3 SDINIT ",0
  ld a,(RunNum)  ; its number
  call putDec3
  call puti      ; and the code
  DB " err=",0
  pop af
  push af        ; kept for the test
  call putHex8   ; 00: started
  call puti
  DB " sdbyte=",0
  ld a,(SDBYTE)  ; 1: byte addresses
  call putHex8
  call crlf
  pop af
  or a           ; started?
  jr nz,.inext
  ld hl,InitsOk  ; one more good one
  inc (hl)

.inext:
  ld hl,RunNum   ; the next
  inc (hl)
  ld a,(hl)
  cp 4           ; three times
  jr nz,.init
  ld a,SDIDLE    ; the card deselected
  out (SDIO),a
  call puti      ; the totals
  DB "END T3 runs=",0
  ld a,(RunsOk)  ; counted runs
  call putDec3
  call puti
  DB "/3 sdinit=",0
  ld a,(InitsOk)    ; SDINIT's
  call putDec3
  call puti      ; of three each
  DB "/3",CR,LF,0
  ld de,DoneMsg  ; GO runs it again
  jp again

; BEGIN, and INFO with Tecos's bounds.

header:
  call crlf      ; a clean start
  call puti      ; the first line
  DB "BEGIN T3 SDINIT v1.0 id=",0
  call putId     ; this build's ID
  call crlf
  call puti      ; the ROM's bounds
  DB "T3 INFO cmd0=10 r1=16 acmd41=256"
  DB " tok=65536 sp=",0
  ld hl,(EntrySp)   ; MON3's SP
  call putHex16
  jp crlf

; MISO, port FDh bit 7, read 16 times
; with the card deselected and no clock:
; how many read high.

misoIdle:
  ld a,SDIDLE    ; deselected, CLK low
  out (SDIO),a
  ld bc,16*256   ; 16 reads, C counts

.read:
  in a,(SDIO)    ; MISO to carry
  rla
  jr nc,.low
  inc c          ; one more high

.low:
  djnz .read
  call puti      ; the count
  DB "T3 MISO high=",0
  ld a,c         ; reads high
  call putDec3
  call puti      ; of 16
  DB "/16",CR,LF,0
  ret

; Start the card along SDINIT's path,
; sending a line for each step. Returns
; A=0 if it started, or the SDE code
; SDINIT would give. Changes all.

cInit:
  ld a,SDIDLE    ; deselected, CLK low
  out (SDIO),a
  xor a          ; no tries yet
  ld (Tries),a
  ld d,10        ; the ROM's ten tries

.cmd0:
  ld hl,Tries    ; one more try
  inc (hl)
  push de
  ld b,10        ; 80 clocks, as the

.clk:
  call SPIEND    ; ROM gives them
  djnz .clk
  xor a          ; CMD0, argument 0
  call xcmd0
  call SPIEND    ; keeps A
  pop de
  ld (R1Last),a  ; kept for the line
  cp 1           ; only 01h goes on
  jr z,.cmd0ok
  dec d          ; another try?
  jr nz,.cmd0
  call cmd0Line  ; tries used up
  ld a,SDENOCD   ; no card answered
  ret

.cmd0ok:
  call cmd0Line
  ld de,0        ; CMD8, argument 1AAh
  ld hl,$01AA
  ld a,8
  call xcmd      ; CS stays low
  ld (R1Last),a
  cp 1           ; R7 only after 01h
  jr nz,.cmd8end
  ld hl,RegBuf   ; the four R7 bytes
  ld c,4
  call readN

.cmd8end:
  call SPIEND    ; deselected
  call puti      ; CMD8's line
  DB "T3 CMD8 r1=",0
  call r1Polls   ; R1 and its polls
  ld a,(R1Last)
  cp 1
  jr nz,.noR7    ; no R7 to show
  call puti      ; the R7 bytes
  DB " r7=",0
  ld hl,RegBuf
  ld b,4         ; four of them
  call putBytes

.noR7:
  call crlf
  ld a,(R1Last)  ; R7 checked as the
  cp 1           ; ROM checks it
  jr nz,.acmd41
  ld a,(RegBuf+2)
  and $0F        ; voltage: 1
  cp 1
  jr nz,.volt
  ld a,(RegBuf+3)
  cp $AA         ; the pattern back
  jr z,.acmd41

.volt:
  ld a,SDEVOLT   ; as SDINIT fails
  ret

; ACMD41 with HCS, up to 256 tries,
; each CMD55 then ACMD41, with the
; ROM's pause after each not ready.

.acmd41:
  ld hl,0        ; no tries yet
  ld (TriesW),hl
  ld c,0         ; 256 tries

.a41:
  push bc
  ld hl,(TriesW)    ; one more try
  inc hl
  ld (TriesW),hl
  ld a,55        ; CMD55 first
  call xcmd0
  call SPIEND
  ld (R55),a
  and $FE        ; 00h or 01h only
  jr nz,.a55f
  ld de,$4000    ; ACMD41, HCS set
  ld hl,0
  ld a,41
  call xcmd      ; sent
  call SPIEND    ; deselected
  ld (R1Last),a  ; its R1
  pop bc
  or a           ; ready?
  jr z,.a41ok
  ld b,0         ; the ROM's pause

.pause:
  djnz .pause
  dec c          ; another try?
  jr nz,.a41
  call a41Line   ; tries used up
  ld a,SDEINIT
  ret

.a55f:
  pop bc         ; CMD55 refused
  call a41Line
  ld a,SDEINIT
  ret

.a41ok:
  call a41Line
  ld a,58        ; CMD58: the OCR
  call xcmd0
  ld (R1Last),a  ; its R1
  or a
  jr nz,.ocrBad  ; refused
  ld hl,RegBuf   ; its four bytes
  ld c,4
  call readN
  call SPIEND    ; deselected
  call puti      ; CMD58's line
  DB "T3 CMD58 r1=",0
  call r1Polls   ; R1 and its polls
  call puti      ; the OCR
  DB " ocr=",0
  ld hl,RegBuf
  ld b,4         ; four bytes
  call putBytes
  ld a,(RegBuf)  ; CCS: block
  bit 6,a        ; addresses
  jr z,.sdsc
  call puti      ; block addresses
  DB " type=SDHC",CR,LF,0
  jr .regs

.ocrBad:
  call SPIEND    ; CMD58 refused
  call puti      ; its line
  DB "T3 CMD58 r1=",0
  call r1Polls
  call crlf
  ld a,SDEOCR    ; as SDINIT fails
  ret

.sdsc:
  call puti      ; byte addresses
  DB " type=SDSC",CR,LF,0
  ld de,0        ; CMD16: 512-byte
  ld hl,512      ; blocks
  ld a,16
  call xcmd      ; sent
  call SPIEND    ; deselected
  ld (R1Last),a  ; its R1
  call puti      ; its line
  DB "T3 CMD16 r1=",0
  call r1Polls
  call crlf
  ld a,(R1Last)  ; refused?
  or a           ; refused?
  ld a,SDEBLEN
  ret nz

; CSD and CID: not in SDINIT's path,
; read for the card's size and maker.

.regs:
  ld a,9         ; the CSD
  call regLine
  ld a,10        ; the CID
  call regLine
  xor a          ; started
  ret

; CMD0's line: tries, R1 and polls.

cmd0Line:
  call puti      ; the line
  DB "T3 CMD0 tries=",0
  ld a,(Tries)   ; of ten
  call putDec3
  call puti      ; the last R1
  DB " r1=",0
  call r1Polls
  jp crlf

; ACMD41's line: tries, the last CMD55
; R1, then ACMD41's R1 and polls.

a41Line:
  call puti      ; the line
  DB "T3 ACMD41 tries=",0
  ld hl,(TriesW)    ; of 256
  call putDec
  call puti      ; CMD55's last R1
  DB " cmd55=",0
  ld a,(R55)
  call putHex8
  call puti      ; ACMD41's last R1
  DB " r1=",0
  call r1Polls
  jp crlf

; Send R1Last in hex and " polls=" with
; Polls, the R1 polls used.

r1Polls:
  ld a,(R1Last)  ; the answer
  call putHex8
  call puti
  DB " polls=",0
  ld a,(Polls)   ; of 16
  jp putDec3

; Read register command A (9 the CSD,
; 10 the CID): R1, then the data token
; within 65,535 polls, then 16 bytes and
; the CRC. Sends "T3 CMDn r1=.. polls=..
; tok=.. data=..". Changes all.

regLine:
  ld (RegCmd),a  ; kept for the line
  call xcmd0     ; CS stays low
  ld (R1Last),a
  ld hl,0        ; token polls
  or a           ; refused?
  ld a,$FF       ; then no token
  jr nz,.end

.tok:
  inc hl         ; one more poll
  call SPIR      ; keeps HL
  cp $FE         ; the start token
  jr z,.data
  cp $FF         ; still waiting
  jr nz,.end
  ld a,h         ; 65,536 is 0: given
  or l           ; up
  jr nz,.tok

.end:
  ld (Token),a   ; what came instead
  ld (TokPolls),hl
  call SPIEND
  xor a          ; no data
  jr .line

.data:
  ld (Token),a   ; FEh
  ld (TokPolls),hl
  ld hl,RegBuf   ; the 16 bytes
  ld c,16
  call readN
  call SPIR      ; the CRC, unchecked
  call SPIR
  call SPIEND
  ld a,1         ; data to show

.line:
  push af
  call puti      ; the command
  DB "T3 CMD",0
  ld a,(RegCmd)  ; 9 or 10
  ld l,a
  ld h,0
  call putDec
  call puti      ; its R1
  DB " r1=",0
  call r1Polls
  call puti      ; the token, FEh if
  DB " tok=",0   ; data came
  ld a,(Token)
  call putHex8
  call puti      ; the polls for it
  DB " tpolls=",0
  ld hl,(TokPolls)
  call putDec
  pop af
  or a           ; data read?
  jp z,crlf
  call puti      ; the 16 bytes
  DB " data=",0
  ld hl,RegBuf
  ld b,16
  call putBytes
  jp crlf

; Read C bytes with SPIR into HL on.
; Changes AF, B, C, E and HL.

readN:
  call SPIR      ; keeps C and HL
  ld (hl),a      ; stored
  inc hl
  dec c          ; to C bytes
  jr nz,readN
  ret

; Send B bytes from HL in hex.

putBytes:
  ld a,(hl)      ; the next
  inc hl
  call putHex8   ; keeps B and HL
  djnz putBytes
  ret

; Command A with argument 0 (xcmd0), or
; with DEHL (xcmd), sent with the ROM's
; SDCMD and CS left low. Keeps the R1
; polls it used in Polls: SDCMD leaves
; D at 17 less them, 0 if all 16 found
; nothing. Returns R1 in A.

xcmd0:
  ld de,0        ; argument 0
  ld h,d
  ld l,e

xcmd:
  push af        ; the command
  call SETARG    ; DEHL to SDARG
  pop af
  call SDCMD     ; the ROM's
  ld e,a         ; R1
  ld a,17        ; the polls used
  sub d
  cp 17
  jr c,.used
  ld a,16        ; all, none answered

.used:
  ld (Polls),a
  ld a,e         ; R1 back
  ret

Title:    DB    "T3 SDINIT v1.0",0
LogOn:    DB    "Log on? GO=start",0
Testing:  DB    "Testing the card...",0
DoneMsg:  DB    "Done. GO=again",0
ImgId:    DB    0,0,0,0

; The ROM driver's ports and RAM, and
; T3's own, from 1200h.

SDIO      EQU   $FD
SYSLAT    EQU   $FF
SDBYTE    EQU   $1200
SDARG     EQU   $1201
SDLBA     EQU   $1205
SDERR     EQU   $1209
SDXB      EQU   $120A
LATCHV    EQU   $120B
RunNum    EQU   $120C
RunsOk    EQU   $120D
InitsOk   EQU   $120E
Tries     EQU   $120F
TriesW    EQU   $1210
R1Last    EQU   $1212
R55       EQU   $1213
Polls     EQU   $1214
RegCmd    EQU   $1215
Token     EQU   $1216
TokPolls  EQU   $1217
RegBuf    EQU   $1220

%INCLUDE "hwtest/common.asm"
%INCLUDE "hwtest/gen/serial.asm"
%INCLUDE "src/sd.asm"
