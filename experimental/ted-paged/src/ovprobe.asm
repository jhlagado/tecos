; Native original-view backup probe.

%INCLUDE "edit.asm"
%INCLUDE "idcore.asm"
%INCLUDE "crc32.asm"
%INCLUDE "orig.asm"

; Fixture-only competing writer wrapper.

OVCALL:
  ld a,(OVFN)
  ld c,a
  ld de,(OVPARAM)
  call BDOS
  ld (OVRES),a
  ld (OVWORD),hl
  ret

OVFN:     DB    0
OVPARAM:  DW    0
OVRES:    DB    0
OVWORD:   DW    0

OVCODE:
  DS (STACK-256-$)>>15
