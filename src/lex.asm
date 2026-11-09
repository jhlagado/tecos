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
; Carry clear returns token A and HL
; after the spelling. Carry set returns
; zero with HL unchanged. BC/DE change.
; A source terminator cannot match any
; spelling byte. The table is immutable;
; lexical mode and output cursor belong
; to the caller. Uses KTOKEN scratch.

KWORD:
  push hl        ; rollback on no match
  ld de,KEYWORDS

KWNEXT:
  ld a,(de)
  or a           ; table token0 is end
  jr z,KWNONE
  ld (KTOKEN),a
  inc de
  ld a,(de)
  ld b,a         ; nonempty spelling
  inc de
  push de        ; discard on next row

; restore after mismatch

  push hl

KWCHAR:
  ld a,(hl)
  call UPPER     ; raw DATA never comes
  ld c,a         ; folded source byte
  ld a,(de)
  cp c           ; exact spelling byte
  jr nz,KWFAIL
  inc hl
  inc de
  djnz KWCHAR
  pop bc         ; drop rollback cursor
  pop de         ; drop saved table pos
  pop bc         ; drop original cursor
  ld a,(KTOKEN)
  or a           ; match, carry clear
  ret

KWFAIL:
  ld c,b         ; include failed byte
  ld b,0
  ex de,hl
  add hl,bc      ; next vocabulary row
  ex de,hl
  pop hl         ; retry same source
  pop bc         ; drop saved table pos
  jr KWNEXT

KWNONE:
  pop hl         ; no source consumed
  scf
  ret
KTOKEN:   DB    0
