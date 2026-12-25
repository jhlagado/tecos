; Ctrl-C in a compiled program. This
; module of BASEC.RTL follows the
; transfer module, whose message and
; exit it uses, and goes with it. Its
; variables and text are in the
; console, in the place of the inline
; source records that nothing emits.

; Each line starts LD HL,line and
; RST 1, which comes here. Make the line
; current and look for Ctrl-C at every
; 16th line. NEXT and WAIT count too. A
; and HL change.

bkLine:
  ld (CONTEXT),hl
  ld hl,BkCount
  dec (hl)
  ret nz

; Look for Ctrl-C now. The two matrix
; rows are read directly, active low, so
; GET and INKEY$ still get their keys.
; Only A changes.

bkPoll:
  ld a,16
  ld (BkCount),a
  ld a,(BkCon)
  or a           ; a serial console?
  jr z,bkSerial
  inc a          ; not asked yet?
  jr z,bkAsk
  ld a,$FE       ; row 0, Ctrl
  in a,($FE)
  bit 1,a
  ret nz
  ld a,$EF       ; row 4, C
  in a,($FE)
  bit 6,a
  ret nz

; Stop with the current line, whatever
; ON ERROR says. The transfer module
; ends the line that PRINT left, gives
; a claimed display back and drops a
; file being written.

bkStop:
  ld hl,0
  ld (GOTRAP),hl
  ld hl,(CONTEXT)
  ld de,BkText
  ld b,BKTEXTN
  jp RGERROR

; The first time, ask Tecos what the
; console is. INFO, ROM service 0, gives
; H = 0 on a serial console.

bkAsk:
  push hl
  push de
  push bc
  ld c,0         ; INFO
  call $BF40
  ld a,h
  ld (BkCon),a
  pop bc
  pop de
  pop hl
  jr bkPoll

; A serial key has to be taken to be
; seen. Keep up to eight for GET and
; INKEY$, the oldest first.

bkSerial:
  push hl
  push de
  push bc
  call bkFresh
  or a
  jr z,bkBack
  ld b,a         ; the key
  ld hl,BkHeld
  ld a,(hl)
  cp 8           ; no room?
  jr nc,bkBack
  inc (hl)
  inc a
  ld e,a
  ld d,0
  add hl,de      ; the first free
  ld (hl),b
bkBack:
  pop bc
  pop de
  pop hl
  ret

; GET, INKEY$ and INPUT call this for
; the next key, or 0, in A. Ctrl-C stops
; the program. Main registers change.

bkKey:
  ld hl,BkHeld
  ld a,(hl)
  or a           ; none kept?
  jr z,bkFresh
  dec (hl)
  inc hl
  ld a,(hl)      ; the oldest
  ld d,h
  ld e,l
  inc hl
  ld bc,7        ; the rest move down
  ldir
  ret

bkFresh:
  ld e,$FF       ; a key, without wait
  ld c,6         ; direct console
  call BCALL
  cp 3
  ret nz
  jr bkStop

; WAIT: read port B until its byte,
; exclusive-ORed with D and ANDed with
; E, is not zero, and look for Ctrl-C at
; every 256th read. A, C and L change.

bkWait:
  ld c,b
  ld l,0
bkRead:
  in a,(c)
  xor d
  and e
  ret nz
  dec l
  jr nz,bkRead
  call bkPoll
  jr bkRead
