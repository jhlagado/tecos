; BAZ, the interpreter (P7 BZ-38). This
; part loads a .BAS file into the
; program area as tokens and reports its
; size. Load speed comes first: records
; are read straight into a 4 KB window,
; and each line is tokenized where it
; lies, in one pass, by BZTOKEN.

; The program area starts at PROGBASE.
; Below the ceiling at 0006h are the
; stack, the hash page of names, the
; keyword table, the names and the read
; window, from the top down.

  ORG $0100

; Set the stack and the tables, then
; open the file the command line names:
; NAME.BAS when no type is given.

START:
  ld hl,(6)      ; the ceiling
  ld sp,hl       ; the stack
  call BZTINIT   ; the tables
  call BZKINIT   ; the keyword table
  ld a,($5D)     ; the name's first
  cp 32          ; no name?
  jp z,USAGE
  ld a,($65)     ; the type
  cp 32          ; none given?
  jr nz,OPENIT
  ld hl,BASTYPE
  ld de,$65      ; the FCB type
  ld bc,3        ; BAS
  ldir

OPENIT:
  xor a          ; a fresh open
  ld ($68),a     ; the extent
  ld ($7C),a     ; the record
  ld de,$5C      ; the FCB
  ld c,15        ; open the file
  call 5
  inc a          ; FFh: not found
  jp z,NOFILE
  ld hl,PROGBASE
  ld (PEND),hl   ; no tokens yet
  ld hl,(WIN)
  ld (WPTR),hl   ; the window empty
  ld (WEND),hl
  call REFILL    ; and filled

; Store lines until the end of the
; text. Before each, at least 256 bytes
; must be in the window, so a line of
; at most 255 lies whole within it,
; unless the file ends first.

LINES:
  ld a,(EOFF)
  or a           ; the file all read?
  jr nz,LNOW
  ld hl,(WEND)
  ld de,(WPTR)
  or a           ; clear borrow
  sbc hl,de      ; the bytes left
  ld a,h
  or a           ; 256 or more?
  jr nz,LNOW
  call SHIFT     ; the rest down
  call REFILL    ; and more after

LNOW:
  ld hl,(WPTR)
  ld a,(hl)
  cp 26          ; the text's end?
  jr z,LOADED
  call BZLINE    ; HL past the line
  ld (WPTR),hl
  jr LINES

; The text is loaded: end the program
; and report.

LOADED:
  ld hl,(PEND)
  ld (hl),0      ; the program's end
  inc hl
  ld (hl),0
  jp REPORT

; Read records into the window at WEND
; until it is full or the file ends.
; Each comes in at 0080h and is copied
; up, which costs less than a BDOS call
; to move the DMA address. At the end a
; ^Z follows the last byte; else a zero
; marks the window's end. Main
; registers change.

REFILL:
  ld a,(EOFF)
  or a           ; already at its end
  ret nz

RFLOOP:
  ld hl,(WEND)
  ld de,128      ; a record
  add hl,de
  ld de,(WLIM)
  or a           ; clear borrow
  sbc hl,de      ; room for it?
  jr z,RFREAD
  jr nc,RFFULL

RFREAD:
  ld de,$5C      ; the FCB
  ld c,20        ; read a record
  call 5
  or a           ; the file's end?
  jr nz,RFEOF
  ld hl,$80      ; the record
  ld de,(WEND)
  ld bc,128
  ldir           ; into the window
  ld (WEND),de   ; one more record
  jr RFLOOP

RFEOF:
  ld a,1
  ld (EOFF),a    ; all read
  ld hl,(WEND)
  ld (hl),26     ; ^Z ends the text
  ret

RFFULL:
  ld hl,(WEND)
  ld (hl),0      ; the window's end
  ret

; Move the unread bytes, WPTR to WEND,
; to the window's start. Main registers
; change.

SHIFT:
  ld hl,(WEND)
  ld de,(WPTR)
  or a           ; clear borrow
  sbc hl,de      ; how many
  ld b,h
  ld c,l         ; BC = the count
  ex de,hl       ; HL = WPTR
  ld de,(WIN)
  ld a,b
  or c           ; nothing to move?
  jr z,SHDONE
  ldir

SHDONE:
  ld (WEND),de   ; the new end
  ld hl,(WIN)
  ld (WPTR),hl   ; read from the start
  ret

; Print "BAZ: n lines, m bytes" and end.

REPORT:
  ld de,MSGBAZ
  call PRMSG     ; BAZ:
  ld hl,(NLINES)
  call PRDEC     ; the line count
  ld de,MSGLINES
  call PRMSG     ; lines,
  ld hl,(PEND)
  ld de,PROGBASE
  or a           ; clear borrow
  sbc hl,de      ; the program's size
  inc hl         ; and its end word
  inc hl
  call PRDEC     ; the byte count
  ld de,MSGBYTES
  call PRMSG     ; bytes
  jp 0           ; warm boot

; Errors: print the message and end.

USAGE:
  ld de,MSGUSE
  jr FAIL        ; no name given

NOFILE:
  ld de,MSGNOF
  jr FAIL        ; not found

BADBYTE:
  ld de,MSGBAD
  jr FAIL        ; not ASCII

LONGLINE:
  ld de,MSGLONG

; Print the message at DE and end with
; a warm boot.

FAIL:
  call PRMSG     ; the message
  jp 0           ; warm boot

; Print the $-ended message at DE. Main
; registers change.

PRMSG:
  ld c,9         ; print a string
  jp 5

; Print HL in decimal, without leading
; zeros. Main registers change.

PRDEC:
  ld de,DECBUF+5
  ld a,'$'
  ld (de),a      ; the string's end

PRDLOOP:
  dec de         ; one place up
  push de
  ld e,10        ; the divisor
  call DIV16     ; HL / 10, A = rest
  pop de         ; the place
  add a,'0'      ; the digit
  ld (de),a
  ld a,h
  or l           ; more digits?
  jr nz,PRDLOOP
  jp PRMSG       ; DE at the first

; Divide HL by E, unsigned: HL = the
; quotient, A = the remainder. E must
; be below 128. B changes.

DIV16:
  ld b,16        ; quotient bits
  xor a          ; the remainder

DIVBIT:
  add hl,hl      ; the next bit
  rla            ; into the rest
  cp e           ; room to subtract?
  jr c,DIVNO
  sub e          ; take it away
  inc l          ; a quotient bit

DIVNO:
  djnz DIVBIT    ; all 16 bits
  ret

%include "BZTOKEN.ASM"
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
WIN:      DW    0
WLIM:     DW    0
WPTR:     DW    0
WEND:     DW    0
EOFF:     DB    0
DECBUF:   DS    6
PROGBASE:
