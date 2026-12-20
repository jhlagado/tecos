; The editor's line selection and its
; clipboard, included by tc.asm. Shift
; with Up or Down selects whole lines
; from the line it began on to the
; cursor's. The clipboard is TC.CLP
; on the edited file's drive, in the
; form LIVE keeps: lines ending CR LF,
; then 1Ah.

; Shift with Up or Down: keep the
; selection or begin one here, then
; move.

selUp:
  call selKeep
  jp up

selDown:
  call selKeep
  jp down

selKeep:
  ld hl,SelOn
  ld (hl),1
  inc hl
  ld a,(hl)      ; SelWas
  or a
  ret nz         ; its first line stands
  call curOff
  ld (SelOff),hl
  ret

; HL = the cursor's line's start as an
; offset into the text.

curOff:
  ld hl,(Gap)
  call lineSt
  ld de,(Buf)
  or a
  sbc hl,de
  ret

; The lines selected before this key,
; or the cursor's line. The gap moves
; to their end. HL: their start.

span:
  call curOff
  ex de,hl       ; DE: the cursor's
  ld hl,(SelOff)
  ld a,(SelWas)
  or a
  jr nz,.two
  ld h,d
  ld l,e         ; one line

.two:
  or a
  sbc hl,de
  add hl,de
  jr c,.lo       ; HL first, DE last
  ex de,hl

.lo:
  push hl
  ld hl,(Buf)
  add hl,de
  ld bc,(Gap)
  or a
  sbc hl,bc
  jr c,.at       ; the cursor's line
  ld bc,(Tail)
  add hl,bc      ; past the gap
  call goto

.at:
  call nextLn    ; HL: the line after
  call goto
  pop de
  ld hl,(Buf)
  add hl,de
  ret

; Ctrl-Y, and Backspace on a selection:
; delete the lines.

delSpan:
  ld c,0
  call edRoom
  ret c          ; viewing
  call span

cutAt:
  ld de,(Gap)
  or a
  sbc hl,de
  add hl,de
  ret z          ; no bytes to cut
  ld (Gap),hl    ; into the gap
  ex de,hl
  ld hl,(Top)
  or a
  sbc hl,de
  jp c,changed
  ld (Top),de    ; the top row went too
  jp changed

; Ctrl-C copies the lines to TC.CLP.
; Ctrl-X deletes them once it is
; written.

clipCopy:
  jr clipOut

clipCut:
  ld c,0
  call edRoom
  ret c
  call clipOut
  ret c
  jr cutAt

; The lines to TC.CLP. NC: HL their
; start. CY: not written, and said.

clipOut:
  call span
  ld (SelOff),hl
  call clipNew
  jr c,clipSay   ; none made
  ld hl,(SelOff)
  ld de,DEFDMA   ; DE: the record's next

.byte:
  ld bc,(Gap)
  or a
  sbc hl,bc
  add hl,bc
  jr z,.end
  ld a,(hl)
  inc hl
  cp LF
  jr nz,.put
  ld a,(Eol)
  dec a
  ld a,LF
  jr nz,.put     ; its CR went before
  ld a,CR
  call clipPut
  jr c,clipErr
  ld a,LF

.put:
  call clipPut
  jr nc,.byte
  jr clipErr

; A last line with no line end gets
; one, then 1Ah to the record's end.

.end:
  ld bc,(SelOff)
  or a
  sbc hl,bc
  add hl,bc
  jr z,.eof      ; no bytes: no line
  dec hl
  ld a,(hl)
  cp LF
  jr z,.eof
  ld a,CR
  call clipPut
  jr c,clipErr
  ld a,LF
  call clipPut
  jr c,clipErr

.eof:
  ld a,$1A
  call clipPut
  jr c,clipErr
  ld a,e
  cp LOW(DEFDMA)
  jr nz,.eof     ; not a whole record
  call seal
  jr c,clipErr
  call clipSwap
  jr c,clipDrop  ; the old one stays
  ld hl,ClipTx
  ld (Msg),hl
  ld hl,(SelOff)
  or a
  ret

; Remove what was made and say so.

clipErr:
  call seal

clipDrop:
  ld hl,ClpTmp
  call dstFcb
  ld c,19
  call dirDo

clipSay:
  ld hl,ClipNo
  ld (Msg),hl
  scf
  ret

; The written TC.$$$ takes TC.CLP's
; name once any old one is gone. CY:
; the old one cannot go. A rename
; that fails leaves the lines in
; TC.$$$, or past one extent under
; both names, and says so to the
; caller's caller.

clipSwap:
  ld hl,ClpName
  call dstFcb
  ld c,19
  call dirDo
  jr nc,.name
  or a
  scf
  ret nz

.name:
  ld hl,ClpTmp
  call dstFcb
  ld hl,ClpName
  ld de,Dst+17
  ld bc,11
  ldir
  ld c,23
  call dirDo
  ret nc
  pop hl         ; not to clipOut: the
  jp clipSay     ; lines stay in TC.$$$

; A character typed with lines selected
; replaces them with a line holding it.

typeOver:
  push af
  ld c,0
  call edRoom
  jr c,.no       ; viewing
  call span      ; HL: their start
  push hl
  ex de,hl
  ld hl,(Tail)
  or a
  sbc hl,de      ; the gap without them
  ld a,(Eol)
  inc a
  ld e,a         ; it and a line end
  ld d,0
  sbc hl,de
  pop hl
  jr c,.full
  call cutAt
  ld a,(Eol)
  ld hl,(Tail)
  dec hl
  ld (hl),LF     ; after the cursor
  dec a
  jr z,.end
  dec hl
  ld (hl),CR

.end:
  ld (Tail),hl
  pop af
  jp put

.full:
  ld hl,FullMsg
  ld (Msg),hl

.no:
  pop af
  ret

; Byte A to the record at DE, written
; when it fills. Keeps HL. CY: the
; write failed.

clipPut:
  ld (de),a
  inc e
  jr z,.rec
  or a
  ret

.rec:
  push hl
  ld c,21
  call dstDo
  pop hl
  ld de,DEFDMA
  or a
  ret z
  scf
  ret

; A new TC.$$$ for the lines, the DMA
; at 0080h. Any old TC.CLP stays until
; it is written. CY: none made.

clipNew:
  ld a,(Dd)
  call softA
  ret c          ; protected
  ld a,1
  ld (Clip),a    ; the panels read again
  ld de,DEFDMA
  ld c,26
  call dosCall
  ld hl,ClpTmp
  call dstFcb
  ld c,19
  call dirDo
  jr nc,.make
  or a
  scf
  ret nz         ; it cannot go

.make:
  ld hl,ClpTmp
  call dstFcb
  ld c,22
  call dstDo
  add a,1        ; CY: FFh, none made
  ret

; Ctrl-V pastes TC.CLP's lines above
; the cursor's line with the text's own
; line ends. Too much, or a byte that
; is not text, pastes nothing.

clipIn:
  ld c,0
  call edRoom
  ret c
  ld hl,(Gap)
  call lineSt
  call goto
  ld hl,(Gap)
  ld (SelOff),hl ; to take it back
  ld de,DEFDMA
  ld c,26
  call dosCall
  ld hl,ClpName
  ld a,(Dd)
  call open
  ld hl,ClipNone
  jp c,.say

.rec:
  ld de,Fcb
  ld c,20
  call dosCall
  or a
  jr z,.got
  dec a
  jr z,.done     ; no more records
  ld hl,ClipNone ; a read failed
  jr .undo

.got:
  ld hl,DEFDMA

.byte:
  ld a,(hl)
  cp $1A
  jr z,.done
  cp CR
  jr z,.next     ; its LF brings both
  cp LF
  jr nz,.char
  ld a,(Eol)
  dec a
  ld a,CR
  call nz,.emit
  ld a,LF
  jr .out

.char:
  cp TAB
  jr z,.out
  cp SPACE
  jr c,.bad
  cp DELCH
  jr nc,.bad

.out:
  call .emit

.next:
  inc l
  jr nz,.byte
  jr .rec

; A last line with no line end gets
; the text's.

.done:
  ld hl,(Gap)
  ld de,(SelOff)
  or a
  sbc hl,de
  ret z          ; nothing pasted
  add hl,de
  dec hl
  ld a,(hl)
  cp LF
  jp z,changed
  ld a,(Eol)
  dec a
  ld a,CR
  call nz,.emit
  ld a,LF
  call .emit
  jp changed

; Byte A into the text. With no room
; the paste is taken back from here.

.emit:
  push hl
  ld b,a
  ld hl,(Gap)
  ld de,(Tail)
  or a
  sbc hl,de
  add hl,de
  jr nc,.full
  ld (hl),b
  inc hl
  ld (Gap),hl
  pop hl
  ret

.full:
  pop hl         ; the byte's place
  pop hl         ; and .emit's caller
  ld hl,FullMsg
  jr .undo

.bad:
  ld hl,ClipBad

.undo:
  ld de,(SelOff)
  ld (Gap),de

.say:
  ld (Msg),hl
  ret

; A * in the last cell of row DE when
; the line at HL is selected. Keeps DE.

selMark:
  ld a,(SelOn)
  or a
  ret z
  push de
  ex de,hl       ; DE: the line
  ld hl,(Gap)
  or a
  sbc hl,de
  ex de,hl
  jr nc,.off     ; before the gap
  ld de,(Tail)
  or a
  sbc hl,de
  ld de,(Gap)
  add hl,de      ; as with no gap

.off:
  ld de,(Buf)
  or a
  sbc hl,de
  push hl        ; the line's offset
  call curOff
  ex de,hl
  ld hl,(SelOff)
  or a
  sbc hl,de
  add hl,de
  jr c,.ord
  ex de,hl

.ord:
  pop bc         ; HL first, DE last
  or a
  sbc hl,bc
  jr z,.in
  jr nc,.out     ; before the first

.in:
  ex de,hl
  or a
  sbc hl,bc
  jr c,.out      ; after the last
  pop de
  ld hl,19
  add hl,de
  ld (hl),'*'
  ret

.out:
  pop de
  ret

ClpName:  DB    "TC      CLP"
ClpTmp:   DB    "TC      $$$"
ClipTx:   DB    "Copied to TC.CLP    "
ClipNo:   DB    "Clipboard not saved "
ClipNone: DB    "No clipboard        "
ClipBad:  DB    "Clipboard not text  "
