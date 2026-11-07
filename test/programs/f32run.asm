; Native arithmetic component fixture.
; Input vectors and result reservations
; are generated data, not host code.

  ORG $0100
  jp FSTART
%include "FPCORE.INC"
%include "F32BIN.ASM"

; Run each vector through F32BIN. Seed
; public index/alternate registers in
; native code before CALL. Trap hooks
; record failure without BASIC output;
; next iteration restores fixture SP.
; Return to TEC-OS after all cases.

FSTART:
  ld hl,VECTORS  ; first native vector
  ld (VCUR),hl
  ld hl,RESULTS  ; native observations
  ld (OCUR),hl
  ld hl,NCASES   ; finite fixture count
  ld (LEFTNUM),hl

FNEXT:
  ld sp,FSTKTOP  ; discard trap frames
  ld hl,(VCUR)   ; current vector cursor
  ld a,(hl)      ; arithmetic operation
  ld (VOP),a
  inc hl
  ld a,(hl)      ; packed view offsets
  ld (VOFF),a
  inc hl
  ld de,VLEFT    ; eight owned bytes
  ld bc,8
  ldir
  ld (VCUR),hl   ; next vector cursor
  exx            ; caller's live alts
  ld bc,$2345
  ld de,$6789
  ld hl,$ABCD
  exx
  ld hl,$A5D7    ; seed AF' too
  push hl
  pop af
  ex af,af'
  ld ix,$1357    ; caller's index regs
  ld iy,$2468
  ld a,(VOFF)    ; packed buffer offsets
  and $0F        ; right view offset
  ld e,a
  ld d,0
  ld hl,VLEFT
  add hl,de
  ex de,hl       ; RHS pointer
  ld a,(VOFF)    ; left view high nibble
  rrca           ; move left view down
  rrca
  rrca
  rrca
  and $0F        ; isolate left offset
  ld c,a
  ld b,0
  ld hl,VLEFT
  add hl,bc      ; left/result pointer
  ld a,(VOP)     ; operation id

FCALL:
  call F32BIN    ; actual public adapter

FRETURN:
  xor a          ; successful status0

FSTORE:
  ld hl,(OCUR)   ; status then buffer8
  ld (hl),a
  inc hl
  ex de,hl
  ld hl,VLEFT    ; unchanged on failure
  ld bc,8
  ldir
  ld (OCUR),de
  ld hl,(LEFTNUM)
  dec hl         ; one observed vector
  ld (LEFTNUM),hl
  ld a,h
  or l
  jp nz,FNEXT
  ld c,26        ; restore default DMA
  ld de,$0080
  call 5
  jp 0           ; real OS warm boot

; Nonreturning fixture hooks. A names
; the observed error; the next vector
; resets SP before calling any helper.
; Result memory must remain unchanged.

TRAP_IQ:
  ld a,1         ; invalid finite value
  jr FSTORE

; Record division status2, no return.
; No allocation; next vector resets SP.

TRAP_DIV:
  ld a,2         ; division by zero
  jr FSTORE

; Record overflow status3, no return.
; No allocation; next vector resets SP.

TRAP_FOV:
  ld a,3         ; arithmetic overflow
  jr FSTORE

; Record narrowing status4, no return.
; Unexpected in arithmetic-only tests.

TRAP_NAR:
  ld a,4         ; unexpected narrowing
  jr FSTORE

VCUR:
  DW 0
OCUR:
  DW 0
LEFTNUM:
  DW 0
VOP:
  DB 0
VOFF:
  DB 0
VLEFT:
  DS 8
FSGUARD:
  DS 16
FSSTACK:
  DS 768
FSTKTOP:
%include "VECTORS.INC"
RESULTS:
  DS NCASES*9
FIMAGE:
  DB "F32T"
  DW FCALL,FRETURN,FSTORE,VLEFT
  DW RESULTS,FIMAGE,FSSTACK,FSTKTOP
  DW FP_VAR,F32BIN,TRAP_IQ,TRAP_DIV
  DW TRAP_FOV,TRAP_NAR,FADD,FSUB
  DW FMUL,FDIV,F32END,VECTORS
