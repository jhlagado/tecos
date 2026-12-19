
kWord:
  push hl        ; to restore on a miss
  sub 'A'        ; folded by caller
  inc hl
  ld c,a
  ld a,(hl)
  cp 'A'
  jr c,kwNone
  ld e,c
  ld d,0
  ld hl,KEYWORDS
  add hl,de
  ld e,(hl)
  ld a,c
  cp 13
  ld hl,KWNOLIST
  jr c,kwBase
  ld hl,KWL_N-1
kwBase:
  add hl,de
  ex de,hl
  pop hl         ; the source again
  push hl
  inc hl         ; past the letter

kwNext:
  ld a,(de)
  or a           ; the list's end?
  jr z,kwNone
  ld b,a         ; this entry's token
  inc de         ; its spelling
  push hl        ; this try's start

kwChar:
  ld a,(hl)
  call upper     ; the source's byte,
  ld c,a         ; folded
  ld a,(de)
  and $7F        ; less the end mark
  cp c           ; the same?
  jr nz,kwFail
  inc hl
  ld a,(de)
  inc de
  rla            ; the last byte?
  jr nc,kwChar
  pop af         ; drop this try's start
  pop af         ; and the original
  ld a,b         ; the token
  or a           ; matched: carry clear
  ret

kwFail:
  pop hl         ; try the same source

kwSkip:
  ld a,(de)      ; skip the rest of
  inc de         ; this spelling
  rla            ; its last byte?
  jr nc,kwSkip
  jr kwNext      ; the next entry

kwNone:
  pop hl         ; nothing consumed
  scf
  ret
