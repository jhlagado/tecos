; Exact floor and signed16 conversion.
; No shared/static work or core calls.

%include "FLOORENT.ASM"

; HL=readable f32, DE=writable signed16.
; Read all input before writing result;
; overlapping spans are permitted.
; Floor then require -32768..32767.
; TRAP_IQ is nonreturning and leaves
; destination unchanged. Owned spans
; exclude code/live stack, do not wrap
; or cross the memory ceiling. Preserve
; ix/iy/alts; main regs/flags scratch.

F32I16:
  push de        ; atomic destination
  call FLCALC    ; exact floor in regs
  ld a,d         ; retained raw sign
  and $80        ; isolate sign bit
  ld b,a
  ld a,d         ; reconstruct exponent
  and $7F        ; exclude number sign
  add a,a        ; exponent high bits
  bit 7,e        ; exponent low bit
  jr z,FIEXP
  inc a          ; odd biased exponent

FIEXP:
  or a           ; test canonical zero
  jr z,FIZERO
  cp 142         ; exponent15 boundary
  jr c,FIMAG
  jp nz,TRAP_IQ
  bit 7,b        ; only -32768 admitted
  jp z,TRAP_IQ
  ld a,e         ; fraction must be zero
  or h
  or l
  jp nz,TRAP_IQ
  ld hl,$8000    ; only exponent15 case
  jr FIWRITE

FIMAG:
  ld c,a         ; floor is nonzero, so
                 ; exponent>=127
  ld a,150       ; raw mantissa scale
  sub c
  ld c,a         ; shift mantissa9..23
  set 7,e        ; implicit leading1

FISHIFT:
  srl e          ; next magnitude bit
  rr h           ; carry across high
                 ; word
  rr l           ; retain integer bits
  dec c
  jr nz,FISHIFT
  bit 7,b        ; signed integer result
  jr z,FIWRITE
  xor a          ; begin exact negation
  sub l          ; two's complement low
  ld l,a
  sbc a,a        ; propagate low borrow
  sub h          ; signed high byte
  ld h,a
  jr FIWRITE

FIZERO:
  ld hl,0        ; includes raw FTZ
                 ; input

FIWRITE:
  pop de         ; all checks precede
                 ; destination mutation
  ld a,l
  ld (de),a      ; atomic integer result
  inc de
  ld a,h
  ld (de),a      ; atomic integer result
  ret

; HL=readable signed16, DE=writable f32.
; Owned spans may overlap, exclude code
; and live stack, and stay nonwrapping
; below memory ceiling. Exact promotion
; has no error. Preserve ix/iy/alts;
; main registers/flags scratch.

I16F32:
  push de        ; four-byte destination
  ld c,(hl)      ; read integer fully
  inc hl
  ld h,(hl)
  ld l,c
  ld a,h
  and $80        ; isolate sign bit
  ld b,a         ; retain sign
                 ; separately
  jr z,IPMAG
  xor a          ; unsigned magnitude,
                 ; including32768
  sub l          ; two's complement low
  ld l,a
  sbc a,a        ; propagate low borrow
  sub h          ; signed high byte
  ld h,a

IPMAG:
  ld de,0        ; empty upper magnitude
  ld a,h
  or l
  jr z,IPZERO
  ld a,150       ; mantissa integer
                 ; scale

IPNORM:
  bit 7,e        ; normalize to bit23
  jr nz,IPPACK
  add hl,hl
  rl e           ; shift into top byte
  dec a
  jr IPNORM

IPPACK:
  res 7,e        ; remove hidden bit
  bit 0,a
  jr z,IPEXP
  set 7,e        ; exponent low bit

IPEXP:
  srl a          ; exponent high7 bits
  or b           ; original integer sign
  ld d,a
  jr IPOUT

IPZERO:
  ld hl,0        ; canonical +zero

IPOUT:
  pop bc         ; owned output cursor
  jp FLSTORE     ; exact four-byte store

%include "FLOOROPS.ASM"
INTEND:
