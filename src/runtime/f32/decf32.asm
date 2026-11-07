; Exact rational conversion and one
; nearest/ties-even binary32 rounding.
; No iterative floating-point
; arithmetic.

; Enter by JP from decimal prefix scan.
; DNUM/DSIGS/DFRACT/DPOWER/DSIGN hold
; the exact mantissa and decimal scale;
; DDEN is1. Own DWORK400bytes, no
; reentry.
; Main regs/ix change; iy/alts stay.
; Success tail exits through DFINISH;
; overflow jumps nonreturning TRAP_FOV.
; The saved public ix frame is live.

DROUND:
  ld a,(DSIGS)   ; all-zero significand
  or a
  jp z,DZERO     ; huge exponents
                 ; harmless

; phase scale/exponent

  ld hl,(DPOWER)
  bit 7,h        ; explicit exponent
                 ; sign
  jr z,DRPOS
  ex de,hl
  ld hl,0
  or a
  sbc hl,de      ; absolute explicit
                 ; scale
  ld de,1025     ; beyond255digit
                 ; balance
  or a
  sbc hl,de
  jp nc,DZERO    ; far beyond255digits
  jr DRDEC

DRPOS:
  ld de,1025     ; bound before
                 ; adjustment
  or a
  sbc hl,de
  jp nc,DFOV

DRDEC:
  ld a,(DFRACT)  ; scale includes point
  ld e,a
  ld d,0

; phase scale/exponent

  ld hl,(DPOWER)
  or a
  sbc hl,de

; phase scale/exponent

  ld (DPOWER),hl
  ld a,(DSIGS)   ; decimal order=e+sig-1
  dec a
  ld e,a
  ld d,0
  add hl,de
  bit 7,h        ; signed scale/exponent
  jr z,DRORDER
  ex de,hl
  ld hl,0
  or a
  sbc hl,de      ; magnitude of low
                 ; order
  ld de,40       ; decimal order cutoff
  or a
  sbc hl,de
  jp nc,DZERO    ; guaranteed flushed
                 ; zero
  jr DRSCALE

DRORDER:
  ld de,40       ; order40+ cannot fit
  or a
  sbc hl,de
  jp nc,DFOV

DRSCALE:
  xor a          ; multiply numerator
  ld (DOPT),a    ; power-of-ten
                 ; direction

; phase scale/exponent

  ld hl,(DPOWER)
  bit 7,h        ; signed scale/exponent
  jr z,DRPOW
  ld a,1         ; negative: denominator
  ld (DOPT),a    ; power-of-ten
                 ; direction
  ex de,hl
  ld hl,0
  or a
  sbc hl,de

; phase scale/exponent

  ld (DPOWER),hl

DRPOW:

; phase scale/exponent

  ld hl,(DPOWER)
  ld a,h         ; high scale byte
  or l
  jr z,DRBITS
  dec hl         ; count survives helper

; phase scale/exponent

  ld (DPOWER),hl
  ld a,(DOPT)    ; select scale buffer
  or a
  ld hl,DNUM     ; exact numerator
                 ; buffer
  jr z,DRMUL
  ld hl,DDEN     ; exact denominator

DRMUL:
  xor a          ; exact power-of-ten
                 ; step
  call DM128
  jp c,TRAP_IQ   ; invariant:
                 ; fits1024bits
  jr DRPOW

DRBITS:
  ld hl,DNUM     ; initial binary
                 ; exponent
  call DB128     ; significant bit count

; numerator bit length

  ld (DPOWER),bc
  ld hl,DDEN     ; exact denominator
  call DB128     ; significant bit count

; phase scale/exponent

  ld hl,(DPOWER)
  or a
  sbc hl,bc

; phase scale/exponent

  ld (DPOWER),hl
  bit 7,h        ; signed scale/exponent
  jr nz,DRNEG
  ld hl,DDEN     ; compare N with D<<E
  ld de,DTMP     ; private divisor copy
  call DC128     ; exact buffer snapshot

; phase scale/exponent

  ld hl,(DPOWER)
  ld b,l         ; bounded shift count
  ld hl,DTMP     ; aligned divisor work
  call DLSCALE   ; checked exact scaling
  jp c,TRAP_IQ
  ld hl,DNUM     ; exact numerator
                 ; buffer
  ld de,DTMP     ; private divisor copy
  jr DRECOMP

DRNEG:
  ld hl,DNUM     ; compare N<<-E with D
  ld de,DTMP     ; private divisor copy
  call DC128     ; exact buffer snapshot

; phase scale/exponent

  ld de,(DPOWER)
  ld hl,0
  or a
  sbc hl,de
  ld b,l         ; bounded shift count
  ld hl,DTMP     ; aligned divisor work
  call DLSCALE   ; checked exact scaling
  jp c,TRAP_IQ
  ld hl,DTMP     ; aligned divisor work
  ld de,DDEN     ; exact denominator

DRECOMP:
  call DG128     ; exact integer compare
  jr nc,DREBOUND

; phase scale/exponent

  ld hl,(DPOWER)
  dec hl         ; floor(log2(N/D))

; phase scale/exponent

  ld (DPOWER),hl

DREBOUND:

; phase scale/exponent

  ld hl,(DPOWER)
  bit 7,h        ; signed scale/exponent
  jr z,DREHIGH
  ld a,h         ; high scale byte
  cp $FF
  jp nz,DZERO
  ld a,l
  cp $81         ; below exponent-127
  jp c,DZERO
  jr nz,DRREADY
  inc hl         ; subnormal
                 ; precision149

; phase scale/exponent

  ld (DPOWER),hl
  jr DRREADY

DREHIGH:
  ld a,h         ; high scale byte
  or a
  jp nz,DFOV
  ld a,l
  cp 128         ; binary overflow bound
  jp nc,DFOV

DRREADY:

; phase scale/exponent

  ld de,(DPOWER)
  ld hl,23       ; exact quotient
                 ; scaling
  or a
  sbc hl,de
  bit 7,h        ; signed scale/exponent
  jr nz,DRSHDEN
  ld b,l         ; bounded shift count
  ld hl,DNUM     ; exact numerator
                 ; buffer
  call DLSCALE   ; checked exact scaling
  jr DRSHDONE

DRSHDEN:
  ex de,hl       ; absolute scale count
  ld hl,0
  or a
  sbc hl,de
  ld b,l         ; bounded shift count
  ld hl,DDEN     ; exact denominator
  call DLSCALE   ; checked exact scaling

DRSHDONE:
  jp c,TRAP_IQ
  ld hl,DDEN     ; trial divisor bound
  call DB128
  ld hl,31       ; ceil((D bits+24)/8)
  add hl,bc
  srl h          ; divide bit bound by8
  rr l
  srl h
  rr l           ; retain rounded bound
  srl h
  rr l
  ld a,l         ; span is4..125 bytes
  ld (DOPT),a
  ld hl,DDEN     ; start quotient bit24
  ld de,DTMP     ; private divisor copy
  call DC128     ; exact buffer snapshot
  ld hl,DTMP     ; aligned divisor work
  ld b,24
  call DLSCALE   ; checked exact scaling
  jp c,TRAP_IQ
  ld hl,0
  ld (DQUOT),hl  ; quotient low word

; quotient high word

  ld (DQUOT+2),hl
  ld a,25        ; bits24down0 inclusive
  ld (DSTEP),a   ; quotient steps remain

DRDIV:
  ld hl,DNUM     ; compare remainder
  ld de,DTMP     ; private divisor copy
  ld a,(DOPT)    ; active work span
  call DGSPAN    ; exact integer compare
  jr c,DRBIT0
  ld hl,DNUM     ; exact numerator
                 ; buffer
  ld de,DTMP     ; private divisor copy
  ld a,(DOPT)    ; active work span
  call DSSPAN    ; subtract trial
                 ; divisor
  scf            ; quotient bit is1
  jr DRQBIT

DRBIT0:
  or a           ; quotient bit is0

DRQBIT:
  ld hl,DQUOT    ; four-byte quotient
  ld b,4         ; four quotient bytes

DRQLOOP:
  rl (hl)        ; append next quotient
                 ; bit
  inc hl
  djnz DRQLOOP
  ld hl,DTMP     ; aligned divisor work
  ld a,(DOPT)    ; active work span
  call DRSPAN    ; next divisor
                 ; alignment
  ld a,(DSTEP)   ; remaining division
                 ; bits
  dec a
  ld (DSTEP),a   ; quotient steps remain
  jr nz,DRDIV
  ld hl,DNUM     ; compare twice
                 ; remainder
  ld b,1
  call DLSCALE   ; checked exact scaling
  jp c,TRAP_IQ
  ld hl,DNUM     ; exact numerator
                 ; buffer
  ld de,DDEN     ; exact denominator
  ld a,(DOPT)    ; active work span
  call DGSPAN    ; exact integer compare
  jr c,DRPACK
  jr nz,DRUP
  ld a,(DQUOT)   ; quotient parity
  and 1          ; exact tie: keep even
  jr z,DRPACK

DRUP:
  ld hl,DQUOT    ; four-byte quotient
  ld b,4         ; four quotient bytes

DRINC:
  inc (hl)       ; rounded mantissa
                 ; carry
  jr nz,DRPACK
  inc hl
  djnz DRINC

DRPACK:

; rounding carry byte

  ld a,(DQUOT+3)
  or a
  jr z,DRHIDDEN
  ld hl,(DQUOT)  ; rounded mantissa low

; rounded mantissa high

  ld de,(DQUOT+2)
  srl d          ; mantissa rounded
                 ; to2^24
  rr e
  rr h
  rr l
  ld (DQUOT),hl  ; quotient low word

; rounded high word

  ld (DQUOT+2),de

; phase scale/exponent

  ld hl,(DPOWER)
  inc hl         ; carry advances
                 ; exponent

; phase scale/exponent

  ld (DPOWER),hl

DRHIDDEN:

; hidden/fraction byte

  ld a,(DQUOT+2)
  bit 7,a        ; flushed subnormal
                 ; result
  jr z,DZERO

; phase scale/exponent

  ld hl,(DPOWER)
  ld a,h         ; high scale byte
  or a
  jr nz,DRBIAS   ; negative normal
                 ; exponent
  ld a,l
  cp 128         ; binary overflow bound
  jr nc,DFOV

DRBIAS:
  ld de,127      ; binary32 exponent
                 ; bias
  add hl,de      ; biased exponent1..254
  ld a,l
  rrca
  and $80        ; low exponent bit in
                 ; E7
  ld c,a

; hidden/fraction byte

  ld a,(DQUOT+2)
  and $7F        ; remove hidden bit
  or c
  ld e,a
  ld a,l
  srl a          ; exponent high7bits
  ld d,a
  ld a,(DSIGN)   ; original numeric sign
  and $80        ; number sign only
  or d
  ld d,a
  ld hl,(DQUOT)  ; rounded mantissa low
  jr DFINISH

DFOV:
  jp TRAP_FOV    ; no destination
                 ; mutation

DZERO:
  ld hl,0        ; always positive zero
  ld de,0

; Publish rounded DEHL to owned output.
; Restore public ix, return counted
; cursor HL and remaining B. This tail
; owns the F32DEC preservation frame.
; Main regs/flags change; iy/alts stay.

DFINISH:

; caller result pointer

  ld bc,(DRESULT)
  ld a,l         ; little-endian result
  ld (bc),a
  inc bc
  ld a,h         ; high scale byte
  ld (bc),a
  inc bc
  ld a,e         ; exponent low/fraction
  ld (bc),a
  inc bc
  ld a,d         ; sign/exponent high
  ld (bc),a

; counted source cursor

  ld hl,(DINPUT)
  ld a,(DREM)    ; remaining input count
  ld b,a         ; counted unconsumed
                 ; tail
  pop ix
  ret

; Shift HL left B using only its needed
; byte span. Caller proves bit length
; plus B fits1024bits, and higher bytes
; are zero. Return CF from shift; HL
; preserved, AF/BC/DE change, index/alts
; stay. Stack6 below helper entry.

DLSCALE:
  ld a,b         ; zero shift needs no
                 ; scan
  or a
  ret z
  push bc        ; retain shift count in
                 ; B
  push hl        ; retain buffer pointer
  call DB128     ; exact current bit
                 ; length
  pop hl
  pop de         ; D=original shift
                 ; count
  push hl
  ld h,0
  ld l,d         ; add requested bit
                 ; growth
  add hl,bc
  ld bc,7        ; round span up to
                 ; bytes
  add hl,bc
  srl h          ; divide by8
  rr l
  srl h
  rr l           ; keep high-count bits
  srl h
  rr l
  ld a,l         ; bounded active byte
                 ; span
  ld b,d         ; requested shift count
  pop hl         ; original buffer
                 ; address
  jp DLSPAN      ; tail, reuse caller
                 ; frame
