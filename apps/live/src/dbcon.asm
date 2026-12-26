; Begin file access where the program
; was launched: keep the current user in
; UserWas, select the launch user and
; set the BDOS to return errors. A is
; the BDOS's reply to the error mode.
; Out A.

; The launch user, once a map is open.

mapUser:
  call mapOkA
  ret z

userIn:
  ld e,$FF
  call bpUser
  ld (UserWas),a    ; The guest's
                    ; current user area.

; No guest code runs during this file
; access. Leave an unchanged area in
; place on entry and return.

  ld e,a
  ld a,(SvcUser)
  cp e
  jr z,.mode
  ld e,a
  call bpUser

.mode:
  ld e,$FF       ; Errors come back.

; BDOS error mode E.

bpErr:
  ld c,45
  jr bdos

; Back to the user area userIn found.

userBack:
UserWas   EQU   $+1
  ld e,0         ; The user area userIn
                 ; found.
  ld a,(SvcUser)
  cp e
  ret z

; BDOS user area E, or FFh to read it.

bpUser:
  ld c,32
  jr bdos

; Close the shared file control block.

savClose:
  ld c,16

; BDOS function C on the shared file
; control block.

fCall:
  ld de,WorkFcb
  jr bdos

; The program's DMA again.

dmaBack:

; The live DMA word is part of the
; stop record, like the registers.

PDma      EQU   SDma
  ld de,(PDma)
  jr dmaAt

; The DMA address at the arena, or at
; DE.

arenaDma:
  ld de,SvcArena

dmaAt:
  ld c,26        ; Into bdos.

; Call the real BDOS, keeping IX and IY.
; In C, DE. Out A, HL.

bdos:
  push ix        ; Keep IX.
  push iy        ; Keep IY.

; Share the guest filter's final JP.

  call realCall
  pop iy         ; Restore IY.
  pop ix         ; Restore IX.
  ret            ; Return.

; Character output and the BDOS call.
; The Debugger prints nothing to the
; console: putc writes into a formatted
; LCD row while LcdOut is set, and into
; the LCD message row otherwise.

; Print the character in A.
; In A. Keeps BC, DE, HL.

putc:
  push bc        ; Keep BC.
  push de        ; Keep DE.
  push hl        ; Keep HL.
  ld e,a         ; The character.
  call putTo     ; Into a row or the
                 ; message.

popAll:
  pop hl         ; Restore HL.
  pop de         ; Restore DE.
  pop bc         ; Restore BC.
  ret            ; Return.

; A space.

space:
  ld a,' '       ; The space.
  jr putc        ; Print it.

; Print HL as four hex digits; hex2
; prints A as two.
; In HL. Keeps BC, DE, HL.

hex4:
  ld a,h         ; High byte.
  call hex2      ; Print it.
  ld a,l         ; Low byte.

; A byte.

hex2:
  push af        ; Keep it.
  rrca           ; The high digit.
  rrca           ; Shift.
  rrca           ; Shift.
  rrca           ; Shift.
  call .digit    ; Print it.
  pop af         ; The low digit.

; One digit.

.digit:
  and $0F        ; Four bits.
  cp 10          ; The DAA trick:
  sbc a,$69      ; 0-9 or A-F,
  daa            ; as ASCII.
  jr putc        ; Print it.

; Code's numbers: HL with carry, else A,
; in decimal after F3, otherwise as four
; or two hex digits.
; In A, HL, carry. Keeps BC, DE, HL.

numOut:
  push af
  ld a,(EditView)
  and 2
  jr nz,.dec
  pop af
  jr c,hex4
  jr hex2

.dec:
  pop af

; Print HL with carry, else A, in
; decimal without leading zeros.
; In A, HL, carry. Keeps BC, DE, HL.

decN:
  push bc
  push hl
  jr c,.word
  ld l,a
  ld h,0

.word:
  call .digits
  pop hl
  pop bc
  ret

.digits:
  xor a          ; HL by ten: the
  ld b,16        ; remainder in A.

.div:
  add hl,hl
  rla
  cp 10
  jr c,.low
  sub 10
  inc l

.low:
  djnz .div
  push af
  ld a,h
  or l
  call nz,.digits   ; Higher digits.
  pop af
  add a,'0'
  jr putc

; Print A, 0 to 255, in decimal.
; In A.

dec8:

; Emit a bit, mode, restart or
; index magnitude. At most two
; quotients precede the last digit.

  cp 10
  jr c,.digit
  ld b,$FF       ; exclude last borrow

.more:
  inc b
  sub 10
  jr nc,.more
  add a,10
  push af
  ld a,b
  call dec8
  pop af

.digit:
  add a,'0'
  jr putc

; Print the string after the call, its
; last character marked with bit 7, and
; return past it.
; Keeps BC, DE, HL.

say:
  ex (sp),hl     ; HL is the string.
  push bc        ; Keep BC.
  call istr      ; Print it.
  pop bc         ; Restore BC.
  ex (sp),hl     ; Return past it.
  ret            ; Return.
