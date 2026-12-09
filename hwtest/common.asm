; The hardware tests' shared code:
; MON3's calls, the RAM they use, output
; through the ROM's own TXBYTE (in
; gen/serial.asm), numbers, the LCD and
; the keys. Each test is a program of
; its own at 4000h (docs/hwtest.md).

; MON3's RST 10h calls, C = the call,
; and its scanKeys codes for GO and AD.

MSCANS    EQU   10
MLCDCHR   EQU   14
MLCDCMD   EQU   15
MSCANK    EQU   16
KGO       EQU   $12
KAD       EQU   $13

; The LCD's rows, as commands.

LROW1     EQU   $80
LROW2     EQU   $C0
LROW3     EQU   $94
LROW4     EQU   $D4

CR        EQU   13
LF        EQU   10
ESC       EQU   27

; Port 01h idle: TX high, digits off.

TX_IDLE   EQU   $40

; RAM. MON3 keeps 0800h-0FFFh. The
; stack is 1000h-10FFh, then the
; variables; RxBuf holds a line.

STK_TOP   EQU   $1100
SegBuf    EQU   $1100
EntrySp   EQU   $1106
SaveI     EQU   $1108
TxCount   EQU   $1109
TxSum     EQU   $110B
LineNum   EQU   $110D
LineFrom  EQU   $110E
RxCount   EQU   $110F
RxFerr    EQU   $1110
RxFull    EQU   $1111
RxHigh    EQU   $1112
RxAfter   EQU   $1113
RxSum     EQU   $1114
RxBuf     EQU   $1180
RX_MAX    EQU   128

; Leave for MON3: I as MON3 gave it, the
; TX line idle and the digits off, then
; MON3's reset.

hwExit:
  ld a,(SaveI)   ; MON3's I
  ld i,a
  ld a,TX_IDLE   ; TX idle, digits off
  out (DIGPORT),a
  ld sp,(EntrySp)   ; MON3's stack
  rst $00        ; MON3's reset

; Blank the six digits.

clrSeg:
  ld hl,SegBuf   ; the digits' bytes
  ld b,6         ; six digits

.loop:
  ld (hl),0      ; this one dark
  inc hl
  djnz .loop     ; the next digit
  ret

; Send A on the serial line through the
; ROM's TXBYTE, counting it in TxCount
; and adding it to TxSum. Keeps all
; registers but F.

putc:
  push af        ; all kept
  push bc
  push de
  push hl
  ld e,a         ; the byte
  ld hl,(TxCount)   ; one more sent
  inc hl
  ld (TxCount),hl
  ld hl,(TxSum)  ; the running sum
  ld d,0
  add hl,de      ; the byte added
  ld (TxSum),hl
  ld a,e         ; the byte to send
  call TXBYTE    ; changes AF, B, DE
  pop hl         ; all back
  pop de
  pop bc
  pop af
  ret

; Send the zero-ended text at HL and
; return HL past its zero. Keeps BC and
; DE.

puts:
  ld a,(hl)      ; the next character
  inc hl
  or a           ; zero ends the text
  ret z
  call putc      ; keeps HL
  jr puts

; Send the zero-ended text after the
; CALL and return past it. Keeps BC, DE
; and HL.

puti:
  ex (sp),hl     ; HL: the text
  call puts      ; HL past its zero
  ex (sp),hl     ; return there
  ret

; End the line: CR, LF.

crlf:
  ld a,CR        ; carriage return
  call putc
  ld a,LF        ; line feed
  jp putc

; Send HL as four hex digits. Keeps all
; registers but AF.

putHex16:
  ld a,h         ; the high byte
  call putHex8
  ld a,l         ; then the low

; Send A as two hex digits. Keeps all
; registers but AF.

putHex8:
  push af        ; the low digit, later
  rrca           ; the high digit
  rrca
  rrca
  rrca
  call putNib    ; sent
  pop af         ; then the low

putNib:
  and $0F        ; one digit, 0-15
  add a,$90      ; to its character
  daa            ; 0-9 or A-F
  adc a,$40
  daa
  jp putc        ; sent

; Send HL in decimal with no leading
; zeros. Keeps BC and DE.

putDec:
  push bc        ; kept
  push de
  ld e,0         ; no digit sent yet
  ld bc,-10000   ; the ten thousands
  call .digit
  ld bc,-1000    ; the thousands
  call .digit
  ld bc,-100     ; the hundreds
  call .digit
  ld bc,-10      ; the tens
  call .digit
  ld a,l         ; the units, always
  add a,'0'
  call putc      ; sent
  pop de         ; back
  pop bc
  ret

; One digit: how many times -BC goes
; into HL, HL left the rest.

.digit:
  ld a,'0'-1     ; counts up from '0'

.sub:
  inc a          ; one more
  add hl,bc      ; carry: it went
  jr c,.sub
  sbc hl,bc      ; carry clear: undo
  cp '0'
  jr nz,.send    ; a nonzero digit
  bit 0,e        ; a zero: sent only
  ret z          ; after a digit

.send:
  ld e,1         ; a digit sent
  jp putc

; Send A as three decimal digits, zeros
; leading. Changes AF and BC.

putDec3:
  ld b,'0'-1     ; the hundreds

.hund:
  inc b          ; one more hundred
  sub 100
  jr nc,.hund
  add a,100      ; the rest
  ld c,a
  ld a,b         ; the hundreds' digit
  call putc
  ld a,c         ; the rest
  ld b,'0'-1     ; the tens

.tens:
  inc b          ; one more ten
  sub 10
  jr nc,.tens
  add a,10+'0'   ; the units' digit
  ld c,a
  ld a,b         ; the tens' digit
  call putc
  ld a,c         ; then the units
  jp putc

; Send the image ID, ImgId's four
; bytes, as eight hex digits.

putId:
  ld hl,ImgId    ; the program's ID
  ld b,4         ; four bytes

.next:
  ld a,(hl)      ; the next byte
  inc hl
  call putHex8   ; keeps B and HL
  djnz .next
  ret

; Write the zero-ended text at HL to LCD
; row A through MON3, padded with spaces
; to 20 characters. Changes all
; registers.

lcdRow:
  push hl        ; the text
  ld b,a         ; the row's address
  ld c,MLCDCMD   ; as a command
  rst $10
  pop hl         ; the text
  ld b,20        ; characters a row

.char:
  ld a,(hl)      ; the next character
  or a
  jr z,.pad      ; past the end: spaces
  inc hl
  jr .put

.pad:
  ld a,' '       ; HL stays at the zero

.put:
  push bc        ; MON3 may change them
  push hl
  ld c,MLCDCHR   ; one character
  rst $10
  pop hl         ; back
  pop bc
  djnz .char     ; the next column
  ret

; Wait for a newly pressed key through
; MON3's scanKeys, showing SegBuf on the
; digits meanwhile. Return the key code
; in A. Changes all registers.

getKey:
  ld de,SegBuf   ; one scan of the
  ld c,MSCANS    ; six digits
  rst $10
  ld c,MSCANK    ; then the keys
  rst $10
  jr nz,getKey   ; no key down
  jr nc,getKey   ; held since before
  ret

; Wait for GO or AD, passing over other
; keys. Z for GO, NZ for AD.

goAd:
  call getKey    ; a new key
  cp KGO         ; Z: GO
  ret z
  cp KAD         ; another key: wait on
  jr nz,goAd
  or a           ; NZ: AD
  ret

; Show HL on LCD row 1, DE on row 2, a
; blank row 3 and "GO=go AD=exit" on
; row 4, then wait for GO or AD: Z for
; GO. Then txSync, before anything is
; sent.

askGo:
  push de        ; row 2's text
  ld a,LROW1     ; HL on row 1
  call lcdRow
  pop hl         ; DE on row 2
  ld a,LROW2
  call lcdRow
  ld hl,Blank    ; row 3 clear
  ld a,LROW3
  call lcdRow
  ld hl,GoAdMsg  ; the keys on row 4
  ld a,LROW4
  call lcdRow
  call goAd      ; and wait
  push af        ; the answer kept
  call txSync    ; the line settled
  pop af
  ret

; MON3's key and display scan writes
; port 01h, whose bit 6 is the serial
; line, so a terminal can lose its
; place while a test waits for a key.
; Hold the line idle for about 10 ms,
; some four characters, before sending.
; Keeps all but AF.

txSync:
  push bc        ; kept
  ld a,TX_IDLE   ; TX idle, digits off
  out (DIGPORT),a
  ld bc,1540     ; 26 T-states a turn

.wait:
  dec bc         ; about 40,000 T
  ld a,b
  or c
  jr nz,.wait
  pop bc         ; BC back
  ret

Blank:    DB    0
GoAdMsg:  DB    "GO=go AD=exit",0
