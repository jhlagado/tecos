; TC's launch, included by tc.asm.
; Enter on a .COM or .CMD file hands
; the ROM one line and leaves: the
; panel's drive made current, the
; program, and TC again on both
; panels' drives with the cursor on
; the program, as in
; B:!PROG.COM!A:TC B:PROG.COM A:
; The type is given so that no other
; file or command of the name runs.
; With Shift held the line is shown
; first, the other panel's file as its
; parameter, to change or accept.
; A script cannot come back: its
; lines run after the line's own, so
; its line ends at the script.
; Enter on any other file edits it.
; The line is built in the default
; DMA record, which function 47 takes.

RUNTXT    EQU   DEFDMA+3
RUNMAX    EQU   39

runKey:
  call panLd
  ld a,d
  or e
  ret z          ; no file
  call entAddr
  push hl        ; its entry
  ld de,8
  add hl,de
  ld a,(hl)
  cp 'C'
  jr nz,.data
  inc hl
  ld a,(hl)
  inc hl
  cp 'O'
  jr z,.last     ; CO: an M next
  cp 'M'
  jr nz,.data
  ld a,(hl)
  cp 'D'         ; CMD
  jr .type

.last:
  ld a,(hl)
  cp 'M'         ; COM

.type:
  ld (Inp),a     ; M, or D: a script
  jr z,.prog

.data:
  pop hl
  jp f4Key       ; a file to edit

.prog:
  call shiftOn
  pop hl
  push af        ; CY: Shift held
  ex de,hl
  ld hl,DEFDMA
  ld a,(ix+PDRV)
  add a,'A'
  ld (hl),a      ; its drive, current
  inc hl
  ld (hl),':'
  inc hl
  ld (hl),'!'
  inc hl
  ex de,hl       ; DE: RUNTXT
  call nameAt    ; the file, typed
  pop af
  jr nc,runGo

; The other panel's file, with its
; drive, as the parameter offered.

  ld a,SPACE
  ld (de),a
  inc de
  push de
  call other
  ld a,(ix+PSCN)
  dec a
  jr nz,.none    ; not read
  call panLd
  ld a,d
  or e
  jr z,.none     ; no files
  call entAddr
  pop de
  ld a,(ix+PDRV)
  add a,'A'
  ld (de),a
  inc de
  ld a,':'
  ld (de),a
  inc de
  call nameAt
  push de

.none:
  pop de
  call act
  ld a,e
  sub LOW(RUNTXT)
  ld (InpLen),a  ; the text so far

.key:
  call runScr
  call getKey
  cp ESC
  ret z          ; nothing run
  ld hl,InpLen
  cp CR
  jr z,.typed
  cp 8
  jr z,.rub
  cp $7F
  jr z,.rub
  jr nc,.key     ; not a character
  cp SPACE
  jr c,.key
  ld c,a
  ld a,(hl)
  cp RUNMAX
  jr nc,.key     ; full
  inc (hl)
  call runAt
  ld (hl),c
  jr .key

.rub:
  ld a,(hl)
  or a
  jr z,.key
  dec (hl)
  jr .key

.typed:
  ld a,(hl)
  call runAt
  ex de,hl       ; DE: the text's end

; End the line at DE with TC and both
; drives, give the screen back and
; hand the line over. Function 47
; returns only for a line it refuses.

runGo:
  ld a,(Inp)
  cp 'D'
  jr z,.end      ; a script: no TC
  ld a,'!'
  ld (de),a
  inc de
  ld a,(ExeDrv)
  add a,'A'
  ld (de),a      ; where TC came from
  inc de
  ld hl,BackTx
  ld bc,4
  ldir           ; :TC and a space
  xor a
  call runPan    ; the left panel
  ld a,SPACE
  ld (de),a
  inc de
  ld a,1
  call runPan    ; and the right

.end:
  xor a
  ld (de),a      ; the line's end
  call leave
  ld de,DEFDMA
  ld c,26
  call BDOS
  ld c,47
  call BDOS
  jp done

; HL: the byte A into the text.

runAt:
  ld e,a
  ld d,0
  ld hl,RUNTXT
  add hl,de
  ret

; At DE panel A's drive and a colon,
; then its file's name when it is the
; active one.

runPan:
  ld ix,Pan0
  or a
  jr z,.drive
  ld ix,Pan1

.drive:
  ld b,a
  ld a,(ix+PDRV)
  add a,'A'
  ld (de),a
  inc de
  ld a,':'
  ld (de),a
  inc de
  ld a,(Active)
  cp b
  ret nz
  push de
  call panLd
  call entAddr
  pop de
  jp nameAt

; CY: Shift is down on the matrix.
; Scr takes the eight rows.

shiftOn:
  ld hl,Scr
  ld c,TN_KEYS
  push ix
  call TEC_SVC
  pop ix
  ld a,(Scr)
  rrca
  ret

; The line's screen: the text so far
; on rows 1 and 2 with a _ after it.

runScr:
  call clrScr
  ld hl,RunTx
  ld de,Scr
  ld bc,3
  ldir           ; Run
  ld hl,RUNTXT
  ld de,Scr+20
  ld a,(InpLen)
  ld c,a
  or a
  jr z,.cur
  ldir

.cur:
  ld a,'_'
  ld (de),a
  ld hl,AskMsg+15
  ld de,Scr+60
  ld bc,17
  ldir           ; Enter yes  Esc no
  jp lcdOut

RunTx:    DB    "Run"
BackTx:   DB    ":TC "
