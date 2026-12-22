; Wait for a key.
edKey:
  call rawPoll
  or a
  jr z,edKey
  ret

; Bounded console input. BDOS 10 can
; warm boot on ^C, losing the program.
; Consume Return even at full length.

; Read every INPUT byte in order,
; including escape tails and overflow.
getRead:
  ld a,(Running)
  or a
  jp z,edKey
getMore:
  call getPoll
  or a
  jr z,getMore
  ret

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
  jr z,getBreak
  cp 13
  jr nz,getFull
  ld a,(Running)
  or a
  ld de,MsgLong
  jp z,edError
  jp INREDO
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
getBreak:
  ld a,(Running)
  or a
  jp z,edShow
  jp brStop
