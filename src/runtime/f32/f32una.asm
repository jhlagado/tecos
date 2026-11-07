; Finite-f32 unary operations. Shared
; F32LOAD validates and canonicalizes
; before any destination write.

; A=0negate,1absolute,2sign. HL=owned
; readable/writable four-byte value.
; Span excludes code/live CPU stack,
; stays below ceiling and never wraps.
; Preserve ix/iy and alternate regs;
; main registers/flags scratch. No
; allocation, static data or core work.
; TRAP_IQ is fatal and nonreturning.

F32UNA:
  cp 3           ; internal operation id
  jp nc,TRAP_IQ
  push hl        ; atomic destination
  push af        ; selected operation
  call F32LOAD   ; complete checked load
  pop af         ; recover operation id
  or a           ; operation0 negates
  jr z,FUNEG
  dec a          ; operation1 absolute
  jr z,FUABS
  ld a,d         ; canonical zero test
  or e
  or h           ; include low high byte
  or l           ; include low byte
  jr z,FUSTORE
  ld b,d         ; retain original sign
  ld de,$3F80    ; positive one
  ld hl,0
  bit 7,b
  jr z,FUSTORE
  set 7,d        ; negative one
  jr FUSTORE

FUNEG:
  ld a,d         ; canonical zero stays
  or e           ; positive zero
  or h           ; include low high byte
  or l           ; include low byte
  jr z,FUSTORE
  ld a,d         ; retain finite sign
  xor $80        ; exact finite negation
  ld d,a         ; changed sign only
  jr FUSTORE

FUABS:
  res 7,d        ; exact magnitude

FUSTORE:
  pop bc         ; all checks completed
  ld a,l
  ld (bc),a      ; low value byte
  inc bc         ; next output byte
  ld a,h         ; low high byte
  ld (bc),a
  inc bc         ; next output byte
  ld a,e         ; high low byte
  ld (bc),a
  inc bc         ; next output byte
  ld a,d         ; retain finite sign
  ld (bc),a      ; sign/exponent byte
  ret

UNAEND:
