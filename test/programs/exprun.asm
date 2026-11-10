; Test program for XPPARSE, the
; expression parser in src/expr.asm.
; Run by tools/qualify-expression.mjs,
; which supplies NCASES in PCOUNT.INC.
; At QPNEXT the host writes tokenised
; source to QPSOURCE and QPLENGTH and
; a mode to QPMODE. The callbacks here
; stand in for the compiler's: they
; emit no code but log each atom and
; reduction to QPTRACE. At QPRET the
; host reads A (the status), HL and B
; (the tail) and C (the peak depth),
; and compares the trace with its own
; precedence model. Modes 2, 3 and 5
; break XPATOM's cursor contract and
; mode 4 makes a divide fail.

  ORG $0100
  jp QPSTART
%include "EXPR.ASM"
%include "PCOUNT.INC"

; Parse NCASES sources, then warm boot.
; Each parse starts with an empty trace
; and a fresh stack. IX, IY and the
; alternates are seeded so the host can
; check that the parser and callbacks
; kept them. Every register is scratch.

QPSTART:
  ld hl,NCASES   ; sources to parse
  ld (QPCOUNT),hl

QPNEXT:
  ld sp,QPTOP    ; our own stack
  ld hl,QPTRACE  ; an empty trace
  ld (QPCUR),hl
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
  ld hl,QPSOURCE
  ld a,(QPLENGTH)
  ld b,a         ; the token count

QPCALL:
  call XPPARSE

QPRET:
  ld (QPSTATUS),a
  ld hl,(QPCOUNT)
  dec hl         ; one source done
  ld (QPCOUNT),hl
  ld a,h
  or l           ; any left?
  jp nz,QPNEXT
  ld c,26        ; BDOS set DMA, back
  ld de,$0080    ; to the default
  call 5
  jp 0           ; warm boot

; The atom callback. With HL and B at
; the primary, accept one digit or
; capital letter: log it, step past it
; and return A = 0. Anything else is
; refused with A = 2, which the parser
; passes back. Modes 2, 3 and 5 return
; success with a bad cursor: none
; consumed, HL not moved and B grown.
; The parser must answer status 3.

XPATOM:
  ld a,(QPMODE)
  cp 2           ; no progress
  jr z,QPSTILL
  cp 3           ; HL not moved
  jr z,QPBADPTR
  cp 5           ; B grown
  jr z,QPMORE
  ld a,(hl)      ; the primary
  cp '0'
  jr c,QPNOATOM
  cp '9'+1       ; a digit
  jr c,QPGATOM
  cp 'A'
  jr c,QPNOATOM
  cp 'Z'+1       ; not a letter
  jr nc,QPNOATOM

QPGATOM:
  push hl        ; the cursor
  push bc        ; and the count
  call QPAPPEND  ; log the atom
  pop bc
  pop hl
  inc hl         ; one byte consumed
  dec b
  xor a          ; accepted
  ret

QPSTILL:
  xor a          ; nothing consumed
  ret

QPBADPTR:
  dec b          ; but HL stays
  xor a
  ret

QPMORE:
  inc b          ; more than given
  xor a
  ret

QPNOATOM:
  ld a,2         ; not a primary here
  ret

; The reduction callback. Log operator
; A and return A = 0. In mode 4 a
; divide fails with A = 4 once it is
; logged, which the parser passes back.

XPREDUCE:
  call QPAPPEND  ; log the operator
  cp $AD         ; a divide?
  jr nz,QPOK
  ld a,(QPMODE)
  cp 4           ; made to fail?
  jr nz,QPOK
  ld a,4         ; the callback error
  ret

QPOK:
  xor a          ; reduced
  ret

; Append event A to the trace at QPCUR.
; A and the flags are kept, HL
; changes. The 512-byte trace is more
; than a 255-byte source can fill.

QPAPPEND:
  push af        ; the event
  ld hl,(QPCUR)  ; the trace's end
  ld (hl),a
  inc hl
  ld (QPCUR),hl
  pop af         ; A as it came
  ret
QPCOUNT:
  DW 0           ; sources left
QPLENGTH:
  DB 0           ; the source length
QPMODE:
  DB 0           ; the callback mode
QPSTATUS:
  DB 0           ; the last status
QPCUR:
  DW 0           ; the trace's end

; Each buffer is followed by a guard
; the host fills and checks. QPPAD
; guards the stack.

QPSOURCE:
  DS 256
QPSGUARD:
  DS 16
QPTRACE:
  DS 512
QPTGUARD:
  DS 16
QPPAD:
  DS 16
QPSTACK:
  DS 768
QPTOP:

; Magic and the addresses the host
; reads, at the end of the image.

  DB "EXPC"
  DW QPNEXT,QPCALL,QPRET,QPCOUNT
  DW QPLENGTH,QPMODE,QPSTATUS,QPCUR
  DW QPSOURCE,QPTRACE,QPSTACK,QPTOP
  DW XPPARSE,XPCEND,XPEND,XPATOM
  DW XPREDUCE,QPAPPEND,XPCOUNT
  DW XPOPS,XPDEPTH,XPMAX,XPINPUT
  DW XPLEFT
