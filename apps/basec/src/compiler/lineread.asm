; Read a line for INPUT from the keys,
; in the INPUT module, by the rules of
; getLine in the interpreter: Backspace
; rubs out, other control keys and
; escape sequences do nothing, Ctrl-C
; stops the program at bkKey, and a
; line past 80 bytes is REDO FROM
; START. In a program that opens files,
; lnKey calls chLine. Only IX and IY
; survive.

lnRead:
  ld hl,INBUF+1  ; the count
  ld (hl),0
lnNext:
  call lnKey
  cp 27
  jr z,lnEsc
  cp 13
  jr z,lnEcho    ; the line is done
  cp 8
  jr z,lnRub
  cp 127
  jr z,lnNext
  cp 32
  jr c,lnNext
  ld c,a         ; the key
  ld a,(hl)
  cp 80          ; no room?
  jr z,lnFull
  inc (hl)
  ld e,(hl)
  ld d,0
  push hl
  add hl,de
  ld (hl),c
  pop hl
  ld a,c
lnShow:
  call lnEcho
  jr lnNext
lnEsc:
  call lnKey
  cp 'O'
  jr z,lnSeq
  cp '['
  jr nz,lnNext
lnSeq:
  call lnKey
  cp 64
  jr c,lnSeq
  jr lnNext

; Take the keys to Return, then ask for
; the whole statement again.

lnFull:
  call lnKey
  cp 13
  jr nz,lnFull
  jp INREDO
lnRub:
  ld a,(hl)
  or a           ; nothing to rub out?
  jr z,lnNext
  dec (hl)
  ld a,8
  call lnEcho
  ld a,32
  call lnEcho
  ld a,8
  jr lnShow

; Wait for a key, in A. HL survives.

lnKey:
  push hl
AT_LINE:
  call BkKey
  pop hl
  or a
  jr z,lnKey
  ret

; Send A as it is. HL survives.

lnEcho:
  push hl
  ld e,a
  ld c,6         ; direct console
  call BCALL
  pop hl
  ret
