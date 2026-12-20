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
; Ctrl-Enter opens a line on the
; active drive. A program gets the
; other panel's file as its parameter.
; A script cannot come back: its
; lines run after the line's own, so
; its line ends at the script.
; Enter on any other file runs the
; command TC.EXT gives its type, and
; comes back to the file, or with none
; edits it.
; The line is built in the default
; DMA record, which function 47 takes.

RUNTXT    EQU   DEFDMA+3
RUNMAX    EQU   39
EXTCAP    EQU   1024

runKey:
  call modOn
  and 2          ; Ctrl with Enter
  ld (RunAsk),a
  ld a,'M'
  ld (Inp),a     ; comes back to TC
  call panLd
  ld a,d
  or e
  jr nz,.file
  ld a,(RunAsk)
  or a
  ret z          ; plain Enter, empty
  jp .blank

.file:
  call entAddr
  push hl        ; its entry
  ld de,8
  add hl,de
  ld de,Nm
  ld b,3

.type:
  ld a,(hl)
  and $7F        ; no attribute bit
  ld (de),a      ; Nm: the type
  inc hl
  inc de
  djnz .type
  ld de,ComTx
  call .is
  jr z,.prog
  ld de,ComTx+3
  call .is
  jr nz,.data
  ld a,'D'
  ld (Inp),a     ; a script: no TC

.prog:
  call runPre
  pop hl
  call nameAt    ; the file, typed
  ld a,(RunAsk)
  or a
  jp z,.submit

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
  call runDrv
  call nameAt
  push de

.none:
  pop de
  call act
  jr .ask

.is:
  ld hl,Nm
  ld b,3
  jp same

; Another file: the command TC.EXT
; gives its type, each $ the file with
; its drive. With no command, or one
; too long for the line, edit it.

.data:
  pop hl
  call assoc
  jr c,.noCmd
  push hl
  call runPre
  pop hl

.cmd:
  ld a,e
  sub LOW(RUNTXT)
  cp RUNMAX+1
  jr nc,.noCmd   ; too long
  ld a,(hl)
  inc hl
  cp TAB
  jr nz,.chr
  ld a,SPACE     ; a tab: a space

.chr:
  cp SPACE
  jr c,.built    ; the line's end
  cp '$'
  jr z,.name
  ld (de),a
  inc de
  jr .cmd

.name:
  push hl
  call runDrv
  push de
  call panLd
  call entAddr
  pop de
  call nameAt
  pop hl
  jr .cmd

.built:
  ld a,e
  sub LOW(RUNTXT)
  jr z,.noCmd    ; no command at all
  ld a,(RunAsk)
  or a
  jp z,runGo
  jr .ask

.noCmd:
  ld a,(RunAsk)
  or a
  jp z,f4Key

.blank:
  call runPre    ; no preset command

.ask:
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
  cp 21          ; Ctrl-U clears it
  jr z,.clear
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

.clear:
  ld (hl),0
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

.submit:
  xor a
  ld (de),a      ; inspect edited line
  ld hl,RUNTXT

.space:
  ld a,(hl)
  inc hl
  cp SPACE
  jr z,.space
  or a
  ret z          ; no command to run
  dec hl
  call runType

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
  ld a,d
  or e
  jr z,.empty
  call entAddr
  pop de
  jp nameAt

.empty:
  pop de
  ld a,'?'       ; select this panel
  ld (de),a      ; without a file
  inc de
  ret

; An explicitly named .CMD runs after
; the command line. Leave it without
; a TC return, as on a selected script.
; HL is the first word. Keeps DE.

runType:
  ld b,0

.word:
  ld a,(hl)
  or a
  jr z,.end
  cp SPACE
  jr z,.end
  cp '!'
  jr z,.end
  cp '&'
  jr z,.end
  inc hl
  inc b
  jr .word

.end:
  ld a,'M'
  ld (Inp),a
  ld a,b
  cp 5           ; name and .CMD
  ret c
  push de
  ld de,-4
  add hl,de
  pop de
  ld a,(hl)
  cp '.'
  ret nz
  push de
  inc hl
  ld de,ComTx+3
  ld b,3

.type:
  ld a,(hl)
  call upper
  ld c,a
  ld a,(de)
  cp c
  jr nz,.done
  inc de
  inc hl
  djnz .type
  ld a,'D'
  ld (Inp),a

.done:
  pop de
  ret

; Start the line with IX's drive made
; current. DE: RUNTXT.

runPre:
  ld de,DEFDMA
  call runDrv
  ld a,'!'
  ld (de),a
  inc de
  ret

; At DE IX's drive letter and a colon.

runDrv:
  ld a,(ix+PDRV)
  add a,'A'
  ld (de),a
  inc de
  ld a,':'
  ld (de),a
  inc de
  ret

; Read TC.EXT from TC's own drive to
; WsEnd, EXTCAP bytes at most, and
; find the line for the type at Nm:
; TYP=command, or *=command for any
; type. NC: HL at the command. CY: no
; file, no line or no room to read.
; Past EXTCAP only whole lines count.

assoc:
  ld hl,(BDOS+1)
  ld de,WsEnd
  or a
  sbc hl,de      ; the room there
  ld de,EXTCAP+1 ; with its end
  sbc hl,de
  ret c          ; no room
  call user
  ld hl,ExtName
  ld a,(ExeDrv)
  call open
  jr nc,.read
  jr z,.no       ; no TC.EXT

.disk:
  ld a,(ExeDrv)
  call reset     ; log in again next

.no:
  scf
  ret

.read:
  ld hl,WsEnd
  ld b,EXTCAP/128

.rec:
  push hl
  push bc
  ex de,hl
  ld c,26        ; the record here
  call dosCall
  ld de,Fcb
  ld c,20
  call dosCall
  pop bc
  pop hl
  or a
  jr nz,.end     ; the last, or bad
  ld de,128
  add hl,de
  djnz .rec

; A file that fills the room may be
; cut in a line: end the text after
; its last whole one.

  ld bc,EXTCAP

.back:
  dec hl
  ld a,(hl)
  cp LF
  jr z,.whole
  dec bc
  ld a,b
  or c
  jr nz,.back
  dec hl         ; not one line end

.whole:
  inc hl
  xor a          ; read without error

.end:
  ld (hl),$1A    ; the text's end
  push af
  ld de,DEFDMA
  ld c,26
  call dosCall
  pop af
  inc a
  jr z,.disk     ; FFh: a disk error
  ld hl,WsEnd

.line:
  ld a,(hl)
  cp $1A
  jr z,.no
  cp '*'
  jr nz,.key
  inc hl         ; any type
  jr .eq

.key:
  ld de,Nm
  ld b,3

.ch:
  ld a,(hl)
  cp '='
  jr z,.pad
  call upper
  ex de,hl
  cp (hl)
  ex de,hl
  jr nz,.skip
  inc hl
  inc de
  djnz .ch

.eq:
  ld a,(hl)
  cp '='
  jr nz,.skip

.lead:
  inc hl
  ld a,(hl)
  cp SPACE
  jr z,.lead     ; blanks before it
  cp TAB
  jr z,.lead
  or a
  ret            ; NC: its command

; The line's type is shorter: the
; file's must end there too.

.pad:
  ld a,(de)
  cp SPACE
  jr z,.eq

.skip:
  ld a,(hl)
  cp $1A
  jp z,.no
  inc hl
  cp LF
  jr nz,.skip
  jr .line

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
ComTx:    DB    "COMCMD"
ExtName:  DB    "TC      EXT"
BackTx:   DB    ":TC "
