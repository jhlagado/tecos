; Discard the keys already waiting, so
; none answers a message unseen. Then
; wait for one.
edFresh:
  call rawPoll
  or a
  jr nz,edFresh

; Wait for a key.
edKey:
  call rawPoll
  or a
  jr z,edKey
  ret

; The next byte of an escape sequence,
; or 255 if none follows.
edMore:
  ld b,0
edPoll:
  push bc
  call rawPoll
  pop bc
  or a
  ret nz
  djnz edPoll
  dec a
  ret

; Bounded console input. BDOS 10 can
; warm boot on ^C, losing the program.
; Consume Return even at full length.

; The part that is loaded gives getRead,
; the next key, and what to do for ^C and
; for a line that is too long.

getLine:
  ld (INBUF),a
  xor a
  ld (INBUF+1),a
getNext:
  call getRead
  cp 3
  jp z,getBreak
  cp 27
  jr z,getEsc
  cp 13
  jr z,getDone
  cp 8
  jr z,getRub
  cp 127
  jr z,getNext
  cp 32
  jr c,getNext
  ld c,a
  ld a,(INBUF)
  ld hl,INBUF+1
  cp (hl)
  jr z,getFull
  inc (hl)
  ld e,(hl)
  ld d,0
  add hl,de
  ld (hl),c
  ld e,c
  call getEcho
  jr getNext
getEsc:
  call getRead
  cp 'O'
  jr z,getSeq
  cp '['
  jr nz,getNext
getSeq:
  call getRead
  cp 64
  jr c,getSeq
  jr getNext

; Consume through Return and reject the
; whole entry instead of a short prefix.
getFull:
  call getRead
  cp 3
  jp z,getBreak
  cp 13
  jr nz,getFull
  jp getLong
getRub:
  ld hl,INBUF+1
  ld a,(hl)
  or a
  jr z,getNext
  dec (hl)
  ld e,8
  call getEcho
  ld e,32
  call getEcho
  ld e,8
  call getEcho
  jr getNext
getDone:
  ld e,13
  call getEcho
  xor a
  ld (RT_COL),a
  ld e,10
getEcho:
  ld c,6
  jp ioCall
