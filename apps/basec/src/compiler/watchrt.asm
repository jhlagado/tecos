; ON CHANGE and YIELD in a compiled
; program. The records and the compares
; are the interpreter's own source, so
; both act alike. A list is named by the
; address of the JP to its routine,
; which follows its first CALL here.

; ON CHANGE starts: CALL waOpen, then JP
; routine. Keep the JP's address as the
; list and go on past it.

waOpen:
  pop hl
  ld (WGroup),hl
  inc hl
  inc hl
  inc hl
  jp (hl)

; Add the value whose address is HL to
; the list. A is its kind: 0 f32, 1
; integer, 2 string.

waAdd:
  ld (Rdadr),hl
  ld (RdKind),a
%include "WATCHADD.ASM"
ocNext:
  ret

; YIELD: return if every value is as it
; was, else push a frame that returns to
; this CALL and go to the list's JP. The
; frame has the line of the YIELD.

waYield:
%include "WATCHCMP.ASM"
ywEnd:
  ld de,(WGroup)
  ld a,d
  or e
  ret z          ; nothing differs
  pop hl         ; after the CALL
  dec hl
  dec hl
  dec hl         ; the CALL again
  push de        ; then to the list
  ld de,(RT_CTX)
  jp CT_PSR

%include "WATCHREC.ASM"

; Make an array of DE + 1 elements of C
; bytes for the zero cell at HL.

ocBlock:
  ld (OneSub),de
  ld de,OneSub
  ld b,1
  jp AR_DIM

; C = the size of a value of kind A.

elSize:
  ld c,4         ; an f32
  or a
  ret z
  ld c,2         ; an integer
  dec a
  ret z
  inc c          ; 3, a string
  ret

; Exchange DE and HL, with HL the text
; of the descriptor that was at DE.

ywText:
  ex de,hl
  inc hl
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  ret

; Rdadr must follow WGroup: a search
; compares the two together.

Watches:  DW    0
WGroup:   DW    0
Rdadr:    DW    0
RdKind:   DB    0
RdVal:    DW    0
OneSub:   DW    0
