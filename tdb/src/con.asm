; Console output and input, through the
; real BDOS.

;@ROUTINE
; The listing's window: a line is held
; in wnBuf and drawn at its row with
; PUTAT, hardware service 16 through
; FF0Bh, at its line feed. When PUTAT
; refuses (status 2: the console is not
; the video, or the video is claimed),
; the line goes to the BDOS and so does
; the rest.

; A row's cells.

WNLEN     EQU   80

; TEC-OS's hardware services.

HWSVC     EQU   $FF0B

; E is the character.

wnPut:
  ld a,e         ; It.
  cp 10          ; A line feed
  jr z,.draw     ; draws the line.
  cp 13          ; A return
  jr z,pcRet     ; is the row's start
                 ; already.
  ld hl,wnCnt    ; Held so far.
  ld a,(hl)      ; The count.
  cp WNLEN       ; Past the row?
  jr nc,pcRet    ; Clipped.
  inc (hl)       ; One more.
  ld hl,wnBuf    ; Its place:
  add a,l        ; the buffer
  ld l,a         ; plus
  jr nc,.in      ; the
  inc h          ; count.

; There.

.in:
  ld (hl),e      ; Held.
  jr pcRet       ; Done.

; The line, padded with spaces.

.draw:
  ld hl,wnRow    ; Its row,
  ld d,(hl)      ; then the next.
  inc (hl)       ; Moved on.
  ld hl,wnLeft   ; One row
  dec (hl)       ; fewer.
  ld e,0         ; From column 0,
  ld b,WNLEN     ; the row's cells,
  ld hl,wnBuf    ; from the buffer.
  ld c,16        ; PUTAT.
  push ix        ; Keep IX
  push iy        ; and IY.
  call HWSVC     ; Drawn.
  pop iy         ; Restore IY
  pop ix         ; and IX.
  jr nc,.next    ; Drawn: the next line.
  xor a          ; Refused: the BDOS
  ld (wnLeft),a  ; from here on.
  ld hl,wnBuf    ; The line held
  ld a,(wnCnt)   ; so far.
  ld b,a         ; Its count,
  inc b          ; one more for the
                 ; first
  jr .end        ; test.

; One character.

.out:
  ld a,(hl)      ; It.
  inc hl         ; Past it.
  call putc      ; Printed.

; Any more?

.end:
  djnz .out      ; Yes.
  call crlf      ; The line's end.

; An empty line.

.next:
  call wnClr     ; Cleared.
  jr pcRet       ; Done.

;@ROUTINE
; Fill the window's line with spaces,
; none held.
;
; Clear.

wnClr:
  ld hl,wnBuf    ; The buffer:
  ld (hl),' '    ; a space,
  ld de,wnBuf+1  ; then
  ld bc,WNLEN-1  ; the rest
  ldir           ; the same.
  xor a          ; None
  ld (wnCnt),a   ; held.
  ret            ; Return.

;@ROUTINE IN A PRESERVES BC,DE,HL
; Print the character in A.
;
; One character.

putc:
  push bc        ; Keep BC.
  push de        ; Keep DE.
  push hl        ; Keep HL.
  ld e,a         ; The character.
%IF LCDMATR
  ld hl,(lcdOut)
  ld a,h
  or l
  jp nz,lcdPut
%ENDIF
  ld a,(wnLeft)  ; Into the listing's
                 ; window?
  or a           ; Test.
  jr nz,wnPut    ; Yes.
  ld c,2         ; Console output.
  call bdos      ; Print it.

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

; A new line.

crlf:
  ld a,13        ; CR.
  call putc      ; Print it.
  ld a,10        ; LF.
  jr putc        ; Print it.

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

;@ROUTINE OUT A,HL
; Read a line into lineBuf, uppercase,
; ended by zero. HL is its start and A
; its first character.
;
; Read a line.

getLine:

; BDOS's buffer: size, count, text.

  ld de,lineBuf-2
  ld a,LINELEN   ; Its size.
  ld (de),a      ; Set it.
  ld c,10        ; Read a console line.
  call bdos      ; Read it.

; The count.

  ld hl,lineBuf-1
  ld e,(hl)      ; Characters read.
  ld d,0         ; As a word.
  inc hl         ; The text.
  push hl        ; Keep its start.
  add hl,de      ; Its end.
  ld (hl),0      ; Ended by zero.
  pop hl         ; The start.
  push hl        ; Keep it.

; Uppercase each character.

.up:
  ld a,(hl)      ; One.
  or a           ; The end?
  jr z,.done     ; Yes.
  cp 'a'         ; Lowercase?
  jr c,.next     ; No.
  cp 'z'+1       ; Still lowercase?
  jr nc,.next    ; No.
  sub $20        ; Uppercase.
  ld (hl),a      ; Keep it.

; The next.

.next:
  inc hl         ; Advance.
  jr .up         ; Again.

; Return the start.

.done:
  call crlf      ; End the echoed line.
  pop hl         ; The start.
  ld a,(hl)      ; Its first character.
  ret            ; Return.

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
