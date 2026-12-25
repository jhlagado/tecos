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

; The INPUT module's line reader calls
; this for each key. Without a channel
; it is the console's next key, or 0, in
; A. Else read the channel's whole line
; into the buffer and return past the
; line reader. The stack has two return
; addresses in it, with the place of the
; count between them.

chLine:
  ld a,(Route)
  or a
  jp z,bkKey
  pop de
  pop hl         ; the count
  pop de
  push hl
  inc hl         ; the text
  ld b,0
%include "READLINE.ASM"
