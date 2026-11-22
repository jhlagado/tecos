; Character output and the BDOS call.
; TBG prints nothing to the console:
; putc writes into a formatted LCD row
; while lcdOut is set, and into the LCD
; message row otherwise.

;@ROUTINE IN A PRESERVES BC,DE,HL
; Print the character in A.
;
; One character.

putc:
  push bc        ; Keep BC.
  push de        ; Keep DE.
  push hl        ; Keep HL.
  ld e,a         ; The character.
  ld hl,(lcdOut)
  ld a,h
  or l
  jp nz,lcdPut   ; Into a formatted row,
  jp msgPut      ; else the message row.

; Done.

pcRet:
  pop hl         ; Restore HL.
  pop de         ; Restore DE.
  pop bc         ; Restore BC.
  ret            ; Return.

;@ROUTINE IN C,DE OUT A,HL
; Call the real BDOS, keeping IX and IY.
;
; Call the BDOS.

bdos:
  push ix        ; Keep IX.
  push iy        ; Keep IY.

; The real entry,

  ld hl,(realBd)
  call .go       ; called.
  pop iy         ; Restore IY.
  pop ix         ; Restore IX.
  ret            ; Return.

; Jump to it.

.go:
  jp (hl)        ; Enter the BDOS.

; A space.

space:
  ld a,' '       ; The space.
  jr putc        ; Print it.

;@ROUTINE IN B PRESERVES DE,HL
; Print B spaces.
;
; Spaces.

spN:
  call space     ; One.
  djnz spN       ; All.
  ret            ; Return.

;@ROUTINE IN HL PRESERVES BC,DE
; Print the zero-terminated string at
; HL; HL ends past the zero.
;
; A string.

puts:
  ld a,(hl)      ; One character.
  inc hl         ; Past it.
  or a           ; The end?
  ret z          ; Yes.
  call putc      ; Print it.
  jr puts        ; The next.

;@ROUTINE IN HL PRESERVES BC,DE,HL
; Print HL as four hex digits; hex2
; prints A as two.
;
; A word.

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
  add a,$90      ; The DAA trick:
  daa            ; 0-9 or A-F.
  adc a,$40      ; Then
  daa            ; to ASCII.
  jr putc        ; Print it.

;@ROUTINE IN HL
; Print HL in hex with a leading $.
;
; A $ word.

hexS:
  ld a,'$'       ; The prefix.
  call putc      ; Print it.
  jr hex4        ; The word.

;@ROUTINE IN A
; Print A, 0 to 255, in decimal.
;
; A byte in decimal.

dec8:
  ld l,a         ; As a word.
  ld h,0         ; Zero-extended.

;@ROUTINE IN HL
; Print HL in decimal, without
; leading zeros.
;
; A word in decimal.

dec16:
  ld b,0         ; No digit printed yet.
  ld de,10000    ; From the ten
                 ; thousands.
  call .place    ; That digit.
  ld de,1000     ; Thousands.
  call .place    ; That digit.
  ld de,100      ; Hundreds.
  call .place    ; That digit.
  ld de,10       ; Tens.
  call .place    ; That digit.
  ld a,l         ; Units, always.
  jr .out        ; Print it.

; Divide HL by DE: the digit.

.place:
  xor a          ; Count subtractions.

; Once.

.sub:
  or a           ; Clear carry.
  sbc hl,de      ; Take DE.
  jr c,.back     ; Too far.
  inc a          ; One more.
  jr .sub        ; Again.

; Undo the last.

.back:
  add hl,de      ; Restore.
  or a           ; A zero?
  jr nz,.out     ; No: print it.
  inc b          ; Anything printed yet?
  dec b          ; Test B.
  ret z          ; No: skip a leading
                 ; zero.

; Print the digit.

.out:
  inc b          ; Digits from now on.
  add a,'0'      ; As ASCII.
  jp putc        ; Print it.

;@ROUTINE IN HL OUT A,HL
; Skip spaces at HL. A is the first
; other character.
;
; Skip spaces.

skipSp:
  ld a,(hl)      ; One character.
  cp ' '         ; A space?
  ret nz         ; No.
  inc hl         ; Skip it.
  jr skipSp      ; Again.

;@ROUTINE
; Print the string after the call,
; zero-terminated, and return past it.
;
; An inline string.

say:
  ex (sp),hl     ; HL is the string.
  call puts      ; Print it.
  ex (sp),hl     ; Return past it.
  ret            ; Return.
