; BAZ, the interpreter. It
; loads a .BAS file into the program
; area as tokens, then runs it. Load
; speed comes first: records
; are read straight into a 1 KB window,
; and each line is tokenized where it
; lies, in one pass, by BZTOKEN.

; The program area starts at TailBase,
; or at ProgBase when the program uses
; the tail.
; Below the ceiling at 0006h are the
; read window and the names, from the
; top down. The stack is BzStack, low in
; memory after the resident code.

  ORG $0100
  jp bzMain      ; past the runtime

; The compiled runtime, bound for BAZ,
; from 0103h: see BAZRT.INC.

%include "BAZRT.INC"

; Set the stack and the tables, then
; open the file the command line names:
; NAME.BAS when no type is given.

bzMain:
  ld sp,BzStkTop    ; the stack
  call tedInit   ; a TED session?
  call bzTInit   ; the tables
  call bzKInit   ; the keyword table
  ld a,($5D)     ; the name's first
  cp 32          ; no name?
  jp z,usage
  ld a,($65)     ; the type
  cp 32          ; none given?
  jr nz,openIt
  ld hl,BasType
  ld de,$65      ; the FCB type
  ld bc,3        ; BAS
  ldir

openIt:
  xor a          ; a fresh open
  ld ($68),a     ; the extent
  ld ($7C),a     ; the record
  ld de,$5C      ; the FCB
  ld c,15        ; open the file
  call 5
  inc a          ; FFh: not found
  jp z,noFile
  ld hl,TailBase
  ld (PEnd),hl   ; no tokens yet
  ld hl,(Win)
  ld (WPtr),hl   ; the window empty
  ld (WEnd),hl
  call refill    ; and filled

; Store lines until the end of the
; text. Before each, at least 256 bytes
; must be in the window, so a line of
; at most 255 lies whole within it,
; unless the file ends first.

lines:
  ld a,(EofF)
  or a           ; the file all read?
  jr nz,lNow
  ld hl,(WEnd)
  ld de,(WPtr)
  or a           ; clear borrow
  sbc hl,de      ; the bytes left
  ld a,h
  or a           ; 256 or more?
  jr nz,lNow
  call shift     ; the rest down
  call refill    ; and more after

lNow:
  ld hl,(WPtr)
  ld a,(hl)
  cp 26          ; the text's end?
  jr z,loaded
  ld hl,(Phys)
  inc hl         ; the file's next line
  ld (Phys),hl
  ld hl,(WPtr)
  call bzLine    ; HL past the line
  ld (WPtr),hl
  jr lines

; The text is loaded: end the program
; and run it.

loaded:
  ld hl,(PEnd)
  ld (hl),0      ; the program's end
  inc hl
  ld (hl),0
  ld a,(NSlots)  ; kept, before the
  ld (NNames),a  ; tokenizer goes
  ld a,(TailUsed)
  or a           ; the tail needed?
  jr nz,ldTail

; No tail: the tokens move down over the
; tokenizer and the tail, and hold no
; address yet.

  ld hl,(PEnd)
  inc hl
  inc hl         ; past the end word
  ld de,TailBase
  or a           ; clear borrow
  sbc hl,de      ; the tokens' bytes
  ld b,h
  ld c,l
  ex de,hl       ; HL = TailBase
  ld de,LoadBase
  ldir
  ld hl,(PEnd)
  ld de,TailBase
  or a           ; clear borrow
  sbc hl,de      ; from the tokens'
  ld de,LoadBase
  add hl,de      ; to the new start
  ld (PEnd),hl
  ld hl,LoadBase
  jr ldRun       ; and run them

ldTail:
  ld (LdFree),a  ; the tokenizer free

; The program uses the tail: the tokens,
; which hold no address yet, move up
; past it, and its bytes are read back
; from BAZ.COM.

  ld hl,ProgBase
  ld de,TailBase
  or a           ; clear borrow
  sbc hl,de      ; the tail's bytes
  ld (TailLn),hl
  ld de,(PEnd)
  inc de         ; the last token byte
  add hl,de      ; and where it goes
  push de
  push hl
  ld de,(6)      ; the ceiling
  ex de,hl
  or a           ; clear borrow
  sbc hl,de      ; still below it?
  pop de         ; the destination
  pop hl         ; the source
  jp c,noMem
  push hl
  ld bc,TailBase
  or a           ; clear borrow
  sbc hl,bc      ; the bytes, less one
  inc hl
  ld b,h
  ld c,l
  pop hl
  lddr           ; up, last first
  ld hl,(PEnd)
  ld de,(TailLn)
  add hl,de
  ld (PEnd),hl
  call tailRead  ; the tail again
  ld hl,ProgBase

ldRun:
  ld (Prog),hl   ; the first line
  jp runProg     ; and run it

; Read the tail, TailBase to ProgBase,
; back from BAZ.COM on the drive it was
; loaded from, by random reads of the
; records that hold it. Main registers
; change.

tailRead:
  ld hl,BazCom
  call tName     ; DE = Tfcb
  ld a,($50)     ; the load drive
  ld (Tfcb),a
  ld c,15        ; open it
  call 5
  inc a          ; FFh: not there
  jp z,noBaz
  ld de,$80
  ld c,26        ; records at 0080h
  call 5
  ld hl,TailBase
  ld (TrdSt),hl  ; where they go
  dec h          ; its file offset
  ld a,l
  and 127        ; within its record
  ld (TrOff),a
  add hl,hl      ; H = its record
  ld l,h
  ld h,0
  ld (Tfcb+33),hl

trLoop:
  ld de,Tfcb
  ld c,33        ; read the record
  call 5
  or a           ; read?
  jp nz,noBaz    ; none: no BAZ.COM
  ld a,(TrOff)   ; the first byte's
  ld e,a
  ld d,0
  ld hl,$80
  add hl,de      ; HL = its first byte
  ld a,128       ; a whole record
  sub e          ; the bytes after it
  ld c,a
  ld b,0         ; BC = the count
  push hl
  ld hl,ProgBase
  ld de,(TrdSt)
  or a           ; clear borrow
  sbc hl,de      ; the bytes still due
  push hl
  sbc hl,bc      ; fewer than these?
  pop hl
  jr nc,trCopy
  ld b,h
  ld c,l         ; just those

trCopy:
  pop hl
  ldir           ; into place
  ld (TrdSt),de
  xor a          ; whole records after
  ld (TrOff),a
  ld hl,(Tfcb+33)
  inc hl         ; the next record
  ld (Tfcb+33),hl
  ld hl,ProgBase
  or a           ; clear borrow
  sbc hl,de      ; all of it?
  jr nz,trLoop
  ret

; Read records into the window at WEnd
; until it is full or the file ends.
; Each comes in at 0080h and is copied
; up, which costs less than a BDOS call
; to move the DMA address. At the end a
; ^Z follows the last byte; else a zero
; marks the window's end. Main
; registers change.

refill:
  ld a,(EofF)
  or a           ; already at its end
  ret nz

rfLoop:
  ld hl,(WEnd)
  ld de,128      ; a record
  add hl,de
  ld de,(Wlim)
  or a           ; clear borrow
  sbc hl,de      ; room for it?
  jr z,rfRead
  jr nc,rfFull

rfRead:
  ld de,$5C      ; the FCB
  ld c,20        ; read a record
  call 5
  or a           ; the file's end?
  jr nz,rfEof
  ld hl,$80      ; the record
  ld de,(WEnd)
  ld bc,128
  ldir           ; into the window
  ld (WEnd),de   ; one more record
  jr rfLoop

rfEof:
  ld a,1
  ld (EofF),a    ; all read
  ld hl,(WEnd)
  ld (hl),26     ; ^Z ends the text
  ret

rfFull:
  ld hl,(WEnd)
  ld (hl),0      ; the window's end
  ret

; Move the unread bytes, WPtr to WEnd,
; to the window's start. Main registers
; change.

shift:
  ld hl,(WEnd)
  ld de,(WPtr)
  or a           ; clear borrow
  sbc hl,de      ; how many
  ld b,h
  ld c,l         ; BC = the count
  ex de,hl       ; HL = WPtr
  ld de,(Win)
  ld a,b
  or c           ; nothing to move?
  jr z,shDone
  ldir

shDone:
  ld (WEnd),de   ; the new end
  ld hl,(Win)
  ld (WPtr),hl   ; read from the start
  ret

; The most this line's tokens may reach,
; from PEnd: two bytes for each byte of
; its text from HL, two more for a
; digit, as a one-digit number takes
; three, four more for a point, as a
; point alone takes six, nine more for
; an F or a G, as FOR and GOSUB keep
; nine bytes, and 18
; for a D, as DEF keeps 18, plus eight.
; No other text grows more, so 255
; bytes make at most 1,700. Return
; HL = that address, also kept in
; LResv. AF and BC change.

lReserve:
  push de
  push hl

; Far from the names, the scan is not
; needed: no line can reach past 1,700
; bytes, the most its 255 bytes may
; make.

  ld hl,(PEnd)
  ld bc,1700     ; the most a line takes
  add hl,bc
  ld bc,(MemTop)
  or a           ; clear borrow
  sbc hl,bc      ; still below?
  add hl,bc      ; HL = that end
  jr c,lrFar
  pop hl
  push hl
  ld bc,8        ; header and end

lrLoop:
  ld a,(hl)
  inc hl
  cp 9           ; a tab is text
  jr z,lrCount
  cp 32          ; a control ends it
  jr c,lrDone

lrCount:
  inc bc         ; two for each
  inc bc
  cp '.'         ; a point?
  jr nz,lrDig
  inc bc         ; four more, as .
  inc bc         ; alone takes six
  inc bc
  inc bc

lrDig:
  sub '0'
  cp 10          ; a digit?
  jr nc,lrfg
  inc bc         ; two more
  inc bc

lrfg:
  add a,'0'      ; the byte again
  or 32          ; folded
  ld e,9         ; nine more
  cp 'f'         ; F, for FOR?
  jr z,lrBody
  cp 'g'         ; G, for GOSUB?
  jr z,lrBody
  ld e,18        ; eighteen
  cp 'd'         ; D, for DEF?
  jr nz,lrLoop

lrBody:
  push hl
  ld h,0
  ld l,e         ; nine or eighteen
  add hl,bc      ; BC = the count
  ld b,h
  ld c,l
  pop hl
  jr lrLoop      ; the next byte

lrDone:
  ld hl,(PEnd)   ; from the line
  add hl,bc      ; the worst end

lrFar:
  ld (LResv),hl
  pop bc         ; the text
  pop de
  ret

; Errors: print the message and end.

usage:
  ld de,MsgUse
  jr fail        ; no name given

noFile:
  ld de,MsgNof
  jr fail        ; not found

badByte:
  ld de,MsgBad
  jr fail        ; not ASCII

noBaz:
  ld hl,0        ; no line to name
  ld (Phys),hl
  ld de,MsgBaz
  jr fail        ; the tail not read

longLine:
  ld de,MsgLong

; Print the message at DE, write it to
; TED.ERR for a TED session, and end
; with a warm boot.

fail:
  push de
  call prMsg     ; the message
  pop hl
  call tedLoad   ; and for TED
  ld c,0         ; BDOS 0: warm boot,
  jp 5           ; as the runtime does

; Print the $-ended message at DE. Main
; registers change.

prMsg:
  ld c,9         ; print a string
  jp 5

; Divide HL by E, unsigned: HL = the
; quotient, A = the remainder. E must
; be below 128. B changes.

div16:
  ld b,16        ; quotient bits
  xor a          ; the remainder

divBit:
  add hl,hl      ; the next bit
  rla            ; into the rest
  cp e           ; room to subtract?
  jr c,divNo
  sub e          ; take it away
  inc l          ; a quotient bit

divNo:
  djnz divBit    ; all 16 bits
  ret

%include "BZEXEC.ASM"
%include "BZEXPR.ASM"
%include "BZINT.ASM"
%include "BZDATA.ASM"
%include "BZTED.ASM"
%include "BZRST.ASM"

BasType:  DB    "BAS"
MsgUse:   DB    "Usage: BAZ [d:]name"
          DB    13,10,"$"
MsgNof:   DB    "File not found"
          DB    13,10,"$"
MsgBad:   DB    "Invalid source byte"
          DB    13,10,"$"
MsgLong:  DB    "Line too long"
          DB    13,10,"$"
MsgBaz:   DB    "BAZ.COM not found"
          DB    13,10,"$"
NLines:   DW    0
PEnd:     DW    0
Win:      DW    0
Wlim:     DW    0
WPtr:     DW    0
WEnd:     DW    0
EofF:     DB    0
DecBuf:   DS    6
Prog:     DW    0
TailUsed: DB    0
FirstD:   DW    $FFFF
LdFree:   DB    0
NNames:   DB    0
TrOff:    DB    0
TailLn:   DW    0
TrdSt:    DW    0
BazCom:   DB    0,"BAZ     COM"

; The stack, 768 bytes, low in memory
; as a compiled program's is: Tecos maps
; its block cache at 8000h to BFFFh
; during its own disk work, and whatever
; runs then pushes on SP.

BzStack:  DS    768
BzStkTop:

; The tokenizer and its tables, which
; only loading uses, just before the
; tail: a program that needs no tail
; has its tokens moved down over both,
; and one that does keeps its variable
; cells here when they fit.

LoadBase:
%include "BZTOKEN.ASM"
%include "BZKTAB.ASM"
%include "LEX.ASM"
%include "UPPER.ASM"
%include "KEYWORDS.INC"
LoadEnd:

; The tail: the statements and functions
; few programs use, and the maths module
; last. The tokens load over it, and a
; program that uses any of it has it
; read back from BAZ.COM.

TailBase:
%include "BZMISC.ASM"
%include "BZFN.ASM"
%include "BZCALL.ASM"
MfBase:
%include "BAZMF.INC"
ProgBase:
