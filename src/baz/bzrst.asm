; Point RST 1 to 5 at the calls made
; most while the program runs, as BAZA
; points them at a compiled program's:
; RST 1 EXPR, RST 2 NUMTOP, RST 3
; VARCELL, RST 4 DROPSLOT and RST 5 the
; jump to STMTEND. The runtime gives
; them back at every exit and around
; each BDOS call, as for a compiled
; program. The tokenizer and TED's file
; work use none of them. Main registers
; change.

RSTSET:
  ld hl,RSTTAB   ; the routines
  ld de,8        ; RST 1
  ld b,5         ; five of them

RSLOOP:
  ld a,$C3       ; JP
  ld (de),a      ; then its address
  inc de
  ld a,(hl)      ; its address
  ld (de),a
  inc hl         ; its low byte
  inc de
  ld a,(hl)
  ld (de),a      ; and high
  inc hl
  ld a,e
  add a,6        ; the next vector
  ld e,a
  djnz RSLOOP
  ret

; RST 5's routine: the jump to STMTEND,
; the return the RST pushed dropped.

RSTEND:
  pop af         ; not returned to
  jp STMTEND

RSTTAB:   DW    EXPR,NUMTOP,VARCELL
          DW    DROPSLOT,RSTEND
