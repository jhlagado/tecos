; TAS HELLO3 HELLO3.MN3
; Install MON3.SVC, then run HELLO3.MN3.
; The left four digits count in hex.
; The right two show the last key.
; AD or Esc returns to Tecos.

DIGITS    EQU   10
KEYS      EQU   16
BEEP      EQU   3
TOSEG     EQU   4
LCDSTR    EQU   13
LCDCMD    EQU   15

KEYAD     EQU   $13
LCDCLR    EQU   $01
SCANS     EQU   40

  ORG $4000

start:
  ld b,LCDCLR    ; clear the LCD
  ld c,LCDCMD
  rst $10
  ld hl,Lines    ; four lines, each
                 ; with its address

.line:
  ld b,(hl)      ; the row's LCD
  inc hl         ; address, 0 ends
  inc b
  dec b
  jr z,.shown
  ld c,LCDCMD
  rst $10        ; move to that row
  ld c,LCDSTR
  rst $10        ; HL ends past the
  jr .line        ; text's zero

.shown:
  ld c,BEEP
  rst $10
  ld hl,0
  ld (Count),hl
  xor a
  ld (Key),a

.tick:
  ld de,Segs     ; the count, high
  ld a,(Count+1) ; byte first, then
  ld c,TOSEG     ; the last key, as
  rst $10        ; six digit codes
  ld a,(Count)
  ld c,TOSEG
  rst $10
  ld a,(Key)
  ld c,TOSEG
  rst $10
  ld b,SCANS     ; show it for a
                 ; while

.scan:
  push bc
  ld de,Segs
  ld c,DIGITS    ; scan six digits
  rst $10
  ld c,KEYS      ; Z and C on new key
  rst $10
  pop bc         ; keep key flags
  jr nz,.noKey    ; no key down
  jr nc,.noKey    ; still held
  cp KEYAD
  ret z          ; AD: back to Tecos
  ld (Key),a
  push bc
  ld c,BEEP
  rst $10
  pop bc

.noKey:
  djnz .scan
  ld hl,(Count)  ; count on
  inc hl
  ld (Count),hl
  jr .tick

; Each line: its LCD address, then
; its text, then a zero. A zero
; address ends the list.

Lines:
  DB $80
  DB "MON-3 ON TECOS",0
  DB $C0
  DB "LCD BY RST 10H",0
  DB $94
  DB "DIGITS BY RST 10H",0
  DB $D4
  DB "KEY BEEPS, AD QUITS",0
  DB 0

Count:    DW    0
Key:      DB    0
Segs:     DS    6
