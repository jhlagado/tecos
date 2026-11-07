; Shared floor entry; no static work.

; HL=owned read/write f32 span4. Floor
; in place, canonicalizing exponent0.
; Invalid exponent255 traps before any
; write. Preserve ix/iy/alts; other
; registers/flags scratch. Nonwrapping
; span excludes code/live CPU stack,
; below the applicable memory ceiling.

F32FLO:
  push hl        ; result destination
  call FLCALC    ; load and floor first
  pop bc         ; owned output cursor
  jp FLSTORE     ; write four bytes
