; Test program for F32BIN, the f32 add,
; subtract, multiply and divide adapter
; in src/runtime/f32/f32oper.asm. Run
; by tools/qualify-f32-adapter.mjs,
; which generates VECTORS.INC: NCASES
; ten-byte vectors, each an operation,
; a byte of operand offsets and eight
; operand bytes. The program runs every
; vector once and stores a status byte
; and the eight bytes after the call in
; RESULTS. The host compares each with
; its reference arithmetic. Status 0 is
; success, and 1 to 4 name the trap
; reached: illegal quantity, division
; by zero, overflow and narrowing.

  ORG $0100
  jp FSTART
%include "FPCORE.INC"
%include "F32BIN.ASM"

; Run every vector through F32BIN, then
; warm boot. IX, IY and the alternates
; are seeded first so the host can
; check at FRETURN that F32BIN kept
; them. Every register is scratch.

FSTART:
  ld hl,VECTORS  ; the first vector
  ld (VCUR),hl
  ld hl,RESULTS  ; the first result
  ld (OCUR),hl
  ld hl,NCASES   ; vectors to run
  ld (LEFTNUM),hl

FNEXT:
  ld sp,FSTKTOP  ; drop a trap's frames
  ld hl,(VCUR)
  ld a,(hl)      ; the operation
  ld (VOP),a
  inc hl
  ld a,(hl)      ; the offsets byte
  ld (VOFF),a
  inc hl

; Both operands are views into the same
; eight bytes, so the vectors can make
; them overlap.

  ld de,VLEFT
  ld bc,8        ; both operands
  ldir
  ld (VCUR),hl   ; the next vector
  exx            ; values to be kept
  ld bc,$2345
  ld de,$6789
  ld hl,$ABCD
  exx
  ld hl,$A5D7    ; and AF' too
  push hl
  pop af         ; via the stack
  ex af,af'
  ld ix,$1357    ; and IX and IY
  ld iy,$2468
  ld a,(VOFF)    ; low nibble: right
  and $0F        ; the right offset
  ld e,a
  ld d,0
  ld hl,VLEFT
  add hl,de      ; into the operands
  ex de,hl       ; DE = right operand
  ld a,(VOFF)    ; high nibble: left
  rrca           ; down to the low
  rrca
  rrca
  rrca
  and $0F        ; the left offset
  ld c,a
  ld b,0
  ld hl,VLEFT
  add hl,bc      ; HL = left, result
  ld a,(VOP)     ; 0 to 3 is + - * /

FCALL:
  call F32BIN

FRETURN:
  xor a          ; status 0: success

; Store the status, then the eight
; bytes, which a trap leaves unchanged.

FSTORE:
  ld hl,(OCUR)
  ld (hl),a      ; the status
  inc hl
  ex de,hl       ; DE = the copy's home
  ld hl,VLEFT
  ld bc,8
  ldir
  ld (OCUR),de   ; the next result
  ld hl,(LEFTNUM)
  dec hl         ; one vector done
  ld (LEFTNUM),hl
  ld a,h
  or l           ; any left?
  jp nz,FNEXT
  ld c,26        ; BDOS set DMA, back
  ld de,$0080    ; to the default
  call 5
  jp 0           ; warm boot

; The fatal hooks the f32 core jumps
; to. Each sets its status in A and
; joins FSTORE. They never return, and
; FNEXT resets SP for the next vector.
; An illegal quantity is status 1.

TRAP_IQ:
  ld a,1         ; illegal quantity
  jr FSTORE

; Division by zero is status 2.

TRAP_DIV:
  ld a,2         ; division by zero
  jr FSTORE

; Overflow is status 3.

TRAP_FOV:
  ld a,3         ; overflow
  jr FSTORE

; Narrowing is status 4. No vector
; here should reach it.

TRAP_NAR:
  ld a,4         ; narrowing
  jr FSTORE

VCUR:
  DW 0           ; the next vector
OCUR:
  DW 0           ; its result slot
LEFTNUM:
  DW 0           ; vectors left
VOP:
  DB 0           ; its operation
VOFF:
  DB 0           ; its offsets
VLEFT:
  DS 8           ; its operands

; The host fills FSGUARD and checks it
; after the run, to catch an overflow
; of the stack below.

FSGUARD:
  DS 16
FSSTACK:
  DS 768
FSTKTOP:
%include "VECTORS.INC"

; One status byte and eight operand
; bytes for each vector.

RESULTS:
  DS NCASES*9

; Magic and the addresses the host
; reads, at the end of the image.

FIMAGE:
  DB "F32T"
  DW FCALL,FRETURN,FSTORE,VLEFT
  DW RESULTS,FIMAGE,FSSTACK,FSTKTOP
  DW FP_VAR,F32BIN,TRAP_IQ,TRAP_DIV
  DW TRAP_FOV,TRAP_NAR,FADD,FSUB
  DW FMUL,FDIV,F32END,VECTORS
