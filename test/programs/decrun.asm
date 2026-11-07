; Counted exact-decimal native fixture.
; Harness supplies owned input data;
; conversion code is never patched.

  ORG $0100
  jp DPSTART
DWORK     EQU   $6000
%include "DECSTATE.ASM"
%include "DECWIDE.ASM"
%include "DECPARSE.ASM"
%include "DECF32.ASM"
DPKEND:
%include "DCOUNT.INC"

; Own400bytes at DWORK and own stack.
; Seed caller state and call F32DEC for
; each counted input. Harness observes
; output, cursor, fatalhooks and ABI.
; Trap paths restart fixture SP; normal
; completion returns to TEC-OS.

DPSTART:
  ld hl,NCASES
  ld (DPREMAIN),hl

DPNEXT:

; Discard all fatal-hook CPU frames.

  ld sp,DPSTKTOP
  exx            ; native caller alts
  ld bc,$1234
  ld de,$5678
  ld hl,$9ABC
  exx
  ld hl,$A5D7    ; caller AF' too
  push hl
  pop af         ; seed flags exactly
  ex af,af'
  ld ix,$4321    ; public index contract
  ld iy,$8765
  ld a,(DPLEN)   ; length0..255
  ld b,a         ; remaining input count
  ld a,(DPMODE)  ; source lexical mode
  ld c,a         ; selected parser mode
  ld hl,DPTEXT   ; counted source bytes
  ld de,DPOUT    ; disjoint output4

DPCALL:
  call F32DEC    ; actual native kernel

DPRETURN:
  xor a          ; successful status0

DPSTORE:
  ld hl,(DPREMAIN)
  dec hl         ; record one conversion
  ld (DPREMAIN),hl
  ld a,h
  or l
  jp nz,DPNEXT
  ld c,26        ; default DMA on exit
  ld de,$0080
  call 5
  jp 0           ; real OS warm boot

; Record numeric overflow, no return.
; Output must still hold its old value.
; Next iteration restores own stack.

TRAP_FOV:
  ld a,1
  jp DPSTORE

; Impossible work-buffer overflow for
; any valid255-byte input is a fixture
; failure, separate from value overflow.

TRAP_IQ:
  ld a,2
  jp DPSTORE

DPREMAIN:
  DW 0
DPLEN:
  DB 0
DPMODE:
  DB 0
DPTEXT:
  DS 256
DPOUT:
  DS 4
DPGUARD:
  DS 16
DPSTACK:
  DS 768
DPSTKTOP:
  DB "DPRS"
  DW DPNEXT,DPCALL,DPRETURN,DPSTORE
  DW DPLEN,DPMODE,DPTEXT,DPOUT
  DW DPSTACK,DPSTKTOP,DPSTART,DPKEND
  DW TRAP_FOV,TRAP_IQ,DWORK
