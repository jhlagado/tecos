; Native decimal work-helper fixture.
; Harness seeds owned data buffers at
; DNEXT; code stays byte-identical.

  ORG $0100
  jp DSTART
%include "DECWIDE.ASM"
%include "DCOUNT.INC"

; Call one helper per native iteration.
; The harness supplies only inputs and
; checks results at DRETURN. Seed public
; alts/index regs before each call.
; Own CPU stack has a lower guard.

DSTART:
  ld sp,DSTKTOP  ; fixture-owned stack
  ld hl,NCASES
  ld (DREMAIN),hl

DNEXT:
  exx            ; caller alternate set
  ld bc,$1234
  ld de,$5678
  ld hl,$9ABC
  exx
  ld hl,$A5D7    ; seed AF' too
  push hl
  pop af
  ex af,af'
  ld ix,$4321    ; dm128 may clobber ix
  ld iy,$8765
  ld hl,DLEFT    ; owned128-byte buffer
  ld de,DRIGHT   ; disjoint readable RHS
  ld a,(DOP)     ; private helper id

DCALL:
  call DDISP     ; private helper call

DRETURN:
  ld hl,(DREMAIN)
  dec hl         ; one tested operation
  ld (DREMAIN),hl
  ld a,h
  or l
  jp nz,DNEXT
  ld c,26        ; default DMA on exit
  ld de,$0080
  call 5
  jp 0           ; real OS warm boot

; Dispatch A0..16 to fixed helper code.
; HL/DE point to owned disjoint buffers.
; Selected helper owns returned flags
; and BC. No host machine code injected.

DDISP:
  or a           ; zero buffer
  jp z,DZ128
  dec a          ; copy left into right
  jp z,DC128
  dec a          ; decimal multiply/add
  jr z,DDMUL
  dec a          ; left shift
  jr z,DDSHIFT
  dec a          ; one-bit right shift
  jp z,DR128
  dec a          ; unsigned comparison
  jp z,DG128
  dec a          ; wrapping subtraction
  jp z,DS128
  dec a          ; bit length
  jp z,DB128
  dec a          ; bounded right shift
  jr z,DDRSPAN
  dec a          ; bounded comparison
  jr z,DDGSPAN
  dec a          ; bounded subtraction
  jr z,DDSSPAN
  dec a          ; bounded left shift7
  jr z,DDLSPAN
  dec a          ; zero left shifts
  jr z,DDLZERO
  dec a          ; long bounded shift
  jr z,DDL149
  dec a          ; multiply/add9
  jr z,DDM9
  dec a          ; multiply/add0
  jr z,DDM0
  ld a,1         ; multiply/add1
  jr DDMCOUNT

DDMUL:
  ld a,(DPARAM)  ; digit0..9
  jp DM128

DDSHIFT:
  ld a,(DPARAM)  ; shift0..255
  ld b,a
  jp DL128

DDRSPAN:
  ld a,(DPARAM)  ; span1..128 bytes
  jp DRSPAN

DDGSPAN:
  ld a,(DPARAM)  ; span1..128 bytes
  jp DGSPAN

DDSSPAN:
  ld a,(DPARAM)  ; span1..128 bytes
  jp DSSPAN

DDLSPAN:
  ld b,7         ; cross byte boundaries
  jr DDLSPAN1

DDLZERO:
  ld b,0         ; zero count is legal

DDLSPAN1:
  ld a,(DPARAM)  ; span1..128 bytes
  jp DLSPAN

DDL149:
  ld b,149       ; long bounded shift
  jr DDLSPAN1

DDM9:
  ld a,9         ; largest decimal carry
  jr DDMCOUNT

DDM0:
  xor a          ; exact times10

DDMCOUNT:
  ld c,a         ; save decimal digit
  ld a,(DPARAM)  ; span1..128 bytes
  ld b,a
  ld a,c
  jp DMCOUNT

DREMAIN:
  DW 0
DOP:
  DB 0
DPARAM:
  DB 0
DLEFT:
  DS 128
DRIGHT:
  DS 128
DGUARD:
  DS 16
DSTACK:
  DS 768
DSTKTOP:
  DB "DWID"
  DW DNEXT,DCALL,DRETURN,DOP,DPARAM
  DW DLEFT,DRIGHT,DSTACK,DSTKTOP
  DW DSTART,DZ128,DB128
