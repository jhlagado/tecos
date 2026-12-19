; Read a .BAS file through a 768-byte
; window and tokenise each line in one
; pass before running the program.

; The tokens start at ProgBase. After
; loading, the buffer and scratch cells
; replace the loader's first bytes. The
; stack grows down through the rest.

  ORG $0100
  jp bzMain      ; past the runtime

; The compiled runtime, bound for BAZ,
; from 0103h: see BAZRT.INC.

%include "BAZRT.INC"

%include "BZEXEC.ASM"
%include "BZEXPR.ASM"
%include "BZINT.ASM"
%include "FRAMES.ASM"
%include "BZDATA.ASM"
%include "ERRORS.ASM"
%include "BZRST.ASM"

PEnd      EQU   RT_CTX+2
FirstD    EQU   RT_CTX+4

; Scratch is written before use. INPUT
; targets may evaluate maths functions,
; so their storage stays separate.

InPrm     EQU   $+0
InList    EQU   $+2
Incur     EQU   $+4
INPROMP   EQU   $+6
INRET     EQU   $+8
INEXIT    EQU   $+10
INSP      EQU   $+12
INPTR     EQU   $+14
INTEXT    EQU   $+16
INDEST    EQU   $+18
INPLEN    EQU   $+20
INLEFT    EQU   $+21
INLEN     EQU   $+22
INKIND    EQU   $+23
INTAKEN   EQU   $+24
INKEY     EQU   $+25
INRPEND   EQU   $+26
INBUF     EQU   $+27
MQ        EQU   $+109
MROOT     EQU   $+115
MREM      EQU   $+118
MT        EQU   $+122
MSQEX     EQU   $+126
MN        EQU   $+128
MFDST     EQU   $+130
MFPX      EQU   $+132
MSIGN     EQU   $+133
MFLAG1    EQU   $+134
MFLAG2    EQU   $+135
MQSUM     EQU   $+136
BzStack   EQU   $+137

; Set the stack and the tables, then
; open the file the command line names:
; NAME.BAS when no type is given.

bzMain:
  ld sp,LoadTop
  ld hl,(6)      ; the ceiling
  ld l,0         ; down to a page
  dec hl         ; last byte below page
  ld (Wlim),hl
  dec h          ; 768-byte window
  dec h
  dec h
  ld (Win),hl
  ld (MemTop),hl
  xor a          ; no names yet
  ld (NSlots),a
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
  ld hl,ProgBase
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
  ld sp,BzStkTop
  jp runProg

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
  ld a,26
  jr rfEnd
rfFull:
  xor a
rfEnd:
  ld hl,(WEnd)
  ld (hl),a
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

; Reserve two bytes for each source
; byte, two extra per digit, four per
; point and 18 per D for a possible
; DEF body. Allow eight more bytes for
; the line header and terminators.
; Return the upper bound in HL and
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
  cp 'd'         ; D, for DEF?
  jr nz,lrLoop

lrBody:
  ld a,c
  add a,18
  ld c,a
  jr nc,lrLoop
  inc b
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

longLine:
  ld de,MsgLong

; Print the loader diagnostic at DE
; and return to the command prompt.

fail:
  ld c,9
  call 5
  ld c,0         ; BDOS 0: warm boot,
  jp 5           ; as the runtime does

BasType:  DB    "BAS"
MsgUse:   DB    "Usage: BAZ [d:]name"
          DB    13,10,"$"
MsgNof:   DB    "File not found"
          DB    13,10,"$"
MsgBad:   DB    "Invalid source byte"
          DB    13,10,"$"
MsgLong:  DB    "Line too long"
          DB    13,10,"$"

Win       EQU   LoadTop+2
Wlim      EQU   LoadTop+4
WPtr      EQU   LoadTop+6
WEnd      EQU   LoadTop+8
EofF      EQU   LoadTop+10

; Only a fresh load enters the scanner.
; After loading, SP grows down through
; its code and tables.

LoadBase:
%include "BZTOKEN.ASM"
%include "BZKTAB.ASM"
%include "LEX.ASM"
%include "UPPER.ASM"
%include "KEYWORDS.INC"
LoadEnd:
BzStkTop:

; The stack ends below these routines.

TailBase:
%include "BZMISC.ASM"
%include "BZFN.ASM"
%include "BZCALL.ASM"
MfBase:

; Function A updates the f32 at HL.
; In order, SQR, reserved, LOG, EXP,
; COS, SIN, TAN and ATN. RND has its
; own entry.

MF_FN:
  ld (MFDST),hl  ; result slot
  push af        ; the function
  ld de,MVBASE   ; the argument is VX
  ld bc,4
  ldir
  pop af
  ld hl,MFTAB    ; the routines
  add a,a        ; two bytes each
  ld e,a
  ld d,0         ; table offset
  add hl,de      ; its entry
  ld e,(hl)
  inc hl
  ld d,(hl)      ; its address
  ex de,hl       ; HL = the routine
  call MFJP      ; run it

; Copy VR to the slot at MFDST, where
; MF_FN and MF_POW finish.

MFOUT:
  ld hl,MVBASE+4*VR
  ld de,(MFDST)  ; the slot
  ld bc,4        ; one f32 value
  ldir
  ret

MFJP:
  jp (hl)        ; enter the routine

; x^y with HL at the f32 x, which the
; result replaces, and DE at y.

MF_POW:
  ld (MFDST),hl  ; result slot
  push de
  ld de,MVBASE   ; x is VX
  ld bc,4
  ldir
  pop hl
  ld de,MVBASE+4*VY
  ld bc,4        ; y is VY
  ldir
  call FPOW      ; VR = x^y
  jr MFOUT

; Run the script at HL. Each step is
; destination = destination op source,
; through F32BIN, or a copy, or a floor
; of the destination in place, whose
; source byte is unused.

MFRUN:
  ld a,(hl)      ; the operation
  cp $FF         ; the end?
  ret z
  inc hl
  ld c,(hl)      ; destination cell
  inc hl
  ld b,(hl)      ; source cell
  inc hl
  push hl        ; the next step
  push af        ; keep the op
  ld a,b
  call MVADDR    ; HL = the source
  push hl
  ld a,c
  call MVADDR    ; HL = destination
  pop de         ; DE = the source
  pop af         ; the op again
  cp OMOV        ; a copy?
  jr z,MFRMOV
  cp OFLR        ; a floor?
  jr z,MFRFLR
  call F32BIN    ; HL = HL op DE
  jr MFRNXT

MFRMOV:
  ex de,hl       ; from source
  ld bc,4        ; to destination
  ldir
  jr MFRNXT

MFRFLR:
  call F32FLO    ; in place

MFRNXT:
  pop hl         ; the next step
  jr MFRUN

; HL = the address of cell A. DE
; changes.

MVADDR:
  ld l,a         ; cell number
  ld h,0
  add hl,hl
  add hl,hl      ; four bytes a cell
  ld de,MVBASE   ; first cell
  add hl,de      ; its address
  ret

; Classify cell A: return A = 0 for
; zero, 1 positive, FFh negative, with
; the flags of an OR. A zero exponent
; is zero, as the profile flushes
; subnormals. HL, BC and DE change.

MFTST:
  call MVADDR
  inc hl
  inc hl         ; byte 2
  ld a,(hl)
  and $80        ; exponent bit 0
  ld b,a
  inc hl         ; byte 3
  ld a,(hl)      ; sign and exponent
  ld c,a
  and $7F        ; exponent bits 7-1
  or b           ; zero exponent?
  ret z          ; A = 0
  ld a,c
  rlca           ; sign to carry
  sbc a,a        ; FFh if negative
  or 1           ; else 1
  ret

; VR = the polynomial at HL in cell A,
; by Horner's rule. The table is a
; count, then the f32 coefficients,
; highest power first. The count must
; be at least 2.

MFPOLY:
  ld (MFPX),a    ; x cell
  ld b,(hl)      ; coefficient count
  inc hl         ; coefficients
  ld de,MVBASE+4*VR
  push bc
  ld bc,4        ; VR = the first
  ldir
  pop bc         ; count back
  dec b          ; the rest

MFPLOOP:
  push bc        ; loop count
  push hl        ; the next one
  ld a,(MFPX)
  call MVADDR    ; HL = x
  ex de,hl       ; DE = x
  ld hl,MVBASE+4*VR
  ld a,OMUL      ; multiply
  call F32BIN    ; VR = VR * x
  pop de         ; the coefficient
  push de
  ld hl,MVBASE+4*VR
  ld a,OADD      ; add
  call F32BIN    ; VR = VR + c
  pop hl
  ld de,4        ; one coefficient
  add hl,de      ; the next
  pop bc
  djnz MFPLOOP   ; next term
  ret

; SQR, correctly rounded: the exact
; integer square root of the mantissa
; shifted 24 bits up, a 24-bit root,
; rounded on its remainder. An odd
; exponent's mantissa is halved first,
; so the exponent halves exactly. A
; negative argument is ILLEGAL
; QUANTITY and zero gives zero.

FSQR:
  ld a,VX        ; the argument
  call MFTST
  or a           ; zero?
  jp z,MFZERO    ; zero stays zero
  inc a          ; negative?
  jp z,MFIQ
  ld hl,MQ       ; mantissa << 24
  xor a

; MQ, MROOT and MREM lie together.

  ld b,13

MSQZ:
  ld (hl),a      ; all clear
  inc hl
  djnz MSQZ
  ld hl,MVBASE   ; VX
  ld a,(hl)      ; byte 0
  ld (MQ+3),a    ; mantissa low
  inc hl
  ld a,(hl)      ; byte 1
  ld (MQ+4),a
  inc hl
  ld a,(hl)      ; byte 2
  ld c,a         ; exponent bit 0
  or $80         ; the hidden bit
  ld (MQ+5),a
  inc hl         ; byte 3
  ld a,(hl)      ; exponent high bits
  rl c           ; bit 0 to carry
  rla            ; A = exponent e
  ld l,a
  ld h,0         ; e as a word

; The result's biased exponent is
; (e+127)/2, rounded down.

  ld de,127
  add hl,de      ; e + 127
  srl h
  rr l           ; halved
  ld (MSQEX),hl
  rra            ; e odd?
  jr nc,MSQEVN
  ld hl,MQ+5     ; then halve MQ
  ld b,6         ; six bytes
  or a           ; a 0 comes in

MSQSR:
  rr (hl)        ; shift right
  dec hl
  djnz MSQSR     ; whole buffer

; One root bit a pass, from two bits of
; MQ: the digit-by-digit square root.

MSQEVN:
  ld b,24        ; result bits

MSQBIT:
  push bc        ; bit count
  call MSQIN     ; two bits of MQ
  call MSQIN     ; into MREM
  ld hl,MROOT    ; MT = MROOT*4+1
  ld de,MT
  ld bc,3
  ldir           ; root low bytes
  xor a          ; high byte 0
  ld (de),a      ; MT high byte
  call MTSHL
  call MTSHL     ; times four
  ld hl,MT
  set 0,(hl)     ; plus one
  ld hl,MREM     ; minuend
  ld de,MT
  or a           ; no extra borrow
  call MSUB4     ; MREM - MT
  jr nc,MSQONE   ; it fitted
  ld hl,MREM     ; put it back
  ld de,MT
  call MADD4     ; restore it
  or a           ; a 0 bit
  jr MSQSET

MSQONE:
  scf            ; a 1 bit

MSQSET:
  ld hl,MROOT
  ld b,3         ; three bytes

MSQRL:
  rl (hl)        ; root = root*2+bit
  inc hl
  djnz MSQRL
  pop bc         ; bit count
  djnz MSQBIT    ; next bit

; Round up when the remainder exceeds
; the root: then the exact root is past
; the halfway point.

  ld hl,MROOT
  ld de,MT
  ld bc,3
  ldir           ; root copy
  xor a
  ld (de),a      ; MT = root
  ld hl,MREM     ; remainder
  ld de,MT
  scf            ; MREM - MT - 1
  call MSUB4
  jr c,MSQPACK   ; not above it
  ld hl,MROOT    ; round up
  ld b,3

MSQINC:
  inc (hl)       ; root + 1
  jr nz,MSQPACK
  inc hl         ; carry on
  djnz MSQINC
  ld a,$80       ; 2^24: renormalise
  ld (MROOT+2),a
  ld hl,(MSQEX)  ; one more
  inc hl
  ld (MSQEX),hl

MSQPACK:
  ld hl,MROOT
  ld de,MVBASE+4*VR
  ld a,(hl)      ; root byte 0
  ld (de),a      ; low byte
  inc hl
  inc de
  ld a,(hl)      ; root byte 1
  ld (de),a
  inc hl
  inc de         ; result byte 2
  ld a,(MSQEX)   ; exponent
  ld c,a
  ld a,(hl)      ; root byte 2
  and $7F        ; drop the hidden bit
  rr c           ; exponent bit 0
  jr nc,MSQP2
  or $80         ; goes to bit 7

MSQP2:
  ld (de),a
  inc de         ; result byte 3
  ld a,c         ; exponent bits 7-1
  ld (de),a      ; and sign 0
  ret

; Shift MQ left one bit, its top bit
; into the bottom of MREM.

MSQIN:
  ld hl,MQ
  ld b,6         ; six bytes
  or a           ; a 0 comes in

MSQL1:
  rl (hl)
  inc hl         ; next byte
  djnz MSQL1
  ld hl,MREM
  ld b,4         ; the top bit enters

MSQL2:
  rl (hl)
  inc hl
  djnz MSQL2     ; next byte
  ret

; MT = MT * 2.

MTSHL:
  ld hl,MT
  ld b,4         ; four bytes
  or a           ; a 0 comes in

MTSL1:
  rl (hl)
  inc hl         ; next byte
  djnz MTSL1
  ret

; (HL) = (HL) - (DE) - carry, 4 bytes.
; Carry out is the borrow. A, BC, DE
; and HL change.

MSUB4:
  ld b,4         ; four bytes

MSUB1:
  ld a,(de)
  ld c,a         ; subtrahend
  ld a,(hl)      ; minuend
  sbc a,c        ; one byte
  ld (hl),a
  inc hl         ; next byte
  inc de
  djnz MSUB1
  ret            ; carry = borrow

; (HL) = (HL) + (DE), 4 bytes. A, BC,
; DE and HL change.

MADD4:
  ld b,4         ; four bytes
  or a           ; no carry in

MADD1:
  ld a,(de)
  ld c,a         ; addend
  ld a,(hl)      ; augend
  adc a,c        ; one byte
  ld (hl),a
  inc hl         ; next byte
  inc de
  djnz MADD1
  ret

; EXP: n = INT(x*log2(e)+1/2) and r = x
; - n*ln2, with ln2 in two parts and
; the first product exact. e^r is a
; degree-7 series, then n is added to
; its exponent. Above ln of the largest
; f32, or a result exponent of 255, is
; OVERFLOW. Far below, or a result
; exponent of 0, is 0.

mfExp:
  ld hl,MEXPCK   ; overflow test
  call MFRUN     ; VB = x - MAXEXP
  ld a,VB
  call MFTST
  dec a          ; above it?
  jp z,MFOVF
  ld hl,MEXPLO
  call MFRUN     ; VB = x - MINEXP
  ld a,VB
  call MFTST
  inc a          ; below it?
  jp z,MFZERO
  ld hl,MEXPRD   ; reduce x
  call MFRUN     ; VA = n, VC = r
  ld hl,MVBASE+4*VA
  ld de,MN       ; n as a word
  call F32I16    ; MN = n
  ld a,VC
  ld hl,MFEXPT   ; e^r series
  call MFPOLY    ; VR = e^r

; Scale VR by 2^n through its exponent.
; e^r is positive, so the sign stays 0.

  ld hl,MVBASE+4*VR+2
  ld a,(hl)      ; byte 2
  rla            ; exponent bit 0
  inc hl
  ld a,(hl)      ; byte 3
  rla            ; A = exponent
  ld e,a
  ld d,0         ; exponent word
  ld hl,(MN)
  add hl,de      ; plus n

; A biased exponent must be 1 to 254.

  ld a,h         ; high byte
  or a
  jp m,MFZERO    ; below 0: underflow
  jp nz,MFOVF    ; 256 or more
  ld a,l         ; low byte
  or a
  jp z,MFZERO    ; underflow
  inc a          ; 255?
  jp z,MFOVF
  dec a          ; the exponent again
  ld hl,MVBASE+4*VR+2
  srl a          ; exponent bit 0
  ld (MVBASE+4*VR+3),a
  res 7,(hl)     ; goes to byte 2
  ret nc
  set 7,(hl)
  ret

MEXPCK:   DB    OMOV,VB,VX
          DB    OSUB,VB,KMAXEXP
          DB    $FF
MEXPLO:   DB    OMOV,VB,VX
          DB    OSUB,VB,KMINEXP
          DB    $FF
MEXPRD:   DB    OMOV,VA,VX
          DB    OMUL,VA,KLOG2E
          DB    OADD,VA,KHALF
          DB    OFLR,VA,0
          DB    OMOV,VB,VA
          DB    OMUL,VB,KLN2HI
          DB    OMOV,VC,VX
          DB    OSUB,VC,VB
          DB    OMOV,VB,VA
          DB    OMUL,VB,KLN2LO
          DB    OSUB,VC,VB
          DB    $FF

; LOG: x = 2^e * m with m within
; [sqrt(2)/2, sqrt(2)]. With s =
; (m-1)/(m+1), log(m) = 2s(1 + s^2/3 +
; ...), and e*ln2 is added in two
; parts, the small one first. x of 0 or
; less is ILLEGAL QUANTITY. VX becomes
; m.

FLOG:
  ld a,VX        ; the argument
  call MFTST
  dec a          ; positive?
  jp nz,MFIQ     ; zero or negative
  ld hl,MVBASE+2
  ld a,(hl)      ; byte 2
  rla            ; exponent bit 0
  inc hl
  ld a,(hl)      ; byte 3
  rla            ; A = exponent
  ld l,a
  ld h,0
  ld de,-127     ; unbias
  add hl,de      ; e
  ld (MN),hl

; m: x with the biased exponent 127,
; so 1 to 2.

  ld a,$3F       ; exponent bits 7-1
  ld (MVBASE+3),a
  ld hl,MVBASE+2
  set 7,(hl)     ; exponent bit 0
  ld hl,MLOGCK   ; sqrt2 test
  call MFRUN     ; VB = m - sqrt2
  ld a,VB
  call MFTST
  dec a          ; above it?
  jr nz,MLOGM
  ld hl,MVBASE+2
  res 7,(hl)     ; m / 2
  ld hl,(MN)
  inc hl         ; e + 1
  ld (MN),hl

MLOGM:
  ld hl,MLOGS    ; s and s^2
  call MFRUN     ; VS = s, VZ = s^2
  ld a,VZ
  ld hl,MFLOGT   ; the series
  call MFPOLY
  ld hl,MN       ; e as integer
  ld de,MVBASE+4*VB
  call I16F32    ; VB = e
  ld hl,MLOGE    ; add e*ln2
  jp MFRUN       ; VR = s*P + e*ln2

MLOGCK:   DB    OMOV,VB,VX
          DB    OSUB,VB,KSQRT2
          DB    $FF
MLOGS:    DB    OMOV,VA,VX
          DB    OSUB,VA,KONE
          DB    OMOV,VB,VA
          DB    OADD,VB,KTWO
          DB    OMOV,VS,VA
          DB    ODIV,VS,VB
          DB    OMOV,VZ,VS
          DB    OMUL,VZ,VS
          DB    $FF
MLOGE:    DB    OMUL,VR,VS
          DB    OMOV,VC,VB
          DB    OMUL,VC,KLN2LO
          DB    OADD,VR,VC
          DB    OMOV,VC,VB
          DB    OMUL,VC,KLN2HI
          DB    OADD,VR,VC
          DB    $FF

; ATN on |x|, with the sign put back at
; the end. Above 1 it is pi/2 -
; atn(1/x). Above tan(pi/12) it is pi/6
; + atn((x*sqrt3-1)/(x+sqrt3)). What is
; left is at most tan(pi/12), for the
; odd series to degree 13.

FATN:
  ld hl,MVBASE+3
  ld a,(hl)      ; byte 3
  and $80        ; the sign
  ld (MSIGN),a
  res 7,(hl)     ; |x|
  xor a          ; no flags yet
  ld (MFLAG1),a
  ld (MFLAG2),a
  ld hl,MATNC1   ; above 1?
  call MFRUN     ; VB = x - 1
  ld a,VB
  call MFTST
  dec a          ; above 1?
  jr nz,MATN2
  ld a,1         ; pi/2 - VR later
  ld (MFLAG1),a
  ld hl,MATNIN   ; reciprocal
  call MFRUN     ; x = 1/x

MATN2:
  ld hl,MATNC2   ; above tan15?
  call MFRUN     ; VB = x - tan15
  ld a,VB
  call MFTST
  dec a          ; above it?
  jr nz,MATN3
  ld a,1         ; pi/6 + VR later
  ld (MFLAG2),a
  ld hl,MATNRD   ; reduction
  call MFRUN     ; reduce by pi/6

MATN3:
  ld hl,MATNZ    ; x^2
  call MFRUN     ; VZ = x^2
  ld a,VZ
  ld hl,MFATNT   ; the series
  call MFPOLY
  ld hl,MATNX    ; times x
  call MFRUN     ; VR = VR * x

; Undo the reductions, innermost first.

  ld a,(MFLAG2)  ; pi/6 needed?
  or a
  ld hl,MATNP6
  call nz,MFRUN  ; + pi/6
  ld a,(MFLAG1)  ; pi/2 needed?
  or a
  ld hl,MATNP2
  call nz,MFRUN  ; pi/2 - VR
  jp MFSIGNR     ; the sign back

MATNC1:   DB    OMOV,VB,VX
          DB    OSUB,VB,KONE
          DB    $FF
MATNIN:   DB    OMOV,VB,KONE
          DB    ODIV,VB,VX
          DB    OMOV,VX,VB
          DB    $FF
MATNC2:   DB    OMOV,VB,VX
          DB    OSUB,VB,KTAN15
          DB    $FF
MATNRD:   DB    OMOV,VA,VX
          DB    OMUL,VA,KSQRT3
          DB    OSUB,VA,KONE
          DB    OMOV,VB,VX
          DB    OADD,VB,KSQRT3
          DB    ODIV,VA,VB
          DB    OMOV,VX,VA
          DB    $FF
MATNZ:    DB    OMOV,VZ,VX
          DB    OMUL,VZ,VX
          DB    $FF
MATNX:    DB    OMUL,VR,VX
          DB    $FF
MATNP6:   DB    OADD,VR,KPI6
          DB    $FF
MATNP2:   DB    OMOV,VB,KPI2
          DB    OSUB,VB,VR
          DB    OMOV,VR,VB
          DB    $FF

; Flip VR's sign when MSIGN is 80h, and
; leave it when MSIGN is 0. A zero VR
; stays positive.

MFSIGNR:
  ld a,VR        ; the result
  call MFTST
  or a           ; zero?
  ret z          ; stays positive
  ld a,(MSIGN)
  ld hl,MVBASE+4*VR+3
  xor (hl)       ; flip the sign bit
  ld (hl),a
  ret

; SIN, COS and TAN: k = INT(x*2/pi+1/2)
; and r = x - k*pi/2, with pi/2 in three
; parts. The first two products are
; exact for |k| below 4096, about 6,400
; in x, the range the 4 ULP accuracy
; rests on. Beyond it r can stay large,
; so it is reduced again, up to eight
; passes in all, to keep the series in
; range. k mod 4 picks the series and
; its sign: cos x is sin(x+pi/2).

FSIN:
  call MTRED     ; VC = r, A = q
  jr MTSIN

FCOS:
  call MTRED     ; VC = r, A = q
  inc a          ; a quarter turn on

; Quadrant q: sin r, cos r, -sin r and
; -cos r. Bit 0 picks the series and
; bit 1 the sign. A fifth quadrant from
; COS's step is the first again.

MTSIN:
  push af        ; the quadrant
  rra            ; odd: the cosine
  call c,MTCOS
  pop af
  push af
  rra            ; even: the sine
  call nc,MTSINR
  pop af         ; the quadrant
  and 2          ; the second half?
  ret z
  ld a,$80       ; negate it
  ld (MSIGN),a
  jp MFSIGNR

; TAN is sin r / cos r in an even
; quadrant and -cos r / sin r in an odd
; one.

FTAN:
  call MTRED     ; VC = r, A = q
  push af        ; the quadrant
  call MTSINR    ; VR = sin r
  ld hl,MTSAVE   ; keep sin r
  call MFRUN     ; VY = sin r
  call MTCOS     ; VR = cos r
  pop af         ; the quadrant
  rra            ; even?
  ld hl,MTTANE   ; sin r / cos r
  jp nc,MFRUN
  ld hl,MTTANO   ; cos r / sin r
  call MFRUN
  ld a,$80       ; negate it
  ld (MSIGN),a
  jp MFSIGNR

; Reduce VX: VC = r and A = k mod 4,
; the quadrants of every pass added.
; VX is the last pass's input. MFLAG1
; counts the passes.

MTRED:
  xor a          ; quadrants so far
  ld (MQSUM),a
  ld a,8         ; at most 8 passes
  ld (MFLAG1),a

MTRLOOP:
  ld hl,MTREDS   ; VC = r, VS = k mod 4
  call MFRUN
  ld hl,MVBASE+4*VS
  ld de,MN       ; quadrant word
  call F32I16    ; MN = k mod 4
  ld a,(MN)
  ld hl,MQSUM
  add a,(hl)     ; quadrants add up
  ld (hl),a

; Past the exact range the residual can
; still be large: reduce it again, so
; the series always sees a small r and
; results stay bounded.

  ld hl,MTRCK1   ; VB = r
  call MFRUN
  ld hl,MVBASE+4*VB+3
  res 7,(hl)     ; |r|
  ld hl,MTRCK2   ; |r| - 0.786
  call MFRUN
  ld a,VB        ; above pi/4?
  call MFTST
  dec a
  jr nz,MTRDONE
  ld hl,MFLAG1
  dec (hl)       ; passes left?
  jr z,MTRDONE
  ld hl,MTRAGN   ; x = r
  call MFRUN
  jr MTRLOOP

MTRDONE:
  ld a,(MQSUM)
  and 3          ; 0 to 3
  ret

; VR = sin r = r * P(r^2) with r in VC.
; MTCOS gives VR = cos r = Q(r^2).

MTSINR:
  ld hl,MTZ      ; r^2
  call MFRUN     ; VZ = r^2
  ld a,VZ
  ld hl,MFSINT   ; sine series
  call MFPOLY
  ld hl,MTR      ; times r
  jp MFRUN       ; VR = VR * r

MTCOS:
  ld hl,MTZ      ; r^2
  call MFRUN     ; VZ = r^2
  ld a,VZ
  ld hl,MFCOST   ; cosine series
  jp MFPOLY

; VS = k - INT(k/4)*4, 0 to 3 even for
; a negative k.

MTREDS:   DB    OMOV,VA,VX
          DB    OMUL,VA,KTWOOPI
          DB    OADD,VA,KHALF
          DB    OFLR,VA,0
          DB    OMOV,VC,VX
          DB    OMOV,VB,VA
          DB    OMUL,VB,KP1
          DB    OSUB,VC,VB
          DB    OMOV,VB,VA
          DB    OMUL,VB,KP2
          DB    OSUB,VC,VB
          DB    OMOV,VB,VA
          DB    OMUL,VB,KP3
          DB    OSUB,VC,VB
          DB    OMOV,VB,VA
          DB    OMUL,VB,KQUART
          DB    OFLR,VB,0
          DB    OMUL,VB,KFOUR
          DB    OMOV,VS,VA
          DB    OSUB,VS,VB
          DB    $FF
MTRCK1:   DB    OMOV,VB,VC
          DB    $FF
MTRCK2:   DB    OSUB,VB,KPI4M
          DB    $FF
MTRAGN:   DB    OMOV,VX,VC
          DB    $FF
MTZ:      DB    OMOV,VZ,VC
          DB    OMUL,VZ,VC
          DB    $FF
MTR:      DB    OMUL,VR,VC
          DB    $FF
MTSAVE:   DB    OMOV,VY,VR
          DB    $FF
MTTANE:   DB    OMOV,VB,VY
          DB    ODIV,VB,VR
          DB    OMOV,VR,VB
          DB    $FF
MTTANO:   DB    ODIV,VR,VY
          DB    $FF

; x^y. A whole y up to 64 in size
; multiplies by repeated squaring, on
; 1/x for a negative y, so 0^0 is 1
; and 0^-1 is DIVISION BY ZERO from the
; divide. Otherwise it is
; EXP(y*LOG(|x|)), negated for a
; negative x and an odd whole y. A
; negative x with a fractional y is
; ILLEGAL QUANTITY. On that path 0^y is
; 0, or DIVISION BY ZERO for y below 0.

FPOW:
  xor a          ; positive so far
  ld (MSIGN),a
  ld hl,MPWINT   ; whole y?
  call MFRUN     ; VB = INT(y) - y
  ld a,VB
  call MFTST
  or a           ; whole?
  jp nz,MPWFR

; Powers of two stay exact under
; squaring. Avoid LOG and EXP even
; for large integral powers. A zero
; base follows the same path, with
; DIVISION BY ZERO for negative y.

  ld hl,(MVBASE)
  ld a,(MVBASE+2)
  and $7F        ; omit exponent bit
  or h
  or l
  jr z,MPWWHOLE
  ld hl,MPWBIG   ; VB = y
  call MFRUN
  ld hl,MVBASE+4*VB+3
  res 7,(hl)     ; |y|
  ld hl,MPWBG2   ; |y| - 64
  call MFRUN
  ld a,VB        ; above 64?
  call MFTST
  dec a
  jp z,MPWLRG

MPWWHOLE:
  ld a,VY        ; the exponent
  call MFTST
  inc a          ; negative?
  jr nz,MPWPOS
  ld hl,MPWREC   ; reciprocal
  call MFRUN     ; x = 1/x
  ld hl,MVBASE+4*VY+3
  res 7,(hl)     ; |y|

MPWPOS:
  ld hl,MPWONE
  call MFRUN     ; VR = 1

; Square and multiply on y as f32: each
; pass halves it, exactly, and tests the
; bit it drops, so any whole y works.
; The last bit skips the squaring, which
; could overflow for nothing.

MPWLOOP:
  ld a,VY        ; bits left
  call MFTST
  or a           ; none?
  ret z
  ld hl,MPWBIT   ; VB = the low bit
  call MFRUN     ; and y halved
  ld a,VB        ; 0 or -1
  call MFTST
  or a           ; odd?
  ld hl,MPWMUL   ; times x
  call nz,MFRUN  ; VR = VR * x
  ld a,VY        ; bits left
  call MFTST
  or a
  ret z          ; done
  ld hl,MPWSQ    ; square x
  call MFRUN     ; x = x * x
  jr MPWLOOP

; A whole y above 64: EXP(y*LOG(|x|)),
; as repeated squaring would lose
; accuracy. A negative x with
; an odd y gives a negative result.

MPWLRG:
  ld a,VX        ; the base
  call MFTST
  inc a          ; x negative?
  jr nz,MPWLOG
  ld hl,MPWODD   ; parity of y
  call MFRUN     ; VB = INT(y/2)*2 - y
  ld a,VB        ; 0 when even
  call MFTST
  or a           ; even?
  jr z,MPWABS
  ld a,$80       ; odd: negate it
  ld (MSIGN),a

MPWABS:
  ld hl,MVBASE+3
  res 7,(hl)     ; |x|
  jr MPWLOG      ; on to LOG

MPWFR:
  ld a,VX        ; the base
  call MFTST
  inc a          ; x negative?
  jp z,MFIQ

MPWLOG:
  ld a,VX        ; the base
  call MFTST
  or a           ; x zero?
  jr nz,MPWGO
  ld a,VY        ; the exponent
  call MFTST
  inc a          ; y negative?
  jp z,MFDIV0    ; 0^negative
  jp MFZERO      ; 0^y is 0

MPWGO:
  ld a,(MSIGN)   ; the sign
  push af
  call FLOG      ; VR = log x
  ld hl,MPWEXP   ; y * log x
  call MFRUN     ; VX = y * log x
  call mfExp     ; e^that
  pop af
  ld (MSIGN),a
  jp MFSIGNR     ; apply it

MPWINT:   DB    OMOV,VB,VY
          DB    OFLR,VB,0
          DB    OSUB,VB,VY
          DB    $FF
MPWBIG:   DB    OMOV,VB,VY
          DB    $FF
MPWBG2:   DB    OSUB,VB,K64
          DB    $FF
MPWODD:   DB    OMOV,VB,VY
          DB    OMUL,VB,KHALF
          DB    OFLR,VB,0
          DB    OMUL,VB,KTWO
          DB    OSUB,VB,VY
          DB    $FF

; VA = INT(y/2), VB = VA*2 - y, which is
; -1 when y is odd, then y = VA.

MPWBIT:   DB    OMOV,VA,VY
          DB    OMUL,VA,KHALF
          DB    OFLR,VA,0
          DB    OMOV,VB,VA
          DB    OMUL,VB,KTWO
          DB    OSUB,VB,VY
          DB    OMOV,VY,VA
          DB    $FF
MPWREC:   DB    OMOV,VB,KONE
          DB    ODIV,VB,VX
          DB    OMOV,VX,VB
          DB    $FF
MPWONE:   DB    OMOV,VR,KONE
          DB    $FF
MPWMUL:   DB    OMUL,VR,VX
          DB    $FF
MPWSQ:    DB    OMUL,VX,VX
          DB    $FF
MPWEXP:   DB    OMUL,VR,VY
          DB    OMOV,VX,VR
          DB    $FF

; VR = 0, the profile's one zero, with
; a clear sign.

MFZERO:
  ld hl,MVBASE+4*VR
  xor a
  ld (hl),a      ; byte 0
  inc hl
  ld (hl),a      ; byte 1
  inc hl
  ld (hl),a      ; byte 2
  inc hl
  ld (hl),a      ; byte 3
  ret

MFIQ      EQU   QHOOK
MFOVF     EQU   OHOOK
MFDIV0    EQU   DHOOK
MFTAB:    DW    FSQR,MFIQ,FLOG,mfExp
          DW    FCOS,FSIN,FTAN,FATN
MFEXPT:   DB    8
          DB    $01,$0D,$50,$39
          DB    $61,$0B,$B6,$3A
          DB    $89,$88,$08,$3C
          DB    $AB,$AA,$2A,$3D
          DB    $AB,$AA,$2A,$3E
          DB    $00,$00,$00,$3F
          DB    $00,$00,$80,$3F
          DB    $00,$00,$80,$3F

; LOG, in s^2: 2/11 down to 2/3, then
; 2.

MFLOGT:   DB    6
          DB    $8C,$2E,$3A,$3E
          DB    $39,$8E,$63,$3E
          DB    $25,$49,$92,$3E
          DB    $CD,$CC,$CC,$3E
          DB    $AB,$AA,$2A,$3F
          DB    $00,$00,$00,$40

; ATN, in x^2: 1/13, -1/11 and so on
; down to 1.

MFATNT:   DB    7
          DB    $D9,$89,$9D,$3D
          DB    $8C,$2E,$BA,$BD
          DB    $39,$8E,$E3,$3D
          DB    $25,$49,$12,$BE
          DB    $CD,$CC,$4C,$3E
          DB    $AB,$AA,$AA,$BE
          DB    $00,$00,$80,$3F

; SIN, in r^2, from 1/9! down to 1,
; and COS from -1/10! down to 1.

MFSINT:   DB    5
          DB    $1D,$EF,$38,$36
          DB    $01,$0D,$50,$B9
          DB    $89,$88,$08,$3C
          DB    $AB,$AA,$2A,$BE
          DB    $00,$00,$80,$3F
MFCOST:   DB    6
          DB    $7E,$F2,$93,$B4
          DB    $01,$0D,$D0,$37
          DB    $61,$0B,$B6,$BA
          DB    $AB,$AA,$2A,$3D
          DB    $00,$00,$00,$BF
          DB    $00,$00,$80,$3F

; The cells: eight work values, then
; the constants in cell-number order,
; KONE to K64. KLN2HI, KP1 and KP2
; have short mantissas, so a product
; with a small whole number is exact.

MVBASE:   DS    32
          DB    $00,$00,$80,$3F
          DB    $00,$00,$00,$3F
          DB    $00,$00,$00,$40
          DB    $3B,$AA,$B8,$3F
          DB    $00,$80,$31,$3F
          DB    $83,$80,$5E,$B9
          DB    $F3,$04,$B5,$3F
          DB    $A3,$30,$89,$3E
          DB    $D7,$B3,$DD,$3F
          DB    $92,$0A,$06,$3F
          DB    $DB,$0F,$C9,$3F
          DB    $83,$F9,$22,$3F
          DB    $00,$00,$80,$3E
          DB    $00,$00,$80,$40
          DB    $17,$72,$B1,$42
          DB    $AA,$F1,$CF,$C2
          DB    $00,$00,$C9,$3F
          DB    $00,$B0,$FD,$39
          DB    $2E,$BD,$3B,$B3
          DB    $4C,$37,$49,$3F
          DB    $00,$00,$80,$42

ProgBase:
