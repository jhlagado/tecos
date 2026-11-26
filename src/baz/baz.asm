; BAZ, the interpreter. It
; loads a .BAS file into the program
; area as tokens, then runs it. Load
; speed comes first: records
; are read straight into a 1 KB window,
; and each line is tokenized where it
; lies, in one pass, by BZTOKEN.

; The program area starts at TAILBASE,
; or at PROGBASE when the program uses
; the tail.
; Below the ceiling at 0006h are the
; stack, the hash page of names, the
; keyword table, the names and the read
; window, from the top down.

  ORG $0100
  jp BZMAIN      ; past the runtime

; The compiled runtime, bound for BAZ,
; from 0103h: see BAZRT.INC.

%include "BAZRT.INC"

; Set the stack and the tables, then
; open the file the command line names:
; NAME.BAS when no type is given.

BZMAIN:
  ld hl,(6)      ; the ceiling
  ld sp,hl       ; the stack
  call TEDINIT   ; a TED session?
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
  ld hl,TAILBASE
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
  ld hl,(PHYS)
  inc hl         ; the file's next line
  ld (PHYS),hl
  ld hl,(WPTR)
  call BZLINE    ; HL past the line
  ld (WPTR),hl
  jr LINES

; The text is loaded: end the program
; and run it.

LOADED:
  ld hl,(PEND)
  ld (hl),0      ; the program's end
  inc hl
  ld (hl),0
  ld a,(NSLOTS)  ; kept, before the
  ld (NNAMES),a  ; tokenizer goes
  ld a,(TAILUSED)
  or a           ; the tail needed?
  jr nz,LDTAIL

; No tail: the tokens move down over the
; tokenizer and the tail, and hold no
; address yet.

  ld hl,(PEND)
  inc hl
  inc hl         ; past the end word
  ld de,TAILBASE
  or a           ; clear borrow
  sbc hl,de      ; the tokens' bytes
  ld b,h
  ld c,l
  ex de,hl       ; HL = TAILBASE
  ld de,LOADBASE
  ldir
  ld hl,(PEND)
  ld de,TAILBASE
  or a           ; clear borrow
  sbc hl,de      ; from the tokens'
  ld de,LOADBASE
  add hl,de      ; to the new start
  ld (PEND),hl
  ld hl,LOADBASE
  jr LDRUN       ; and run them

LDTAIL:
  ld (LDFREE),a  ; the tokenizer free

; The program uses the tail: the tokens,
; which hold no address yet, move up
; past it, and its bytes are read back
; from BAZ.COM.

  ld hl,PROGBASE
  ld de,TAILBASE
  or a           ; clear borrow
  sbc hl,de      ; the tail's bytes
  ld (TAILLN),hl
  ld de,(PEND)
  inc de         ; the last token byte
  add hl,de      ; and where it goes
  push de
  push hl
  ld de,(6)      ; the ceiling
  dec d          ; less the stack
  dec d
  dec d
  ex de,hl
  or a           ; clear borrow
  sbc hl,de      ; still below it?
  pop de         ; the destination
  pop hl         ; the source
  jp c,NOMEM
  push hl
  ld bc,TAILBASE
  or a           ; clear borrow
  sbc hl,bc      ; the bytes, less one
  inc hl
  ld b,h
  ld c,l
  pop hl
  lddr           ; up, last first
  ld hl,(PEND)
  ld de,(TAILLN)
  add hl,de
  ld (PEND),hl
  call TAILREAD  ; the tail again
  ld hl,PROGBASE

LDRUN:
  ld (PROG),hl   ; the first line
  jp RUNPROG     ; and run it

; Read the tail, TAILBASE to PROGBASE,
; back from BAZ.COM on the drive it was
; loaded from, by random reads of the
; records that hold it. Main registers
; change.

TAILREAD:
  ld hl,BAZCOM
  call TNAME     ; DE = TFCB
  ld a,($50)     ; the load drive
  ld (TFCB),a
  ld c,15        ; open it
  call 5
  inc a          ; FFh: not there
  jp z,NOBAZ
  ld de,$80
  ld c,26        ; records at 0080h
  call 5
  ld hl,TAILBASE
  ld (TRDST),hl  ; where they go
  dec h          ; its file offset
  ld a,l
  and 127        ; within its record
  ld (TROFF),a
  add hl,hl      ; H = its record
  ld l,h
  ld h,0
  ld (TFCB+33),hl

TRLOOP:
  ld de,TFCB
  ld c,33        ; read the record
  call 5
  or a           ; read?
  jp nz,NOBAZ    ; none: no BAZ.COM
  ld a,(TROFF)   ; the first byte's
  ld e,a
  ld d,0
  ld hl,$80
  add hl,de      ; HL = its first byte
  ld a,128       ; a whole record
  sub e          ; the bytes after it
  ld c,a
  ld b,0         ; BC = the count
  push hl
  ld hl,PROGBASE
  ld de,(TRDST)
  or a           ; clear borrow
  sbc hl,de      ; the bytes still due
  push hl
  sbc hl,bc      ; fewer than these?
  pop hl
  jr nc,TRCOPY
  ld b,h
  ld c,l         ; just those

TRCOPY:
  pop hl
  ldir           ; into place
  ld (TRDST),de
  xor a          ; whole records after
  ld (TROFF),a
  ld hl,(TFCB+33)
  inc hl         ; the next record
  ld (TFCB+33),hl
  ld hl,PROGBASE
  or a           ; clear borrow
  sbc hl,de      ; all of it?
  jr nz,TRLOOP
  ret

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

; The most this line's tokens may reach,
; from PEND: two bytes for each byte of
; its text from HL, two more for a
; digit, as a one-digit number takes
; three, nine more for an F or a G, as
; FOR and GOSUB keep nine bytes, and 18
; for a D, as DEF keeps 18, plus eight.
; No other text grows more, so 255
; bytes make at most 1,700. Return
; HL = that address, also kept in
; LRESV. AF and BC change.

LRESERVE:
  push de
  push hl

; Far from the names, the scan is not
; needed: no line can reach past 1,700
; bytes, the most its 255 bytes may
; make.

  ld hl,(PEND)
  ld bc,1700     ; the most a line takes
  add hl,bc
  ld bc,(MEMTOP)
  or a           ; clear borrow
  sbc hl,bc      ; still below?
  add hl,bc      ; HL = that end
  jr c,LRFAR
  pop hl
  push hl
  ld bc,8        ; header and end

LRLOOP:
  ld a,(hl)
  inc hl
  cp 9           ; a tab is text
  jr z,LRCOUNT
  cp 32          ; a control ends it
  jr c,LRDONE

LRCOUNT:
  inc bc         ; two for each
  inc bc
  sub '0'
  cp 10          ; a digit?
  jr nc,LRFG
  inc bc         ; two more
  inc bc

LRFG:
  add a,'0'      ; the byte again
  or 32          ; folded
  ld e,9         ; nine more
  cp 'f'         ; F, for FOR?
  jr z,LRBODY
  cp 'g'         ; G, for GOSUB?
  jr z,LRBODY
  ld e,18        ; eighteen
  cp 'd'         ; D, for DEF?
  jr nz,LRLOOP

LRBODY:
  push hl
  ld h,0
  ld l,e         ; nine or eighteen
  add hl,bc      ; BC = the count
  ld b,h
  ld c,l
  pop hl
  jr LRLOOP      ; the next byte

LRDONE:
  ld hl,(PEND)   ; from the line
  add hl,bc      ; the worst end

LRFAR:
  ld (LRESV),hl
  pop bc         ; the text
  pop de
  ret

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

NOBAZ:
  ld hl,0        ; no line to name
  ld (PHYS),hl
  ld de,MSGBAZ
  jr FAIL        ; the tail not read

LONGLINE:
  ld de,MSGLONG

; Print the message at DE, write it to
; TED.ERR for a TED session, and end
; with a warm boot.

FAIL:
  push de
  call PRMSG     ; the message
  pop hl
  call TEDLOAD   ; and for TED
  ld c,0         ; BDOS 0: warm boot,
  jp 5           ; as the runtime does

; Print the $-ended message at DE. Main
; registers change.

PRMSG:
  ld c,9         ; print a string
  jp 5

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

%include "BZEXEC.ASM"
%include "BZEXPR.ASM"
%include "BZINT.ASM"
%include "BZDATA.ASM"
%include "BZTED.ASM"
%include "BZRST.ASM"

BASTYPE:  DB    "BAS"
MSGUSE:   DB    "Usage: BAZ [d:]name"
          DB    13,10,"$"
MSGNOF:   DB    "File not found"
          DB    13,10,"$"
MSGBAD:   DB    "Invalid source byte"
          DB    13,10,"$"
MSGLONG:  DB    "Line too long"
          DB    13,10,"$"
MSGBAZ:   DB    "BAZ.COM not found"
          DB    13,10,"$"
NLINES:   DW    0
PEND:     DW    0
WIN:      DW    0
WLIM:     DW    0
WPTR:     DW    0
WEND:     DW    0
EOFF:     DB    0
DECBUF:   DS    6
PROG:     DW    0
TAILUSED: DB    0
FIRSTD:   DW    $FFFF
LDFREE:   DB    0
NNAMES:   DB    0
TROFF:    DB    0
TAILLN:   DW    0
TRDST:    DW    0
BAZCOM:   DB    0,"BAZ     COM"

; The tokenizer and its tables, which
; only loading uses, just before the
; tail: a program that needs no tail
; has its tokens moved down over both,
; and one that does keeps its variable
; cells here when they fit.

LOADBASE:
%include "BZTOKEN.ASM"
%include "BZKTAB.ASM"
%include "LEX.ASM"
%include "UPPER.ASM"
%include "KEYWORDS.INC"
LOADEND:

; The tail: the statements and functions
; few programs use, and the maths module
; last. The tokens load over it, and a
; program that uses any of it has it
; read back from BAZ.COM.

TAILBASE:
%include "BZMISC.ASM"
%include "BZFN.ASM"
%include "BZCALL.ASM"
MFBASE:
%include "BAZMF.INC"
PROGBASE:
