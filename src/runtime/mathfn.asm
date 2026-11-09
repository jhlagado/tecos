; Maths functions: SQR, RND, LOG, EXP,
; COS, SIN, TAN, ATN and ^, on the f32
; operations of the binary adapter and
; the floor (BZ-32). Most sequences run
; as scripts of 3-byte steps: an
; operation, a destination and a source,
; each a 4-byte cell of MVBASE. The
; imports are the console context, the
; transfer module's error raise, the
; binary adapter, the floor and the
; 16-bit conversions.

; Cell numbers in the scripts.

VX        EQU   0
VY        EQU   1
VR        EQU   2
VA        EQU   3
VB        EQU   4
VC        EQU   5
VZ        EQU   6
VS        EQU   7
KONE      EQU   8
KHALF     EQU   9
KTWO      EQU   10
KLOG2E    EQU   11
KLN2HI    EQU   12
KLN2LO    EQU   13
KSQRT2    EQU   14
KTAN15    EQU   15
KSQRT3    EQU   16
KPI6      EQU   17
KPI2      EQU   18
KTWOOPI   EQU   19
KQUART    EQU   20
KFOUR     EQU   21
KMAXEXP   EQU   22
KMINEXP   EQU   23
KP1       EQU   24
KP2       EQU   25
KP3       EQU   26
KPI4M     EQU   27
K64       EQU   28

; Script operations.

OADD      EQU   0
OSUB      EQU   1
OMUL      EQU   2
ODIV      EQU   3
OMOV      EQU   4
OFLR      EQU   5

; Function A of the slot at HL: 0 SQR,
; 1 RND, 2 LOG, 3 EXP, 4 COS, 5 SIN,
; 6 TAN, 7 ATN, in token order. The slot
; becomes the result. Main registers
; change.

MF_FN:
  ld (MFDST),hl  ; result slot
  push af        ; the function
  ld de,MVBASE   ; the argument is VX
  ld bc,4
  ldir           ; argument to VX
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

; Copy VR to the destination.

MFOUT:
  ld hl,MVBASE+4*VR
  ld de,(MFDST)  ; the slot
  ld bc,4        ; one f32 value
  ldir
  ret            ; result written

MFJP:
  jp (hl)        ; enter the routine

; x^y with HL the slot of x, which
; becomes the result, and DE that of y.
; Main registers change.

MF_POW:
  ld (MFDST),hl  ; result slot
  push de
  ld de,MVBASE   ; x is VX
  ld bc,4
  ldir           ; base to VX
  pop hl
  ld de,MVBASE+4*VY
  ld bc,4        ; y is VY
  ldir           ; exponent to VY
  call FPOW      ; the power
  jr MFOUT

; Run the script at HL. Main registers
; change.

MFRUN:
  ld a,(hl)      ; the operation
  cp $FF         ; the end?
  ret z          ; script done
  inc hl         ; its cells
  ld c,(hl)      ; destination cell
  inc hl
  ld b,(hl)      ; source cell
  inc hl
  push hl        ; the script
  push af        ; keep the op
  ld a,b
  call MVADDR    ; HL = the source
  push hl        ; source address
  ld a,c
  call MVADDR    ; HL = destination
  pop de         ; DE = the source
  pop af         ; the op again
  cp OMOV        ; a copy?
  jr z,MFRMOV
  cp OFLR        ; a floor?
  jr z,MFRFLR
  call F32BIN    ; A = the operation
  jr MFRNXT      ; next step

MFRMOV:
  ex de,hl       ; from source
  ld bc,4        ; to destination
  ldir
  jr MFRNXT      ; next step

MFRFLR:
  call F32FLO    ; in place

MFRNXT:
  pop hl         ; next step
  jr MFRUN       ; continue

; HL = the address of cell A. DE
; changes.

MVADDR:
  ld l,a         ; cell number
  ld h,0
  add hl,hl
  add hl,hl      ; four bytes a cell
  ld de,MVBASE   ; first cell
  add hl,de      ; its address
  ret            ; HL = the cell

; Classify cell A: return A = 0 for
; zero, 1 positive, FFh negative. HL,
; BC and DE change.

MFTST:
  call MVADDR
  inc hl         ; byte 2
  inc hl         ; exponent low bit
  ld a,(hl)
  and $80        ; exponent bit 0
  ld b,a
  inc hl         ; byte 3
  ld a,(hl)      ; sign and exponent
  ld c,a
  and $7F        ; exponent bits
  or b           ; zero exponent?
  ret z          ; A = 0
  ld a,c
  rlca           ; sign to carry
  sbc a,a        ; FFh if negative
  or 1           ; else 1
  ret            ; classified

; MR = the polynomial at HL, highest
; coefficient first after its count,
; in cell A. Main registers change.

MFPOLY:
  ld (MFPX),a    ; x cell
  ld b,(hl)      ; coefficient count
  inc hl         ; coefficients
  ld de,MVBASE+4*VR
  push bc
  ld bc,4        ; MR = the first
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
  call F32BIN    ; MR = MR * x
  pop de         ; the coefficient
  push de
  ld hl,MVBASE+4*VR
  ld a,OADD      ; add
  call F32BIN    ; MR = MR + c
  pop hl
  ld de,4        ; one coefficient
  add hl,de      ; the next
  pop bc
  djnz MFPLOOP   ; next term
  ret            ; VR done

; SQR, correctly rounded: the exact
; integer square root of the mantissa,
; scaled so it has 24 bits, rounded on
; its remainder. A negative argument is
; ILLEGAL QUANTITY. Main registers
; change.

FSQR:
  ld a,VX        ; the argument
  call MFTST
  or a           ; zero?
  jp z,MFZERO    ; zero stays zero
  inc a          ; negative?
  jp z,MFIQ      ; negative fails
  ld hl,MQ       ; mantissa << 24
  xor a
  ld b,13        ; MQ, MROOT, MREM

MSQZ:
  ld (hl),a      ; all clear
  inc hl         ; next byte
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
  ld de,127
  add hl,de      ; e + 127
  srl h          ; halve it
  rr l           ; halved: the result's
  ld (MSQEX),hl  ; exponent
  rra            ; e odd?
  jr nc,MSQEVN
  ld hl,MQ+5     ; then halve MQ
  ld b,6         ; six bytes
  or a           ; no carry in

MSQSR:
  rr (hl)        ; shift right
  dec hl
  djnz MSQSR     ; whole buffer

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
; the root.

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
  inc hl         ; root byte 2
  inc de
  ld a,(MSQEX)   ; exponent
  ld c,a
  ld a,(hl)      ; root byte 2
  and $7F        ; hidden bit goes
  rr c           ; exponent bit 0
  jr nc,MSQP2
  or $80         ; exponent bit 0

MSQP2:
  ld (de),a
  inc de         ; result byte 3
  ld a,c         ; exponent bits 7-1
  ld (de),a
  ret            ; packed

; Shift MQ left one bit into MREM.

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
  ret            ; two bits moved

; MT = MT * 2.

MTSHL:
  ld hl,MT
  ld b,4         ; four bytes
  or a           ; a 0 comes in

MTSL1:
  rl (hl)
  inc hl         ; next byte
  djnz MTSL1
  ret            ; doubled

; (HL) = (HL) - (DE) - carry, 4 bytes.
; Carry out is the borrow.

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

; (HL) = (HL) + (DE), 4 bytes.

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
  ret            ; summed

; RND (BZ-14, BZ-31): xorshift32 on the
; state at context word 24. A negative
; argument seeds from its bits, zero
; mixes in the R register, a positive
; one just advances. The value is the
; top 24 state bits over 2^24; above 1
; the result is a whole number from 1
; to INT(argument), as in Level II.
; Main registers change.

FRND:
  ld a,VX        ; the argument
  call MFTST
  or a           ; zero?
  jr z,MRNDR     ; zero mixes R
  inc a          ; negative?
  jr nz,MRNDGO   ; positive goes on
  ld hl,MVBASE+3
  ld a,(hl)      ; keep its sign
  push af
  res 7,(hl)     ; its magnitude
  ld hl,MVBASE   ; |x| bits
  ld de,RT_CTX+24
  ld b,4         ; four bytes

MRNDS:
  ld a,(hl)      ; bits xor A5h
  xor $A5
  ld (de),a      ; the seed
  inc hl
  inc de
  djnz MRNDS
  pop af         ; x stays negative
  ld (MVBASE+3),a
  jr MRNDNZ      ; check for zero

MRNDR:
  ld a,r         ; refresh counter
  ld hl,RT_CTX+27
  xor (hl)       ; into bits 24-31
  ld (hl),a      ; mixed in

MRNDNZ:
  ld hl,(RT_CTX+24)
  ld a,h
  or l           ; low word zero?
  ld hl,(RT_CTX+26)
  or h
  or l           ; a zero state?
  jr nz,MRNDGO
  ld a,1         ; seed 1
  ld (RT_CTX+24),a

MRNDGO:
  ld b,13        ; s ^= s << 13
  call MRSHL     ; first shift
  ld b,17        ; s ^= s >> 17
  call MRSHR     ; second shift
  ld b,5         ; s ^= s << 5
  call MRSHL     ; third shift

; The value: state bits 31-8 over 2^24.

  ld hl,(RT_CTX+25)
  ld a,(RT_CTX+27)
  ld c,a         ; C:HL = 24 bits
  ld b,126       ; exponent if bit 23
  ld a,c         ; the 24 bits
  or h
  or l           ; all zero?
  jr z,MRZERO

MRNORM:
  bit 7,c        ; normalised?
  jr nz,MRPACK
  add hl,hl      ; shift left
  rl c           ; carry into C
  dec b          ; one less exponent
  jr MRNORM

MRZERO:
  ld b,0         ; a zero result
  ld c,b         ; all zero

MRPACK:
  ld (MVBASE+4*VR),hl
  ld a,c         ; byte 2
  and $7F        ; hidden bit goes
  srl b          ; exponent bit 0
  jr nc,MRP2
  or $80         ; exponent bit 0

MRP2:
  ld (MVBASE+4*VR+2),a
  ld a,b         ; exponent bits 7-1
  ld (MVBASE+4*VR+3),a

; Above 1: INT(RND * INT(x)) + 1.

  ld hl,MRBIG
  call MFRUN     ; VB = x - 1
  ld a,VB        ; x - 1
  call MFTST
  dec a          ; positive?
  ret nz         ; not above 1
  ld hl,MRINT
  jp MFRUN       ; whole result

; s ^= s << B, or s >> B for MRSHR.

MRSHL:
  call MRCOPY    ; MT = s

MRSL1:
  ld hl,MT       ; the copy
  or a           ; a 0 comes in
  rl (hl)
  inc hl         ; byte 1
  rl (hl)
  inc hl         ; byte 2
  rl (hl)
  inc hl         ; byte 3
  rl (hl)
  djnz MRSL1
  jr MRXOR       ; xor it in

MRSHR:
  call MRCOPY    ; MT = s

MRSR1:
  ld hl,MT+3     ; the copy, top
  or a           ; a 0 comes in
  rr (hl)
  dec hl         ; byte 2
  rr (hl)
  dec hl         ; byte 1
  rr (hl)
  dec hl         ; byte 0
  rr (hl)
  djnz MRSR1

MRXOR:
  ld hl,MT       ; the copy
  ld de,RT_CTX+24
  ld b,4         ; four bytes

MRX1:
  ld a,(de)      ; s ^= MT
  xor (hl)
  ld (de),a      ; new state
  inc hl
  inc de         ; next byte
  djnz MRX1
  ret            ; state done

MRCOPY:
  push bc        ; shift count
  ld hl,RT_CTX+24
  ld de,MT
  ld bc,4        ; the state
  ldir           ; copied
  pop bc
  ret

MRBIG:    DB    OMOV,VB,VX
          DB    OSUB,VB,KONE
          DB    $FF
MRINT:    DB    OMOV,VA,VX
          DB    OFLR,VA,0
          DB    OMUL,VR,VA
          DB    OFLR,VR,0
          DB    OADD,VR,KONE
          DB    $FF

; EXP: n = INT(x*log2(e)+1/2) and
; r = x - n*ln2 in two parts, the first
; exact; e^r by its series, then scaled
; by 2^n. Too large is OVERFLOW; too
; small is 0. Main registers change.

FEXP:
  ld hl,MEXPCK   ; overflow test
  call MFRUN     ; VB = x - MAXEXP
  ld a,VB        ; x - MAXEXP
  call MFTST
  dec a          ; above it?
  jp z,MFOVF
  ld hl,MEXPLO
  call MFRUN     ; VB = x - MINEXP
  ld a,VB        ; x - MINEXP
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
  ld a,h         ; high byte
  or a           ; out of 1 to 254?
  jp m,MFZERO    ; underflow
  jp nz,MFOVF
  ld a,l         ; low byte
  or a
  jp z,MFZERO    ; underflow
  inc a          ; 255?
  jp z,MFOVF
  dec a          ; restore it
  ld hl,MVBASE+4*VR+2
  srl a          ; exponent bit 0
  ld (MVBASE+4*VR+3),a
  res 7,(hl)     ; bit 0 clear
  ret nc
  set 7,(hl)     ; bit 0 goes back
  ret            ; scaled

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
; [sqrt(2)/2, sqrt(2)); with s =
; (m-1)/(m+1), log(m) = 2s(1 + s^2/3 +
; ...), and e*ln2 is added in two parts.
; x <= 0 is ILLEGAL QUANTITY. Main
; registers change.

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
  ld (MN),hl     ; e
  ld a,$3F       ; m: exponent 127
  ld (MVBASE+3),a
  ld hl,MVBASE+2
  set 7,(hl)     ; exponent bit 0
  ld hl,MLOGCK   ; sqrt2 test
  call MFRUN     ; VB = m - sqrt2
  ld a,VB        ; m - sqrt2
  call MFTST
  dec a          ; above it?
  jr nz,MLOGM
  ld hl,MVBASE+2
  res 7,(hl)     ; m / 2
  ld hl,(MN)     ; e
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

; ATN: |x| above 1 uses pi/2 - atn(1/x);
; above tan(15) it uses pi/6 +
; atn((x*sqrt3-1)/(x+sqrt3)); then the
; odd series. Main registers change.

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
  ld a,VB        ; x - 1
  call MFTST
  dec a          ; above 1?
  jr nz,MATN2
  ld a,1         ; mark it
  ld (MFLAG1),a
  ld hl,MATNIN   ; reciprocal
  call MFRUN     ; x = 1/x

MATN2:
  ld hl,MATNC2   ; above tan15?
  call MFRUN     ; VB = x - tan15
  ld a,VB        ; x - tan15
  call MFTST
  dec a          ; above it?
  jr nz,MATN3
  ld a,1         ; mark it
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

; Give VR the sign in MSIGN, keeping
; zero positive.

MFSIGNR:
  ld a,VR        ; the result
  call MFTST
  or a           ; zero stays positive
  ret z          ; zero is positive
  ld a,(MSIGN)   ; the wanted sign
  ld hl,MVBASE+4*VR+3
  xor (hl)       ; flip when negative
  ld (hl),a
  ret            ; signed
