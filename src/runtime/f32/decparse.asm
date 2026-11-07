; Counted decimal prefix recognition.
; Accumulation stays exact in DNUM;
; binary rounding happens only later.

; HL=input, B=length0..255, DE=result4.
; C bit0 maps token signs; bit1 TAB.
; ASCII spaces join digits. Return
; HL=unconsumed cursor, B=remaining.
; Canonical f32; ix/iy/alts preserved.
; Main regs/flags scratch; no reentry.
; Readable input/writable output owned,
; nonwrapping and below memory ceiling.
; Exclude each other/code/live stack.
; DWORK400 excludes all above spans.
; TRAP_FOV does not return; empty=0.

F32DEC:
  push ix        ; private multiply
                 ; walks

; counted source cursor

  ld (DINPUT),hl

; caller-owned result

  ld (DRESULT),de
  ld a,b         ; counted input
                 ; boundary
  ld (DREM),a    ; remaining byte count
  ld a,c         ; caller lexical
                 ; options
  and 3
  ld (DOPT),a    ; lexical state bits
  xor a          ; no sign/dot/digits
                 ; yet
  ld (DSIGN),a   ; number/exponent signs
  ld (DFRACT),a  ; fractional digit span
  ld (DSIGS),a   ; significant digit
                 ; span
  ld hl,0

; decimal exponent state

  ld (DPOWER),hl
  ld hl,DNUM     ; exact significand
  call DZ128
  ld hl,DDEN     ; rational denominator1
  call DZ128
  ld a,1
  ld (DDEN),a
  call DPEEK     ; optional initial sign
  cp '-'
  jr nz,DPPLUS
  ld a,$80       ; sign without
                 ; magnitude
  ld (DSIGN),a   ; number/exponent signs
  call DADV
  jr DPMANT

DPPLUS:
  cp '+'
  call z,DADV    ; optional positive
                 ; sign

DPMANT:
  call DPEEK
  cp '0'         ; decimal mantissa
                 ; digit
  jr c,DPNODIG
  cp '9'+1
  jr nc,DPNODIG
  sub '0'
  push af        ; preserve digit for
                 ; sigs
  or a           ; leading zero is inert
  jr nz,DPMUL
  ld a,(DSIGS)
  or a
  jr z,DPMDONE
  xor a          ; restore zero digit

DPMUL:
  ld hl,DNUM
  call DM128     ; exact10*N+digit
  jp c,TRAP_IQ   ; impossible
                 ; for255digits

DPMDONE:
  pop af
  ld c,a         ; original decimal
                 ; digit
  ld a,(DSIGS)   ; prior significant
                 ; span
  or a
  jr nz,DPSIG
  ld a,c         ; leading zeros
                 ; excluded
  or a
  jr z,DPFRAC
  xor a

DPSIG:
  inc a          ; significant decimal
                 ; span
  ld (DSIGS),a   ; significant digit
                 ; span

DPFRAC:
  ld a,(DOPT)    ; lexical option/state
  bit 2,a        ; decimal point was
                 ; seen
  jr z,DPDIGEND
  ld a,(DFRACT)
  inc a          ; all fractional digits
  ld (DFRACT),a  ; fractional digit span

DPDIGEND:
  call DADV
  jr DPMANT

DPNODIG:
  cp '.'         ; at most one point
  jr nz,DPEXPO
  ld a,(DOPT)    ; lexical option/state
  bit 2,a        ; point already present
  jr nz,DPEND
  set 2,a        ; first decimal point
  ld (DOPT),a    ; lexical state bits
  call DADV
  jr DPMANT

DPEXPO:
  cp 'E'         ; uppercase runtime VAL
  jr nz,DPEND
  call DADV
  call DPEEK
  cp '-'         ; exponent sign follows
                 ; E
  jr nz,DPEPLUS
  ld a,(DSIGN)   ; separate sign bits
  set 0,a        ; exponent sign only
  ld (DSIGN),a   ; number/exponent signs
  call DADV
  jr DPEDIG      ; consume exponent
                 ; digits

DPEPLUS:
  cp '+'
  call z,DADV

DPEDIG:
  call DPEEK     ; next exponent digit
  cp '0'
  jr c,DPEXEND
  cp '9'+1
  jr nc,DPEXEND
  sub '0'        ; exponent digit value
  ld c,a         ; exponent decimal
                 ; digit

; bounded prior exponent

  ld hl,(DPOWER)
  ld a,h         ; saturate past32767
  cp $0C
  jr c,DPEMUL
  jr nz,DPEMAX
  ld a,l         ; low exponent byte
  cp $CD         ; 3277*10 would exceed
  jr nc,DPEMAX

DPEMUL:
  add hl,hl      ; exact10*prior
                 ; exponent
  ld e,l
  ld d,h
  add hl,hl
  add hl,hl      ; exponent times eight
  add hl,de
  ld e,c         ; add digit after
                 ; multiply
  ld d,0
  add hl,de
  bit 7,h        ; 32768/32769 clamp too
  jr z,DPESTORE

DPEMAX:
  ld hl,32767    ; range already
                 ; provable

DPESTORE:

; decimal exponent state

  ld (DPOWER),hl
  call DADV
  jr DPEDIG

DPEXEND:
  ld a,(DSIGN)   ; separate sign bits
  bit 0,a        ; negative exponent
  jr z,DPEND     ; no exponent sign work
  ld de,(DPOWER)
  ld hl,0        ; signed decimal
                 ; exponent
  or a
  sbc hl,de      ; negate exponent only

; decimal exponent state

  ld (DPOWER),hl

DPEND:
  jp DROUND      ; exact ratio then
                 ; round

; Peek at counted input, consuming only
; selected whitespace. Return ASCII A,
; HL=current cursor; zero at empty end.
; Optionally map token signs to ASCII.
; Main regs change; input is read-only.

DPEEK:
  ld hl,(DINPUT)
  ld a,(DREM)    ; count before read
  or a
  ret z          ; cannot read beyond
                 ; span
  ld a,(hl)      ; byte within input
                 ; span
  cp ' '
  jr z,DPSPACE
  cp 9
  jr nz,DPMAP
  ld a,(DOPT)    ; lexical option/state
  bit 1,a        ; source TAB policy
                 ; only
  jr z,DPTAB

DPSPACE:
  call DADV
  jr DPEEK

DPTAB:
  ld a,9         ; runtime TAB stops
                 ; prefix
  ret

DPMAP:
  cp $AA         ; optional tokenized +
  jr z,DPTOK
  cp $AB         ; optional tokenized -
  ret nz

DPTOK:
  ld c,a         ; retain decimal byte
  ld a,(DOPT)    ; lexical option/state
  bit 0,a        ; token sign option
  ld a,c         ; unmapped if mode0
  ret z          ; empty/unmapped case
  sub $AA        ; token plus0/minus1
  jr z,DPTPLUS
  ld a,'-'
  ret

DPTPLUS:
  ld a,'+'       ; normalized plus token
  ret

; Consume one known present input byte.
; Cursor and remaining count update;
; main AF/HL change, no input writes.

DADV:
  ld hl,(DINPUT)
  inc hl

; counted source cursor

  ld (DINPUT),hl
  ld a,(DREM)    ; count before read
  dec a
  ld (DREM),a    ; remaining byte count
  ret
