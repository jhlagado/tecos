; Transient in-place keyword crunching.
; Compiler statements consume historical
; token bytes, not an interpreter image.
; Source IO still validates ASCII first.
; Strings, REM and DATA preserve bytes.

; Tokenize zero-ended body HL, at most
; 255 validated source bytes. Return HL
; at the same start, with compressed
; bytes and terminator in that buffer.
; Never grow the body. Source outside
; quoted/REM/DATA regions folds case;
; space/TAB bytes remain for the grammar
; to treat under the approved profile.
; Changes AF/BC/DE; flags unspecified.
; No IO/allocation; not reentrant.
; Buffer must not overlap code, table,
; scratch or CPU stack.

CRUNCH:
  push hl        ; restore body start
  ld d,h
  ld e,l         ; destination follows
  ld c,0         ; ordinary keyword mode

LXMAIN:
  ld a,(hl)
  or a           ; stop at source zero
  jr z,LXEND
  cp 34          ; quotes preserve bytes
  jr z,LXQUOTE
  bit 0,c
  jr nz,LXDATA
  cp 32          ; source spacing stays
  jr z,LXCOPY
  cp 9           ; TAB stays as source
  jr z,LXCOPY
  cp '?'         ; PRINT abbreviation
  jr z,LXQUERY
  call UPPER     ; fold ordinary source
  cp '0'
  jr c,LXLOOK

; digits,colon,semicolon

  cp 60
  jr c,LXCOPY

LXLOOK:
  push bc        ; preserve lexical mode
  push de        ; keep output cursor
  call KWORD
  pop de
  pop bc
  jr c,LXOTHER
  cp $83         ; DATA raw until colon
  jr nz,LXNOTDAT
  ld c,1

LXNOTDAT:
  cp $8F         ; REM raw to line end
  jr z,LXREM
  jr LXPUT       ; word already consumed

LXOTHER:
  ld a,(hl)
  call UPPER     ; identifier case fold

LXCOPY:
  inc hl         ; consume one raw byte

LXPUT:
  ld (de),a
  inc de         ; bounded output cursor
  jr LXMAIN

LXQUERY:
  inc hl         ; one-byte shorthand
  ld a,$99       ; PRINT token
  jr LXPUT

LXDATA:
  cp ':'         ; DATA boundary colon
  jr nz,LXCOPY
  ld c,0         ; resume keyword mode
  jr LXCOPY

LXQUOTE:
  ld (de),a      ; retain opening quote
  inc de
  inc hl

LXQLOOP:
  ld a,(hl)
  or a           ; open quote ends here
  jr z,LXEND
  ld (de),a
  inc de
  inc hl         ; consume quoted byte
  cp 34          ; retain closing quote
  jr nz,LXQLOOP
  jr LXMAIN

LXREM:
  ld (de),a      ; retain the REM token
  inc de

LXRAW:
  ld a,(hl)
  or a           ; raw text until zero
  jr z,LXEND
  ld (de),a      ; preserve REM bytes
  inc de
  inc hl
  jr LXRAW

LXEND:
  xor a          ; terminate new body
  ld (de),a
  pop hl         ; original body address
  ret

; Match KEYWORDS in historical token
; order at HL, folding source case only.
; The table holds spellings alone, the
; last byte of each with bit 7 set, and
; the token counts from 80h, skipping
; D0h, which the parser uses for
; negation. Carry clear returns token A,
; also left in KTOKEN, with HL after the
; spelling. Carry set returns HL
; unchanged. BC/DE change. A source
; terminator cannot match any spelling
; byte. The table is immutable; lexical
; mode and output cursor belong to the
; caller.

KWORD:
  push hl        ; rollback on no match
  ld de,KEYWORDS
  ld b,$80       ; the first token

KWNEXT:
  ld a,(de)
  or a           ; table end
  jr z,KWNONE
  push hl        ; this try's start

KWCHAR:
  ld a,(hl)
  call UPPER     ; raw DATA never comes
  ld c,a         ; folded source byte
  ld a,(de)
  and $7F        ; less the end mark
  cp c           ; exact spelling byte
  jr nz,KWFAIL
  inc hl
  ld a,(de)
  inc de
  rla            ; the last byte?
  jr nc,KWCHAR
  pop af         ; drop this try
  pop af         ; drop original cursor
  ld a,b         ; the token
  ld (KTOKEN),a
  or a           ; match, carry clear
  ret

KWFAIL:
  ld a,(de)      ; skip the spelling
  inc de
  rla            ; its last byte?
  jr nc,KWFAIL
  pop hl         ; retry same source
  inc b          ; the next token
  ld a,b
  cp $D0         ; internal negation
  jr nz,KWNEXT
  inc b
  jr KWNEXT

KWNONE:
  pop hl         ; no source consumed
  scf
  ret
KTOKEN:   DB    0
