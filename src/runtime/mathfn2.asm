; The maths functions, continued: SIN,
; COS, TAN, ^, the error exits, the
; series tables and the cells. This
; file assembles after mathfn.asm as
; one module, under the conventions
; that file's header gives.

; SIN, COS and TAN: k = INT(x*2/pi+1/2)
; and r = x - k*pi/2, with pi/2 in three
; parts. The first two products are
; exact for |k| below 4096, about 6,400
; in x, the range BZ-32's accuracy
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
; accuracy (BZ-32). A negative x with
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
  call FEXP      ; e^that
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

MFIQ:
  ld de,MFIQM    ; ILLEGAL QUANTITY
  ld b,MFIQN     ; message length
  jr MFRAISE

MFOVF:
  ld de,MFOVM    ; OVERFLOW
  ld b,MFOVN     ; message length
  jr MFRAISE

MFDIV0:
  ld de,MFDZM    ; DIVISION BY ZERO
  ld b,MFDZN     ; message length

; GORAIS takes the message at DE, its
; length in B and the BASIC line in HL.

MFRAISE:
  ld hl,(RT_CTX)
  jp GORAIS      ; never returns

; MF_FN's routines, in its numbering.

MFTAB:    DW    FSQR,FRND,FLOG,FEXP
          DW    FCOS,FSIN,FTAN,FATN
MFIQM:    DB    "?ILLEGAL QUANTITY"
          DB    " ERROR IN "
MFIQN     EQU   $-MFIQM
MFOVM:    DB    "?OVERFLOW ERROR IN "
MFOVN     EQU   $-MFOVM
MFDZM:    DB    "?DIVISION BY ZERO"
          DB    " ERROR IN "
MFDZN     EQU   $-MFDZM

; The series for MFPOLY, highest power
; first. EXP: 1/7! down to 1, 1.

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

; SQR's integers, low byte first: MQ,
; MROOT and MREM must stay together.

MQ:       DS    6
MROOT:    DS    3
MREM:     DS    4
MT:       DS    4
MSQEX:    DW    0
MN:       DW    0
MFDST:    DW    0
MFPX:     DB    0
MSIGN:    DB    0
MFLAG1:   DB    0
MFLAG2:   DB    0
MQSUM:    DB    0
