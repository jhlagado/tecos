; GOSUB and RETURN frames in the control
; arena, which the caller gives CTINIT.
; Frames stack upward from CTBASE. Each
; links to the one below it, and context
; word 6 names the newest, or is zero.
; CTNEXT is the first free byte and
; CTLIMIT the arena's end. A GOSUB
; frame is seven bytes:
;
;   +0  tag 1
;   +1  the frame below, or 0
;   +3  the continuation: the code
;       after the GOSUB
;   +5  the GOSUB's BASIC line
;
; FOR frames, tags 2 and 3, are 28
; bytes, and their layout is in
; fornext.asm. RETURN discards them.

; Before RETURN trusts a frame it checks
; that the frame lies inside the arena,
; below the frame above it, and links
; strictly downward, so a corrupt chain
; stops the program through RT_FAIL
; instead of jumping astray. The imports
; are the console context, CTERROR, the
; transfer module's error raise (B bytes
; of message at DE, line HL), and
; RT_FAIL. Every entry keeps IX, IY and
; the alternate registers.

; Make [HL,DE) the empty arena, with no
; frames. A base in page zero, or one
; above the limit, is refused: carry
; set, A = 1 and nothing changed.
; Success is carry clear and A = 0. An
; empty arena is valid. Main registers
; change.

CTINIT:
  ld a,h
  or a           ; in page zero?
  jr z,CTIBAD
  push hl
  or a           ; clear borrow
  sbc hl,de      ; base below limit?
  pop hl
  jr c,CTIOK
  jr nz,CTIBAD   ; above it: refused

CTIOK:
  ld (CTBASE),hl
  ld (CTNEXT),hl
  ld (CTLIMIT),de
  ld hl,0        ; no frames
  ld (RT_CTX+6),hl
  xor a          ; success
  ret

CTIBAD:
  ld a,1
  scf            ; refused
  ret

; GOSUB as compiled: CALL GSUBCTX, then
; JP the target. The continuation is
; the code after the JP, and the line
; is the context's, which the GOSUB's
; source record has just set. Push the
; frame as GSUBPUSH does, with DE the
; context's line word, then return to
; the JP.

GSUBCTX:
  pop hl         ; HL = the JP
  push hl        ; the return
  inc hl
  inc hl
  inc hl         ; past the JP
  ld de,(RT_CTX)

; GOSUB: push a frame for continuation
; HL and BASIC line DE. The whole frame
; is checked for room before any byte
; changes. No room is OUT OF MEMORY at
; line DE, and a corrupt arena is
; RT_FAIL, both with the arena as it
; was. Main registers change.

GSUBPUSH:
  push hl        ; the continuation
  push de        ; the line
  call CRANGE    ; HL = CTNEXT, if sane
  jp c,GSFAIL
  ld bc,7        ; one GOSUB frame
  ld de,(CTLIMIT)
  call CSPAN     ; room for it?
  jr c,GSFULL
  ld de,(RT_CTX+6)
  call CLINK     ; head below CTNEXT?
  jr c,GSFAIL

; Fill the frame at CTNEXT.

  ld a,1         ; the GOSUB tag
  ld (hl),a
  inc hl
  ld (hl),e      ; the frame below
  inc hl
  ld (hl),d
  inc hl
  pop de         ; DE = the line
  pop bc         ; BC = continuation
  ld (hl),c      ; the continuation
  inc hl
  ld (hl),b
  inc hl
  ld (hl),e      ; the GOSUB's line
  inc hl
  ld (hl),d
  inc hl         ; the frame's end

; Publish it: the free byte, then the
; head at the frame's start.

  ld (CTNEXT),hl
  ld de,7        ; one GOSUB frame
  or a           ; clear borrow
  sbc hl,de      ; back to its start
  ld (RT_CTX+6),hl
  ret

GSFULL:
  pop hl         ; HL = the line
  pop bc         ; the continuation
  ld de,CTOOM
  ld b,CTOOMLEN
  jp CTERROR     ; never returns

GSFAIL:
  pop bc         ; the line
  pop bc         ; the continuation
  jp RT_FAIL     ; never returns

; RETURN: find the newest GOSUB frame,
; passing FOR frames above it, and
; return HL, its continuation, for the
; caller to jump to. Its line becomes
; the current line again, and it and
; every frame above it are freed. No
; GOSUB is RETURN WITHOUT GOSUB at the
; current line, the chain unchanged.
; Only the frames walked are checked.
; Main registers change.

RRETURN:
  call CRANGE    ; HL = CTNEXT, if sane
  jp c,CTBAD
  ex de,hl       ; DE = the upper bound
  ld hl,(RT_CTX+6)

; HL is the frame being examined, and
; DE the bound it must end at or below:
; the frame above it, or CTNEXT.

CTWALK:
  ld a,h
  or l           ; no frame left?
  jp z,CTNOGOS
  push hl
  ld bc,(CTBASE)
  or a           ; clear borrow
  sbc hl,bc      ; below the arena?
  pop hl
  jp c,CTBAD
  ld bc,1        ; is the tag inside?
  call CSPAN
  jp c,CTBAD
  ld a,(hl)      ; the tag
  cp 1           ; a GOSUB?
  jr z,CTFOUND
  or 1           ; a FOR, tag 2 or 3?
  cp 3
  jp nz,CTBAD
  ld bc,28       ; all of it inside?
  call CSPAN
  jp c,CTBAD
  push hl
  inc hl
  ld c,(hl)      ; BC = the frame below
  inc hl
  ld b,(hl)
  pop hl
  ld e,c         ; DE = the same
  ld d,b
  call CLINK     ; strictly lower?
  jp c,CTBAD
  ex de,hl       ; DE = the new bound
  jr CTWALK      ; HL = the one below

CTFOUND:
  ld bc,7        ; all of it inside?
  call CSPAN
  jp c,CTBAD
  push hl
  inc hl
  ld e,(hl)      ; DE = the frame below
  inc hl
  ld d,(hl)
  pop hl
  call CLINK     ; strictly lower?
  jp c,CTBAD
  push hl        ; the new CTNEXT
  push de        ; the new head
  ld bc,3
  add hl,bc      ; continuation field
  ld e,(hl)      ; DE = continuation
  inc hl
  ld d,(hl)
  inc hl
  ld c,(hl)      ; BC = the line
  inc hl
  ld b,(hl)

; The GOSUB's line is current again.

  ld (RT_CTX),bc
  pop bc         ; the frame below
  ld (RT_CTX+6),bc
  pop hl

; Free it and the FOR frames above it.

  ld (CTNEXT),hl
  ex de,hl       ; HL = continuation
  ret

CTNOGOS:
  ld hl,(RT_CTX)
  ld de,CTRETMSG
  ld b,CTRETLEN
  jp CTERROR     ; never returns

; A frame out of place, or an unknown
; tag.

CTBAD:
  jp RT_FAIL     ; never returns

; Check CTNEXT: CTBASE <= CTNEXT <=
; CTLIMIT. Return HL = CTNEXT and carry
; clear, with DE = CTLIMIT, or carry
; set when it is out of range. A and DE
; change, BC survives, and no frame is
; read.

CRANGE:
  ld hl,(CTNEXT)
  ld de,(CTBASE)
  push hl
  or a           ; clear borrow
  sbc hl,de      ; below the base?
  pop hl
  ret c
  ld de,(CTLIMIT)
  push hl
  or a           ; clear borrow
  sbc hl,de      ; past the limit?
  pop hl
  jr c,CRGOOD
  ret z          ; at it: a full arena
  scf            ; past it
  ret

CRGOOD:
  or a           ; in range
  ret

; Check HL + BC <= DE, without passing
; FFFFh: does the span at HL end inside
; bound DE? Carry clear when it does,
; set when not. HL, BC and DE survive,
; A changes. The caller checks the
; span's start against CTBASE.

CSPAN:
  push hl
  add hl,bc      ; the span's end
  jr c,CSOVER    ; past FFFFh
  or a           ; clear borrow
  sbc hl,de
  pop hl
  jr c,CSGOOD    ; below the bound
  ret z          ; ends at it: fits
  scf            ; past it
  ret

CSOVER:
  pop hl         ; the span's start
  scf            ; does not fit
  ret

CSGOOD:
  or a           ; fits
  ret

; Check link DE from the frame at HL:
; zero ends the chain, else it must lie
; below HL and at or above CTBASE.
; Carry clear when it is good, set when
; not. HL and DE survive, A and BC
; change, and the frame at DE is not
; read.

CLINK:
  ld a,d
  or e           ; the chain's end?
  ret z
  push hl
  or a           ; clear borrow
  sbc hl,de      ; DE above HL?
  pop hl
  ret c
  jr z,CLBAD     ; a frame naming itself
  push hl
  ld h,d
  ld l,e
  ld bc,(CTBASE)
  or a           ; clear borrow
  sbc hl,bc      ; below the arena?
  pop hl
  ret            ; carry if so

CLBAD:
  scf            ; a bad link
  ret
CTBASE:   DW    0
CTLIMIT:  DW    0
CTNEXT:   DW    0
CTOOM:    DB    "?OUT OF MEMORY ERROR IN "

CTOOMEND:
CTOOMLEN  EQU   CTOOMEND-CTOOM
CTRETMSG: DB    "?RETURN WITHOUT GOSUB"
  DB " ERROR IN "

CTRETEND:
CTRETLEN  EQU   CTRETEND-CTRETMSG
