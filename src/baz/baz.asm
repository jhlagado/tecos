; BAZ, the interpreter (P7 BZ-38). This
; first part loads a .BAS file into the
; program area as tokens and reports its
; size. It reads the file one 128-byte
; record at a time and gathers each line
; in LINEBUF. The compiler's CRUNCH
; turns keywords into the same tokens
; BAZA uses, so a file means the same
; program to both. BZTOKEN then stores
; the line with names as slots and whole
; numbers in binary.

; The program area starts at PROGBASE. A
; line there is its length byte, its
; number as a word and its tokens. A
; zero length ends the program. The name
; tables sit below the stack, under the
; ceiling at 0006h.

  ORG $0100

; Set the stack at the ceiling and the
; tables below it, then open the file
; the command line names: NAME.BAS when
; no type is given.

START:
  ld hl,(6)      ; the ceiling
  ld sp,hl       ; the stack
  call BZTINIT   ; the name tables
  ld hl,$5D      ; the name's first
  ld a,(hl)      ; its first byte
  cp 32          ; no name?
  jp z,USAGE     ; none: usage
  ld a,($65)     ; the type
  cp 32          ; no type given?
  jr nz,OPENIT   ; one is given
  ld hl,BASTYPE  ; else BAS
  ld de,$65      ; the FCB type
  ld bc,3        ; BAS
  ldir           ; copied in

OPENIT:
  xor a          ; a fresh open
  ld ($68),a     ; the extent
  ld ($7C),a     ; the record
  ld de,$5C      ; the FCB
  ld c,15        ; open the file
  call 5         ; open the file
  inc a          ; FFh: not found
  jp z,NOFILE    ; FFh+1: none
  ld hl,PROGBASE
  ld (PEND),hl
  ld de,LINEBUF  ; the line so far

; Read a record and pass its bytes to
; the line gatherer. HL walks the record
; and B counts what is left of it.

NEXTREC:
  push de        ; the line cursor
  ld de,$5C      ; the FCB
  ld c,20        ; read a record
  call 5
  pop de         ; the line cursor
  or a           ; the end of the file?
  jr nz,EOF      ; nonzero: no more
  ld hl,$80      ; the record's bytes
  ld b,128       ; its bytes

; Copy bytes into the line until a CR or
; LF. ^Z ends the text, and a byte with
; bit 7 set is refused, as BAZA refuses
; it.

GATHER:
  ld a,(hl)      ; the next byte
  cp 32          ; a control byte?
  jr c,CONTROL   ; below space
  or a
  jp m,BADBYTE   ; not ASCII
  ld (de),a      ; into the line
  inc de

GNEXT:
  inc hl
  djnz GATHER
  jr NEXTREC

; CR or LF ends a line. Tab is kept, as
; a space. ^Z is the end of the text.
; Any other control byte is refused.

CONTROL:
  cp 13          ; CR
  jr z,ENDLINE   ; a line ends
  cp 10          ; LF
  jr z,ENDLINE   ; and so it does
  cp 9           ; a tab stays
  jr z,KEEPTAB   ; tab: kept
  cp 26          ; ^Z
  jr z,EOF       ; the text ends
  jp BADBYTE     ; none other

KEEPTAB:
  ld (de),a      ; the tab
  inc de
  jr GNEXT       ; the next byte

; A line ends: store it, unless it is
; empty, as after the CR of a CR LF.

ENDLINE:
  push hl        ; the record cursor
  push bc        ; and its count
  call FLUSH     ; store the line
  pop bc         ; the count
  pop hl         ; the cursor
  ld de,LINEBUF  ; a new line
  jr GNEXT       ; the next byte

; The end of the text: store any last
; line without its ending, close the
; program and report.

EOF:
  call FLUSH     ; any last line
  ld hl,(PEND)
  ld (hl),0      ; the program's end
  jp REPORT      ; and report

; Store the gathered line, DE its end,
; if it holds anything. A line past 255
; bytes is refused. Main registers
; change.

FLUSH:
  ld hl,LINEBUF
  ex de,hl       ; HL = the end
  or a           ; clear borrow
  sbc hl,de      ; its length
  ret z          ; empty
  ld a,h         ; the high byte
  or a           ; past 255?
  jp nz,LONGLINE
  add hl,de      ; the end again
  ld (hl),0      ; zero-ended
  ex de,hl       ; HL = LINEBUF
  jp BZLINE      ; and store it

; Print "BAZ: n lines, m bytes" and end.

REPORT:
  ld de,MSGBAZ
  call PRMSG     ; BAZ: 
  ld hl,(NLINES)
  call PRDEC     ; the line count
  ld de,MSGLINES
  call PRMSG     ;  lines, 
  ld hl,(PEND)
  ld de,PROGBASE
  or a           ; clear borrow
  sbc hl,de      ; the program's size
  inc hl         ; and its end byte
  call PRDEC     ; the byte count
  ld de,MSGBYTES
  call PRMSG     ; CR LF
  jp 0           ; warm boot

; Errors: print the message and end.

USAGE:
  ld de,MSGUSE   ; no name given
  jr FAIL        ; print and end

NOFILE:
  ld de,MSGNOF   ; not found
  jr FAIL        ; print and end

BADBYTE:
  ld de,MSGBAD   ; not ASCII
  jr FAIL        ; print and end

LONGLINE:
  ld de,MSGLONG  ; too long

; Print the message at DE and end with a
; warm boot.

FAIL:
  call PRMSG     ; the message
  jp 0           ; warm boot

; Print the $-ended message at DE. Main
; registers change.

PRMSG:
  ld c,9         ; print a string
  jp 5           ; BDOS 9

; Print HL in decimal, without leading
; zeros. Main registers change.

PRDEC:
  ld de,DECBUF+5
  ld a,'$'       ; the end mark
  ld (de),a      ; the string's end

PRDLOOP:
  dec de         ; one place up
  push de        ; its address
  ld de,10       ; the divisor
  call DIV16     ; HL / 10, A = rest
  pop de         ; the place
  add a,'0'      ; the digit
  ld (de),a      ; the next digit up
  ld a,h         ; the quotient
  or l           ; more digits?
  jr nz,PRDLOOP  ; more digits
  jp PRMSG       ; DE at the first

; Divide HL by DE, unsigned: HL = the
; quotient, A = the remainder, which
; must fit a byte. BC changes.

DIV16:
  ld b,16        ; quotient bits
  xor a          ; the remainder

DIVBIT:
  add hl,hl      ; the next bit
  rla            ; into the rest
  cp e           ; room to subtract?
  jr c,DIVNO     ; too small
  sub e          ; take it away
  inc l          ; a quotient bit

DIVNO:
  djnz DIVBIT    ; all 16 bits
  ret            ; A = the rest

; The shared tail EDLINE ends through: A
; = 1, NZ, NC.

RETNZ1:
  ld a,1         ; A = 1
  or a           ; NZ, NC
  ret            ; NZ, NC

%include "BZTOKEN.ASM"
%include "EDITOR.ASM"
%include "NAMES.ASM"
%include "SPACE.ASM"
%include "LEX.ASM"
%include "UPPER.ASM"
%include "KEYWORDS.INC"

BASTYPE:  DB    "BAS"
MSGBAZ:   DB    "BAZ: $"
MSGLINES: DB    " lines, $"
MSGBYTES: DB    " bytes",13,10,"$"
MSGUSE:   DB    "Usage: BAZ [d:]name"
          DB    13,10,"$"
MSGNOF:   DB    "File not found"
          DB    13,10,"$"
MSGBAD:   DB    "Invalid source byte"
          DB    13,10,"$"
MSGLONG:  DB    "Line too long"
          DB    13,10,"$"
NLINES:   DW    0
PEND:     DW    0
DECBUF:   DS    6
LINEBUF:  DS    260
PROGBASE:
