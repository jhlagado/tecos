; Labels: in address order, four to a
; screen with the selection marked > and
; a breakpoint's mark in column 0. Enter
; opens Code at the selected label and
; Space toggles a breakpoint there.
; SymIds holds the slots on screen.

lcdSym:
  call symFill
  ld b,0

.row:
  ld a,(SymCnt)
  cp b
  jr z,.end
  ld a,b
  call lcdAddr   ; Its bounded label
                 ; field.
  push hl
  ld a,b
  ld hl,SymIds
  call wordAt
  call sNth      ; Its name printed, its
                 ; value in HL.
  pop de         ; The row.
  jr c,.end
  call bpHas     ; A breakpoint there
  jr c,.mark0    ; marks column 0.
  ld a,$A5
  ld (de),a

.mark0:
  call incW      ; Its value from column
                 ; 1.
  ld a,(SymSel)
  cp b
  jr nz,.next
  ld a,'>'
  ld (de),a

; Only the selected value is used.

  ld (SymRows),hl

.next:
  inc b
  jr .row

.end:
  ld a,b
  ld (SymCnt),a
  call lcdDone
  jp lcdFlags

; Add labels after the last one listed.

symFill:
  ld a,(SymCnt)
  cp 4
  ret nc
  ld hl,$FFFF
  sub 1
  jr c,.next     ; none: the first
  ld hl,SymIds
  call wordAt

.next:
  call labNext
  ret c
  ex de,hl
  ld hl,SymCnt
  ld a,(hl)
  inc (hl)
  add a,a
  ld hl,SymIds
  call addA
  call stDE
  jr symFill

; Up and Down move the selection, then
; the list.

symNav:
  ld hl,SymSel
  cp K_DOWN
  jr z,.down
  ld a,(hl)      ; Up.
  or a
  jr z,.back
  dec (hl)
  jr .show

.back:
  ld hl,(SymIds)
  call labPrev
  ret c
  push hl
  ld hl,SymIds+5
  ld de,SymIds+7
  ld bc,6
  lddr
  pop hl
  ld (SymIds),hl
  ld hl,SymCnt
  ld a,(hl)
  cp 4
  jr nc,.show
  inc (hl)

.show:
  jp lcdStop

.down:
  ld a,(SymCnt)
  or a
  ret z
  dec a
  cp (hl)
  jr z,.on
  ret c
  inc (hl)
  jr .show

.on:
  cp 3
  ret nz         ; The list ended on
                 ; screen.
  ld hl,(SymIds+6)
  call labNext
  ret c          ; No label for a new
                 ; bottom row.
  push hl
  ld hl,SymIds+2
  ld de,SymIds
  ld bc,6
  ldir
  pop hl
  ld (SymIds+6),hl
  jr .show

; Space and A take the selected label's
; value. Enter opens it in Memory when
; NAME.TBG marks it data, else in Code.

markSym:

; A read error can cut the list
; short of the selected row.

  ld hl,(SymSel)    ; H count, L row
  ld a,l
  cp h
  ccf
  ld hl,(SymRows)
  ret

symEnter:
  call markSym
  ret c

; All aliases use the first byte at
; this address. EOF has no data.
; A failed read leaves Labels intact.

  call cpEnd
  jp z,cdPush
  push hl
  call lineFor
  pop hl
  ret c
  and $30
  jp nz,memPush  ; Data: Memory.
  jp cdPush      ; Code, or unmarked.

; In Names, Enter selects a matching
; label in program order. Elsewhere
; follow its address. Esc leaves the
; original selection in place.

symFind:

; The live key group checks Why.

  xor a
  ld (FdLen),a   ; nothing read yet
  dec a
  ld (LinBuf+1),a   ; no lines kept
  call textAsk
  jp c,lcdStop

; A bare hex word puts the address
; first. A matching name below it
; is still available with Down.

  ld a,(Hits)
  or a
  jr nz,.found
  ld a,(AskBuf)
  cp 'A'
  jr nc,.none
  call say
  ISTR "Bad address"
  jr .show

.found:
  ld hl,(Choice)
  bit 7,h
  jr z,.name
  call hexValue
  jr .go

.name:
  ld (LastId),hl
  ld a,(LcdView)
  cp V_SYMS
  jr z,.select
  call valAt
  ex de,hl

.go:
  jp goFound

.select:
  ld (SymIds),hl
  ld a,1         ; the rest follow
  ld (SymCnt),a
  xor a          ; selected.
  ld (SymSel),a

.show:
  jp lcdStop

.none:
  call say
  ISTR "No label"
  jr .show

FindTxt:  ISTR  "Find: "

; The names file is read once, in its
; own order. FdMasks has a bit set for
; each slot that misses. FdPairs holds
; the next two letters of each match in
; slot order, so a longer query drops
; matches without a read. 127 pairs end
; at an address whose low byte is theirs
; alone. Hits and Pending clear as one
; word.

FdMasks   EQU   openLive

; They lie over the kept lines and one
; row, which no query reads.

FdPairs   EQU   LinBuf+2
Choice    EQU   FdPairs+254
Hits      EQU   Choice+2
Pending   EQU   Hits+1
SkipN     EQU   Pending+1

; its query letters kept next record
; past FdPairs polls to go

FdLen     EQU   SkipN+2
FdTab     EQU   FdLen+1
FdPos     EQU   FdTab+1
FdTop     EQU   FdPos+1
FdWait:   DS    1

; Keep the selected match on top.
; Another letter narrows the matches. A
; shorter query starts again.

filter:
  xor a
  ld (FdWait),a
  ld hl,FdLen
  ld a,(AskN)
  ld b,(hl)
  ld (hl),a
  inc b
  dec b
  jr z,.clear    ; nothing read yet
  sub b
  jr z,.ready
  jr c,.clear
  inc hl
  ld a,(hl)      ; FdTab
  or a
  jr z,.again
  dec (hl)
  inc hl
  ld e,(hl)      ; records read
  ld a,b
  ld hl,AskBuf
  call addA
  ld a,(hl)      ; the new letter
  ld (FdChr),a
  exx
  ld hl,FdPairs  ; each match
  ld d,h
  ld e,l         ; those kept
  exx
  ld hl,FdMasks
  inc e
  jr .more

.record:
  ld c,(hl)
  ld b,8

.old:
  rrc c
  jr c,.missed
  exx
  ld a,(hl)
FdChr     EQU   $+1
  cp 0
  inc hl
  jr nz,.drop
  ld a,(hl)      ; its second letter
  ld (de),a      ; becomes the first
  inc de
  inc de         ; still Z

.drop:
  inc hl
  exx
  jr z,.missed
  set 7,c

.missed:
  djnz .old
  ld (hl),c
  inc hl

.more:
  dec e
  jr nz,.record
  exx
  ld (FdTop),de
  jr .ready

.clear:
  ld de,FdMasks
  ld b,192
  call zFill

.again:
  ld hl,2        ; from record 0
  ld (FdTab),hl
  ld hl,FdPairs
  ld (FdTop),hl

.ready:
  ld hl,0

.restart:
  ld (SkipN),hl
  push hl
  call lcdClear
  ld h,b         ; lcdClear leaves B=0
  ld l,b
  ld (Hits),hl
  ld a,(AskN)
  or a
  jp z,.draw
  call hexValue
  jr c,.start
  pop de
  ld a,d
  or e
  jr z,.addr
  dec de         ; skip address row

.addr:
  push de        ; DEC keeps NZ
  jr nz,.start
  ld de,LcdMem
  ld a,'>'
  ld (de),a
  call incW
  ld hl,$01FF
  ld (Choice+1),hl  ; FF tag, one hit

.start:
  ld a,(AskBuf)
  add a,a        ; bit 7 for a letter
  jp p,.draw

; Read on from FdPos. Typing and Esc
; interrupt between records.

.read:
  call .poll
  ld a,(FdPos)
  ld e,a
  rlca           ; 32 records are 256
  rlca           ; slots
  rlca
  ld hl,Capacity+1
  cp (hl)
  jr z,.walk     ; all read

; Allow a short typing interval before
; a blocking card read, which lasts 60
; ms and hides a key tapped within it.

  ld hl,FdWait
  dec (hl)
  jr nz,.read    ; 256 polls
  inc (hl)       ; once for each query
  ld d,0
  ld hl,FdMasks
  add hl,de
  ld a,(hl)
  inc a
  jr z,.past     ; no match in it
  push hl
  ex de,hl       ; the record
  xor a
  call nmRec     ; offset zero
  jp c,.failed
  ld b,8

.slot:
  push bc
  push hl
  ld de,AskBuf
  ld a,(AskN)
  ld b,a
  call compare
  jr nz,.miss
  ld de,(FdTop)
  ld a,e
  cp LOW(Choice)    ; the table's end
  jr z,.full
  ldi
  ldi
  ld (FdTop),de
  cp a           ; a match, NC
  jr .miss

; Too many to keep. The next letter
; reads their records again.

.full:
  xor a
  ld (FdTab),a

.miss:
  pop hl
  pop bc
  jr z,.bit      ; NC
  scf

.bit:
  rr c           ; set bit for a miss
  ld de,16
  add hl,de
  djnz .slot
  pop hl
  ld (hl),c

.past:
  ld hl,FdPos
  inc (hl)
  jr .read

; Matches in address order.

.walk:
  ld hl,$FFFF

.look:
  call .poll
  call labMore
  jr c,.draw
  pop de
  ld a,d
  or e
  jr z,.hit
  dec de
  push de
  jr .look

.hit:
  push de
  ld a,(Hits)
  or a
  jr nz,.row
  ld (Choice),hl
  ld a,'>'
  ld (LcdMem+5),a
  xor a

.row:
  push hl
  call lcdAddr
  ex de,hl
  pop hl
  push hl
  push de
  call sNth
  jr c,.evicted
  pop de
  call incW
  call lcdDone
  ld hl,Hits
  inc (hl)
  ld a,(hl)
  pop hl
  cp 3
  jr c,.look

.draw:
  pop hl
  ld hl,LcdMem
  ld bc,3
  call lcdRows
  ld a,(Pending)
  or a
  jr z,.key
  cp K_1
  jr nz,.route
  call fldHelp   ; Fn+1 met the scan

.key:
  call keyInput

.route:
  cp K_TAB
  jr z,.key
  ld hl,(SkipN)
  cp K_UP
  jr nz,.down
  ld a,h
  or l
  jr z,.key
  dec hl
  jr .move

.down:
  cp K_DOWN
  ret nz         ; Up and Down taken, NC
  ld a,(Hits)
  cp 2
  jr c,.key
  inc hl

.move:
  jp .restart

; Queue a choice until its rows are
; ready. An edit leaves the filter.

.poll:
  push hl
  call keyPoll
  pop hl
  ret z
  ld b,a
  ld a,c
  and KM_CTRL+KM_FN
  ld a,b
  jr nz,.chord
  cp K_BS
  jr z,.edit
  cp K_ENTER+1
  jr c,.queue

.edit:
  pop hl         ; BS or above Enter, NC
  pop hl
  ret

; Fn+1 queues help. A plain 1 edits.

.chord:
  bit 2,c        ; Fn
  ret z
  cp K_1
  ret nz

; Never let Enter overtake an arrow
; before the highlight has moved.

.queue:

; Of the queued codes 3..7, 9, 10, 20,
; only Tab clears under this mask.

  ld de,Pending
  ld a,(de)
  and 255-K_TAB  ; ignore pending Tab
  ret nz
  ld a,b
  ld (de),a
  ret

.evicted:
  pop hl         ; row

.failed:
  pop hl         ; mask or label
  pop hl         ; skip count
  call lcdDone

readFail:
  call say
  ISTR "Read failed"
  scf
  ret
