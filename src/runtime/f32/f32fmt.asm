; Exact seven-significant-digit display.
; Integer ratios avoid host arithmetic
; and iterative floating-point scaling.

; HL=owned readable four-byte f32.
; FWORK128 excludes input/code/live
; stack; spans do not wrap or cross
; the applicable memory ceiling.
; Return HL=FTEXT, B=length2..13, with
; a convenience NUL after the text.
; Text lives until numeric work reuse.
; Preserve ix/iy/alts; main regs/flags
; scratch. Nonreentrant. TRAP_IQ does
; not return; invalid exponent leaves
; prior FTEXT bytes unchanged.

F32FMT:
  push ix        ; private multiply uses
                 ; ix

; phase input/digit cursor

  ld (FINPUT),hl
  ld hl,FWORK    ; initialize buffers
                 ; only
  ld b,96        ; leave text/state
                 ; alone
  xor a

FZINIT:
  ld (hl),a
  inc hl
  djnz FZINIT
  ld a,1         ; rational denominator1
  ld (FDEN),a

; phase input/digit cursor

  ld hl,(FINPUT)
  ld c,(hl)      ; little-endian low
                 ; word
  inc hl
  ld b,(hl)      ; source value byte1
  inc hl
  ld e,(hl)      ; source value byte2
  inc hl
  ld d,(hl)      ; source sign/exponent
  ld h,b
  ld l,c
  ld a,d         ; retain number sign
  and $80
  ld (FSIGN),a   ; number sign only
  ld a,d         ; reconstruct exponent
  and $7F
  add a,a
  bit 7,e        ; low exponent bit
  jr z,FBEXP
  inc a

FBEXP:
  or a
  jp z,FZEROV    ; all exponent0 is
                 ; +zero
  cp $FF
  jp z,TRAP_IQ   ; NaN/infinity not
                 ; values
  ld b,a         ; biased exponent1..254
  set 7,e        ; restore hidden bit23
  ld d,0
  ld (FNUM),hl
  ld (FNUM+2),de
  ld a,b
  cp 150         ; value=mantissa*2^(e-
                 ; 150)
  jr c,FDSHIFT
  sub 150
  ld b,a
  ld hl,FNUM     ; exact numerator /
                 ; digits
  ld a,32        ; owned32-byte span
  call DLSPAN    ; exact power-of-two
                 ; scale
  jp c,TRAP_IQ
  jr FNORM

FDSHIFT:
  ld a,150       ; exact power-of-two
                 ; denom
  sub b
  ld b,a
  ld hl,FDEN     ; exact denominator
  ld a,32        ; owned32-byte span
  call DLSPAN    ; exact power-of-two
                 ; scale
  jp c,TRAP_IQ

FNORM:
  xor a          ; decimal exponent
                 ; starts0
  ld (FDEC),a    ; decimal exponent
                 ; state
  ld hl,FNUM     ; exact numerator /
                 ; digits
  ld de,FDEN     ; exact denominator
  ld a,32        ; owned32-byte span
  call DGSPAN    ; exact unsigned
                 ; compare
  jr c,FDOWN

FUP:
  ld hl,FDEN     ; test next decade
  ld de,FTMP     ; private divisor work
  ld bc,32       ; copy private buffer
  ldir
  ld hl,FTMP     ; private divisor work
  ld b,32        ; owned32-byte span
  xor a
  call DMCOUNT   ; exact multiply by10
  jp c,TRAP_IQ
  ld hl,FNUM     ; exact numerator /
                 ; digits
  ld de,FTMP     ; private divisor work
  ld a,32        ; owned32-byte span
  call DGSPAN    ; exact unsigned
                 ; compare
  jr c,FPRECI    ; N/D is now in[1,10)
  ld hl,FTMP     ; private divisor work
  ld de,FDEN     ; exact denominator
  ld bc,32       ; copy private buffer
  ldir
  ld a,(FDEC)    ; signed decimal
                 ; exponent
  inc a          ; denominator times10
  ld (FDEC),a    ; decimal exponent
                 ; state
  jr FUP

FDOWN:
  ld hl,FNUM     ; raise a fractional
                 ; ratio
  ld b,32        ; owned32-byte span
  xor a
  call DMCOUNT   ; exact multiply by10
  jp c,TRAP_IQ
  ld a,(FDEC)    ; signed decimal
                 ; exponent
  dec a
  ld (FDEC),a    ; decimal exponent
                 ; state
  ld hl,FNUM     ; exact numerator /
                 ; digits
  ld de,FDEN     ; exact denominator
  ld a,32        ; owned32-byte span
  call DGSPAN    ; exact unsigned
                 ; compare
  jr c,FDOWN

FPRECI:
  ld a,6         ; seven significant
                 ; digits
  ld (FCOUNT),a  ; remaining phase steps

FMULT:
  ld hl,FNUM     ; exact numerator /
                 ; digits
  ld b,32        ; owned32-byte span
  xor a
  call DMCOUNT   ; exact decimal scaling
  jp c,TRAP_IQ
  ld a,(FCOUNT)  ; remaining phase steps
  dec a
  ld (FCOUNT),a  ; remaining phase steps
  jr nz,FMULT
  ld hl,FDEN     ; exact denominator
  ld de,FTMP     ; private divisor work
  ld bc,32       ; copy private buffer
  ldir
  ld hl,FTMP     ; trial divisor bit24
  ld a,32        ; owned32-byte span
  ld b,24
  call DLSPAN    ; exact power-of-two
                 ; scale
  jp c,TRAP_IQ
  ld hl,0        ; zero quotient seed
  ld (FQUOT),hl  ; quotient low word

; quotient high word

  ld (FQUOT+2),hl
  ld a,25
  ld (FCOUNT),a  ; remaining phase steps

FQDIV:
  ld hl,FNUM     ; exact numerator /
                 ; digits
  ld de,FTMP     ; private divisor work
  ld a,32        ; owned32-byte span
  call DGSPAN    ; exact unsigned
                 ; compare
  jr c,FBIT0
  ld hl,FNUM     ; exact numerator /
                 ; digits
  ld de,FTMP     ; private divisor work
  ld a,32        ; owned32-byte span
  call DSSPAN    ; reduce exact
                 ; remainder
  scf            ; next quotient bit1
  jr FQBIT

FBIT0:
  or a           ; next quotient bit0

FQBIT:
  ld hl,FQUOT    ; rounded integer
                 ; digits
  ld b,4         ; four quotient bytes

FQLOOP:
  rl (hl)
  inc hl
  djnz FQLOOP
  ld hl,FTMP     ; private divisor work
  ld a,32        ; owned32-byte span
  call DRSPAN    ; next trial divisor
                 ; bit
  ld a,(FCOUNT)  ; remaining phase steps
  dec a
  ld (FCOUNT),a  ; remaining phase steps
  jr nz,FQDIV
  ld hl,FNUM     ; twice exact remainder
  ld a,32        ; owned32-byte span
  ld b,1
  call DLSPAN    ; exact power-of-two
                 ; scale
  jp c,TRAP_IQ
  ld hl,FNUM     ; exact numerator /
                 ; digits
  ld de,FDEN     ; exact denominator
  ld a,32        ; owned32-byte span
  call DGSPAN    ; exact unsigned
                 ; compare
  jr c,FDCARRY
  jr nz,FINCR
  ld a,(FQUOT)   ; quotient parity
  and 1          ; exact tie retains
                 ; even
  jr z,FDCARRY

FINCR:
  ld hl,FQUOT    ; rounded integer
                 ; digits
  ld b,4         ; four quotient bytes

FQINC:
  inc (hl)
  jr nz,FDCARRY
  inc hl
  djnz FQINC

FDCARRY:
  ld hl,(FQUOT)  ; rounded quotient low
  ld de,$9680    ; 10000000=$00989680
  or a
  sbc hl,de
  jr nz,FDIGITS

; high quotient byte

  ld a,(FQUOT+2)
  cp $98
  jr nz,FDIGITS
  ld hl,$4240    ; carry resets
                 ; to1000000
  ld (FQUOT),hl  ; quotient low word
  ld hl,$000F

; quotient high word

  ld (FQUOT+2),hl
  ld a,(FDEC)    ; signed decimal
                 ; exponent
  inc a          ; notation is chosen
                 ; later
  ld (FDEC),a    ; decimal exponent
                 ; state

FDIGITS:
  ld hl,FTABLE   ; decimal
                 ; powers1000000..1
  ld (FPTR),hl   ; next decimal power
  ld hl,FNUM     ; old remainder is dead

; phase input/digit cursor

  ld (FINPUT),hl
  ld a,7
  ld (FCOUNT),a  ; remaining phase steps

FDLOOP:
  ld hl,(FPTR)   ; decimal power cursor
  ld de,FTMP     ; private divisor work
  ld bc,3        ; one decimal power
  ldir
  ld (FPTR),hl   ; next decimal power
  xor a
  ld (FTEMP),a   ; current decimal digit

FDSUB:
  ld hl,FQUOT    ; rounded integer
                 ; digits
  ld de,FTMP     ; private divisor work
  ld a,3         ; three-byte decimal
                 ; power
  call DGSPAN    ; exact unsigned
                 ; compare
  jr c,FDONE
  ld hl,FQUOT    ; rounded integer
                 ; digits
  ld de,FTMP     ; private divisor work
  ld a,3         ; three-byte decimal
                 ; power
  call DSSPAN    ; reduce exact
                 ; remainder
  ld a,(FTEMP)   ; current decimal digit
  inc a          ; each digit0..9
  ld (FTEMP),a   ; current decimal digit
  jr FDSUB

FDONE:
  ld a,(FTEMP)   ; current decimal digit
  add a,'0'

; phase input/digit cursor

  ld hl,(FINPUT)
  ld (hl),a      ; seven raw ASCII
                 ; digits
  inc hl

; phase input/digit cursor

  ld (FINPUT),hl
  ld a,(FCOUNT)  ; remaining phase steps
  dec a
  ld (FCOUNT),a  ; remaining phase steps
  jr nz,FDLOOP
  ld hl,FNUM+6
  ld b,7

FTRIM:
  ld a,(hl)      ; current digit / byte
  cp '0'
  jr nz,FTRIMEND
  dec hl
  djnz FTRIM

FTRIMEND:
  ld a,b         ; retain meaningful
                 ; digits

; meaningful digit count

  ld (FDIGLEN),a
  jr FFORM

FZEROV:
  xor a          ; canonical positive
                 ; zero
  ld (FSIGN),a   ; number sign only
  ld (FDEC),a    ; decimal exponent
                 ; state
  ld a,'0'
  ld (FNUM),a
  ld a,1

; meaningful digit count

  ld (FDIGLEN),a

FFORM:
  ld ix,FTEXT
  xor a
  ld (FLEN),a    ; output byte length
  ld a,(FSIGN)   ; retained number sign
  or a
  ld a,' '
  jr z,FSIGNOUT
  ld a,'-'

FSIGNOUT:
  call FPUT      ; preserve loop state
  ld a,(FDEC)    ; signed decimal
                 ; exponent
  bit 7,a
  jr nz,FNEG
  cp 7
  jr nc,FSCI
  inc a          ; integer positions1..7
  ld c,a

; meaningful digit count

  ld a,(FDIGLEN)
  ld b,a
  ld hl,FNUM     ; exact numerator /
                 ; digits

FPOS:
  ld a,b
  or a
  ld a,'0'
  jr z,FPOSPUT
  ld a,(hl)      ; current digit / byte
  inc hl
  dec b

FPOSPUT:
  call FPUT      ; preserve loop state
  dec c          ; integer positions
                 ; left
  jr nz,FPOS
  ld a,b
  or a
  jp z,FFINISH   ; no fractional digits
  ld a,'.'
  call FPUT      ; preserve loop state
  jr FPRDIG

FNEG:
  cp $FE         ; ordinary
                 ; exponents-2,-1
  jr c,FSCI
  ld a,'.'
  call FPUT      ; preserve loop state
  ld a,(FDEC)    ; signed decimal
                 ; exponent
  cp $FE
  jr nz,FNDIG
  ld a,'0'       ; .01 form, no leading0
  call FPUT      ; preserve loop state

FNDIG:

; meaningful digit count

  ld a,(FDIGLEN)
  ld b,a
  ld hl,FNUM     ; exact numerator /
                 ; digits

FPRDIG:
  ld a,(hl)      ; current digit / byte
  call FPUT      ; preserve loop state
  inc hl
  djnz FPRDIG
  jp FFINISH

FSCI:
  ld hl,FNUM     ; exact numerator /
                 ; digits
  ld a,(hl)      ; current digit / byte
  call FPUT      ; preserve loop state
  inc hl

; meaningful digit count

  ld a,(FDIGLEN)
  dec a          ; fraction digits left
  ld b,a
  jr z,FEXP
  ld a,'.'
  call FPUT      ; preserve loop state

FSCIDIG:
  ld a,(hl)      ; current digit / byte
  call FPUT      ; preserve loop state
  inc hl
  djnz FSCIDIG

FEXP:
  ld a,'E'
  call FPUT      ; preserve loop state
  ld a,(FDEC)    ; signed decimal
                 ; exponent
  bit 7,a
  jr z,FEXPPLUS
  neg            ; exponent magnitude
  ld c,a
  ld a,'-'
  call FPUT      ; preserve loop state
  jr FEXPTENS

FEXPPLUS:
  ld c,a
  ld a,'+'
  call FPUT      ; preserve loop state

FEXPTENS:
  ld a,c
  ld b,'0'       ; exponent tens ASCII

FEXPDIV:
  cp 10          ; split two exponent
                 ; digits
  jr c,FEXPDONE
  sub 10         ; next exponent decade
  inc b
  jr FEXPDIV

FEXPDONE:
  ld c,a         ; retain exponent ones
  ld a,b
  call FPUT      ; preserve loop state
  ld a,c
  add a,'0'
  call FPUT      ; preserve loop state

FFINISH:
  xor a          ; NUL not included in B
  ld (ix+0),a
  ld a,(FLEN)    ; output byte length
  ld b,a
  ld hl,FTEXT
  pop ix
  ret

; Append ASCII A at ix within FTEXT14.
; The formatter proves length<=13.
; Advance ix/FLEN; change AF only other
; than ix. Preserve BC/DE/HL/iy/alts.

FPUT:
  ld (ix+0),a
  inc ix
  ld a,(FLEN)    ; output byte length
  inc a
  ld (FLEN),a    ; output byte length
  ret

FTABLE:
  DB $40,$42,$0F
  DB $A0,$86,$01
  DB $10,$27,$00
  DB $E8,$03,$00
  DB $64,$00,$00
  DB $0A,$00,$00
  DB $01,$00,$00
FMTEND:
