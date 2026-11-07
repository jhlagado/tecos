; Compiler literal bridge fixture.
; All conversion and overflow recovery
; execute natively under TEC-OS.

  ORG $0100
  jp LPSTART
DWORK     EQU   $6000
%include "DECSTATE.ASM"
%include "DECWIDE.ASM"
%include "DECPARSE.ASM"
%include "DECF32.ASM"
LPKEND:
%include "NUMLIT.ASM"
%include "LCOUNT.INC"

; Seed caller register sentinels and
; invoke the compiler-private bridge.
; Every result, including overflow,
; must return through LPCONT with the
; original caller stack/index/alts.

LPSTART:
  ld hl,NCASES   ; finite vector count
  ld (LPCOUNT),hl

LPNEXT:
  ld sp,LPTOP    ; original caller stack
  exx            ; native alts sentinels
  ld bc,$2345
  ld de,$6789
  ld hl,$ABCD
  exx
  ld hl,$A5D7    ; exact alternate AF
  push hl
  pop af         ; exact caller flags
  ex af,af'
  ld ix,$1357    ; public index contract
  ld iy,$2468
  ld hl,LPTEXT   ; owned source bytes
  ld a,(LPLEN)   ; exact readable count
  ld b,a

LPCALL:
  call NLPARSE   ; no host conversion

LPCONT:
  nop            ; retain A/CF

LPSTORE:
  ld hl,(LPCOUNT)
  dec hl         ; one completed input
  ld (LPCOUNT),hl
  ld a,h
  or l
  jp nz,LPNEXT
  ld c,26        ; restore default DMA
  ld de,$0080
  call 5
  jp 0           ; real OS warm boot

; Bind only decimal overflow to the
; compiler recovery bridge. No ordinary
; arithmetic core uses this fixture.

TRAP_FOV:
  jp NLFOV       ; preserve exact tail

; Invariant quantity fault is not a
; source overflow; treat it as failure.

TRAP_IQ:
  ld a,3
  jp LPSTORE

LPCOUNT:
  DW 0
LPLEN:
  DB 0
LPTEXT:
  DS 256
LPGUARD:
  DS 16
LPSTACK:
  DS 768
LPTOP:
  DB "NLIT"
  DW LPNEXT,LPCALL,LPCONT,LPSTORE
  DW LPCOUNT,LPLEN,LPTEXT,NLVALUE
  DW LPSTACK,LPTOP,LPSTART,LPKEND
  DW NLPARSE,NLSP,NLEND,DWORK
  DW TRAP_FOV,TRAP_IQ
