; The transfer module: GOTO's jump, the
; error raise that every other module
; reaches as GORAIS, ON ERROR's trap
; and ERR and ERL. A program that
; transfers, raises a run-time error or
; uses the control module includes it.
; The template builder assembles it at
; a fixed origin after the console
; core, whose addresses it supplies.

; An error message is the text "?NAME
; ERROR IN ", given as its address and
; length. The raise adds the line.

; GOTO: jump to the native address DE.
; HL is the BASIC line, for an error.
; A zero target is UNDEF'D STATEMENT
; and FFFFh is SYNTAX. The compiler
; refuses a missing line itself, so
; these are guards. The jump pushes
; nothing, and keeps IX, IY and the
; alternates. A, DE and HL change.

RGOTO:
  ld a,d
  cp $FF         ; no code lives here
  jr nz,RGCHECK
  ld a,e
  cp $FF         ; FFFFh: SYNTAX
  jr z,RGSYNTAX

RGCHECK:
  ld a,d
  or e           ; no such line?
  jr z,RGUNDEF
  ex de,hl
  jp (hl)        ; the target

RGSYNTAX:
  ld de,SYNTMSG
  ld b,SYNTLEN   ; its length
  jr RGERROR

RGUNDEF:
  ld de,UNDEFMSG
  ld b,UNDEFLEN  ; its length

; Raise the error whose message is the
; B bytes at DE, at BASIC line HL. With
; ON ERROR armed this is RGTRAP. Else
; end a part-printed line, print the
; message, the line and CR LF, and exit
; through RT_FAIL with status 1. Uses
; IX, IY and DECBUF. Never returns.

RGERROR:
  push hl        ; the BASIC line
  ld hl,(GOTRAP)
  ld a,h
  or l           ; ON ERROR armed?
  jr nz,RGTRAP

; A program that ran DEF CALL may hold
; the display, which hides the console:
; context byte 19 says so. RGFREE gives
; the display back first.

  ld a,(RT_COL+1)
  or a           ; did DEF CALL run?
  call nz,RGFREE
  ld a,(RT_COL)
  or a           ; at a line's start?
  jr z,RGPREFIX
  push bc        ; the message length
  push de        ; and its address
  ld hl,GOCRLF
  ld b,2         ; end PRINT's line
  call RT_PRINT
  pop de
  pop bc

RGPREFIX:
  ex de,hl       ; HL = the message
  call RT_PRINT

; The line in decimal: five digits into
; DECBUF, each by repeated subtraction
; of its power of ten.

  pop hl         ; the BASIC line
  ld ix,DECBUF   ; the digits
  ld iy,DIVISORS
  ld b,5         ; five digits

RGDIGIT:
  ld e,(iy+0)
  ld d,(iy+1)    ; DE = this power
  ld c,'0'-1     ; one below "0"

RGSUB:
  inc c          ; this digit, so far
  or a           ; clear borrow
  sbc hl,de
  jr nc,RGSUB
  add hl,de      ; one too many taken
  ld (ix+0),c
  inc ix         ; the next digit
  inc iy
  inc iy         ; the next power
  djnz RGDIGIT

; Skip leading zeros, keeping the last
; digit, so that line 0 prints as 0.

  ld hl,DECBUF
  ld b,5         ; digits to print

RGZERO:
  ld a,b
  cp 1           ; the last digit?
  jr z,RGPRINT
  ld a,(hl)
  cp '0'         ; a leading zero?
  jr nz,RGPRINT
  inc hl
  dec b          ; dropped
  jr RGZERO

RGPRINT:
  call RT_PRINT  ; the line number
  ld hl,GOCRLF
  ld b,2         ; CR LF
  call RT_PRINT
  jp RT_FAIL     ; status 1, warm boot

; Give back the PICO9918 if the program
; holds it: TEC-OS's INFO service, ROM
; service 0, sets bit 4 of B while it is
; claimed, and VIDEO, service 3, with B
; 0 releases it, which restores the
; console and clears its screen, so the
; column is 0 again. BC and DE survive.

RGFREE:
  push bc        ; the message length
  push de        ; and its address
  ld c,0         ; INFO
  call $C008
  bit 4,b        ; the display claimed?
  jr z,RGFDONE
  ld b,0         ; give it back
  ld c,3         ; VIDEO
  call $C008
  xor a          ; the screen is clear
  ld (RT_COL),a

RGFDONE:
  pop de
  pop bc
  ret

; ON ERROR is armed, with the handler at
; HL and the BASIC line on the stack.
; Find ERR from the message's first
; letter and length, keep it and the
; line as ERL, and disarm, so another
; error stops the program. Undo any
; DEF FN calls, empty the evaluation
; slots back to the base ON ERROR kept
; in GOEVL, empty the CPU stack and go
; to the handler. FOR and GOSUB frames
; stay.

RGTRAP:
  push hl        ; the handler
  ld hl,RGCODES
  inc de         ; past the ?
  ld a,(de)
  ld c,a         ; C = its first letter

RGCLOOP:
  ld a,(hl)      ; an entry's letter
  or a           ; the end: ERR 0
  jr z,RGCODE
  inc hl
  cp c           ; this letter?
  ld a,(hl)      ; its length
  inc hl
  jr nz,RGCNEXT
  cp b           ; and this length?
  jr z,RGCFOUND

RGCNEXT:
  inc hl         ; past its number
  jr RGCLOOP

RGCFOUND:
  ld a,(hl)      ; MBASIC's number

RGCODE:
  ld (GOERR),a
  pop de         ; the handler
  pop hl         ; the BASIC line
  ld (GOERL),hl
  push de        ; the handler
  call RGFNUN    ; abandon DEF FN calls
  pop de
  ld hl,0        ; disarmed
  ld (GOTRAP),hl
  ld hl,(GOEVL)  ; no slots in use
  ld (RT_CTX+8),hl
  ld sp,(RT_CTX+16)
  ex de,hl
  jp (hl)        ; the handler

; Undo each DEF FN call in progress,
; innermost first, along the chain of
; frames from context word 4. A frame
; holds the caller's frame, then the
; address of the function's running
; flag, which comes after its body's
; address. Clear the flag, and put back
; the parameter's value, which the body
; saved six and eight bytes below the
; frame. The body starts PUSH DE, LD
; HL,(param), so the parameter's
; address is its third and fourth
; bytes. Main registers change.

RGFNUN:
  ld hl,(RT_CTX+4)

RGFNLP:
  ld a,h
  or l           ; no more calls?
  jr z,RGFNEND
  push hl        ; the frame
  ld e,(hl)
  inc hl
  ld d,(hl)      ; the caller's frame
  inc hl
  push de
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = running flag
  xor a
  ld (de),a      ; not running
  ex de,hl
  dec hl
  ld d,(hl)
  dec hl
  ld e,(hl)      ; DE = the body
  ex de,hl
  inc hl
  inc hl         ; the parameter word
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = the parameter
  pop bc         ; the caller's frame
  pop hl         ; the frame
  push bc
  ld bc,-6
  add hl,bc      ; the low word
  ldi
  ldi
  ld bc,-4
  add hl,bc      ; the high word
  ldi
  ldi
  pop hl         ; the caller's frame
  jr RGFNLP

; Every call is undone: the chain is
; empty.

RGFNEND:
  ld (RT_CTX+4),hl
  ret

; ERR into the f32 slot at DE. GOERLF
; does the same for ERL, and GOWORDF
; for the word in HL, which FRE uses:
; each a whole number from 0 to 65535.
; Main registers change.

GOERRF:
  ld a,(GOERR)
  ld l,a
  ld h,0         ; ERR as a word
  jr GOWORDF

GOERLF:
  ld hl,(GOERL)

GOWORDF:
  ld b,127+15    ; exponent of bit 15
  ld a,h
  or l           ; zero?
  jr nz,GONORM
  ld b,a         ; zero is all zeros
  jr GOSTORE

; Shift the leading 1 up to bit 15.

GONORM:
  bit 7,h        ; there yet?
  jr nz,GOSTORE
  add hl,hl      ; one place up
  dec b          ; and one less power
  jr GONORM

; Little-endian f32: a zero low byte,
; the word's low 8 bits, the exponent's
; low bit over the top 7 bits, then a
; clear sign over the exponent's high 7
; bits.

GOSTORE:
  xor a          ; no low bits
  ld (de),a
  inc de
  ld a,l         ; the low 8 bits
  ld (de),a
  inc de
  ld a,b         ; exponent low bit
  rrca           ; to bit 7
  and $80
  ld c,a
  ld a,h         ; the top bits
  and $7F        ; less the leading 1
  or c
  ld (de),a
  inc de
  ld a,b
  srl a          ; exponent high bits
  ld (de),a
  ret

; For each error a trap can name: the
; message's first letter, its length
; and MBASIC's error number. Another
; message is ERR 0.

RGCODES:  DB    'N',27,1,'S',17,2
          DB    'R',31,3,'O',22,4
          DB    'I',27,5,'O',19,6
          DB    'O',24,7,'U',28,8
          DB    'B',24,9,'R',24,10
          DB    'D',27,11,'T',24,13
          DB    'S',26,15,'U',27,18
          DB    0

; ON ERROR's state. The compiled ON
; ERROR stores the handler, or 0, in
; GOTRAP and the evaluation base in
; GOEVL.

GOSTATE:
GOTRAP:   DW    0
GOEVL:    DW    0
GOERL:    DW    0
GOERR:    DB    0
UNDEFMSG: DB    "?UNDEF'D STATEMENT"
  DB " ERROR IN "

UNDEFEND:
UNDEFLEN  EQU   UNDEFEND-UNDEFMSG
SYNTMSG:  DB    "?SYNTAX ERROR IN "

SYNTEND:
SYNTLEN   EQU   SYNTEND-SYNTMSG
GOCRLF:   DB    13,10
DIVISORS: DW    10000,1000,100,10,1
DECBUF:   DS    5

; The template builder reads the export
; table here and drops it.

GOEND:
  DB "BZGO"
  DW RGOTO,GOSTATE,GOEND,RGERROR
  DW GOTRAP,GOERRF,GOERLF,GOWORDF
