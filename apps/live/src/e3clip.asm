; Put A in the clipboard's record, and
; write the record when it is full; a
; failed write sets ClErr. Keeps all.

clPut:
  push af
  push bc
  push de
  push hl
  ld b,a
  call clAt
  ld (hl),b
  ld a,e
  cp 127
  jr nz,.kept
  xor a
  ld (ClOff),a
  ld bc,OutBuf
  call wrRec
  jr nc,.kept
  ld a,1
  ld (ClErr),a

.kept:
  pop hl
  pop de

clPop:
  pop bc
  pop af
  ret

; Write the span to LIVE.CLP. Carry if
; it fails, and the old LIVE.CLP stays;
; EdFirst and EdRemove left the span.

clCopy:
  call mkSpan
  call clBeg
  ld (ClOff),a
  ld (ClErr),a
  call wrOpen
  jr c,.fail
  ld hl,(EdFirst)
  call lsSeek
  ld hl,(EdRemove)

.line:
  ld a,h
  or l
  jr z,.end
  push hl
  call lnLoad
  call lnNext    ; Advance by original
                 ; length.

.again:
  call .render
  jr nc,.last

; Binary data can expand beyond a draft.
; Keep the definition on the first row.

  ld a,(LnFlags)
  and $3F
  cp $10         ; DB without references
  jr nz,.bad
  ld hl,LnLen
  ld a,(hl)
  sub 22         ; 10 label + 68 text
  jr c,.bad
  push hl
  push af
  ld (hl),22
  inc hl
  ld (hl),$10
  call .render
  call .emit
  pop af
  pop hl
  ld (hl),a
  inc hl
  inc hl         ; No label on later
                 ; rows.
  ld (hl),$FF
  inc hl
  ld (hl),$FF
  inc hl         ; Advance LnAddr.
  ld a,22
  add a,(hl)
  ld (hl),a
  jr nc,.again
  inc hl
  inc (hl)
  jr .again

.bad:
  pop hl

.fail:
  scf
  jp clDone

.last:
  jr z,.bad      ; Empty would copy 256.
  call .emit
  pop hl
  dec hl
  jr .line

.render:
  ld hl,LineBuf
  jp lnRender

.emit:
  ld b,a

.char:
  ld a,(hl)
  call clPut
  inc hl
  djnz .char
  ld a,13
  call clPut
  ld a,10
  jp clPut

.end:
  ld a,$1A       ; ^Z, to the record's
  call clPut     ; end.
  ld a,(ClOff)
  or a
  jr nz,.end
  ld a,(ClErr)
  rra
  jp c,clDone
  ld hl,ClpType
  call wrClose
  jp clDone

; Tab with the cursor at the end of the
; line edited puts in place of the word
; before it the next match, in
; alphabetical order, that starts with
; what was typed; after the last comes
; what was typed, then the first again.
; The first word of a line, or the first
; after a label and its colon, takes a
; mnemonic, DB or DW; any other word a
; name in the table. While completing,
; Backspace puts back what was typed,
; and any other key keeps the word
; shown: Esc abandons the line as ever.
;
; Words are compared as eight bytes in
; upper case, padded with spaces, as the
; table holds names, so that a shorter
; word comes first.

; The next match, or what was typed.

cpNext:
  ld a,(CpOn)
  or a
  jr nz,.again
  ld a,(EdLen)   ; The word: name
  ld c,a         ; characters back from

.back:           ; the end.
  ld a,c
  or a
  jr z,.start
  dec a
  call edAt
  ld a,(hl)
  call wdChar
  jr c,.start
  dec c
  jr .back

.start:
  ld a,c
  cp TEXTMAX-7   ; Room for eight.
  ret nc
  ld (CpStart),a
  ld a,(EdLen)
  sub c
  cp 8           ; No longer match fits.
  ret nc
  ld (CpLen),a
  ld a,c
  call edAt
  push hl
  push bc
  ld de,CpTyped
  ld bc,8
  ldir
  pop bc
  pop hl

; A mnemonic starts the line or
; follows a label. Skip spaces back
; from the prefix to its delimiter.

.before:
  ld a,c
  or a
  jr z,.mnem1
  dec hl
  dec c
  ld a,(hl)
  cp ' '
  jr z,.before
  cp ':'
  jr nz,.opnd

.mnem1:
  ld a,1         ; only instruction
                 ; drafts complete
  jr .on

.opnd:
  xor a

.on:
  inc a          ; 1 names, 2 mnemonics
  ld (CpOn),a

.again:
  ld hl,(CpStart)   ; H typed, L start
  ld a,(EdLen)
  sub l
  ld b,a
  ld a,l
  call edAt
  ld de,CpCur
  call cpPad
  xor a
  ld (CpBest),a  ; No candidate yet.
  ld a,(CpOn)
  dec a
  jr z,.names
  ld hl,FmMnem   ; Each mnemonic.
  ld c,FMMNN+2

.mnem:
  ld de,NmBuf
  push hl
  ld b,0

.len:
  inc b
  bit 7,(hl)
  inc hl
  jr z,.len
  ex (sp),hl     ; Its start; the next
  push bc        ; kept.
  call cpPad
  ld hl,NmBuf
  call cpTry
  pop bc
  pop hl
  dec c
  jr nz,.mnem
  jr .put

.names:

; Eight slots per record, at most
; 1024 slots. H gets the count.

  ld hl,(PjCap)
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl
  ld c,h
  ld hl,0

.rec:
  push hl
  ld a,FSYM
  call cGet
  ld b,8

.slot:
  push bc
  ld a,(hl)
  or a
  call nz,cpTry
  ld de,16
  add hl,de
  pop bc
  djnz .slot
  pop hl
  inc l
  dec c
  jr nz,.rec

.put:
  ld hl,CpBest
  ld a,(hl)
  or a
  jr z,cpUndo    ; Restore the prefix.
  ld b,0

.best:
  ld a,(hl)
  cp ' '
  jr z,cpPut0
  inc hl
  inc b
  ld a,b
  cp 8
  jr nz,.best

cpPut0:
  ld hl,CpBest

; The word from CpStart: the B
; characters at HL, and the cursor after
; them.

cpPut:
  ld a,(CpStart)
  ld c,a
  add a,b
  ld (EdLen),a
  ld (EdCur),a
  ld a,c
  push hl
  call edAt
  ex de,hl
  pop hl
  ld a,b
  or a
  ret z
  ld c,b
  ld b,0
  ldir
  ret

; Backspace while completing: what was
; typed.

cpUndo:
  ld hl,CpTyped
  ld a,(CpLen)
  ld b,a
  jr cpPut

; The eight bytes at HL: kept in CpBest
; if it starts with what was typed,
; comes after the word shown, and before
; the best so far. Keeps HL.

cpTry:
  push hl
  ld de,CpTyped
  ld a,(CpLen)
  ld b,a
  inc b

.prefix:
  dec b
  jr z,.after
  ld a,(de)
  call upper
  cp (hl)
  jr nz,.no
  inc hl
  inc de
  jr .prefix

.after:
  ld a,(hl)      ; Exact prefix is
  cp ' '         ; the undo position.
  jr z,.no
  pop hl
  push hl
  ld de,CpCur    ; After the word shown.
  call cmp8
  jr nc,.no
  ld a,(CpBest)
  or a
  jr z,.keep
  ld de,CpBest   ; Before the best.
  call cmp8
  jr c,.no
  jr z,.no

.keep:
  ld de,CpBest
  ld bc,8
  ldir

.no:
  pop hl
  ret
