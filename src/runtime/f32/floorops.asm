; Shared exact floor calculation/store.

; Internal readable HL f32 -> floored
; raw DEHL. No output writes; preserve
; index/alternate registers. Main regs
; scratch. Invalid exponent traps.

FLCALC:
  ld c,(hl)      ; complete raw input
  inc hl
  ld b,(hl)      ; second value byte
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)      ; sign/exponent byte
  ld h,b
  ld l,c
  ld a,d
  and $7F        ; exclude number sign
  add a,a        ; exponent high bits
  bit 7,e        ; exponent low bit
  jr z,FLEXP
  inc a          ; odd biased exponent

FLEXP:
  or a           ; test canonical zero
  jr z,FLZERO
  cp $FF         ; invalid raw exponent
  jp z,TRAP_IQ
  cp 150         ; spacing>=1, integral
  ret nc
  cp 127         ; magnitude below1
  jr c,FLSMALL
  ld c,a
  ld a,150       ; raw mantissa scale
  sub c
  ld c,a         ; fraction bits1..23
  push af        ; save restore count
  ld a,d
  and $80        ; isolate sign bit
  ld b,a         ; sign7, sticky bit0

FLRIGHT:
  srl d          ; shift whole raw word;
                 ; restore exponent too
  rr e
  rr h           ; carry across high
                 ; word
  rr l           ; retain integer bits
  jr nc,FLNEXT
  set 0,b        ; discarded fraction

FLNEXT:
  dec c
  jr nz,FLRIGHT
  pop af         ; saved fraction width
  ld c,a         ; original fraction
                 ; bits
  bit 7,b        ; original number sign
  jr z,FLLEFT
  bit 0,b        ; negative integral is
                 ; already exact
  jr z,FLLEFT
  inc hl         ; negative fraction:
                 ; magnitude rounds up
  ld a,h
  or l
  jr nz,FLLEFT
  inc de         ; raw carry

FLLEFT:
  add hl,hl      ; restore raw scale
                 ; with
                 ; fractional zeros
  rl e           ; shift into top byte
  rl d           ; restore encoded sign
  dec c
  jr nz,FLLEFT
  ret

FLSMALL:
  bit 7,d        ; floor negative to -1
  jr z,FLZERO
  ld de,$BF80
  ld hl,0
  ret

FLZERO:
  ld de,0        ; canonical positive0
  ld hl,0
  ret

; Store raw DEHL through BC, advancing
; BC three times. Main AF/BC scratch;
; preserve input raw regs/index/alts.
; Caller already validated the span.

FLSTORE:
  ld a,l
  ld (bc),a      ; owned result byte
  inc bc
  ld a,h
  ld (bc),a      ; owned result byte
  inc bc
  ld a,e
  ld (bc),a      ; owned result byte
  inc bc
  ld a,d
  ld (bc),a      ; owned result byte
  ret
