; INPUT and GET in a program that opens
; files. This module of BASEC.RTL
; follows the one for files when the
; program has either statement. The
; compiler changes words of the INPUT
; module to call these. While Route is
; not 0 the bytes are a channel's.

; The end of INPUT, for EXTRA IGNORED:
; print the B bytes at HL, on the
; console again. A changes.

chExtra:
  call ioReset

; REDO FROM START is for the console. A
; channel's bad item is an error.

chRedo:
  ld a,(Route)
  or a
  jp nz,ioError

; Print the B bytes at HL, a prompt or
; the LF after a line, unless a channel
; is read.

chMark:
  ld a,(Route)
  or a
  ret nz
  jp PRBYTES

; GET's key, in A, from the console or a
; channel, in the place of a BDOS call.
; The end of a file is an error. The
; serial port has no end.

chGet:
  ld a,(Route)
  or a
  jp z,bkKey
  push af
  call ioByte
  pop bc         ; B = the route
  dec b
  dec b
  ret z          ; the serial port
  cp 26
  ret nz
  jp ioError

; B = the length of GET's string: 0 when
; Z is set, for no key, else 1. A zero
; byte of a channel is a byte. A
; changes.

chLen:
  ld b,1
  ret nz
  ld a,(Route)
  or a
  ret nz
  dec b
  ret

; Read a line into the buffer at DE, as
; BDOS function 10 does. That function
; can warm boot on Ctrl-C and strand a
; file being written, so then the keys
; are read here. DE has the 80-byte
; line's limit, count and text.

chLine:
  ld hl,Writing
  ld a,(Route)
  or (hl)
  jp z,BSAFE
  ex de,hl
  inc hl         ; the count
  push hl
  inc hl         ; the text
  ld b,0
  ld a,(Route)
  or a
  jr z,chKey
%include "READLINE.ASM"

; The console's keys, while a file is
; written.

chKey:
  call chReadK
chGot:
  cp 13
  jr z,chDone
  cp 10
  jr z,chDone
  cp 8
  jr z,chBack
  cp 127
  jr z,chBack
  cp 27
  jr z,chEsc
  cp 9
  jr z,chAdd
  cp 32
  jr c,chKey
  cp 127
  jr nc,chKey
chAdd:
  ld (hl),a
  inc hl
  inc b
chShow:
  call chEcho
  ld a,b
  cp 80
  jr c,chKey
chDone:
  pop hl
  ld (hl),b
  ld a,13
  jr chEcho
chBack:
  ld a,b
  or a
  jr z,chKey
  dec hl
  dec b
  ld a,8
  call chEcho
  ld a,32
  call chEcho
  ld a,8
  jr chShow
chEsc:
  call chReadK
  cp '['
  jr nz,chGot
chSkip:
  call chReadK
  cp 64
  jr c,chSkip
  jr chKey
chReadK:
  push hl
  push bc
  call bkKey     ; Ctrl-C stops there
  pop bc
  pop hl
  or a
  jr z,chReadK
  ret
chEcho:
  push hl
  push bc
  ld e,a
  ld c,6
  call BCALL
  pop bc
  pop hl
  ret
