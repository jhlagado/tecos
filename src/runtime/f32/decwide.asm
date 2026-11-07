; Private1024-bit decimal work helpers.
; Each buffer is128 little-endian bytes
; within the decimal kernel's400bytes.
; No allocation or general bigint ABI.

; Zero128 owned bytes at HL. AF/B/HL
; change; return HL after buffer. No
; other memory or register set changes.

DZ128:
  xor a          ; zero fill byte
  ld b,128

DZLOOP:
  ld (hl),a      ; clear current byte
  inc hl
  djnz DZLOOP
  ret

; Copy128 bytes HL to disjoint DE.
; Both spans are owned. Main AF/BC/DE/HL
; change; no index or alternate changes.

DC128:
  ld bc,128      ; fixed work-buffer
                 ; span
  ldir
  ret

; Multiply HL buffer by10 and add A0..9.
; Return CF if carry exceeds1024bits;
; buffer then holds wrapped result.
; All main regs and ix change. No other
; writes; caller owns disjoint
; work/stack.

DM128:
  push hl        ; ix walks destination
  pop ix
  ld c,a         ; first carry is digit
  ld b,128

DMLOOP:
  ld l,(ix+0)    ; one input byte
  ld h,0
  add hl,hl      ; twice input byte
  ld e,l         ; retain doubled byte
  ld d,h
  add hl,hl      ; four times input
  add hl,hl      ; eight times input
  add hl,de      ; ten times input
  ld e,c         ; prior decimal carry
  ld d,0
  add hl,de
  ld (ix+0),l    ; low product byte
  ld c,h         ; carry remains0..9
  inc ix
  djnz DMLOOP
  ld a,c         ; overflow beyond
                 ; buffer
  or a
  ret z          ; CF0, exact result
  scf
  ret

; Shift HL buffer left B times (0..255).
; Return CF on first overflow; partial
; result remains in buffer. Success CF0.
; AF/BC change, HL preserved. Stack2.

DL128:
  ld a,b         ; zero shifts are legal
  or a
  ret z

DLBIT:
  push hl        ; restart at low byte
  ld c,128
  or a           ; inject zero low bit

DLLOOP:
  rl (hl)        ; carry crosses bytes
  inc hl
  dec c          ; preserves carry
  jr nz,DLLOOP
  pop hl         ; preserve overflow
                 ; flag
  ret c
  djnz DLBIT
  ret

; Shift HL buffer right once. Return
; CF=dropped low bit; AF/B/DE/HL change.
; Writes only buffer; index/alts stay.

DR128:
  ld de,127      ; begin at high byte
  add hl,de
  ld b,128
  or a           ; inject zero high bit

DRLOOP:
  rr (hl)        ; carry crosses bytes
  dec hl
  djnz DRLOOP
  ret

; Compare unsigned HL buffer with DE.
; Return CF for less, Z for equal. Both
; spans are readable; no memory writes.
; Main AF/BC/DE/HL change; index/alts
; stay.

DG128:
  ld bc,127      ; compare high bytes
                 ; first
  add hl,bc
  ex de,hl       ; position right high
  add hl,bc
  ex de,hl
  ld b,128

DGLOOP:
  ld a,(de)      ; right comparison byte
  ld c,a         ; preserve right byte
  ld a,(hl)
  cp c
  ret nz         ; first unequal byte
  dec hl         ; next lower comparison
  dec de
  djnz DGLOOP
  ret            ; equal flags survive

; Subtract DE buffer from HL in place.
; Spans are disjoint and owned. Return
; CF=borrow; wraps on negative result.
; Main regs/flags change; index/alts
; stay.

DS128:
  ld b,128
  or a           ; no initial borrow

DSLOOP:
  ld a,(de)      ; source byte
  ld c,a         ; preserve subtrahend
  ld a,(hl)
  sbc a,c        ; propagate prior
                 ; borrow
  ld (hl),a      ; publish difference
                 ; byte
  inc hl
  inc de
  djnz DSLOOP
  ret

; Count significant bits in HL buffer.
; Return BC0..1024; no writes. Main
; AF/DE
; and HL change; index/alts preserved.

DB128:
  ld de,127      ; seek high nonzero
                 ; byte
  add hl,de
  ld bc,1024

DBSEEK:
  ld a,(hl)      ; next high byte
  or a
  jr nz,DBBYTE
  dec hl
  ld a,c         ; drop eight zero bits
  sub 8
  ld c,a         ; update low count byte
  jr nc,DBTEST
  dec b

DBTEST:
  ld a,b         ; remaining bit
                 ; capacity
  or c
  ret z          ; whole buffer is zero
  jr DBSEEK

DBBYTE:
  add a,a        ; seek its highest one
  ret c          ; BC now bit length
  dec bc         ; skip leading zero bit
  jr DBBYTE
